"""Finite receipt/routing tests; these do not claim native producer execution."""

import importlib.util
import json
import os
from pathlib import Path
import re
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
WORKFLOW = ROOT / '.github/workflows/check-runtime-dependency-updates.yml'
spec = importlib.util.spec_from_file_location('source_poc', ROOT / 'Scripts/Runtime/swipterm-source-poc.py')
poc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(poc)
EXECUTION = {'GITHUB_REPOSITORY': 'davidpovarsky/hanlin-ai', 'GITHUB_SHA': 'a' * 40,
             'GITHUB_RUN_ID': '1234', 'GITHUB_RUN_ATTEMPT': '1'}


class InputEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='hanlin-source-poc-test-')
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.source = self.root / 'source'
        self.source.mkdir()
        self.incoming = self.root / 'incoming'
        self.output = self.root / 'evidence'
        self.env = patch.dict(os.environ, EXECUTION)
        self.env.start()
        self.addCleanup(self.env.stop)
        for stage in ('guest', 'kernel'):
            outputs = {}
            for name in poc.OUTPUTS[stage]:
                path = self.incoming / stage / 'payload' / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(('fixture only: ' + name).encode())
                outputs[name] = poc.digest(path)
            poc.write_json(self.incoming / stage / 'receipt.json', {
                'stage': stage, 'sourceRevision': poc.SOURCE, 'execution': EXECUTION,
                'status': 'BUILT', 'outputs': outputs, 'distributionAllowed': False,
            })

    def verify(self):
        return poc.verify_inputs(self.source, self.incoming, self.output)

    def change(self, stage, edit):
        path = self.incoming / stage / 'receipt.json'
        receipt = json.loads(path.read_text())
        edit(receipt)
        poc.write_json(path, receipt)

    def test_exact_four_same_run_outputs_are_staged_and_receipted(self):
        verified = self.verify()
        self.assertEqual(set(verified), set(poc.OUTPUTS['guest'] + poc.OUTPUTS['kernel']))
        for name, expected in verified.items():
            self.assertEqual(poc.digest(self.source / name), expected)
        receipt = json.loads((self.output / 'verified-inputs.json').read_text())
        self.assertFalse(receipt['publishedReleaseFallbackAllowed'])
        self.assertEqual(receipt['execution'], EXECUTION)

    def test_missing_last_input_stages_nothing(self):
        (self.incoming / 'kernel/payload/build/modules.cpio').unlink()
        with self.assertRaises(OSError):
            self.verify()
        self.assertEqual(list(self.source.rglob('*')), [])
        self.assertFalse((self.output / 'verified-inputs.json').exists())

    def test_changed_input_bytes_fail_before_any_staging(self):
        (self.incoming / 'kernel/payload/build/vmlinux').write_bytes(b'tampered fixture')
        with self.assertRaisesRegex(poc.EvidenceError, 'hash or size mismatch'):
            self.verify()
        self.assertEqual(list(self.source.rglob('*')), [])

    def test_failed_stage_cannot_qualify_even_with_all_files(self):
        self.change('guest', lambda r: r.update(status='FAILED'))
        with self.assertRaisesRegex(poc.EvidenceError, 'same-run'):
            self.verify()

    def test_other_source_run_attempt_or_workflow_cannot_qualify(self):
        path = self.incoming / 'guest/receipt.json'
        original = path.read_bytes()
        for key, value in [('GITHUB_RUN_ID', '9876'), ('GITHUB_RUN_ATTEMPT', '2'), ('GITHUB_SHA', 'b' * 40)]:
            with self.subTest(key=key):
                path.write_bytes(original)
                self.change('guest', lambda r: r['execution'].update({key: value}))
                with self.assertRaises(poc.EvidenceError):
                    self.verify()
        path.write_bytes(original)
        self.change('guest', lambda r: r.update(sourceRevision='c' * 40))
        with self.assertRaises(poc.EvidenceError):
            self.verify()

    def test_missing_and_extra_output_inventory_is_rejected(self):
        self.change('kernel', lambda r: r['outputs'].pop('build/vmlinux'))
        with self.assertRaisesRegex(poc.EvidenceError, 'exact expected output inventory'):
            self.verify()

    def test_symbolic_input_file_is_rejected(self):
        path = self.incoming / 'guest/payload/build/initramfs.cpio.gz'
        actual = self.root / 'unrelated'
        path.replace(actual)
        path.symlink_to(actual)
        with self.assertRaisesRegex(poc.EvidenceError, 'symlink or escape'):
            self.verify()

    def test_existing_native_input_is_never_overwritten(self):
        path = self.source / 'build/vmlinux'
        path.parent.mkdir()
        path.write_bytes(b'existing independent work')
        with self.assertRaisesRegex(poc.EvidenceError, 'replace an existing'):
            self.verify()
        self.assertEqual(path.read_bytes(), b'existing independent work')

    def test_oversized_receipt_is_rejected_without_reading_it(self):
        path = self.incoming / 'guest/receipt.json'
        with path.open('wb') as stream:
            stream.truncate(poc.MAX_JSON + 1)
        with patch.object(Path, 'read_text', side_effect=AssertionError('unbounded read')):
            with self.assertRaisesRegex(poc.EvidenceError, 'bounded regular file'):
                self.verify()

    def test_artifact_size_bound_precedes_read(self):
        path = self.root / 'too-big'
        with path.open('wb') as stream:
            stream.truncate(65)
        with patch.object(Path, 'open', side_effect=AssertionError('read before size bound')):
            with self.assertRaises(poc.EvidenceError):
                poc.digest(path, maximum=64)

    def test_skipped_producer_retains_failure_receipt_without_pass(self):
        poc.write_json(self.output / 'preflight.json', {
            'stage': 'guest', 'sourceRevision': poc.SOURCE, 'execution': EXECUTION,
            'distributionAllowed': False, 'physicalDeviceAcceptance': False,
        })
        with self.assertRaisesRegex(poc.EvidenceError, 'did not succeed'):
            poc.record('guest', self.source, self.output, 'skipped')
        receipt = json.loads((self.output / 'receipt.json').read_text())
        self.assertEqual(receipt['status'], 'FAILED')
        self.assertEqual(receipt['outputs'], {})
        self.assertFalse(receipt['distributionAllowed'])

    def prepare_guest_record_fixture(self):
        poc.write_json(self.output / 'preflight.json', {
            'stage': 'guest', 'sourceRevision': poc.SOURCE, 'execution': EXECUTION,
            'distributionAllowed': False, 'physicalDeviceAcceptance': False,
        })
        artifact = self.source / 'build/initramfs.cpio.gz'
        artifact.parent.mkdir()
        artifact.write_bytes(b'producer output fixture')
        cache = self.root / 'cache/swipterm-guest'
        cache.mkdir(parents=True)
        archive = cache / poc.E2FS_NAME
        archive.write_bytes(b'authenticated archive fixture')
        notices = cache / 'e2fsprogs-1.47.4'
        (notices / 'lib/uuid').mkdir(parents=True)
        (notices / 'NOTICE').write_bytes(b'upstream combined notice fixture')
        (notices / 'lib/uuid/COPYING').write_bytes(b'upstream uuid notice fixture')
        for context in (patch.dict(os.environ, {'XDG_CACHE_HOME': str(self.root / 'cache')}),
                        patch.object(poc, 'E2FS_SHA', poc.digest(archive)['sha256'])):
            context.start()
            self.addCleanup(context.stop)
        return notices

    def test_guest_records_actual_e2fsprogs_notice_layout_without_top_level_copying(self):
        notices = self.prepare_guest_record_fixture()
        self.assertFalse((notices / 'COPYING').exists())
        result = poc.record('guest', self.source, self.output, 'success')
        self.assertEqual(result['status'], 'BUILT')
        self.assertEqual(set(result['e2fsprogsNotices']), {'NOTICE', 'lib/uuid/COPYING'})
        for name, expected in result['e2fsprogsNotices'].items():
            self.assertEqual(poc.digest(self.output / 'source/e2fsprogs-notices' / name), expected)
        self.assertFalse(result['distributionAllowed'])

    def test_missing_notice_preserves_producer_output_but_cannot_qualify(self):
        notices = self.prepare_guest_record_fixture()
        (notices / 'NOTICE').unlink()
        with self.assertRaises(poc.EvidenceError):
            poc.record('guest', self.source, self.output, 'success')
        receipt = json.loads((self.output / 'receipt.json').read_text())
        self.assertEqual(receipt['status'], 'FAILED')
        self.assertEqual(receipt['producerOutcome'], 'success')
        self.assertEqual(receipt['outputs']['build/initramfs.cpio.gz'],
                         poc.digest(self.output / 'payload/build/initramfs.cpio.gz'))
        self.assertFalse(receipt['distributionAllowed'])

    def test_missing_uuid_notice_is_not_covered_by_top_level_notice(self):
        notices = self.prepare_guest_record_fixture()
        (notices / 'lib/uuid/COPYING').unlink()
        with self.assertRaises(poc.EvidenceError):
            poc.record('guest', self.source, self.output, 'success')
        receipt = json.loads((self.output / 'receipt.json').read_text())
        self.assertEqual(receipt['status'], 'FAILED')
        self.assertEqual(set(receipt['outputs']), {'build/initramfs.cpio.gz'})

    def test_missing_actual_run_identity_is_rejected(self):
        with patch.dict(os.environ, {'GITHUB_RUN_ID': ''}):
            with self.assertRaisesRegex(poc.EvidenceError, 'run identity'):
                self.verify()


def job_body(source, name):
    body = source.split('  ' + name + ':\n', 1)[1]
    return re.split(r'^  [A-Za-z][A-Za-z0-9_-]*:\s*$', body, maxsplit=1, flags=re.MULTILINE)[0]


class WorkflowRoutingTests(unittest.TestCase):
    def selected(self, ref, operation, event='workflow_dispatch'):
        source = WORKFLOW.read_text()
        context = {'github': SimpleNamespace(repository='davidpovarsky/hanlin-ai', ref_name=ref, event_name=event),
                   'inputs': SimpleNamespace(operation=operation)}
        selected = []
        for name in ('dispatch', 'update-and-verify', 'upstream', 'swiftpm', 'linux-source', 'linux-source-native'):
            guard = re.search(r'^    if: (.+)$', job_body(source, name), re.MULTILINE).group(1)
            if eval(guard.replace('&&', ' and ').replace('||', ' or '), {'__builtins__': {}}, context):
                selected.append(name)
        return selected

    def test_new_operation_cannot_enter_any_existing_mutating_or_shared_mac_path(self):
        self.assertEqual(self.selected('hanlin/source-poc', 'linux-source-poc'), ['linux-source', 'linux-source-native'])
        self.assertEqual(self.selected('main', 'linux-source-poc'), [])
        self.assertEqual(self.selected('hanlin/source-poc', 'linux-source-poc', 'schedule'), [])

    def test_original_operation_routing_is_preserved(self):
        operations = {'audit': 'upstream', 'renovate': 'upstream', 'candidate': 'upstream',
                      'failure-demo': 'upstream', 'native-candidate': 'update-and-verify',
                      'swiftpm-candidate': 'swiftpm', 'swiftpm-pin-only': 'swiftpm'}
        for operation, expected in operations.items():
            with self.subTest(operation=operation):
                self.assertEqual(self.selected('original-maintained-branch', operation), [expected])
                self.assertEqual(self.selected('main', operation), ['dispatch'])
        self.assertEqual(self.selected('main', '', 'schedule'), ['dispatch'])
        self.assertEqual(self.selected('original-maintained-branch', '', 'schedule'), ['upstream'])

    def test_hosted_read_only_jobs_preserve_original_producer_commands(self):
        source = WORKFLOW.read_text()
        linux = job_body(source, 'linux-source')
        native = job_body(source, 'linux-source-native')
        for job in (linux, native):
            self.assertNotIn('secrets.', job)
            self.assertNotRegex(job, r'permissions:\s*write|contents: write|actions: write|GH_TOKEN:|GITHUB_TOKEN:')
            self.assertNotRegex(job, r'gh release|git push|release manifest|actions/cache@|xcode-27')
            self.assertIn('timeout-minutes: 60', job)
            self.assertIn('ref: ' + poc.SOURCE, job)
            self.assertEqual(job.count('persist-credentials: false'), 2)
            self.assertIn("go-version: '1.26.8'", job)
            self.assertIn('cache: false', job)
        self.assertIn('runs-on: ubuntu-24.04-arm', linux)
        self.assertIn('stage: [guest, kernel]', linux)
        self.assertIn('go run "./internal/cmd/build_$SOURCE_STAGE"', linux)
        self.assertIn('runs-on: macos-26', native)
        self.assertIn('needs: linux-source', native)
        self.assertLess(native.index('verify-inputs --stage native'), native.index('go run ./internal/cmd/build_libswipterm'))
        self.assertIn('node --test Scripts/Runtime/Tests/upstream-source-monitor.test.mjs', job_body(source, 'upstream'))


if __name__ == '__main__':
    unittest.main(verbosity=2)
