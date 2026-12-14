"""Close the one completed pairing fixture; never compile or run an engine."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import zipfile

SOURCE = Path('/Users/m1/builds/hanlin-linux-pairing-source-ff770f81')
WORK = Path('/Users/m1/builds/hanlin-linux-pairing-0804-ff770f81')
DISPATCH = Path('/Users/m1/builds/hanlin-linux-pairing-dispatch-0804-ff770f81')
ORIGINAL = Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81')
PREPARATION = SOURCE / 'docs/runtime/linux/pairing-integration-preparation-20261208'
EVIDENCE = SOURCE / 'docs/runtime/linux/pairing-integration-0804-20261208'
CLOSED = Path('/Users/m1/builds/hanlin-linux-pairing-0804-closed-ff770f81')
ZIP = CLOSED.with_suffix('.zip')


def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('x') as f:
        f.write(json.dumps(value, indent=2, sort_keys=True) + '\n')


def copy_exact(origin, target):
    assert origin.is_file() and not origin.is_symlink(), str(origin)
    assert not target.exists(), str(target)
    target.parent.mkdir(parents=True, exist_ok=True)
    before = sha(origin)
    shutil.copyfile(origin, target)
    assert sha(target) == before == sha(origin), str(origin)
    return {'bytes': target.stat().st_size, 'sha256': before}


def inventory(root):
    result = {}
    for parent, dirs, files in os.walk(root, followlinks=False):
        for name in files + [n for n in dirs if (Path(parent) / n).is_symlink()]:
            p = Path(parent) / name
            relative = p.relative_to(root).as_posix()
            if p.is_symlink():
                value = os.readlink(p).encode()
                result[relative] = {'kind': 'symlink', 'target': value.decode(),
                                    'sha256': hashlib.sha256(value).hexdigest()}
            else:
                result[relative] = {'kind': 'file', 'bytes': p.stat().st_size, 'sha256': sha(p)}
    return result


def capture(name, command):
    value = subprocess.run(command, capture_output=True, timeout=15)
    target = EVIDENCE / 'metadata'
    target.mkdir(exist_ok=True)
    (target / (name + '.stdout')).write_bytes(value.stdout)
    (target / (name + '.stderr')).write_bytes(value.stderr)
    record = {'command': command, 'exit': value.returncode,
              'stdout_sha256': sha(target / (name + '.stdout')),
              'stderr_sha256': sha(target / (name + '.stderr'))}
    save(target / (name + '.json'), record)
    return record


def main():
    assert not EVIDENCE.exists() and not CLOSED.exists() and not ZIP.exists()
    assert subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=SOURCE, timeout=10).decode().strip() == '32d65fb4ca3ddd1893a9b5b59af616e1819285d6'
    spec = json.loads((PREPARATION / 'pairing-spec.json').read_text())
    assert sha(PREPARATION / 'pairing-spec.json') == '93a4107d117397e1c787811f73d77d6c0ecc9b10a4da6c13d989d1cb2341c60e'
    for name, checksum in spec['source_files_sha256'].items():
        assert sha(SOURCE / 'Scripts/Runtime/linux-poc' / name) == checksum
    summary_path = WORK / 'receipts/pairing-summary.json'
    assert sha(summary_path) == '3aede564537ed09ccf2aaf01b6d2c690de0ca4ca5b679a8c739f3db675e6e096'
    summary = json.loads(summary_path.read_text())
    assert summary['status'] == 'EIGHT_SYNTHETIC_LOOPBACK_TCP_CASES_PASSED'
    assert len(summary['case_results']) == 8 and all(r['status'] == 'passed' for r in summary['case_results'])
    assert (WORK / 'receipts/inputs-before.json').read_bytes() == (WORK / 'receipts/inputs-after.json').read_bytes()
    cleanup = json.loads((DISPATCH / 'owned-cleanup-and-resources.json').read_text())
    assert cleanup['ownedCleanupVerified'] and not cleanup['remainingOwnedIdentities']
    binary = WORK / 'build/out/Products/Release/HanlinLinuxUpstreamPOC'
    assert binary.stat().st_size == 35208984 and sha(binary) == summary['binary_sha256']
    assert summary['binary_sha256'] == '8cadc067f31bda78af3772df5ebba8660b2c34cfd9db37943cc5e44f1a9f5754'
    EVIDENCE.mkdir()
    selected = {}
    for base, prefix in ((WORK / 'receipts', 'raw'), (DISPATCH, 'dispatch')):
        for path in sorted(base.rglob('*')):
            if path.is_file() and path.name != '.storage-pin':
                target = EVIDENCE / prefix / path.relative_to(base)
                selected[str(target.relative_to(EVIDENCE))] = copy_exact(path, target)
    for name in ('pairing-false.json', 'pairing-true.json', 'Package.swift'):
        selected[name] = copy_exact(WORK / name, EVIDENCE / name)
    selected['frozen-spec.json'] = copy_exact(PREPARATION / 'pairing-spec.json', EVIDENCE / 'frozen-spec.json')
    selected['original-producer-receipt.json'] = copy_exact(ORIGINAL / 'evidence/native-r2/receipt.json', EVIDENCE / 'original-producer-receipt.json')
    frameworks = {}
    for name in ('LibSwipterm', 'LibSwiptermKernel'):
        original = ORIGINAL / 'upstream-source/Frameworks' / (name + '.xcframework/macos-arm64') / (name + '.framework')
        consumed = WORK / 'build/out/Products/Release' / (name + '.framework')
        original_files, consumed_files = inventory(original), inventory(consumed)
        assert original_files == consumed_files, name
        frameworks[name] = {'original_slice': str(original), 'actual_build_product': str(consumed),
                            'all_members_byte_equal': True, 'members': consumed_files}
    save(EVIDENCE / 'consumed-macos-frameworks.json', frameworks)
    metadata = {
        'codesign_display': capture('codesign-display', ['/usr/bin/codesign', '-d', '--verbose=4', str(binary)]),
        'codesign_verify': capture('codesign-verify', ['/usr/bin/codesign', '--verify', '--strict', '--verbose=2', str(binary)]),
        'xcode': capture('xcode-version', ['/usr/bin/xcodebuild', '-version']),
        'swift': capture('swift-version', ['/usr/bin/xcrun', 'swift', '--version']),
        'dynamic_dependencies': capture('dynamic-dependencies', ['/usr/bin/otool', '-L', str(binary)]),
    }
    matrix = []
    for row in summary['case_results']:
        host = json.loads((WORK / 'receipts/host' / (row['case_id'] + '.json')).read_text())
        matrix.append(dict(row, host_sent_bytes=len(bytes.fromhex(host['sent_hex'])), host_read_end=host['read_end']))
    save(EVIDENCE / 'case-matrix.json', matrix)
    assessment = {
        'schema': 1, 'status': 'EXECUTED_PASS_EIGHT_OWNED_LOOPBACK_TCP_CASES',
        'closed_at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'sentinel_job_id': 'job_214f584e0309', 'executor': 'local Mac1 standalone native fixture, not a GitHub job',
        'source_commit': '32d65fb4ca3ddd1893a9b5b59af616e1819285d6',
        'producer_revision': '3e36254af48c34214e739f5b5a0c09ae220a49ca',
        'profile': 'original-0804 local source-built frameworks',
        'original_producer_receipt_sha256': sha(EVIDENCE / 'original-producer-receipt.json'),
        'summary_sha256': sha(summary_path), 'specification_sha256': sha(PREPARATION / 'pairing-spec.json'),
        'source_files_sha256': spec['source_files_sha256'],
        'binary': {'bytes': binary.stat().st_size, 'sha256': sha(binary)},
        'operation_started_at': summary['started_at'], 'operation_finished_at': summary['finished_at'],
        'one_consumer_build_seconds': summary['build']['duration_seconds'],
        'fresh_runtime_processes': 2, 'case_count': 8, 'native_framework_producer_rebuilds': 0,
        'original_swift_wrapper_compiled_as_consumer_dependency': True,
        'raw_original_library_builds_field_scope': 'The frozen driver zero refers to Go/VMM/kernel framework producer rebuilds; normal compilation of the unchanged original Swift wrapper occurred in the consumer build.',
        'canonical_suite_replays': 0, 'automatic_retries': 0,
        'fixture_bind': '127.0.0.1', 'original_guest_gateway': '100.115.92.1', 'ports': [49151, 49152],
        'positive_control_cases_passed': 6, 'explicit_read_reset_blocks_observed': 2,
        'option_false_all_cases_transferred_exactly': True,
        'option_true_lower_port_and_unrelated_bytes_transferred_exactly': True,
        'option_true_boundary_forward_and_reverse_signatures_blocked': True,
        'original_swift_option_and_tcp_handler_boundary_observed': True,
        'partial_signature_prefix_allowed_by_original_semantics': True,
        'zero_byte_observations_are_not_a_general_guarantee': True,
        'timeout_is_not_accepted_as_a_block': True,
        'actual_build_product_frameworks_byte_equal_to_closed_original_slices': True,
        'original_inputs_before_after_byte_equal': True,
        'owned_process_and_listener_cleanup_verified': True,
        'cleanup_receipt_sha256': sha(DISPATCH / 'owned-cleanup-and-resources.json'),
        'peer_review_sha256': sha(DISPATCH / 'peer-review.json'),
        'resource_observations': cleanup['stageResourceObservations'],
        'resource_limit_scope': 'Sampled safety observations only; runtime sample counts1 and2 do not establish peak RSS or comparative performance.',
        'compiler_parallelism_scope': 'swift build -j2 controls build jobs; retained frontend commands include -num-threads10, not a two-core CPU cap.',
        'metadata': metadata,
        'security_clearance': False, 'distribution_allowed': False, 'product_acceptance': False,
        'physical_device_acceptance': False, 'iOS_acceptance': False, 'VMM_acceptance': False,
        'performance_comparison': False, 'published_binary_equivalence': False,
        'scope_limits': [
            'One local macOS native-kernel fixture with unchanged original source-built0804 libraries.',
            'Two explicit port values and eight case-specific finite TCP payloads; no all-port, UDP, IPv6, real-device or LAN claim.',
            'This observation does not close source reproduction differences, licensing or existing vulnerability findings.',
            'Raw request/reply/completion-marker bytes, greeting barrier and exact verbose nc EOF/reset/counters are retained.'
        ],
    }
    save(EVIDENCE / 'assessment.json', assessment)
    copy_exact(Path(__file__), EVIDENCE / 'close_pairing_evidence.py')
    file_manifest = {str(p.relative_to(EVIDENCE)): {'bytes': p.stat().st_size, 'sha256': sha(p)}
                     for p in sorted(EVIDENCE.rglob('*')) if p.is_file()}
    save(EVIDENCE / 'raw-manifest.json', {'schema': 1, 'files': file_manifest})
    CLOSED.mkdir(mode=0o700)
    for path in sorted(EVIDENCE.rglob('*')):
        if path.is_file():
            copy_exact(path, CLOSED / 'evidence' / path.relative_to(EVIDENCE))
    assert copy_exact(binary, CLOSED / 'executed/HanlinLinuxUpstreamPOC')['sha256'] == summary['binary_sha256']
    for name, checksum in spec['source_files_sha256'].items():
        assert copy_exact(SOURCE / 'Scripts/Runtime/linux-poc' / name, CLOSED / 'frozen-source' / name)['sha256'] == checksum
    copy_exact(WORK / 'Package.swift', CLOSED / 'frozen-source/Package.swift')
    for name in ('test_pairing.py',):
        copy_exact(SOURCE / 'Scripts/Runtime/linux-poc' / name, CLOSED / 'frozen-source' / name)
    for path in sorted(PREPARATION.rglob('*')):
        if path.is_file():
            copy_exact(path, CLOSED / 'preparation' / path.relative_to(PREPARATION))
    closed_manifest = {str(p.relative_to(CLOSED)): {'bytes': p.stat().st_size, 'sha256': sha(p)}
                       for p in sorted(CLOSED.rglob('*')) if p.is_file()}
    save(CLOSED / 'closed-manifest.json', {'schema': 1, 'files': closed_manifest,
         'input_archive_policy': 'Earlier closed source/native/rootfs artifacts are content-bound by the retained original producer receipt and input inventories; no live caches or guest images are copied.'})
    with zipfile.ZipFile(ZIP, 'x', compression=zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for path in sorted(CLOSED.rglob('*')):
            if path.is_file():
                z.write(path, path.relative_to(CLOSED).as_posix())
    with zipfile.ZipFile(ZIP) as z:
        assert z.testzip() is None
        assert len(z.infolist()) == len(closed_manifest) + 1
        for member in z.infolist():
            expected = closed_manifest.get(member.filename)
            if expected:
                assert member.file_size == expected['bytes'] and hashlib.sha256(z.read(member)).hexdigest() == expected['sha256']
    archive = {'schema': 1, 'status': 'CLOSED_SELECTED_RUN_EVIDENCE_READY_FOR_ROOT_ARCHIVE',
               'path': str(ZIP), 'bytes': ZIP.stat().st_size, 'sha256': sha(ZIP),
               'member_count': len(closed_manifest) + 1, 'all_members_CRC_and_SHA256_verified': True,
               'closed_manifest_sha256': sha(CLOSED / 'closed-manifest.json'),
               'contains_actual_executed_binary': True, 'contains_live_caches_or_guest_images': False,
               'uploaded': False, 'archive_owner': '/root'}
    save(EVIDENCE / 'archive-receipt.json', archive)
    for path in CLOSED.rglob('*'):
        if path.is_file():
            path.chmod(0o444)
    for path in sorted((p for p in CLOSED.rglob('*') if p.is_dir()), reverse=True):
        path.chmod(0o555)
    CLOSED.chmod(0o555)
    ZIP.chmod(0o444)
    print(json.dumps({'assessment_sha256': sha(EVIDENCE / 'assessment.json'),
                      'evidence': str(EVIDENCE), 'archive': archive}, indent=2))


if __name__ == '__main__':
    main()
