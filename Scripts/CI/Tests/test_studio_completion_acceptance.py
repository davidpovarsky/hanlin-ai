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




# Exact original run46332938365 argument rows, retained as control fixtures only.
# These are not a new native execution or a replacement for the original tests.
ACTUAL_NATIVE_ARGUMENT_FIXTURE = [{'values': ['', '', ''], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "", afterCaret → "", expected → "" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"", "", ""', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=6b652c4cc4b4442c5f799ef56ba1f1cb2a9e27d06e77f8926b209bbc21e5840e'}, {'values': ['greeting.', '', ''], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "greeting.", afterCaret → "", expected → "" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"greeting.", "", ""', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=582ed5c3c26bc99633308cad1d0bd881e08f0856dbee420555d57f85d7d449ee'}, {'values': ['greeting.toU', 'pperCase()', 'toU'], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "greeting.toU", afterCaret → "pperCase()", expected → "toU" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"greeting.toU", "pperCase()", "toU"', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=5030ac8320991b8cdc94cade9d3e7de805355f0e096694214ce3b68ca0c171e8'}, {'values': ['const emoji = "😀";\ngreeting.toU', '', 'toU'], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "const emoji = "😀";\ngreeting.toU", afterCaret → "", expected → "toU" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"const emoji = "😀"; greeting.toU", "", "toU"', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=e305408c7756e6db4c072672c921f28d6f62722d9bb4e09ba004ded8dc208708'}, {'values': ['אבג.תו', 'ספת', 'תו'], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "אבג.תו", afterCaret → "ספת", expected → "תו" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"אבג.תו", "ספת", "תו"', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=111398b0cfd06d2a63a41455a6378b87a4abed4218d23c10d2e0538977450ddd'}, {'values': ['value.é', 'cho', 'é'], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "value.é", afterCaret → "cho", expected → "é" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"value.é", "cho", "é"', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=bbeeb734f1bf51029289c1b031fc7189988ad35304f872e2f9e77101eddc53ab'}, {'values': ['value.$_', 'name', '$_'], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "value.$_", afterCaret → "name", expected → "$_" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"value.$_", "name", "$_"', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=4b93c37403beca65a4ec0fc3c85313b68186d85fe2be97f6f4e3de0dbebca620'}, {'values': ['value.toU ', 'pper', ''], 'nativeStartRecord': '◇ Test case passing 3 arguments beforeCaret → "value.toU ", afterCaret → "pper", expected → "" to completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:) started.', 'display': '"value.toU ", "pper", ""', 'url': 'test://com.apple.xcode/AI_HLY/HanlinMiniAppsTests/MiniAppsStudioCompletionTests/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)?args=6569a1b083e9dd89278b46359ddbd48aaba9260770e3a4cbc0a1c3e331b0fabc'}]


class ActualNativeArgumentControls(unittest.TestCase):
    def native_log(self, root, records=None):
        rows = ACTUAL_NATIVE_ARGUMENT_FIXTURE if records is None else records
        raw = ("\n".join(row["nativeStartRecord"] for row in rows) + "\n").encode("utf-8")
        path = root / "original-native.log"
        path.write_bytes(raw)
        receipt = {"path": str(path), "bytes": len(raw),
                   "sha256": module.hashlib.sha256(raw).hexdigest()}
        return path, receipt

    def test_actual_inner_quotes_and_multiline_values_are_retained_exactly(self):
        with tempfile.TemporaryDirectory() as temporary:
            path, receipt = self.native_log(Path(temporary))
            values = module.native_argument_records(path, receipt)
            self.assertEqual(module.collections.Counter(values),
                             module.collections.Counter(module.ORIGINAL_TUPLES))
            self.assertIn(('const emoji = "😀";\ngreeting.toU', "", "toU"), values)

    def test_actual_xcresult_rows_reconcile_only_with_full_native_values(self):
        summary, tree, runtime, phase = fixture()
        prefix = tree["testNodes"][0]["children"][0]
        prefix["nodeIdentifierURL"] = ACTUAL_NATIVE_ARGUMENT_FIXTURE[0]["url"].split("?args=")[0]
        prefix["children"] = [{"nodeType": "Arguments", "name": row["display"],
                               "nodeIdentifierURL": row["url"], "result": "Passed"}
                              for row in ACTUAL_NATIVE_ARGUMENT_FIXTURE]
        with tempfile.TemporaryDirectory() as temporary:
            path, receipt = self.native_log(Path(temporary))
            values = module.native_argument_records(path, receipt)
            actual = module.reconcile(summary, tree, "fixture-device", runtime, phase,
                                      native_values=values)
        self.assertEqual((actual["status"], actual["actualDefinitions"],
                          actual["actualInvocations"], actual["actualParameterInvocations"]),
                         ("PASS", 2, 9, 8))
        self.assertTrue(actual["originalTupleValuesExactlyReconciled"])

    def test_missing_duplicate_changed_or_flattened_native_values_are_rejected(self):
        for defect in ("missing", "duplicate", "changed", "flattened-newline"):
            rows = copy.deepcopy(ACTUAL_NATIVE_ARGUMENT_FIXTURE)
            if defect == "missing":
                rows.pop()
            elif defect == "duplicate":
                rows[-1] = copy.deepcopy(rows[0])
            else:
                row = next(x for x in rows if "const emoji" in x["nativeStartRecord"])
                row["nativeStartRecord"] = row["nativeStartRecord"].replace(
                    "\ngreeting.toU", " greeting.toU" if defect == "flattened-newline" else "\nchanged.toU")
            with self.subTest(defect=defect), tempfile.TemporaryDirectory() as temporary:
                path, receipt = self.native_log(Path(temporary), rows)
                with self.assertRaises(RuntimeError):
                    module.native_argument_records(path, receipt)

    def test_log_path_bytes_and_digest_remain_bound_to_own_receipt(self):
        for defect in ("path", "bytes", "sha256"):
            with self.subTest(defect=defect), tempfile.TemporaryDirectory() as temporary:
                path, receipt = self.native_log(Path(temporary))
                receipt[defect] = (str(path) + ".other" if defect == "path"
                                   else receipt["bytes"] + 1 if defect == "bytes" else "0" * 64)
                with self.assertRaises(RuntimeError):
                    module.native_argument_records(path, receipt)

    def test_unknown_abbreviated_and_ambiguous_displays_are_rejected(self):
        values = tuple(tuple(x["values"]) for x in ACTUAL_NATIVE_ARGUMENT_FIXTURE)
        emoji = next(x for x in ACTUAL_NATIVE_ARGUMENT_FIXTURE if "const emoji" in x["display"])
        for display in ("...", emoji["display"] + " trailing",
                        emoji["display"].replace("greeting.toU", "greeting.to…"),
                        emoji["display"].replace('"😀"', '\\"😀\\"')):
            with self.subTest(display=display), self.assertRaises(RuntimeError):
                module.argument_triple(display, native_values=values)
        first = ACTUAL_NATIVE_ARGUMENT_FIXTURE[0]
        with self.assertRaises(RuntimeError):
            module.argument_triple(first["display"], native_values=values + (tuple(first["values"]),))

    def test_partial_nested_extra_and_oversized_native_records_are_rejected(self):
        first = ACTUAL_NATIVE_ARGUMENT_FIXTURE[0]["nativeStartRecord"]
        for suffix in ('◇ Test case passing 3 arguments beforeCaret → "unfinished',
                       '◇ Test case passing 3 arguments beforeCaret → "nested\n' + first,
                       first,
                       '◇ Test case passing 3 arguments beforeCaret → "' + "x" * 8193):
            with self.subTest(suffix=suffix[:80]), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                path, _ = self.native_log(root)
                path.write_bytes(path.read_bytes() + suffix.encode())
                raw = path.read_bytes()
                receipt = {"path": str(path), "bytes": len(raw),
                           "sha256": module.hashlib.sha256(raw).hexdigest()}
                with self.assertRaises(RuntimeError):
                    module.native_argument_records(path, receipt)

if __name__ == "__main__":
    unittest.main()
