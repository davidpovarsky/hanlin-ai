"""Original UI runner boundaries; these are Python controls, not native UI proof."""
from __future__ import annotations

import copy
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
from types import SimpleNamespace

import execution
import gate
import run_app


class ProductionConfigurationTests(unittest.TestCase):
    def setUp(self):
        self.policy = {"app_bundle_id": "com.itorah.chavrusachat", "project": "AI_HLY.xcodeproj",
                       "scheme": "HanlinSimulatorAcceptance", "configuration": "Release"}
        self.records = [{"buildSettings": {
            "TARGET_NAME": "HanlinApp", "PRODUCT_BUNDLE_IDENTIFIER": "com.itorah.chavrusachat",
            "CONFIGURATION": "Release", "CURRENT_PROJECT_VERSION": "149202", "ENABLE_TESTABILITY": "NO",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "HANLIN_ENABLE_A2UI HANLIN_ENABLE_SKILL_STORE",
            "OTHER_SWIFT_FLAGS": "$(inherited)", "CODE_SIGNING_ALLOWED": "NO", "ARCHS": "arm64",
            "SWIFT_ENABLE_EXPLICIT_MODULES": "NO"}}]

    def test_accepts_original_production_mode_and_rejects_test_host_or_wrong_build(self):
        run_app.verify_production_settings(self.records, self.policy, "149202")
        invalid = [("ENABLE_TESTABILITY", "YES"), ("CURRENT_PROJECT_VERSION", "1"),
                   ("CONFIGURATION", "Debug"), ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "HANLIN_TESTING"),
                   ("OTHER_SWIFT_FLAGS", "-D HANLIN_TESTING"), ("SWIFT_ENABLE_EXPLICIT_MODULES", "YES")]
        for key, value in invalid:
            with self.subTest(setting=key):
                changed = copy.deepcopy(self.records)
                changed[0]["buildSettings"][key] = value
                with self.assertRaises(gate.GateError):
                    run_app.verify_production_settings(changed, self.policy, "149202")

    def test_uses_actual_importer_recipe_without_unit_testability(self):
        repo = Path(__file__).resolve().parents[3]
        settings = run_app.production_import_settings(repo)
        self.assertEqual(len(settings), 8)
        self.assertFalse(any(s.startswith("ENABLE_TESTABILITY=") for s in settings))
        self.assertTrue(any(s.startswith("OTHER_SWIFT_FLAGS=") for s in settings))
        self.assertTrue(any(s.startswith("FRAMEWORK_SEARCH_PATHS=") for s in settings))

    def test_managed_wrapper_exclusively_injects_cache_paths(self):
        repo = Path(__file__).resolve().parents[3]
        args = run_app.build_arguments(repo, self.policy, "149202", None)
        for flag in ("-derivedDataPath", "-clonedSourcePackagesDirPath", "-packageCachePath"):
            self.assertNotIn(flag, args)
        self.assertEqual(args[args.index("-scheme") + 1], "HanlinSimulatorAcceptance")


class ManagedAdmissionTests(unittest.TestCase):
    def plan(self, repo):
        return {"workspace": str(repo), "workspace_lock_key": "fixture.workspace.lock", "project": "hanlin-ai",
                "profile": "production-ui-fixture", "job_key": "fixture-job", "package_key": "fixture-package",
                "derived": "/managed/derived/fixture", "sources": "/managed/sources/fixture",
                "packages": "/managed/packages/fixture"}

    def test_exact_prefix_retains_original_settings_and_rejects_another_plan(self):
        plan = self.plan(Path("/original/repo"))
        original = '[{"buildSettings":{"TARGET_NAME":"HanlinApp"}}]\n'
        stdout = json.dumps({"managed_build": plan, "available_bytes": 123456}) + "\n" + original
        self.assertEqual(run_app.original_output_from_managed(stdout, plan), original)
        changed = dict(plan, job_key="different-job")
        with self.assertRaises(gate.GateError):
            run_app.original_output_from_managed(stdout, changed)
        with self.assertRaises((gate.GateError, ValueError)):
            run_app.original_output_from_managed(original, plan)

    def test_admission_rejects_other_workspace_and_explicit_cache_injection(self):
        with tempfile.TemporaryDirectory() as temp:
            repo = Path(temp)
            options = SimpleNamespace(managed_storage=Path(__file__), managed_profile="production-ui-fixture",
                                      managed_need_gib=1.0, managed_margin_gib=1.0,
                                      derived_data=None, cloned_source_packages=None, package_cache=None)
            foreign = self.plan(Path("/foreign/repo"))
            completed = subprocess.CompletedProcess([], 0, json.dumps(foreign), "")
            with mock.patch.object(run_app, "captured", return_value=(completed, {"unit_control": True})):
                with self.assertRaises(gate.GateError):
                    run_app.managed_execution(options, repo, repo)
            options.derived_data = repo / "bypass"
            with mock.patch.object(run_app, "captured") as capture:
                with self.assertRaises(gate.GateError):
                    run_app.managed_execution(options, repo, repo)
                capture.assert_not_called()


class PreparedIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        paths = ["Package.swift", "docs/agent-sdk/unified-package-manifest.json", "RuntimeDependencies.lock.json",
                 "AI_HLY/RuntimeHostResources.zip", "AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json",
                 "build/nativescript-metadata-tool/provenance.json", "Feature.swift"]
        for name in paths:
            p = self.root / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text("unit-control-fixture\n")
        (self.root / ".gitignore").write_text("Config.xcconfig\n")
        (self.root / "Config.xcconfig").write_text("LOCAL_TEST_VALUE = private-placeholder\n")
        self.git("init", "--quiet")
        self.git("add", ".")
        self.git("-c", "user.name=Unit Control", "-c", "user.email=unit-control@example.invalid", "commit", "--quiet", "-m", "Fixture")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.root), *args], check=True, capture_output=True)

    def test_rejects_staged_implementation_change(self):
        (self.root / "Feature.swift").write_text("changed fixture\n")
        self.git("add", "Feature.swift")
        with self.assertRaises(gate.GateError):
            run_app.snapshot(self.root)

    def test_graph_receipt_and_private_config_are_bound_as_hashes(self):
        first = run_app.snapshot(self.root)
        for name in ("Package.swift", "docs/agent-sdk/unified-package-manifest.json", "Config.xcconfig"):
            self.assertIn(name, first["prepared_sha256"])
        self.assertNotIn("private-placeholder", json.dumps(first))
        (self.root / "Config.xcconfig").write_text("LOCAL_TEST_VALUE = changed-placeholder\n")
        self.assertNotEqual(first, run_app.snapshot(self.root))
        (self.root / "docs/agent-sdk/unified-package-manifest.json").write_text("changed receipt\n")
        self.assertNotEqual(first["prepared_sha256"]["docs/agent-sdk/unified-package-manifest.json"],
                            run_app.snapshot(self.root)["prepared_sha256"]["docs/agent-sdk/unified-package-manifest.json"])


class OwnedExecutionTests(unittest.TestCase):
    def test_captured_timeout_retains_partial_output_and_never_reports_success(self):
        with mock.patch.object(execution, "deadline", return_value=1):
            result, record = execution.captured([sys.executable, "-c",
                                                "import time; print('partial diagnostic',flush=True); time.sleep(60)"])
        self.assertEqual(result.returncode, 124)
        self.assertIn("partial diagnostic", result.stdout)
        self.assertTrue(record["timed_out"])
        self.assertNotEqual(record["process_exit_code"], 0)

    def test_original_deadlines_remain_unchanged(self):
        self.assertEqual(execution.deadline(["xcodebuild", "build-for-testing"]), 1800)
        self.assertEqual(execution.deadline(["xcodebuild", "test-without-building"]), 900)
        self.assertEqual(execution.deadline(["xcrun", "simctl", "boot"]), 120)

    def test_refuses_foreign_process_group(self):
        process = mock.Mock(pid=43210)
        process.poll.return_value = None
        with mock.patch.object(execution.os, "getpgid", return_value=12345), mock.patch.object(execution.os, "killpg") as kill:
            with self.assertRaises(RuntimeError):
                execution.signal_owned_group(process, signal.SIGTERM)
            kill.assert_not_called()

    def test_timeout_stops_real_owned_parent_and_child_without_claiming_pass(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            child_file = root / "child.pid"
            program = ("import pathlib,subprocess,sys,time; "
                       "p=subprocess.Popen([sys.executable,'-c','import time; time.sleep(60)']); "
                       "pathlib.Path(sys.argv[1]).write_text(str(p.pid)); time.sleep(60)")
            log = root / "process.log"
            with mock.patch.object(execution, "deadline", return_value=1):
                status = execution.logged([sys.executable, "-c", program, str(child_file)], log)
            record = json.loads(log.with_suffix(".log.process.json").read_text())
            self.assertEqual(status, 124)
            self.assertTrue(record["timed_out"])
            self.assertNotEqual(record["process_exit_code"], 0)
            self.assertIn("no successful execution is inferred", log.read_text())
            self.assertTrue(child_file.is_file(), "Control child must actually have started")
            child = int(child_file.read_text())
            observed = subprocess.run(["ps", "-o", "stat=", "-p", str(child)], capture_output=True, text=True)
            self.assertTrue(not observed.stdout.strip() or observed.stdout.strip().startswith("Z"),
                            "Owned child remained alive after the original command deadline")


class RecordingBoundaryTests(unittest.TestCase):
    def test_missing_or_invalid_recording_is_not_capture_proof(self):
        for data in (None, b"not an actual mp4"):
            with self.subTest(data=data), tempfile.TemporaryDirectory() as temp:
                record = execution.Recording("owned-unit-control", Path(temp))
                record.process = object()
                record.stream = record.log.open("wb")
                if data is not None:
                    record.output.write_bytes(data)
                with mock.patch.object(execution, "finish_owned", return_value={"exit_code": 0, "forced_kill": False}):
                    with self.assertRaises(RuntimeError):
                        record.finish()
                receipt = json.loads(record.receipt.read_text())
                self.assertEqual(receipt["status"], "FAILED_RECORDING")
                self.assertEqual(receipt["visual_review"], "NOT_REVIEWED")

    def test_existing_recording_custody_is_never_overwritten(self):
        with tempfile.TemporaryDirectory() as temp:
            record = execution.Recording("owned-unit-control", Path(temp))
            original = b"existing-evidence-do-not-replace"
            record.output.write_bytes(original)
            with self.assertRaises(RuntimeError):
                record.start()
            self.assertEqual(record.output.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
