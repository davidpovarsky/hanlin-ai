"""Portable source-contract controls; no package or native producer runs here."""

from copy import deepcopy
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[3]
GUARD_PATH = ROOT / "Scripts/CI/verify_sdk_native_locked_inputs.py"


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


guard = load_module("locked_native_inputs", GUARD_PATH)
planner = load_module("original_locked_mode_planner", ROOT / "Scripts/CI/plan_affected_validation.py")


class LockedNativeInputTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="hanlin-sdk-locked-inputs-")
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.root = self.base / "source"
        self.root.mkdir()
        self.git("init", "--quiet", "--template=")
        for name in guard.native.INPUTS:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(("exact source fixture: " + name + "\n").encode())
        self.git("add", ".")
        self.commit()
        self.head = self.git("rev-parse", "HEAD").strip()
        self.name = guard.native.INPUTS[0]

    def git(self, *arguments):
        return subprocess.run(
            ["git", "-C", str(self.root), *arguments], check=True,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=10,
        ).stdout

    def commit(self):
        self.git("-c", "user.name=Hanlin portable source test", "-c",
                 "user.email=hanlin-source-test@example.invalid", "-c",
                 "commit.gpgsign=false", "commit", "--quiet", "-m", "Original input fixture")

    def json_file(self, name, content):
        path = self.base / name
        path.write_text(json.dumps(content))
        return path

    def catalog(self, snapshot):
        # Only the source/full-inventory contract is under test. Original
        # native_artifacts verify still owns the actual binary/asset checks.
        return {
            "state": "prepared", "scope": "full", "sourceCommit": self.head,
            "inputSHA256": snapshot["inputSHA256"], "missingTargets": [],
            "requiredTargets": list(guard.native.TARGETS),
            "artifacts": [{"target": name} for name in guard.native.TARGETS],
            "supportArtifacts": [{"target": name} for name in guard.native.SUPPORT_GROUPS],
        }

    def test_all_declared_materialized_inputs_bind_real_git_before_after_and_catalog(self):
        before = guard.verify(self.root, self.head)
        self.assertEqual(16, before["declaredInputCount"])
        self.assertEqual(set(guard.native.INPUTS), set(before["inputSHA256"]))
        receipt = self.json_file("before.json", before)
        catalog = self.json_file("catalog.json", self.catalog(before))
        self.assertEqual(before, guard.verify(self.root, self.head, before=receipt, catalog=catalog))

    def test_dirty_and_staged_inputs_cannot_be_accepted_as_a_new_before_state(self):
        path = self.root / self.name
        original = path.read_bytes()
        for staged in (False, True):
            with self.subTest(staged=staged):
                path.write_bytes(original + b"drift\n")
                if staged:
                    self.git("add", self.name)
                with self.assertRaises(ValueError):
                    guard.verify(self.root, self.head)
                path.write_bytes(original)
                self.git("add", self.name)

    def test_sparse_missing_materialization_is_rejected_even_when_git_input_exists(self):
        self.git("update-index", "--skip-worktree", self.name)
        (self.root / self.name).unlink()
        _, pinned = guard.native.pinned_files(self.root, guard.native.INPUTS, self.head)
        self.assertEqual(set(guard.native.INPUTS), set(pinned))
        with self.assertRaisesRegex(ValueError, "not materialized"):
            guard.verify(self.root, self.head)

    def test_commit_missing_a_declared_input_and_changed_head_are_rejected(self):
        self.git("rm", "--quiet", self.name)
        self.commit()
        new_head = self.git("rev-parse", "HEAD").strip()
        with self.assertRaisesRegex(ValueError, "revision changed"):
            guard.verify(self.root, self.head)
        with self.assertRaisesRegex(ValueError, "every declared"):
            guard.verify(self.root, new_head)

    def test_a_symlink_cannot_replace_an_identical_input(self):
        path = self.root / self.name
        copy = self.root / "same-input-bytes"
        copy.write_bytes(path.read_bytes())
        path.unlink()
        path.symlink_to(copy)
        with self.assertRaises(ValueError):
            guard.verify(self.root, self.head)

    def test_stale_or_loosely_typed_before_receipt_is_rejected(self):
        original = guard.verify(self.root, self.head)
        for field, value in (("sourceCommit", "f" * 40), ("schemaVersion", True),
                             ("declaredInputCount", 16.0), ("inputSHA256", {})):
            with self.subTest(field=field):
                altered = deepcopy(original)
                altered[field] = value
                with self.assertRaisesRegex(ValueError, "original locked input receipt"):
                    guard.verify(self.root, self.head, before=self.json_file("before.json", altered))

    def test_catalog_source_inputs_and_complete_original_target_sets_are_required(self):
        snapshot = guard.verify(self.root, self.head)
        original = self.catalog(snapshot)
        for field, value in (("sourceCommit", "f" * 40), ("inputSHA256", {}),
                             ("state", "published"), ("scope", "selected-targets"),
                             ("missingTargets", ["NodeMobile"]), ("requiredTargets", []),
                             ("artifacts", original["artifacts"][:-1]),
                             ("supportArtifacts", original["supportArtifacts"] + original["supportArtifacts"][:1])):
            with self.subTest(field=field):
                altered = deepcopy(original)
                altered[field] = value
                with self.assertRaises(ValueError):
                    guard.verify(self.root, self.head, catalog=self.json_file("catalog.json", altered))

    def test_cli_creates_once_and_preserves_failure_without_a_success_receipt(self):
        output = self.base / "actual-cli.json"
        argv = [sys.executable, "-B", str(GUARD_PATH), "--root", str(self.root),
                "--expected-head", self.head, "--output", str(output)]
        first = subprocess.run(argv, capture_output=True, timeout=20)
        self.assertEqual(0, first.returncode, first.stderr.decode())
        first_bytes = output.read_bytes()
        second = subprocess.run(argv, capture_output=True, timeout=20)
        self.assertNotEqual(0, second.returncode)
        self.assertEqual(first_bytes, output.read_bytes())
        (self.root / self.name).write_text("modified input")
        failed_output = self.base / "must-not-exist.json"
        failed = subprocess.run(argv[:-1] + [str(failed_output)], capture_output=True, timeout=20)
        self.assertNotEqual(0, failed.returncode)
        self.assertFalse(failed_output.exists())


class LockedNativeWorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.workflow = yaml.safe_load((ROOT / ".github/workflows/build-ios26-unsigned-ipa.yml").read_text())
        cls.mapping = json.loads((ROOT / "Scripts/CI/affected-validation-map.json").read_text())
        on = cls.workflow.get("on", cls.workflow.get(True))
        cls.inputs = {name: entry.get("default") for name, entry in on["workflow_dispatch"]["inputs"].items()}
        cls.head = "a" * 40
        cls.inputs.update(target_validation_group=guard.MODE, compare_base_sha=cls.head, runtime_publish_release=False)

    def test_existing_twenty_five_inputs_and_original_device_prerequisites_are_used(self):
        self.assertEqual(25, len(self.inputs))
        guard.verify_dispatch(self.inputs, self.head)
        plan = planner.plan_affected_validation(
            mapping_config=self.mapping, changed_files=[], base_sha=self.head, head_sha=self.head,
            event_name="workflow_dispatch", target_group=guard.MODE,
        )
        self.assertEqual({guard.MODE, "device_build", "nativescript_dependencies"}, set(plan.selected_groups))
        for name in ("run_device_build", "run_nativescript_dependencies"):
            self.assertIs(True, plan.step_outputs[name])
        for name in ("run_full_validation", "run_phase1", "run_runtimecore_bundle", "run_simulator_job", "run_ipa_packaging"):
            self.assertIs(False, plan.step_outputs[name])

    def test_conflicting_comparison_validation_release_and_selector_requests_fail(self):
        for field, value in (("compare_base_sha", "b" * 40), ("full_validation", True),
                             ("runtime_publish_release", True), ("testflight_upload", True),
                             ("simulator_e2e_only", True), ("full_validation", "false"),
                             ("exact_test_selector", "OtherSuite/testCase"), ("scripting_package_test_filter", "OtherTests")):
            with self.subTest(field=field, value=value):
                inputs = dict(self.inputs)
                inputs[field] = value
                with self.assertRaises(ValueError):
                    guard.verify_dispatch(inputs, self.head)

    def test_locked_mode_prepares_original_fixtures_and_keeps_default_updater_order(self):
        steps = self.workflow["jobs"]["build-ios26-unsigned-ipa"]["steps"]
        locked = next(step for step in steps if step["name"] == "Prepare original Widget fixtures from locked SDK inputs")
        default = next(step for step in steps if step["name"] == "Resolve current original MiniApp sources and exact build graph")
        self.assertIn("== 'sdk_native_locked_inputs'", locked["if"])
        self.assertIn("!= 'sdk_native_locked_inputs'", default["if"])
        self.assertNotIn("resolve-upstreams.mjs", locked["run"])
        self.assertIn("node Scripts/Widgets/build-sample-packages.mjs", locked["run"])
        self.assertLess(locked["run"].index("verify_sdk_native_locked_inputs.py"), locked["run"].index("node Scripts/Widgets/build-sample-packages.mjs"))
        lines = default["run"].splitlines()
        resolver = next(i for i, line in enumerate(lines) if line.startswith("node Scripts/MiniApps/resolve-upstreams.mjs --apply"))
        self.assertEqual("node Scripts/Widgets/build-sample-packages.mjs", lines[resolver + 1])
        upload = steps[steps.index(default) + 1]
        self.assertEqual("always()", upload["if"])
        self.assertIn("miniapp-upstream-*", upload["with"]["path"])
        simulator = self.workflow["jobs"]["full-app-simulator-smoke"]["steps"]
        updater = next(step for step in simulator if step.get("name") == default["name"])
        self.assertNotIn("sdk_native_locked_inputs", updater.get("if", ""))
        self.assertEqual(default["run"], updater["run"])

    def test_device_job_preserves_the_original_two_hour_export_budget(self):
        # e09babf7 raised only this outer job budget after the complete producer
        # exhausted one hour; the export and validation guards stay independent.
        device = self.workflow["jobs"]["build-ios26-unsigned-ipa"]
        self.assertEqual("xcode-27", device["runs-on"])
        self.assertEqual(120, device["timeout-minutes"])

    def test_planning_guard_precedes_planner_and_full_export_is_guarded_both_sides(self):
        planning = self.workflow["jobs"]["plan-affected-validation"]["steps"]
        check = next(step for step in planning if step.get("name") == "Validate locked SDK producer selection")
        original = next(step for step in planning if step.get("id") == "plan")
        self.assertLess(planning.index(check), planning.index(original))
        self.assertIn("--check-dispatch", check["run"])
        self.assertIn("toJSON(inputs)", check["env"]["HANLIN_SDK_WORKFLOW_INPUTS"])
        device = self.workflow["jobs"]["build-ios26-unsigned-ipa"]
        export = next(step for step in device["steps"] if step.get("id") == "sdk-native-export")["run"]
        first = export.index("verify_sdk_native_locked_inputs.py")
        last = export.rindex("verify_sdk_native_locked_inputs.py")
        self.assertLess(first, export.index("native_artifacts.py export"))
        self.assertGreater(last, export.index("native_artifacts.py verify"))
        self.assertIn("--catalog build/hanlin-sdk-native-prepared/native-artifacts.json", export[last:])
        self.assertEqual(2, export.count('--before "$LOG_DIR/miniapp-upstream-locked-before.json"'))
        self.assertIn("sdk_native_locked_inputs' && 'device_build'", self.workflow["concurrency"]["group"])
        self.assertIn("!= 'sdk_native_locked_inputs'", self.workflow["concurrency"]["cancel-in-progress"])


if __name__ == "__main__":
    unittest.main()
