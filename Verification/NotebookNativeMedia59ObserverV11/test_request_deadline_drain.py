"""Real diagnostic-drain deadline regression; no native acceptance is claimed."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

SOURCE = Path(os.environ.get("NOTEBOOK_WARM_TEST_SOURCE", Path(__file__).parent))
sys.path.insert(0, str(SOURCE))
import owned_rss_observer as observer
import warm_snapshot_worker as transport


FIXTURE = r'''
import os, sys, time
sys.path.insert(0, sys.argv[4])
import warm_snapshot_worker as transport

def compute(request):
    # A real bounded diagnostic stream, then a nonreturning resource request.
    # The parent's real pipe reads receive controlled latency in the test.
    for _ in range(128):
        os.write(2, b"x" * 4096)
    time.sleep(30)
    raise AssertionError("a timed-out child must never complete")

transport.serve(int(sys.argv[1]), int(sys.argv[2]), sys.argv[3], compute)
'''


class DrainWorker(transport.WarmSnapshotWorker):
    def __init__(self, script):
        super().__init__()
        self.script = script
        self.launched = []

    def launch_argv(self, descriptor):
        return [sys.executable, str(self.script), str(descriptor),
                str(self.owner_pid), self.token, str(SOURCE)]

    def start(self):
        previous = self.process
        super().start()
        if previous is None:
            self.launched.append(self.process)


class RequestDeadlineDrainTests(unittest.TestCase):
    def test_real_delayed_diagnostic_drain_enforces_original_deadline_before_reap(self):
        with tempfile.TemporaryDirectory() as temporary:
            script = Path(temporary) / "diagnostic_child.py"
            script.write_text(FIXTURE)
            worker = DrainWorker(script)
            foreign = subprocess.Popen(
                [sys.executable, "-c", "import time; time.sleep(30)"])
            original_read = os.read

            def delayed_pipe_read(descriptor, count):
                value = original_read(descriptor, count)
                if (value and worker.process is not None
                        and worker.process.stderr is not None
                        and descriptor == worker.process.stderr.fileno()):
                    time.sleep(0.065)
                return value

            try:
                started_epoch = time.time()
                started = time.monotonic()
                with patch.object(transport.os, "read", side_effect=delayed_pipe_read), \
                        patch.object(observer, "_WARM_SNAPSHOT_WORKER", worker):
                    with self.assertRaises(observer.SnapshotChildTimeout) as caught:
                        observer.public_snapshot_request(dict(mode="snapshot"))
                elapsed = time.monotonic() - started
                diagnostics = getattr(caught.exception, "parent_request_diagnostics", {})
                print(json.dumps(dict(
                    fixture="real-delayed-diagnostic-drain",
                    source=str(SOURCE), startedEpoch=started_epoch,
                    elapsedSeconds=elapsed, requestDeadlineSeconds=transport.REQUEST_SECONDS,
                    errorType=type(caught.exception).__name__,
                    ownedPIDs=[child.pid for child in worker.launched],
                    ownedChildrenReaped=bool(worker.launched) and all(
                        child.poll() is not None for child in worker.launched),
                    foreignPID=foreign.pid, foreignStillAlive=foreign.poll() is None,
                    parentRequest=diagnostics)), flush=True)

                self.assertEqual(transport.REQUEST_SECONDS, 3)
                self.assertEqual(len(worker.launched), 1)
                self.assertTrue(all(child.poll() is not None for child in worker.launched))
                self.assertIsNone(worker.process)
                self.assertIsNone(foreign.poll())
                self.assertGreaterEqual(elapsed, 2.9)
                # Original custody allows up to one additional second to reap.
                self.assertLess(elapsed, 4.2)
                self.assertEqual(diagnostics["requestDeadlineSeconds"], 3)
                self.assertEqual(diagnostics["failureStage"], "receive")
                self.assertLess(diagnostics["failureAfterSeconds"], 3.3)
                self.assertEqual(diagnostics["outcome"], "DEADLINE")
                self.assertEqual(diagnostics["custody"], "CLOSED")
                self.assertGreater(diagnostics["diagnosticReadCalls"], 0)
                self.assertGreater(diagnostics["diagnosticDeadlineExits"], 0)
                self.assertTrue(diagnostics["diagnosticCaptureMayBeIncomplete"])
                self.assertEqual([row["stage"] for row in diagnostics["stages"]],
                                 ["prior_drain", "worker_start", "send", "receive", "cleanup"])
                self.assertEqual(observer.parent_request_diagnostics_from_error(
                    caught.exception), diagnostics)
                # The external receipt keeps only safe numeric/enum fields.
                contaminated = dict(diagnostics, unsolicited="must not be persisted")
                self.assertNotIn("unsolicited",
                                 observer.sanitized_parent_request_diagnostics(contaminated))
                self.assertEqual(observer.sanitized_parent_request_diagnostics(
                    dict(diagnostics, failureAfterSeconds=float("nan"))), {})
            finally:
                worker.close()
                if foreign.poll() is None:
                    foreign.kill()
                foreign.wait(timeout=1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
