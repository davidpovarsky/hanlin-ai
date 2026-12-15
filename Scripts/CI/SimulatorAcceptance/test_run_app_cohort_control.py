"""Cohort scheduling controls only; synthetic results are not native UI proof."""
from __future__ import annotations

import copy
import itertools
import json
import os
import plistlib
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import gate
import run_app


class CohortControlTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.evidence = Path(self.temp.name)
        self.policy = gate.read(gate.POLICY_PATH)
        self.plan = {"candidate_source_sha": "a" * 40, "build_number": "149203",
                     "contract_sha256": "b" * 64, "release_eligible": True, "coverage_gaps": [],
                     "variants": [{"id": family + "-" + locale, "family": family, "locale": locale,
                                   "selectors": ["AI_HLYUITests/SyntheticControl/testCase" + str(i)
                                                 for i in range(count)]}
                                  for family, locale, count in
                                  [("iPhone", "en", 7), ("iPhone", "he", 6),
                                   ("iPad", "en", 8), ("iPad", "he", 7)]]}
        self.original = copy.deepcopy(self.plan)
        self.order = "iPad-en,iPhone-en,iPad-he,iPhone-he"

    def summary(self, statuses=None, errors=None):
        statuses = statuses or {}
        return {"cases": [{"variant": variant["id"], "selector": selector,
                           "status": statuses.get(variant["id"], "EXECUTED_PASS")}
                          for variant in self.plan["variants"] for selector in variant["selectors"]],
                "errors": errors or []}

    def scheduler(self, *, fail_fast=True):
        variants = run_app.ordered_variants(self.plan, self.order)
        record = run_app.start_cohort_execution(self.evidence, self.plan, variants, fail_fast)
        return variants, record

    def test_default_retains_original_order_and_original_selector_objects(self):
        ordered = run_app.ordered_variants(self.plan, None)
        self.assertEqual(ordered, self.plan["variants"])
        for actual, original in zip(ordered, self.plan["variants"]):
            self.assertIs(actual, original)
            self.assertIs(actual["selectors"], original["selectors"])
        self.assertEqual(self.plan, self.original)

    def test_every_full_permutation_retains_all_twenty_eight_frozen_obligations(self):
        by_id = {variant["id"]: variant for variant in self.plan["variants"]}
        for order in itertools.permutations(by_id):
            with self.subTest(order=order):
                ordered = run_app.ordered_variants(self.plan, ",".join(order))
                self.assertEqual([variant["id"] for variant in ordered], list(order))
                self.assertEqual(sum(len(variant["selectors"]) for variant in ordered), 28)
                for variant in ordered:
                    self.assertIs(variant, by_id[variant["id"]])
        self.assertEqual(self.plan, self.original)

    def test_missing_duplicate_unknown_extra_empty_or_whitespace_order_is_rejected(self):
        invalid = ["iPad-en", "", self.order + ",", self.order + ",unknown",
                   "iPad-en,iPhone-en,iPad-he,iPad-he",
                   self.order.replace("iPhone-he", "unknown"),
                   self.order.replace("iPhone-en", " iPhone-en")]
        for order in invalid:
            with self.subTest(order=order), self.assertRaises(gate.GateError):
                run_app.ordered_variants(self.plan, order)

    def test_invalid_frozen_identities_are_rejected_even_without_an_override(self):
        for variants in [[], [self.plan["variants"][0]] * 2]:
            with self.subTest(variants=variants), self.assertRaises(gate.GateError):
                run_app.ordered_variants(dict(self.plan, variants=variants), None)

    def test_invalid_cli_order_is_rejected_before_any_native_command(self):
        env = {"UI_ACCEPTANCE_EVIDENCE": str(self.evidence), "BUILD_NUMBER": "149203"}
        with mock.patch.dict(os.environ, env), \
                mock.patch.object(gate, "read", side_effect=[self.policy, self.plan]), \
                mock.patch.object(run_app, "command") as command, \
                self.assertRaises(gate.GateError):
            run_app.main(["--cohort-order", "iPad-en", "--fail-fast-cohorts"])
        command.assert_not_called()

    def test_first_failed_cohort_stops_and_all_remaining_cases_stay_not_run(self):
        variants, record = self.scheduler()
        visited = []
        with mock.patch.object(gate, "summarize", return_value=self.summary({"iPad-en": "FAILED"})) as summarize:
            for variant in run_app.pending_cohorts(variants, record):
                visited.append(variant["id"])
                run_app.checkpoint_cohort(self.evidence, self.plan, self.policy, variant, record, [])
        self.assertEqual(visited, ["iPad-en"])
        self.assertEqual(record["stopped_after"], "iPad-en")
        self.assertEqual([row["status"] for row in record["variants"]],
                         ["FAILED", "NOT_RUN", "NOT_RUN", "NOT_RUN"])
        self.assertEqual(sum(len(row["selectors"]) for row in record["variants"][1:]), 20)
        self.assertIs(summarize.call_args.args[1], self.plan)
        self.assertEqual(self.plan, self.original)
        self.assertEqual(gate.read(self.evidence / "cohort-execution.json"), record)

    def test_all_passing_cohorts_execute_full_order_without_shrinking_frozen_plan(self):
        variants, record = self.scheduler()
        visited = []
        with mock.patch.object(gate, "summarize", return_value=self.summary()):
            for variant in run_app.pending_cohorts(variants, record):
                visited.append(variant["id"])
                run_app.checkpoint_cohort(self.evidence, self.plan, self.policy, variant, record, [])
        self.assertEqual(visited, self.order.split(","))
        self.assertIsNone(record["stopped_after"])
        self.assertTrue(all(row["status"] == "EXECUTED_PASS" for row in record["variants"]))
        self.assertEqual(self.plan, self.original)

    def test_default_non_fail_fast_mode_continues_after_failed_cohort(self):
        variants, record = self.scheduler(fail_fast=False)
        visited = []
        with mock.patch.object(gate, "summarize", return_value=self.summary({"iPad-en": "FAILED"})):
            for variant in run_app.pending_cohorts(variants, record):
                visited.append(variant["id"])
                run_app.checkpoint_cohort(self.evidence, self.plan, self.policy, variant, record, [])
        self.assertEqual(visited, self.order.split(","))
        self.assertIsNone(record["stopped_after"])
        self.assertEqual(record["variants"][0]["status"], "FAILED")

    def test_recording_failure_stops_even_when_native_cases_report_pass(self):
        variants, record = self.scheduler()
        with mock.patch.object(gate, "summarize", return_value=self.summary()):
            run_app.checkpoint_cohort(self.evidence, self.plan, self.policy, variants[0], record,
                                      [{"variant": "iPad-en", "error": "original capture failed"}])
        self.assertEqual(record["stopped_after"], "iPad-en")
        self.assertEqual(record["variants"][0]["status"], "FAILED")
        self.assertTrue(record["variants"][0]["recording_failed"])

    def test_skipped_missing_or_unproven_cases_cannot_continue_as_passing_cohort(self):
        for status, errors in [("SKIPPED", []), ("NOT_RUN", []), ("BLOCKED", []),
                               ("EXECUTED_PASS", ["iPad-en: Original device provenance mismatch"]),
                               ("EXECUTED_PASS", ["iPad-en: UI process exited 65"])]:
            with self.subTest(status=status, errors=errors), tempfile.TemporaryDirectory() as folder:
                evidence = Path(folder)
                variants = run_app.ordered_variants(self.plan, self.order)
                record = run_app.start_cohort_execution(evidence, self.plan, variants, True)
                with mock.patch.object(gate, "summarize", return_value=self.summary({"iPad-en": status}, errors)):
                    run_app.checkpoint_cohort(evidence, self.plan, self.policy, variants[0], record, [])
                self.assertEqual(record["stopped_after"], "iPad-en")
                self.assertEqual(record["variants"][0]["status"], "BLOCKED")

    def test_execution_ledger_cannot_replace_raw_evidence_or_make_not_run_cases_pass(self):
        variants, record = self.scheduler()
        for row in record["variants"]:
            row["status"] = "EXECUTED_PASS"
        gate.write(self.evidence / "cohort-execution.json", record)
        result = gate.summarize(self.evidence, self.plan, self.policy)
        self.assertEqual(result["status"], "BLOCKED")
        self.assertEqual(result["counts"]["NOT_RUN"], 28)
        self.assertEqual(result["counts"]["EXECUTED_PASS"], 0)

    def test_main_dispatch_stops_after_original_cleanup_and_keeps_full_verification(self):
        for recording_fails in (False, True):
            with self.subTest(recording_fails=recording_fails), tempfile.TemporaryDirectory() as temp:
                root = Path(temp); evidence = root / "evidence"; evidence.mkdir()
                repo = root / "repo"; repo.mkdir()
                derived = root / "derived"
                app = derived / "Build/Products/Release-iphonesimulator/AI_Hanlin.app"
                app.mkdir(parents=True)
                (app / "Info.plist").write_bytes(plistlib.dumps({
                    "CFBundleIdentifier": self.policy["app_bundle_id"], "CFBundleVersion": "149203"}))
                gate.write(evidence / "plan.json", self.plan)
                original_plan = (evidence / "plan.json").read_bytes()
                runtime = "com.apple.CoreSimulator.SimRuntime.iOS-27-0"
                device = "11111111-1111-4111-8111-111111111111"
                inventory = {"runtimes": [{"identifier": runtime, "version": "27.0", "isAvailable": True}],
                             "devicetypes": [{"name": "iPad Control", "identifier": "synthetic-ipad-control"},
                                             {"name": "iPhone Control", "identifier": "synthetic-iphone-control"}],
                             "devices": {runtime: []}}
                events = []
                def command(argv, **kwargs):
                    if argv == ["xcodebuild", "-version"]: return "Xcode 27.2"
                    if argv == ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"]: return "27.2"
                    if argv == ["xcrun", "swift", "--version"]: return "synthetic Swift control"
                    if argv == ["sw_vers"]: return "synthetic macOS control"
                    if argv == ["xcrun", "simctl", "list", "-j"]: return json.dumps(inventory)
                    if argv[:3] == ["xcrun", "simctl", "create"]:
                        events.append(("create", argv[3]))
                        return device
                    self.fail("Unexpected native command: " + repr(argv))
                def logged(argv, path, *args, **kwargs):
                    path.write_text("synthetic scheduler-control evidence only")
                    events.append(("logged", list(argv)))
                    return 65 if "test-without-building" in argv else 0
                def summarize(*args):
                    events.append(("summarize", None))
                    statuses = {variant["id"]: "NOT_RUN" for variant in self.plan["variants"]}
                    if not recording_fails: statuses["iPad-en"] = "FAILED"
                    return self.summary(statuses)
                recording = mock.Mock()
                if recording_fails: recording.start.side_effect = RuntimeError("synthetic recording failure")
                snapshot = {"source_sha": self.plan["candidate_source_sha"],
                            "source_tree": "c" * 40, "prepared_sha256": {}}
                with mock.patch.dict(os.environ, {"UI_ACCEPTANCE_EVIDENCE": str(evidence), "BUILD_NUMBER": "149203"}), \
                        mock.patch.object(run_app.Path, "cwd", return_value=repo), \
                        mock.patch.object(run_app.platform, "system", return_value="Darwin"), \
                        mock.patch.object(gate, "git", return_value=self.plan["candidate_source_sha"]), \
                        mock.patch.object(run_app, "command", side_effect=command), \
                        mock.patch.object(run_app, "managed_execution", return_value=([], None)), \
                        mock.patch.object(run_app, "build_arguments", return_value=["-configuration", "Release"]), \
                        mock.patch.object(run_app, "snapshot", return_value=snapshot), \
                        mock.patch.object(run_app, "capture_settings"), \
                        mock.patch.object(run_app, "logged", side_effect=logged), \
                        mock.patch.object(run_app, "require_fresh_app_container"), \
                        mock.patch.object(run_app, "Recording", return_value=recording), \
                        mock.patch.object(gate, "summarize", side_effect=summarize), \
                        mock.patch.object(gate, "verify", side_effect=gate.GateError("Full original matrix did not pass")) as verify, \
                        mock.patch.object(run_app.subprocess, "run") as external, \
                        self.assertRaisesRegex(gate.GateError, "Actual cohort recording failed" if recording_fails else "Full original matrix did not pass"):
                    run_app.main(["--derived-data", str(derived), "--cohort-order", self.order,
                                  "--fail-fast-cohorts"])
                external.assert_not_called()
                if recording_fails:
                    verify.assert_not_called()  # Original recording gate rejects before full verification.
                else:
                    verify.assert_called_once_with(evidence.resolve(), "149203", self.plan["candidate_source_sha"])
                self.assertEqual((evidence / "plan.json").read_bytes(), original_plan)
                self.assertEqual([event for event in events if event[0] == "create"],
                                 [("create", "Hanlin-App-Acceptance-iPad-en")])
                shutdown = next(i for i, event in enumerate(events)
                                if event[0] == "logged" and event[1][:3] == ["xcrun", "simctl", "shutdown"])
                checkpoint = next(i for i, event in enumerate(events) if event[0] == "summarize")
                self.assertLess(shutdown, checkpoint)
                executions = [event[1] for event in events
                              if event[0] == "logged" and "test-without-building" in event[1]]
                self.assertEqual(len(executions), 0 if recording_fails else 1)
                if executions:
                    actual = [arg for arg in executions[0] if arg.startswith("-only-testing:")]
                    original = self.plan["variants"][2]["selectors"]
                    self.assertEqual(actual, ["-only-testing:" + selector for selector in original])
                record = gate.read(evidence / "cohort-execution.json")
                self.assertEqual(record["stopped_after"], "iPad-en")
                self.assertEqual([row["status"] for row in record["variants"]],
                                 ["FAILED", "NOT_RUN", "NOT_RUN", "NOT_RUN"])

    def test_existing_execution_ledger_is_never_overwritten(self):
        variants, record = self.scheduler()
        original = (self.evidence / "cohort-execution.json").read_bytes()
        with self.assertRaises(gate.GateError):
            run_app.start_cohort_execution(self.evidence, self.plan, variants, True)
        self.assertEqual((self.evidence / "cohort-execution.json").read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
