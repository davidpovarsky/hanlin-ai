"""Negative controls for authenticated proof reuse; no native tests are rerun here."""
from pathlib import Path
import copy
import difflib
import hashlib
import importlib.util
import io
import json
import os
import re
import subprocess
import sys
import tarfile
import tempfile
import unittest
import warnings
import zipfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
with patch.dict(os.environ, {'SPLIT_EVIDENCE': str(ROOT/'build/foreground-reuse-tests')}):
    spec = importlib.util.spec_from_file_location('restore_host_proof', Path(__file__).with_name('restore_host_proof.py'))
    guard = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(guard)


class ForegroundProofTests(unittest.TestCase):
    prefix = 'app-split-evidence/foreground/'
    platform = 'ProductName: macOS\nProductVersion: 27.0.1\nBuildVersion: 26A434\narm64\nXcode 27.2\nBuild version 27B52\n'

    def setUp(self):
        origin = ROOT/'docs/agent-sdk/evidence/miniapps-native-45133337462'
        self.files = {self.prefix+'foreground-results.json': (origin/'foreground-results.json').read_bytes()}
        for source in (origin/'foreground-origin').iterdir():
            if source.is_file():
                self.files[self.prefix+'raw-origin/'+source.name] = source.read_bytes()
        for source in (ROOT/'docs/agent-sdk/evidence/foreground-reuse-20261123/original-raw').iterdir():
            if source.is_file():
                self.files[self.prefix+'raw-origin/'+source.name] = source.read_bytes()
        self.files['app-split-evidence/preflight.log'] = (self.platform+'original SDK list follows\n').encode()
        self.report = json.loads(self.files[self.prefix+'foreground-results.json'])
        self.origin_sha = self.report['commit_base_at_execution']
        self.toolchain = self.report['toolchain']
        self.compiler_tools = copy.deepcopy(self.report['compiler_tools'])

        # This immutable proof belongs to the original source, not today's App.
        # Materialize the real Git bytes captured in its manifest so negative
        # controls reach the intended admission gate without blessing new code.
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        historical_root = Path(temporary.name)
        original_root = Path(self.report['binaries'][0]['compile_event']['cwd'])
        expected = dict(self.report['source_sha256'])
        for record in self.report['runner_sources']:
            expected[Path(record['path']).relative_to(original_root).as_posix()] = record['sha256']
        source_archive = Path(__file__).with_name('Fixtures')/'foreground53-original-source.tar.gz'
        with tarfile.open(source_archive, 'r:gz') as archive:
            members = archive.getmembers()
            self.assertEqual(len(members), len(expected))
            self.assertEqual({member.name for member in members}, set(expected))
            for member in members:
                relative = Path(member.name)
                self.assertFalse(relative.is_absolute() or '..' in relative.parts)
                self.assertTrue(member.isfile())
                self.assertLessEqual(member.size, 1_000_000)
                data = archive.extractfile(member).read()
                self.assertEqual(hashlib.sha256(data).hexdigest(), expected[member.name])
                destination = historical_root/relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(data)
        original_sources = patch.object(guard, 'ROOT', historical_root)
        original_sources.start()
        self.addCleanup(original_sources.stop)

    def report_change(self, update):
        report = json.loads(self.files[self.prefix+'foreground-results.json'])
        update(report)
        self.files[self.prefix+'foreground-results.json'] = (json.dumps(report,indent=2)+'\n').encode()

    def raw_change(self, name, contents):
        key = self.prefix+'raw-origin/'+name
        self.files[key] = contents
        manifest_key = self.prefix+'raw-origin/manifest.json'
        manifest = json.loads(self.files[manifest_key])
        changed = None
        for record in manifest['files']:
            if Path(record['path']).name == name:
                record.update(bytes=len(contents),sha256=hashlib.sha256(contents).hexdigest())
                changed = record
        self.assertIsNotNone(changed)
        data = (json.dumps(manifest,indent=2)+'\n').encode()
        self.files[manifest_key] = data
        self.report_change(lambda r:r['raw_evidence_manifest'].update(bytes=len(data),sha256=hashlib.sha256(data).hexdigest()))
        return changed

    def validate(self, *, duplicate=None):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream,'w') as packed:
            for name,data in self.files.items():
                packed.writestr(name,data)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter('ignore',UserWarning)
                    packed.writestr(duplicate,self.files[duplicate])
        stream.seek(0)
        with zipfile.ZipFile(stream) as packed:
            return guard.validate_foreground(packed,self.origin_sha,self.platform,self.toolchain,self.compiler_tools)

    def test_original_raw_foreground53_is_admitted(self):
        report,payload,_ = self.validate()
        self.assertEqual(report['count'],53)
        self.assertEqual(len(payload),20)

    def test_original_proof_still_rejects_current_changed_source(self):
        with patch.object(guard, 'ROOT', ROOT):
            with self.assertRaisesRegex(ValueError, 'source/test closure'):
                self.validate()

    def test_changed_source_digest_invalidates(self):
        self.report_change(lambda r:r['source_sha256'].__setitem__(next(iter(r['source_sha256'])),'0'*64))
        with self.assertRaisesRegex(ValueError,'source/test closure'):
            self.validate()

    def test_missing_source_invalidates_even_with_53_pass_claim(self):
        self.report_change(lambda r:r['source_sha256'].pop(next(iter(r['source_sha256']))))
        with self.assertRaisesRegex(ValueError,'source/test closure'):
            self.validate()

    def test_changed_runner_invalidates(self):
        self.report_change(lambda r:r['runner_sources'][0].update(sha256='0'*64))
        with self.assertRaisesRegex(ValueError,'runner/provenance content'):
            self.validate()

    def test_missing_provenance_runner_invalidates(self):
        self.report_change(lambda r:r['runner_sources'].pop())
        with self.assertRaisesRegex(ValueError,'runner/provenance source closure'):
            self.validate()

    def test_changed_platform_invalidates(self):
        self.platform += 'changed Xcode build'
        with self.assertRaisesRegex(ValueError,'fingerprint changed'):
            self.validate()

    def test_changed_swift_toolchain_invalidates(self):
        self.toolchain += ' different'
        with self.assertRaisesRegex(ValueError,'Swift version'):
            self.validate()

    def test_changed_actual_compiler_bytes_invalidates(self):
        self.compiler_tools[0]['sha256'] = '0'*64
        with self.assertRaisesRegex(ValueError,'compiler fingerprint'):
            self.validate()

    def test_wrong_origin_source_invalidates(self):
        self.origin_sha = '0'*40
        with self.assertRaisesRegex(ValueError,'wrong source'):
            self.validate()

    def test_raw_result_corruption_invalidates(self):
        self.files[self.prefix+'raw-origin/raw-005-tests-foreground.stdout.log'] = b'{}'
        with self.assertRaisesRegex(ValueError,'checksum mismatch'):
            self.validate()

    def test_rehashed_incomplete_raw_result_still_invalidates(self):
        key = self.prefix+'raw-origin/raw-005-tests-foreground.stdout.log'
        result = json.loads(self.files[key])
        result['tests'].pop()
        record = self.raw_change('raw-005-tests-foreground.stdout.log',json.dumps(result).encode())
        key = self.prefix+'raw-origin/commands.jsonl'
        trace = [json.loads(line) for line in self.files[key].decode().splitlines()]
        next(e for e in trace if e['kind']=='completed' and 'tests-foreground' in e['stdout']['path'])['stdout'] = record
        self.raw_change('commands.jsonl',('\n'.join(json.dumps(e) for e in trace)+'\n').encode())
        with self.assertRaisesRegex(ValueError,'53 unique passes'):
            self.validate()

    def test_rehashed_failed_native_command_still_invalidates(self):
        key = self.prefix+'raw-origin/commands.jsonl'
        trace = [json.loads(line) for line in self.files[key].decode().splitlines()]
        next(e for e in trace if e['kind']=='completed' and 'tests-foreground' in e['stdout']['path'])['exit_code'] = 1
        self.raw_change('commands.jsonl',('\n'.join(json.dumps(e) for e in trace)+'\n').encode())
        with self.assertRaisesRegex(ValueError,'command failed'):
            self.validate()

    def test_rehashed_different_executed_binary_still_invalidates(self):
        key = self.prefix+'raw-origin/commands.jsonl'
        trace = [json.loads(line) for line in self.files[key].decode().splitlines()]
        for event in trace:
            if ((event['kind']=='start' and event['label']=='tests-foreground')
                    or (event['kind']=='completed' and 'tests-foreground' in event['stdout']['path'])):
                event['argv'][0] += '-different'
        self.raw_change('commands.jsonl',('\n'.join(json.dumps(e) for e in trace)+'\n').encode())
        with self.assertRaisesRegex(ValueError,'executed test'):
            self.validate()

    def test_rehashed_canonical_dependency_mismatch_still_invalidates(self):
        name = 'contracts-provenance.json'
        proof = json.loads(self.files[self.prefix+'raw-origin/'+name])
        proof['inputs']['dependency_outputs'][0]['sha256'] = '0'*64
        record = self.raw_change(name,(json.dumps(proof,indent=2)+'\n').encode())
        self.report_change(lambda r:r['canonical_provenance']['contracts'].__setitem__('provenance',record))
        with self.assertRaisesRegex(ValueError,'canonical compiler/output lineage'):
            self.validate()

    def test_duplicate_archive_member_invalidates(self):
        with self.assertRaisesRegex(ValueError,'duplicate'):
            self.validate(duplicate=self.prefix+'foreground-results.json')

    def test_missing_raw_trace_invalidates(self):
        del self.files[self.prefix+'raw-origin/commands.jsonl']
        with self.assertRaisesRegex(ValueError,'Missing'):
            self.validate()


    def test_failed_admission_emits_false_and_keeps_actual_execution_required(self):
        with tempfile.TemporaryDirectory() as temporary:
            evidence = Path(temporary)
            outputs = evidence/'outputs'
            with patch.object(guard,'EVIDENCE',evidence), patch.dict(os.environ,{
                    'HOST_PROOF_RUN_ID':'','FOREGROUND_PROOF_RUN_ID':'45133337462','GITHUB_OUTPUT':str(outputs)}), patch.object(
                    guard,'restore_foreground',side_effect=ValueError('source changed')):
                guard.main()
            self.assertIn('foreground_reused=false',outputs.read_text().splitlines())
            self.assertEqual(json.loads((evidence/'foreground-reuse.json').read_text())['status'],'INVALIDATED')

    def test_default_does_not_request_or_skip_native_foreground(self):
        with tempfile.TemporaryDirectory() as temporary:
            evidence = Path(temporary)
            outputs = evidence/'outputs'
            with patch.object(guard,'EVIDENCE',evidence), patch.dict(os.environ,{
                    'HOST_PROOF_RUN_ID':'','FOREGROUND_PROOF_RUN_ID':'','GITHUB_OUTPUT':str(outputs)}), patch.object(
                    guard,'restore_foreground',side_effect=AssertionError('Unexpected reuse')) as restore:
                guard.main()
            restore.assert_not_called()
            self.assertIn('foreground_reused=false',outputs.read_text().splitlines())
            self.assertEqual(json.loads((evidence/'foreground-reuse.json').read_text())['status'],'NOT_REQUESTED')


class RequestedPairReuseTests(unittest.TestCase):
    def test_invalid_required_pair_exits_before_next_command_and_retains_both_receipts(self):
        # Exercise the real process exit boundary, not a swallowed exception:
        # the following command represents downstream work in a success-only step.
        script = """
from pathlib import Path
import importlib.util, os, sys
from unittest.mock import patch
out = Path(sys.argv[1])
os.environ.update(SPLIT_EVIDENCE=str(out), GITHUB_OUTPUT=str(out/'outputs'),
                  HOST_PROOF_RUN_ID='44351078724', FOREGROUND_PROOF_RUN_ID='45133337462',
                  PAIRED_PROOF_REUSE_REQUIRED='true')
spec = importlib.util.spec_from_file_location('guard', sys.argv[2])
guard = importlib.util.module_from_spec(spec)
spec.loader.exec_module(guard)
def admitted(_): return {'status': 'REUSED_VERIFIED_PASS'}
def rejected(_): raise ValueError('exact input mismatch retained')
with patch.object(guard, 'restore', rejected if sys.argv[3] == 'host' else admitted), \
     patch.object(guard, 'restore_foreground', rejected if sys.argv[3] == 'foreground' else admitted):
    guard.main()
(out/'baseline-executed').write_text('unexpected fallback')
"""
        for failed in ('host', 'foreground'):
            with self.subTest(failed=failed), tempfile.TemporaryDirectory() as temporary:
                out = Path(temporary)
                result = subprocess.run([sys.executable, '-c', script, temporary,
                                         str(Path(__file__).with_name('restore_host_proof.py')), failed],
                                        capture_output=True, text=True, timeout=10)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('Inspect the mismatch', result.stderr)
                self.assertFalse((out/'baseline-executed').exists())
                receipts = {name:json.loads((out/(name+'-reuse.json')).read_text())
                            for name in ('host','foreground')}
                self.assertEqual(receipts[failed]['status'], 'INVALIDATED')
                self.assertEqual(receipts[failed]['reason'], 'exact input mismatch retained')
                self.assertEqual(receipts['foreground' if failed == 'host' else 'host']['status'],
                                 'REUSED_VERIFIED_PASS')
                self.assertIn(('reused' if failed == 'host' else 'foreground_reused')+'=false',
                              (out/'outputs').read_text().splitlines())

    def test_required_pair_proceeds_only_with_both_admitted_proofs(self):
        with tempfile.TemporaryDirectory() as temporary:
            evidence = Path(temporary)
            outputs = evidence/'outputs'
            with patch.object(guard,'EVIDENCE',evidence), patch.dict(os.environ,{
                    'HOST_PROOF_RUN_ID':'44351078724','FOREGROUND_PROOF_RUN_ID':'45133337462',
                    'PAIRED_PROOF_REUSE_REQUIRED':'true','GITHUB_OUTPUT':str(outputs)}), patch.object(
                    guard,'restore',return_value={'status':'REUSED_VERIFIED_PASS'}), patch.object(
                    guard,'restore_foreground',return_value={'status':'REUSED_VERIFIED_PASS'}):
                guard.main()
            self.assertEqual(outputs.read_text().splitlines(), ['reused=true','foreground_reused=true'])

    def test_optional_pair_keeps_existing_invalidation_behavior(self):
        with tempfile.TemporaryDirectory() as temporary:
            evidence = Path(temporary)
            outputs = evidence/'outputs'
            with patch.object(guard,'EVIDENCE',evidence), patch.dict(os.environ,{
                    'HOST_PROOF_RUN_ID':'44351078724','FOREGROUND_PROOF_RUN_ID':'45133337462',
                    'PAIRED_PROOF_REUSE_REQUIRED':'false','GITHUB_OUTPUT':str(outputs)}), patch.object(
                    guard,'restore',side_effect=ValueError('changed Host')), patch.object(
                    guard,'restore_foreground',side_effect=ValueError('changed foreground')):
                guard.main()
            self.assertEqual(outputs.read_text().splitlines(), ['reused=false','foreground_reused=false'])


class HostProofRestorationTests(unittest.TestCase):
    """Constructed transport controls; no Host/native suite or archive is certified."""

    def restore_fixture(self, complete, *, focused=(7, 7, 0, 0),
                        source_error=False, changed_platform=False, bad_digest=False,
                        current_cohort=False, cohort_change=None,
                        missing_step=None, step_outcomes=None):
        def raw_counts(values):
            return ''.join(f'ℹ {name} {value}\n' for name, value in
                           zip(('tests', 'pass', 'fail', 'skipped'), values))
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            evidence = root/'evidence'
            evidence.mkdir()
            if current_cohort:
                # Copy genuine source bytes, not a synthetic passing cohort or
                # a replacement fingerprint implementation.
                host = ROOT/'AI_HLY/Downstream/RuntimeCore/Node/Host'
                for source in [host/'package.json', *sorted((host/'Tests').rglob('*'))]:
                    if source.is_dir():
                        continue
                    self.assertFalse(source.is_symlink())
                    target = root/source.relative_to(ROOT)
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(source.read_bytes())
                if cohort_change is not None:
                    cohort_change(root)
            platform = {'sw_vers': 'ProductName: macOS\nProductVersion: 27.0.1\nBuildVersion: 26A434\n',
                        'uname': 'arm64\n', 'xcodebuild': 'Xcode 27.2\nBuild version 27B52\n'}
            raw_platform = ''.join(platform.values()) + 'Original remaining preflight output\n'
            if changed_platform:
                raw_platform = raw_platform.replace('27B52', '27B51')
            host_files = {'RuntimeHostResources.zip': b'constructed guard fixture; not a Runtime Host',
                          'host-metadata.json': b'{"tests":"passed"}\n',
                          'runtime-host.sha256': b'constructed fixture\n'}
            stream = io.BytesIO()
            with zipfile.ZipFile(stream, 'w') as packed:
                for name, data in host_files.items():
                    packed.writestr('runtime-host/'+name, data)
                packed.writestr('app-split-evidence/preflight.log', raw_platform)
                packed.writestr('app-split-evidence/package-lifecycle.log', raw_counts(focused))
                packed.writestr('app-split-evidence/native-dependencies.log', raw_counts(complete))
            archive = stream.getvalue()
            repository, origin = 'davidpovarsky/hanlin-ai', '47264940363'
            steps = ['Verify actual Mac toolchain, disk and installed simulator tooling',
                     'Reproduce and verify affected package lifecycle on the actual Mac first',
                     'Prepare existing native dependencies and Runtime host']
            responses = {
                f'repos/{repository}/actions/runs/{origin}':
                    {'status': 'completed', 'head_repository': {'full_name': repository}, 'head_sha': 'a'*40},
                f'repos/{repository}/actions/runs/{origin}/jobs?per_page=100':
                    {'jobs': [{'name': 'miniapps', 'id': 144813162459,
                               'steps': [{'name': name, 'conclusion': 'success'} for name in steps]}]},
                f'repos/{repository}/actions/runs/{origin}/artifacts':
                    {'artifacts': [{'name': 'app-split-'+origin, 'expired': False, 'id': 15811244836,
                                    'digest': 'sha256:'+('0'*64 if bad_digest else
                                                          hashlib.sha256(archive).hexdigest())}]},
            }
            job_steps = responses[f'repos/{repository}/actions/runs/{origin}/jobs?per_page=100']['jobs'][0]['steps']
            if missing_step is not None:
                job_steps[:] = [step for step in job_steps if step['name'] != missing_step]
            for step in job_steps:
                if step['name'] in (step_outcomes or {}):
                    step['conclusion'] = step_outcomes[step['name']]
            fingerprint = '{"versions":{"node":"fixture"},"platform":"darwin","arch":"arm64"}'
            verifier_calls = []

            def output(*argv):
                if argv[:2] == ('gh', 'api'):
                    return json.dumps(responses[argv[2]])
                if argv[0] in platform:
                    return platform[argv[0]]
                self.assertEqual(argv, ('node', '-p',
                                       'JSON.stringify({versions:process.versions,platform:process.platform,arch:process.arch})'))
                return fingerprint

            def run(argv, **kwargs):
                self.assertTrue(kwargs['check'])
                self.assertEqual(kwargs['cwd'], root)
                if argv[:2] == ['gh', 'api']:
                    self.assertEqual(argv[2], f'repos/{repository}/actions/artifacts/15811244836/zip')
                    kwargs['stdout'].write(archive)
                    return subprocess.CompletedProcess(argv, 0)
                self.assertEqual(argv[:3], ['python3', 'Scripts/Runtime/runtime_host_archive.py', 'reuse'])
                self.assertEqual(argv[4:], ['--node-fingerprint', fingerprint])
                self.assertEqual({p.name:p.read_bytes() for p in Path(argv[3]).iterdir()}, host_files)
                verifier_calls.append(argv)
                if source_error:
                    raise subprocess.CalledProcessError(1, argv)
                return subprocess.CompletedProcess(argv, 0)

            result, error = None, None
            with patch.object(guard, 'ROOT', root), patch.object(guard, 'EVIDENCE', evidence), \
                 patch.dict(os.environ, {'GITHUB_REPOSITORY': repository, 'RUNNER_TEMP': str(root)}), \
                 patch.object(guard, 'output', side_effect=output), \
                 patch.object(guard.subprocess, 'run', side_effect=run):
                try:
                    result = guard.restore(origin)
                except (ValueError, subprocess.CalledProcessError) as caught:
                    error = caught
            destination = root/'build/runtime-host'
            copied = {p.name:p.read_bytes() for p in destination.iterdir()} if destination.exists() else {}
            proof = evidence/'reused-host-origin'/origin
            retained = sorted(p.name for p in proof.iterdir()) if proof.exists() else []
            return result, error, verifier_calls, copied, retained, host_files

    def test_current_complete220_is_admitted_before_unchanged_archive_verifier(self):
        result, error, calls, copied, retained, expected = self.restore_fixture((220, 219, 0, 1))
        self.assertIsNone(error)
        self.assertEqual(result['host'], {'tests':220, 'pass':219, 'fail':0, 'skipped':1})
        self.assertEqual(result['status'], 'REUSED_VERIFIED_PASS')
        self.assertEqual(len(calls), 1)
        self.assertEqual(copied, expected)
        self.assertEqual(retained, ['native-dependencies.log', 'package-lifecycle.log', 'preflight.log'])

    def test_original_complete153_retains_compatibility(self):
        result, error, calls, copied, _, expected = self.restore_fixture((153, 152, 0, 1))
        self.assertIsNone(error)
        self.assertEqual(result['host'], {'tests':153, 'pass':152, 'fail':0, 'skipped':1})
        self.assertEqual(len(calls), 1)
        self.assertEqual(copied, expected)

    def assert_counts_rejected(self, complete, **kwargs):
        result, error, calls, copied, retained, _ = self.restore_fixture(complete, **kwargs)
        self.assertIsNone(result)
        self.assertIsInstance(error, ValueError)
        self.assertIn('exact Host case counts', str(error))
        self.assertEqual((calls, copied, retained), ([], {}, []))

    def test_unreviewed_case_count_is_rejected(self):
        for count in (152, 154, 219, 221):
            with self.subTest(count=count):
                self.assert_counts_rejected((count, count-1, 0, 1))

    def test_any_failed_case_is_rejected(self):
        self.assert_counts_rejected((220, 218, 1, 1))

    def test_extra_skip_is_rejected(self):
        self.assert_counts_rejected((220, 218, 0, 2))

    def test_changed_zero_skip_signature_is_rejected(self):
        self.assert_counts_rejected((220, 220, 0, 0))

    def test_incomplete_focused_lifecycle_is_rejected(self):
        self.assert_counts_rejected((220, 219, 0, 1), focused=(7, 6, 1, 0))

    def test_current_counts_cannot_bypass_original_source_verifier(self):
        result, error, calls, copied, retained, _ = self.restore_fixture((220, 219, 0, 1), source_error=True)
        self.assertIsNone(result)
        self.assertIsInstance(error, subprocess.CalledProcessError)
        self.assertEqual(len(calls), 1)
        self.assertEqual((copied, retained), ({}, []))

    def test_changed_platform_cannot_restore_or_publish_proof(self):
        result, error, calls, copied, retained, _ = self.restore_fixture((220, 219, 0, 1), changed_platform=True)
        self.assertIsNone(result)
        self.assertIn('fingerprint changed', str(error))
        self.assertEqual((calls, copied, retained), ([], {}, []))

    def test_bad_outer_digest_cannot_restore_or_publish_proof(self):
        result, error, calls, copied, retained, _ = self.restore_fixture((220, 219, 0, 1), bad_digest=True)
        self.assertIsNone(result)
        self.assertIn('outer checksum mismatch', str(error))
        self.assertEqual((calls, copied, retained), ([], {}, []))


    def test_current_complete350_requires_original_test_source_fingerprint(self):
        result, error, calls, copied, retained, expected = self.restore_fixture(
            (350, 349, 0, 1), current_cohort=True)
        # With the original guard this first assertion fails at its actual
        # unsupported-cohort refusal, before any new helper is referenced.
        self.assertIsNone(error)
        self.assertEqual(guard.host350_test_input_hash(),
                         '5bccc357bad4ab425cd6db76b75896a2ded263a3b2e1376a101285bb0eab8dcf')
        self.assertEqual(result['host'], {'tests':350, 'pass':349, 'fail':0, 'skipped':1})
        self.assertEqual(result['status'], 'REUSED_VERIFIED_PASS')
        self.assertEqual(len(calls), 1)
        self.assertEqual(copied, expected)
        self.assertEqual(retained, ['native-dependencies.log', 'package-lifecycle.log', 'preflight.log'])

    def test_current350_wrong_totals_failures_skips_and_focused_count_are_rejected(self):
        for complete in ((349, 348, 0, 1), (351, 350, 0, 1),
                         (350, 348, 1, 1), (350, 348, 0, 2), (350, 350, 0, 0)):
            with self.subTest(complete=complete):
                self.assert_counts_rejected(complete, current_cohort=True)
        self.assert_counts_rejected((350, 349, 0, 1), focused=(7, 6, 1, 0),
                                    current_cohort=True)

    def test_current350_changed_missing_added_test_inputs_and_recipe_are_rejected(self):
        for kind in ('changed-test', 'missing-test', 'added-test', 'changed-recipe'):
            with self.subTest(kind=kind):
                def change(root):
                    host = root/'AI_HLY/Downstream/RuntimeCore/Node/Host'
                    target = host/'Tests/miniapp-visual-native-values.test.mjs'
                    if kind == 'changed-test':
                        target.write_bytes(target.read_bytes()+b'\n// unreviewed cohort change\n')
                    elif kind == 'missing-test':
                        target.unlink()
                    elif kind == 'added-test':
                        (host/'Tests/unreviewed-added.test.mjs').write_text(
                            "throw new Error('not executed by this guard fixture');\n")
                    else:
                        recipe = json.loads((host/'package.json').read_text())
                        recipe['scripts']['test'] = 'node --test Tests/package-lifecycle.test.mjs'
                        (host/'package.json').write_text(json.dumps(recipe)+'\n')
                result, error, calls, copied, retained, _ = self.restore_fixture(
                    (350, 349, 0, 1), current_cohort=True, cohort_change=change)
                self.assertIsNone(result)
                self.assertIsInstance(error, ValueError)
                self.assertIn('350 Host test-source fingerprint changed', str(error))
                self.assertEqual((calls, copied, retained), ([], {}, []))

    def test_current350_requires_all_original_successful_prerequisite_steps(self):
        steps = ('Verify actual Mac toolchain, disk and installed simulator tooling',
                 'Reproduce and verify affected package lifecycle on the actual Mac first',
                 'Prepare existing native dependencies and Runtime host')
        for step in steps:
            for outcome in ('missing', 'failure', 'cancelled', 'skipped'):
                with self.subTest(step=step, outcome=outcome):
                    options = ({'missing_step': step} if outcome == 'missing'
                               else {'step_outcomes': {step: outcome}})
                    result, error, calls, copied, retained, _ = self.restore_fixture(
                        (350, 349, 0, 1), current_cohort=True, **options)
                    self.assertIsNone(result)
                    self.assertIsInstance(error, ValueError)
                    self.assertIn('Original Host prerequisite did not pass', str(error))
                    self.assertEqual((calls, copied, retained), ([], {}, []))

    def test_current350_source_verifier_refusal_cannot_publish_proof(self):
        result, error, calls, copied, retained, _ = self.restore_fixture(
            (350, 349, 0, 1), current_cohort=True, source_error=True)
        self.assertIsNone(result)
        self.assertIsInstance(error, subprocess.CalledProcessError)
        self.assertEqual(len(calls), 1)
        self.assertEqual((copied, retained), ({}, []))

    def test_current350_preserves_platform_and_outer_digest_guards(self):
        for options, message in (({'changed_platform': True}, 'fingerprint changed'),
                                 ({'bad_digest': True}, 'outer checksum mismatch')):
            with self.subTest(options=options):
                result, error, calls, copied, retained, _ = self.restore_fixture(
                    (350, 349, 0, 1), current_cohort=True, **options)
                self.assertIsNone(result)
                self.assertIsInstance(error, ValueError)
                self.assertIn(message, str(error))
                self.assertEqual((calls, copied, retained), ([], {}, []))


class PreparedHostInputsTests(unittest.TestCase):
    """Constructed transport/source controls, never Host or native execution."""

    origin_sha = 'a'*40
    current_sha = 'b'*40
    run_id = '47264940363'
    native_names = (
        'RuntimeDependencies.lock.json', 'Scripts/Expo/dependency-lock.json',
        'Scripts/Expo/prepare-ios-dependencies.mjs', 'Scripts/Expo/build-original-expo-source.mjs',
        'Scripts/Expo/build-original-widget-runtime.mjs', 'Scripts/Expo/package-lock.json',
        'Scripts/Expo/babel.config.cjs', 'Scripts/ExpoNativeAPI/dependency-lock.json',
        'Scripts/ExpoNativeAPI/prepare-ios-dependencies.mjs', 'Scripts/ExpoNativeAPI/multiscene-patch.mjs',
        'Scripts/NativeScript/dependency-lock.json', 'Scripts/NativeScript/package-lock.json',
        'Scripts/NativeScript/prepare-ios-dependencies.mjs', 'Scripts/NativeScript/build-metadata-tool.py',
        'Scripts/NativeScript/build-step-metadata-generator-wrapper.py', 'Scripts/Runtime/prepare-runtime-core.sh')
    # Keep the fixture independent of added implementation names so the original
    # restore() reproduces the real preparation-order failure before the fix.
    docs = tuple('docs/miniapp-sdk/'+name for name in (
        'MANIFEST_REFERENCE.md','extension-reachability.json','extension-reachability.md','source-inventory.json'))
    widget = ('Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/'
              'ExpoWidgets.bundle/original-runtime-receipt.json')
    producers = (
        'Scripts/Audit/audit-miniapp-sdk.mjs','Scripts/Audit/audit_miniapp_reachability.py',
        'Scripts/Audit/miniapp-manifest-contracts.mjs','Scripts/Audit/miniapp-runtime-contract.mjs',
        'Scripts/Audit/miniapp-expo-operations.mjs','Scripts/CI/IntegrationValidation/project_graph.py',
        'Scripts/ProductSplit/extension_inventory.py')

    @staticmethod
    def data(value):
        return (json.dumps(value, ensure_ascii=False, indent=2)+'\n').encode()

    @staticmethod
    def digest(value):
        return hashlib.sha256(value).hexdigest()

    @staticmethod
    def zip_bytes(files, duplicate=None):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream,'w') as packed:
            for name, data in files.items():
                packed.writestr(name,data)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter('ignore',UserWarning)
                    packed.writestr(duplicate,files[duplicate])
        return stream.getvalue()

    def write(self, name, data):
        path = self.root/name
        path.parent.mkdir(parents=True,exist_ok=True)
        path.write_bytes(data)

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)/'repository'; self.root.mkdir()
        self.evidence = self.root/'build/evidence'; self.evidence.mkdir(parents=True)
        self.native_source = 'Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Original/WidgetsModule.swift'
        self.other_swift = 'AI_HLY/UnreferencedSurface.swift'
        sources = {name:('constructed source '+name+'\n').encode() for name in self.native_names+self.producers}
        sources.update({self.native_source:b'struct OriginalWidget {}\n', self.other_swift:b'struct NoSymbolHit {}\n',
            'Scripts/MiniApps/stage-sdk.mjs':b'constructed collector identity\n',
            'Scripts/MiniApps/install-tooling.mjs':b'constructed tooling identity\n',
            'AI_HLY.xcodeproj/project.pbxproj':b'constructed project graph\n',
            'Fixture.entitlements':b'constructed entitlements\n',
            'Scripts/Expo/package.json':self.data({'dependencies':{'expo-widgets':'1.0.0'}}),
            'Scripts/Expo/dependency-lock.json':self.data({'expo':{'widgetsVersion':'1.0.0'}}),
            str(Path(self.widget).with_name('ExpoWidgets.bundle')):b'constructed original widget bundle\n',
            str(Path(self.widget).with_name('ExpoWidgetsLayoutRegistry.json')):b'{}\n'})
        upstream_row = {'local':self.native_source,'localSHA256':self.digest(sources[self.native_source]),
                        'upstreamPublication':{'package':'expo-widgets','version':'1.0.0'}}
        sources['docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json'] = self.data({'files':[upstream_row]})
        self.tracked_swift = {self.native_source,self.other_swift}
        native_inputs = {name:self.digest(sources[name]) for name in self.native_names}
        self.original_native = {'schemaVersion':1,'sourceCommit':self.origin_sha,
                                'declaredInputCount':16,'inputSHA256':native_inputs}
        self.current_native = {**self.original_native,'sourceCommit':self.current_sha}
        (self.evidence/'sdk-native-locked-before.json').write_bytes(self.data(self.current_native))
        audit_sources = [{'path':name,'sha256':self.digest(sources[name])} for name in self.producers]
        upstream_producer = b'constructed original upstream build-bundle\n'
        inputs = {'packageVersion':'1.0.0','packageLockSHA256':native_inputs['Scripts/Expo/package-lock.json'],
                  'babelSHA256':native_inputs['Scripts/Expo/babel.config.cjs'],
                  'producerSHA256':native_inputs['Scripts/Expo/build-original-widget-runtime.mjs'],
                  'nativeSources':[{'path':self.native_source,'sha256':upstream_row['localSHA256']}],
                  'originalProducerSHA256':self.digest(upstream_producer)}
        widget = {'schemaVersion':1,'inputSHA256':self.digest(self.data(inputs)),**inputs,
                  'bundleSHA256':self.digest(sources[str(Path(self.widget).with_name('ExpoWidgets.bundle'))]),
                  'registrySHA256':self.digest(sources[str(Path(self.widget).with_name('ExpoWidgetsLayoutRegistry.json'))])}
        self.after = {
            self.docs[0]:b'Original manifest documentation\n', self.docs[2]:b'Original reachability documentation\n',
            self.docs[3]:self.data({'schemaVersion':1,'sourceCommit':self.origin_sha,'sources':audit_sources}),
            self.docs[1]:self.data({'schemaVersion':1,'sourceCommit':self.origin_sha,'sdkSources':audit_sources,
                'sourceRefs':{'native':{'file':self.native_source,'sha256':upstream_row['localSHA256']}},
                'entitlements':{'Fixture.entitlements':{'sha256':self.digest(sources['Fixture.entitlements'])}}}),
            self.widget:self.data(widget)}
        self.before = {name:('Original clean committed preimage '+name+'\n').encode() for name in self.after}
        self.committed_blobs = {name:hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
                                for name,data in self.before.items()}
        for name, data in {**sources,**self.before}.items():
            self.write(name,data)
        # The actual SDK closure excludes these Audit producers and the full
        # repository Swift scan. Exercise their distinct source-identity guards.
        self.input_names = (set(sources)|set(self.after)) - set(self.producers[:5]) - {
            self.other_swift,'AI_HLY.xcodeproj/project.pbxproj','Fixture.entitlements'}
        rows = [{'path':name,'sha256':self.digest(({**sources,**self.after})[name])} for name in sorted(self.input_names)]
        sdk = {'schemaVersion':1,'sourceInputs':rows,
               'inputSHA256':self.digest(json.dumps(rows,ensure_ascii=False,separators=(',',':')).encode())}
        self.nested = {'MiniAppSDK/miniapp-sdk.json':self.data(sdk),
                       'MiniAppSDK/expo/node_modules/expo-widgets/scripts/build-bundle.mjs':upstream_producer}
        self.nested.update({'MiniAppSDK/'+name:self.after[name] for name in self.docs})
        diff = ''
        def blob(data):
            return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
        for name in self.docs+(self.widget,):
            before, after = self.before[name],self.after[name]
            diff += f'diff --git a/{name} b/{name}\nindex {blob(before)}..{blob(after)} 100644\n'
            diff += ''.join(difflib.unified_diff(before.decode().splitlines(True),after.decode().splitlines(True),
                                                fromfile='a/'+name,tofile='b/'+name))
        recorded = {name:self.digest(data) for name,data in {**sources,**self.after}.items()}
        self.identity = {'commit':self.origin_sha,'tracked_file_sha256':recorded,
                         'preparation_diff_name':'source-preparation.diff','preparation_diff_sha256':self.digest(diff.encode())}
        self.outer = {'app-split-evidence/source-identity.json':self.data(self.identity),
                      'app-split-evidence/source-inputs.json':self.data(recorded),
                      'app-split-evidence/source-preparation.diff':diff.encode(),
                      'app-split-evidence/acceptance.json':self.data({'sha':self.origin_sha,
                          'source_identity_sha256':self.digest(self.data(self.identity))}),
                      'app-split-evidence/prepared-native/native-artifacts.json':self.data({
                          'schemaVersion':1,'sourceCommit':self.origin_sha,'inputSHA256':native_inputs})}
        for name in ('before','after','catalog'):
            self.outer[f'app-split-evidence/sdk-native-locked-{name}.json'] = self.data(self.original_native)
        self.platform = {'sw_vers':'macOS fixture\n','uname':'arm64\n','xcodebuild':'Xcode fixture\n'}
        self.outer['app-split-evidence/preflight.log'] = (''.join(self.platform.values())+'remaining preflight\n').encode()
        for name, values in [('package-lifecycle.log',(7,7,0,0)),('native-dependencies.log',(220,219,0,1))]:
            self.outer['app-split-evidence/'+name] = ''.join(
                f'ℹ {key} {value}\n' for key,value in zip(('tests','pass','fail','skipped'),values)).encode()
        self.calls = []; self.duplicate = None; self.reject_final = False; self.actual_head = self.current_sha

    def replace_recorded_output(self, name, after):
        """Rebind the constructed artifact so a deeper semantic guard is reached."""
        self.after[name] = after
        sdk = json.loads(self.nested['MiniAppSDK/miniapp-sdk.json'])
        next(row for row in sdk['sourceInputs'] if row['path'] == name)['sha256'] = self.digest(after)
        sdk['inputSHA256'] = self.digest(json.dumps(sdk['sourceInputs'],separators=(',',':')).encode())
        self.nested['MiniAppSDK/miniapp-sdk.json'] = self.data(sdk)
        if name in self.docs: self.nested['MiniAppSDK/'+name] = after
        diff = ''
        def blob(data):
            return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
        for path in self.docs+(self.widget,):
            before, post = self.before[path],self.after[path]
            diff += f'diff --git a/{path} b/{path}\nindex {blob(before)}..{blob(post)} 100644\n'
            diff += ''.join(difflib.unified_diff(before.decode().splitlines(True),post.decode().splitlines(True),
                                                fromfile='a/'+path,tofile='b/'+path))
        self.identity['tracked_file_sha256'][name] = self.digest(after)
        self.identity['preparation_diff_sha256'] = self.digest(diff.encode())
        self.outer['app-split-evidence/source-preparation.diff'] = diff.encode()
        self.outer['app-split-evidence/source-inputs.json'] = self.data(self.identity['tracked_file_sha256'])
        self.outer['app-split-evidence/source-identity.json'] = self.data(self.identity)
        self.outer['app-split-evidence/acceptance.json'] = self.data({'sha':self.origin_sha,
            'source_identity_sha256':self.digest(self.data(self.identity))})

    def invoke(self):
        nested = self.zip_bytes(self.nested)
        self.outer.update({'runtime-host/RuntimeHostResources.zip':nested,
                          'runtime-host/host-metadata.json':self.data({'archiveSha256':self.digest(nested),
                              'tests':'passed','jitlessArchiveSmoke':'passed'}),
                          'runtime-host/runtime-host.sha256':(self.digest(nested)+'  RuntimeHostResources.zip\n').encode()})
        archive = self.zip_bytes(self.outer,self.duplicate)
        repository = 'davidpovarsky/hanlin-ai'
        run = {'status':'completed','head_repository':{'full_name':repository},'head_sha':self.origin_sha}
        steps = ['Verify actual Mac toolchain, disk and installed simulator tooling',
                 'Reproduce and verify affected package lifecycle on the actual Mac first',
                 'Prepare existing native dependencies and Runtime host']
        def output(*args):
            if args[:2] == ('gh','api'):
                if args[2].endswith('/artifacts'):
                    return json.dumps({'artifacts':[{'name':'app-split-'+self.run_id,'expired':False,
                        'id':15811244836,'digest':'sha256:'+self.digest(archive)}]})
                if '/jobs?' in args[2]:
                    return json.dumps({'jobs':[{'name':'miniapps','id':144813162459,
                        'steps':[{'name':name,'conclusion':'success'} for name in steps]}]})
                return json.dumps(run)
            if args[0] in self.platform:
                return self.platform[args[0]]
            if args[:2] == ('node','-p'):
                return '{"versions":{"node":"fixture"},"platform":"darwin","arch":"arm64"}'
            if args == ('git','rev-parse','HEAD'):
                return self.actual_head+'\n'
            if args[:2] == ('git','rev-parse') and args[2].startswith('HEAD:'):
                return self.committed_blobs[args[2][5:]]+'\n'
            if args == ('node','Scripts/MiniApps/stage-sdk.mjs','--fingerprint'):
                rows = [{'path':name,'sha256':self.digest((self.root/name).read_bytes())} for name in sorted(self.input_names)]
                return json.dumps({'files':rows,'sha256':self.digest(json.dumps(rows,separators=(',',':')).encode())})
            self.assertEqual(args,('git','ls-files','-z','--','*.swift'))
            return ''.join(name+'\0' for name in sorted(self.tracked_swift))
        def run_command(args,**kwargs):
            if args[:2] == ['gh','api']:
                kwargs['stdout'].write(archive)
                return subprocess.CompletedProcess(args,0)
            self.assertEqual(args[:3],['python3','Scripts/Runtime/runtime_host_archive.py','reuse'])
            self.assertEqual(kwargs,{'cwd':self.root,'check':True})
            exact = all((self.root/name).read_bytes() == data for name,data in self.after.items())
            self.calls.append({'command':args,'all_five_exact':exact})
            if not exact or self.reject_final:
                raise subprocess.CalledProcessError(1,args)
            return subprocess.CompletedProcess(args,0)
        with patch.object(guard,'ROOT',self.root), patch.object(guard,'EVIDENCE',self.evidence), \
             patch.dict(os.environ,{'GITHUB_REPOSITORY':repository,'GITHUB_SHA':self.current_sha,'RUNNER_TEMP':str(self.root)}), \
             patch.object(guard,'output',side_effect=output), patch.object(guard.subprocess,'run',side_effect=run_command):
            return guard.restore(self.run_id)

    def rejected(self, expected=''):
        with self.assertRaises(Exception) as caught:
            self.invoke()
        if expected:
            self.assertIn(expected,str(caught.exception))
        self.assertEqual({name:(self.root/name).read_bytes() for name in self.before},self.before)
        self.assertFalse((self.root/'build/runtime-host').exists())
        return caught.exception

    def test_original_clean_source_failure_is_repaired_before_unchanged_full_verifier(self):
        result = self.invoke()
        self.assertEqual(result['status'],'REUSED_VERIFIED_PASS')
        self.assertEqual([call['all_five_exact'] for call in self.calls],[False,True])
        self.assertEqual({name:(self.root/name).read_bytes() for name in self.after},self.after)
        self.assertEqual(result['prepared_inputs']['status'],'MATERIALIZED_AND_FULL_HOST_VERIFIED')
        self.assertEqual(result['prepared_inputs']['tracked_swift_count'],2)
        self.assertEqual(result['prepared_inputs']['origin_sha'],self.origin_sha)
        self.assertEqual(result['prepared_inputs']['current_sha'],self.current_sha)

    def test_already_exact_original_inputs_keep_the_legacy_one_verifier_path(self):
        for name,data in self.after.items(): self.write(name,data)
        result = self.invoke()
        self.assertEqual(result['status'],'REUSED_VERIFIED_PASS')
        self.assertNotIn('prepared_inputs',result)
        self.assertEqual(len(self.calls),1)

    def test_full_verifier_refusal_rolls_back_every_original_byte(self):
        self.reject_final = True
        self.rejected()
        self.assertEqual([call['all_five_exact'] for call in self.calls],[False,True])
        receipt = json.loads((self.evidence/'host-prepared-inputs'/self.run_id/'materialization.json').read_text())
        self.assertEqual(receipt['status'],'ROLLED_BACK')

    def test_partial_install_failure_rolls_back_original_bytes_modes_and_times(self):
        before = {name:(self.root/name).stat() for name in self.before}
        replace = os.replace; calls = []
        def fail_third(source,target):
            calls.append(str(target))
            if len(calls) == 3: raise OSError('constructed third replacement failure')
            return replace(source,target)
        with patch.object(guard.os,'replace',side_effect=fail_third):
            self.rejected('constructed third replacement failure')
        for name,info in before.items():
            actual = (self.root/name).stat()
            self.assertEqual((actual.st_mode,actual.st_mtime_ns),(info.st_mode,info.st_mtime_ns))
        self.assertFalse(list(self.root.rglob('.host-prepared-*')))

    def test_documentation_source_attribution_is_preserved(self):
        self.invoke()
        for name in (self.docs[1],self.docs[3]):
            self.assertEqual(json.loads((self.root/name).read_text())['sourceCommit'],self.origin_sha)

    def test_interruption_after_real_replace_restores_the_replaced_file(self):
        replace = os.replace; interrupted = []
        def replace_then_interrupt(source,target):
            result = replace(source,target)
            if not interrupted:
                interrupted.append(str(target))
                raise KeyboardInterrupt('constructed interruption after atomic replacement')
            return result
        with patch.object(guard.os,'replace',side_effect=replace_then_interrupt):
            with self.assertRaises(KeyboardInterrupt):
                self.invoke()
        self.assertEqual({name:(self.root/name).read_bytes() for name in self.before},self.before)
        self.assertFalse((self.root/'build/runtime-host').exists())
        receipt = json.loads((self.evidence/'host-prepared-inputs'/self.run_id/'materialization.json').read_text())
        self.assertEqual(receipt['status'],'ROLLED_BACK')

    def test_foreign_destination_is_rejected_without_overwrite(self):
        self.before[self.docs[0]] = b'unrelated owner content\n'
        self.write(self.docs[0],self.before[self.docs[0]])
        self.rejected('neither exact preimage nor postimage')

    def test_changed_producer_is_rejected_before_writes(self):
        self.write(self.producers[0],b'changed audit producer\n')
        self.rejected('Prepared documentation producer/input changed: '+self.producers[0])

    def test_added_tracked_swift_input_is_rejected(self):
        self.write('AI_HLY/NewControl.swift',b'struct NewControl {}\n')
        self.tracked_swift.add('AI_HLY/NewControl.swift')
        self.rejected('tracked Swift membership')

    def test_removed_tracked_swift_input_is_rejected(self):
        self.tracked_swift.remove(self.other_swift)
        self.rejected('tracked Swift membership')

    def test_changed_unreferenced_swift_body_is_rejected(self):
        self.write(self.other_swift,b'struct NewSurfaceSymbol {}\n')
        self.rejected('Prepared documentation producer/input changed: '+self.other_swift)

    def test_changed_project_and_entitlement_inputs_are_rejected_outside_sdk_closure(self):
        for name in ('AI_HLY.xcodeproj/project.pbxproj','Fixture.entitlements'):
            with self.subTest(name=name):
                original = (self.root/name).read_bytes()
                self.write(name,b'changed original audit input\n')
                self.rejected('Prepared documentation producer/input changed: '+name)
                self.write(name,original)

    def test_unexpected_sdk_input_is_rejected(self):
        self.write('Scripts/MiniApps/NewSource.mjs',b'new input\n')
        self.input_names.add('Scripts/MiniApps/NewSource.mjs')
        self.rejected('SDK input membership')

    def test_changed_native_input_is_rejected(self):
        self.write('Scripts/Expo/package-lock.json',b'changed lock\n')
        self.rejected('Current locked native input')

    def test_current_native_source_receipt_must_match_this_run(self):
        self.current_native['sourceCommit'] = self.origin_sha
        (self.evidence/'sdk-native-locked-before.json').write_bytes(self.data(self.current_native))
        self.rejected('native input lineage')

    def test_actual_current_head_must_match_the_native_before_receipt(self):
        self.actual_head = 'c'*40
        self.rejected('native input lineage')

    def test_authentic_but_stale_widget_lock_receipt_is_rejected(self):
        widget = json.loads(self.after[self.widget]); widget['packageLockSHA256'] = 'c'*64
        self.replace_recorded_output(self.widget,self.data(widget))
        self.rejected('Widget producer/native16 binding differs')

    def test_rehashed_widget_input_receipt_cannot_change_the_native_source_contract(self):
        widget = json.loads(self.after[self.widget]); widget['nativeSources'][0]['sha256'] = 'c'*64
        self.replace_recorded_output(self.widget,self.data(widget))
        self.rejected('Widget source/version provenance changed')

    def abbreviated_headers(self):
        key = 'app-split-evidence/source-preparation.diff'
        data = re.sub(rb'(?m)^index ([0-9a-f]{40})\.\.([0-9a-f]{40}) 100644$',
                      lambda m:b'index '+m[1][:8]+b'..'+m[2][:8]+b' 100644',self.outer[key])
        self.outer[key] = data
        self.identity['preparation_diff_sha256'] = self.digest(data)
        self.outer['app-split-evidence/source-identity.json'] = self.data(self.identity)
        self.outer['app-split-evidence/acceptance.json'] = self.data({'sha':self.origin_sha,
            'source_identity_sha256':self.digest(self.data(self.identity))})

    def test_original_abbreviated_headers_require_full_preimage_and_postimage_identities(self):
        self.abbreviated_headers()
        result = self.invoke()
        self.assertEqual(result['status'],'REUSED_VERIFIED_PASS')
        self.assertEqual([call['all_five_exact'] for call in self.calls],[False,True])

    def test_matching_abbreviated_prefix_cannot_replace_full_committed_preimage(self):
        self.abbreviated_headers()
        name = self.docs[0]
        original = self.committed_blobs[name]
        self.committed_blobs[name] = original[:-1]+('0' if original[-1] != '0' else '1')
        self.rejected('neither exact preimage nor postimage')

    def test_already_prepared_parser_path_still_requires_full_original_sha256(self):
        name = self.docs[0]
        diff = self.outer['app-split-evidence/source-preparation.diff'].decode()
        with self.assertRaisesRegex(ValueError,'neither exact preimage nor postimage'):
            guard.prepared_postimage(diff,name,self.after[name],self.committed_blobs[name],'c'*64)

    def test_conflicting_source_ref_cannot_be_overwritten_by_full_swift_manifest(self):
        value = json.loads(self.after[self.docs[1]])
        value['sourceRefs']['native']['sha256'] = 'c'*64
        self.replace_recorded_output(self.docs[1],self.data(value))
        self.rejected('Original documentation source records disagree: '+self.native_source)

    def test_origin_identity_must_match_authenticated_run(self):
        self.identity['commit'] = self.current_sha
        self.outer['app-split-evidence/source-identity.json'] = self.data(self.identity)
        self.rejected('source/acceptance lineage')

    def test_preparation_diff_tampering_is_rejected(self):
        self.outer['app-split-evidence/source-preparation.diff'] += b'tampered\n'
        self.rejected('source/acceptance lineage')

    def test_duplicate_proof_member_is_rejected(self):
        self.duplicate = 'app-split-evidence/source-identity.json'
        self.rejected('duplicate')

    def test_packed_documentation_must_equal_the_authenticated_postimage(self):
        self.nested['MiniAppSDK/'+self.docs[0]] += b'changed\n'
        self.rejected('documentation differs')

    def test_original_upstream_widget_producer_is_bound(self):
        self.nested['MiniAppSDK/expo/node_modules/expo-widgets/scripts/build-bundle.mjs'] += b'changed\n'
        self.rejected('upstream Widget producer differs')

    def test_symlinked_destination_is_rejected_without_touching_its_target(self):
        target = self.root/'outside'; target.write_bytes(self.before[self.docs[0]])
        (self.root/self.docs[0]).unlink(); (self.root/self.docs[0]).symlink_to(target)
        self.rejected('regular, confined')
        self.assertEqual(target.read_bytes(),self.before[self.docs[0]])


class PreparedHostWorkflowTests(unittest.TestCase):
    """Execute only the changed shell branch against constructed command doubles."""

    def branch(self):
        workflow = (ROOT/'.github/workflows/validate-app-split.yml').read_text()
        step = workflow.split('      - name: Prepare existing native dependencies and Runtime host\n',1)[1].split('\n      - name:',1)[0]
        if "          if [[ '${{ steps.host-proof.outputs.reused }}' == 'true' ]]; then" not in step:
            self.assertIn('          bash Scripts/Runtime/prepare-runtime-host.sh\n',step)
            return 'bash Scripts/Runtime/prepare-runtime-host.sh\n',step
        start = step.index("          if [[ '${{ steps.host-proof.outputs.reused }}' == 'true' ]]; then")
        end = step.index('\n          fi',start)+len('\n          fi')
        return '\n'.join(line[10:] for line in step[start:end].splitlines())+'\n',step

    def execute(self, reused, verifier_exit):
        branch,step = self.branch()
        self.assertIn('node Scripts/Expo/prepare-ios-dependencies.mjs',step)
        self.assertIn('bash Scripts/Runtime/prepare-runtime-core.sh',step)
        self.assertIn('--sdk-archive build/runtime-host/RuntimeHostResources.zip --require-sdk-docs',step)
        script = '''set -euo pipefail
node() { printf '%s' 'constructed-node-fingerprint'; }
python3() { printf 'VERIFIER %s\\n' "$*"; return "$VERIFY_EXIT"; }
bash() { printf 'PREPARER %s\\n' "$*"; }
'''+branch.replace('${{ steps.host-proof.outputs.reused }}',reused)+"printf 'DOWNSTREAM\\n'\n"
        return subprocess.run(['bash','--noprofile','--norc','-c',script],capture_output=True,text=True,
                              env=dict(os.environ,VERIFY_EXIT=str(verifier_exit)))

    def test_verified_reuse_runs_original_verifier_without_preparer(self):
        result = self.execute('true',0)
        self.assertEqual(result.returncode,0,result.stderr)
        self.assertIn('VERIFIER Scripts/Runtime/runtime_host_archive.py reuse build/runtime-host',result.stdout)
        self.assertNotIn('PREPARER',result.stdout)
        self.assertIn('DOWNSTREAM',result.stdout)

    def test_downstream_verifier_refusal_is_terminal_without_preparer_or_continuation(self):
        result = self.execute('true',1)
        self.assertNotEqual(result.returncode,0)
        self.assertNotIn('PREPARER',result.stdout)
        self.assertNotIn('DOWNSTREAM',result.stdout)

    def test_original_preparer_is_preserved_without_verified_reuse(self):
        for value in ('false',''):
            with self.subTest(value=value):
                result = self.execute(value,1)
                self.assertEqual(result.returncode,0,result.stderr)
                self.assertIn('PREPARER Scripts/Runtime/prepare-runtime-host.sh',result.stdout)
                self.assertNotIn('VERIFIER',result.stdout)


if __name__ == '__main__':
    unittest.main()
