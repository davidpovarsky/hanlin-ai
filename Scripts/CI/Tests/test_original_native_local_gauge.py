"""Portable tests of local admission and unresolved-cleanup boundaries; no Apple tools."""
import copy
import datetime
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

HERE = Path(__file__).resolve().parents[1] / "IntegrationValidation"
sys.path.insert(0, str(HERE))
import run_original_native as native
import run_original_native_local_gauge as local
from original_native import gauge


class LocalAdmission(unittest.TestCase):
    def setUp(self):
        self.identity = {"nodeName": "owned-mac", "uid": 501, "system": "Darwin", "architecture": "arm64"}
        host = {**self.identity, "sentinelHostID": "actual-host-provenance"}
        self.request = {"schemaVersion": 1, "executionKind": "local", "mode": gauge.MODE,
            "sourceSHA": "a" * 40, "runID": "local-gauge-test", "runAttempt": 1, "host": host,
            "ownerConversation": "owned", "workspace": "/owned/source", "sessionRoot": "/owned/session",
            "reservationReference": "actual-reservation", "sourceInventorySHA256": "b" * 64,
            "maxRSSBytes": {"preparation": 2 * local.GIB, "build": 6 * local.GIB, "test": 4 * local.GIB}}
        self.baseline = {"schemaVersion": 1, "status": "LOCAL_GAUGE_STAGING_BASELINE",
            "sourceSHA": self.request["sourceSHA"], "ownerConversation": "owned", "workspace": "/owned/source",
            "sessionRoot": "/owned/session", "observedAt": "2026-12-10T10:00:00+00:00",
            "sourceInventorySHA256": "b" * 64}
        self.admission = {"schemaVersion": 1, "status": "LOCAL_GAUGE_RESOURCE_ADMISSION",
            **{key: self.request[key] for key in ("sourceSHA", "ownerConversation", "workspace", "sessionRoot",
                "host", "reservationReference", "runID", "runAttempt")},
            "admittedPhase": "preparation", "observedAt": "2026-12-10T10:00:00+00:00",
            "expiresAt": "2026-12-10T12:33:00+00:00", "resources": {}}
        for stage, own in {"preparation": 5_000_000_000, **local.OWN_BYTES}.items():
            self.admission["resources"][stage] = {"ownNewBytes": own, "peerGrowthBytes": 8_015_314_944,
                "osMarginBytes": 4 * local.GIB, "maxRSSBytes": self.request["maxRSSBytes"][stage]}

    def valid(self, **kwargs):
        return local.validate_request(self.request, self.admission, self.baseline, self.identity, {}, **kwargs)

    def test_explicit_local_identity_works_without_github_environment(self):
        self.assertTrue(self.valid())
        with self.assertRaises(native.AdmissionError):
            local.validate_request(self.request, self.admission, self.baseline, self.identity, {"GITHUB_ACTIONS": "true"})

    def test_prepare_admission_cannot_start_compiler_or_test(self):
        for phase in ("build", "test"):
            with self.assertRaises(native.AdmissionError):
                self.valid(phase=phase)
        self.admission["admittedPhase"] = "build"
        self.assertTrue(self.valid(phase="build"))

    def test_exact_source_host_and_staging_custody_required(self):
        for container, key, bad in ((self.admission, "sourceSHA", "c" * 40),
                                   (self.baseline, "sourceInventorySHA256", "d" * 64),
                                   (self.identity, "uid", 0)):
            old = container[key]
            container[key] = bad
            with self.assertRaises(native.AdmissionError):
                self.valid()
            container[key] = old

    def test_original_allowances_and_finite_peer_values_are_not_optional(self):
        for field, bad in (("ownNewBytes", 1), ("peerGrowthBytes", -1),
                           ("peerGrowthBytes", float("nan")), ("osMarginBytes", 0),
                           ("maxRSSBytes", 8 * local.GIB)):
            budget = self.admission["resources"]["build"]
            old = budget[field]
            budget[field] = bad
            with self.assertRaises(native.AdmissionError):
                self.valid()
            budget[field] = old

    def test_total_deadline_cannot_extend_original_envelope(self):
        self.admission["expiresAt"] = "2026-12-10T12:33:01+00:00"
        with self.assertRaises(native.AdmissionError):
            self.valid()

    def test_hosted_default_strict_build_and_inclusive_test_boundary(self):
        runner = native.Runner.__new__(native.Runner)
        runner.contract = gauge.load_contract()
        for phase, should_pass in (("build", False), ("test", True)):
            runner.free = lambda phase=phase: runner.contract["ios"][phase + "Admission"]["requiredBytes"]
            if should_pass:
                runner.disk_admission(phase, phase)
            else:
                with self.assertRaises(native.AdmissionError):
                    runner.disk_admission(phase, phase)


class LocalClosure(unittest.TestCase):
    def test_cleanup_phase_preserves_terminal_result_while_work_marks_running(self):
        for cleanup, prior, expected in ((True, "PASSED", "PASSED"),
                                         (True, "FAILED", "FAILED"),
                                         (False, "AWAITING_LOCAL_PHASE_ADMISSION", "RUNNING")):
            with self.subTest(cleanup=cleanup, prior=prior), tempfile.TemporaryDirectory() as directory:
                runner = local.LocalGaugeRunner.__new__(local.LocalGaugeRunner)
                runner.proof = runner.package = Path(directory)
                runner.env = {}
                runner.closed, runner.current_process = True, None
                runner.known_groups, runner.active_groups = set(), set()
                runner.cleanup_seconds = 0
                runner.current_budget = {"peerGrowthBytes": 0, "osMarginBytes": local.GIB}
                runner.remaining = Mock(return_value=120)
                runner.free = Mock(return_value=20 * local.GIB)
                runner.save = Mock()
                runner.data = {"status": prior, "phases": [], "commandsStarted": 0,
                               "buildCommandsStarted": 0, "testCommandsStarted": 0}
                if prior == "FAILED":
                    runner.data["error"] = "Fresh build admission did not arrive within120s"
                runner.execution = Mock()
                runner.execution.finish_owned.return_value = {"owned_process_group_empty": True,
                    "owned_group_status": "CONFIRMED_EMPTY"}
                process = Mock(pid=4242, returncode=0)
                process.poll.return_value = 0
                with patch.object(local.subprocess, "Popen", return_value=process), \
                        patch.object(local.os, "getpgid", return_value=4242):
                    row = runner.phase("cleanup-status-regression", ["simulated-phase"], 10, cleanup=cleanup)
                self.assertEqual(row["status"], "PASSED")
                self.assertEqual(row["exitCode"], 0)
                self.assertEqual(runner.data["status"], expected)
                self.assertEqual(runner.data["commandsStarted"], 1)
                runner.execution.finish_owned.assert_called_once_with(process)
                self.assertFalse(runner.active_groups)
                if prior == "FAILED":
                    self.assertEqual(runner.data["error"], "Fresh build admission did not arrive within120s")

    def test_later_admission_clamps_work_and_cleanup_without_extending_global_bound(self):
        runner = local.LocalGaugeRunner.__new__(local.LocalGaugeRunner)
        runner.overall_deadline, runner.active_phase_deadline = 2000, 1300
        runner.build_deadline, runner.cleanup_deadline, runner.stage = 1600, None, "build"
        with patch.object(local.time, "monotonic", return_value=500):
            self.assertEqual(runner.remaining(), 440)
            runner.cleanup_deadline = 1400
            self.assertEqual(runner.remaining(cleanup=True), 800)
            runner.active_phase_deadline = 3000
            self.assertEqual(runner.remaining(cleanup=True), 900)

    def test_unproved_owned_group_blocks_later_simulator_actions(self):
        runner = local.LocalGaugeRunner.__new__(local.LocalGaugeRunner)
        error = RuntimeError("unproved")
        error.termination = {"owned_process_group_empty": False, "owned_group_status": "UNRESOLVED"}
        runner.execution = Mock()
        runner.execution.finish_owned.side_effect = error
        runner.closed = True
        runner.active_groups = {42}
        runner.save = Mock()
        runner.data = {}
        process = Mock(pid=42)
        process.poll.return_value = 0
        row = {}
        with self.assertRaises(RuntimeError):
            runner.finish(process, row)
        self.assertFalse(runner.closed)
        self.assertIs(row["termination"], error.termination)
        runner.device_json = Mock(side_effect=AssertionError("must not touch device"))
        runner.cleanup_device()
        runner.device_json.assert_not_called()
        self.assertEqual(runner.data["ownedCleanup"]["status"], "BLOCKED_UNPROVED_PROCESS_CLOSURE")

    def test_normal_direct_exit_still_requires_original_group_drain(self):
        runner = local.LocalGaugeRunner.__new__(local.LocalGaugeRunner)
        runner.execution = Mock()
        runner.execution.finish_owned.return_value = {"owned_process_group_empty": True, "owned_group_status": "CONFIRMED_EMPTY"}
        runner.closed, runner.active_groups, runner.save = True, {43}, Mock()
        process = Mock(pid=43)
        process.poll.return_value = 0
        row = {}
        runner.finish(process, row)
        runner.execution.finish_owned.assert_called_once_with(process)
        self.assertFalse(runner.active_groups)
        runner.finish(process, row)
        runner.execution.finish_owned.assert_called_once_with(process)


if __name__ == "__main__":
    unittest.main()
