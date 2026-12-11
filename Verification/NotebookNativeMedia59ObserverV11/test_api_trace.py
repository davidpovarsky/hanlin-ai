import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import owned_rss_observer as observer


@contextlib.contextmanager
def captured_api_stderr():
    # The production transport intentionally accepts OS pipes only.
    reader, writer = os.pipe()
    capture = io.StringIO()
    try:
        with os.fdopen(writer, "w") as pipe:
            observer.reset_api_trace()
            with contextlib.redirect_stderr(pipe):
                yield capture
    finally:
        with os.fdopen(reader, "r") as pipe:
            capture.write(pipe.read())


class RealSnapshotDiagnosticTest(unittest.TestCase):
    def test_original_three_second_timeout_retains_only_bounded_api_trace_after_budget_error(self):
        with tempfile.TemporaryDirectory() as directory:
            phase = Path(directory)
            pidfile = phase / "child.pid"
            child = """
import json,os,sys,time
from pathlib import Path
import owned_rss_observer as observer
pid=os.getpid()
Path(%r).write_text(str(pid))
for i in range(64):
    observer.emit_api_trace("proc_pidinfo","end",pid=pid,flavor=13)
print("ARBITRARY_COMMAND_STDERR_MUST_NOT_BE_RETAINED",file=sys.stderr,flush=True)
for bad in [
    {"api":"proc_pidinfo","stage":"begin","monotonic":1,"pid":pid,"flavor":13,"argv":"PRIVATE_ARGV"},
    {"api":"sysctl_procargs2","stage":"begin","monotonic":1,"pid":pid,"environment":"PRIVATE_ENV"},
    {"api":[],"stage":"begin","monotonic":1},
    {"api":"proc_listallpids","stage":"begin","monotonic":float("inf")},
    {"api":"proc_listallpids","stage":"begin","monotonic":10**400},
]:
    print(observer.API_TRACE_PREFIX+json.dumps(bad),file=sys.stderr,flush=True)
observer.emit_api_trace("proc_pidinfo","begin",pid=pid,flavor=13)
time.sleep(30)
""" % str(pidfile)
            scope = SimpleNamespace(owner_pid=100, device_uuid="trace-unit-device",
                                    device_root="/trace-unit", previous={})
            dispatch = SimpleNamespace(read=lambda path: dict(
                name="resource-observer", pid=101, pgid=101))
            started = time.monotonic()
            def snapshot(_):
                return observer.command([sys.executable, "-c", child], full_snapshot=True)
            with patch.object(observer, "read_phases", return_value=[]),                     patch.object(observer, "public_snapshot_request", side_effect=snapshot) as request:
                with self.assertRaisesRegex(observer.ObservationError, "no complete original 3s") as caught:
                    observer.snapshot_for_tick(phase, scope, 1000, started + 5, dispatch)
            self.assertEqual(request.call_count, 1)
            self.assertGreaterEqual(time.monotonic() - started, 2.8)
            self.assertEqual(scope.previous, {})
            self.assertFalse((phase / "resource-observer" / "LIVE.json").exists())
            timeout = caught.exception.__context__
            self.assertIsInstance(timeout, observer.SnapshotChildTimeout)
            self.assertIsInstance(timeout.__cause__, subprocess.TimeoutExpired)
            self.assertEqual(timeout.__cause__.timeout, 3)
            pid = int(pidfile.read_text())
            with self.assertRaises(ChildProcessError):
                os.waitpid(pid, os.WNOHANG)
            trace = observer.api_trace_from_error(caught.exception)
            self.assertEqual(len(trace), observer.API_TRACE_LIMIT)
            self.assertEqual(trace[-1]["stage"], "begin")
            self.assertTrue(all(row["pid"] == pid and row["flavor"] == 13 for row in trace))
            self.assertTrue(all(set(row) == {"api", "stage", "monotonic", "pid", "flavor"} for row in trace))
            rendered = json.dumps(trace)
            for private in ("ARBITRARY", "PRIVATE", "argv", "environment", "Infinity"):
                self.assertNotIn(private, rendered)

            # Completed child errors use the same allowlist; no second subprocess.
            tainted = trace + [{"api":"proc_pidinfo","stage":"begin","monotonic":1,
                                "pid":pid,"flavor":13,"argv":"PRIVATE_ARGV"}]
            with patch.object(observer, "command", return_value=json.dumps(
                    dict(state="ABORT", error="original failure", apiTraceTail=tainted))):
                with self.assertRaises(observer.ObservationError) as failed:
                    observer.public_snapshot_request(dict(mode="snapshot"))
            self.assertEqual(observer.api_trace_from_error(failed.exception), trace)

            # Tracing forwards the original return value/exception unchanged.
            adapter = object.__new__(observer.TracedPublicLibproc)
            sentinel = object()
            with captured_api_stderr() as capture:
                self.assertIs(adapter.call("sysctl_procargs2", lambda value: value,
                                           sentinel, pid=pid), sentinel)
            self.assertEqual([r["stage"] for r in observer.api_trace_from_stderr(capture.getvalue())],
                             ["begin", "end"])
            original_error = RuntimeError("original callback failure")
            def failing():
                raise original_error
            with captured_api_stderr() as capture:
                with self.assertRaises(RuntimeError) as forwarded:
                    adapter.call("sysctl_procargs2", failing, pid=pid)
            self.assertIs(forwarded.exception, original_error)
            self.assertEqual([r["stage"] for r in observer.api_trace_from_stderr(capture.getvalue())],
                             ["begin", "error"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
