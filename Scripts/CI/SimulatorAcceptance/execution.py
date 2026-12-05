"""Bounded execution and real recording for the original application UI gate.

These helpers produce evidence; they do not decide whether a UI case passed.
"""
from __future__ import annotations

import datetime
import hashlib
import json
import math
import os
from pathlib import Path
import signal
import subprocess
import time


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def digest(path: Path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def write(path: Path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def deadline(args):
    # The original release gate's deadlines are deliberately unchanged.
    return 1800 if "build-for-testing" in args else 900 if "test-without-building" in args else 120


def observe_owned_group(group, *, fallback_timeout=2):
    """Read only: EPERM stays unknown unless a complete process-table read resolves it."""
    row = {"group": group, "observedAtUTC": utc(), "method": "killpg-zero"}
    try:
        os.killpg(group, 0)
        row["state"] = "PRESENT"
    except ProcessLookupError:
        row["state"] = "EMPTY"
    except PermissionError as error:
        row.update(state="UNRESOLVED", zeroSignalError=repr(error))
        try:
            command = ["/bin/ps", "-axo", "pid=,ppid=,pgid=,uid=,stat="]
            result = subprocess.run(command, capture_output=True, text=True,
                                    timeout=fallback_timeout, check=False)
            row["completeProcessTable"] = {"argv": command, "exitCode": result.returncode,
                                           "stdout": result.stdout, "stderr": result.stderr}
            if result.returncode != 0:
                return row
            table = []
            for line in result.stdout.splitlines():
                fields = line.split()
                if (len(fields) != 5 or not all(x.isdigit() for x in fields[:3])
                        or not fields[3].removeprefix("-").isdigit()):
                    row["completeProcessTable"]["parseError"] = "Unexpected process-table row"
                    return row
                table.append({"pid": int(fields[0]), "ppid": int(fields[1]),
                              "pgid": int(fields[2]), "uid": int(fields[3]), "stat": fields[4]})
            if not table:
                row["completeProcessTable"]["parseError"] = "Empty all-process observation"
                return row
            matches = [item for item in table if item["pgid"] == group]
            row.update(state="PRESENT" if matches else "EMPTY", method="complete-ps-after-EPERM",
                       matchingProcesses=matches, observedProcessCount=len(table))
        except (Exception, KeyboardInterrupt) as caught:
            row["fallbackError"] = repr(caught)
    except OSError as error:
        row.update(state="UNRESOLVED", zeroSignalError=repr(error))
    return row


def signal_owned_group(process, sig):
    """Signal the owned session even when its original leader has exited."""
    process.poll()
    try:
        group = os.getpgid(process.pid)
    except ProcessLookupError:
        # The session was created with start_new_session=True. Its descendants
        # retain this PGID after the leader exits; do not infer group emptiness.
        group = process.pid
    if group != process.pid:
        raise RuntimeError("Refusing to signal a process group not created by this runner")
    try:
        os.killpg(group, sig)
    except ProcessLookupError:
        return False
    return True


def _wait_owned_group(process, seconds):
    until = time.monotonic() + seconds
    while True:
        process.poll()
        remaining = max(0, until - time.monotonic())
        observation = observe_owned_group(process.pid, fallback_timeout=min(2, max(0.01, remaining)))
        if observation["state"] != "PRESENT" or time.monotonic() >= until:
            return observation
        time.sleep(min(0.1, max(0, until - time.monotonic())))


def finish_owned(process, first_signal=signal.SIGTERM, grace=10):
    record = {"exit_code": None, "signal_sent": False, "forced_kill": False,
              "owned_process_group": process.pid, "owned_group_status": "UNRESOLVED",
              "owned_process_group_empty": False, "started_utc": utc()}

    def send(sig):
        try:
            return signal_owned_group(process, sig)
        except PermissionError as error:
            # A denied signal is not proof that the group is absent. Retain it
            # and require the same complete, bounded observation as any exit.
            record.setdefault("signal_errors", []).append({"signal": int(sig), "error": repr(error)})
            return False

    try:
        record["signal_sent"] = send(first_signal)
        observation = _wait_owned_group(process, grace)
        if observation["state"] == "PRESENT":
            record["forced_kill"] = send(signal.SIGKILL)
            observation = _wait_owned_group(process, 10)
        record.update(exit_code=process.poll(), terminal_observation=observation,
                      owned_process_group_empty=observation["state"] == "EMPTY")
        if not record["owned_process_group_empty"] or record["exit_code"] is None:
            raise RuntimeError("Owned process group cleanup is unresolved; no further command is admitted")
        record["owned_group_status"] = "CONFIRMED_EMPTY"
        return record
    except BaseException as error:
        record["error"] = repr(error)
        error.termination = record
        raise
    finally:
        record["finished_utc"] = utc()


def _record_termination(process, record, first_signal=signal.SIGTERM, grace=10):
    try:
        record["termination"] = finish_owned(process, first_signal, grace)
    except BaseException as error:
        record["termination"] = getattr(error, "termination", {
            "owned_process_group": process.pid, "owned_group_status": "UNRESOLVED",
            "owned_process_group_empty": False, "error": repr(error)})
        raise


def logged(args, log: Path, env=None):
    log.parent.mkdir(parents=True, exist_ok=True)
    record = {"argv": [str(a) for a in args], "started_utc": utc(),
              "deadline_seconds": deadline(args), "timed_out": False}
    started = time.monotonic()
    with log.open("w", encoding="utf-8") as stream:
        process = subprocess.Popen(args, stdout=stream, stderr=subprocess.STDOUT,
                                   env=env, start_new_session=True)
        record["owned_process_group"] = process.pid
        try:
            code = process.wait(timeout=record["deadline_seconds"])
        except subprocess.TimeoutExpired:
            record["timed_out"] = True
            stream.write("\nCommand timed out; no successful execution is inferred.\n")
            code = 124
        finally:
            try:
                # Preserve immediate SIGKILL on timeout, and also drain a group
                # whose leader returned normally before its descendants.
                _record_termination(process, record,
                                    signal.SIGKILL if record["timed_out"] else signal.SIGTERM)
            finally:
                record["finished_utc"] = utc()
                record["duration_seconds"] = time.monotonic() - started
                record["process_exit_code"] = process.poll()
                write(log.with_suffix(log.suffix + ".process.json"), record)
    return code


def captured(args, *, timeout_seconds=None):
    """Bounded owned execution; callers may only tighten the original deadline."""
    limit = deadline(args)
    if timeout_seconds is not None:
        if (type(timeout_seconds) not in (int, float) or not math.isfinite(timeout_seconds)
                or not 0 < timeout_seconds <= limit):
            raise ValueError("Captured timeout must be finite, positive and no longer than the original deadline")
        limit = timeout_seconds
    record = {"argv": [str(a) for a in args], "started_utc": utc(),
              "deadline_seconds": limit, "timed_out": False}
    process = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               text=True, encoding="utf-8", start_new_session=True)
    record["owned_process_group"] = process.pid
    try:
        try:
            stdout, stderr = process.communicate(timeout=record["deadline_seconds"])
            code = process.returncode
        except subprocess.TimeoutExpired:
            record["timed_out"] = True
            _record_termination(process, record, signal.SIGKILL)
            stdout, stderr = process.communicate(timeout=10)
            code = 124
        except BaseException:
            _record_termination(process, record, signal.SIGKILL)
            raise
    finally:
        try:
            if "termination" not in record:
                _record_termination(process, record)
        finally:
            record.update(finished_utc=utc(), process_exit_code=process.returncode)
    return subprocess.CompletedProcess(args, code, stdout, stderr), record


class Recording:
    """Capture the actual owned simulator, never a substitute screenshot/video."""

    def __init__(self, device: str, folder: Path):
        self.device = device
        self.folder = folder
        self.output = folder / "screen-recording.mp4"
        self.log = folder / "screen-recording.stderr"
        self.receipt = folder / "screen-recording.json"
        self.process = None
        self.stream = None
        self.record = {"device_udid": device, "status": "NOT_STARTED",
                       "visual_review": "NOT_REVIEWED"}

    def start(self):
        if any(p.exists() for p in (self.output, self.log, self.receipt)):
            raise RuntimeError("Refusing to overwrite an existing recording or receipt")
        self.stream = self.log.open("xb")
        args = ["xcrun", "simctl", "io", self.device, "recordVideo", "--codec=h264", str(self.output)]
        self.record.update(argv=args, started_utc=utc(), started_monotonic=time.monotonic())
        try:
            self.process = subprocess.Popen(args, stdout=subprocess.DEVNULL,
                                            stderr=self.stream, start_new_session=True)
            self.record["owned_process_group"] = self.process.pid
            until = time.monotonic() + 45
            while time.monotonic() < until:
                # The file is drained by the OS, so a long test cannot fill a pipe.
                with self.log.open("rb") as stream:
                    observed = stream.read(1024 * 1024)
                if b"Recording started" in observed and self.process.poll() is None:
                    self.record.update(status="RECORDING", ready_utc=utc(), ready_monotonic=time.monotonic())
                    write(self.receipt, self.record)
                    return
                if self.process.poll() is not None:
                    raise RuntimeError("Actual simulator recording exited before readiness")
                time.sleep(0.1)
            raise RuntimeError("Actual simulator recording did not become ready within45seconds")
        except BaseException as error:
            self.record.update(status="FAILED_TO_START", error=str(error))
            try:
                if self.process is not None:
                    _record_termination(self.process, self.record, signal.SIGINT, 30)
            finally:
                self.stream.close()
                write(self.receipt, self.record)
            raise

    def finish(self):
        if self.process is None:
            raise RuntimeError("No owned recording was started")
        try:
            _record_termination(self.process, self.record, signal.SIGINT, 30)
        except BaseException as error:
            self.record.update(status="FAILED_RECORDING", error=str(error))
            raise
        finally:
            self.stream.close()
            self.record["finished_utc"] = utc()
            self.record["finished_monotonic"] = time.monotonic()
            write(self.receipt, self.record)
        valid = False
        if self.output.is_file():
            with self.output.open("rb") as stream:
                header = stream.read(12)
            self.record.update(bytes=self.output.stat().st_size, sha256=digest(self.output))
            valid = len(header) == 12 and header[4:8] == b"ftyp" and self.output.stat().st_size > 12
        valid = (valid and self.record["termination"].get("owned_process_group_empty") is True
                 and not self.record["termination"]["forced_kill"]
                 and self.record["termination"]["exit_code"] == 0)
        self.record["status"] = "CAPTURED_REQUIRES_VISUAL_REVIEW" if valid else "FAILED_RECORDING"
        write(self.receipt, self.record)
        if not valid:
            raise RuntimeError("Actual simulator recording is missing, incomplete or failed; preserve raw UI results")
