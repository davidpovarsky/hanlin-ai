"""Regress native09 socket deadline classification without changing its budget."""
import unittest
from unittest.mock import patch

import warm_snapshot_worker as transport
import test_warm_snapshot_worker as original_fixture


class DistinctSocketTimeout(OSError):
    """Python3.9 socket.timeout is not a built-in TimeoutError subclass."""


class SocketDeadlineClassificationTests(unittest.TestCase):
    # Share original fixture helpers without inheriting or duplicating test cases.
    setUp = original_fixture.WarmSnapshotTests.setUp
    write_data = original_fixture.WarmSnapshotTests.write_data
    worker = original_fixture.WarmSnapshotTests.worker
    request = original_fixture.WarmSnapshotTests.request
    def test_distinct_socket_timeout_is_deadline_and_exact_child_is_closed(self):
        worker = self.worker()
        with patch.object(transport.socket, "timeout", DistinctSocketTimeout), \
                patch.object(transport, "send_frame", side_effect=DistinctSocketTimeout("timed out")):
            with self.assertRaises(transport.WorkerDeadline) as caught:
                worker.request(self.request())
        facts = caught.exception.parent_request_diagnostics
        self.assertEqual(facts["failureStage"], "send")
        self.assertEqual(facts["outcome"], "DEADLINE")
        self.assertEqual(facts["requestDeadlineSeconds"], 3)
        self.assertEqual(facts["custody"], "CLOSED")
        self.assertEqual(len(worker.launched), 1)
        self.assertIsNotNone(worker.launched[0].poll())
        self.assertIsNone(worker.process)
        self.assertEqual(worker.completed, 0)
        self.assertFalse(worker.guard.locked())

    def test_nontimeout_os_errors_remain_fatal_with_closed_custody(self):
        for error in (PermissionError("denied"), BrokenPipeError("closed"), OSError("unavailable")):
            with self.subTest(error=type(error).__name__):
                worker = self.worker()
                with patch.object(transport.socket, "timeout", DistinctSocketTimeout), \
                        patch.object(transport, "send_frame", side_effect=error):
                    with self.assertRaises(transport.WorkerError) as caught:
                        worker.request(self.request())
                self.assertNotIsInstance(caught.exception, transport.WorkerDeadline)
                facts = caught.exception.parent_request_diagnostics
                self.assertEqual(facts["outcome"], "ERROR")
                self.assertEqual(facts["custody"], "CLOSED")
                self.assertEqual(facts["requestDeadlineSeconds"], 3)
                self.assertEqual(worker.completed, 0)
                self.assertTrue(all(child.poll() is not None for child in worker.launched))


if __name__ == "__main__":
    unittest.main(verbosity=2)
