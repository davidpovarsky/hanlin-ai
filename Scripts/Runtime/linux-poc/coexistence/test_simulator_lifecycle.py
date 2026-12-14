#!/usr/bin/env python3
"""Source lifecycle controls with a mocked simctl/xcodebuild boundary only."""
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

spec = importlib.util.spec_from_file_location('coexistence_simulator_probe', Path(__file__).with_name('run_coexistence.py'))
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)

OWNED_UDID = '12345678-1234-4234-8234-123456789abc'
OBSERVATIONS = []


class SimulatorLifecycleTests(unittest.TestCase):
    def prepare_source_fixture(self, directory):
        work = Path(directory)
        receipts = work / 'receipts'
        receipts.mkdir()
        harness = work / 'package/Tests/CoexistenceTests/OriginalEngineCoexistenceTests.swift'
        harness.parent.mkdir(parents=True)
        harness.write_text('// Synthetic source identity fixture, never compiled.\n')
        probe.save(receipts / 'inputs.json', {'sourceCommit': 'synthetic-fixture', 'originalSources': {
            'Tests/CoexistenceTests/OriginalEngineCoexistenceTests.swift': {'sha256': probe.sha(harness)}}})
        probe.save(receipts / 'consumed-upstream.json', {'synthetic': True})
        probe.save(receipts / 'runtimes.stdout', {'runtimes': [
            {'isAvailable': True, 'name': 'iOS 27 Fixture', 'identifier': 'fixture.runtime'}]})
        probe.save(receipts / 'device-types.stdout', {'devicetypes': [
            {'name': 'iPhone 17 Pro', 'identifier': 'fixture.device'}]})
        return work

    def fake_boundary(self, calls, *, udid=OWNED_UDID):
        def invoked(work, name, command, timeout, cwd=None, required=True):
            calls.append({'name': name, 'command': command, 'required': required})
            if name == 'create-owned-simulator':
                return udid + '\n'
            if name == 'test':
                raise RuntimeError('controlled test dispatch failure')
            if name == 'shutdown-owned-simulator':
                return ''
            raise AssertionError('unexpected mocked native operation')
        return invoked

    def test_owner_receipt_failure_returns_only_the_created_simulator(self):
        original_save = probe.save
        for failure in (OSError, KeyboardInterrupt):
            with self.subTest(failure=failure.__name__), tempfile.TemporaryDirectory() as directory:
                work = self.prepare_source_fixture(directory)
                calls = []

                def failed_owner_receipt(path, value):
                    if Path(path).name == 'simulator-owner.json':
                        raise failure('controlled simulator ownership-receipt failure')
                    return original_save(path, value)

                try:
                    with mock.patch.object(probe, 'invoke', side_effect=self.fake_boundary(calls)), \
                            mock.patch.object(probe, 'save', side_effect=failed_owner_receipt):
                        with self.assertRaises(failure):
                            probe.run_test(work, 1)
                    self.assertEqual([c['name'] for c in calls], ['create-owned-simulator', 'shutdown-owned-simulator'])
                    self.assertEqual(calls[-1]['command'], ['xcrun', 'simctl', 'shutdown', OWNED_UDID])
                    self.assertFalse(calls[-1]['required'])
                    self.assertFalse((work / 'receipts/simulator-owner.json').exists())
                finally:
                    OBSERVATIONS.append({'case': failure.__name__, 'mockedCalls': calls})

    def test_failed_test_preserves_its_error_after_owned_shutdown(self):
        with tempfile.TemporaryDirectory() as directory:
            work = self.prepare_source_fixture(directory)
            calls = []
            with mock.patch.object(probe, 'invoke', side_effect=self.fake_boundary(calls)):
                with self.assertRaisesRegex(RuntimeError, 'controlled test dispatch failure'):
                    probe.run_test(work, 1)
            self.assertEqual([c['name'] for c in calls], ['create-owned-simulator', 'test', 'shutdown-owned-simulator'])
            self.assertEqual(calls[-1]['command'], ['xcrun', 'simctl', 'shutdown', OWNED_UDID])
            owner = json.loads((work / 'receipts/simulator-owner.json').read_text())
            self.assertEqual(owner['udid'], OWNED_UDID)
            OBSERVATIONS.append({'case': 'test-failure', 'mockedCalls': calls})

    def test_invalid_created_identity_never_dispatches_shutdown(self):
        with tempfile.TemporaryDirectory() as directory:
            work = self.prepare_source_fixture(directory)
            calls = []
            with mock.patch.object(probe, 'invoke', side_effect=self.fake_boundary(calls, udid='invalid-identity')):
                with self.assertRaises(ValueError):
                    probe.run_test(work, 1)
            self.assertEqual([c['name'] for c in calls], ['create-owned-simulator'])
            OBSERVATIONS.append({'case': 'invalid-identity', 'mockedCalls': calls})


if __name__ == '__main__':
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(SimulatorLifecycleTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    print(json.dumps({'nativeOperationsExecuted': 0, 'sourceControls': OBSERVATIONS}, sort_keys=True))
    sys.exit(0 if result.wasSuccessful() else 1)
