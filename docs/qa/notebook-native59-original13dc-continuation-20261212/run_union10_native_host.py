#!/usr/bin/env python3
"""Explicit source-bound continuation of maintained original9370 and actual913 closure.
Not the unavailable executed65728 controller. Separate original prepare/resolve/BFT
phases; no SDK install, native test execution or automatic successor. UI sole operator.
Original run_owned/process identity, resource monitors, command/settings/signature
gates remain; actual13dc install and original20 resolution must precede BFT.
"""
from pathlib import Path
import argparse, ctypes, datetime, errno, fcntl, hashlib, json, os, plistlib
import re, shutil, signal, stat, subprocess, sys, time, traceback

ROOT = Path('/Users/m1/builds/hanlin-reviewed-media13dc-5d1c1ec6')
SRC = ROOT / 'source'
SDK = Path('/Users/m1/builds/notebook-hanlin-app9ab-5d1c1ec6/Vendor/HanlinSDK')
SDK_OWNER = SDK.parent.parent
SDK_LOCK = SDK_OWNER / 'union-profile-13dc-02/source-inputs/HanlinSDK13DC.lock.json'
INSTALLER_CONTROLLER_SHA = 'bcf6958e725906cd885f32cd5b32099f500ac387a46cb18c6c25dbe7e83a431e'
INSTALLER_CLOSER_SHA = '7b4724a390038b95ab36e8bcad2efd44fdd2864eb1385260b4f46f851b909f05'
SDK_LOCK_SHA = 'a8d121e6433b11f220aa82d55b3702c72eea4f836cb0041590ce4ad14e74e4be'
PROJECT = ROOT / 'native-original59/HanlinReviewedMediaPolicyNativeHost.xcodeproj'
LOCK = PROJECT / 'project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
INPUT = ROOT / 'inputs'
SCHEME = 'HanlinReviewedMediaPolicyNativeHost'
TARGET = 'HanlinReviewedMediaPolicyNativeTests'
SOURCE_SHA = '13dcbbf42c4d30126716c17632b8866a6dc2ccee'
PROFILE = 'notebook-reviewed13dc-union10-27.0-5d1c1ec6'
ENV = dict(os.environ, DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer',
           GIT_OPTIONAL_LOCKS='0', GIT_NO_LAZY_FETCH='1')
ENV.pop('SWIFTPM_MIRROR_CONFIG', None)
ENV['PYTHONDONTWRITEBYTECODE'] = '1'
GIB = 1024**3
EV = None
PHASE = None
MONITORS = {}
PHASES = []
PLAN = None
ADMISSION = None
WHOLE_DEADLINE = None
RUNTIME_SOURCE_SHA = '9ab2e541f0b1ceba0e49608c790949515b65a5d6'
HOST_SOURCE_SHA = '4ace59ad94b5a31a29b396b3a99d4abbfa1a0f8b'
HOST_MANIFEST_SHA = 'c7d0235aa9e75e1153ce5be97b2d8490ff08c19e76a3abeded3130c3acf2b27d'
SDK_MANIFEST_SHA = '053ba797bbdfb14e77edcc315989a76b45682968f50d86edc7d8385010f571a2'
PREPARE_REL = 'Packages/HanlinPresentationSDK/Verification/ReviewedMediaPolicyNativeHost/prepare.py'
PREPARE_SHA = 'c4bc8dde8ed1db4da216cde529bbb5e92cf2910ff54c0333bec105042429ba90'
MANIFEST_SHA = '8e7b2c94dd8d4a32baaba1148bc570f028fffe23a2c866d6eba7fa97b3d6bc52'
GRAPH_SHA = '927bedfe188e7b74e41c5ac348dbde584f477c77b58f103d32fc7d33bf7bc64f'
EXPECTED_PROJECT_SHA = 'f768cb4e70f0da8a7fe27012d8bfd58c4ae7138f496764f2d25796c2d5f0d5ba'
SCHEME_SHA = '8f4d413fe96f176d6f6ba6f320a4e2d246fff2cebcfe43948ca3bfd85a76ddcc'
APP20_SHA = '1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108'
ARGUMENTS_SHA = 'e649d51898a63e501165f6be15d7d393be6d32f2f36cf88105d72bf985125b4a'
ORIGINAL_CONTROLLER_SHA = '9370af21f7bbac148251b9bc305e36c9846ea3e0ba1a201e56e4f061cf6167fa'
ORIGINAL_CLOSURE_SHA = '91368bebd071548b9378e1d41d09f9e8222146b9af79e42c51005da37f33c8b8'
PRODUCTS = ['HanlinMiniAppsBridge', 'HanlinMiniAppsPicker', 'HanlinPresentationKit', 'HanlinRichUI', 'HanlinChatUI', 'HanlinExternalBridge', 'HanlinExternalBridgeUI', 'HanlinAgentCore', 'HanlinHostContracts', 'HanlinPlatformContracts']
INSTALLATION = None
OVERALL_DEADLINE = None

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def save(name, value):
    with (EV / name).open('x') as stream:
        stream.write(json.dumps(value, indent=2, default=str) + '\n')

def memory_state():
    physical = int(subprocess.check_output(['/usr/sbin/sysctl', '-n', 'hw.memsize'], text=True, timeout=10))
    pressure = int(subprocess.check_output(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'], text=True, timeout=10))
    report = subprocess.check_output(['/usr/bin/memory_pressure', '-Q'], text=True, timeout=10)
    match = re.search(r'System-wide memory free percentage:\s*(\d+)%', report)
    assert match, report
    percent = int(match.group(1))
    return dict(physicalBytes=physical, pressureLevel=pressure, freePercent=percent,
                availableEstimateBytes=physical*percent//100)

def monitor_resources(name):
    memory = memory_state()
    free = shutil.disk_usage('/System/Volumes/Data').free
    sample = dict(at=utc(), freeBytes=free, memory=memory)
    MONITORS.setdefault(name, []).append(sample)
    # Exact original BFT04 in-phase refusal thresholds.
    if memory['pressureLevel'] == 4 or memory['freePercent'] < 10:
        raise RuntimeError('actual critical memory pressure')
    if free < 768*1024**2:
        raise RuntimeError('actual disk pressure below768MiB')

class ProcBSDInfo(ctypes.Structure):
    _fields_ = [(name, ctypes.c_uint32) for name in (
        'flags', 'status', 'xstatus', 'pid', 'ppid', 'uid', 'gid', 'ruid', 'rgid', 'svuid', 'svgid', 'rfu')]
    _fields_ += [('comm', ctypes.c_char * 16), ('name', ctypes.c_char * 32)]
    _fields_ += [(name, ctypes.c_uint32) for name in ('nfiles', 'pgid', 'jobc', 'tdev', 'tpgid')]
    _fields_ += [('nice', ctypes.c_int32), ('start_sec', ctypes.c_uint64), ('start_usec', ctypes.c_uint64)]

def process_identity(pid):
    # Primary public KERN_PROC_PID metadata, also for a setuid own /bin/ps child.
    # Same installed arm64 kinfo_proc648 ABI qualified in public-kinfo-abi-01:
    # pid40, ppid560, pgid564, status36, timeval seconds0/microseconds8.
    # This is not a proc_pidinfo permission fallback or a task-memory read.
    if (sys.platform != 'darwin' or os.uname().machine != 'arm64'
            or sys.byteorder != 'little' or ctypes.sizeof(ctypes.c_void_p) != 8):
        raise RuntimeError('Public process identity ABI requires arm64 macOS')
    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 0:
        raise RuntimeError('Public process identity requires a positive PID')
    libc = ctypes.CDLL('/usr/lib/libSystem.B.dylib', use_errno=True)
    libc.sysctl.argtypes = [ctypes.POINTER(ctypes.c_int), ctypes.c_uint,
                           ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t),
                           ctypes.c_void_p, ctypes.c_size_t]
    libc.sysctl.restype = ctypes.c_int
    mib = (ctypes.c_int * 4)(1, 14, 1, pid)
    value = ctypes.create_string_buffer(648)
    length = ctypes.c_size_t(ctypes.sizeof(value))
    ctypes.set_errno(0)
    result = libc.sysctl(mib, 4, value, ctypes.byref(length), None, 0)
    error = ctypes.get_errno()
    if result != 0:
        if error == errno.ESRCH:
            return None
        raise RuntimeError('Public process identity unavailable: pid=%s errno=%s' % (pid, error))
    if length.value == 0:
        return None
    if length.value != ctypes.sizeof(value):
        raise RuntimeError('Incomplete public process identity: pid=%s bytes=%s' % (pid, length.value))
    raw = value.raw
    scalar = lambda offset, size: int.from_bytes(raw[offset:offset+size], 'little', signed=True)
    actual_pid, ppid, pgid = scalar(40, 4), scalar(560, 4), scalar(564, 4)
    status, seconds, microseconds = scalar(36, 1), scalar(0, 8), scalar(8, 4)
    if (actual_pid != pid or ppid < 0 or pgid <= 0 or status not in {1, 2, 3, 4, 5}
            or seconds <= 0 or not 0 <= microseconds < 1000000):
        raise RuntimeError('Invalid public process identity: pid=%s' % pid)
    return {'pid': actual_pid, 'ppid': ppid, 'pgid': pgid,
            'birth': [seconds, microseconds]}

def own_unreaped_terminal_identity(child):
    """Public BSD arg1 only for this exact still-unreaped Popen child.
    Reuses the accepted actual own-zombie136-byte ABI qualification; it is not
    a foreign permission fallback, live zero sample, or widened signal scope.
    """
    assert isinstance(child, subprocess.Popen) and child.returncode is None
    assert sys.platform == 'darwin' and ctypes.sizeof(ProcBSDInfo) == 136
    lib = ctypes.CDLL('/usr/lib/libproc.dylib', use_errno=True)
    lib.proc_pidinfo.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_uint64,
                                ctypes.c_void_p, ctypes.c_int]
    lib.proc_pidinfo.restype = ctypes.c_int
    value = ProcBSDInfo()
    ctypes.set_errno(0)
    count = lib.proc_pidinfo(child.pid, 3, 1, ctypes.byref(value), ctypes.sizeof(value))
    if count != ctypes.sizeof(value):
        raise RuntimeError('Own terminal identity unavailable: pid=%s bytes=%s errno=%s'
                           % (child.pid, count, ctypes.get_errno()))
    assert value.status == 5 and value.pid == child.pid
    assert value.ppid == os.getpid() and value.pgid == child.pid
    assert value.start_sec > 0 and value.start_usec < 1000000
    return {'pid': int(value.pid), 'ppid': int(value.ppid), 'pgid': int(value.pgid),
            'birth': [int(value.start_sec), int(value.start_usec)],
            'identitySource': 'exact own unreaped terminal child; public BSD3,arg1',
            'terminalStatus': 5}

def same_process(first, second):
    return first is not None and second is not None and all(first[key] == second[key] for key in ('pid', 'pgid', 'birth'))

def group_exists(pgid):
    try:
        os.killpg(pgid, 0)
        return True
    except ProcessLookupError:
        return False

def run_owned(command, cwd, env, timeout=600, identify=process_identity, phase=None):
    phase = phase or PHASE
    started = time.monotonic()
    child, initial, failure = None, None, None
    actions = []
    log = EV / (phase + '.log')
    try:
        with log.open('xb') as stream:
            child = subprocess.Popen(command, cwd=cwd, env=env, stdout=stream,
                                     stderr=subprocess.STDOUT, start_new_session=True)
            initial = identify(child.pid)
            if initial is None and identify is process_identity and child.returncode is None:
                initial = own_unreaped_terminal_identity(child)
            assert initial is not None and initial['pid'] == initial['pgid'] == child.pid and initial['ppid'] == os.getpid()
            save('PROCESS-' + phase + '.json', {'at': utc(), 'phase': phase, 'identity': initial,
                 'runnerPID': os.getpid(), 'command': command, 'timeoutSeconds': timeout})
            while child.poll() is None:
                remaining = timeout - (time.monotonic() - started)
                if remaining <= 0:
                    raise subprocess.TimeoutExpired(command, timeout)
                if phase in ('resolve', 'build-settings', 'build-for-testing'):
                    monitor_resources(phase)
                remaining = timeout - (time.monotonic() - started)
                if remaining <= 0:
                    raise subprocess.TimeoutExpired(command, timeout)
                try:
                    child.wait(timeout=min(10, remaining))
                except subprocess.TimeoutExpired:
                    if time.monotonic() - started >= timeout:
                        raise subprocess.TimeoutExpired(command, timeout)
    except BaseException as error:
        failure = error
    finally:
        if child is not None and child.returncode is None:
            # An unreaped Popen leader remains our child. Only a matching birth/PG
            # permits a group signal; otherwise stop the known leader and leave
            # the wider physical closure explicitly unqualified.
            for sig, grace in [(signal.SIGTERM, 10), (signal.SIGKILL, 10)]:
                try:
                    try:
                        current = identify(child.pid)
                    except BaseException as identity_error:
                        current = None
                        actions.append({'identityReadError': repr(identity_error), 'pid': child.pid})
                    if same_process(initial, current) and current['ppid'] == os.getpid():
                        os.killpg(child.pid, sig)
                        actions.append({'signal': sig.name, 'scope': 'owned-process-group', 'identity': current})
                    else:
                        child.send_signal(sig)
                        actions.append({'signal': sig.name, 'scope': 'unreaped-owned-leader-only', 'groupIdentityUnqualified': True})
                    child.wait(timeout=grace)
                    break
                except ProcessLookupError:
                    try:
                        child.wait(timeout=grace)
                    except subprocess.TimeoutExpired:
                        continue
                    break
                except subprocess.TimeoutExpired:
                    continue
                except BaseException as cleanup_error:
                    actions.append({'cleanupError': repr(cleanup_error), 'signal': sig.name})
                    failure = failure or cleanup_error
        closure = {'at': utc(), 'phase': phase, 'identity': initial,
                   'pid': None if child is None else child.pid,
                   'returncode': None if child is None else child.returncode,
                   'timedOut': isinstance(failure, subprocess.TimeoutExpired),
                   'childReaped': child is not None and child.returncode is not None,
                   'cleanupActions': actions, 'seconds': time.monotonic() - started,
                   'globalPhysicalClosure': 'NOT_CLAIMED; root verifies the host'}
        try:
            closure['ownedGroupStillExists'] = None if child is None else group_exists(child.pid)
            closure['leaderIdentityAfter'] = None if child is None else identify(child.pid)
        except BaseException as closure_error:
            closure['closureError'] = repr(closure_error)
            failure = failure or closure_error
        closure['ownedGroupClosed'] = closure['childReaped'] and closure.get('ownedGroupStillExists') is False
        if log.exists():
            closure['logSHA256'] = sha(log)
        save('OWNED-PHASE-EXIT-' + phase + '.json', closure)
    if failure:
        raise failure
    assert closure['ownedGroupClosed'], 'Owned process group closure was not established'
    return child.returncode, closure

def phase(name, command, timeout=30):
    started = time.monotonic()
    if WHOLE_DEADLINE is not None:
        remaining = WHOLE_DEADLINE - started - 20
        if remaining <= 0:
            raise subprocess.TimeoutExpired(command, 0)
        timeout = min(timeout, remaining)
    command = list(map(str, command))
    record = dict(name=name, command=command, startedAt=utc(), timeoutSeconds=timeout)
    save('RUN-' + name + '.json', record)
    failure = None
    try:
        rc, closure = run_owned(command, SRC, ENV, timeout=timeout, phase=name)
        record.update(exitCode=rc, closure=closure)
        if rc:
            raise RuntimeError(name + ' exited ' + str(rc))
    except BaseException as error:
        failure = error
        record.update(error=repr(error), timedOut=isinstance(error, subprocess.TimeoutExpired))
    finally:
        record.update(finishedAt=utc(), elapsedSeconds=time.monotonic()-started)
        if (EV / (name + '.log')).exists():
            record['logSHA256'] = sha(EV / (name + '.log'))
        PHASES.append(record)
        save('RESULT-' + name + '.json', record)
        if name in MONITORS:
            save('MONITOR-' + name + '.json', dict(samples=MONITORS[name]))
    if failure:
        raise failure
    return (EV / (name + '.log')).read_text(errors='replace')

def exact_tree(root, manifest):
    actual = set()
    if manifest.get('sourcePaths'):
        for rel in manifest['sourcePaths']:
            for path in (root / rel).rglob('*'):
                if path.is_file() or path.is_symlink():
                    actual.add(path.relative_to(root).as_posix())
        assert actual == {item['path'] for item in manifest['files']}, sorted(actual ^ {item['path'] for item in manifest['files']})
    for item in manifest['files']:
        path = root / item['path']
        mode = item['mode']
        if mode == '120000':
            assert path.is_symlink(), str(path)
            raw = os.readlink(path).encode()
        else:
            assert path.is_file() and not path.is_symlink(), str(path)
            raw = path.read_bytes()
            if isinstance(mode, str):
                assert ('100755' if path.stat().st_mode & 0o111 else '100644') == mode, str(path)
            else:
                assert stat.S_IMODE(path.stat().st_mode) == mode, str(path)
        assert hashlib.sha256(raw).hexdigest() == item['sha256'], str(path)


def installation_binding(path, expected_sha):
    """Require the actual returned UI installation, not an unentered proposal."""
    global INSTALLATION
    assert sha(path) == expected_sha
    assert sha(INPUT / 'EXPECTED-SDK-SOURCE.json') == SDK_MANIFEST_SHA
    bound = json.loads(Path(path).read_text())
    ev = SDK_OWNER / 'union-profile-13dc-02'
    assert bound['sourceRevision'] == SOURCE_SHA
    assert Path(bound['resultPath']) == ev / 'RESULT.json'
    assert Path(bound['physicalPath']) == ev / 'PHYSICAL-CLOSURE.json'
    assert sha(bound['resultPath']) == bound['resultSHA256']
    assert sha(bound['physicalPath']) == bound['physicalSHA256']
    result = json.loads(Path(bound['resultPath']).read_text())
    full = json.loads(Path(bound['physicalPath']).read_text())
    assert result['sourceRevision'] == SOURCE_SHA
    assert result['state'] == 'PASS_ORIGINAL_UNION10_INSTALL_CHECK'
    assert result['selectedSourceFiles'] == 736 and result['selectedTargets'] == 15
    assert full['status'] == 'PHYSICALLY_CLOSED_AND_SOURCE_REVERIFIED'
    assert full['resultSHA256'] == bound['resultSHA256']
    assert full['normalOwnLockFree'] is True and full['allOriginalRecordedChildrenClosed'] is True
    profile = full['sourceProfile']
    assert profile['completeSelectedSourceReverified'] is True
    assert profile['SDKRevision'] == SOURCE_SHA and profile['selectedSourceFiles'] == 736
    assert sha(ev / 'CONTROLLER.py') == bound['controllerSHA256'] == full['controllerSHA256'] == INSTALLER_CONTROLLER_SHA
    assert full['adapterSHA256'] == INSTALLER_CLOSER_SHA
    assert result['manifestSHA256'] == MANIFEST_SHA
    assert result['generatedManifestSHA256'] == GRAPH_SHA
    assert sha(SDK_LOCK) == result['lockSHA256'] == SDK_LOCK_SHA
    assert sha(SDK / '.hanlin-sdk/installation.json') == result['receiptSHA256']
    assert sha(ev / 'SELECTED-SOURCE-736.json') == result['selectedSourceSHA256']
    selected = json.loads((ev / 'SELECTED-SOURCE-736.json').read_text())
    expected = json.loads((INPUT / 'EXPECTED-SDK-SOURCE.json').read_text())
    assert selected['revision'] == SOURCE_SHA
    assert selected['sourcePaths'] == expected['sourcePaths']
    assert {r['path']: r for r in selected['records']} == {r['path']: r for r in expected['files']}
    protection = ev / 'SOURCE-PROTECTION.json'
    assert sha(protection) == result['protectionSHA256']
    headers = result['admission']['headerBinding']
    sdk_headers = Path('/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk').resolve(strict=True)
    assert {name: sha(sdk_headers / name) for name in headers} == headers
    INSTALLATION = dict(bindingPath=str(path), bindingSHA256=expected_sha,
                        bound=bound, result=result, full=full)
    return INSTALLATION


def source_snapshot(generated=True):
    """Pure byte/mode checks also reused by the independent physical closer."""
    assert sha(ROOT / 'SOURCE-SNAPSHOT.json') == HOST_MANIFEST_SHA
    assert sha(INPUT / 'EXPECTED-SDK-SOURCE.json') == SDK_MANIFEST_SHA
    h = json.loads((ROOT / 'SOURCE-SNAPSHOT.json').read_text())
    s = json.loads((INPUT / 'EXPECTED-SDK-SOURCE.json').read_text())
    assert h['sourceCommit'] == HOST_SOURCE_SHA and len(h['files']) == 17
    assert s['sourceRevision'] == SOURCE_SHA and s['runtimeSourceRevision'] == RUNTIME_SOURCE_SHA
    assert len(s['files']) == 736 and len(s['sourcePaths']) == 15
    assert {p.relative_to(SRC).as_posix() for p in SRC.rglob('*') if p.is_file() or p.is_symlink()} == {r['path'] for r in h['files']}
    exact_tree(SRC, h)
    exact_tree(SDK, s)
    original = INSTALLATION['result']
    fixed = {
        SDK / 'Package.swift': MANIFEST_SHA,
        SDK / 'docs/agent-sdk/unified-package-manifest.json': GRAPH_SHA,
        SDK / '.hanlin-sdk/installation.json': original['receiptSHA256'],
        SDK_LOCK: original['lockSHA256'],
        INPUT / 'APP20-Package.resolved': APP20_SHA,
        INPUT / 'EXPECTED-ARGUMENTS-ORIGINAL59.json': ARGUMENTS_SHA,
    }
    graph = json.loads((SDK / 'docs/agent-sdk/unified-package-manifest.json').read_text())
    receipt = json.loads((SDK / '.hanlin-sdk/installation.json').read_text())
    sdk_lock = json.loads((SDK_LOCK).read_text())
    assert receipt['state'] == 'installed' and receipt['revision'] == sdk_lock['revision'] == SOURCE_SHA
    assert receipt['products'] == sdk_lock['products'] == PRODUCTS
    assert graph['selectedProducts'] == PRODUCTS and graph['targets'] == 15
    assert receipt['binaryTargets'] == receipt['filesystemPackages'] == receipt['managedNativeTargets'] == []
    assert len(receipt['targetOwners']) == 15 and receipt['sourcePaths'] == s['sourcePaths']
    for rel, expected in graph['inputs'].items():
        assert not Path(rel).is_absolute() and '..' not in Path(rel).parts
        fixed[SDK / rel] = expected
    if ADMISSION and ADMISSION['swiftpmMirrorConfig'] is not None:
        fixed[Path(ADMISSION['swiftpmMirrorConfig'])] = ADMISSION['swiftpmMirrorSHA256']
    protection_path = SDK_OWNER / 'union-profile-13dc-02/SOURCE-PROTECTION.json'
    fixed[protection_path] = original['protectionSHA256']
    protection = json.loads(protection_path.read_text())
    assert protection['sourceRevision'] == SOURCE_SHA
    for row in protection['directories']:
        path = Path(row['path'])
        assert path in {SDK / 'Packages/HanlinPresentationSDK/Sources/HanlinChatUI/CodeFences/Resources',
                        SDK / 'Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI'}
        info = path.lstat()
        assert stat.S_ISDIR(info.st_mode) and not path.is_symlink()
        assert info.st_ino == row['inode'] and info.st_uid == row['uid'] == 501
        assert stat.S_IMODE(info.st_mode) == row['mode']
        assert info.st_flags == row['initialFlags'] | row['addedFlags']
    assert len(protection['directories']) == 2
    inventory = None
    if generated:
        inputs = ROOT / 'native-original59/INPUTS.json'
        inventory = json.loads(inputs.read_text())
        assert inventory['case_inventory']['declarations'] == 36
        assert inventory['case_inventory']['expected_invocations'] == 59
        assert inventory['case_inventory']['whole_suites'] == 5
        assert len(inventory['test_sources']) == 6
        original_rows = {r['path']: r for r in h['files']}
        expected_tests = [r for r in h['files'] if '/Tests/HanlinChatUITests/' in r['path'] or r['path'].endswith('/ComposerNativeUnitHost.swift')]
        assert len(expected_tests) == 6
        assert {r['path']: r['sha256'] for r in inventory['test_sources']} == {r['path']: r['sha256'] for r in expected_tests}
        for row in inventory['test_sources']:
            assert row['target'] == (SCHEME if row['path'].endswith('/ComposerNativeUnitHost.swift') else TARGET)
        bound = inventory['selected_profile']
        assert bound['source_revision'] == SOURCE_SHA and bound['selected_products'] == PRODUCTS
        assert bound['sdk_root'] == str(SDK) and bound['sdk_lock'] == str(SDK_LOCK)
        assert bound['sdk_lock_sha256'] == original['lockSHA256']
        assert bound['installation_receipt_sha256'] == original['receiptSHA256']
        assert bound['generated_manifest_sha256'] == MANIFEST_SHA
        assert bound['generated_graph_metadata_sha256'] == GRAPH_SHA
        assert bound['target_owners'] == receipt['targetOwners'] and bound['source_paths'] == receipt['sourcePaths']
        assert inventory['package_manifest_sha256'] == MANIFEST_SHA
        assert inventory['generated_graph_sha256'] == EXPECTED_PROJECT_SHA
        assert inventory['generated_scheme_sha256'] == SCHEME_SHA
        fixed[PROJECT / 'project.pbxproj'] = EXPECTED_PROJECT_SHA
        fixed[PROJECT / 'xcshareddata/xcschemes' / (SCHEME + '.xcscheme')] = SCHEME_SHA
        fixed[inputs] = sha(inputs)
    for path, expected in fixed.items():
        assert sha(path) == expected, str(path)
    return dict(sourceRevision=SOURCE_SHA, runtimeSourceRevision=RUNTIME_SOURCE_SHA,
                hostSourceCommit=HOST_SOURCE_SHA, hostFiles=17, sdkFiles=736,
                hostSourceManifestSHA256=HOST_MANIFEST_SHA, sdkSourceManifestSHA256=SDK_MANIFEST_SHA,
                metadata={str(p): v for p, v in fixed.items()},
                originalTestDeclarations=36, expectedOriginalInvocations=59,
                generatedHostPresent=generated, currentSourceExact=True)


def verify_source(label):
    snapshot = source_snapshot(generated=PROJECT.exists())
    head = phase('sdk-head-' + label, ['/usr/bin/git', '-C', SDK, 'rev-parse', 'HEAD']).strip()
    assert head == SOURCE_SHA, head
    status = phase('sdk-status-' + label, ['/usr/bin/git', '-C', SDK, 'status',
                    '--porcelain=v1', '--untracked-files=all']).splitlines()
    assert sorted(status) == sorted([' M Package.swift', ' M docs/agent-sdk/unified-package-manifest.json']), status
    save('SOURCE-' + label + '.json', dict(at=utc(), **snapshot))
    return snapshot


def require_returned_phase(mode, attempt, expected_state):
    prior_ev = ROOT / ('original59-' + mode + '-%02d' % attempt)
    result_path, full_path = prior_ev / 'RESULT.json', prior_ev / 'PHYSICAL-CLOSURE.json'
    assert str(full_path) == ADMISSION['sourceCustodyReceipt']
    assert sha(full_path) == ADMISSION['sourceCustodyReceiptSHA256']
    full = json.loads(full_path.read_text())
    prior = json.loads(result_path.read_text())
    assert full['state'] == 'PHYSICALLY_CLOSED' and full['sourceAndProductsReverified'] is True
    assert full['nextPhaseEligible'] is True and full['originalWholeSatisfied'] is True
    assert full['resultSHA256'] == sha(result_path)
    assert full['sourceSHA'] == prior['sourceSHA'] == SOURCE_SHA
    assert prior['hostSourceCommit'] == HOST_SOURCE_SHA and prior['state'] == expected_state
    assert prior['installationBindingSHA256'] == INSTALLATION['bindingSHA256']
    assert full['normalOwnLocksFree'] is True and full['allOriginalRecordedChildrenClosed'] is True
    assert prior['generatedInputSHA256'] == sha(ROOT / 'native-original59/INPUTS.json')
    save(mode.upper() + '-BINDING.json', dict(path=str(result_path), sha256=sha(result_path),
         physicalPath=str(full_path), physicalSHA256=sha(full_path), sourceSHA=SOURCE_SHA))
    return prior


def prepare_original():
    output = ROOT / 'native-original59'
    assert not output.exists() and not output.is_symlink(), 'Original preparation requires fresh output'
    recipe = SRC / PREPARE_REL
    assert sha(recipe) == PREPARE_SHA
    phase('original-prepare', ['/opt/homebrew/bin/python3.12', '-B', recipe,
          '--sdk-root', SDK, '--sdk-lock', SDK_LOCK,
          '--output-dir', output], 40)
    snapshot = verify_source('after')
    # Exact original lock input, copied only after actual original preparation.
    assert not LOCK.exists() and not LOCK.is_symlink()
    LOCK.parent.mkdir(parents=True, exist_ok=True)
    with LOCK.open('xb') as stream:
        stream.write((INPUT / 'APP20-Package.resolved').read_bytes())
    assert sha(LOCK) == APP20_SHA and len(pin_map(LOCK)) == 20
    return dict(state='PREPARED_ORIGINAL_HOST', generatedInputSHA256=sha(output / 'INPUTS.json'),
                generatedProjectSHA256=EXPECTED_PROJECT_SHA, generatedSchemeSHA256=SCHEME_SHA,
                originalLockInputSHA256=APP20_SHA, nativeTests='NOT_RUN')


def product_snapshot(paths):
    """Record actual signed bundle bytes and filesystem metadata; no historic reuse."""
    records = []
    for root in paths:
        root = Path(root)
        assert root.is_dir() and not root.is_symlink()
        for p in [root, *sorted(root.rglob('*'))]:
            s = p.lstat()
            row = dict(path=str(p), mode=stat.S_IMODE(s.st_mode), uid=s.st_uid, gid=s.st_gid,
                       flags=s.st_flags, kind=None)
            if stat.S_ISLNK(s.st_mode):
                row.update(kind='symlink', target=os.readlink(p))
                assert p.resolve(strict=True).is_relative_to(root.resolve(strict=True))
            elif stat.S_ISDIR(s.st_mode):
                row.update(kind='directory')
            elif stat.S_ISREG(s.st_mode):
                row.update(kind='file', bytes=s.st_size, sha256=sha(p))
            else:
                raise RuntimeError('Unexpected signed product kind: ' + str(p))
            records.append(row)
    return records


def stop_requested(signum, frame):
    raise InterruptedError('Original phase cancelled by signal ' + str(signum))


def pin_map(path):
    pins = json.loads(Path(path).read_text())['pins']
    assert len({p['identity'] for p in pins}) == len(pins)
    return {p['identity']:p for p in pins}

def checkout_records(label):
    expected = pin_map(LOCK)
    permitted = pin_map(INPUT/'APP20-Package.resolved')
    assert expected == permitted and len(expected) == 20, 'Actual original20 graph is required before BFT'
    for identity, pin in expected.items():
        assert pin == permitted[identity], (identity, pin, permitted[identity])
    workspace = Path(PLAN['sources'])/'workspace-state.json'
    deps = json.loads(workspace.read_text())['object']['dependencies']
    records = []
    for dep in deps:
        if dep['state']['name'] != 'sourceControlCheckout':
            continue
        identity = dep['packageRef']['identity']
        assert identity in expected, identity
        path = Path(PLAN['sources'])/'checkouts'/dep['subpath']
        revision = phase('checkout-'+label+'-'+identity, ['git','-C',path,'rev-parse','HEAD']).strip()
        dirty = phase('checkout-status-'+label+'-'+identity, ['git','-C',path,'status','--porcelain=v1','--untracked-files=all']).splitlines()
        assert revision == expected[identity]['state']['revision'] and not dirty, (identity,revision,dirty)
        records.append(dict(identity=identity,path=str(path),revision=revision,clean=True))
    # Actual resolver graph is authoritative; no inherited frozen6b20 count.
    assert len(records) == len(expected) and {r['identity'] for r in records} == set(expected)
    save('CHECKOUTS-'+label+'.json', dict(lockSHA256=sha(LOCK), pins=expected, records=records,
         originalApp20ComparisonSHA256=sha(INPUT/'APP20-Package.resolved'),
         workspaceStateSHA256=sha(workspace)))
    return records

def managed_args(mode):
    return ['/Users/m1/.local/bin/mac-storage',mode,'--workspace',str(ROOT),
            '--project','HanlinPresentationSDK','--profile',PROFILE,'--dependency-file',str(LOCK)]

def wrapper():
    return managed_args('build') + ['--need-gib',str(ADMISSION['ownNewGiB']),
            '--margin-gib',str(ADMISSION['osDiskGiB']+ADMISSION['peerNewGiB']),'--']

def admission(path, expected_sha, mode):
    global ADMISSION
    assert sha(path) == expected_sha
    value = json.loads(Path(path).read_text())
    now = time.time()
    assert value['phase'] == mode and value['agent'] == 'agent-12ad56289a0a4cf98defcf62e1a38c4e'
    assert value['createdAtUnix'] <= now <= value['startByUnix'] <= value['createdAtUnix']+120
    assert value['osRAMGiB'] >= 2.5 and value['osDiskGiB'] >= 2
    assert value['ownRAMGiB'] >= {'prepare':0.25,'resolve':0.75,'build':4}[mode]
    assert value['ownNewGiB'] >= {'prepare':0.125,'resolve':0.5,'build':2.5}[mode]
    assert isinstance(value['forecastBasis'],str) and value['forecastBasis'].strip()
    assert value['peerRAMGiB'] >= 0.5 and value['peerNewGiB'] >= 0.5, 'Retain original ordinary metadata allowance in the actual peer join'
    if mode == 'prepare':
        assert value['osDiskGiB'] >= 4
    for key in ['peerRAMGiB','peerNewGiB']:
        assert value[key] >= 0
    assert sha(value['sourceCustodyReceipt']) == value['sourceCustodyReceiptSHA256']
    if value['swiftpmMirrorConfig'] is not None:
        assert sha(value['swiftpmMirrorConfig']) == value['swiftpmMirrorSHA256']
        ENV['SWIFTPM_MIRROR_CONFIG'] = value['swiftpmMirrorConfig']
    else:
        assert value['swiftpmMirrorSHA256'] is None
        ENV.pop('SWIFTPM_MIRROR_CONFIG', None)
    peers = value['joinedPeerRoots']
    roots = set()
    for peer in peers:
        assert same_process(peer['identity'], process_identity(peer['identity']['pid'])), peer
        roots.add(peer['identity']['pid'])
    raw = phase('admission-process-census', ['/bin/ps','-axo','pid=,ppid=,pgid=,comm='], 10)
    rows = {}
    for line in raw.splitlines():
        parts = line.strip().split(None, 3)
        if len(parts) == 4:
            pid, ppid, pgid = map(int, parts[:3])
            rows[pid] = dict(pid=pid,ppid=ppid,pgid=pgid,executable=parts[3])
    unknown = []
    for pid, row in rows.items():
        if Path(row['executable']).name not in {'xcodebuild','swift-test','swift-frontend','clang','xctest'}:
            continue
        seen = set()
        current = pid
        while current in rows and current not in seen and current not in roots:
            seen.add(current)
            current = rows[current]['ppid']
        if current not in roots:
            unknown.append(row)
    assert not unknown, unknown
    mem = memory_state()
    free = shutil.disk_usage('/System/Volumes/Data').free
    required_ram = int((value['ownRAMGiB']+value['peerRAMGiB']+value['osRAMGiB'])*GIB)
    required_disk = int((value['ownNewGiB']+value['peerNewGiB']+value['osDiskGiB'])*GIB)
    if mode == 'prepare':
        required_ram=max(required_ram,6*GIB)
        required_disk=max(required_disk,6*GIB)
    assert mem['pressureLevel'] != 4 and mem['availableEstimateBytes'] >= required_ram, (mem,required_ram)
    assert free >= required_disk, (free,required_disk)
    ADMISSION = value
    save('RESOURCE-ADMISSION.json', dict(at=utc(), inputSHA256=expected_sha, joined=value,
         actualFreeBytes=free, memory=mem, aggregateDiskBytes=required_disk, aggregateRAMBytes=required_ram,
         actualUnjoinedHeavyProcesses=unknown))

def original_settings(text):
    candidates = []
    decoder = json.JSONDecoder()
    for i, char in enumerate(text):
        if char != '[':
            continue
        try:
            value, _ = decoder.raw_decode(text[i:])
        except json.JSONDecodeError:
            continue
        if isinstance(value,list) and value and all(isinstance(x,dict) and 'buildSettings' in x for x in value):
            candidates.append(value)
    assert len(candidates) == 1, len(candidates)
    return candidates[0]

def build_original():
    # BFT creates only its own shutdown destination; no boot or native test.
    current = json.loads(phase('simulator-inventory',['/usr/bin/xcrun','simctl','list','--json'],60))
    runtime = [r for r in current['runtimes'] if r['identifier']=='com.apple.CoreSimulator.SimRuntime.iOS-27-0' and r['isAvailable']]
    device = [r for r in current['devicetypes'] if r['name']=='iPhone 18 Pro']
    assert len(runtime) == len(device) == 1
    name = 'Notebook-Hanlin-Reviewed13dc-5d1c1ec6-'+EV.name
    assert not any(r['name']==name for group in current['devices'].values() for r in group)
    identifier = phase('create-simulator',['/usr/bin/xcrun','simctl','create',name,device[0]['identifier'],runtime[0]['identifier']],60).strip()
    assert re.fullmatch(r'[A-F0-9-]{36}',identifier), identifier
    save('SIMULATOR-OWNERSHIP.json',dict(at=utc(),name=name,udid=identifier,runtime=runtime[0],
         creation='own original simctl create; no boot',owner='agent-12ad56289a0a4cf98defcf62e1a38c4e'))
    common = ['-project',PROJECT,'-scheme',SCHEME,'-configuration','Debug',
              '-destination','platform=iOS Simulator,id='+identifier,'-skipPackageUpdates',
              '-disableAutomaticPackageResolution','-onlyUsePackageVersionsFromResolvedFile',
              '-jobs','2','ARCHS=arm64','ONLY_ACTIVE_ARCH=YES']
    before_lock = sha(LOCK)
    checkout_records('before')
    save('A2UI-GENERATOR-APPLICABILITY.json', dict(status='NOT_APPLICABLE',
         reason='Original selectedunion10 Package8e7 has no A2UI dependency; no source/code generator runs in this phase.'))
    settings = original_settings(phase('build-settings',wrapper()+common+['-showBuildSettings','-json','test'],240))
    by = {x['target']:x['buildSettings'] for x in settings}
    assert set(by)=={SCHEME,TARGET}
    for name, s in by.items():
        assert s['ARCHS']=='arm64' and s['ONLY_ACTIVE_ARCH']=='YES'
        assert s['IPHONEOS_DEPLOYMENT_TARGET']=='27.0' and s['SWIFT_VERSION']=='6.0'
        assert s['CODE_SIGN_STYLE']=='Automatic' and s['CODE_SIGNING_ALLOWED']=='YES'
    app = Path(by[SCHEME]['TARGET_BUILD_DIR'])/by[SCHEME]['FULL_PRODUCT_NAME']
    test = Path(by[TARGET]['TARGET_BUILD_DIR'])/by[TARGET]['FULL_PRODUCT_NAME']
    assert by[TARGET]['TEST_HOST']==str(app/SCHEME) and by[TARGET]['BUNDLE_LOADER']==by[TARGET]['TEST_HOST']
    save('BUILD-SETTINGS.json',settings)
    phase('build-for-testing',wrapper()+common+['-resultBundlePath',EV/'Build.xcresult',
          '-showBuildTimingSummary','-only-testing:'+TARGET,'build-for-testing'],900)
    assert sha(LOCK)==before_lock
    verify_source('after')
    checkout_records('after')
    signatures=[]
    for index,path in enumerate([app,test]):
        assert path.exists()
        for name,args in [('display',['-dvvv']),('verify',['--verify','--strict','--verbose=3'])]:
            result=phase('codesign-'+str(index)+'-'+name,['/usr/bin/codesign']+args+[path],30)
            signatures.append(dict(path=str(path),mode=name,exitCode=0,output=result))
    save('SIGNATURES.json',dict(records=signatures,productionSigningUnchanged=True))
    derived=Path(PLAN['derived'])
    descriptors=list((derived/'Build/Products').glob(SCHEME+'*.xctestrun'))
    assert len(descriptors)==1,[str(p) for p in descriptors]
    descriptor=descriptors[0]
    raw=descriptor.read_bytes()
    (EV/'GENERATED.xctestrun').write_bytes(raw)
    save('DESCRIPTOR.json',dict(path=str(descriptor),sha256=sha(descriptor),bytes=len(raw),contents=plistlib.loads(raw),unchanged=True))
    products=[]
    for path in [app/'Info.plist',app/SCHEME,test/'Info.plist',test/TARGET]:
        assert path.is_file()
        products.append(dict(path=str(path),bytes=path.stat().st_size,sha256=sha(path)))
    save('PRODUCTS.json',dict(app=str(app),testBundle=str(test),files=products))
    return dict(state='BUILT_FOR_TESTING',nativeTests='NOT_RUN',products=products,
                descriptorSHA256=sha(descriptor),simulator=identifier,signatures='PASS')

def main():
    global EV, PHASE, PLAN, WHOLE_DEADLINE, OVERALL_DEADLINE, INSTALLATION
    parser=argparse.ArgumentParser()
    parser.add_argument('phase',choices=['prepare','resolve','build'])
    parser.add_argument('--attempt',type=int,required=True)
    parser.add_argument('--preparation-attempt',type=int,default=1)
    parser.add_argument('--resolver-attempt',type=int,default=1)
    parser.add_argument('--admission',type=Path,required=True)
    parser.add_argument('--admission-sha256',required=True)
    parser.add_argument('--installation-binding',type=Path,required=True)
    parser.add_argument('--installation-binding-sha256',required=True)
    parser.add_argument('--gui-label',required=True)
    args=parser.parse_args()
    assert args.attempt>0 and args.preparation_attempt>0 and args.resolver_attempt>0
    PHASE=args.phase
    EV=ROOT/('original59-'+args.phase+'-%02d'%args.attempt)
    EV.mkdir(exist_ok=False)
    (EV/'CONTROLLER.py').write_bytes(Path(__file__).read_bytes())
    started=time.monotonic()
    whole_seconds={'prepare':60,'resolve':360,'build':1440}[PHASE]
    OVERALL_DEADLINE=time.time()+whole_seconds
    # The original phase limits remain ceilings. Reserve the same allocation's
    # final30s for independent closure, in addition to phase()'s original20s cleanup.
    WHOLE_DEADLINE=started+whole_seconds-30
    result=dict(startedAt=utc(),phase=PHASE,sourceSHA=SOURCE_SHA,hostSourceCommit=HOST_SOURCE_SHA,
                state='PREPARING',controllerPID=os.getpid(),controllerSHA256=sha(Path(__file__)),
                maintainedOriginalControllerSHA256=ORIGINAL_CONTROLLER_SHA,
                actualClosureProtocolSHA256=ORIGINAL_CLOSURE_SHA,
                exact65728ExecutedControllerIdentity='NOT_RECOVERED; explicitly nonidentical continuation',
                nativeTests='NOT_RUN',expectedNativeInvocations=59,declaredMethods=36,
                wholeDeadlineSeconds=whole_seconds,wholeDeadlineUnix=OVERALL_DEADLINE,
                physicalClosureReserveSeconds=30,installationBindingSHA256=args.installation_binding_sha256)
    locks=[]
    try:
        assert sys.platform=='darwin' and os.getuid()==501 and sys.version_info>=(3,10)
        assert ROOT.is_dir() and not ROOT.is_symlink()
        assert os.uname().nodename=='b9c3396a-d75c-4700-870e-9cb7387c97ae'
        signal.signal(signal.SIGTERM,stop_requested)
        signal.signal(signal.SIGINT,stop_requested)
        signal.signal(signal.SIGALRM,stop_requested)
        signal.setitimer(signal.ITIMER_REAL,max(.001,WHOLE_DEADLINE-time.monotonic()-20))
        identity=process_identity(os.getpid())
        assert identity is not None and identity['pid']==identity['pgid']==os.getpid()
        save('CONTROLLER-IDENTITY.json',identity)
        assert re.fullmatch(r'com\.notebook\.qa\.1e6\.original13dc-(prepare|resolve|build)-[a-z0-9-]+',args.gui_label)
        assert args.gui_label.startswith('com.notebook.qa.1e6.original13dc-'+PHASE+'-')
        gui_name=args.gui_label.removeprefix('com.notebook.qa.1e6.')
        gui_plist=ROOT/'control/GUI'/(gui_name+'.plist')
        gui=plistlib.loads(gui_plist.read_bytes())
        assert gui['Label']==args.gui_label and gui['RunAtLoad'] is True and not gui.get('KeepAlive',False)
        assert gui['ProgramArguments']==['/opt/homebrew/bin/python3.12','-B',str(Path(__file__)),*sys.argv[1:]]
        save('GUI-BINDING.json',dict(label=args.gui_label,plist=str(gui_plist),plistSHA256=sha(gui_plist),
             domain='gui/501',programArguments=gui['ProgramArguments']))
        for path,mode in [(ROOT/'operation.lock',fcntl.LOCK_EX),(SDK_OWNER/'operation.lock',fcntl.LOCK_SH)]:
            # Host lock may be created for this fresh owned workspace; SDK lock
            # must already belong to the genuinely returned installer.
            assert path.parent.is_dir() and not path.is_symlink()
            if path.parent==SDK_OWNER:
                assert path.is_file()
            f=path.open('a');fcntl.flock(f,mode|fcntl.LOCK_NB);locks.append(f)
        manager=phase('launch-manager',['/bin/launchctl','managername']).strip()
        manageruid=phase('launch-manager-uid',['/bin/launchctl','manageruid']).strip()
        assert manager=='Aqua' and manageruid=='501'
        admission(args.admission,args.admission_sha256,PHASE)
        installation_binding(args.installation_binding,args.installation_binding_sha256)
        save('INSTALLATION-BINDING.json',INSTALLATION)
        verify_source('before')
        if PHASE=='prepare':
            result.update(prepare_original())
        else:
            version=phase('xcode-version',['/usr/bin/xcodebuild','-version'])
            assert version.strip()=='Xcode 27.0\nBuild version 27A266a',version
            before=sha(LOCK)
            assert pin_map(LOCK)==pin_map(INPUT/'APP20-Package.resolved') and len(pin_map(LOCK))==20
            PLAN=json.loads(phase('managed-plan',managed_args('plan')))
            assert PLAN['workspace']==str(ROOT) and PLAN['profile']==PROFILE
            save('MANAGED-PLAN.json',PLAN)
            if PHASE=='resolve':
                require_returned_phase('prepare',args.preparation_attempt,'PREPARED_ORIGINAL_HOST')
                phase('resolve',wrapper()+['-resolvePackageDependencies','-project',PROJECT,'-scheme',SCHEME,
                      '-onlyUsePackageVersionsFromResolvedFile','-skipPackageUpdates','-jobs','2'],240)
                records=checkout_records('resolved')
                verify_source('after')
                result.update(state='RESOLVED',inputLockSHA256=before,resolvedLockSHA256=sha(LOCK),
                              originalLockBytesUnchanged=before==sha(LOCK),resolvedDependencies=len(records),
                              workspaceStateSHA256=sha(Path(PLAN['sources'])/'workspace-state.json'),
                              generatedInputSHA256=sha(ROOT/'native-original59/INPUTS.json'))
            else:
                prior=require_returned_phase('resolve',args.resolver_attempt,'RESOLVED')
                assert prior['resolvedLockSHA256']==sha(LOCK) and prior['resolvedDependencies']==20
                assert prior['workspaceStateSHA256']==sha(Path(PLAN['sources'])/'workspace-state.json')
                prior_plan=json.loads((ROOT/('original59-resolve-%02d'%args.resolver_attempt)/'MANAGED-PLAN.json').read_text())
                assert all(prior_plan[k]==PLAN[k] for k in ('workspace','profile','job_key','package_key','derived','sources','packages'))
                assert ADMISSION['resolvedInputs']['resultSHA256']==sha(ROOT/('original59-resolve-%02d'%args.resolver_attempt)/'RESULT.json')
                assert ADMISSION['resolvedInputs']['newResolveRequired'] is False
                result.update(build_original())
                products=json.loads((EV/'PRODUCTS.json').read_text())
                signed=product_snapshot([products['app'],products['testBundle']])
                save('SIGNED-PRODUCTS-BEFORE-RETURN.json',dict(records=signed,
                     contract='kind, mode, uid, gid, Darwin flags, bytes/hash or symlink target; no xattr/ACL portability claim'))
                result.update(signedProductsMetadataSHA256=sha(EV/'SIGNED-PRODUCTS-BEFORE-RETURN.json'),
                              resolvedLockSHA256=sha(LOCK),resolvedDependencies=20,
                              workspaceStateSHA256=sha(Path(PLAN['sources'])/'workspace-state.json'),
                              generatedInputSHA256=sha(ROOT/'native-original59/INPUTS.json'))
        assert time.monotonic()<=WHOLE_DEADLINE
    except BaseException as error:
        result.update(state='FAIL',error=repr(error),traceback=traceback.format_exc())
    finally:
        signal.setitimer(signal.ITIMER_REAL,0)
        result.update(finishedAt=utc(),elapsedSeconds=time.monotonic()-started,phases=PHASES,
                      physicalClosure='Independent physical closer and its provider terminal still required.')
        save('RESULT.json',result)
        for f in reversed(locks):
            f.close()
        print(json.dumps(result,default=str),flush=True)
    return 0 if result['state'] in ['PREPARED_ORIGINAL_HOST','RESOLVED','BUILT_FOR_TESTING'] else 1


if __name__=='__main__':
    raise SystemExit(main())
