"""Offline rootfs input controls; no native runtime or upstream download executes."""

import hashlib
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

import run_poc


class RootfsStagingTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-rootfs-staging-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.payload = b"approved offline rootfs fixture\n"
        self.expected_hash = hashlib.sha256(self.payload).hexdigest()
        for name, value in (("ROOTFS_BYTES", len(self.payload)),
                            ("ROOTFS_SHA256", self.expected_hash)):
            patcher = mock.patch.object(run_poc, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def test_oversized_local_archive_is_removed_before_build(self):
        archive = self.root / "input.tar.gz"
        archive.write_bytes(self.payload + b"extra input must not be staged")
        workspace = self.root / "work"
        argv = ["run_poc.py", "--workspace", str(workspace),
                "--rootfs-archive", str(archive)]
        toolchain = mock.Mock(stdout="fixture toolchain metadata", stderr="")
        with mock.patch.object(sys, "argv", argv), \
             mock.patch.object(run_poc.platform, "system", return_value="Darwin"), \
             mock.patch.object(run_poc.platform, "machine", return_value="arm64"), \
             mock.patch.object(run_poc.subprocess, "run", return_value=toolchain), \
             mock.patch.object(run_poc, "invoke") as native:
            with self.assertRaises(RuntimeError):
                run_poc.main()
        native.assert_not_called()
        self.assertFalse((workspace / run_poc.ROOTFS_NAME).exists())
        self.assertEqual(archive.read_bytes(), self.payload + b"extra input must not be staged")
        receipt = json.loads((workspace / "receipts/rootfs.json").read_text())
        self.assertFalse(receipt["matches"])

    def test_oversized_download_is_removed_before_build(self):
        workspace = self.root / "download-work"
        incoming = io.BytesIO(self.payload + b"unaccepted suffix")
        response = mock.MagicMock()
        response.__enter__.return_value = incoming
        toolchain = mock.Mock(stdout="fixture toolchain metadata", stderr="")
        with mock.patch.object(sys, "argv", ["run_poc.py", "--workspace", str(workspace)]), \
             mock.patch.object(run_poc.platform, "system", return_value="Darwin"), \
             mock.patch.object(run_poc.platform, "machine", return_value="arm64"), \
             mock.patch.object(run_poc.subprocess, "run", return_value=toolchain), \
             mock.patch.object(run_poc.urllib.request, "urlopen", return_value=response) as request, \
             mock.patch.object(run_poc, "invoke") as native:
            with self.assertRaisesRegex(RuntimeError, "exceeds"):
                run_poc.main()
        request.assert_called_once()
        native.assert_not_called()
        self.assertEqual(incoming.tell(), len(self.payload) + 1)
        self.assertFalse((workspace / run_poc.ROOTFS_NAME).exists())
        receipt = json.loads((workspace / "receipts/rootfs.json").read_text())
        self.assertFalse(receipt["matches"])
        self.assertIsNone(receipt["actual_sha256"])

    def test_rejected_complete_input_retains_measured_receipt_after_cleanup(self):
        for name, payload in (("short", self.payload[:-1]),
                              ("wrong-hash", b"x" * len(self.payload))):
            with self.subTest(input=name):
                archive = self.root / (name + ".tar.gz")
                archive.write_bytes(payload)
                workspace = self.root / (name + "-work")
                argv = ["run_poc.py", "--workspace", str(workspace),
                        "--rootfs-archive", str(archive)]
                toolchain = mock.Mock(stdout="fixture toolchain metadata", stderr="")
                with mock.patch.object(sys, "argv", argv), \
                     mock.patch.object(run_poc.platform, "system", return_value="Darwin"), \
                     mock.patch.object(run_poc.platform, "machine", return_value="arm64"), \
                     mock.patch.object(run_poc.subprocess, "run", return_value=toolchain), \
                     mock.patch.object(run_poc, "invoke") as native:
                    with self.assertRaisesRegex(RuntimeError, "size or SHA256"):
                        run_poc.main()
                native.assert_not_called()
                self.assertFalse((workspace / run_poc.ROOTFS_NAME).exists())
                receipt = json.loads((workspace / "receipts/rootfs.json").read_text())
                self.assertFalse(receipt["matches"])
                self.assertEqual(receipt["bytes"], len(payload))
                self.assertEqual(receipt["actual_sha256"], hashlib.sha256(payload).hexdigest())

    def test_exact_input_retains_original_bytes_and_hash(self):
        destination = self.root / "rootfs.tar.gz"
        receipt = run_poc.stage_rootfs_archive(io.BytesIO(self.payload), destination)
        self.assertEqual(destination.read_bytes(), self.payload)
        self.assertEqual(receipt, {"actual_sha256": self.expected_hash,
                                   "bytes": len(self.payload), "matches": True})

    def test_oversized_stream_reads_at_most_one_byte_beyond_pin(self):
        incoming = io.BytesIO(self.payload + b"x" * 1000)
        destination = self.root / "rootfs.tar.gz"
        with self.assertRaisesRegex(RuntimeError, "exceeds"):
            run_poc.stage_rootfs_archive(incoming, destination)
        self.assertEqual(incoming.tell(), len(self.payload) + 1)
        self.assertFalse(destination.exists())

    def test_short_or_wrong_hash_inputs_are_removed(self):
        for payload in (b"", self.payload[:-1], b"x" * len(self.payload)):
            with self.subTest(size=len(payload)):
                destination = self.root / "rootfs.tar.gz"
                with self.assertRaisesRegex(RuntimeError, "size or SHA256"):
                    run_poc.stage_rootfs_archive(io.BytesIO(payload), destination)
                self.assertFalse(destination.exists())

    def test_partial_input_failure_removes_only_created_output(self):
        incoming = mock.Mock()
        incoming.read.side_effect = [self.payload[:5], OSError("offline fixture interruption")]
        destination = self.root / "rootfs.tar.gz"
        with self.assertRaisesRegex(OSError, "fixture interruption"):
            run_poc.stage_rootfs_archive(incoming, destination)
        self.assertFalse(destination.exists())

    def test_interrupted_input_is_cleaned_up(self):
        incoming = mock.Mock()
        incoming.read.side_effect = [self.payload[:5], KeyboardInterrupt()]
        destination = self.root / "rootfs.tar.gz"
        with self.assertRaises(KeyboardInterrupt):
            run_poc.stage_rootfs_archive(incoming, destination)
        self.assertFalse(destination.exists())

    def test_existing_destination_is_preserved_without_reading_input(self):
        destination = self.root / "rootfs.tar.gz"
        destination.write_bytes(b"existing owner data")
        incoming = mock.Mock()
        with self.assertRaises(FileExistsError):
            run_poc.stage_rootfs_archive(incoming, destination)
        incoming.read.assert_not_called()
        self.assertEqual(destination.read_bytes(), b"existing owner data")

    def test_large_exact_input_is_streamed_in_bounded_chunks(self):
        payload = b"offline fixture" * 10000
        source = io.BytesIO(payload)
        incoming = mock.Mock(wraps=source)
        destination = self.root / "rootfs.tar.gz"
        with mock.patch.object(run_poc, "ROOTFS_BYTES", len(payload)), \
             mock.patch.object(run_poc, "ROOTFS_SHA256", hashlib.sha256(payload).hexdigest()):
            run_poc.stage_rootfs_archive(incoming, destination)
        self.assertGreater(incoming.read.call_count, 2)
        self.assertTrue(all(0 < call.args[0] <= 64 * 1024 for call in incoming.read.call_args_list))
        self.assertEqual(destination.read_bytes(), payload)


if __name__ == "__main__":
    unittest.main()
