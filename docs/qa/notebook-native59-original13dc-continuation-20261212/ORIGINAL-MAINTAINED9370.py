#!/usr/bin/env python3
"""Original selectedb318 union10 resolver/BFT; phases are separately admitted.
No native test execution, SDK generation, source copying or automatic phase chain.
BFT commands/settings/signatures derive from actual original BFT04/evidence03.
Process custody derives from accepted original Notebook UIKit2 run_owned.
"""
from pathlib import Path
import argparse, ctypes, datetime, errno, fcntl, hashlib, json, os, plistlib
import re, shutil, signal, stat, subprocess, sys, time, traceback

ROOT = Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6')
SRC = ROOT / 'source'
SDK = Path('/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6/Vendor/HanlinSDK')
SDK_OWNER = SDK.parent.parent
PROJECT = ROOT / 'native-original59/HanlinReviewedMediaPolicyNativeHost.xcodeproj'
LOCK = PROJECT / 'project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
INPUT = ROOT / 'inputs'
SCHEME = 'HanlinReviewedMediaPolicyNativeHost'
TARGET = 'HanlinReviewedMediaPolicyNativeTests'
SOURCE_SHA = 'b3184a0beeb9af105ab4f574cb175165d9bf9e92'
PROFILE = 'notebook-reviewedb318-union10-27.0-5d1c1ec6'
ENV = dict(os.environ, DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer',
           GIT_OPTIONAL_LOCKS='0', GIT_NO_LAZY_FETCH='1')
ENV.pop('SWIFTPM_MIRROR_CONFIG', None)
GIB = 1024**3
EV = None
PHASE = None
MONITORS = {}
PHASES = []
PLAN = None
ADMISSION = None
WHOLE_DEADLINE = None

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

def verify_source(label):
    host_manifest = ROOT / 'SOURCE-SNAPSHOT.json'
    sdk_manifest = INPUT / 'EXPECTED-SDK-SOURCE.json'
    assert sha(host_manifest) == '04d2579c23ffdf778ec6fee58cdc9aaff6f3deb0e99c2b30d257a8539ef423ef'
    assert sha(sdk_manifest) == 'e2c3fce2bb8a66abe7b496ff1074c2f3e7cb3172ea76eaba94a90fa6e44f3c5a'
    h = json.loads(host_manifest.read_text())
    s = json.loads(sdk_manifest.read_text())
    assert h['sourceCommit'] == '921dac6edadd26913cb4118e255c68b7b6ef007a'
    assert s['sourceRevision'] == SOURCE_SHA and len(s['files']) == 736
    exact_tree(SRC, h)
    exact_tree(SDK, s)
    fixed = {
        ROOT/'native-original59/INPUTS.json': '828fe44d9f8b3099586eb37a8b33ddd29ca7c1bf8fde06ab18d50d8fd7cdc579',
        PROJECT/'project.pbxproj': '9a0c2d676fe3b683505158fcab95cd5a774f19fc750f7b560302e1d665d45e3c',
        PROJECT/'xcshareddata/xcschemes'/ (SCHEME+'.xcscheme'): '8f4d413fe96f176d6f6ba6f320a4e2d246fff2cebcfe43948ca3bfd85a76ddcc',
        SDK/'Package.swift': '8e7b2c94dd8d4a32baaba1148bc570f028fffe23a2c866d6eba7fa97b3d6bc52',
        SDK/'docs/agent-sdk/unified-package-manifest.json': '927bedfe188e7b74e41c5ac348dbde584f477c77b58f103d32fc7d33bf7bc64f',
        SDK/'.hanlin-sdk/installation.json': 'bcbcd0a26a7acf2a65e1c9df90a853ae3f18b05b3ead7ace5e23b5e60d2fcd99',
        SDK_OWNER/'HanlinSDK.lock.json': '407178ca68c7afaec62d505ce52cdcc0ccad8264ddf3be9fd041f99654d40725',
        INPUT/'APP20-Package.resolved': '1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108',
    }
    if ADMISSION['swiftpmMirrorConfig'] is not None:
        fixed[Path(ADMISSION['swiftpmMirrorConfig'])] = ADMISSION['swiftpmMirrorSHA256']
    for path, expected in fixed.items():
        assert sha(path) == expected, str(path)
    head = phase('sdk-head-'+label, ['git','-C',SDK,'rev-parse','HEAD']).strip()
    assert head == SOURCE_SHA, head
    status = phase('sdk-status-'+label, ['git','-C',SDK,'status','--porcelain=v1','--untracked-files=all']).splitlines()
    assert sorted(status) == sorted([' M Package.swift',' M docs/agent-sdk/unified-package-manifest.json']), status
    inventory = json.loads((ROOT/'native-original59/INPUTS.json').read_text())
    assert inventory['case_inventory']['declarations'] == 36 and inventory['case_inventory']['expected_invocations'] == 59
    assert len(inventory['test_sources']) == 6
    save('SOURCE-'+label+'.json', dict(at=utc(), sourceRevision=SOURCE_SHA, hostFiles=len(h['files']),
         sdkFiles=len(s['files']), metadata={str(p):v for p,v in fixed.items()}, originalTestDeclarations=36,
         expectedOriginalInvocations=59, currentSourceExact=True))

def pin_map(path):
    pins = json.loads(Path(path).read_text())['pins']
    assert len({p['identity'] for p in pins}) == len(pins)
    return {p['identity']:p for p in pins}

def checkout_records(label):
    expected = pin_map(LOCK)
    permitted = pin_map(INPUT/'APP20-Package.resolved')
    assert expected and set(expected) <= set(permitted)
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
         originalApp20ComparisonSHA256=sha(INPUT/'APP20-Package.resolved')))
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
    assert value['phase'] == mode and value['agent'] == 'agent-be124d18093f4c47ba0bcb1781de807a'
    assert value['createdAtUnix'] <= now <= value['startByUnix'] <= value['createdAtUnix']+120
    assert value['osRAMGiB'] >= 2.5 and value['osDiskGiB'] >= 2
    assert value['ownRAMGiB'] >= (0.75 if mode == 'resolve' else 4)
    assert value['ownNewGiB'] >= (0.5 if mode == 'resolve' else 2)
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
    name = 'Notebook-Hanlin-Reviewedb318-5d1c1ec6-'+EV.name
    assert not any(r['name']==name for group in current['devices'].values() for r in group)
    identifier = phase('create-simulator',['/usr/bin/xcrun','simctl','create',name,device[0]['identifier'],runtime[0]['identifier']],60).strip()
    assert re.fullmatch(r'[A-F0-9-]{36}',identifier), identifier
    save('SIMULATOR-OWNERSHIP.json',dict(at=utc(),name=name,udid=identifier,runtime=runtime[0],
         creation='own original simctl create; no boot',owner='agent-be124d18093f4c47ba0bcb1781de807a'))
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
    global EV, PHASE, PLAN, WHOLE_DEADLINE
    parser=argparse.ArgumentParser()
    parser.add_argument('phase',choices=['resolve','build'])
    parser.add_argument('--attempt',type=int,required=True)
    parser.add_argument('--resolver-attempt',type=int,default=1)
    parser.add_argument('--admission',type=Path,required=True)
    parser.add_argument('--admission-sha256',required=True)
    args=parser.parse_args()
    assert args.attempt>0
    PHASE=args.phase
    EV=ROOT/('original59-'+args.phase+'-%02d'%args.attempt)
    EV.mkdir(exist_ok=False)
    started=time.monotonic()
    whole_seconds = 360 if PHASE=='resolve' else 1440
    WHOLE_DEADLINE = started + whole_seconds
    result=dict(startedAt=utc(),phase=PHASE,sourceSHA=SOURCE_SHA,state='PREPARING',
                nativeTests='NOT_RUN',expectedNativeInvocations=59,declaredMethods=36,
                wholeDeadlineSeconds=whole_seconds)
    locks=[]
    try:
        assert sys.platform=='darwin' and os.getuid()==501
        for path,mode in [(ROOT/'operation.lock',fcntl.LOCK_EX),(SDK_OWNER/'operation.lock',fcntl.LOCK_SH)]:
            f=path.open('a');fcntl.flock(f,mode|fcntl.LOCK_NB);locks.append(f)
        manager=phase('launch-manager',['/bin/launchctl','managername']).strip()
        manageruid=phase('launch-manager-uid',['/bin/launchctl','manageruid']).strip()
        assert manager=='Aqua' and manageruid=='501'
        admission(args.admission,args.admission_sha256,PHASE)
        verify_source('before')
        version=phase('xcode-version',['/usr/bin/xcodebuild','-version'])
        assert version.strip()=='Xcode 27.0\nBuild version 27A266a',version
        before=sha(LOCK)
        assert pin_map(LOCK)==pin_map(INPUT/'APP20-Package.resolved') if PHASE=='resolve' else True
        PLAN=json.loads(phase('managed-plan',managed_args('plan')))
        assert PLAN['workspace']==str(ROOT) and PLAN['profile']==PROFILE
        save('MANAGED-PLAN.json',PLAN)
        if PHASE=='resolve':
            phase('resolve',wrapper()+['-resolvePackageDependencies','-project',PROJECT,'-scheme',SCHEME,
                  '-onlyUsePackageVersionsFromResolvedFile','-skipPackageUpdates','-jobs','2'],240)
            # Exact original pin records only. A legitimate pruned graph remains
            # explicit; no invented graph count or retagging of historical lock.
            records=checkout_records('resolved')
            verify_source('after')
            result.update(state='RESOLVED',inputLockSHA256=before,resolvedLockSHA256=sha(LOCK),
                          originalLockBytesUnchanged=before==sha(LOCK),resolvedDependencies=len(records))
        else:
            prior_path=ROOT/('original59-resolve-%02d'%args.resolver_attempt)/'RESULT.json'
            prior=json.loads(prior_path.read_text())
            assert prior['state']=='RESOLVED' and prior['sourceSHA']==SOURCE_SHA
            assert prior['resolvedLockSHA256']==sha(LOCK)
            save('RESOLVER-BINDING.json',dict(path=str(prior_path),sha256=sha(prior_path),
                 lockSHA256=sha(LOCK),sourceSHA=SOURCE_SHA))
            result.update(build_original())
    except BaseException as error:
        result.update(state='FAIL',error=repr(error),traceback=traceback.format_exc())
    finally:
        result.update(finishedAt=utc(),elapsedSeconds=time.monotonic()-started,phases=PHASES,
                      physicalClosure='Independent root verification still required; no global closure inferred.')
        save('RESULT.json',result)
        for f in reversed(locks):
            f.close()
        print(json.dumps(result,default=str),flush=True)
    return 0 if result['state'] in ['RESOLVED','BUILT_FOR_TESTING'] else 1

if __name__=='__main__':
    raise SystemExit(main())
