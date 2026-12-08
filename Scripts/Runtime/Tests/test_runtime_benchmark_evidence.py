from __future__ import annotations

import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).parents[1] / "runtime_benchmark_evidence.py"
SPEC = importlib.util.spec_from_file_location("runtime_benchmark_evidence", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
evidence = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(evidence)


class RuntimeBenchmarkEvidenceTests(unittest.TestCase):
    """Synthetic validator controls only; these are never engine benchmarks."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.manifest = {"schemaVersion": 1, "campaignID": "validator-control-only", "sourceSHA": "a" * 40,
                         "matrix": [], "observations": [], "comparisons": []}

    def artifact(self, name, value, raw=False):
        data = value.encode() if raw else json.dumps(value).encode()
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return {"path": name, "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}

    def row(self, identity="before", variant="baseline", short=True):
        row = {"id": identity, "engineID": "hanlin.node", "workloadID": "json",
               "consumer": "hanlin-ai",
               "variant": variant, "cacheState": "warm", "concurrency": 1,
               "measurementClass": "short" if short else "long"}
        self.manifest["matrix"].append(row)
        return row

    def measured(self, identity="before", variant="baseline", physical=True, short=True, offset=0):
        self.row(identity, variant, short)
        observed = {"id": identity, "status": "EXECUTED", "collector": "unit-test-fixture-only",
                    "evidenceKind": "raw-execution", "independentInvocations": True, "clock": "monotonic",
                    "environment": {"kind": "physical" if physical else "host", "platform": "iPadOS" if physical else "macOS",
                                    "osVersion": "fixture", "hardwareModel": "fixture", "architecture": "arm64",
                                    "toolchain": "fixture", "deviceIdentitySHA256": "b" * 64},
                    "build": {"product": "hanlin-ai", "configuration": "Release", "buildID": "fixture",
                              "sourceSHA": "a" * 40, "artifactSHA256": "c" * 64, "variant": variant},
                    "engine": {"id": "hanlin.node", "version": "fixture", "sourceURL": "https://example.invalid/fixture",
                               "sourceSHA": "d" * 40, "binarySHA256": "e" * 64, "provenanceKind": "upstream-git"},
                    "workload": {"id": "json", "version": "fixture", "inputSHA256": "f" * 64,
                                 "argumentsSHA256": "1" * 64, "expectedOutputSHA256": "2" * 64}}
        samples = []
        for i in range(35 if short else 10):
            samples.append({"rowID": identity, "concurrency": 1, "sampleID": f"{identity}/sample-{i}",
                            "invocationID": f"{identity}/invocation-{i}", "sequence": 2 * i + offset,
                            "phase": "warmup" if i < 5 else "timed", "roundID": str(i - 5),
                            "wallMs": float(i + 1), "status": "passed", "outputSHA256": "2" * 64,
                            "conditions": {"thermalState": "nominal", "powerState": "battery", "networkState": "offline",
                                           "cacheState": "warm", "lowPowerMode": False, "batteryPercent": 80},
                            "unavailableMetrics": {key: "Not collected by this validator fixture" for key in evidence.METRICS}})
        observed["rawSamples"] = self.artifact(identity + ".jsonl", "\n".join(json.dumps(s) for s in samples), True)
        if physical:
            common = {"status": "EXECUTED_PASS", "artifactSHA256": "c" * 64, "sourceSHA": "a" * 40}
            observed["deviceReceipt"] = self.artifact(identity + "-device.json", dict(common, physical=True,
                                                       platform="iPadOS", deviceIdentitySHA256="b" * 64))
            observed["signingReceipt"] = self.artifact(identity + "-signing.json", dict(common,
                                                        verificationCommand="fixture-only", signedExecutableSHA256="3" * 64))
        self.manifest["observations"].append(observed)
        return observed, samples

    def rewrite_samples(self, observed, samples):
        observed["rawSamples"] = self.artifact(observed["id"] + ".jsonl", "\n".join(json.dumps(s) for s in samples), True)

    def collect(self):
        path = self.root / "manifest.json"
        path.write_text(json.dumps(self.manifest))
        return evidence.collect(path)

    def test_missing_and_explicit_not_run_have_no_statistics(self):
        self.row()
        self.row("after", "candidate-on")
        self.manifest["observations"] = [{"id": "after", "status": "NOT_RUN", "reason": "No device run"}]
        report = self.collect()
        self.assertEqual(report["status"], "INCOMPLETE")
        self.assertEqual([r["status"] for r in report["rows"]], ["MISSING", "NOT_RUN"])
        self.assertTrue(all(r["wallMs"] is None for r in report["rows"]))
        self.assertFalse(report["eligibleToChangeRouting"])

    def test_raw_counts_statistics_and_unavailable_energy_are_preserved(self):
        self.measured()
        result = self.collect()["rows"][0]
        self.assertEqual(result["status"], "MEASURED")
        self.assertEqual((result["warmupCount"], result["timedCount"]), (5, 30))
        self.assertEqual(result["wallMs"]["median"], 20.5)
        self.assertEqual(result["wallMs"]["p95"], 34)
        self.assertAlmostEqual(result["wallMs"]["variance"], 77.5)
        self.assertEqual(result["metrics"]["energyJoules"]["status"], "UNAVAILABLE")
        self.assertIsNone(result["metrics"]["energyJoules"]["statistics"])

    def test_long_tasks_require_five_timed_samples(self):
        observed, samples = self.measured(short=False)
        self.assertEqual(self.collect()["rows"][0]["status"], "MEASURED")
        self.rewrite_samples(observed, samples[:-1])
        self.assertEqual(self.collect()["rows"][0]["status"], "INSUFFICIENT_SAMPLES")

    def test_short_tasks_require_thirty_timed_and_five_warmup_samples(self):
        observed, samples = self.measured()
        self.rewrite_samples(observed, samples[1:])
        self.assertEqual(self.collect()["rows"][0]["status"], "INSUFFICIENT_SAMPLES")
        self.rewrite_samples(observed, samples[:-1])
        self.assertEqual(self.collect()["rows"][0]["status"], "INSUFFICIENT_SAMPLES")

    def test_tampered_raw_file_is_rejected(self):
        observed, _ = self.measured()
        (self.root / observed["rawSamples"]["path"]).write_text("{}\n")
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_duplicate_invocation_is_not_independent(self):
        observed, samples = self.measured()
        samples[-1]["invocationID"] = samples[-2]["invocationID"]
        self.rewrite_samples(observed, samples)
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_output_mismatch_and_crash_are_failures(self):
        observed, samples = self.measured()
        samples[-1]["outputSHA256"] = "9" * 64
        samples[-2]["status"] = "crashed"
        self.rewrite_samples(observed, samples)
        report = self.collect()
        self.assertEqual(report["status"], "FAILED")
        self.assertEqual(report["rows"][0]["failureCount"], 2)

    def test_missing_metric_cannot_be_silently_zero_filled(self):
        observed, samples = self.measured()
        del samples[-1]["unavailableMetrics"]["energyJoules"]
        self.rewrite_samples(observed, samples)
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_missing_or_mismatched_physical_signing_receipt_rejected(self):
        observed, _ = self.measured()
        del observed["signingReceipt"]
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_candidate_source_must_match_campaign(self):
        observed, _ = self.measured("after", "candidate-off")
        observed["build"]["sourceSHA"] = "0" * 40
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_consumer_cannot_be_relabelled(self):
        observed, _ = self.measured()
        observed["build"]["product"] = "hanlin-miniapps"
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_mock_samples_cannot_be_admitted(self):
        observed, _ = self.measured()
        observed["evidenceKind"] = "validator-fixture"
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_macos_measurements_cannot_establish_ipad_comparison(self):
        self.measured(physical=False)
        self.measured("after", "candidate-on", physical=False, offset=1)
        self.manifest["comparisons"] = [{"id": "comparison", "baseline": "before", "candidate": "after"}]
        report = self.collect()
        self.assertEqual(report["rows"][0]["status"], "MEASURED")
        self.assertFalse(report["rows"][0]["physicalDeviceEvidence"])
        self.assertEqual(report["comparisons"][0]["status"], "NOT_COMPARABLE")

    def test_paired_physical_comparison_is_descriptive_not_routing_approval(self):
        self.measured()
        self.measured("after", "candidate-on", offset=1)
        self.manifest["comparisons"] = [{"id": "comparison", "baseline": "before", "candidate": "after"}]
        report = self.collect()
        self.assertEqual(report["comparisons"][0]["status"], "MEASURED_COMPARISON")
        self.assertEqual(report["comparisons"][0]["p95DeltaPercent"], 0.0)
        self.assertEqual(report["comparisons"][0]["routingDecision"], "UNCHANGED")
        self.assertEqual(report["physicalAcceptance"], "NOT_ESTABLISHED_BY_INTAKE")

    def test_non_alternating_measurements_are_not_comparable(self):
        self.measured()
        observed, samples = self.measured("after", "candidate-on", offset=100)
        self.manifest["comparisons"] = [{"id": "comparison", "baseline": "before", "candidate": "after"}]
        self.assertEqual(self.collect()["comparisons"][0]["status"], "NOT_COMPARABLE")

    def test_fixture_or_device_mismatch_prevents_comparison(self):
        self.measured()
        observed, _ = self.measured("after", "candidate-on", offset=1)
        observed["workload"]["inputSHA256"] = "8" * 64
        self.manifest["comparisons"] = [{"id": "comparison", "baseline": "before", "candidate": "after"}]
        self.assertEqual(self.collect()["comparisons"][0]["status"], "NOT_COMPARABLE")

    def test_escaping_and_symlink_evidence_paths_are_rejected(self):
        observed, _ = self.measured()
        original = copy.deepcopy(observed["rawSamples"])
        for name in ["../outside.jsonl", "/tmp/outside.jsonl", "a/../../outside.jsonl"]:
            observed["rawSamples"]["path"] = name
            self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")
        (self.root / "alias.jsonl").symlink_to(self.root / original["path"])
        observed["rawSamples"] = dict(original, path="alias.jsonl")
        self.assertEqual(self.collect()["rows"][0]["status"], "INVALID_EVIDENCE")

    def test_duplicate_matrix_ids_and_unavailable_without_evidence_rejected(self):
        self.row()
        self.manifest["matrix"].append(copy.deepcopy(self.manifest["matrix"][0]))
        with self.assertRaises(evidence.EvidenceError):
            self.collect()
        self.manifest["matrix"].pop()
        self.manifest["observations"] = [{"id": "before", "status": "UNAVAILABLE", "reason": "assertion only"}]
        with self.assertRaises(evidence.EvidenceError):
            self.collect()

    def test_nonfinite_json_and_duplicate_keys_are_rejected(self):
        for content in ['{"schemaVersion":1,"schemaVersion":1}', '{"schemaVersion":1,"bad":NaN}']:
            path = self.root / "manifest.json"
            path.write_text(content)
            with self.assertRaises(evidence.EvidenceError):
                evidence.collect(path)

    def test_existing_runner_evidence_only_mode_never_starts_xcode(self):
        self.row()
        path = self.root / "manifest.json"
        path.write_text(json.dumps(self.manifest))
        result = subprocess.run([sys.executable, str(SCRIPT.with_name("run_runtime_tooling_acceptance.py")),
                                 "--benchmark-evidence", str(path), "--output-dir", str(self.root / "out")],
                                capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertTrue((self.root / "out/runtime-benchmark-evidence.json").exists())
        self.assertFalse((self.root / "out/phases").exists())
        self.assertNotIn("Starting Phase", result.stdout)


    def test_oversized_manifest_is_rejected_before_read(self):
        path = self.root / "huge-manifest.json"
        with path.open("wb") as stream:
            stream.truncate(evidence.MAX_MANIFEST_BYTES + 1)
        with self.assertRaisesRegex(evidence.EvidenceError, "size limit"):
            evidence.collect(path)

    def test_oversized_raw_artifact_is_rejected_before_read(self):
        observed, _ = self.measured()
        path = self.root / observed["rawSamples"]["path"]
        with path.open("wb") as stream:
            stream.truncate(evidence.MAX_RAW_BYTES + 1)
        report = self.collect()
        self.assertEqual(report["rows"][0]["status"], "INVALID_EVIDENCE")
        self.assertIn("size limit", report["rows"][0]["reason"])

    def test_declared_size_must_match_stat_before_hashing(self):
        observed, _ = self.measured()
        observed["rawSamples"]["bytes"] = 1
        report = self.collect()
        self.assertEqual(report["rows"][0]["status"], "INVALID_EVIDENCE")
        self.assertIn("byte count", report["rows"][0]["reason"])

    def test_oversized_receipt_is_rejected(self):
        observed, _ = self.measured()
        path = self.root / observed["deviceReceipt"]["path"]
        with path.open("wb") as stream:
            stream.truncate(evidence.MAX_RECEIPT_BYTES + 1)
        report = self.collect()
        self.assertEqual(report["rows"][0]["status"], "INVALID_EVIDENCE")
        self.assertIn("size limit", report["rows"][0]["reason"])

    def test_oversized_jsonl_record_is_rejected(self):
        observed, samples = self.measured()
        samples[0]["unusedPadding"] = "x" * (evidence.MAX_RECORD_BYTES + 1)
        self.rewrite_samples(observed, samples)
        report = self.collect()
        self.assertEqual(report["rows"][0]["status"], "INVALID_EVIDENCE")
        self.assertIn("record size limit", report["rows"][0]["reason"])

    def test_malformed_and_unknown_comparisons_raise_evidence_error(self):
        self.row()
        for item in [None, [], "bad", {"id": "c", "baseline": "before", "candidate": "missing"}]:
            with self.subTest(item=item):
                self.manifest["comparisons"] = [item]
                with self.assertRaises(evidence.EvidenceError):
                    self.collect()

    def test_duplicate_comparison_ids_raise_evidence_error(self):
        self.row()
        self.row("after", "candidate-on")
        item = {"id": "c", "baseline": "before", "candidate": "after"}
        self.manifest["comparisons"] = [item, item]
        with self.assertRaises(evidence.EvidenceError):
            self.collect()


if __name__ == "__main__":
    unittest.main()
