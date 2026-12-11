"""Explicit five-second transport profile controls; not macOS/native acceptance.

Real socket/owned-subprocess checks cover complete 26KB frames, child agreement,
deadline/kill/reap and foreign-child survival. Controlled-clock tests cover the
unchanged absolute eight-second sample budget. Default-three controls live in
their original unchanged modules.
"""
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
import test_snapshot_timeout as timeout_fixture

FIXTURE = r"""
import os, sys, time
sys.path.insert(0, sys.argv[4])
import warm_snapshot_worker as transport
def compute(request):
    time.sleep(request.get("delay", 0))
    return dict(state="OK", value=dict(marker=request["marker"],
                                      payloadBytes=len(request.get("padding", ""))))
transport.serve(int(sys.argv[1]), int(sys.argv[2]), sys.argv[3], compute,
                request_seconds=int(sys.argv[5]))
"""

class FiveWorker(transport.WarmSnapshotWorker):
    def __init__(self, script):
        super().__init__(request_seconds=5)
        self.script = script
        self.launched = []
    def launch_argv(self, descriptor):
        return [sys.executable, str(self.script), str(descriptor),
                str(self.owner_pid), self.token, str(Path(__file__).parent), "5"]
    def start(self):
        previous = self.process
        super().start()
        if previous is None:
            self.launched.append(self.process)

class OperationalTransportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.script = Path(self.temp.name) / "five_worker.py"
        self.script.write_text(FIXTURE)
        self.worker = FiveWorker(self.script)
        self.addCleanup(self.worker.close)

    def test_real_large_frame_completes_after_three_seconds_with_same_five_second_child(self):
        first = self.worker.request(dict(marker="first", delay=3.15, padding="x" * 26000))
        facts = first["snapshotTransport"]
        self.assertEqual(first["value"], dict(marker="first", payloadBytes=26000))
        self.assertGreaterEqual(facts["requestSeconds"], 3.15)
        self.assertLess(facts["requestSeconds"], 5)
        self.assertEqual(facts["deadlineSeconds"], 5)
        self.assertGreater(facts["sendFacts"]["frameBytes"], 26000)
        self.assertTrue(facts["sendFacts"]["sendCompleted"])
        second = self.worker.request(dict(marker="second"))
        self.assertEqual(second["value"]["marker"], "second")
        self.assertEqual(second["snapshotTransport"]["workerPID"], facts["workerPID"])
        self.assertEqual(second["snapshotTransport"]["requestSequence"], 2)
        self.assertFalse(second["snapshotTransport"]["reusedSnapshot"])
        self.worker.close()
        self.assertEqual(len(self.worker.launched), 1)
        self.assertIsNotNone(self.worker.launched[0].poll())

    def test_real_five_second_timeout_reaps_only_owned_child_and_preserves_declared_diagnostics(self):
        foreign = subprocess.Popen([sys.executable, "-c", "import time;time.sleep(20)"])
        self.addCleanup(lambda: (foreign.kill(), foreign.wait()) if foreign.poll() is None else None)
        self.worker.request(dict(marker="warm"))
        owned = self.worker.process
        started = time.monotonic()
        with self.assertRaises(transport.WorkerDeadline) as caught:
            self.worker.request(dict(marker="late", delay=8))
        elapsed = time.monotonic() - started
        self.assertGreaterEqual(elapsed, 4.9)
        self.assertLess(elapsed, 6.2)
        self.assertIsNotNone(owned.poll())
        self.assertIsNone(foreign.poll())
        self.assertIsNone(self.worker.process)
        self.assertNotIn("three-second", str(caught.exception))
        self.assertNotIn("three-second", str(caught.exception.__cause__))
        clean = observer.sanitized_parent_request_diagnostics(caught.exception.parent_request_diagnostics)
        self.assertEqual(clean["requestDeadlineSeconds"], 5)
        self.assertEqual(clean["custody"], "CLOSED")
        self.assertEqual(clean["outcome"], "DEADLINE")

    def test_only_explicit_supported_profiles_and_production_child_arguments(self):
        default = transport.WarmSnapshotWorker()
        self.addCleanup(default.close)
        default.token = "a" * 32
        self.worker.token = "b" * 32
        original_argv = transport.WarmSnapshotWorker.launch_argv(default, 11)
        five_argv = transport.WarmSnapshotWorker.launch_argv(self.worker, 11)
        self.assertEqual(len(original_argv), 6)
        self.assertEqual(default.request_seconds, 3)
        self.assertEqual(len(five_argv), 7)
        self.assertEqual(five_argv[-1], "5")
        for invalid in (True, 3.0, 4, 6, "5", None):
            with self.subTest(invalid=invalid), self.assertRaises(transport.WorkerError):
                transport.WarmSnapshotWorker(request_seconds=invalid)
        result = subprocess.run(
            [sys.executable, str(Path(observer.__file__)), "--owner-pid", str(os.getpid()),
             "--phase-dir", self.temp.name, "--device-uuid", timeout_fixture.DEVICE,
             "--footprint-cap-gib", "1", "--peer-remaining-gib", "0",
             "--max-seconds", "10", "--snapshot-request-seconds", "5"],
            capture_output=True, text=True, timeout=3)
        self.assertEqual(result.returncode, 2)
        self.assertIn("requires warm-serial", result.stderr)
        self.assertFalse((Path(self.temp.name) / "resource-observer").exists())

class OperationalBudgetTests(unittest.TestCase):
    setUp = timeout_fixture.SnapshotTimeoutTests.setUp
    write_dispatch = timeout_fixture.SnapshotTimeoutTests.write_dispatch
    snapshot = timeout_fixture.SnapshotTimeoutTests.snapshot

    def tick(self):
        return observer.snapshot_for_tick(self.phase, self.scope, 1000, 8,
                                          self.dispatch, request_seconds=5)

    def test_phase_read_cost_is_charged_before_first_whole_request(self):
        original = observer.read_phases
        def phases(*args):
            value = original(*args)
            self.clock.now += 3.01
            return value
        with patch.object(observer, "read_phases", side_effect=phases), \
                patch.object(observer, "public_snapshot_request") as request:
            with self.assertRaisesRegex(observer.ObservationError, "before dispatch"):
                self.tick()
        request.assert_not_called()
        self.assertEqual(self.scope.previous, {})

    def test_real_budget_sized_timeout_cannot_start_second_five_second_request(self):
        def fail(_):
            self.clock.now += 5
            raise observer.SnapshotChildTimeout("complete five-second timeout")
        with patch.object(observer, "public_snapshot_request", side_effect=fail) as request:
            with self.assertRaisesRegex(observer.ObservationError, "operational 5s"):
                self.tick()
        self.assertEqual(request.call_count, 1)
        self.assertEqual(self.clock.now, 5)
        self.assertEqual(self.scope.previous, {})

    def test_metadata_transition_wait_requires_full_one_plus_five_budget(self):
        def fail(_):
            self.clock.now += 2.01
            raise observer.MetadataTransition("unreaped terminal")
        with patch.object(observer, "public_snapshot_request", side_effect=fail) as request:
            with self.assertRaises(observer.MetadataTransition):
                self.tick()
        self.assertEqual(request.call_count, 1)
        self.assertEqual(self.clock.now, 2.01)
        self.assertEqual(self.scope.previous, {})

    def test_actual_reap_wait_cost_is_rechecked_before_next_dispatch(self):
        def overslept(_):
            self.clock.now += 3.01
        with patch.object(observer, "public_snapshot_request",
                          side_effect=observer.MetadataTransition("unreaped terminal")) as request, \
                patch.object(observer.time, "sleep", side_effect=overslept):
            with self.assertRaisesRegex(observer.ObservationError, "before dispatch"):
                self.tick()
        self.assertEqual(request.call_count, 1)
        self.assertEqual(self.scope.previous, {})

    def test_late_complete_snapshot_still_fails_before_scope_selection(self):
        def late(request):
            self.clock.now = 8.01
            return self.snapshot(request)
        with patch.object(observer, "public_snapshot_request", side_effect=late):
            with self.assertRaisesRegex(observer.ObservationError, "freshness"):
                self.tick()
        self.assertEqual(self.scope.previous, {})
        self.assertEqual(self.scope.phase_bindings, {})

    def test_original_four_metadata_attempts_are_never_extended(self):
        with patch.object(observer, "public_snapshot_request",
                          side_effect=observer.MetadataTransition("transition")) as request:
            with self.assertRaises(observer.MetadataTransition):
                self.tick()
        self.assertEqual(request.call_count, 4)
        self.assertEqual(self.clock.now, 3)
        self.assertEqual(self.scope.previous, {})

    def test_original_one_typed_timeout_retry_is_never_extended(self):
        def fail(_):
            self.clock.now += 0.1
            raise observer.SnapshotChildTimeout("typed early deadline seam")
        with patch.object(observer, "public_snapshot_request", side_effect=fail) as request:
            with self.assertRaises(observer.SnapshotChildTimeout):
                self.tick()
        self.assertEqual(request.call_count, 2)
        self.assertEqual(self.scope.previous, {})


class OperationalMainTests(unittest.TestCase):
    setUp = timeout_fixture.SnapshotTimeoutTests.setUp
    write_dispatch = timeout_fixture.SnapshotTimeoutTests.write_dispatch
    snapshot = timeout_fixture.SnapshotTimeoutTests.snapshot
    main_environment = timeout_fixture.SnapshotTimeoutTests.main_environment
    machine = staticmethod(timeout_fixture.SnapshotTimeoutTests.machine)

    def factory(self, profiles, closed, close_cost=0):
        class Worker:
            def __init__(inner, request_seconds=3):
                inner.request_seconds = request_seconds
                profiles.append(request_seconds)
            def close(inner):
                closed.append(inner.request_seconds)
                self.clock.now += close_cost
        return Worker

    def profile_arguments(self):
        return patch.object(sys, "argv", sys.argv + [
            "--snapshot-transport", "warm-serial", "--snapshot-request-seconds", "5"])

    def test_birth_bootstrap_remains_three_then_closed_before_first_five_second_sample(self):
        profiles, closed = [], []
        def births(_):
            self.assertEqual(observer._WARM_SNAPSHOT_WORKER.request_seconds, 3)
            self.clock.now += 2.9
            return {100: 1000}
        def snapshot(request):
            self.assertEqual(closed, [3])
            self.assertEqual(observer._WARM_SNAPSHOT_WORKER.request_seconds, 5)
            self.clock.now += 3.2
            return self.snapshot(request)
        with self.main_environment(snapshot, self.machine, stop=True), \
                self.profile_arguments(), \
                patch.object(transport, "WarmSnapshotWorker", self.factory(profiles, closed, 0.5)), \
                patch.object(observer, "births_for", side_effect=births):
            self.assertEqual(observer.main(), 0)
        self.assertEqual(profiles, [3, 5])
        self.assertEqual(closed, [3, 5])
        self.assertGreaterEqual(self.clock.now, 7.1)
        self.assertLess(self.clock.now, 10)
        output = self.phase / "resource-observer"
        live = json.loads((output / "LIVE.json").read_text())
        self.assertAlmostEqual(live["samplerSeconds"], 3.2)
        self.assertEqual(json.loads((output / "CONFIG.json").read_text())["snapshot_request_seconds"], 5)
        self.assertIsNone(observer._WARM_SNAPSHOT_WORKER)

    def test_five_second_profile_does_not_renew_live_after_original_last_good_eight_seconds(self):
        profiles, closed, saved, requests = [], [], [], []
        def snapshot(request):
            requests.append(1)
            if len(requests) == 1:
                self.clock.now += 0.2
            else:
                saved.append((self.phase / "resource-observer" / "LIVE.json").read_bytes())
                self.clock.now += 3.2
            return self.snapshot(request)
        def machine():
            if len(requests) == 2:
                self.clock.now += 4.1
            return self.machine()
        with self.main_environment(snapshot, machine), self.profile_arguments(), \
                patch.object(transport, "WarmSnapshotWorker", self.factory(profiles, closed)):
            self.assertEqual(observer.main(), 2)
        self.assertEqual(profiles, [3, 5])
        self.assertEqual(closed, [3, 5])
        self.assertEqual(len(requests), 2)
        output = self.phase / "resource-observer"
        self.assertEqual((output / "LIVE.json").read_bytes(), saved[0])
        self.assertEqual(len((output / "SAMPLES.jsonl").read_text().splitlines()), 1)
        self.assertIn("freshness", json.loads((output / "RESOURCE-ABORT.json").read_text())["error"])
        self.assertGreater(self.clock.now, 8.2)
        self.assertLess(self.clock.now, 9)
        self.assertIsNone(observer._WARM_SNAPSHOT_WORKER)

    def test_birth_failure_never_promotes_five_second_profile_or_publishes_live(self):
        profiles, closed = [], []
        with self.main_environment(self.snapshot, self.machine,
                                   births=observer.ObservationError("original birth timeout")) as request, \
                self.profile_arguments(), \
                patch.object(transport, "WarmSnapshotWorker", self.factory(profiles, closed)):
            self.assertEqual(observer.main(), 2)
        request.assert_not_called()
        self.assertEqual(profiles, [3])
        self.assertEqual(closed, [3])
        self.assertFalse((self.phase / "resource-observer" / "LIVE.json").exists())
        self.assertIsNone(observer._WARM_SNAPSHOT_WORKER)

if __name__ == "__main__":
    unittest.main(verbosity=2)
