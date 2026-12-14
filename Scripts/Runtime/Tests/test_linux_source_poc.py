"""Finite receipt/routing tests; these do not claim native producer execution."""

import importlib.util
import base64
import hashlib
import io
import json
import os
from pathlib import Path
import re
import tempfile
import tarfile
from types import SimpleNamespace
import unittest
import zipfile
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

    def test_input_mutation_between_validation_and_copy_never_qualifies(self):
        original_copy = poc.copy_file
        def mutate_before_copy(source, target, maximum=poc.MAX_FILE):
            source.write_bytes(b'changed after receipt validation')
            return original_copy(source, target, maximum)
        with patch.object(poc, 'copy_file', side_effect=mutate_before_copy):
            with self.assertRaisesRegex(poc.EvidenceError, 'changed between authentication and staging'):
                self.verify()
        self.assertFalse((self.output / 'verified-inputs.json').exists())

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
    def selected(self, ref, operation, event='workflow_dispatch', native_executor='hosted', attempt='1'):
        source = WORKFLOW.read_text()
        context = {'github': SimpleNamespace(repository='davidpovarsky/hanlin-ai', ref_name=ref, event_name=event,
                                             run_attempt=attempt),
                   'inputs': SimpleNamespace(operation=operation, source_native_executor=native_executor)}
        selected = []
        for name in ('dispatch', 'update-and-verify', 'upstream', 'swiftpm', 'linux-source', 'linux-source-native',
                     'linux-source-archive'):
            guard = re.search(r'^    if: (.+)$', job_body(source, name), re.MULTILINE).group(1)
            if eval(guard.replace('&&', ' and ').replace('||', ' or '), {'__builtins__': {}}, context):
                selected.append(name)
        return selected

    def test_archive_operation_is_separate_from_original_source_and_native_jobs(self):
        for executor in ('hosted', 'local'):
            with self.subTest(executor=executor):
                self.assertEqual(self.selected('hanlin/linux-admission-20261208-ff770f81',
                                               'linux-source-archive', native_executor=executor),
                                 ['linux-source-archive'])
        self.assertEqual(self.selected('main', 'linux-source-archive'), [])
        self.assertEqual(self.selected('hanlin/source-poc', 'linux-source-archive', attempt='2'), [])
        for event in ('schedule', 'workflow_call', 'push', 'workflow_run'):
            with self.subTest(event=event):
                self.assertEqual(self.selected('hanlin/source-poc', 'linux-source-archive', event), [])

    def test_archive_job_keeps_forecast_closure_and_failure_evidence_explicit(self):
        job = job_body(WORKFLOW.read_text(), 'linux-source-archive')
        self.assertIn("'requiredDiskFreeBytes': 167772160", job)
        self.assertIn("'requiredMemAvailableBytes': 1073741824", job)
        self.assertIn("'hardQuota': False", job)
        self.assertIn("assert sys.executable == '/usr/bin/python3'", job)
        self.assertIn("['/usr/bin/timeout', '--version']", job)
        self.assertIn("b'timeout (GNU coreutils)'", job)
        self.assertNotIn('lzma.LZMADecompressor(', job)
        self.assertNotIn('lzma.compress(', job)
        self.assertIn("'workflowCommitW':", job)
        self.assertIn("'runtimeSourceCommitS':", job)
        closure = job.split('      - name: Record only the saved leader and group closure\n', 1)[1]
        closure, artifact = closure.split('      - name: Retain bounded source evidence on success or failure\n', 1)
        self.assertIn('if: always()', closure)
        self.assertIn("pid > 1 and pid == pgid", closure)
        self.assertIn("result.get('ownedLeaderExited') is True", closure)
        self.assertIn("except ProcessLookupError:", closure)
        self.assertIn("except (PermissionError, OSError)", closure)
        self.assertIn("call(identifier, 0)", closure)
        self.assertIn("for index in range(2):", closure)
        self.assertIn("time.sleep(1)", closure)
        self.assertIn("observe(os.kill, pid)", closure)
        self.assertIn("observe(os.killpg, pgid)", closure)
        self.assertIn("'signalsDeliveredByClosure': 0", closure)
        self.assertIn("raise SystemExit(1)", closure)
        self.assertIn('if: always()', artifact)
        self.assertIn('uses: actions/upload-artifact@v7.0.2', artifact)
        self.assertIn('if-no-files-found: error', artifact)
        self.assertIn('retention-days: 14', artifact)
        self.assertEqual(re.findall(r'^          compression-level: (.+)$', artifact, re.MULTILINE), ['0'])
        self.assertNotIn('continue-on-error:', job)
        self.assertNotIn('distributionAllowed\': True', job)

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

    def test_explicit_local_handoff_never_starts_hosted_native(self):
        self.assertEqual(self.selected('hanlin/source-poc', 'linux-source-poc', native_executor='local'), ['linux-source'])
        self.assertEqual(self.selected('hanlin/source-poc', 'linux-source-poc', native_executor=''), ['linux-source', 'linux-source-native'])
        self.assertEqual(self.selected('hanlin/source-poc', 'linux-source-poc', native_executor='unknown'), ['linux-source'])

    def test_hosted_read_only_jobs_preserve_original_producer_commands(self):
        source = WORKFLOW.read_text()
        linux = job_body(source, 'linux-source')
        native = job_body(source, 'linux-source-native')
        for job in (linux, native):
            self.assertNotIn('secrets.', job)
            self.assertNotRegex(job, r'permissions:\s*write|contents: write|actions: write|GH_TOKEN:|GITHUB_TOKEN:')
            self.assertNotRegex(job, r'gh release|git push|release manifest|actions/cache@|xcode-27')
            self.assertIn('timeout-minutes: 60', job)
            self.assertIn('ref: ${{ steps.source-profile.outputs.source_revision }}', job)
            self.assertLess(job.index('swipterm-source-poc.py profile --stage'), job.index('repository: swipt-automation/SwiptermKit'))
            self.assertIn('--profile "$SWIPTERM_SOURCE_PROFILE" --native-executor "$SWIPTERM_NATIVE_EXECUTOR"', job)
            self.assertIn("inputs.source_profile || 'original-0801'", job)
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

    def test_private_aarchmrs_override_and_preproducer_retention_are_wired(self):
        source = WORKFLOW.read_text()
        for name in ('linux-source', 'linux-source-native'):
            job = job_body(source, name)
            self.assertLess(job.index('go mod download -json'), job.index(' retain-modules --stage'))
            self.assertLess(job.index(' retain-modules --stage'), job.index('go run '))
            self.assertIn("if: always() && steps.prepared.outcome == 'success'", job)
            self.assertIn('git diff --exit-code -- go.mod go.sum', job)
            self.assertIn('ImageVersion', job)
        native = job_body(source, 'linux-source-native')
        self.assertIn("printf 'AARCHMRS_DIR=%s/aarchmrs\\n'", native)
        self.assertIn('--show-sdk-build-version', native)
        self.assertNotIn('gomobile init', native)


class ArchiveProfileRoutingTests(unittest.TestCase):
    def selector(self):
        import ast
        import textwrap
        job = job_body(WORKFLOW.read_text(), 'linux-source-archive')
        selector = job.split('      - name: Select the fixed original archive profile\n', 1)[1]
        selector = selector.split('      - name: Checkout exact workflow and fixed binding inputs\n', 1)[0]
        code = textwrap.dedent(selector.split('        run: |\n', 1)[1])
        tree = ast.parse(code)
        nodes = [node for node in tree.body if
                 (isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'PROFILES' for t in node.targets)) or
                 (isinstance(node, ast.FunctionDef) and node.name == 'select_fixed_profile')]
        self.assertEqual(len(nodes), 2)
        namespace = {'re': re}
        exec(compile(ast.Module(body=nodes, type_ignores=[]), '<fixed-archive-profile-selector>', 'exec'), namespace)
        return namespace['PROFILES'], namespace['select_fixed_profile']

    def test_archive_profile_input_preserves_pax_default_and_original_poc_input(self):
        source = WORKFLOW.read_text()
        declaration = source.split('      archive_profile:\n', 1)[1].split('      source_profile:\n', 1)[0]
        self.assertIn('type: choice', declaration)
        self.assertIn('options: [pax-utils, curl, nghttp2, libunistring]', declaration)
        self.assertIn('default: pax-utils', declaration)
        self.assertIn('options: [original-0801, original-0804]', source)
        self.assertIn('default: original-0801', source)
        self.assertEqual(source.count('      archive_profile:\n'), 1)

    def test_empty_and_explicit_pax_select_the_exact_original_binding(self):
        profiles, select = self.selector()
        empty_name, empty = select('')
        name, cfg = select('pax-utils')
        self.assertEqual((empty_name, empty), (name, cfg))
        self.assertEqual(name, 'pax-utils')
        self.assertEqual(cfg['sourceCommit'], '95811db52a2503d2eceee2c5980fa4ee904ee1ea')
        self.assertEqual(cfg['outerSHA256'], 'cd25fa52f9f69562c7c4c205d46a3670d3d58de7bfcbfbd4b30f54af999be2b6')
        self.assertEqual(cfg['files'][1][2:], [10016, '716b6c3297dd2f0d7c20647c277c5177396f25bcc1e9ad1848813d9ac671944a'])
        self.assertEqual(cfg['files'][2][2:], [1446, '5887f67c9b1bbe3985bcf6fb85da157a00380aea79eb3c48ab3459ce3150f22d'])
        self.assertEqual((cfg['packBytes'], cfg['packSHA256'], cfg['packNativeID']),
                         (93543, '63a4af1071c0ebc14fe833889f4f3d2130f1f548a0537f17e10df223cb4532f3', '4e5a6e802e744a950832fee6b04e1ffa74b6e091'))
        self.assertEqual((cfg['fixedObjects'], cfg['fixedReferenceDocuments'], cfg['fixedReferenceBytes']), (25, 7, 627015))
        self.assertEqual(cfg['prefix'], 'docs/runtime/linux/pax-utils-source-ci-20261210')
        self.assertEqual(cfg['bound'], '/home/runner/work/hanlin-ai/hanlin-linux-pax-utils-ci-bound-ff770f81-r1')
        self.assertEqual(cfg['outer'], '/home/runner/work/hanlin-ai/hanlin-linux-pax-utils-ci-dispatch-ff770f81-r1')
        self.assertEqual(cfg['output'], '/home/runner/work/hanlin-ai/hanlin-linux-pax-utils-ci-execution-ff770f81-r1')

    def test_curl_selects_the_exact_closed_source_outer_and_native_pack_binding(self):
        profiles, select = self.selector()
        name, cfg = select('curl')
        self.assertEqual(name, 'curl')
        self.assertIs(cfg, profiles['curl'])
        self.assertEqual(cfg['bindingStatus'], 'BOUND')
        self.assertEqual(cfg['sourceCommit'], '59aceaddf36c11e2dec575253ce01d8ec6f8d7f2')
        self.assertEqual(cfg['prefix'], 'docs/runtime/linux/curl-source-ci-20261210')
        self.assertEqual(cfg['bound'], '/home/runner/work/hanlin-ai/hanlin-linux-curl-ci-bound-ff770f81-r1')
        self.assertEqual(cfg['outer'], '/home/runner/work/hanlin-ai/hanlin-linux-curl-ci-dispatch-ff770f81-r1')
        self.assertEqual(cfg['output'], '/home/runner/work/hanlin-ai/hanlin-linux-curl-ci-execution-ff770f81-r1')
        self.assertEqual(cfg['unit'], 'UNIT7_CURL_ORIGINAL_SOURCE_ARCHIVE_HOSTED_R1')
        self.assertEqual(cfg['outerSHA256'], '34de54c061210dcfb1c385de73933cd828c9b3e22106e54c4ed51759c0cc4bee')
        self.assertEqual(cfg['files'][0], [cfg['prefix'] + '/dispatch.bound.py', 'dispatch.py',
                                         4399, '34de54c061210dcfb1c385de73933cd828c9b3e22106e54c4ed51759c0cc4bee'])
        self.assertEqual(cfg['files'][1], [cfg['prefix'] + '/hosted-source-peer.json', 'hosted-source-peer.json',
                                         18452, '2f6b37c84d592276576713d323696004ab152467cc1531a3553a7a42fc12e0fa'])
        self.assertEqual(cfg['files'][2], [cfg['prefix'] + '/collector-delta.patch', 'collector-delta.patch',
                                         1350, '79678316f1aabd25c56c31966ddcb53c72ef782df474e7942e2960f84ca92be8'])
        self.assertEqual(cfg['files'][3], [cfg['prefix'] + '/curl-source-objects.pack', 'curl-source-objects.pack',
                                         96994, '2f054cce1f198665edc2f16daf255f5785c971202107931665e29bd212242334'])
        self.assertEqual((cfg['packName'], cfg['packBytes'], cfg['packSHA256'], cfg['packNativeID']),
                         ('curl-source-objects.pack', 96994, '2f054cce1f198665edc2f16daf255f5785c971202107931665e29bd212242334',
                          'abcba7e668689f084a90dbc53203537b40b5b213'))
        self.assertEqual((cfg['fixedObjects'], cfg['fixedReferenceDocuments'], cfg['fixedReferenceBytes']), (25, 7, 642466))

    def test_bound_curl_still_refuses_partial_or_inconsistent_fixed_bindings(self):
        for key in ('sourceCommit', 'packNativeID', 'packBytes', 'fixedObjects', 'outerSHA256', 'packSHA256'):
            with self.subTest(key=key):
                profiles, select = self.selector()
                profiles['curl'][key] = None
                with self.assertRaisesRegex(RuntimeError, 'unbound'):
                    select('curl')
        for index in range(4):
            with self.subTest(file=index):
                profiles, select = self.selector()
                profiles['curl']['files'][index][3] = None
                with self.assertRaisesRegex(RuntimeError, 'unbound'):
                    select('curl')
        profiles, select = self.selector()
        profiles['curl']['files'][0][3] = profiles['pax-utils']['outerSHA256']
        with self.assertRaisesRegex(RuntimeError, 'Fixed outer identity differs'):
            select('curl')
        profiles, select = self.selector()
        profiles['curl']['files'][3][2] += 1
        with self.assertRaisesRegex(RuntimeError, 'Fixed pack identity differs'):
            select('curl')
        profiles, select = self.selector()
        profiles['curl']['bindingStatus'] = 'UNBOUND'
        with self.assertRaisesRegex(RuntimeError, 'UNBOUND'):
            select('curl')

    def test_nghttp2_bound_profile_uses_exact_original_source_vector(self):
        profiles, select = self.selector()
        cfg = profiles['nghttp2']
        selected, selected_cfg = select('nghttp2')
        self.assertEqual(selected, 'nghttp2')
        self.assertIs(selected_cfg, cfg)
        self.assertEqual(cfg['bindingStatus'], 'BOUND')
        self.assertEqual(cfg['sourceCommit'], 'df9a2a6a334ae3ccbfd4cac6aae3d607a1312109')
        self.assertEqual(cfg['prefix'], 'docs/runtime/linux/nghttp2-source-ci-20261210')
        self.assertEqual(cfg['bound'], '/home/runner/work/hanlin-ai/hanlin-linux-nghttp2-ci-bound-ff770f81-r1')
        self.assertEqual(cfg['outer'], '/home/runner/work/hanlin-ai/hanlin-linux-nghttp2-ci-dispatch-ff770f81-r1')
        self.assertEqual(cfg['output'], '/home/runner/work/hanlin-ai/hanlin-linux-nghttp2-ci-execution-ff770f81-r1')
        self.assertEqual(cfg['unit'], 'UNIT7_NGHTTP2_ORIGINAL_SOURCE_ARCHIVE_HOSTED_R1')
        self.assertEqual(cfg['outerSHA256'], 'a563471955fee53fbdd245a12730ed983b4ed7d0c17b730bb24c62648adab9dd')
        self.assertEqual(cfg['packSHA256'], '8a3f3fcdcc82703def6d6220f60f115409b7c2810ce5b13e175456f7ec17802f')
        self.assertEqual(cfg['packNativeID'], '6f925f5543d6e9328825ba0378683f238d926a7c')
        self.assertEqual((cfg['packBytes'], cfg['fixedObjects']), (93719, 25))
        self.assertEqual(cfg['files'], [
            [cfg['prefix'] + '/dispatch.bound.py', 'dispatch.py', 4420,
             'a563471955fee53fbdd245a12730ed983b4ed7d0c17b730bb24c62648adab9dd'],
            [cfg['prefix'] + '/hosted-source-peer.json', 'hosted-source-peer.json', 15842,
             'e8df6c1f26068770758f9da7f8b64c97f7737070e6a17ef4aa38a0a4b09065de'],
            [cfg['prefix'] + '/collector-delta.patch', 'collector-delta.patch', 1380,
             'be6c89e7bb463bae9e95a48122dea8a14905f5f7b9fc147b1e7e24bc1c27ffab'],
            [cfg['prefix'] + '/nghttp2-source-objects.pack', 'nghttp2-source-objects.pack', 93719,
             '8a3f3fcdcc82703def6d6220f60f115409b7c2810ce5b13e175456f7ec17802f'],
        ])
        self.assertEqual((cfg['packName'], cfg['fixedReferenceDocuments'], cfg['fixedReferenceBytes']),
                         ('nghttp2-source-objects.pack', 7, 627256))
        job = job_body(WORKFLOW.read_text(), 'linux-source-archive')
        selector = job.split('      - name: Checkout exact workflow and fixed binding inputs\n', 1)[0]
        self.assertLess(selector.index("if cfg['bindingStatus'] != 'BOUND':"),
                        selector.index("with open(os.environ['GITHUB_OUTPUT']"))
        self.assertLess(job.index('Select the fixed original archive profile'),
                        job.index('uses: actions/checkout@v7.0.1'))

    def test_nghttp2_incomplete_binding_is_refused_without_changing_existing_profiles(self):
        fields = ('bindingStatus', 'sourceCommit', 'packNativeID', 'packBytes', 'fixedObjects',
                  'fixedReferenceDocuments', 'fixedReferenceBytes', 'outerSHA256', 'packSHA256')
        for key in fields:
            with self.subTest(key=key):
                profiles, select = self.selector()
                existing = {name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl')}
                profiles['nghttp2'][key] = None
                with self.assertRaisesRegex(RuntimeError, 'UNBOUND|unbound'):
                    select('nghttp2')
                self.assertEqual({name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl')},
                                 existing)
        for index in range(4):
            with self.subTest(file=index):
                profiles, select = self.selector()
                existing = {name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl')}
                profiles['nghttp2']['files'][index][3] = None
                with self.assertRaisesRegex(RuntimeError, 'unbound'):
                    select('nghttp2')
                self.assertEqual({name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl')},
                                 existing)

    def test_libunistring_bound_profile_uses_exact_original_source_vector(self):
        profiles, select = self.selector()
        cfg = profiles['libunistring']
        selected, selected_cfg = select('libunistring')
        self.assertEqual(selected, 'libunistring')
        self.assertIs(selected_cfg, cfg)
        self.assertEqual(cfg['bindingStatus'], 'BOUND')
        self.assertEqual(cfg['sourceCommit'], 'deb24fea009211b1a038a1e2128d40b61bda8ec9')
        self.assertEqual(cfg['prefix'], 'docs/runtime/linux/libunistring-source-ci-20261210')
        self.assertEqual(cfg['bound'], '/home/runner/work/hanlin-ai/hanlin-linux-libunistring-ci-bound-ff770f81-r1')
        self.assertEqual(cfg['outer'], '/home/runner/work/hanlin-ai/hanlin-linux-libunistring-ci-dispatch-ff770f81-r1')
        self.assertEqual(cfg['output'], '/home/runner/work/hanlin-ai/hanlin-linux-libunistring-ci-execution-ff770f81-r1')
        self.assertEqual(cfg['unit'], 'UNIT7_LIBUNISTRING_ORIGINAL_SOURCE_ARCHIVE_HOSTED_R1')
        self.assertEqual(cfg['outerSHA256'], '7db358c364a9b146a790c6884242a1609d1520d6b198c9f63d80ffc7cac5828e')
        self.assertEqual(cfg['packSHA256'], '4ef98f6a61bc1949f126c77fa792344928d395aa865f7e8864fe2629d4cc4a9a')
        self.assertEqual(cfg['packNativeID'], '035d07310e4c11913cecc4768f6de2894598cb2c')
        self.assertEqual((cfg['packBytes'], cfg['fixedObjects']), (92692, 25))
        self.assertEqual(cfg['files'], [
            [cfg['prefix'] + '/dispatch.bound.py', 'dispatch.py', 4455,
             '7db358c364a9b146a790c6884242a1609d1520d6b198c9f63d80ffc7cac5828e'],
            [cfg['prefix'] + '/hosted-source-peer.json', 'hosted-source-peer.json', 16968,
             '9b73974445d2f6fe0ee49ee46161fabcf5f9d314a907d0acc565c6f6ff905a37'],
            [cfg['prefix'] + '/collector-delta.patch', 'collector-delta.patch', 1510,
             'c754fb678767966e449445355ef721f856ab8ce1a0c324e4fa311d2ec2066897'],
            [cfg['prefix'] + '/libunistring-source-objects.pack', 'libunistring-source-objects.pack', 92692,
             '4ef98f6a61bc1949f126c77fa792344928d395aa865f7e8864fe2629d4cc4a9a'],
        ])
        self.assertEqual((cfg['packName'], cfg['fixedReferenceDocuments'], cfg['fixedReferenceBytes']),
                         ('libunistring-source-objects.pack', 7, 625161))
        job = job_body(WORKFLOW.read_text(), 'linux-source-archive')
        selector = job.split('      - name: Checkout exact workflow and fixed binding inputs\n', 1)[0]
        self.assertLess(selector.index("if cfg['bindingStatus'] != 'BOUND':"),
                        selector.index("with open(os.environ['GITHUB_OUTPUT']"))
        self.assertLess(job.index('Select the fixed original archive profile'),
                        job.index('uses: actions/checkout@v7.0.1'))

    def test_libunistring_incomplete_binding_is_refused_without_changing_existing_profiles(self):
        fields = ('bindingStatus', 'sourceCommit', 'packNativeID', 'packBytes', 'fixedObjects',
                  'fixedReferenceDocuments', 'fixedReferenceBytes', 'outerSHA256', 'packSHA256')
        for key in fields:
            with self.subTest(key=key):
                profiles, select = self.selector()
                existing = {name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl', 'nghttp2')}
                profiles['libunistring'][key] = None
                with self.assertRaisesRegex(RuntimeError, 'UNBOUND|unbound'):
                    select('libunistring')
                self.assertEqual({name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl', 'nghttp2')},
                                 existing)
        for index in range(4):
            with self.subTest(file=index):
                profiles, select = self.selector()
                existing = {name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl', 'nghttp2')}
                profiles['libunistring']['files'][index][3] = None
                with self.assertRaisesRegex(RuntimeError, 'unbound'):
                    select('libunistring')
                self.assertEqual({name: json.dumps(profiles[name], sort_keys=True) for name in ('pax-utils', 'curl', 'nghttp2')},
                                 existing)

    def test_unknown_profiles_never_fall_back_to_pax(self):
        profiles, select = self.selector()
        self.assertEqual(set(profiles), {'pax-utils', 'curl', 'nghttp2', 'libunistring'})
        for value in ('Curl', 'unknown', '../curl', 'curl\npax-utils', 'pax-utils; curl',
                      'Nghttp2', '../nghttp2', 'nghttp2\ncurl', 'nghttp2; curl',
                      'Libunistring', '../libunistring', 'libunistring\nnghttp2', 'libunistring; curl'):
            with self.subTest(value=value), self.assertRaisesRegex(RuntimeError, 'Unknown fixed archive profile'):
                select(value)

    def test_partial_fixed_identities_cannot_enable_an_operation(self):
        for key in ('sourceCommit', 'packNativeID', 'packBytes', 'fixedObjects', 'fixedReferenceDocuments', 'fixedReferenceBytes', 'outerSHA256', 'packSHA256'):
            with self.subTest(key=key):
                profiles, select = self.selector()
                profiles['pax-utils'][key] = None
                with self.assertRaisesRegex(RuntimeError, 'unbound'):
                    select('pax-utils')
        for index in range(4):
            with self.subTest(file=index):
                profiles, select = self.selector()
                profiles['pax-utils']['files'][index][3] = None
                with self.assertRaisesRegex(RuntimeError, 'unbound'):
                    select('pax-utils')

    def test_same_existing_job_uses_selected_constants_without_another_runner(self):
        source = WORKFLOW.read_text()
        job = job_body(source, 'linux-source-archive')
        self.assertEqual(source.count('  linux-source-archive:\n'), 1)
        self.assertEqual(job.count('uses: actions/checkout@v7.0.1'), 2)
        self.assertEqual(job.count('persist-credentials: false'), 2)
        self.assertLess(job.index('Select the fixed original archive profile'), job.index('uses: actions/checkout@v7.0.1'))
        self.assertIn('ref: ${{ steps.archive-profile.outputs.source_commit }}', job)
        self.assertEqual(job.count('${{ steps.archive-profile.outputs.prefix }}'), 2)
        self.assertIn("['/usr/bin/git', 'index-pack', '--stdin']", job)
        self.assertIn('/usr/bin/timeout --signal=TERM --kill-after=5s 655s', job)
        self.assertIn('/usr/bin/python3 "$ARCHIVE_BOUND/dispatch.py"', job)
        self.assertIn('TMPDIR="$ARCHIVE_OUTER/tmp"', job)
        self.assertNotIn('inputs.source_profile', job)
        self.assertNotIn('inputs.package_name', job)
        self.assertNotIn('secrets.', job)
        self.assertNotIn('contents: write', job)
        self.assertNotIn('actions: write', job)


class AarchmrsInputTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='hanlin-aarchmrs-test-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.archive = self.root / 'source.tar.gz'
        self.destination = self.root / 'aarchmrs'
        self.members = [(name, ('fixture ' + name).encode(), tarfile.REGTYPE)
                        for name in ('Instructions.json', 'Registers.json', 'README.md', 'docs/notice.html')]
        self.members += [('docs', b'', tarfile.DIRTYPE), ('unused.json', b'not a generator input', tarfile.REGTYPE)]
        self.expected = {name: {'sizeBytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
                         for name, data, kind in self.members[:4]}
        for context in (patch.dict(os.environ, {**EXECUTION, 'XDG_CACHE_HOME': str(self.root / 'cache'),
                                               'AARCHMRS_DIR': str(self.destination)}),
                        patch.object(poc, 'AARCHMRS_SELECTED', self.expected),
                        patch.object(poc, 'AARCHMRS_MEMBERS', len(self.members)),
                        patch.object(poc, 'AARCHMRS_EXPANDED', sum(len(row[1]) for row in self.members))):
            context.start()
            self.addCleanup(context.stop)
        self.write_archive()

    def write_archive(self, members=None):
        with tarfile.open(self.archive, 'w:gz') as archive:
            for name, data, kind in members or self.members:
                entry = tarfile.TarInfo(name)
                entry.type, entry.size = kind, len(data)
                if kind == tarfile.SYMTYPE:
                    entry.linkname = str(self.root / 'outside')
                archive.addfile(entry, io.BytesIO(data) if kind == tarfile.REGTYPE else None)
        for name, value in [('AARCHMRS_SHA', poc.digest(self.archive)['sha256']),
                            ('AARCHMRS_BYTES', self.archive.stat().st_size)]:
            context = patch.object(poc, name, value)
            context.start()
            self.addCleanup(context.stop)

    def test_exact_selected_inputs_stream_to_private_directory(self):
        self.assertEqual(poc.extract_aarchmrs(self.archive, self.destination), self.expected)
        self.assertEqual(sorted(str(p.relative_to(self.destination)) for p in self.destination.rglob('*') if p.is_file()),
                         sorted(self.expected))
        self.assertFalse((self.destination / 'unused.json').exists())

    def test_archive_hash_mismatch_writes_nothing(self):
        with patch.object(poc, 'AARCHMRS_SHA', '0' * 64):
            with self.assertRaisesRegex(poc.EvidenceError, 'official producer pin'):
                poc.extract_aarchmrs(self.archive, self.destination)
        self.assertFalse(self.destination.exists())

    def test_existing_input_directory_is_never_trusted_or_replaced(self):
        self.destination.mkdir()
        (self.destination / 'Instructions.json').write_bytes(b'independent existing input')
        with self.assertRaises(FileExistsError):
            poc.extract_aarchmrs(self.archive, self.destination)
        self.assertEqual((self.destination / 'Instructions.json').read_bytes(), b'independent existing input')

    def test_traversal_symlinks_and_duplicate_archive_entries_fail_closed(self):
        for bad in ('../outside', '/outside', 'duplicate', 'symlink'):
            with self.subTest(bad=bad):
                members = list(self.members)
                if bad == 'duplicate':
                    members[-1] = members[0]
                elif bad == 'symlink':
                    members[-1] = ('escape', b'', tarfile.SYMTYPE)
                else:
                    members[-1] = (bad, b'x', tarfile.REGTYPE)
                self.write_archive(members)
                with self.assertRaises(poc.EvidenceError):
                    poc.extract_aarchmrs(self.archive, self.root / ('bad-' + str(len(bad))))
        self.assertFalse((self.root / 'outside').exists())

    def test_member_count_and_expanded_bounds_are_enforced(self):
        for key, value in [('AARCHMRS_MEMBERS', 3), ('AARCHMRS_EXPANDED', 1)]:
            with self.subTest(key=key), patch.object(poc, key, value):
                with self.assertRaises(poc.EvidenceError):
                    poc.extract_aarchmrs(self.archive, self.root / key)

    def test_missing_real_notice_or_changed_member_hash_is_rejected(self):
        self.write_archive([row for row in self.members if row[0] != 'docs/notice.html'])
        with self.assertRaisesRegex(poc.EvidenceError, 'incomplete'):
            poc.extract_aarchmrs(self.archive, self.destination)
        self.write_archive()
        with patch.dict(self.expected['Instructions.json'], {'sha256': '1' * 64}):
            with self.assertRaisesRegex(poc.EvidenceError, 'hash mismatch'):
                poc.extract_aarchmrs(self.archive, self.root / 'changed')

    def test_shared_darwin_cache_or_symlink_override_cannot_be_used(self):
        with patch.dict(os.environ, {'AARCHMRS_DIR': str(self.root / 'Library/Caches/swipterm-aarchmrs')}):
            with self.assertRaisesRegex(poc.EvidenceError, 'isolated job'):
                poc.aarchmrs_directory()
        self.destination.symlink_to(self.root / 'shared', target_is_directory=True)
        with self.assertRaises(poc.EvidenceError):
            poc.aarchmrs_directory()

    def prepare_receipt(self):
        source, output = self.root / 'producer', self.root / 'evidence'
        generator = source / 'Tools/gen_a64/generate.py'
        generator.parent.mkdir(parents=True)
        generator.write_bytes(b'original generator fixture; never executed')
        def download(argv, **kwargs):
            target = Path(argv[argv.index('--output') + 1])
            target.write_bytes(self.archive.read_bytes())
            self.assertIn('--max-time', argv)
            self.assertIn('--max-filesize', argv)
            self.assertIn('--proto-redir', argv)
        with patch.object(poc, 'AARCHMRS_GENERATOR', poc.digest(generator)['sha256']), patch.object(poc.subprocess, 'run', side_effect=download):
            receipt = poc.prepare_aarchmrs(source, output)
        self.assertEqual(receipt['status'], 'PREPARED')
        self.assertTrue((output / 'source/aarchmrs' / poc.AARCHMRS_NAME).is_file())
        self.assertTrue((output / 'source/aarchmrs/docs/notice.html').is_file())
        return source, output

    def test_input_sources_survive_missing_generated_tables_without_fake_pass(self):
        source, output = self.prepare_receipt()
        result = poc.record_aarchmrs(source, output, require_generated=False)
        self.assertEqual(result['status'], 'NOT_RUN')
        with self.assertRaisesRegex(poc.EvidenceError, 'all six'):
            poc.record_aarchmrs(source, output, require_generated=True)
        self.assertEqual(poc.read_json(output / 'source/aarchmrs/generated.json')['status'], 'NOT_RUN')
        self.assertTrue((output / 'source/aarchmrs' / poc.AARCHMRS_NAME).exists())

    def test_all_actual_tables_and_unchanged_inputs_are_required(self):
        source, output = self.prepare_receipt()
        (source / 'build/generated').mkdir(parents=True)
        for name in poc.AARCHMRS_TABLES:
            (source / 'build/generated' / name).write_bytes(('fixture ' + name).encode())
        result = poc.record_aarchmrs(source, output, require_generated=True)
        self.assertEqual(result['status'], 'RECORDED')
        self.assertEqual(len(result['generated']), 6)
        self.assertEqual(set(result['retainedArtifacts']), set(poc.AARCHMRS_TABLES))
        for name, artifact in result['retainedArtifacts'].items():
            self.assertEqual(poc.digest(output / artifact['path']), result['generated'][name])
        (self.destination / 'Instructions.json').write_bytes(b'changed')
        with self.assertRaisesRegex(poc.EvidenceError, 'input changed'):
            poc.record_aarchmrs(source, output, require_generated=True)


    def test_copy_mutation_preserves_partial_receipt_without_recorded_success(self):
        source, output = self.prepare_receipt()
        (source / 'build/generated').mkdir(parents=True)
        for name in poc.AARCHMRS_TABLES:
            (source / 'build/generated' / name).write_bytes(('fixture ' + name).encode())
        original_copy = poc.copy_file
        def mutate_before_copy(original, target, maximum=poc.MAX_FILE):
            original.write_bytes(b'changed after generator fingerprint')
            return original_copy(original, target, maximum)
        with patch.object(poc, 'copy_file', side_effect=mutate_before_copy):
            with self.assertRaisesRegex(poc.EvidenceError, 'between observation and retention'):
                poc.record_aarchmrs(source, output, require_generated=True)
        row = poc.read_json(output / 'source/aarchmrs/generated.json')
        self.assertEqual(row['status'], 'PARTIAL')
        self.assertEqual(row['retainedArtifacts'], {})
        self.assertFalse(row['distributionAllowed'])


class GoInputRetentionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='hanlin-go-input-test-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source, self.output, self.cache = self.root / 'source', self.root / 'evidence', self.root / 'modules'
        self.source.mkdir()
        self.output.mkdir()
        self.environment = patch.dict(os.environ, {**EXECUTION, 'GOMODCACHE': str(self.cache), 'GOPATH': str(self.root / 'go')})
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.git = patch.object(poc, 'run', return_value='')
        self.git.start()
        self.addCleanup(self.git.stop)
        self.items = [self.module(name, version) for name, version in poc.BOOTSTRAP_REQUIREMENTS.items()]
        bootstrap_sum = '\n'.join(self.sum_lines(item) for item in self.items) + '\n'
        module, version = poc.BOOTSTRAP_MODULE
        manifest = 'module ' + module + '\n\ngo 1.23.0\n\nrequire (\n' + ''.join('\t' + p + ' ' + v + '\n' for p, v in poc.BOOTSTRAP_REQUIREMENTS.items()) + ')\n'
        self.original = self.module(module, version, manifest, {'go.sum': bootstrap_sum.encode()})
        (self.source / 'go.mod').write_text('module upstream-fixture\ngo 1.26.8\nrequire ' + module + ' ' + version + '\n')
        (self.source / 'go.sum').write_text(self.sum_lines(self.original) + '\n')
        poc.write_json(self.output / 'preflight.json', {'execution': EXECUTION, 'sourceRevision': poc.SOURCE,
                       'stage': 'native', 'distributionAllowed': False,
                       'goMod': poc.digest(self.source / 'go.mod'), 'goSum': poc.digest(self.source / 'go.sum')})
        (self.output / 'go-modules.json').write_text(json.dumps(self.original))

    @staticmethod
    def checksum(files):
        # Independent fixture construction from input bytes, not the ZIP reader under test.
        lines = ''.join(hashlib.sha256(data).hexdigest() + '  ' + name + '\n' for name, data in sorted(files.items()))
        return 'h1:' + base64.b64encode(hashlib.sha256(lines.encode()).digest()).decode()

    def module(self, name, version, manifest=None, extras=None):
        manifest = (manifest or 'module ' + name + '\ngo 1.23.0\n').encode()
        prefix = name + '@' + version + '/'
        files = {'go.mod': manifest, 'LICENSE': b'license fixture only', 'source.go': b'package fixture\n', **(extras or {})}
        path = self.cache / poc.module_cache_path(name, version)
        path.parent.mkdir(parents=True, exist_ok=True)
        archive = Path(str(path) + '.zip')
        with zipfile.ZipFile(archive, 'w') as output:
            for relative, data in reversed(list(files.items())):
                output.writestr(prefix + relative, data)
        Path(str(path) + '.mod').write_bytes(manifest)
        return {'Path': name, 'Version': version, 'Zip': str(archive),
                'Sum': self.checksum({prefix + relative: data for relative, data in files.items()}),
                'GoModSum': self.checksum({'go.mod': manifest})}

    @staticmethod
    def sum_lines(item):
        return item['Path'] + ' ' + item['Version'] + ' ' + item['Sum'] + '\n' + item['Path'] + ' ' + item['Version'] + '/go.mod ' + item['GoModSum']

    def tool_info(self, tool):
        rows = [str(self.root / 'go/bin' / tool) + ': ' + poc.GO,
                '\tpath\t' + poc.BOOTSTRAP_MODULE[0] + '/cmd/' + tool,
                '\tmod\t' + self.original['Path'] + '\t' + self.original['Version'] + '\t' + self.original['Sum']]
        rows += ['\tdep\t' + item['Path'] + '\t' + item['Version'] + '\t' + item['Sum'] for item in self.items]
        return '\n'.join(rows) + '\n'

    def install_tool_fixtures(self):
        directory = self.root / 'go/bin'
        directory.mkdir(parents=True)
        for tool in ('gomobile', 'gobind'):
            (directory / tool).write_bytes(('opaque binary fixture ' + tool).encode())
        def inspect(argv, **kwargs):
            self.assertEqual(argv[:3], ['go', 'version', '-m'])
            kwargs['stdout'].write(self.tool_info(Path(argv[-1]).name).encode())
        return patch.object(poc.subprocess, 'run', side_effect=inspect)

    def test_root_sources_are_authenticated_and_retained_before_any_producer(self):
        count = poc.retain_modules(self.source, self.output)
        self.assertEqual(count, 1)
        receipt = poc.read_json(self.output / 'source/go-modules-retention.json')
        self.assertEqual(receipt['status'], 'COMPLETE')
        item = poc.read_json(self.output / 'source/go-modules.json')[0]
        self.assertTrue(item['contentH1Verified'])
        self.assertEqual(poc.digest(self.output / item['archive'])['sha256'], item['sha256'])

    def test_partial_download_retains_valid_source_but_never_reports_complete(self):
        with (self.output / 'go-modules.json').open('a') as stream:
            stream.write('\n' + json.dumps({'Path': 'missing.example/module', 'Version': 'v1.0.0', 'Error': 'download failed'}))
        with self.assertRaisesRegex(poc.EvidenceError, 'incomplete'):
            poc.retain_modules(self.source, self.output)
        self.assertEqual(poc.read_json(self.output / 'source/go-modules-retention.json')['status'], 'PARTIAL')
        self.assertEqual(len(poc.read_json(self.output / 'source/go-modules.json')), 1)

    def test_truncated_complete_json_cannot_hide_an_unretained_declared_requirement(self):
        (self.source / 'go.mod').write_text((self.source / 'go.mod').read_text() + 'require golang.org/x/mod v0.27.0\n')
        prepared = poc.read_json(self.output / 'preflight.json')
        prepared['goMod'] = poc.digest(self.source / 'go.mod')
        poc.write_json(self.output / 'preflight.json', prepared)
        with self.assertRaisesRegex(poc.EvidenceError, 'exact original declared module graph'):
            poc.retain_modules(self.source, self.output)
        self.assertEqual(poc.read_json(self.output / 'source/go-modules-retention.json')['status'], 'PARTIAL')

    def test_malformed_module_identity_preserves_explicit_unavailable_receipt(self):
        (self.output / 'go-modules.json').write_text(json.dumps({'Path': ['invalid'], 'Version': 'v1.0.0'}))
        with self.assertRaisesRegex(poc.EvidenceError, 'Malformed Go module'):
            poc.retain_modules(self.source, self.output)
        self.assertEqual(poc.read_json(self.output / 'source/go-modules-retention.json')['status'], 'UNAVAILABLE')

    def test_cache_zip_tampering_is_detected_even_when_metadata_and_ziphash_appear_valid(self):
        with zipfile.ZipFile(self.original['Zip'], 'a') as archive:
            archive.writestr(self.original['Path'] + '@' + self.original['Version'] + '/injected.go', b'changed input')
        with self.assertRaisesRegex(poc.EvidenceError, 'ZIP h1'):
            poc.retain_modules(self.source, self.output)
        self.assertEqual(poc.read_json(self.output / 'source/go-modules-retention.json')['status'], 'UNAVAILABLE')

    def test_changed_module_manifest_or_source_pins_fail_closed(self):
        manifest = Path(self.original['Zip']).with_suffix('.mod')
        manifest.write_bytes(b'module tampered.example/input\n')
        with self.assertRaisesRegex(poc.EvidenceError, 'manifest h1'):
            poc.retain_modules(self.source, self.output)
        (self.source / 'go.sum').write_text('altered original pin')
        with self.assertRaisesRegex(poc.EvidenceError, 'pins changed'):
            poc.retain_modules(self.source, self.output)

    def test_cache_path_symlink_and_unexpected_path_cannot_supply_sources(self):
        archive = Path(self.original['Zip'])
        outside = self.root / 'outside.zip'
        archive.replace(outside)
        archive.symlink_to(outside)
        with self.assertRaisesRegex(poc.EvidenceError, 'symlink or escape'):
            poc.retain_modules(self.source, self.output)

    def test_bootstrap_graph_captures_older_requirements_and_actual_tool_identities_offline(self):
        with self.install_tool_fixtures() as inspect:
            result = poc.retain_bootstrap_tools(self.source, self.output)
        self.assertEqual(result['status'], 'COMPLETE')
        self.assertEqual(inspect.call_count, 2)
        self.assertEqual({(m['path'], m['version']) for m in result['modules']},
                         {poc.BOOTSTRAP_MODULE, *poc.BOOTSTRAP_REQUIREMENTS.items()})
        self.assertEqual({item['status'] for item in result['tools'].values()}, {'VERIFIED'})
        self.assertFalse(result['distributionAllowed'])

    def test_missing_bootstrap_cache_is_partial_without_network_fallback(self):
        Path(self.items[0]['Zip']).unlink()
        with self.install_tool_fixtures() as inspect:
            result = poc.retain_bootstrap_tools(self.source, self.output)
        self.assertEqual(result['status'], 'PARTIAL')
        self.assertEqual(len(result['modules']), 3)
        self.assertEqual(inspect.call_count, 2)

    def test_binary_wrong_go_version_changed_checksum_or_replacement_is_rejected(self):
        pins = poc.sum_pins((self.source / 'go.sum').read_text() + '\n'.join(self.sum_lines(item) for item in self.items))
        text = self.tool_info('gomobile')
        for invalid in (text.replace(poc.GO, 'go1.26.7'),
                        text.replace(self.items[0]['Sum'], 'h1:' + 'A' * 43 + '='),
                        text + '\t=>\t/tmp/unversioned\t(devel)\n'):
            with self.subTest(invalid=invalid[-50:]):
                with self.assertRaises(poc.EvidenceError):
                    poc.parse_tool_build_info(invalid, 'gomobile', pins)

    def test_zip_expansion_limit_precedes_member_read(self):
        with patch.object(poc, 'MAX_FILE', 1), patch.object(zipfile.ZipFile, 'open', side_effect=AssertionError('unbounded inflation')):
            with self.assertRaisesRegex(poc.EvidenceError, 'expanded bytes'):
                poc.module_zip_h1(Path(self.original['Zip']), *poc.BOOTSTRAP_MODULE)

    def test_native_failure_still_attempts_bootstrap_retention_and_remains_failed(self):
        poc.retain_modules(self.source, self.output)
        with patch.object(poc, 'record_aarchmrs', return_value={'status': 'NOT_RUN'}), self.install_tool_fixtures():
            with self.assertRaisesRegex(poc.EvidenceError, 'did not succeed'):
                poc.record('native', self.source, self.output, 'failure')
        receipt = poc.read_json(self.output / 'receipt.json')
        self.assertEqual(receipt['status'], 'FAILED')
        self.assertEqual(receipt['bootstrapTools']['status'], 'COMPLETE')
        self.assertEqual(receipt['outputs'], {})
        self.assertEqual(receipt['goModuleSourceCount'], 1)


class GeneratedTableRetentionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='hanlin-generated-retention-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.source, self.output = self.root / 'source', self.root / 'output'
        self.generated = self.source / 'build/generated'
        self.generated.mkdir(parents=True)
        self.expected = {}
        for name in poc.AARCHMRS_TABLES:
            path = self.generated / name
            path.write_bytes(('observed generator fixture ' + name).encode())
            self.expected[name] = poc.digest(path)

    def test_missing_last_observed_file_cannot_leave_partial_retention(self):
        (self.generated / poc.AARCHMRS_TABLES[-1]).unlink()
        with self.assertRaises(OSError):
            poc.retain_aarchmrs_tables(self.source, self.output, self.expected)
        self.assertFalse(self.output.exists())

    def test_changed_source_between_observation_and_copy_is_not_qualified(self):
        original_copy = poc.copy_file
        def mutate_before_copy(source, target, maximum=poc.MAX_FILE):
            source.write_bytes(b'changed after observed fingerprint')
            return original_copy(source, target, maximum)
        with patch.object(poc, 'copy_file', side_effect=mutate_before_copy):
            with self.assertRaisesRegex(poc.EvidenceError, 'between observation and retention'):
                poc.retain_aarchmrs_tables(self.source, self.output, self.expected)

    def test_symlinked_source_and_destination_cannot_escape_owned_output(self):
        name = poc.AARCHMRS_TABLES[0]
        source = self.generated / name
        outside = self.root / 'independent-source'
        source.replace(outside)
        source.symlink_to(outside)
        with self.assertRaisesRegex(poc.EvidenceError, 'symlink or escape'):
            poc.retain_aarchmrs_tables(self.source, self.output, self.expected)
        source.unlink()
        outside.replace(source)
        unrelated = self.root / 'independent-output'
        unrelated.mkdir()
        parent = self.output / 'source/aarchmrs'
        parent.mkdir(parents=True)
        (parent / 'generated').symlink_to(unrelated, target_is_directory=True)
        with self.assertRaisesRegex(poc.EvidenceError, 'symlink or escape'):
            poc.retain_aarchmrs_tables(self.source, self.output, self.expected)
        self.assertEqual(list(unrelated.iterdir()), [])

    def test_existing_generated_evidence_is_never_overwritten(self):
        target = self.output / 'source/aarchmrs/generated' / poc.AARCHMRS_TABLES[-1]
        target.parent.mkdir(parents=True)
        target.write_bytes(b'earlier independent evidence')
        with self.assertRaisesRegex(poc.EvidenceError, 'replace retained'):
            poc.retain_aarchmrs_tables(self.source, self.output, self.expected)
        self.assertEqual(target.read_bytes(), b'earlier independent evidence')
        self.assertEqual(len(list(target.parent.iterdir())), 1)

    def test_invalid_table_name_or_size_fails_before_copy(self):
        for invalid in ({'../escape': self.expected[poc.AARCHMRS_TABLES[0]]},
                        {poc.AARCHMRS_TABLES[0]: {'sizeBytes': True, 'sha256': '0' * 64}},
                        {poc.AARCHMRS_TABLES[0]: {'sizeBytes': 64 * 1024 * 1024 + 1, 'sha256': '0' * 64}}):
            with self.subTest(invalid=invalid), patch.object(poc, 'copy_file', side_effect=AssertionError('unbounded copy')):
                with self.assertRaises(poc.EvidenceError):
                    poc.retain_aarchmrs_tables(self.source, self.output, invalid)
        self.assertFalse(self.output.exists())


class ExecutedBinaryRetentionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='hanlin-executed-binary-test-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.binary = self.root / 'functional-binary'
        self.binary.write_bytes(b'opaque executed binary fixture')
        self.output = self.root / 'retained'

    def test_retained_bytes_match_the_pre_execution_fingerprint(self):
        expected = poc.digest(self.binary)
        result = poc.retain_executed_binary(self.binary, self.output, expected)
        self.assertEqual(poc.digest(self.output / result['path']), expected)
        self.assertEqual(result['sha256'], expected['sha256'])

    def test_changed_executable_cannot_be_labeled_as_successfully_executed(self):
        expected = poc.digest(self.binary)
        self.binary.write_bytes(b'different binary after execution')
        with self.assertRaisesRegex(poc.EvidenceError, 'changed since'):
            poc.retain_executed_binary(self.binary, self.output, expected)

    def test_oversized_executable_is_rejected_before_reading_or_copying(self):
        with self.binary.open('wb') as stream:
            stream.truncate(128 * 1024 * 1024 + 1)
        with patch.object(poc.shutil, 'copyfile', side_effect=AssertionError('unbounded copy')):
            with self.assertRaisesRegex(poc.EvidenceError, 'bounded regular file'):
                poc.retain_executed_binary(self.binary, self.output, {})


if __name__ == '__main__':
    unittest.main(verbosity=2)
