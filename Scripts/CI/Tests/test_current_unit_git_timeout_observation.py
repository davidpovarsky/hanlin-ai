from __future__ import annotations

from contextlib import contextmanager
import builtins
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
from types import SimpleNamespace


SCRIPT_PATH = Path(__file__).resolve().parents[1] / "current_unit_xctestrun.py"
sys.path.insert(0, str(SCRIPT_PATH.parent))
SPEC = importlib.util.spec_from_file_location("git_timeout_observation_subject", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
admission = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(admission)

HEAD = "a" * 40
HEAD_COMMAND = ["git", "rev-parse", "HEAD"]
DIFF_COMMAND = ["git", "diff", "--binary", "--no-ext-diff", "--no-textconv", "HEAD", "--", "."]
SELECTOR = ("AI_HLYTests/RuntimeAutonomyV3Tests/"
            "stoppingTypeScriptCancelsItsActualWorkerAndPreservesTheReceipt()")
OBSERVATION = "current_unit_git_context_timeout_observation"


class GitContextTimeoutObservationTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        self.products = self.root / "build/SimulatorDerivedData/Build/Products"
        self.log = self.root / "simulator-logs"
        self.products.mkdir(parents=True)
        self.log.mkdir()
        (self.log / "06-diagnostics-build-provenance.json").write_text(json.dumps({
            "sourceCommit": HEAD, "trackedWorkspaceModified": True,
        }))
        self.stderr = io.StringIO()

    @contextmanager
    def environment(self, outcomes):
        # Only the exact original convenience call is injected. Unexpected
        # process creation or PATH probing is an error in these portable controls.
        with mock.patch.dict(os.environ, {"GITHUB_SHA": HEAD}), \
                mock.patch.object(admission, "simulator_run_from_environment", return_value={
                    "run_id": "1", "run_attempt": "1", "run_provider": "github"}), \
                mock.patch.object(admission, "current_xcode_identity", return_value={
                    "developer_directory": "/Synthetic/Xcode/Developer",
                    "xcode_version": "Synthetic Xcode fixture",
                    "xcode_identity": {"method": "synthetic portable fixture"}}), \
                mock.patch.object(admission.subprocess, "check_output",
                                  side_effect=outcomes) as command, \
                mock.patch.object(admission.subprocess, "Popen",
                                  side_effect=AssertionError("No real command in timeout controls")), \
                mock.patch.object(admission.shutil, "which",
                                  side_effect=AssertionError("No PATH probing in observation")), \
                mock.patch.object(admission.os, "getpid", return_value=123), \
                mock.patch.object(admission.os, "getppid", return_value=45), \
                mock.patch.object(admission.sys, "stderr", self.stderr):
            yield command

    def build_context(self):
        return admission.build_context(self.root, self.products, self.log, "Debug", SELECTOR)

    def records(self):
        return [json.loads(line) for line in self.stderr.getvalue().splitlines()]

    def observations(self):
        return [row for row in self.records() if row["event"] == OBSERVATION]

    def assert_original_calls(self, command, vectors):
        self.assertEqual(command.call_args_list, [
            mock.call(vector, cwd=self.root, timeout=120) for vector in vectors])
        self.assertEqual(admission.GIT_CONTEXT_TIMEOUT_SECONDS, 120)

    def assert_timeout(self, error, *, head_timeout=False):
        vectors = [HEAD_COMMAND] if head_timeout else [HEAD_COMMAND, DIFF_COMMAND]
        outcomes = [error] if head_timeout else [(HEAD + "\n").encode(), error]
        with self.environment(outcomes) as command:
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                self.build_context()
        self.assertIs(raised.exception, error)
        self.assert_original_calls(command, vectors)
        original = [row for row in self.records() if row["event"] == "current_unit_git_context"]
        self.assertEqual([row["command"] for row in original], vectors)
        self.assertEqual([row["status"] for row in original],
                         ["TIMEOUT"] if head_timeout else ["PASS", "TIMEOUT"])
        for row in original:
            self.assertEqual(set(row), {
                "event", "command", "timeout_seconds", "elapsed_seconds", "status"})
            self.assertEqual(row["timeout_seconds"], 120)
        self.assertFalse((self.log / admission.ADMISSION).exists())
        return self.observations()

    def test_unavailable_streams_remain_unavailable_and_wrapper_identity_is_not_child_identity(self):
        rows = self.assert_timeout(subprocess.TimeoutExpired(DIFF_COMMAND, 120))
        self.assertEqual(len(rows), 1)
        row = rows[0]
        self.assertEqual(row["streams"], {
            "output": {"availability": "unavailable", "bytes": None},
            "stderr": {"availability": "unavailable", "bytes": None},
        })
        self.assertEqual(row["wrapper_pid"], 123)
        self.assertEqual(row["wrapper_ppid"], 45)
        self.assertEqual(row["python_executable"], sys.executable)
        self.assertEqual(row["python_version"], sys.version)
        self.assertEqual(row["python_implementation"], sys.implementation.name)
        self.assertEqual(row["requested_child_executable"], "git")
        self.assertIsNone(row["actual_child_executable"])
        self.assertIsNone(row["child_pid"])
        self.assertEqual(row["child_creation_kill_reap_timing"], "unavailable")
        self.assertEqual(row["stderr_capture_mode"], "inherited_by_original_command")
        self.assertEqual(row["command"], DIFF_COMMAND)
        self.assertEqual(row["cwd"], str(self.root))
        self.assertEqual(row["timeout_seconds"], 120)
        self.assertEqual(row["exception_timeout_seconds"], 120)
        self.assertGreaterEqual(row["observation_monotonic_seconds"],
                                row["wrapper_started_monotonic_seconds"])
        self.assertIs(type(row["wrapper_started_unix_nanoseconds"]), int)
        self.assertIs(type(row["observation_unix_nanoseconds"]), int)

    def test_captured_empty_streams_are_not_relabelled_unavailable(self):
        row = self.assert_timeout(subprocess.TimeoutExpired(
            DIFF_COMMAND, 120, output=b"", stderr=b""))[0]
        for name in ("output", "stderr"):
            self.assertEqual(row["streams"][name], {
                "availability": "captured", "bytes": 0, "hash_coverage": "full",
                "sha256": hashlib.sha256(b"").hexdigest(),
            })

    def test_partial_output_is_hashed_once_without_reading_stdout_alias_or_printing_text(self):
        class AliasMustNotBeRead(subprocess.TimeoutExpired):
            @property
            def stdout(self):
                raise AssertionError("stdout aliases output and must not be read again")
        payload = b"private synthetic diff bytes\x00\xff"
        expected = hashlib.sha256(payload).hexdigest()
        error = AliasMustNotBeRead(DIFF_COMMAND, 120, output=payload)
        real_hash = hashlib.sha256
        with mock.patch.object(admission.hashlib, "sha256", wraps=real_hash) as hashes:
            row = self.assert_timeout(error)[0]
        self.assertEqual(hashes.call_args_list, [mock.call(payload)])
        self.assertEqual(row["streams"]["output"], {
            "availability": "captured", "bytes": len(payload),
            "hash_coverage": "full", "sha256": expected,
        })
        self.assertNotIn("private synthetic", self.stderr.getvalue())

    def test_large_partial_streams_hash_only_exact_bounded_edges(self):
        payload = b"a" * 65536 + b"middle" * 30000 + b"z" * 65536
        prefix_hash = hashlib.sha256(payload[:65536]).hexdigest()
        suffix_hash = hashlib.sha256(payload[-65536:]).hexdigest()
        real_hash = hashlib.sha256
        with mock.patch.object(admission.hashlib, "sha256", wraps=real_hash) as hashes:
            row = self.assert_timeout(subprocess.TimeoutExpired(
                DIFF_COMMAND, 120, output=payload))[0]
        self.assertEqual(hashes.call_args_list,
                         [mock.call(payload[:65536]), mock.call(payload[-65536:])])
        self.assertEqual(row["streams"]["output"], {
            "availability": "captured", "bytes": len(payload),
            "hash_coverage": "bounded_edges", "sha256": None,
            "segments": [
                {"offset": 0, "bytes": 65536, "sha256": prefix_hash},
                {"offset": len(payload) - 65536, "bytes": 65536, "sha256": suffix_hash},
            ],
        })
        self.assertLessEqual(sum(len(call.args[0]) for call in hashes.call_args_list), 131072)
        observation_line = next(line for line in self.stderr.getvalue().splitlines()
                                if json.loads(line)["event"] == OBSERVATION)
        self.assertLessEqual(len(observation_line.encode("utf-8")) + 1, 8192)

    def test_unsupported_stream_type_does_not_call_repr_or_str(self):
        class Unprintable:
            def __repr__(self):
                raise AssertionError("Captured object must not be rendered")
            __str__ = __repr__
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120, output=Unprintable())
        row = self.assert_timeout(error)[0]
        self.assertEqual(row["streams"]["output"], {
            "availability": "unsupported_type", "bytes": None, "type": "Unprintable",
        })

    def test_metadata_failure_cannot_replace_original_timeout(self):
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120, output=b"partial")
        with self.environment([(HEAD + "\n").encode(), error]) as command, \
                mock.patch.object(admission.os, "getpid",
                                  side_effect=OSError("synthetic metadata failure")):
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                self.build_context()
        self.assertIs(raised.exception, error)
        self.assert_original_calls(command, [HEAD_COMMAND, DIFF_COMMAND])
        self.assertEqual(self.observations(), [])
        self.assertEqual([row["status"] for row in self.records()], ["PASS", "TIMEOUT"])

    def test_wall_clock_failure_does_not_prevent_original_command_or_mask_timeout(self):
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120)
        with mock.patch.object(admission.time, "time_ns",
                               side_effect=OSError("synthetic clock failure")):
            rows = self.assert_timeout(error)
        self.assertEqual(rows, [])

    def test_new_log_failure_preserves_original_event_and_same_exception(self):
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120, output=b"partial")
        seen = []
        def emit(*args, **kwargs):
            row = json.loads(args[0])
            seen.append(row["event"])
            if row["event"] == OBSERVATION:
                raise BrokenPipeError("synthetic diagnostic stream failure")
            return builtins.print(*args, **kwargs)
        with mock.patch.object(admission, "print", side_effect=emit, create=True):
            rows = self.assert_timeout(error)
        self.assertEqual(rows, [])
        self.assertEqual(seen, ["current_unit_git_context",
                                "current_unit_git_context", OBSERVATION])

    def test_total_encoded_record_overflow_uses_small_fixed_omission_record(self):
        runtime = SimpleNamespace(stderr=self.stderr, executable="x" * 10000,
                                  version=sys.version, implementation=sys.implementation)
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120, output=b"partial")
        with mock.patch.object(admission, "sys", runtime):
            rows = self.assert_timeout(error)
        self.assertEqual(len(rows), 1)
        row = rows[0]
        self.assertEqual(row["status"], "omitted_record_byte_limit")
        self.assertEqual(row["record_limit_bytes"], 8192)
        self.assertGreater(row["observed_record_bytes"], 8192)
        self.assertEqual(set(row), {
            "event", "status", "record_limit_bytes", "observed_record_bytes"})
        line = next(line for line in self.stderr.getvalue().splitlines()
                    if json.loads(line)["event"] == OBSERVATION)
        self.assertLessEqual(len(line.encode("utf-8")) + 1, 8192)

    def test_head_timeout_stops_after_single_original_command(self):
        row = self.assert_timeout(subprocess.TimeoutExpired(
            HEAD_COMMAND, 120, output=None), head_timeout=True)[0]
        self.assertEqual(row["command"], HEAD_COMMAND)

    def test_success_retains_complete_dirty_diff_fingerprint_and_emits_no_timeout_record(self):
        diff = b"complete synthetic tracked binary diff\x00\xff"
        with self.environment([(HEAD + "\n").encode(), diff]) as command:
            context = self.build_context()
        self.assert_original_calls(command, [HEAD_COMMAND, DIFF_COMMAND])
        self.assertEqual(context["tracked_diff_sha256"], hashlib.sha256(diff).hexdigest())
        self.assertTrue(context["tracked_workspace_modified"])
        self.assertEqual(context["selectors"], [SELECTOR])
        self.assertEqual(self.observations(), [])
        self.assertEqual([row["status"] for row in self.records()], ["PASS", "PASS"])

    def test_original_source_mismatch_rejection_still_stops_before_diff(self):
        with self.environment([("b" * 40 + "\n").encode()]) as command:
            with self.assertRaisesRegex(RuntimeError, "Checkout differs"):
                self.build_context()
        self.assert_original_calls(command, [HEAD_COMMAND])
        self.assertEqual(self.observations(), [])
        self.assertFalse((self.log / admission.ADMISSION).exists())

    def test_original_sealed_context_rejects_a_different_actual_dirty_diff(self):
        with self.environment([(HEAD + "\n").encode(), b"",
                               (HEAD + "\n").encode(), b"changed tracked source"]) as command:
            before = self.build_context()
            after = self.build_context()
        self.assert_original_calls(command,
                                   [HEAD_COMMAND, DIFF_COMMAND, HEAD_COMMAND, DIFF_COMMAND])
        self.assertNotEqual(before["tracked_diff_sha256"], after["tracked_diff_sha256"])
        (self.log / admission.RECEIPT).write_text(json.dumps({
            "schema_version": 1, "status": "SEALED", "context": before,
        }))
        with self.assertRaisesRegex(RuntimeError, "changed"):
            admission.read_receipt(self.log, after, "SEALED")
        self.assertFalse((self.log / admission.ADMISSION).exists())
        self.assertEqual(self.observations(), [])

    def test_original_non_timeout_subprocess_failure_is_not_relabelled(self):
        error = subprocess.CalledProcessError(23, HEAD_COMMAND, output=b"partial")
        with self.environment([error]) as command:
            with self.assertRaises(subprocess.CalledProcessError) as raised:
                self.build_context()
        self.assertIs(raised.exception, error)
        self.assert_original_calls(command, [HEAD_COMMAND])
        self.assertEqual(self.observations(), [])
        self.assertEqual([row["status"] for row in self.records()], ["FAIL"])


if __name__ == "__main__":
    unittest.main()
