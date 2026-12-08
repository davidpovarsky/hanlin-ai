"""One reviewed exact-0804 comparison; default mode only records a preflight."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

ROOT = Path('/Users/m1/builds/hanlin-linux-benchmark-0804-source-ff770f81')
WORK = Path('/Users/m1/builds/hanlin-linux-benchmark-0804-ff770f81')
HEAD = '17ada23a476757a50d21fab56912ec35a18dd911'
DRIVER = 'Scripts/Runtime/linux-poc/vmm_benchmark_driver.py'
MAIN = 'Scripts/Runtime/linux-poc/vmm/Sources/HanlinLinuxVMMPOC/main.swift'
SPEC = 'docs/runtime/linux/benchmark-vmm-native-0804-20261208/spec.json'
EXPECTED = {DRIVER: '917f7b69e3a7bbf4fe23b7d738712033209f9b5a54056c43b7f5519cef549dcb',
            'Scripts/Runtime/linux-poc/vmm_driver.py': '69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4',
            MAIN: '4441659d2c73c8862e20835346cc2512b678839a880402c6f2b7e33e949c5e30',
            SPEC: '2380866117d0e51e108c07e2887ea0d172318d7e3d0a6c4f6dcd4d85d91bdbdd'}
SOURCES = ['Scripts/Runtime/linux-poc/' + name for name in
           ('vmm_benchmark_driver.py', 'vmm_driver.py', 'run_poc.py', 'candidate_identity.py',
            'rehearsal_driver.py', 'vmm/Package.swift', 'vmm/Sources/HanlinLinuxVMMPOC/main.swift',
            'Fixtures/shell-sum.sh', 'Fixtures/shell-sum.expected.txt', 'benchmark-contract.json')]
SOURCES += ['docs/runtime/linux/benchmark-host-paired/commands/resume-same-host-benchmark.py',
            'Scripts/Runtime/runtime_benchmark_evidence.py', 'Scripts/Runtime/run_runtime_tooling_acceptance.py',
            'Scripts/CI/analyze_performance_results.py']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--receipt', required=True, type=Path)
    parser.add_argument('--execute-authorized-once', action='store_true')
    args = parser.parse_args()
    sha = lambda data: hashlib.sha256(data).hexdigest()
    def require(value, message):
        if not value:
            raise RuntimeError(message)
    def git(*arguments):
        return subprocess.check_output(['/usr/bin/git', '-C', str(ROOT), *arguments], timeout=10)
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64', 'Wrong host platform')
    require(git('rev-parse', 'HEAD').decode().strip() == HEAD, 'Reviewed controller HEAD changed')
    require(not git('status', '--porcelain').strip(), 'Reviewed worktree is not clean')
    require(not WORK.exists() and not WORK.is_symlink(), 'One-shot campaign workspace already exists')
    actual = {}
    for name in SOURCES + [SPEC]:
        path = ROOT / name
        require(path.is_file() and not path.is_symlink(), 'Source path is not a regular file: ' + name)
        actual[name] = sha(path.read_bytes())
        require(actual[name] == sha(git('show', HEAD + ':' + name)), 'Source differs from reviewed Git bytes: ' + name)
        if name in EXPECTED:
            require(actual[name] == EXPECTED[name], 'Reviewed source hash mismatch: ' + name)
    sys.path.insert(0, str(ROOT / 'Scripts/Runtime/linux-poc'))
    import vmm_benchmark_driver as driver
    import vmm_driver as vmm
    import candidate_identity as identity
    spec = vmm.read_json(ROOT / SPEC)
    require(identity.digest(Path(spec['vmmInputSpec']['path'])) == driver.VMM_SPEC_SHA, 'VMM input specification changed')
    inputs = vmm.validate_spec(Path(spec['vmmInputSpec']['path']))
    binding = driver.native_binding(Path(spec['nativeRoot']))
    input_hashes = {}
    for entry in list(inputs['upstream']['assets'].values()) + [inputs['kernel']]:
        path = Path(entry['source_path'])
        require(path.is_file() and not path.is_symlink() and path.stat().st_size == entry['bytes'], 'Input size/path changed')
        input_hashes[str(path)] = identity.digest(path)
        require(input_hashes[str(path)] == entry['sha256'], 'Authenticated input bytes changed')
    rootfs = Path(spec['rootfsArchive'])
    input_hashes[str(rootfs)] = identity.digest(rootfs)
    require(input_hashes[str(rootfs)] == driver.poc.ROOTFS_SHA256 and rootfs.stat().st_size == driver.poc.ROOTFS_BYTES, 'Rootfs changed')
    pressure = vmm.memory_pressure()
    free = shutil.disk_usage(WORK.parent).free
    require(pressure['free_percent'] >= 40 and free >= 8 * vmm.GiB, 'Actual reserve does not fit')
    command = [sys.executable, str(ROOT / DRIVER), '--spec', str(ROOT / SPEC), '--workspace', str(WORK)]
    processes = subprocess.run(['/bin/ps', '-A', '-o', 'pid=,ppid=,rss=,comm='], capture_output=True, text=True, timeout=5)
    observed = [line for line in processes.stdout.splitlines()
                if any(name in line for name in ('xcodebuild', 'swift-frontend', '/clang', 'HanlinLinux', 'gomobile', 'gobind'))]
    receipt = {'schema': 1, 'status': 'READY_FOR_ROOT_AUTHORIZED_SINGLE_CAMPAIGN',
        'at': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'reviewedControllerCommit': HEAD,
        'dispatchGuardSHA256': sha(Path(__file__).read_bytes()), 'sourceFilesSHA256': actual,
        'sourceDependencyCount': len(SOURCES), 'inputFilesSHA256': input_hashes,
        'nativeIdentityBinding': binding, 'memoryPressure': pressure, 'freeDiskBytes': free,
        'nativeProcessesObserved': observed, 'processObservationExitCode': processes.returncode,
        'arbitraryJobCountOrIdleGate': False, 'campaignWorkspaceAbsent': True,
        'command': command, 'executeAuthorizedOnceRequested': args.execute_authorized_once,
        'qualificationActionsReadOnly': True, 'physicalDeviceAcceptance': False, 'eligibleToChangeRouting': False}
    args.receipt.parent.mkdir(parents=True, exist_ok=True)
    with args.receipt.open('x') as file:
        json.dump(receipt, file, indent=2, sort_keys=True, allow_nan=False)
        file.write('\n'); file.flush(); os.fsync(file.fileno())
    print(json.dumps({'receipt': str(args.receipt), 'sha256': sha(args.receipt.read_bytes()),
                      'status': receipt['status'], 'freeDiskBytes': free,
                      'memoryFreePercent': pressure['free_percent'], 'sourceDependencyCount': len(SOURCES),
                      'executionRequested': args.execute_authorized_once}), flush=True)
    if args.execute_authorized_once:
        os.execv(command[0], command)


if __name__ == '__main__':
    main()
