"""Original absent-only selected Share fixture materializer and inert two-phase generation controls; no generator or manager invocation."""
import argparse, base64, datetime, hashlib, json, os, pathlib, re, signal, stat, subprocess, sys, tarfile, time

ROOT = pathlib.Path('/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3')
UPLOAD = pathlib.Path('/Users/m1/sentinelx/uploads/shortcuts-share-e959-1f1-3be487f3/stage01/SHARE-HOST-SOURCES.tar.gz')
PROFILE_UPLOAD = UPLOAD.parent / 'HANLIN-SELECTED-PROFILE.tar.gz'
CONTROL_UPLOAD = UPLOAD.parent / 'CONTROLLER-PACKET.tar.gz'
RETAINED = ROOT / 'SHARE-HOST-SOURCES.tar.gz'
PROFILE_RETAINED = ROOT / 'HANLIN-SELECTED-PROFILE.tar.gz'
CONTROL_RETAINED = ROOT / 'CONTROLLER-PACKET.tar.gz'
ARCHIVE_SHA = 'f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff'
PROFILE_ARCHIVE_SHA = '9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5'
CONTROL_ARCHIVE_SHA = None
CONTROL_ARCHIVE_BYTES = None
MANIFEST_SHA = 'a1ba4a041fe800acf4c52333139c652ad04d70529eaf78837b737890b38946b8'
CONTROL_MANIFEST_SHA = '959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e'
CONFIG_SHA = '6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c'
CAP = 64 * 1024**2
OS_MARGIN = 4 * 1024**3
ap = argparse.ArgumentParser()
ap.add_argument('--root-admission-sha256', required=True)
ap.add_argument('--peer-ledger-reference', required=True)
ap.add_argument('--peer-reserve-bytes', type=int, required=True)
ap.add_argument('--root-authority-base64', required=True)
ap.add_argument('--qualification-base64', required=True)
args = ap.parse_args()
assert re.fullmatch(r'[0-9a-f]{64}', args.root_admission_sha256)
assert args.peer_ledger_reference and args.peer_reserve_bytes >= 0
PEER = args.peer_reserve_bytes
started = time.monotonic()
created = moved = False
verified = peak = 0

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(b):
    return hashlib.sha256(b).hexdigest()

def call(argv):
    p = subprocess.run(argv, capture_output=True, text=True, timeout=3)
    if p.returncode:
        raise RuntimeError(str(argv) + ':' + p.stderr)
    return p.stdout

def sample():
    vm = call(['/usr/bin/vm_stat'])
    page = int(re.search(r'page size of (\d+)', vm).group(1))
    def n(x):
        return int(re.search(re.escape(x) + r':\s+(\d+)', vm).group(1))
    disk = os.statvfs('/Users/m1/builds')
    return {'utc': utc(), 'freeBytes': disk.f_bavail * disk.f_frsize,
            'pressure': int(call(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'])),
            'availableBytes': (n('Pages free') + n('Pages inactive')) * page,
            'swapouts': n('Swapouts'), 'pageSize': page, 'rawVMStat': vm}

def allocated(path):
    if not path.exists():
        return 0
    total = path.lstat().st_blocks * 512
    if path.is_dir():
        for base, dirs, files in os.walk(path, followlinks=False):
            for name in dirs + files:
                total += (pathlib.Path(base) / name).lstat().st_blocks * 512
    return total

def scope_bytes():
    return allocated(ROOT) + allocated(UPLOAD.parent)

def check_cap():
    global peak
    value = scope_bytes()
    peak = max(peak, value)
    if value > CAP:
        raise RuntimeError('OWN_STAGE_64_MIB_CAP')
    return value

def deadline(signum, frame):
    raise TimeoutError('Original source staging30s deadline')

signal.signal(signal.SIGALRM, deadline)
signal.alarm(30)
result = {'scope': 'SDK_SELECTED_SHARE_SOURCE_AND_INERT_GENERATION_CONTROL_MATERIALIZATION_ONLY',
          'sourceCommit': '1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8',
          'owner': '/root/miniapps_share', 'agentID': 'agent-9c293c1cf55e4140a146da3aff2a16c1',
          'conversationID': 'conv-3be487f363704f81bcec61339386b15f',
          'rootAdmissionSHA256': args.root_admission_sha256,
          'peerLedgerReference': args.peer_ledger_reference,
          'startedAtUTC': utc(), 'pid': os.getpid(), 'pgid': os.getpgrp(), 'uid': os.getuid(),
          'root': str(ROOT), 'upload': str(UPLOAD), 'archiveSHA256': ARCHIVE_SHA,
          'stageCapBytes': CAP, 'peerReserveBytes': PEER, 'osMarginBytes': OS_MARGIN,
          'gitInvocations': 0, 'install': False, 'resolve': False,
          'compileExecuted': False, 'testsExecuted': 0, 'deviceAction': False}
try:
    assert os.getuid() == 501
    assert not os.path.lexists(ROOT), 'Target must be absent'
    for path in [ROOT.parent, pathlib.Path('/Users/m1')]:
        assert path.is_dir() and not path.is_symlink() and path.resolve() == path and path.stat().st_uid == 501
    assert UPLOAD.parent.resolve() == UPLOAD.parent and UPLOAD.parent.stat().st_uid == 501
    assert {p.name for p in UPLOAD.parent.iterdir()} == {UPLOAD.name, PROFILE_UPLOAD.name, CONTROL_UPLOAD.name}
    info = UPLOAD.lstat()
    assert stat.S_ISREG(info.st_mode) and not UPLOAD.is_symlink() and info.st_uid == 501 and info.st_nlink == 1
    assert info.st_size == 85267 and sha(UPLOAD.read_bytes()) == ARCHIVE_SHA
    profile_info = PROFILE_UPLOAD.lstat()
    assert stat.S_ISREG(profile_info.st_mode) and not PROFILE_UPLOAD.is_symlink() and profile_info.st_uid == 501 and profile_info.st_nlink == 1
    assert profile_info.st_size == 17536936 and sha(PROFILE_UPLOAD.read_bytes()) == PROFILE_ARCHIVE_SHA
    control_info = CONTROL_UPLOAD.lstat()
    assert stat.S_ISREG(control_info.st_mode) and not CONTROL_UPLOAD.is_symlink() and control_info.st_uid == 501 and control_info.st_nlink == 1
    assert type(CONTROL_ARCHIVE_BYTES) is int and 0 < CONTROL_ARCHIVE_BYTES <= 4 * 1024**2
    assert re.fullmatch(r'[0-9a-f]{64}', CONTROL_ARCHIVE_SHA or '')
    assert control_info.st_size == CONTROL_ARCHIVE_BYTES and sha(CONTROL_UPLOAD.read_bytes()) == CONTROL_ARCHIVE_SHA
    assert control_info.st_dev == profile_info.st_dev == info.st_dev
    assert info.st_dev == ROOT.parent.stat().st_dev, 'Archive move must remain on the same filesystem'
    with tarfile.open(CONTROL_UPLOAD, 'r:gz') as archive:
        contract_bytes = archive.extractfile('controller/qualification_contract.py').read()
    assert len(contract_bytes) == 13171 and sha(contract_bytes) == 'f2fd3e1d7a4c47ccbd37055274c6cc5d8e5e17ccffd6f6357890cf4aea9f653f'
    contract = {'__name__': 'sdk_qualified_stage_contract', '__file__': str(CONTROL_UPLOAD)}
    exec(compile(contract_bytes, str(CONTROL_UPLOAD) + ':qualification_contract.py', 'exec'), contract)
    authority_raw, authority = contract['root_authority'](args.root_authority_base64, args.root_admission_sha256,
        'SDK_SELECTED_SHARE_STAGE_ONLY', PEER, args.peer_ledger_reference)
    assert authority['sourceManifestSHA256'] == MANIFEST_SHA and authority['sourcePacketSHA256'] == ARCHIVE_SHA
    assert authority['profilePacketSHA256'] == PROFILE_ARCHIVE_SHA
    assert authority['controllerPacketSHA256'] == CONTROL_ARCHIVE_SHA and authority['controllerConfigSHA256'] == CONFIG_SHA
    assert re.fullmatch(r'[0-9a-f]{64}', authority['qualificationRootAcceptanceSHA256'] or '')
    qualification_raw = base64.b64decode(args.qualification_base64, validate=True)
    qualification = contract['verify_qualification'](qualification_raw, authority['qualificationSHA256'], authority['hostname'], True)
    result['installedQualificationSHA256'] = authority['qualificationSHA256']
    result['qualificationRootAcceptanceSHA256'] = authority['qualificationRootAcceptanceSHA256']
    result['currentPeerMinimumBytes'] = authority['minimumPeerReserveBytes']
    result['currentPeerLedgerSHA256'] = authority['currentPeerLedgerSHA256']
    result['hostname'] = authority['hostname']
    result['managerImported'] = False
    result['maintenanceExecuted'] = False
    result['leaseWritten'] = False
    first = sample()
    result['first'] = first
    time.sleep(1)
    second = sample()
    result['second'] = second
    assert first['pressure'] == second['pressure'] == 1
    assert min(first['availableBytes'], second['availableBytes']) >= 4 * 1024**3
    assert first['swapouts'] == second['swapouts']
    assert min(first['freeBytes'], second['freeBytes']) >= PEER + OS_MARGIN + CAP
    check_cap()
    with tarfile.open(CONTROL_UPLOAD, 'r:gz') as archive:
        manifest_bytes = archive.extractfile('SOURCE-MANIFEST.json').read()
    assert len(manifest_bytes) == 599897 and sha(manifest_bytes) == MANIFEST_SHA
    source_manifest = json.loads(manifest_bytes)
    assert source_manifest['baseCommit'] == result['sourceCommit'] and source_manifest['hanlinCommit'] == 'e959c3d227f2e078b1d9618e76f80221d9eac81f'
    assert source_manifest['sourceClosureSHA256'] == '340bd7f900c4c0d51e771b3d421c13463c02f46caed0cf299ed3ab2701052a54'
    assert source_manifest['actualGeneration'] is False
    source_rows = source_manifest['files']
    assert len(source_rows) == source_manifest['counts']['files'] == 1257
    assert source_manifest['newOutputRootsOnly'] == ['sdk/Examples/ActionsLab/Generated/Host', 'sdk/Examples/ActionsLab/Generated/ComposeShare', 'sdk/Examples/ActionsLab/Generated/ComposeAction', 'sdk/Examples/ActionsLab/Generated/SpotlightPreview', 'sdk/Examples/ActionsLab/iTorahActionsLab.xcodeproj']
    assert source_manifest['inputRootsOnly'] == ['sdk', 'hanlin-fixture']
    assert source_manifest['protectedPreparedSubtree'] == 'sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab'
    assert all(row['mutableByOriginalGenerator'] is False for row in source_rows)
    assert all(not (row['path'] == prefix or row['path'].startswith(prefix + '/')) for row in source_rows for prefix in source_manifest['newOutputRootsOnly'])
    expected = {row['path']: row for row in source_rows}
    assert len(expected) == len({name.casefold() for name in expected}) == 1257
    assert sum(row['bytes'] for row in source_rows) == source_manifest['counts']['sourceBytes'] == 38073635
    host_rows = [row for row in source_rows if row['role'] not in ('installed-selected-target-source', 'accepted-installed-profile-or-receipt')]
    profile_rows = [row for row in source_rows if row['role'] in ('installed-selected-target-source', 'accepted-installed-profile-or-receipt')]
    assert len(host_rows) == 53 and len(profile_rows) == 1204
    blobs = {}
    for archive_path, selected_rows, count, byte_count in ((UPLOAD, host_rows, 53, 346357), (PROFILE_UPLOAD, profile_rows, 1204, 37727278)):
        with tarfile.open(archive_path, 'r:gz') as archive:
            members = archive.getmembers()
            names = [m.name for m in members]
            assert len(names) == len(set(names)) == len({x.casefold() for x in names}) == count
            for member in members:
                path = pathlib.PurePosixPath(member.name)
                assert member.isfile() and not member.issym() and not member.islnk()
                assert not path.is_absolute() and '..' not in path.parts and path.as_posix() == member.name
                assert member.mode in (0o644, 0o755) and 0 <= member.size < 8 * 1024**2
            selected = {row['path']: row for row in selected_rows}
            assert len(selected) == count and set(names) == set(selected)
            assert sum(row['bytes'] for row in selected_rows) == sum(member.size for member in members) == byte_count
            for member in members:
                b = archive.extractfile(member).read()
                row = selected[member.name]
                assert len(b) == member.size == row['bytes'] and sha(b) == row['sha256'] and member.mode == row['mode']
                assert member.name not in blobs
                blobs[member.name] = b
    assert set(blobs) == set(expected)
    with tarfile.open(CONTROL_UPLOAD, 'r:gz') as archive:
        members = archive.getmembers()
        names = [m.name for m in members]
        assert len(names) == len(set(names)) == len({x.casefold() for x in names}) == 8
        for member in members:
            path = pathlib.PurePosixPath(member.name)
            assert member.isfile() and not member.issym() and not member.islnk()
            assert not path.is_absolute() and '..' not in path.parts and path.as_posix() == member.name
            assert member.mode == 0o644 and 0 <= member.size < 8 * 1024**2
        control_manifest_bytes = archive.extractfile('CONTROLLER-MANIFEST.json').read()
        assert len(control_manifest_bytes) == 2106 and sha(control_manifest_bytes) == CONTROL_MANIFEST_SHA
        control_manifest = json.loads(control_manifest_bytes)
        assert control_manifest['owner'] == result['owner'] and control_manifest['sourceCommit'] == result['sourceCommit']
        assert control_manifest['destination'] == str(ROOT) and control_manifest['sourceManifestSHA256'] == MANIFEST_SHA
        assert control_manifest['sourcePacketSHA256'] == ARCHIVE_SHA and control_manifest['profilePacketSHA256'] == PROFILE_ARCHIVE_SHA and control_manifest['sourceClosureSHA256'] == '340bd7f900c4c0d51e771b3d421c13463c02f46caed0cf299ed3ab2701052a54'
        assert all(control_manifest[k] is False for k in ['nativeBuildAuthorized', 'nativeTestAuthorized', 'generationAuthorized', 'checkAuthorized'])
        controls = control_manifest['files']
        assert len(controls) == control_manifest['fileCount'] == 7
        assert {row['path'] for row in controls} == {'controller/run_native.py', 'controller/phase_guard.py', 'controller/resource_probe.py', 'controller/qualification_contract.py', 'controller/RUN_CONFIG.json', '.storage-pin', 'SOURCE-MANIFEST.json'}
        control_expected = {row['path']: row for row in controls}
        assert len(control_expected) == 7 and set(names) == set(control_expected) | {'CONTROLLER-MANIFEST.json'}
        assert sum(row['bytes'] for row in controls) == control_manifest['totalBytes'] == 650752
        assert sum(member.size for member in members) == 652858
        control_expected['CONTROLLER-MANIFEST.json'] = {'path': 'CONTROLLER-MANIFEST.json', 'bytes': 2106, 'sha256': CONTROL_MANIFEST_SHA, 'mode': 0o644}
        assert not (set(expected) & set(control_expected))
        for member in members:
            b = archive.extractfile(member).read()
            row = control_expected[member.name]
            assert len(b) == member.size == row['bytes'] and sha(b) == row['sha256'] and member.mode == row['mode']
            blobs[member.name] = b
        expected.update(control_expected)
    assert len(expected) == len(blobs) == 1265
    # These two immutable actual proofs are supplied by Root, not fabricated by this packet.
    for name, b in [('admission/INSTALLED-QUALIFICATION.json', qualification_raw), ('admission/STAGE-AUTHORITY.json', authority_raw)]:
        assert name not in expected and 0 < len(b) <= 65536
        expected[name] = {'path': name, 'bytes': len(b), 'sha256': sha(b), 'mode': 0o644}
        blobs[name] = b
    assert blobs['.storage-pin'] == contract['PIN']
    blobs = {'.storage-pin': blobs['.storage-pin'], **{name: b for name, b in blobs.items() if name != '.storage-pin'}}
    assert len(expected) == len(blobs) == 1267
    rows = list(expected.values())
    assert sha(blobs['controller/RUN_CONFIG.json']) == CONFIG_SHA
    cfg = json.loads(blobs['controller/RUN_CONFIG.json'])
    assert cfg['sourceCommit'] == result['sourceCommit'] and cfg['owner'] == result['owner']
    assert cfg['sourceManifestSHA256'] == MANIFEST_SHA and cfg['sourcePacketSHA256'] == ARCHIVE_SHA
    assert cfg['profilePacketSHA256'] == PROFILE_ARCHIVE_SHA and cfg['hanlinCommit'] == 'e959c3d227f2e078b1d9618e76f80221d9eac81f'
    assert cfg['sourceClosureSHA256'] == '340bd7f900c4c0d51e771b3d421c13463c02f46caed0cf299ed3ab2701052a54'
    assert all(cfg[k] is False for k in ['nativeBuildAuthorized', 'nativeTestAuthorized', 'runtimeAuthorized'])
    assert set(cfg['phases']) == {'generate', 'overlay'}
    for phase in cfg['phases'].values():
        assert phase == {'authorized': False, 'rootAdmissionSHA256': None, 'peerLedgerReference': None, 'minimumPeerReserveBytes': None, 'currentPeerLedgerSHA256': None}
    assert all(value is None for value in cfg['acceptedStage'].values())
    assert all(value is None for value in cfg['acceptedGeneration'].values())
    assert all(value is None for value in cfg['acceptedQualification'].values())
    assert all(value is None for value in cfg['acceptedManualContext'].values())
    assert cfg['globalMaintenanceAuthorized'] is False and cfg['handwrittenLeaseAuthorized'] is False
    assert cfg['currentNativeAllocationBytes'] == 0
    assert cfg['newGeneratedOutputRoots'] == source_manifest['newOutputRootsOnly']
    assert len(cfg['controllerFiles']) == 4
    for row in cfg['controllerFiles']:
        path = 'controller/' + row['path']
        assert path in control_expected and len(blobs[path]) == row['bytes'] and sha(blobs[path]) == row['sha256'] and row['mode'] == 0o644
    assert not os.path.lexists(ROOT)
    ROOT.mkdir(mode=0o755)
    created = True
    assert not os.path.lexists(RETAINED)
    os.rename(UPLOAD, RETAINED)
    moved = True
    assert sha(RETAINED.read_bytes()) == ARCHIVE_SHA and not os.path.lexists(UPLOAD)
    assert not os.path.lexists(PROFILE_RETAINED)
    os.rename(PROFILE_UPLOAD, PROFILE_RETAINED)
    assert sha(PROFILE_RETAINED.read_bytes()) == PROFILE_ARCHIVE_SHA and not os.path.lexists(PROFILE_UPLOAD)
    result['profileArchiveMovedIntoOwnedRoot'] = True
    assert not os.path.lexists(CONTROL_RETAINED)
    os.rename(CONTROL_UPLOAD, CONTROL_RETAINED)
    assert sha(CONTROL_RETAINED.read_bytes()) == CONTROL_ARCHIVE_SHA and not os.path.lexists(CONTROL_UPLOAD)
    for name, b in blobs.items():
        path = ROOT / name
        path.parent.mkdir(parents=True, exist_ok=True)
        assert path.parent.resolve().is_relative_to(ROOT) and not os.path.lexists(path)
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, expected[name]['mode'])
        with os.fdopen(fd, 'wb') as stream:
            stream.write(b)
        path.chmod(expected[name]['mode'])
        assert path.is_file() and not path.is_symlink() and path.stat().st_uid == 501 and path.stat().st_nlink == 1
        assert sha(path.read_bytes()) == sha(b) and stat.S_IMODE(path.stat().st_mode) == expected[name]['mode']
        verified += 1
        check_cap()
    for row in rows:
        path = ROOT / row['path']
        assert path.stat().st_size == row['bytes'] and sha(path.read_bytes()) == row['sha256']
        assert stat.S_IMODE(path.stat().st_mode) == row['mode']
    actual = {p.relative_to(ROOT).as_posix() for p in ROOT.rglob('*') if p.is_file()}
    assert actual == set(blobs) | {RETAINED.name, PROFILE_RETAINED.name, CONTROL_RETAINED.name}
    assert sha(RETAINED.read_bytes()) == ARCHIVE_SHA and sha(PROFILE_RETAINED.read_bytes()) == PROFILE_ARCHIVE_SHA and sha(CONTROL_RETAINED.read_bytes()) == CONTROL_ARCHIVE_SHA
    assert all((ROOT / name).is_dir() and not (ROOT / name).is_symlink() for name in ('sdk', 'hanlin-fixture'))
    assert not os.path.lexists(ROOT / 'execution-generate01') and not os.path.lexists(ROOT / 'execution-overlay01')
    assert all(not os.path.lexists(ROOT / path) for path in cfg['newGeneratedOutputRoots'])
    assert not os.path.lexists(ROOT / 'admission/MANUAL-CONTEXT.json')
    contract['verify_qualification'](qualification_raw, authority['qualificationSHA256'], authority['hostname'], False)
    assert json.loads((ROOT / 'controller/RUN_CONFIG.json').read_text()) == cfg
    result['sourcePacketSHA256'] = ARCHIVE_SHA
    result['profilePacketSHA256'] = PROFILE_ARCHIVE_SHA
    result['sourceManifestSHA256'] = MANIFEST_SHA
    result['controlPacketSHA256'] = CONTROL_ARCHIVE_SHA
    result['controlManifestSHA256'] = CONTROL_MANIFEST_SHA
    result['all1257SelectedInputRowsExact'] = True
    result['allFiveControlsPinAndSourceManifestRowsExact'] = True
    result['frozenPhaseFlagsRemainFalse'] = True
    result['generatedOutputRootsRemainAbsent'] = True
    result['newGeneratedOutputRoots'] = cfg['newGeneratedOutputRoots']
    result['installAuthorized'] = False
    post = sample()
    result['postflight'] = post
    assert post['pressure'] == 1 and post['availableBytes'] >= 4 * 1024**3
    assert post['swapouts'] == second['swapouts'] and post['freeBytes'] >= PEER + OS_MARGIN
    assert check_cap() + 65536 <= CAP, 'Retain bounded receipt allocation margin'
    result['status'] = 'SDK_SOURCE_STAGED_GENERATION_NOT_STARTED'
    result['payloadRowsExactCount'] = len(rows)
    result['payloadInventoryBinding'] = {'sourceManifestSHA256': MANIFEST_SHA, 'controllerManifestSHA256': CONTROL_MANIFEST_SHA}
except BaseException as exc:
    result['status'] = 'STAGE_FAILED_OR_BLOCKED'
    result['error'] = type(exc).__name__ + ': ' + str(exc)
finally:
    signal.alarm(0)
    result['finishedAtUTC'] = utc()
    result['elapsedSeconds'] = time.monotonic() - started
    result['targetCreated'] = created
    result['archiveMovedIntoOwnedRoot'] = moved
    result['verifiedWrittenFiles'] = verified
    result['observedPeakAllocatedBytes'] = peak
    result['allocatedBytesBeforeReceipt'] = scope_bytes()
    result['controllerConfigSHA256'] = CONFIG_SHA
    result['sourceDirectoryMaterialized'] = (ROOT / 'sdk').is_dir()
    if created:
        out = ROOT / 'MATERIALIZATION.json'
        b = (json.dumps(result, indent=2) + '\n').encode()
        assert len(b) < 65536
        with out.open('xb') as stream:
            stream.write(b)
        out.chmod(0o644)
        final_allocated = check_cap()
        print(json.dumps({'status': result['status'], 'receiptPath': str(out),
                          'receiptSHA256': sha(out.read_bytes()), 'finalAllocatedBytes': final_allocated,
                          'verifiedFiles': verified, 'gitInvocations': 0,
                          'error': result.get('error')}), flush=True)
    else:
        print(json.dumps(result), flush=True)
sys.exit(0 if result['status'] == 'SDK_SOURCE_STAGED_GENERATION_NOT_STARTED' else 1)
