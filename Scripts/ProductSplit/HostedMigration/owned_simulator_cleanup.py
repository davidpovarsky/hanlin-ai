"""Fail-closed, shutdown-only cleanup for a proven original-engine device.

This module does not change either engine or infer Simulator lifetime from a
process group. It is new hosted infrastructure, pending its own root release.
"""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import selectors
import signal
import stat
import subprocess
import time


CLEANUP_BOUNDS = {
    "ownershipSnapshotSeconds": 45,
    "cleanupTotalSeconds": 180,
    "eachCommandSeconds": 30,
    "ownedStopGraceSeconds": [5, 5],
    "eachCommandOutputBytes": 1048576,
    "phaseProofBytes": 8388608,
    "terminalReserveBytes": 262144,
    "cleanupOnlyFreeBytes": 67108864,
    "sourceJournalBytes": 4194304,
    "action": "SHUTDOWN_EXACT_PROVEN_UDID_ONLY_NO_DELETE_OR_ERASE",
}
UUID = re.compile(r"[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}")


def require(value, message):
    if not value:
        raise RuntimeError(message)


def native_identity(value):
    return (value.st_dev, value.st_ino, value.st_mode, value.st_uid,
            value.st_gid, value.st_size, value.st_nlink,
            value.st_mtime_ns, value.st_ctime_ns)


def bounded_original(path, maximum):
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1
            and before.st_uid == os.getuid() and before.st_size <= maximum,
            "Original device evidence is not a bounded owned regular file")
    descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(descriptor, "rb") as stream:
        require(native_identity(os.fstat(stream.fileno())) == native_identity(before),
                "Original device evidence identity changed before read")
        raw = stream.read(maximum + 1)
        require(len(raw) <= maximum
                and native_identity(os.fstat(stream.fileno())) == native_identity(before),
                "Original device evidence changed or exceeded its bound")
    require(native_identity(path.lstat()) == native_identity(before),
            "Original device evidence changed after read")
    return raw, {"path": str(path), "bytes": len(raw),
                 "sha256": hashlib.sha256(raw).hexdigest()}


def devices(raw):
    document = json.loads(raw)
    result = {}
    for runtime, rows in document["devices"].items():
        for row in rows:
            identifier = row["udid"]
            require(UUID.fullmatch(identifier) and identifier not in result,
                    "Device inventory has an invalid or duplicated UUID")
            result[identifier] = {**row, "runtimeIdentifier": runtime}
    return result


def original_creation(engine_evidence, expected_name, expected_runtime):
    raw, journal = bounded_original(engine_evidence / "commands.jsonl",
                                    CLEANUP_BOUNDS["sourceJournalBytes"])
    rows = [json.loads(line) for line in raw.decode().splitlines()]
    creates = [row for row in rows if row.get("argv", [])[:3] == ["xcrun", "simctl", "create"]]
    require(len(creates) == 1, "No unique original simctl-create completion")
    row = creates[0]
    argv = row["argv"]
    require(len(argv) == 6 and argv[3] == expected_name and argv[5] == expected_runtime
            and row.get("exit") == 0 and row.get("log") == "created-simulator.txt",
            "Original create event does not bind this exact engine/device scope")
    output, proof = bounded_original(engine_evidence / "created-simulator.txt", 128)
    identifier = output.decode("ascii").strip()
    require(UUID.fullmatch(identifier) and row.get("sha256") == proof["sha256"],
            "Original returned UUID does not match its completed create event")
    return {"udid": identifier, "name": expected_name,
            "deviceTypeIdentifier": argv[4], "runtimeIdentifier": expected_runtime,
            "journal": journal, "output": proof, "event": row}


class DeviceLifecycle:
    def __init__(self, owner, phase, cwd, engine_evidence, expected_name, runtime,
                 env, expected_xcrun, installed_tool, free_bytes, stop_observation):
        self.owner, self.phase, self.cwd = owner, phase, Path(cwd)
        self.engine_evidence = Path(engine_evidence)
        self.expected_name, self.runtime = expected_name, runtime
        self.env, self.free_bytes = env, free_bytes
        self.installed_tool, self.expected_xcrun = installed_tool, expected_xcrun
        self.stop_observation = stop_observation
        self.xcrun = expected_xcrun["path"]
        self.ps = installed_tool("/bin/ps")
        self.root = owner.evidence / (phase + "-owned-device")
        self.root.mkdir(exist_ok=False)
        self.before = None
        self.commands = []
        self.helper_handles = []
        self.value = {"schema": 1, "phase": phase, "status": "NOT_COMPLETED",
                      "bounds": CLEANUP_BOUNDS, "shutdownInvocations": 0,
                      "deleteInvocations": 0, "eraseInvocations": 0,
                      "processScope": "Actual engine/helper reaping and fresh owned PGID/path observations; no host-wide exclusivity claim"}

    def retained_bytes(self):
        total = 0
        for path in self.root.iterdir():
            value = path.lstat()
            require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1
                    and value.st_uid == os.getuid(), "Unexpected cleanup proof node")
            total += value.st_size
        return total

    def write(self, name, raw, terminal=False):
        reserve = 0 if terminal else CLEANUP_BOUNDS["terminalReserveBytes"]
        require(self.retained_bytes() + len(raw) + reserve <= CLEANUP_BOUNDS["phaseProofBytes"],
                "Cleanup proof exceeds its unchanged total byte bound")
        require(self.free_bytes(self.root) >= len(raw) + CLEANUP_BOUNDS["cleanupOnlyFreeBytes"],
                "Cleanup-only proof capacity failed; native floors remain unchanged")
        path = self.root / name
        descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(descriptor, "wb") as stream:
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        require(path.read_bytes() == raw, "Cleanup proof readback differs")
        return {"path": str(path), "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}

    def command(self, label, argv, deadline, process_capture=False):
        cap = CLEANUP_BOUNDS["eachCommandSeconds"]
        require(time.monotonic() + cap + 10 <= deadline,
                "Complete bounded cleanup command and owned stop grace do not fit")
        require(self.owner.job_remaining() > cap + 10 + 600,
                "Cleanup would consume the original artifact-upload reserve")
        require(self.free_bytes(self.root) >= CLEANUP_BOUNDS["cleanupOnlyFreeBytes"],
                "Cleanup-only proof floor failed")
        require(self.retained_bytes() + CLEANUP_BOUNDS["eachCommandOutputBytes"]
                + 16384 + CLEANUP_BOUNDS["terminalReserveBytes"] <= CLEANUP_BOUNDS["phaseProofBytes"],
                "Next bounded cleanup capture does not fit its proof reserve")
        require(self.installed_tool(self.xcrun) == self.expected_xcrun
                and self.installed_tool(self.ps["path"]) == self.ps,
                "Actual cleanup tool identity changed")
        allowed = (argv == [self.xcrun, "simctl", "list", "devices", "-j"]
                   or argv == [self.ps["path"], "-axo", "pid=,ppid=,pgid=,uid=,command="]
                   or (len(argv) == 4 and argv[:3] == [self.xcrun, "simctl", "shutdown"]
                       and self.value.get("ownership", {}).get("udid") == argv[3]))
        require(allowed, "Unadmitted cleanup command")
        started = time.monotonic()
        output, child, code, reason, actions = bytearray(), None, None, None, []
        event = {"label": label, "argv": argv, "cwd": str(self.cwd), "seconds": cap,
                 "ownerStopObserved": self.stop_observation(), "startedMonotonic": started}
        self.write(label + ".intent.json", (json.dumps(event, sort_keys=True) + "\n").encode())
        try:
            child = subprocess.Popen(argv, cwd=self.cwd, env=self.env, stdin=subprocess.DEVNULL,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                     start_new_session=True)
            self.helper_handles.append(child)
            event["pid"] = child.pid
            if argv[1:3] == ["simctl", "shutdown"]:
                self.value["shutdownInvocations"] += 1
            with selectors.DefaultSelector() as selector:
                selector.register(child.stdout, selectors.EVENT_READ)
                eof = False
                while True:
                    if time.monotonic() - started >= cap or time.monotonic() >= deadline:
                        reason = "CLEANUP_COMMAND_DEADLINE"
                        break
                    if self.free_bytes(self.root) < CLEANUP_BOUNDS["cleanupOnlyFreeBytes"]:
                        reason = "CLEANUP_ONLY_PROOF_FLOOR"
                        break
                    for key, _ in selector.select(timeout=0.1):
                        block = os.read(key.fileobj.fileno(), 65536)
                        if not block:
                            selector.unregister(key.fileobj)
                            eof = True
                        elif len(output) + len(block) > CLEANUP_BOUNDS["eachCommandOutputBytes"]:
                            output.extend(block[:CLEANUP_BOUNDS["eachCommandOutputBytes"] - len(output)])
                            reason = "CLEANUP_COMMAND_OUTPUT_LIMIT"
                            break
                        else:
                            output.extend(block)
                    if reason:
                        break
                    code = child.poll()
                    if code is not None and eof:
                        break
        except BaseException as error:
            reason = reason or "CLEANUP_COMMAND_INFRASTRUCTURE_ERROR"
            event["exception"] = type(error).__name__ + ": " + str(error)
        finally:
            if child is not None and child.returncode is None:
                # Never reap the owned direct child between TERM and KILL.
                for action in (signal.SIGTERM, signal.SIGKILL):
                    try:
                        os.killpg(child.pid, action)
                        actions.append({"signal": action.name, "ownedPGID": child.pid})
                    except ProcessLookupError:
                        pass
                    if action == signal.SIGTERM:
                        until = time.monotonic() + 5
                        while time.monotonic() < until:
                            time.sleep(min(0.1, max(0, until - time.monotonic())))
                try:
                    code = child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    reason = (reason or "CLEANUP_STOP") + ":OWNED_HELPER_UNREAPED"
            elif child is not None:
                code = child.returncode
            if child is not None and child.stdout is not None:
                child.stdout.close()
        raw = bytes(output)
        if reason is None and (time.monotonic() - started > cap or time.monotonic() > deadline):
            reason = "CLEANUP_COMPLETION_OBSERVED_AFTER_DEADLINE"
        event.update(exitCode=code, stopReason=reason, stopActions=actions,
                     reaped=child is not None and child.returncode is not None,
                     durationSeconds=time.monotonic()-started,
                     stdoutBytes=len(raw), stdoutSHA256=hashlib.sha256(raw).hexdigest())
        # Keep full argv only for our fixed commands. Host ps output is inspected
        # in memory; foreign arguments are not copied into the uploaded proof.
        retained = (json.dumps({"rawBytes": len(raw), "rawSHA256": event["stdoutSHA256"],
                                "rawHostArgumentsRetained": False}, sort_keys=True) + "\n").encode() if process_capture else raw
        self.commands.append(event)
        try:
            event["output"] = self.write(label + ".log", retained)
            self.write(label + ".json", (json.dumps(event, sort_keys=True) + "\n").encode())
        except BaseException as error:
            event["proofWriteError"] = type(error).__name__ + ": " + str(error)
            raise
        require(code == 0 and reason is None and event["reaped"], "Owned cleanup command failed: " + label)
        return raw, event

    def before_launch(self):
        deadline = time.monotonic() + CLEANUP_BOUNDS["ownershipSnapshotSeconds"]
        raw, proof = self.command("before-devices", [self.xcrun, "simctl", "list", "devices", "-j"], deadline)
        self.before = devices(raw)
        require(not any(row["name"] == self.expected_name for row in self.before.values()),
                "Expected engine device name already exists; no fresh ownership is available")
        self.value["beforeInventory"] = proof["output"]
        self.value["beforeDeviceCount"] = len(self.before)

    def quiescent(self, label, deadline):
        child = self.owner.process_handles.get(self.phase)
        launches = [row for row in self.owner.launched if row["name"] == self.phase]
        require(child is not None and len(launches) == 1 and child.pid == launches[0]["pid"]
                and child.returncode is not None, "Original engine child is not proven reaped")
        require(all(helper.returncode is not None for helper in self.helper_handles),
                "A previous cleanup helper is still alive/unreaped")
        raw, event = self.command(label, [self.ps["path"], "-axo", "pid=,ppid=,pgid=,uid=,command="],
                                  deadline, process_capture=True)
        groups = {child.pid, *(helper.pid for helper in self.helper_handles)}
        conflicts = []
        paths = (str(self.cwd), str(self.engine_evidence))
        for line in raw.decode(errors="replace").splitlines():
            fields = line.strip().split(None, 4)
            require(len(fields) == 5 and all(value.isdigit() for value in fields[:4]),
                    "Incomplete fresh process ownership observation")
            pid, ppid, pgid, uid = map(int, fields[:4])
            if pid in (os.getpid(), event["pid"]):
                continue
            if pgid in groups or any(path in fields[4] for path in paths):
                conflicts.append({"pid": pid, "ppid": ppid, "pgid": pgid, "uid": uid,
                                  "matchesOwnedPath": any(path in fields[4] for path in paths)})
        self.value.setdefault("processGuards", []).append({"command": event["label"],
            "enginePID": child.pid, "engineReturnCode": child.returncode,
            "freshConflicts": conflicts, "rawObservationSHA256": event["stdoutSHA256"]})
        require(not conflicts, "An original owned group/path still has a process consumer")

    def after_engine(self):
        if self.phase not in self.owner.process_handles:
            require(not any(row["name"] == self.phase for row in self.owner.launched),
                    "Actual engine launch has no retained child handle")
            self.value["status"] = "NOT_LAUNCHED_NO_DEVICE_ACTION"
            return
        require(self.before is not None, "No actual before-device inventory")
        deadline = time.monotonic() + CLEANUP_BOUNDS["cleanupTotalSeconds"]
        self.quiescent("engine-processes-after", deadline)
        raw, event = self.command("devices-after-engine", [self.xcrun, "simctl", "list", "devices", "-j"], deadline)
        observed = devices(raw)
        try:
            ownership = original_creation(self.engine_evidence, self.expected_name, self.runtime)
        except BaseException as error:
            # A partial create can leave a real device without completed proof.
            # Name matching is sufficient to report that uncertainty, never to
            # select a shutdown target.
            self.value["unqualifiedMatchingDevices"] = [key for key, row in observed.items()
                if key not in self.before and row["name"] == self.expected_name]
            self.value["ownershipError"] = type(error).__name__ + ": " + str(error)
            raise RuntimeError("Original device creation ownership is unqualified; no shutdown") from error
        identifier = ownership["udid"]
        require(identifier not in self.before, "Original returned UUID predates this invocation")
        require(identifier in observed, "Original owned device is absent; do not infer cleanup")
        actual = observed[identifier]
        require(all(actual.get(key) == ownership[key]
                    for key in ("name", "deviceTypeIdentifier", "runtimeIdentifier"))
                and actual.get("isAvailable") is True,
                "Fresh device identity does not match the original create event")
        require(sum(row["name"] == self.expected_name for row in observed.values()) == 1,
                "Original engine device identity is ambiguous")
        self.value["ownership"] = ownership
        self.value["stateAfterEngine"] = actual["state"]
        self.value["afterEngineInventory"] = event["output"]
        if actual["state"] == "Shutdown":
            require(time.monotonic() <= deadline and self.owner.job_remaining() > 600,
                    "Owned cleanup qualification exceeded its total/upload reserve")
            self.value["status"] = "OWNED_DEVICE_ALREADY_SHUTDOWN_OBSERVED"
            return
        require(actual["state"] == "Booted", "Unknown/transitional device state; no action")
        self.quiescent("processes-before-shutdown", deadline)
        self.command("owned-shutdown", [self.xcrun, "simctl", "shutdown", identifier], deadline)
        self.quiescent("processes-after-shutdown", deadline)
        raw, event = self.command("devices-after-shutdown", [self.xcrun, "simctl", "list", "devices", "-j"], deadline)
        after = devices(raw)
        require(identifier in after and after[identifier].get("state") == "Shutdown"
                and all(after[identifier].get(key) == ownership[key]
                        for key in ("name", "deviceTypeIdentifier", "runtimeIdentifier")),
                "Exact owned device shutdown was not verified")
        require(time.monotonic() <= deadline and self.owner.job_remaining() > 600,
                "Owned cleanup qualification exceeded its total/upload reserve")
        self.value["afterShutdownInventory"] = event["output"]
        self.value["status"] = "OWNED_DEVICE_SHUTDOWN_VERIFIED_DATA_RETAINED"

    def finish(self):
        self.value["commands"] = self.commands
        self.value["ownerStopObserved"] = self.stop_observation()
        raw = (json.dumps(self.value, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()
        require(len(raw) <= CLEANUP_BOUNDS["terminalReserveBytes"], "Cleanup terminal exceeds its fixed reserve")
        proof = self.write("receipt.json", raw, terminal=True)
        return {"status": self.value["status"], "receipt": proof,
                "shutdownInvocations": self.value["shutdownInvocations"],
                "deleteInvocations": 0, "eraseInvocations": 0}


def run_native_with_cleanup(owner, phase, argv, cwd, seconds, env, floor,
                            engine_evidence, expected_name, runtime,
                            expected_xcrun, installed_tool, free_bytes, stop_observation):
    lifecycle = DeviceLifecycle(owner, phase, cwd, engine_evidence, expected_name,
        runtime, env, expected_xcrun, installed_tool, free_bytes, stop_observation)
    primary, cleanup_error, result = None, None, None
    try:
        lifecycle.before_launch()
        result = owner.run(phase, argv, cwd, seconds, env, floor)
    except BaseException as error:
        primary = error
        lifecycle.value["originalError"] = type(error).__name__ + ": " + str(error)
    finally:
        try:
            lifecycle.after_engine()
        except BaseException as error:
            cleanup_error = error
            lifecycle.value["status"] = "OWNED_DEVICE_CLEANUP_FAILED_OR_UNQUALIFIED"
            lifecycle.value["cleanupError"] = type(error).__name__ + ": " + str(error)
        try:
            owner.device_cleanup.append(lifecycle.finish())
        except BaseException as error:
            cleanup_error = cleanup_error or error
            owner.device_cleanup.append({"status": "CLEANUP_RECEIPT_NOT_DURABLE",
                "error": type(error).__name__ + ": " + str(error),
                "observedState": lifecycle.value})
    if primary is not None:
        raise primary
    require(cleanup_error is None, "Original command cleanup failed: " + str(cleanup_error))
    return result
