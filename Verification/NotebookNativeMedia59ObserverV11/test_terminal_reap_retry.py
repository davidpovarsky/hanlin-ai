"""Focused controls for the original snapshot retry cadence.

One real POSIX child is observed exited without being reaped, then its actual
parent reaps it after 0.25s. The public-census seam remains a controlled fixture:
these controls do not claim Apple/libproc or MiniApps native acceptance.
"""
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

import owned_rss_observer as observer
import test_owned_rss_observer as fixtures


class TerminalReapRetryTests(unittest.TestCase):
    def setUp(self):
        expected = os.environ.get("EXPECTED_OBSERVER_SHA256")
        if expected:
            self.assertEqual(hashlib.sha256(Path(observer.__file__).read_bytes()).hexdigest(), expected)
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.phase = Path(self.temporary.name)
        data = fixtures.rows()
        data[101]["pgid"] = 101
        births = {pid: 1000 + pid for pid in data}
        births[100] = 1000
        self.api = fixtures.FakePublicProc(
            data, births, {400: fixtures.launcher(fixtures.DEVICE),
                          500: fixtures.launcher(fixtures.OTHER)})
        self.scope = observer.OwnedScope(100, 1000, fixtures.DEVICE, fixtures.ROOT)
        self.record = dict(runnerPID=100, pid=101, processGroup=101,
                           at=dt.datetime.fromtimestamp(1101, dt.timezone.utc).isoformat())
        (self.phase / "RESOURCE-OBSERVER-DISPATCH.json").write_text(json.dumps(self.record))
        self.dispatch = observer.ObserverDispatch(100, 101, 101)
        self.live = self.phase / "LIVE.json"
        self.live.write_bytes(b"prior live evidence must not be renewed")

    def snapshot(self, request):
        return observer.collect_public_snapshot(request, self.api)

    def tick(self, deadline):
        return observer.snapshot_for_tick(self.phase, self.scope, 1000, deadline, self.dispatch)

    def test_real_parent_reap_opportunity_precedes_fresh_complete_census(self):
        child = subprocess.Popen(
            [sys.executable, "-c",
             "import os,sys; sys.stdout.write('ready\\n'); sys.stdout.flush(); os._exit(0)"],
            stdout=subprocess.PIPE, start_new_session=True)
        requests, actual_times, owner_times = [], [], []
        first_request, reaped = threading.Event(), threading.Event()
        owner_errors = []
        waiter = None
        try:
            self.assertTrue(select.select([child.stdout], [], [], 2)[0], "child readiness timed out")
            self.assertEqual(os.read(child.stdout.fileno(), 1024), b"ready\n")
            end = time.monotonic() + 2
            exited = None
            while time.monotonic() < end:
                exited = os.waitid(os.P_PID, child.pid, os.WEXITED | os.WNOHANG | os.WNOWAIT)
                if exited is not None:
                    break
                time.sleep(0.005)
            self.assertIsNotNone(exited, "actual child did not exit")
            self.assertEqual(exited.si_pid, child.pid)
            self.assertEqual(exited.si_status, 0)
            self.assertIsNone(child.returncode)  # WNOWAIT did not reap the child.

            def parent_reap():
                try:
                    if not first_request.wait(2):
                        raise AssertionError("first sample never reached the census seam")
                    time.sleep(0.25)
                    if child.wait(timeout=2) != 0:
                        raise AssertionError("owned child did not exit normally")
                    owner_times.append(time.monotonic())
                    reaped.set()
                except BaseException as error:
                    owner_errors.append(repr(error))

            waiter = threading.Thread(target=parent_reap)
            waiter.start()

            def collect(request):
                actual_times.append(time.monotonic())
                requests.append(request)
                self.assertEqual(self.scope.previous, {})
                if not reaped.is_set():
                    os.kill(child.pid, 0)  # Actual unreaped PID is still present.
                    (self.phase / "PROCESS-bootstatus.json").write_text(json.dumps(dict(
                        runnerPID=100, pid=200, processGroup=200,
                        startedAt=dt.datetime.fromtimestamp(1200, dt.timezone.utc).isoformat())))
                    first_request.set()
                    raise observer.MetadataTransition(
                        "terminal census PID does not predate the owned run: controlled child unreaped")
                self.api.rows[909] = dict(pid=909, ppid=1, pgid=101, comm="owned-helper", rssBytes=80)
                self.api.births[909] = 1909
                return self.snapshot(request)

            with patch.object(observer, "public_snapshot_request", side_effect=collect):
                snapshot, owned, timeout_retries = self.tick(time.monotonic() + 8)
            self.assertEqual(len(requests), 2)
            self.assertGreaterEqual(actual_times[1] - actual_times[0], 1)
            self.assertLess(actual_times[1] - actual_times[0], 3)
            self.assertLess(owner_times[0], actual_times[1])
            self.assertEqual(timeout_retries, 0)
            self.assertNotIn("bootstatus", {p["name"] for p in requests[0]["phases"]})
            self.assertIn("bootstatus", {p["name"] for p in requests[1]["phases"]})
            self.assertIn(909, snapshot["detailedPIDs"])
            self.assertIn(909, owned["coveredPIDs"])
            self.assertEqual(len(snapshot["metadataTransitions"]), 1)
            self.assertEqual(self.live.read_bytes(), b"prior live evidence must not be renewed")
        finally:
            first_request.set()
            if waiter is not None:
                waiter.join(timeout=3)
                self.assertFalse(waiter.is_alive(), "actual parent did not finish reaping")
            if child.poll() is None:
                child.terminate()
            child.wait(timeout=2)
            if child.stdout:
                child.stdout.close()
            print(json.dumps({
                "control": "real-parent-reap", "pid": child.pid,
                "actualAttemptMonotonic": actual_times,
                "actualParentReapedMonotonic": owner_times,
                "requestCount": len(requests), "childReturnCode": child.returncode,
                "parentErrors": owner_errors,
                "publicCensusIsControlledFixture": True,
                "nativeAcceptance": False,
            }), flush=True)
            self.assertEqual(owner_errors, [])

    def test_persistent_transition_keeps_four_attempts_and_fails_without_live(self):
        clock, sleeps, calls = [100.0], [], []
        def pause(seconds):
            sleeps.append(seconds)
            clock[0] += seconds
        def collect(request):
            calls.append((clock[0], request))
            raise observer.MetadataTransition("terminal census PID still ineligible")
        with patch.object(observer.time, "monotonic", side_effect=lambda: clock[0]), \
             patch.object(observer.time, "sleep", side_effect=pause), \
             patch.object(observer, "public_snapshot_request", side_effect=collect):
            with self.assertRaises(observer.MetadataTransition) as caught:
                self.tick(108)
        self.assertEqual([t for t, _ in calls], [100, 101, 102, 103])
        self.assertEqual(sleeps, [1, 1, 1])
        self.assertEqual(len(calls), 4)
        transitions = caught.exception.snapshot_metadata_transitions
        self.assertEqual([x["attempt"] for x in transitions], [1, 2, 3, 4])
        self.assertEqual([x["remainingOriginalMetadataSeconds"] for x in transitions], [8, 7, 6, 5])
        self.assertTrue(all(request["rememberedPIDs"] == [] for _, request in calls))
        self.assertEqual(self.scope.previous, {})
        self.assertEqual(self.scope.phase_bindings, {})
        self.assertEqual(self.live.read_bytes(), b"prior live evidence must not be renewed")
        print(json.dumps({"control": "persistent-transition", "syntheticAttemptTimes": [t for t, _ in calls],
                          "remainingBudget": [x["remainingOriginalMetadataSeconds"] for x in transitions],
                          "originalDeadline": 108, "nativeAcceptance": False}), flush=True)

    def test_no_reap_wait_without_full_next_three_second_budget(self):
        clock, calls, sleeps = [100.0], [], []
        def collect(request):
            calls.append((clock[0], request))
            clock[0] += 1.25
            raise observer.MetadataTransition("terminal census PID still ineligible")
        with patch.object(observer.time, "monotonic", side_effect=lambda: clock[0]), \
             patch.object(observer.time, "sleep", side_effect=sleeps.append), \
             patch.object(observer, "public_snapshot_request", side_effect=collect):
            with self.assertRaises(observer.MetadataTransition) as caught:
                self.tick(105)
        self.assertEqual(len(calls), 1)
        self.assertEqual(sleeps, [])
        self.assertEqual(caught.exception.snapshot_metadata_transitions[0]["remainingOriginalMetadataSeconds"], 3.75)
        self.assertEqual(self.scope.previous, {})
        self.assertEqual(self.scope.phase_bindings, {})
        self.assertEqual(self.live.read_bytes(), b"prior live evidence must not be renewed")
        print(json.dumps({"control": "insufficient-budget", "syntheticAttemptTimes": [t for t, _ in calls],
                          "remainingOriginalMetadataSeconds": 3.75,
                          "sleepCalls": sleeps, "nativeAcceptance": False}), flush=True)


if __name__ == "__main__":
    unittest.main()
