"""Negative controls for authenticated proof reuse; no native tests are rerun here."""
from pathlib import Path
import ast
import copy
import hashlib
import importlib.util
import io
import json
import os
import re
import runpy
import shlex
import subprocess
import sys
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
        origin = ROOT/'docs/agent-sdk/evidence/foreground-reuse-20261204/original-47237753102.zip'
        self.assertEqual(hashlib.sha256(origin.read_bytes()).hexdigest(),
                         '0cff77258fc304cdc3302b8d3057100087405e5038198a108be7c3c8a6f2c1d2')
        with zipfile.ZipFile(origin) as packed:
            self.files = {entry.filename: packed.read(entry) for entry in packed.infolist()}
        self.report = json.loads(self.files[self.prefix+'foreground-results.json'])
        self.origin_sha = self.report['commit_base_at_execution']
        self.toolchain = self.report['toolchain']
        self.compiler_tools = copy.deepcopy(self.report['compiler_tools'])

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
        self.assertEqual(len(report['source_sha256']),46)
        self.assertEqual(len(payload),20)

    def test_changed_source_digest_invalidates(self):
        self.report_change(lambda r:r['source_sha256'].__setitem__(next(iter(r['source_sha256'])),'0'*64))
        with self.assertRaisesRegex(ValueError,'source/test closure'):
            self.validate()

    def test_missing_source_invalidates_even_with_53_pass_claim(self):
        self.report_change(lambda r:r['source_sha256'].pop(next(iter(r['source_sha256']))))
        with self.assertRaisesRegex(ValueError,'source/test closure'):
            self.validate()

    def test_extra_reported_source_invalidates(self):
        self.report_change(lambda r:r['source_sha256'].__setitem__(
            'Packages/HanlinPlatform/Sources/HanlinPlatformContracts/UnreviewedForegroundInput.swift', '0'*64))
        with self.assertRaisesRegex(ValueError,'source/test closure'):
            self.validate()

    def test_changed_current_membership_invalidates(self):
        for change in ('missing', 'extra'):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as temporary:
                current = Path(temporary)
                for source in guard.foreground_inputs():
                    destination = current/source.relative_to(ROOT)
                    destination.parent.mkdir(parents=True,exist_ok=True)
                    destination.write_bytes(source.read_bytes())
                for name in ('run_portable.py','provenance.py'):
                    destination = current/'Scripts/ProductSplit'/name
                    destination.parent.mkdir(parents=True,exist_ok=True)
                    destination.write_bytes((ROOT/'Scripts/ProductSplit'/name).read_bytes())
                contracts = current/'Packages/HanlinPlatform/Sources/HanlinPlatformContracts'
                if change == 'missing':
                    next(contracts.glob('*.swift')).unlink()
                else:
                    (contracts/'UnreviewedForegroundInput.swift').write_text('// unreviewed input\n')
                with patch.object(guard,'ROOT',current), self.assertRaisesRegex(ValueError,'source/test closure'):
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
                        source_error=False, changed_platform=False, bad_digest=False):
        def raw_counts(values):
            return ''.join(f'ℹ {name} {value}\n' for name, value in
                           zip(('tests', 'pass', 'fail', 'skipped'), values))
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            evidence = root/'evidence'
            evidence.mkdir()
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


class DistinctOriginWorkflowTests(unittest.TestCase):
    def assert_origins(self, foreground_id, required):
        with tempfile.TemporaryDirectory() as temporary:
            evidence = Path(temporary)
            with patch.object(guard, 'EVIDENCE', evidence), patch.dict(os.environ, {
                    'HOST_PROOF_RUN_ID': '47264940363', 'FOREGROUND_PROOF_RUN_ID': foreground_id,
                    'PAIRED_PROOF_REUSE_REQUIRED': required, 'GITHUB_OUTPUT': str(evidence/'outputs')}), \
                 patch.object(guard, 'restore', side_effect=lambda run: {
                     'status':'REUSED_VERIFIED_PASS', 'origin_run':run}) as host, \
                 patch.object(guard, 'restore_foreground', side_effect=lambda run: {
                     'status':'REUSED_VERIFIED_PASS', 'origin_run':run}) as foreground:
                guard.main()
            host.assert_called_once_with('47264940363')
            foreground.assert_called_once_with(foreground_id or '47264940363')
            self.assertEqual(json.loads((evidence/'host-reuse.json').read_text())['origin_run'], '47264940363')
            self.assertEqual(json.loads((evidence/'foreground-reuse.json').read_text())['origin_run'],
                             foreground_id or '47264940363')
            self.assertEqual((evidence/'outputs').read_text().splitlines(), ['reused=true', 'foreground_reused=true'])

    def test_distinct_explicit_origins_are_retained(self):
        self.assert_origins('47237753102', 'true')

    def test_legacy_single_origin_keeps_original_fallback(self):
        self.assert_origins('', 'false')

    def workflow_environment(self, name):
        lines = (ROOT/'.github/workflows/validate-app-split.yml').read_text().splitlines()
        matches = [line.strip().split(':', 1)[1].strip() for line in lines
                   if line.strip().startswith(name+':')]
        self.assertEqual(len(matches), 1)
        return matches[0]

    def test_workflow_delivers_explicit_foreground_origin_to_standalone(self):
        self.assertEqual(self.workflow_environment('FOREGROUND_PROOF_RUN_ID'),
                         '${{ inputs.foreground_proof_run_id }}')

    def test_workflow_requires_both_explicit_proofs_in_either_product_mode(self):
        self.assertEqual(self.workflow_environment('PAIRED_PROOF_REUSE_REQUIRED'),
                         "${{ inputs.host_proof_run_id != '' && inputs.foreground_proof_run_id != '' }}")



class StandaloneContinuationCacheTests(unittest.TestCase):
    """Constructed cache controls; no hosted cache or native execution is claimed."""
    step_name = 'Restore verified input timestamps for incremental compilation'
    origin_sha = '3aeb0fd6fbe13fe101665626a38efb8191318c16'
    required_expression = ("${{ !inputs.paired_product_acceptance && !inputs.signed_release_archives "
                           "&& inputs.host_proof_run_id != '' && inputs.foreground_proof_run_id != '' }}")
    optional_expression = ("${{ inputs.paired_product_acceptance || inputs.signed_release_archives "
                           "|| inputs.host_proof_run_id == '' || inputs.foreground_proof_run_id == '' }}")

    @classmethod
    def step(cls, name):
        workflow = (ROOT/'.github/workflows/validate-app-split.yml').read_text()
        block = workflow.split('      - name: '+name+'\n', 1)[1].split('\n      - name:', 1)[0]
        lines = block.splitlines()
        run = next(i for i, line in enumerate(lines) if line.startswith('        run:'))
        inline = lines[run].split(':', 1)[1].strip()
        script = '\n'.join(line[10:] if line.startswith('          ') else line
                           for line in lines[run+1:])+'\n' if inline == '|' else inline+'\n'
        return block, script

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.repository = Path(self.temporary.name)/'repository'
        self.repository.mkdir()
        self.evidence = self.repository/'build/app-split-evidence'
        self.evidence.mkdir(parents=True)
        self.manifest = self.repository/'build/AppSplitDerivedData/CacheMetadata/xcode-build-inputs.json'
        self.manifest.parent.mkdir(parents=True)
        helper = self.repository/'Scripts/CI/xcode_cache_inputs.py'
        helper.parent.mkdir(parents=True)
        helper.write_bytes((ROOT/'Scripts/CI/xcode_cache_inputs.py').read_bytes())
        self.cache = runpy.run_path(str(helper))
        self.input = self.repository/'AI_HLY/CacheProbe.swift'
        self.input.parent.mkdir()
        self.input.write_text('struct CacheProbe {}\n')
        (self.repository/'AI_HLY/EmptyDirectory').mkdir()
        _, capture = self.step('Capture exact standalone compiler inputs')
        self.capture = shlex.split(capture.replace('\\\n', ''))
        command = [sys.executable, *self.capture[1:]]
        command = [str(self.repository) if item == '$GITHUB_WORKSPACE' else
                   str(self.manifest) if item == '$SPLIT_DERIVED_DATA/CacheMetadata/xcode-build-inputs.json' else
                   self.origin_sha if item == '$GITHUB_SHA' else item for item in command]
        result = subprocess.run(command, cwd=self.repository, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.original_manifest = self.manifest.read_bytes()
        self.host = {'status':'REUSED_VERIFIED_PASS', 'origin_run':'47264940363',
                     'origin_sha':self.origin_sha, 'origin_job':144813162459,
                     'artifact_id':15811244836, 'artifact_sha256':'sha256:'+'f'*64}
        self.host_path = self.evidence/'host-reuse.json'
        self.write_host()
        self.environment = dict(os.environ, GITHUB_WORKSPACE=str(self.repository),
                                GITHUB_SHA='1'*40, SPLIT_EVIDENCE=str(self.evidence),
                                SPLIT_DERIVED_DATA=str(self.manifest.parents[1]),
                                HOST_PROOF_RUN_ID='47264940363', FOREGROUND_PROOF_RUN_ID='47237753102',
                                SPLIT_CACHE_ADMISSION_REQUIRED='true',
                                SPLIT_SOURCEPACKAGES_CACHE_HIT='true', SPLIT_DERIVED_CACHE_HIT='true')
        self.downstream = self.evidence/'constructed-downstream-marker'

    def write_host(self):
        self.host_path.write_text(json.dumps(self.host)+'\n')

    def change_manifest(self, change):
        payload = json.loads(self.original_manifest)
        change(payload)
        self.manifest.write_text(json.dumps(payload)+'\n')

    def invoke(self, **environment):
        _, script = self.step(self.step_name)
        result = subprocess.run(['bash', '--noprofile', '--norc', '-e', '-o', 'pipefail', '-c',
                                 script+'\nprintf reached > "$SPLIT_EVIDENCE/constructed-downstream-marker"\n'],
                                cwd=self.repository, env=dict(self.environment, **environment),
                                capture_output=True, text=True)
        return result

    def rejected(self, **environment):
        self.downstream.unlink(missing_ok=True)
        result = self.invoke(**environment)
        self.assertNotEqual(result.returncode, 0, result.stdout+result.stderr)
        self.assertFalse(self.downstream.exists(), 'Failed cache admission reached downstream work')
        return result

    def test_guard_is_synchronous_and_default_and_paired_behavior_is_preserved(self):
        workflow = (ROOT/'.github/workflows/validate-app-split.yml').read_text()
        block, script = self.step(self.step_name)
        self.assertIn('continue-on-error: '+self.optional_expression, block)
        self.assertIn('SPLIT_CACHE_ADMISSION_REQUIRED: '+self.required_expression, block)
        self.assertIn('SPLIT_SOURCEPACKAGES_CACHE_HIT: ${{ steps.split-sourcepackages.outputs.cache-hit }}', block)
        self.assertIn('SPLIT_DERIVED_CACHE_HIT: ${{ steps.split-derived.outputs.cache-hit }}', block)
        self.assertLess(workflow.index('- name: '+self.step_name),
                        workflow.index('- name: Capture exact standalone compiler inputs'))
        self.assertLess(workflow.index('- name: Capture exact standalone compiler inputs'),
                        workflow.index('- name: Execute actual standalone target XCUITests'))
        self.assertIn('exec python3 Scripts/CI/xcode_cache_inputs.py --repository "$GITHUB_WORKSPACE" '
                      'restore --manifest "$SPLIT_DERIVED_DATA/CacheMetadata/xcode-build-inputs.json"', script)
        # Evaluate the actual two simple expressions over the complete Boolean/input truth table.
        for paired in (False, True):
            for signed in (False, True):
                for host in ('', '47264940363'):
                    for foreground in ('', '47237753102'):
                        inputs = {'paired_product_acceptance':paired, 'signed_release_archives':signed,
                                  'host_proof_run_id':host, 'foreground_proof_run_id':foreground}
                        def evaluate(expression):
                            body = expression[3:-2].strip()
                            body = re.sub(r'inputs\.([a-z_]+)', lambda m:repr(inputs[m.group(1)]), body)
                            body = body.replace('&&', ' and ').replace('||', ' or ')
                            body = re.sub(r'!(?!=)', ' not ', body)
                            return bool(eval(body, {'__builtins__':{}}, {}))
                        expected = not paired and not signed and bool(host) and bool(foreground)
                        self.assertEqual(evaluate(self.required_expression), expected)
                        self.assertEqual(evaluate(self.optional_expression), not expected)

    def test_exact_cache_pass_preserves_origin_manifest_and_original_verifier_output(self):
        original_host = self.host_path.read_bytes()
        old = json.loads(self.original_manifest)['files'][0]['mtimeNanoseconds']
        os.utime(self.input, ns=(old+1000000, old+1000000))
        result = self.invoke()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.downstream.exists())
        custody = self.evidence/'cache-admission'
        self.assertEqual((custody/'restored-manifest.json').read_bytes(), self.original_manifest)
        self.assertEqual((custody/'host-reuse.json').read_bytes(), original_host)
        self.assertEqual(self.manifest.read_bytes(), self.original_manifest, 'Guard must not capture/overwrite')
        decision = json.loads((custody/'admission.json').read_text())
        self.assertEqual(decision['status'], 'ADMITTED')
        self.assertEqual(decision['origin_sha'], self.origin_sha)
        self.assertEqual(decision['restored'], len(json.loads(self.original_manifest)['files']))
        self.assertEqual(decision['directoriesRestored'], len(json.loads(self.original_manifest)['directories']))
        self.assertIn('status=complete', (custody/'restore.stdout.log').read_text())
        self.assertEqual((custody/'restore.stderr.log').read_bytes(), b'')
        self.assertEqual(self.input.stat().st_mtime_ns, old)
        self.assertFalse((self.repository/'Scripts/CI/__pycache__').exists())

    def test_guard_uses_the_unchanged_capture_roots_and_original_helper(self):
        _, script = self.step(self.step_name)
        python = script.split("python3 - <<'PY'\n", 1)[1].rsplit('\nPY', 1)[0]
        assignments = [node for node in ast.walk(ast.parse(python)) if isinstance(node,ast.Assign)
                       and any(isinstance(target,ast.Name) and target.id == 'roots' for target in node.targets)]
        self.assertEqual(len(assignments), 1)
        actual = self.cache['parser']().parse_args(self.capture[2:])
        self.assertEqual(ast.literal_eval(assignments[0].value), actual.paths)
        self.assertEqual(actual.directory_root, ['.'])
        self.assertIn("cache = runpy.run_path(str(helper))", python)
        self.assertIn("cache['input_files'](root,roots,set())", python)
        self.assertIn("cache['input_directories'](root,roots+['.'])", python)

    def test_missing_or_fallback_cache_hits_fail_before_compilation(self):
        for key in ('SPLIT_SOURCEPACKAGES_CACHE_HIT', 'SPLIT_DERIVED_CACHE_HIT'):
            for value in ('', 'false', 'TRUE'):
                with self.subTest(key=key, value=value):
                    self.rejected(**{key:value})

    def test_missing_manifest_is_fatal_in_required_mode(self):
        self.manifest.unlink()
        self.rejected()

    def test_legacy_restore_still_allows_no_manifest(self):
        self.manifest.unlink()
        result = self.invoke(SPLIT_CACHE_ADMISSION_REQUIRED='false')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('status=no-manifest', result.stdout)
        self.assertFalse((self.evidence/'cache-admission').exists())

    def test_malformed_or_unsupported_manifest_is_fatal(self):
        for value in ('{', json.dumps({'schemaVersion':999}), '[]'):
            with self.subTest(value=value):
                self.manifest.write_text(value)
                self.rejected()

    def test_host_proof_status_run_and_source_are_bound(self):
        original = dict(self.host)
        for key, value in [('status','INVALIDATED'), ('origin_run','47237753102'),
                           ('origin_sha','2'*40), ('origin_sha','not-a-sha'),
                           ('artifact_sha256','unverified')]:
            with self.subTest(key=key):
                self.host = dict(original, **{key:value})
                self.write_host()
                self.rejected()
        self.host_path.unlink()
        self.rejected()

    def test_empty_duplicate_or_partial_manifest_is_not_admitted(self):
        for change in (lambda p:p.update(files=[]), lambda p:p['files'].append(p['files'][0]),
                       lambda p:p['directories'].pop(), lambda p:p.update(directories=[])):
            self.change_manifest(change)
            self.rejected()

    def test_invalid_file_record_and_repository_escape_are_rejected(self):
        for field, value in [('path','../outside.swift'), ('sha256','invalid'), ('size',True),
                             ('mtimeNanoseconds',-1)]:
            with self.subTest(field=field):
                self.change_manifest(lambda p:p['files'][0].update({field:value}))
                self.rejected()

    def test_changed_compiled_input_is_rejected_by_original_restore(self):
        self.input.write_text('struct ChangedInput {}\n')
        self.rejected()
        raw = (self.evidence/'cache-admission/restore.stdout.log').read_text()
        self.assertIn('changed=1', raw)

    def test_missing_compiled_input_is_rejected(self):
        self.input.unlink()
        self.rejected()

    def test_added_compiled_input_is_rejected_without_partial_cache_admission(self):
        (self.input.parent/'New.swift').write_text('struct AddedInput {}\n')
        self.rejected()

    def test_directory_membership_change_is_not_ignored(self):
        # The original helper deliberately excludes ZIP file bytes, but includes directory entries.
        (self.input.parent/'new-resource.zip').write_bytes(b'constructed directory-membership control')
        self.rejected()
        raw = (self.evidence/'cache-admission/restore.stdout.log').read_text()
        self.assertIn('directoriesChanged=1', raw)

    def test_missing_directory_is_rejected(self):
        (self.input.parent/'EmptyDirectory').rmdir()
        self.rejected()

    def test_original_restore_process_failure_is_fatal_and_retained(self):
        # An unrepresentable timestamp reaches the unchanged helper's os.utime failure.
        self.change_manifest(lambda p:p['files'][0].update(mtimeNanoseconds=10**40))
        self.rejected()
        self.assertIn('OverflowError', (self.evidence/'cache-admission/restore.stderr.log').read_text())
        decision = json.loads((self.evidence/'cache-admission/admission.json').read_text())
        self.assertNotEqual(decision['restore_exit'], 0)


if __name__ == '__main__':
    unittest.main()
