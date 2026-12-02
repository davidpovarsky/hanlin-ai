#!/usr/bin/env python3
"""Bounded Darwin ancestry observations for one already-owned Popen command.

Source contract: Apple xnu f6217f891ac0bb64f3d375211650a4c1ff8ca1ea,
bsd/sys/proc_info.h and libsyscall/wrappers/libproc/libproc.c.
This is an explicit observer/cleanup extension, not a replacement process owner.
No global process enumeration, name-based ownership, or process-group adoption.
"""
from __future__ import annotations

import ctypes
import errno
import json
import os
import platform
import signal
import stat
import threading
import time
from pathlib import Path

PROC_PIDTBSDINFO = 3
PROC_BSDINFO_BYTES = 136
MAX_PROCESSES = 512  # Unclosed owned plus unresolved provisional observations.
MAX_PROCESS_RECORDS = 2048  # Finite cumulative history; positive closure never evicts evidence.
MAX_CHILDREN = 128
MAX_DEPTH = 32
MAX_EVENTS = 8192
TRACE_BYTES = 8 * 1024 * 1024
POLL_SECONDS = 0.05
PAIRED_HISTORY_POLICY = {
    "revision": "hanlin-sdk06-paired-history32768-v1",
    "cumulativeProcessRecords": 32768,
    "events": 98304,
    "traceBytes": 64 * 1024 * 1024,
}


def require(value, message):
    if not value:
        raise ValueError(message)


def history_limits(policy=None):
    """Select one reviewed finite history; the tracked-live limit stays 512."""
    if policy is None:
        return {"revision": "darwin-history-default2048-v1",
                "cumulativeProcessRecords": MAX_PROCESS_RECORDS,
                "events": MAX_EVENTS, "traceBytes": TRACE_BYTES}
    require(type(policy) is dict and policy == PAIRED_HISTORY_POLICY,
            "Only the exact explicit paired history policy is supported")
    return dict(policy)


class IdentityRace(RuntimeError):
    pass


class ProcBSDInfo(ctypes.Structure):
    _fields_ = [
        ("flags", ctypes.c_uint32), ("status", ctypes.c_uint32),
        ("xstatus", ctypes.c_uint32), ("pid", ctypes.c_uint32),
        ("ppid", ctypes.c_uint32), ("uid", ctypes.c_uint32),
        ("gid", ctypes.c_uint32), ("ruid", ctypes.c_uint32),
        ("rgid", ctypes.c_uint32), ("svuid", ctypes.c_uint32),
        ("svgid", ctypes.c_uint32), ("rfu_1", ctypes.c_uint32),
        ("comm", ctypes.c_char * 16), ("name", ctypes.c_char * 32),
        ("nfiles", ctypes.c_uint32), ("pgid", ctypes.c_uint32),
        ("pjobc", ctypes.c_uint32), ("e_tdev", ctypes.c_uint32),
        ("e_tpgid", ctypes.c_uint32), ("nice", ctypes.c_int32),
        ("start_tvsec", ctypes.c_uint64), ("start_tvusec", ctypes.c_uint64),
    ]


def lifetime(value):
    return (value["pid"], value["startSeconds"], value["startMicroseconds"])


def execution(value):
    return (lifetime(value), value["uid"], value["ruid"], value["executable"])


class DarwinProcessIdentity:
    def __init__(self):
        require(platform.system() == "Darwin" and platform.machine() == "arm64",
                "Only the admitted Darwin arm64 runtime is supported")
        require(ctypes.sizeof(ProcBSDInfo) == PROC_BSDINFO_BYTES,
                "Original proc_bsdinfo layout size differs")
        require(ProcBSDInfo.comm.offset == 48 and ProcBSDInfo.name.offset == 64
                and ProcBSDInfo.nfiles.offset == 96
                and ProcBSDInfo.start_tvsec.offset == 120
                and ProcBSDInfo.start_tvusec.offset == 128,
                "Original proc_bsdinfo field offsets differ")
        self.lib = ctypes.CDLL("/usr/lib/libproc.dylib", use_errno=True)
        self.lib.proc_pidinfo.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_uint64,
                                         ctypes.c_void_p, ctypes.c_int]
        self.lib.proc_pidinfo.restype = ctypes.c_int
        self.lib.proc_pidpath.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_uint32]
        self.lib.proc_pidpath.restype = ctypes.c_int
        self.lib.proc_listchildpids.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_int]
        self.lib.proc_listchildpids.restype = ctypes.c_int
        self.self_identity = self.snapshot(os.getpid())
        require(self.self_identity is not None
                and self.self_identity["pid"] == os.getpid()
                and self.self_identity["ppid"] == os.getppid()
                and self.self_identity["pgid"] == os.getpgrp()
                and self.self_identity["uid"] == os.getuid()
                and self.self_identity["ruid"] == os.getuid()
                and self.self_identity["gid"] == os.getgid(),
                "Actual self identity does not confirm the published Darwin ABI")

    def _bsd(self, pid):
        require(type(pid) is int and 1 < pid <= 2**31 - 1, "Invalid PID")
        value = ProcBSDInfo()
        ctypes.set_errno(0)
        count = self.lib.proc_pidinfo(pid, PROC_PIDTBSDINFO, 0,
                                      ctypes.byref(value), ctypes.sizeof(value))
        error = ctypes.get_errno()
        if count == 0 and error == errno.ESRCH:
            return None
        require(count == PROC_BSDINFO_BYTES,
                "proc_pidinfo failed or returned a partial identity: %s/%s/%s" % (pid, count, error))
        require(value.pid == pid and value.start_tvsec > 0 and value.start_tvusec < 1000000,
                "Invalid actual process identity")
        return {
            "pid": int(value.pid), "ppid": int(value.ppid), "pgid": int(value.pgid),
            "uid": int(value.uid), "gid": int(value.gid), "ruid": int(value.ruid),
            "rgid": int(value.rgid), "status": int(value.status),
            "startSeconds": int(value.start_tvsec), "startMicroseconds": int(value.start_tvusec),
            "comm": bytes(value.comm).decode("utf-8", "backslashreplace"),
            "name": bytes(value.name).decode("utf-8", "backslashreplace"),
        }

    def snapshot(self, pid):
        before = self._bsd(pid)
        if before is None:
            return None
        buffer = ctypes.create_string_buffer(4096)
        ctypes.set_errno(0)
        count = self.lib.proc_pidpath(pid, buffer, len(buffer))
        error = ctypes.get_errno()
        after = self._bsd(pid)
        if after is None:
            return None
        stable = ("pid", "ppid", "pgid", "uid", "gid", "ruid", "rgid",
                  "startSeconds", "startMicroseconds")
        if any(before[key] != after[key] for key in stable):
            raise IdentityRace("Process identity changed during bounded observation: " + str(pid))
        if count <= 0:
            # A witnessed zombie is retained as unresolved until positive ESRCH.
            require(after["status"] == 5, "proc_pidpath did not authenticate the executable: %s/%s" % (pid, error))
            executable = None
        else:
            require(count < 4096, "Executable path exceeds original libproc buffer")
            executable = buffer.value.decode("utf-8", "strict")
            require(executable.startswith("/") and len(os.fsencode(executable)) == count,
                    "Executable path result is not complete")
        after["executable"] = executable
        return after

    def children(self, parent_pid):
        # libproc returns a PID COUNT, not bytes, for proc_listchildpids.
        values = (ctypes.c_int * (MAX_CHILDREN + 1))()
        ctypes.set_errno(0)
        count = self.lib.proc_listchildpids(parent_pid, values, ctypes.sizeof(values))
        error = ctypes.get_errno()
        if count == -1 and error == errno.ESRCH:
            return []
        require(0 <= count <= MAX_CHILDREN,
                "Owned descendant count is unavailable or exceeds its bound: %s/%s/%s" %
                (parent_pid, count, error))
        result = [int(values[index]) for index in range(count)]
        require(len(result) == len(set(result)) and all(pid > 1 for pid in result),
                "Invalid owned child enumeration")
        return result

    def absence_observation(self, pid):
        """Retain the two original absence predicates without granting ownership."""
        bsd = self._bsd(pid)
        if bsd is not None:
            return {"pid": pid, "bsd": bsd, "kill0": "NOT_CALLED_BSD_PROCESS_VISIBLE",
                    "positiveAbsence": False}
        try:
            os.kill(pid, 0)
        except ProcessLookupError as error:
            return {"pid": pid, "bsd": None, "kill0": "ESRCH",
                    "kill0Errno": error.errno, "positiveAbsence": True}
        except PermissionError as error:
            return {"pid": pid, "bsd": None, "kill0": "PERMISSION_DENIED",
                    "kill0Errno": error.errno, "positiveAbsence": False}
        return {"pid": pid, "bsd": None, "kill0": "PROCESS_VISIBLE",
                "positiveAbsence": False}

    def positively_absent(self, pid):
        if self._bsd(pid) is not None:
            return False
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        except PermissionError:
            return False
        return False


class DescendantMonitor:
    """Attach/poll/finalize hooks supplement an unchanged owner command.

    attach(process, row) follows Popen(start_new_session=True).
    check() belongs in its existing polling loop.
    before_cleanup() precedes its original direct-group cleanup.
    finalize(original_direct_group_closed=actual_original_closed) consumes that
    original reap/ESRCH result without reprobing the root PID/PGID, and returns
    separate witnessed descendant closure.
    An optional checkpoint receives this monitor from its observer thread. It
    may run one separately-owned bounded sample; it never acquires ownership.
    """
    def __init__(self, trace_path, *, checkpoint=None, live=None, history_policy=None):
        self.history_policy = history_limits(history_policy)
        self.api = DarwinProcessIdentity()
        self.controller = self.api.self_identity
        self.trace_path = Path(trace_path)
        parent = self.trace_path.parent.lstat()
        require(stat.S_ISDIR(parent.st_mode) and parent.st_uid == os.getuid(),
                "Diagnostic trace parent is not the owned evidence directory")
        self.fd = os.open(self.trace_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL
                          | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
        self.checkpoint, self.live = checkpoint, live
        self.guard = threading.RLock()
        self.stop = threading.Event()
        self.thread = None
        self.thread_join_attempted = False
        self.process = None
        self.root_pid = None
        self.rows = {}
        self.observed_order = []
        self.unadmitted = {}
        self.observed_groups = set()
        self.events, self.bytes_written = 0, 0
        self.errors = []
        self.cleanup_started = False
        self.cleanup_known_only = False
        self.cleanup_trace_failure = None
        self.first_capacity_rejection = None
        self.final = None
        self.started_monotonic = time.monotonic()
        self._event("observer-created", actualSelf=self.controller,
                    limits={"processes": MAX_PROCESSES,
                            "processCountMeaning": "UNCLOSED_OWNED_PLUS_UNRESOLVED_PROVISIONAL",
                            "cumulativeProcessRecords": self.history_policy["cumulativeProcessRecords"],
                            "childrenPerParent": MAX_CHILDREN,
                            "depth": MAX_DEPTH, "events": self.history_policy["events"],
                            "traceBytes": self.history_policy["traceBytes"],
                            "historyPolicyRevision": self.history_policy["revision"],
                            "pollSeconds": POLL_SECONDS})

    def _event(self, kind, **fields):
        with self.guard:
            if self.cleanup_trace_failure is not None:
                return  # Retained FAIL; never extend a full or failed trace.
            try:
                require(self.events < self.history_policy["events"], "Descendant event bound exceeded")
                raw = (json.dumps({"event": kind, "monotonic": time.monotonic(),
                                   **fields}, sort_keys=True, separators=(",", ":")) + "\n").encode()
                require(len(raw) <= 32768 and self.bytes_written + len(raw) <= self.history_policy["traceBytes"],
                        "Descendant trace byte bound exceeded")
                written = os.write(self.fd, raw)
                self.bytes_written += written
                require(written == len(raw), "Short descendant trace write")
                self.events += 1
            except BaseException as error:
                if not self.cleanup_started:
                    raise
                # A finite evidence limit must not suppress already-witnessed
                # cleanup. Signals remain identity-checked and retained in rows.
                failure = {"type": type(error).__name__, "message": str(error)}
                if failure not in self.errors:
                    self.errors.append(failure)
                self.cleanup_trace_failure = failure
                self.cleanup_known_only = True

    def _failure(self, error):
        value = {"type": type(error).__name__, "message": str(error)}
        with self.guard:
            if value not in self.errors:
                self.errors.append(value)
                try:
                    self._event("observer-failure", failure=value)
                except BaseException:
                    pass

    def attach(self, process, command_row):
        require(self.process is None and self.thread is None, "Observer may attach to one command only")
        value = self.api.snapshot(process.pid)
        require(value is not None and value["ppid"] == self.controller["pid"]
                and value["pgid"] == process.pid
                and value["uid"] == self.controller["uid"]
                and value["ruid"] == self.controller["uid"]
                and value["executable"] is not None,
                "Popen root is not the actual new owned process/session")
        birth = value["startSeconds"] + value["startMicroseconds"] / 1000000.0
        require(command_row["startedUnix"] - 1 <= birth <= time.time() + 1,
                "Popen root birth does not join this invocation")
        self.process, self.root_pid = process, process.pid
        self.rows[process.pid] = {"first": value, "latest": value, "depth": 0,
                                  "parentWitness": self.controller, "closed": False,
                                  "signals": [], "firstObservedMonotonic": time.monotonic()}
        self.observed_order.append(process.pid)
        self.observed_groups.add(value["pgid"])
        self._event("owned-root", identity=value, parentWitness=self.controller,
                    commandStartedUnix=command_row["startedUnix"])
        self.thread = threading.Thread(target=self._observe, name="owned-darwin-descendants", daemon=True)
        self.thread.start()

    def check(self):
        with self.guard:
            require(not self.errors, "Darwin descendant observation failed: " + repr(self.errors))

    def active(self):
        with self.guard:
            return [dict(value["latest"], depth=value["depth"],
                         firstObservedMonotonic=value["firstObservedMonotonic"])
                    for value in self.rows.values() if not value["closed"]]

    def _refresh(self, pid):
        row = self.rows[pid]
        current = self.api.snapshot(pid)
        if current is None:
            if self.api.positively_absent(pid):
                if not row["closed"]:
                    row["closed"] = True
                    row["closure"] = "PROC_PIDINFO_ESRCH_AND_KILL0_ESRCH"
                    self._event("owned-pid-absent", identity=row["latest"])
                return None
            raise IdentityRace("PID absence did not confirm ESRCH: " + str(pid))
        require(lifetime(current) == lifetime(row["first"]),
                "Observed PID was reused; no signal authority: " + str(pid))
        require(current["uid"] == self.controller["uid"] and current["ruid"] == self.controller["uid"],
                "Owned process changed user identity; no signal authority")
        changed = any(current[key] != row["latest"][key]
                      for key in ("ppid", "pgid", "executable", "uid", "ruid"))
        if changed:
            self._event("owned-process-transition", previous=row["latest"], current=current,
                        originalParentWitness=row["parentWitness"])
        row["latest"] = current
        self.observed_groups.add(current["pgid"])
        return current

    def _process_record_counts(self):
        owned = len(self.rows)
        provisional = len(self.unadmitted)
        unclosed_owned = sum(not row["closed"] for row in self.rows.values())
        unresolved_provisional = sum(not row["positiveAbsence"] for row in self.unadmitted.values())
        return {"retainedOwned": owned, "retainedProvisional": provisional,
                "retainedTotal": owned + provisional,
                "unclosedOwned": unclosed_owned, "unresolvedProvisional": unresolved_provisional,
                "unclosedTotal": unclosed_owned + unresolved_provisional}

    def _require_process_capacity(self):
        # Both dictionaries retain their original records after positive absence.
        # Only a positive original closure releases an unclosed observation slot.
        # All scans are in-memory; this admission never probes or signals a PID.
        counts = self._process_record_counts()
        detail = json.dumps(counts, sort_keys=True, separators=(",", ":"))
        require(counts["retainedTotal"] < self.history_policy["cumulativeProcessRecords"],
                "Cumulative process record bound exceeded: " + detail)
        require(counts["unclosedTotal"] < MAX_PROCESSES,
                "Unclosed owned and provisional process bound exceeded: " + detail)

    def _retain_unadmitted(self, pid, *, parent_before, parent_after, child, reason,
                           absence_observation=None):
        require(pid not in self.rows and pid not in self.unadmitted,
                "A provisional child cannot replace an existing process observation")
        self._require_process_capacity()
        value = {"observed": child, "parentBefore": parent_before, "parentAfter": parent_after,
                 "reason": reason, "firstObservedMonotonic": time.monotonic(),
                 "positiveAbsence": False, "signalAuthority": False}
        if absence_observation is not None:
            value["firstAbsenceObservation"] = absence_observation
            value["lastAbsenceObservation"] = absence_observation
        self.unadmitted[pid] = value
        self._event("provisional-child-unadmitted", childPID=pid, observation=value)

    def _refresh_unadmitted(self):
        for pid, value in self.unadmitted.items():
            if value["positiveAbsence"]:
                continue  # Consume the positive result; never reprobe a closed PID.
            observation = self.api.absence_observation(pid)
            previous = value.get("lastAbsenceObservation")
            anchor = value["observed"] or value.get("firstAbsenceObservation", {}).get("bsd")
            current = observation["bsd"]
            if anchor is not None and current is not None and lifetime(anchor) != lifetime(current):
                value["identityReuseObserved"] = {"original": anchor, "current": current}
                self._failure(IdentityRace("Provisional PID was reused; no signal authority: " + str(pid)))
            # An initially unavailable identity cannot be retroactively adopted.
            # Save its first later partial identity only as a reuse-detection anchor.
            if anchor is None and current is not None:
                value.setdefault("firstLaterBSDObservation", current)
            later = value.get("firstLaterBSDObservation")
            if later is not None and current is not None and lifetime(later) != lifetime(current):
                value["identityReuseObserved"] = {"original": later, "current": current}
                self._failure(IdentityRace("Provisional PID was reused; no signal authority: " + str(pid)))
            value["lastAbsenceObservation"] = observation
            if observation["positiveAbsence"]:
                value["positiveAbsence"] = True
                value["closure"] = "PROC_PIDINFO_ESRCH_AND_KILL0_ESRCH"
                self._event("provisional-child-absent", childPID=pid, observation=observation,
                            signalAuthority=False)
            elif previous != observation:
                self._event("provisional-child-still-unresolved", childPID=pid,
                            observation=observation, signalAuthority=False)

    def _all_observed_absent(self):
        return (all(value["closed"] for value in self.rows.values())
                and all(value["positiveAbsence"] for value in self.unadmitted.values()))

    def poll(self):
        with self.guard:
            if self.cleanup_known_only:
                self._refresh_known_only()
                return
            self._refresh_unadmitted()
            queue = [pid for pid in self.observed_order if not self.rows[pid]["closed"]]
            for parent_pid in queue:
                if self.cleanup_known_only:
                    self._refresh_known_only()
                    return
                try:
                    parent_before = self._refresh(parent_pid)
                except IdentityRace as error:
                    self._event("bounded-observation-race", pid=parent_pid, detail=str(error))
                    continue
                if parent_before is None:
                    continue
                if self.cleanup_known_only:
                    self._refresh_known_only()
                    return
                for child_pid in self.api.children(parent_pid):
                    if self.cleanup_known_only:
                        self._refresh_known_only()
                        return
                    if child_pid in self.unadmitted:
                        require(not self.unadmitted[child_pid]["positiveAbsence"],
                                "A previously absent provisional PID was enumerated again; no signal authority")
                        continue  # It may only acquire positive absence, never signal authority.
                    if child_pid in self.rows:
                        continue
                    try:
                        self._require_process_capacity()
                    except BaseException as error:
                        if self.first_capacity_rejection is None:
                            # One bounded diagnostic only: this enumeration
                            # grants no identity, observation or signal authority.
                            self.first_capacity_rejection = {
                                "childPID": child_pid, "parentWitness": parent_before,
                                "snapshotAcquired": False, "signalAuthority": False,
                                "failure": str(error)}
                        raise
                    depth = self.rows[parent_pid]["depth"] + 1
                    require(depth <= MAX_DEPTH, "Owned descendant depth exceeded")
                    try:
                        child = self.api.snapshot(child_pid)
                        parent_after = self.api.snapshot(parent_pid)
                    except IdentityRace as error:
                        self._event("bounded-child-observation-race", parent=parent_pid,
                                    child=child_pid, detail=str(error))
                        continue
                    if child is None:
                        absence = self.api.absence_observation(child_pid)
                        if absence["positiveAbsence"]:
                            self._event("enumerated-child-already-absent", parent=parent_before,
                                        childPID=child_pid, absenceObservation=absence)
                        else:
                            self._retain_unadmitted(child_pid, parent_before=parent_before,
                                parent_after=parent_after, child=None,
                                reason="SNAPSHOT_UNAVAILABLE_AND_IMMEDIATE_ABSENCE_UNCONFIRMED",
                                absence_observation=absence)
                        continue
                    if parent_after is None:
                        self._event("parent-ended-before-child-admission", parent=parent_before, child=child)
                        if self.cleanup_known_only:
                            self._refresh_known_only()
                            return
                        # No signal authority is inferred. At closure this exact
                        # observed PID must have positive absence, or closure fails.
                        self._retain_unadmitted(child_pid, parent_before=parent_before,
                            parent_after=None, child=child, reason="PARENT_ENDED_BEFORE_CHILD_ADMISSION")
                        continue
                    require(lifetime(parent_after) == lifetime(parent_before)
                            and parent_after["uid"] == parent_before["uid"]
                            and child["ppid"] == parent_pid
                            and child["uid"] == self.controller["uid"]
                            and child["ruid"] == self.controller["uid"]
                            and (child["startSeconds"], child["startMicroseconds"])
                                >= (parent_before["startSeconds"], parent_before["startMicroseconds"]),
                            "Child lacks exact live parent/birth/user ownership")
                    row = {"first": child, "latest": child, "depth": depth,
                           "parentWitness": parent_before, "parentWitnessAfter": parent_after,
                           "closed": False, "signals": [], "firstObservedMonotonic": time.monotonic()}
                    self.rows[child_pid] = row
                    self.observed_order.append(child_pid)
                    self.observed_groups.add(child["pgid"])
                    queue.append(child_pid)
                    self._event("owned-descendant", identity=child, depth=depth,
                                parentBefore=parent_before, parentAfter=parent_after)

    def _observe(self):
        while not self.stop.is_set():
            try:
                if self.live is not None:
                    self.live()
                self.poll()
                if self.checkpoint is not None and not self.cleanup_started:
                    self.checkpoint(self)
            except BaseException as error:
                self._failure(error)
            self.stop.wait(POLL_SECONDS)

    def _refresh_known_only(self):
        """Refresh retained witnesses; never enumerate or adopt another PID."""
        with self.guard:
            try:
                self._refresh_unadmitted()
            except BaseException as error:
                self._failure(error)
            for pid in self.observed_order:
                if self.rows[pid]["closed"]:
                    continue
                try:
                    self._refresh(pid)
                except BaseException as error:
                    self._failure(error)

    def _cleanup_poll(self):
        # A failed growth observation is permanent evidence, not permission to
        # acquire new identities during cleanup or to claim global closure.
        with self.guard:
            if not self.cleanup_known_only and not self.errors:
                try:
                    self.poll()
                    return
                except BaseException as error:
                    self._failure(error)
            self.cleanup_known_only = True
            self._refresh_known_only()

    def before_cleanup(self):
        self.cleanup_started = True
        # Finish observation before the original owner can establish ESRCH.
        # This avoids a background reprobe after that original positive result.
        self.stop.set()
        if self.thread is not None:
            self.thread_join_attempted = True
            self.thread.join(timeout=45)
            if self.thread.is_alive():
                self._failure(ValueError("Observer/checkpoint did not stop before original cleanup"))
                return
        try:
            self._cleanup_poll()
            self._event("original-direct-group-cleanup-begins", rootPID=self.root_pid)
        except BaseException as error:
            self._failure(error)

    def _signal_one(self, pid, sig):
        row = self.rows[pid]
        before = self._refresh(pid)
        if before is None:
            return
        require(before["executable"] is not None,
                "Executable is unobserved for a live descendant; no signal")
        confirmation = self.api.snapshot(pid)
        require(confirmation is not None
                and execution(confirmation) == execution(before)
                and lifetime(confirmation) == lifetime(row["first"]),
                "PID/birth/user/executable changed immediately before signal")
        self._event("scoped-descendant-signal", signal=int(sig), identity=confirmation,
                    originalParentWitness=row["parentWitness"],
                    originalParentWitnessAfter=row.get("parentWitnessAfter"))
        try:
            os.kill(pid, sig)
            row["signals"].append({"signal": int(sig), "identity": confirmation,
                                   "monotonic": time.monotonic()})
        except ProcessLookupError:
            require(self.api.positively_absent(pid), "Signal ESRCH lacks positive absence")

    def finalize(self, *, original_direct_group_closed=False):
        if self.final is not None:
            return self.final
        self.cleanup_started = True
        self.stop.set()
        if self.thread is not None:
            if not self.thread_join_attempted:
                self.thread_join_attempted = True
                self.thread.join(timeout=45)
            if self.thread.is_alive():
                self._failure(ValueError("Observer/checkpoint did not close within its one 45-second cleanup bound"))
        require(type(original_direct_group_closed) is bool, "Original direct closure must be an actual Boolean")
        if original_direct_group_closed:
            require(self.process is not None and self.root_pid in self.rows
                    and self.process.poll() is not None,
                    "An original direct-group closure requires the actual reaped Popen root")
            self.rows[self.root_pid]["closed"] = True
            self.rows[self.root_pid]["closure"] = "ORIGINAL_OWNER_REAP_AND_POSITIVE_GROUP_ESRCH"
            self._event("original-direct-closure-consumed", rootPID=self.root_pid,
                        originalExitCode=self.process.returncode, additionalRootPIDOrGroupProbe=False)
        try:
            self._cleanup_poll()
            for sig, seconds in ((signal.SIGTERM, 10), (signal.SIGKILL, 5)):
                for pid in sorted(self.rows, key=lambda key: self.rows[key]["depth"], reverse=True):
                    if pid == self.root_pid or self.rows[pid]["closed"]:
                        continue
                    try:
                        self._signal_one(pid, sig)
                    except BaseException as error:
                        self._failure(error)
                until = time.monotonic() + seconds
                while time.monotonic() < until:
                    self._cleanup_poll()
                    if self._all_observed_absent():
                        break
                    time.sleep(POLL_SECONDS)
                if self._all_observed_absent():
                    break
            self._cleanup_poll()
        except BaseException as error:
            self._failure(error)
        unadmitted = [{**value, "pid": pid, "signalAuthority": False}
                      for pid, value in self.unadmitted.items()]
        groups = []
        for pgid in sorted(self.observed_groups):
            if pgid == self.root_pid and original_direct_group_closed:
                groups.append({"pgid": pgid, "positiveAbsence": True,
                               "source": "ORIGINAL_OWNER_REAP_AND_POSITIVE_GROUP_ESRCH",
                               "additionalProbe": False, "signalsSentToThisGroupByObserver": []})
                continue
            if pgid <= 1 or pgid == self.controller["pgid"]:
                groups.append({"pgid": pgid, "positiveAbsence": False,
                               "failure": "Observed group is not the isolated command group"})
                continue
            try:
                os.killpg(pgid, 0)
                absent = False
            except ProcessLookupError:
                absent = True
            except PermissionError:
                absent = False
            groups.append({"pgid": pgid, "positiveAbsence": absent,
                           "observationOnly": True, "signalsSentToThisGroupByObserver": []})
        with self.guard:
            self.final = {
                "schema": "darwin-witnessed-descendant-closure-v1",
                "closed": bool(self.process is not None and self.rows
                               and all(value["closed"] for value in self.rows.values())
                               and not self.errors
                               and all(value["positiveAbsence"] for value in unadmitted)
                               and all(value["positiveAbsence"] for value in groups)
                               and (self.thread is None or not self.thread.is_alive())),
                "scope": "Only actual Popen root and descendants with retained live parent/birth/user witnesses",
                "unobservedDescendantClosureClaimed": False,
                "nameOrProcessGroupAdoption": False,
                "globalProcessEnumeration": False,
                "rootPID": self.root_pid, "actualSelf": self.controller,
                "processes": [self.rows[pid] for pid in self.observed_order],
                "unadmittedObservations": unadmitted, "observedGroups": groups,
                "processRecordAccounting": {**self._process_record_counts(),
                    "unclosedLimit": MAX_PROCESSES,
                    "cumulativeLimit": self.history_policy["cumulativeProcessRecords"],
                    "closedRecordsEvicted": False, "closedPIDsReprobedForAccounting": False},
                "historyPolicy": dict(self.history_policy),
                "cleanupKnownIdentitiesOnly": self.cleanup_known_only,
                "firstUnadmittedCapacityObservation": self.first_capacity_rejection,
                "failures": list(self.errors), "tracePath": str(self.trace_path),
                "events": self.events, "traceBytes": self.bytes_written,
            }
            try:
                self._event("witnessed-descendant-closure", closed=self.final["closed"],
                            observedProcesses=len(self.rows), failures=self.errors)
            finally:
                # Never close/reuse a descriptor while an unresolved observer
                # thread could still write it. Such a run remains failed.
                stopped = self.thread is None or not self.thread.is_alive()
                if stopped:
                    os.close(self.fd)
                self.final["traceDescriptorClosed"] = stopped
                self.final["events"] = self.events
                self.final["traceBytes"] = self.bytes_written
                self.final["cleanupTraceFailure"] = self.cleanup_trace_failure
                self.final["failures"] = list(self.errors)
                self.final["closed"] = self.final["closed"] and not self.errors
            return self.final
