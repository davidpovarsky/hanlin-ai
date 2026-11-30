from __future__ import annotations

from contextlib import contextmanager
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
import weakref

SCRIPT_PATH = Path(__file__).resolve().parents[1] / "current_unit_xctestrun.py"
sys.path.insert(0, str(SCRIPT_PATH.parent))
SPEC = importlib.util.spec_from_file_location("git_wait_observation_subject", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
subject = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(subject)

DIFF = ["git", "diff", "--binary", "--no-ext-diff", "--no-textconv", "HEAD", "--", "."]
HEAD = "a" * 40
SELECTOR = ("AI_HLYTests/RuntimeAutonomyV3Tests/"
            "stoppingTypeScriptCancelsItsActualWorkerAndPreservesTheReceipt()")
EVENT = "current_unit_git_context_wait_observation"


class SyntheticSelector:
    # Explicit portable observation fixture. No file descriptor or process.
    def __init__(self, values=None):
        self.values = [[], [object()]] if values is None else values

    def select(self, timeout=None):
        return self.values.pop(0)


def recognized_io_helper(selector, timeouts):
    stdout = ["helper-only-private-chunk"]
    for timeout in timeouts:
        selector.select(timeout)
    return stdout


def unknown_io_helper(selector):
    return selector.select(1)


class SyntheticPopen:
    last_refs = None

    def __init__(self, args, *, cwd):
        self.args = args
        self.pid = 4567
        self.returncode = None

    def communicate(self, timeout=None):
        return self._communicate(timeout), None

    def _communicate(self, timeout):
        selector = SyntheticSelector()
        stdout = ["private-owned-chunk"]
        type(self).last_refs = (weakref.ref(self), weakref.ref(selector))
        selector.select(timeout)
        stdout.append("second-private-owned-chunk")
        selector.select(None)
        return b"synthetic complete diff"

    def kill(self):
        self.returncode = -9

    def wait(self):
        return self.returncode

    def __exit__(self, exc_type, value, traceback):
        self.wait()


class HelperPopen(SyntheticPopen):
    def _communicate(self, timeout):
        selector = SyntheticSelector()
        recognized_io_helper(selector, [timeout, None])
        return b"synthetic complete diff"


class ProfileAPI:
    def __init__(self, stderr):
        self.current = None
        self.set_calls = []
        self.stderr = stderr

    def getprofile(self):
        return self.current

    def setprofile(self, value):
        self.set_calls.append(value)
        self.current = value


class GitContextWaitObservationTests(unittest.TestCase):
    def setUp(self):
        self.stderr = io.StringIO()
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name).resolve()

    @contextmanager
    def implementation(self, popen=SyntheticPopen, helper=None):
        with mock.patch.object(subject.subprocess, "Popen", popen), \
                mock.patch.object(subject.subprocess, "_PopenSelector", SyntheticSelector), \
                mock.patch.object(subject.subprocess, "_communicate_io_posix", helper, create=True), \
                mock.patch.object(subject.sys, "stderr", self.stderr):
            yield

    def observer(self):
        return subject._GitContextWaitObservation()

    def frame_pair(self, observer, *, process=None, selector=None, stdout=None,
                   timeout=1, helper=False):
        process = object() if process is None else process
        selector = object() if selector is None else selector
        local = {"self": process, "selector": selector}
        if stdout is not None:
            local["stdout"] = stdout
        comm = SimpleNamespace(f_code=observer.comm_code, f_locals=local, f_back=None)
        caller = comm
        if helper:
            caller = SimpleNamespace(f_code=observer.io_code,
                                     f_locals={"selector": selector}, f_back=comm)
        frame = SimpleNamespace(f_code=observer.select_code,
                                f_locals={"self": selector, "timeout": timeout},
                                f_back=caller)
        return process, selector, comm, frame

    def sample(self, observer, frame, process, returned, clock=(100, 130)):
        with mock.patch.object(subject.time, "monotonic_ns", side_effect=clock):
            observer.observe(frame, "call", None, id(process))
            observer.observe(frame, "return", returned, id(process))

    def records(self):
        return [json.loads(line) for line in self.stderr.getvalue().splitlines()]

    def wait_record(self, observer):
        observer.emit_timeout("observed", 20)
        rows = [row for row in self.records() if row["event"] == EVENT]
        self.assertEqual(len(rows), 1)
        return rows[0]

    def test_real_direct_thread_profile_uses_exact_owned_frames_and_retains_no_payload(self):
        self.assertIsNone(sys.getprofile())
        with self.implementation():
            observer = self.observer()
            process = SyntheticPopen(DIFF, cwd=self.root)
            identity = id(process)
            def hook(frame, event, arg):
                observer.observe(frame, event, arg, identity)
            sys.setprofile(hook)
            try:
                result = process.communicate(120)
            finally:
                sys.setprofile(None)
            observer.finish()
            row = self.wait_record(observer)
        self.assertEqual(result, (b"synthetic complete diff", None))
        self.assertEqual(row["status"], "observed")
        self.assertEqual((row["select_calls"], row["select_list_returns"]), (2, 2))
        self.assertEqual(row["first_requested_timeout_seconds"], "120")
        self.assertEqual(row["last_requested_timeout_seconds"], "none")
        self.assertEqual(row["last_ready_count"], 1)
        self.assertEqual(row["last_stdout_chunk_count"], 2)
        self.assertNotIn("private-owned", self.stderr.getvalue())
        self.assertNotIn("synthetic complete diff", self.stderr.getvalue())

    def test_real_recognized_helper_frame_keeps_helper_only_stdout_unavailable(self):
        self.assertIsNone(sys.getprofile())
        with self.implementation(HelperPopen, recognized_io_helper):
            observer = self.observer()
            process = HelperPopen(DIFF, cwd=self.root)
            identity = id(process)
            def hook(frame, event, arg):
                observer.observe(frame, event, arg, identity)
            sys.setprofile(hook)
            try:
                process.communicate(120)
            finally:
                sys.setprofile(None)
            row = self.wait_record(observer)
        self.assertEqual(row["status"], "observed")
        self.assertEqual(row["select_calls"], 2)
        self.assertIsNone(row["last_stdout_chunk_count"])
        self.assertNotIn("helper-only-private-chunk", self.stderr.getvalue())

    def test_exact_owner_code_caller_and_selector_filters_do_not_invent_an_observation(self):
        with self.implementation(helper=recognized_io_helper):
            for variant in ("foreign_owner", "foreign_code", "no_caller",
                            "unknown_helper", "deeper_helper", "wrong_selector"):
                with self.subTest(variant=variant):
                    observer = self.observer()
                    process, selector, comm, frame = self.frame_pair(observer)
                    owner = id(process)
                    if variant == "foreign_owner":
                        owner = id(object())
                    elif variant == "foreign_code":
                        frame.f_code = (lambda: None).__code__
                    elif variant == "no_caller":
                        frame.f_back = None
                    elif variant == "unknown_helper":
                        frame.f_back = SimpleNamespace(
                            f_code=unknown_io_helper.__code__,
                            f_locals={"selector": selector}, f_back=comm)
                    elif variant == "deeper_helper":
                        frame.f_back = SimpleNamespace(
                            f_code=observer.io_code, f_locals={"selector": selector},
                            f_back=SimpleNamespace(f_code=observer.io_code,
                                                   f_locals={"selector": selector}, f_back=comm))
                    else:
                        comm.f_locals["selector"] = object()
                    observer.observe(frame, "call", None, owner)
                    observer.observe(frame, "return", [], owner)
                    self.assertEqual(observer.status, "ready")
                    self.assertEqual(observer.select_calls, 0)
                    self.assertIsNone(observer.selector_identity)
                    self.assertIsNone(observer.last_stdout_chunks)

    def test_missing_or_aliased_method_codes_remain_explicitly_unavailable(self):
        with self.implementation():
            for target, replacement in (("_communicate", None),
                                        ("_communicate", SyntheticSelector.select)):
                with self.subTest(target=target, replacement=replacement), \
                        mock.patch.object(SyntheticPopen, target, replacement):
                    observer = self.observer()
                    self.assertEqual(observer.status, "unavailable_method_code")
                    self.assertEqual(observer.select_calls, 0)
            with mock.patch.object(subject.subprocess, "_communicate_io_posix", object(), create=True):
                # An object without __code__ is treated as an absent helper,
                # so only the direct communicate caller is eligible.
                observer = self.observer()
                self.assertEqual(observer.status, "ready")
                self.assertIsNone(observer.io_code)

    def test_a_second_matching_selector_invalidates_the_single_selector_observation(self):
        with self.implementation():
            observer = self.observer()
            process, _, _, first = self.frame_pair(observer, stdout=[])
            self.sample(observer, first, process, [])
            _, _, _, second = self.frame_pair(observer, process=process, stdout=[])
            observer.observe(second, "call", None, id(process))
        self.assertEqual(observer.status, "unavailable_multiple_selectors")
        self.assertEqual(observer.select_calls, 1)

    def test_unpaired_and_nested_events_cannot_manufacture_elapsed_time(self):
        with self.implementation():
            for kind in ("return_without_call", "nested_call"):
                observer = self.observer()
                process, _, _, frame = self.frame_pair(observer)
                if kind == "nested_call":
                    observer.observe(frame, "call", None, id(process))
                    observer.observe(frame, "call", None, id(process))
                    expected = "unavailable_nested_select"
                else:
                    observer.observe(frame, "return", [], id(process))
                    expected = "unavailable_unpaired_return"
                self.assertEqual(observer.status, expected)
                self.assertEqual(observer.select_total_ns, 0)

    def test_empty_exact_lists_are_zero_while_none_subclasses_and_missing_stdout_are_unknown(self):
        class ListSubclass(list):
            pass
        with self.implementation():
            cases = [([], [], 0, 0, 1), (None, [], None, 0, 0),
                     (ListSubclass(), [], None, 0, 0),
                     ([], None, 0, None, 1), ([], (), 0, None, 1)]
            for returned, stdout, ready, chunks, valid in cases:
                with self.subTest(returned_type=type(returned).__name__,
                                  stdout_type=type(stdout).__name__):
                    observer = self.observer()
                    process, _, _, frame = self.frame_pair(observer, stdout=stdout)
                    self.sample(observer, frame, process, returned)
                    self.assertEqual(observer.last_ready_count, ready)
                    self.assertEqual(observer.last_stdout_chunks, chunks)
                    self.assertEqual(observer.select_returns, valid)
                    self.assertEqual(observer.select_unwinds_or_unknown, 1 - valid)

    def test_repeated_select_calls_report_only_the_last_readiness_and_stdout_sample(self):
        with self.implementation():
            observer = self.observer()
            process, _, comm, frame = self.frame_pair(observer, stdout=[b"private"] * 3)
            self.sample(observer, frame, process, [object(), object()], (100, 120))
            comm.f_locals["stdout"] = [b"private"]
            self.sample(observer, frame, process, [], (130, 140))
            row = self.wait_record(observer)
        self.assertEqual(row["select_calls"], 2)
        self.assertEqual(row["last_ready_count"], 0)
        self.assertEqual(row["last_stdout_chunk_count"], 1)
        self.assertEqual(row["observed_select_total_ns"], "30")
        self.assertNotIn("total_ready", row)
        self.assertNotIn("output_progress", row)

    def test_timeout_scalar_presence_and_types_are_not_coerced_or_rendered(self):
        class Secret:
            def __str__(self):
                raise AssertionError("Do not render private objects")
            def __repr__(self):
                raise AssertionError("Do not render private objects")
        with self.implementation():
            cases = [(None, "none"), (120, "120"), (0.5, "0.5"),
                     (True, None), (float("inf"), None), (float("nan"), None),
                     ("private-timeout", None), (Secret(), None)]
            for value, expected in cases:
                observer = self.observer()
                process, _, _, frame = self.frame_pair(observer, timeout=value)
                self.sample(observer, frame, process, [])
                self.assertEqual(observer.first_timeout, expected)
            observer = self.observer()
            process, _, _, frame = self.frame_pair(observer)
            del frame.f_locals["timeout"]
            self.sample(observer, frame, process, [])
            self.assertIsNone(observer.first_timeout)

    def test_bad_or_backward_clock_does_not_claim_valid_elapsed_duration(self):
        with self.implementation():
            for clock, expected in [((100, 99), "unavailable_clock"),
                                    ((100, -1), "unavailable_clock"),
                                    ((100, None), "unavailable_clock"),
                                    ((100, True), "unavailable_clock"),
                                    ((None, 130), "unavailable_unpaired_return")]:
                observer = self.observer()
                process, _, _, frame = self.frame_pair(observer)
                self.sample(observer, frame, process, [], clock)
                self.assertEqual(observer.status, expected)
                self.assertEqual(observer.select_total_ns, 0)
            observer = self.observer()
            process, _, _, frame = self.frame_pair(observer)
            with mock.patch.object(subject.time, "monotonic_ns", side_effect=OSError("clock unavailable")):
                observer.observe(frame, "call", None, id(process))
            self.assertEqual(observer.status, "unavailable_callback")

    def test_cpu_measurement_is_explicit_aggregate_scope_and_flags_nonmonotonic_values(self):
        fake = SimpleNamespace(RUSAGE_SELF=0, RUSAGE_CHILDREN=-1)
        observed = []
        def usage(who):
            observed.append(who)
            return SimpleNamespace(ru_utime=3.0 if who == 0 else 7.0, ru_stime=2.0)
        fake.getrusage = usage
        with self.implementation():
            observer = self.observer()
            observer.resource = fake
            observer.cpu_before = observer._cpu()
            observer.finish()
            row = self.wait_record(observer)
            self.assertEqual(set(row["cpu_before"]), {"self", "waited_children"})
            self.assertEqual(row["cpu_status"], "before_after_observed")
            self.assertEqual(row["cpu_scope"],
                             "self_and_all_terminated_waited_children_not_pid_specific")
            self.assertEqual(observed, [0, -1, 0, -1])
            observer.cpu_before["self"]["user_seconds"] = "9"
            observer.finish()
            self.assertEqual(observer.cpu_status, "unavailable_nonmonotonic_delta")

    def test_cpu_setup_and_finish_failures_are_reported_without_escaping(self):
        with self.implementation(), \
                mock.patch.object(subject._GitContextWaitObservation, "_cpu",
                                  side_effect=OSError("unavailable accounting")):
            observer = self.observer()
            self.assertEqual(observer.cpu_status, "unavailable_setup")
            self.assertIsNone(observer.resource)
        with self.implementation():
            observer = self.observer()
            observer.resource = object()
            observer.finish()
            self.assertEqual(observer.cpu_status, "unavailable_finish")

    def test_actual_profile_does_not_retain_process_selector_frames_or_output_objects(self):
        self.assertIsNone(sys.getprofile())
        with self.implementation():
            observer = self.observer()
            process = SyntheticPopen(DIFF, cwd=self.root)
            owner = id(process)
            def hook(frame, event, arg):
                observer.observe(frame, event, arg, owner)
            sys.setprofile(hook)
            try:
                process.communicate(120)
            finally:
                sys.setprofile(None)
            process_ref, selector_ref = SyntheticPopen.last_refs
            del process
            self.assertIsNone(selector_ref())
            self.assertIsNone(process_ref())
            for value in vars(observer).values():
                self.assertFalse(hasattr(value, "f_code"))
                self.assertNotIsInstance(value, (SyntheticPopen, SyntheticSelector))
            row = self.wait_record(observer)
        self.assertIsInstance(row["last_stdout_chunk_count"], int)
        self.assertNotIn("private-owned", self.stderr.getvalue())

    def test_complete_encoded_wait_record_is_bounded_and_write_failures_are_contained(self):
        with self.implementation():
            observer = self.observer()
            observer.first_timeout = "private-synthetic-content" * 2000
            row = self.wait_record(observer)
            self.assertEqual(row["status"], "omitted_record_byte_limit")
            self.assertGreater(row["observed_record_bytes"], 2048)
            self.assertLessEqual(len(self.stderr.getvalue().encode("utf-8")), 2048)
            self.assertNotIn("private-synthetic-content", self.stderr.getvalue())
            with mock.patch.object(subject, "print", side_effect=BrokenPipeError(), create=True):
                observer.emit_timeout("observed", 20)

    def test_same_original_diff_arguments_and_timeout_survive_wait_reporting_failure(self):
        products = self.root / "build/SimulatorDerivedData/Build/Products"
        products.mkdir(parents=True)
        logs = self.root / "simulator-logs"
        logs.mkdir()
        (logs / "06-diagnostics-build-provenance.json").write_text(json.dumps({
            "sourceCommit": HEAD, "trackedWorkspaceModified": True}))
        error = subprocess.TimeoutExpired(DIFF, 120)
        calls = []
        def original(arguments, **kwargs):
            calls.append((arguments, kwargs))
            if arguments == ["git", "rev-parse", "HEAD"]:
                return (HEAD + "\n").encode()
            process = SyntheticPopen(arguments, cwd=kwargs["cwd"])
            process.communicate(kwargs["timeout"])
            process.kill()
            process.wait()
            raise error
        self.assertIsNone(sys.getprofile())
        with self.implementation(), \
                mock.patch.dict(os.environ, {"GITHUB_SHA": HEAD,
                                            "HANLIN_GIT_CONTEXT_PHASE_OBSERVATION": "1"}), \
                mock.patch.object(subject, "simulator_run_from_environment", return_value={
                    "run_id": "1", "run_attempt": "1", "run_provider": "github"}), \
                mock.patch.object(subject.subprocess, "check_output", original), \
                mock.patch.object(subject._GitContextWaitObservation, "emit_timeout",
                                  side_effect=BrokenPipeError("wait record unavailable")):
            with self.assertRaises(subprocess.TimeoutExpired) as raised:
                subject.build_context(self.root, products, logs, "Debug", SELECTOR)
        self.assertIs(raised.exception, error)
        self.assertIsNone(sys.getprofile())
        self.assertEqual(calls, [
            (["git", "rev-parse", "HEAD"], {"cwd": self.root, "timeout": 120}),
            (DIFF, {"cwd": self.root, "timeout": 120}),
        ])
        self.assertEqual(subject.GIT_CONTEXT_TIMEOUT_SECONDS, 120)
        self.assertEqual([row["status"] for row in self.records()
                          if row["event"] == "current_unit_git_context"], ["PASS", "TIMEOUT"])

    def test_wait_observer_shares_parent_callback_budget_and_preserves_existing_profiler(self):
        api = ProfileAPI(self.stderr)
        with self.implementation(), mock.patch.object(subject, "sys", api):
            phase = subject._GitContextPhaseObservation(DIFF, self.root)
            phase.start()
            self.assertIsNotNone(phase.wait_observer)
            process, _, _, frame = self.frame_pair(phase.wait_observer)
            phase.owner_identity = id(process)
            phase.callbacks_processed = 8190
            phase._profile(frame, "call", None)
            phase._profile(frame, "return", [])
            self.assertEqual(phase.status, "callback_budget_exhausted")
            self.assertEqual(phase.callbacks_processed, 8192)
            self.assertEqual(phase.wait_observer.select_calls, 1)
            self.assertEqual(phase.wait_observer.select_returns, 0)
            self.assertIsNotNone(phase.wait_observer.pending)
            self.assertIsNone(api.current)
            phase.finish()
            phase.emit_timeout()
            waits = [r for r in self.records() if r["event"] == EVENT]
            self.assertEqual(waits[0]["parent_phase_status"], "callback_budget_exhausted")
            self.assertTrue(waits[0]["pending_select_at_finish"])
            previous = lambda frame, event, arg: None
            api.current = previous
            calls = len(api.set_calls)
            other = subject._GitContextPhaseObservation(DIFF, self.root)
            other.start()
            other.finish()
            self.assertIs(api.current, previous)
            self.assertEqual(len(api.set_calls), calls)
            self.assertIsNone(other.wait_observer)


if __name__ == "__main__":
    unittest.main()
