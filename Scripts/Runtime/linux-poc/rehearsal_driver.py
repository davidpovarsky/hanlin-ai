"""Explicit fixture rehearsal extension of run_poc; never a production updater."""
import base64
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import stat
import subprocess

import candidate_identity as identity
import run_poc as poc

BASELINE = '3ddefa0506f162e45c7191497f959726c9530334'
CANDIDATE = '12384d711b95fce50da5ec43acba78e3be45c0b6'
PURPOSE = 'internal-update-rollback-rehearsal'
ROLES = ('baseline-write', 'candidate-update', 'rollback-read')


def require(value, message):
    if not value:
        raise RuntimeError('Rehearsal gate: ' + message)


def save_new(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('x') as stream:
        stream.write(json.dumps(value, indent=2, sort_keys=True, ensure_ascii=False) + '\n')


def read_spec(path, source):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and 0 < info.st_size <= 128 * 1024, 'bounded regular specification required')
    spec = json.loads(path.read_text())
    require(spec.get('schema') == 1 and spec.get('purpose') == PURPOSE, 'explicit fixture purpose required')
    require(set(spec.get('releases', {})) == {'baseline', 'candidate'}, 'two exact releases required')
    require(spec.get('sequence') == list(ROLES), 'one explicit old/new/rollback sequence required')
    require(spec['releases']['baseline'].get('revision') == BASELINE and spec['releases']['candidate'].get('revision') == CANDIDATE,
            'immutable historical release revisions changed')
    for release in spec['releases'].values():
        identity.validate_spec(release, source / 'Sources/HanlinLinuxUpstreamPOC/main.swift', 'rehearsal')
    return spec


def fixture(generation):
    require(generation in (1, 2), 'invalid fixture generation')
    unicode = ('שלום, Hanlin — נתוני בדיקה 🍎\n' if generation == 1 else
               'שלום, Hanlin — נתוני בדיקה 🍎\nעדכון מפורש בגרסה החדשה: café 日本語\n').encode()
    binary = bytes(range(256)) * 16 if generation == 1 else bytes(reversed(range(256))) * 16 + b'\x00\xffHANLIN_UPDATED\x00'
    values = [('נתונים-שלום.txt', unicode, 0o600 if generation == 1 else 0o640),
              ('binary.dat', binary, 0o640 if generation == 1 else 0o600),
              ('update-count', (str(generation - 1) + '\n').encode(), 0o600),
              ('generation.txt', ('owned-fixture-generation-' + str(generation) + '\n').encode(), 0o644)]
    return [{'path': '/var/lib/hanlin-rehearsal/' + name, 'base64': base64.b64encode(data).decode(),
             'sha256': hashlib.sha256(data).hexdigest(), 'mode': mode} for name, data, mode in values]


def copy_exact(source, destination, expected, maximum):
    before = source.lstat()
    require(stat.S_ISREG(before.st_mode) and 0 < before.st_size <= maximum and identity.digest(source) == expected,
            'retained original input identity mismatch: ' + str(source))
    with source.open('rb') as incoming, destination.open('xb') as outgoing:
        shutil.copyfileobj(incoming, outgoing, 1024 * 1024)
    after = source.lstat()
    require((before.st_ino, before.st_size, before.st_mtime_ns, before.st_ctime_ns) ==
            (after.st_ino, after.st_size, after.st_mtime_ns, after.st_ctime_ns) and identity.digest(destination) == expected,
            'input changed while copying')
    return {'source': str(source), 'bytes': before.st_size, 'sha256': expected}


def environment(workspace):
    temporary = workspace / 'tmp'
    temporary.mkdir(exist_ok=True)
    return {'HOME': os.environ['HOME'], 'PATH': '/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin',
            'LANG': 'en_US.UTF-8', 'LC_ALL': 'en_US.UTF-8', 'TMPDIR': str(temporary),
            'GIT_CONFIG_NOSYSTEM': '1', 'GIT_CONFIG_GLOBAL': '/dev/null', 'GIT_TERMINAL_PROMPT': '0',
            'CLANG_MODULE_CACHE_PATH': str(workspace / 'clang-cache'),
            'SWIFTPM_MODULECACHE_OVERRIDE': str(workspace / 'swift-cache')}


def prepare_package(label, release, source, work, state):
    package = work / 'packages' / label
    package.mkdir(parents=True)
    (package / 'receipts').mkdir()
    (package / 'verified-candidate-inputs').mkdir()
    swift = package / 'Sources/HanlinLinuxUpstreamPOC/main.swift'
    swift.parent.mkdir(parents=True)
    swift.write_bytes((source / 'Sources/HanlinLinuxUpstreamPOC/main.swift').read_bytes())
    template = (source / 'Package.swift').read_text()
    require(template.count(BASELINE) == 1, 'original baseline consumer pin changed')
    (package / 'Package.swift').write_text(template.replace(BASELINE, release['revision']))
    save_new(package / 'candidate-spec.json', release)
    retained = {}
    for name, asset in release['assets'].items():
        target = package / 'verified-candidate-inputs' / (name + '.xcframework.zip')
        if asset.get('source_path'):
            retained[name] = copy_exact(Path(asset['source_path']), target, asset['sha256'], asset['bytes'])
        else:
            retained[name] = identity.fetch(asset['url'], target, asset['bytes'])
        require(target.stat().st_size == asset['bytes'] and identity.digest(target) == asset['sha256'],
                'exact original archive changed; no substitute allowed')
        # Seed only this private SwiftPM cache with the already authenticated ZIP.
        # This URL-key layout is observed in the installed SwiftPM's closed 0802 cache.
        # The unchanged official manifest still supplies the checksum, and every
        # consumed extracted member is independently compared after SwiftPM builds.
        cache = package / 'spm-cache/artifacts' / re.sub(r'[^A-Za-z0-9]', '_', asset['url'])
        cache.parent.mkdir(parents=True, exist_ok=True)
        retained[name]['private_swiftpm_cache'] = copy_exact(target, cache, asset['sha256'], asset['bytes'])
    save_new(package / 'receipts/pinned-inputs.json', {'status': 'VERIFIED', 'revision': release['revision'],
             'assets': retained, 'publicTagFollowing': False, 'purpose': PURPOSE})
    state['packages'][label] = {'path': str(package), 'revision': release['revision'], 'inputReceipt': poc.digest(package / 'receipts/pinned-inputs.json')}
    return package


def build_package(label, release, package, work, state):
    env = environment(package)
    build = ['xcrun', 'swift', 'build', '--package-path', str(package), '--scratch-path', str(package / 'build'),
             '--cache-path', str(package / 'spm-cache'), '--config-path', str(package / 'spm-config'),
             '--security-path', str(package / 'spm-security'), '-c', 'release', '-j', '2']
    poc.invoke(build, package, env, 180, 'swift-build')
    discovery = subprocess.run(build + ['--show-bin-path'], env=env, cwd=package, capture_output=True, text=True, timeout=30, check=True)
    binary = Path(discovery.stdout.strip().splitlines()[-1]) / 'HanlinLinuxUpstreamPOC'
    require(binary.resolve().is_relative_to(package), 'consumer binary escaped its owned package')
    consumed = identity.verify_consumed(package, release, binary, historical_rehearsal=True)
    state['packages'][label].update(binary=str(binary), binary_sha256=consumed['binary_sha256'],
        consumed_identity_sha256=poc.digest(package / 'receipts/candidate-consumed-identity.json'))
    return binary


def canonical_probe(release, package, binary, work, rootfs):
    """Run the unchanged all-phase workload once with the already built candidate."""
    candidate = dict(release)
    candidate.pop('purpose')
    identity.validate_spec(candidate, package / 'Sources/HanlinLinuxUpstreamPOC/main.swift', 'all')
    probe = work / 'candidate-canonical-all'
    probe.mkdir()
    (probe / 'receipts').mkdir()
    spec_path = probe / 'candidate-spec.json'
    save_new(spec_path, candidate)
    fixture = probe / 'host-fixture'
    fixture.mkdir()
    (fixture / 'allowed.txt').write_text('HANLIN_ALLOWED_FIXTURE\n')
    (probe / 'outside-fixture.txt').write_text('HANLIN_OUTSIDE_FIXTURE\n')
    (fixture / 'escape-link').symlink_to(probe / 'outside-fixture.txt')
    identity.remote_identity(probe, candidate, 'before-native')
    binary_hash = poc.digest(binary)
    time_log = probe / 'receipts/runtime-time.log'
    command = ['/usr/bin/time', '-l', '-o', str(time_log), str(binary), str(rootfs), str(probe / 'guest-root'), str(fixture), 'all']
    result = poc.invoke(command, probe, environment(package), 60, 'runtime')
    rows = [json.loads(line) for line in (probe / 'receipts/runtime.stdout.log').read_text().splitlines() if line.strip()]
    result.update(schema=1, phase='all', binary_sha256=binary_hash, time_log_sha256=poc.digest(time_log), checks=rows,
                  scope='macOS_host_not_iOS', g0='not_accepted', g1='incomplete_physical_device_and_full_producer_rebuild',
                  upstream_revision=candidate['revision'], candidate_spec_sha256=poc.digest(spec_path),
                  consumed_identity_sha256=poc.digest(package / 'receipts/candidate-consumed-identity.json'),
                  candidate_identity_verified=False, reused_build=True, production_integration=False,
                  physical_device_acceptance=False, distribution_allowed=False, security_accepted=False)
    poc.write_json(probe / 'receipts/runtime.json', result)
    identity.verify_native_rows(rows)
    require(poc.digest(binary) == binary_hash, 'canonical candidate binary changed during execution')
    identity.remote_identity(probe, candidate, 'after-native')
    result['candidate_identity_verified'] = True
    poc.write_json(probe / 'receipts/runtime.json', result)
    return result


def phase_plan(role, work, rootfs, before_hash=None, after_hash=None):
    require(role in ROLES, 'unknown rehearsal role')
    before, after = work / 'snapshots/before-update.archive', work / 'snapshots/after-update.archive'
    plan = {'schema': 1, 'role': role, 'run_id': work.name + '-' + role,
            'root': str(work / 'roots' / role), 'input_archive': str(rootfs if role == ROLES[0] else before if role == ROLES[1] else after),
            'input_sha256': poc.ROOTFS_SHA256 if role == ROLES[0] else before_hash if role == ROLES[1] else after_hash,
            'expected_files': [] if role == ROLES[0] else fixture(1 if role == ROLES[1] else 2),
            'writes': fixture(1 if role == ROLES[0] else 2) if role != ROLES[2] else [],
            'output_archive': str(before if role == ROLES[0] else after) if role != ROLES[2] else None}
    if role == ROLES[2]:
        plan.update(before_archive=str(before), before_sha256=before_hash, offline_root=str(work / 'roots/offline-prior-restore'), prior_files=fixture(1))
    require(role in ROLES and plan['input_sha256'], 'missing exact phase input')
    return plan


def check_rows(role, rows):
    expected = ['rehearsal_start', 'rehearsal_import']
    expected += ['rehearsal_fixture'] * (2 if role == ROLES[1] else 1)
    expected += ['rehearsal_shutdown', 'rehearsal_offline_restore' if role == ROLES[2] else 'rehearsal_export', 'rehearsal_complete']
    require([row.get('check') for row in rows] == expected and all(row.get('status') == 'passed' for row in rows),
            'native phase receipt incomplete or failed')
    require(rows[0].get('role') == role and rows[-1].get('role') == role and rows[0].get('fresh_root') is True,
            'native role/root identity mismatch')
    require(rows[0].get('jit_enabled') is False and rows[0].get('jit_prepared') is False,
            'JIT invariant failed')
    require(rows[-1].get('fixture_only') is True and rows[-1].get('automatic_replay') is False and
            all(rows[-1].get(key) is False for key in ('product_acceptance', 'physical_device_acceptance', 'distribution_allowed')),
            'fixture-only acceptance scope changed')
    expected = [fixture(1)] if role == ROLES[0] else [fixture(1), fixture(2)] if role == ROLES[1] else [fixture(2)]
    for row, files in zip(rows[2:2 + len(expected)], expected):
        require(row.get('files') == [{'path': item['path'], 'bytes': len(base64.b64decode(item['base64'])),
                'sha256': item['sha256'], 'mode': format(item['mode'], 'o')} for item in files],
                'observed native fixture differs from the frozen expected generation')
    if role == ROLES[2]:
        require(rows[-2].get('runtime_started') is False and rows[-2].get('restored_files') == 4, 'offline recovery receipt invalid')


def run(args, source):
    spec = read_spec(args.rehearsal_spec, source)
    work = args.workspace.expanduser().absolute()
    plan = {'schema': 1, 'purpose': PURPOSE, 'sequence': list(ROLES), 'workspace': str(work),
            'revision_sequence': [BASELINE, CANDIDATE, BASELINE], 'runtime_boots': 3,
            'canonical_candidate_boots': 1, 'total_runtime_boots': 4,
            'offline_restore_boots': 0, 'automatic_replay': False, 'build_jobs': 2,
            'scope': 'owned fixture data only; all product/device/distribution gates remain false'}
    if args.dry_run:
        print(json.dumps(plan, indent=2)); return 0
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64', 'owned Apple Silicon host required')
    require(args.rootfs_archive is not None, 'use the already verified original rootfs fixture')
    require(not work.exists() and work.resolve() == work, 'new nonsymlink workspace required; no implicit retry')
    require(shutil.disk_usage(work.parent).free >= 8 * 1024**3, 'insufficient phase storage margin')
    source_head = identity.command(['git', 'rev-parse', 'HEAD'], source)['stdout'].strip()
    source_status = identity.command(['git', 'status', '--porcelain', '--untracked-files=no'], source)['stdout']
    require(not source_status.strip(), 'tracked source must be committed before execution')
    work.mkdir()
    for name in ('receipts', 'packages', 'roots', 'snapshots'):
        (work / name).mkdir()
    save_new(work / '.storage-pin', {'owner': '/root/quality_upstream', 'purpose': PURPOSE, 'created_at': poc.utc_now()})
    save_new(work / 'receipts/plan.json', plan)
    save_new(work / 'rehearsal-spec.json', spec)
    code = ['Package.swift', 'Sources/HanlinLinuxUpstreamPOC/main.swift', 'run_poc.py', 'candidate_identity.py', 'rehearsal_driver.py']
    state = {'schema': 1, 'status': 'FAILED', 'started_at': poc.utc_now(), 'packages': {}, 'phases': [], 'snapshots': {},
             'source_commit': source_head, 'tracked_source_clean_before': True,
             'source_files_sha256': {name: poc.digest(source / name) for name in code}, 'automatic_replay': False,
             'product_acceptance': False, 'physical_device_acceptance': False, 'distribution_allowed': False}
    signal.signal(signal.SIGTERM, lambda number, frame: (_ for _ in ()).throw(KeyboardInterrupt('owned rehearsal terminated')))
    phase = 'input-preparation'
    try:
        rootfs = work / poc.ROOTFS_NAME
        state['rootfs'] = copy_exact(args.rootfs_archive, rootfs, poc.ROOTFS_SHA256, poc.ROOTFS_BYTES)
        packages = {label: prepare_package(label, release, source, work, state) for label, release in spec['releases'].items()}
        # Both immutable input pairs are verified before either build.
        binaries = {}
        for label in ('baseline', 'candidate'):
            phase = 'build-' + label
            binaries[label] = build_package(label, spec['releases'][label], packages[label], work, state)
        phase = 'candidate-canonical-all'
        state['canonical_probe'] = canonical_probe(spec['releases']['candidate'], packages['candidate'], binaries['candidate'], work, rootfs)
        before_hash = after_hash = None
        for role in ROLES:
            phase = role
            label = 'candidate' if role == ROLES[1] else 'baseline'
            binary = binaries[label]
            require(poc.digest(binary) == state['packages'][label]['binary_sha256'], 'consumer changed before phase')
            spec_path = work / 'receipts' / (role + '-spec.json')
            save_new(spec_path, phase_plan(role, work, rootfs, before_hash, after_hash))
            execution = poc.invoke([str(binary), 'rehearsal', str(spec_path)], work, environment(packages[label]), 60, role)
            rows = [json.loads(line) for line in (work / 'receipts' / (role + '.stdout.log')).read_text().splitlines() if line.strip()]
            check_rows(role, rows)
            require(rows[0].get('phase_spec_sha256') == poc.digest(spec_path) and
                    rows[0].get('input_archive_sha256') == json.loads(spec_path.read_text())['input_sha256'],
                    'native phase did not consume the frozen specification/input')
            require(poc.digest(binary) == state['packages'][label]['binary_sha256'], 'consumer changed during phase')
            item = {'role': role, 'status': 'EXECUTED_PASS', 'revision': spec['releases'][label]['revision'],
                    'binary_sha256': poc.digest(binary), 'phase_spec_sha256': poc.digest(spec_path), 'execution': execution, 'rows': rows}
            save_new(work / 'receipts' / (role + '-result.json'), item)
            state['phases'].append(item)
            if role != ROLES[2]:
                archive = work / 'snapshots' / ('before-update.archive' if role == ROLES[0] else 'after-update.archive')
                export = rows[-2]
                require(archive.stat().st_size == export['bytes'] and poc.digest(archive) == export['sha256'], 'export receipt differs from closed snapshot')
                state['snapshots'][archive.name] = {'bytes': archive.stat().st_size, 'sha256': export['sha256']}
                if role == ROLES[0]: before_hash = export['sha256']
                else: after_hash = export['sha256']
            for name, expected in state['snapshots'].items():
                require(poc.digest(work / 'snapshots' / name) == expected['sha256'], 'retained snapshot changed')
        require(all(poc.digest(source / name) == expected for name, expected in state['source_files_sha256'].items()), 'frozen harness source changed')
        state.update(status='EXECUTED_PASS', scope=plan['scope'], runtime_boots=3, offline_restore_boots=0,
                     canonical_candidate_boots=1, total_runtime_boots=4)
    except BaseException as error:
        state.update(failed_phase=phase, error=type(error).__name__ + ': ' + str(error))
        raise
    finally:
        state['finished_at'] = poc.utc_now()
        save_new(work / 'receipts/rehearsal-summary.json', state)
    print(json.dumps({key: state[key] for key in ('status', 'scope', 'runtime_boots', 'offline_restore_boots', 'finished_at')}, indent=2))
    return 0
