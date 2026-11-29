"""Current immutable foreground proof and paired-admission regressions.

Set HANLIN_FOREGROUND_REUSE_PROOF_ZIP to the retained proof-only fixture and
HANLIN_FOREGROUND_REUSE_SOURCE_ROOT to its unchanged source checkout. These
checks read actual raw provenance; no native test binary or Host suite runs.
"""
from pathlib import Path
import copy
import hashlib
import importlib.util
import io
import json
import os
import tempfile
import unittest
import zipfile
from unittest.mock import patch


HERE = Path(__file__).resolve().parent
with patch.dict(os.environ, {'SPLIT_EVIDENCE': tempfile.gettempdir()}):
    spec = importlib.util.spec_from_file_location('current_foreground_restore', HERE / 'restore_host_proof.py')
    guard = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(guard)


class CurrentForegroundProofTests(unittest.TestCase):
    prefix = 'app-split-evidence/foreground/'
    platform = 'ProductName: macOS\nProductVersion: 27.0.1\nBuildVersion: 26A434\narm64\nXcode 27.2\nBuild version 27B52\n'

    def setUp(self):
        self.source_root = Path(os.environ['HANLIN_FOREGROUND_REUSE_SOURCE_ROOT']).resolve()
        self.root_patch = patch.object(guard, 'ROOT', self.source_root)
        self.root_patch.start()
        self.addCleanup(self.root_patch.stop)
        with zipfile.ZipFile(os.environ['HANLIN_FOREGROUND_REUSE_PROOF_ZIP']) as packed:
            self.files = {item.filename: packed.read(item) for item in packed.infolist()}
        origin = json.loads(self.files['fixture-origin.json'])
        for record in origin['members']:
            raw = self.files[record['path']]
            self.assertEqual((len(raw), hashlib.sha256(raw).hexdigest()),
                             (record['bytes'], record['sha256']))
        self.report = json.loads(self.files[self.prefix + 'foreground-results.json'])
        self.assertEqual((self.report['count'], len(self.report['source_sha256'])), (53, 38))
        self.origin_sha = self.report['commit_base_at_execution']
        self.assertEqual(self.origin_sha, origin['source'])
        self.toolchain = self.report['toolchain']
        self.compiler_tools = copy.deepcopy(self.report['compiler_tools'])

    def report_change(self, update):
        report = json.loads(self.files[self.prefix + 'foreground-results.json'])
        update(report)
        self.files[self.prefix + 'foreground-results.json'] = (json.dumps(report, indent=2) + '\n').encode()

    def raw_change(self, name, raw):
        self.files[self.prefix + 'raw-origin/' + name] = raw
        key = self.prefix + 'raw-origin/manifest.json'
        manifest = json.loads(self.files[key])
        matches = [row for row in manifest['files'] if Path(row['path']).name == name]
        self.assertEqual(len(matches), 1)
        matches[0].update(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
        data = (json.dumps(manifest, indent=2) + '\n').encode()
        self.files[key] = data
        self.report_change(lambda value: value['raw_evidence_manifest'].update(
            bytes=len(data), sha256=hashlib.sha256(data).hexdigest()))
        return matches[0]

    def validate(self):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, 'w') as packed:
            for name, raw in self.files.items():
                packed.writestr(name, raw)
        stream.seek(0)
        with zipfile.ZipFile(stream) as packed:
            return guard.validate_foreground(packed, self.origin_sha, self.platform,
                                             self.toolchain, self.compiler_tools)

    def test_actual_current53_with_exact38_source_lineage_is_admitted(self):
        report, payload, preflight = self.validate()
        self.assertEqual(report, self.report)
        self.assertEqual((report['status'], report['count']), ('EXECUTED_PASS', 53))
        self.assertEqual(len(report['source_sha256']), 38)
        self.assertEqual(len(report['groups'][0]['tests']), 53)
        self.assertEqual(len(set(report['groups'][0]['tests'])), 53)
        self.assertEqual(len(payload), 20)
        self.assertEqual(preflight, self.files['app-split-evidence/preflight.log'])

    def test_changed_current_source_digest_remains_ineligible(self):
        self.report_change(lambda value: value['source_sha256'].__setitem__(
            next(iter(value['source_sha256'])), '0' * 64))
        with self.assertRaisesRegex(ValueError, 'source/test closure'):
            self.validate()

    def test_legacy35_subset_and_extra_name_cannot_satisfy_current38_inputs(self):
        key = self.prefix + 'foreground-results.json'
        original = self.files[key]
        for mutation in ('legacy35-subset', 'extra-name'):
            with self.subTest(mutation=mutation):
                self.files[key] = original
                def change(value):
                    sources = value['source_sha256']
                    if mutation == 'legacy35-subset':
                        for name in list(sources)[-3:]:
                            sources.pop(name)
                        self.assertEqual(len(sources), 35)
                    else:
                        sources['Packages/UncompiledExtra.swift'] = '0' * 64
                self.report_change(change)
                self.assertEqual(len(guard.foreground_inputs()), 38)
                with self.assertRaisesRegex(ValueError, 'source/test closure'):
                    self.validate()

    def test_unrecognized37_source_closure_is_not_accepted_as_current(self):
        sources = guard.foreground_inputs()
        self.assertEqual(len(sources), 38)
        removed = sources[-1].relative_to(self.source_root).as_posix()
        self.report_change(lambda value: value['source_sha256'].pop(removed))
        with patch.object(guard, 'foreground_inputs', return_value=sources[:-1]), \
                self.assertRaisesRegex(ValueError, 'source/test closure'):
            self.validate()

    def test_rehashed52_case_raw_execution_still_fails53_case_contract(self):
        name = 'raw-005-tests-foreground.stdout.log'
        raw_result = json.loads(self.files[self.prefix + 'raw-origin/' + name])
        raw_result['tests'].pop()
        record = self.raw_change(name, json.dumps(raw_result).encode())
        key = self.prefix + 'raw-origin/commands.jsonl'
        events = [json.loads(line) for line in self.files[key].decode().splitlines()]
        matching = [event for event in events if event['kind'] == 'completed'
                    and Path(event['stdout']['path']).name == name]
        self.assertEqual(len(matching), 1)
        matching[0]['stdout'] = record
        self.raw_change('commands.jsonl', ('\n'.join(json.dumps(event) for event in events) + '\n').encode())
        with self.assertRaisesRegex(ValueError, '53 unique passes'):
            self.validate()


class RequiredPairAdmissionTests(unittest.TestCase):
    def invoke(self, mode='host179-v2', host_invalid=False, foreground_invalid=False):
        with zipfile.ZipFile(os.environ['HANLIN_FOREGROUND_REUSE_PROOF_ZIP']) as packed:
            pending = json.loads(packed.read('app-split-evidence/host179-prerequisites-deferred.json'))
        self.assertEqual(pending['status'], 'ELIGIBLE_PENDING_DEPENDENCY_CHECK')
        with tempfile.TemporaryDirectory() as temporary:
            evidence = Path(temporary)
            outputs = evidence / 'outputs'
            host_options = {'side_effect': ValueError('Host source mismatch')} if host_invalid else {
                'return_value': json.dumps(pending)}
            foreground_options = {'side_effect': ValueError('Foreground source mismatch')} if foreground_invalid else {
                'return_value': {'status': 'REUSED_VERIFIED_PASS', 'origin_run': '46209370538',
                                 'count': 53, 'source_files': 38, 'source_contract_version': 2}}
            with patch.object(guard, 'EVIDENCE', evidence), patch.dict(os.environ, {
                    'HOST_PROOF_MODE': mode, 'HOST_PROOF_RUN_ID': '46198966816',
                    'FOREGROUND_PROOF_RUN_ID': '46209370538', 'PAIRED_PROOF_REUSE_REQUIRED': 'true',
                    'GITHUB_OUTPUT': str(outputs)}), \
                    patch.object(guard, 'output', **host_options) as host_lookup, \
                    patch.object(guard, 'restore', return_value={'status': 'REUSED_VERIFIED_PASS'}) as legacy, \
                    patch.object(guard, 'restore_foreground', **foreground_options) as foreground:
                failure = None
                try:
                    guard.main()
                except SystemExit as error:
                    failure = str(error)
                foreground.assert_called_once_with('46209370538')
                if mode == 'host179-v2':
                    host_lookup.assert_called_once_with('python3', 'Scripts/Runtime/host_test_proof.py', 'restore', '46198966816')
                    legacy.assert_not_called()
                else:
                    legacy.assert_called_once_with('46198966816')
                    host_lookup.assert_not_called()
            return {'failure': failure,
                    'outputs': dict(line.split('=', 1) for line in outputs.read_text().splitlines()),
                    'host': json.loads((evidence / 'host-reuse.json').read_text()),
                    'foreground': json.loads((evidence / 'foreground-reuse.json').read_text())}

    def test_verified_foreground_and_explicitly_deferred_host_proceed_without_fresh_pass(self):
        result = self.invoke()
        self.assertIsNone(result['failure'])
        self.assertEqual(result['outputs'], {'reused': 'false', 'host_prerequisites_deferred': 'true',
                                             'foreground_reused': 'true'})
        self.assertEqual(result['host']['status'], 'ELIGIBLE_PENDING_DEPENDENCY_CHECK')
        self.assertEqual(result['foreground']['status'], 'REUSED_VERIFIED_PASS')

    def test_invalid_host_still_stops_required_pair(self):
        result = self.invoke(host_invalid=True)
        self.assertIn('Inspect the mismatch', result['failure'])
        self.assertEqual(result['host']['status'], 'INVALIDATED')
        self.assertEqual(result['outputs']['host_prerequisites_deferred'], 'false')

    def test_invalid_foreground_still_stops_required_pair(self):
        result = self.invoke(foreground_invalid=True)
        self.assertIn('Inspect the mismatch', result['failure'])
        self.assertEqual(result['foreground']['status'], 'INVALIDATED')
        self.assertEqual(result['outputs']['foreground_reused'], 'false')

    def test_legacy_pair_keeps_both_verified_proofs_requirement(self):
        result = self.invoke(mode='archive153-v1')
        self.assertIsNone(result['failure'])
        self.assertEqual(result['outputs'], {'reused': 'true', 'host_prerequisites_deferred': 'false',
                                             'foreground_reused': 'true'})


if __name__ == '__main__':
    unittest.main()
