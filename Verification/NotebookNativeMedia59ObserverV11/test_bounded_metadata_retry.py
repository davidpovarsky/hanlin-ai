"""Bounded semantic-retry controls using the original collector and transport.

Subprocesses, sockets, clocks and child reap are real in transport tests. Public
process metadata uses the existing controlled FakePublicProc; these tests do not
claim Darwin/libproc, simulator, native59 or product acceptance.
"""
import datetime as dt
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
import warm_snapshot_worker as transport
import test_owned_rss_observer as fixtures
import test_warm_snapshot_worker as original_frames
import test_snapshot_timeout as timeout_fixture
import test_operational_snapshot_profile as operational_fixture

FIXTURE = r"""
import datetime as dt, json, os, pathlib, sys, time
from unittest.mock import patch
sys.path.insert(0, sys.argv[4])
import owned_rss_observer as observer
import warm_snapshot_worker as transport
import test_owned_rss_observer as fixtures

configuration = pathlib.Path(sys.argv[5])
sequence = 0
def compute(request):
    global sequence
    sequence += 1
    config = json.loads(configuration.read_text())
    journal = pathlib.Path(config["journal"])
    def record(event, **extra):
        with journal.open("a") as stream:
            stream.write(json.dumps(dict(event=event, sequence=sequence,
                pid=os.getpid(), monotonic=time.monotonic(), **extra)) + "\n")
    record("begin", phaseNames=[p["name"] for p in request["phases"]])
    time.sleep(config.get("firstDelay" if sequence == 1 else "laterDelay", 0))
    rows = fixtures.rows()
    rows[101]["pgid"] = 101
    for pid in range(20000, 20320):
        rows[pid] = dict(pid=pid, ppid=1, pgid=pid,
                        comm="unrelated-helper", rssBytes=123)
    failing = config["scenario"] == "always" or (
        config["scenario"] == "transient" and sequence == 1)
    if failing:
        rows[707] = dict(pid=707, ppid=100, pgid=707,
                        comm="new-unknown-child", rssBytes=999)
    else:
        rows[909] = dict(pid=909, ppid=1, pgid=101,
                        comm="fresh-owned-helper", rssBytes=8192)
        rows[402]["rssBytes"] += sequence * 4096
    births = {pid: 1000 + pid for pid in rows}
    births[100] = 1000
    class API(fixtures.FakePublicProc):
        def detail(self, pid):
            if pid == 707:
                raise observer.ProcessDisappeared(pid, 2)
            return super().detail(pid)
    api = API(rows, births, {400: fixtures.launcher(fixtures.DEVICE),
                            500: fixtures.launcher(fixtures.OTHER)})
    with patch.object(observer, "TracedPublicLibproc", return_value=api):
        result = transport.original_result(request)
    if config.get("phaseFile") and sequence == 1:
        pathlib.Path(config["phaseFile"]).write_text(json.dumps(dict(
            runnerPID=100, pid=200, processGroup=200,
            startedAt=dt.datetime.fromtimestamp(1200, dt.timezone.utc).isoformat())))
    record("end", state=result["state"], censusPIDs=sorted(rows),
           detailPIDs=api.detail_reads)
    return result
transport.serve(int(sys.argv[1]), int(sys.argv[2]), sys.argv[3], compute,
                request_seconds=5)
"""


class BoundedWorker(transport.WarmSnapshotWorker):
    def __init__(self, script, configuration):
        super().__init__(request_seconds=5)
        self.script, self.configuration = script, configuration
        self.launched = []

    def launch_argv(self, descriptor):
        return [sys.executable, str(self.script), str(descriptor),
                str(self.owner_pid), self.token, str(Path(__file__).parent),
                str(self.configuration)]

    def start(self):
        previous = self.process
        super().start()
        if previous is None:
            self.launched.append(self.process)


class BoundedRetryTransportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.phase = Path(self.temp.name)
        self.script = self.phase / "original_collector_worker.py"
        self.script.write_text(FIXTURE)
        self.config_path = self.phase / "configuration.json"
        self.journal = self.phase / "collector-events.jsonl"
        self.config = dict(scenario="ok", firstDelay=0, laterDelay=0,
                           journal=str(self.journal))
        self.write_config()
        self.worker = BoundedWorker(self.script, self.config_path)
        self.addCleanup(self.worker.close)
        record = dict(runnerPID=100, pid=101, processGroup=101,
                      at=dt.datetime.fromtimestamp(1101, dt.timezone.utc).isoformat())
        (self.phase / "RESOURCE-OBSERVER-DISPATCH.json").write_text(json.dumps(record))
        self.dispatch = observer.ObserverDispatch(100, 101, 101)
        self.scope = observer.OwnedScope(100, 1000, fixtures.DEVICE, fixtures.ROOT)

    def write_config(self):
        self.config_path.write_text(json.dumps(self.config))

    @staticmethod
    def request():
        return dict(mode="snapshot", ownerPID=100, deviceUUID=fixtures.DEVICE,
                    deviceRoot=fixtures.ROOT, minimumBirth=1000, phases=[],
                    rememberedPIDs=[], rememberedProcesses=[])

    def events(self):
        return [json.loads(line) for line in self.journal.read_text().splitlines()]

    def test_real_completed_retry_recollects_full_second_sequence_inside_short_remaining_budget(self):
        self.config.update(scenario="transient", firstDelay=4.15, laterDelay=0.10,
                           phaseFile=str(self.phase / "PROCESS-bootstatus.json"))
        self.write_config()
        started = time.monotonic()
        outer_deadline = started + 8
        with patch.object(observer, "_WARM_SNAPSHOT_WORKER", self.worker):
            snapshot, owned, timeouts = observer.snapshot_for_tick(
                self.phase, self.scope, 1000, outer_deadline, self.dispatch,
                request_seconds=5)
        finished = time.monotonic()
        facts = snapshot["snapshotTransport"]
        self.assertEqual(timeouts, 0)
        self.assertEqual(self.worker.completed, 2)
        self.assertEqual(len(self.worker.launched), 1)
        self.assertEqual(facts["requestSequence"], 2)
        self.assertEqual(facts["workerPID"], self.worker.launched[0].pid)
        self.assertTrue(facts["absoluteDeadlineCap"])
        self.assertEqual(facts["requestProfileSeconds"], 5)
        self.assertGreater(facts["deadlineSeconds"], 0)
        self.assertLess(facts["deadlineSeconds"], 3)
        self.assertLessEqual(finished, outer_deadline)
        self.assertTrue(facts["receiveFacts"]["responseFullyReceived"])
        self.assertGreater(facts["receiveFacts"]["responseExpectedBytes"], 26000)
        self.assertFalse(facts["reusedSnapshot"])
        self.assertIn(909, snapshot["detailedPIDs"])
        self.assertIn(909, owned["coveredPIDs"])
        self.assertNotIn(707, snapshot["rows"])
        self.assertNotIn(20000, snapshot["detailedPIDs"])
        self.assertEqual(len(snapshot["metadataTransitions"]), 1)
        self.assertIn("707 flavor=2", snapshot["metadataTransitions"][0]["error"])
        self.assertFalse((self.phase / "LIVE.json").exists())
        events = self.events()
        self.assertEqual([(e["event"], e["sequence"]) for e in events],
                         [("begin", 1), ("end", 1), ("begin", 2), ("end", 2)])
        self.assertEqual(events[1]["state"], "RETRY")
        self.assertEqual(events[3]["state"], "OK")
        self.assertGreaterEqual(events[2]["monotonic"] - events[1]["monotonic"], 1)
        self.assertNotIn("bootstatus", events[0]["phaseNames"])
        self.assertIn("bootstatus", events[2]["phaseNames"])
        self.assertIn(707, events[1]["censusPIDs"])
        self.assertNotIn(707, events[3]["censusPIDs"])
        self.assertIn(909, events[3]["detailPIDs"])
        self.worker.close()
        self.assertTrue(all(child.poll() is not None for child in self.worker.launched))
        print(json.dumps(dict(control="real-complete-semantic-retry",
              seconds=finished-started, workerPIDs=[p.pid for p in self.worker.launched],
              completedSequences=2, effectiveRetrySeconds=facts["deadlineSeconds"],
              firstUnknownPIDWasNotAccepted=True, nativeAcceptance=False)), flush=True)

    def test_real_capped_timeout_reaps_owned_child_and_never_extends_five_seconds(self):
        foreign = subprocess.Popen([sys.executable, "-c", "import time;time.sleep(30)"])
        self.addCleanup(lambda: (foreign.kill(), foreign.wait()) if foreign.poll() is None else None)
        for cap_seconds, delay, lower, upper in [(0.35, 2, 0.30, 1.5), (30, 8, 4.9, 6.2)]:
            with self.subTest(cap_seconds=cap_seconds):
                self.config.update(scenario="ok", firstDelay=0, laterDelay=delay)
                self.write_config()
                self.worker.request(self.request())
                child = self.worker.process
                started = time.monotonic()
                with self.assertRaises(transport.WorkerDeadline) as caught:
                    self.worker.request(self.request(), absolute_deadline=started + cap_seconds)
                elapsed = time.monotonic() - started
                self.assertGreaterEqual(elapsed, lower)
                self.assertLess(elapsed, upper)
                self.assertIsNone(self.worker.process)
                self.assertIsNotNone(child.poll())
                with self.assertRaises(ChildProcessError):
                    os.waitpid(child.pid, os.WNOHANG)
                self.assertIsNone(foreign.poll())
                clean = observer.sanitized_parent_request_diagnostics(
                    caught.exception.parent_request_diagnostics)
                self.assertTrue(clean["absoluteDeadlineCap"])
                self.assertEqual(clean["requestProfileSeconds"], 5)
                self.assertEqual(clean["custody"], "CLOSED")
                self.assertEqual(clean["outcome"], "DEADLINE")
                self.assertGreater(clean["requestDeadlineSeconds"], 0)
                self.assertLessEqual(clean["requestDeadlineSeconds"], min(cap_seconds, 5))
                self.assertNotIn("three-second", str(caught.exception))
                for invalid in (float("nan"), float("inf"), 5.01, -1):
                    bad = dict(clean, requestDeadlineSeconds=invalid)
                    self.assertEqual(observer.sanitized_parent_request_diagnostics(bad), {})
                print(json.dumps(dict(control="real-capped-timeout", cap=cap_seconds,
                      seconds=elapsed, ownedPID=child.pid, ownedReaped=True,
                      foreignSurvived=True, nativeAcceptance=False)), flush=True)

    def test_repeated_unknown_candidate_is_never_skipped_or_accepted(self):
        self.config.update(scenario="always", firstDelay=0.02, laterDelay=0.02)
        self.write_config()
        with patch.object(observer, "_WARM_SNAPSHOT_WORKER", self.worker):
            with self.assertRaises(observer.MetadataTransition) as caught:
                observer.snapshot_for_tick(self.phase, self.scope, 1000,
                    time.monotonic() + 8, self.dispatch, request_seconds=5)
        self.assertEqual(self.worker.completed, 4)
        self.assertEqual(len(self.worker.launched), 1)
        self.assertEqual(len(caught.exception.snapshot_metadata_transitions), 4)
        self.assertTrue(all("707 flavor=2" in record["error"]
                           for record in caught.exception.snapshot_metadata_transitions))
        self.assertEqual(self.scope.previous, {})
        self.assertEqual(self.scope.phase_bindings, {})
        self.assertFalse((self.phase / "LIVE.json").exists())
        endings = [e for e in self.events() if e["event"] == "end"]
        self.assertEqual([e["state"] for e in endings], ["RETRY"] * 4)
        self.assertTrue(all(707 in e["censusPIDs"] for e in endings))

    def test_invalid_and_expired_caps_do_not_launch_or_leave_serial_guard_locked(self):
        for cap in (True, "later", float("nan"), float("inf"), 0, -1):
            with self.subTest(cap=repr(cap)), self.assertRaises(transport.WorkerError):
                self.worker.request(self.request(), absolute_deadline=cap)
            self.assertEqual(self.worker.launched, [])
        with self.assertRaises(transport.WorkerDeadline):
            self.worker.request(self.request(), absolute_deadline=time.monotonic() - 0.01)
        self.assertEqual(self.worker.launched, [])
        result = self.worker.request(self.request(), absolute_deadline=time.monotonic() + 1)
        self.assertEqual(result["state"], "OK")
        self.assertEqual(result["snapshotTransport"]["requestSequence"], 1)

    def test_unclosed_capped_worker_remains_fatal_and_is_not_a_retryable_timeout(self):
        self.worker.request(self.request())
        self.config["laterDelay"] = 2
        self.write_config()
        child = self.worker.process
        with patch.object(observer, "_WARM_SNAPSHOT_WORKER", self.worker), \
                patch.object(self.worker, "close", side_effect=OSError("controlled unclosed custody")):
            with self.assertRaises(observer.ObservationError) as caught:
                observer.public_snapshot_request(
                    self.request(), absolute_deadline=time.monotonic() + 0.10)
        self.assertNotIsInstance(caught.exception, observer.SnapshotChildTimeout)
        self.assertEqual(self.worker.sequence, 2)
        self.assertEqual(len(self.worker.launched), 1)
        diagnostics = observer.parent_request_diagnostics_from_error(caught.exception)
        self.assertEqual(diagnostics["custody"], "UNCLOSED")
        self.worker.close()
        self.assertIsNotNone(child.poll())


class BoundedFrameWorker(original_frames.FixtureWorker):
    def __init__(self, script, data, fault):
        transport.WarmSnapshotWorker.__init__(self, request_seconds=5)
        self.script, self.data, self.fault = script, data, fault
        self.launched = []


class BoundedFrameTests(unittest.TestCase):
    setUp = original_frames.WarmSnapshotTests.setUp
    write_data = original_frames.WarmSnapshotTests.write_data
    request = original_frames.WarmSnapshotTests.request

    def test_capped_request_keeps_all_original_frame_and_identity_denials(self):
        for fault in ("stale", "foreign", "token", "eof"):
            with self.subTest(fault=fault):
                worker = BoundedFrameWorker(self.script, self.data_path, fault)
                self.addCleanup(worker.close)
                with self.assertRaises(transport.WorkerError) as caught:
                    worker.request(self.request(), absolute_deadline=time.monotonic() + 1)
                self.assertNotIsInstance(caught.exception, transport.WorkerDeadline)
                self.assertIsNone(worker.process)
                self.assertTrue(all(child.poll() is not None for child in worker.launched))


class BoundedControllerTests(unittest.TestCase):
    setUp = timeout_fixture.SnapshotTimeoutTests.setUp
    write_dispatch = timeout_fixture.SnapshotTimeoutTests.write_dispatch
    snapshot = timeout_fixture.SnapshotTimeoutTests.snapshot
    main_environment = timeout_fixture.SnapshotTimeoutTests.main_environment
    machine = staticmethod(timeout_fixture.SnapshotTimeoutTests.machine)
    factory = operational_fixture.OperationalMainTests.factory
    profile_arguments = operational_fixture.OperationalMainTests.profile_arguments

    @staticmethod
    def completed_retry():
        error = observer.MetadataTransition("complete controlled semantic RETRY")
        error.completed_warm_metadata_retry = True
        return error

    def tick(self):
        return observer.snapshot_for_tick(self.phase, self.scope, 1000, 8,
                                          self.dispatch, request_seconds=5)

    def test_phase_cost_after_original_backoff_cannot_dispatch_past_outer_deadline(self):
        calls = []
        original = observer.read_phases
        phase_calls = []
        def phases(*args):
            result = original(*args)
            phase_calls.append(1)
            if len(phase_calls) == 2:
                self.clock.now += 3
            return result
        def collect(request, **kwargs):
            calls.append(kwargs)
            self.clock.now += 4.2
            raise self.completed_retry()
        with patch.object(observer, "read_phases", side_effect=phases), \
                patch.object(observer, "public_snapshot_request", side_effect=collect):
            with self.assertRaises(observer.ObservationError):
                self.tick()
        self.assertEqual(calls, [{}])
        self.assertGreater(self.clock.now, 8)
        self.assertEqual(self.scope.previous, {})

    def test_uncompleted_transition_keeps_original_full_budget_requirement(self):
        calls = []
        def collect(request, **kwargs):
            calls.append(kwargs)
            self.clock.now += 4.2
            raise observer.MetadataTransition("no complete warm response")
        with patch.object(observer, "public_snapshot_request", side_effect=collect):
            with self.assertRaises(observer.MetadataTransition):
                self.tick()
        self.assertEqual(calls, [{}])
        self.assertEqual(self.clock.now, 4.2)
        self.assertEqual(self.scope.previous, {})

    def test_capped_retry_cannot_renew_live_after_late_machine_completion(self):
        profiles, closed, saved, calls, machines = [], [], [], [], []
        def collect(request, **kwargs):
            calls.append(kwargs)
            if len(calls) == 2:
                saved.append((self.phase / "resource-observer/LIVE.json").read_bytes())
                self.clock.now += 4
                raise self.completed_retry()
            self.clock.now += 0.1
            return self.snapshot(request)
        def machine():
            machines.append(1)
            self.clock.now += 0.1 if len(machines) == 1 else 2.2
            return self.machine()
        with self.main_environment(collect, machine), self.profile_arguments(), \
                patch.object(transport, "WarmSnapshotWorker", self.factory(profiles, closed)):
            self.assertEqual(observer.main(), 2)
        self.assertEqual(len(calls), 3)
        self.assertEqual(calls[:2], [{}, {}])
        self.assertAlmostEqual(calls[2]["absolute_deadline"], 8.2)
        output = self.phase / "resource-observer"
        self.assertEqual((output / "LIVE.json").read_bytes(), saved[0])
        self.assertEqual(len((output / "SAMPLES.jsonl").read_text().splitlines()), 1)
        self.assertIn("freshness", json.loads((output / "RESOURCE-ABORT.json").read_text())["error"])
        self.assertEqual(profiles, [3, 5])
        self.assertEqual(closed, [3, 5])

    def test_cold_path_cannot_ignore_an_absolute_retry_cap(self):
        with patch.object(observer, "_WARM_SNAPSHOT_WORKER", None), \
                patch.object(observer, "command") as command:
            with self.assertRaises(observer.ObservationError):
                observer.public_snapshot_request(dict(mode="snapshot"), absolute_deadline=8)
        command.assert_not_called()


if __name__ == "__main__":
    unittest.main(verbosity=2)
