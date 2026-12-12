#!/usr/bin/env python3
"""Observe one original native run without controlling its native workload.

Only this observer's direct metadata children may be started or reaped here.
The original runner retains authority over native processes and devices.

This is an explicit sampled RSS or physical-footprint ceiling, not a kernel
memory limit or a native test verdict.
The original runner must consume RESOURCE-ABORT.json (or an unexpected observer
exit) and perform its existing owned-process/device cleanup. All writes stay in
the caller's new evidence directory. Python 3.9+, macOS command adapters.
"""

# Only the exact existing snapshot CLI skips parent-only command/report imports.
# This earliest marker follows only the small interpreter/core OS imports. It
# cannot prove when exec began; missing best-effort output proves no API cause.
import os
import sys
import time
import stat

_CHILD_STAGE_PREFIX = "NOTEBOOK_NATIVE59_CHILD_STAGE "
_CHILD_STAGE_NAMES = ("python-entry", "imports-ready", "collector-entry")
_CHILD_STAGE_MEMORY = []
_CHILD_STAGE_COUNTS = dict(attempted=0, dropped=0)
_IS_PUBLIC_SNAPSHOT_CHILD = (__name__ == "__main__" and len(sys.argv) == 3
                             and sys.argv[1] == "--public-libproc-snapshot")


def emit_child_stage(stage):
    if stage not in _CHILD_STAGE_NAMES:
        raise ValueError("invalid child startup stage")
    item = dict(stage=stage, pid=os.getpid(), monotonic=time.monotonic())
    _CHILD_STAGE_MEMORY.append(item)
    del _CHILD_STAGE_MEMORY[:-3]
    _CHILD_STAGE_COUNTS["attempted"] += 1
    # Fixed enum/numeric JSON only. Do not import json/argparse/hashlib merely
    # to announce that child Python code has started.
    wire = ('%s{"stage":"%s","pid":%d,"monotonic":%r}\n' %
            (_CHILD_STAGE_PREFIX, stage, item["pid"], item["monotonic"])).encode("ascii")
    try:
        fd = sys.stderr.fileno()
        if not stat.S_ISFIFO(os.fstat(fd).st_mode) or len(wire) > 512:
            _CHILD_STAGE_COUNTS["dropped"] += 1
            return
        os.set_blocking(fd, False)
        if os.write(fd, wire) != len(wire):
            _CHILD_STAGE_COUNTS["dropped"] += 1
    except (OSError, ValueError, TypeError, OverflowError, AttributeError):
        _CHILD_STAGE_COUNTS["dropped"] += 1


if _IS_PUBLIC_SNAPSHOT_CHILD:
    emit_child_stage("python-entry")
else:
    import argparse
    import hashlib
    import tempfile
    import uuid

from collections import deque
import math
import datetime as dt
import json
from pathlib import Path
import re
import shlex
import subprocess

GIB = 1024 ** 3
_WARM_SNAPSHOT_WORKER = None


class ObservationError(RuntimeError):
    pass


class SnapshotChildTimeout(ObservationError):
    """Only the parent full-snapshot child's actual 3s TimeoutExpired is retryable."""


class MetadataTransition(ObservationError):
    """A bounded retry covers the original runner's non-atomic metadata write."""


class ProcessDisappeared(MetadataTransition):
    """Only an exact public proc_pidinfo zero/ESRCH result has this type."""

    def __init__(self, pid, flavor):
        self.pid, self.flavor = pid, flavor
        super().__init__("process disappeared during public metadata sample: %s flavor=%s" % (pid, flavor))


def utc():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def atomic_json(path, value):
    path = Path(path)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                     prefix=".resource-", delete=False) as handle:
        temporary = Path(handle.name)
        json.dump(value, handle, sort_keys=True)
        handle.write("\n")
        handle.flush()
        os.fsync(handle.fileno())
    os.replace(temporary, path)


# Only the public snapshot child emits these bounded, metadata-only records.
API_TRACE_PREFIX = "NOTEBOOK_NATIVE59_API_TRACE "
API_TRACE_LIMIT = 32
API_TRACE_IDENTITIES = {
    "libproc_init": (), "proc_listallpids": (),
    "proc_pidinfo": ("pid", "flavor"), "owned_detail_pidinfo_rusage": ("pid",),
    "sysctl_procargs2": ("pid",), "terminal_ps": ("pid",),
    "terminal_libproc": ("pid",),
    "terminal_sysctl": ("pid",),
    "retained_terminal_graph": ("pid",),
}
_API_TRACE_TAIL = deque(maxlen=API_TRACE_LIMIT)
_API_TRACE_TRANSPORT = dict(initialized=False, fd=None, attempted=0, dropped=0,
                            wireMinimumIntervalSeconds=0, lastWireMonotonic=None,
                            rateLimited=0)


def sanitized_api_trace(records):
    tail = deque(maxlen=API_TRACE_LIMIT)
    if not isinstance(records, (list, tuple, deque)):
        return []
    for item in records:
        if (not isinstance(item, dict) or type(item.get("api")) is not str
                or item["api"] not in API_TRACE_IDENTITIES):
            continue
        identities = API_TRACE_IDENTITIES[item["api"]]
        if set(item) != {"api", "stage", "monotonic"} | set(identities):
            continue
        if item["stage"] not in ("begin", "end", "error"):
            continue
        moment = item["monotonic"]
        if type(moment) not in (int, float) or moment < 0:
            continue
        try:
            if not math.isfinite(moment):
                continue
        except OverflowError:
            continue
        if "pid" in identities and (type(item["pid"]) is not int or item["pid"] <= 0):
            continue
        if "flavor" in identities and (type(item["flavor"]) is not int or item["flavor"] not in (2, 3, 13)):
            continue
        tail.append(dict(item))
    return list(tail)


def reset_api_trace(*, wire_interval_seconds=0):
    if type(wire_interval_seconds) not in (int, float) or wire_interval_seconds not in (0, 0.05):
        raise ObservationError("invalid optional API trace wire interval")
    _API_TRACE_TAIL.clear()
    _API_TRACE_TRANSPORT.update(
        initialized=False, fd=None, attempted=0, dropped=0,
        wireMinimumIntervalSeconds=wire_interval_seconds,
        lastWireMonotonic=None, rateLimited=0)


def api_trace_transport_status(counts=None):
    # A timeout can interrupt the child before counters reach stdout. Stderr is
    # always best effort: its last captured record cannot identify the last API.
    result = dict(mode="best-effort-nonblocking-pipe", maximumRecordBytes=512,
                  stderrMayHaveGaps=True, lastCapturedRecordProvesLastAPICall=False,
                  attempted=None, dropped=None)
    if isinstance(counts, dict):
        attempted, dropped = counts.get("attempted"), counts.get("dropped")
        if (type(attempted) is int and type(dropped) is int
                and 0 <= dropped <= attempted):
            result.update(attempted=attempted, dropped=dropped)
            limited = counts.get("rateLimited")
            interval = counts.get("wireMinimumIntervalSeconds")
            if (type(limited) is int and 0 <= limited <= dropped
                    and type(interval) in (int, float) and interval in (0, 0.05)):
                result.update(rateLimited=limited,
                              wireMinimumIntervalSeconds=interval,
                              samplingAppliesOnlyToWire=True,
                              originalErrorRecordsForced=True)
    return result


def emit_api_trace(api, stage, **identity):
    item = dict(api=api, stage=stage, monotonic=time.monotonic(), **identity)
    checked = sanitized_api_trace([item])
    if not checked:
        raise ObservationError("invalid public API diagnostic record")
    _API_TRACE_TAIL.append(checked[0])
    transport = _API_TRACE_TRANSPORT
    transport["attempted"] += 1
    # Keep every original memory-tail record. Only optional pipe transport is
    # sampled in the warm worker; original error records are always attempted.
    interval = transport["wireMinimumIntervalSeconds"]
    previous = transport["lastWireMonotonic"]
    if (interval and stage != "error" and previous is not None
            and item["monotonic"] - previous < interval):
        transport["dropped"] += 1
        transport["rateLimited"] += 1
        return
    transport["lastWireMonotonic"] = item["monotonic"]
    try:
        if not transport["initialized"]:
            transport["initialized"] = True
            fd = sys.stderr.fileno()
            # Native command(capture_output=True) supplies a pipe. A regular
            # file/unsupported stream is not a nonblocking diagnostic fallback.
            if stat.S_ISFIFO(os.fstat(fd).st_mode):
                os.set_blocking(fd, False)
                transport["fd"] = fd
        wire = (API_TRACE_PREFIX + json.dumps(checked[0], sort_keys=True) + "\n").encode("utf-8")
        # POSIX PIPE_BUF is at least 512. One nonblocking write is atomic or
        # refused; never retry, flush, wait, or let transport mask an API error.
        if transport["fd"] is None or len(wire) > 512:
            transport["dropped"] += 1
        elif os.write(transport["fd"], wire) != len(wire):
            transport["dropped"] += 1
    except (OSError, ValueError, TypeError, OverflowError, AttributeError):
        transport["dropped"] += 1


def api_trace_from_stderr(raw):
    if isinstance(raw, bytes):
        raw = raw[-262144:].decode("utf-8", "replace")
    if not isinstance(raw, str):
        return []
    records = []
    # Bound parsing as well as retained output; never copy arbitrary stderr.
    for line in raw[-262144:].splitlines():
        if not line.startswith(API_TRACE_PREFIX) or len(line) > 512:
            continue
        try:
            records.append(json.loads(line[len(API_TRACE_PREFIX):]))
        except (ValueError, TypeError):
            continue
    return sanitized_api_trace(records)


def api_trace_from_error(error, *, first_snapshot_timeout=False):
    seen = set()
    for _ in range(8):
        if error is None or id(error) in seen:
            break
        seen.add(id(error))
        attribute = ("first_snapshot_timeout_api_trace_tail" if first_snapshot_timeout
                     else "public_api_trace_tail")
        trace = sanitized_api_trace(getattr(error, attribute, []))
        if not first_snapshot_timeout and not trace and isinstance(error, subprocess.TimeoutExpired):
            trace = api_trace_from_stderr(error.stderr)
        if trace:
            return trace
        # The unchanged insufficient-retry-budget raise retains __context__.
        error = error.__cause__ or error.__context__
    return []



def sanitized_child_stages(records):
    if not isinstance(records, (list, tuple)):
        return []
    result = []
    for item in records:
        if not isinstance(item, dict) or set(item) != {"stage", "pid", "monotonic"}:
            continue
        if item["stage"] not in _CHILD_STAGE_NAMES or type(item["pid"]) is not int or item["pid"] <= 0:
            continue
        moment = item["monotonic"]
        if type(moment) not in (int, float) or moment < 0:
            continue
        try:
            if not math.isfinite(moment):
                continue
        except OverflowError:
            continue
        result.append(dict(item))
    return result[-3:]


def child_stages_from_stderr(raw):
    if isinstance(raw, bytes):
        raw = raw[:8192].decode("utf-8", "replace")
    if not isinstance(raw, str):
        return []
    # These are startup markers, before the potentially large global API trace.
    # Keep its bounded head; a tail-only scan would discard all three markers.
    records = []
    for line in raw[:8192].splitlines():
        if not line.startswith(_CHILD_STAGE_PREFIX) or len(line) > 512:
            continue
        try:
            records.append(json.loads(line[len(_CHILD_STAGE_PREFIX):]))
        except (ValueError, TypeError):
            continue
    return sanitized_child_stages(records)


def child_stages_from_error(error, *, first_snapshot_timeout=False):
    seen = set()
    for _ in range(8):
        if error is None or id(error) in seen:
            break
        seen.add(id(error))
        attribute = ("first_snapshot_timeout_child_stages" if first_snapshot_timeout
                     else "public_child_stages")
        trace = sanitized_child_stages(getattr(error, attribute, []))
        if not first_snapshot_timeout and not trace and isinstance(error, subprocess.TimeoutExpired):
            trace = child_stages_from_stderr(error.stderr)
        if trace:
            return trace
        error = error.__cause__ or error.__context__
    return []


def api_trace_transport_from_error(error, *, attribute="public_api_trace_transport"):
    seen = set()
    for _ in range(8):
        if error is None or id(error) in seen:
            break
        seen.add(id(error))
        counts = getattr(error, attribute, None)
        if counts is not None:
            return api_trace_transport_status(counts)
        error = error.__cause__ or error.__context__
    return api_trace_transport_status()


def sanitized_parent_request_diagnostics(value):
    if not isinstance(value, dict):
        return {}
    stage_names = {"prior_drain", "worker_start", "send", "receive", "validate", "cleanup"}
    budget = value.get("requestDeadlineSeconds")
    capped = value.get("absoluteDeadlineCap", False)
    if capped is True:
        if (type(value.get("requestProfileSeconds")) is not int
                or value["requestProfileSeconds"] != 5
                or type(budget) not in (int, float) or not 0 <= budget <= 5):
            return {}
    elif ("absoluteDeadlineCap" in value or "requestProfileSeconds" in value
          or type(budget) is not int or budget not in (3, 5)):
        return {}
    if (value.get("schema") != 1
            or value.get("failureStage") not in stage_names
            or value.get("custody") not in {"CLOSED", "UNCLOSED"}
            or value.get("outcome") not in {"DEADLINE", "ERROR"}
            or type(value.get("diagnosticCaptureMayBeIncomplete")) is not bool):
        return {}
    result = {key: value[key] for key in
              ("schema", "requestDeadlineSeconds", "failureStage", "custody",
               "outcome", "diagnosticCaptureMayBeIncomplete")}
    if capped:
        result.update(absoluteDeadlineCap=True, requestProfileSeconds=5)
    for key in ("requestStartedEpoch", "requestSequence", "failureAfterSeconds",
                "requestElapsedSeconds", "diagnosticDrainSeconds",
                "diagnosticReadCalls", "diagnosticDeadlineExits"):
        number = value.get(key)
        if (type(number) not in (int, float) or not 0 <= number < float("inf")):
            return {}
        result[key] = number
    if "workerPID" in value:
        if type(value["workerPID"]) is not int or value["workerPID"] <= 1:
            return {}
        result["workerPID"] = value["workerPID"]
    if "receiveFacts" in value:
        facts = value["receiveFacts"]
        if not isinstance(facts, dict):
            return {}
        clean = {}
        for key in ("responseBytesReceived", "socketReadCalls", "selectorCalls",
                    "selectorWaitSeconds", "jsonDecodeSeconds"):
            number = facts.get(key)
            if type(number) not in (int, float) or not 0 <= number < float("inf"):
                return {}
            clean[key] = number
        expected = facts.get("responseExpectedBytes")
        if expected is not None and (type(expected) is not int or not 0 < expected <= 16 * 1024 * 1024):
            return {}
        clean["responseExpectedBytes"] = expected
        for key in ("responseFullyReceived", "diagnosticReadBudgetExhausted"):
            if type(facts.get(key)) is not bool:
                return {}
            clean[key] = facts[key]
        result["receiveFacts"] = clean
    if "sendFacts" in value:
        facts = value["sendFacts"]
        if not isinstance(facts, dict):
            return {}
        clean = {}
        for key in ("payloadBytes", "frameBytes"):
            if type(facts.get(key)) is not int or not 0 <= facts[key] < 2 ** 63:
                return {}
            clean[key] = facts[key]
        for key in ("jsonEncodeSeconds", "socketSendSeconds"):
            number = facts.get(key)
            if type(number) not in (int, float) or not 0 <= number < float("inf"):
                return {}
            clean[key] = number
        for key in ("payloadEncoded", "sendAttempted", "sendCompleted"):
            if type(facts.get(key)) is not bool:
                return {}
            clean[key] = facts[key]
        result["sendFacts"] = clean
    stages = value.get("stages")
    if not isinstance(stages, list) or not 1 <= len(stages) <= 6:
        return {}
    result["stages"] = []
    for record in stages:
        if not isinstance(record, dict) or record.get("stage") not in stage_names:
            return {}
        clean = {"stage": record["stage"]}
        for key in ("startedSeconds", "elapsedSeconds"):
            number = record.get(key)
            if type(number) not in (int, float) or not 0 <= number < float("inf"):
                return {}
            clean[key] = number
        result["stages"].append(clean)
    return result


def parent_request_diagnostics_from_error(error, first_snapshot_timeout=False):
    attribute = ("first_snapshot_timeout_parent_request_diagnostics" if first_snapshot_timeout
                 else "parent_request_diagnostics")
    seen = set()
    for _ in range(8):
        if error is None or id(error) in seen:
            break
        seen.add(id(error))
        result = sanitized_parent_request_diagnostics(
            getattr(error, attribute, None))
        if result:
            return result
        error = error.__cause__ or error.__context__
    return {}


def command(argv, allow_empty_ps=False, full_snapshot=False):
    env = dict(os.environ, LC_ALL="C", LANG="C", TZ="UTC")
    try:
        result = subprocess.run(argv, capture_output=True, text=True,
                                timeout=3, env=env)
    except subprocess.TimeoutExpired as error:
        kind = SnapshotChildTimeout if full_snapshot else ObservationError
        raise kind("sampler command failed: %s: %s" % (argv[0], error)) from error
    except OSError as error:
        raise ObservationError("sampler command failed: %s: %s" % (argv[0], error)) from error
    if result.returncode != 0:
        if allow_empty_ps and result.returncode == 1 and not result.stdout.strip():
            return ""  # All explicitly queried processes exited naturally.
        failure = ObservationError("sampler command exit %s: %s: %s" %
                                   (result.returncode, argv[0], result.stderr[:500]))
        if full_snapshot:
            failure.public_api_trace_tail = api_trace_from_stderr(result.stderr)
        raise failure
    return result.stdout


def parse_processes(text):
    rows = {}
    for line in text.splitlines():
        if not line.strip():
            continue
        fields = line.strip().split(None, 4)
        if len(fields) != 5:
            raise ObservationError("malformed minimal process row")
        try:
            pid, parent, group, rss_kib = map(int, fields[:4])
        except ValueError:
            raise ObservationError("non-numeric process metadata")
        if pid <= 0 or parent < 0 or group < 0 or rss_kib < 0 or pid in rows:
            raise ObservationError("invalid or duplicate process metadata")
        rows[pid] = dict(pid=pid, ppid=parent, pgid=group,
                         rssBytes=rss_kib * 1024, comm=fields[4])
    if not rows:
        raise ObservationError("empty process census")
    return rows


class PublicLibproc:
    """Installed macOS SDK libproc.h/proc_info.h ABI; no process argument walk."""

    def __init__(self):
        import ctypes as C
        self.C = C

        class Short(C.Structure):
            _fields_ = ([(n, C.c_uint32) for n in ("pid", "ppid", "pgid", "status")]
                        + [("comm", C.c_char * 16)]
                        + [(n, C.c_uint32) for n in ("flags", "uid", "gid", "ruid", "rgid", "svuid", "svgid", "rfu")])

        class BSD(C.Structure):
            _fields_ = ([(n, C.c_uint32) for n in ("flags", "status", "xstatus", "pid", "ppid", "uid", "gid", "ruid", "rgid", "svuid", "svgid", "rfu")]
                        + [("comm", C.c_char * 16), ("name", C.c_char * 32)]
                        + [(n, C.c_uint32) for n in ("nfiles", "pgid", "pjobc", "tdev", "tpgid")]
                        + [("nice", C.c_int32), ("startsec", C.c_uint64), ("startusec", C.c_uint64)])

        class Task(C.Structure):
            _fields_ = ([(n, C.c_uint64) for n in ("virtual", "resident", "user", "system", "threadsuser", "threadssystem")]
                        + [(n, C.c_int32) for n in ("policy", "faults", "pageins", "cowfaults", "messagesSent", "messagesReceived", "syscallsMach", "syscallsUnix", "csw", "threads", "running", "priority")])

        class All(C.Structure):
            _fields_ = [("bsd", BSD), ("task", Task)]

        class UsageV2(C.Structure):
            _fields_ = ([("uuid", C.c_uint8 * 16)]
                        + [(n, C.c_uint64) for n in ("user", "system", "pkgIdle", "interrupt", "pageins", "wired", "resident", "footprint", "start", "exit", "childUser", "childSystem", "childPkgIdle", "childInterrupt", "childPageins", "childElapsed", "diskRead", "diskWritten")])

        if (C.sizeof(Short), C.sizeof(BSD), C.sizeof(Task), C.sizeof(All),
                BSD.startsec.offset, All.task.offset, C.sizeof(UsageV2),
                UsageV2.footprint.offset) != (64, 136, 96, 232, 120, 136, 160, 72):
            raise ObservationError("public libproc ABI does not match the qualified SDK")
        self.Short, self.BSD, self.All, self.UsageV2 = Short, BSD, All, UsageV2
        self.lib = C.CDLL("/usr/lib/libproc.dylib", use_errno=True)
        self.lib.proc_listallpids.argtypes = [C.c_void_p, C.c_int]
        self.lib.proc_listallpids.restype = C.c_int
        self.lib.proc_pidinfo.argtypes = [C.c_int, C.c_int, C.c_uint64, C.c_void_p, C.c_int]
        self.lib.proc_pidinfo.restype = C.c_int
        self.lib.proc_pid_rusage.argtypes = [C.c_int, C.c_int, C.c_void_p]
        self.lib.proc_pid_rusage.restype = C.c_int
        self.libc = C.CDLL("/usr/lib/libSystem.B.dylib", use_errno=True)
        self.libc.sysctl.argtypes = [C.POINTER(C.c_int), C.c_uint, C.c_void_p,
                                    C.POINTER(C.c_size_t), C.c_void_p, C.c_size_t]
        self.libc.sysctl.restype = C.c_int

    def pids(self):
        C = self.C
        estimate = self.lib.proc_listallpids(None, 0)
        if not 0 < estimate < 65536:
            raise ObservationError("invalid public process-list size")
        capacity = estimate + 256
        buffer = (C.c_int * capacity)()
        count = self.lib.proc_listallpids(buffer, C.sizeof(buffer))
        if not 0 < count < capacity:
            raise ObservationError("incomplete public process list")
        values = list(buffer[:count])
        if any(pid < 0 for pid in values) or len(set(values)) != len(values):
            raise ObservationError("invalid public process list identities")
        # PID zero is the kernel task, never an eligible original runner/child.
        return sorted(pid for pid in values if pid != 0)

    def info(self, pid, flavor, kind):
        import errno
        C = self.C
        value = kind()
        C.set_errno(0)
        size = self.lib.proc_pidinfo(pid, flavor, 0, C.byref(value), C.sizeof(value))
        if size != C.sizeof(value):
            error = C.get_errno()
            if size == 0 and error == errno.ESRCH:
                raise ProcessDisappeared(pid, flavor)
            raise ObservationError("public process metadata unavailable: pid=%s flavor=%s size=%s errno=%s" %
                                   (pid, flavor, size, error))
        return value

    @staticmethod
    def row(value):
        return dict(pid=int(value.pid), ppid=int(value.ppid), pgid=int(value.pgid),
                    comm=bytes(value.comm).decode("utf-8", "backslashreplace"))

    def short(self, pid):
        return self.row(self.info(pid, 13, self.Short))

    def bsd(self, pid):
        value = self.info(pid, 3, self.BSD)
        return self.with_birth(self.row(value), value)

    @staticmethod
    def with_birth(row, value):
        if value.startsec <= 0 or not 0 <= value.startusec < 1000000:
            raise ObservationError("invalid public process birth identity")
        return dict(row, birthEpoch=value.startsec + value.startusec / 1000000,
                    birthIdentity="%s:%06d" % (value.startsec, value.startusec))

    def detail(self, pid):
        value = self.info(pid, 2, self.All)
        usage = self.UsageV2()
        self.C.set_errno(0)
        if self.lib.proc_pid_rusage(pid, 2, self.C.byref(usage)) != 0:
            raise ObservationError("owned physical footprint unavailable: pid=%s errno=%s" %
                                   (pid, self.C.get_errno()))
        if usage.start == 0 or usage.exit != 0:
            raise MetadataTransition("owned resource counter is not a live process: %s" % pid)
        return dict(self.with_birth(self.row(value.bsd), value.bsd),
                    rssBytes=int(value.task.resident),
                    physicalFootprintBytes=int(usage.footprint),
                    resourceStartAbsoluteTime=int(usage.start))

    def terminal_census_metadata(self, pid, minimum_birth):
        # Only initial short-info zero/ESRCH for an unknown enumerated PID.
        # Scalar public metadata only: no argv, environment, signal, or reap.
        value = command(["/bin/ps", "-p", str(pid), "-o",
                         "pid=,ppid=,pgid=,rss=,stat=,lstart="])
        return parse_old_zombie_metadata(value, pid, minimum_birth)

    def arguments(self, pid):
        # Only creation/birth-qualified launchd_sim candidates reach this call.
        # Parse exactly argc argv strings; never decode or return environment.
        C = self.C
        mib = (C.c_int * 3)(1, 49, pid)  # CTL_KERN, KERN_PROCARGS2 (public sysctl.h).
        size = C.c_size_t(262144)
        buffer = C.create_string_buffer(size.value)
        C.set_errno(0)
        if self.libc.sysctl(mib, 3, buffer, C.byref(size), None, 0) != 0:
            raise ObservationError("eligible launcher argv unavailable: pid=%s errno=%s" % (pid, C.get_errno()))
        return parse_public_argv(buffer.raw[:size.value])


def parse_public_terminal_kinfo(raw, expected_pid, minimum_birth):
    """Six public scalar fields from the installed arm64 SDK's kinfo_proc.

    Actual sizeof/offsetof qualifier 8fef31e1: Xcode27.0/MacOSX27.0,648bytes.
    No pointer, argv, credential, task counter or dummy vmspace is decoded.
    """
    if len(raw) != 648:
        raise ObservationError("public terminal kinfo size does not match qualified ABI")
    def scalar(offset, size, signed=True):
        return int.from_bytes(raw[offset:offset + size], "little", signed=signed)
    pid, parent, group = scalar(40, 4), scalar(560, 4), scalar(564, 4)
    state, seconds, micros = scalar(36, 1, False), scalar(0, 8), scalar(8, 4)
    if (pid != expected_pid or pid <= 0 or parent <= 0 or group <= 0 or state != 5
            or seconds <= 0 or not 0 <= micros < 1000000):
        raise MetadataTransition("census PID is not a complete public terminal identity")
    epoch = seconds + micros / 1000000
    if not 0 < epoch < minimum_birth - 1:
        raise MetadataTransition("terminal census PID does not predate the owned run: pid=%s birth=%.6f minimumBirth=%.6f" % (expected_pid, epoch, minimum_birth))
    return dict(pid=pid, ppid=parent, pgid=group, birthEpoch=epoch,
                birthIdentity="%s:%06d" % (seconds, micros))


class PublicTerminalLibproc(PublicLibproc):
    """Use ps's public KERN_PROC_PID metadata without starting a scalar child.

    This is the primary terminal path, not a fallback after a permission denial.
    SZOMB is published after proc_task detaches; an additional TASKINFO exact
    zero/ESRCH read proves no live task was observed. Terminal zero is not a live
    RSS measurement. The unchanged caller requires two fresh identities around
    SHORTBSD zero/ESRCH and excludes every protected/prospective owned edge.
    """

    def __init__(self):
        super().__init__()
        if (sys.platform != "darwin" or os.uname().machine != "arm64"
                or sys.byteorder != "little" or self.C.sizeof(self.C.c_void_p) != 8):
            raise ObservationError("public terminal kinfo ABI is qualified only for arm64 macOS")

    def terminal_census_metadata(self, pid, minimum_birth):
        import errno
        C = self.C
        mib = (C.c_int * 4)(1, 14, 1, pid)  # CTL_KERN,KERN_PROC,KERN_PROC_PID.
        value = C.create_string_buffer(648)
        length = C.c_size_t(C.sizeof(value))
        C.set_errno(0)
        result = self.libc.sysctl(mib, 4, value, C.byref(length), None, 0)
        error = C.get_errno()
        if result != 0:
            if error == errno.ESRCH:
                raise MetadataTransition("terminal census PID disappeared during public sysctl")
            raise ObservationError("public terminal sysctl denied or unavailable: pid=%s errno=%s" %
                                   (pid, error))
        if length.value == 0:
            raise MetadataTransition("terminal census PID disappeared during public sysctl")
        if length.value != C.sizeof(value):
            raise ObservationError("incomplete public terminal kinfo record")
        row = parse_public_terminal_kinfo(value.raw, pid, minimum_birth)
        task = self.All._fields_[1][1]()  # The already-qualified proc_taskinfo ABI.
        C.set_errno(0)
        size = self.lib.proc_pidinfo(pid, 4, 0, C.byref(task), C.sizeof(task))
        error = C.get_errno()
        if size == C.sizeof(task):
            raise MetadataTransition("terminal census PID has readable live task metadata")
        if size != 0 or error != errno.ESRCH:
            raise ObservationError("public terminal task absence unproven: pid=%s size=%s errno=%s" %
                                   (pid, size, error))
        return dict(row, state="Z", rssBytes=0,
                    terminalEvidence="public-KERN_PROC_PID-SZOMB-and-TASKINFO-zero-ESRCH")


def parse_retained_terminal_kinfo(raw, expected_pid, snapshot_epoch):
    """Complete public identity for a retained graph node, never an omission.

    The original pre-run parser remains unchanged. These same six qualified
    SDK scalar fields admit no live state, invalid birth, or later-than-census
    process. No command, resource counter, or resource lifetime is fabricated.
    """
    if len(raw) != 648:
        raise ObservationError("retained terminal kinfo size does not match qualified ABI")
    def scalar(offset, size, signed=True):
        return int.from_bytes(raw[offset:offset + size], "little", signed=signed)
    pid, parent, group = scalar(40, 4), scalar(560, 4), scalar(564, 4)
    state, seconds, micros = scalar(36, 1, False), scalar(0, 8), scalar(8, 4)
    if (pid != expected_pid or pid <= 0 or parent <= 0 or group <= 0 or state != 5
            or seconds <= 0 or not 0 <= micros < 1000000):
        raise MetadataTransition("retained census PID is not a complete public terminal identity")
    epoch = seconds + micros / 1000000
    if (type(snapshot_epoch) not in (int, float) or not math.isfinite(snapshot_epoch)
            or epoch > snapshot_epoch):
        raise MetadataTransition("terminal identity was born after the snapshot began")
    return dict(pid=pid, ppid=parent, pgid=group, birthEpoch=epoch,
                birthIdentity="%s:%06d" % (seconds, micros))


class PublicRetainedTerminalLibproc(PublicTerminalLibproc):
    """Keep complete unknown terminal identities in the graph without metrics.

    SHORTBSDINFO arg1 uses the original qualified public 64-byte struct. The
    old pre-run omission API and its stricter age/ownership rules are unchanged.
    This route cannot supply a runner, phase, launcher, or owned-resource proof.
    """

    def terminal_graph_metadata(self, pid, snapshot_epoch):
        import errno
        C = self.C
        mib = (C.c_int * 4)(1, 14, 1, pid)
        value = C.create_string_buffer(648)
        length = C.c_size_t(C.sizeof(value))
        C.set_errno(0)
        result = self.libc.sysctl(mib, 4, value, C.byref(length), None, 0)
        error = C.get_errno()
        if result != 0:
            if error == errno.ESRCH:
                raise MetadataTransition("retained terminal PID disappeared during public sysctl")
            raise ObservationError("retained terminal sysctl denied or unavailable: pid=%s errno=%s" %
                                   (pid, error))
        if length.value == 0:
            raise MetadataTransition("retained terminal PID disappeared during public sysctl")
        if length.value != C.sizeof(value):
            raise ObservationError("incomplete retained terminal kinfo record")
        row = parse_retained_terminal_kinfo(value.raw, pid, snapshot_epoch)

        short = self.Short()
        C.set_errno(0)
        size = self.lib.proc_pidinfo(pid, 13, 1, C.byref(short), C.sizeof(short))
        error = C.get_errno()
        if size != C.sizeof(short):
            if size == 0 and error == errno.ESRCH:
                raise MetadataTransition("retained terminal PID disappeared during public short info")
            raise ObservationError("retained terminal short metadata unavailable: pid=%s size=%s errno=%s" %
                                   (pid, size, error))
        command_bytes = bytes(short.comm)
        if (short.status != 5 or (short.pid, short.ppid, short.pgid) !=
                (row["pid"], row["ppid"], row["pgid"]) or not command_bytes):
            raise MetadataTransition("public short metadata does not match terminal identity")
        command = command_bytes.decode("utf-8", "backslashreplace")

        task = self.All._fields_[1][1]()
        C.set_errno(0)
        size = self.lib.proc_pidinfo(pid, 4, 0, C.byref(task), C.sizeof(task))
        error = C.get_errno()
        if size == C.sizeof(task):
            raise MetadataTransition("retained terminal PID has readable live task metadata")
        if size != 0 or error != errno.ESRCH:
            raise ObservationError("retained terminal task absence unproven: pid=%s size=%s errno=%s" %
                                   (pid, size, error))
        return dict(row, comm=command, state="Z",
                    terminalEvidence="public-KERN_PROC_PID-SZOMB-SHORTBSDINFO-arg1-and-TASKINFO-zero-ESRCH")


class TracedPublicLibproc(PublicRetainedTerminalLibproc):
    """Trace public metadata, including terminal reads; never log argv or values."""

    def call(self, api, operation, *args, **identity):
        emit_api_trace(api, "begin", **identity)
        try:
            value = operation(*args)
        except BaseException:
            emit_api_trace(api, "error", **identity)
            raise
        emit_api_trace(api, "end", **identity)
        return value

    def __init__(self):
        self.call("libproc_init", super().__init__)

    def pids(self):
        return self.call("proc_listallpids", super().pids)

    def info(self, pid, flavor, kind):
        return self.call("proc_pidinfo", super().info, pid, flavor, kind,
                         pid=pid, flavor=flavor)

    def detail(self, pid):
        return self.call("owned_detail_pidinfo_rusage", super().detail, pid, pid=pid)

    def arguments(self, pid):
        return self.call("sysctl_procargs2", super().arguments, pid, pid=pid)

    def terminal_census_metadata(self, pid, minimum_birth):
        return self.call("terminal_sysctl", super().terminal_census_metadata,
                         pid, minimum_birth, pid=pid)

    def terminal_graph_metadata(self, pid, snapshot_epoch):
        return self.call("retained_terminal_graph", super().terminal_graph_metadata,
                         pid, snapshot_epoch, pid=pid)


def parse_public_argv(raw):
    import struct
    if len(raw) < 5:
        raise ObservationError("incomplete public launcher argv")
    argc = struct.unpack("=i", raw[:4])[0]
    if not 1 <= argc <= 256:
        raise ObservationError("invalid public launcher argc")
    cursor = raw.find(b"\0", 4)
    if cursor < 0:
        raise ObservationError("missing public executable terminator")
    cursor += 1
    while cursor < len(raw) and raw[cursor] == 0:
        cursor += 1
    arguments = []
    for _ in range(argc):
        end = raw.find(b"\0", cursor)
        if end < 0:
            raise ObservationError("incomplete public launcher argv strings")
        arguments.append(raw[cursor:end].decode("utf-8", "strict"))
        cursor = end + 1
    return shlex.join(arguments)



def sanitized_public_metadata_failure(value):
    """Bounded public scalar identities only; never argv, paths or environment."""
    if (not isinstance(value, dict)
            or value.get("stage") not in ("census-to-detail", "precise-reread")
            or type(value.get("fullDetail")) is not bool
            or type(value.get("pid")) is not int or not 0 < value["pid"] < 2 ** 31):
        return {}
    result = {key: value[key] for key in ("stage", "fullDetail", "pid")}
    for key in ("snapshotStartedEpoch", "observedEpoch"):
        number = value.get(key)
        if type(number) not in (int, float) or not 0 < number < float("inf"):
            return {}
        result[key] = number
    census_completed = value.get("censusCompletedEpoch")
    if census_completed is not None:
        if (type(census_completed) not in (int, float)
                or not 0 < census_completed < float("inf")):
            return {}
    result["censusCompletedEpoch"] = census_completed
    for name in ("census", "detail", "second", "latest"):
        row = value.get(name)
        if row is None:
            result[name] = None
            continue
        if not isinstance(row, dict):
            return {}
        clean = {}
        for key in ("pid", "ppid", "pgid", "resourceStartAbsoluteTime"):
            number = row.get(key)
            if number is not None:
                if type(number) is not int or not 0 <= number < 2 ** 64:
                    return {}
                clean[key] = number
        number = row.get("birthEpoch")
        if number is not None:
            if type(number) not in (int, float) or not 0 < number < float("inf"):
                return {}
            clean["birthEpoch"] = number
        for key, limit in (("comm", 64), ("birthIdentity", 40)):
            text = row.get(key)
            if text is not None:
                if type(text) is not str or len(text) > limit:
                    return {}
                clean[key] = text
        result[name] = clean
    return result


def public_metadata_failure_from_error(error):
    seen = set()
    for _ in range(8):
        if error is None or id(error) in seen:
            break
        seen.add(id(error))
        value = sanitized_public_metadata_failure(
            getattr(error, "public_metadata_failure", None))
        if value:
            return value
        error = error.__cause__ or error.__context__
    return {}

def same_process_metadata(first, second):
    return all(first[key] == second[key] for key in ("pid", "ppid", "pgid", "comm"))


def refresh_coherent_public_detail(api, pid, first, anchor, started, census_completed):
    """One current row read; the original short census never supplies a birth."""
    anchor_lifetime = precise_process_lifetime(anchor, anchor["birthEpoch"])
    if anchor_lifetime is None:
        raise MetadataTransition("precise lifetime unavailable for coherent row refresh: %s" % pid)
    before = api.bsd(pid)
    current = api.detail(pid)
    second = api.short(pid)
    latest = api.bsd(pid)
    if (current["pid"] != pid or current["ppid"] != first["ppid"]
            or not all(same_process_metadata(current, row)
                       for row in (before, second, latest))
            or not all(row["birthIdentity"] == anchor["birthIdentity"]
                       and row["birthEpoch"] == anchor["birthEpoch"]
                       and row["birthEpoch"] <= census_completed
                       for row in (before, current, latest))
            or precise_process_lifetime(current, current["birthEpoch"]) != anchor_lifetime
            or current["comm"] == "launchd_sim"):
        error = MetadataTransition("process identity changed during coherent row refresh: %s" % pid)
        error.public_metadata_failure = sanitized_public_metadata_failure(dict(
            stage="precise-reread", fullDetail=True, pid=pid,
            snapshotStartedEpoch=started, censusCompletedEpoch=census_completed,
            observedEpoch=time.time(),
            census=before, detail=current, second=second, latest=latest))
        raise error
    return current


def checked_public_detail(api, pid, first, started, full=False, *, census_completed=None,
                          coherent_refreshes=None):
    detail = api.detail(pid) if full else api.bsd(pid)
    second = api.short(pid)
    if (detail["pid"] != pid or not same_process_metadata(first, detail)
            or not same_process_metadata(first, second)
            or detail["birthEpoch"] > (started if census_completed is None else census_completed)):
        # Only stale mutable fields of an already required full row qualify.
        # Keep launcher authority, parent changes and incomplete current reads strict.
        if (full and coherent_refreshes is not None and census_completed is not None
                and detail["pid"] == pid
                and all(row["pid"] == pid and row["ppid"] == first["ppid"]
                        for row in (detail, second))
                and same_process_metadata(detail, second)
                and detail["birthEpoch"] <= census_completed
                and (first["comm"] != detail["comm"] or first["pgid"] != detail["pgid"])
                and "launchd_sim" not in (first["comm"], detail["comm"])):
            current = refresh_coherent_public_detail(
                api, pid, first, detail, started, census_completed)
            coherent_refreshes.append(dict(
                pid=pid, previousCommand=first["comm"], command=current["comm"],
                previousProcessGroup=first["pgid"], processGroup=current["pgid"],
                parentPID=current["ppid"], birthIdentity=current["birthIdentity"],
                resourceStartAbsoluteTime=current["resourceStartAbsoluteTime"]))
            return current
        error = MetadataTransition("process identity changed across public snapshots: %s" % pid)
        error.public_metadata_failure = sanitized_public_metadata_failure(dict(
            stage="census-to-detail", fullDetail=full, pid=pid,
            snapshotStartedEpoch=started, censusCompletedEpoch=census_completed,
            observedEpoch=time.time(),
            census=first, detail=detail, second=second, latest=None))
        raise error
    # A second birth read closes reuse between detail and the short metadata read.
    latest = api.bsd(pid)
    if (latest["birthIdentity"] != detail["birthIdentity"]
            or not same_process_metadata(detail, latest)):
        error = MetadataTransition("process birth changed across public snapshots: %s" % pid)
        error.public_metadata_failure = sanitized_public_metadata_failure(dict(
            stage="precise-reread", fullDetail=full, pid=pid,
            snapshotStartedEpoch=started, censusCompletedEpoch=census_completed,
            observedEpoch=time.time(),
            census=first, detail=detail, second=second, latest=latest))
        raise error
    return detail


def parse_old_zombie_metadata(text, expected_pid, minimum_birth):
    """Require one old, zero-RSS terminal row; ps birth has one-second precision."""
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    if len(lines) != 1:
        raise MetadataTransition("terminal census metadata is not one complete row")
    fields = lines[0].split(None, 5)
    if len(fields) != 6:
        raise MetadataTransition("terminal census metadata is malformed")
    try:
        pid, parent, group, rss_kib = map(int, fields[:4])
        birth = dt.datetime.strptime(fields[5], "%a %b %d %H:%M:%S %Y").replace(
            tzinfo=dt.timezone.utc)
    except (ValueError, OverflowError):
        raise MetadataTransition("terminal census metadata identity is malformed")
    state = fields[4]
    if (pid != expected_pid or pid <= 0 or parent <= 0 or group <= 0
            or rss_kib != 0 or not re.fullmatch(r"Z[A-Za-z+<>]*", state)):
        raise MetadataTransition("census PID is not a zero-RSS terminal process")
    epoch = birth.timestamp()
    if not 0 < epoch < minimum_birth - 1:
        raise MetadataTransition("terminal census PID does not predate the owned run: pid=%s birth=%.6f minimumBirth=%.6f" % (expected_pid, epoch, minimum_birth))
    return dict(pid=pid, ppid=parent, pgid=group, rssBytes=0, state=state,
                birthEpoch=epoch, birthIdentity="%s:ps-second" % int(epoch))


def verify_old_zombie_census_pid(api, pid, protected, minimum_birth):
    first = api.terminal_census_metadata(pid, minimum_birth)
    if first["ppid"] in protected or first["pgid"] in protected:
        raise MetadataTransition("terminal census PID touches a protected ownership edge")
    try:
        api.short(pid)
    except ProcessDisappeared as again:
        if again.pid != pid or again.flavor != 13:
            raise
    else:
        raise MetadataTransition("terminal census PID became readable during verification")
    second = api.terminal_census_metadata(pid, minimum_birth)
    if first != second:
        raise MetadataTransition("terminal census PID identity changed during verification")
    return first


def verify_exited_census_pid(api, pid, error, protected, minimum_birth=None):
    """Never replace unreadable live metadata or owned identity with zero usage."""
    if error.pid != pid or error.flavor != 13 or pid in protected:
        raise error
    if pid in api.pids():
        if minimum_birth is not None and hasattr(api, "terminal_census_metadata"):
            return verify_old_zombie_census_pid(api, pid, protected, minimum_birth)
        raise MetadataTransition("ESRCH census PID is still publicly enumerated: %s" % pid)
    try:
        api.short(pid)
    except ProcessDisappeared as again:
        if again.pid != pid or again.flavor != 13:
            raise
    else:
        raise MetadataTransition("census PID became readable during absence verification: %s" % pid)
    if pid in api.pids():
        raise MetadataTransition("census PID reappeared during absence verification: %s" % pid)
    return pid


def verify_retained_terminal_census_pid(api, pid, error, protected, snapshot_epoch):
    """Return a complete retained node or leave exact absence to the old path."""
    if error.pid != pid or error.flavor != 13 or pid in protected:
        raise error
    if pid not in api.pids():
        return None
    first = api.terminal_graph_metadata(pid, snapshot_epoch)
    try:
        api.short(pid)
    except ProcessDisappeared as again:
        if again.pid != pid or again.flavor != 13:
            raise
    else:
        raise MetadataTransition("retained terminal PID became live during verification")
    second = api.terminal_graph_metadata(pid, snapshot_epoch)
    if first != second:
        raise MetadataTransition("retained terminal identity changed during verification")
    return first


def verify_absent_remembered_child(api, request, pid, error, census_row=None):
    """Prove current absence; a prior accepted identity supplies no current metrics."""
    history = [row for row in request.get("rememberedProcesses", [])
               if isinstance(row, dict) and row.get("pid") == pid]
    anchors = ({request["ownerPID"]}
               | {phase["pid"] for phase in request["phases"]}
               | {phase["pgid"] for phase in request["phases"]})
    if (not isinstance(error, ProcessDisappeared) or error.pid != pid
            or error.flavor not in (2, 3, 13) or pid in anchors
            or pid not in request["rememberedPIDs"] or len(history) != 1):
        raise error
    previous = history[0]
    birth = previous.get("birthEpoch")
    if (type(previous.get("pid")) is not int
            or type(birth) not in (int, float) or not math.isfinite(birth)
            or not isinstance(previous.get("comm"), str)
            or not previous["comm"] or previous["comm"] == "launchd_sim"
            or precise_process_lifetime(previous, birth) is None):
        raise error
    if census_row is not None and (census_row.get("pid") != pid
            or census_row.get("comm") != previous["comm"]):
        raise MetadataTransition("absent remembered child has no matching captured command")
    short_error = error
    if error.flavor != 13:
        try:
            api.short(pid)
        except ProcessDisappeared as again:
            if again.pid != pid or again.flavor != 13:
                raise
            short_error = again
        else:
            raise MetadataTransition("remembered child is readable after detail disappearance")
    # The original proof performs two fresh whole censuses around another
    # exact SHORTBSDINFO zero/ESRCH. No terminal/zombie fallback is permitted.
    verify_exited_census_pid(api, pid, short_error, anchors, minimum_birth=None)
    return dict(pid=pid, triggerFlavor=error.flavor,
                lastAcceptedIdentity={key: previous[key] for key in
                    ("pid", "comm", "birthEpoch", "birthIdentity", "resourceStartAbsoluteTime")},
                proof="two-fresh-public-censuses-and-intervening-SHORTBSDINFO-zero-ESRCH",
                confirmedAtEpoch=time.time(), currentMetricsIncluded=False,
                priorMetricsReused=False)


def public_snapshot_candidates(rows, request, launchers):
    candidates = descendants(rows, {request["ownerPID"]} | set(launchers) | set(request["rememberedPIDs"]))
    groups = {phase["pgid"] for phase in request["phases"]}
    candidates |= {pid for pid, row in rows.items() if row["pgid"] in groups}
    candidates |= {phase["pid"] for phase in request["phases"] if phase["pid"] in rows}
    return descendants(rows, candidates), groups


def require_public_terminal_edges(rows, protected, candidates, groups,
                                  old_zombies, retained_terminals):
    protected_edges = protected | candidates | groups
    owned_groups = {rows[pid]["pgid"] for pid in candidates}
    for terminal in old_zombies:
        if (terminal["ppid"] in protected_edges
                or terminal["pgid"] in protected_edges | owned_groups):
            raise MetadataTransition("terminal census PID touches a prospective owned tree/group")
    for terminal in retained_terminals:
        if (terminal["pid"] in candidates | groups | owned_groups
                or terminal["ppid"] in protected_edges
                or terminal["pgid"] in protected_edges | owned_groups):
            raise MetadataTransition("retained terminal touches prospective owned authority or metrics")


def collect_public_snapshot(request, api=None):
    api = api or PublicLibproc()
    started = time.time()
    if request["mode"] == "births":
        result = {}
        for pid in request["pids"]:
            first = api.short(pid)
            result[pid] = checked_public_detail(api, pid, first, started)["birthEpoch"]
        return dict(births=result)
    rows, absent, old_zombies = {}, [], []
    retained_terminals = []
    absent_remembered = []
    protected = {request["ownerPID"]} | set(request["rememberedPIDs"]) | {phase["pid"] for phase in request["phases"]}
    census_pids = api.pids()
    census_completed = time.time()
    if (not math.isfinite(started) or not math.isfinite(census_completed)
            or census_completed < started):
        raise MetadataTransition("public census wall-clock bounds are invalid")
    for pid in census_pids:
        try:
            row = api.short(pid)
        except ProcessDisappeared as error:
            if pid in request["rememberedPIDs"]:
                proof = verify_absent_remembered_child(api, request, pid, error)
                absent.append(pid)
                absent_remembered.append(proof)
                continue
            if hasattr(api, "terminal_graph_metadata"):
                terminal = verify_retained_terminal_census_pid(
                    api, pid, error, protected, census_completed)
                if terminal is not None:
                    rows[pid] = dict(terminal, rssBytes=None)
                    retained_terminals.append(terminal)
                    continue
            verified = verify_exited_census_pid(api, pid, error, protected,
                                                request["minimumBirth"])
            if isinstance(verified, dict):
                old_zombies.append(verified)
            else:
                absent.append(verified)
            continue
        if row["pid"] != pid or row["ppid"] < 0 or row["pgid"] < 0 or pid in rows:
            raise ObservationError("invalid public process graph")
        rows[pid] = dict(row, rssBytes=None)
    omitted = set(absent) | {row["pid"] for row in old_zombies}
    if any(row["ppid"] in omitted or row["pgid"] in omitted for row in rows.values()):
        raise MetadataTransition("exited census PID still anchors a live parent/group edge")
    if not rows or request["ownerPID"] not in rows:
        raise ObservationError("original runner absent from public process graph")
    arguments = {}
    for pid, row in rows.items():
        if row["comm"] != "launchd_sim":
            continue
        if row.get("terminalEvidence"):
            if row["birthEpoch"] < request["minimumBirth"]:
                continue  # Same original launcher age filter; no argv or authority.
            raise MetadataTransition("retained terminal launcher cannot establish device authority")
        before = checked_public_detail(api, pid, row, started, census_completed=census_completed)
        if before["birthEpoch"] < request["minimumBirth"]:
            continue
        arguments[pid] = api.arguments(pid)
        after = checked_public_detail(api, pid, row, started, census_completed=census_completed)
        if before["birthIdentity"] != after["birthIdentity"]:
            raise MetadataTransition("eligible launcher changed during exact UUID read")
    launchers = exact_launchers(arguments, request["deviceUUID"], request["deviceRoot"])
    candidates, groups = public_snapshot_candidates(rows, request, launchers)
    require_public_terminal_edges(rows, protected, candidates, groups,
                                  old_zombies, retained_terminals)
    coherent_refreshes = []
    births = {}
    for pid in sorted(candidates):
        try:
            detail = checked_public_detail(api, pid, rows[pid], started, full=True,
                                           census_completed=census_completed,
                                           coherent_refreshes=coherent_refreshes)
        except ProcessDisappeared as error:
            proof = verify_absent_remembered_child(api, request, pid, error, rows[pid])
            if any(other != pid and (row["ppid"] == pid or row["pgid"] == pid)
                   for other, row in rows.items()):
                raise MetadataTransition("exited census PID still anchors a live parent/group edge")
            del rows[pid]
            candidates.remove(pid)
            absent.append(pid)
            absent_remembered.append(proof)
            continue
        rows[pid] = detail
        births[pid] = detail["birthEpoch"]
    if coherent_refreshes:
        # Re-evaluate the complete current graph, never retain stale group authority
        # or silently omit a newly required/previously required live member.
        current_candidates, current_groups = public_snapshot_candidates(rows, request, launchers)
        if current_candidates != candidates or current_groups != groups:
            raise MetadataTransition("coherent row refresh changed the required ownership closure")
        omitted = set(absent) | {row["pid"] for row in old_zombies}
        if any(row["ppid"] in omitted or row["pgid"] in omitted for row in rows.values()):
            raise MetadataTransition("exited census PID still anchors a live parent/group edge")
        require_public_terminal_edges(rows, protected, current_candidates, current_groups,
                                      old_zombies, retained_terminals)
    return dict(rows=rows, births=births, arguments=arguments,
                coherentCensusRefreshes=coherent_refreshes,
                adapter="public-libproc-short-graph-owned-taskallinfo", startedEpoch=started,
                censusCompletedEpoch=census_completed,
                globalProcessCount=len(rows), detailedPIDs=sorted(candidates),
                verifiedAbsentCensusPIDs=sorted(absent),
                verifiedAbsentRememberedChildren=sorted(absent_remembered, key=lambda row: row["pid"]),
                verifiedOldZombieCensusPIDs=sorted(old_zombies, key=lambda row: row["pid"]),
                retainedTerminalCensusNodes=sorted(retained_terminals, key=lambda row: row["pid"]))


def completed_snapshot_transport_from_error(error):
    # This transport dictionary is authored by the parent after strict response
    # identity/deadline validation, not by the child collector's semantic result.
    fields = ("mode", "workerPID", "requestSequence", "requestSeconds", "deadlineSeconds",
              "absoluteDeadlineCap", "requestProfileSeconds", "reusedSnapshot", "receiveFacts", "sendFacts", "diagnosticDrainSeconds",
              "diagnosticReadCalls", "diagnosticCaptureMayBeIncomplete")
    seen = set()
    for _ in range(8):
        if error is None or id(error) in seen:
            break
        seen.add(id(error))
        value = getattr(error, "completed_snapshot_transport", None)
        if isinstance(value, dict) and value.get("mode") == "warm-serial":
            return {key: value[key] for key in fields if key in value}
        error = error.__cause__ or error.__context__
    return {}


def public_snapshot_request(request, *, absolute_deadline=None):
    if absolute_deadline is not None and (
            _WARM_SNAPSHOT_WORKER is None
            or _WARM_SNAPSHOT_WORKER.request_seconds != 5
            or request.get("mode") != "snapshot"):
        raise ObservationError("bounded metadata retry requires the operational-five warm snapshot worker")
    if _WARM_SNAPSHOT_WORKER is None:
        text = command([sys.executable, str(Path(__file__).resolve()),
                        "--public-libproc-snapshot", json.dumps(request, separators=(",", ":"))],
                       full_snapshot=request.get("mode") == "snapshot")
        result = json.loads(text)
    else:
        from warm_snapshot_worker import WorkerDeadline, WorkerError
        try:
            if absolute_deadline is None:
                result = _WARM_SNAPSHOT_WORKER.request(request)
            else:
                result = _WARM_SNAPSHOT_WORKER.request(request, absolute_deadline=absolute_deadline)
        except WorkerError as error:
            kind = (SnapshotChildTimeout if isinstance(error, WorkerDeadline)
                    and request.get("mode") == "snapshot" else ObservationError)
            failure = kind("warm public snapshot failed: %s" % error)
            failure.public_api_trace_tail = api_trace_from_stderr(getattr(error, "stderr_tail", b""))
            failure.public_child_stages = child_stages_from_stderr(getattr(error, "stderr_head", b""))
            failure.parent_request_diagnostics = sanitized_parent_request_diagnostics(
                getattr(error, "parent_request_diagnostics", None))
            raise failure from error
    if result.get("state") == "RETRY":
        failure = MetadataTransition(result["error"])
        # The warm request returned only after complete frame/identity/deadline
        # validation and releasing its serial guard. No partial graph is accepted.
        failure.completed_warm_metadata_retry = _WARM_SNAPSHOT_WORKER is not None
        failure.completed_snapshot_transport = result.get("snapshotTransport", {})
        failure.public_metadata_failure = sanitized_public_metadata_failure(result.get("publicMetadataFailure"))
        failure.public_api_trace_tail = sanitized_api_trace(result.get("apiTraceTail", []))
        failure.public_api_trace_transport = api_trace_transport_status(result.get("apiTraceTransport"))
        failure.public_child_stages = sanitized_child_stages(result.get("childStages", []))
        failure.public_child_stage_transport = api_trace_transport_status(result.get("childStageTransport"))
        raise failure
    if result.get("state") != "OK":
        failure = ObservationError(result.get("error", "public snapshot has no complete result"))
        failure.completed_snapshot_transport = result.get("snapshotTransport", {})
        failure.public_metadata_failure = sanitized_public_metadata_failure(result.get("publicMetadataFailure"))
        failure.public_api_trace_tail = sanitized_api_trace(result.get("apiTraceTail", []))
        failure.public_api_trace_transport = api_trace_transport_status(result.get("apiTraceTransport"))
        failure.public_child_stages = sanitized_child_stages(result.get("childStages", []))
        failure.public_child_stage_transport = api_trace_transport_status(result.get("childStageTransport"))
        raise failure
    value = result["value"]
    if "snapshotTransport" in result:
        value["snapshotTransport"] = result["snapshotTransport"]
        if "apiTraceTransport" in result:
            value["snapshotTransport"]["diagnosticTransport"] = api_trace_transport_status(
                result["apiTraceTransport"])
    for key in ("rows", "births", "arguments"):
        if key in value:
            value[key] = {int(pid): row for pid, row in value[key].items()}
    return value


def births_for(pids):
    if not pids:
        return {}
    return public_snapshot_request(dict(mode="births", pids=sorted(pids)))["births"]


def public_snapshot_child():
    reset_api_trace()
    emit_child_stage("imports-ready")
    try:
        request = json.loads(sys.argv[2])
        api = TracedPublicLibproc()
        emit_child_stage("collector-entry")
        value = collect_public_snapshot(request, api=api)
        result = dict(state="OK", value=value)
    except MetadataTransition as error:
        result = dict(state="RETRY", error=str(error),
                      publicMetadataFailure=public_metadata_failure_from_error(error),
                      apiTraceTail=sanitized_api_trace(_API_TRACE_TAIL),
                      apiTraceTransport=api_trace_transport_status(_API_TRACE_TRANSPORT),
                      childStages=sanitized_child_stages(_CHILD_STAGE_MEMORY),
                      childStageTransport=api_trace_transport_status(_CHILD_STAGE_COUNTS))
    except BaseException as error:
        result = dict(state="ABORT", error=repr(error),
                      publicMetadataFailure=public_metadata_failure_from_error(error),
                      apiTraceTail=sanitized_api_trace(_API_TRACE_TAIL),
                      apiTraceTransport=api_trace_transport_status(_API_TRACE_TRANSPORT),
                      childStages=sanitized_child_stages(_CHILD_STAGE_MEMORY),
                      childStageTransport=api_trace_transport_status(_CHILD_STAGE_COUNTS))
    print(json.dumps(result, sort_keys=True))
    return 0



def new_device_birth_floor(phase_dir, owner_pid, device_uuid, owner_birth):
    """Qualify birth filtering from this original runner's new-device receipts."""
    phase_dir = Path(phase_dir)
    owned = json.loads((phase_dir / "OWNED-SIMULATOR.json").read_text())
    raw = (phase_dir / "RESULT-create-simulator.json").read_bytes()
    result = json.loads(raw)
    process = json.loads((phase_dir / "PROCESS-create-simulator.json").read_text())
    if (owned.get("createdByThisRun") is not True or owned.get("uuid") != device_uuid
            or owned.get("creationReceiptSHA256") != hashlib.sha256(raw).hexdigest()
            or process.get("runnerPID") != owner_pid
            or process.get("pid") != process.get("processGroup")
            or result.get("name") != "create-simulator"
            or result.get("exitCode") != 0 or result.get("timedOut") is not False):
        raise ObservationError("new-device creation is not bound to this original runner")
    expected = ["/usr/bin/xcrun", "simctl", "create", owned.get("name"),
                owned.get("deviceType"), owned.get("runtime")]
    if result.get("command") != expected:
        raise ObservationError("new-device creation command does not match its ownership receipt")
    if (phase_dir / "create-simulator.log").read_text().strip() != device_uuid:
        raise ObservationError("new-device UUID does not match original create output")
    started = dt.datetime.fromisoformat(result["startedAt"].replace("Z", "+00:00"))
    if started.tzinfo is None:
        raise ObservationError("new-device creation time is not qualified")
    # ps lstart has whole-second precision. Creation can only precede this
    # device's boot; retaining its whole start second never excludes its daemon.
    return max(owner_birth, int(started.timestamp()))


def exact_launchers(arguments, device_uuid, device_root):
    expected = str(Path(device_root) / device_uuid / "data/var/run/launchd_bootstrap.plist")
    matches = []
    for pid, text in arguments.items():
        try:
            parts = shlex.split(text)
        except ValueError:
            raise ObservationError("unparseable simulator launcher arguments")
        if (len(parts) == 2 and os.path.basename(parts[0]) == "launchd_sim"
                and parts[1] == expected):
            matches.append(pid)
    if len(matches) > 1:
        raise ObservationError("ambiguous owned simulator launcher")
    return matches


def descendants(rows, seeds):
    selected = set(seeds) & rows.keys()
    while True:
        expanded = selected | {pid for pid, row in rows.items()
                               if row["ppid"] in selected}
        if expanded == selected:
            return selected
        selected = expanded


def read_phases(directory, owner_pid):
    phases = []
    for path in sorted(Path(directory).glob("PROCESS-*.json")):
        raw = path.read_bytes()
        try:
            record = json.loads(raw)
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise MetadataTransition("original phase metadata is being written: " + path.name)
        if record.get("runnerPID") != owner_pid:
            raise ObservationError("phase belongs to a different original runner: " + path.name)
        try:
            pid = int(record["pid"])
            group = int(record["processGroup"])
            started = dt.datetime.fromisoformat(record["startedAt"].replace("Z", "+00:00"))
        except (KeyError, ValueError, TypeError):
            raise ObservationError("invalid original phase record: " + path.name)
        if pid <= 0 or group != pid or started.tzinfo is None:
            raise ObservationError("phase must have its original isolated process group")
        name = path.name[len("PROCESS-"):-len(".json")]
        phases.append(dict(name=name, pid=pid, pgid=group,
                           startedEpoch=started.timestamp(),
                           digest=hashlib.sha256(raw).hexdigest(),
                           terminal=(Path(directory) / ("RESULT-" + name + ".json")).is_file()))
    return phases


def precise_process_lifetime(row, birth):
    """A command name is mutable across exec; these two process-start IDs are not."""
    identity = row.get("birthIdentity")
    absolute = row.get("resourceStartAbsoluteTime")
    if (not isinstance(identity, str) or not re.fullmatch(r"[1-9][0-9]*:[0-9]{6}", identity)
            or type(absolute) is not int or absolute <= 0):
        return None  # Legacy/coarse samples retain the original fail-closed exec guard.
    seconds, micros = map(int, identity.split(":"))
    if seconds + micros / 1000000 != birth:
        return None
    return identity, absolute


class OwnedScope:
    def __init__(self, owner_pid, owner_birth, device_uuid, device_root):
        self.owner_pid = owner_pid
        self.owner_birth = owner_birth
        self.device_uuid = device_uuid
        self.device_root = device_root
        self.previous = {}  # pid -> (birth time, command, precise lifetime); retains reparented children.
        self.phase_bindings = {}  # name -> immutable record digest and leader birth.
        self.peak = 0
        self.footprint_peak = None
        self.device_seen = False

    def select(self, rows, births, arguments, phases, device_required):
        owner = rows.get(self.owner_pid)
        if not owner or births.get(self.owner_pid) != self.owner_birth:
            raise ObservationError("original runner identity is no longer live")
        launchers = exact_launchers(arguments, self.device_uuid, self.device_root)
        self.device_seen = self.device_seen or bool(launchers)
        if device_required and not launchers:
            raise ObservationError("live owned-device tree is not covered")
        remembered, exec_transitions = set(), []
        for pid, identity in self.previous.items():
            if pid not in rows:
                continue
            birth = births.get(pid)
            if birth is None:
                raise MetadataTransition("remembered live process birth is unavailable: %s" % pid)
            if birth != identity[0]:
                continue
            precise = precise_process_lifetime(rows[pid], birth)
            if identity[2] is not None:
                if precise is None:
                    raise ObservationError("remembered process precise lifetime is unavailable: %s" % pid)
                if precise != identity[2]:
                    continue  # PID reuse cannot inherit the previous process's ownership.
            elif rows[pid]["comm"] != identity[1]:
                raise ObservationError("remembered process command changed with unchanged birth: %s" % pid)
            remembered.add(pid)
            if rows[pid]["comm"] != identity[1]:
                exec_transitions.append(dict(pid=pid, previousCommand=identity[1],
                    command=rows[pid]["comm"], birthIdentity=precise[0],
                    resourceStartAbsoluteTime=precise[1]))
        selected = descendants(rows, {self.owner_pid} | set(launchers) | remembered)
        active_groups = set()
        for phase in phases:
            binding = self.phase_bindings.get(phase["name"])
            if binding and binding[0] != phase["digest"]:
                raise ObservationError("original phase identity changed during observation")
            leader = rows.get(phase["pid"])
            birth = births.get(phase["pid"])
            leader_valid = (leader is not None and birth is not None
                            and leader["pgid"] == phase["pgid"]
                            and abs(birth - phase["startedEpoch"]) <= 5)
            if binding and birth is not None and birth != binding[1]:
                leader_valid = False
            if not binding and leader_valid:
                binding = (phase["digest"], birth)
                self.phase_bindings[phase["name"]] = binding
            # A group remains attributable after its leader exits only while a
            # previously observed birth identity in that group is still alive.
            surviving_members = {pid for pid in remembered
                                 if rows[pid]["pgid"] == phase["pgid"]}
            if leader_valid or (binding and surviving_members):
                group_members = {pid for pid, row in rows.items()
                                 if row["pgid"] == phase["pgid"]}
                selected |= descendants(rows, group_members)
                active_groups.add(phase["pgid"])
            elif (any(row["pgid"] == phase["pgid"] and pid in births
                      for pid, row in rows.items())
                  and not (leader is not None and birth is not None
                           and leader["pgid"] == phase["pgid"]
                           and birth > phase["startedEpoch"] + 5)):
                # A terminal marker is not evidence that orphaned group members
                # disappeared. Never silently omit an unbound live group. A new
                # live leader born later proves PID/PG reuse; otherwise abort.
                raise ObservationError("unbound original phase group still has live members: " + phase["name"])
            elif not phase["terminal"]:
                raise MetadataTransition("open original phase cannot be attributed: " + phase["name"])
        selected = descendants(rows, selected)
        # A PID disappearing between census and start-time read is charged for
        # this sample but is not remembered into the next one. This never turns
        # an uncertain live process into zero RSS.
        self.previous = {pid: (births[pid], rows[pid]["comm"], precise_process_lifetime(rows[pid], births[pid]))
                         for pid in selected if pid in births}
        if any(not isinstance(rows[pid].get("rssBytes"), int) or rows[pid]["rssBytes"] < 0 for pid in selected):
            raise ObservationError("owned process RSS coverage is incomplete")
        total = sum(rows[pid]["rssBytes"] for pid in selected)
        self.peak = max(self.peak, total)
        has_footprints = all(isinstance(rows[pid].get("physicalFootprintBytes"), int)
                             and rows[pid]["physicalFootprintBytes"] >= 0 for pid in selected)
        footprint = sum(rows[pid]["physicalFootprintBytes"] for pid in selected) if has_footprints else None
        if footprint is not None:
            self.footprint_peak = max(self.footprint_peak or 0, footprint)
        device_members = descendants(rows, launchers)
        return dict(ownedRSSBytes=total, observedPeakRSSBytes=self.peak,
                    ownedPhysicalFootprintBytes=footprint,
                    observedPeakPhysicalFootprintBytes=self.footprint_peak,
                    coveredPIDs=sorted(selected), activePhaseGroups=sorted(active_groups),
                    deviceRequired=device_required, deviceLauncherPIDs=launchers,
                    deviceTreePIDs=sorted(device_members),
                    trackedReparentedPIDs=sorted(remembered - descendants(rows, {self.owner_pid} | set(launchers))),
                    qualifiedExecTransitions=exec_transitions,
                    disappearedDuringSamplePIDs=sorted(selected - births.keys()),
                    processes=[{**rows[pid], "birthEpoch": births.get(pid)}
                               for pid in sorted(selected)])


class ObserverDispatch:
    """Bind the existing original-runner observer group; never create or signal one."""

    def __init__(self, owner_pid, observer_pid, process_group):
        if (type(owner_pid) is not int or type(observer_pid) is not int
                or type(process_group) is not int or owner_pid <= 1
                or observer_pid <= 1 or observer_pid == owner_pid
                or process_group != observer_pid):
            raise ObservationError("observer is not in its original dedicated process group")
        self.owner_pid = owner_pid
        self.observer_pid = observer_pid
        self.digest = None

    def read(self, directory):
        path = Path(directory) / "RESOURCE-OBSERVER-DISPATCH.json"
        try:
            raw = path.read_bytes()
            record = json.loads(raw)
        except (FileNotFoundError, UnicodeDecodeError, json.JSONDecodeError):
            raise MetadataTransition("original observer dispatch metadata is not complete")
        if (type(record.get("runnerPID")) is not int or record["runnerPID"] != self.owner_pid
                or type(record.get("pid")) is not int or record["pid"] != self.observer_pid
                or type(record.get("processGroup")) is not int
                or record["processGroup"] != self.observer_pid):
            raise ObservationError("observer dispatch does not bind this original runner/PID/group")
        try:
            started = dt.datetime.fromisoformat(record["at"].replace("Z", "+00:00"))
        except (KeyError, ValueError, TypeError, AttributeError):
            raise ObservationError("original observer dispatch has no valid timestamp")
        if started.tzinfo is None or started.timestamp() <= 0:
            raise ObservationError("original observer dispatch timestamp must be aware and positive")
        digest = hashlib.sha256(raw).hexdigest()
        if self.digest is not None and digest != self.digest:
            raise ObservationError("original observer dispatch identity changed")
        self.digest = digest
        return dict(name="resource-observer", pid=self.observer_pid, pgid=self.observer_pid,
                    startedEpoch=started.timestamp(), digest=digest, terminal=False)


def require_sample_deadline(deadline):
    current = time.monotonic()
    if current > deadline:
        raise ObservationError("successful sample freshness exceeded original 8s deadline")
    return current


def snapshot_for_tick(phase_dir, scope, minimum_birth, deadline, dispatch, request_seconds=3):
    """One timeout retry may use a remaining original metadata attempt, never a new budget."""
    if type(request_seconds) is not int or request_seconds not in (3, 5):
        raise ObservationError("snapshot request profile must be explicit 3 or 5 seconds")
    timeout_retries = 0
    first_timeout_trace = []
    first_timeout_child_stages = []
    first_timeout_parent_diagnostics = {}
    metadata_transitions = []
    pending_metadata_cap = False
    for metadata_attempt in range(4):
        use_metadata_cap = pending_metadata_cap
        pending_metadata_cap = False
        attempt_snapshot = None
        try:
            require_sample_deadline(deadline)
            phases = read_phases(phase_dir, scope.owner_pid)
            observer_phase = dispatch.read(phase_dir)
            if any(phase["name"] == observer_phase["name"] for phase in phases):
                raise ObservationError("original observer phase name is ambiguous")
            phases.append(observer_phase)
            request = dict(
                mode="snapshot", ownerPID=scope.owner_pid,
                deviceUUID=scope.device_uuid, deviceRoot=scope.device_root,
                minimumBirth=minimum_birth, phases=phases,
                rememberedPIDs=sorted(scope.previous),
                rememberedProcesses=[dict(pid=pid, birthEpoch=identity[0],
                    comm=identity[1], birthIdentity=identity[2][0],
                    resourceStartAbsoluteTime=identity[2][1])
                    for pid, identity in sorted(scope.previous.items())
                    if identity[2] is not None])
            # First requests and timeout retries keep their whole profile budget.
            # Only a complete semantic RETRY may consume a shorter positive
            # remainder after the original backoff and fresh request construction.
            if use_metadata_cap:
                if time.monotonic() >= deadline:
                    raise ObservationError("no positive bounded metadata retry budget remains before dispatch")
                snapshot = public_snapshot_request(request, absolute_deadline=deadline)
            else:
                if request_seconds == 5 and time.monotonic() + request_seconds > deadline:
                    raise ObservationError("no complete operational 5s child budget remains before dispatch")
                snapshot = public_snapshot_request(request)
            attempt_snapshot = snapshot
            require_sample_deadline(deadline)
            rows, births, arguments = snapshot["rows"], snapshot["births"], snapshot["arguments"]
            boot_complete = phase_dir / "RESULT-bootstatus.json"
            shutdown_started = (phase_dir / "RUN-shutdown-owned-simulator.json").is_file()
            test_started = any(phase["name"] == "test-without-building" for phase in phases)
            required = (boot_complete.is_file() or test_started or scope.device_seen) and not shutdown_started
            owned = scope.select(rows, births, arguments, phases, required)
            snapshot["metadataTransitions"] = metadata_transitions
            snapshot["firstSnapshotTimeoutRequestFailure"] = first_timeout_parent_diagnostics
            return snapshot, owned, timeout_retries
        except SnapshotChildTimeout as error:
            if not timeout_retries:
                first_timeout_trace = api_trace_from_error(error)
                first_timeout_child_stages = child_stages_from_error(error)
                first_timeout_parent_diagnostics = parent_request_diagnostics_from_error(error)
            error.first_snapshot_timeout_api_trace_tail = first_timeout_trace
            error.first_snapshot_timeout_child_stages = first_timeout_child_stages
            error.first_snapshot_timeout_parent_request_diagnostics = first_timeout_parent_diagnostics
            error.snapshot_metadata_transitions = metadata_transitions
            if timeout_retries or metadata_attempt == 3:
                raise
            if time.monotonic() + request_seconds > deadline:
                label = "original 3s" if request_seconds == 3 else "operational 5s"
                failure = ObservationError("no complete %s child budget remains for snapshot retry" % label)
                failure.first_snapshot_timeout_api_trace_tail = first_timeout_trace
                failure.first_snapshot_timeout_child_stages = first_timeout_child_stages
                failure.first_snapshot_timeout_parent_request_diagnostics = first_timeout_parent_diagnostics
                failure.snapshot_metadata_transitions = metadata_transitions
                raise failure
            timeout_retries = 1
            # subprocess.run reaped only its direct child. The existing observer
            # group above accounts any reparented scalar-ps descendants. No signal,
            # new process group, scope update, cached sample, or LIVE publication.
        except MetadataTransition as error:
            if attempt_snapshot is not None:
                error.completed_snapshot_transport = attempt_snapshot.get("snapshotTransport", {})
            error.first_snapshot_timeout_api_trace_tail = first_timeout_trace
            error.first_snapshot_timeout_child_stages = first_timeout_child_stages
            error.first_snapshot_timeout_parent_request_diagnostics = first_timeout_parent_diagnostics
            error.snapshot_metadata_transitions = metadata_transitions
            remaining = deadline - time.monotonic()
            metadata_transitions.append(dict(
                at=utc(), attempt=metadata_attempt + 1, error=str(error),
                publicMetadataFailure=public_metadata_failure_from_error(error),
                completedRequestTransport=completed_snapshot_transport_from_error(error),
                remainingOriginalMetadataSeconds=remaining))
            # Preserve the original parent-reap opportunity, four attempts and
            # absolute freshness. A complete warm semantic RETRY can use the
            # positive remainder; all other transitions retain the whole budget.
            pending_metadata_cap = (request_seconds == 5 and
                getattr(error, "completed_warm_metadata_retry", False) is True)
            if metadata_attempt == 3:
                raise
            if pending_metadata_cap:
                if remaining <= 1:
                    raise
            elif remaining < 1 + request_seconds:
                raise
            time.sleep(1)
        except BaseException as error:
            if attempt_snapshot is not None:
                error.completed_snapshot_transport = attempt_snapshot.get("snapshotTransport", {})
            error.first_snapshot_timeout_api_trace_tail = first_timeout_trace
            error.first_snapshot_timeout_child_stages = first_timeout_child_stages
            error.first_snapshot_timeout_parent_request_diagnostics = first_timeout_parent_diagnostics
            error.snapshot_metadata_transitions = metadata_transitions
            raise
    raise ObservationError("original bounded snapshot attempts exhausted")


def machine_sample():
    physical = int(command(["/usr/sbin/sysctl", "-n", "hw.memsize"]).strip())
    memory = command(["/usr/bin/memory_pressure", "-Q"])
    found = re.search(r"System-wide memory free percentage:\s*(\d+)%", memory)
    sysctl = command(["/usr/sbin/sysctl", "kern.memorystatus_vm_pressure_level", "vm.swapusage"])
    pressure = re.search(r"kern.memorystatus_vm_pressure_level:\s*(\d+)", sysctl)
    swap = re.search(r"used\s*=\s*([0-9.]+)([KMG])", sysctl)
    if not found or not pressure or not swap or physical <= 0:
        raise ObservationError("incomplete machine memory sample")
    percent = int(found.group(1))
    if not 0 <= percent <= 100:
        raise ObservationError("invalid available memory percentage")
    scale = {"K": 1024, "M": 1024 ** 2, "G": GIB}[swap.group(2)]
    return dict(physicalBytes=physical, availablePercent=percent,
                availableBytes=physical * percent // 100,
                pressure=int(pressure.group(1)),
                swapUsedBytes=int(float(swap.group(1)) * scale))


def evaluate(scope, machine, cap, peer_remaining, os_margin, max_pressure, metric="raw-rss"):
    key = "ownedRSSBytes" if metric == "raw-rss" else "ownedPhysicalFootprintBytes"
    if metric not in ("raw-rss", "physical-footprint") or not isinstance(scope.get(key), int) or scope[key] < 0:
        raise ObservationError("chosen owned resource metric has incomplete coverage")
    remaining = max(0, cap - scope[key])
    required = remaining + peer_remaining + os_margin
    failures = []
    if scope[key] > cap:
        failures.append("owned_rss_ceiling_exceeded" if metric == "raw-rss" else "owned_physical_footprint_ceiling_exceeded")
    if machine["pressure"] > max_pressure:
        failures.append("host_pressure_exceeded")
    if machine["availableBytes"] < required:
        failures.append("available_margin_insufficient")
    return dict(violations=failures, memoryMetric=metric,
                ownRSSCeilingBytes=cap if metric == "raw-rss" else None,
                ownPhysicalFootprintCeilingBytes=cap if metric == "physical-footprint" else None,
                remainingOwnCeilingBytes=remaining,
                joinedPeerRemainingBytes=peer_remaining, osMarginBytes=os_margin,
                requiredAvailableBytes=required,
                availableHeadroomBytes=machine["availableBytes"] - required)


def main():
    global _WARM_SNAPSHOT_WORKER
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--owner-pid", required=True, type=int)
    parser.add_argument("--phase-dir", required=True, type=Path)
    parser.add_argument("--device-uuid", required=True)
    parser.add_argument("--device-root", default="/Users/m1/Library/Developer/CoreSimulator/Devices")
    parser.add_argument("--rss-cap-gib", type=float)
    parser.add_argument("--footprint-cap-gib", type=float)
    parser.add_argument("--peer-remaining-gib", required=True, type=float)
    parser.add_argument("--os-margin-gib", type=float, default=2)
    parser.add_argument("--max-pressure", type=int, default=1)
    parser.add_argument("--interval", type=float, default=1)
    parser.add_argument("--max-seconds", required=True, type=float)
    parser.add_argument("--snapshot-transport", choices=("oneshot", "warm-serial"),
                        default="oneshot")
    parser.add_argument("--snapshot-request-seconds", type=int, choices=(3, 5), default=3,
                        help="explicit warm request profile; absolute LIVE freshness remains 8s")
    args = parser.parse_args()
    if args.snapshot_request_seconds == 5 and args.snapshot_transport != "warm-serial":
        parser.error("the operational 5s profile requires warm-serial transport")
    args.device_uuid = str(uuid.UUID(args.device_uuid)).upper()
    if (args.rss_cap_gib is None) == (args.footprint_cap_gib is None):
        parser.error("choose exactly one explicit RSS or physical-footprint ceiling")
    metric = "physical-footprint" if args.footprint_cap_gib is not None else "raw-rss"
    cap_gib = args.footprint_cap_gib if metric == "physical-footprint" else args.rss_cap_gib
    if (args.owner_pid <= 1 or cap_gib <= 0 or args.peer_remaining_gib < 0
            or args.os_margin_gib < 0 or args.interval < 0.2 or args.max_seconds <= 0):
        parser.error("positive owned identity, ceiling, interval, and finite duration required")
    phase_dir = args.phase_dir.resolve(strict=True)
    output = phase_dir / "resource-observer"
    output.mkdir(exist_ok=False)
    config = dict(vars(args)); config["phase_dir"] = str(phase_dir)
    atomic_json(output / "CONFIG.json", {**config, "startedAt": utc(), "observerPID": os.getpid(),
                                         "memoryMetric": metric,
                                         "physicalFootprintSource": "proc_pid_rusage(RUSAGE_INFO_V2).ri_phys_footprint",
                                         "processNameField": "libproc.pbi_comm",
                                         "processAdapter": "public-libproc-short-graph-owned-taskallinfo"})
    started = time.monotonic()
    last_started = started
    number = 0
    last_good = None
    scope = None
    worker = None
    tick_snapshot = None
    try:
        if args.snapshot_transport == "warm-serial":
            from warm_snapshot_worker import WarmSnapshotWorker
            worker = WarmSnapshotWorker()
            _WARM_SNAPSHOT_WORKER = worker
        owner_birth = births_for({args.owner_pid}).get(args.owner_pid)
        if owner_birth is None:
            raise ObservationError("original runner was absent at observer binding")
        minimum_birth = new_device_birth_floor(phase_dir, args.owner_pid, args.device_uuid, owner_birth)
        atomic_json(output / "BIRTH-FILTER.json", dict(
            at=utc(), ownerPID=args.owner_pid, ownerBirthEpoch=owner_birth,
            deviceUUID=args.device_uuid, minimumEligibleBirthEpoch=minimum_birth,
            createdByThisRun=True,
            creationReceiptSHA256=hashlib.sha256((phase_dir / "RESULT-create-simulator.json").read_bytes()).hexdigest()))
        scope = OwnedScope(args.owner_pid, owner_birth, args.device_uuid, args.device_root)
        dispatch = ObserverDispatch(args.owner_pid, os.getpid(), os.getpgrp())
        if args.snapshot_request_seconds == 5:
            # Bootstrap births retain the original 3s worker. Its complete close
            # and this replacement are still inside the original first-LIVE10s
            # runner gate; no bootstrap/first-sample clock is renewed here.
            worker.close()
            worker = WarmSnapshotWorker(request_seconds=5)
            _WARM_SNAPSHOT_WORKER = worker
        while True:
            tick_snapshot = None
            tick = time.monotonic()
            if tick - started > args.max_seconds:
                raise ObservationError("finite observer lifetime exceeded")
            if number and tick - last_started > max(8, args.interval * 4):
                raise ObservationError("sampling coverage gap exceeded")
            last_started = tick
            deadline = min(tick + 8, last_good + 8) if last_good is not None else tick + 8
            snapshot, owned, timeout_retries = snapshot_for_tick(
                phase_dir, scope, minimum_birth, deadline, dispatch,
                request_seconds=args.snapshot_request_seconds)
            tick_snapshot = snapshot
            machine = machine_sample()
            policy = evaluate(owned, machine, int(cap_gib * GIB),
                              int(args.peer_remaining_gib * GIB),
                              int(args.os_margin_gib * GIB), args.max_pressure, metric)
            completed = require_sample_deadline(deadline)
            latency = completed - tick
            record = dict(schema=1, sequence=number, at=utc(), samplerSeconds=latency,
                          snapshotTransport=snapshot.get("snapshotTransport", {"mode": "oneshot"}),
                          fullSnapshotTimeoutRetries=timeout_retries,
                          firstSnapshotTimeoutRequestFailure=snapshot.get(
                              "firstSnapshotTimeoutRequestFailure", {}),
                          metadataTransitions=snapshot.get("metadataTransitions", []),
                          owned=owned, machine=machine, policy=policy,
                          verifiedAbsentCensusPIDs=snapshot.get("verifiedAbsentCensusPIDs", []),
                          verifiedAbsentRememberedChildren=snapshot.get("verifiedAbsentRememberedChildren", []),
                          verifiedOldZombieCensusPIDs=snapshot.get("verifiedOldZombieCensusPIDs", []),
                          retainedTerminalCensusNodes=snapshot.get("retainedTerminalCensusNodes", []),
                          nativeAcceptanceClaim=False)
            with (output / "SAMPLES.jsonl").open("a", encoding="utf-8") as handle:
                handle.write(json.dumps(record, sort_keys=True) + "\n")
            atomic_json(output / "LIVE.json", record)
            number += 1
            if policy["violations"]:
                raise ObservationError(",".join(policy["violations"]))
            last_good = completed
            stop = phase_dir / "RESOURCE-STOP.json"
            if stop.is_file():
                request = json.loads(stop.read_text())
                if request.get("ownerPID") != args.owner_pid:
                    raise ObservationError("stop request is not bound to original runner")
                if worker is not None:
                    worker.close()
                    _WARM_SNAPSHOT_WORKER = None
                atomic_json(output / "RESULT.json", dict(
                    state="OBSERVATION_STOPPED_BY_ORIGINAL_RUNNER", at=utc(),
                    samples=number, observedPeakRSSBytes=scope.peak,
                    observedPeakPhysicalFootprintBytes=scope.footprint_peak,
                    memoryMetric=metric,
                    nativeAcceptanceClaim=False, cleanupPerformedByObserver=False))
                return 0
            time.sleep(max(0, args.interval - (time.monotonic() - tick)))
    except BaseException as error:
        worker_close_error = None
        if worker is not None:
            try:
                worker.close()
            except BaseException as closing_error:
                worker_close_error = repr(closing_error)
            _WARM_SNAPSHOT_WORKER = None
        failure = dict(state="ABORT_REQUIRED", at=utc(), error=repr(error),
                       warmWorkerClosureError=worker_close_error,
                       warmSnapshotRequestFailure=parent_request_diagnostics_from_error(error),
                       firstSnapshotTimeoutRequestFailure=(
                           tick_snapshot.get("firstSnapshotTimeoutRequestFailure", {})
                           if tick_snapshot is not None else parent_request_diagnostics_from_error(
                               error, first_snapshot_timeout=True)),
                       warmSnapshotCompletedRequest=(tick_snapshot.get("snapshotTransport", {})
                           if tick_snapshot is not None else completed_snapshot_transport_from_error(error)),
                       snapshotMetadataTransitions=(tick_snapshot.get("metadataTransitions", [])
                           if tick_snapshot is not None else getattr(error, "snapshot_metadata_transitions", [])),
                       publicMetadataFailure=public_metadata_failure_from_error(error),
                       publicAPITraceTail=api_trace_from_error(error),
                       publicSnapshotChildStages=child_stages_from_error(error),
                       firstSnapshotTimeoutChildStages=child_stages_from_error(error, first_snapshot_timeout=True),
                       publicSnapshotChildStageTransport=api_trace_transport_from_error(
                           error, attribute="public_child_stage_transport"),
                       firstSnapshotTimeoutChildStageTransport=api_trace_transport_status(),
                       publicAPITraceTransport=api_trace_transport_from_error(error),
                       firstSnapshotTimeoutAPITraceTransport=api_trace_transport_status(),
                       firstSnapshotTimeoutAPITraceTail=api_trace_from_error(
                           error, first_snapshot_timeout=True),
                       samples=number, observedPeakRSSBytes=scope.peak if scope else None,
                       observedPeakPhysicalFootprintBytes=scope.footprint_peak if scope else None,
                       memoryMetric=metric,
                       originalRunnerOwnsStopAndShutdown=True,
                       nativeAcceptanceClaim=False, cleanupPerformedByObserver=False)
        atomic_json(output / "RESOURCE-ABORT.json", failure)
        atomic_json(output / "RESULT.json", failure)
        return 2


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--public-libproc-snapshot":
        sys.exit(public_snapshot_child())
    sys.exit(main())

