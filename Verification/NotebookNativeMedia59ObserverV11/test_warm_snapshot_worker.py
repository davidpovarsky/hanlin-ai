"""Real subprocess transport checks; no macOS/native acceptance is claimed."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

import owned_rss_observer as observer
from warm_snapshot_worker import WarmSnapshotWorker, WorkerDeadline, WorkerError
from test_owned_rss_observer import DEVICE, OTHER, ROOT, launcher, rows


FIXTURE = r'''
import json, os, pathlib, socket, sys, time
sys.path.insert(0, sys.argv[5])
import warm_snapshot_worker as transport
import owned_rss_observer as observer
from test_owned_rss_observer import FakePublicProc

def compute(request):
    if request.get('delay'):
        time.sleep(request['delay'])
    data=json.loads(pathlib.Path(sys.argv[4]).read_text())
    api=FakePublicProc({int(k):v for k,v in data['rows'].items()},
                      {int(k):v for k,v in data['births'].items()},
                      {int(k):v for k,v in data['arguments'].items()})
    return dict(state='OK',value=observer.collect_public_snapshot(request,api=api))

if sys.argv[6]=='normal':
    transport.serve(int(sys.argv[1]),int(sys.argv[2]),sys.argv[3],compute)
else:
    with socket.socket(fileno=int(sys.argv[1])) as sock:
        msg=transport.receive_frame(sock,transport.REQUEST_LIMIT,time.monotonic()+3)
        if sys.argv[6]=='eof':
            sys.exit(0)
        reply=dict(token=msg['token'],sequence=msg['sequence'],pid=os.getpid(),result=compute(msg['request']))
        if sys.argv[6]=='stale': reply['sequence']-=1
        if sys.argv[6]=='foreign': reply['pid']=os.getppid()
        if sys.argv[6]=='token': reply['token']='0'*32
        transport.send_frame(sock,reply,transport.RESPONSE_LIMIT,time.monotonic()+3)
'''


class FixtureWorker(WarmSnapshotWorker):
    def __init__(self, script, data, fault="normal"):
        super().__init__()
        self.script, self.data, self.fault = script, data, fault
        self.launched = []

    def launch_argv(self, descriptor):
        return [sys.executable, str(self.script), str(descriptor),
                str(self.owner_pid), self.token, str(self.data),
                str(Path(__file__).parent), self.fault]

    def start(self):
        previous = self.process
        super().start()
        if previous is None:
            self.launched.append(self.process)


class WarmSnapshotTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.script = self.root / "fixture.py"
        self.script.write_text(FIXTURE)
        self.data_path = self.root / "processes.json"
        self.data = dict(rows=rows(), births={pid: 1000 + pid for pid in rows()},
                         arguments={400: launcher(DEVICE), 500: launcher(OTHER)})
        self.data["births"][100] = 1000
        self.write_data()

    def write_data(self):
        self.data_path.write_text(json.dumps(self.data))

    def worker(self, fault="normal"):
        worker = FixtureWorker(self.script, self.data_path, fault)
        self.addCleanup(worker.close)
        return worker

    def request(self):
        return dict(mode="snapshot", ownerPID=100, deviceUUID=DEVICE,
                    deviceRoot=ROOT, minimumBirth=1000, phases=[], rememberedPIDs=[])

    def test_same_real_worker_recollects_changed_graph_and_owned_memory(self):
        worker = self.worker()
        first = worker.request(self.request())
        self.data["rows"][402]["rssBytes"] += 8192
        self.data["rows"][707] = dict(pid=707, ppid=100, pgid=100,
                                     comm="new-owned-child", rssBytes=9000)
        self.data["births"][707] = 1707
        self.write_data()
        second = worker.request(self.request())
        self.assertEqual(first["snapshotTransport"]["workerPID"],
                         second["snapshotTransport"]["workerPID"])
        self.assertEqual(len(worker.launched), 1)
        self.assertNotIn("707", first["value"]["rows"])
        self.assertIn("707", second["value"]["rows"])
        self.assertEqual(second["value"]["rows"]["402"]["rssBytes"] -
                         first["value"]["rows"]["402"]["rssBytes"], 8192)
        self.assertNotIn(501, second["value"]["detailedPIDs"])
        self.assertGreaterEqual(second["value"]["startedEpoch"], first["value"]["startedEpoch"])
        self.assertEqual(second["snapshotTransport"]["requestSequence"], 2)
        self.assertFalse(second["snapshotTransport"]["reusedSnapshot"])
        worker.close()
        self.assertTrue(all(p.poll() is not None for p in worker.launched))

    def test_actual_three_second_timeout_reaps_only_owned_child_before_retry(self):
        worker = self.worker()
        foreign = subprocess.Popen([sys.executable, "-c", "import time;time.sleep(30)"])
        self.addCleanup(lambda: (foreign.kill(), foreign.wait()) if foreign.poll() is None else None)
        worker.request(self.request())
        owned = worker.process
        started = time.monotonic()
        with self.assertRaises(WorkerDeadline):
            worker.request(dict(self.request(), delay=10))
        elapsed = time.monotonic() - started
        self.assertGreaterEqual(elapsed, 2.9)
        self.assertLess(elapsed, 4.2)
        self.assertIsNotNone(owned.poll())
        self.assertIsNone(foreign.poll())
        self.assertIsNone(worker.process)
        result = worker.request(self.request())
        self.assertNotEqual(result["snapshotTransport"]["workerPID"], owned.pid)
        worker.close()
        self.assertTrue(all(p.poll() is not None for p in worker.launched))

    def test_stale_foreign_token_and_partial_response_are_not_retryable_timeouts(self):
        for fault in ("stale", "foreign", "token", "eof"):
            with self.subTest(fault=fault):
                worker = self.worker(fault)
                with self.assertRaises(WorkerError) as caught:
                    worker.request(self.request())
                self.assertNotIsInstance(caught.exception, WorkerDeadline)
                self.assertTrue(all(p.poll() is not None for p in worker.launched))
                self.assertIsNone(worker.process)

    def test_observer_routes_real_fresh_worker_values_and_types_only_actual_snapshot_timeout(self):
        worker = self.worker()
        with patch.object(observer, "_WARM_SNAPSHOT_WORKER", worker):
            value = observer.public_snapshot_request(self.request())
        self.assertIn(402, value["rows"])
        self.assertEqual(value["snapshotTransport"]["mode"], "warm-serial")
        worker.close()
        for mode in ("snapshot", "births"):
            for failure in (WorkerDeadline("deadline"), WorkerError("bad identity")):
                with self.subTest(mode=mode, failure=type(failure).__name__):
                    with patch.object(observer, "_WARM_SNAPSHOT_WORKER", worker), \
                            patch.object(worker, "request", side_effect=failure):
                        with self.assertRaises(observer.ObservationError) as caught:
                            observer.public_snapshot_request(dict(mode=mode))
                    self.assertEqual(isinstance(caught.exception, observer.SnapshotChildTimeout),
                                     mode == "snapshot" and isinstance(failure, WorkerDeadline))


if __name__ == "__main__":
    unittest.main(verbosity=2)
