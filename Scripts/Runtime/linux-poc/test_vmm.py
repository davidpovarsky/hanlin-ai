"""Pure adversarial receipt/ownership controls. These fixtures are NOT engine runs."""
import base64
import copy
import hashlib
import json
from pathlib import Path
import signal
import tempfile
import itertools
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


if __name__ == "__main__":
    unittest.main()
