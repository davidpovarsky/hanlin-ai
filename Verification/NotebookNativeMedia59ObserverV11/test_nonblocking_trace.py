"""One real saturated pipe; no Darwin API or native acceptance claim."""
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import unittest

import owned_rss_observer as observer


class NonblockingTraceTest(unittest.TestCase):
    def test_saturated_pipe_drops_only_transport_preserving_snapshot_and_exception(self):
        child = r'''
import json, os, sys
import owned_rss_observer as observer

# Use the actual traced call/CLI serialization with inert API callbacks. The
# complete Darwin census remains unmodified and is not claimed qualified here.
observer.PublicTerminalLibproc.__init__ = lambda self: None
adapter = object.__new__(observer.TracedPublicLibproc)
token = object()
assert adapter.call("sysctl_procargs2", lambda: token, pid=os.getpid()) is token
original = RuntimeError("original callback failure")
def fail():
    raise original
try:
    adapter.call("sysctl_procargs2", fail, pid=os.getpid())
except RuntimeError as forwarded:
    assert forwarded is original
else:
    raise AssertionError("original callback exception was lost")

request = {"mode": "snapshot", "fixture": "exact"}
value = {"rows": {"123": {"pid": 123}}, "births": {"123": 1000},
         "arguments": {}, "fixture": "unchanged snapshot"}
def collect(actual, api):
    assert actual == request
    for unused in range(64):
        assert api.call("proc_pidinfo", lambda: token,
                        pid=os.getpid(), flavor=13) is token
    if outcome == "RETRY":
        failure = observer.MetadataTransition("original metadata transition")
    elif outcome == "ABORT":
        failure = original
    else:
        return value
    def throw():
        raise failure
    try:
        api.call("proc_pidinfo", throw, pid=os.getpid(), flavor=13)
    except BaseException as forwarded:
        assert forwarded is failure
        raise

observer.collect_public_snapshot = collect
sys.argv = ["observer", "--public-libproc-snapshot", json.dumps(request)]
for outcome in ("OK", "RETRY", "ABORT"):
    assert observer.public_snapshot_child() == 0
print(json.dumps({"callbackReturnedOriginalIdentity": True,
                  "callbackRaisedOriginalIdentity": True,
                  "stderrNonblocking": not os.get_blocking(sys.stderr.fileno()),
                  "tailLength": len(observer._API_TRACE_TAIL)}))
'''
        reader, writer = os.pipe()
        filled = 0
        try:
            self.assertGreaterEqual(os.fpathconf(writer, "PC_PIPE_BUF"), 512)
            os.set_blocking(writer, False)
            while True:
                try:
                    filled += os.write(writer, b"x" * 4096)
                except BlockingIOError:
                    break
            self.assertGreater(filled, 0)
            # The actual helper must remove blocking; the fixture does not leave
            # the child's inherited descriptor in the desired nonblocking mode.
            os.set_blocking(writer, True)
            started = time.monotonic()
            process = subprocess.Popen(
                [sys.executable, "-c", child], cwd=Path(__file__).parent,
                stdout=subprocess.PIPE, stderr=writer, text=True)
            os.close(writer)
            writer = None
            try:
                stdout, _ = process.communicate(timeout=3)
            except BaseException:
                process.kill()
                process.communicate()
                raise
            elapsed = time.monotonic() - started
            self.assertEqual(process.returncode, 0, stdout)
            self.assertLess(elapsed, 3)
            with self.assertRaises(ChildProcessError):
                os.waitpid(process.pid, os.WNOHANG)
            # No reader was active while the child ran. Atomic dropped writes
            # must leave the original saturation bytes, without partial records.
            captured = bytearray()
            while True:
                chunk = os.read(reader, 65536)
                if not chunk:
                    break
                captured.extend(chunk)
            self.assertEqual(bytes(captured), b"x" * filled)
            ok, retry, abort, forwarded = map(json.loads, stdout.splitlines())
            self.assertEqual(ok, {
                "state": "OK",
                "value": {"rows": {"123": {"pid": 123}}, "births": {"123": 1000},
                          "arguments": {}, "fixture": "unchanged snapshot"}})
            self.assertEqual(retry["state"], "RETRY")
            self.assertEqual(retry["error"], "original metadata transition")
            self.assertEqual(abort["state"], "ABORT")
            self.assertEqual(abort["error"], "RuntimeError('original callback failure')")
            for result in (retry, abort):
                self.assertEqual(len(result["apiTraceTail"]), observer.API_TRACE_LIMIT)
                self.assertEqual(result["apiTraceTail"],
                                 observer.sanitized_api_trace(result["apiTraceTail"]))
                self.assertEqual(result["apiTraceTail"][-1]["stage"], "error")
                transport = result["apiTraceTransport"]
                self.assertEqual(transport["mode"], "best-effort-nonblocking-pipe")
                self.assertEqual(transport["attempted"], 132)
                self.assertEqual(transport["dropped"], transport["attempted"])
                self.assertTrue(transport["stderrMayHaveGaps"])
                self.assertFalse(transport["lastCapturedRecordProvesLastAPICall"])
            self.assertEqual(forwarded, {
                "callbackReturnedOriginalIdentity": True,
                "callbackRaisedOriginalIdentity": True,
                "stderrNonblocking": True, "tailLength": 32})
            self.assertIsNone(observer.api_trace_transport_status()["dropped"])
            print(json.dumps({"actualChildSeconds": elapsed, "saturatedBytes": filled,
                              "originalThreeSecondBound": True,
                              "childReaped": True, "nativeAcceptanceClaim": False}))
        finally:
            if writer is not None:
                os.close(writer)
            os.close(reader)


if __name__ == "__main__":
    unittest.main(verbosity=2)
