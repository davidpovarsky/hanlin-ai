"""Source-smoke wrapper controls only; mocked invocation never counts as native acceptance."""

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location('source_poc', ROOT / 'Scripts/Runtime/swipterm-source-poc.py')
poc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(poc)
EXECUTION = {'GITHUB_REPOSITORY': 'davidpovarsky/hanlin-ai', 'GITHUB_SHA': 'a' * 40,
             'GITHUB_RUN_ID': '1234', 'GITHUB_RUN_ATTEMPT': '1'}
TEMPLATE = '''// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinLinuxUpstreamPOC", dependencies: [
    .package(url: "https://github.com/swipt-automation/SwiptermKit.git",
             revision: "3ddefa0506f162e45c7191497f959726c9530334")
], targets: [.executableTarget(name: "HanlinLinuxUpstreamPOC", dependencies: [
    .product(name: "SwiptermKit", package: "SwiptermKit"),
    .product(name: "SwiptermKernel", package: "SwiptermKit")])])
'''
PRODUCER_MANIFEST = '''.binaryTarget(name: "LibSwipterm", path: "Frameworks/LibSwipterm.xcframework"),
.binaryTarget(name: "LibSwiptermKernel", path: "Frameworks/LibSwiptermKernel.xcframework")'''


def functional_rows():
    names = ['jitless', 'rootfs', 'native_boot', 'concurrent_process_barrier', 'process_pty_exit',
             'file_roundtrip', 'host_mount_boundary', 'guest_loopback', 'cancel_process',
             'suspend_resume', 'shutdown', 'poc']
    rows = [{'check': name, 'status': 'passed'} for name in names]
    rows[0].update(enabled=False, prepared=False)
    rows[2].update(kernel_mode='native', device_kind='macOS_host_not_iOS')
    rows[3].update(count=8, all_ready_before_release=True)
    rows[-1].update(g0='blocked_external_license_model', g1='incomplete_physical_device_and_rebuild')
    return rows


class FunctionalCheckTests(unittest.TestCase):
    def test_complete_all_phase_keeps_canonical_incomplete_gate_wording(self):
        result = poc.validate_functional_checks(functional_rows())
        self.assertEqual(len(result), 12)
        self.assertEqual(result['poc']['g1'], 'incomplete_physical_device_and_rebuild')

    def test_zero_or_partial_checks_cannot_pass(self):
        for rows in ([], functional_rows()[:-1], functional_rows()[1:]):
            with self.subTest(length=len(rows)), self.assertRaises(poc.EvidenceError):
                poc.validate_functional_checks(rows)

    def test_failed_or_duplicate_check_cannot_pass(self):
        rows = functional_rows()
        rows[7]['status'] = 'failed'
        with self.assertRaises(poc.EvidenceError):
            poc.validate_functional_checks(rows)
        with self.assertRaises(poc.EvidenceError):
            poc.validate_functional_checks(functional_rows() + [functional_rows()[-1]])

    def test_jit_or_wrong_kernel_or_incomplete_barrier_is_not_accepted(self):
        for index, change in ((0, {'enabled': True}), (0, {'prepared': True}),
                              (2, {'kernel_mode': 'published-mock'}), (3, {'count': 7})):
            rows = functional_rows()
            rows[index].update(change)
            with self.subTest(change=change), self.assertRaises(poc.EvidenceError):
                poc.validate_functional_checks(rows)

    def test_temporary_manifest_uses_one_local_dependency_and_preserves_products(self):
        result = poc.local_consumer_manifest(TEMPLATE, Path('/isolated/source'))
        self.assertIn('.package(name: "SwiptermKit", path: "/isolated/source")', result)
        self.assertNotIn('https:', result)
        self.assertNotIn('revision:', result)
        self.assertEqual(result.count('.product('), 2)

    def test_an_additional_remote_dependency_is_rejected(self):
        with self.assertRaises(poc.EvidenceError):
            poc.local_consumer_manifest(TEMPLATE + '\n.package(url: "https://unrelated.invalid")', Path('/source'))


class SourceWrapperTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='hanlin-functional-wrapper-control-')
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.source = self.root / 'source'
        (self.source / 'build').mkdir(parents=True)
        self.output = self.root / 'evidence'
        self.output.mkdir()
        self.canonical = self.root / 'canonical'
        (self.canonical / 'Sources/HanlinLinuxUpstreamPOC').mkdir(parents=True)
        (self.canonical / 'Sources/HanlinLinuxUpstreamPOC/main.swift').write_text('// portable mocked control fixture, not an executable test\n')
        (self.canonical / 'run_poc.py').write_text('# portable mocked control fixture\n')
        (self.canonical / 'Package.swift').write_text(TEMPLATE)
        (self.canonical / 'Package.resolved').write_text('release pin must not be copied')
        (self.source / 'Package.swift').write_text(PRODUCER_MANIFEST)
        self.workspace = self.root / 'functional-workspace'
        self.env = patch.dict(os.environ, EXECUTION)
        self.env.start()
        self.addCleanup(self.env.stop)
        self.receipt = {'stage': 'native', 'status': 'BUILT', 'sourceRevision': poc.SOURCE,
                        'execution': EXECUTION, 'outputs': {}}
        for name in ('LibSwipterm', 'LibSwiptermKernel'):
            archive_path = self.source / 'build' / (name + '.xcframework.zip')
            with zipfile.ZipFile(archive_path, 'w') as archive:
                for slice_name in ('macos-arm64', 'ios-arm64', 'ios-arm64-simulator'):
                    prefix = name + '.xcframework/' + slice_name + '/' + name + '.framework/'
                    member = prefix + ('Versions/A/' if slice_name == 'macos-arm64' else '') + name
                    data = ('control fixture ' + member).encode()
                    archive.writestr(member, data)
                    target = self.source / 'Frameworks' / member
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(data)
                    if slice_name == 'macos-arm64':
                        (self.source / 'Frameworks' / prefix / name).symlink_to('Versions/A/' + name)
            self.receipt['outputs']['build/' + archive_path.name] = poc.digest(archive_path)
        poc.write_json(self.output / 'receipt.json', self.receipt)

    def test_all_six_linker_binaries_match_fresh_source_archives(self):
        self.assertEqual(len(poc.rebuilt_frameworks(self.source, self.receipt)), 6)

    def test_changed_local_framework_and_cross_run_receipt_are_rejected(self):
        path = self.source / 'Frameworks/LibSwipterm.xcframework/ios-arm64/LibSwipterm.framework/LibSwipterm'
        path.write_bytes(b'not the source archive bytes')
        with self.assertRaisesRegex(poc.EvidenceError, 'does not match'):
            poc.rebuilt_frameworks(self.source, self.receipt)
        self.receipt['execution'] = {**EXECUTION, 'GITHUB_RUN_ATTEMPT': '2'}
        with self.assertRaisesRegex(poc.EvidenceError, 'this run'):
            poc.rebuilt_frameworks(self.source, self.receipt)

    def test_swapped_linker_alias_is_rejected(self):
        alias = self.source / 'Frameworks/LibSwipterm.xcframework/macos-arm64/LibSwipterm.framework/LibSwipterm'
        alias.unlink()
        alias.write_bytes(b'other executable')
        with self.assertRaisesRegex(poc.EvidenceError, 'linker path'):
            poc.rebuilt_frameworks(self.source, self.receipt)

    def test_mocked_wrapper_uses_finite_canonical_invocation_and_retains_separate_receipts(self):
        rootfs = b'portable mocked rootfs control fixture'
        calls = []
        def invoke(command, workspace, environment, timeout, stem):
            calls.append((command, timeout, stem))
            receipt = {'exit': 0, 'timeout_seconds': timeout, 'fixture': 'mocked control only'}
            directory = workspace / 'receipts'
            if stem == 'swift-build':
                binary = workspace / 'build/bin/HanlinLinuxUpstreamPOC'
                binary.parent.mkdir(parents=True)
                binary.write_bytes(b'portable mocked linked binary control fixture')
                stdout = 'mocked control build\n'
            else:
                stdout = ''.join(json.dumps(row) + '\n' for row in functional_rows())
                (directory / 'runtime-time.log').write_text('mocked control time\n')
            (directory / (stem + '.stdout.log')).write_text(stdout)
            (directory / (stem + '.stderr.log')).write_text('')
            poc.write_json(directory / (stem + '.json'), receipt)
            return receipt
        def subprocess_run(command, **kwargs):
            if command[0] == 'curl':
                Path(command[command.index('--output') + 1]).write_bytes(rootfs)
                return SimpleNamespace(returncode=0)
            self.assertIn('--show-bin-path', command)
            return SimpleNamespace(stdout=str(self.workspace / 'build/bin') + '\n')
        runner = SimpleNamespace(ROOTFS_NAME='rootfs.tar.gz', ROOTFS_URL='https://fixture.invalid/rootfs',
                                 ROOTFS_BYTES=len(rootfs), ROOTFS_SHA256=hashlib.sha256(rootfs).hexdigest(), invoke=invoke)
        with patch.object(poc.platform, 'system', return_value='Darwin'), \
                patch.object(poc.platform, 'machine', return_value='arm64'), \
                patch.object(poc, 'run', return_value=PRODUCER_MANIFEST), \
                patch.object(poc, 'load_canonical_runner', return_value=runner), \
                patch.object(poc.subprocess, 'run', side_effect=subprocess_run):
            result = poc.functional_smoke(self.source, self.output, self.canonical, self.workspace)
        self.assertEqual([(timeout, stem) for _, timeout, stem in calls], [(180, 'swift-build'), (60, 'runtime')])
        self.assertEqual(calls[1][0][-1], 'all')
        self.assertEqual(result['status'], 'PASS')
        self.assertEqual(result['sourceBuildStatus'], 'BUILT')
        self.assertFalse(result['physicalDeviceAcceptance'])
        self.assertFalse(result['productAcceptance'])
        self.assertFalse(result['distributionAllowed'])
        self.assertIn('incomplete', result['canonicalG1'])
        self.assertFalse((self.workspace / 'Package.resolved').exists())
        self.assertEqual((self.canonical / 'Package.swift').read_text(), TEMPLATE)
        self.assertEqual((self.source / 'Package.swift').read_text(), PRODUCER_MANIFEST)
        retained = self.output / 'functional'
        self.assertTrue((retained / 'runtime.json').is_file())
        self.assertTrue((retained / 'runtime-time.log').is_file())
        self.assertTrue((retained / 'summary.json').is_file())
        self.assertEqual((retained / 'rootfs.tar.gz').read_bytes(), rootfs)
        self.assertEqual((retained / 'fixtures/allowed.txt').read_text(), 'HANLIN_ALLOWED_FIXTURE\n')
        self.assertTrue((retained / 'fixtures.json').is_file())
        self.assertEqual(result['linkedBinary'], poc.digest(self.workspace / 'build/bin/HanlinLinuxUpstreamPOC'))


if __name__ == '__main__':
    unittest.main(verbosity=2)
