"""Immutable release-profile controls; fixture runs do not execute an upstream producer."""

import copy
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
HELPER = ROOT / "Scripts/Runtime/swipterm-source-poc.py"
loader = importlib.util.spec_from_file_location("profile_poc", HELPER)
poc = importlib.util.module_from_spec(loader)
loader.loader.exec_module(poc)
EXECUTION = {"GITHUB_REPOSITORY": "davidpovarsky/hanlin-ai", "GITHUB_SHA": "a" * 40,
             "GITHUB_RUN_ID": "1234", "GITHUB_RUN_ATTEMPT": "1"}


class ProfileControls(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-source-profile-control-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.source, self.incoming, self.output = (self.root / name for name in ("source", "incoming", "evidence"))
        self.source.mkdir()
        self.environment = patch.dict(os.environ, EXECUTION, clear=True)
        self.environment.start()
        self.addCleanup(self.environment.stop)
        poc.LOCAL_CONTEXT = None
        poc.select_profile()
        self.addCleanup(lambda: setattr(poc, "LOCAL_CONTEXT", None))
        self.addCleanup(lambda: poc.select_profile())

    def stage_inputs(self, name="original-0804"):
        poc.select_profile(name)
        for stage in ("guest", "kernel"):
            outputs = {}
            for relative in poc.OUTPUTS[stage]:
                path = self.incoming / stage / "payload" / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(("identical fixture bytes across profiles: " + relative).encode())
                outputs[relative] = poc.digest(path)
            poc.write_json(self.incoming / stage / "receipt.json", {
                "stage": stage, "sourceRevision": poc.SOURCE, "sourceProfile": poc.profile_record(),
                "execution": EXECUTION, "status": "BUILT", "outputs": outputs, "distributionAllowed": False,
            })

    def alter_stage(self, stage, change):
        path = self.incoming / stage / "receipt.json"
        row = json.loads(path.read_text())
        change(row)
        poc.write_json(path, row)

    def local_spec(self):
        return {"schemaVersion": 1, "sourceRevision": poc.SOURCE, "sourceProfile": poc.profile_record(),
                "localRunID": "hanlin-local-0804-fixture", "executorID": "host_0123456789abcdef",
                "controllerRevision": "b" * 40, "controllerHelperSHA256": "c" * 64,
                "source": str(self.source), "output": str(self.output), "inputRoot": str(self.incoming),
                "origin": {"repository": poc.HANLIN_REPOSITORY, "workflowPath": poc.SOURCE_WORKFLOW,
                           "headSHA": "a" * 40, "runID": 1234, "attempt": 1, "workflowID": 99},
                "artifacts": {stage: {"id": index + 1, "sizeBytes": 10, "sha256": "d" * 64}
                              for index, stage in enumerate(("guest", "kernel"))}}

    def test_implicit_default_keeps_exact_original_0801_identity(self):
        self.assertEqual(poc.ACTIVE_PROFILE, "original-0801")
        self.assertEqual(poc.SOURCE, "05619decd1b7af167232d589cbd9081931d2ad51")
        self.assertEqual(poc.profile_record()["release"], "0.2.2026120801")
        self.assertEqual(poc.PUBLISHED["build/LibSwipterm.xcframework.zip"],
                         "91f4492dbff2e69cf904113f1faf985edcb652dd40eb5be9698a73af2d85757a")
        poc.validate_profile({"sourceRevision": poc.SOURCE})  # legacy receipt only; other guards still apply

    def test_current_profile_changes_source_package_and_comparison_archives_together(self):
        row = poc.select_profile("original-0804")
        self.assertEqual(row["sourceRevision"], "3e36254af48c34214e739f5b5a0c09ae220a49ca")
        self.assertEqual(row["packageRevision"], "12384d711b95fce50da5ec43acba78e3be45c0b6")
        self.assertEqual(row["binaryTag"], "binary.b5c4478e10b3")
        self.assertEqual(row["publishedArchives"], poc.PUBLISHED)
        self.assertEqual(row["goVersion"], "go1.26.8")
        self.assertEqual(row["kernelRevision"], "ace7923618bfcac92416d8a06b207040d9b4451b")

    def test_unknown_profile_or_executor_does_not_change_selected_pins(self):
        before = poc.profile_record()
        for name, executor in (("main", "hosted"), ("original-0802", "hosted"), ("original-0804", "remote")):
            with self.subTest(name=name, executor=executor), self.assertRaises(poc.EvidenceError):
                poc.select_profile(name, executor)
            self.assertEqual(poc.profile_record(), before)

    def test_profile_cannot_change_after_local_authentication(self):
        poc.LOCAL_CONTEXT = {"execution": {"kind": "local-native-continuation"}}
        with self.assertRaises(poc.EvidenceError):
            poc.select_profile("original-0804")
        poc.LOCAL_CONTEXT = None

    def test_current_profile_requires_exact_complete_receipt_identity(self):
        row = poc.select_profile("original-0804")
        for field in ("sourceRevision", "packageRevision", "packageManifestSHA256", "binaryTag", "publishedArchives"):
            changed = copy.deepcopy(row)
            changed[field] = "wrong"
            with self.subTest(field=field), self.assertRaises(poc.EvidenceError):
                poc.validate_profile({"sourceProfile": changed})
        for missing in ({}, {"sourceProfile": None}, [], {"sourceProfile": {}}):
            with self.subTest(missing=missing), self.assertRaises(poc.EvidenceError):
                poc.validate_profile(missing)

    def test_profile_record_cannot_mutate_the_whitelist(self):
        row = poc.profile_record()
        row["publishedArchives"].clear()
        self.assertEqual(len(poc.profile_record()["publishedArchives"]), 2)

    def test_current_same_run_exact_four_inputs_pass_with_profile_retained(self):
        self.stage_inputs()
        poc.verify_inputs(self.source, self.incoming, self.output)
        row = json.loads((self.output / "verified-inputs.json").read_text())
        self.assertEqual(row["sourceProfile"], poc.profile_record())
        self.assertEqual(row["execution"], EXECUTION)
        self.assertFalse(row["publishedReleaseFallbackAllowed"])

    def test_identical_payloads_from_old_profile_cannot_enter_current_build(self):
        self.stage_inputs("original-0801")
        poc.select_profile("original-0804")
        with self.assertRaises(poc.EvidenceError):
            poc.verify_inputs(self.source, self.incoming, self.output)
        self.assertEqual(list(self.source.rglob("*")), [])

    def test_current_inputs_without_profile_do_not_fall_back_to_legacy(self):
        self.stage_inputs()
        self.alter_stage("guest", lambda row: row.pop("sourceProfile"))
        with self.assertRaises(poc.EvidenceError):
            poc.verify_inputs(self.source, self.incoming, self.output)
        self.assertEqual(list(self.source.rglob("*")), [])

    def test_selected_profile_cannot_mask_old_producer_or_other_run(self):
        self.stage_inputs()
        path = self.incoming / "guest/receipt.json"
        original = path.read_bytes()
        edits = [lambda row: row.update(sourceRevision=poc.PROFILES["original-0801"]["sourceRevision"]),
                 lambda row: row["execution"].update(GITHUB_RUN_ID="999"),
                 lambda row: row["execution"].update(GITHUB_RUN_ATTEMPT="2")]
        for edit in edits:
            path.write_bytes(original)
            self.alter_stage("guest", edit)
            with self.assertRaises(poc.EvidenceError):
                poc.verify_inputs(self.source, self.incoming, self.output)
            self.assertEqual(list(self.source.rglob("*")), [])

    def test_current_local_spec_needs_profile_and_cannot_claim_ci_execution(self):
        poc.select_profile("original-0804")
        spec = self.local_spec()
        with patch.dict(os.environ, {}, clear=True):
            poc.validate_local_spec(spec, self.source, self.output)
            old = copy.deepcopy(spec)
            old["sourceRevision"] = poc.PROFILES["original-0801"]["sourceRevision"]
            for invalid in (old, {key: value for key, value in spec.items() if key != "sourceProfile"}):
                with self.assertRaises(poc.EvidenceError):
                    poc.validate_local_spec(invalid, self.source, self.output)
        with self.assertRaisesRegex(poc.EvidenceError, "GitHub execution environment"):
            poc.validate_local_spec(spec, self.source, self.output)

    def test_local_route_selection_is_not_native_execution_or_promotion(self):
        poc.select_profile("original-0804", "local")
        row = poc.describe_profile(self.output)
        self.assertEqual(row["requestedNativeExecutor"], "local")
        self.assertEqual(row["nativeStageStatus"], "NOT_RUN")
        self.assertEqual(row["execution"], EXECUTION)
        for field in ("productAcceptance", "physicalDeviceAcceptance", "distributionAllowed"):
            self.assertIs(row[field], False)
        self.assertIsNone(poc.LOCAL_CONTEXT)
        with self.assertRaisesRegex(poc.EvidenceError, "replace"):
            poc.describe_profile(self.output)

    def test_cli_emits_only_frozen_source_to_github_output(self):
        output = self.root / "github-output"
        result = subprocess.run([sys.executable, str(HELPER), "profile", "--stage", "guest",
            "--source", str(self.source), "--output", str(self.output), "--profile", "original-0804"],
            env={**os.environ, "GITHUB_OUTPUT": str(output)}, capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(output.read_text(), "source_revision=3e36254af48c34214e739f5b5a0c09ae220a49ca\n")
        self.assertEqual(json.loads((self.output / "profile-selection.json").read_text())["nativeStageStatus"], "NOT_RUN")
        self.assertEqual(list(self.source.iterdir()), [])

    def test_legacy_native_record_cannot_mask_changed_staged_source_revision(self):
        # Default 0801 accepts pre-profile receipts, but still binds every source field.
        poc.write_json(self.output / "preflight.json", {"stage": "native", "sourceRevision": poc.SOURCE,
                       "execution": EXECUTION, "distributionAllowed": False})
        for relative in poc.OUTPUTS["native"]:
            path = self.source / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"native archive fixture only")
        inventory = self.output / "source/go-modules.json"
        poc.write_json(inventory, [{"fixture": True}])
        poc.write_json(self.output / "source/go-modules-retention.json", {
            "status": "COMPLETE", "sourceRevision": poc.SOURCE, "execution": EXECUTION,
            "retainedCount": 1, "inventory": poc.digest(inventory)})
        inputs = {}
        for relative in poc.OUTPUTS["guest"] + poc.OUTPUTS["kernel"]:
            path = self.source / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"authenticated stage payload fixture")
            inputs[relative] = poc.digest(path)
        poc.write_json(self.output / "verified-inputs.json", {
            "sourceRevision": poc.PROFILES["original-0804"]["sourceRevision"],
            "execution": EXECUTION, "inputs": inputs})
        with patch.object(poc, "record_aarchmrs", return_value={}), \
                patch.object(poc, "retain_bootstrap_tools", return_value={"status": "COMPLETE"}), \
                patch.object(poc, "assert_module_pins_unchanged"):
            with self.assertRaisesRegex(poc.EvidenceError, "authenticated stage outputs"):
                poc.record("native", self.source, self.output, "success")
        self.assertEqual(json.loads((self.output / "receipt.json").read_text())["status"], "FAILED")

    def test_every_source_workflow_helper_call_carries_the_selected_profile(self):
        workflow = (ROOT / ".github/workflows/check-runtime-dependency-updates.yml").read_text()
        owned = workflow[workflow.index("  linux-source:\n"):]
        calls = [line for line in owned.splitlines() if "swipterm-source-poc.py " in line]
        self.assertEqual(len(calls), 10)
        for call in calls:
            self.assertIn('--profile "$SWIPTERM_SOURCE_PROFILE"', call)
            self.assertIn('--native-executor "$SWIPTERM_NATIVE_EXECUTOR"', call)
        self.assertNotRegex(owned, r"ref: (main|0\.2\.)")
        self.assertEqual(owned.count("ref: ${{ steps.source-profile.outputs.source_revision }}"), 2)


if __name__ == "__main__":
    unittest.main()
