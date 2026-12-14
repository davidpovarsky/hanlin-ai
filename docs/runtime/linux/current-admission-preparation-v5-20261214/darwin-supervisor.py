# HANLIN_DARWIN_SUPERVISOR_V2_BEGIN
import time
ENTRY_STARTED = time.monotonic()
import datetime, hashlib, json, os, pathlib, plistlib, re, shutil, signal, stat, subprocess, sys

ROOT = pathlib.Path('/Users/m1/builds/hanlin-matan-source-controls-37f1ec24')
GiB = 1024 ** 3
MAX_DISK, MAX_RSS = 32 * 1024 ** 2, 512 * 1024 ** 2
WHOLE, WORK = 20.0, 15.0
DEADLINE, WORK_DEADLINE = ENTRY_STARTED + WHOLE, ENTRY_STARTED + WORK
EXPECTED_RUNNER = '58056198eba4bb81dc8c0561c45b57ab96d5320f2bfcfd8cad1145acca7331ae'
EXPECTED_MANIFEST = '17d1b74ce6cb771635c08173a4627c3226a0e5e6539a89ab3e0116afd1231be9'
EXPECTED_PLAN = '104d0c118c30f1edeccbd97266550878a8784f392d062deebdb1def952e641c5'
ROOT_CREATED = False
RUN_RECORD = None
EXECUTED_PATH = pathlib.Path(__file__).absolute()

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

def read_file(path, deadline, maximum=4 * 1024 ** 2):
    remaining(deadline)
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size > maximum:
        raise RuntimeError('Expected bounded regular file: ' + str(path))
    with path.open('rb') as source:
        data = source.read(maximum + 1)
    remaining(deadline)
    if len(data) > maximum:
        raise RuntimeError('File grew beyond read bound: ' + str(path))
    return data

def read_command(argv, deadline, cap=2, binary=False, env=None):
    result = subprocess.run(argv, capture_output=True, text=not binary,
                            timeout=remaining(deadline, cap),
                            env=env or {'PATH': '/usr/bin:/bin:/usr/sbin:/sbin', 'LC_ALL': 'C'})
    remaining(deadline)
    if result.returncode:
        raise RuntimeError('Bounded read failed: ' + str(argv) + ': ' + str(result.stderr[:500]))
    return result.stdout

def processes(deadline, cap=2):
    rows = []
    raw = read_command(['/bin/ps', '-axo', 'pid=,ppid=,pgid=,uid=,rss=,lstart=,comm='],
                       deadline, cap)
    for line in raw.splitlines():
        fields = line.strip().split(None, 10)
        if len(fields) != 11:
            raise RuntimeError('Incomplete process identity row')
        rows.append({'pid': int(fields[0]), 'ppid': int(fields[1]),
                     'pgid': int(fields[2]), 'uid': int(fields[3]),
                     'rss_bytes': int(fields[4]) * 1024,
                     'started': ' '.join(fields[5:10]), 'comm': fields[10]})
    return rows

def allocated(deadline):
    def walk_error(error):
        raise error
    remaining(deadline)
    # The original composed script is outside the new root and is owned disk too.
    external = EXECUTED_PATH.lstat()
    if not stat.S_ISREG(external.st_mode):
        raise RuntimeError('Executed script is no longer a regular file')
    total = ROOT.lstat().st_blocks * 512 + external.st_blocks * 512
    for directory, dirs, files in os.walk(ROOT, followlinks=False, onerror=walk_error):
        remaining(deadline)
        for name in dirs + files:
            remaining(deadline)
            try:
                total += (pathlib.Path(directory) / name).lstat().st_blocks * 512
            except FileNotFoundError:
                pass
    remaining(deadline)
    return total

def save(path, value, deadline):
    remaining(deadline)
    with path.open('x') as output:
        json.dump(value, output, indent=2, sort_keys=True)
        output.write('\n')
    remaining(deadline)

def timestamp(value):
    parsed = datetime.datetime.fromisoformat(value.replace('Z', '+00:00'))
    if parsed.tzinfo is None:
        raise ValueError('Admission timestamps must include timezone')
    return parsed

def nonnegative(value):
    if type(value) is not int or value < 0:
        raise ValueError('Forecast bytes must be explicit nonnegative integers')
    return value

def prepare():
    global ROOT_CREATED
    if sys.platform != 'darwin' or len(sys.argv) != 5:
        raise RuntimeError('Darwin and external executed/supervisor/payload/admission SHA256 arguments required')
    expected_exec, expected_supervisor, expected_payload, expected_admission = sys.argv[1:]
    if not all(re.fullmatch('[0-9a-f]{64}', item) for item in sys.argv[1:]):
        raise ValueError('Invalid external SHA256 binding')
    executed = read_file(EXECUTED_PATH, WORK_DEADLINE)
    if len(canonical(PAYLOAD)) > 2 * 1024 ** 2 or len(canonical(ADMISSION)) > 128 * 1024:
        raise ValueError('Bounded payload/admission size exceeded')
    marker = b'# HANLIN_DARWIN_SUPERVISOR_V2_BEGIN\n'
    if executed.count(marker) != 1:
        raise ValueError('Composed script must contain one exact supervisor marker')
    observed = {'executed_script_sha256': sha(executed),
                'supervisor_sha256': sha(executed[executed.index(marker):]),
                'payload_sha256': sha(canonical(PAYLOAD)),
                'admission_sha256': sha(canonical(ADMISSION))}
    if list(observed.values()) != [expected_exec, expected_supervisor, expected_payload, expected_admission]:
        raise ValueError('External composed-script/component/payload/admission binding mismatch')
    if (PAYLOAD['runner_sha256'], PAYLOAD['manifest_sha256']) != (EXPECTED_RUNNER, EXPECTED_MANIFEST):
        raise ValueError('Unreviewed runner or source manifest')
    files = PAYLOAD['files']
    for name in files:
        relative = pathlib.PurePosixPath(name)
        if relative.is_absolute() or '..' in relative.parts or str(relative) != name:
            raise ValueError('Invalid payload-relative path')
    if sha(files['darwin-observer-controls.py'].encode()) != EXPECTED_RUNNER:
        raise ValueError('Runner body differs from reviewed source')
    if sha(files['darwin-source-manifest.json'].encode()) != EXPECTED_MANIFEST:
        raise ValueError('Manifest body differs from reviewed source')
    if sha(files['darwin-execution-plan.json'].encode()) != EXPECTED_PLAN:
        raise ValueError('Execution plan differs from reviewed TMPDIR/APFS plan')
    manifest = json.loads(files['darwin-source-manifest.json'])
    expected_names = {'darwin-observer-controls.py', 'darwin-source-manifest.json', 'darwin-execution-plan.json'}
    for item in manifest['files']:
        name = 'source/Scripts/Runtime/linux-poc/' + item['relative_path']
        expected_names.add(name)
        raw = files[name].encode('utf-8')
        if len(raw) != item['bytes'] or sha(raw) != item['sha256']:
            raise ValueError('Source payload mismatch: ' + name)
    if len(manifest['files']) != 6 or set(files) != expected_names:
        raise ValueError('Only exact six-file source closure and three reviewed control files allowed')
    if os.path.lexists(ROOT) or not ROOT.parent.is_dir() or ROOT.parent.is_symlink():
        raise RuntimeError('Owned new root is unavailable')
    if ADMISSION['schema'] != 1 or ADMISSION['root'] != str(ROOT):
        raise ValueError('Explicit root admission required')
    if ADMISSION['owner_agent'] != 'agent-b6562cca10d2470c9eb0cdc5f7869345':
        raise ValueError('Only the assigned parent executor may admit this phase')
    if (ADMISSION['host_id'], ADMISSION['hostname']) != (
            'host_a7a5c99a2800101b', 'b9c3396a-d75c-4700-870e-9cb7387c97ae'):
        raise ValueError('Only the assigned exact Mac2 host ID and hostname pair is allowed')
    if ADMISSION['hostname'] != os.uname().nodename:
        raise ValueError('Actual hostname differs from frozen root admission')
    present = datetime.datetime.now(datetime.timezone.utc)
    issued, expires = timestamp(ADMISSION['issued_at']), timestamp(ADMISSION['valid_until'])
    if not issued <= present <= expires or (present - issued).total_seconds() > 3600:
        raise ValueError('Root admission is not current')
    if ADMISSION['ownership_no_overlap'] is not True or ADMISSION['all_positive_peers_joined'] is not True:
        raise ValueError('Ownership/current-positive peer join is not established')
    if ADMISSION['unaccounted_positive_scopes'] != [] or not ADMISSION['current_owner_snapshots']:
        raise ValueError('Unaccounted peer scope or missing owner snapshot')
    for item in ADMISSION['current_owner_snapshots']:
        if not item['reference'] or not item['scope']:
            raise ValueError('Owner snapshot needs exact reference and scope')
        timestamp(item['observed_at'])
    peer_ram, peer_disk = 0, 0
    peers = ADMISSION['positive_peers']
    if not isinstance(peers, list):
        raise ValueError('Explicit positive peer list required, with no zero default')
    seen = set()
    for peer in peers:
        if (not peer['scope_id'] or peer['scope_id'] in seen or not peer['owner']
                or not peer['source_reference'] or peer['host_id'] != ADMISSION['host_id']):
            raise ValueError('Invalid/duplicate/unbound positive peer')
        seen.add(peer['scope_id'])
        timestamp(peer['observed_at'])
        ram, disk = nonnegative(peer['ram_bytes']), nonnegative(peer['new_disk_bytes'])
        if ram + disk <= 0:
            raise ValueError('Positive peer must retain a positive forecast')
        peer_ram += ram
        peer_disk += disk
    pressure_report = read_command(['/usr/bin/memory_pressure', '-Q'], WORK_DEADLINE, 3)
    matched = re.search(r'System-wide memory free percentage:\s*(\d+)%', pressure_report)
    if matched is None or not 0 <= int(matched.group(1)) <= 100:
        raise ValueError('Reported memory percentage unavailable')
    percent = int(matched.group(1))
    physical_memory = int(read_command(['/usr/sbin/sysctl', '-n', 'hw.memsize'], WORK_DEADLINE).strip())
    available = physical_memory * percent // 100
    pressure = int(read_command(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'], WORK_DEADLINE).strip())
    device = read_command(['/bin/df', '-P', str(ROOT.parent)], WORK_DEADLINE).splitlines()[-1].split()[0]
    filesystem = plistlib.loads(read_command(['/usr/sbin/diskutil', 'info', '-plist', device],
                                           WORK_DEADLINE, 3, binary=True))
    if filesystem.get('FilesystemType', '').lower() != 'apfs':
        raise RuntimeError('Actual target filesystem is not APFS')
    rows = processes(WORK_DEADLINE)
    pre_owned_rss = sum(row['rss_bytes'] for row in rows
                        if row['pid'] == os.getpid() or row['ppid'] == os.getpid())
    if pre_owned_rss > MAX_RSS:
        raise RuntimeError('Preparation RSS exceeds the owned forecast')
    free_disk = shutil.disk_usage(ROOT.parent).free
    required_ram, required_disk = 3 * GiB + MAX_RSS + peer_ram, 4 * GiB + MAX_DISK + peer_disk
    if pressure != 1 or available < required_ram or free_disk < required_disk:
        raise RuntimeError('Current pressure/RAM/disk does not fit all retained positive forecasts')
    # Process counts and CPU are diagnostic only. Actual ownership and aggregate fit govern entry.
    pre = {'at': now(), 'host_id': ADMISSION['host_id'], 'host': os.uname().nodename,
           'interpreter': sys.executable, 'python': sys.version, 'root_admission': ADMISSION,
           'bindings_before': observed, 'free_disk_bytes': free_disk,
           'reported_memory_free_percent': percent, 'physical_memory_bytes': physical_memory,
           'reported_available_memory_estimate_bytes': available,
           'memory_estimate_method': 'fresh memory_pressure -Q percentage times hw.memsize; estimate, not reservation',
           'pressure': pressure, 'required_available_memory_bytes': required_ram,
           'required_free_disk_bytes': required_disk, 'positive_peer_ram_bytes': peer_ram,
           'positive_peer_new_disk_bytes': peer_disk, 'base_ram_reserve_bytes': 3 * GiB,
           'base_disk_reserve_bytes': 4 * GiB, 'process_inventory_sha256': sha(canonical(rows)),
           'diagnostic_process_count': len(rows),
           'preparation_sampled_owned_rss_bytes': pre_owned_rss,
           'filesystem': {key: filesystem.get(key) for key in ('DeviceIdentifier', 'FilesystemName', 'FilesystemType', 'MountPoint')},
           'maximum_new_owned_disk_bytes': MAX_DISK, 'maximum_sampled_owned_rss_bytes': MAX_RSS,
           'external_executed_script_path': str(EXECUTED_PATH),
           'external_executed_script_allocated_bytes': EXECUTED_PATH.lstat().st_blocks * 512,
           'external_executed_script_included_in_owned_disk': True,
           'whole_seconds_including_preparation_and_closure': WHOLE, 'maximum_work_seconds': WORK,
           'scope': 'original Darwin/APFS source controls; no compiler/simulator/guest/native-product execution'}
    os.umask(0o077)
    ROOT.mkdir(mode=0o700)
    ROOT_CREATED = True
    (ROOT / 'tmp').mkdir()
    (ROOT / 'evidence').mkdir()
    for name, content in files.items():
        remaining(WORK_DEADLINE)
        path = ROOT / name
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open('xb') as output:
            output.write(content.encode('utf-8'))
    immutable = {name: sha(content.encode('utf-8')) for name, content in files.items()}
    with (ROOT / 'supervisor.executed.py').open('xb') as output:
        output.write(executed)
    immutable['supervisor.executed.py'] = observed['executed_script_sha256']
    for name, digest in immutable.items():
        if sha(read_file(ROOT / name, WORK_DEADLINE)) != digest:
            raise ValueError('Actual staged bytes differ before entry: ' + name)
    env = dict(json.loads(files['darwin-execution-plan.json'])['environment_template'])
    env['TMPDIR'] = str(ROOT / 'tmp')
    selected_tmp = read_command([sys.executable, '-I', '-S', '-B', '-c',
                                 'import tempfile; print(tempfile.gettempdir())'],
                                WORK_DEADLINE, 2, env=env).strip()
    if pathlib.Path(selected_tmp).resolve() != (ROOT / 'tmp').resolve():
        raise RuntimeError('Selected interpreter did not use the exact owned TMPDIR')
    if (ROOT / 'tmp').stat().st_dev != ROOT.parent.stat().st_dev:
        raise RuntimeError('Actual fixture filesystem differs from the proven APFS device')
    pre['fixture_tmpdir'] = selected_tmp
    pre['fixture_filesystem_device_id'] = (ROOT / 'tmp').stat().st_dev
    pre['parent_filesystem_device_id'] = ROOT.parent.stat().st_dev
    save(ROOT / 'evidence/admission.json', pre, WORK_DEADLINE)
    return pre, immutable, env

def identity(row):
    return (row['pid'], row['uid'], row['started'])

def run(pre, immutable, env):
    global RUN_RECORD
    command = [sys.executable, '-I', '-S', '-B', str(ROOT / 'darwin-observer-controls.py'),
               str(ROOT / 'source/Scripts/Runtime/linux-poc'), str(ROOT / 'evidence/result.json'),
               str(ROOT / 'darwin-source-manifest.json')]
    record = {'schema': 2, 'started_at': now(), 'command': command, 'capacity_before': pre,
              'source_manifest_sha256': EXPECTED_MANIFEST, 'runner_sha256': EXPECTED_RUNNER,
              'execution_plan_sha256': EXPECTED_PLAN,
              'guard_failures': [], 'signals': [], 'observed_group_identities': [],
              'last_group_observation': None, 'remaining_owned_group': None,
              'maximum_sampled_owned_rss_bytes': 0, 'maximum_owned_disk_bytes': 0,
              'ownership_unknown': False, 'native_product_pass': False,
              'deadline_limitation': 'Calls are bounded and elapsed is checked after closure; an uninterruptible OS call is not a universal hard-deadline guarantee. Final exit zero is required.'}
    RUN_RECORD = record
    p, known, group_closed = None, {}, False

    def fail(error):
        record['guard_failures'].append(str(error))

    def owned_group(snapshot):
        nonlocal group_closed
        members = [row for row in snapshot if row['pgid'] == p.pid]
        record['last_group_observation'] = {'at': now(), 'pgid': p.pid, 'members': members}
        if group_closed and members:
            raise RuntimeError('Previously empty group reappeared; ownership unresolved')
        if not members:
            if p.poll() is None:
                raise RuntimeError('Live original leader missing from group observation')
            group_closed = True
            return []
        live_leader = p.poll() is None
        anchor = any(row['pid'] in known and identity(row) == identity(known[row['pid']]) for row in members)
        if not anchor and not (live_leader and any(row['pid'] == p.pid for row in members)):
            raise RuntimeError('No surviving observed identity anchors the private group')
        validated = []
        for row in members:
            remaining(DEADLINE)
            if row['uid'] != os.geteuid() or (row['pid'] in known and identity(row) != identity(known[row['pid']])):
                raise RuntimeError('Owned-group UID/start identity changed')
            try:
                if os.getpgid(row['pid']) != p.pid or os.getsid(row['pid']) != p.pid:
                    raise RuntimeError('Observed process is outside the actual private session/group')
            except ProcessLookupError:
                continue
            known[row['pid']] = row
            record['observed_group_identities'] = list(known.values())
            validated.append(row)
        return validated

    def sample(deadline, cap=2):
        snapshot = processes(deadline, cap)
        members = owned_group(snapshot)
        owned_ids = {row['pid'] for row in members}
        owned_ids.add(os.getpid())
        owned_ids.update(row['pid'] for row in snapshot if row['ppid'] == os.getpid())
        rss = sum(row['rss_bytes'] for row in snapshot if row['pid'] in owned_ids)
        record['maximum_sampled_owned_rss_bytes'] = max(record['maximum_sampled_owned_rss_bytes'], rss)
        return members, rss

    def cleanup():
        # Reserve final time for process observation, source/script hashes and actual disk closure.
        cleanup_deadline = DEADLINE - 1.25
        for number, grace in ((signal.SIGTERM, 2.0), (signal.SIGKILL, 1.0)):
            if time.monotonic() >= cleanup_deadline:
                break
            members = None
            try:
                members, _ = sample(cleanup_deadline, 0.5)
            except BaseException as error:
                record['ownership_unknown'] = True
                fail('cleanup observation: ' + type(error).__name__ + ': ' + str(error))
            if members == [] and p.returncode is not None:
                break
            if members and p.returncode is not None:
                fail('proven owned helper group remained after leader exit')
            basis = 'currently observed private group with retained PID/UID/start anchor'
            safe = bool(members)
            # A live unreaped Popen child is also a direct ownership anchor if ps is unavailable.
            if not safe and p.poll() is None:
                try:
                    safe = os.getpgid(p.pid) == p.pid and os.getsid(p.pid) == p.pid
                    basis = 'live original unreaped Popen child and actual private session/group'
                except ProcessLookupError:
                    safe = False
            if not safe:
                fail('owned cleanup unresolved; no signal without a current ownership anchor')
                break
            try:
                remaining(cleanup_deadline)
                os.killpg(p.pid, number)
                record['signals'].append({'pgid': p.pid, 'signal': int(number), 'basis': basis, 'at': now()})
            except ProcessLookupError:
                pass
            until = min(time.monotonic() + grace, cleanup_deadline)
            while time.monotonic() < until:
                if p.returncode is None:
                    wait_budget = until - time.monotonic()
                    if wait_budget <= 0:
                        break
                    try:
                        p.wait(timeout=min(wait_budget, 0.05))
                    except subprocess.TimeoutExpired:
                        pass
                if time.monotonic() >= until:
                    break
                try:
                    members, _ = sample(until, 0.5)
                except BaseException as error:
                    record['ownership_unknown'] = True
                    fail('cleanup recheck: ' + type(error).__name__ + ': ' + str(error))
                    break
                if not members and p.returncode is not None:
                    return
                pause = min(0.05, max(0.0, until - time.monotonic()))
                if pause:
                    time.sleep(pause)
        p.poll()  # Reap only the actual direct child when it is terminal; never wait for foreign PIDs.

    with (ROOT / 'evidence/stdout.txt').open('xb') as stdout, (ROOT / 'evidence/stderr.txt').open('xb') as stderr:
        try:
            remaining(WORK_DEADLINE)
            p = subprocess.Popen(command, cwd=ROOT, env=env, stdout=stdout, stderr=stderr, start_new_session=True)
            record.update(pid=p.pid, pgid=p.pid, run_entered_at=now())
            if os.getpgid(p.pid) != p.pid or os.getsid(p.pid) != p.pid:
                raise RuntimeError('Popen did not establish the actual private session/group')
            while p.poll() is None:
                members, rss = sample(WORK_DEADLINE)
                used = allocated(WORK_DEADLINE)
                record['maximum_owned_disk_bytes'] = max(record['maximum_owned_disk_bytes'], used)
                if rss > MAX_RSS or used > MAX_DISK:
                    raise RuntimeError('Owned RSS limit' if rss > MAX_RSS else 'Owned disk limit')
                time.sleep(min(0.05, remaining(WORK_DEADLINE)))
        except BaseException as error:
            fail(type(error).__name__ + ': ' + str(error))
        finally:
            if p is not None:
                try:
                    cleanup()  # Always inspect the proven group, even after the leader is terminal.
                except BaseException as error:
                    record['ownership_unknown'] = True
                    fail('cleanup: ' + type(error).__name__ + ': ' + str(error))
                record['returncode'] = p.poll()
                record['owned_leader_reaped'] = p.returncode is not None
            else:
                record['owned_leader_reaped'] = False

    result = None
    stderr_tail = None
    record['remaining_owned_group'] = None
    record['immutable_files_unchanged'] = False
    record['executed_script_unchanged'] = False
    try:
        if p is not None:
            record['remaining_owned_group'], rss = sample(DEADLINE, 0.75)
            if rss > MAX_RSS:
                fail('Final owned RSS limit')
        record['observed_group_identities'] = list(known.values())
        record['bindings_after'] = {
            'payload_sha256': sha(canonical(PAYLOAD)), 'admission_sha256': sha(canonical(ADMISSION)),
            'executed_script_sha256': sha(read_file(EXECUTED_PATH, DEADLINE))}
        record['executed_script_unchanged'] = record['bindings_after']['executed_script_sha256'] == pre['bindings_before']['executed_script_sha256']
        record['immutable_files_unchanged'] = all(sha(read_file(ROOT / name, DEADLINE)) == digest for name, digest in immutable.items())
        result_path = ROOT / 'evidence/result.json'
        if result_path.exists():
            raw = read_file(result_path, DEADLINE, 8 * 1024 ** 2)
            record['result_sha256'] = sha(raw)
            result = json.loads(raw)
        record['stdout_sha256'] = sha(read_file(ROOT / 'evidence/stdout.txt', DEADLINE, 8 * 1024 ** 2))
        stderr_raw = read_file(ROOT / 'evidence/stderr.txt', DEADLINE, 8 * 1024 ** 2)
        record['stderr_sha256'] = sha(stderr_raw)
        stderr_tail = stderr_raw[-10000:].decode('utf-8', errors='replace')
        record['owned_disk_bytes'] = allocated(DEADLINE)
    except BaseException as error:
        fail('final closure: ' + type(error).__name__ + ': ' + str(error))
    record['finished_at'] = now()
    record['elapsed_seconds'] = time.monotonic() - ENTRY_STARTED
    bindings_ok = all(record.get('bindings_after', {}).get(key) == pre['bindings_before'][key]
                      for key in ('payload_sha256', 'admission_sha256', 'executed_script_sha256'))
    result_ok = (result is not None and result.get('tests_run') == 7 and
                 result.get('failures') == result.get('errors') == result.get('skips') == 0 and
                 result.get('source_unchanged') is True and result.get('source_manifest_sha256') == EXPECTED_MANIFEST)
    record['source_control_pass'] = bool(record.get('returncode') == 0 and result_ok and
        record['owned_leader_reaped'] and record['remaining_owned_group'] == [] and
        not record['ownership_unknown'] and not record['guard_failures'] and
        record['immutable_files_unchanged'] and record['executed_script_unchanged'] and bindings_ok and
        record['elapsed_seconds'] <= WHOLE and record.get('owned_disk_bytes', MAX_DISK + 1) <= MAX_DISK and
        record['maximum_sampled_owned_rss_bytes'] <= MAX_RSS)
    record['acceptance_requires_final_process_exit_zero'] = True
    save(ROOT / 'evidence/execution.json', record, DEADLINE)
    # Include the receipt itself in final disk admission; final stdout/exit is authoritative.
    record['owned_disk_bytes_after_receipt'] = allocated(DEADLINE)
    record['finished_at'] = now()
    record['elapsed_seconds'] = time.monotonic() - ENTRY_STARTED
    record['source_control_pass'] = bool(record['source_control_pass'] and
        record['owned_disk_bytes_after_receipt'] <= MAX_DISK and record['elapsed_seconds'] <= WHOLE)
    print(json.dumps({'root': str(ROOT), 'execution': record, 'result': result, 'stderr': stderr_tail}, ensure_ascii=False))
    remaining(DEADLINE)
    return 0 if record['source_control_pass'] else 1

try:
    preflight, immutable_files, environment = prepare()
    status = run(preflight, immutable_files, environment)
except BaseException as error:
    failure = {'schema': 2, 'root_created': ROOT_CREATED, 'source_control_pass': False,
               'error': type(error).__name__ + ': ' + str(error), 'at': now(),
               'elapsed_seconds': time.monotonic() - ENTRY_STARTED,
               'scope': 'failed or unresolved source-only admission/execution; no native acceptance'}
    if RUN_RECORD is not None:
        RUN_RECORD['source_control_pass'] = False
        RUN_RECORD['terminal_error'] = failure['error']
        failure['execution'] = RUN_RECORD
    if ROOT_CREATED and time.monotonic() < DEADLINE and (ROOT / 'evidence').is_dir():
        path = ROOT / 'evidence/terminal-failure.json'
        if not path.exists():
            try:
                save(path, failure, DEADLINE)
            except BaseException as receipt_error:
                failure['terminal_receipt_error'] = type(receipt_error).__name__ + ': ' + str(receipt_error)
    print(json.dumps(failure, ensure_ascii=False))
    status = 1
raise SystemExit(status)
