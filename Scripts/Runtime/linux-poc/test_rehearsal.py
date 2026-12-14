"""Finite controller regressions; these do not claim a native runtime pass."""
import base64
import copy
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import candidate_identity as identity
import rehearsal_driver as driver
import run_poc as poc


class RehearsalControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = Path(__file__).resolve().parent
        self.swift = self.source / 'Sources/HanlinLinuxUpstreamPOC/main.swift'

    def release(self, revision=driver.BASELINE):
        tag = 'binary.2efe5362f42b'
        return {'schema': 1, 'purpose': driver.PURPOSE, 'repository': identity.REPOSITORY,
                'revision': revision, 'producer_revision': '0' * 40, 'release_tag': '0.2.2026120801',
                'binary_tag': tag, 'upstream_manifest_sha256': '1' * 64,
                'canonical_main_sha256': identity.digest(self.swift),
                'assets': {name: {'url': 'https://github.com/swipt-automation/SwiptermKit/releases/download/' + tag + '/' + name + '.xcframework.zip',
                                  'sha256': '2' * 64, 'bytes': 100} for name in identity.NAMES}}

    def specification(self):
        return {'schema': 1, 'purpose': driver.PURPOSE, 'sequence': list(driver.ROLES),
                'releases': {'baseline': self.release(), 'candidate': self.release(driver.CANDIDATE)}}

    def write_spec(self, value):
        path = self.root / 'spec.json'
        path.write_text(json.dumps(value))
        return path

    def rows(self, role):
        generations = [1] if role == driver.ROLES[0] else [1, 2] if role == driver.ROLES[1] else [2]
        rows = [{'check': 'rehearsal_start', 'status': 'passed', 'role': role, 'fresh_root': True,
                 'jit_enabled': False, 'jit_prepared': False}, {'check': 'rehearsal_import', 'status': 'passed'}]
        for generation in generations:
            rows.append({'check': 'rehearsal_fixture', 'status': 'passed', 'files': [
                {'path': item['path'], 'bytes': len(base64.b64decode(item['base64'])), 'sha256': item['sha256'],
                 'mode': format(item['mode'], 'o')} for item in driver.fixture(generation)]})
        rows.append({'check': 'rehearsal_shutdown', 'status': 'passed'})
        rows.append({'check': 'rehearsal_offline_restore' if role == driver.ROLES[2] else 'rehearsal_export',
                     'status': 'passed', 'runtime_started': False, 'restored_files': 4})
        rows.append({'check': 'rehearsal_complete', 'status': 'passed', 'role': role, 'fixture_only': True,
                     'automatic_replay': False, 'product_acceptance': False, 'physical_device_acceptance': False,
                     'distribution_allowed': False})
        return rows

    def test_exact_historical_revisions_and_sequence(self):
        self.assertEqual(driver.read_spec(self.write_spec(self.specification()), self.source)['sequence'], list(driver.ROLES))

    def test_substitute_revision_rejected(self):
        spec = self.specification(); spec['releases']['candidate']['revision'] = 'f' * 40
        with self.assertRaisesRegex(RuntimeError, 'historical release'):
            driver.read_spec(self.write_spec(spec), self.source)

    def test_implicit_replay_sequence_rejected(self):
        spec = self.specification(); spec['sequence'].append(driver.ROLES[1])
        with self.assertRaisesRegex(RuntimeError, 'sequence'):
            driver.read_spec(self.write_spec(spec), self.source)

    def test_unbounded_or_symlink_spec_rejected(self):
        path = self.root / 'spec.json'; path.write_bytes(b' ' * (128 * 1024 + 1))
        with self.assertRaisesRegex(RuntimeError, 'bounded regular'):
            driver.read_spec(path, self.source)
        link = self.root / 'link'; link.symlink_to(path)
        with self.assertRaisesRegex(RuntimeError, 'bounded regular'):
            driver.read_spec(link, self.source)

    def test_rehearsal_purpose_cannot_enter_all_or_benchmark_mode(self):
        for phase in ('all', 'benchmark', 'soak'):
            with self.subTest(phase=phase), self.assertRaises(RuntimeError):
                identity.validate_spec(self.release(), self.swift, phase)

    def test_original_candidate_all_mode_remains_supported_and_strict(self):
        spec = self.release(); spec.pop('purpose')
        self.assertIs(identity.validate_spec(spec, self.swift, 'all'), spec)
        with self.assertRaises(RuntimeError): identity.validate_spec(spec, self.swift, 'rehearsal')
        spec['canonical_main_sha256'] = '0' * 64
        with self.assertRaisesRegex(RuntimeError, 'workload changed'): identity.validate_spec(spec, self.swift, 'all')

    def test_artifact_origin_and_size_bounds_preserved(self):
        spec = self.release(); spec['assets']['LibSwipterm']['url'] = 'https://example.invalid/replacement'
        with self.assertRaisesRegex(RuntimeError, 'official asset URL'): identity.validate_spec(spec, self.swift, 'rehearsal')
        spec = self.release(); spec['assets']['LibSwipterm']['bytes'] = True
        with self.assertRaisesRegex(RuntimeError, 'bounded asset size'): identity.validate_spec(spec, self.swift, 'rehearsal')

    def test_snapshot_copy_checks_hash_symlink_and_overwrite(self):
        source, target = self.root / 'input', self.root / 'copy'; source.write_bytes(b'owned bytes\0\xff')
        digest = identity.digest(source)
        self.assertEqual(driver.copy_exact(source, target, digest, 100)['sha256'], digest)
        with self.assertRaises(FileExistsError): driver.copy_exact(source, target, digest, 100)
        with self.assertRaises(RuntimeError): driver.copy_exact(source, self.root / 'bad-hash', '0' * 64, 100)
        link = self.root / 'link'; link.symlink_to(source)
        with self.assertRaises(RuntimeError): driver.copy_exact(link, self.root / 'linked', digest, 100)

    def test_receipt_is_create_only(self):
        path = self.root / 'receipt.json'; driver.save_new(path, {'attempt': 1})
        with self.assertRaises(FileExistsError): driver.save_new(path, {'attempt': 2})
        self.assertEqual(json.loads(path.read_text()), {'attempt': 1})

    def test_qualified_inputs_seed_only_private_swiftpm_cache_without_download(self):
        spec = self.release(); archive = self.root / 'qualified.zip'; archive.write_bytes(b'owned qualified fixture bytes')
        for asset in spec['assets'].values():
            asset.update(source_path=str(archive), bytes=archive.stat().st_size, sha256=identity.digest(archive))
        state = {'packages': {}}
        with mock.patch.object(identity, 'fetch', side_effect=AssertionError('duplicate download')):
            package = driver.prepare_package('candidate', spec, self.source, self.root, state)
        for asset in spec['assets'].values():
            cache = package / 'spm-cache/artifacts' / driver.re.sub(r'[^A-Za-z0-9]', '_', asset['url'])
            self.assertEqual(cache.read_bytes(), archive.read_bytes())
        self.assertEqual((package / 'Package.swift').read_bytes(), (self.source / 'Package.swift').read_bytes())

    def test_three_plans_use_distinct_fresh_roots_and_explicit_snapshots(self):
        plans = [driver.phase_plan(role, self.root, self.root / 'alpine', 'b' * 64, 'a' * 64) for role in driver.ROLES]
        self.assertEqual(len({item['root'] for item in plans}), 3)
        self.assertEqual(plans[1]['input_archive'], plans[0]['output_archive'])
        self.assertEqual(plans[2]['input_archive'], plans[1]['output_archive'])
        self.assertFalse(plans[2]['writes'])
        self.assertNotIn(plans[2]['offline_root'], [item['root'] for item in plans])
        with self.assertRaises(RuntimeError): driver.phase_plan('retry', self.root, self.root / 'alpine')

    def test_fixtures_include_binary_unicode_modes_and_one_update(self):
        first, second = driver.fixture(1), driver.fixture(2)
        self.assertIn('שלום', base64.b64decode(first[0]['base64']).decode())
        self.assertIn(b'\0\xff', base64.b64decode(second[1]['base64']))
        self.assertEqual(base64.b64decode(second[2]['base64']), b'1\n')
        self.assertNotEqual(first[0]['mode'], second[0]['mode'])
        for item in first + second:
            self.assertEqual(hashlib.sha256(base64.b64decode(item['base64'])).hexdigest(), item['sha256'])

    def test_complete_rows_only_match_expected_generations(self):
        for role in driver.ROLES:
            driver.check_rows(role, self.rows(role))
        rows = self.rows(driver.ROLES[2]); rows[2]['files'][0]['sha256'] = '0' * 64
        with self.assertRaisesRegex(RuntimeError, 'frozen expected generation'): driver.check_rows(driver.ROLES[2], rows)

    def test_missing_failed_replayed_or_promoted_rows_cannot_pass(self):
        role = driver.ROLES[1]
        variants = [[], self.rows(role)[:-1], self.rows(role) + [self.rows(role)[-1]]]
        failed = self.rows(role); failed[2]['status'] = 'failed'; variants.append(failed)
        promoted = self.rows(role); promoted[-1]['product_acceptance'] = True; variants.append(promoted)
        for rows in variants:
            with self.subTest(rows=len(rows)), self.assertRaises(RuntimeError): driver.check_rows(role, rows)

    def test_offline_restore_cannot_claim_a_fourth_runtime(self):
        rows = self.rows(driver.ROLES[2]); rows[-2]['runtime_started'] = True
        with self.assertRaisesRegex(RuntimeError, 'offline recovery'): driver.check_rows(driver.ROLES[2], rows)

    def test_old_swift_workloads_remain_byte_identical(self):
        source = self.swift.read_text().split('\nextension HanlinLinuxUpstreamPOC {\n', 1)[0]
        source = source.replace('        if args.count > 1 && args[1] == "rehearsal" { try await rehearsal(args); return }\n', '')
        # Original file ends in one newline; the new extension follows an extra separator.
        self.assertEqual(hashlib.sha256((source.rstrip('\n') + '\n').encode()).hexdigest(),
                         '39578ad71a5603e96264c36c26ca596d4c8b2350adc5d34af952e45ac37c7ad9')

    def test_failed_and_timed_out_commands_keep_owned_process_receipts(self):
        (self.root / 'receipts').mkdir()
        for stem, code, limit in [('failed', 'raise SystemExit(7)', 2), ('timed', 'import time; time.sleep(2)', 0.05)]:
            with self.assertRaises(RuntimeError): poc.invoke([sys.executable, '-c', code], self.root, os.environ.copy(), limit, stem)
            receipt = json.loads((self.root / 'receipts' / (stem + '.json')).read_text())
            self.assertNotEqual(receipt['exit'], 0)
            self.assertGreater(receipt['owned_process_group'], 0)
            self.assertEqual(receipt['timed_out'], stem == 'timed')

    def test_dry_run_and_conflicting_cli_do_not_create_workspace(self):
        spec = self.write_spec(self.specification()); output = self.root / 'never-created'
        command = [sys.executable, str(self.source / 'run_poc.py'), '--workspace', str(output), '--rehearsal-spec', str(spec), '--dry-run']
        result = subprocess.run(command, capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)['runtime_boots'], 3)
        self.assertEqual(json.loads(result.stdout)['canonical_candidate_boots'], 1)
        self.assertEqual(json.loads(result.stdout)['total_runtime_boots'], 4)
        self.assertFalse(output.exists())
        result = subprocess.run(command + ['--phase', 'soak'], capture_output=True, timeout=10)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(output.exists())


if __name__ == '__main__':
    unittest.main()
