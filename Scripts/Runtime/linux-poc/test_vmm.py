"""Pure adversarial receipt/ownership controls. These fixtures are NOT engine runs."""
import base64
import copy
import hashlib
import json
from pathlib import Path
import signal
import tempfile
import itertools
import ast
import os
import sys
import threading
import time
import unittest
from unittest import mock

import run_poc
import vmm_driver as vmm


def output_row(text, code=0):
    raw = text.replace("\n", "\r\n").encode()
    return {"termination": "exited(" + str(code) + ")", "seconds": 0.1,
            "raw_output_base64": base64.b64encode(raw).decode(), "raw_output_sha256": hashlib.sha256(raw).hexdigest(),
            "normalized_output": text, "normalized_output_sha256": hashlib.sha256(text.encode()).hexdigest()}


def synthetic_rows():
    rows = [{"check": name, "status": "passed", "run_id": "SYNTHETIC-UNIT-FIXTURE"} for name in vmm.CHECKS]
    rows[0].update(enabled=False, prepared=False, fresh_root=True)
    rows[1].update(installed_kernels=["7.3.8-0-virt"], kernel_apk_sha256=vmm.KERNEL_SHA,
                   rootfs_sha256=run_poc.ROOTFS_SHA256,
                   imported_kernel_image_sha256="d2d937d4a37ba0684f91a39432440c29e750eff4057fafe17985388820a114ea",
                   metadata_writer="original_LinuxRootImageBuilder_finish", apk_database_registration=False)
    rows[2].update(selection="release", release="7.3.8-0-virt", route="original_VMM", jit_enabled=False, jit_prepared=False)
    rows[3].update(output_row("VMM_STDOUT\nVMM_STDERR\n7.3.8-0-virt\n3.25.0\n", 7))
    payload = "VMM-owned-fixture-שלום\x00🍎".encode()
    rows[4].update(bytes=len(payload), sha256=hashlib.sha256(payload).hexdigest())
    workers = [dict(output_row("VMM_CONCURRENT_" + str(index) + "_OK\n"), index=index) for index in range(8)]
    set_workers(rows, workers)
    rows[5].update(count=8, indices=list(range(8)), all_ready_before_release=True)
    rows[6].update(output_row("HANLIN_ALLOWED_FIXTURE\nVMM_BOUNDARIES_OK\n"))
    rows[7].update(output_row("VMM_LOOPBACK_OK\n"), fixture_port_forwarding_enabled=False, fixture_port=38465,
                   fixture_port_transports=["tcp", "udp"], external_network_requested=False, network_confinement_proven=False)
    rows[8].update(termination_kind="signaled", signal=9, readiness_observed=True)
    rows[9].update(output_row("VMM_RESUMED_OK\n"))
    rows[-1].update({key: False for key in ("jit_enabled", "jit_prepared", "product_acceptance", "physical_device_acceptance",
                        "distribution_allowed", "license_accepted", "security_accepted", "performance_comparison", "automatic_replay")})
    return rows


def set_workers(rows, workers):
    raw = ("\n".join(json.dumps(row, sort_keys=True) for row in workers) + "\n").encode()
    rows[5].update(workers_jsonl_base64=base64.b64encode(raw).decode(), workers_jsonl_sha256=hashlib.sha256(raw).hexdigest())


class ReceiptControls(unittest.TestCase):
    def assert_rejected(self, mutate):
        rows = synthetic_rows()
        mutate(rows)
        with self.assertRaises((RuntimeError, ValueError, KeyError)):
            vmm.verify_rows(rows, "SYNTHETIC-UNIT-FIXTURE")

    def test_complete_synthetic_contract_only(self):
        vmm.verify_rows(synthetic_rows(), "SYNTHETIC-UNIT-FIXTURE")

    def test_partial_checks_rejected(self):
        self.assert_rejected(lambda rows: rows.pop())

    def test_failed_check_rejected(self):
        self.assert_rejected(lambda rows: rows[4].update(status="failed"))

    def test_foreign_run_rejected(self):
        self.assert_rejected(lambda rows: rows[6].update(run_id="another-run"))

    def test_native_route_cannot_satisfy_vmm(self):
        self.assert_rejected(lambda rows: rows[2].update(route="native", selection="native"))

    def test_different_kernel_rejected(self):
        self.assert_rejected(lambda rows: rows[2].update(release="6.12.120-swipterm"))

    def test_jit_enabled_rejected(self):
        self.assert_rejected(lambda rows: rows[2].update(jit_enabled=True))

    def test_changed_imported_image_rejected(self):
        self.assert_rejected(lambda rows: rows[1].update(imported_kernel_image_sha256="0" * 64))

    def test_changed_rootfs_rejected(self):
        self.assert_rejected(lambda rows: rows[1].update(rootfs_sha256="0" * 64))

    def test_fabricated_metadata_scope_rejected(self):
        self.assert_rejected(lambda rows: rows[1].update(metadata_writer="test-fixture"))

    def test_changed_exit_rejected(self):
        self.assert_rejected(lambda rows: rows[3].update(termination="exited(0)"))

    def test_changed_raw_output_rejected(self):
        self.assert_rejected(lambda rows: rows[3].update(raw_output_base64=base64.b64encode(b"forged").decode()))

    def test_file_payload_mismatch_rejected(self):
        self.assert_rejected(lambda rows: rows[4].update(sha256="0" * 64))

    def test_no_barrier_readiness_rejected(self):
        self.assert_rejected(lambda rows: rows[5].update(all_ready_before_release=False))

    def test_duplicate_worker_rejected_even_with_recomputed_container_hash(self):
        def mutate(rows):
            workers = [json.loads(line) for line in base64.b64decode(rows[5]["workers_jsonl_base64"]).splitlines()]
            workers[-1] = copy.deepcopy(workers[0])
            set_workers(rows, workers)
        self.assert_rejected(mutate)

    def test_wrong_worker_output_rejected_even_with_recomputed_hashes(self):
        def mutate(rows):
            workers = [json.loads(line) for line in base64.b64decode(rows[5]["workers_jsonl_base64"]).splitlines()]
            workers[2].update(output_row("UNEXPECTED\n"))
            set_workers(rows, workers)
        self.assert_rejected(mutate)

    def test_missing_cancellation_readiness_rejected(self):
        self.assert_rejected(lambda rows: rows[8].update(readiness_observed=False))

    def test_wrong_signal_rejected(self):
        self.assert_rejected(lambda rows: rows[8].update(signal=15))

    def test_external_network_scope_rejected(self):
        self.assert_rejected(lambda rows: rows[7].update(external_network_requested=True))

    def test_fixture_port_mismatch_rejected(self):
        self.assert_rejected(lambda rows: rows[7].update(fixture_port=22))

    def test_loopback_does_not_prove_network_confinement(self):
        self.assert_rejected(lambda rows: rows[7].update(network_confinement_proven=True))

    def test_nonfinite_worker_duration_rejected(self):
        def mutate(rows):
            workers = [json.loads(line) for line in base64.b64decode(rows[5]["workers_jsonl_base64"]).splitlines()]
            workers[0]["seconds"] = float("nan")
            set_workers(rows, workers)
        self.assert_rejected(mutate)

    def test_physical_claim_rejected(self):
        self.assert_rejected(lambda rows: rows[-1].update(physical_device_acceptance=True))

    def test_nonfinite_duration_rejected(self):
        self.assert_rejected(lambda rows: rows[3].update(seconds=float("nan")))

    def test_negative_duration_rejected(self):
        self.assert_rejected(lambda rows: rows[9].update(seconds=-1))


def process(pid, ppid, group, started="original"):
    return {"pid": pid, "ppid": ppid, "pgid": group, "started": started, "rss_bytes": 1024, "command": "synthetic-fixture"}


class OwnershipControls(unittest.TestCase):
    def test_child_new_session_is_still_owned(self):
        owner = process(10, 1, 10)
        table = {10: owner, 11: process(11, 10, 11), 12: process(12, 11, 11)}
        self.assertEqual([row["pid"] for row in vmm.owned_descendants(table, owner, {})], [10, 11, 12])

    def test_foreign_owner_not_selected(self):
        owner = process(10, 1, 10)
        table = {10: owner, 20: process(20, 1, 20), 21: process(21, 20, 20)}
        self.assertEqual([row["pid"] for row in vmm.owned_descendants(table, owner, {})], [10])

    def test_observed_reparented_child_remains_owned(self):
        owner = process(10, 1, 10)
        known = {11: process(11, 10, 11)}
        table = {11: process(11, 1, 11)}
        self.assertEqual([row["pid"] for row in vmm.owned_descendants(table, owner, known)], [11])

    def test_reused_pid_not_selected(self):
        owner = process(10, 1, 10)
        known = {11: process(11, 10, 11)}
        table = {11: process(11, 1, 11, "replacement-owner")}
        self.assertEqual(vmm.owned_descendants(table, owner, known), [])

    def test_failed_start_hook_kills_only_actual_launched_group(self):
        child = mock.Mock(pid=123456)
        child.poll.return_value = None
        child.wait.return_value = -9
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            (work / "receipts").mkdir()
            def reject(actual):
                self.assertIs(actual, child)
                raise RuntimeError("synthetic start-hook failure")
            with mock.patch.object(run_poc.subprocess, "Popen", return_value=child), mock.patch.object(run_poc.os, "killpg") as killed:
                with self.assertRaisesRegex(RuntimeError, "start-hook failure"):
                    run_poc.invoke(["NOT_EXECUTED_UNIT_FIXTURE"], work, {}, 1, "fixture", on_start=reject)
                killed.assert_called_once_with(123456, signal.SIGKILL)
                child.wait.assert_called_once_with(timeout=5)

    def test_failed_running_receipt_kills_only_actual_launched_group(self):
        child = mock.Mock(pid=123456)
        child.poll.return_value = None
        child.wait.return_value = -signal.SIGKILL
        original_error = OSError("synthetic initial running-receipt failure")
        events = []
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            (work / "receipts").mkdir()
            def save(path, value):
                self.assertEqual(path, work / "receipts/fixture-running.json")
                self.assertEqual(value["owned_pid"], child.pid)
                events.append("initial_receipt")
                raise original_error
            def kill(group, number):
                events.append("kill")
            def wait(*, timeout):
                events.append("wait")
                return -signal.SIGKILL
            child.wait.side_effect = wait
            on_start = mock.Mock()
            with mock.patch.object(run_poc.subprocess, "Popen", return_value=child), \
                 mock.patch.object(run_poc, "write_json", side_effect=save) as saved, \
                 mock.patch.object(run_poc.os, "killpg", side_effect=kill) as killed:
                with self.assertRaises(OSError) as raised:
                    run_poc.invoke(["NOT_EXECUTED_UNIT_FIXTURE"], work, {}, 1, "fixture", on_start=on_start)
            self.assertIs(raised.exception, original_error)
            on_start.assert_not_called()
            saved.assert_called_once()
            killed.assert_called_once_with(child.pid, signal.SIGKILL)
            child.wait.assert_called_once_with(timeout=5)
            self.assertEqual(events, ["initial_receipt", "kill", "wait"])

    def test_failed_soak_start_receipt_reaps_only_actual_launched_group(self):
        child = mock.Mock(pid=123456, returncode=None)
        child.poll.return_value = None
        original_error = OSError("synthetic initial soak-receipt failure")
        events = []
        original_save = run_poc.write_json
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            (work / "receipts").mkdir()
            def save(path, value):
                if path == work / "receipts/soak-process.json":
                    self.assertEqual(value["pid"], child.pid)
                    events.append("initial_receipt")
                    raise original_error
                self.assertEqual(path, work / "receipts/soak.json")
                events.append("failed_summary")
                original_save(path, value)
            def kill(group, number):
                events.append("kill")
            def wait(*, timeout):
                events.append("wait")
                child.returncode = -signal.SIGTERM
                return child.returncode
            child.wait.side_effect = wait
            propagated = None
            result = None
            with mock.patch.object(run_poc.subprocess, "Popen", return_value=child), \
                 mock.patch.object(run_poc, "write_json", side_effect=save), \
                 mock.patch.object(run_poc.os, "killpg", side_effect=kill) as killed:
                try:
                    result = run_poc.invoke_soak(["NOT_EXECUTED_UNIT_FIXTURE"], work, {}, 1800)
                except OSError as error:
                    propagated = error
            killed.assert_called_once_with(child.pid, signal.SIGTERM)
            child.wait.assert_called_once_with(timeout=5)
            self.assertIsNone(propagated)
            self.assertEqual(events, ["initial_receipt", "kill", "wait", "failed_summary"])
            self.assertFalse(result["acceptance_checks_passed"])
            self.assertEqual(result["exit"], -signal.SIGTERM)
            self.assertEqual(result["watchdog_reason"],
                             "watchdog_exception: OSError: synthetic initial soak-receipt failure")
            self.assertEqual(result["host_sample_count"], 0)
            self.assertEqual(result["native_row_count"], 0)
            self.assertEqual(json.loads((work / "receipts/soak.json").read_text()), result)

    def test_start_hook_error_survives_child_exit_before_owned_signal(self):
        child = mock.Mock(pid=123456)
        child.poll.return_value = None
        child.wait.return_value = 0
        original_error = OSError("synthetic start-hook failure before child exit")
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            (work / "receipts").mkdir()
            on_start = mock.Mock(side_effect=original_error)
            with mock.patch.object(run_poc.subprocess, "Popen", return_value=child), \
                 mock.patch.object(run_poc.os, "killpg",
                                   side_effect=ProcessLookupError("controlled exit between poll and signal")) as killed:
                with self.assertRaises(OSError) as raised:
                    run_poc.invoke(["NOT_EXECUTED_UNIT_FIXTURE"], work, {}, 1, "fixture", on_start=on_start)
            on_start.assert_called_once_with(child)
            child.poll.assert_called_once_with()
            killed.assert_called_once_with(child.pid, signal.SIGKILL)
            self.assertEqual(
                (raised.exception is original_error, child.wait.call_args_list),
                (True, [mock.call(timeout=5)]),
                "A child exit during owned signaling must preserve the start error and still reap that child",
            )


    def test_expired_deadline_rejects_zero_exit_and_reaps_on_signal_race(self):
        self.maxDiff = None
        command = ["NOT_EXECUTED_UNIT_FIXTURE"]
        timeout = 1.125
        observed = []
        expected = []
        for expired, vanished in ((False, False), (True, False), (True, True)):
            child = mock.Mock(pid=123456, returncode=None)
            waits = []
            def wait(*, timeout):
                waits.append(timeout)
                if expired and len(waits) == 1:
                    raise run_poc.subprocess.TimeoutExpired(command, timeout)
                child.returncode = 0
                return 0
            child.wait.side_effect = wait
            missing = ProcessLookupError("controlled exit after deadline") if vanished else None
            with tempfile.TemporaryDirectory() as directory:
                work = Path(directory)
                (work / "receipts").mkdir()
                raised = None
                returned = None
                with mock.patch.object(run_poc.subprocess, "Popen", return_value=child), \
                     mock.patch.object(run_poc.os, "killpg", side_effect=missing) as killed:
                    try:
                        returned = run_poc.invoke(command, work, {}, timeout, "fixture")
                    except Exception as error:
                        raised = error
                receipt_path = work / "receipts/fixture.json"
                receipt = json.loads(receipt_path.read_text()) if receipt_path.exists() else None
                observed.append({
                    "expired": expired, "group_vanished": vanished,
                    "error_type": type(raised).__name__ if raised is not None else None,
                    "deadline_error": raised is not None and "timed_out=True" in str(raised),
                    "returned_success": returned is not None,
                    "wait_timeouts": waits, "owned_signal_calls": killed.call_args_list,
                    "durable_receipt": None if receipt is None else {
                        key: receipt[key] for key in ("exit", "timed_out", "timeout_seconds", "owned_pid", "owned_process_group")
                    },
                })
            expected.append({
                "expired": expired, "group_vanished": vanished,
                "error_type": "RuntimeError" if expired else None,
                "deadline_error": expired, "returned_success": not expired,
                "wait_timeouts": [timeout, 5] if expired else [timeout],
                "owned_signal_calls": [mock.call(child.pid, signal.SIGKILL)] if expired else [],
                "durable_receipt": {"exit": 0, "timed_out": expired, "timeout_seconds": timeout,
                                    "owned_pid": child.pid, "owned_process_group": child.pid},
            })
        self.assertEqual(observed, expected)



class CleanupControls(unittest.TestCase):
    def test_disappearing_leader_does_not_skip_cross_session_child(self):
        owner = process(10, 1, 10)
        child = process(11, 1, 11)
        table = {11: child, 20: process(20, 1, 20)}
        known = {11: process(11, 10, 11)}
        launched = mock.Mock(pid=10)
        launched.poll.return_value = None
        signals = []
        def kill(pid, number):
            signals.append((pid, number))
            if number == signal.SIGKILL:
                table.pop(pid, None)
        with mock.patch.object(vmm, "processes", side_effect=lambda **kwargs: dict(table)), \
             mock.patch.object(vmm, "process_identity", side_effect=lambda pid, **kwargs: table.get(pid)), \
             mock.patch.object(vmm.os, "getpgid", side_effect=ProcessLookupError()), \
             mock.patch.object(vmm.os, "kill", side_effect=kill), mock.patch.object(vmm.os, "killpg") as groups:
            result = vmm.cleanup_owned(launched, owner, known)
        self.assertTrue(result["complete"])
        self.assertTrue(result["leader_disappeared"])
        self.assertEqual(result["remaining"], [])
        self.assertIn((11, signal.SIGSTOP), signals)
        self.assertIn((11, signal.SIGKILL), signals)
        self.assertFalse(any(pid == 20 for pid, _ in signals))
        groups.assert_not_called()

    def test_persistent_matching_child_never_claims_cleanup(self):
        owner = process(10, 1, 10)
        table = {11: process(11, 1, 11)}
        launched = mock.Mock(pid=10)
        launched.poll.return_value = 0
        ticks = (number / 4 for number in itertools.count())
        with mock.patch.object(vmm, "processes", side_effect=lambda **kwargs: dict(table)), \
             mock.patch.object(vmm, "process_identity", side_effect=lambda pid, **kwargs: table.get(pid)), \
             mock.patch.object(vmm.os, "kill"), mock.patch.object(vmm.os, "killpg"), \
             mock.patch.object(vmm.time, "monotonic", side_effect=lambda: next(ticks)), mock.patch.object(vmm.time, "sleep"):
            result = vmm.cleanup_owned(launched, owner, {11: process(11, 10, 11)})
        self.assertFalse(result["complete"])
        self.assertEqual([row["pid"] for row in result["remaining"]], [11])
        self.assertTrue(any("deadline" in error for error in result["errors"]))

    def test_pid_reuse_never_signalled_during_cleanup(self):
        owner = process(10, 1, 10)
        table = {11: process(11, 1, 11, "different-owner")}
        launched = mock.Mock(pid=10)
        launched.poll.return_value = 0
        with mock.patch.object(vmm, "processes", side_effect=lambda **kwargs: dict(table)), \
             mock.patch.object(vmm.os, "kill") as killed, mock.patch.object(vmm.os, "killpg") as groups:
            result = vmm.cleanup_owned(launched, owner, {11: process(11, 10, 11)})
        self.assertTrue(result["complete"])
        killed.assert_not_called()
        groups.assert_not_called()

    def test_caller_can_tighten_allocation_rss_caps(self):
        limits = vmm.effective_limits({"maximum_owned_allocated_bytes": vmm.GiB, "maximum_owned_group_rss_bytes": 2 * vmm.GiB})
        self.assertEqual(limits["maximum_owned_allocated_bytes"], vmm.GiB)
        self.assertEqual(limits["maximum_owned_group_rss_bytes"], 2 * vmm.GiB)
        self.assertEqual(limits["minimum_host_free_disk_bytes"], 6 * vmm.GiB)

    def test_caller_cannot_loosen_default_limits(self):
        with self.assertRaises(RuntimeError):
            vmm.effective_limits({"maximum_owned_allocated_bytes": 3 * vmm.GiB})
        with self.assertRaises(RuntimeError):
            vmm.effective_limits({"minimum_host_free_disk_bytes": vmm.GiB})

    def test_full_snapshot_failure_still_cleans_frozen_cross_session_child(self):
        owner = process(10, 1, 10)
        table = {11: process(11, 1, 11)}
        launched = mock.Mock(pid=10)
        launched.poll.return_value = 0
        def kill(pid, number):
            if number == signal.SIGKILL:
                table.pop(pid, None)
        with mock.patch.object(vmm, "processes", side_effect=[dict(table), RuntimeError("full table unavailable"), RuntimeError("full table unavailable")]), \
             mock.patch.object(vmm, "process_identity", side_effect=lambda pid, **kwargs: table.get(pid)), \
             mock.patch.object(vmm.os, "kill", side_effect=kill) as killed, mock.patch.object(vmm.os, "killpg"):
            result = vmm.cleanup_owned(launched, owner, {11: process(11, 10, 11)})
        self.assertIn(mock.call(11, signal.SIGSTOP), killed.call_args_list)
        self.assertIn(mock.call(11, signal.SIGKILL), killed.call_args_list)
        self.assertEqual(result["unresolved_frozen"], [])
        self.assertEqual(result["frozen_cleanup"][0]["status"], "TERMINATED_RECHECKED")
        self.assertFalse(result["complete"])  # Lost full-table coverage remains explicit.

    def test_fallback_reused_pid_is_not_killed(self):
        owner = process(10, 1, 10)
        table = {11: process(11, 1, 11)}
        launched = mock.Mock(pid=10)
        launched.poll.return_value = 0
        with mock.patch.object(vmm, "processes", side_effect=[table, RuntimeError("table failure"), RuntimeError("table failure")]), \
             mock.patch.object(vmm, "process_identity", return_value={"pid": 11, "started": "new-owner"}), \
             mock.patch.object(vmm.os, "kill") as killed, mock.patch.object(vmm.os, "killpg"):
            result = vmm.cleanup_owned(launched, owner, {11: process(11, 10, 11)})
        self.assertEqual(killed.call_args_list, [mock.call(11, signal.SIGSTOP)])
        self.assertEqual(result["frozen_cleanup"][0]["status"], "ORIGINAL_IDENTITY_GONE")

    def test_targeted_lookup_failure_is_explicit_incomplete_cleanup(self):
        owner = process(10, 1, 10)
        table = {11: process(11, 1, 11)}
        launched = mock.Mock(pid=10)
        launched.poll.return_value = 0
        with mock.patch.object(vmm, "processes", side_effect=[table, RuntimeError("table failure"), RuntimeError("table failure")]), \
             mock.patch.object(vmm, "process_identity", side_effect=RuntimeError("targeted lookup unavailable")), \
             mock.patch.object(vmm.os, "kill") as killed, mock.patch.object(vmm.os, "killpg"):
            result = vmm.cleanup_owned(launched, owner, {11: process(11, 10, 11)})
        self.assertFalse(result["complete"])
        self.assertEqual([row["pid"] for row in result["unresolved_frozen"]], [11])
        self.assertEqual(killed.call_args_list, [mock.call(11, signal.SIGSTOP)])

    def test_targeted_lookup_rejects_wrong_pid(self):
        value = mock.Mock(returncode=0, stdout="12 Tue Dec 8 15:00:00 2026\n")
        with mock.patch.object(vmm.subprocess, "run", return_value=value):
            with self.assertRaises(RuntimeError):
                vmm.process_identity(11)

    def test_targeted_lookup_preserves_start_identity(self):
        value = mock.Mock(returncode=0, stdout="11 Tue Dec 8 15:00:00 2026\n")
        with mock.patch.object(vmm.subprocess, "run", return_value=value):
            self.assertEqual(vmm.process_identity(11), {"pid": 11, "started": "Tue Dec 8 15:00:00 2026"})


class AllocationObservationControls(unittest.TestCase):
    """Local filesystem/owned-observer controls only; never call an engine entry."""

    # Root's selected unittest invocation can serialize these once after the run.
    observations = []

    def setUp(self):
        self.assertIsNone(vmm._ALLOCATION_OBSERVER_FAILURE,
                          "a prior real observer cleanup failure must remain blocking")

    def _record(self, case, **values):
        self.observations.append({"test": self.id(), "case": case, **copy.deepcopy(values)})

    def _fixture_spawn(self, source, captured):
        actual_spawn = os.posix_spawn

        def spawn(executable, argv, environment, **options):
            self.assertEqual(executable, sys.executable)
            self.assertEqual(argv[:6], [sys.executable, "-I", "-S", "-B",
                                      vmm.__file__, "--allocated-bytes-worker"])
            self.assertEqual(len(argv), 7)
            self.assertEqual(environment, {"PATH": "/usr/bin:/bin", "LC_ALL": "C"})
            pid = actual_spawn(executable, [executable, "-I", "-S", "-B", "-c", source],
                               environment, **options)
            captured["pid"] = pid
            return pid

        return mock.patch.object(vmm.os, "posix_spawn", side_effect=spawn)

    def _assert_reaped(self, observation, captured=None):
        self.assertIs(observation["child_reaped"], True)
        self.assertIsInstance(observation["pid"], int)
        if captured is not None:
            self.assertEqual(observation["pid"], captured["pid"])
        with self.assertRaises(ChildProcessError) as closed:
            os.waitpid(observation["pid"], os.WNOHANG)
        self._record("direct_child_reap_confirmation", scope="actual_waitpid_for_owned_child_only",
                     pid=observation["pid"], child_returncode=observation["child_returncode"],
                     child_reaped=observation["child_reaped"],
                     actual_waitpid_error=type(closed.exception).__name__,
                     global_pid_or_process_group_absence_claimed=False)

    def test_success_preserves_blocks_links_and_disappearing_file(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            root = base / "measured"
            root.mkdir()
            nested = root / "nested"
            nested.mkdir()
            regular = root / "regular"
            regular.write_bytes(b"allocated observer fixture\n")
            hardlink = root / "hardlink"
            os.link(regular, hardlink)
            leaf = nested / "leaf"
            leaf.write_bytes(b"nested\n")
            sparse = root / "sparse"
            with sparse.open("wb") as stream:
                stream.seek(1024 * 1024)
                stream.write(b"x")
            outside = base / "outside"
            outside.mkdir()
            outside_file = outside / "not-owned"
            outside_file.write_bytes(b"excluded symlink target\n")
            (root / "file-link").symlink_to(outside_file)
            (root / "directory-link").symlink_to(outside, target_is_directory=True)
            (root / "broken-link").symlink_to(outside / "missing")
            expected = sum(path.lstat().st_blocks * 512 for path in (regular, hardlink, leaf, sparse))
            self.assertEqual(regular.lstat().st_ino, hardlink.lstat().st_ino)
            vanished = root / "vanished"
            vanished.write_bytes(b"not counted after disappearance\n")
            actual_lstat = Path.lstat

            def racing_lstat(path, *args, **kwargs):
                if path == vanished:
                    raise FileNotFoundError("controlled disappearance after enumeration")
                return actual_lstat(path, *args, **kwargs)

            with mock.patch.object(vmm.Path, "lstat", racing_lstat):
                actual_walk = vmm._allocated_bytes_walk(root)
            self._record("accounting_with_disappearance", scope="local_filesystem_with_lstat_error_seam",
                         expected_allocated_bytes=expected, actual_allocated_bytes=actual_walk,
                         regular_path_count=4, hardlink_names_counted=2,
                         sparse_logical_bytes=sparse.lstat().st_size)
            self.assertEqual(actual_walk, expected)
            vanished.unlink()
            reaped = []
            actual_reap = vmm._reap_allocation_child

            def retain_reap(observation):
                actual_reap(observation)
                reaped.append(observation)

            started = time.monotonic()
            with mock.patch.object(vmm, "_reap_allocation_child", side_effect=retain_reap):
                actual = vmm.allocated_bytes(root)
            self._record("accounting_complete", scope="real_local_worker",
                         expected_allocated_bytes=expected, actual_allocated_bytes=actual,
                         measured_elapsed_seconds=time.monotonic() - started,
                         observation=reaped[-1])
            self.assertEqual(actual, expected)
            self.assertEqual(reaped[-1]["status"], "COMPLETE")
            self.assertEqual(reaped[-1]["child_returncode"], 0)
            self._assert_reaped(reaped[-1])
            empty = base / "empty"
            empty.mkdir()
            started = time.monotonic()
            with mock.patch.object(vmm, "_reap_allocation_child", side_effect=retain_reap):
                actual_empty = vmm.allocated_bytes(empty)
            self._record("empty_directory_complete", scope="real_local_worker",
                         expected_allocated_bytes=0, actual_allocated_bytes=actual_empty,
                         measured_elapsed_seconds=time.monotonic() - started,
                         observation=reaped[-1])
            self.assertEqual(actual_empty, 0)
            self.assertEqual(reaped[-1]["child_returncode"], 0)
            self._assert_reaped(reaped[-1])

    def test_unavailable_unicode_root_and_traversal_error_are_not_zero(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            missing = root / "missing"
            component = "\U0001f600" * 60
            self.assertEqual(len(component.encode("utf-8")), 240)
            for _ in range(6):
                missing /= component
            started = time.monotonic()
            with self.assertRaises(vmm.AllocationObservationError) as caught:
                vmm.allocated_bytes(missing)
            observation = caught.exception.observation
            self._record("long_unicode_missing_root", scope="real_local_worker",
                         expected_status="UNAVAILABLE", observation=observation,
                         missing_component_utf8_bytes=240, missing_component_count=6,
                         measured_elapsed_seconds=time.monotonic() - started)
            self.assertEqual(observation["status"], "UNAVAILABLE")
            self.assertEqual(observation["child_returncode"], 1)
            self.assertLessEqual(observation["received_bytes"], vmm.ALLOCATION_MAX_RESPONSE_BYTES)
            self.assertTrue(any("FileNotFoundError" in error and "\U0001f600" in error
                                for error in observation["errors"]))
            self._assert_reaped(observation)

            def denied_walk(path, *, followlinks, onerror):
                self.assertEqual(path, root)
                self.assertIs(followlinks, False)
                onerror(PermissionError("controlled unreadable subtree"))
                return iter(())

            with mock.patch.object(vmm.os, "walk", side_effect=denied_walk):
                with self.assertRaisesRegex(PermissionError, "unreadable subtree") as denied:
                    vmm._allocated_bytes_walk(root)
            self._record("traversal_error", scope="controlled_walk_error_seam",
                         actual_error_type=type(denied.exception).__name__,
                         actual_error=str(denied.exception), numeric_result_returned=False)

    def test_protocol_or_busy_observer_cannot_report_success(self):
        responses = [({"status": "COMPLETE", "allocated_bytes": False}, 0),
                     ({"status": "COMPLETE", "allocated_bytes": 0}, 7)]
        with tempfile.TemporaryDirectory() as directory:
            for response, exit_code in responses:
                with self.subTest(response=response, exit_code=exit_code):
                    source = "import os\nos.write(1, " + repr((json.dumps(response) + "\n").encode()) + ")\nraise SystemExit(" + str(exit_code) + ")\n"
                    captured = {}
                    started = time.monotonic()
                    with self._fixture_spawn(source, captured):
                        with self.assertRaises(vmm.AllocationObservationError) as caught:
                            vmm.allocated_bytes(Path(directory))
                    observation = caught.exception.observation
                    self._record("invalid_complete_protocol", scope="real_owned_synthetic_worker",
                                 supplied_response=response, expected_child_returncode=exit_code,
                                 expected_status="PROTOCOL_ERROR", observation=observation,
                                 measured_elapsed_seconds=time.monotonic() - started)
                    self.assertEqual(observation["status"], "PROTOCOL_ERROR")
                    self.assertEqual(observation["child_returncode"], exit_code)
                    self._assert_reaped(observation, captured)
            with vmm._ALLOCATION_OBSERVER_LOCK:
                with mock.patch.object(vmm.os, "posix_spawn") as spawn:
                    with self.assertRaises(vmm.AllocationObservationError) as caught:
                        vmm.allocated_bytes(Path(directory))
                    self._record("busy", scope="held_original_lock_no_child",
                                 expected_status="BUSY", observation=caught.exception.observation,
                                 spawn_count=spawn.call_count)
                    self.assertEqual(caught.exception.observation["status"], "BUSY")
                    self.assertIsNone(caught.exception.observation["pid"])
                    spawn.assert_not_called()

    def test_blocked_observer_timeout_reaps_only_its_owned_pid(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            ready = root / "observer-started"
            source = "from pathlib import Path\nimport time\nPath(" + repr(str(ready)) + ").write_text('started')\ntime.sleep(3)\n"
            captured = {}
            actual_kill = os.kill
            started = time.monotonic()
            with self._fixture_spawn(source, captured), mock.patch.object(vmm.os, "kill", wraps=actual_kill) as killed:
                with self.assertRaises(vmm.AllocationObservationError) as caught:
                    vmm.allocated_bytes(root)
            elapsed = time.monotonic() - started
            observation = caught.exception.observation
            self._record("blocked_worker_timeout", scope="real_owned_synthetic_worker",
                         expected_status="TIMEOUT", observation=observation,
                         measured_elapsed_seconds=elapsed, child_blocking_point_reached=ready.is_file())
            self.assertTrue(ready.is_file(), "the controlled observer must reach its blocking point")
            self.assertEqual(observation["status"], "TIMEOUT")
            self.assertEqual(observation["child_returncode"], -signal.SIGKILL)
            self.assertEqual(observation["observation_seconds"], 1.0)
            self.assertEqual(observation["reap_seconds"], 1.0)
            self.assertLess(elapsed, 2.5, "one-second observation plus one-second reap and 0.5s scheduling allowance")
            self.assertEqual(observation["signals"], [{"pid": captured["pid"], "signal": int(signal.SIGKILL)}])
            killed.assert_called_once_with(captured["pid"], signal.SIGKILL)
            self._assert_reaped(observation, captured)

    def test_stopped_event_cancels_before_spawn_and_during_observation(self):
        stopped = threading.Event()
        stopped.set()
        with mock.patch.object(vmm.os, "posix_spawn") as spawn:
            with self.assertRaises(vmm.AllocationObservationError) as caught:
                vmm.allocated_bytes(Path("/not-read-because-already-cancelled"), stopped=stopped)
            self._record("cancel_before_spawn", scope="real_event_no_child",
                         expected_status="CANCELLED", observation=caught.exception.observation,
                         spawn_count=spawn.call_count)
            self.assertEqual(caught.exception.observation["status"], "CANCELLED")
            self.assertIsNone(caught.exception.observation["pid"])
            spawn.assert_not_called()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            ready = root / "observer-started"
            stopped = threading.Event()
            observed_start = []

            def request_stop_after_start():
                deadline = time.monotonic() + 0.75
                while time.monotonic() < deadline:
                    if ready.is_file():
                        observed_start.append(True)
                        stopped.set()
                        return
                    time.sleep(0.005)
                stopped.set()

            source = "from pathlib import Path\nimport time\nPath(" + repr(str(ready)) + ").write_text('started')\ntime.sleep(3)\n"
            captured = {}
            requester = threading.Thread(target=request_stop_after_start, daemon=True)
            started = time.monotonic()
            requester.start()
            try:
                with self._fixture_spawn(source, captured):
                    with self.assertRaises(vmm.AllocationObservationError) as caught:
                        vmm.allocated_bytes(root, stopped=stopped)
            finally:
                stopped.set()
                requester.join(timeout=1)
            self.assertFalse(requester.is_alive())
            observation = caught.exception.observation
            elapsed = time.monotonic() - started
            self._record("cancel_during_observation", scope="real_owned_synthetic_worker",
                         expected_status="CANCELLED", observation=observation,
                         measured_elapsed_seconds=elapsed, child_blocking_point_reached=observed_start == [True],
                         requester_thread_closed=not requester.is_alive())
            self.assertEqual(observed_start, [True])
            self.assertEqual(observation["status"], "CANCELLED")
            self.assertEqual(observation["child_returncode"], -signal.SIGKILL)
            self.assertLess(elapsed, 2.5)
            self._assert_reaped(observation, captured)

    def test_nonterminal_or_unreaped_observer_never_claims_closure(self):
        synthetic_pid = 123456
        observation = {"pid": synthetic_pid, "child_reaped": False, "child_returncode": None, "errors": []}
        stopped_status = (int(signal.SIGSTOP) << 8) | 0x7f
        self.assertTrue(os.WIFSTOPPED(stopped_status))
        with mock.patch.object(vmm.os, "waitpid", return_value=(synthetic_pid, stopped_status)), \
             mock.patch.object(vmm.os, "kill") as killed:
            vmm._poll_allocation_child(observation)
        self._record("nonterminal_wait_status", scope="fully_mocked_waitpid_no_child_no_signal",
                     supplied_wait_status=stopped_status, observation=observation,
                     signal_call_count=killed.call_count)
        self.assertIs(observation["child_reaped"], False)
        self.assertIsNone(observation["child_returncode"])
        self.assertFalse(observation.get("ownership_unavailable", False))
        self.assertEqual(observation["errors"], ["nonterminal allocation observer waitpid status"])
        killed.assert_not_called()

        ticks = itertools.count()
        with mock.patch.object(vmm, "_ALLOCATION_OBSERVER_FAILURE", None), \
             mock.patch.object(vmm.os, "posix_spawn", return_value=synthetic_pid) as spawn, \
             mock.patch.object(vmm.os, "waitpid", return_value=(0, 0)), \
             mock.patch.object(vmm.os, "kill") as killed, \
             mock.patch.object(vmm.time, "monotonic", side_effect=lambda: next(ticks) / 10), \
             mock.patch.object(vmm.time, "sleep"):
            with self.assertRaises(vmm.AllocationObservationError) as first:
                vmm.allocated_bytes(Path("/not-read-by-synthetic-child"))
            self.assertEqual(first.exception.observation["status"], "CLEANUP_UNRESOLVED")
            self.assertIs(first.exception.observation["child_reaped"], False)
            self.assertIsNone(first.exception.observation["child_returncode"])
            with self.assertRaises(vmm.AllocationObservationError) as second:
                vmm.allocated_bytes(Path("/no-second-spawn"))
            self._record("unresolved_reap_is_sticky", scope="fully_mocked_child_wait_signal_and_clock",
                         first_observation=first.exception.observation,
                         second_observation=second.exception.observation,
                         spawn_count=spawn.call_count, signal_call_count=killed.call_count,
                         real_child_created=False, real_signal_sent=False)
            self.assertEqual(second.exception.observation["status"], "CLEANUP_UNRESOLVED")
            self.assertIs(second.exception.observation["subsequent_call_refused"], True)
            self.assertEqual(spawn.call_count, 1)
            killed.assert_called_once_with(synthetic_pid, signal.SIGKILL)

    def test_final_storage_preserves_failure_and_exact_finalizers_return_truthfully(self):
        observation = {"status": "TIMEOUT", "pid": 123456, "child_reaped": True,
                       "child_returncode": -signal.SIGKILL, "observation_seconds": 1.0,
                       "reap_seconds": 1.0, "received_bytes": 0, "signals": [], "errors": []}
        state = {"status": "FAILED", "error": "original body failure", "failed_phase": "synthetic-phase",
                 "cleanup": {"complete": False, "errors": ["original cleanup finding"]},
                 "final_telemetry_errors": [{"field": "earlier", "error": "already retained"}]}
        original = copy.deepcopy(state)
        with mock.patch.object(vmm, "allocated_bytes", side_effect=vmm.AllocationObservationError(observation)), \
             mock.patch.object(vmm.shutil, "disk_usage", side_effect=OSError("controlled disk telemetry failure")):
            vmm.record_final_storage(Path("/not-probed"), state, allocation_key="workspace_allocated_bytes")
        self._record("prior_failure_survives_final_telemetry", scope="shared_helper_with_error_seams",
                     prior_state=original, resulting_state=state)
        self.assertEqual(state["status"], "FAILED")
        for key in ("error", "failed_phase", "cleanup"):
            self.assertEqual(state[key], original[key])
        self.assertIsNone(state["workspace_allocated_bytes"])
        self.assertIsNone(state["free_disk_bytes"])
        self.assertEqual(state["final_telemetry_errors"][0], original["final_telemetry_errors"][0])
        self.assertEqual(state["final_telemetry_errors"][1]["allocation_observation"], observation)

        tree = ast.parse(Path(vmm.__file__).read_text())
        run = next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == "run")
        body_try = next(node for node in reversed(run.body) if isinstance(node, ast.Try))
        suffix = run.body[run.body.index(body_try) + 1:]
        self.assertEqual([type(node).__name__ for node in suffix], ["Expr", "Return"])
        selected = copy.deepcopy(body_try.finalbody + suffix)
        calls = {ast.unparse(node.func) for statement in selected for node in ast.walk(statement)
                 if isinstance(node, ast.Call)}
        self.assertEqual(calls, {"record_final_storage", "poc.utc_now", "poc.write_json", "print", "json.dumps"})
        function = ast.parse("def finalize_only(state, work):\n    pass\n").body[0]
        function.body = selected
        function.end_lineno = selected[-1].end_lineno
        function.end_col_offset = selected[-1].end_col_offset
        namespace = dict(vars(vmm))
        exec(compile(ast.fix_missing_locations(ast.Module(body=[function], type_ignores=[])),
                     "<exact-reviewed-vmm-finalization-tail>", "exec"), namespace)
        events = []

        def allocation_failure(work):
            events.append("allocation")
            raise vmm.AllocationObservationError(observation)

        def disk_success(work):
            events.append("disk")
            return mock.Mock(free=10 * vmm.GiB)

        def finished():
            events.append("finished")
            return "synthetic-final-time-after-observation"

        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            (work / "receipts").mkdir()
            state = {"status": "EXECUTED_PASS", "scope": "SYNTHETIC-FINALIZATION-ONLY", "check_count": 0}
            with mock.patch.object(vmm, "allocated_bytes", side_effect=allocation_failure), \
                 mock.patch.object(vmm.shutil, "disk_usage", side_effect=disk_success), \
                 mock.patch.object(vmm.poc, "utc_now", side_effect=finished), mock.patch("builtins.print"):
                code = namespace["finalize_only"](state, work)
            saved = json.loads((work / "receipts/vmm-summary.json").read_text())
        self._record("successful_body_final_telemetry_failure", scope="exact_vmm_finalization_tail_only",
                     expected_returncode=1, actual_returncode=code,
                     actual_call_order=events, durable_summary=saved,
                     engine_entry_called=False)
        self.assertEqual(events, ["allocation", "disk", "finished"])
        self.assertEqual(code, 1)
        self.assertEqual(saved["status"], "FAILED")
        self.assertIsNone(saved["owned_allocated_bytes"])
        self.assertEqual(saved["final_telemetry_errors"][0]["allocation_observation"], observation)

        dispatch_path = Path(vmm.__file__).parent / "simulator/candidate-0804/dispatch.py"
        dispatch_tree = ast.parse(dispatch_path.read_text())
        operation = next(node for node in dispatch_tree.body
                         if isinstance(node, ast.ClassDef) and node.name == "Operation")
        dispatch_run = next(node for node in operation.body
                            if isinstance(node, ast.FunctionDef) and node.name == "run")
        dispatch_try = next(node for node in reversed(dispatch_run.body) if isinstance(node, ast.Try))
        dispatch_suffix = dispatch_run.body[dispatch_run.body.index(dispatch_try) + 1:]
        self.assertEqual([type(node).__name__ for node in dispatch_suffix], ["Expr", "Return"])
        selected = copy.deepcopy(dispatch_try.finalbody + dispatch_suffix)
        calls = {ast.unparse(node.func) for statement in selected for node in ast.walk(statement)
                 if isinstance(node, ast.Call)}
        self.assertEqual(calls, {"self.cleanup", "self.state.update", "type", "str",
                                "self.guard.record_final_storage", "utc", "time.monotonic",
                                "save", "previous.items", "signal.signal", "print", "json.dumps"})
        function = ast.parse("def dispatch_finalize_only(self, previous):\n    pass\n").body[0]
        function.body = selected
        function.end_lineno = selected[-1].end_lineno
        function.end_col_offset = selected[-1].end_col_offset

        for save_fails in (False, True):
            with self.subTest(dispatch_save_fails=save_fails), tempfile.TemporaryDirectory() as directory:
                work = Path(directory)
                (work / "receipts").mkdir()
                events = []
                restored = []
                previous = {signal.SIGINT: "retained-int-handler", signal.SIGTERM: "retained-term-handler"}
                state = {"status": "FAILED", "error": "original dispatcher body failure",
                         "failed_phase": "synthetic-dispatch-phase", "started_at": "synthetic-start",
                         "cleanup": {"complete": False, "errors": ["original cleanup finding"]}}
                prior = copy.deepcopy(state)

                def cleanup():
                    events.append("cleanup")
                    if save_fails:
                        raise RuntimeError("controlled dispatcher cleanup failure")

                def save(path, value):
                    events.append("save")
                    if save_fails:
                        raise OSError("controlled summary save failure")
                    run_poc.write_json(path, value)

                def restore(number, handler):
                    events.append("restore")
                    restored.append([int(number), handler])

                namespace = {"GiB": vmm.GiB, "json": json, "utc": finished,
                             "time": mock.Mock(monotonic=lambda: 12.0), "save": save,
                             "signal": mock.Mock(signal=restore), "print": mock.Mock()}
                exec(compile(ast.fix_missing_locations(ast.Module(body=[function], type_ignores=[])),
                             "<exact-reviewed-dispatch-finalization-tail>", "exec"), namespace)
                instance = mock.Mock(state=state, work=work, guard=vmm, started=10.0,
                                     cancel=None, cleanup=cleanup)
                with mock.patch.object(vmm, "allocated_bytes", side_effect=allocation_failure), \
                     mock.patch.object(vmm.shutil, "disk_usage", side_effect=disk_success):
                    if save_fails:
                        with self.assertRaisesRegex(OSError, "summary save failure") as failed_save:
                            namespace["dispatch_finalize_only"](instance, previous)
                        code = None
                        saved = None
                        observed_error = type(failed_save.exception).__name__ + ": " + str(failed_save.exception)
                    else:
                        code = namespace["dispatch_finalize_only"](instance, previous)
                        saved = json.loads((work / "receipts/summary.json").read_text())
                        observed_error = None
                self._record("dispatcher_save_failure" if save_fails else "dispatcher_failure_finalization",
                             scope="exact_dispatch_finalization_tail_only_with_mocked_signals_and_clock",
                             prior_state=prior, resulting_state=state, durable_summary=saved,
                             actual_returncode=code, observed_error=observed_error,
                             actual_call_order=events, restored_handler_bindings=restored,
                             controller_entry_called=False, real_signal_sent=False)
                for key in ("error", "failed_phase", "cleanup"):
                    self.assertEqual(state[key], prior[key])
                self.assertEqual(state["status"], "FAILED")
                self.assertIsNone(state["workspace_allocated_bytes"])
                self.assertEqual(state["final_telemetry_errors"][0]["allocation_observation"], observation)
                self.assertEqual(events, ["cleanup", "allocation", "disk", "finished", "save", "restore", "restore"])
                self.assertEqual(restored, [[int(number), handler] for number, handler in previous.items()])
                self.assertEqual(state["finished_at"], "synthetic-final-time-after-observation")
                self.assertEqual(state["duration_seconds"], 2.0)
                if save_fails:
                    self.assertIs(state["cleanup_failed"], True)
                    self.assertIn("controlled dispatcher cleanup failure", state["cleanup_closeout_error"])
                    self.assertFalse((work / "receipts/summary.json").exists())
                else:
                    self.assertEqual(code, 1)
                    self.assertEqual(saved, state)


if __name__ == "__main__":
    unittest.main()
