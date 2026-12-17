"""Original UI runner boundaries; these are Python controls, not native UI proof."""
from __future__ import annotations

import copy
import errno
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
from _owned_process_test_fixture import OwnedGroupModel, SIGNED_UID_PROCESS_TABLE


class ScreenshotIdentityTests(unittest.TestCase):
    def mapped(self, **overrides):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            images = folder / "screenshots"
            images.mkdir()
            (images / "actual.png").touch()
            gate.write(folder / "context.json", {"device_udid": "AB-CD"})
            record = {"testIdentifier": "OriginalUI/testChat()",
                      "testIdentifierURL": "test://host/target/OriginalUI/testChat",
                      "attachments": [{"exportedFileName": "actual.png", "deviceId": "abcd"}]}
            record.update(overrides)
            gate.write(images / "manifest.json", [record])
            run_app.map_attachments(folder, ["OriginalUI/testChat"])
            return gate.read(folder / "case-attachments.json")

    def test_exact_qualified_export_is_mapped(self):
        self.assertEqual(self.mapped(), {"OriginalUI/testChat": ["screenshots/actual.png"]})

    def test_prefix_or_different_suite_cannot_supply_a_screenshot(self):
        for marker in ("OriginalUI/testChatOther()", "NotOriginalUI/testChat()", "testChat()"):
            with self.subTest(marker=marker):
                self.assertEqual(self.mapped(testIdentifier=marker, testIdentifierURL=None), {})

    def test_conflicting_url_is_not_accepted(self):
        self.assertEqual(self.mapped(testIdentifierURL="test://host/target/Other/testChat"), {})

    def test_metadata_and_other_devices_cannot_supply_an_image(self):
        for attachment in ({"exportedFileName": "log.txt", "suggestedHumanReadableName": "actual.png"},
                           {"exportedFileName": "actual.png", "deviceId": "foreign"}):
            with self.subTest(attachment=attachment):
                self.assertEqual(self.mapped(attachments=[attachment]), {})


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


class DarwinGroupObservationTests(unittest.TestCase):
    """Synthetic public-ABI returns; no test here reads or signals a real PGID."""
    own_pid = 101
    own_group = 77
    target_group = 345

    def run_probe(self, replies, *, observer=False, table=None, platform="darwin",
                  load_error=None, library_missing=False, group=None, initial_time=0,
                  final_own_group=None):
        replies = list(replies)
        calls = []
        clock = [initial_time]

        def native(selector, pgid, buffer, capacity):
            self.assertEqual(selector, 2)
            self.assertEqual(capacity, 16384)
            self.assertIsNotNone(buffer, "A NULL sizing/all-process query is not permitted")
            self.assertEqual(execution.ctypes.get_errno(), 0, "Reset stale errno before every ABI call")
            self.assertTrue(replies, "The bounded native sequence made an extra call")
            expected_group, reply = replies.pop(0)
            self.assertEqual(pgid, expected_group)
            calls.append((selector, pgid, capacity))
            values = reply.get("pids", [])
            for index, pid in enumerate(values):
                buffer[index] = pid
            execution.ctypes.set_errno(reply.get("errno", 0))
            clock[0] += reply.get("elapsed", 0)
            return reply.get("bytes", len(values) * 4)

        function = mock.Mock(side_effect=native)
        library = object() if library_missing else SimpleNamespace(proc_listpids=function)
        selected_group = self.target_group if group is None else group
        groups = [self.own_group, final_own_group] if final_own_group is not None else None
        with mock.patch.object(execution.sys, "platform", platform), \
             mock.patch.object(execution.os, "getpid", return_value=self.own_pid), \
             mock.patch.object(execution.os, "getpgrp", return_value=self.own_group,
                               side_effect=groups), \
             mock.patch.object(execution.time, "monotonic", side_effect=lambda: clock[0]), \
             mock.patch.object(execution.ctypes, "CDLL", return_value=library,
                               side_effect=load_error) as loader, \
             mock.patch.object(execution.os, "killpg", side_effect=PermissionError("synthetic EPERM")) as zero, \
             mock.patch.object(execution.subprocess, "run",
                               side_effect=None if table is not None else AssertionError("Unexpected ps query"),
                               return_value=subprocess.CompletedProcess(["synthetic-ps"], 0, table, "")) as ps:
            execution.ctypes.set_errno(123)
            if observer:
                result = execution.observe_owned_group(selected_group, fallback_timeout=2)
            else:
                result = execution._observe_darwin_group(selected_group, until=2)
            execution.ctypes.set_errno(0)
        return result, calls, function, loader, zero, ps

    def control(self):
        return (self.own_group, {"pids": [self.own_pid]})

    def empty(self):
        return (self.target_group, {"pids": []})

    def test_positive_exact_group_preserves_live_members_without_ps_or_signals(self):
        row, calls, function, loader, zero, ps = self.run_probe([
            self.control(), (self.target_group, {"pids": [222, 333]})])
        self.assertEqual(row["state"], "PRESENT")
        self.assertEqual(row["matchingPIDs"], [222, 333])
        self.assertEqual([item[1] for item in calls], [self.own_group, self.target_group])
        loader.assert_called_once_with("/usr/lib/libproc.dylib", use_errno=True)
        self.assertEqual(function.argtypes,
                         [execution.ctypes.c_uint32, execution.ctypes.c_uint32,
                          execution.ctypes.c_void_p, execution.ctypes.c_int])
        self.assertIs(function.restype, execution.ctypes.c_int)
        zero.assert_not_called()
        ps.assert_not_called()

    def test_empty_requires_two_clean_target_reads_and_both_positive_controls(self):
        row, calls, _, _, zero, ps = self.run_probe([
            self.control(), self.empty(), self.empty(), self.control()])
        self.assertEqual(row["state"], "EMPTY")
        self.assertEqual(row["completeEmptyReads"], 2)
        self.assertEqual(row["matchingPIDs"], [])
        self.assertEqual([item[1] for item in calls],
                         [self.own_group, self.target_group, self.target_group, self.own_group])
        self.assertTrue(all(item["errno"] == 0 for item in row["reads"]))
        zero.assert_not_called()
        ps.assert_not_called()

    def test_member_appearing_on_second_read_prevents_empty(self):
        row, calls, *_ = self.run_probe([
            self.control(), self.empty(), (self.target_group, {"pids": [222]})])
        self.assertEqual(row["state"], "PRESENT")
        self.assertEqual(row["matchingPIDs"], [222])
        self.assertEqual(len(calls), 3)
        self.assertNotIn("completeEmptyReads", row)

    def test_zero_or_positive_with_errno_never_proves_empty(self):
        for error in (errno.EPERM, errno.EACCES, errno.EINVAL, errno.EIO, errno.ENOMEM):
            for pids in ([], [222]):
                with self.subTest(error=error, pids=pids):
                    row, *_ = self.run_probe([
                        self.control(), (self.target_group, {"pids": pids, "errno": error})])
                    self.assertEqual(row["state"], "UNRESOLVED")
                    self.assertEqual(row["reads"][-1]["errno"], error)
                    self.assertNotIn("completeEmptyReads", row)

    def test_overflow_negative_and_misaligned_byte_counts_remain_unknown(self):
        for count in (-1, 1, 3, 16384, 16388):
            with self.subTest(count=count):
                row, *_ = self.run_probe([
                    self.control(), (self.target_group, {"bytes": count})])
                self.assertEqual(row["state"], "UNRESOLVED")
                self.assertIn("byte count", row["error"])

    def test_invalid_or_duplicate_native_pids_remain_unknown(self):
        for pids in ([0], [-1], [222, 222]):
            with self.subTest(pids=pids):
                row, *_ = self.run_probe([self.control(), (self.target_group, {"pids": pids})])
                self.assertEqual(row["state"], "UNRESOLVED")
                self.assertIn("PID entries", row["error"])

    def test_missing_positive_control_never_queries_target_or_proves_empty(self):
        for pids in ([], [102]):
            with self.subTest(pids=pids):
                row, calls, *_ = self.run_probe([(self.own_group, {"pids": pids})])
                self.assertEqual(row["state"], "UNRESOLVED")
                self.assertEqual(len(calls), 1)

    def test_lost_or_changed_final_control_rejects_two_empty_target_reads(self):
        for control in ({"pids": []}, {"pids": [self.own_pid], "errno": errno.EPERM}):
            with self.subTest(control=control):
                row, *_ = self.run_probe([
                    self.control(), self.empty(), self.empty(), (self.own_group, control)])
                self.assertEqual(row["state"], "UNRESOLVED")
        row, *_ = self.run_probe([
            self.control(), self.empty(), self.empty(), self.control()], final_own_group=78)
        self.assertEqual(row["state"], "UNRESOLVED")

    def test_unsupported_or_unavailable_native_api_cannot_prove_empty(self):
        for kwargs in ({"platform": "linux"}, {"load_error": OSError("no libproc")},
                       {"library_missing": True}):
            with self.subTest(kwargs=kwargs):
                row, calls, *_ = self.run_probe([], **kwargs)
                self.assertEqual(row["state"], "UNRESOLVED")
                self.assertEqual(calls, [])

    def test_invalid_group_cannot_wrap_into_another_native_group(self):
        for group in (0, -1, True, 0x80000000, 1.5, "345"):
            with self.subTest(group=group):
                row, calls, _, loader, *_ = self.run_probe([], group=group)
                self.assertEqual(row["state"], "UNRESOLVED")
                self.assertEqual(calls, [])
                loader.assert_not_called()

    def test_expired_or_late_native_observation_is_not_accepted(self):
        row, calls, *_ = self.run_probe([], initial_time=2)
        self.assertEqual(row["state"], "UNRESOLVED")
        self.assertEqual(calls, [])
        row, calls, *_ = self.run_probe([
            (self.own_group, {"pids": [self.own_pid], "elapsed": 3})])
        self.assertEqual(row["state"], "UNRESOLVED")
        self.assertEqual(len(calls), 1)
        self.assertIn("deadline", row["error"])

    def test_eperm_native_empty_keeps_original_error_and_avoids_full_ps(self):
        row, _, _, _, zero, ps = self.run_probe([
            self.control(), self.empty(), self.empty(), self.control()], observer=True)
        self.assertEqual(row["state"], "EMPTY")
        self.assertEqual(row["method"], "libproc-after-EPERM")
        self.assertIn("synthetic EPERM", row["zeroSignalError"])
        self.assertEqual(row["nativeProcessGroup"]["completeEmptyReads"], 2)
        zero.assert_called_once_with(self.target_group, 0)
        ps.assert_not_called()

    def test_unavailable_native_api_retains_original_complete_ps_fallback(self):
        row, _, _, _, zero, ps = self.run_probe(
            [], observer=True, load_error=OSError("no libproc"), table=SIGNED_UID_PROCESS_TABLE)
        self.assertEqual(row["state"], "EMPTY")
        self.assertEqual(row["method"], "complete-ps-after-EPERM")
        self.assertEqual(row["observedProcessCount"], 5)
        self.assertEqual(row["nativeProcessGroup"]["state"], "UNRESOLVED")
        self.assertGreater(ps.call_args.kwargs["timeout"], 0)
        self.assertLessEqual(ps.call_args.kwargs["timeout"], 2)
        zero.assert_called_once_with(self.target_group, 0)

    def test_failed_native_and_incomplete_ps_preserve_unresolved_state(self):
        row, *_ = self.run_probe(
            [self.control(), (self.target_group, {"errno": errno.EPERM})],
            observer=True, table="incomplete process observation\n")
        self.assertEqual(row["state"], "UNRESOLVED")
        self.assertIn("parseError", row["completeProcessTable"])
        self.assertEqual(row["nativeProcessGroup"]["reads"][-1]["errno"], errno.EPERM)

    def test_native_read_does_not_grant_an_additional_ps_timeout_window(self):
        row, _, _, _, _, ps = self.run_probe([
            (self.own_group, {"pids": [self.own_pid], "elapsed": 3})], observer=True)
        self.assertEqual(row["state"], "UNRESOLVED")
        self.assertIn("budget exhausted", row["fallbackError"])
        ps.assert_not_called()
        row, _, _, _, _, ps = self.run_probe([
            (self.own_group, {"errno": errno.EPERM, "elapsed": 0.75})],
            observer=True, table=SIGNED_UID_PROCESS_TABLE)
        self.assertEqual(row["state"], "EMPTY")
        self.assertEqual(ps.call_args.kwargs["timeout"], 1.25)

    def test_non_eperm_zero_signal_results_do_not_invoke_native_or_ps(self):
        for outcome, expected in ((None, "PRESENT"), (ProcessLookupError(), "EMPTY"),
                                  (OSError(errno.EIO, "synthetic"), "UNRESOLVED")):
            with self.subTest(expected=expected), \
                 mock.patch.object(execution.os, "killpg", side_effect=outcome) as zero, \
                 mock.patch.object(execution, "_observe_darwin_group") as native, \
                 mock.patch.object(execution.subprocess, "run") as ps:
                self.assertEqual(execution.observe_owned_group(self.target_group)["state"], expected)
                zero.assert_called_once_with(self.target_group, 0)
                native.assert_not_called()
                ps.assert_not_called()


class OwnedExecutionTests(unittest.TestCase):
    def test_captured_timeout_retains_partial_output_and_never_reports_success(self):
        with mock.patch.object(execution, "deadline", return_value=1):
            result, record = execution.captured([sys.executable, "-c",
                                                "import time; print('partial diagnostic',flush=True); time.sleep(60)"])
        self.assertEqual(result.returncode, 124)
        self.assertIn("partial diagnostic", result.stdout)
        self.assertTrue(record["timed_out"])
        self.assertNotEqual(record["process_exit_code"], 0)


    def test_captured_explicit_deadline_can_only_tighten_the_original_bound(self):
        for value in [0, -1, float("inf"), float("-inf"), float("nan"), 121, "30", True]:
            with self.subTest(value=value), mock.patch.object(execution.subprocess, "Popen") as popen:
                with self.assertRaises(ValueError):
                    execution.captured(["synthetic-control"], timeout_seconds=value)
                popen.assert_not_called()
        model = OwnedGroupModel()
        with model.installed():
            _, receipt = execution.captured(["synthetic-control"], timeout_seconds=30)
        self.assertEqual(receipt["deadline_seconds"], 30)
        self.assertEqual(model.process.communicate.call_args_list[0].kwargs["timeout"], 30)

    def test_complete_cohort_budget_preserves_build_and_utility_limits(self):
        self.assertEqual(execution.deadline(["xcodebuild", "build-for-testing"]), 1800)
        ui_command = ["xcodebuild", "test-without-building"]
        self.assertEqual(execution.deadline(ui_command), 1200)
        selectors = [f"-only-testing:AI_HLYUITests/Suite/test{index}" for index in range(13)]
        self.assertEqual(execution.deadline(ui_command + selectors[:9]), 1200)
        self.assertEqual(execution.deadline(ui_command + selectors[:10]), 1320)
        self.assertEqual(execution.deadline(ui_command + selectors), 1680)
        self.assertEqual(execution.deadline(["xcrun", "simctl", "boot"]), 120)

    def test_only_completed_test_transcript_gets_result_finalization_grace(self):
        samples = ((True, True, 65), (False, True, 124), (True, False, 124))
        program = (
            "import pathlib,sys,time;"
            "pathlib.Path(sys.argv[3]).mkdir();"
            "print(sys.argv[4], flush=True);"
            "time.sleep(1.2);"
            "pathlib.Path(sys.argv[3],'Info.plist').write_text('closed');"
            "sys.exit(65)"
        )
        for has_test_outcome, has_matching_bundle, expected_status in samples:
            with self.subTest(outcome=has_test_outcome, bundle=has_matching_bundle), \
                    tempfile.TemporaryDirectory() as temp:
                folder = Path(temp)
                result = folder / "Tests.xcresult"
                log = folder / "test.log"
                terminal_case = (
                    "Test Case '-[AI_HLYUITests.Suite testExample]' failed (1.00 seconds)."
                    if has_test_outcome else
                    "Test Case '-[AI_HLYUITests.Suite testExample]' started."
                )
                named_bundle = result if has_matching_bundle else folder / "Other.xcresult"
                transcript = f"{terminal_case}\nTest session results, code coverage, and logs:\n\t{named_bundle}\n\n** TEST EXECUTE FAILED **\n"
                args = [
                    sys.executable, "-u", "-c", program, "test-without-building",
                    "-resultBundlePath", str(result), transcript,
                    "-only-testing:AI_HLYUITests/Suite/testExample",
                ]
                with mock.patch.object(execution, "deadline", return_value=1):
                    status = execution.logged(args, log)
                record = json.loads(log.with_suffix(".log.process.json").read_text())
                self.assertEqual(status, expected_status)
                self.assertEqual(record["deadline_seconds"], 1)
                self.assertTrue(record["termination"]["owned_process_group_empty"])
                if expected_status == 65:
                    self.assertEqual(record["process_exit_code"], 65)
                    self.assertFalse(record["timed_out"])
                    self.assertEqual(record["result_finalization_grace_seconds"], 20)
                    self.assertTrue((result / "Info.plist").is_file())
                else:
                    self.assertTrue(record["timed_out"])
                    self.assertNotIn("result_finalization_grace_seconds", record)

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


    def test_exited_leader_still_requires_descendant_kill_and_original_graces(self):
        for first, grace in ((signal.SIGTERM, 10), (signal.SIGINT, 30)):
            with self.subTest(first=int(first)):
                model = OwnedGroupModel()
                with model.installed():
                    result = execution.finish_owned(model.process, first, grace)
                self.assertEqual(model.signals, [first, signal.SIGKILL])
                self.assertEqual(model.clock, grace)
                self.assertEqual(result["exit_code"], 0)
                self.assertTrue(result["forced_kill"])
                self.assertTrue(result["owned_process_group_empty"])
                self.assertEqual(result["owned_group_status"], "CONFIRMED_EMPTY")

    def test_logged_success_cannot_leave_descendants(self):
        model = OwnedGroupModel()
        with tempfile.TemporaryDirectory() as temp, model.installed():
            log = Path(temp) / "synthetic.log"
            code = execution.logged(["synthetic-control"], log)
            record = json.loads(log.with_suffix(".log.process.json").read_text())
        self.assertEqual(code, 0)
        self.assertEqual(model.signals, [signal.SIGTERM, signal.SIGKILL])
        self.assertTrue(record["termination"]["owned_process_group_empty"])
        self.assertTrue(model.popen.call_args.kwargs["start_new_session"])

    def test_captured_success_keeps_original_output_and_closes_descendants(self):
        model = OwnedGroupModel()
        with model.installed():
            result, record = execution.captured(["synthetic-control"])
        self.assertEqual((result.returncode, result.stdout, result.stderr),
                         (0, "retained diagnostic\n", "retained stderr\n"))
        self.assertEqual(model.signals, [signal.SIGTERM, signal.SIGKILL])
        self.assertTrue(record["termination"]["owned_process_group_empty"])

    def test_original_timeout_signal_status_partial_output_and_receipts_are_retained(self):
        for route in ("logged", "captured"):
            with self.subTest(route=route), tempfile.TemporaryDirectory() as temp:
                model = OwnedGroupModel(timeout=True)
                folder = Path(temp)
                with model.installed():
                    if route == "logged":
                        log = folder / "synthetic.log"
                        code = execution.logged(["synthetic-control"], log)
                        record = json.loads(log.with_suffix(".log.process.json").read_text())
                        self.assertEqual(code, 124)
                        self.assertIn("no successful execution is inferred", log.read_text())
                    elif route == "captured":
                        result, record = execution.captured(["synthetic-control"])
                        self.assertEqual(result.returncode, 124)
                        self.assertIn("retained diagnostic", result.stdout)
                self.assertEqual(model.signals[0], signal.SIGKILL)
                self.assertTrue(record["timed_out"])
                self.assertTrue(record["termination"]["owned_process_group_empty"])

    def test_interruptions_keep_original_signal_and_exception_and_close_the_group(self):
        for route, first in (("logged", signal.SIGTERM), ("captured", signal.SIGKILL)):
            with self.subTest(route=route), tempfile.TemporaryDirectory() as temp:
                model = OwnedGroupModel(interrupted=True)
                with model.installed(), self.assertRaises(KeyboardInterrupt):
                    if route == "logged":
                        execution.logged(["synthetic-control"], Path(temp) / "synthetic.log")
                    elif route == "captured":
                        execution.captured(["synthetic-control"])
                self.assertEqual(model.signals[0], first)
                self.assertFalse(model.present)

    def test_synthetic_signed_uid_observation_is_accepted_without_live_read(self):
        model = OwnedGroupModel(denied=True, table=SIGNED_UID_PROCESS_TABLE)
        with model.installed():
            result = execution.finish_owned(model.process)
        self.assertTrue(result["owned_process_group_empty"])
        self.assertFalse(result["signal_sent"])
        self.assertEqual(result["terminal_observation"]["observedProcessCount"], 5)
        self.assertEqual(result["terminal_observation"]["matchingProcesses"], [])
        self.assertLessEqual(model.ps.call_args.kwargs["timeout"], 2)

    def test_unresolved_observation_blocks_all_command_returns_and_preserves_receipts(self):
        for route in ("logged", "captured"):
            with self.subTest(route=route), tempfile.TemporaryDirectory() as temp:
                model = OwnedGroupModel(denied=True, table="incomplete process observation\n")
                folder = Path(temp)
                with model.installed(), self.assertRaises(RuntimeError) as caught:
                    if route == "logged":
                        execution.logged(["synthetic-control"], folder / "synthetic.log")
                    elif route == "captured":
                        execution.captured(["synthetic-control"])
                failure = caught.exception.termination
                self.assertFalse(failure["owned_process_group_empty"])
                self.assertEqual(failure["owned_group_status"], "UNRESOLVED")
                if route == "logged":
                    path = folder / "synthetic.log.process.json"
                    record = json.loads(path.read_text())
                    self.assertEqual(record["termination"], failure)
                    self.assertIn("finished_utc", record)



class FreshSimulatorReadinessTests(unittest.TestCase):
    device = "11111111-1111-4111-8111-111111111111"
    bundle = "com.itorah.chavrusachat"
    enoent = "An error was encountered processing the command (domain=NSPOSIXErrorDomain, code=2):\nNo such file or directory\n"
    catalog = {"com.apple.Preferences": {"CFBundleIdentifier": "com.apple.Preferences"}}
    openstep = '{ "com.apple.Preferences" = { CFBundleIdentifier = "com.apple.Preferences"; }; }'

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)

    @staticmethod
    def reply(code=0, stdout="", stderr="", *, timeout=False, closed=True, forced=False):
        process_code = -signal.SIGKILL if timeout else code
        receipt = {"owned_process_group": 9876, "process_exit_code": process_code,
                   "timed_out": timeout, "started_utc": "2026-12-05T20:00:00+00:00",
                   "finished_utc": "2026-12-05T20:00:01+00:00",
                   "termination": {"owned_process_group": 9876, "exit_code": process_code,
                                   "forced_kill": forced or timeout,
                                   "owned_process_group_empty": closed,
                                   "owned_group_status": "CONFIRMED_EMPTY" if closed else "UNRESOLVED"}}
        return subprocess.CompletedProcess([], code, stdout, stderr), receipt

    def invoke(self, replies):
        calls = []
        def capture(args, *, timeout_seconds=None):
            calls.append((list(args), timeout_seconds))
            if len(calls) > len(replies):
                self.fail("A readiness command or retry exceeded the finite sequence")
            reply = replies[len(calls) - 1]
            if isinstance(reply, BaseException):
                raise reply
            result, receipt = copy.deepcopy(reply)
            result.args = list(args)
            receipt.update(argv=list(args), deadline_seconds=timeout_seconds)
            return result, receipt
        with mock.patch.object(run_app, "captured", side_effect=capture):
            try:
                run_app.require_fresh_app_container(self.device, self.bundle, self.folder)
            except BaseException as error:
                return calls, error
        return calls, None

    def boot_after_bind_error(self, *, state="Shutdown", closed=True, second=0):
        args = ["xcrun", "simctl", "boot", self.device]
        (self.folder / "boot-command.log").write_text(
            "(domain=NSPOSIXErrorDomain, code=60) (domain=com.apple.SimLaunchHostService.RequestError, code=4) "
            "Failed to start launchd_sim: could not bind to session")
        receipt = self.reply(60, closed=closed)[1]
        gate.write(self.folder / "boot-command.log.process.json", dict(receipt, argv=args))
        inventory = {"devices": {"runtime": [{"udid": self.device, "state": state, "isAvailable": True}]}}
        with mock.patch.object(run_app, "logged", side_effect=[60, second]) as calls, mock.patch.object(
                run_app, "captured", return_value=self.reply(stdout=json.dumps(inventory))):
            run_app.boot_created_device(self.device, "runtime", self.folder)
        return calls.call_args_list

    def test_boot_retry_only_after_closed_bind_error_and_confirmed_shutdown(self):
        calls = self.boot_after_bind_error()
        self.assertEqual([call.args[1].name for call in calls], ["boot-command.log", "boot-retry.log"])
        self.assertEqual(calls[0].args[0], calls[1].args[0])
        self.assertTrue((self.folder / "boot-retry-state.process.json").is_file())

    def test_boot_retry_rejects_uncertain_ownership_or_live_device(self):
        for options in (dict(state="Booted"), dict(closed=False), dict(second=60)):
            with self.subTest(options=options), tempfile.TemporaryDirectory() as folder:
                self.folder = Path(folder)
                with self.assertRaises(gate.GateError):
                    self.boot_after_bind_error(**options)

    def test_other_boot_failures_never_retry(self):
        with mock.patch.object(run_app, "logged", return_value=124) as boot:
            with self.assertRaises(gate.GateError):
                run_app.boot_created_device(self.device, "runtime", self.folder)
            boot.assert_called_once()

    def catalog_round_trip(self, catalog=None):
        if catalog is None:
            catalog = self.catalog
        return [self.reply(stdout=self.openstep), self.reply(stdout=json.dumps(catalog))]

    def readiness(self, catalog=None):
        return [self.reply(124, "partial first probe", "service not ready", timeout=True),
                self.reply(), *self.catalog_round_trip(catalog)]

    def test_first_qualified_enoent_checks_positive_catalog_without_reboot_or_retry(self):
        calls, error = self.invoke([self.reply(2, stderr=self.enoent), *self.catalog_round_trip()])
        self.assertIsNone(error)
        self.assertEqual(calls, [
            (["xcrun", "simctl", "get_app_container", self.device, self.bundle, "data"], 30),
            (["xcrun", "simctl", "listapps", self.device], 90),
            (["/usr/bin/plutil", "-convert", "json", "-o", "-",
              str(self.folder / "freshness-readiness-apps.stdout")], 30),
        ])
        self.assertEqual((self.folder / "freshness-readiness-apps.stdout").read_text(), self.openstep)
        proof = json.loads((self.folder / "freshness-verification.json").read_text())
        self.assertEqual(proof["qualified_probe_attempt"], 1)
        self.assertFalse(proof["first_probe_was_timeout"])
        self.assertEqual(proof["launch_services_catalog_entries"], len(self.catalog))

    def test_first_negative_probe_cannot_admit_an_unresponsive_or_preexisting_catalog(self):
        scenarios = [
            [self.reply(1, stderr="listapps failed")],
            [self.reply(124, "partial catalog", timeout=True)],
            [self.reply(stdout=self.openstep, closed=False)],
            [self.reply(stdout=self.openstep), self.reply(stdout="invalid JSON")],
            self.catalog_round_trip({}),
            self.catalog_round_trip({self.bundle: {"CFBundleIdentifier": self.bundle}}),
        ]
        for index, replies in enumerate(scenarios):
            with self.subTest(index=index), tempfile.TemporaryDirectory() as folder:
                self.folder = Path(folder)
                calls, error = self.invoke([self.reply(2, stderr=self.enoent), *replies])
                self.assertIsInstance(error, gate.GateError)
                self.assertEqual(len(calls), len(replies) + 1)
                self.assertTrue((self.folder / "freshness-probe-01.process.json").exists())
                self.assertTrue((self.folder / "freshness-readiness-apps.process.json").exists())
                self.assertFalse((self.folder / "freshness-probe-02.process.json").exists())
                self.assertFalse((self.folder / "freshness-verification.json").exists())

    def test_terminal_errors_existing_data_wrong_errno_and_bad_lifecycle_never_retry(self):
        bad = [self.reply(stdout="/existing/app/data"), self.reply(1, stderr="transport failed"),
               self.reply(2, stderr="(domain=OtherErrorDomain, code=2)"),
               self.reply(2, stderr="(domain=NSPOSIXErrorDomain, code=20)"),
               self.reply(2, stdout="/unexpected/path", stderr=self.enoent),
               self.reply(2, stderr=self.enoent, closed=False),
               self.reply(2, stderr=self.enoent, forced=True),
               self.reply(124, timeout=True, closed=False)]
        for index, reply in enumerate(bad):
            with self.subTest(index=index), tempfile.TemporaryDirectory() as folder:
                self.folder = Path(folder)
                calls, error = self.invoke([reply])
                self.assertIsInstance(error, gate.GateError)
                self.assertEqual(len(calls), 1)
                self.assertFalse((self.folder / "freshness-verification.json").exists())
                self.assertTrue((self.folder / "freshness-probe-01.process.json").exists())

    def test_timeout_recovery_has_one_ordered_readiness_sequence_and_one_second_probe(self):
        replies = self.readiness() + [self.reply(2, stderr=self.enoent)]
        calls, error = self.invoke(replies)
        self.assertIsNone(error)
        self.assertEqual([c[1] for c in calls], [30, 120, 90, 30, 30])
        self.assertEqual(calls[1][0], ["xcrun", "simctl", "bootstatus", self.device, "-b"])
        self.assertEqual(calls[2][0], ["xcrun", "simctl", "listapps", self.device])
        self.assertEqual(calls[3][0], ["/usr/bin/plutil", "-convert", "json", "-o", "-",
                                     str(self.folder / "freshness-readiness-apps.stdout")])
        self.assertEqual(calls[0], calls[4])
        first = json.loads((self.folder / "freshness-probe-01.process.json").read_text())
        self.assertTrue(first["timed_out"])
        self.assertTrue(first["termination"]["forced_kill"])
        self.assertEqual((self.folder / "freshness-probe-01.stdout").read_text(), "partial first probe")
        self.assertEqual((self.folder / "freshness-readiness-apps.stdout").read_text(), self.openstep)
        proof = json.loads((self.folder / "freshness-verification.json").read_text())
        self.assertEqual(proof["qualified_probe_attempt"], 2)
        self.assertFalse(proof["first_timeout_is_absence_evidence"])

    def test_readiness_errors_and_invalid_or_preexisting_catalog_block_second_probe(self):
        scenarios = [
            self.readiness()[:1] + [self.reply(1, stderr="boot failed")],
            self.readiness()[:1] + [self.reply(124, timeout=True)],
            self.readiness()[:2] + [self.reply(1, stderr="listapps failed")],
            self.readiness()[:2] + [self.reply(124, timeout=True)],
            self.readiness()[:3] + [self.reply(1, stderr="invalid OpenStep plist")],
            self.readiness()[:3] + [self.reply(stdout="invalid JSON")],
        ]
        for value in [[], {}, {"error": "not a catalog"},
                      {"different.key": {"CFBundleIdentifier": "com.apple.Preferences"}},
                      {self.bundle: {"CFBundleIdentifier": self.bundle}}]:
            scenarios.append(self.readiness(value))
        for index, replies in enumerate(scenarios):
            with self.subTest(index=index), tempfile.TemporaryDirectory() as folder:
                self.folder = Path(folder)
                calls, error = self.invoke(replies)
                self.assertIsInstance(error, gate.GateError)
                self.assertEqual(len(calls), len(replies))
                self.assertFalse((self.folder / "freshness-probe-02.process.json").exists())
                self.assertFalse((self.folder / "freshness-verification.json").exists())

    def test_second_timeout_or_terminal_error_blocks_with_no_third_probe(self):
        for last in [self.reply(124, timeout=True), self.reply(stdout="/existing/data"),
                     self.reply(1, stderr="connection interrupted")]:
            with self.subTest(code=last[0].returncode), tempfile.TemporaryDirectory() as folder:
                self.folder = Path(folder)
                calls, error = self.invoke(self.readiness() + [last])
                self.assertIsInstance(error, gate.GateError)
                self.assertEqual(len(calls), 5)
                self.assertTrue((self.folder / "freshness-probe-01.process.json").exists())
                self.assertTrue((self.folder / "freshness-probe-02.process.json").exists())
                self.assertFalse((self.folder / "freshness-verification.json").exists())

    def test_unresolved_capture_exception_preserves_failure_and_never_retries(self):
        problem = RuntimeError("owned group observation unresolved")
        calls, error = self.invoke([problem])
        self.assertIs(error, problem)
        self.assertEqual(len(calls), 1)
        failure = json.loads((self.folder / "freshness-probe-01.process.json").read_text())
        self.assertIn("unresolved", failure["error"])
        self.assertFalse((self.folder / "freshness-verification.json").exists())

    def test_group_identity_and_exit_identity_must_match(self):
        for field, value in [("owned_process_group", 9999), ("exit_code", 0)]:
            with self.subTest(field=field), tempfile.TemporaryDirectory() as folder:
                self.folder = Path(folder)
                result, receipt = self.reply(2, stderr=self.enoent)
                receipt["termination"][field] = value
                calls, error = self.invoke([(result, receipt)])
                self.assertIsInstance(error, gate.GateError)
                self.assertEqual(len(calls), 1)

    @unittest.skipUnless(sys.platform == "darwin", "Native macOS property-list converter")
    def test_actual_openstep_converter_retains_raw_catalog_bytes(self):
        raw = self.folder / "original-listapps.stdout"
        raw.write_text(self.openstep)
        original = raw.read_bytes()
        result, receipt = run_app.recorded_freshness_probe(
            ["/usr/bin/plutil", "-convert", "json", "-o", "-", str(raw)],
            self.folder, "native-openstep-conversion", 30)
        self.assertTrue(run_app.freshness_completed(result, receipt, 0))
        self.assertEqual(json.loads(result.stdout), self.catalog)
        self.assertEqual(raw.read_bytes(), original)

    def test_existing_probe_evidence_cannot_be_overwritten(self):
        original = b"retained original failed probe"
        (self.folder / "freshness-probe-01.stderr").write_bytes(original)
        calls, error = self.invoke([self.reply(2, stderr=self.enoent)])
        self.assertIsInstance(error, gate.GateError)
        self.assertEqual(calls, [])
        self.assertEqual((self.folder / "freshness-probe-01.stderr").read_bytes(), original)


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


    def test_recording_start_failure_drains_group_and_preserves_original_readiness_failure(self):
        model = OwnedGroupModel()
        with tempfile.TemporaryDirectory() as temp, model.installed():
            recording = execution.Recording("synthetic-device-no-simulator", Path(temp))
            with self.assertRaisesRegex(RuntimeError, "exited before readiness"):
                recording.start()
            record = json.loads(recording.receipt.read_text())
            self.assertTrue(recording.stream.closed)
        self.assertEqual(model.signals, [signal.SIGINT, signal.SIGKILL])
        self.assertEqual(model.clock, 30)
        self.assertEqual(record["status"], "FAILED_TO_START")
        self.assertTrue(record["termination"]["owned_process_group_empty"])

    def test_recording_finish_rejects_forced_descendant_kill_even_after_leader_success(self):
        model = OwnedGroupModel()
        with tempfile.TemporaryDirectory() as temp, model.installed():
            recording = execution.Recording("synthetic-device-no-simulator", Path(temp))
            recording.process = model.process
            recording.stream = recording.log.open("wb")
            recording.output.write_bytes(b"\x00\x00\x00\x18ftypSYNTHETIC-NOT-VIDEO")
            with self.assertRaisesRegex(RuntimeError, "missing, incomplete or failed"):
                recording.finish()
            record = json.loads(recording.receipt.read_text())
            self.assertTrue(recording.stream.closed)
        self.assertEqual(model.signals, [signal.SIGINT, signal.SIGKILL])
        self.assertEqual(model.clock, 30)
        self.assertEqual(record["status"], "FAILED_RECORDING")
        self.assertEqual(record["visual_review"], "NOT_REVIEWED")
        self.assertTrue(record["termination"]["forced_kill"])

    def test_recording_unresolved_cleanup_retains_failure_receipt_and_closes_stream(self):
        model = OwnedGroupModel(denied=True, table="incomplete process observation\n")
        with tempfile.TemporaryDirectory() as temp, model.installed():
            recording = execution.Recording("synthetic-device-no-simulator", Path(temp))
            recording.process = model.process
            recording.stream = recording.log.open("wb")
            with self.assertRaises(RuntimeError):
                recording.finish()
            record = json.loads(recording.receipt.read_text())
            self.assertTrue(recording.stream.closed)
        self.assertEqual(record["status"], "FAILED_RECORDING")
        self.assertFalse(record["termination"]["owned_process_group_empty"])


if __name__ == "__main__":
    unittest.main()
