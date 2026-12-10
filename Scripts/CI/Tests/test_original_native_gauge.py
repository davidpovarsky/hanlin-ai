"""Portable Gauge admission fixtures only; these never execute Apple tools."""
from __future__ import annotations

import copy
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/CI/IntegrationValidation"))
import run_original_native as native
from original_native import gauge

CONTRACT = gauge.load_contract()
OWNER = {"udid": "01020304-0506-0708-090A-0B0C0D0E0F10"}
SIMULATOR = CONTRACT["simulator"]


def case_fixture():
    """The observed ordinary Swift Testing shape, with synthetic fixture IDs."""
    target, identifier = gauge.SELECTOR.split("/", 1)
    url = "controller-fixture://Gauge/one-case"
    case = {"nodeType": "Test Case", "nodeIdentifier": identifier, "nodeIdentifierURL": url,
            "result": "Passed", "durationInSeconds": 0.25, "children": []}
    tree = {"testNodes": [{"nodeType": "Unit test bundle", "name": target, "children": [case]}]}
    device = {"deviceId": OWNER["udid"], "osVersion": SIMULATOR["version"],
              "osBuildNumber": SIMULATOR["build"]}
    counts = {"passedTests": 1, "failedTests": 0, "skippedTests": 0, "expectedFailures": 0}
    summary = {"totalTestCount": 1, **counts, "devicesAndConfigurations": [{"device": device, **counts}]}
    leaf = {"nodeType": "Test Plan Configuration", "nodeIdentifier": "1", "nodeIdentifierURL": url,
            "result": "Passed", "durationInSeconds": 0.25}
    detail = {"testIdentifier": identifier, "testIdentifierURL": url, "testResult": "Passed",
              "testDescription": "Test case with 1 run", "durationInSeconds": 0.25,
              "devices": [device], "testRuns": [{"nodeType": "Device", "nodeIdentifier": OWNER["udid"],
                                                "result": "Passed", "children": [leaf]}]}
    return summary, tree, detail, {"exitCode": 0, "status": "PASSED"}


def reconcile(values):
    summary, tree, detail, phase = values
    return gauge.reconcile(summary, tree, detail, OWNER, SIMULATOR, phase)


class OriginalGaugeNativeTests(unittest.TestCase):
    def test_original_phase_flags_and_old87_contract_remain_distinct(self):
        old = native.load_contract()
        self.assertEqual((len(old["expectedTests"]), sum(x["invocations"] for x in old["expectedTests"])), (66, 87))
        self.assertEqual(CONTRACT["ios"], gauge.selected_ios(old["ios"], ["-only-testing:" + gauge.SELECTOR]))
        self.assertEqual(CONTRACT["packageManifestSHA256"], "b9a0f78cdd43aab5af95e5fb2923fad23b6876e94c71b714e5493a394d002b82")
        self.assertNotEqual(CONTRACT["sourceTrees"], old["sourceTrees"])
        self.assertEqual(len(CONTRACT["expectedTests"]), 1)

    def test_only_explicit_current_hosted_gauge_dispatch_is_admitted(self):
        environment = {"GITHUB_ACTIONS": "true", "GITHUB_EVENT_NAME": "workflow_dispatch",
                       "GITHUB_RUN_ID": "123", "GITHUB_RUN_ATTEMPT": "1", "GITHUB_SHA": "a" * 40}
        inputs = {"target_validation_group": native.GROUP, "exact_test_selector": gauge.MODE}
        gauge.admit_request(environment, inputs)
        for change in ("old-scope", "other-group", "extra-build", "not-hosted", "missing-run"):
            with self.subTest(change=change):
                env, values = dict(environment), dict(inputs)
                if change == "old-scope": values["exact_test_selector"] = native.MODE
                elif change == "other-group": values["target_validation_group"] = "default"
                elif change == "extra-build": values["testflight_upload"] = True
                elif change == "not-hosted": env["GITHUB_ACTIONS"] = "false"
                else: env["GITHUB_RUN_ID"] = ""
                with self.assertRaises(native.AdmissionError): gauge.admit_request(env, values)

    def test_positive_same_case_configuration_leaf_is_one_real_invocation(self):
        result = reconcile(case_fixture())
        self.assertTrue(result["acceptancePassed"])
        self.assertEqual((result["actualDefinitions"], result["actualInvocations"], result["parameterInvocations"]), (1, 1, 0))
        self.assertFalse(result["old87AcceptanceClaimed"])

    def test_empty_duplicate_unexpected_or_argument_cases_are_rejected(self):
        for change in ("empty", "duplicate", "unexpected", "arguments", "parent-only"):
            with self.subTest(change=change):
                values = case_fixture(); nodes = values[1]["testNodes"][0]["children"]
                if change == "empty": nodes.clear()
                elif change == "duplicate": nodes.append(copy.deepcopy(nodes[0]))
                elif change == "unexpected": nodes[0]["nodeIdentifier"] = "otherMethod()"
                elif change == "arguments": nodes[0]["children"] = [{"nodeType": "Arguments", "result": "Passed"}]
                else: nodes[0]["nodeType"] = "Test Suite"
                with self.assertRaises(native.AdmissionError): reconcile(values)

    def test_skip_failure_zero_duration_wrong_identity_and_parent_credit_fail(self):
        for change in ("skip", "failure", "zero", "nan", "native65", "stopped", "wrong-url", "wrong-device",
                       "wrong-build", "extra-config", "nonterminal", "wrong-summary", "missing-detail"):
            with self.subTest(change=change):
                values = case_fixture(); summary, tree, detail, phase = values
                case = tree["testNodes"][0]["children"][0]
                leaf = detail["testRuns"][0]["children"][0]
                if change in ("skip", "failure"):
                    outcome = "Skipped" if change == "skip" else "Failed"
                    case["result"] = detail["testResult"] = outcome
                elif change in ("zero", "nan"):
                    value = 0 if change == "zero" else float("nan")
                    case["durationInSeconds"] = detail["durationInSeconds"] = leaf["durationInSeconds"] = value
                elif change == "native65": phase["exitCode"] = 65
                elif change == "stopped": phase["stopReason"] = "BOUNDED_CONTROLLER_TIMEOUT"
                elif change == "wrong-url": detail["testIdentifierURL"] = "controller-fixture://other"
                elif change == "wrong-device": summary["devicesAndConfigurations"][0]["device"]["deviceId"] = "other"
                elif change == "wrong-build": summary["devicesAndConfigurations"][0]["device"]["osBuildNumber"] = "other"
                elif change == "extra-config": detail["testRuns"][0]["children"].append(copy.deepcopy(leaf))
                elif change == "nonterminal": leaf["children"] = [{"nodeType": "Test Case Run", "result": "Passed"}]
                elif change == "wrong-summary": summary["passedTests"] = 0
                else: detail["testRuns"] = []
                with self.assertRaises(native.AdmissionError): reconcile(values)

    def test_resolver_changes_bind_both_source_versions_and_documented_generators(self):
        path, generated = "Packages/HanlinPlatform/Sources/Original.swift", "Package.swift"
        before = {path: "a" * 64, generated: "b" * 64}
        after = {path: "c" * 64, generated: "d" * 64}
        report = {"schemaVersion": 1, "status": "applied-awaiting-native-build",
                  "changes": [{"path": path, "beforeSHA256": before[path], "afterSHA256": after[path]}]}
        result = gauge.validate_prepared_changes(report, before, after, set(after), [generated])
        self.assertEqual(set(result), set(after))
        self.assertEqual(result[generated]["authority"], "original-post-apply-generator")
        for change in ("failed", "duplicate", "before", "after", "unexplained", "missing", "unsafe"):
            with self.subTest(change=change):
                broken, current, dirty = copy.deepcopy(report), dict(after), set(after)
                if change == "failed": broken["status"] = "failed-inputs-restored"
                elif change == "duplicate": broken["changes"].append(copy.deepcopy(broken["changes"][0]))
                elif change == "before": broken["changes"][0]["beforeSHA256"] = "e" * 64
                elif change == "after": current[path] = "e" * 64
                elif change == "unexplained": dirty.add("other.swift")
                elif change == "missing": dirty.remove(path)
                else: broken["changes"][0]["path"] = "../outside"
                with self.assertRaises(native.AdmissionError):
                    gauge.validate_prepared_changes(broken, before, current, dirty, [generated])

    def test_prepared_source_snapshot_rejects_post_prepare_tampering(self):
        with tempfile.TemporaryDirectory() as temporary:
            runner = gauge.GaugeRunner.__new__(gauge.GaugeRunner)
            runner.root = Path(temporary).resolve(); runner.package = runner.root / "Packages/HanlinPlatform"
            runner.proof = runner.root / "proof"; runner.proof.mkdir(); runner.package.mkdir(parents=True)
            files = {"Packages/HanlinPlatform/Package.swift": b"manifest\n",
                     "Packages/HanlinPlatform/Package.resolved": b"pins\n",
                     "Packages/HanlinPlatform/Source.swift": b"reviewed\n"}
            runner.git_before = {}
            for path, raw in files.items():
                target = runner.root / path; target.write_bytes(raw)
                blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
                runner.git_before[path] = {"kind": "blob", "mode": "100644", "blob": blob}
            runner.contract = {"preparation": {"anchors": {}},
                "packageManifestSHA256": native.sha_bytes(files["Packages/HanlinPlatform/Package.swift"]),
                "packageLockSHA256": native.sha_bytes(files["Packages/HanlinPlatform/Package.resolved"])}
            runner.prepared = True; runner.data = {"source": "a" * 40}; runner.changes = {}
            runner.execution_context = {}; runner.prepared_artifacts = {}; runner.dirty_paths = lambda: []
            runner.save = lambda: None
            runner.read = lambda argv: (runner.data["source"] + "\n").encode()
            report = runner.proof / "upstream-resolution.json"; report.write_bytes(b"actual resolver receipt\n")
            runner.report_sha256 = native.sha_file(report)
            first = runner.source_snapshot()
            self.assertEqual(len(first["trackedAndAddedInputs"]), 3)
            (runner.package / "Source.swift").write_bytes(b"tampered\n")
            with self.assertRaises(native.AdmissionError): runner.source_snapshot()
            (runner.package / "Source.swift").write_bytes(files["Packages/HanlinPlatform/Source.swift"])
            report.write_bytes(b"different receipt\n")
            with self.assertRaises(native.AdmissionError): runner.source_snapshot()

    def test_original_evidence_descriptor_preserves_every_other_field(self):
        original = {"__xctestrun_metadata__": {"FormatVersion": 2}, "TestConfigurations": [
            {"TestTargets": [{"BlueprintName": "HanlinScriptExtensionsTests", "TestBundlePath": "original-bundle",
                              "EnvironmentVariables": {"ORIGINAL": "value"}}]}]}
        changed = native.evidence_descriptor(original, Path("/owned/raster-evidence"))
        target = changed["TestConfigurations"][0]["TestTargets"][0]
        self.assertEqual(target["EnvironmentVariables"][CONTRACT["rasterEvidence"]["environment"]], "/owned/raster-evidence")
        del target["EnvironmentVariables"]["HANLIN_WIDGET_EVIDENCE_DIR"]
        self.assertEqual(changed, original)
        self.assertEqual(len(CONTRACT["rasterEvidence"]["names"]), 21)

    def test_missing_or_aliased_raster_cannot_claim_delivered_visual_evidence(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            # Deliberately synthetic PNG header bytes exercise evidence admission;
            # no fixture is presented as a native image or visual acceptance.
            raw = b"\x89PNG\r\n\x1a\n" + b"\x00\x00\x00\x0dIHDR" + (20).to_bytes(4, "big") + (10).to_bytes(4, "big") + bytes(32)
            (root / "gauge.png").write_bytes(raw)
            rows = gauge.raster_inventory(root, ["gauge.png"])
            self.assertEqual((rows[0]["width"], rows[0]["height"]), (20, 10))
            with self.assertRaises(native.AdmissionError): gauge.raster_inventory(root, ["gauge.png", "missing.png"])
            (root / "gauge.png").unlink(); (root / "gauge.png").symlink_to("missing.png")
            with self.assertRaises(native.AdmissionError): gauge.raster_inventory(root, ["gauge.png"])


if __name__ == "__main__":
    unittest.main()
