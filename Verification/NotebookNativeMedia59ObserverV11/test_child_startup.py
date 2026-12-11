"""One GCP startup/protocol/transport qualification; no Darwin/native claim."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

import owned_rss_observer as observer

BASE = "e1ed10e89d4fe17e72fb44d7fcb6448172572043"
BASE_SHA = "a913c8916332296c7eaa26e10c0c21fb2085c3936523574107ff88e95518d491"
PARENT_ONLY = {"argparse", "hashlib", "tempfile", "uuid"}
WRAPPER = r'''
import json, os, runpy, sys
report, helper = sys.argv[1:3]
sys.argv = [helper] + sys.argv[3:]
parent = {"argparse", "hashlib", "tempfile", "uuid"}
before = sorted(parent.intersection(sys.modules))
seen = []
def audit(event, args):
    if event == "import" and args[0].split(".")[0] in parent:
        seen.append(args[0])
sys.addaudithook(audit)
try:
    runpy.run_path(helper, run_name="__main__")
finally:
    with open(report, "x") as stream:
        json.dump({"before": before, "seen": seen,
                   "after": sorted(parent.intersection(sys.modules))}, stream)
'''


class ChildStartupTest(unittest.TestCase):
    def test_exact_child_skips_parent_imports_preserves_protocol_and_full_pipe(self):
        self.assertEqual(sys.platform, "linux", "This qualification expects GCP's absent Darwin library")
        scope = Path(__file__).resolve().parent
        baseline = subprocess.check_output([
            "git", "show", BASE + ":Verification/NotebookNativeMedia59ObserverV11/owned_rss_observer.py"],
            cwd=scope)
        self.assertEqual(hashlib.sha256(baseline).hexdigest(), BASE_SHA)
        records = []
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            before_path = directory / "baseline.py"
            before_path.write_bytes(baseline)
            outcomes = []
            for name, helper, saturated in (
                ("baseline", before_path, False),
                ("candidate", scope / "owned_rss_observer.py", False),
                ("candidate-full-pipe", scope / "owned_rss_observer.py", True),
            ):
                audit_path = directory / (name + "-imports.json")
                args = [sys.executable, "-B", "-c", WRAPPER, str(audit_path), str(helper),
                        "--public-libproc-snapshot", '{"mode":"births","pids":[]}']
                reader = writer = None
                filled = 0
                if saturated:
                    reader, writer = os.pipe()
                    self.assertGreaterEqual(os.fpathconf(writer, "PC_PIPE_BUF"), 512)
                    os.set_blocking(writer, False)
                    while True:
                        try:
                            filled += os.write(writer, b"x" * 4096)
                        except BlockingIOError:
                            break
                    os.set_blocking(writer, True)
                started = time.monotonic()
                try:
                    process = subprocess.Popen(args, stdout=subprocess.PIPE,
                        stderr=writer if saturated else subprocess.PIPE, text=True,
                        env=dict(os.environ, PYTHONDONTWRITEBYTECODE="1"))
                    if writer is not None:
                        os.close(writer)
                        writer = None
                    try:
                        stdout, stderr = process.communicate(timeout=3)
                    except BaseException:
                        process.kill()
                        process.communicate()
                        raise
                    elapsed = time.monotonic() - started
                    self.assertLess(elapsed, 3)
                    self.assertEqual(process.returncode, 0, stdout)
                    with self.assertRaises(ChildProcessError):
                        os.waitpid(process.pid, os.WNOHANG)
                    result = json.loads(stdout)
                    self.assertEqual(result["state"], "ABORT")
                    self.assertIn("libproc.dylib", result["error"])
                    audit = json.loads(audit_path.read_text())
                    self.assertEqual(audit["before"], [])
                    if name == "baseline":
                        self.assertEqual(set(audit["after"]), PARENT_ONLY)
                        self.assertTrue(audit["seen"])
                    else:
                        self.assertEqual(audit["seen"], [])
                        self.assertEqual(audit["after"], [])
                        stages = result["childStages"]
                        self.assertEqual([s["stage"] for s in stages], ["python-entry", "imports-ready"])
                        self.assertEqual(stages, observer.sanitized_child_stages(stages))
                        self.assertTrue(all(s["pid"] == process.pid for s in stages))
                        counts = result["childStageTransport"]
                        self.assertEqual(counts["attempted"], 2)
                        self.assertTrue(counts["stderrMayHaveGaps"])
                        self.assertFalse(counts["lastCapturedRecordProvesLastAPICall"])
                        if saturated:
                            self.assertEqual(counts["dropped"], 2)
                            data = bytearray()
                            while True:
                                chunk = os.read(reader, 65536)
                                if not chunk:
                                    break
                                data.extend(chunk)
                            self.assertEqual(bytes(data), b"x" * filled)
                        else:
                            self.assertEqual(counts["dropped"], 0)
                            self.assertEqual(observer.child_stages_from_stderr(stderr), stages)
                            self.assertEqual(observer.child_stages_from_stderr(stderr + "x" * 300000), stages)
                            # Startup records remain separate from public API tails.
                            self.assertEqual([s["api"] for s in observer.api_trace_from_stderr(stderr)],
                                             ["libproc_init", "libproc_init"])
                            tainted = stderr + observer._CHILD_STAGE_PREFIX + json.dumps(
                                dict(stages[0], argv="PRIVATE_ARGV", environment="PRIVATE_ENV")) + "\n"
                            self.assertEqual(observer.child_stages_from_stderr(tainted), stages)
                    outcomes.append(result)
                    records.append({"name": name, "seconds": elapsed, "pid": process.pid,
                                    "reaped": True, "saturatedBytes": filled,
                                    "parentOnlyImports": audit["after"]})
                finally:
                    if writer is not None:
                        os.close(writer)
                    if reader is not None:
                        os.close(reader)
            self.assertEqual(outcomes[0]["error"], outcomes[1]["error"])
            self.assertEqual(outcomes[0]["error"], outcomes[2]["error"])
            self.assertEqual(outcomes[0]["state"], outcomes[1]["state"])
            self.assertEqual(outcomes[0]["state"], outcomes[2]["state"])
        print(json.dumps({"realSubprocesses": records, "originalThreeSecondBound": True,
                          "exceptionProtocolPreserved": True, "nativeAcceptanceClaim": False}))


if __name__ == "__main__":
    unittest.main(verbosity=2)
