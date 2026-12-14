from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import tempfile
import subprocess
import sys
import unittest

SCRIPT_PATH = Path(__file__).parents[1] / "analyze_performance_results.py"

SPEC = importlib.util.spec_from_file_location("analyze_performance_results", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
analyzer = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(analyzer)


class AnalyzePerformanceResultsTests(unittest.TestCase):
    def test_empty_campaign_is_not_a_successful_gate(self) -> None:
        summary = analyzer.analyze_records([])
        self.assertFalse(summary["hard_gate_passed"])
        self.assertNotIn("All hard regression invariants passed", analyzer.render_markdown_report(summary))

    def test_empty_metric_cannot_satisfy_a_required_flow(self) -> None:
        records = [{"flow_number": i, "metric": "duration", "samples": [1.0] if i != 16 else []}
                   for i in range(1, 17)]
        summary = analyzer.analyze_records(records)
        self.assertFalse(summary["hard_gate_passed"])

    def test_nonfinite_and_boolean_samples_fail_closed(self) -> None:
        for value in [float("nan"), float("inf"), -float("inf"), True, "0.5"]:
            with self.subTest(value=value):
                summary = analyzer.analyze_records([{"metric": "duration", "samples": [value]}], False)
                self.assertFalse(summary["hard_gate_passed"])

    def test_conflicting_units_cannot_be_aggregated(self) -> None:
        summary = analyzer.analyze_records([
            {"metric": "duration", "samples": [1.0], "unit": "s"},
            {"metric": "duration", "samples": [1000.0], "unit": "ms"},
        ], False)
        self.assertFalse(summary["hard_gate_passed"])

    def test_environment_report_does_not_invent_platform_configuration_or_count(self) -> None:
        summary = analyzer.analyze_records([{"metric": "duration", "samples": [1.0]}], False)
        report = analyzer.render_markdown_report(summary)
        self.assertNotIn("iOS 26 Simulator", report)
        self.assertNotIn("`Release`", report)
        self.assertNotIn("N=5", report)
        self.assertNotIn("All hard regression invariants passed", report)

    def test_statistics_include_nearest_rank_p95_and_sample_variance(self) -> None:
        stats = analyzer.compute_statistics(list(range(1, 31)))
        self.assertEqual(stats["p95"], 29)
        self.assertAlmostEqual(stats["variance"], 77.5)

    def test_malformed_log_sample_cannot_disappear_behind_valid_samples(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            (Path(tmpdir) / "test.log").write_text('HANLIN_PERF_SAMPLE: {broken\nHANLIN_PERF_SAMPLE: {"metric":"duration","samples":[1.0]}\n')
            records = analyzer.parse_log_files(Path(tmpdir))
            self.assertEqual(len(records), 2)
            self.assertFalse(analyzer.analyze_records(records, False)["hard_gate_passed"])

    def test_supplied_environment_is_reported_without_a_hardcoded_substitute(self) -> None:
        summary = analyzer.analyze_records([{"metric": "duration", "samples": [1.0]}], False)
        report = analyzer.render_markdown_report(summary, platform="iPadOS 27.2 physical", configuration="Debug")
        self.assertIn("iPadOS 27.2 physical", report)
        self.assertIn("Debug", report)
        self.assertNotIn("`Release`", report)

    def test_compute_statistics_empty(self) -> None:
        stats = analyzer.compute_statistics([])
        self.assertEqual(stats["count"], 0)
        self.assertEqual(stats["mean"], 0.0)

    def test_compute_statistics_values(self) -> None:
        samples = [0.10, 0.20, 0.30, 0.40, 0.50]
        stats = analyzer.compute_statistics(samples)
        self.assertEqual(stats["count"], 5)
        self.assertAlmostEqual(stats["mean"], 0.30)
        self.assertAlmostEqual(stats["median"], 0.30)
        self.assertAlmostEqual(stats["min"], 0.10)
        self.assertAlmostEqual(stats["max"], 0.50)
        self.assertGreater(stats["std_dev"], 0.0)
        self.assertGreater(stats["cv_percent"], 0.0)

    def test_analyze_records_informational_pass(self) -> None:
        records = [
            {
                "flow_number": 1,
                "flow_name": "Application Cold Launch",
                "category": "App Launch",
                "metric": "launch_duration",
                "unit": "s",
                "samples": [0.42, 0.44, 0.43, 0.45, 0.41],
                "classification": "informational",
            }
        ]
        summary = analyzer.analyze_records(records, require_canonical_flows=False)
        self.assertTrue(summary["hard_gate_passed"])
        self.assertEqual(len(summary["metrics"]), 1)
        metric = summary["metrics"][0]
        self.assertEqual(metric["flow_number"], 1)
        self.assertEqual(metric["status"], "PASS")
        self.assertAlmostEqual(metric["statistics"]["median"], 0.43)

    def test_analyze_records_missing_canonical_flows_fails_hard_gate(self) -> None:
        # Records only flow 1 through 11, missing flows 12-16
        records = [
            {
                "flow_number": i,
                "flow_name": f"Flow {i}",
                "category": "General",
                "metric": f"metric_{i}",
                "unit": "s",
                "samples": [0.1],
                "classification": "informational",
            }
            for i in range(1, 12)
        ]
        summary = analyzer.analyze_records(records, require_canonical_flows=True)
        self.assertFalse(summary["hard_gate_passed"])
        failure_text = " ".join(summary["hard_gate_failures"])
        self.assertIn("Flow 12", failure_text)
        self.assertIn("Flow 14", failure_text)

    def test_analyze_records_all_canonical_flows_present(self) -> None:
        # Records flows 1 through 16 plus stability
        records = [
            {
                "flow_number": i,
                "flow_name": f"Flow {i}",
                "category": "General",
                "metric": f"metric_{i}",
                "unit": "s",
                "samples": [0.1],
                "classification": "informational",
            }
            for i in range(1, 17)
        ]
        summary = analyzer.analyze_records(records, require_canonical_flows=True)
        self.assertTrue(summary["hard_gate_passed"])
        self.assertEqual(len(summary["hard_gate_failures"]), 0)

    def test_analyze_records_hard_gate_failure(self) -> None:
        records = [
            {
                "flow_number": 0,
                "flow_name": "Memory Stability",
                "category": "Memory",
                "metric": "memory_growth_delta",
                "unit": "MB",
                "samples": [75.0],
                "classification": "hard_gate",
            }
        ]
        summary = analyzer.analyze_records(records, require_canonical_flows=False)
        self.assertFalse(summary["hard_gate_passed"])
        self.assertEqual(len(summary["hard_gate_failures"]), 1)
        self.assertIn("75.00 MB", summary["hard_gate_failures"][0])

    def test_parse_log_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            log_file = Path(tmpdir) / "test.log"
            sample_payload = {
                "flow_number": 4,
                "flow_name": "JSC Init",
                "category": "Runtime",
                "metric": "init_latency",
                "unit": "s",
                "samples": [0.01, 0.012],
                "classification": "informational",
            }
            log_file.write_text(
                f"Some prefix log\nHANLIN_PERF_SAMPLE: {json.dumps(sample_payload)}\nSome suffix",
                encoding="utf-8",
            )

            samples = analyzer.parse_log_files(Path(tmpdir))
            self.assertEqual(len(samples), 1)
            self.assertEqual(samples[0]["flow_number"], 4)
            self.assertEqual(samples[0]["metric"], "init_latency")

    def test_render_markdown_report(self) -> None:
        records = [
            {
                "flow_number": 1,
                "flow_name": "Application Cold Launch",
                "category": "App Launch",
                "metric": "launch_duration",
                "unit": "s",
                "samples": [0.42, 0.44],
                "classification": "informational",
            }
        ]
        summary = analyzer.analyze_records(records)
        md = analyzer.render_markdown_report(summary)
        self.assertIn("iPad Performance & Regression Baseline Report", md)
        self.assertIn("Application Cold Launch", md)
        self.assertIn("Simulator vs. Physical iPad Limitation Notice", md)


    def test_explicit_unselected_empty_reports_not_run_without_a_pass(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            report = Path(tmpdir) / "report.json"
            result = subprocess.run([sys.executable, str(SCRIPT_PATH), "--log-dir", tmpdir,
                                     "--output-json", str(report), "--no-require-canonical-flows",
                                     "--unselected-reason", "Affected validation did not request performance"],
                                    text=True, capture_output=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stderr)
            summary = json.loads(report.read_text())
            self.assertEqual(summary["selection_status"], "NOT_SELECTED")
            self.assertEqual(summary["measurement_status"], "NOT_RUN")
            self.assertFalse(summary["hard_gate_passed"])
            self.assertNotIn("invariants passed", result.stdout)

    def test_empty_campaign_without_unselected_reason_still_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            result = subprocess.run([sys.executable, str(SCRIPT_PATH), "--log-dir", tmpdir,
                                     "--no-require-canonical-flows"], text=True, capture_output=True, timeout=10)
            self.assertEqual(result.returncode, 1)

    def test_required_canonical_campaign_cannot_be_declared_unselected(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            result = subprocess.run([sys.executable, str(SCRIPT_PATH), "--log-dir", tmpdir,
                                     "--unselected-reason", "skip"], text=True, capture_output=True, timeout=10)
            self.assertEqual(result.returncode, 2)

    def test_unselected_reason_cannot_hide_malformed_samples(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            (Path(tmpdir) / "bad.log").write_text("HANLIN_PERF_SAMPLE: {bad\n")
            result = subprocess.run([sys.executable, str(SCRIPT_PATH), "--log-dir", tmpdir,
                                     "--no-require-canonical-flows", "--unselected-reason", "skip"],
                                    text=True, capture_output=True, timeout=10)
            self.assertEqual(result.returncode, 1)


if __name__ == "__main__":
    unittest.main()
