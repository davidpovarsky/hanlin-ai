"""Negative controls for synthetic receipt admission; no sockets or engine runs."""
import copy
import json
from pathlib import Path
import tempfile
import unittest

import pairing_driver as pairing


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
                 netcat_exit=1 if blocked else 0, request_hex=case["request_hex"],
                 request_sha256=pairing.sha(bytes.fromhex(case["request_hex"])),
                 received_hex=captured.hex(), received_sha256=pairing.sha(captured),
                 stderr_hex="", stderr_sha256=pairing.sha(b""))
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
        guest.update(received_hex=leaked.hex(), received_sha256=pairing.sha(leaked))
        with self.assertRaisesRegex(RuntimeError, "reverse block"):
            pairing.validate_case(case, host, guest)

    def test_timeout_alone_cannot_satisfy_forward_block(self):
        case = self.cases[5]
        host, guest = observations(case, prefix_bytes=0)
        host["read_end"] = "timeout"
        with self.assertRaisesRegex(RuntimeError, "forward block"):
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
        guest.update(received_hex=partial.hex(), received_sha256=pairing.sha(partial))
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
    def test_public_address_wrong_port_wrong_profile_and_missing_file_binding_fail(self):
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary)
            names = ["pairing_driver.py", "run_poc.py", "vmm_driver.py", "Sources/HanlinLinuxUpstreamPOC/main.swift"]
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
                       {"option_sequence": [True, True]}]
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
        original = prior.replace(dispatch, "").encode()
        self.assertEqual(pairing.sha(original), "e7a7c5f3e4dde5f08cc8457ba9ac617ffd5ca4a36156a3c9700fc575cdc0128c")


if __name__ == "__main__":
    unittest.main()
