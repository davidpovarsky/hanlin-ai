#!/usr/bin/env python3
"""Admit only this invocation's original app-hosted unit-test products.

The workflow still runs build-for-testing, including its existing cache policy.
Only old .xctestrun descriptors are moved aside, before that build. A successful
build may reuse compiled objects; this receipt never calls those objects newly
compiled. No simulator or package-resolution command is performed here.

Apple TN2339 documents test-without-building -xctestrun and its bundle paths.
The manifest is not rewritten: its environment, test plan, and settings survive.
Exact -only-testing flags and the existing result-completeness verifier remain
in the workflow. This admission is not a test result.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import time
import uuid

try:
    from .owned_simulator_receipts import simulator_run_from_environment, verify_owned_simulator
except ImportError:
    from owned_simulator_receipts import simulator_run_from_environment, verify_owned_simulator


RECEIPT = "06-current-unit-xctestrun.json"
ADMISSION = "08-current-unit-xctestrun-admission.json"
TARGET = "AI_HLYTests"
HOST_NAME = "AI_Hanlin.app"
HOST_ID = "com.itorah.chavrusachat"
TEST_ID = HOST_ID + ".tests"
GIT_CONTEXT_TIMEOUT_SECONDS = 120


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + "." + uuid.uuid4().hex + ".tmp")
    try:
        with temporary.open("x", encoding="utf-8") as stream:
            json.dump(value, stream, indent=2, sort_keys=True)
            stream.write("\n")
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def selected_identifiers(raw):
    values = [value.strip() for value in raw.split(",") if value.strip()]
    require(values, "No unit selectors were requested")
    require(all(value.split("/", 1)[0] == TARGET and not any(c.isspace() for c in value)
                for value in values), "This admission is scoped to original AI_HLYTests selectors")
    return values


def contained(path, root, *, kind):
    root = Path(root).resolve(strict=True)
    path = Path(path).resolve(strict=True)
    require(path.is_relative_to(root), "Test product escapes the owned Build/Products directory")
    require(path.is_dir() if kind == "directory" else path.is_file(),
            "Required test product has the wrong file type")
    return path


def descriptors(products):
    products = Path(products)
    candidates = sorted(products.glob("*.xctestrun"))
    require(all(p.is_file() and not p.is_symlink() for p in candidates),
            "Generated .xctestrun descriptors must be regular owned files")
    return candidates


def current_xcode_identity(repository):
    """Read the selected installation now, without starting Xcode or its services.

    A version subprocess can stall under simulator memory pressure. Reading the
    installed bundle and executable at every phase also detects replacement by
    a different executable reporting the same version. Nothing is taken from a
    previous receipt or environment log, and an unreadable identity fails closed.
    """
    override = os.environ.get("DEVELOPER_DIR", "")
    selected = override or subprocess.check_output(
        ["/usr/bin/xcode-select", "-p"], cwd=repository, timeout=30).decode().strip()
    require(selected and Path(selected).is_absolute(), "Selected Xcode path must be absolute")
    developer = Path(selected).resolve(strict=True)
    if developer.suffix == ".app":
        developer = (developer / "Contents" / "Developer").resolve(strict=True)
    require(developer.is_dir() and developer.name == "Developer"
            and developer.parent.name == "Contents" and developer.parent.parent.suffix == ".app",
            "Selected developer directory is not an Xcode app bundle")
    contents = developer.parent

    def bundle_file(relative):
        path = (contents / relative).resolve(strict=True)
        require(path.is_relative_to(contents) and path.is_file(),
                "Required Xcode identity file escapes or is absent from the selected bundle")
        return path

    def metadata(relative):
        path = bundle_file(relative)
        require(0 < path.stat().st_size <= 1024 * 1024, "Invalid Xcode metadata size")
        data = path.read_bytes()
        value = plistlib.loads(data)
        require(isinstance(value, dict), "Malformed Xcode bundle metadata")
        return value, hashlib.sha256(data).hexdigest()

    info, info_digest = metadata("Info.plist")
    version, version_digest = metadata("version.plist")
    number, build = version.get("CFBundleShortVersionString"), version.get("ProductBuildVersion")
    require(info.get("CFBundleIdentifier") == "com.apple.dt.Xcode",
            "Selected bundle is not Xcode")
    require(isinstance(number, str) and re.fullmatch(r"\d+(?:\.\d+)*", number)
            and info.get("CFBundleShortVersionString") == number,
            "Missing or inconsistent Xcode version metadata")
    require(isinstance(build, str) and re.fullmatch(r"[0-9]+[A-Z][0-9A-Za-z]+", build),
            "Missing or malformed Xcode build metadata")
    executable = bundle_file("Developer/usr/bin/xcodebuild")
    require(os.access(executable, os.X_OK) and executable.stat().st_size > 0,
            "Selected Xcode executable is unavailable")
    located = shutil.which("xcodebuild")
    require(located is not None, "xcodebuild is unavailable on the current PATH")
    launcher = Path(located).resolve(strict=True)
    # The workflow invokes xcodebuild through PATH. Only the system selector shim
    # or this exact selected executable can establish which bundle it will use.
    require(launcher == Path("/usr/bin/xcodebuild").resolve() or launcher == executable,
            "PATH xcodebuild does not resolve to the system shim or selected Xcode")
    require(launcher.is_file() and os.access(launcher, os.X_OK),
            "Current xcodebuild launcher is unavailable")
    return {
        "developer_directory": str(developer),
        "xcode_version": f"Xcode {number}\nBuild version {build}",
        "xcode_identity": {
            "method": "selected_bundle_files_v1",
            "info_plist_sha256": info_digest, "version_plist_sha256": version_digest,
            "executable_path": str(executable), "executable_sha256": sha256(executable),
            "launcher_path": str(launcher), "launcher_sha256": sha256(launcher),
            "developer_dir_override": override,
            "toolchains_override": os.environ.get("TOOLCHAINS", ""),
        },
    }


class _GitContextWaitObservation:
    """Scalar facts about the original communicate call; never a process runner."""

    DIFF = ["git", "diff", "--binary", "--no-ext-diff", "--no-textconv", "HEAD", "--", "."]

    def __init__(self):
        self.status = "unavailable_method_code"
        self.comm_code = None
        self.io_code = None
        self.select_code = None
        self.selector_identity = None
        self.pending = None
        self.select_calls = 0
        self.select_returns = 0
        self.select_unwinds_or_unknown = 0
        self.first_start = None
        self.last_end = None
        self.first_timeout = None
        self.last_timeout = None
        self.last_ready_count = None
        self.last_stdout_chunks = None
        self.select_total_ns = 0
        self.count_saturated = False
        self.resource = None
        self.cpu_before = None
        self.cpu_after = None
        self.cpu_status = "unavailable"
        try:
            code_type = type(_GitContextWaitObservation.observe.__code__)
            comm = getattr(getattr(subprocess.Popen, "_communicate", None), "__code__", None)
            selector = getattr(subprocess, "_PopenSelector", None)
            select_code = getattr(getattr(selector, "select", None), "__code__", None)
            io_code = getattr(getattr(subprocess, "_communicate_io_posix", None), "__code__", None)
            if type(comm) is not code_type or type(select_code) is not code_type:
                return
            if io_code is not None and type(io_code) is not code_type:
                return
            codes = [comm, select_code] + ([io_code] if io_code is not None else [])
            if len(set(codes)) != len(codes):
                return
            self.comm_code, self.select_code, self.io_code = comm, select_code, io_code
            self.status = "ready"
            try:
                import resource
                self.resource = resource
                self.cpu_before = self._cpu()
                self.cpu_status = "before_observed"
            except Exception:
                self.resource = None
                self.cpu_status = "unavailable_setup"
        except Exception:
            self.status = "unavailable_setup"

    @staticmethod
    def _ns():
        value = time.monotonic_ns()
        return value if type(value) is int and 0 <= value < (1 << 64) else None

    @staticmethod
    def _number(value):
        if type(value) not in (int, float) or not -1e100 < value < 1e100:
            return None
        return format(value, ".17g")

    def _cpu(self):
        # Aggregate waited children, never a per-PID rusage claim.
        result = {}
        for label, who in (("self", self.resource.RUSAGE_SELF),
                           ("waited_children", self.resource.RUSAGE_CHILDREN)):
            usage = self.resource.getrusage(who)
            user, system = self._number(usage.ru_utime), self._number(usage.ru_stime)
            if user is None or system is None or usage.ru_utime < 0 or usage.ru_stime < 0:
                raise ValueError("unavailable CPU scalar")
            result[label] = {"user_seconds": user, "system_seconds": system}
        return result

    def _owned_caller(self, frame, owner_identity):
        caller = frame.f_back
        if caller is None:
            return None
        if caller.f_code is self.io_code:
            caller = caller.f_back
        if caller is None or caller.f_code is not self.comm_code:
            return None
        local = caller.f_locals
        process = local.get("self")
        if id(process) != owner_identity:
            return None
        return caller

    def observe(self, frame, event, arg, owner_identity):
        if self.status not in ("ready", "observed") or owner_identity is None:
            return
        if frame.f_code is not self.select_code or event not in ("call", "return"):
            return
        try:
            comm = self._owned_caller(frame, owner_identity)
            if comm is None:
                return
            immediate = frame.f_back.f_locals
            local = frame.f_locals
            selector = local.get("self")
            if immediate.get("selector") is not selector:
                return
            identity = id(selector)
            if self.selector_identity is not None and identity != self.selector_identity:
                self.status = "unavailable_multiple_selectors"
                return
            self.selector_identity = identity
            self.status = "observed"
            if event == "call":
                if self.pending is not None:
                    self.status = "unavailable_nested_select"
                    return
                self.select_calls = min(8192, self.select_calls + 1)
                self.count_saturated |= self.select_calls == 8192
                now = self._ns()
                value = local.get("timeout")
                timeout = (None if "timeout" not in local else
                           "none" if value is None else self._number(value))
                self.pending = now
                if self.first_start is None:
                    self.first_start, self.first_timeout = now, timeout
                self.last_timeout = timeout
            else:
                now = self._ns()
                if self.pending is None:
                    self.status = "unavailable_unpaired_return"
                    return
                self.last_end = now
                if now is not None and now >= self.pending:
                    total = self.select_total_ns + now - self.pending
                    self.select_total_ns = min((1 << 64) - 1, total)
                    self.count_saturated |= total >= (1 << 64)
                else:
                    self.status = "unavailable_clock"
                self.pending = None
                if type(arg) is list:
                    self.select_returns = min(8192, self.select_returns + 1)
                    self.last_ready_count = min((1 << 31) - 1, len(arg))
                    self.count_saturated |= len(arg) >= (1 << 31)
                else:
                    self.select_unwinds_or_unknown = min(8192, self.select_unwinds_or_unknown + 1)
                    self.last_ready_count = None
                stdout = comm.f_locals.get("stdout")
                self.last_stdout_chunks = (min((1 << 31) - 1, len(stdout))
                                           if type(stdout) is list else None)
        except Exception:
            self.status = "unavailable_callback"
        # No frame, selector, output buffer or process object is retained.

    def finish(self):
        try:
            if self.resource is not None:
                self.cpu_after = self._cpu()
                self.cpu_status = "before_after_observed"
                if any(float(self.cpu_after[scope][field]) < float(self.cpu_before[scope][field])
                       for scope in ("self", "waited_children")
                       for field in ("user_seconds", "system_seconds")):
                    self.cpu_status = "unavailable_nonmonotonic_delta"
        except Exception:
            self.cpu_status = "unavailable_finish"

    def emit_timeout(self, parent_status, callbacks_processed):
        try:
            record = {
                "event": "current_unit_git_context_wait_observation",
                "status": self.status,
                "parent_phase_status": parent_status,
                "shared_callback_limit": 8192,
                "shared_callbacks_processed": callbacks_processed,
                "select_calls": self.select_calls,
                "select_list_returns": self.select_returns,
                "select_unwinds_or_unknown": self.select_unwinds_or_unknown,
                "first_start_monotonic_ns": str(self.first_start) if self.first_start is not None else None,
                "last_end_monotonic_ns": str(self.last_end) if self.last_end is not None else None,
                "observed_select_total_ns": str(self.select_total_ns),
                "pending_select_at_finish": self.pending is not None,
                "first_requested_timeout_seconds": self.first_timeout,
                "last_requested_timeout_seconds": self.last_timeout,
                "last_ready_count": self.last_ready_count,
                "last_stdout_chunk_count": self.last_stdout_chunks,
                "count_saturated": self.count_saturated,
                "cpu_status": self.cpu_status,
                "cpu_before": self.cpu_before,
                "cpu_after": self.cpu_after,
                "cpu_scope": "self_and_all_terminated_waited_children_not_pid_specific",
                "record_limit_bytes": 2048,
            }
            line = json.dumps(record, sort_keys=True, separators=(",", ":"))
            size = len(line.encode("utf-8")) + 1
            if size > 2048:
                line = json.dumps({"event": "current_unit_git_context_wait_observation",
                                   "status": "omitted_record_byte_limit",
                                   "observed_record_bytes": size,
                                   "record_limit_bytes": 2048},
                                  sort_keys=True, separators=(",", ":"))
            print(line, file=sys.stderr)
        except Exception:
            pass


class _GitContextPhaseObservation:
    """Best-effort Python phase facts; never a replacement process runner."""

    def __init__(self, arguments, repository):
        self.arguments = arguments
        self.repository = repository
        self.callback = self._profile
        self.codes = {}
        self.owner_identity = None
        self.active = False
        self.install_attempted = False
        self.status = "not_started"
        self.restore_status = "not_installed"
        self.callbacks_processed = 0
        self.inactive_callback_observed = False
        self.phase_events_seen = 0
        self.prefix = []
        self.tail = []
        self.begin = self._clock()
        self.end = None
        self.wait_observer = None

    @staticmethod
    def _clock():
        try:
            value = time.monotonic_ns()
            return str(value) if type(value) is int and 0 <= value < (1 << 64) else None
        except Exception:
            return None

    def start(self):
        try:
            if sys.getprofile() is not None:
                self.status = "unavailable_existing_profile"
                return
            code_type = type(_GitContextPhaseObservation._profile.__code__)
            for name in ("__init__", "communicate", "kill", "wait", "__exit__"):
                code = getattr(getattr(subprocess.Popen, name), "__code__", None)
                if type(code) is not code_type or code in self.codes:
                    self.status = "unavailable_method_code"
                    self.codes.clear()
                    return
                self.codes[code] = name
            if (type(self.arguments) is list
                    and self.arguments == _GitContextWaitObservation.DIFF):
                try:
                    self.wait_observer = _GitContextWaitObservation()
                except Exception:
                    pass
            self.status = "collecting"
            self.active = True
            self.install_attempted = True
            sys.setprofile(self.callback)
            if sys.getprofile() is not self.callback:
                self.active = False
                self.status = "unavailable_install_readback"
        except Exception:
            self.active = False
            self.status = "unavailable_setup"

    def _remove_own_profile(self):
        # Never replace a previously installed or independently changed hook.
        self.active = False
        if not self.install_attempted:
            return
        try:
            current = sys.getprofile()
            if current is self.callback:
                sys.setprofile(None)
                self.restore_status = ("restored_none" if sys.getprofile() is None
                                       else "removal_readback_changed")
            elif current is None:
                self.restore_status = "already_none"
            else:
                self.restore_status = "foreign_profile_preserved"
        except Exception:
            # The callback remains a no-op if removal is refused. We must not
            # claim the hook was removed or mask the original command failure.
            self.restore_status = "removal_failed"

    def _profile(self, frame, event, arg):
        if not self.active:
            self.inactive_callback_observed = True
            return
        try:
            self.callbacks_processed += 1
            if self.callbacks_processed >= 8192:
                self.status = "callback_budget_exhausted"
                self._remove_own_profile()
                return
            if event not in ("call", "return"):
                return
            if self.wait_observer is not None:
                self.wait_observer.observe(frame, event, arg, self.owner_identity)
            method = self.codes.get(frame.f_code)
            if method is None:
                return
            local = frame.f_locals
            process = local.get("self")
            if method == "__init__" and event == "call":
                if local.get("args") is not self.arguments or local.get("cwd") is not self.repository:
                    return
                identity = id(process)
                if self.owner_identity is not None and self.owner_identity != identity:
                    self.status = "unavailable_multiple_matching_instances"
                    self._remove_own_profile()
                    return
                self.owner_identity = identity
            if self.owner_identity is None or id(process) != self.owner_identity:
                return
            attributes = object.__getattribute__(process, "__dict__")
            pid = attributes.get("pid")
            returncode = attributes.get("returncode")
            self.phase_events_seen += 1
            phase = {"__init__": "constructor", "__exit__": "context_exit"}.get(method, method)
            row = {
                "sequence": self.phase_events_seen,
                "phase": phase + ("_call" if event == "call" else "_return_or_unwind"),
                "monotonic_nanoseconds": self._clock(),
                "observed_pid": pid if type(pid) is int and 0 < pid < (1 << 63) else None,
                "observed_returncode": (returncode if type(returncode) is int
                                        and -(1 << 63) < returncode < (1 << 63) else None),
            }
            if len(self.prefix) < 8:
                self.prefix.append(row)
            else:
                self.tail.append(row)
                if len(self.tail) > 8:
                    del self.tail[0]
        except Exception:
            self.status = "unavailable_callback"
            self._remove_own_profile()

    def finish(self):
        try:
            self._remove_own_profile()
        finally:
            self.end = self._clock()
            if self.status == "collecting":
                self.status = "observed"
            try:
                if self.wait_observer is not None:
                    self.wait_observer.finish()
            except Exception:
                pass

    def emit_timeout(self):
        # This is called only after the original timeout records. No child
        # payload, argv/env, frame, executable inference or live PID query.
        try:
            rows = self.prefix + self.tail
            record = {
                "event": "current_unit_git_context_phase_observation",
                "status": self.status,
                "wrapper_begin_monotonic_nanoseconds": self.begin,
                "wrapper_end_monotonic_nanoseconds": self.end,
                "callbacks_processed": self.callbacks_processed,
                "callback_limit": 8192,
                "inactive_callback_observed": self.inactive_callback_observed,
                "phase_events_seen": self.phase_events_seen,
                "phase_rows": rows,
                "phase_row_limit": 16,
                "dropped_phase_rows": max(0, self.phase_events_seen - len(rows)),
                "restore_status": self.restore_status,
                "actual_child_executable": None,
                "record_limit_bytes": 8192,
            }
            line = json.dumps(record, sort_keys=True, separators=(",", ":"))
            size = len(line.encode("utf-8")) + 1
            if size > 8192:
                line = json.dumps({
                    "event": "current_unit_git_context_phase_observation",
                    "status": "omitted_record_byte_limit",
                    "observed_record_bytes": size,
                    "record_limit_bytes": 8192,
                }, sort_keys=True, separators=(",", ":"))
            print(line, file=sys.stderr)
        except Exception:
            pass
        try:
            if self.wait_observer is not None:
                self.wait_observer.emit_timeout(self.status, self.callbacks_processed)
        except Exception:
            pass


def build_context(repository, products, log, configuration, selectors):
    repository = Path(repository).resolve(strict=True)
    products = Path(products).resolve()
    log = Path(log).resolve(strict=True)
    require(products.is_relative_to(repository / "build") and products.name == "Products"
            and products.parent.name == "Build",
            "Test products must be in this checkout's owned build directory")
    require(log.is_relative_to(repository) and not log.is_relative_to(products),
            "Test receipts must remain in this checkout outside Build/Products")
    identity = simulator_run_from_environment()
    run_id, attempt = identity["run_id"], identity["run_attempt"]

    def command(arguments):
        # Re-read actual Git state at every phase. Allow a bounded cold process
        # launch after simulator boot; never substitute cached/environment state.
        started = time.monotonic()
        status = "ERROR"
        timeout_error = None
        started_wall_ns = None
        try:
            started_wall_ns = time.time_ns()
        except Exception:
            pass
        phase_observer = None
        phase_requested = False
        try:
            phase_requested = (
                os.environ.get("HANLIN_GIT_CONTEXT_PHASE_OBSERVATION") == "1"
                and configuration == "Debug"
                and selectors == ("AI_HLYTests/RuntimeAutonomyV3Tests/"
                                  "stoppingTypeScriptCancelsItsActualWorkerAndPreservesTheReceipt()"))
            if phase_requested:
                phase_observer = _GitContextPhaseObservation(arguments, repository)
                phase_observer.start()
        except Exception:
            pass
        try:
            value = subprocess.check_output(
                arguments, cwd=repository, timeout=GIT_CONTEXT_TIMEOUT_SECONDS)
            status = "PASS"
            return value
        except subprocess.TimeoutExpired as error:
            status = "TIMEOUT"
            timeout_error = error
            raise
        except subprocess.CalledProcessError:
            status = "FAIL"
            raise
        finally:
            try:
                if phase_observer is not None:
                    phase_observer.finish()
            except Exception:
                pass
            print(json.dumps({
                "event": "current_unit_git_context",
                "command": arguments,
                "timeout_seconds": GIT_CONTEXT_TIMEOUT_SECONDS,
                "elapsed_seconds": round(time.monotonic() - started, 6),
                "status": status,
            }), file=sys.stderr)
            if timeout_error is not None:
                # Observe only the original exception after the original event.
                # Missing output is distinct from captured empty bytes. The
                # requested child name is not a proven launched executable.
                try:
                    streams = {}
                    for name, value in (("output", timeout_error.output),
                                        ("stderr", timeout_error.stderr)):
                        if value is None:
                            streams[name] = {"availability": "unavailable", "bytes": None}
                        elif type(value) is bytes:
                            length = len(value)
                            if length <= 131072:
                                streams[name] = {
                                    "availability": "captured", "bytes": length,
                                    "hash_coverage": "full",
                                    "sha256": hashlib.sha256(value).hexdigest(),
                                }
                            else:
                                streams[name] = {
                                    "availability": "captured", "bytes": length,
                                    "hash_coverage": "bounded_edges", "sha256": None,
                                    "segments": [
                                        {"offset": 0, "bytes": 65536,
                                         "sha256": hashlib.sha256(value[:65536]).hexdigest()},
                                        {"offset": length - 65536, "bytes": 65536,
                                         "sha256": hashlib.sha256(value[-65536:]).hexdigest()},
                                    ],
                                }
                        else:
                            streams[name] = {
                                "availability": "unsupported_type", "bytes": None,
                                "type": type(value).__name__,
                            }
                    diagnostic = {
                        "event": "current_unit_git_context_timeout_observation",
                        "status": "observed",
                        "command": arguments,
                        "cwd": str(repository),
                        "timeout_seconds": GIT_CONTEXT_TIMEOUT_SECONDS,
                        "exception_timeout_seconds": timeout_error.timeout,
                        "wrapper_pid": os.getpid(), "wrapper_ppid": os.getppid(),
                        "python_executable": sys.executable,
                        "python_version": sys.version,
                        "python_implementation": sys.implementation.name,
                        "requested_child_executable": arguments[0],
                        "actual_child_executable": None, "child_pid": None,
                        "child_creation_kill_reap_timing": "unavailable",
                        "wrapper_started_monotonic_seconds": started,
                        "wrapper_started_unix_nanoseconds": started_wall_ns,
                        "observation_monotonic_seconds": time.monotonic(),
                        "observation_unix_nanoseconds": time.time_ns(),
                        "stderr_capture_mode": "inherited_by_original_command",
                        "streams": streams,
                        "record_limit_bytes": 8192,
                    }
                    record = json.dumps(diagnostic, sort_keys=True, separators=(",", ":"))
                    record_bytes = len(record.encode("utf-8")) + 1
                    if record_bytes > 8192:
                        record = json.dumps({
                            "event": "current_unit_git_context_timeout_observation",
                            "status": "omitted_record_byte_limit",
                            "record_limit_bytes": 8192,
                            "observed_record_bytes": record_bytes,
                        }, sort_keys=True, separators=(",", ":"))
                    print(record, file=sys.stderr)
                except Exception:
                    # No diagnostic failure may replace the original timeout.
                    pass
                if phase_requested:
                    try:
                        if phase_observer is not None:
                            phase_observer.emit_timeout()
                        else:
                            print(json.dumps({
                                "event": "current_unit_git_context_phase_observation",
                                "status": "unavailable_setup",
                                "record_limit_bytes": 8192,
                            }, sort_keys=True, separators=(",", ":")), file=sys.stderr)
                    except Exception:
                        pass

    head = command(["git", "rev-parse", "HEAD"]).decode().strip()
    source_variable = ("HANLIN_LOCAL_SOURCE_SHA" if identity["run_provider"] == "local-mac"
                       else "GITHUB_SHA")
    require(head == os.environ.get(source_variable), "Checkout differs from this run's source SHA")
    diff = command(["git", "diff", "--binary", "--no-ext-diff", "--no-textconv", "HEAD", "--", "."])
    provenance_path = log / "06-diagnostics-build-provenance.json"
    provenance = json.loads(provenance_path.read_bytes())
    require(provenance.get("sourceCommit") == head, "Build provenance belongs to a different source")
    require(type(provenance.get("trackedWorkspaceModified")) is bool,
            "Build provenance lacks its tracked-tree qualification")
    require(configuration in ("Debug", "Release"), "Unsupported original app configuration")
    return {
        "run_provider": identity["run_provider"],
        "run_id": run_id, "run_attempt": attempt, "source_sha": head,
        "configuration": configuration, "selectors": selected_identifiers(selectors),
        "products_root": str(products),
        **current_xcode_identity(repository),
        "tracked_diff_sha256": hashlib.sha256(diff).hexdigest(),
        "tracked_workspace_modified": bool(diff),
        "diagnostics_provenance_sha256": sha256(provenance_path),
        "diagnostics_tracked_workspace_modified": provenance["trackedWorkspaceModified"],
    }


def prepare(products, log, context):
    products, log = Path(products), Path(log)
    products.mkdir(parents=True, exist_ok=True)
    require(not (log / RECEIPT).exists(), "A current-build receipt already exists; do not reuse it")
    candidates = descriptors(products)
    archive = log / "prior-unit-xctestrun"
    require(not archive.exists(), "Prior-descriptor archive already exists")
    prior = [{"name": path.name, "sha256": sha256(path)} for path in candidates]
    receipt = {"schema_version": 1, "status": "PREPARING", "context": context,
               "prior_descriptors": prior,
               "qualification": "Current build-for-testing may reuse validated compiler products; no fresh-compilation claim."}
    write_json(log / RECEIPT, receipt)
    archive.mkdir(parents=True)
    for path in candidates:
        path.rename(archive / path.name)
    require(not descriptors(products), "A prior descriptor survived preparation")
    receipt["status"] = "PREPARED"
    write_json(log / RECEIPT, receipt)
    return receipt


def read_receipt(log, context, status):
    value = json.loads((Path(log) / RECEIPT).read_bytes())
    require(value.get("schema_version") == 1 and value.get("status") == status,
            "Current-build receipt is missing or is in the wrong phase")
    require(value.get("context") == context,
            "Source, selector, run, toolchain or tracked build inputs changed")
    return value


def original_unit_target(document):
    require(isinstance(document, dict), "Malformed .xctestrun document")
    metadata = document.get("__xctestrun_metadata__", {})
    require(isinstance(metadata, dict), "Malformed .xctestrun metadata")
    version = metadata.get("FormatVersion", 1)
    require(type(version) is int and version in (1, 2), "Unsupported .xctestrun format version")
    if version == 1:
        require("TestConfigurations" not in document, "Conflicting .xctestrun format declarations")
        values = [document[TARGET]] if TARGET in document else []
    else:
        configurations = document.get("TestConfigurations")
        require(isinstance(configurations, list), "Missing .xctestrun test configurations")
        values = []
        for configuration in configurations:
            require(isinstance(configuration, dict), "Malformed test configuration")
            enabled = configuration.get("IsEnabled", True)
            require(type(enabled) is bool, "Malformed configuration enablement")
            if not enabled:
                continue
            targets = configuration.get("TestTargets")
            require(isinstance(targets, list) and all(isinstance(t, dict) for t in targets),
                    "Malformed .xctestrun test targets")
            values.extend(t for t in targets if t.get("BlueprintName") == TARGET)
    require(len(values) == 1 and isinstance(values[0], dict),
            "The original unit target is absent or ambiguous")
    target = values[0]
    require(target.get("BlueprintName", TARGET) == TARGET
            and target.get("IsEnabled", True) is True
            and target.get("IsUITestBundle", False) is False,
            "The manifest does not select the original app-hosted unit target")
    require(target.get("TestHostBundleIdentifier") == HOST_ID, "Wrong original test-host identity")
    return version, target


def product_path(value, products, host=None):
    require(isinstance(value, str) and value, "Missing original test product path")
    value = value.replace("__TESTROOT__", str(products))
    if host is not None:
        value = value.replace("__TESTHOST__", str(host))
    require(not re.search(r"__[A-Z_]+__", value), "Unresolved test product path placeholder")
    candidate = Path(value)
    require(candidate.is_absolute(), "Relative test product path is unsupported")
    return contained(candidate, products, kind="directory")


def bundle_files(bundle, bundle_id, products):
    info_path = contained(bundle / "Info.plist", products, kind="file")
    require(info_path.stat().st_size < 1024 * 1024, "Unexpectedly large test product Info.plist")
    info = plistlib.loads(info_path.read_bytes())
    require(isinstance(info, dict) and info.get("CFBundleIdentifier") == bundle_id,
            "Built product bundle identity differs from the original target")
    name = info.get("CFBundleExecutable")
    require(isinstance(name, str) and name and "/" not in name and "\\" not in name
            and name not in (".", ".."), "Invalid original product executable")
    binary = contained(bundle / name, products, kind="file")
    paths = [info_path, binary]
    # Debug executables can be launch stubs; bind the actual adjacent app code too.
    debug_library = bundle / (name + ".debug.dylib")
    if debug_library.exists() or debug_library.is_symlink():
        paths.append(contained(debug_library, products, kind="file"))
    return [{"path": str(path.relative_to(products)), "bytes": path.stat().st_size,
             "sha256": sha256(path)} for path in paths]


def inspect_manifest(products, configuration):
    products = Path(products).resolve(strict=True)
    candidates = descriptors(products)
    require(len(candidates) == 1, "Expected exactly one current generated .xctestrun descriptor")
    manifest = candidates[0]
    require(manifest.stat().st_size < 8 * 1024 * 1024, "Unexpectedly large .xctestrun descriptor")
    version, target = original_unit_target(plistlib.loads(manifest.read_bytes()))
    host = product_path(target.get("TestHostPath"), products)
    expected_host = contained(products / (configuration + "-iphonesimulator") / HOST_NAME,
                              products, kind="directory")
    require(host == expected_host, "Wrong original app host or build configuration")
    test_bundle = product_path(target.get("TestBundlePath"), products, host)
    require(test_bundle.name == TARGET + ".xctest"
            and test_bundle in (host / "PlugIns" / (TARGET + ".xctest"),
                                expected_host.parent / (TARGET + ".xctest")),
            "Wrong original unit-test bundle location")
    files = bundle_files(host, HOST_ID, products) + bundle_files(test_bundle, TEST_ID, products)
    return {
        "manifest": manifest.name, "manifest_sha256": sha256(manifest), "format_version": version,
        "host_path": str(host.relative_to(products)),
        "test_bundle_path": str(test_bundle.relative_to(products)),
        "files": sorted(files, key=lambda item: item["path"]),
    }


def seal(products, log, context):
    products, log = Path(products), Path(log)
    receipt = read_receipt(log, context, "PREPARED")
    build_log = log / "06-xcodebuild-simulator.log"
    # The preceding workflow step must also exit successfully under pipefail.
    # A marker binds the archived command/result; it is not the success authority.
    with build_log.open("r", encoding="utf-8", errors="replace") as stream:
        first_lines = "".join(stream.readline() for _ in range(20))
        successful = "** TEST BUILD SUCCEEDED **" in first_lines or any(
            "** TEST BUILD SUCCEEDED **" in line for line in stream)
    require("build-for-testing" in first_lines and successful,
            "The current workflow has no successful build-for-testing record")
    # Retain actual generated bytes before interpreting a native format. If a
    # future Xcode format/path or multiple manifests are rejected, the failure
    # artifact must still contain the evidence needed to diagnose that gate.
    evidence = log / "06-generated-unit-manifests"
    evidence.mkdir(exist_ok=True)
    generated = []
    for candidate in descriptors(products):
        require(candidate.stat().st_size < 8 * 1024 * 1024,
                "Unexpectedly large .xctestrun descriptor")
        retained = evidence / candidate.name
        shutil.copyfile(candidate, retained)
        digest = sha256(candidate)
        require(sha256(retained) == digest, "Manifest evidence copy differs")
        generated.append({"name": candidate.name, "bytes": candidate.stat().st_size,
                          "sha256": digest})
    write_json(log / "06-generated-unit-manifests.json", generated)
    observed = inspect_manifest(products, context["configuration"])
    # Compatibility evidence name only; execution keeps the original __TESTROOT__.
    shutil.copyfile(evidence / observed["manifest"], log / "06-generated-unit.xctestrun")
    receipt.update(status="SEALED", products=observed, build_log_sha256=sha256(build_log))
    write_json(log / RECEIPT, receipt)
    return receipt


def admit(products, log, context, simulator):
    products, log = Path(products), Path(log)
    receipt = read_receipt(log, context, "SEALED")
    require(inspect_manifest(products, context["configuration"]) == receipt.get("products"),
            "Generated manifest or original test products changed after the successful build")
    owner = verify_owned_simulator(log, context["run_id"], context["run_attempt"],
                                   run_provider=context.get("run_provider", "github"))
    require(owner["simulator"] == simulator.upper(), "Test destination differs from this job's owned device")
    write_json(log / ADMISSION, {
        "schema_version": 1, "status": "ADMITTED_NOT_EXECUTED", "context": context,
        "build_receipt_sha256": sha256(log / RECEIPT), "products": receipt["products"],
        "ownership": owner, "qualification": receipt["qualification"],
    })
    return str((products / receipt["products"]["manifest"]).resolve(strict=True))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "seal", "admit"))
    parser.add_argument("--repository", type=Path, required=True)
    parser.add_argument("--derived-data", type=Path, required=True)
    parser.add_argument("--log-dir", type=Path, required=True)
    parser.add_argument("--configuration", required=True)
    parser.add_argument("--selectors", required=True)
    parser.add_argument("--simulator-udid")
    args = parser.parse_args()
    products = (args.derived_data / "Build" / "Products").resolve()
    log = args.log_dir.resolve()
    try:
        context = build_context(args.repository, products, log, args.configuration, args.selectors)
        if args.action == "admit":
            require(args.simulator_udid is not None, "An owned simulator is required for admission")
            print(admit(products, log, context, args.simulator_udid))
        else:
            result = (prepare if args.action == "prepare" else seal)(products, log, context)
            print(json.dumps({"status": result["status"], "receipt": str(log / RECEIPT)}))
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError,
            plistlib.InvalidFileException) as error:
        print("Current unit-test product admission failed: " + str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
