"""Negative controls for synthetic receipt admission; no sockets or engine runs."""
import copy
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import pairing_driver as pairing


def diagnostics(case, captured, reset=False):
    return (f"100.115.92.1 (100.115.92.1:{case['port']}) open\n".encode() +
            (b"nc: net read: Connection reset by peer\n" if reset else b"") +
            f"sent {len(bytes.fromhex(case['request_hex']))}, rcvd {len(captured)}\n".encode())


def set_errors(guest, value):
    guest.update(stderr_hex=value.hex(), stderr_sha256=pairing.sha(value))


def set_capture(case, guest, value):
    guest.update(received_hex=value.hex(), received_sha256=pairing.sha(value))
    set_errors(guest, diagnostics(case, value))


def observations(case, prefix_bytes=3):
    blocked = case["blocks_device_pairing"] and case["kind"] in ("high-forward", "high-reverse")
    host_bytes = bytes.fromhex(case["request_hex"])
    sent = bytes.fromhex(case["reply_hex"])
    captured = sent
    if blocked and case["kind"] == "high-forward":
        host_bytes = pairing.FORWARD[:prefix_bytes]
        sent = captured = bytes.fromhex(case["greeting_hex"])
    if blocked and case["kind"] == "high-reverse":
        captured = bytes.fromhex(case["response_head_hex"])[:prefix_bytes]
    identity = {k: case[k] for k in ("case_id", "run_id", "kind", "port", "blocks_device_pairing")}
    host = dict(identity, accepted=True, peer=["127.0.0.1", 40000], elapsed_seconds=0.4,
                received_hex=host_bytes.hex(), received_sha256=pairing.sha(host_bytes),
                sent_hex=sent.hex(), sent_sha256=pairing.sha(sent),
                request_complete=not (blocked and case["kind"] == "high-forward"),
                reply_complete=not (blocked and case["kind"] == "high-forward"),
                read_end="reset" if blocked and case["kind"] == "high-forward" else "request-length-reached")
    guest = dict(identity, check="pairing_case", status="observed", writer_exit=0,
                 netcat_exit=0, request_hex=case["request_hex"],
                 request_sha256=pairing.sha(bytes.fromhex(case["request_hex"])),
                 greeting_ready=bool(case["greeting_hex"]),
                 greeting_sha256=pairing.sha(bytes.fromhex(case["greeting_hex"])),
                 received_hex=captured.hex(), received_sha256=pairing.sha(captured),
                 stderr_hex="", stderr_sha256=pairing.sha(b""))
    set_errors(guest, diagnostics(case, captured))
    return host, guest


class CaseAdmissionTests(unittest.TestCase):
    def setUp(self):
        self.cases = pairing.make_cases("pairing-ff770f81", False) + pairing.make_cases("pairing-ff770f81", True)

    def test_exact_controls_and_nonzero_partial_prefixes_are_admissible(self):
        for case in self.cases:
            with self.subTest(case=case["case_id"]):
                host, guest = observations(case)
                self.assertEqual(pairing.validate_case(case, host, guest)["status"], "passed")

    def test_full_forward_signature_is_rejected_even_without_completion_marker(self):
        case = self.cases[5]
        host, guest = observations(case)
        host.update(received_hex=pairing.FORWARD.hex(), received_sha256=pairing.sha(pairing.FORWARD))
        with self.assertRaisesRegex(RuntimeError, "forward block"):
            pairing.validate_case(case, host, guest)

    def test_full_reverse_signature_is_rejected_even_without_completion_marker(self):
        case = self.cases[6]
        host, guest = observations(case)
        leaked = bytes.fromhex(case["response_head_hex"])
        set_capture(case, guest, leaked)
        with self.assertRaisesRegex(RuntimeError, "reverse block"):
            pairing.validate_case(case, host, guest)

    def test_timeout_alone_cannot_satisfy_forward_block(self):
        case = self.cases[5]
        host, guest = observations(case, prefix_bytes=0)
        host["read_end"] = "timeout"
        with self.assertRaisesRegex(RuntimeError, "forward block"):
            pairing.validate_case(case, host, guest)

    def test_zero_exit_guest_timeout_cannot_satisfy_either_block(self):
        for case in (self.cases[5], self.cases[6]):
            with self.subTest(kind=case["kind"]):
                host, guest = observations(case)
                lines = bytes.fromhex(guest["stderr_hex"]).splitlines(keepends=True)
                set_errors(guest, lines[0] + b"net timeout\n" + lines[-1])
                self.assertEqual(guest["netcat_exit"], 0)
                with self.assertRaisesRegex(RuntimeError, "netcat.*timeout"):
                    pairing.validate_case(case, host, guest)

    def test_missing_verbose_unknown_error_and_bad_counts_cannot_satisfy_block(self):
        for case in (self.cases[5], self.cases[6]):
            host, original = observations(case)
            lines = bytes.fromhex(original["stderr_hex"]).splitlines(keepends=True)
            failures = [b"", lines[0], lines[0] + b"punt!\n" + lines[-1],
                        lines[0] + b"nc: net read: Operation timed out\n" + lines[-1],
                        lines[0] + b"sent 0, rcvd 0\n"]
            for errors in failures:
                with self.subTest(kind=case["kind"], errors=errors):
                    guest = dict(original)
                    set_errors(guest, errors)
                    with self.assertRaisesRegex(RuntimeError, "netcat"):
                        pairing.validate_case(case, host, guest)

    def test_exact_reset_is_qualified_but_nonzero_transport_exit_is_not(self):
        for case in (self.cases[5], self.cases[6]):
            host, guest = observations(case)
            set_errors(guest, diagnostics(case, bytes.fromhex(guest["received_hex"]), reset=True))
            self.assertEqual(pairing.validate_case(case, host, guest)["guest_connection_end"], "reset")
            guest["netcat_exit"] = 1
            with self.assertRaisesRegex(RuntimeError, "netcat"):
                pairing.validate_case(case, host, guest)

    def test_empty_or_partial_forward_greeting_and_missing_barrier_fail(self):
        case = self.cases[5]
        for value in (b"", bytes.fromhex(case["greeting_hex"])[:-1]):
            with self.subTest(greeting=value):
                host, guest = observations(case)
                set_capture(case, guest, value)
                with self.assertRaisesRegex(RuntimeError, "forward block"):
                    pairing.validate_case(case, host, guest)
        host, guest = observations(case)
        guest["greeting_ready"] = False
        with self.assertRaisesRegex(RuntimeError, "greeting barrier"):
            pairing.validate_case(case, host, guest)

    def test_missing_connection_cannot_satisfy_block(self):
        case = self.cases[5]
        host, guest = observations(case)
        host["accepted"] = False
        with self.assertRaisesRegex(RuntimeError, "connection"):
            pairing.validate_case(case, host, guest)

    def test_truncated_positive_control_fails(self):
        case = self.cases[7]
        host, guest = observations(case)
        partial = bytes.fromhex(guest["received_hex"])[:-1]
        set_capture(case, guest, partial)
        with self.assertRaisesRegex(RuntimeError, "positive control"):
            pairing.validate_case(case, host, guest)

    def test_corrupted_hash_and_cross_case_receipt_fail(self):
        case = self.cases[0]
        for change in ({"received_sha256": "0" * 64}, {"case_id": "different-case"}):
            with self.subTest(change=change):
                host, guest = observations(case)
                guest.update(change)
                with self.assertRaises(RuntimeError):
                    pairing.validate_case(case, host, guest)

    def test_wrong_option_and_failed_feeder_fail(self):
        case = self.cases[5]
        for change in ({"blocks_device_pairing": False}, {"writer_exit": 1}):
            with self.subTest(change=change):
                host, guest = observations(case)
                guest.update(change)
                with self.assertRaises(RuntimeError):
                    pairing.validate_case(case, host, guest)

    def test_wrong_reverse_request_or_unsent_reply_fails(self):
        case = self.cases[6]
        for change in ({"request_complete": False}, {"reply_complete": False}):
            with self.subTest(change=change):
                host, guest = observations(case)
                host.update(change)
                with self.assertRaisesRegex(RuntimeError, "reverse block"):
                    pairing.validate_case(case, host, guest)

    def test_nonfinite_elapsed_and_unrelated_prefix_fail(self):
        case = self.cases[5]
        host, guest = observations(case)
        host["elapsed_seconds"] = float("nan")
        with self.assertRaisesRegex(RuntimeError, "elapsed"):
            pairing.validate_case(case, host, guest)
        host, guest = observations(case)
        host.update(received_hex=b"XYZ".hex(), received_sha256=pairing.sha(b"XYZ"))
        with self.assertRaisesRegex(RuntimeError, "forward block"):
            pairing.validate_case(case, host, guest)


class SpecificationTests(unittest.TestCase):
    def test_pairing_cannot_select_an_existing_execution_mode(self):
        for other in (["--vmm-spec", "x"], ["--rehearsal-spec", "x"],
                      ["--candidate-spec", "x"], ["--phase", "soak"], ["--soak-seconds", "1800"]):
            with self.subTest(other=other), mock.patch("sys.argv", ["run_poc.py", "--workspace", "/unused-pairing", "--pairing-spec", "unused-spec"] + other), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as result:
                    pairing.poc.main()
                self.assertEqual(result.exception.code, 2)

    def test_public_address_wrong_port_wrong_profile_and_missing_file_binding_fail(self):
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary)
            names = ["pairing_driver.py", "run_poc.py", "vmm_driver.py", "candidate_identity.py",
                     "rehearsal_driver.py", "Sources/HanlinLinuxUpstreamPOC/main.swift"]
            hashes = {}
            for name in names:
                path = source / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("control metadata fixture\n")
                hashes[name] = pairing.poc.digest(path)
            spec = {"schema": 1, "purpose": pairing.PURPOSE, "source_revision": pairing.SOURCE_REVISION,
                    "source_receipt_sha256": pairing.SOURCE_RECEIPT_SHA, "run_id": "pairing-ff770f81",
                    "option_sequence": [False, True], "fixture_bind_address": "127.0.0.1",
                    "guest_destination": "100.115.92.1", "ports": [49151, 49152],
                    "watchdog_limits": pairing.PAIRING_CAPS, "source_files_sha256": hashes}
            path = source / "spec.json"
            path.write_text(json.dumps(spec))
            self.assertEqual(pairing.read_spec(path, source), spec)
            changes = [{"fixture_bind_address": "0.0.0.0"}, {"guest_destination": "8.8.8.8"},
                       {"ports": [49150, 49152]}, {"source_revision": "05619"},
                       {"source_files_sha256": {k: v for k, v in hashes.items() if k != "run_poc.py"}},
                       {"option_sequence": [True, True]}, {"option_sequence": [0, 1]},
                       {"watchdog_limits": dict(pairing.PAIRING_CAPS, maximum_owned_group_rss_bytes=4 * 1024**3)}]
            for change in changes:
                with self.subTest(change=change):
                    altered = copy.deepcopy(spec)
                    altered.update(change)
                    path.write_text(json.dumps(altered))
                    with self.assertRaises(RuntimeError):
                        pairing.read_spec(path, source)

    def test_canonical_workload_bytes_remain_exact(self):
        source = Path(__file__).parent / "Sources/HanlinLinuxUpstreamPOC/main.swift"
        full = source.read_text()
        dispatch = '        if args.count > 1 && args[1] == "pairing-network" { try await pairingNetwork(args); return }\n'
        self.assertEqual(full.count(dispatch), 1)
        prior, added = full.split("\n// Internal fixture mode. It uses the unchanged upstream network and native runtime.\n", 1)
        self.assertTrue(added)
        compatibility_dispatch = '        if args.count > 1 && args[1] == "compatibility" { try await compatibility(args); return }\n'
        self.assertEqual(prior.count(compatibility_dispatch), 1)
        original = prior.replace(dispatch, "").replace(compatibility_dispatch, "").encode()
        self.assertEqual(pairing.sha(original), "e7a7c5f3e4dde5f08cc8457ba9ac617ffd5ca4a36156a3c9700fc575cdc0128c")


class CleanupAndPersistenceTests(unittest.TestCase):
    def test_failed_raw_receipt_save_never_publishes_a_passing_record(self):
        with tempfile.TemporaryDirectory() as temporary:
            fixture = pairing.Fixtures([], Path(temporary))
            record = {"case_id": "pairing-ff770f81-false-0"}
            with mock.patch.object(pairing, "save", side_effect=OSError("controlled persistence failure")):
                with self.assertRaises(OSError):
                    fixture.publish(record)
            self.assertEqual(fixture.records, {})
            fixture.publish(record)
            self.assertEqual(json.loads((Path(temporary) / "host" / (record["case_id"] + ".json")).read_text()), record)
            self.assertEqual(fixture.records[record["case_id"]], record)

    def test_sigterm_handler_unwinds_and_restores_original_handler(self):
        previous = object()
        with mock.patch.object(pairing.signal, "getsignal", return_value=previous), \
                mock.patch.object(pairing.signal, "signal") as install:
            with self.assertRaisesRegex(KeyboardInterrupt, "owned pairing"):
                with pairing.owned_interrupts():
                    handler = install.call_args.args[1]
                    handler(pairing.signal.SIGTERM, None)
            self.assertIs(install.call_args.args[1], previous)


if __name__ == "__main__":
    unittest.main()
