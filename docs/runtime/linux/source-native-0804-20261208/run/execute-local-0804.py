#!/usr/bin/env python3
"""One owned original native producer continuation; retained execution receipt source."""
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tarfile
import time

ROOT = Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81')
CONTROL = ROOT / 'source'
SOURCE, OUTPUT = ROOT / 'upstream-source', ROOT / 'evidence/native-r2'
HELPER = CONTROL / 'Scripts/Runtime/swipterm-source-poc.py'
SPEC = ROOT / 'local-spec-r2.json'
RSS_CAP = 6 * 1024**3
OWN_STORAGE_CAP = 3 * 1024**3
FREE_DISK_FLOOR = 6 * 1024**3
CAPACITY_PLAN = ROOT / 'capacity-plan-r2.json'
CAPACITY_PLAN_SHA256 = 'cf91ae39cfae115c58b14c265ad12bcea9a155a4f9192c4d4836f1523466249d'
START = time.monotonic()
ALL_LIMIT = 2400


def utc():
    return datetime.now(timezone.utc).isoformat()


def write(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


env = {
    'HOME': os.environ['HOME'],
    'PATH': str(ROOT / 'toolchain/go/bin') + ':/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin',
    'LANG': 'en_US.UTF-8', 'LC_ALL': 'en_US.UTF-8',
    'GOTOOLCHAIN': 'local', 'GOENV': 'off', 'GOFLAGS': '-mod=readonly -p=2', 'GOMAXPROCS': '2',
    'GOWORK': 'off', 'GOPROXY': 'https://proxy.golang.org,direct', 'GOSUMDB': 'sum.golang.org', 'GOAUTH': 'off',
    'GIT_CONFIG_NOSYSTEM': '1', 'GIT_CONFIG_GLOBAL': '/dev/null', 'GIT_TERMINAL_PROMPT': '0',
    'GH_PROMPT_DISABLED': '1',
}
for name, relative in {
    'GOPATH': 'go', 'GOMODCACHE': 'modules', 'GOCACHE': 'go-build', 'XDG_CACHE_HOME': 'cache',
    'CCACHE_DIR': 'cache/ccache', 'AARCHMRS_DIR': 'aarchmrs', 'TMPDIR': 'tmp',
    'GH_CONFIG_DIR': 'empty-gh-config', 'CLANG_MODULE_CACHE_PATH': 'clang-cache',
    'SWIFTPM_MODULECACHE_OVERRIDE': 'swift-module-cache',
}.items():
    env[name] = str(ROOT / relative)
    # The authenticated AARCHMRS extractor requires an absent destination.
    if name != 'AARCHMRS_DIR':
        (ROOT / relative).mkdir(parents=True, exist_ok=True)
env['DEVELOPER_DIR'] = subprocess.check_output(['xcode-select', '-p'], text=True, timeout=10).strip()
write(ROOT / 'environment.json', {
    'kind': 'local-native-continuation', 'allowlistedChildEnvironment': env,
    'homeUnchanged': env['HOME'] == os.environ['HOME'],
    'githubJobIdentityVariablesPassed': [], 'tokenCredentialVariablesPassed': [],
    'githubConfig': 'empty private directory; original producer requires no GitHub credentials',
    'limits': {'ownAggregateRSSBytes': RSS_CAP, 'ownAllocatedStorageBytes': OWN_STORAGE_CAP,
               'minimumFreeDiskBytes': FREE_DISK_FLOOR, 'minimumMemoryFreePercent': 20,
               'wholeRunSeconds': ALL_LIMIT, 'goParallelism': 2,
               'cParallelism': 'unchanged original runtime.NumCPU(); observed host10'},
})


def process_snapshot():
    raw = subprocess.check_output(['ps', '-axo', 'pid=,ppid=,pgid=,rss=,pcpu=,stat=,lstart=,comm='], text=True, timeout=3)
    rows = {}
    for line in raw.splitlines():
        fields = line.strip().split(None, 11)
        if len(fields) == 12:
            rows[int(fields[0])] = {'pid': int(fields[0]), 'ppid': int(fields[1]), 'pgid': int(fields[2]),
                'rssBytes': int(fields[3]) * 1024, 'pcpu': float(fields[4]), 'state': fields[5],
                'started': ' '.join(fields[6:11]), 'command': Path(fields[11]).name}
    return rows


def owned_processes(process, identities):
    rows = process_snapshot()
    selected = {pid for pid, started in identities.items() if pid in rows and rows[pid]['started'] == started}
    if process.poll() is None and process.pid in rows and process.pid not in identities:
        selected.add(process.pid)
    previous = set()
    while selected != previous:
        previous = set(selected)
        selected.update(pid for pid, row in rows.items() if row['ppid'] in selected)
    for pid in selected:
        identities[pid] = rows[pid]['started']
    return [rows[pid] for pid in sorted(selected) if not rows[pid]['state'].startswith('Z')]


def terminate_owned(process, identities):
    # Freeze known owners before collecting newly forked descendants. New sessions
    # are tracked by PID/start-time lineage, never inferred from a shared user name.
    signaled = []
    for unused in range(3):
        current = owned_processes(process, identities)
        if not current:
            break
        for row in sorted(current, key=lambda row: row['pid'] != process.pid):
            if row['pid'] == os.getpid():
                raise RuntimeError('Refusing to signal the orchestration process')
            try:
                os.kill(row['pid'], signal.SIGSTOP)
                signaled.append({'pid': row['pid'], 'started': row['started'], 'signal': 'SIGSTOP'})
            except ProcessLookupError:
                pass
    current = owned_processes(process, identities)
    for row in reversed(current):
        try:
            os.kill(row['pid'], signal.SIGTERM)
            os.kill(row['pid'], signal.SIGCONT)
            signaled.append({'pid': row['pid'], 'started': row['started'], 'signal': 'SIGTERM+SIGCONT'})
        except ProcessLookupError:
            pass
    deadline = time.monotonic() + 3
    while time.monotonic() < deadline and owned_processes(process, identities):
        time.sleep(0.1)
    for row in owned_processes(process, identities):
        try:
            os.kill(row['pid'], signal.SIGKILL)
            signaled.append({'pid': row['pid'], 'started': row['started'], 'signal': 'SIGKILL'})
        except ProcessLookupError:
            pass
    process.wait(timeout=5)
    remaining = owned_processes(process, identities)
    if remaining:
        raise RuntimeError('Owned descendants remained after bounded cleanup: ' + repr(remaining))
    return signaled


def observe(process, started, identities):
    row = {'at': utc(), 'elapsedSeconds': time.monotonic() - started, 'ownerProcessGroup': process.pid,
           'freeDiskBytes': shutil.disk_usage(ROOT).free}
    try:
        owned = owned_processes(process, identities)
        row.update(ownedProcesses=owned, aggregateRSSBytes=sum(p['rssBytes'] for p in owned),
                   aggregatePCPU=sum(p['pcpu'] for p in owned))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        row['processObservationUnavailable'] = str(error)
    try:
        pressure = subprocess.check_output(['memory_pressure'], text=True, timeout=3)
        row['memoryFreePercent'] = int(re.search(r'System-wide memory free percentage: (\d+)%', pressure).group(1))
        row['ownAllocatedStorageBytes'] = int(subprocess.check_output(['du', '-sk', str(ROOT)], text=True, timeout=5).split()[0]) * 1024
    except (OSError, ValueError, AttributeError, subprocess.SubprocessError) as error:
        row['resourceObservationUnavailable'] = str(error)
    if row['freeDiskBytes'] < FREE_DISK_FLOOR:
        row['abortReason'] = 'free disk floor exceeded'
    elif row.get('aggregateRSSBytes', 0) > RSS_CAP:
        row['abortReason'] = 'owned aggregate RSS cap exceeded'
    elif row.get('ownAllocatedStorageBytes', 0) > OWN_STORAGE_CAP:
        row['abortReason'] = 'owned allocated storage cap exceeded'
    elif row.get('memoryFreePercent', 100) < 20:
        row['abortReason'] = 'host memory pressure limit exceeded'
    return row


commands = []


def execute(label, argv, timeout, output=None):
    started = time.monotonic()
    receipt = {'label': label, 'argv': argv, 'startedAt': utc(), 'timeoutSeconds': timeout,
               'executorKind': 'local-native-continuation', 'status': 'FAILED'}
    stdout_path = output or OUTPUT / (label + '.stdout.log')
    stderr_path = OUTPUT / (label + '.stderr.log')
    observations, process, identities = [], None, {}
    try:
        if shutil.disk_usage(ROOT).free < FREE_DISK_FLOOR:
            raise RuntimeError('Insufficient free disk before owned command')
        with stdout_path.open('xb') as stdout, stderr_path.open('xb') as stderr:
            process = subprocess.Popen(['/usr/bin/nice', '-n', '10', *argv], cwd=SOURCE, env=env,
                                       stdout=stdout, stderr=stderr, start_new_session=True)
            receipt['pid'] = process.pid
            while process.poll() is None:
                if time.monotonic() - started > timeout or time.monotonic() - START > ALL_LIMIT:
                    raise TimeoutError('Finite command or whole-run deadline exceeded')
                row = observe(process, started, identities)
                observations.append(row)
                write(OUTPUT / (label + '.resources.json'), observations)
                if row.get('abortReason'):
                    raise RuntimeError(row['abortReason'])
                if len(observations) >= 3 and all('processObservationUnavailable' in r for r in observations[-3:]):
                    raise RuntimeError('Owned process RSS observations unavailable three times')
                if len(observations) >= 3 and all('resourceObservationUnavailable' in r for r in observations[-3:]):
                    raise RuntimeError('Host memory or owned storage observations unavailable three times')
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    pass
            receipt['exitCode'] = process.returncode
            if process.returncode:
                raise RuntimeError(label + ' exited ' + str(process.returncode))
            if owned_processes(process, identities):
                raise RuntimeError('Owned command left running descendants after its leader exited')
            receipt['status'] = 'PASS'
    except BaseException as error:
        receipt['error'] = type(error).__name__ + ': ' + str(error)
        if process is not None:
            receipt['cleanupSignals'] = terminate_owned(process, identities)
            receipt['exitCode'] = process.returncode
    finally:
        receipt.update(completedAt=utc(), durationSeconds=time.monotonic() - started,
                       observations=observations, stdout=str(stdout_path), stderr=str(stderr_path))
        write(OUTPUT / (label + '.execution.json'), receipt)
        commands.append(receipt)
        write(ROOT / 'progress.json', {'updatedAt': utc(), 'commands': commands})
    if receipt['status'] != 'PASS':
        raise RuntimeError(receipt['error'])
    return receipt


def interrupted(signum, frame):
    raise KeyboardInterrupt('Received signal ' + str(signum))


signal.signal(signal.SIGTERM, interrupted)


def helper(operation, *extra):
    return ['python3', str(HELPER), operation, '--profile', 'original-0804', '--native-executor', 'local',
            '--stage', 'native', '--source', str(SOURCE),
            '--output', str(OUTPUT), '--local-spec', str(SPEC), *extra]


result = {'startedAt': utc(), 'status': 'FAILED', 'localRunID': 'hanlin-local-0804-ff770f81-20261208-02',
          'sourceRevision': '3e36254af48c34214e739f5b5a0c09ae220a49ca', 'executorID': 'host_4b47bdb65d00e49d',
          'executorKind': 'local-native-continuation', 'originalGitHubWorkflowPassed': False,
          'distributionAllowed': False, 'productAcceptance': False, 'physicalDeviceAcceptance': False}
producer_outcome = 'not-run'
try:
    capacity_bytes = CAPACITY_PLAN.read_bytes()
    if len(capacity_bytes) > 65536 or hashlib.sha256(capacity_bytes).hexdigest() != CAPACITY_PLAN_SHA256:
        raise RuntimeError('Frozen measured capacity plan changed before execution')
    capacity = json.loads(capacity_bytes)
    available = shutil.disk_usage(ROOT).free
    if available < capacity['minimumStartFreeDiskBytes']:
        raise RuntimeError('Measured own+peer growth and reserved disk budget unavailable')
    write(ROOT / 'capacity-admission.json', {'at': utc(), 'status': 'ADMITTED',
          'capacityPlanSHA256': CAPACITY_PLAN_SHA256, 'freeDiskBytes': available,
          'minimumStartFreeDiskBytes': capacity['minimumStartFreeDiskBytes'],
          'existingOwnerJobsExaminedAsCountGate': False, 'nativeExecutionStarted': False})
    archive = ROOT / 'toolchain/go1.26.8.darwin-arm64.tar.gz'
    if (archive.stat().st_size != 64626620 or hashlib.sha256(archive.read_bytes()).hexdigest() !=
            'a012b25b571bd0138a03dcd25375ceba866fe5ca822f426d2c66a4de56fd3f4b'):
        raise RuntimeError('Original Go toolchain archive changed after authenticated installation')
    verified_tools = {}
    with tarfile.open(archive, 'r:gz') as bundle:
        for name in ('go/bin/go', 'go/pkg/tool/darwin_arm64/compile', 'go/pkg/tool/darwin_arm64/link',
                     'go/pkg/tool/darwin_arm64/asm', 'go/pkg/tool/darwin_arm64/cgo'):
            member = bundle.getmember(name)
            path = ROOT / 'toolchain' / name
            if not member.isfile() or path.is_symlink() or not 0 < member.size <= 100 * 1024**2 or path.stat().st_size != member.size:
                raise RuntimeError('Invalid consumed toolchain executable: ' + name)
            expected = hashlib.sha256(bundle.extractfile(member).read()).hexdigest()
            actual = hashlib.sha256(path.read_bytes()).hexdigest()
            if actual != expected:
                raise RuntimeError('Consumed Go tool differs from authenticated original archive: ' + name)
            verified_tools[name] = {'sizeBytes': member.size, 'sha256': actual}
    write(ROOT / 'toolchain-consumed.json', {'status': 'VERIFIED', 'tools': verified_tools,
          'archiveSHA256': 'a012b25b571bd0138a03dcd25375ceba866fe5ca822f426d2c66a4de56fd3f4b',
          'archiveBytes': 64626620, 'sourceURL': 'https://go.dev/dl/go1.26.8.darwin-arm64.tar.gz',
          'goEnvironment': subprocess.check_output(['go', 'env', 'GOROOT', 'GOTOOLDIR', 'GOVERSION'], env=env, text=True, timeout=10).splitlines()})
    with (OUTPUT / 'toolchain.log').open('x') as log:
        for command in [['sw_vers'], ['uname', '-m'], ['go', 'version'], ['python3', '--version'],
                        ['xcode-select', '-p'], ['xcodebuild', '-version'], ['xcrun', 'clang', '--version'],
                        ['xcrun', 'swift', '--version'], ['xcodebuild', '-showsdks'], ['df', '-h', str(ROOT)]]:
            log.write(json.dumps(command) + '\n'); log.flush()
            subprocess.run(command, cwd=SOURCE, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=20, check=True)
        for sdk in ('macosx', 'iphoneos', 'iphonesimulator'):
            for option in ('--show-sdk-path', '--show-sdk-version', '--show-sdk-build-version'):
                subprocess.run(['xcrun', '--sdk', sdk, option], env=env, stdout=log, stderr=subprocess.STDOUT, timeout=10, check=True)
    execute('prepare', helper('prepare'), 240)
    execute('verify-inputs', helper('verify-inputs', '--incoming', '/Users/m1/builds/hanlin-linux-ci-0804-ff770f81/artifacts'), 90)
    execute('go-mod-download', ['go', 'mod', 'download', '-json'], 240, OUTPUT / 'go-modules.json')
    execute('go-mod-verify', ['go', 'mod', 'verify'], 120)
    execute('original-module-diff', ['git', 'diff', '--exit-code', '--', 'go.mod', 'go.sum'], 30)
    execute('retain-modules', helper('retain-modules'), 120)
    try:
        execute('original-native-producer', ['/usr/bin/time', '-l', '-o', str(OUTPUT / 'producer-time.log'),
                'go', 'run', './internal/cmd/build_libswipterm'], 1800)
        producer_outcome = 'success'
    except Exception:
        producer_outcome = 'failure'
        raise
    finally:
        execute('record', helper('record', '--outcome', producer_outcome), 180)
    execute('functional-smoke', helper('smoke', '--workspace', str(ROOT / 'functional')), 360)
    result.update(status='BUILT_AND_FUNCTIONALLY_EXECUTED', sourceBuildReceipt=str(OUTPUT / 'receipt.json'),
                  functionalReceipt=str(OUTPUT / 'functional/summary.json'))
except BaseException as error:
    result['error'] = type(error).__name__ + ': ' + str(error)
finally:
    result.update(completedAt=utc(), durationSeconds=time.monotonic() - START, producerOutcome=producer_outcome,
                  commands=commands, sourceControllerSHA256=hashlib.sha256(HELPER.read_bytes()).hexdigest(),
                  launcherSHA256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                  localSpecificationSHA256=hashlib.sha256(SPEC.read_bytes()).hexdigest())
    write(ROOT / 'outcome.json', result)
print(json.dumps({key: value for key, value in result.items() if key != 'commands'}))
raise SystemExit(0 if result['status'] == 'BUILT_AND_FUNCTIONALLY_EXECUTED' else 1)
