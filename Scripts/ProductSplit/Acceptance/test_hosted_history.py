#!/usr/bin/env python3
"""Portable checks for retained hosted charges; no native command executes."""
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


class HostedHistoryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="hanlin-hosted-history-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.environment = {
            "GITHUB_WORKSPACE": str(self.root),
            "SPLIT_EVIDENCE": str(self.root / "build/evidence"),
            "SPLIT_DERIVED_DATA": str(self.root / "build/derived"),
            "GITHUB_RUN_ID": "45906385787", "GITHUB_RUN_ATTEMPT": "1",
            "GITHUB_SHA": "f" * 40, "PAIRED_TEST_SCOPE": "miniapp_complete",
        }
        self.enterContext(mock.patch.dict(os.environ, self.environment))
        spec = importlib.util.spec_from_file_location("tested_hosted_acceptance", COORDINATOR)
        self.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.module)
        self.module.BASE = self.root / "Acceptance"
        self.folder = self.module.BASE / "history"
        shutil.copytree(HISTORY, self.folder)
        self.manifest_path = self.folder / "hosted-validation-history-v2.json"
        # Preserve the exact prior44-case contract against its retained v2 manifest.
        self.module.HOSTED_HISTORY_FILENAME = self.manifest_path.name
        self.module.HOSTED_HISTORY_SHA256 = self.module.digest(self.manifest_path)
        self.original_manifest_bytes = self.manifest_path.read_bytes()
        self.original_manifest = json.loads(self.original_manifest_bytes)
        self.attempt = self.original_manifest["attempts"][-1]
        self.state_path = self.folder / self.attempt["state"]["path"]
        self.ledger_path = self.folder / self.attempt["ledger"]["path"]
        self.state_bytes = self.state_path.read_bytes()
        self.ledger_bytes = self.ledger_path.read_bytes()

    def validate(self, run_id="45906385787", run_attempt="1"):
        return self.module.continued_history(run_id, run_attempt)

    def authenticated_fixture(self, *, state=None, ledger=None, manifest=None):
        """Exercise semantic checks after an independently trusted test manifest.

        Production never repins manifests at runtime. Tests separately verify
        that untrusted byte changes are rejected by the immutable source pin.
        """
        value = copy.deepcopy(self.original_manifest)
        for mutate, path, raw, key in [(state, self.state_path, self.state_bytes, "state"),
                                      (ledger, self.ledger_path, self.ledger_bytes, "ledger")]:
            if mutate is not None:
                data = json.loads(raw)
                mutate(data)
                path.write_text(json.dumps(data, indent=2) + "\n")
                value["attempts"][-1][key].update(bytes=path.stat().st_size,
                                                sha256=self.module.digest(path))
        if manifest is not None:
            manifest(value)
        self.manifest_path.write_text(json.dumps(value, indent=2) + "\n")
        self.module.HOSTED_HISTORY_SHA256 = self.module.digest(self.manifest_path)

    def test_exact_history_retains_all_rows_and_original_authorities(self):
        result = self.validate()
        self.assertEqual(len(result["originalHistoricalRows"]), 5)
        self.assertEqual(len(result["currentValidationHistory"]), 7)
        self.assertEqual(result["priorChargedSeconds"], 4142.065188249997)
        self.assertEqual(result["priorHostedSeconds"], 3435.0700313750003)
        self.assertEqual(result["remainingCurrentValidationSeconds"], 6657.934811750003)
        self.assertEqual(result["currentValidationHistory"], json.loads(self.ledger_bytes)["entries"])
        self.assertEqual(len(result["retainedHostedAuthorities"]), 2)
        for retained, attempt in zip(result["retainedHostedAuthorities"], self.original_manifest["attempts"]):
            with self.subTest(run=attempt["runID"], attempt=attempt["runAttempt"]):
                self.assertEqual((retained["runID"], retained["runAttempt"]),
                                 (attempt["runID"], attempt["runAttempt"]))
                self.assertEqual(retained["originalAuthority"], "state.json")
                for key in ["state", "ledger"]:
                    original = (self.folder / attempt[key]["path"]).read_bytes()
                    self.assertEqual(Path(retained[key]["path"]).read_bytes(), original)
                    self.assertEqual(hashlib.sha256(original).hexdigest(), attempt[key]["sha256"])
                self.assertNotEqual(Path(retained["state"]["path"]), self.module.OUTPUT / "state.json")
        first_manifest = (self.folder / "hosted-validation-history.json").read_bytes()
        self.assertEqual(len(first_manifest), 2186)
        self.assertEqual(hashlib.sha256(first_manifest).hexdigest(),
                         "432660db111d91ddf551b9f12a19ad7ced507efc8bff8bcc1d3f300ea52b13c0")
        self.assertEqual(json.loads(first_manifest)["attempts"], self.original_manifest["attempts"][:1])
        self.assertEqual(json.loads(self.state_bytes)["hostedValidationHistory"]["sha256"],
                         hashlib.sha256(first_manifest).hexdigest())

    def test_same_run_later_attempt_is_distinct(self):
        for attempt in self.original_manifest["attempts"]:
            with self.subTest(run=attempt["runID"]):
                self.assertEqual(self.validate(attempt["runID"], "2")["priorChargedSeconds"], 4142.065188249997)

    def test_same_run_and_attempt_is_rejected(self):
        for attempt in self.original_manifest["attempts"]:
            with self.subTest(run=attempt["runID"]), self.assertRaises(AssertionError):
                self.validate(attempt["runID"], attempt["runAttempt"])

    def test_invalid_run_identities_are_rejected(self):
        for identity in [(True, "1"), ("0", "1"), ("01", "1"), ("1", "0"), ("1", "01"), ("-1", "1")]:
            with self.subTest(identity=identity), self.assertRaises(AssertionError):
                self.module.run_identity(*identity)

    def test_untrusted_manifest_change_is_rejected(self):
        self.manifest_path.write_bytes(self.original_manifest_bytes + b"\n")
        with self.assertRaises(AssertionError):
            self.validate()

    def test_missing_manifest_is_rejected(self):
        self.manifest_path.unlink()
        with self.assertRaises(AssertionError):
            self.validate()

    def test_untrusted_state_change_is_rejected(self):
        for attempt in self.original_manifest["attempts"]:
            path = self.folder / attempt["state"]["path"]
            original = path.read_bytes()
            with self.subTest(run=attempt["runID"]):
                try:
                    path.write_bytes(original + b"\n")
                    with self.assertRaises(AssertionError):
                        self.validate()
                finally:
                    path.write_bytes(original)

    def test_untrusted_ledger_change_is_rejected(self):
        for attempt in self.original_manifest["attempts"]:
            path = self.folder / attempt["ledger"]["path"]
            original = path.read_bytes()
            self.assertTrue(original.endswith(b"\n"))
            with self.subTest(run=attempt["runID"]):
                try:
                    path.write_bytes(original[:-1] + b" ")
                    with self.assertRaises(AssertionError):
                        self.validate()
                finally:
                    path.write_bytes(original)

    def test_original_five_row_validator_still_rejects_changed_history(self):
        path = self.folder / "validation-history.json"
        value = json.loads(path.read_text())
        value["successfulReuse"] = True
        path.write_text(json.dumps(value))
        with self.assertRaises(AssertionError):
            self.validate()

    def test_diagnostic_is_read_only_and_never_dispatches(self):
        def snapshot():
            return {str(p.relative_to(self.root)): hashlib.sha256(p.read_bytes()).hexdigest()
                    for p in self.root.rglob("*") if p.is_file()}
        before = snapshot()
        stream = io.StringIO()
        with mock.patch.object(sys, "argv", [str(COORDINATOR), "--check-history"]), \
                mock.patch.object(self.module, "coordinate", side_effect=AssertionError("native dispatch")), \
                mock.patch.object(self.module, "command", side_effect=AssertionError("native command")), \
                mock.patch.object(self.module.subprocess, "Popen", side_effect=AssertionError("worker spawn")), \
                contextlib.redirect_stdout(stream):
            self.assertEqual(self.module.main(), 0)
        result = json.loads(stream.getvalue())
        self.assertEqual(result["status"], "VERIFIED_CUMULATIVE_HISTORY")
        self.assertEqual(result["priorChargedSeconds"], 4142.065188249997)
        self.assertEqual(before, snapshot())
        self.assertFalse(self.module.OUTPUT.exists())

    def test_diagnostic_rejects_worker_combination(self):
        with mock.patch.object(sys, "argv", [str(COORDINATOR), "--check-history", "--worker"]):
            with self.assertRaises(AssertionError):
                self.module.main()

    def test_diagnostic_rejects_decision_combination(self):
        with mock.patch.object(sys, "argv", [str(COORDINATOR), "--check-history", "--decision", "unused.json"]):
            with self.assertRaises(AssertionError):
                self.module.main()

    def test_preflight_failure_keeps_prior_charge_without_new_execution(self):
        with mock.patch.object(self.module, "command", side_effect=RuntimeError("portable preflight sentinel")), \
                mock.patch.object(self.module.subprocess, "Popen", side_effect=AssertionError("worker spawn")) as popen, \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.module.coordinate(), 1)
        popen.assert_not_called()
        state = json.loads((self.module.OUTPUT / "state.json").read_text())
        ledger = json.loads((self.module.OUTPUT / "ledger.json").read_text())
        self.assertEqual(state["status"], "FAILED")
        self.assertFalse(state["executionStarted"])
        self.assertTrue(state["chargeCommitted"])
        self.assertEqual(state["actualElapsedSeconds"], 0.0)
        self.assertEqual(state["errors"], [{"type": "RuntimeError", "message": "portable preflight sentinel"}])
        self.assertEqual(ledger["historicalMacSeconds"], 706.9951568749966)
        self.assertEqual(ledger["actualTotalSeconds"], 4142.065188249997)
        self.assertEqual(ledger["remainingSeconds"], 6657.934811750003)
        self.assertEqual(ledger["entries"], json.loads(self.ledger_bytes)["entries"])
        self.assertEqual(len(state["originalHistoricalRows"]), 5)
        self.assertEqual(len(ledger["retainedHostedAuthorities"]), 2)

    def test_invalid_history_does_not_commit_an_incomplete_ledger(self):
        self.state_path.write_bytes(self.state_bytes + b"\n")
        with mock.patch.object(self.module, "command", side_effect=AssertionError("native command")) as command, \
                mock.patch.object(self.module.subprocess, "Popen", side_effect=AssertionError("worker spawn")) as popen, \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.module.coordinate(), 1)
        command.assert_not_called()
        popen.assert_not_called()
        state = json.loads((self.module.OUTPUT / "state.json").read_text())
        self.assertFalse(state["executionStarted"])
        self.assertFalse(state["chargeCommitted"])
        self.assertFalse((self.module.OUTPUT / "ledger.json").exists())

    def test_simulated_failed_worker_appends_only_its_actual_charge(self):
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
        worker.wait.assert_called_once_with(timeout=6657.934811750003)
        state = json.loads((self.module.OUTPUT / "state.json").read_text())
        ledger = json.loads((self.module.OUTPUT / "ledger.json").read_text())
        self.assertTrue(state["executionStarted"])
        self.assertEqual(state["status"], "FAILED")
        self.assertEqual(state["actualElapsedSeconds"], 10.0)
        self.assertEqual(len(ledger["entries"]), 8)
        self.assertEqual(ledger["entries"][:7], json.loads(self.ledger_bytes)["entries"])
        self.assertEqual(ledger["entries"][-1], {
            "id": self.module.ID, "runID": "45906385787", "runAttempt": "1", "source": "f" * 40,
            "status": "FAILED", "seconds": 10.0, "authority": "state.json"})
        expected = math.fsum([*(row["seconds"] for row in json.loads(self.ledger_bytes)["entries"]), 10.0])
        self.assertEqual(ledger["actualTotalSeconds"], expected)
        self.assertEqual(ledger["remainingSeconds"], 10800 - expected)


def set_attempt(key, value):
    return lambda manifest: manifest["attempts"][-1].__setitem__(key, value)


SEMANTIC_CASES = {
    "omitted_attempt": {"manifest": lambda d: d.__setitem__("attempts", [])},
    "duplicate_attempt": {"manifest": lambda d: d["attempts"].append(copy.deepcopy(d["attempts"][0]))},
    "run_id_mismatch": {"manifest": set_attempt("runID", "45906385785")},
    "attempt_mismatch": {"manifest": set_attempt("runAttempt", "2")},
    "source_mismatch": {"manifest": set_attempt("source", "a" * 40)},
    "tree_mismatch": {"manifest": set_attempt("sourceTree", "b" * 40)},
    "status_mismatch": {"state": lambda d: d.__setitem__("status", "EXECUTED_PASS")},
    "uncommitted_charge": {"state": lambda d: d.__setitem__("chargeCommitted", False)},
    "execution_not_started": {"state": lambda d: d.__setitem__("executionStarted", False)},
    "elapsed_mismatch": {"manifest": set_attempt("seconds", 1575.0)},
    "prior_total_mismatch": {"state": lambda d: d.__setitem__("priorChargedSeconds", 706.9951568749966)},
    "remaining_mismatch": {"ledger": lambda d: d.__setitem__("remainingSeconds", 9000.0)},
    "cumulative_total_mismatch": {"ledger": lambda d: d.__setitem__("actualTotalSeconds", 2280.0)},
    "scope_increase": {"ledger": lambda d: d.__setitem__("scopeSeconds", 10801)},
    "prior_hosted_prefix_dropped": {"ledger": lambda d: d["entries"].pop(5)},
    "hosted_attempts_reordered": {"manifest": lambda d: d["attempts"].reverse()},
    "historical_prefix_truncated": {"ledger": lambda d: d["entries"].pop(0)},
    "original_rows_reordered": {"state": lambda d: d["originalHistoricalRows"].reverse()},
    "wrong_original_authority": {"ledger": lambda d: d["entries"][-1].__setitem__("authority", "new-state.json")},
    "state_reference_size_mismatch": {"manifest": lambda d: d["attempts"][-1]["state"].__setitem__("bytes", 9959)},
    "state_reference_hash_mismatch": {"manifest": lambda d: d["attempts"][-1]["state"].__setitem__("sha256", "0" * 64)},
    "reference_escape": {"manifest": lambda d: d["attempts"][-1]["state"].__setitem__("path", "../state.json")},
    "base_history_reference_mismatch": {"manifest": lambda d: d["historicalValidation"].__setitem__("sha256", "0" * 64)},
    "manifest_total_mismatch": {"manifest": lambda d: d.__setitem__("priorChargedSeconds", 2280.0)},
}
for name, value in [("boolean", True), ("zero", 0), ("negative", -1),
                    ("nan", math.nan), ("infinity", math.inf)]:
    SEMANTIC_CASES["invalid_elapsed_" + name] = {
        "state": lambda d, value=value: d.__setitem__("actualElapsedSeconds", value)}


def semantic_case(mutations):
    def test(self):
        self.authenticated_fixture(**mutations)
        with self.assertRaises(AssertionError):
            self.validate()
    return test


for name, mutations in SEMANTIC_CASES.items():
    setattr(HostedHistoryTests, "test_rejects_" + name, semantic_case(mutations))


if __name__ == "__main__":
    unittest.main(verbosity=2)
