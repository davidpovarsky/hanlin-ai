import contextlib
import datetime as dt
import hashlib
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
from test_owned_rss_observer import DEVICE, OTHER, ROOT, FakePublicProc, launcher, rows


class Clock:
    def __init__(self):
        self.now = 0.0

    def monotonic(self):
        return self.now

    def sleep(self, amount):
        self.now += amount


class SnapshotTimeoutTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.phase = Path(self.temp.name)
        self.clock = Clock()
        self.addCleanup(patch.stopall)
        patch("owned_rss_observer.time.monotonic", self.clock.monotonic).start()
        patch("owned_rss_observer.time.sleep", self.clock.sleep).start()
        self.rows = rows()
        self.rows[101]["pgid"] = 101
        self.births = {pid: 1000 + pid for pid in self.rows}
        self.births[100] = 1000
        self.api = FakePublicProc(self.rows, self.births, {400: launcher(DEVICE), 500: launcher(OTHER)})
        self.scope = observer.OwnedScope(100, 1000, DEVICE, ROOT)
        self.record = dict(runnerPID=100, pid=101, processGroup=101,
                          at=dt.datetime.fromtimestamp(1101, dt.timezone.utc).isoformat())
        self.write_dispatch()
        self.dispatch = observer.ObserverDispatch(100, 101, 101)

    def write_dispatch(self):
        (self.phase / "RESOURCE-OBSERVER-DISPATCH.json").write_text(json.dumps(self.record))

    def snapshot(self, request):
        return observer.collect_public_snapshot(request, self.api)

    def tick(self, deadline=8):
        return observer.snapshot_for_tick(self.phase, self.scope, 1000, deadline, self.dispatch)

    def timeout(self):
        self.clock.now += 3
        return observer.SnapshotChildTimeout("actual full snapshot child timeout")

    def test_only_actual_full_snapshot_timeout_is_typed_and_both_children_keep_three_seconds(self):
        for mode in ("snapshot", "births"):
            error = subprocess.TimeoutExpired(["python", "snapshot"], 3)
            with self.subTest(mode=mode), patch("owned_rss_observer.subprocess.run", side_effect=error) as run:
                with self.assertRaises(observer.ObservationError) as caught:
                    observer.public_snapshot_request(dict(mode=mode, pids=[100]))
                self.assertIsInstance(caught.exception, observer.SnapshotChildTimeout) if mode == "snapshot" else self.assertNotIsInstance(caught.exception, observer.SnapshotChildTimeout)
                self.assertIs(caught.exception.__cause__, error)
                self.assertEqual(run.call_args.kwargs["timeout"], 3)

    def test_oserror_and_command_nonzero_are_never_typed_as_snapshot_timeout(self):
        class Failed:
            returncode = 1
            stdout = ""
            stderr = "public adapter failed"
        for behavior in (OSError("cannot spawn"), Failed()):
            with self.subTest(behavior=repr(behavior)):
                options = dict(side_effect=behavior) if isinstance(behavior, Exception) else dict(return_value=behavior)
                with patch("owned_rss_observer.subprocess.run", **options):
                    with self.assertRaises(observer.ObservationError) as caught:
                        observer.public_snapshot_request(dict(mode="snapshot"))
                self.assertNotIsInstance(caught.exception, observer.SnapshotChildTimeout)

    def test_one_timeout_rereads_phases_and_recollects_full_owned_group_without_scope_mutation(self):
        requests = []
        self.api.rows[909] = dict(pid=909, ppid=1, pgid=101, comm="ps", rssBytes=80)
        self.api.births[909] = 1909
        def snapshot(request):
            self.assertEqual(self.scope.previous, {})
            requests.append(request)
            if len(requests) == 1:
                (self.phase / "PROCESS-bootstatus.json").write_text(json.dumps(dict(
                    runnerPID=100, pid=200, processGroup=200,
                    startedAt=dt.datetime.fromtimestamp(1200, dt.timezone.utc).isoformat())))
                raise self.timeout()
            return self.snapshot(request)
        with patch("owned_rss_observer.public_snapshot_request", side_effect=snapshot):
            result, owned, retried = self.tick()
        self.assertEqual(retried, 1)
        self.assertEqual(len(requests), 2)
        self.assertEqual([p["name"] for p in requests[0]["phases"]], ["resource-observer"])
        self.assertEqual({p["name"] for p in requests[1]["phases"]}, {"bootstatus", "resource-observer"})
        self.assertIn(909, self.api.detail_reads)
        self.assertIn(909, result["detailedPIDs"])
        self.assertIn(909, owned["coveredPIDs"])
        self.assertIn(101, owned["activePhaseGroups"])
        self.assertNotIn(900, owned["coveredPIDs"])

    def test_second_timeout_aborts_with_no_third_child_or_scope_history(self):
        def fail(_):
            raise self.timeout()
        with patch("owned_rss_observer.public_snapshot_request", side_effect=fail) as call:
            with self.assertRaises(observer.SnapshotChildTimeout):
                self.tick()
        self.assertEqual(call.call_count, 2)
        self.assertEqual(self.scope.previous, {})
        self.assertEqual(self.scope.phase_bindings, {})

    def test_one_timeout_budget_is_shared_across_metadata_retries(self):
        calls = []
        def snapshot(_):
            calls.append(1)
            if len(calls) == 2:
                raise observer.MetadataTransition("phase changing")
            raise self.timeout()
        with patch("owned_rss_observer.public_snapshot_request", side_effect=snapshot):
            with self.assertRaises(observer.SnapshotChildTimeout):
                self.tick()
        self.assertEqual(len(calls), 3)
        self.assertEqual(self.scope.previous, {})

    def test_timeout_on_fourth_original_attempt_does_not_add_a_fifth(self):
        calls = []
        def snapshot(_):
            calls.append(1)
            if len(calls) < 4:
                raise observer.MetadataTransition("phase changing")
            raise self.timeout()
        with patch("owned_rss_observer.public_snapshot_request", side_effect=snapshot):
            with self.assertRaises(observer.SnapshotChildTimeout):
                self.tick()
        self.assertEqual(len(calls), 4)

    def test_no_retry_without_remaining_full_three_second_budget(self):
        def snapshot(_):
            raise self.timeout()
        with patch("owned_rss_observer.public_snapshot_request", side_effect=snapshot) as call:
            with self.assertRaisesRegex(observer.ObservationError, "no complete original 3s"):
                self.tick(deadline=5)
        self.assertEqual(call.call_count, 1)
        self.assertEqual(self.scope.previous, {})

    def test_protocol_abort_and_malformed_response_do_not_retry(self):
        for payload in ('{"state":"ABORT","error":"unreadable metadata"}', "not-json", "{}"):
            with self.subTest(payload=payload), patch("owned_rss_observer.command", return_value=payload) as call:
                with self.assertRaises((observer.ObservationError, json.JSONDecodeError)):
                    self.tick()
                self.assertEqual(call.call_count, 1)
        self.assertEqual(self.scope.previous, {})

    def test_ownership_failure_does_not_retry_or_mutate_previous(self):
        self.api.births[100] = 1001
        with patch("owned_rss_observer.public_snapshot_request", side_effect=self.snapshot) as call:
            with self.assertRaisesRegex(observer.ObservationError, "original runner identity"):
                self.tick()
        self.assertEqual(call.call_count, 1)
        self.assertEqual(self.scope.previous, {})

    def test_late_complete_snapshot_is_rejected_before_scope_selection(self):
        def late(request):
            self.clock.now = 8.01
            return self.snapshot(request)
        with patch("owned_rss_observer.public_snapshot_request", side_effect=late):
            with self.assertRaisesRegex(observer.ObservationError, "freshness"):
                self.tick()
        self.assertEqual(self.scope.previous, {})
        self.assertEqual(self.scope.phase_bindings, {})

    def test_dispatch_is_exact_aware_and_raw_digest_pinned(self):
        value = self.dispatch.read(self.phase)
        self.assertEqual((value["pid"], value["pgid"], value["startedEpoch"]), (101, 101, 1101))
        self.assertFalse(value["terminal"])
        self.assertEqual(value["digest"], hashlib.sha256(
            (self.phase / "RESOURCE-OBSERVER-DISPATCH.json").read_bytes()).hexdigest())
        with (self.phase / "RESOURCE-OBSERVER-DISPATCH.json").open("a") as stream:
            stream.write("\n")
        with self.assertRaisesRegex(observer.ObservationError, "identity changed"):
            self.dispatch.read(self.phase)

    def test_wrong_dispatch_owner_pid_group_or_timestamp_fails_closed_before_snapshot(self):
        for key, bad in [("runnerPID", 999), ("runnerPID", True), ("pid", 999),
                         ("processGroup", 100), ("processGroup", True), ("at", None),
                         ("at", "1970-01-01T00:18:21"), ("at", "invalid"),
                         ("at", "1970-01-01T00:00:00+00:00")]:
            original = self.record[key]
            with self.subTest(key=key, bad=bad):
                self.record[key] = bad
                self.write_dispatch()
                self.dispatch = observer.ObserverDispatch(100, 101, 101)
                with patch("owned_rss_observer.public_snapshot_request") as call:
                    with self.assertRaises(observer.ObservationError):
                        self.tick()
                    call.assert_not_called()
            self.record[key] = original

    def test_missing_or_incomplete_dispatch_exhausts_existing_metadata_budget_without_launch(self):
        path = self.phase / "RESOURCE-OBSERVER-DISPATCH.json"
        for partial in (None, "{"):
            if path.exists():
                path.unlink()
            if partial is not None:
                path.write_text(partial)
            with self.subTest(partial=partial), patch("owned_rss_observer.public_snapshot_request") as call:
                with self.assertRaises(observer.MetadataTransition):
                    self.tick()
                call.assert_not_called()

    def test_observer_must_already_have_its_original_dedicated_process_group(self):
        for values in [(100, 101, 100), (100, 100, 100), (100, True, True)]:
            with self.subTest(values=values), self.assertRaises(observer.ObservationError):
                observer.ObserverDispatch(*values)

    def test_dispatch_group_must_match_actual_public_process_identity(self):
        self.api.rows[101]["pgid"] = 90
        self.api.rows[909] = dict(pid=909, ppid=1, pgid=101, comm="ps", rssBytes=80)
        self.api.births[909] = 1909
        with patch("owned_rss_observer.public_snapshot_request", side_effect=self.snapshot):
            with self.assertRaisesRegex(observer.ObservationError, "unbound original phase"):
                self.tick()

    def test_later_observer_pid_reuse_cannot_inherit_group_custody(self):
        with patch("owned_rss_observer.public_snapshot_request", side_effect=self.snapshot):
            self.tick()
            self.api.births[101] += 1
            with self.assertRaisesRegex(observer.ObservationError, "unbound original phase"):
                self.tick()

    @contextlib.contextmanager
    def main_environment(self, snapshot, machine, stop=False, births=None):
        (self.phase / "RESULT-create-simulator.json").write_text('{"owned":true}')
        if stop:
            (self.phase / "RESOURCE-STOP.json").write_text('{"ownerPID":100}')
        argv = ["observer", "--owner-pid", "100", "--phase-dir", str(self.phase),
                "--device-uuid", DEVICE, "--footprint-cap-gib", "3",
                "--peer-remaining-gib", "0", "--os-margin-gib", "0", "--max-seconds", "100"]
        with contextlib.ExitStack() as stack:
            stack.enter_context(patch.object(sys, "argv", argv))
            stack.enter_context(patch("owned_rss_observer.os.getpid", return_value=101))
            stack.enter_context(patch("owned_rss_observer.os.getpgrp", return_value=101))
            stack.enter_context(patch("owned_rss_observer.births_for",
                                      **(dict(side_effect=births) if births else dict(return_value={100:1000}))))
            stack.enter_context(patch("owned_rss_observer.new_device_birth_floor", return_value=1000))
            call = stack.enter_context(patch("owned_rss_observer.public_snapshot_request", side_effect=snapshot))
            stack.enter_context(patch("owned_rss_observer.machine_sample", side_effect=machine))
            yield call

    @staticmethod
    def machine():
        return dict(physicalBytes=16*observer.GIB, availablePercent=50,
                    availableBytes=8*observer.GIB, pressure=1, swapUsedBytes=0)

    def test_main_publishes_only_complete_fresh_retry_sample_then_original_stop(self):
        calls = []
        def snapshot(request):
            calls.append(request)
            if len(calls) == 1:
                self.assertFalse((self.phase/"resource-observer"/"LIVE.json").exists())
                raise self.timeout()
            self.clock.now += 0.2
            return self.snapshot(request)
        with self.main_environment(snapshot, self.machine, stop=True):
            self.assertEqual(observer.main(), 0)
        live = json.loads((self.phase/"resource-observer"/"LIVE.json").read_text())
        self.assertEqual(live["fullSnapshotTimeoutRetries"], 1)
        self.assertEqual(live["sequence"], 0)
        self.assertLessEqual(live["samplerSeconds"], 8)
        self.assertFalse(live["policy"]["violations"])
        self.assertIn(101, live["owned"]["activePhaseGroups"])
        self.assertEqual(len((self.phase/"resource-observer"/"SAMPLES.jsonl").read_text().splitlines()), 1)

    def test_main_does_not_renew_live_when_retry_finishes_after_last_good_deadline(self):
        snapshot_calls = []
        machine_calls = []
        first_live = []
        def snapshot(request):
            snapshot_calls.append(request)
            if len(snapshot_calls) == 2:
                first_live.append((self.phase/"resource-observer"/"LIVE.json").read_bytes())
                raise self.timeout()
            if len(snapshot_calls) == 3:
                self.clock.now += 2
            return self.snapshot(request)
        def machine():
            machine_calls.append(1)
            self.clock.now += 0.2 if len(machine_calls) == 1 else 2.3
            return self.machine()
        with self.main_environment(snapshot, machine):
            self.assertEqual(observer.main(), 2)
        output = self.phase/"resource-observer"
        self.assertEqual(len(snapshot_calls), 3)
        self.assertEqual((output/"LIVE.json").read_bytes(), first_live[0])
        self.assertEqual(len((output/"SAMPLES.jsonl").read_text().splitlines()), 1)
        self.assertIn("freshness", json.loads((output/"RESOURCE-ABORT.json").read_text())["error"])
        self.assertGreater(self.clock.now, 8.2)
        self.assertLess(self.clock.now, 9)  # Tick+8 still fits; last-good+8 is the actual stricter guard.

    def test_main_machine_timeout_is_fatal_without_retry_or_live(self):
        def machine():
            raise observer.ObservationError("machine child timeout")
        with self.main_environment(self.snapshot, machine) as call:
            self.assertEqual(observer.main(), 2)
            self.assertEqual(call.call_count, 1)
        self.assertFalse((self.phase/"resource-observer"/"LIVE.json").exists())

    def test_main_initial_birth_timeout_never_reaches_snapshot_retry(self):
        with self.main_environment(self.snapshot, self.machine,
                                   births=observer.ObservationError("birth child timeout")) as call:
            self.assertEqual(observer.main(), 2)
            call.assert_not_called()
        self.assertFalse((self.phase/"resource-observer"/"LIVE.json").exists())


class RealBoundedCommandTest(unittest.TestCase):
    def test_real_three_second_child_timeout_is_typed_and_direct_child_is_reaped(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)/"child.pid"
            code = "import os,time;from pathlib import Path;Path(" + repr(str(path)) + ").write_text(str(os.getpid()));time.sleep(30)"
            started = time.monotonic()
            with self.assertRaises(observer.SnapshotChildTimeout) as caught:
                observer.command([sys.executable, "-c", code], full_snapshot=True)
            elapsed = time.monotonic() - started
            self.assertGreaterEqual(elapsed, 2.8)
            self.assertIsInstance(caught.exception.__cause__, subprocess.TimeoutExpired)
            self.assertEqual(caught.exception.__cause__.timeout, 3)
            pid = int(path.read_text())
            with self.assertRaises(ChildProcessError):
                os.waitpid(pid, os.WNOHANG)
            # This proves only the direct child; no descendant/subtree-reaping claim.


if __name__ == "__main__":
    unittest.main(verbosity=2)
