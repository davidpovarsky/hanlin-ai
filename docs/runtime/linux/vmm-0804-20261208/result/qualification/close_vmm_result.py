"""Retain one completed original VMM run without executing its consumer again."""
from pathlib import Path
import base64
import datetime
import hashlib
import json
import os
import shutil
import stat
import subprocess
import zipfile

BASE = Path('/Users/m1/builds/hanlin-linux-vmm-0804-ff770f81')
WORK = BASE / 'run-r1'
SOURCE = BASE / 'source'
CONTROLLER = '0cfdf2c73008f65d351d37652cf6d51636f43517'
PACKAGE = '12384d711b95fce50da5ec43acba78e3be45c0b6'
CONVERSATION = 'conv-ff770f81be75451e8b0afb40f1d7e7da'
CLOSED = BASE / 'closed-r1'


def digest(path):
    value = hashlib.sha256()
    with path.open('rb') as file:
        for block in iter(lambda: file.read(1024 * 1024), b''):
            value.update(block)
    return value.hexdigest()


def read(path, maximum=8 * 1024 ** 2):
    info = path.lstat()
    assert stat.S_ISREG(info.st_mode) and info.st_size <= maximum, path
    return json.loads(path.read_text(), parse_constant=lambda x: (_ for _ in ()).throw(ValueError(x)))


def save(path, value):
    assert not path.exists(), path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


def copy(source, target, expected=None):
    assert source.is_file() and not source.is_symlink(), source
    target.parent.mkdir(parents=True, exist_ok=True)
    assert not target.exists(), target
    before = digest(source)
    assert expected is None or before == expected, source
    shutil.copyfile(source, target)
    assert digest(source) == before == digest(target), source


def git(*args, directory=SOURCE):
    return subprocess.check_output(['git', '-C', str(directory), *args], text=True, timeout=10).strip()


def main():
    assert git('rev-parse', 'HEAD') == CONTROLLER
    assert git('status', '--porcelain') == ''
    assert not CLOSED.exists()
    summary_path = WORK / 'receipts/vmm-summary.json'
    summary = read(summary_path)
    assert summary['status'] == 'EXECUTED_PASS' and summary['source_commit'] == CONTROLLER
    assert summary['check_count'] == 12 and len(summary['checks']) == 12
    assert summary['source_hashes_unchanged'] is True
    assert all(row['status'] == 'passed' for row in summary['checks'])
    assert summary['consumed_identity']['verified'] is True
    assert summary['consumed_identity']['revision'] == PACKAGE
    assert summary['link_proof']['status'] == 'VERIFIED_SCOPED_ABSENCE'
    assert all(summary[key] is False for key in ('product_acceptance', 'physical_device_acceptance',
                'distribution_allowed', 'license_accepted', 'security_accepted', 'automatic_retry'))

    # Only the already launched controller's observed identities are examined.
    table_text = subprocess.check_output(['/bin/ps', '-axo', 'pid=,lstart='], text=True, timeout=5,
                                        env={'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'})
    table = {}
    for line in table_text.splitlines():
        fields = line.split()
        if len(fields) == 6:
            table[int(fields[0])] = ' '.join(fields[1:])
    resources = {}
    identity_rows = []
    for stem in ('vmm-build', 'vmm-runtime'):
        resource = read(WORK / ('receipts/' + stem + '-resource-summary.json'))
        assert resource['reason'] is None and resource['thread_closed'] is True and resource['samples'] > 0
        samples_path = WORK / ('receipts/' + stem + '-resources.jsonl')
        assert digest(samples_path) == resource['samples_sha256']
        samples = [json.loads(line) for line in samples_path.read_text().splitlines() if line]
        assert len(samples) == resource['samples'] and all('telemetry_error' not in row for row in samples)
        resources[stem] = {
            'samples': len(samples), 'observed_peak_owned_rss_bytes': max(row['group_rss_bytes'] for row in samples),
            'observed_maximum_owned_allocated_bytes': max(row['owned_allocated_bytes'] for row in samples),
            'observed_minimum_host_free_bytes': min(row['free_disk_bytes'] for row in samples),
            'observed_minimum_memory_free_percent': min(row['memory_pressure']['free_percent'] for row in samples if 'memory_pressure' in row),
            'reason': resource['reason'], 'thread_closed': resource['thread_closed'],
            'sample_scope': 'Sampled operational watchdog; not a continuous peak or CPU quota.'}
        identities = [resource['owned_identity'], *resource['known_descendants'].values()]
        for item in identities:
            observed = table.get(item['pid'])
            assert observed != item['started'], 'owned process remains: ' + str(item['pid'])
            identity_rows.append({'phase': stem, 'pid': item['pid'], 'recorded_start': item['started'],
                                  'observed_start': observed, 'original_identity_absent': True})

    CLOSED.mkdir()
    save(CLOSED / '.storage-pin', {'owner': '/root/mac2_inventory', 'conversation_id': CONVERSATION,
                                  'purpose': 'closed original VMM 0804 r1 private evidence; no upload by this agent'})
    for path in sorted((WORK / 'receipts').rglob('*')):
        if path.is_file():
            copy(path, CLOSED / 'receipts' / path.relative_to(WORK / 'receipts'))
    for path in sorted((BASE / 'qualification').rglob('*')):
        if path.is_file():
            copy(path, CLOSED / 'qualification' / path.relative_to(BASE / 'qualification'))
    for item in read(BASE / 'private-inputs-closure.json')['files']:
        path = Path(item['path'])
        assert path.stat().st_size == item['sizeBytes']
        copy(path, CLOSED / 'qualified' / path.relative_to(BASE), item['sha256'])
    copy(BASE / 'private-inputs-closure.json', CLOSED / 'qualified/private-inputs-closure.json')
    copy(WORK / 'alpine-minirootfs-3.25.0-aarch64.tar.gz', CLOSED / 'inputs/alpine-minirootfs-3.25.0-aarch64.tar.gz',
         'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672')
    for path in sorted((WORK / 'verified-candidate-inputs').glob('*.zip')):
        asset = read(BASE / 'vmm-spec.json')['upstream']['assets'][path.name.removesuffix('.xcframework.zip')]
        copy(path, CLOSED / 'inputs' / path.name, asset['sha256'])
    copy(SOURCE / 'docs/runtime/linux/upstream-provenance-20261208.json', CLOSED / 'qualified/prior-rootfs-provenance.json',
         'a8f03344744915ec623bf0f114fb766022a92e44e6cac40aad0180c92a08a6e0')
    for name, sha in summary['source_files_sha256'].items():
        copy(SOURCE / 'Scripts/Runtime/linux-poc' / name, CLOSED / 'controller' / name, sha)
    copy(SOURCE / 'Scripts/Runtime/linux-poc/test_vmm.py', CLOSED / 'controller/test_vmm.py',
         'dacd1c0ca0e5767279d7604758219801f3284a66f9655f28e52d85dd4bb56cac')
    copy(WORK / 'Package.swift', CLOSED / 'consumer/Package.swift', summary['source_files_sha256']['vmm/Package.swift'])
    copy(WORK / 'Package.resolved', CLOSED / 'consumer/Package.resolved', summary['consumed_identity']['resolved_sha256'])
    binary = Path(summary['execution']['command'][7])
    assert binary == WORK / 'build/out/Products/Release/HanlinLinuxVMMPOC'
    copy(binary, CLOSED / 'consumer/HanlinLinuxVMMPOC', summary['binary_sha256'])
    copy(WORK / 'guest-root/swipterm.json', CLOSED / 'consumer/observed-root-metadata.json')

    checkout = WORK / 'build/checkouts/SwiptermKit'
    assert git('rev-parse', 'HEAD', directory=checkout) == PACKAGE
    assert git('status', '--porcelain', directory=checkout) == ''
    source_tar = CLOSED / 'inputs/SwiptermKit-12384d711b95-source.tar'
    subprocess.run(['git', '-C', str(checkout), 'archive', '--format=tar', '--output=' + str(source_tar), PACKAGE],
                   check=True, timeout=15)
    assert source_tar.stat().st_size < 16 * 1024 ** 2
    copy(checkout / 'Package.swift', CLOSED / 'consumer/upstream-Package.swift',
         '442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf')

    worker = next(row for row in summary['checks'] if row['check'] == 'concurrent_process_barrier')
    data = base64.b64decode(worker['workers_jsonl_base64'], validate=True)
    assert hashlib.sha256(data).hexdigest() == worker['workers_jsonl_sha256']
    (CLOSED / 'decoded').mkdir()
    (CLOSED / 'decoded/concurrent-workers.jsonl').write_bytes(data)
    metadata = {path.name: {'logical_bytes': path.stat().st_size, 'allocated_bytes': path.stat().st_blocks * 512,
                            'included_in_archive': False, 'content_hashed': False}
                for path in (WORK / 'guest-root').iterdir() if path.is_file() and path.name != 'swipterm.json'}
    closeout = {'schema': 1, 'at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
                'status': 'CLOSED_EXECUTED_PASS', 'conversation_id': CONVERSATION,
                'source_commit': CONTROLLER, 'job_id': 'job_3728b4051e1f',
                'summary_sha256': digest(summary_path), 'binary_sha256': summary['binary_sha256'],
                'binary_bytes': binary.stat().st_size, 'source_hashes_unchanged': True,
                'check_count': 12, 'resources': resources, 'final_owned_allocated_bytes': summary['owned_allocated_bytes'],
                'post_exit_identity_check': identity_rows,
                'unarchived_mutable_guest_files': metadata,
                'limitations': ['One macOS host run, not iOS or physical-device proof.',
                    'Native kernel product/accessor is absent from this binary; common LibSwipterm native-support code may remain.',
                    'Actual signed Alpine package/import is qualified, not a conventional APK transaction or a kernel source rebuild.',
                    'Only the fixture TCP/UDP port38465 forwarding is explicitly disabled; network confinement is unproved.',
                    'Observed host free disk increased during execution; no cleanup by this lane and no causal attribution.',
                    'The writable guest disk and sparse preboot snapshot remain pinned in run-r1, outside this input/evidence archive.',
                    'Timings and sampled resource values describe this one run; no benchmark, routing, energy or device acceptance.',
                    'GPL, package vulnerabilities, product and distribution gates remain unresolved.'],
                'product_acceptance': False, 'physical_device_acceptance': False, 'distribution_allowed': False,
                'license_accepted': False, 'security_accepted': False, 'performance_accepted': False}
    save(CLOSED / 'closeout.json', closeout)
    files = [{'path': str(path.relative_to(CLOSED)), 'bytes': path.stat().st_size, 'sha256': digest(path)}
             for path in sorted(CLOSED.rglob('*')) if path.is_file()]
    save(CLOSED / 'manifest.json', {'schema': 1, 'scope': 'Private exact binary, authenticated inputs, consumed source, and raw evidence; no distribution clearance',
                                   'files': files, 'total_bytes': sum(item['bytes'] for item in files)})
    archive = BASE / 'vmm-0804-r1-closed.zip'
    assert not archive.exists()
    with zipfile.ZipFile(archive, 'x', compression=zipfile.ZIP_DEFLATED, compresslevel=1) as target:
        for path in sorted(CLOSED.rglob('*')):
            if path.is_file():
                compression = zipfile.ZIP_STORED if path.suffix in ('.zip', '.gz', '.apk') else zipfile.ZIP_DEFLATED
                target.write(path, str(path.relative_to(CLOSED)), compress_type=compression, compresslevel=1)
    assert archive.stat().st_size < 160 * 1024 ** 2
    with zipfile.ZipFile(archive) as value:
        assert value.testzip() is None
        expected_names = {item['path'] for item in files} | {'manifest.json'}
        assert set(value.namelist()) == expected_names and len(value.namelist()) == len(expected_names)
        for item in files:
            member_hash = hashlib.sha256()
            with value.open(item['path']) as member:
                for block in iter(lambda: member.read(1024 * 1024), b''):
                    member_hash.update(block)
            assert member_hash.hexdigest() == item['sha256']
    archive_receipt = {'status': 'LOCAL_CLOSED_ARCHIVE_VERIFIED_NO_UPLOAD', 'path': str(archive),
                       'bytes': archive.stat().st_size, 'sha256': digest(archive),
                       'manifest_sha256': digest(CLOSED / 'manifest.json'), 'closeout_sha256': digest(CLOSED / 'closeout.json'),
                       'files': len(files) + 1, 'total_payload_bytes': sum(item['bytes'] for item in files),
                       'crc_verified': True, 'every_manifest_payload_sha256_verified': True,
                       'published_to_git': False, 'uploaded': False}
    save(BASE / 'closed-r1-archive.json', archive_receipt)
    for path in sorted(CLOSED.rglob('*'), reverse=True):
        path.chmod(0o555 if path.is_dir() else 0o444)
    CLOSED.chmod(0o555)
    archive.chmod(0o444)
    assert git('rev-parse', 'HEAD') == CONTROLLER and git('status', '--porcelain') == ''
    print(json.dumps({'archive': archive_receipt, 'closeout': closeout}, indent=2))


if __name__ == '__main__':
    main()
