"""Real owned IPC diagnostic-cost controls; no Darwin/native acceptance claim."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

from test_owned_rss_observer import DEVICE, OTHER, ROOT, launcher, rows
import warm_snapshot_worker as current


CHILD = r'''
import json, os, pathlib, socket, sys, time
sys.path.insert(0, sys.argv[5])
sys.path.insert(1, sys.argv[6])
import warm_snapshot_worker as transport
import owned_rss_observer as observer
from test_owned_rss_observer import FakePublicProc

descriptor, parent, token = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
data = json.loads(pathlib.Path(sys.argv[4]).read_text())
mode, ready = sys.argv[7], pathlib.Path(sys.argv[8])
request_now = {}
api_now = None
write_original = os.write
wire_error_attempts = 0

def optional_write(fd, value):
    global wire_error_attempts
    if fd == sys.stderr.fileno() and b'"stage": "error"' in value:
        wire_error_attempts += 1
    if fd == sys.stderr.fileno() and request_now.get("wireCost"):
        time.sleep(request_now["wireCost"])
    return write_original(fd, value)

os.write = optional_write
call_original = observer.TracedPublicLibproc.call

class TracedFixture(FakePublicProc):
    def __init__(self):
        global api_now
        super().__init__({int(k):v for k,v in data["rows"].items()},
                         {int(k):v for k,v in data["births"].items()},
                         {int(k):v for k,v in data["arguments"].items()})
        self.short_reads = []
        self.census_reads = 0
        api_now = self
    def pids(self):
        self.census_reads += 1
        return call_original(self, "proc_listallpids", super().pids)
    def short(self, pid):
        self.short_reads.append(pid)
        def original():
            if request_now.get("forceFailure") and pid == max(self.rows):
                raise observer.MetadataTransition("controlled original metadata failure")
            return super(TracedFixture, self).short(pid)
        return call_original(self, "proc_pidinfo", original, pid=pid, flavor=13)
    def bsd(self, pid):
        return call_original(self, "proc_pidinfo", super().bsd, pid, pid=pid, flavor=3)
    def detail(self, pid):
        return call_original(self, "owned_detail_pidinfo_rusage",
                             super().detail, pid, pid=pid)
    def arguments(self, pid):
        return call_original(self, "sysctl_procargs2", super().arguments, pid, pid=pid)

observer.TracedPublicLibproc = TracedFixture

def compute(request):
    global request_now, wire_error_attempts
    request_now = request
    wire_error_attempts = 0
    result = transport.original_result(request)
    result["qualificationFacts"] = dict(
        censusReads=api_now.census_reads, errorWireAttempts=wire_error_attempts,
        shortPIDs=sorted(set(api_now.short_reads)),
        detailPIDs=list(api_now.detail_reads),
        tail=observer.sanitized_api_trace(observer._API_TRACE_TAIL),
        transport=observer.api_trace_transport_status(observer._API_TRACE_TRANSPORT))
    return result

if mode == "collector":
    transport.serve(descriptor, parent, token, compute)
else:
    with socket.socket(fileno=descriptor) as connection:
        message = transport.receive_frame(connection, transport.REQUEST_LIMIT,
                                          time.monotonic()+3)
        reply = dict(token=message["token"], sequence=message["sequence"],
                     pid=os.getpid(), result=dict(state="OK", value={"fixture": mode}))
        os.set_blocking(sys.stderr.fileno(), False)
        if mode == "flood":
            end = time.monotonic()+0.4
            while time.monotonic() < end:
                try:
                    os.write(sys.stderr.fileno(), b"d"*4096)
                except BlockingIOError:
                    pass
                time.sleep(0.0002)
        transport.send_frame(connection, reply, transport.RESPONSE_LIMIT,
                             time.monotonic()+3)
        if mode == "ready":
            while True:
                try:
                    os.write(sys.stderr.fileno(), b"d"*4096)
                except BlockingIOError:
                    break
            ready.write_text("complete frame and optional pipe are both ready")
        time.sleep(20)
'''


def load_baseline(directory):
    path = Path(directory)/"warm_snapshot_worker.py"
    spec = importlib.util.spec_from_file_location("original_warm_trace_baseline", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class OptionalWireIPCControl(unittest.TestCase):
    def test_full_census_memory_tail_and_ready_frame_survive_optional_wire_cost(self):
        baseline_dir = Path(os.environ["BASELINE_OBSERVER_DIR"]).resolve()
        baseline = load_baseline(baseline_dir)
        current_dir = Path(__file__).parent.resolve()
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            script = root/"child.py"
            script.write_text(CHILD)
            graph = rows()
            for pid in range(10000, 12000):
                graph[pid] = dict(pid=pid, ppid=1, pgid=pid, comm="foreign-fixture",
                                  rssBytes=100)
            data = dict(rows=graph, births={pid:1000+pid for pid in graph},
                        arguments={400:launcher(DEVICE), 500:launcher(OTHER)})
            data["births"][100] = 1000
            data_path = root/"graph.json"
            data_path.write_text(json.dumps(data))
            request = dict(mode="snapshot", ownerPID=100, deviceUUID=DEVICE,
                           deviceRoot=ROOT, minimumBirth=1000, phases=[],
                           rememberedPIDs=[])
            workers = []
            launched = []
            counter = 0

            def worker(module, module_dir, mode="collector", delayed_ready_drain=False):
                nonlocal counter
                counter += 1
                ready = root/("ready-%d" % counter)
                class Controlled(module.WarmSnapshotWorker):
                    def launch_argv(self, descriptor):
                        return [sys.executable, str(script), str(descriptor),
                                str(self.owner_pid), self.token, str(data_path),
                                str(module_dir), str(current_dir), mode, str(ready)]
                    def start(self):
                        before = self.process
                        super().start()
                        if before is None:
                            launched.append(self.process)
                    def receive(self, deadline):
                        if delayed_ready_drain:
                            while not ready.exists():
                                module.remaining(deadline)
                                time.sleep(0.001)
                            original_read = module.os.read
                            target = self.process.stderr.fileno()
                            def read(fd, size):
                                if fd == target:
                                    # Controlled optional-read latency, not Darwin
                                    # API behavior or a change to the real 3s limit.
                                    time.sleep(3.05)
                                return original_read(fd, size)
                            module.os.read = read
                            try:
                                return super().receive(deadline)
                            finally:
                                module.os.read = original_read
                        return super().receive(deadline)
                result = Controlled()
                workers.append(result)
                return result

            foreign = subprocess.Popen([sys.executable, "-c",
                                        "import time; time.sleep(30)"])
            facts = {}
            try:
                old = worker(baseline, baseline_dir)
                expected = old.request(request)
                start = time.monotonic()
                with self.assertRaises(baseline.WorkerDeadline):
                    old.request(dict(request, wireCost=0.001))
                facts["baselineFloodDeadlineSeconds"] = time.monotonic()-start
                self.assertIsNone(old.process)
                new = worker(current, current_dir)
                start = time.monotonic()
                result = new.request(dict(request, wireCost=0.001))
                facts["candidateCompleteSnapshotSeconds"] = time.monotonic()-start

                def stable(value):
                    return {k:v for k,v in value.items()
                            if k not in ("startedEpoch", "censusCompletedEpoch")}
                # The original727 wire baseline predates these later accepted
                # collector proof fields. This inert graph must exercise neither
                # route; keep the complete current record comparison strict.
                expected_current = dict(expected["value"])
                for field in ("coherentCensusRefreshes", "verifiedAbsentRememberedChildren"):
                    self.assertNotIn(field, expected_current)
                    self.assertEqual(result["value"][field], [])
                    expected_current[field] = []
                self.assertEqual(stable(expected_current), stable(result["value"]))
                self.assertEqual(result["qualificationFacts"]["censusReads"], 1)
                self.assertEqual(result["qualificationFacts"]["shortPIDs"], sorted(graph))
                self.assertEqual(expected["qualificationFacts"]["detailPIDs"],
                                 result["qualificationFacts"]["detailPIDs"])
                transport = result["qualificationFacts"]["transport"]
                self.assertEqual(transport["wireMinimumIntervalSeconds"], 0.05)
                self.assertGreater(transport["rateLimited"], 3900)
                self.assertLessEqual(transport["rateLimited"], transport["dropped"])
                self.assertTrue(transport["samplingAppliesOnlyToWire"])
                self.assertTrue(transport["originalErrorRecordsForced"])
                self.assertLess(result["snapshotTransport"]["requestSeconds"], 3)
                self.assertFalse(result["snapshotTransport"]["reusedSnapshot"])
                facts["allGlobalRowsAndOwnedDetailsUnchanged"] = True
                facts["wireTransport"] = transport

                old_error = old.request(dict(request, forceFailure=True))
                new_error = new.request(dict(request, forceFailure=True))
                self.assertEqual(old_error["state"], "RETRY")
                self.assertEqual(new_error["state"], "RETRY")
                self.assertEqual(old_error["error"], new_error["error"])
                def tail_without_time(reply):
                    return [{k:v for k,v in row.items() if k!="monotonic"}
                            for row in reply["apiTraceTail"]]
                self.assertEqual(tail_without_time(old_error), tail_without_time(new_error))
                self.assertEqual(len(new_error["apiTraceTail"]), 32)
                self.assertEqual(new_error["apiTraceTail"][-1]["stage"], "error")
                # Wire attempt is the promise; a ready authenticated response
                # may win before optional stderr is drained. Its full tail above
                # is still mandatory and byte-equivalent apart from timestamps.
                self.assertGreater(new_error["qualificationFacts"]["errorWireAttempts"], 0)
                self.assertEqual(old_error["qualificationFacts"]["errorWireAttempts"],
                                 new_error["qualificationFacts"]["errorWireAttempts"])
                facts["originalFullMemoryErrorTailPreserved"] = True

                old_ready = worker(baseline, baseline_dir, "ready", True)
                start = time.monotonic()
                with self.assertRaises(baseline.WorkerDeadline):
                    old_ready.request(request)
                facts["baselineReadyFrameRejectedSeconds"] = time.monotonic()-start
                new_ready = worker(current, current_dir, "ready", True)
                start = time.monotonic()
                ready_result = new_ready.request(request)
                facts["candidateReadyFrameAcceptedSeconds"] = time.monotonic()-start
                self.assertEqual(ready_result["value"], {"fixture":"ready"})
                self.assertEqual(new_ready.diagnostic_read_calls, 0)
                self.assertTrue(ready_result["snapshotTransport"]["receiveFacts"]["responseFullyReceived"])
                self.assertLess(ready_result["snapshotTransport"]["requestSeconds"], 3)

                old_flood = worker(baseline, baseline_dir, "flood")
                old_flood.request(request)
                new_flood = worker(current, current_dir, "flood")
                flood_result = new_flood.request(request)
                self.assertGreater(old_flood.diagnostic_read_calls, 64)
                self.assertEqual(new_flood.diagnostic_read_calls, 64)
                self.assertTrue(flood_result["snapshotTransport"]["receiveFacts"]["diagnosticReadBudgetExhausted"])
                self.assertTrue(flood_result["snapshotTransport"]["diagnosticCaptureMayBeIncomplete"])
                facts["wholeRequestReads"] = {
                    "baseline":old_flood.diagnostic_read_calls,
                    "candidate":new_flood.diagnostic_read_calls}
                self.assertIsNone(foreign.poll())
            finally:
                for owned in workers:
                    owned.close()
                foreign_survived = foreign.poll() is None
                if foreign_survived:
                    foreign.kill()
                foreign.wait()
            self.assertTrue(foreign_survived)
            for process in launched:
                self.assertIsNotNone(process.poll())
                with self.assertRaises(ChildProcessError):
                    os.waitpid(process.pid, os.WNOHANG)
            facts.update(ownedChildrenLaunched=len(launched), allOwnedChildrenReaped=True,
                         foreignSameExecutableSurvivedOwnedCleanup=True,
                         actualNativeCases=0, controlledDiagnosticLatencyOnly=True)
            print(json.dumps(facts, sort_keys=True))


if __name__ == "__main__":
    unittest.main(verbosity=2)
