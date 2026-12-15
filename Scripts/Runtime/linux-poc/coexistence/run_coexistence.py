#!/usr/bin/env python3
"""Owned Simulator experiment using original bridges and engines, never product admission."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import signal
import stat
import subprocess
import time
import uuid
import zipfile

REVISION = '9b6bfa2dd81067757c0c2b771ced948a5cda1ec6'
ROOTFS = 'alpine-minirootfs-3.25.0-aarch64.tar.gz'
ROOTFS_SHA = 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672'
HOST_SHA = 'ca2f2d9744ce3e7d6a44c9bb34168234ebc3b9be206840bc7767eada293d66be'
MANIFEST_SHA = '5283d80fb3cfddfd3b6a120b2cc18df7863ab87119674242dfe2ef638c618f97'
SCHEME = 'HanlinLinuxCoexistencePOC-Package'
ASSETS = {
    'LibSwipterm': ('1dae450aa51a29b36ae74c08282f45301d38ac8bce53854c262cec42ab9b9f19', 24421698,
                    '101a9b6d51caba456c2e1f3e3ecc21ae54d468e12109bf53be8d3d5c64c53114'),
    'LibSwiptermKernel': ('bc50f0f0b4aa5dd27713a70a975c5ba9ceb1c677d41cf0abd039ebd0d4411896', 30842705,
                          'f8b94779021a79e24d5ff947c2ba3027206da1e52700c7040ebd0aa2f7e4a246'),
}


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def bounded_chunks(stream, maximum):
    remaining = maximum
    while True:
        data = stream.read(min(1024 * 1024, remaining + 1))
        if not data:
            return
        if len(data) > remaining:
            raise ValueError('Original input exceeds the byte budget while reading')
        remaining -= len(data)
        yield data


def sha(path, maximum=None):
    h = hashlib.sha256()
    with Path(path).open('rb') as stream:
        chunks = (bounded_chunks(stream, maximum) if maximum is not None else
                  iter(lambda: stream.read(1024 * 1024), b''))
        for data in chunks:
            h.update(data)
    return h.hexdigest()


def save(path, value):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def identity(path):
    s = Path(path).lstat()
    if not stat.S_ISREG(s.st_mode):
        raise ValueError('Input must be a regular non-symlink file: ' + str(path))
    return [s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_ctime_ns]


def checked_copy(source, target, expected, maximum):
    before = identity(source)
    if before[2] > maximum or sha(source, maximum) != expected:
        raise ValueError('Original input hash/size mismatch: ' + str(source))
    target = Path(target)
    if target.exists():
        raise FileExistsError(target)
    target.parent.mkdir(parents=True, exist_ok=True)
    created = False
    try:
        with Path(source).open('rb') as src, target.open('xb') as dst:
            created = True
            for data in bounded_chunks(src, maximum):
                dst.write(data)
        if identity(source) != before or sha(target, maximum) != expected:
            raise ValueError('Original input changed while copying: ' + str(source))
        return {'source': str(source), 'retained': str(target), 'sha256': expected,
                'bytes': before[2], 'sourceIdentity': before}
    except BaseException:
        if created:
            target.unlink(missing_ok=True)
        raise


def extract_regular_zip(archive, target, expected_root=None):
    target = Path(target)
    if target.exists():
        raise FileExistsError(target)
    with zipfile.ZipFile(archive) as z:
        members = z.infolist()
        if len(members) > 40000 or sum(m.file_size for m in members) > 512 * 1024 * 1024:
            raise ValueError('Original ZIP exceeds the finite member/expanded-byte budget')
        names = set()
        for item in members:
            name = item.filename
            p = PurePosixPath(name)
            if ('\\' in name or '\x00' in name or p.is_absolute() or
                    any(part in ('', '.', '..') for part in name.rstrip('/').split('/')) or
                    (expected_root and p.parts[0] != expected_root) or name in names):
                raise ValueError('Unsafe/duplicate original ZIP member: ' + name)
            names.add(name)
            mode = (item.external_attr >> 16) & 0o170000
            if mode not in (0, stat.S_IFREG, stat.S_IFDIR) or item.file_size > 128 * 1024 * 1024:
                raise ValueError('Unsupported original ZIP member type/size: ' + name)
        target.mkdir(parents=True)
        for item in members:
            out = target.joinpath(*PurePosixPath(item.filename).parts)
            if item.is_dir():
                out.mkdir(parents=True, exist_ok=True)
                continue
            out.parent.mkdir(parents=True, exist_ok=True)
            with z.open(item) as src, out.open('xb') as dst:
                shutil.copyfileobj(src, dst, 1024 * 1024)
            if out.stat().st_size != item.file_size:
                raise ValueError('Expanded size mismatch')
            permissions = (item.external_attr >> 16) & 0o777
            out.chmod(permissions or 0o644)
    return {'members': len(members), 'expandedBytes': sum(m.file_size for m in members)}


def _stop_owned_process(process):
    """Stop only the child group created by invoke and confirm its direct reap."""
    if process.poll() is not None:
        return
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        # The owned group may exit between poll and signal. Still reap the child.
        pass
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.wait(timeout=5)


def invoke(work, name, command, timeout, cwd=None, required=True):
    receipts = work / 'receipts'
    receipts.mkdir(parents=True, exist_ok=True)
    stdout, stderr = receipts / (name + '.stdout'), receipts / (name + '.stderr')
    if stdout.exists() or stderr.exists():
        raise FileExistsError('Refusing to overwrite an attempt: ' + name)
    started = time.monotonic()
    record = {'command': command, 'startedAt': utc(), 'timeoutSeconds': timeout}
    env = dict(os.environ)
    env['CLANG_MODULE_CACHE_PATH'] = str(work / 'ModuleCache')
    env['SWIFTPM_MODULECACHE_OVERRIDE'] = str(work / 'SwiftModuleCache')
    with stdout.open('xb') as out, stderr.open('xb') as err:
        p = subprocess.Popen(command, cwd=cwd or work, env=env, stdout=out, stderr=err,
                             start_new_session=True)
        record['ownedPID'] = p.pid
        record['ownedProcessGroup'] = p.pid
        try:
            # Receipt persistence can fail or be interrupted after Popen.
            # Ownership begins at launch, so those failures must also drain it.
            save(receipts / (name + '-running.json'), record)
            p.wait(timeout=timeout)
            record['timedOut'] = False
        except subprocess.TimeoutExpired:
            record['timedOut'] = True
            _stop_owned_process(p)
        except BaseException:
            _stop_owned_process(p)
            raise
    record.update(finishedAt=utc(), seconds=time.monotonic() - started, exitCode=p.returncode,
                  stdoutSHA256=sha(stdout), stderrSHA256=sha(stderr),
                  stdoutBytes=stdout.stat().st_size, stderrBytes=stderr.stat().st_size)
    save(receipts / (name + '.json'), record)
    if required and (p.returncode or record['timedOut']):
        raise RuntimeError('Original operation failed: ' + name)
    return stdout.read_text() if stdout.stat().st_size < 2 * 1024 * 1024 else ''


def git_blob(repo, revision, path):
    return subprocess.check_output(['git', '-C', str(repo), 'show', revision + ':' + path], timeout=15)


def prepare(args):
    work, repo = Path(args.workspace), Path(args.repository)
    if work.exists():
        raise FileExistsError('Use a new owned workspace')
    work.mkdir(parents=True)
    # Only a successful exclusive mkdir gives this invocation a place for receipts.
    args.created_workspace = True
    save(work / '.storage-pin', {'owner': '/root/quality_upstream', 'conversationID': args.conversation,
                                'scope': 'Original two-engine Simulator coexistence only', 'createdAt': utc()})
    free = shutil.disk_usage(work).free
    if free < 5 * 1024**3:
        raise RuntimeError('Measured free bytes do not cover this 3 GiB phase plus 2 GiB local margin')
    source = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True).strip()
    package = work / 'package'
    original = package / 'Original'
    package.mkdir()
    input_records = {}
    for name in ['Package.swift', 'Tests/CoexistenceTests/OriginalEngineCoexistenceTests.swift']:
        path = package / name
        path.parent.mkdir(parents=True, exist_ok=True)
        contents = git_blob(repo, source, 'Scripts/Runtime/linux-poc/coexistence/' + name)
        path.write_bytes(contents)
        input_records[name] = {'sha256': sha(path), 'bytes': len(contents), 'sourceCommit': source}
    original_paths = ['AI_HLY/Downstream/RuntimeCore/Node/Package.swift',
                      'AI_HLY/Downstream/RuntimeCore/Node/Native/NodeRunner.mm',
                      'AI_HLY/Downstream/RuntimeCore/Node/Native/NodeRunner.h',
                      'AI_HLY/Downstream/RuntimeCore/Node/Native/NodeRuntimeBridge.swift',
                      'Vendor/NodeMobile/Package.swift', 'Vendor/NodeMobile/LICENSE.md',
                      'Vendor/NodeMobile/THIRD_PARTY_NOTICES.md']
    for name in original_paths:
        contents = git_blob(repo, source, name)
        if contents != git_blob(repo, 'b597867b63772a6bf8e691348466bafaf7fbe5b6', name):
            raise ValueError('Original bridge source drifted from audited App160: ' + name)
        path = original / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(contents)
        input_records[name] = {'sha256': sha(path), 'bytes': len(contents), 'sourceCommit': source,
                               'unchangedOriginalSource': True}
    catalog_bytes = git_blob(repo, source, 'docs/native-artifacts.json')
    catalog = json.loads(catalog_bytes)
    node = next(item for item in catalog['artifacts'] if item['target'] == 'NodeMobile')
    node_zip = checked_copy(args.node_archive, work / 'inputs' / node['archive'], node['checksum'], node['bytes'])
    node_expanded = extract_regular_zip(work / 'inputs' / node['archive'], work / 'expanded-node', node['root'])
    node_tree = work / 'expanded-node' / node['root']
    for library in node['libraries']:
        if sha(node_tree / library['binary']) != library['binarySHA256']:
            raise ValueError('Original Node slice differs from current published SDK catalog')
    shutil.move(str(node_tree), str(original / node['installPath']))
    host_zip = checked_copy(args.host_archive, work / 'inputs' / 'RuntimeHostResources.zip', HOST_SHA, 100_000_000)
    resources = package / 'Tests/CoexistenceTests/Resources'
    host_expanded = extract_regular_zip(work / 'inputs/RuntimeHostResources.zip', resources / 'host')
    # Authenticate every original executable root Host source against this exact Git source.
    host_prefix = 'AI_HLY/Downstream/RuntimeCore/Node/Host/'
    host_paths = subprocess.check_output(['git', '-C', str(repo), 'ls-tree', '-r', '--name-only', source, host_prefix], text=True).splitlines()
    host_sources = []
    for name in host_paths:
        rel = name[len(host_prefix):]
        path = resources / 'host' / rel
        if path.is_file() and path.read_bytes() != git_blob(repo, source, name):
            raise ValueError('Original Host source mismatch: ' + rel)
        if path.is_file():
            host_sources.append({'path': rel, 'sha256': sha(path)})
        elif rel.endswith(('.mjs', '.js', '.json')) and not rel.startswith('Tests/'):
            raise ValueError('Original Host source missing: ' + rel)
    rootfs = checked_copy(args.rootfs, resources / ROOTFS, ROOTFS_SHA, 8 * 1024 * 1024)
    upstream_inputs = {}
    for name, (digest, size, _) in ASSETS.items():
        upstream_inputs[name] = checked_copy(Path(args.swipterm_archives) / (name + '.xcframework.zip'),
            work / 'inputs' / (name + '.xcframework.zip'), digest, size)
    provenance = {'schemaVersion': 1, 'sourceCommit': source, 'upstreamRevision': REVISION,
                  'nodeCatalogSHA256': hashlib.sha256(catalog_bytes).hexdigest(),
                  'nodeCatalogRelease': catalog['releaseTag'], 'node': node, 'originalSources': input_records,
                  'hostArchive': host_zip, 'hostSourceFiles': host_sources, 'rootfs': rootfs,
                  'upstreamArchives': upstream_inputs, 'nodeArchive': node_zip,
                  'nodeExpanded': node_expanded, 'hostExpanded': host_expanded,
                  'freeBytesBefore': free, 'cpythonExecuted': False, 'productAcceptance': False}
    save(resources / 'input-provenance.json', provenance)
    save(work / 'receipts/inputs.json', provenance)
    save(work / 'receipts/native-catalog.json', catalog)
    for name, cmd in [('xcode', ['xcodebuild', '-version']), ('swift', ['xcrun', 'swift', '--version']),
                      ('disk', ['df', '-k', '/System/Volumes/Data']), ('memory', ['memory_pressure', '-Q']),
                      ('runtimes', ['xcrun', 'simctl', 'list', 'runtimes', '--json']),
                      ('device-types', ['xcrun', 'simctl', 'list', 'devicetypes', '--json'])]:
        invoke(work, name, cmd, 20)
    print(json.dumps({'status': 'INPUTS_PREPARED', 'sourceCommit': source,
                      'inputsSHA256': sha(work / 'receipts/inputs.json'), 'freeBytesAfter': shutil.disk_usage(work).free}))


def resolve(work):
    invoke(work, 'resolve', ['xcodebuild', '-resolvePackageDependencies', '-scheme', SCHEME,
        '-clonedSourcePackagesDirPath', str(work / 'SourcePackages'), '-packageCachePath', str(work / 'PackageCache')],
        240, cwd=work / 'package')
    checkout = work / 'SourcePackages/checkouts/SwiptermKit'
    revision = subprocess.check_output(['git', '-C', str(checkout), 'rev-parse', 'HEAD'], text=True).strip()
    if revision != REVISION or sha(checkout / 'Package.swift') != MANIFEST_SHA:
        raise ValueError('SwiftPM consumed a different upstream release')
    observed = {}
    for name, (_, _, binary_sha) in ASSETS.items():
        matches = list((work / 'SourcePackages/artifacts').glob('**/ios-arm64-simulator/' + name + '.framework/' + name))
        if len(matches) != 1 or sha(matches[0]) != binary_sha:
            raise ValueError('SwiftPM selected simulator binary identity mismatch: ' + name)
        observed[name] = {'path': str(matches[0]), 'bytes': matches[0].stat().st_size, 'sha256': binary_sha}
    save(work / 'receipts/consumed-upstream.json', {'revision': revision, 'manifestSHA256': MANIFEST_SHA,
                                                'selectedSimulatorBinaries': observed})
    print(json.dumps({'status': 'RESOLVED_EXACT_ORIGINAL_INPUTS', 'revision': revision}))


def run_test(work, attempt):
    # Each explicitly requested attempt retains its own receipts and result bundle.
    # This is not an automatic retry or a resubmission of any execution ID.
    prefix = '' if attempt == 1 else 'attempt' + str(attempt) + '-'
    inputs_name = 'inputs.json' if attempt == 1 else 'inputs-attempt' + str(attempt) + '.json'
    inputs = json.loads((work / 'receipts' / inputs_name).read_text())
    harness = work / 'package/Tests/CoexistenceTests/OriginalEngineCoexistenceTests.swift'
    if sha(harness) != inputs['originalSources']['Tests/CoexistenceTests/OriginalEngineCoexistenceTests.swift']['sha256']:
        raise ValueError('Executed harness differs from its immutable source receipt')
    if not (work / 'receipts/consumed-upstream.json').is_file():
        raise ValueError('Exact input consumption must be qualified before creating a Simulator')
    runtimes = json.loads((work / 'receipts/runtimes.stdout').read_text())['runtimes']
    runtime = next(r for r in runtimes if r.get('isAvailable') and r['name'].startswith('iOS 27'))
    device_types = json.loads((work / 'receipts/device-types.stdout').read_text())['devicetypes']
    device_type = next(d for d in device_types if d['name'] == 'iPhone 17 Pro')
    name = 'Hanlin-Coexistence-' + uuid.uuid4().hex[:10]
    udid = invoke(work, prefix + 'create-owned-simulator', ['xcrun', 'simctl', 'create', name, device_type['identifier'], runtime['identifier']], 30).strip()
    uuid.UUID(udid)
    try:
        save(work / 'receipts' / (prefix + 'simulator-owner.json'), {'name': name, 'udid': udid, 'runtime': runtime,
            'deviceType': device_type, 'owner': '/root/quality_upstream', 'createdAt': utc()})
        invoke(work, prefix + 'test', ['xcodebuild', 'test', '-scheme', SCHEME,
            '-destination', 'platform=iOS Simulator,id=' + udid, '-destination-timeout', '120',
            '-derivedDataPath', str(work / 'DerivedData'), '-clonedSourcePackagesDirPath', str(work / 'SourcePackages'),
            '-packageCachePath', str(work / 'PackageCache'), '-disableAutomaticPackageResolution', '-jobs', '2',
            '-parallel-testing-enabled', 'NO', '-maximum-concurrent-test-simulator-destinations', '1',
            '-only-testing:CoexistenceTests/OriginalEngineCoexistenceTests/testOriginalNodeAndSwiptermSameProcess',
            '-test-timeouts-enabled', 'YES', '-default-test-execution-time-allowance', '120',
            '-maximum-test-execution-time-allowance', '120', '-resultBundlePath', str(work / (prefix + 'Coexistence.xcresult'))],
            600, cwd=work / 'package')
    finally:
        # Only the Simulator created by this invocation is shut down; no erase/delete.
        invoke(work, prefix + 'shutdown-owned-simulator', ['xcrun', 'simctl', 'shutdown', udid], 30, required=False)
    log = (work / 'receipts' / (prefix + 'test.stdout')).read_text()
    rows = []
    for line in log.splitlines():
        if 'HANLIN_COEXISTENCE ' in line:
            rows.append(json.loads(line.split('HANLIN_COEXISTENCE ', 1)[1]))
    passed = [r for r in rows if r.get('check') == 'coexistence' and r.get('status') == 'passed']
    if len(passed) != 1 or any(r.get('status') == 'failed' for r in rows):
        raise ValueError('Successful xcodebuild is insufficient: exact functional completion receipt absent/failed')
    pids = {r['host_pid'] for r in rows}
    if len(pids) != 1:
        raise ValueError('Evidence crosses host processes')
    save(work / 'receipts' / (prefix + 'functional-rows.json'), rows)
    save(work / 'receipts' / (prefix + 'summary.json'), {'status': 'EXECUTED_PASS', 'upstreamRevision': REVISION,
        'hostPID': next(iter(pids)), 'checks': len(rows), 'sourceCommit': inputs['sourceCommit'], 'attempt': attempt,
        'scope': 'Original NodeMobile plus Swipterm same-process iOS Simulator native feasibility only',
        'cpythonExecuted': False, 'runtimeCoreAcceptance': False, 'brokerAcceptance': False,
        'physicalDeviceAcceptance': False, 'productAcceptance': False, 'distributionAllowed': False})
    print((work / 'receipts' / (prefix + 'summary.json')).read_text())


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--phase', choices=['prepare', 'resolve', 'test'], required=True)
    p.add_argument('--workspace', required=True)
    p.add_argument('--repository')
    p.add_argument('--conversation')
    p.add_argument('--node-archive')
    p.add_argument('--host-archive')
    p.add_argument('--rootfs')
    p.add_argument('--swipterm-archives')
    p.add_argument('--attempt', type=int, choices=range(1, 100), default=1)
    args = p.parse_args()
    work = Path(args.workspace).resolve()
    args.created_workspace = False
    try:
        if args.phase == 'prepare':
            if not all([args.repository, args.conversation, args.node_archive, args.host_archive, args.rootfs, args.swipterm_archives]):
                p.error('prepare requires exact source and original retained input paths')
            prepare(args)
        elif args.phase == 'resolve':
            resolve(work)
        else:
            run_test(work, args.attempt)
    except BaseException as error:
        if (args.phase != 'prepare' or args.created_workspace) and work.exists():
            prefix = '' if args.attempt == 1 else 'attempt' + str(args.attempt) + '-'
            path = work / 'receipts' / (prefix + args.phase + '-failure.json')
            if not path.exists():
                save(path, {'status': 'FAILED', 'phase': args.phase, 'at': utc(),
                            'errorType': type(error).__name__, 'error': str(error),
                            'productAcceptance': False, 'distributionAllowed': False})
        raise


if __name__ == '__main__':
    main()
