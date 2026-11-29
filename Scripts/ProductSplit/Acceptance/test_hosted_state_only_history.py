#!/usr/bin/env python3
"""Portable regressions for the explicit retained FAILED state-only authority.

All native commands and worker dispatches are blocked or mocked. The production
manifest is pinned; fixture repinning below is only for testing semantic checks.
"""
from pathlib import Path
import contextlib
import copy
import hashlib
import importlib.util
import io
import json
import math
import os
import shutil
import sys
import tempfile
import unittest
from unittest import mock


COORDINATOR = Path(__file__).resolve().parents[1] / "run_current_acceptance.py"
HISTORY = COORDINATOR.parent / "Acceptance/history"


class StateOnlyHostedHistoryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="hanlin-state-only-history-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.environment = {
            "GITHUB_WORKSPACE": str(self.root),
            "SPLIT_EVIDENCE": str(self.root / "build/evidence"),
            "SPLIT_DERIVED_DATA": str(self.root / "build/derived"),
            "GITHUB_RUN_ID": "46209370539", "GITHUB_RUN_ATTEMPT": "1",
            "GITHUB_SHA": "f" * 40, "PAIRED_TEST_SCOPE": "miniapp_complete",
        }
        self.enterContext(mock.patch.dict(os.environ, self.environment))
        spec = importlib.util.spec_from_file_location("tested_state_only_acceptance", COORDINATOR)
        self.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.module)
        self.module.BASE = self.root / "Acceptance"
        self.folder = self.module.BASE / "history"
        shutil.copytree(HISTORY, self.folder)
        self.manifest_path = self.folder / self.module.HOSTED_HISTORY_FILENAME
        self.manifest_bytes = self.manifest_path.read_bytes()
        self.manifest = json.loads(self.manifest_bytes)
        self.attempt = self.manifest["attempts"][-1]
        self.state_path = self.folder / self.attempt["state"]["path"]
        self.state_bytes = self.state_path.read_bytes()
        self.original_state = json.loads(self.state_bytes)

    def validate(self, run_id="46209370539", run_attempt="1"):
        return self.module.continued_history(run_id, run_attempt)

    def authenticated_fixture(self, *, state=None, manifest=None, prior=None):
        """Test semantic checks after separately trusting changed fixture bytes."""
        value = copy.deepcopy(self.manifest)
        original = copy.deepcopy(self.original_state)
        if prior is not None:
            prior_ref = value["attempts"][-1]["accountingAuthority"]["priorHostedHistory"]
            prior_path = self.folder / prior_ref["path"]
            prior_value = json.loads(prior_path.read_bytes())
            prior(prior_value)
            prior_path.write_text(json.dumps(prior_value, indent=2) + "\n")
            prior_ref.update(bytes=prior_path.stat().st_size, sha256=self.module.digest(prior_path))
            original["hostedValidationHistory"].update(bytes=prior_ref["bytes"], sha256=prior_ref["sha256"])
        if state is not None:
            state(original)
        if state is not None or prior is not None:
            self.state_path.write_text(json.dumps(original, indent=2) + "\n")
            value["attempts"][-1]["state"].update(
                bytes=self.state_path.stat().st_size, sha256=self.module.digest(self.state_path))
        if manifest is not None:
            manifest(value)
        self.manifest_path.write_text(json.dumps(value, indent=2) + "\n")
        self.module.HOSTED_HISTORY_SHA256 = self.module.digest(self.manifest_path)

    def test_exact_final_state_carries_only_actual_charge_and_retains_missing_ledger(self):
        result = self.validate()
        self.assertEqual(self.module.HOSTED_HISTORY_FILENAME, "hosted-validation-history-v3.json")
        self.assertEqual(len(result["originalHistoricalRows"]), 5)
        self.assertEqual(len(result["currentValidationHistory"]), 8)
        self.assertEqual(result["priorChargedSeconds"], 4816.100572040997)
        self.assertEqual(result["priorHostedSeconds"], 4109.105415166)
        self.assertEqual(result["remainingCurrentValidationSeconds"], 5983.899427959003)
        self.assertEqual(result["currentValidationHistory"][-1], {
            "id": self.module.ID, "runID": "46209370538", "runAttempt": "1",
            "source": "5c55f4c7948383b4144c0639d07f1daa3e58c4f0", "status": "FAILED",
            "seconds": 674.035383791, "authority": "state.json"})
        self.assertEqual(len(result["retainedHostedAuthorities"]), 3)
        retained = result["retainedHostedAuthorities"][-1]
        self.assertIsNone(retained["ledger"])
        self.assertEqual(retained["ledgerAvailability"], "NOT_PRESENT_IN_AUTHENTICATED_ARTIFACT")
        self.assertEqual(retained["accountingAuthority"]["kind"], "FINAL_FAILED_STATE_WITHOUT_RETAINED_LEDGER")
        self.assertEqual(retained["origin"]["workflowConclusion"], "cancelled")
        self.assertEqual(retained["origin"]["artifactID"], 15292080141)
        self.assertEqual(Path(retained["state"]["path"]).read_bytes(), self.state_bytes)
        self.assertEqual(hashlib.sha256(self.state_bytes).hexdigest(),
                         "8649ef4cc3bd8aa08686b37fbeb1d52ab501744b0c58bcc135ac023a36f43ded")
        self.assertNotIn("ledger", self.original_state)
        self.assertFalse((self.folder / "hosted-46209370538-1-ledger.json").exists())
        self.assertFalse((self.folder / "after-source-closure.json").exists())
        self.assertFalse(self.module.OUTPUT.exists())

    def test_original_prefix_and_every_existing_authority_stay_byte_identical(self):
        result = self.validate()
        prior = json.loads((self.folder / "hosted-validation-history-v2.json").read_bytes())
        self.assertEqual(self.manifest["attempts"][:2], prior["attempts"])
        last_ledger = json.loads((self.folder / prior["attempts"][-1]["ledger"]["path"]).read_bytes())
        self.assertEqual(result["currentValidationHistory"][:7], last_ledger["entries"])
        originals = [path for path in HISTORY.iterdir()
                     if path.name not in {self.state_path.name, self.manifest_path.name}]
        self.assertEqual(len(originals), 24)
        for path in originals:
            with self.subTest(path=path.name):
                self.assertEqual((self.folder / path.name).read_bytes(), path.read_bytes())

    def test_same_cancelled_run_attempt_rejected_but_new_attempt_is_distinct(self):
        with self.assertRaises(AssertionError):
            self.validate("46209370538", "1")
        self.assertEqual(self.validate("46209370538", "2")["priorChargedSeconds"], 4816.100572040997)

    def test_untrusted_final_state_change_is_rejected(self):
        self.state_path.write_bytes(self.state_bytes + b"\n")
        with self.assertRaises(AssertionError):
            self.validate()

    def test_untrusted_manifest_change_is_rejected(self):
        self.manifest_path.write_bytes(self.manifest_bytes + b"\n")
        with self.assertRaises(AssertionError):
            self.validate()

    def test_read_only_history_diagnostic_does_not_create_or_dispatch(self):
        def snapshot():
            return {str(path.relative_to(self.root)): hashlib.sha256(path.read_bytes()).hexdigest()
                    for path in self.root.rglob("*") if path.is_file()}
        before = snapshot()
        stream = io.StringIO()
        with mock.patch.object(sys, "argv", [str(COORDINATOR), "--check-history"]), \
                mock.patch.object(self.module, "coordinate", side_effect=AssertionError("native dispatch")), \
                mock.patch.object(self.module, "command", side_effect=AssertionError("native command")), \
                mock.patch.object(self.module.subprocess, "Popen", side_effect=AssertionError("worker spawn")), \
                contextlib.redirect_stdout(stream):
            self.assertEqual(self.module.main(), 0)
        self.assertEqual(json.loads(stream.getvalue())["priorChargedSeconds"], 4816.100572040997)
        self.assertEqual(before, snapshot())
        self.assertFalse(self.module.OUTPUT.exists())

    def test_preflight_failure_retains_all_eight_rows_and_no_new_charge(self):
        expected = self.validate()["currentValidationHistory"]
        with mock.patch.object(self.module, "command", side_effect=RuntimeError("portable preflight sentinel")), \
                mock.patch.object(self.module.subprocess, "Popen", side_effect=AssertionError("worker spawn")) as popen, \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.module.coordinate(), 1)
        popen.assert_not_called()
        state = json.loads((self.module.OUTPUT / "state.json").read_bytes())
        ledger = json.loads((self.module.OUTPUT / "ledger.json").read_bytes())
        self.assertFalse(state["executionStarted"])
        self.assertTrue(state["chargeCommitted"])
        self.assertEqual(state["actualElapsedSeconds"], 0.0)
        self.assertEqual(ledger["entries"], expected)
        self.assertEqual(ledger["actualTotalSeconds"], 4816.100572040997)
        self.assertEqual(ledger["remainingSeconds"], 5983.899427959003)
        self.assertIsNone(ledger["retainedHostedAuthorities"][-1]["ledger"])
        self.assertEqual(self.state_path.read_bytes(), self.state_bytes)
        self.assertFalse((self.folder / "hosted-46209370538-1-ledger.json").exists())

    def test_invalid_final_state_does_not_commit_a_new_ledger(self):
        self.state_path.write_bytes(self.state_bytes + b"\n")
        with mock.patch.object(self.module, "command", side_effect=AssertionError("native command")) as command, \
                mock.patch.object(self.module.subprocess, "Popen", side_effect=AssertionError("worker spawn")) as popen, \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.module.coordinate(), 1)
        command.assert_not_called()
        popen.assert_not_called()
        state = json.loads((self.module.OUTPUT / "state.json").read_bytes())
        self.assertFalse(state["executionStarted"])
        self.assertFalse(state["chargeCommitted"])
        self.assertFalse((self.module.OUTPUT / "ledger.json").exists())

    def test_next_simulated_worker_adds_only_its_real_ninth_row(self):
        expected = self.validate()["currentValidationHistory"]
        worker = mock.Mock(pid=123)
        worker.wait.return_value = worker.poll.return_value = 1

        def closure(label):
            value = {"source": self.environment["GITHUB_SHA"], "sourceTree": "e" * 40}
            self.module.write(self.module.OUTPUT / (label + "-source-closure.json"), value)
            return value

        with mock.patch.object(self.module, "command", return_value="arm64\n"), \
                mock.patch.object(self.module, "source_closure", side_effect=closure), \
                mock.patch.object(self.module, "prepare_decision", return_value=(
                    {}, {"path": str(self.module.OUTPUT / "decision.json")})), \
                mock.patch.object(self.module.subprocess, "Popen", return_value=worker), \
                mock.patch.object(self.module, "stop_group", return_value=[]), \
                mock.patch.object(self.module, "clean_device", return_value={"status": "NOT_CREATED"}), \
                mock.patch.object(self.module.time, "monotonic", side_effect=[10.0, 11.0, 12.0, 22.0, 23.0]), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.module.coordinate(), 1)
        worker.wait.assert_called_once_with(timeout=5983.899427959003)
        state = json.loads((self.module.OUTPUT / "state.json").read_bytes())
        ledger = json.loads((self.module.OUTPUT / "ledger.json").read_bytes())
        self.assertEqual(state["actualElapsedSeconds"], 10.0)
        self.assertEqual(len(ledger["entries"]), 9)
        self.assertEqual(ledger["entries"][:8], expected)
        self.assertEqual(ledger["entries"][-1], {
            "id": self.module.ID, "runID": "46209370539", "runAttempt": "1", "source": "f" * 40,
            "status": "FAILED", "seconds": 10.0, "authority": "state.json"})
        self.assertEqual(ledger["actualTotalSeconds"], math.fsum([*(row["seconds"] for row in expected), 10.0]))
        self.assertIsNone(ledger["retainedHostedAuthorities"][-1]["ledger"])
        self.assertFalse((self.folder / "hosted-46209370538-1-ledger.json").exists())
        self.assertEqual(self.state_path.read_bytes(), self.state_bytes)


def last_attempt_change(key, value):
    return lambda manifest: manifest["attempts"][-1].__setitem__(key, value)


SEMANTIC_CASES = {
    "pass_state": {"state": lambda d: d.__setitem__("status", "EXECUTED_PASS")},
    "uncommitted_final_state": {"state": lambda d: d.__setitem__("chargeCommitted", False)},
    "execution_not_started": {"state": lambda d: d.__setitem__("executionStarted", False)},
    "not_final": {"state": lambda d: d.pop("finishedAt")},
    "missing_start_marker": {"state": lambda d: d.pop("executionStartedAt")},
    "missing_explicit_null_ledger": {"manifest": lambda d: d["attempts"][-1].pop("ledger")},
    "missing_explicit_mode": {"manifest": lambda d: d["attempts"][-1].pop("accountingAuthority")},
    "unknown_mode": {"manifest": lambda d: d["attempts"][-1]["accountingAuthority"].__setitem__("kind", "TRUST_STATE")},
    "wrong_workflow_conclusion": {"manifest": lambda d: d["attempts"][-1]["origin"].__setitem__("workflowConclusion", "success")},
    "invented_original_ledger": {"manifest": lambda d: d["attempts"][-1]["origin"]["retainedEvidenceZIP"].__setitem__("originalLedgerMember", "ledger.json")},
    "unrecorded_ledger_absence": {"manifest": lambda d: d["attempts"][-1]["origin"]["retainedEvidenceZIP"].__setitem__("missingOriginalMembers", [])},
    "available_ledger_downgraded": {"manifest": lambda d: d["attempts"][0].__setitem__("accountingAuthority", copy.deepcopy(d["attempts"][-1]["accountingAuthority"]))},
    "inconsistent_actual_charge": {"manifest": last_attempt_change("seconds", 675.0)},
    "inconsistent_prior_charge": {"state": lambda d: d.__setitem__("priorChargedSeconds", 4000.0)},
    "inconsistent_cumulative_charge": {"state": lambda d: d.__setitem__("totalChargedCurrentValidationSeconds", 4800.0)},
    "inconsistent_remaining_charge": {"state": lambda d: d.__setitem__("remainingCurrentValidationSeconds", 6000.0)},
    "prior_index_identity_mismatch": {"state": lambda d: d["hostedValidationHistory"].__setitem__("sha256", "0" * 64)},
    "prior_index_prefix_changed": {"prior": lambda d: d["attempts"].reverse()},
    "prior_index_total_changed": {"prior": lambda d: d.__setitem__("priorChargedSeconds", 4000.0)},
    "prior_authority_identity_changed": {"state": lambda d: d["retainedHostedAuthorities"][0]["state"].__setitem__("sha256", "0" * 64)},
    "prior_authority_omitted": {"state": lambda d: d["retainedHostedAuthorities"].pop()},
}
for name, value in [("boolean", True), ("zero", 0), ("negative", -1),
                    ("nan", math.nan), ("infinite", math.inf)]:
    SEMANTIC_CASES["invalid_final_elapsed_" + name] = {
        "state": lambda d, value=value: d.__setitem__("actualElapsedSeconds", value)}


def semantic_case(mutations):
    def test(self):
        self.authenticated_fixture(**mutations)
        with self.assertRaises((AssertionError, KeyError)):
            self.validate()
    return test


for name, mutations in SEMANTIC_CASES.items():
    setattr(StateOnlyHostedHistoryTests, "test_rejects_" + name, semantic_case(mutations))


if __name__ == "__main__":
    unittest.main(verbosity=2)
