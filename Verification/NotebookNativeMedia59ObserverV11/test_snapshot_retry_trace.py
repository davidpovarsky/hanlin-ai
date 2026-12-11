import json
from pathlib import Path
import subprocess
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import owned_rss_observer as observer


class SnapshotRetryDiagnosticTest(unittest.TestCase):
    def test_first_timeout_tail_survives_original_retry_and_terminal_failure(self):
        first_rows = [dict(api="proc_pidinfo", stage="end", monotonic=i,
                           pid=123, flavor=13) for i in range(40)]
        first_rows += [dict(api="proc_pidinfo", stage="begin", monotonic=41,
                            pid=123, flavor=13, argv="PRIVATE_ARGV")]
        first_stderr = "ARBITRARY_STDERR\n" + "\n".join(
            observer.API_TRACE_PREFIX + json.dumps(row) for row in first_rows)
        expected_first = observer.sanitized_api_trace(first_rows)
        last_rows = [dict(api="libproc_init", stage="error", monotonic=42)]
        for scenario in ("second_timeout", "second_timeout_empty", "child_abort", "metadata_exhaustion", "deadline_at_retry"):
            with self.subTest(scenario=scenario):
                first = subprocess.TimeoutExpired(["fixture"], 3,
                                                  stderr=first_stderr.encode())
                second_stderr = (observer.API_TRACE_PREFIX + json.dumps(last_rows[0])).encode()
                second = subprocess.TimeoutExpired(["fixture"], 3,
                    stderr=b"" if scenario == "second_timeout_empty" else second_stderr)
                abort = subprocess.CompletedProcess(["fixture"], 0, json.dumps(
                    dict(state="ABORT", error="actual fixture abort", apiTraceTail=last_rows)), "")
                transition = subprocess.CompletedProcess(["fixture"], 0, json.dumps(
                    dict(state="RETRY", error="actual fixture transition", apiTraceTail=last_rows)), "")
                outcomes = {"second_timeout": [first, second],
                            "second_timeout_empty": [first, second],
                            "child_abort": [first, abort],
                            "metadata_exhaustion": [first, transition, transition, transition],
                            "deadline_at_retry": [first]}[scenario]
                scope = SimpleNamespace(owner_pid=100, device_uuid="trace-unit-device",
                                        device_root="/trace-unit", previous={})
                dispatch = SimpleNamespace(read=lambda _: dict(name="resource-observer",
                                                                pid=101, pgid=101))
                clock = dict(side_effect=[0, 0, 8.01]) if scenario == "deadline_at_retry" else dict(return_value=0)
                with patch.object(observer, "read_phases", side_effect=lambda *_: []), \
                     patch.object(observer.subprocess, "run", side_effect=outcomes) as run, \
                     patch.object(observer.time, "monotonic", **clock), \
                     patch.object(observer.time, "sleep"):
                    with self.assertRaises(observer.ObservationError) as caught:
                        observer.snapshot_for_tick(Path("/unused"), scope, 1000, 8, dispatch)
                self.assertEqual(run.call_count, len(outcomes))
                self.assertTrue(all(call.kwargs["timeout"] == 3 for call in run.call_args_list))
                self.assertTrue(all(call.args[0][2] == "--public-libproc-snapshot"
                                    for call in run.call_args_list))
                self.assertEqual(scope.previous, {})
                self.assertEqual(observer.api_trace_from_error(
                    caught.exception, first_snapshot_timeout=True), expected_first)
                expected_last = last_rows if scenario in ("second_timeout", "child_abort", "metadata_exhaustion") else []
                self.assertEqual(observer.api_trace_from_error(caught.exception), expected_last)
                if scenario.startswith("second_timeout"):
                    self.assertIsInstance(caught.exception, observer.SnapshotChildTimeout)
                    self.assertIs(caught.exception.__cause__, second)
                if scenario == "metadata_exhaustion":
                    self.assertIsInstance(caught.exception, observer.MetadataTransition)
                rendered = json.dumps(observer.api_trace_from_error(
                    caught.exception, first_snapshot_timeout=True))
                self.assertNotIn("PRIVATE", rendered)
                self.assertNotIn("ARBITRARY", rendered)
                self.assertEqual(len(expected_first), observer.API_TRACE_LIMIT)


if __name__ == "__main__":
    unittest.main(verbosity=2)
