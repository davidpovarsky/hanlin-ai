"""Synthetic orchestration/integrity tests only; never native UI evidence."""
from __future__ import annotations
from contextlib import ExitStack, redirect_stdout
import copy
import io
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock
import gate
import run_app


class BoundedCohortTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-synthetic-cohorts-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.repo = self.root / "repo"
        self.repo.mkdir()
        policy_path = self.repo / "Scripts/CI/SimulatorAcceptance/contract.json"
        policy_path.parent.mkdir(parents=True)
        shutil.copyfile(gate.POLICY_PATH, policy_path)
        self.policy = gate.read(policy_path)
        cases = []
        for index in range(10):
            cases.append({"selector": f"AI_HLYUITests/SyntheticControl/testCase{index}",
                          "device_families": ["iPad"] if index == 9 else ["iPhone", "iPad"],
                          "locales": ["en"] if index in (7, 8) else ["en", "he"],
                          "coverage_tags": self.policy["required_coverage_tags"],
                          "fixture_paths": []})
        gate.write(self.repo / self.policy["coverage_file"], {"schema_version": 1, "cases": cases})
        source = self.repo / "AI_HLYUITests/SyntheticControl.swift"
        source.parent.mkdir()
        source.write_text("import XCTest\nfinal class SyntheticControl: XCTestCase {\n" +
                          "\n".join(f"func testCase{i}() {{}}" for i in range(10)) + "\n}\n")
        for args in (["init", "-q"], ["add", "."],
                     ["-c", "user.name=SyntheticTest", "-c", "user.email=synthetic@example.invalid",
                      "commit", "-qm", "synthetic controller fixture only"]):
            subprocess.run(["git", "-C", str(self.repo), *args], check=True, capture_output=True)
        self.plan = gate.prepare(self.repo, "123", policy_path)
        self.evidence = self.root / "proof"
        gate.write(self.evidence / "plan.json", self.plan)
        for relative in self.plan["inputs_sha256"]:
            target = self.evidence / "inputs" / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(self.repo / relative, target)
        gate.write(self.repo / "AI_HLY.xcodeproj/project.xcworkspace/Package.resolved", {"synthetic": True})
        self.derived = self.root / "derived"
        self.app = self.derived / "Build/Products/Release-iphonesimulator/AI_Hanlin.app"
        self.app.mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps(
            {"CFBundleIdentifier": self.policy["app_bundle_id"], "CFBundleVersion": "123"}))
        (self.app / "synthetic-binary").write_bytes(b"SYNTHETIC_NOT_AN_EXECUTABLE")
        self.inputs = {"source_sha": self.plan["candidate_source_sha"],
                       "source_tree": self.plan["candidate_tree"],
                       "prepared_sha256": {"synthetic-resource": "a" * 64}}
        self.runtime = "com.apple.CoreSimulator.SimRuntime.iOS-27-0"
        self.alternate_runtime = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
        self.alternate_families = ("iPhone", "iPad", "iPadMini")
        self.created_device_types = []
        self.xcode = "Xcode 27.2\nBuild version SYNTHETIC"
        self.events = []
        self.failed = False
        self.pretest_abort = False
        self.freshness_error = None
        self.next_device = 0
        self.verifications = 0

    def receipt(self, code=0):
        return {"owned_process_group": 900001, "process_exit_code": code,
                "timed_out": False, "finished_utc": "SYNTHETIC_COMPLETION",
                "termination": {"owned_process_group": 900001, "exit_code": code,
                                "owned_process_group_empty": True,
                                "owned_group_status": "CONFIRMED_EMPTY", "forced_kill": False}}

    def command(self, argv, **kwargs):
        if argv == ["xcodebuild", "-version"]: return self.xcode
        if argv == ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"]: return "27.2"
        if argv == ["xcrun", "swift", "--version"]: return "SYNTHETIC SWIFT"
        if argv == ["sw_vers"]: return "SYNTHETIC MACOS"
        if argv == ["xcrun", "simctl", "list", "-j"]:
            return json.dumps({"runtimes": [
                {"identifier": self.runtime, "version": "27.0", "isAvailable": True},
                {"identifier": self.alternate_runtime, "version": "27.2", "isAvailable": True,
                 "supportedDeviceTypes": [{"identifier": family} for family in self.alternate_families]}],
                "devicetypes": [{"name": "iPhone Synthetic", "identifier": "iPhone"},
                                {"name": "iPad Synthetic", "identifier": "iPad"},
                                {"name": "iPad Mini Synthetic", "identifier": "iPadMini"}],
                "devices": {
                    self.runtime: [
                        {"name": "iPad Synthetic", "deviceTypeIdentifier": "iPad", "isAvailable": True,
                         "udid": "00000000-0000-4000-8000-500000000001"}],
                    self.alternate_runtime: [
                        {"name": "iPad Mini Synthetic", "deviceTypeIdentifier": "iPadMini", "isAvailable": True,
                         "udid": "00000000-0000-4000-8000-500000000002"}]
                }})
        if argv[:3] == ["xcrun", "simctl", "create"]:
            self.created_device_types.append(tuple(argv[-2:]))
            self.next_device += 1
            return f"00000000-0000-4000-8000-{self.next_device:012d}"
        self.fail("Unexpected external command: " + repr(argv))

    def capture_settings(self, common, evidence, *args):
        gate.write(evidence / "effective-settings.json", {"synthetic": True})
        gate.write(evidence / "effective-settings.process.json", self.receipt())
        (evidence / "effective-settings.stderr").write_text("")

    def logged(self, argv, path, env=None):
        self.events.append(list(argv))
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("SYNTHETIC CONTROLLER FIXTURE ONLY\n")
        code = 65 if "test-without-building" in argv and (self.failed or self.pretest_abort) else 0
        gate.write(path.with_suffix(path.suffix + ".process.json"), self.receipt(code))
        if "build-for-testing" in argv or "test-without-building" in argv:
            result = Path(argv[argv.index("-resultBundlePath") + 1])
            result.mkdir()
            (result / "Info.plist").write_bytes(b"SYNTHETIC XCRESULT PLACEHOLDER")
        if argv[:4] == ["xcrun", "xcresulttool", "export", "attachments"]:
            folder = Path(argv[argv.index("--output-path") + 1])
            folder.mkdir()
            if self.pretest_abort:
                gate.write(folder / "manifest.json", [])
                return code
            variant = next(v for v in self.plan["variants"] if v["id"] == folder.parent.name)
            (folder / "synthetic.png").write_bytes(b"\x89PNG\r\n\x1a\nSYNTHETIC")
            gate.write(folder / "manifest.json",
                       [{"testIdentifier": selector.split("/", 1)[1] + "()",
                         "attachments": [{"exportedFileName": "synthetic.png",
                                          "deviceId": gate.read(folder.parent / "context.json")["device_udid"]}]}
                        for selector in variant["selectors"]])
        return code

    def export(self, argv, **kwargs):
        self.assertEqual(argv[:4], ["xcrun", "xcresulttool", "get", "test-results"])
        folder = Path(argv[argv.index("--path") + 1]).parent
        variant = next(v for v in self.plan["variants"] if v["id"] == folder.name)
        context = gate.read(folder / "context.json")
        version = "27.2" if context["runtime_identifier"] == self.alternate_runtime else "27.0"
        if self.pretest_abort:
            nodes = [{"nodeType": "Test Suite", "name": "System Failures", "result": "Failed", "children": [
                {"nodeType": "Test Case", "nodeIdentifier": "AI_HLYUITests-Runner (123) encountered an error",
                 "result": "Failed", "children": [
                     {"nodeType": "Failure Message", "name": "Test crashed with signal abrt while preparing to run tests."}]}]}]
        else:
            nodes = [{"nodeType": "Test Case", "nodeIdentifier": selector.split("/", 1)[1],
                      "result": "Failed" if self.failed and i == 0 else "Passed"}
                     for i, selector in enumerate(variant["selectors"])]
        json.dump({"devices": [{"osVersion": version, "modelName": variant["family"] + " Synthetic",
                               "deviceId": context["device_udid"]}], "testNodes": nodes}, kwargs["stdout"])
        return subprocess.CompletedProcess(argv, 0)

    def recording(self, device, folder):
        case = self
        class SyntheticRecording:
            def start(self):
                pass
            def finish(self):
                video = folder / "screen-recording.mp4"
                video.write_bytes(b"\x00\x00\x00\x18ftypSYNTHETIC_VIDEO_NOT_NATIVE")
                record = case.receipt()
                record.update(status="CAPTURED_REQUIRES_VISUAL_REVIEW", device_udid=device,
                              bytes=video.stat().st_size, sha256=gate.digest(video.read_bytes()))
                gate.write(folder / "screen-recording.json", record)
        return SyntheticRecording()

    def invoke(self, *, resume=False, limit=1, closed_parent=True, runtime=None):
        original_verify = gate.verify
        def verify(*args):
            self.verifications += 1
            return original_verify(*args)
        with ExitStack() as stack, redirect_stdout(io.StringIO()):
            stack.enter_context(mock.patch.dict(os.environ,
                UI_ACCEPTANCE_EVIDENCE=str(self.evidence), BUILD_NUMBER="123"))
            stack.enter_context(mock.patch.object(run_app.Path, "cwd", return_value=self.repo))
            stack.enter_context(mock.patch.object(gate, "git", return_value=self.plan["candidate_source_sha"]))
            stack.enter_context(mock.patch.object(run_app.platform, "system", return_value="Darwin"))
            stack.enter_context(mock.patch.object(run_app, "command", side_effect=self.command))
            stack.enter_context(mock.patch.object(run_app, "managed_execution", return_value=([], None)))
            stack.enter_context(mock.patch.object(run_app, "build_arguments", return_value=["-configuration", "Release"]))
            stack.enter_context(mock.patch.object(run_app, "snapshot", side_effect=lambda _: copy.deepcopy(self.inputs)))
            stack.enter_context(mock.patch.object(run_app, "capture_settings", side_effect=self.capture_settings))
            stack.enter_context(mock.patch.object(run_app, "logged", side_effect=self.logged))
            stack.enter_context(mock.patch.object(run_app, "require_fresh_app_container",
                                                  side_effect=self.freshness_error))
            stack.enter_context(mock.patch.object(run_app, "Recording", side_effect=self.recording))
            stack.enter_context(mock.patch.object(run_app.subprocess, "run", side_effect=self.export))
            stack.enter_context(mock.patch.object(gate, "verify", side_effect=verify))
            if closed_parent:
                stack.enter_context(mock.patch.object(run_app.os, "kill", side_effect=ProcessLookupError))
            args = ["--derived-data", str(self.derived), "--fail-fast-cohorts",
                    "--cohorts-per-invocation", str(limit)]
            if resume: args.append("--resume-cohorts")
            if runtime is not None:
                args.extend(["--simulator-runtime", runtime])
            return run_app.main(args)

    def first_boundary(self):
        self.assertEqual(self.invoke(), 2)
        return self.evidence / "bounded-cohorts/invocation-0001/closed-boundary.json"

    def test_four_finite_invocations_build_once_and_require_original_all34_gate(self):
        self.first_boundary()
        summary = gate.read(self.evidence / "summary.json")
        self.assertEqual(summary["status"], "BLOCKED")
        self.assertEqual(summary["counts"]["EXECUTED_PASS"], 9)
        self.assertEqual(summary["counts"]["NOT_RUN"], 25)
        original = (self.evidence / "iPhone-en/test.log").read_bytes()
        self.assertEqual(self.verifications, 0)
        for expected in (2, 2, None):
            self.assertEqual(self.invoke(resume=True), expected)
        self.assertEqual(self.verifications, 1)
        self.assertEqual(gate.read(self.evidence / "summary.json")["counts"]["EXECUTED_PASS"], 34)
        self.assertEqual(sum("build-for-testing" in args for args in self.events), 1)
        tests = [args for args in self.events if "test-without-building" in args]
        self.assertEqual(len(tests), 4)
        for args, variant in zip(tests, self.plan["variants"]):
            self.assertEqual([arg for arg in args if arg.startswith("-only-testing:")],
                             ["-only-testing:" + s for s in variant["selectors"]])
        self.assertEqual((self.evidence / "iPhone-en/test.log").read_bytes(), original)

    def test_failed_cohort_has_no_boundary_and_cannot_be_resumed(self):
        self.failed = True
        with self.assertRaises(gate.GateError): self.invoke()
        self.assertFalse((self.evidence / "bounded-cohorts/invocation-0001/closed-boundary.json").exists())
        with self.assertRaisesRegex(gate.GateError, "active, failed or incomplete"):
            self.invoke(resume=True)
        self.assertEqual(sum("test-without-building" in args for args in self.events), 1)

    def test_explicit_runtime_creates_fresh_devices_and_is_retained_across_resume(self):
        self.assertEqual(self.invoke(runtime=self.alternate_runtime), 2)
        inputs = gate.read(self.evidence / "execution-inputs.json")
        self.assertEqual(inputs["simulator_runtime"], self.alternate_runtime)
        self.assertEqual(inputs["simulator_device_types"]["iPad"], "iPad")
        self.assertEqual(self.invoke(resume=True), 2)
        self.assertEqual(self.created_device_types,
                         [("iPhone", self.alternate_runtime), ("iPhone", self.alternate_runtime)])
        for cohort in ("iPhone-en", "iPhone-he"):
            folder = self.evidence / cohort
            self.assertEqual(gate.read(folder / "context.json")["runtime_identifier"], self.alternate_runtime)
            self.assertTrue(gate.read(folder / "device-creation.json")["created_by_this_run"])

    def test_explicit_runtime_cannot_switch_a_resumed_run(self):
        self.first_boundary()
        with self.assertRaisesRegex(gate.GateError, "Original simulator runtime changed"):
            self.invoke(resume=True, runtime=self.alternate_runtime)
        self.assertEqual(self.created_device_types, [("iPhone", self.runtime)])

    def test_missing_or_incompatible_runtime_fails_before_build_or_device_creation(self):
        inventory = json.loads(self.command(["xcrun", "simctl", "list", "-j"]))
        with self.assertRaisesRegex(gate.GateError, "No available iOS 27 simulator runtime"):
            run_app.simulator_runtime(inventory, 27, requested="")
        with self.assertRaisesRegex(gate.GateError, "No available iOS 27 simulator runtime"):
            self.invoke(runtime="com.apple.CoreSimulator.SimRuntime.iOS-28-0")
        self.assertFalse(self.events)
        self.assertFalse(self.created_device_types)

    def test_single_family_runtime_cannot_start_a_full_coverage_run(self):
        self.alternate_families = ("iPhone",)
        with self.assertRaisesRegex(gate.GateError, "cannot run the required iPad cohort"):
            self.invoke(runtime=self.alternate_runtime)
        self.assertFalse(self.events)
        self.assertFalse(self.created_device_types)

    def test_catalog_failure_shuts_down_the_owned_device_without_starting_xctest(self):
        self.freshness_error = gate.GateError("LaunchServices did not return its application catalog")
        with self.assertRaisesRegex(gate.GateError, "LaunchServices"):
            self.invoke()

        folder = self.evidence / "iPhone-en"
        context = gate.read(folder / "context.json")
        self.assertIsNone(context["xcodebuild_exit_code"])
        self.assertIn(["xcrun", "simctl", "shutdown", context["device_udid"]], self.events)
        self.assertFalse(any("test-without-building" in command for command in self.events))
        self.assertFalse((folder / "Tests.xcresult").exists())
        self.assertEqual(gate.read(self.evidence / "summary.json")["counts"]["EXECUTED_PASS"], 0)

    def test_recovery_keeps_existing_pretest_abort_evidence_untouched(self):
        self.pretest_abort = True
        with self.assertRaises(gate.GateError):
            self.invoke()
        self.assertEqual(gate.read(self.evidence / "summary.json")["counts"]["EXECUTED_PASS"], 0)
        before = {str(path): path.read_bytes() for path in self.evidence.rglob("*") if path.is_file()}
        with self.assertRaisesRegex(gate.GateError, "new evidence directory"):
            self.invoke(runtime=self.alternate_runtime)
        self.assertEqual(before, {str(path): path.read_bytes() for path in self.evidence.rglob("*") if path.is_file()})
        self.assertEqual(self.created_device_types, [("iPhone", self.runtime)])

    def test_changed_product_bytes_reject_continuation_before_another_test(self):
        self.first_boundary()
        (self.app / "synthetic-binary").write_bytes(b"CHANGED")
        with self.assertRaisesRegex(gate.GateError, "products changed"): self.invoke(resume=True)
        self.assertEqual(sum("test-without-building" in args for args in self.events), 1)

    def test_changed_prepared_inputs_reject_continuation(self):
        self.first_boundary()
        self.inputs["prepared_sha256"]["synthetic-resource"] = "b" * 64
        with self.assertRaisesRegex(gate.GateError, "prepared inputs"): self.invoke(resume=True)

    def test_changed_toolchain_rejects_continuation(self):
        self.first_boundary()
        self.xcode = "Xcode 27.1\nSYNTHETIC"
        with self.assertRaisesRegex(gate.GateError, "toolchain"): self.invoke(resume=True)

    def test_changed_raw_screenshot_rejects_even_if_case_still_reports_pass(self):
        self.first_boundary()
        image = self.evidence / "iPhone-en/screenshots/synthetic.png"
        image.write_bytes(image.read_bytes() + b"CHANGED")
        with self.assertRaisesRegex(gate.GateError, "raw UI evidence changed"): self.invoke(resume=True)

    def test_changed_ledger_cannot_skip_a_required_cohort(self):
        self.first_boundary()
        ledger = gate.read(self.evidence / "cohort-execution.json")
        ledger["variants"][1]["status"] = "EXECUTED_PASS"
        gate.write(self.evidence / "cohort-execution.json", ledger)
        with self.assertRaisesRegex(gate.GateError, "ledger changed"): self.invoke(resume=True)

    def test_active_previous_runner_cannot_be_resumed(self):
        self.first_boundary()
        with self.assertRaisesRegex(gate.GateError, "still live"): self.invoke(resume=True, closed_parent=False)

    def test_incomplete_next_invocation_cannot_be_restarted_or_overwritten(self):
        self.first_boundary()
        pending = self.evidence / "bounded-cohorts/invocation-0002"
        pending.mkdir()
        (pending / "retained-failure").write_text("PRESERVE")
        with self.assertRaisesRegex(gate.GateError, "active, failed or incomplete"): self.invoke(resume=True)
        self.assertEqual((pending / "retained-failure").read_text(), "PRESERVE")

    def test_changed_process_closure_cannot_continue(self):
        self.first_boundary()
        path = self.evidence / "iPhone-en/shutdown.log.process.json"
        receipt = gate.read(path)
        receipt["termination"]["owned_process_group_empty"] = False
        gate.write(path, receipt)
        with self.assertRaisesRegex(gate.GateError, "unresolved closure"): self.invoke(resume=True)

    def test_changed_raw_result_cannot_be_rescued_by_pass_ledger(self):
        self.first_boundary()
        path = self.evidence / "iPhone-en/tests.json"
        raw = gate.read(path)
        raw["testNodes"][0]["result"] = "Skipped"
        gate.write(path, raw)
        with self.assertRaisesRegex(gate.GateError, "original gate"): self.invoke(resume=True)

    def test_file_manifest_rejects_external_links_and_tracks_executable_mode(self):
        baseline = run_app.file_manifest(self.app)
        binary = self.app / "synthetic-binary"
        binary.chmod(0o755)
        self.assertNotEqual(run_app.file_manifest(self.app), baseline)
        (self.app / "escape").symlink_to(self.root / "repo")
        with self.assertRaisesRegex(gate.GateError, "escapes"): run_app.file_manifest(self.app)

    def test_invalid_limits_reject_before_native_execution(self):
        for value in (0, -1, 5):
            with self.subTest(value=value), self.assertRaises(gate.GateError):
                self.invoke(limit=value)
        self.assertFalse(self.events)


if __name__ == "__main__":
    unittest.main()
