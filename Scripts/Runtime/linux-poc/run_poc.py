#!/usr/bin/env python3
"""Run the original pinned SwiptermKit macOS POC in a new, private workspace."""

import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import signal
import subprocess
import sys
import time
import urllib.request


UPSTREAM_REVISION = "3ddefa0506f162e45c7191497f959726c9530334"
ROOTFS_NAME = "alpine-minirootfs-3.25.0-aarch64.tar.gz"
ROOTFS_URL = "https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/aarch64/" + ROOTFS_NAME
ROOTFS_SHA256 = "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672"
ROOTFS_BYTES = 4043683
PHASES = ("all", "network_and_lifecycle", "network_only", "concurrency_only", "soak")


def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def digest(path):
    value = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(chunk)
    return value.hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


class RootfsValidationError(RuntimeError):
    """Measurements of a completely staged input that failed the original pin."""

    def __init__(self, actual_sha256, actual_size):
        super().__init__("Rootfs size or SHA256 differs from the audited upstream bytes")
        self.actual_sha256 = actual_sha256
        self.actual_size = actual_size


def stage_rootfs_archive(incoming, destination):
    """Stage only the pinned rootfs, removing this call's partial file on failure."""
    owned_destination = False
    count = 0
    try:
        with destination.open("xb") as output:
            owned_destination = True
            while True:
                # One extra byte distinguishes the exact pinned input from an
                # oversized stream without writing anything beyond its bound.
                chunk = incoming.read(min(64 * 1024, ROOTFS_BYTES - count + 1))
                if not chunk:
                    break
                if len(chunk) > ROOTFS_BYTES - count:
                    raise RuntimeError("Rootfs exceeds the audited upstream byte size")
                output.write(chunk)
                count += len(chunk)
        actual_hash = digest(destination)
        actual_size = destination.stat().st_size
        if count != ROOTFS_BYTES or actual_size != ROOTFS_BYTES or actual_hash != ROOTFS_SHA256:
            raise RootfsValidationError(actual_hash, actual_size)
        return {"actual_sha256": actual_hash, "bytes": actual_size, "matches": True}
    except BaseException:
        if owned_destination:
            destination.unlink(missing_ok=True)
        raise


def invoke(command, workspace, environment, timeout, stem, *, on_start=None):
    receipts = workspace / "receipts"
    started = utc_now()
    clock = time.monotonic()
    timed_out = False
    with (receipts / (stem + ".stdout.log")).open("wb") as output, (receipts / (stem + ".stderr.log")).open("wb") as errors:
        process = subprocess.Popen(command, cwd=workspace, env=environment, stdout=output, stderr=errors, start_new_session=True)
        try:
            write_json(receipts / (stem + "-running.json"), {"started_at": started, "owned_pid": process.pid,
                       "owned_process_group": process.pid, "command": command, "timeout_seconds": timeout})
            if on_start is not None:
                on_start(process)
            process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait(timeout=5)
        except BaseException:
            if process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                process.wait(timeout=5)
            raise
    result = {
        "command": command,
        "owned_pid": process.pid,
        "owned_process_group": process.pid,
        "started_at": started,
        "finished_at": utc_now(),
        "duration_seconds": time.monotonic() - clock,
        "exit": process.returncode,
        "timed_out": timed_out,
        "timeout_seconds": timeout,
        "stdout_sha256": digest(receipts / (stem + ".stdout.log")),
        "stderr_sha256": digest(receipts / (stem + ".stderr.log")),
    }
    write_json(receipts / (stem + ".json"), result)
    if timed_out or process.returncode != 0:
        raise RuntimeError("{} failed: exit={}, timed_out={}; see {}".format(stem, process.returncode, timed_out, receipts))
    return result



def invoke_soak(command, workspace, environment, requested_seconds):
    """Watch only this native POC process group; retain every sampled/error receipt."""
    receipts = workspace / "receipts"
    stdout_path = receipts / "soak.stdout.log"
    stderr_path = receipts / "soak.stderr.log"
    samples_path = receipts / "soak.host-samples.jsonl"
    started_at = utc_now()
    started = time.monotonic()
    timeout_seconds = requested_seconds + 120
    last_progress = started
    last_size = 0
    next_sample = started
    unavailable_in_a_row = 0
    sample_count = 0
    unavailable_count = 0
    watchdog_reason = None
    max_rss_bytes = 768 * 1024 * 1024
    min_free_bytes = 2 * 1024 ** 3
    sample_environment = dict(environment, LC_ALL="C")
    with stdout_path.open("wb") as output, stderr_path.open("wb") as errors, samples_path.open("w") as samples:
        process = subprocess.Popen(command, cwd=workspace, env=environment, stdout=output, stderr=errors, start_new_session=True)
        try:
            write_json(receipts / "soak-process.json", {"at": utc_now(), "pid": process.pid, "process_group": process.pid, "command": command, "owner": "standalone-native-soak-watchdog"})
            while process.poll() is None:
                now = time.monotonic()
                size = stdout_path.stat().st_size
                if size != last_size:
                    last_progress = now
                    last_size = size
                if now - started > timeout_seconds:
                    watchdog_reason = "whole_process_deadline"
                elif now - last_progress > 45:
                    watchdog_reason = "no_native_progress_for_45_seconds"
                elif size + stderr_path.stat().st_size > 64 * 1024 ** 2:
                    watchdog_reason = "raw_log_size_limit"
                if now >= next_sample:
                    sample = {
                        "at": utc_now(), "elapsed_seconds": now - started, "pid": process.pid,
                        "system_load_1_5_15": os.getloadavg(),
                        "free_disk_bytes": shutil.disk_usage(workspace).free,
                        "native_stdout_bytes": size, "last_progress_age_seconds": now - last_progress,
                        "rss_limit_bytes": max_rss_bytes, "minimum_free_disk_bytes": min_free_bytes,
                    }
                    ps = ["ps", "-p", str(process.pid), "-o", "pid=,rss=,pcpu=,time="]
                    sample["command"] = ps
                    try:
                        value = subprocess.run(ps, text=True, capture_output=True, timeout=2, env=sample_environment)
                        sample.update(exit=value.returncode, stdout=value.stdout, stderr=value.stderr)
                        fields = value.stdout.split()
                        if value.returncode != 0 or len(fields) != 4 or int(fields[0]) != process.pid:
                            raise ValueError("bounded ps sample did not identify the owned POC process")
                        sample.update(
                            telemetry_status="available", process_rss_bytes=int(fields[1]) * 1024,
                            process_percent_cpu=float(fields[2]), process_cpu_time_display=fields[3],
                            rss_units="ps RSS KiB converted to bytes",
                        )
                        unavailable_in_a_row = 0
                        if sample["process_rss_bytes"] > max_rss_bytes:
                            watchdog_reason = "sampled_owned_process_RSS_limit"
                    except (OSError, ValueError, subprocess.SubprocessError) as error:
                        unavailable_count += 1
                        unavailable_in_a_row += 1
                        sample.update(telemetry_status="unavailable", error=str(error))
                        if process.poll() is None and unavailable_in_a_row >= 2:
                            watchdog_reason = "two_consecutive_resource_telemetry_failures"
                    if sample["free_disk_bytes"] < min_free_bytes:
                        watchdog_reason = "host_free_disk_safety_threshold"
                    samples.write(json.dumps(sample, sort_keys=True) + "\n")
                    samples.flush()
                    sample_count += 1
                    next_sample = time.monotonic() + 5
                if watchdog_reason:
                    if process.poll() is None:
                        try:
                            os.killpg(process.pid, signal.SIGTERM)
                        except ProcessLookupError:
                            pass
                        try:
                            process.wait(timeout=5)
                        except subprocess.TimeoutExpired:
                            try:
                                os.killpg(process.pid, signal.SIGKILL)
                            except ProcessLookupError:
                                pass
                            process.wait()
                    break
                time.sleep(1)
            process.wait()
        except BaseException as error:
            watchdog_reason = "watchdog_exception: " + type(error).__name__ + ": " + str(error)
        finally:
            if process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    try:
                        os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    process.wait()
    rows = []
    parse_errors = []
    for index, line in enumerate(stdout_path.read_text(errors="replace").splitlines(), 1):
        if not line.strip():
            continue
        try:
            rows.append(json.loads(line))
        except ValueError as error:
            parse_errors.append({"line": index, "error": str(error)})
    starts = [row for row in rows if row.get("check") == "soak_start"]
    finishes = [row for row in rows if row.get("check") == "soak_finish"]
    cycles = [row for row in rows if row.get("check") == "soak_cycle"]
    workers = [row for row in rows if row.get("check") == "soak_worker"]
    cancellations = [row for row in rows if row.get("check") == "soak_cancellation"]
    valid = process.returncode == 0 and watchdog_reason is None and not parse_errors
    valid = valid and len(starts) == len(finishes) == 1 and len(cycles) >= 3
    valid = valid and all(row.get("status") == "passed" for row in rows)
    valid = valid and all(row.get("cycle") == index and row.get("concurrency") == (1, 2, 4)[index % 3] for index, row in enumerate(cycles))
    valid = valid and len(workers) == sum(row.get("concurrency", 0) for row in cycles) and len(cancellations) == len(cycles)
    valid = valid and len({row.get("worker_id") for row in workers}) == len(workers)
    valid = valid and len({row.get("cycle_id") for row in cycles}) == len(cycles)
    if finishes:
        finish = finishes[-1]
        valid = valid and finish.get("runtime_live_seconds", 0) >= requested_seconds
        valid = valid and finish.get("requested_runtime_seconds") == requested_seconds
        valid = valid and finish.get("cycles_completed") == len(cycles) and finish.get("workers_completed") == len(workers)
        valid = valid and finish.get("cancellations_completed") == len(cancellations)
        valid = valid and finish.get("concurrency_levels_observed") == [1, 2, 4]
        valid = valid and finish.get("single_long_lived_runtime") is True
    result = {
        "command": command, "started_at": started_at, "finished_at": utc_now(),
        "duration_seconds": time.monotonic() - started, "exit": process.returncode,
        "pid": process.pid, "watchdog_reason": watchdog_reason, "timeout_seconds": timeout_seconds,
        "progress_timeout_seconds": 45, "max_process_rss_bytes": max_rss_bytes,
        "minimum_host_free_disk_bytes": min_free_bytes, "host_sample_count": sample_count,
        "unavailable_host_samples": unavailable_count, "native_row_count": len(rows),
        "cycle_count": len(cycles), "worker_count": len(workers), "cancellation_count": len(cancellations),
        "parse_errors": parse_errors, "native_finish": finishes[-1] if finishes else None,
        "stdout_sha256": digest(stdout_path), "stderr_sha256": digest(stderr_path),
        "host_samples_sha256": digest(samples_path), "acceptance_checks_passed": bool(valid),
        "scope": "one original native JITless runtime on macOS host, not iOS or product integration",
        "physical_device_acceptance": False, "production_integration": False,
        "performance_comparison": False, "g0_accepted": False, "g1_accepted": False,
    }
    write_json(receipts / "soak.json", result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", required=True, type=Path, help="New directory outside a production checkout; must not exist")
    parser.add_argument("--rootfs-archive", type=Path, help="Use already downloaded exact rootfs bytes instead of HTTPS download")
    parser.add_argument("--phase", choices=PHASES, default="all")
    parser.add_argument("--candidate-spec", type=Path, help="Internal all-phase probe only: explicit immutable candidate input receipt; default baseline pin remains unchanged")
    parser.add_argument("--soak-seconds", type=int, help="Soak only: 1800 through 3600 seconds of one live runtime; defaults to 1800")
    parser.add_argument("--dry-run", action="store_true", help="Print the execution plan without writing, downloading, building, or running")
    parser.add_argument("--vmm-spec", type=Path, help="One explicit internal original VMM probe; separate kernel package and SwiptermKit-only consumer")
    parser.add_argument("--pairing-spec", type=Path, help="Explicit original local0804 loopback TCP fixture; no canonical-suite replay")
    parser.add_argument("--rehearsal-spec", type=Path, help="Explicit internal 0801-to-0804-to-0801 fixture export/import rehearsal; no product update")
    parser.add_argument("--compatibility-spec", type=Path, help="Explicit ordinary original-apk and seven-tool fixture in one fresh local0804 guest")
    args = parser.parse_args()
    if args.compatibility_spec is not None:
        if args.phase != "all" or args.candidate_spec is not None or args.soak_seconds is not None or args.rehearsal_spec is not None or args.vmm_spec is not None or args.pairing_spec is not None:
            parser.error("compatibility cannot be combined with candidate, soak, rehearsal, VMM, pairing or other POC phases")
        import compatibility_driver
        return compatibility_driver.run(args, Path(__file__).resolve().parent)
    if args.pairing_spec is not None:
        if args.phase != "all" or args.candidate_spec is not None or args.soak_seconds is not None or args.rehearsal_spec is not None or args.vmm_spec is not None:
            parser.error("pairing cannot be combined with candidate, soak, rehearsal, VMM or other POC phases")
        import pairing_driver
        return pairing_driver.run(args, Path(__file__).resolve().parent)
    if args.vmm_spec is not None:
        if args.phase != "all" or args.candidate_spec is not None or args.soak_seconds is not None or args.rehearsal_spec is not None:
            parser.error("VMM cannot be combined with candidate, soak, rehearsal or other POC phases")
        import vmm_driver
        return vmm_driver.run(args, Path(__file__).resolve().parent)
    if args.rehearsal_spec is not None:
        if args.phase != "all" or args.candidate_spec is not None or args.soak_seconds is not None:
            parser.error("rehearsal cannot be combined with candidate, soak or other POC phases")
        import rehearsal_driver
        return rehearsal_driver.run(args, Path(__file__).resolve().parent)
    if args.soak_seconds is not None and args.phase != "soak":
        parser.error("--soak-seconds requires --phase soak")
    if args.phase == "soak":
        args.soak_seconds = 1800 if args.soak_seconds is None else args.soak_seconds
        if not 1800 <= args.soak_seconds <= 3600:
            parser.error("soak acceptance duration must be 1800 through 3600 seconds")
    source = Path(__file__).resolve().parent
    workspace = args.workspace.expanduser().absolute()
    package = source / "Package.swift"
    swift_source = source / "Sources/HanlinLinuxUpstreamPOC/main.swift"
    package_text = package.read_text()
    if package_text.count(UPSTREAM_REVISION) != 1:
        raise RuntimeError("Package.swift no longer pins the audited upstream revision")
    candidate = None
    if args.candidate_spec:
        import candidate_identity
        candidate = candidate_identity.load_spec(args.candidate_spec, swift_source, args.phase)
    selected_revision = candidate["revision"] if candidate else UPSTREAM_REVISION
    consumer_package_text = package_text.replace(UPSTREAM_REVISION, selected_revision)
    plan = {
        "source": str(source),
        "workspace": str(workspace),
        "upstream_revision": selected_revision,
        "rootfs_url": ROOTFS_URL,
        "rootfs_sha256": ROOTFS_SHA256,
        "phase": args.phase,
        "source_files_sha256": {str(path.relative_to(source)): digest(path) for path in (package, swift_source)},
        "scope": "standalone macOS host native-kernel POC; no production app linking",
        "full_source_rebuild": False,
        "jit_enabled": False,
    }
    if candidate:
        plan.update(candidate_spec=candidate, candidate_spec_sha256=digest(args.candidate_spec),
                    consumer_manifest_sha256=hashlib.sha256(consumer_package_text.encode()).hexdigest(),
                    candidate_accepted_for_product=False, build_jobs=2,
                    candidate_scope="exact candidate all-phase workload only; soak/benchmark identities remain baseline-specific")
        for path in (Path(__file__).resolve(), source / "candidate_identity.py"):
            plan["source_files_sha256"][path.name] = digest(path)
    if args.phase == "soak":
        plan.update(soak_seconds=args.soak_seconds, single_long_lived_runtime=True, concurrency_sequence=[1, 2, 4], cooldown_seconds=2, native_progress_deadline_seconds=45, max_process_rss_bytes=768 * 1024 * 1024, minimum_host_free_disk_bytes=2 * 1024 ** 3, build_jobs=2)
        plan["source_files_sha256"]["run_poc.py"] = digest(Path(__file__).resolve())
    if args.dry_run:
        print(json.dumps(plan, indent=2))
        return 0
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        raise RuntimeError("This POC requires an Apple Silicon Mac; an x86/Linux pass cannot substitute")
    if workspace.exists() or workspace.is_symlink():
        raise RuntimeError("Workspace must be new; existing evidence is never overwritten")
    if not workspace.parent.is_dir():
        raise RuntimeError("Workspace parent must already exist")
    if shutil.disk_usage(workspace.parent).free < 1024 ** 3:
        raise RuntimeError("Less than 1 GiB free before POC setup")
    workspace.mkdir(mode=0o700)
    receipts = workspace / "receipts"
    receipts.mkdir()
    (workspace / "Sources/HanlinLinuxUpstreamPOC").mkdir(parents=True)
    (workspace / "Package.swift").write_text(consumer_package_text)
    shutil.copy2(swift_source, workspace / "Sources/HanlinLinuxUpstreamPOC/main.swift")
    resolved = source / "Package.resolved"
    if resolved.exists() and not candidate:
        shutil.copy2(resolved, workspace / "Package.resolved")
    write_json(workspace / ".storage-pin", {"owner": "hanlin-linux-poc", "created_at": utc_now(), "purpose": "retain native POC inputs, private build caches, and raw evidence"})
    if args.phase == "soak" or candidate:
        shutil.copy2(Path(__file__).resolve(), workspace / "run_poc.py")
    if candidate:
        shutil.copy2(source / "candidate_identity.py", workspace / "candidate_identity.py")
        write_json(workspace / "candidate-spec.json", candidate)
    write_json(receipts / "plan.json", plan)
    host = {"observed_at": utc_now(), "platform": platform.platform(), "architecture": platform.machine(), "free_bytes_before": shutil.disk_usage(workspace).free}
    for label, command in (("xcode", ["xcodebuild", "-version"]), ("swift", ["xcrun", "swift", "--version"])):
        result = subprocess.run(command, capture_output=True, text=True, timeout=30, check=True)
        host[label] = {"command": command, "stdout": result.stdout, "stderr": result.stderr}
    write_json(receipts / "host-toolchain.json", host)
    rootfs = workspace / ROOTFS_NAME
    rootfs_receipt = {"url": ROOTFS_URL, "expected_sha256": ROOTFS_SHA256,
                      "expected_bytes": ROOTFS_BYTES, "actual_sha256": None,
                      "bytes": None, "matches": False,
                      "signature_check_on_this_run": "not_run; audited detached-signature receipt in source evidence"}
    try:
        if args.rootfs_archive:
            with args.rootfs_archive.expanduser().resolve().open("rb") as incoming:
                rootfs_receipt.update(stage_rootfs_archive(incoming, rootfs))
        else:
            request = urllib.request.Request(ROOTFS_URL, headers={"User-Agent": "Hanlin-Linux-Upstream-POC"})
            with urllib.request.urlopen(request, timeout=60) as response:
                rootfs_receipt.update(stage_rootfs_archive(response, rootfs))
    except BaseException as error:
        if isinstance(error, RootfsValidationError):
            rootfs_receipt.update(actual_sha256=error.actual_sha256, bytes=error.actual_size)
        rootfs_receipt["staging_error_type"] = type(error).__name__
        raise
    finally:
        write_json(receipts / "rootfs.json", rootfs_receipt)
    fixture = workspace / "host-fixture"
    fixture.mkdir()
    (fixture / "allowed.txt").write_text("HANLIN_ALLOWED_FIXTURE\n")
    (workspace / "outside-fixture.txt").write_text("HANLIN_OUTSIDE_FIXTURE\n")
    (fixture / "escape-link").symlink_to(workspace / "outside-fixture.txt")
    environment = dict(os.environ)
    environment.update(CLANG_MODULE_CACHE_PATH=str(workspace / "clang-module-cache"), SWIFTPM_MODULECACHE_OVERRIDE=str(workspace / "swift-module-cache"))
    if candidate:
        candidate_identity.prepare(workspace, candidate)
    build = ["xcrun", "swift", "build", "--package-path", str(workspace), "--scratch-path", str(workspace / "build"), "--cache-path", str(workspace / "spm-cache"), "--config-path", str(workspace / "spm-config"), "--security-path", str(workspace / "spm-security"), "-c", "release", "-j", "2" if args.phase == "soak" or candidate else "4"]
    invoke(build, workspace, environment, 180, "swift-build")
    # Ask the installed SwiftPM for its output directory; Swift 6.4 changed this layout.
    discovery = subprocess.run(build + ["--show-bin-path"], cwd=workspace, env=environment, capture_output=True, text=True, timeout=30, check=True)
    binary = Path(discovery.stdout.strip().splitlines()[-1]) / "HanlinLinuxUpstreamPOC"
    if not binary.is_file():
        raise RuntimeError("SwiftPM reported no executable at " + str(binary))
    consumed_candidate = candidate_identity.verify_consumed(workspace, candidate, binary) if candidate else None
    if args.phase == "soak":
        binary_hash = digest(binary)
        result = invoke_soak([str(binary), "soak", str(rootfs), str(workspace / "guest-root"), str(args.soak_seconds)], workspace, environment, args.soak_seconds)
        result.update(binary_sha256=binary_hash, binary_unchanged=digest(binary) == binary_hash, free_bytes_after=shutil.disk_usage(workspace).free, source_files_sha256=plan["source_files_sha256"])
        result["acceptance_checks_passed"] = result["acceptance_checks_passed"] and result["binary_unchanged"]
        write_json(receipts / "soak.json", result)
        if not result["acceptance_checks_passed"]:
            raise RuntimeError("Soak acceptance incomplete or failed; all raw output and watchdog receipts retained at " + str(receipts))
        print(json.dumps({"soak": "passed", "seconds": args.soak_seconds, "cycles": result["cycle_count"], "receipts": str(receipts), "physical_device_acceptance": False, "production_integration": False}, indent=2))
        return 0
    time_log = receipts / "runtime-time.log"
    command = ["/usr/bin/time", "-l", "-o", str(time_log), str(binary), str(rootfs), str(workspace / "guest-root"), str(fixture), args.phase]
    result = invoke(command, workspace, environment, 60, "runtime")
    result.update(binary_sha256=digest(binary), time_log_sha256=digest(time_log), free_bytes_after=shutil.disk_usage(workspace).free, phase=args.phase)
    rows = [json.loads(line) for line in (receipts / "runtime.stdout.log").read_text().splitlines() if line.strip()]
    result["checks"] = rows
    result["scope"] = "macOS_host_not_iOS"
    result["g0"] = "not_accepted"
    result["g1"] = "incomplete_physical_device_and_full_producer_rebuild"
    if candidate:
        result.update(upstream_revision=selected_revision, candidate_spec_sha256=digest(args.candidate_spec),
                      consumed_identity_sha256=digest(receipts / "candidate-consumed-identity.json"),
                      candidate_identity_verified=False)
        write_json(receipts / "runtime.json", result)
        candidate_identity.verify_native_rows(rows)
        if digest(binary) != consumed_candidate["binary_sha256"]:
            raise RuntimeError("Candidate binary changed during the native run")
        candidate_identity.remote_identity(workspace, candidate, "after-native")
        result["candidate_identity_verified"] = True
    write_json(receipts / "runtime.json", result)
    if not rows or rows[-1].get("check") != "poc" or rows[-1].get("status") != "passed":
        raise RuntimeError("Native process did not publish the expected completed POC receipt")
    print(json.dumps({"poc": "passed", "phase": args.phase, "receipts": str(receipts), "g0": result["g0"], "g1": result["g1"]}, indent=2))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError) as error:
        print("POC failed: " + str(error), file=sys.stderr)
        sys.exit(1)

