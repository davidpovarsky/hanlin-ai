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
from types import SimpleNamespace
import unittest
from unittest import mock

SCRIPT_PATH = Path(__file__).resolve().parents[1] / "current_unit_xctestrun.py"
sys.path.insert(0, str(SCRIPT_PATH.parent))
SPEC = importlib.util.spec_from_file_location("git_phase_observation_subject", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
admission = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(admission)

HEAD = "a" * 40
HEAD_COMMAND = ["git", "rev-parse", "HEAD"]
DIFF_COMMAND = ["git", "diff", "--binary", "--no-ext-diff", "--no-textconv", "HEAD", "--", "."]
SELECTOR = ("AI_HLYTests/RuntimeAutonomyV3Tests/"
            "stoppingTypeScriptCancelsItsActualWorkerAndPreservesTheReceipt()")
EVENT = "current_unit_git_context_phase_observation"


class SyntheticPopen:
    # No native process is created by this explicit portable phase fixture.
    def __init__(self, args, *, cwd):
        self.args = args
        self.pid = 4567
        self.returncode = None

    def communicate(self, timeout=None):
        return b"synthetic complete diff", None

    def kill(self):
        self.returncode = -9

    def wait(self):
        return self.returncode

    def __exit__(self, exc_type, value, traceback):
        self.wait()


class ProfileAPI:
    def __init__(self, stderr):
        self.current = None
        self.set_calls = []
        self.stderr = stderr
        self.executable = sys.executable
        self.version = sys.version
        self.implementation = sys.implementation
        self.fail_install = False
        self.fail_remove = False
        self.fail_after_install_once = False

    def getprofile(self):
        return self.current

    def setprofile(self, value):
        self.set_calls.append(value)
        if value is None and self.fail_remove:
            raise OSError("synthetic profile removal failure")
        if value is not None and self.fail_install:
            raise OSError("synthetic profile installation failure")
        self.current = value
        if value is not None and self.fail_after_install_once:
            self.fail_after_install_once = False
            raise OSError("synthetic exception after hook installation")


class GitContextPhaseObservationTests(unittest.TestCase):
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
        self.calls = []

    @contextmanager
    def environment(self, command, *, enabled="1", profile_api=None):
        with mock.patch.dict(os.environ, {
                "GITHUB_SHA": HEAD, "HANLIN_GIT_CONTEXT_PHASE_OBSERVATION": enabled}), \
                mock.patch.object(admission, "simulator_run_from_environment", return_value={
                    "run_id": "1", "run_attempt": "1", "run_provider": "github"}), \
                mock.patch.object(admission, "current_xcode_identity", return_value={
                    "developer_directory": "/Synthetic/Xcode/Developer",
                    "xcode_version": "Synthetic Xcode fixture",
                    "xcode_identity": {"method": "synthetic portable fixture"}}), \
                mock.patch.object(admission.subprocess, "check_output", new=command), \
                mock.patch.object(admission.subprocess, "Popen", new=SyntheticPopen), \
                mock.patch.object(admission.sys, "stderr", self.stderr):
            if profile_api is None:
                yield
            else:
                with mock.patch.object(admission, "sys", profile_api):
                    yield

    def context(self, *, selector=SELECTOR, configuration="Debug"):
        return admission.build_context(
            self.root, self.products, self.log, configuration, selector)

    def records(self):
        return [json.loads(line) for line in self.stderr.getvalue().splitlines()]

    def phases(self):
        return [row for row in self.records() if row["event"] == EVENT]

    def original_calls(self):
        self.assertEqual(self.calls, [
            (HEAD_COMMAND, {"cwd": self.root, "timeout": 120}),
            (DIFF_COMMAND, {"cwd": self.root, "timeout": 120}),
        ])
        self.assertEqual(admission.GIT_CONTEXT_TIMEOUT_SECONDS, 120)

    def command(self, error=None, *, use_phases=False):
        def run(arguments, **kwargs):
            self.calls.append((arguments, kwargs))
            if arguments == HEAD_COMMAND:
                return (HEAD + "\n").encode()
            self.assertEqual(arguments, DIFF_COMMAND)
            if not use_phases:
                if error is not None:
                    raise error
                return b"synthetic complete diff"
            process = SyntheticPopen(arguments, cwd=kwargs["cwd"])
            try:
                result, _ = process.communicate(timeout=kwargs["timeout"])
                if error is not None:
                    process.kill()
                    process.wait()
                    raise error
                return result
            finally:
                process.__exit__(None, None, None)
        return run

    def direct_observer(self, api):
        observer = admission._GitContextPhaseObservation(DIFF_COMMAND, self.root)
        observer.start()
        return observer

    def frame(self, method, process, *, arguments=DIFF_COMMAND, cwd=None):
        return SimpleNamespace(
            f_code=getattr(SyntheticPopen, method).__code__,
            f_locals={"self": process, "args": arguments, "cwd": self.root if cwd is None else cwd})

    def test_opt_in_requires_exact_debug_selector_and_original_arguments_remain_exact(self):
        for enabled, selector, configuration in [
            ("", SELECTOR, "Debug"), ("0", SELECTOR, "Debug"),
            ("1", SELECTOR, "Release"), ("1", SELECTOR[:-2], "Debug"),
            ("1", "AI_HLYTests/HanlinAppAgentSessionOwnerTests", "Debug"),
        ]:
            with self.subTest(enabled=enabled, selector=selector, configuration=configuration):
                self.calls.clear()
                self.stderr.seek(0)
                self.stderr.truncate(0)
                with self.environment(self.command(), enabled=enabled), \
                        mock.patch.object(admission, "_GitContextPhaseObservation",
                                          side_effect=AssertionError("No observer outside opt-in")):
                    result = self.context(selector=selector, configuration=configuration)
                self.original_calls()
                self.assertEqual(result["tracked_diff_sha256"],
                                 hashlib.sha256(b"synthetic complete diff").hexdigest())
                self.assertEqual(self.phases(), [])

    def test_real_thread_hook_records_own_phases_and_preserves_the_same_timeout(self):
        self.assertIsNone(sys.getprofile(), "Portable controls require no pre-installed profiler")
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120, output=None)
        with self.environment(self.command(error, use_phases=True)):
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                self.context()
        self.assertIs(raised.exception, error)
        self.assertIsNone(sys.getprofile())
        self.original_calls()
        rows = self.phases()
        self.assertEqual(len(rows), 1)
        row = rows[0]
        names = [item["phase"] for item in row["phase_rows"]]
        for name in ["constructor_call", "constructor_return_or_unwind",
                     "communicate_call", "kill_call", "wait_call", "context_exit_call"]:
            self.assertIn(name, names)
        self.assertEqual(row["status"], "observed")
        self.assertLessEqual(row["callbacks_processed"], 8192)
        self.assertEqual(row["restore_status"], "restored_none")
        self.assertTrue(any(item["observed_pid"] == 4567 for item in row["phase_rows"]))
        self.assertIsNone(row["actual_child_executable"])
        self.assertNotIn("synthetic complete diff", self.stderr.getvalue())
        old = [item for item in self.records()
               if item["event"] == "current_unit_git_context_timeout_observation"]
        self.assertEqual(old[0]["streams"]["output"]["availability"], "unavailable")
        original = [item for item in self.records() if item["event"] == "current_unit_git_context"]
        self.assertEqual([item["status"] for item in original], ["PASS", "TIMEOUT"])
        self.assertTrue(all(set(item) == {
            "event", "command", "timeout_seconds", "elapsed_seconds", "status"} for item in original))

    def test_enabled_success_keeps_complete_diff_and_emits_no_phase_record(self):
        self.assertIsNone(sys.getprofile(), "Portable controls require no pre-installed profiler")
        with self.environment(self.command(use_phases=True)):
            result = self.context()
        self.assertIsNone(sys.getprofile())
        self.original_calls()
        self.assertEqual(result["tracked_diff_sha256"],
                         hashlib.sha256(b"synthetic complete diff").hexdigest())
        self.assertEqual(self.phases(), [])
        self.assertEqual([row["status"] for row in self.records()], ["PASS", "PASS"])

    def test_code_and_instance_filters_exclude_equal_but_foreign_arguments_and_instances(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api), \
                mock.patch.object(admission.subprocess, "Popen", SyntheticPopen):
            observer = self.direct_observer(api)
            owner = SyntheticPopen(DIFF_COMMAND, cwd=self.root)
            foreign = SyntheticPopen(DIFF_COMMAND, cwd=self.root)
            observer._profile(self.frame("__init__", foreign, arguments=list(DIFF_COMMAND)), "call", None)
            self.assertIsNone(observer.owner_identity)
            observer._profile(self.frame("__init__", owner), "call", None)
            observer._profile(self.frame("communicate", foreign), "call", None)
            observer._profile(SimpleNamespace(f_code=(lambda: None).__code__,
                                             f_locals={"self": owner}), "call", None)
            observer._profile(self.frame("communicate", owner), "call", None)
            observer.finish()
        self.assertEqual(observer.phase_events_seen, 2)
        self.assertEqual([row["phase"] for row in observer.prefix],
                         ["constructor_call", "communicate_call"])

    def test_return_with_none_is_labeled_return_or_unwind_without_success_inference(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api), \
                mock.patch.object(admission.subprocess, "Popen", SyntheticPopen):
            observer = self.direct_observer(api)
            process = SyntheticPopen(DIFF_COMMAND, cwd=self.root)
            observer._profile(self.frame("__init__", process), "call", None)
            observer._profile(self.frame("__init__", process), "return", None)
            observer.finish()
        self.assertEqual(observer.prefix[-1]["phase"], "constructor_return_or_unwind")
        self.assertIsNone(observer.prefix[-1]["observed_returncode"])
        self.assertNotIn("success", observer.prefix[-1])

    def test_prefix_and_ring_keep_late_cleanup_rows_and_explicit_drop_count(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api), \
                mock.patch.object(admission.subprocess, "Popen", SyntheticPopen):
            observer = self.direct_observer(api)
            process = SyntheticPopen(DIFF_COMMAND, cwd=self.root)
            observer._profile(self.frame("__init__", process), "call", None)
            for _ in range(30):
                observer._profile(self.frame("wait", process), "call", None)
            observer.finish()
            observer.emit_timeout()
        row = self.phases()[0]
        self.assertEqual(row["phase_events_seen"], 31)
        self.assertEqual([item["sequence"] for item in row["phase_rows"]],
                         list(range(1, 9)) + list(range(24, 32)))
        self.assertEqual(row["dropped_phase_rows"], 15)
        self.assertEqual(len(row["phase_rows"]), 16)

    def test_callback_budget_detaches_and_reports_unobserved_later_phases(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api), \
                mock.patch.object(admission.subprocess, "Popen", SyntheticPopen):
            observer = self.direct_observer(api)
            for _ in range(8192):
                observer._profile(None, "c_call", None)
            self.assertIsNone(api.current)
            self.assertEqual(observer.callbacks_processed, 8192)
            self.assertEqual(api.set_calls.count(None), 1)
            observer.finish()
            observer.emit_timeout()
        row = self.phases()[0]
        self.assertEqual(row["status"], "callback_budget_exhausted")
        self.assertEqual(row["phase_rows"], [])
        self.assertIsNotNone(row["wrapper_begin_monotonic_nanoseconds"])
        self.assertIsNotNone(row["wrapper_end_monotonic_nanoseconds"])

    def test_existing_profiler_is_neither_replaced_nor_chained(self):
        api = ProfileAPI(self.stderr)
        previous = lambda frame, event, arg: None
        api.current = previous
        with mock.patch.object(admission, "sys", api):
            observer = self.direct_observer(api)
            observer.finish()
            observer.emit_timeout()
        self.assertIs(api.current, previous)
        self.assertEqual(api.set_calls, [])
        self.assertEqual(self.phases()[0]["status"], "unavailable_existing_profile")

    def test_aliased_or_unavailable_code_object_skips_observation(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api), \
                mock.patch.object(admission.subprocess, "Popen", SyntheticPopen), \
                mock.patch.object(SyntheticPopen, "kill", SyntheticPopen.wait):
            observer = self.direct_observer(api)
            observer.finish()
        self.assertEqual(observer.status, "unavailable_method_code")
        self.assertEqual(api.set_calls, [])

    def test_setup_failure_preserves_original_timeout_and_original_records(self):
        api = ProfileAPI(self.stderr)
        api.fail_install = True
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120)
        with self.environment(self.command(error), profile_api=api):
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                self.context()
        self.assertIs(raised.exception, error)
        self.original_calls()
        self.assertEqual(self.phases()[0]["status"], "unavailable_setup")
        self.assertIsNone(api.current)

    def test_partial_install_failure_is_removed_in_original_finally(self):
        api = ProfileAPI(self.stderr)
        api.fail_after_install_once = True
        error = subprocess.TimeoutExpired(HEAD_COMMAND, 120)
        def fail(arguments, **kwargs):
            self.calls.append((arguments, kwargs))
            raise error
        with self.environment(fail, profile_api=api):
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                self.context()
        self.assertIs(raised.exception, error)
        self.assertEqual(self.calls, [(HEAD_COMMAND, {"cwd": self.root, "timeout": 120})])
        self.assertIsNone(api.current)
        row = self.phases()[0]
        self.assertEqual(row["status"], "unavailable_setup")
        self.assertEqual(row["restore_status"], "restored_none")

    def test_callback_failure_is_contained_and_stops_own_collection(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api), \
                mock.patch.object(admission.subprocess, "Popen", SyntheticPopen):
            observer = self.direct_observer(api)
            process = object()  # Intentionally lacks a Popen attribute dictionary.
            observer._profile(self.frame("__init__", process), "call", None)
            observer.finish()
            observer.emit_timeout()
        self.assertEqual(self.phases()[0]["status"], "unavailable_callback")
        self.assertIsNone(api.current)
        self.assertEqual(observer.phase_events_seen, 0)

    def test_removal_failure_is_honest_and_cannot_replace_original_timeout(self):
        api = ProfileAPI(self.stderr)
        api.fail_remove = True
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120)
        with self.environment(self.command(error), profile_api=api):
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                self.context()
        self.assertIs(raised.exception, error)
        self.original_calls()
        row = self.phases()[0]
        self.assertEqual(row["restore_status"], "not_installed")
        # The HEAD hook could not be removed. The diff observes that existing
        # hook and leaves it untouched, rather than replacing it or claiming
        # successful cleanup.
        self.assertEqual(row["status"], "unavailable_existing_profile")
        self.assertIsNotNone(api.current)
        prior_observer = api.current.__self__
        self.assertEqual(prior_observer.restore_status, "removal_failed")
        self.assertFalse(prior_observer.active)
        prior_observer._profile(None, "call", None)
        self.assertTrue(prior_observer.inactive_callback_observed)
        api.current = None  # Portable fixture cleanup only; no runtime repair.

    def test_independently_replaced_hook_is_preserved(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api), \
                mock.patch.object(admission.subprocess, "Popen", SyntheticPopen):
            observer = self.direct_observer(api)
            foreign = lambda frame, event, arg: None
            api.current = foreign
            before = len(api.set_calls)
            observer.finish()
        self.assertIs(api.current, foreign)
        self.assertEqual(len(api.set_calls), before)
        self.assertEqual(observer.restore_status, "foreign_profile_preserved")

    def test_phase_record_write_failure_preserves_the_original_timeout(self):
        api = ProfileAPI(self.stderr)
        error = subprocess.TimeoutExpired(DIFF_COMMAND, 120)
        def emit(*args, **kwargs):
            if json.loads(args[0])["event"] == EVENT:
                raise BrokenPipeError("synthetic phase record stream failure")
            return builtins.print(*args, **kwargs)
        with self.environment(self.command(error), profile_api=api), \
                mock.patch.object(admission, "print", side_effect=emit, create=True):
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                self.context()
        self.assertIs(raised.exception, error)
        self.original_calls()
        self.assertEqual(self.phases(), [])
        self.assertEqual([row["status"] for row in self.records()
                          if row["event"] == "current_unit_git_context"], ["PASS", "TIMEOUT"])

    def test_oversize_phase_record_emits_only_fixed_omission_metadata(self):
        api = ProfileAPI(self.stderr)
        with mock.patch.object(admission, "sys", api):
            observer = admission._GitContextPhaseObservation(DIFF_COMMAND, self.root)
            observer.prefix = [{"phase": "private-synthetic-payload" * 1000}]
            observer.emit_timeout()
        row = self.phases()[0]
        self.assertEqual(row["status"], "omitted_record_byte_limit")
        self.assertEqual(row["record_limit_bytes"], 8192)
        self.assertGreater(row["observed_record_bytes"], 8192)
        self.assertLessEqual(len(self.stderr.getvalue().encode("utf-8")), 8192)
        self.assertNotIn("private-synthetic-payload", self.stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
