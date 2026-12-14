#!/usr/bin/env python3
"""Finite owned-child regressions; no Simulator, native engine or build runs."""
import importlib.util
import json
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

spec = importlib.util.spec_from_file_location('coexistence_lifecycle_probe', Path(__file__).with_name('run_coexistence.py'))
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)

OBSERVATIONS = []


class ProcessLifecycleTests(unittest.TestCase):
    def capture_children(self, children):
        original = subprocess.Popen

        def launched(*args, **kwargs):
            child = original(*args, **kwargs)
            children.append(child)
            return child

        return mock.patch.object(probe.subprocess, 'Popen', side_effect=launched)

    def retire_fixture_children(self, children, label):
        for child in children:
            after_invoke = child.poll()
            harness_cleanup = after_invoke is None
            if harness_cleanup:
                # Only this test's child, whose command starts no descendants.
                child.kill()
            reaped = child.wait(timeout=3)
            OBSERVATIONS.append({'case': label, 'pid': child.pid,
                                 'returnCodeAfterInvoke': after_invoke,
                                 'harnessCleanupRequired': harness_cleanup,
                                 'finalReturnCode': reaped})

    def test_receipt_write_failure_reaps_the_owned_child(self):
        for failure in (OSError, KeyboardInterrupt):
            with self.subTest(failure=failure.__name__), tempfile.TemporaryDirectory() as directory:
                children = []
                work = Path(directory)
                try:
                    with self.capture_children(children), mock.patch.object(
                            probe, 'save', side_effect=failure('controlled running-receipt failure')):
                        with self.assertRaises(failure):
                            probe.invoke(work, 'receipt-failure',
                                         [sys.executable, '-c', 'import time; time.sleep(30)'], 2)
                    self.assertEqual(len(children), 1)
                    self.assertIsNotNone(children[0].poll(), 'invoke left its child running after receipt failure')
                    self.assertFalse((work / 'receipts/receipt-failure.json').exists())
                finally:
                    self.retire_fixture_children(children, failure.__name__)

    def test_timeout_reaps_the_owned_child_and_retains_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            children = []
            work = Path(directory)
            try:
                with self.capture_children(children):
                    probe.invoke(work, 'finite-timeout',
                                 [sys.executable, '-c', 'import time; time.sleep(30)'],
                                 0.05, required=False)
                receipt = json.loads((work / 'receipts/finite-timeout.json').read_text())
                self.assertTrue(receipt['timedOut'])
                self.assertEqual(receipt['ownedPID'], children[0].pid)
                self.assertEqual(receipt['ownedProcessGroup'], children[0].pid)
                self.assertNotEqual(receipt['exitCode'], 0)
                self.assertIsNotNone(children[0].poll())
            finally:
                self.retire_fixture_children(children, 'timeout')

    def test_child_exit_during_termination_preserves_the_timeout_receipt(self):
        with tempfile.TemporaryDirectory() as directory:
            children = []
            work = Path(directory)
            signals = []

            def exited_before_signal(pid, sig):
                self.assertEqual(pid, children[0].pid)
                self.assertEqual(sig, signal.SIGTERM)
                signals.append(sig)
                # Controlled process-exit race: the child finishes before killpg.
                children[0].terminate()
                children[0].wait(timeout=3)
                raise ProcessLookupError('controlled already-exited child')

            try:
                with self.capture_children(children), mock.patch.object(probe.os, 'killpg', side_effect=exited_before_signal):
                    probe.invoke(work, 'exit-race',
                                 [sys.executable, '-c', 'import time; time.sleep(30)'],
                                 0.05, required=False)
                receipt = json.loads((work / 'receipts/exit-race.json').read_text())
                self.assertTrue(receipt['timedOut'])
                self.assertEqual(len(signals), 1)
                self.assertEqual(receipt['exitCode'], children[0].returncode)
                self.assertIsNotNone(children[0].poll())
            finally:
                self.retire_fixture_children(children, 'controlled-exit-race')

    def test_successful_owned_command_keeps_exact_output_and_identity(self):
        with tempfile.TemporaryDirectory() as directory:
            children = []
            work = Path(directory)
            try:
                with self.capture_children(children):
                    output = probe.invoke(work, 'finite-success',
                                          [sys.executable, '-c', "print('owned fixture')"], 2)
                receipt = json.loads((work / 'receipts/finite-success.json').read_text())
                self.assertEqual(output, 'owned fixture\n')
                self.assertFalse(receipt['timedOut'])
                self.assertEqual(receipt['exitCode'], 0)
                self.assertEqual(receipt['ownedPID'], children[0].pid)
                self.assertEqual(receipt['stdoutSHA256'], probe.sha(work / 'receipts/finite-success.stdout'))
            finally:
                self.retire_fixture_children(children, 'success')


if __name__ == '__main__':
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(ProcessLifecycleTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    print(json.dumps({'ownedChildren': OBSERVATIONS}, sort_keys=True))
    sys.exit(0 if result.wasSuccessful() else 1)
