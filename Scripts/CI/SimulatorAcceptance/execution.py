"""Bounded execution and real recording for the original application UI gate.

These helpers produce evidence; they do not decide whether a UI case passed.
"""
from __future__ import annotations

import datetime
import hashlib
import json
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


def signal_owned_group(process, sig):
    """Signal only the still-running session created for this exact process."""
    if process.poll() is not None:
        return False
    try:
        group = os.getpgid(process.pid)
    except ProcessLookupError:
        return False
    if group != process.pid:
        raise RuntimeError("Refusing to signal a process group not created by this runner")
    os.killpg(group, sig)
    return True


def finish_owned(process, first_signal=signal.SIGTERM, grace=10):
    signalled = signal_owned_group(process, first_signal)
    forced = False
    try:
        code = process.wait(timeout=grace)
    except subprocess.TimeoutExpired:
        forced = signal_owned_group(process, signal.SIGKILL)
        code = process.wait(timeout=10)
    return {"exit_code": code, "signal_sent": signalled, "forced_kill": forced}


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
            # Kill the whole owned group at the original deadline. Waiting only
            # for xcodebuild can leave its compiler/test children running.
            record["termination"] = finish_owned(process, signal.SIGKILL)
            stream.write("\nCommand timed out; no successful execution is inferred.\n")
            code = 124
        except BaseException:
            record["termination"] = finish_owned(process)
            raise
        finally:
            record["finished_utc"] = utc()
            record["duration_seconds"] = time.monotonic() - started
            record["process_exit_code"] = process.poll()
            write(log.with_suffix(log.suffix + ".process.json"), record)
    return code


def captured(args):
    """Bounded owned execution when stdout needs filtering before persistence."""
    record = {"argv": [str(a) for a in args], "started_utc": utc(),
              "deadline_seconds": deadline(args), "timed_out": False}
    process = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               text=True, encoding="utf-8", start_new_session=True)
    record["owned_process_group"] = process.pid
    try:
        stdout, stderr = process.communicate(timeout=record["deadline_seconds"])
        code = process.returncode
    except subprocess.TimeoutExpired:
        record["timed_out"] = True
        record["termination"] = finish_owned(process, signal.SIGKILL)
        stdout, stderr = process.communicate(timeout=10)
        code = 124
    except BaseException:
        record["termination"] = finish_owned(process, signal.SIGKILL)
        raise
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
            if self.process is not None:
                self.record["termination"] = finish_owned(self.process, signal.SIGINT, 30)
            self.stream.close()
            write(self.receipt, self.record)
            raise

    def finish(self):
        if self.process is None:
            raise RuntimeError("No owned recording was started")
        self.record["termination"] = finish_owned(self.process, signal.SIGINT, 30)
        self.stream.close()
        self.record["finished_utc"] = utc()
        self.record["finished_monotonic"] = time.monotonic()
        valid = False
        if self.output.is_file():
            with self.output.open("rb") as stream:
                header = stream.read(12)
            self.record.update(bytes=self.output.stat().st_size, sha256=digest(self.output))
            valid = len(header) == 12 and header[4:8] == b"ftyp" and self.output.stat().st_size > 12
        valid = valid and not self.record["termination"]["forced_kill"] and self.record["termination"]["exit_code"] == 0
        self.record["status"] = "CAPTURED_REQUIRES_VISUAL_REVIEW" if valid else "FAILED_RECORDING"
        write(self.receipt, self.record)
        if not valid:
            raise RuntimeError("Actual simulator recording is missing, incomplete or failed; preserve raw UI results")
