"""Controller fixtures and process ownership checks, not native product acceptance."""
import copy
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[3]
PATH = ROOT / "Scripts/ProductSplit/run_studio_completion_acceptance.py"
previous_path = list(sys.path)
try:
    sys.path.insert(0, str(PATH.parent))
    spec = importlib.util.spec_from_file_location("studio_completion_controller", PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
finally:
    sys.path[:] = previous_path


def fixture():
    prefix_url = "test://fixture/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/prefix()"
    arguments = [{"nodeType": "Arguments",
                  "name": ", ".join(json.dumps(x, ensure_ascii=False) for x in values),
                  "nodeIdentifierURL": prefix_url + "?args=" + str(index), "result": "Passed"}
                 for index, values in enumerate(module.ORIGINAL_TUPLES)]
    prefix = {"nodeType": "Test Case", "nodeIdentifier": module.PREFIX_METHOD.split("/", 1)[1],
              "nodeIdentifierURL": prefix_url, "result": "Passed", "children": arguments}
    display = {"nodeType": "Test Case", "nodeIdentifier": module.DISPLAY_METHOD.split("/", 1)[1],
               "nodeIdentifierURL": "test://fixture/display()", "result": "Passed"}
    tree = {"testNodes": [{"nodeType": "Unit test bundle", "name": "HanlinMiniAppsTests",
                           "children": [prefix, display]}]}
    summary = {"totalTestCount": 2, "passedTests": 2, "failedTests": 0, "skippedTests": 0,
               "expectedFailures": 0, "devicesAndConfigurations": [
                   {"device": {"deviceId": "fixture-device", "osVersion": "27.2", "osBuildNumber": "24B8117"},
                    "passedTests": 9, "failedTests": 0, "skippedTests": 0, "expectedFailures": 0}]}
    runtime = {"version": "27.2", "buildversion": "24B8117"}
    phase = {"status": "COMPLETED", "exitCode": 0}
    return summary, tree, runtime, phase


class NativeResultReconciliationControls(unittest.TestCase):
    def check(self, summary, tree, runtime, phase):
        return module.reconcile(summary, tree, "fixture-device", runtime, phase)

    def test_complete_unabbreviated_tuples_preserve_unicode_and_whitespace(self):
        for values in module.ORIGINAL_TUPLES:
            with self.subTest(values=values):
                raw = ", ".join(json.dumps(x, ensure_ascii=False) for x in values)
                self.assertEqual(module.argument_triple(raw), values)
                labelled = ", ".join(label + ": " + json.dumps(value, ensure_ascii=False)
                                     for label, value in zip(("beforeCaret", "afterCaret", "expected"), values))
                self.assertEqual(module.argument_triple("(" + labelled + ")"), values)

    def test_swift_unicode_escape_is_decoded_without_normalization(self):
        self.assertEqual(module.argument_triple(r'"value.e\u{301}", "cho", "e\u{301}"'),
                         ("value.e\u0301", "cho", "e\u0301"))

    def test_unknown_abbreviated_or_extra_argument_displays_are_rejected(self):
        for raw in ['...', '"", ""', '"", "", "", ""', '"", "", "" trailing',
                    'beforeCaret: "", wrong: "", expected: ""', '"", afterCaret: "", expected: ""',
                    r'"\u{D800}", "", ""', r'"\q", "", ""', '"unterminated, "", ""']:
            with self.subTest(raw=raw), self.assertRaises(RuntimeError):
                module.argument_triple(raw)

    def test_exact_fixture_reconciles_two_definitions_nine_invocations(self):
        summary, tree, runtime, phase = fixture()
        result = self.check(summary, tree, runtime, phase)
        self.assertEqual(result["status"], "PASS")
        self.assertEqual(result["actualDefinitions"], 2)
        self.assertEqual(result["actualInvocations"], 9)

    def test_missing_argument_does_not_pass(self):
        summary, tree, runtime, phase = fixture()
        tree["testNodes"][0]["children"][0]["children"].pop()
        with self.assertRaises(RuntimeError):
            self.check(summary, tree, runtime, phase)

    def test_duplicate_native_argument_identity_does_not_pass(self):
        summary, tree, runtime, phase = fixture()
        args = tree["testNodes"][0]["children"][0]["children"]
        args[1]["nodeIdentifierURL"] = args[0]["nodeIdentifierURL"]
        with self.assertRaises(RuntimeError):
            self.check(summary, tree, runtime, phase)

    def test_changed_original_tuple_does_not_pass(self):
        summary, tree, runtime, phase = fixture()
        tree["testNodes"][0]["children"][0]["children"][0]["name"] = '"wrong", "", ""'
        with self.assertRaises(RuntimeError):
            self.check(summary, tree, runtime, phase)

    def test_another_product_or_extra_method_does_not_pass(self):
        for mutate in (
            lambda t: t["testNodes"][0].update(name="AI_HLYTests"),
            lambda t: t["testNodes"][0]["children"].append(
                {"nodeType": "Test Case", "nodeIdentifier": "AnotherSuite/another()",
                 "nodeIdentifierURL": "test://fixture/extra()", "result": "Passed"}),
        ):
            summary, tree, runtime, phase = fixture()
            mutate(tree)
            with self.assertRaises(RuntimeError):
                self.check(summary, tree, runtime, phase)

    def test_a_skipped_argument_does_not_gain_pass_credit(self):
        summary, tree, runtime, phase = fixture()
        tree["testNodes"][0]["children"][0]["children"][0]["result"] = "Skipped"
        summary["devicesAndConfigurations"][0].update(passedTests=8, skippedTests=1)
        self.assertEqual(self.check(summary, tree, runtime, phase)["status"], "FAIL")

    def test_exit_failure_and_phase_timeout_remain_failures_even_with_pass_nodes(self):
        for phase in ({"status": "COMPLETED", "exitCode": 65},
                      {"status": "STOPPED", "exitCode": 0, "stopReason": "PHASE_TIMEOUT"}):
            summary, tree, runtime, _ = fixture()
            self.assertEqual(self.check(summary, tree, runtime, phase)["status"], "FAIL")

    def test_wrong_device_runtime_or_summary_cardinality_is_rejected(self):
        for mutate in (
            lambda s: s["devicesAndConfigurations"][0]["device"].update(deviceId="other"),
            lambda s: s["devicesAndConfigurations"][0]["device"].update(osBuildNumber="other"),
            lambda s: s.update(totalTestCount=9),
            lambda s: s["devicesAndConfigurations"][0].update(passedTests=8),
        ):
            summary, tree, runtime, phase = fixture()
            mutate(summary)
            with self.assertRaises(RuntimeError):
                self.check(summary, tree, runtime, phase)


class OwnedProcessControls(unittest.TestCase):
    def test_success_is_reaped_and_output_path_cannot_be_replayed(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            runner = module.Runner(root, root)
            phase, output = runner.command([sys.executable, "-c", "print('owned-control')"], "one.log", timeout=10)
            self.assertEqual((phase["status"], phase["exitCode"], output.strip()),
                             ("COMPLETED", 0, "owned-control"))
            self.assertTrue(all(process.poll() is not None for process in runner.processes))
            with self.assertRaises(RuntimeError):
                runner.command([sys.executable, "-c", "print('must-not-run')"], "one.log", timeout=10)
            self.assertEqual(len(runner.processes), 1)

    def test_nonzero_exit_is_recorded_without_turning_it_into_success(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            runner = module.Runner(root, root)
            phase, _ = runner.command([sys.executable, "-c", "raise SystemExit(7)"], "fail.log",
                                      timeout=10, allow_failure=True)
            self.assertEqual(phase["exitCode"], 7)
            self.assertIsNotNone(runner.processes[0].poll())

    def test_spawn_failure_does_not_invent_a_child_pid(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            runner = module.Runner(root, root)
            with self.assertRaises(FileNotFoundError):
                runner.command([str(root / "does-not-exist")], "spawn.log", timeout=10)
            phase = json.loads((root / "spawn.log.receipt.json").read_text())
            self.assertNotIn("pid", phase)
            self.assertIsNone(phase["exitCode"])
            self.assertEqual(runner.processes, [])

    def test_actual_timeout_stops_and_reaps_only_the_owned_child(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            runner = module.Runner(root, root)
            phase, _ = runner.command([sys.executable, "-c", "import time; time.sleep(30)"], "timeout.log",
                                      timeout=0.2, allow_failure=True)
            self.assertEqual((phase["status"], phase["stopReason"]), ("STOPPED", "PHASE_TIMEOUT"))
            self.assertIsNotNone(phase["exitCode"])
            self.assertTrue(all(process.poll() is not None for process in runner.processes))

    def test_unreaped_child_receives_only_one_stop_sequence(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            runner = module.Runner(root, root)
            process = mock.Mock(pid=123456, returncode=None)
            process.poll.return_value = None
            original_error = RuntimeError("fixture owned child remained unreaped")
            with mock.patch.object(module.subprocess, "Popen", return_value=process), \
                 mock.patch.object(runner, "stop", side_effect=original_error) as stop:
                with self.assertRaises(RuntimeError) as caught:
                    runner.command(["fixture-only"], "unreaped.log", timeout=0)
            self.assertIs(caught.exception, original_error)
            stop.assert_called_once_with(process)
            phase = json.loads((root / "unreaped.log.receipt.json").read_text())
            self.assertEqual((phase["status"], phase["stopReason"]), ("UNREAPED", "PHASE_TIMEOUT"))
            self.assertEqual(phase["stopSequenceAttempts"], 1)
            self.assertFalse(phase["childReaped"])
            self.assertIsNone(phase["exitCode"])

    def test_cleanup_held_for_child_left_by_prior_command(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            runner = module.Runner(root, root)
            process = mock.Mock(pid=123456, returncode=None)
            process.poll.return_value = None
            runner.processes.append(process)
            state = {"status": "PASS", "native": "EXECUTED_PASS"}
            with mock.patch.object(runner, "command") as command:
                module.cleanup_owned_device(runner, state, "owned-fixture-device")
            command.assert_not_called()
            self.assertEqual(state["status"], "INFRA_ERROR")
            self.assertEqual(state["native"], "EXECUTED_PASS")
            self.assertEqual(state["cleanupStatus"], "HELD_UNREAPED")
            self.assertEqual(state["cleanupHeldForUnreapedOwnedPIDs"], [123456])

    def test_failed_or_unreaped_shutdown_prevents_delete(self):
        for outcome in ("failed-exit", "raised-with-unreaped", "completed-with-unreaped"):
            with self.subTest(outcome=outcome), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                runner = module.Runner(root, root)
                state = {"status": "PASS", "native": "EXECUTED_PASS"}

                def shutdown(*args, **kwargs):
                    if outcome != "failed-exit":
                        process = mock.Mock(pid=123456, returncode=None)
                        process.poll.return_value = None
                        runner.processes.append(process)
                    if outcome == "raised-with-unreaped":
                        raise RuntimeError("fixture shutdown did not reap")
                    return {"status": "COMPLETED", "exitCode": 1 if outcome == "failed-exit" else 0}, None

                with mock.patch.object(runner, "command", side_effect=shutdown) as command:
                    module.cleanup_owned_device(runner, state, "owned-fixture-device")
                command.assert_called_once_with(
                    ["xcrun", "simctl", "shutdown", "owned-fixture-device"],
                    "owned-device-shutdown.log", timeout=120, allow_failure=True, read_output=False)
                self.assertEqual(state["status"], "INFRA_ERROR")
                self.assertEqual(state["native"], "EXECUTED_PASS")
                self.assertEqual(state["cleanupStatus"],
                                 "FAILED" if outcome == "failed-exit" else "HELD_UNREAPED")



if __name__ == "__main__":
    unittest.main()
