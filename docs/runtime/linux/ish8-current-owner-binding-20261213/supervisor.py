# HANLIN_ISH_NATIVE_SUPERVISOR_V1_BEGIN
import time
ENTRY_STARTED = time.monotonic()
import datetime, hashlib, importlib, json, math, os, pathlib, plistlib, re, select, shutil, signal, stat, subprocess, sys, threading

CONTROL = pathlib.Path('/Users/m1/builds/hanlin-matan-ish-native-control-37f1ec24-r1')
NATIVE = pathlib.Path('/Users/m1/builds/hanlin-linux-ish-cli-exit-37f1ec24-r1')
BASELINE = pathlib.Path('/Users/m1/builds/hanlin-linux-ish-comparator-ff770f81')
EXECUTED = pathlib.Path(__file__).absolute()
HOST = ('host_a7a5c99a2800101b', 'b9c3396a-d75c-4700-870e-9cb7387c97ae')
PARENT = 'agent-f4bcc40c29a04d2999c95cd08307291b'
MAX_RSS, MAX_DISK = 536870912, 1073741824
WHOLE, WORK = 600.0, 540.0
DEADLINE, WORK_DEADLINE = ENTRY_STARTED + WHOLE, ENTRY_STARTED + WORK
EXPECTED_FILES = {'source/Scripts/Runtime/linux-poc/candidate_identity.py': {'bytes': 11363, 'sha256': '5927ca0d8a0efb3d3b7d63960d2f1a4388aa45fff95463c5ec4fd6421959d3d6'}, 'source/Scripts/Runtime/linux-poc/rehearsal_driver.py': {'bytes': 18624, 'sha256': 'c0d0231b3354164bfb489184c6661a96a8096e492dfc0c360dcf75471ac15cea'}, 'source/Scripts/Runtime/linux-poc/run_poc.py': {'bytes': 25117, 'sha256': 'f31902c6a899044a44b84ca577600c4d165985c1ca5756f29ff74ead34bb1935'}, 'source/Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py': {'bytes': 48873, 'sha256': '595b6595a51e4d26a0a17be64be2f2addfd99b90ad7051f60f6a19125ed5955f'}, 'source/Scripts/Runtime/linux-poc/test_vmm.py': {'bytes': 48846, 'sha256': '2c9564cc4179c5f9c25859b69c58db5d463bf898b1f61eacb8b9b04367fd6e66'}, 'source/Scripts/Runtime/linux-poc/vmm_driver.py': {'bytes': 48665, 'sha256': '91e331310e850cfc8be3a8859f37af8fb52aa135962c25b3b7480937bc697a03'}, 'native-entry.bound.py': {'bytes': 40443, 'sha256': 'bff7b11b0b9599497f1885e93fb75f6386989beee32da3b9f4abb744a60661d7'}, 'native-request.json': {'bytes': 13818, 'sha256': '8a6aa7318d163a4e5ebd3a10ef3569211740575002de8b4583a1e75191556f56'}}
EXPECTED_BASELINE = {'source/kernel/exit.c': 'a87357de094a48c1fe224636af171323f34dfa9c1e6b839510aa2722f2c1f0af', 'source/main.c': '36ab63d2c5df304a5b6844190efae90c0af5513177195f460d21866a7abc1bc9', 'build/ish': 'da53beee44c9aee9d7de8ff7ccb7caa2da4d05f1644bef30bfbd7b16c3822fa0', 'build/tools/fakefsify': 'c3b10bd4e3943d0ab4a2e7f7256e6b74b6792aed5ca6dd07e3361aa54cd22eb9', 'build/vdso/arm64/libvdso.so.elf': 'd13f98fd1f7c143b6f26c04cd205103b4fe7f4e7356b610c795d04985974613c', 'downloads/alpine-minirootfs-3.25.0-aarch64.tar.gz': 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672', 'tools/bin/ninja': '3cb5650ea4621c9420a411ce812c58f39010c119fb25df6f0a168bbffb08be72', 'tools/lib/libarchive.13.dylib': 'a6b16f7d0ce223b267fb97f288425dacdd8ef67ee73fd47e3fb55f1e7f424d1e', 'tools/lib/pkgconfig/sqlite3.pc': '0566c3775783c30f534d4284776e664934d7b47b75bcb3c22342ec99fa17a4a7', '/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/include/sqlite3.h': '08e576e228c73762fe31d6db3aa9fb445be8a4cd7ad9ba7d872c3df984bdcdaa'}
EXPECTED_CANDIDATE = {'kernel/exit.c': '9d612b1984c24df0e997b996a6b00a167858dd0ad067a305cc21b62676702f86', 'main.c': 'e146df32b53208a2fd8ce6fc311de1e09ba8ea9d9bf2d13bde7cca47a58f72d9'}
EXPECTED_CASES = {'rootfs-import': 0, 'guest-identity': 0, 'guest-exit-error': 7,
                  'ish-direct-exit-1': 1, 'ish-direct-exit-7': 7, 'ish-direct-exit-42': 42,
                  'ish-direct-bin-false': 1, 'ish-guest-child-status': 0}
CONTROL_CREATED = False
RUN_RECORD = None
STOP = threading.Event()


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def remaining(deadline, cap=None):
    value = deadline - time.monotonic()
    if value <= 0:
        raise TimeoutError('owned phase deadline exhausted')
    return min(value, cap) if cap is not None else value


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':')).encode('utf-8')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def regular(path, deadline, maximum=4 * 1024**2):
    remaining(deadline)
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and info.st_size <= maximum,
            'Expected bounded regular file: ' + str(path))
    with path.open('rb') as stream:
        value = stream.read(maximum + 1)
    remaining(deadline)
    require(len(value) <= maximum, 'File exceeded read bound: ' + str(path))
    return value


def ninja_baseline(deadline):
    """Bind only the recorded original Ninja link, never an arbitrary symlink."""
    path = BASELINE / 'tools/bin/ninja'
    target = BASELINE / 'tools/python/ninja-1.11.1.4.data/scripts/ninja'
    remaining(deadline)
    before = path.lstat()
    require(stat.S_ISLNK(before.st_mode), 'Original Ninja path is no longer the recorded symlink')
    raw_link = os.readlink(path)
    resolved = path.resolve(strict=True)
    require(resolved == target, 'Original Ninja resolved target differs: ' + str(resolved))
    data = regular(target, deadline, 32 * 1024**2)
    require(len(data) == 613352 and sha(data) == EXPECTED_BASELINE['tools/bin/ninja'],
            'Original Ninja target bytes differ')
    after = path.lstat()
    fields = ('st_dev', 'st_ino', 'st_uid', 'st_mode', 'st_mtime_ns', 'st_ctime_ns')
    require(all(getattr(before, key) == getattr(after, key) for key in fields)
            and os.readlink(path) == raw_link and path.resolve(strict=True) == target,
            'Original Ninja symlink changed during observation')
    remaining(deadline)
    return data, {'path': str(path), 'raw_link': raw_link, 'resolved': str(resolved),
                  'link_stat': {key: getattr(after, key) for key in fields},
                  'target_bytes': len(data), 'target_sha256': sha(data)}


def save(path, value, deadline):
    remaining(deadline)
    with path.open('x') as stream:
        json.dump(value, stream, indent=2, ensure_ascii=False, sort_keys=True)
        stream.write('\n')
    remaining(deadline)


def read_command(argv, deadline, cap=2, binary=False, env=None):
    result = subprocess.run(argv, capture_output=True, text=not binary,
                            timeout=remaining(deadline, cap),
                            env=env or {'PATH': '/usr/bin:/bin:/usr/sbin:/sbin', 'LC_ALL': 'C'})
    remaining(deadline)
    require(result.returncode == 0, 'Bounded read failed: ' + str(argv) + ': ' + str(result.stderr[:400]))
    return result.stdout


def parse_time(value):
    parsed = datetime.datetime.fromisoformat(value.replace('Z', '+00:00'))
    require(parsed.tzinfo is not None, 'Timezone-aware admission time required')
    return parsed


def integer(value):
    require(type(value) is int and value >= 0, 'Explicit nonnegative forecast bytes required')
    return value


def directory_worker():
    """Only supplemental non-regular inode accounting; no imports of the native binder."""
    root = pathlib.Path(sys.argv[2])
    allowed = {CONTROL, NATIVE, pathlib.Path(ADMISSION['external_upload_root'])}
    require(root in allowed, 'Unbound allocation root')
    deadline = time.monotonic() + 1
    info = root.lstat()
    require(stat.S_ISDIR(info.st_mode), 'Allocation root is not a real directory')
    total, entries = info.st_blocks * 512, 1

    def unavailable(error):
        raise error

    for directory, dirs, files in os.walk(root, followlinks=False, onerror=unavailable):
        remaining(deadline)
        for name in dirs + files:
            remaining(deadline)
            entries += 1
            require(entries <= 100000, 'Supplemental accounting entry bound exceeded')
            try:
                item = (pathlib.Path(directory) / name).lstat()
            except FileNotFoundError:
                continue
            if not stat.S_ISREG(item.st_mode):
                total += item.st_blocks * 512
    remaining(deadline)
    print(json.dumps({'root': str(root), 'pid': os.getpid(), 'uid': os.geteuid(),
                      'nonregular_allocated_bytes': total, 'entries_observed': entries}))
    return 0


# This finite read-only route cannot import or invoke the native binder.
if sys.argv[1:2] == ['--directory-allocation-worker']:
    require(len(sys.argv) == 3 and sys.flags.optimize == 0, 'Exact worker arguments and non-optimized Python required')
    raise SystemExit(directory_worker())


# Parent captures the actual ancestry anchor before this same PID execs the unchanged binder.
if sys.argv[1:2] == ['--native-entry-gate']:
    require(len(sys.argv) == 4 and sys.flags.optimize == 0, 'Exact non-optimized gate invocation required')
    descriptor = int(sys.argv[2])
    parent_deadline = float(sys.argv[3])
    require(descriptor > 2 and math.isfinite(parent_deadline), 'Bound actual pipe and deadline required')
    ready, _, _ = select.select([descriptor], [], [], min(10.0, remaining(parent_deadline)))
    require(ready and os.read(descriptor, 2) == b'1', 'Parent did not release the finite native-entry gate')
    os.close(descriptor)
    remaining(parent_deadline)
    require(not os.path.lexists(NATIVE), 'Native root appeared before gated entry')
    binder = CONTROL / 'native-entry.bound.py'
    require(sha(regular(binder, parent_deadline)) == EXPECTED_FILES['native-entry.bound.py']['sha256'],
            'Gated native binder bytes changed')
    os.execve(sys.executable, [sys.executable, '-I', '-S', '-B', str(binder), '--after-root-admission'], dict(os.environ))


def uid_rows(deadline):
    raw = read_command(['/bin/ps', '-axo', 'pid=,uid=,lstart='], deadline)
    result = {}
    for line in raw.splitlines():
        parts = line.split()
        require(len(parts) == 7, 'Incomplete UID/start observation')
        pid = int(parts[0])
        require(pid not in result, 'Duplicate process identity')
        result[pid] = {'uid': int(parts[1]), 'started': ' '.join(parts[2:])}
    return result


def validate_uid(row, identities):
    item = identities.get(row['pid'])
    if item is None:
        try:
            os.getpgid(row['pid'])
        except ProcessLookupError:
            return None
        raise RuntimeError('Live owned process lacks independent UID/start evidence')
    require(item['started'] == row['started'] and item['uid'] == os.geteuid(),
            'Owned process UID/start identity mismatch')
    return dict(row, uid=item['uid'])


def host_capacity(deadline):
    raw = read_command(['/usr/bin/memory_pressure', '-Q'], deadline, 3)
    match = re.search(r'System-wide memory free percentage:\s*(\d+)%', raw)
    require(match is not None and 0 <= int(match.group(1)) <= 100, 'Memory estimate unavailable')
    percent = int(match.group(1))
    physical = int(read_command(['/usr/sbin/sysctl', '-n', 'hw.memsize'], deadline).strip())
    pressure = int(read_command(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'], deadline).strip())
    return {'at': now(), 'free_disk_bytes': shutil.disk_usage(CONTROL.parent).free,
            'physical_memory_bytes': physical, 'reported_memory_free_percent': percent,
            'reported_available_memory_estimate_bytes': physical * percent // 100,
            'pressure': pressure,
            'memory_method': 'fresh memory_pressure -Q percentage times hw.memsize; estimate, not reservation'}


def prepare():
    global CONTROL_CREATED
    require(sys.platform == 'darwin' and os.uname().machine == 'arm64' and sys.flags.optimize == 0,
            'Exact Darwin arm64 and non-optimized interpreter required')
    require(len(sys.argv) == 5 and all(re.fullmatch('[0-9a-f]{64}', x) for x in sys.argv[1:]),
            'Four external executed/component/payload/admission SHA256 bindings required')
    executed = regular(EXECUTED, WORK_DEADLINE)
    marker = b'# HANLIN_ISH_NATIVE_SUPERVISOR_V1_BEGIN\n'
    require(executed.count(marker) == 1, 'Exactly one component marker required')
    observed = {'executed_script_sha256': sha(executed),
                'component_sha256': sha(executed[executed.index(marker):]),
                'payload_sha256': sha(canonical(PAYLOAD)),
                'admission_sha256': sha(canonical(ADMISSION))}
    require(list(observed.values()) == sys.argv[1:], 'External binding mismatch')
    require(len(canonical(PAYLOAD)) <= 2 * 1024**2 and len(canonical(ADMISSION)) <= 128 * 1024,
            'Bounded prefix data required')
    files = PAYLOAD['files']
    require(PAYLOAD['schema'] == 1 and set(files) == set(EXPECTED_FILES), 'Exact binder/request/six-module closure required')
    for name, expected in EXPECTED_FILES.items():
        data = files[name].encode('utf-8')
        require(len(data) == expected['bytes'] and sha(data) == expected['sha256'], 'Payload changed: ' + name)
    request = json.loads(files['native-request.json'])
    require(request['entry']['sha256'] == EXPECTED_FILES['native-entry.bound.py']['sha256']
            and request['entry']['argv'] == ['--after-root-admission']
            and request['newOwnedRoot'] == str(NATIVE) and request['baselineRoot'] == str(BASELINE),
            'Native request/binder path binding changed')
    require(request['resourceRequest']['forecastRAMBytes'] == MAX_RSS
            and request['resourceRequest']['maximumNewFootprintBytes'] == MAX_DISK
            and request['resourceRequest']['requestedOuterSeconds'] == WHOLE
            and request['resourceRequest']['workDeadlineSeconds'] == WORK
            and request['acceptance']['expectedStatusByCase'] == EXPECTED_CASES,
            'Original native request bounds/cases changed')
    require(ADMISSION['schema'] == 1 and ADMISSION['owner_agent'] == PARENT,
            'Actual parent-owned admission required')
    require(ADMISSION['binder_source_review']['binder_sha256'] == EXPECTED_FILES['native-entry.bound.py']['sha256']
            and ADMISSION['binder_source_review']['peer_sha256'] ==
            '6136c31b39540e84fe93e752283b12b30adfdcab59fbfe939b54940b8311d385',
            'Exact independently reviewed native binder required')
    require(ADMISSION['outer_source_review']['component_sha256'] == observed['component_sha256']
            and re.fullmatch('[0-9a-f]{64}', ADMISSION['outer_source_review']['peer_sha256'] or ''),
            'Current independently reviewed outer component required')
    require((ADMISSION['host_id'], ADMISSION['hostname']) == HOST
            and os.uname().nodename == HOST[1], 'Only the exact assigned Mac2 pair is allowed')
    require(ADMISSION['control_root'] == str(CONTROL) and ADMISSION['native_root'] == str(NATIVE)
            and ADMISSION['interpreter'] == sys.executable, 'Exact roots and interpreter required')
    require(not os.path.lexists(CONTROL) and not os.path.lexists(NATIVE),
            'Both exclusive roots must be absent; binder alone creates native root')
    require(CONTROL.parent.is_dir() and not CONTROL.parent.is_symlink(), 'Existing direct control parent required')
    upload = pathlib.Path(ADMISSION['external_upload_root'])
    require(upload.is_absolute() and upload == EXECUTED.parent and upload not in (CONTROL, NATIVE, BASELINE),
            'Exact external upload directory containing the executed file required')
    require(upload.resolve() == upload and stat.S_ISDIR(upload.lstat().st_mode)
            and upload.lstat().st_uid == os.geteuid(), 'Upload path ownership/identity is unavailable')
    require(ADMISSION['external_upload_exclusively_owned'] is True
            and ADMISSION['external_upload_ownership_reference']
            and ADMISSION['unaccounted_external_paths'] == [], 'All external control artifacts must be accounted')
    present = datetime.datetime.now(datetime.timezone.utc)
    issued, expires = parse_time(ADMISSION['issued_at']), parse_time(ADMISSION['valid_until'])
    require(issued <= present <= expires and (present - issued).total_seconds() <= 3600,
            'Current explicit admission required')
    require(ADMISSION['ownership_no_overlap'] is True and ADMISSION['all_positive_peers_joined'] is True
            and ADMISSION['unaccounted_positive_scopes'] == [], 'Current complete ownership/peer join required')
    require(ADMISSION['current_owner_snapshots'], 'Current owner references required')
    for item in ADMISSION['current_owner_snapshots']:
        require(item['reference'] and item['scope'], 'Owner reference/scope missing')
        parse_time(item['observed_at'])
    peers, peer_ram, peer_disk = ADMISSION['positive_peers'], 0, 0
    require(isinstance(peers, list), 'Explicit peer list; no missing-list default')
    seen = set()
    for peer in peers:
        require(peer['scope_id'] and peer['scope_id'] not in seen and peer['owner']
                and peer['host_id'] == HOST[0] and peer['source_reference'], 'Invalid/duplicate peer')
        seen.add(peer['scope_id'])
        parse_time(peer['observed_at'])
        ram, disk = integer(peer['ram_bytes']), integer(peer['new_disk_bytes'])
        require(ram + disk > 0, 'A positive unresolved peer cannot become zero')
        peer_ram += ram
        peer_disk += disk
    contract = ADMISSION['original_capacity_contract']
    require(contract['source_reference'], 'Original capacity authority must be explicit')
    base_ram, base_disk = integer(contract['base_ram_reserve_bytes']), integer(contract['base_disk_reserve_bytes'])
    min_ram, min_disk = integer(contract['minimum_available_ram_bytes']), integer(contract['minimum_free_disk_bytes'])
    required_ram = max(min_ram, base_ram + MAX_RSS + peer_ram)
    required_disk = max(min_disk, base_disk + MAX_DISK + peer_disk)
    live = host_capacity(WORK_DEADLINE)
    require(live['pressure'] == 1 and live['reported_available_memory_estimate_bytes'] >= required_ram
            and live['free_disk_bytes'] >= required_disk, 'Live capacity does not fit original gates and every retained forecast')
    device = read_command(['/bin/df', '-P', str(CONTROL.parent)], WORK_DEADLINE).splitlines()[-1].split()[0]
    filesystem = plistlib.loads(read_command(['/usr/sbin/diskutil', 'info', '-plist', device], WORK_DEADLINE, 3, True))
    require(filesystem.get('FilesystemType', '').lower() == 'apfs', 'Actual APFS target required')
    _, ninja_before = ninja_baseline(WORK_DEADLINE)
    os.umask(0o077)
    CONTROL.mkdir(mode=0o700)
    CONTROL_CREATED = True
    (CONTROL / 'tmp').mkdir()
    (CONTROL / 'evidence').mkdir()
    for name, content in files.items():
        remaining(WORK_DEADLINE)
        path = CONTROL / name
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open('xb') as stream:
            stream.write(content.encode('utf-8'))
    with (CONTROL / 'supervisor.executed.py').open('xb') as stream:
        stream.write(executed)
    immutable = {name: item['sha256'] for name, item in EXPECTED_FILES.items()}
    immutable['supervisor.executed.py'] = observed['executed_script_sha256']
    for name, digest in immutable.items():
        require(sha(regular(CONTROL / name, WORK_DEADLINE)) == digest, 'Staged bytes changed before entry')
    env = {'PATH': '/usr/bin:/bin:/usr/sbin:/sbin', 'LC_ALL': 'C', 'LANG': 'C',
           'TMPDIR': str(CONTROL / 'tmp'), 'PYTHONDONTWRITEBYTECODE': '1'}
    selected_tmp = read_command([sys.executable, '-I', '-S', '-B', '-c',
                                'import tempfile; print(tempfile.gettempdir())'], WORK_DEADLINE, 2, env=env).strip()
    require(pathlib.Path(selected_tmp).resolve() == (CONTROL / 'tmp').resolve()
            and (CONTROL / 'tmp').stat().st_dev == CONTROL.parent.stat().st_dev,
            'Actual selected private temporary filesystem differs')
    sys.path.insert(0, str(CONTROL / 'source/Scripts/Runtime/linux-poc'))
    vmm = importlib.import_module('vmm_driver')
    require(pathlib.Path(vmm.__file__).resolve() == CONTROL / 'source/Scripts/Runtime/linux-poc/vmm_driver.py',
            'Unexpected imported helper source')
    pre = {'at': now(), 'bindings_before': observed, 'root_admission': ADMISSION,
           'native_request_sha256': EXPECTED_FILES['native-request.json']['sha256'],
           'capacity': live, 'required_ram_bytes': required_ram, 'required_disk_bytes': required_disk,
           'positive_peer_ram_bytes': peer_ram, 'positive_peer_new_disk_bytes': peer_disk,
           'interpreter': sys.executable, 'python': sys.version, 'optimization': sys.flags.optimize,
            'baseline_ninja_symlink_before': ninja_before,
           'child_environment': env, 'fixture_tmpdir': selected_tmp,
           'filesystem': {key: filesystem.get(key) for key in ('DeviceIdentifier', 'FilesystemType', 'MountPoint')},
           'accounted_roots': [str(CONTROL), str(NATIVE), str(upload)],
           'whole_seconds': WHOLE, 'work_seconds': WORK, 'closure_reserve_seconds': WHOLE - WORK,
           'maximum_aggregate_sampled_rss_bytes': MAX_RSS, 'maximum_total_new_owned_bytes': MAX_DISK,
           'scope': 'Original iSH CLI build and exactly eight affected native CLI checks; no iOS/device/TestFlight/Hanlin integration'}
    save(CONTROL / 'evidence/admission.json', pre, WORK_DEADLINE)
    return vmm, pre, immutable, env, upload, request


def operate(vmm, pre, immutable, env, upload, request):
    global RUN_RECORD
    record = {'schema': 1, 'started_at': now(), 'capacity_before': pre, 'guard_failures': [],
              'observed_owned_identities': [], 'signal_guard_events': [], 'cleanup': None,
              'remaining_owned': None, 'known_scope_absent_twice': False, 'owned_direct_child_reaped': False,
              'maximum_sampled_aggregate_rss_bytes': 0, 'maximum_owned_disk_bytes': 0,
              'native_cli_accepted': False, 'physical_device': 'NOT_RUN', 'iOS': 'NOT_RUN',
              'TestFlight': 'NOT_RUN', 'HanlinIntegration': 'NOT_RUN',
              'scope_limitation': 'Observed ancestry and retained PID/UID/start identities only; no global-descendant or continuous-absence claim.',
              'deadline_limitation': 'All waits/probes are bounded and final elapsed checked; uninterruptible OS calls are not claimed universally interruptible.'}
    RUN_RECORD = record
    p, owner, known, rss_known = None, None, {}, {}
    gate_read, gate_write = None, None
    outer_owner = None
    allocation_observer_unresolved = False

    def fail(value):
        record['guard_failures'].append(str(value))

    def tables(deadline):
        table = vmm.processes(timeout=remaining(deadline, 2))
        identities = uid_rows(deadline)
        remaining(deadline)
        controller = table.get(os.getpid())
        require(controller is not None, 'Live controller missing from ancestry/RSS observation')
        controller = validate_uid(controller, identities)
        require(controller is not None, 'Live controller missing from independent UID/start observation')
        require(outer_owner is None or all(controller[key] == outer_owner[key] for key in ('pid', 'uid', 'started')),
                'Retained live controller identity changed')
        # Only our retained scope requires matching RSS/ancestry evidence;
        # unrelated process census is not a gate. The unchanged cleanup helper
        # may append a new ancestry-only row, which still needs its own UID join.
        for expected in list(known.values()) + list(rss_known.values()):
            present = identities.get(expected['pid'])
            if present is None or present['started'] != expected['started']:
                continue
            require(present['uid'] == os.geteuid()
                    and ('uid' not in expected or present['uid'] == expected['uid']),
                    'Positively present owned lineage has changed UID')
            row = table.get(expected['pid'])
            if row is None or row['started'] != expected['started']:
                record['owned_telemetry_inconsistency'] = {'at': now(), 'retained': expected,
                                                          'uid_observation': present, 'ancestry_rss_observation': row}
                raise RuntimeError('Positively present retained owned identity lacks consistent ancestry/RSS: '
                                   + str(expected['pid']))
            if 'uid' not in expected:
                require(expected['pid'] in known, 'Unvalidated aggregate-RSS identity retained')
                known[expected['pid']] = dict(row, uid=present['uid'])
        return table, identities

    def owned_view(table, identities):
        if owner is None:
            raise RuntimeError('No verified native-entry ancestry anchor')
        proposed = dict(known)
        candidates = vmm.owned_descendants(table, owner, proposed)
        valid = []
        for row in candidates:
            previous = known.get(row['pid'])
            require(previous is None or previous['started'] == row['started'], 'Retained PID identity changed')
            item = validate_uid(row, identities)
            if item is not None:
                known[item['pid']] = item
                valid.append(item)
        record['observed_owned_identities'] = list(known.values())
        record['last_owned_observation'] = {'at': now(), 'members': valid}
        return valid

    def sample_processes(deadline):
        nonlocal outer_owner, owner
        table, identities = tables(deadline)
        if outer_owner is None:
            outer_owner = validate_uid(table[os.getpid()], identities)
            require(outer_owner is not None, 'Controller identity missing')
        if p is not None and owner is None:
            row = table.get(p.pid)
            require(row is not None and row['ppid'] == os.getpid() and row['pgid'] == p.pid,
                    'Original direct Popen identity missing')
            owner = validate_uid(row, identities)
            require(owner is not None and os.getsid(p.pid) == p.pid, 'Private native-entry session unproven')
            known[p.pid] = owner
            record['owned_entry_identity'] = owner
        observed = [] if p is None else owned_view(table, identities)
        proposed_rss = dict(rss_known)
        all_owned = vmm.owned_descendants(table, outer_owner, proposed_rss)
        current = [item for row in all_owned if (item := validate_uid(row, identities)) is not None]
        rss_known.update({item['pid']: item for item in current})
        total = sum(row['rss_bytes'] for row in current)
        record['maximum_sampled_aggregate_rss_bytes'] = max(record['maximum_sampled_aggregate_rss_bytes'], total)
        record['last_sampled_aggregate_processes'] = current
        require(total <= MAX_RSS, 'Aggregate sampled controller/ancestry/probe RSS exceeded')
        return observed, total

    def storage(deadline):
        nonlocal allocation_observer_unresolved
        require(not allocation_observer_unresolved, 'Original allocation observer closure remains unresolved')
        roots = [CONTROL, upload]
        if os.path.lexists(NATIVE):
            require(stat.S_ISDIR(NATIVE.lstat().st_mode) and NATIVE.lstat().st_uid == os.geteuid(),
                    'Native root type/owner changed')
            roots.append(NATIVE)
        total, rows = 0, []
        for root in roots:
            remaining(deadline)
            try:
                regular_bytes = vmm.allocated_bytes(root, timeout=min(1.0, remaining(deadline, 1.0)))
            except vmm.AllocationObservationError as error:
                record['allocation_observation_failure'] = error.observation
                if error.observation.get('status') == 'CLEANUP_UNRESOLVED':
                    allocation_observer_unresolved = True
                raise
            raw = read_command([sys.executable, '-I', '-S', '-B', str(EXECUTED),
                                '--directory-allocation-worker', str(root)], deadline, 2)
            require(len(raw.encode()) <= 4096, 'Supplemental observer response exceeded')
            meta = json.loads(raw)
            require(meta['root'] == str(root) and meta['uid'] == os.geteuid()
                    and type(meta['pid']) is int and meta['pid'] > 0, 'Supplemental observer identity mismatch')
            extra = integer(meta['nonregular_allocated_bytes'])
            total += regular_bytes + extra
            rows.append({'root': str(root), 'regular_allocated_bytes': regular_bytes,
                         'nonregular_allocated_bytes': extra, 'supplemental_observer': meta})
        record['last_storage_observation'] = {'at': now(), 'roots': rows, 'total_allocated_bytes': total}
        record['maximum_owned_disk_bytes'] = max(record['maximum_owned_disk_bytes'], total)
        require(total <= MAX_DISK, 'Total owned controller/native/upload disk exceeded')
        return total

    class SignalGuard:
        """Only the cleanup call receives this stricter OS facade; source bodies stay exact."""
        full_telemetry_failed = False

        def __getattr__(self, name):
            return getattr(os, name)

        def targeted(self, pid, group=False):
            expected = known.get(pid)
            require(expected is not None and 'uid' in expected,
                    'No previously proven UID/start anchor for targeted fallback')
            value = subprocess.run(['/bin/ps', '-p', str(pid), '-o', 'pid=,uid=,ppid=,pgid=,lstart='],
                                   capture_output=True, text=True, timeout=remaining(DEADLINE - 25, 0.5),
                                   env={'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'})
            remaining(DEADLINE - 25)
            if value.returncode == 1 and not value.stdout.strip():
                raise ProcessLookupError('Retained owned identity is no longer present')
            fields = value.stdout.split()
            require(value.returncode == 0 and len(fields) == 9 and int(fields[0]) == pid,
                    'Targeted UID/start evidence unavailable')
            row = {'pid': pid, 'uid': int(fields[1]), 'ppid': int(fields[2]),
                   'pgid': int(fields[3]), 'started': ' '.join(fields[4:])}
            require(row['uid'] == expected['uid'] == os.geteuid() and row['started'] == expected['started'],
                    'Targeted UID/start no longer matches the retained identity')
            if group:
                require(p is not None and pid == p.pid, 'Foreign group fallback refused')
                if p.poll() is not None:
                    raise ProcessLookupError('Original direct leader exited')
                require(row['pgid'] == pid and os.getpgid(pid) == pid and os.getsid(pid) == pid,
                        'Live original private session/group fallback unproven')
                row['basis'] = 'actual unreaped Popen child and current private group/session; whole-table observation unavailable'
            else:
                row['basis'] = 'retained observed ancestry plus current targeted UID/start'
            return [row]

        def current(self, pid=None, group=None):
            if self.full_telemetry_failed:
                return self.targeted(group if group is not None else pid, group is not None)
            try:
                table, identities = tables(DEADLINE - 25)
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
                self.full_telemetry_failed = True
                fail('cleanup full telemetry unavailable; targeted owned fallback only: ' + str(error))
                return self.targeted(group if group is not None else pid, group is not None)
            members = owned_view(table, identities)
            allowed = {row['pid']: row for row in members}
            if group is not None:
                require(p is not None and group == p.pid, 'Only the original direct private group is allowed')
                if p.poll() is not None:
                    raise ProcessLookupError('Original direct leader exited')
                rows = [row for row in table.values() if row['pgid'] == group]
                require(rows and all(row['pid'] in allowed for row in rows), 'Private group membership not fully owned')
                require(os.getpgid(p.pid) == p.pid and os.getsid(p.pid) == p.pid,
                        'Actual private group/session changed')
                return [allowed[row['pid']] for row in rows]
            if pid not in allowed:
                try:
                    os.getpgid(pid)
                except ProcessLookupError:
                    raise
                raise PermissionError('Signal target lacks currently proven owned ancestry')
            return [allowed[pid]]

        def kill(self, pid, number):
            try:
                rows = self.current(pid=pid)
                os.kill(pid, number)
                record['signal_guard_events'].append({'pid': pid, 'signal': int(number), 'identities': rows, 'at': now()})
            except BaseException as error:
                record['signal_guard_events'].append({'pid': pid, 'signal': int(number),
                                                     'refused_or_failed': type(error).__name__ + ': ' + str(error), 'at': now()})
                if isinstance(error, OSError):
                    raise
                raise PermissionError(str(error)) from error

        def killpg(self, pgid, number):
            try:
                rows = self.current(group=pgid)
                os.killpg(pgid, number)
                record['signal_guard_events'].append({'pgid': pgid, 'signal': int(number), 'identities': rows, 'at': now()})
            except BaseException as error:
                record['signal_guard_events'].append({'pgid': pgid, 'signal': int(number),
                                                     'refused_or_failed': type(error).__name__ + ': ' + str(error), 'at': now()})
                if isinstance(error, OSError):
                    raise
                raise PermissionError(str(error)) from error

    guard = SignalGuard()

    class DirectChild:
        @property
        def pid(self):
            return p.pid

        def poll(self):
            return p.poll()

        def send_signal(self, number):
            return guard.kill(p.pid, number)

    def cleanup():
        require(p is not None, 'No launched direct child')
        # The unchanged helper retains its own8s+4s cleanup. Keep a separate25s closure reserve.
        require(remaining(DEADLINE - 25) >= 16, 'Insufficient full original cleanup/closure budget')
        original_os = vmm.os
        try:
            vmm.os = guard
            record['cleanup'] = vmm.cleanup_owned(DirectChild(), owner, known)
        finally:
            vmm.os = original_os
        if not record['cleanup']['complete']:
            fail('Original owned cleanup not verified')
        if p.returncode == 0 and record['cleanup']['signals']:
            fail('Unexpected owned helpers required forced cleanup after binder completion')
        try:
            p.wait(timeout=remaining(DEADLINE - 25, 3))
            record['owned_direct_child_reaped'] = p.returncode is not None
        except subprocess.TimeoutExpired:
            fail('Actual direct child was not reaped within remaining closure time')
        record['returncode'] = p.returncode

    command = [sys.executable, '-I', '-S', '-B', str(CONTROL / 'native-entry.bound.py'), '--after-root-admission']
    record['command'] = command
    record['native_entry_released'] = False
    def interrupted(number, frame):
        STOP.set()
        record['cancellation_signal'] = int(number)
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    result = None
    with (CONTROL / 'evidence/stdout.txt').open('xb') as stdout, (CONTROL / 'evidence/stderr.txt').open('xb') as stderr:
        try:
            sample_processes(WORK_DEADLINE)
            storage(WORK_DEADLINE)
            require(not os.path.lexists(NATIVE), 'Binder root appeared before native entry')
            remaining(WORK_DEADLINE)
            gate_read, gate_write = os.pipe()
            require(min(gate_read, gate_write) > 2, 'Normal standard descriptors required')
            launch = [sys.executable, '-I', '-S', '-B', str(EXECUTED), '--native-entry-gate',
                      str(gate_read), repr(WORK_DEADLINE)]
            p = subprocess.Popen(launch, cwd=CONTROL, env=env, stdout=stdout, stderr=stderr,
                                 start_new_session=True, pass_fds=(gate_read,))
            os.close(gate_read)
            gate_read = None
            record.update(pid=p.pid, pgid=p.pid, launch_argv=launch, gated_child_started_at=now())
            sample_processes(WORK_DEADLINE)
            require(not STOP.is_set(), 'Parent cancellation before native entry')
            require(os.write(gate_write, b'1') == 1, 'Native-entry gate release failed')
            os.close(gate_write)
            gate_write = None
            record.update(native_entry_released=True, entry_gate_released_at=now())
            next_storage = 0.0
            next_capacity = 0.0
            with (CONTROL / 'evidence/resources.jsonl').open('x') as samples:
                while p.poll() is None:
                    remaining(WORK_DEADLINE)
                    require(not STOP.is_set(), 'Parent cancellation requested')
                    members, rss = sample_processes(WORK_DEADLINE)
                    item = {'at': now(), 'owned': members, 'aggregate_sampled_rss_bytes': rss}
                    if time.monotonic() >= next_storage:
                        item['total_owned_allocated_bytes'] = storage(WORK_DEADLINE)
                        next_storage = time.monotonic() + 1.0
                    if time.monotonic() >= next_capacity:
                        capacity = host_capacity(WORK_DEADLINE)
                        item['host_capacity'] = capacity
                        contract = ADMISSION['original_capacity_contract']
                        require(capacity['pressure'] == 1
                                and capacity['free_disk_bytes'] >= contract['minimum_free_disk_bytes']
                                and capacity['reported_available_memory_estimate_bytes'] >= contract['minimum_available_ram_bytes'],
                                'Original live host capacity condition failed')
                        next_capacity = time.monotonic() + 5.0
                    samples.write(json.dumps(item, sort_keys=True) + '\n')
                    samples.flush()
                    require(samples.tell() <= 8 * 1024**2, 'Owned telemetry log exceeded8MiB')
                    time.sleep(min(0.1, remaining(WORK_DEADLINE)))
            require(p.returncode == 0, 'Native binder returned failure')
        except BaseException as error:
            fail(type(error).__name__ + ': ' + str(error))
        finally:
            for descriptor in (gate_read, gate_write):
                if descriptor is not None:
                    os.close(descriptor)
            gate_read = gate_write = None
            if p is not None:
                try:
                    cleanup()
                except BaseException as error:
                    fail('cleanup: ' + type(error).__name__ + ': ' + str(error))
                record['returncode'] = p.poll()
                record['owned_direct_child_reaped'] = p.returncode is not None
            else:
                fail('Native entry not reached')

    record['source_unchanged'] = False
    record['bindings_unchanged'] = False
    record['baseline_preserved'] = False
    record['produced_binary_identities_match'] = False
    record['candidate_source_identities_match'] = False
    try:
        absence = []
        for _ in range(2):
            members, rss = sample_processes(DEADLINE)
            absence.append({'at': now(), 'remaining': members})
            record['remaining_owned'] = members
            if members:
                fail('Observed owned process remains after original cleanup')
            if len(absence) == 1:
                time.sleep(min(0.2, remaining(DEADLINE)))
        record['closure_samples'] = absence
        record['known_scope_absent_twice'] = all(item['remaining'] == [] for item in absence)
    except BaseException as error:
        fail('final process closure: ' + type(error).__name__ + ': ' + str(error))
    try:
        after = {'executed_script_sha256': sha(regular(EXECUTED, DEADLINE)),
                 'payload_sha256': sha(canonical(PAYLOAD)), 'admission_sha256': sha(canonical(ADMISSION))}
        record['bindings_after'] = after
        record['bindings_unchanged'] = all(after[key] == pre['bindings_before'][key] for key in after)
        record['source_unchanged'] = all(sha(regular(CONTROL / name, DEADLINE)) == digest for name, digest in immutable.items())
    except BaseException as error:
        fail('final binding closure: ' + type(error).__name__ + ': ' + str(error))
    try:
        result_path = NATIVE / 'evidence/candidate-native-result.json'
        if result_path.exists():
            raw = regular(result_path, DEADLINE, 8 * 1024**2)
            record['native_result_sha256'] = sha(raw)
            record['native_result_observed_at'] = now()
            result = json.loads(raw)
    except BaseException as error:
        fail('native result read: ' + type(error).__name__ + ': ' + str(error))
    try:
        baseline_rows = []
        for relative, digest in EXPECTED_BASELINE.items():
            path = pathlib.Path(relative) if relative.startswith('/') else BASELINE / relative
            if relative == 'tools/bin/ninja':
                data, ninja_after = ninja_baseline(DEADLINE)
                record['baseline_ninja_symlink_after'] = ninja_after
                require(ninja_after == pre['baseline_ninja_symlink_before'],
                        'Original Ninja symlink identity changed after entry')
            else:
                data = regular(path, DEADLINE, 32 * 1024**2)
            baseline_rows.append({'path': str(path), 'bytes': len(data), 'sha256': sha(data),
                                  'expected_sha256': digest, 'matches': sha(data) == digest})
        git_env = dict(env, GIT_OPTIONAL_LOCKS='0', GIT_NO_LAZY_FETCH='1', GIT_NO_REPLACE_OBJECTS='1',
                       GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL='/dev/null', GIT_TERMINAL_PROMPT='0',
                       GIT_ALLOW_PROTOCOL='file')
        git = ['/usr/bin/git', '--no-pager', '--no-optional-locks', '-C', str(BASELINE / 'source')]
        baseline_head = read_command(git + ['rev-parse', 'HEAD'], DEADLINE, 3, env=git_env).strip()
        baseline_status = read_command(git + ['status', '--porcelain=v1', '--untracked-files=no'],
                                       DEADLINE, 3, env=git_env)
        require(len(baseline_status.encode()) <= 65536, 'Baseline status response exceeded')
        record['baseline_final_observation'] = {'files': baseline_rows, 'head': baseline_head,
                                                'tracked_status': baseline_status}
        record['baseline_preserved'] = (all(row['matches'] for row in baseline_rows)
                                        and baseline_head == request['upstreamCommit'] and baseline_status == '')
    except BaseException as error:
        record['baseline_final_observation_partial'] = baseline_rows
        fail('baseline final observation: ' + type(error).__name__ + ': ' + str(error))
    try:
        binary_rows = []
        reported_binaries = {} if result is None else {item['path']: item for item in result.get('binaries', [])}
        for relative in ('build/ish', 'build/tools/fakefsify', 'build/vdso/arm64/libvdso.so.elf'):
            path = NATIVE / relative
            if path.exists():
                data = regular(path, DEADLINE, 64 * 1024**2)
                reported = reported_binaries.get(str(path), {})
                binary_rows.append({'path': str(path), 'bytes': len(data), 'sha256': sha(data),
                                    'matches_binder': reported.get('bytes') == len(data) and reported.get('sha256') == sha(data)})
        record['produced_binary_final_observation'] = binary_rows
        record['produced_binary_identities_match'] = len(binary_rows) == 3 and all(row['matches_binder'] for row in binary_rows)
    except BaseException as error:
        record['produced_binary_final_observation_partial'] = binary_rows
        fail('produced binary final observation: ' + type(error).__name__ + ': ' + str(error))
    try:
        candidate_rows = []
        for relative, digest in EXPECTED_CANDIDATE.items():
            path = NATIVE / 'source' / relative
            if path.exists():
                data = regular(path, DEADLINE)
                candidate_rows.append({'path': str(path), 'bytes': len(data), 'sha256': sha(data), 'matches': sha(data) == digest})
        record['candidate_source_final_observation'] = candidate_rows
        record['candidate_source_identities_match'] = len(candidate_rows) == 2 and all(row['matches'] for row in candidate_rows)
    except BaseException as error:
        record['candidate_source_final_observation_partial'] = candidate_rows
        fail('candidate source final observation: ' + type(error).__name__ + ': ' + str(error))
    try:
        record['stdout_sha256'] = sha(regular(CONTROL / 'evidence/stdout.txt', DEADLINE, 8 * 1024**2))
        record['stderr_sha256'] = sha(regular(CONTROL / 'evidence/stderr.txt', DEADLINE, 8 * 1024**2))
        record['owned_disk_bytes_after_closure'] = storage(DEADLINE)
    except BaseException as error:
        fail('final closure: ' + type(error).__name__ + ': ' + str(error))
    cases = {} if result is None else {item['name']: item for item in result.get('checks', [])}
    cases_ok = (result is not None and len(result.get('checks', [])) == 8 and set(cases) == set(EXPECTED_CASES)
                and all(cases[name].get('status') == 'PASS' and cases[name].get('exitCode') == code
                        and cases[name].get('expectedExitCode') == code and cases[name].get('timedOut') is False
                        and cases[name].get('assertions') and all(value is True for value in cases[name]['assertions'].values())
                        for name, code in EXPECTED_CASES.items()))
    record['binder_native_build'] = None if result is None else result.get('nativeBuild')
    record['binder_native_cli'] = None if result is None else result.get('nativeCLI')
    record['finished_at'] = now()
    record['elapsed_seconds'] = time.monotonic() - ENTRY_STARTED
    record['native_cli_accepted'] = bool(result is not None and result.get('status') == 'PASS'
        and result.get('sourceSHA') == request['upstreamCommit'] and result.get('patchSHA256') == request['patchSHA256']
        and result.get('nativeBuild') == 'PASS' and result.get('nativeCLI') == 'PASS' and cases_ok
        and record.get('returncode') == 0 and record['owned_direct_child_reaped']
        and record['known_scope_absent_twice'] and (record.get('cleanup') or {}).get('complete') is True
        and not record['guard_failures'] and record['source_unchanged'] and record['bindings_unchanged']
        and record['baseline_preserved'] and record['produced_binary_identities_match']
        and record['candidate_source_identities_match']
        and record['elapsed_seconds'] <= WHOLE)
    record['acceptance_requires_final_process_exit_zero'] = True
    save(CONTROL / 'evidence/execution.json', record, DEADLINE)
    record['owned_disk_bytes_after_receipt'] = storage(DEADLINE)
    record['finished_at'] = now()
    record['elapsed_seconds'] = time.monotonic() - ENTRY_STARTED
    record['native_cli_accepted'] = bool(record['native_cli_accepted'] and record['elapsed_seconds'] <= WHOLE
                                         and record['owned_disk_bytes_after_receipt'] <= MAX_DISK)
    print(json.dumps({'control_root': str(CONTROL), 'native_root': str(NATIVE),
                      'execution': record, 'native_result': result}, ensure_ascii=False), flush=True)
    remaining(DEADLINE)
    return 0 if record['native_cli_accepted'] else 1


try:
    helper, preflight, frozen, environment, external_upload, native_request = prepare()
    status = operate(helper, preflight, frozen, environment, external_upload, native_request)
except BaseException as error:
    failure = {'schema': 1, 'control_created': CONTROL_CREATED, 'native_cli_accepted': False,
               'error': type(error).__name__ + ': ' + str(error), 'at': now(),
               'elapsed_seconds': time.monotonic() - ENTRY_STARTED}
    if RUN_RECORD is not None:
        RUN_RECORD['native_cli_accepted'] = False
        RUN_RECORD['terminal_error'] = failure['error']
        failure['execution'] = RUN_RECORD
    if CONTROL_CREATED and (CONTROL / 'evidence').is_dir() and time.monotonic() < DEADLINE:
        try:
            save(CONTROL / 'evidence/terminal-failure.json', failure, DEADLINE)
        except BaseException as receipt_error:
            failure['terminal_receipt_error'] = type(receipt_error).__name__ + ': ' + str(receipt_error)
    print(json.dumps(failure, ensure_ascii=False), flush=True)
    status = 1
raise SystemExit(status)
