"""One explicit original VMM qualification inside the existing standalone POC.

This consumes authenticated local Alpine/Swipterm inputs. It is not a product
runtime, installer, benchmark, updater, or license/distribution approval.
"""
import base64
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import stat
import subprocess
import sys
import threading
import time


def _allocated_bytes_walk(root):
    """Worker-only walk: preserve pathwise regular-file st_blocks accounting."""
    root = Path(root)
    if not stat.S_ISDIR(root.lstat().st_mode):
        raise OSError("allocation root is not a real directory")

    def unavailable(error):
        raise error

    total = 0
    for directory, _, files in os.walk(root, followlinks=False, onerror=unavailable):
        for name in files:
            path = Path(directory) / name
            try:
                info = path.lstat()
            except FileNotFoundError:
                continue
            if stat.S_ISREG(info.st_mode):
                total += info.st_blocks * 512
    return total


def _allocation_worker_main():
    """Only this stdlib route runs in the disposable observation process."""
    if len(sys.argv) != 3:
        return 2
    try:
        result = {"status": "COMPLETE", "allocated_bytes": _allocated_bytes_walk(sys.argv[2])}
        code = 0
    except Exception as error:
        result = {"status": "UNAVAILABLE", "error": (type(error).__name__ + ": " + str(error))[:256]}
        code = 1
    os.write(1, (json.dumps(result, sort_keys=True) + "\n").encode("utf-8"))
    return code


# This route deliberately precedes project imports: it cannot enter run(),
# launch a guest or import the original POC dependency modules.
if __name__ == "__main__" and sys.argv[1:2] == ["--allocated-bytes-worker"]:
    raise SystemExit(_allocation_worker_main())

import candidate_identity as identity
import rehearsal_driver as retained
import run_poc as poc

PURPOSE = "internal-original-vmm-0804"
PACKAGE_REVISION = "12384d711b95fce50da5ec43acba78e3be45c0b6"
PRODUCER_REVISION = "3e36254af48c34214e739f5b5a0c09ae220a49ca"
PACKAGE_SHA = "442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf"
KERNEL_SHA = "367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad"
KERNEL_BYTES = 43258262
EXPECTED_ASSETS = {
    "LibSwipterm": (24422555, "696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8"),
    "LibSwiptermKernel": (30842714, "b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b"),
}
CHECKS = ["jitless", "rootfs_kernel_import", "vmm_boot", "guest_identity_exit", "file_roundtrip",
          "concurrent_process_barrier", "host_mount_boundary", "guest_loopback", "cancel_process",
          "suspend_resume", "shutdown", "vmm_poc"]
GiB = 1024 ** 3
LIMITS = {"maximum_owned_allocated_bytes": 2 * GiB, "maximum_owned_group_rss_bytes": 4 * GiB,
          "minimum_host_free_disk_bytes": 6 * GiB, "minimum_memory_pressure_free_percent": 20,
          "maximum_raw_log_bytes": 32 * 1024 ** 2, "sample_seconds": 1,
          "build_deadline_seconds": 180, "runtime_deadline_seconds": 180,
          "build_jobs": 2, "nice": 19, "root_archive_reservation_bytes": 0}


def require(value, message):
    if not value:
        raise RuntimeError("VMM qualification: " + message)


def read_json(path, maximum=128 * 1024):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and 0 < info.st_size <= maximum, "bounded regular JSON required: " + str(path))
    return json.loads(path.read_text(), parse_constant=lambda value: (_ for _ in ()).throw(ValueError("nonfinite " + value)))


def validate_spec(path):
    spec = read_json(path)
    require(spec.get("schema") == 1 and spec.get("purpose") == PURPOSE, "explicit VMM purpose required")
    upstream = spec.get("upstream", {})
    require(upstream.get("repository") == identity.REPOSITORY and upstream.get("revision") == PACKAGE_REVISION and
            upstream.get("producer_revision") == PRODUCER_REVISION and upstream.get("release_tag") == "0.2.2026120804" and
            upstream.get("binary_tag") == "binary.b5c4478e10b3" and upstream.get("upstream_manifest_sha256") == PACKAGE_SHA,
            "exact original published package/producer identity required")
    require(set(upstream.get("assets", {})) == set(EXPECTED_ASSETS), "original manifest declares exactly two assets")
    for name, (size, sha) in EXPECTED_ASSETS.items():
        asset = upstream["assets"][name]
        require(asset.get("bytes") == size and asset.get("sha256") == sha and asset.get("source_path") and
                asset.get("url") == "https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/" + name + ".xcframework.zip",
                "authenticated local asset identity changed")
    require(spec.get("kernel", {}).get("sha256") == KERNEL_SHA and spec["kernel"].get("bytes") == KERNEL_BYTES and
            spec["kernel"].get("release") == "7.3.8-0-virt", "exact signed original Alpine kernel package required")
    for name in ("index_authentication", "package_authentication"):
        evidence = spec[name]
        require(identity.digest(Path(evidence["path"])) == evidence["sha256"], "closed authentication evidence changed")
    index = read_json(Path(spec["index_authentication"]["path"]))
    package = read_json(Path(spec["package_authentication"]["path"]))
    require(index.get("rc") == 0 and index.get("stdout") == "Verified OK\n", "index RSA authentication did not pass")
    require(package.get("status") == "SOURCE_LAYOUT_AUTHENTICATED_NOT_BOOTED" and
            package.get("package", {}).get("sha256") == KERNEL_SHA and package["package"].get("sizeBytes") == KERNEL_BYTES and
            package.get("packageSignature", {}).get("rc") == 0 and package["packageSignature"].get("stdout") == "Verified OK\n",
            "package signature/identity authentication did not pass")
    checks = package["checks"]
    require(checks["indexControlChecksum"]["actual"] == checks["indexControlChecksum"]["expected"] and
            checks["signedDataHash"]["actual"] == checks["signedDataHash"]["expected"] and
            checks.get("requiredModulesPresent") is True and checks.get("imageHeaderMatchesOriginalSourcePredicate") is True,
            "signed payload and source-layout evidence incomplete")
    return spec


# New observer sub-budgets, not historical or Mac/APFS-calibrated limits.
# They bound parent polling/reap waits; process startup and unrelated I/O do
# not acquire a universal OS-level deadline or prove the 16-second thread join.
ALLOCATION_OBSERVATION_SECONDS = 1.0
ALLOCATION_REAP_SECONDS = 1.0
ALLOCATION_MAX_RESPONSE_BYTES = 4096
_ALLOCATION_OBSERVER_LOCK = threading.Lock()
_ALLOCATION_OBSERVER_FAILURE = None


class AllocationObservationError(RuntimeError):
    def __init__(self, observation):
        self.observation = observation
        super().__init__("allocation observation " + observation["status"])


def _poll_allocation_child(observation):
    if observation["child_reaped"] or observation.get("ownership_unavailable"):
        return
    try:
        pid, status = os.waitpid(observation["pid"], os.WNOHANG)
        if pid == observation["pid"]:
            if os.WIFEXITED(status):
                returncode = os.WEXITSTATUS(status)
            elif os.WIFSIGNALED(status):
                returncode = -os.WTERMSIG(status)
            else:
                observation["errors"].append("nonterminal allocation observer waitpid status")
                return
            observation["child_returncode"] = returncode
            observation["child_reaped"] = True
        elif pid != 0:
            raise RuntimeError("unexpected allocation observer waitpid result")
    except (OSError, RuntimeError) as error:
        observation["ownership_unavailable"] = True
        observation["errors"].append("waitpid: " + str(error)[:512])


def _reap_allocation_child(observation):
    """Never signal a reaped/lost PID and never wait without a deadline."""
    if observation["pid"] is None:
        return
    _poll_allocation_child(observation)
    if observation["child_reaped"] or observation.get("ownership_unavailable"):
        return
    deadline = time.monotonic() + ALLOCATION_REAP_SECONDS
    try:
        # This is the actual unreaped direct child, not a process discovered by
        # name or a guest/process group. The worker never starts descendants.
        os.kill(observation["pid"], signal.SIGKILL)
        observation["signals"].append({"pid": observation["pid"], "signal": int(signal.SIGKILL)})
    except ProcessLookupError:
        pass  # Exit is not a reaping/closure claim; waitpid must still confirm.
    except OSError as error:
        observation["errors"].append("kill: " + str(error)[:512])
    while not observation["child_reaped"] and not observation.get("ownership_unavailable"):
        _poll_allocation_child(observation)
        remaining = deadline - time.monotonic()
        if observation["child_reaped"] or remaining <= 0:
            break
        time.sleep(min(0.01, remaining))


def allocated_bytes(root, *, timeout=ALLOCATION_OBSERVATION_SECONDS, stopped=None):
    """Return an integer only for a complete, naturally exited/reaped worker."""
    global _ALLOCATION_OBSERVER_FAILURE
    if type(timeout) not in (int, float) or not math.isfinite(timeout) or not 0 < timeout <= ALLOCATION_OBSERVATION_SECONDS:
        raise ValueError("allocation observation can only tighten the one-second sub-budget")
    observation = {"status": "UNAVAILABLE", "pid": None, "child_reaped": None, "child_returncode": None,
                   "observation_seconds": timeout, "reap_seconds": ALLOCATION_REAP_SECONDS,
                   "received_bytes": 0, "signals": [], "errors": []}
    if not _ALLOCATION_OBSERVER_LOCK.acquire(blocking=False):
        observation["status"] = "BUSY"
        raise AllocationObservationError(observation)
    read_fd = write_fd = None
    pending = None
    result = None
    started = time.monotonic()
    deadline = started + timeout
    try:
        if _ALLOCATION_OBSERVER_FAILURE is not None:
            observation = dict(_ALLOCATION_OBSERVER_FAILURE, subsequent_call_refused=True)
            raise AllocationObservationError(observation)
        if stopped is not None and stopped.is_set():
            observation["status"] = "CANCELLED"
        else:
            # No root resolve/stat/walk runs in this thread. Process startup
            # itself is not claimed interruptible by the polling deadline.
            if not os.path.isabs(sys.executable) or not os.path.isabs(__file__):
                raise RuntimeError("absolute existing interpreter and observer source required")
            read_fd, write_fd = os.pipe()
            if min(read_fd, write_fd) <= 2:
                raise RuntimeError("normal standard descriptors required for observer pipe")
            os.set_blocking(read_fd, False)
            actions = [(os.POSIX_SPAWN_OPEN, 0, "/dev/null", os.O_RDONLY, 0),
                       (os.POSIX_SPAWN_DUP2, write_fd, 1), (os.POSIX_SPAWN_DUP2, write_fd, 2),
                       (os.POSIX_SPAWN_CLOSE, read_fd), (os.POSIX_SPAWN_CLOSE, write_fd)]
            observation["pid"] = os.posix_spawn(
                sys.executable, [sys.executable, "-I", "-S", "-B", __file__, "--allocated-bytes-worker", os.fspath(root)],
                {"PATH": "/usr/bin:/bin", "LC_ALL": "C"}, file_actions=actions)
            observation["child_reaped"] = False
            os.close(write_fd)
            write_fd = None
            data = bytearray()
            eof = False
            while True:
                if stopped is not None and stopped.is_set():
                    observation["status"] = "CANCELLED"
                    break
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    observation["status"] = "TIMEOUT"
                    break
                if not eof:
                    try:
                        block = os.read(read_fd, ALLOCATION_MAX_RESPONSE_BYTES + 1 - len(data))
                    except BlockingIOError:
                        block = None
                    if block == b"":
                        eof = True
                    elif block is not None:
                        data.extend(block)
                        observation["received_bytes"] = len(data)
                        if len(data) > ALLOCATION_MAX_RESPONSE_BYTES:
                            observation["status"] = "PROTOCOL_ERROR"
                            observation["errors"].append("observer response exceeds its fixed bound")
                            break
                _poll_allocation_child(observation)
                if observation.get("ownership_unavailable"):
                    break
                if eof and observation["child_reaped"]:
                    try:
                        value = json.loads(data.decode("utf-8"))
                        if (type(value) is dict and set(value) == {"status", "allocated_bytes"} and
                                value["status"] == "COMPLETE" and type(value["allocated_bytes"]) is int and
                                value["allocated_bytes"] >= 0 and observation["child_returncode"] == 0):
                            result = value["allocated_bytes"]
                            observation["status"] = "COMPLETE"
                        elif (type(value) is dict and set(value) == {"status", "error"} and
                              value["status"] == "UNAVAILABLE" and type(value["error"]) is str and
                              len(value["error"]) <= 512 and observation["child_returncode"] == 1):
                            observation["errors"].append(value["error"])
                        else:
                            raise ValueError("response/exit do not prove a complete allocation measurement")
                    except (UnicodeError, ValueError, TypeError) as error:
                        observation["status"] = "PROTOCOL_ERROR"
                        observation["errors"].append(str(error)[:512])
                    break
                time.sleep(min(0.01, max(0, deadline - time.monotonic())))
    except BaseException as error:
        pending = error
        if not isinstance(error, AllocationObservationError):
            observation["errors"].append((type(error).__name__ + ": " + str(error))[:512])
    finally:
        if not observation.get("subsequent_call_refused"):
            try:
                _reap_allocation_child(observation)
            except BaseException as error:
                observation["errors"].append("reap: " + (type(error).__name__ + ": " + str(error))[:512])
                if pending is None:
                    pending = error
            for fd in (read_fd, write_fd):
                if fd is not None:
                    try:
                        os.close(fd)
                    except OSError as error:
                        observation["errors"].append("pipe close: " + str(error)[:512])
            observation["elapsed_seconds"] = time.monotonic() - started
            if observation["pid"] is not None and observation["child_reaped"] is not True:
                observation["status"] = "CLEANUP_UNRESOLVED"
                _ALLOCATION_OBSERVER_FAILURE = observation
            elif observation["status"] == "COMPLETE" and (pending is not None or observation["errors"]):
                observation["status"] = "UNAVAILABLE"
        _ALLOCATION_OBSERVER_LOCK.release()
    if pending is not None and not isinstance(pending, Exception):
        raise pending
    if observation["status"] == "COMPLETE" and pending is None and not observation["errors"]:
        return result
    raise AllocationObservationError(observation) from pending


def record_final_storage(work, state, *, allocation_key="owned_allocated_bytes"):
    """Retain unavailable final telemetry without replacing the body's error."""
    errors = []
    try:
        state[allocation_key] = allocated_bytes(work)
    except BaseException as error:
        state[allocation_key] = None
        item = {"field": allocation_key, "error": type(error).__name__ + ": " + str(error)}
        if isinstance(error, AllocationObservationError):
            item["allocation_observation"] = error.observation
        errors.append(item)
    if _ALLOCATION_OBSERVER_FAILURE is not None:
        state["free_disk_bytes"] = None
        errors.append({"field": "free_disk_bytes", "error": "not probed after unresolved allocation observer"})
    else:
        try:
            state["free_disk_bytes"] = shutil.disk_usage(work).free
        except BaseException as error:
            state["free_disk_bytes"] = None
            errors.append({"field": "free_disk_bytes", "error": type(error).__name__ + ": " + str(error)})
    if errors:
        state["status"] = "FAILED"
        state.setdefault("final_telemetry_errors", []).extend(errors)


def processes(timeout=3):
    value = subprocess.run(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,command="],
                           capture_output=True, text=True, timeout=timeout, env={"PATH": "/usr/bin:/bin", "LC_ALL": "C"})
    require(value.returncode == 0, "owned-process telemetry unavailable")
    result = {}
    for line in value.stdout.splitlines():
        fields = line.split(None, 9)
        if len(fields) == 10:
            result[int(fields[0])] = {"pid": int(fields[0]), "ppid": int(fields[1]), "pgid": int(fields[2]),
                                     "rss_bytes": int(fields[3]) * 1024, "started": " ".join(fields[4:9]), "command": fields[9]}
    return result


def process_identity(pid, timeout=0.5):
    """Independent small lookup used when a full process-table snapshot fails."""
    value = subprocess.run(["/bin/ps", "-p", str(pid), "-o", "pid=,lstart="],
                           capture_output=True, text=True, timeout=timeout,
                           env={"PATH": "/usr/bin:/bin", "LC_ALL": "C"})
    if value.returncode == 1 and not value.stdout.strip():
        return None
    fields = value.stdout.split()
    require(value.returncode == 0 and len(fields) == 6 and int(fields[0]) == pid,
            "targeted cleanup identity lookup unavailable")
    return {"pid": pid, "started": " ".join(fields[1:])}


def memory_pressure():
    command = ["/usr/bin/memory_pressure"]
    value = subprocess.run(command, capture_output=True, text=True, timeout=5)
    match = re.search(r"System-wide memory free percentage:\s*(\d+)%", value.stdout)
    require(value.returncode == 0 and match, "memory-pressure telemetry unavailable")
    return {"command": command, "stdout": value.stdout, "stderr": value.stderr, "exit": value.returncode,
            "free_percent": int(match.group(1))}


def owned_descendants(table, owner, known):
    """Track actual parentage, including an observed child that creates a new session."""
    current = table.get(owner["pid"])
    roots = set()
    if current and all(current[key] == owner[key] for key in ("pid", "ppid", "pgid", "started")):
        roots.add(owner["pid"])
    for pid, recorded in known.items():
        item = table.get(pid)
        if item and item["started"] == recorded["started"]:
            roots.add(pid)
    changed = True
    while changed:
        changed = False
        for pid, item in table.items():
            if pid not in roots and item["ppid"] in roots:
                roots.add(pid)
                known[pid] = item
                changed = True
    return [table[pid] for pid in sorted(roots)]


def cleanup_owned(process, owner, known):
    """Freeze observed owned ancestry, terminate it, and retain a bounded recheck."""
    report = {"started_at": poc.utc_now(), "signals": [], "errors": [], "remaining": [], "complete": False,
              "primary_deadline_seconds": 8, "frozen_fallback_deadline_seconds": 4}
    deadline = time.monotonic() + 8
    observed = dict(known)
    frozen = {}

    def snapshot():
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise RuntimeError("bounded cleanup deadline reached")
        return processes(timeout=min(2, remaining))

    def leader_signal(number):
        if process is None:
            return
        # poll/getpgid/signal all belong inside the race guard. A disappearing
        # leader must never prevent independently observed child cleanup.
        try:
            if process.poll() is not None:
                return
            if os.getpgid(process.pid) == process.pid:
                os.killpg(process.pid, number)
                report["signals"].append({"group": process.pid, "signal": number})
            else:
                process.send_signal(number)
                report["signals"].append({"actual_popen_pid": process.pid, "signal": number})
        except ProcessLookupError:
            report["leader_disappeared"] = True
        except OSError as error:
            report["errors"].append("leader signal: " + str(error))

    def individual_signal(item, number):
        try:
            os.kill(item["pid"], number)
            report["signals"].append({"pid": item["pid"], "started": item["started"], "signal": number})
            if number == signal.SIGSTOP:
                frozen[item["pid"]] = item
        except ProcessLookupError:
            pass
        except OSError as error:
            report["errors"].append("descendant signal: " + str(error))

    leader_signal(signal.SIGSTOP)
    try:
        if owner is None:
            report["errors"].append("no verified ancestry sample; only the actual Popen group can be terminated")
        else:
            previous = set()
            # Freeze discovered matching parents before taking the final ancestry
            # snapshot, including observed descendants in independent sessions.
            for _ in range(3):
                table = snapshot()
                current = owned_descendants(table, owner, observed)
                identities = {(item["pid"], item["started"]) for item in current}
                for item in current:
                    individual_signal(item, signal.SIGSTOP)
                if identities == previous:
                    break
                previous = identities
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        report["errors"].append("freeze discovery: " + str(error))
    finally:
        # This always executes, even if telemetry disappears during cleanup.
        leader_signal(signal.SIGKILL)
    try:
        if owner is not None:
            table = snapshot()
            current = owned_descendants(table, owner, observed)
            for item in current:
                individual_signal(item, signal.SIGKILL)
            # Never claim disappearance based solely on sending SIGKILL.
            while True:
                table = snapshot()
                report["remaining"] = owned_descendants(table, owner, observed)
                report["last_recheck_at"] = poc.utc_now()
                if not report["remaining"]:
                    report["complete"] = not report["errors"]
                    break
                time.sleep(min(0.1, max(0, deadline - time.monotonic())))
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        report["errors"].append("post-signal verification: " + str(error))
    # A later full-table failure/deadline must not skip successfully frozen
    # cross-session descendants. Preserve their identities outside that snapshot
    # path and use separately bounded targeted lookups before any fallback signal.
    fallback_deadline = time.monotonic() + 4
    fallback = []
    for item in frozen.values():
        record = {"pid": item["pid"], "started": item["started"], "status": "UNVERIFIED"}
        fallback.append(record)
        try:
            remaining = fallback_deadline - time.monotonic()
            require(remaining > 0, "frozen-descendant cleanup deadline reached")
            current = process_identity(item["pid"], timeout=min(0.5, remaining))
            if current is None or current["started"] != item["started"]:
                record["status"] = "ORIGINAL_IDENTITY_GONE"
                continue
            individual_signal(item, signal.SIGKILL)
            while True:
                remaining = fallback_deadline - time.monotonic()
                require(remaining > 0, "frozen-descendant recheck deadline reached")
                current = process_identity(item["pid"], timeout=min(0.5, remaining))
                if current is None or current["started"] != item["started"]:
                    record["status"] = "TERMINATED_RECHECKED"
                    break
                time.sleep(min(0.1, remaining))
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            record["error"] = str(error)
            report["errors"].append("frozen identity cleanup: " + str(error))
    report["frozen_cleanup"] = fallback
    report["unresolved_frozen"] = [item for item in fallback if item["status"] == "UNVERIFIED"]
    report["complete"] = report["complete"] and not report["errors"] and not report["unresolved_frozen"]
    report["finished_at"] = poc.utc_now()
    report["observed_identities"] = list(observed.values())
    return report


def effective_limits(overrides):
    result = dict(LIMITS)
    for key, value in (overrides or {}).items():
        require(key in ("maximum_owned_allocated_bytes", "maximum_owned_group_rss_bytes", "minimum_host_free_disk_bytes") and
                type(value) is int and value > 0, "unsupported resource override")
        require(value >= LIMITS[key] if key.startswith("minimum_") else value <= LIMITS[key],
                "caller can only tighten shared watchdog limits")
        result[key] = value
    return result


def guarded_invoke(command, work, env, timeout, stem, *, limits=None, cancellation_requested=None):
    """Reuse the original POC process launcher; monitor only its freshly owned group."""
    stopped = threading.Event()
    limits = effective_limits(limits)
    state = {"reason": None, "samples": 0, "owned_identity": None, "known_descendants": {}, "limits": limits}
    launched = {"process": None}
    running = work / "receipts" / (stem + "-running.json")
    samples_path = work / "receipts" / (stem + "-resources.jsonl")

    def terminate_owned():
        state["cleanup"] = cleanup_owned(launched["process"], state["owned_identity"], state["known_descendants"])
        if not state["cleanup"]["complete"]:
            state["reason"] = state["reason"] or "owned_cleanup_not_verified"

    def monitor():
        failures = 0
        next_memory = 0.0
        with samples_path.open("x") as output:
            while not stopped.wait(0.1 if state["owned_identity"] is None else limits["sample_seconds"]):
                sample = {"at": poc.utc_now()}
                try:
                    if not running.exists():
                        continue
                    receipt = read_json(running)
                    pid = receipt["owned_pid"]
                    table = processes()
                    current = table.get(pid)
                    if current is None:
                        continue  # Launcher may have already reaped this completed operation.
                    require(current["ppid"] == os.getpid() and current["pgid"] == pid,
                            "resource monitor did not find this launcher's own process group")
                    if state["owned_identity"] is None:
                        state["owned_identity"] = current
                    require(all(current[key] == state["owned_identity"][key] for key in ("pid", "ppid", "pgid", "started")),
                            "owned process identity changed")
                    group = owned_descendants(table, state["owned_identity"], state["known_descendants"])
                    sample.update(owned_processes=group, group_rss_bytes=sum(item["rss_bytes"] for item in group),
                                  owned_allocated_bytes=allocated_bytes(work, stopped=stopped), free_disk_bytes=shutil.disk_usage(work).free)
                    log_bytes = sum(p.stat().st_size for p in (work / "receipts").glob("*.log"))
                    sample["raw_log_bytes"] = log_bytes
                    if sample["group_rss_bytes"] > limits["maximum_owned_group_rss_bytes"]:
                        state["reason"] = "owned_group_RSS_limit"
                    elif sample["owned_allocated_bytes"] > limits["maximum_owned_allocated_bytes"]:
                        state["reason"] = "owned_allocated_storage_limit"
                    elif sample["free_disk_bytes"] < limits["minimum_host_free_disk_bytes"]:
                        state["reason"] = "host_free_disk_reserve"
                    elif log_bytes > limits["maximum_raw_log_bytes"]:
                        state["reason"] = "raw_log_size_limit"
                    if time.monotonic() >= next_memory:
                        sample["memory_pressure"] = memory_pressure()
                        if sample["memory_pressure"]["free_percent"] < limits["minimum_memory_pressure_free_percent"]:
                            state["reason"] = "host_memory_pressure_reserve"
                        next_memory = time.monotonic() + 5
                    failures = 0
                    state["samples"] += 1
                    if cancellation_requested is not None:
                        try:
                            request = cancellation_requested()
                            require(request is None or type(request) is bool or
                                    (type(request) is str and request in ("SIGTERM", "campaign_deadline")),
                                    "invalid caller cancellation callback result")
                            if request:
                                sample["caller_cancellation_request"] = request
                                state["caller_cancellation_request"] = request
                                state["reason"] = state["reason"] or "caller_cancellation_requested"
                        except BaseException as error:
                            sample["caller_cancellation_callback_error"] = type(error).__name__ + ": " + str(error)[:512]
                            state["caller_cancellation_callback_error"] = sample["caller_cancellation_callback_error"]
                            state["reason"] = state["reason"] or "caller_cancellation_callback_error"
                except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
                    failures += 1
                    sample["telemetry_error"] = str(error)
                    if failures >= 2:
                        state["reason"] = "two_consecutive_resource_telemetry_failures"
                    if isinstance(error, AllocationObservationError):
                        sample["allocation_observation"] = error.observation
                        state["allocation_observation_error"] = error.observation
                        if error.observation["status"] == "CLEANUP_UNRESOLVED":
                            state["reason"] = "allocation_observer_cleanup_unresolved"
                output.write(json.dumps(sample, sort_keys=True) + "\n")
                output.flush()
                if state["reason"]:
                    try:
                        terminate_owned()
                    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
                        state["termination_error"] = str(error)
                    break

    thread = threading.Thread(target=monitor, name="owned-vmm-resource-watchdog", daemon=True)
    thread.start()
    invocation_finished = False
    try:
        result = poc.invoke(command, work, env, timeout, stem,
                            on_start=lambda process: launched.__setitem__("process", process))
        invocation_finished = True
    finally:
        stopped.set()
        thread.join(timeout=16)
        state["thread_closed"] = not thread.is_alive()
        try:
            if state["thread_closed"] and state["owned_identity"]:
                remaining = owned_descendants(processes(), state["owned_identity"], state["known_descendants"])
                if remaining:
                    state["reason"] = state["reason"] or "owned_descendants_remaining_after_launcher_exit"
                    state["remaining_before_cleanup"] = remaining
                    if "cleanup" not in state:
                        terminate_owned()
        except (OSError, RuntimeError, subprocess.SubprocessError) as error:
            state["reason"] = state["reason"] or "final_owned_process_telemetry_failed"
            state["cleanup_error"] = str(error)
        if invocation_finished and not state["reason"] and state["thread_closed"] and state["samples"] > 0:
            final_storage = {}
            record_final_storage(work, final_storage)
            state["final_storage"] = final_storage
            if final_storage.get("final_telemetry_errors"):
                state["reason"] = "final_storage_telemetry_failed"
            elif (final_storage["owned_allocated_bytes"] > limits["maximum_owned_allocated_bytes"] or
                  final_storage["free_disk_bytes"] < limits["minimum_host_free_disk_bytes"]):
                state["reason"] = "final_storage_reserve_exceeded"
        state["samples_sha256"] = poc.digest(samples_path)
        poc.write_json(work / "receipts" / (stem + "-resource-summary.json"), state)
    require(not state["reason"] and state["thread_closed"] and state["samples"] > 0, "resource watchdog did not close with available evidence")
    require(state["final_storage"]["owned_allocated_bytes"] <= limits["maximum_owned_allocated_bytes"] and
            state["final_storage"]["free_disk_bytes"] >= limits["minimum_host_free_disk_bytes"], "final storage reserve exceeded")
    return result


def link_proof(work, binary):
    linkmap = work / "receipts/vmm-link.map"
    require(linkmap.is_file() and 0 < linkmap.stat().st_size < 16 * 1024 ** 2, "bounded native link map missing")
    text = linkmap.read_text()
    nm = identity.command(["/usr/bin/nm", "-a", str(binary)], work)
    libraries = identity.command(["/usr/bin/otool", "-L", str(binary)], work)
    poc.write_json(work / "receipts/vmm-symbols.json", nm)
    poc.write_json(work / "receipts/vmm-libraries.json", libraries)
    require("LibSwipterm" in text and "LibSwiptermKernel" not in text and "/SwiptermKernel.build/" not in text,
            "link map does not prove original SwiptermKit-only consumption")
    require(re.search(r"(?:^|\s)_swipterm_native_kernel(?:\s|$)", nm["stdout"]) is None and
            "SwiptermKernel" not in libraries["stdout"], "native-kernel payload getter/library was linked")
    result = {"status": "VERIFIED_SCOPED_ABSENCE", "binary_sha256": poc.digest(binary),
              "link_map_sha256": poc.digest(linkmap), "symbols_sha256": poc.digest(work / "receipts/vmm-symbols.json"),
              "libraries_sha256": poc.digest(work / "receipts/vmm-libraries.json"),
              "absent": ["LibSwiptermKernel archive/link-map objects", "SwiptermKernel target objects", "_swipterm_native_kernel getter"],
              "scope": "This specific executable. Common native-support code inside LibSwipterm may remain. No copyright/license/distribution conclusion."}
    poc.write_json(work / "receipts/vmm-link-proof.json", result)
    return result


def verify_rows(rows, run_id):
    require([r.get("check") for r in rows] == CHECKS and all(r.get("status") == "passed" and r.get("run_id") == run_id for r in rows),
            "VMM functional receipt is partial, failed, duplicate, or belongs to a different run")
    require(rows[0].get("enabled") is False and rows[0].get("prepared") is False and rows[0].get("fresh_root") is True,
            "fresh-root/JIT invariant missing")
    for row in rows:
        if "seconds" in row:
            require(type(row["seconds"]) in (int, float) and math.isfinite(row["seconds"]) and row["seconds"] >= 0,
                    "invalid measured duration")
    require(rows[1].get("installed_kernels") == ["7.3.8-0-virt"] and rows[1].get("kernel_apk_sha256") == KERNEL_SHA,
            "original imported kernel identity changed")
    require(rows[1].get("rootfs_sha256") == poc.ROOTFS_SHA256 and
            rows[1].get("imported_kernel_image_sha256") == "d2d937d4a37ba0684f91a39432440c29e750eff4057fafe17985388820a114ea" and
            rows[1].get("metadata_writer") == "original_LinuxRootImageBuilder_finish" and rows[1].get("apk_database_registration") is False,
            "original root/image builder scope changed")
    require(rows[2].get("selection") == "release" and rows[2].get("release") == "7.3.8-0-virt" and rows[2].get("route") == "original_VMM" and
            rows[2].get("jit_enabled") is False and rows[2].get("jit_prepared") is False, "original VMM boot receipt missing")
    expected = {3: "VMM_STDOUT\nVMM_STDERR\n7.3.8-0-virt\n3.25.0\n",
                6: "HANLIN_ALLOWED_FIXTURE\nVMM_BOUNDARIES_OK\n", 7: "VMM_LOOPBACK_OK\n", 9: "VMM_RESUMED_OK\n"}
    for index, output in expected.items():
        row = rows[index]
        raw = base64.b64decode(row["raw_output_base64"], validate=True)
        normalized = raw.decode().replace("\r\n", "\n")
        require(len(raw) <= 256 * 1024 and normalized == output and row.get("normalized_output") == output and
                hashlib.sha256(raw).hexdigest() == row.get("raw_output_sha256") and
                hashlib.sha256(output.encode()).hexdigest() == row.get("normalized_output_sha256") and
                row.get("termination") == ("exited(7)" if index == 3 else "exited(0)"), "exact output/exit evidence mismatch")
    require(rows[5].get("count") == 8 and rows[5].get("indices") == list(range(8)) and rows[5].get("all_ready_before_release") is True,
            "eight-process barrier incomplete")
    worker_bytes = base64.b64decode(rows[5]["workers_jsonl_base64"], validate=True)
    require(len(worker_bytes) <= 256 * 1024 and hashlib.sha256(worker_bytes).hexdigest() == rows[5].get("workers_jsonl_sha256"),
            "raw worker evidence changed")
    workers = [json.loads(line) for line in worker_bytes.decode().splitlines() if line]
    require(len(workers) == 8 and sorted(worker.get("index") for worker in workers) == list(range(8)), "missing or duplicate worker output")
    for worker in workers:
        output = "VMM_CONCURRENT_" + str(worker["index"]) + "_OK\n"
        raw = base64.b64decode(worker["raw_output_base64"], validate=True)
        require(raw.decode().replace("\r\n", "\n") == output and worker.get("normalized_output") == output and
                hashlib.sha256(raw).hexdigest() == worker.get("raw_output_sha256") and
                hashlib.sha256(output.encode()).hexdigest() == worker.get("normalized_output_sha256") and
                worker.get("termination") == "exited(0)" and type(worker.get("seconds")) in (int, float) and
                math.isfinite(worker["seconds"]) and worker["seconds"] >= 0, "worker output/exit/timing mismatch")
    payload = "VMM-owned-fixture-שלום\x00🍎".encode()
    require(rows[4].get("bytes") == len(payload) and rows[4].get("sha256") == hashlib.sha256(payload).hexdigest(), "file roundtrip evidence differs")
    require(rows[7].get("fixture_port_forwarding_enabled") is False and rows[7].get("fixture_port") == 38465 and
            rows[7].get("fixture_port_transports") == ["tcp", "udp"] and rows[7].get("external_network_requested") is False and
            rows[7].get("network_confinement_proven") is False, "fixture-port/loopback-only scope changed")
    require(rows[8].get("readiness_observed") is True and rows[8].get("termination_kind") == "signaled" and rows[8].get("signal") == 9,
            "cancellation receipt not the exact original SIGKILL result")
    require(all(rows[-1].get(key) is False for key in ("jit_enabled", "jit_prepared", "product_acceptance", "physical_device_acceptance",
                "distribution_allowed", "license_accepted", "security_accepted", "performance_comparison", "automatic_replay")),
            "acceptance or replay scope was broadened")


def run(args, source):
    spec = validate_spec(args.vmm_spec)
    work = args.workspace.expanduser().absolute()
    plan = {"schema": 1, "purpose": PURPOSE, "workspace": str(work), "one_explicit_runtime_boot": True,
            "upstream_package": PACKAGE_REVISION, "producer": PRODUCER_REVISION, "kernel_release": "7.3.8-0-virt",
            "original_defaults_preserved": {"virtual_guest_RAM": "half host physical RAM on macOS (8 GiB on measured 16 GiB host)",
                                             "vcpus": "min(hw.activecpu,8); not represented as a 2-CPU runtime"},
            "network": "Explicit public GitHub identity/SwiftPM source access during preparation; authenticated ZIPs seeded locally. Guest commands request loopback only.",
            "limits": LIMITS, "minimum_start_free_bytes": 8 * GiB + LIMITS["root_archive_reservation_bytes"],
            "required_checks": CHECKS, "automatic_retry": False, "product_acceptance": False, "distribution_allowed": False}
    if args.dry_run:
        print(json.dumps(plan, indent=2)); return 0
    require(platform.system() == "Darwin" and platform.machine() == "arm64", "Apple Silicon macOS required")
    require(args.rootfs_archive is not None and not work.exists() and work.resolve() == work, "new owned workspace and retained rootfs required")
    require(shutil.disk_usage(work.parent).free >= plan["minimum_start_free_bytes"], "2 GiB own allocation plus 6 GiB host reserve is unavailable")
    pressure = memory_pressure()
    require(pressure["free_percent"] >= 40, "measured memory-pressure reserve does not fit the bounded operation")
    require(not identity.command(["git", "status", "--porcelain", "--untracked-files=no"], source)["stdout"].strip(), "controller source must be committed before execution")
    source_head = identity.command(["git", "rev-parse", "HEAD"], source)["stdout"].strip()
    code = ["run_poc.py", "candidate_identity.py", "rehearsal_driver.py", "vmm_driver.py", "vmm/Package.swift", "vmm/Sources/HanlinLinuxVMMPOC/main.swift"]
    hashes = {name: poc.digest(source / name) for name in code}
    work.mkdir()
    for name in ("receipts", "verified-candidate-inputs", "Sources/HanlinLinuxVMMPOC"):
        (work / name).mkdir(parents=True)
    retained.save_new(work / ".storage-pin", {"owner": "/root/mac2_inventory", "conversation_id": "conv-ff770f81be75451e8b0afb40f1d7e7da", "purpose": PURPOSE})
    retained.save_new(work / "receipts/plan.json", plan)
    retained.save_new(work / "vmm-spec.json", spec)
    retained.save_new(work / "receipts/preflight-memory.json", pressure)
    state = {"schema": 1, "status": "FAILED", "purpose": PURPOSE, "source_commit": source_head, "source_files_sha256": hashes,
             "started_at": poc.utc_now(), "product_acceptance": False, "physical_device_acceptance": False,
             "license_accepted": False, "security_accepted": False, "distribution_allowed": False, "automatic_retry": False}
    phase = "inputs"
    signal.signal(signal.SIGTERM, lambda number, frame: (_ for _ in ()).throw(KeyboardInterrupt("owned VMM qualification terminated")))
    try:
        rootfs = work / poc.ROOTFS_NAME
        retained.copy_exact(args.rootfs_archive, rootfs, poc.ROOTFS_SHA256, poc.ROOTFS_BYTES)
        kernel = work / "linux-virt-7.3.8-r0.apk"
        retained.copy_exact(Path(spec["kernel"]["source_path"]), kernel, KERNEL_SHA, KERNEL_BYTES)
        shutil.copy2(source / "vmm/Package.swift", work / "Package.swift")
        shutil.copy2(source / "vmm/Sources/HanlinLinuxVMMPOC/main.swift", work / "Sources/HanlinLinuxVMMPOC/main.swift")
        for name, asset in spec["upstream"]["assets"].items():
            target = work / "verified-candidate-inputs" / (name + ".xcframework.zip")
            retained.copy_exact(Path(asset["source_path"]), target, asset["sha256"], asset["bytes"])
            cache = work / "spm-cache/artifacts" / re.sub(r"[^A-Za-z0-9]", "_", asset["url"])
            cache.parent.mkdir(parents=True, exist_ok=True)
            retained.copy_exact(target, cache, asset["sha256"], asset["bytes"])
        identity.remote_identity(work, spec["upstream"], "before-build")
        env = retained.environment(work)
        build = ["/usr/bin/xcrun", "swift", "build", "--package-path", str(work), "--scratch-path", str(work / "build"),
                 "--cache-path", str(work / "spm-cache"), "--config-path", str(work / "spm-config"),
                 "--security-path", str(work / "spm-security"), "-c", "release", "-j", "2",
                 "-Xlinker", "-map", "-Xlinker", str(work / "receipts/vmm-link.map")]
        phase = "build"
        guarded_invoke(["/usr/bin/nice", "-n", "19"] + build, work, env, LIMITS["build_deadline_seconds"], "vmm-build")
        discovered = subprocess.run(build + ["--show-bin-path"], cwd=work, env=env, capture_output=True, text=True, timeout=30)
        require(discovered.returncode == 0, "built executable path discovery failed")
        discovery = {"command": build + ["--show-bin-path"], "exit": discovered.returncode,
                     "stdout": discovered.stdout, "stderr": discovered.stderr}
        retained.save_new(work / "receipts/bin-discovery.json", discovery)
        binary = Path(discovery["stdout"].strip().splitlines()[-1]) / "HanlinLinuxVMMPOC"
        require(binary.resolve().is_relative_to(work), "binary escaped the owned workspace")
        phase = "consumed-identity-and-link-proof"
        # Full original manifest and both ZIP containers were authenticated above.
        # SwiftPM may omit unused binary-target extraction for this single product.
        # Only the declared SwiptermKit closure is required as consumed. This does
        # not change the unchanged full-native verifier or its existing callers.
        consumed_spec = dict(spec["upstream"], assets={"LibSwipterm": spec["upstream"]["assets"]["LibSwipterm"]})
        state["consumed_identity"] = identity.verify_consumed(work, consumed_spec, binary)
        state["consumed_scope"] = {"declared_product": "SwiptermKit", "required_binary_target": "LibSwipterm",
                                   "unused_target": "LibSwiptermKernel; exclusion requires the separate actual link proof"}
        state["link_proof"] = link_proof(work, binary)
        binary_hash = poc.digest(binary)
        fixture = work / "host-fixture"
        fixture.mkdir()
        (fixture / "allowed.txt").write_text("HANLIN_ALLOWED_FIXTURE\n")
        (work / "outside-fixture.txt").write_text("HANLIN_OUTSIDE_FIXTURE\n")
        (fixture / "escape-link").symlink_to(work / "outside-fixture.txt")
        run_id = work.name + "-original-vmm-0804"
        phase = "single-vmm-functional-run"
        time_log = work / "receipts/vmm-time.log"
        command = ["/usr/bin/nice", "-n", "19", "/usr/bin/time", "-l", "-o", str(time_log), str(binary),
                   str(rootfs), str(kernel), str(work / "guest-root"), str(fixture), run_id]
        state["execution"] = guarded_invoke(command, work, env, LIMITS["runtime_deadline_seconds"], "vmm-runtime")
        rows = [json.loads(line) for line in (work / "receipts/vmm-runtime.stdout.log").read_text().splitlines() if line.strip()]
        verify_rows(rows, run_id)
        require(poc.digest(binary) == binary_hash and all(poc.digest(source / name) == sha for name, sha in hashes.items()), "frozen binary/controller changed during execution")
        state.update(status="EXECUTED_PASS", checks=rows, check_count=len(rows), binary_sha256=binary_hash,
                     source_hashes_unchanged=True, time_log_sha256=poc.digest(time_log),
                     scope="One original JIT-disabled VMM runtime on macOS with signed Alpine linux-virt. No native-kernel product linkage, iOS, product, distribution, or performance acceptance.")
    except BaseException as error:
        state.update(failed_phase=phase, error=type(error).__name__ + ": " + str(error))
        raise
    finally:
        record_final_storage(work, state)
        state["finished_at"] = poc.utc_now()
        poc.write_json(work / "receipts/vmm-summary.json", state)
    print(json.dumps({key: state[key] for key in ("status", "scope", "check_count", "finished_at")}, indent=2))
    return 0 if state["status"] == "EXECUTED_PASS" else 1
