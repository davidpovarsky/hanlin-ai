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
PHASES = ("all", "network_and_lifecycle", "network_only", "concurrency_only")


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


def invoke(command, workspace, environment, timeout, stem):
    receipts = workspace / "receipts"
    started = utc_now()
    clock = time.monotonic()
    timed_out = False
    with (receipts / (stem + ".stdout.log")).open("wb") as output, (receipts / (stem + ".stderr.log")).open("wb") as errors:
        process = subprocess.Popen(command, cwd=workspace, env=environment, stdout=output, stderr=errors, start_new_session=True)
        try:
            process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
    result = {
        "command": command,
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
    if process.returncode != 0:
        raise RuntimeError("{} failed: exit={}, timed_out={}; see {}".format(stem, process.returncode, timed_out, receipts))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", required=True, type=Path, help="New directory outside a production checkout; must not exist")
    parser.add_argument("--rootfs-archive", type=Path, help="Use already downloaded exact rootfs bytes instead of HTTPS download")
    parser.add_argument("--phase", choices=PHASES, default="all")
    parser.add_argument("--dry-run", action="store_true", help="Print the execution plan without writing, downloading, building, or running")
    args = parser.parse_args()
    source = Path(__file__).resolve().parent
    workspace = args.workspace.expanduser().absolute()
    package = source / "Package.swift"
    swift_source = source / "Sources/HanlinLinuxUpstreamPOC/main.swift"
    if UPSTREAM_REVISION not in package.read_text():
        raise RuntimeError("Package.swift no longer pins the audited upstream revision")
    plan = {
        "source": str(source),
        "workspace": str(workspace),
        "upstream_revision": UPSTREAM_REVISION,
        "rootfs_url": ROOTFS_URL,
        "rootfs_sha256": ROOTFS_SHA256,
        "phase": args.phase,
        "source_files_sha256": {str(path.relative_to(source)): digest(path) for path in (package, swift_source)},
        "scope": "standalone macOS host native-kernel POC; no production app linking",
        "full_source_rebuild": False,
        "jit_enabled": False,
    }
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
    shutil.copy2(package, workspace / "Package.swift")
    shutil.copy2(swift_source, workspace / "Sources/HanlinLinuxUpstreamPOC/main.swift")
    resolved = source / "Package.resolved"
    if resolved.exists():
        shutil.copy2(resolved, workspace / "Package.resolved")
    write_json(workspace / ".storage-pin", {"owner": "hanlin-linux-poc", "created_at": utc_now(), "purpose": "retain native POC inputs, private build caches, and raw evidence"})
    write_json(receipts / "plan.json", plan)
    host = {"observed_at": utc_now(), "platform": platform.platform(), "architecture": platform.machine(), "free_bytes_before": shutil.disk_usage(workspace).free}
    for label, command in (("xcode", ["xcodebuild", "-version"]), ("swift", ["xcrun", "swift", "--version"])):
        result = subprocess.run(command, capture_output=True, text=True, timeout=30, check=True)
        host[label] = {"command": command, "stdout": result.stdout, "stderr": result.stderr}
    write_json(receipts / "host-toolchain.json", host)
    rootfs = workspace / ROOTFS_NAME
    if args.rootfs_archive:
        shutil.copyfile(args.rootfs_archive.expanduser().resolve(), rootfs)
    else:
        request = urllib.request.Request(ROOTFS_URL, headers={"User-Agent": "Hanlin-Linux-Upstream-POC"})
        with urllib.request.urlopen(request, timeout=60) as response, rootfs.open("xb") as output:
            shutil.copyfileobj(response, output)
    actual_hash = digest(rootfs)
    actual_size = rootfs.stat().st_size
    write_json(receipts / "rootfs.json", {"url": ROOTFS_URL, "expected_sha256": ROOTFS_SHA256, "actual_sha256": actual_hash, "bytes": actual_size, "signature_check_on_this_run": "not_run; audited detached-signature receipt in source evidence", "matches": actual_hash == ROOTFS_SHA256 and actual_size == ROOTFS_BYTES})
    if actual_hash != ROOTFS_SHA256 or actual_size != ROOTFS_BYTES:
        raise RuntimeError("Rootfs size or SHA256 differs from the audited upstream bytes")
    fixture = workspace / "host-fixture"
    fixture.mkdir()
    (fixture / "allowed.txt").write_text("HANLIN_ALLOWED_FIXTURE\n")
    (workspace / "outside-fixture.txt").write_text("HANLIN_OUTSIDE_FIXTURE\n")
    (fixture / "escape-link").symlink_to(workspace / "outside-fixture.txt")
    environment = dict(os.environ)
    environment.update(CLANG_MODULE_CACHE_PATH=str(workspace / "clang-module-cache"), SWIFTPM_MODULECACHE_OVERRIDE=str(workspace / "swift-module-cache"))
    build = ["xcrun", "swift", "build", "--package-path", str(workspace), "--scratch-path", str(workspace / "build"), "--cache-path", str(workspace / "spm-cache"), "--config-path", str(workspace / "spm-config"), "--security-path", str(workspace / "spm-security"), "-c", "release", "-j", "4"]
    invoke(build, workspace, environment, 180, "swift-build")
    # Ask the installed SwiftPM for its output directory; Swift 6.4 changed this layout.
    discovery = subprocess.run(build + ["--show-bin-path"], cwd=workspace, env=environment, capture_output=True, text=True, timeout=30, check=True)
    binary = Path(discovery.stdout.strip().splitlines()[-1]) / "HanlinLinuxUpstreamPOC"
    if not binary.is_file():
        raise RuntimeError("SwiftPM reported no executable at " + str(binary))
    time_log = receipts / "runtime-time.log"
    command = ["/usr/bin/time", "-l", "-o", str(time_log), str(binary), str(rootfs), str(workspace / "guest-root"), str(fixture), args.phase]
    result = invoke(command, workspace, environment, 60, "runtime")
    result.update(binary_sha256=digest(binary), time_log_sha256=digest(time_log), free_bytes_after=shutil.disk_usage(workspace).free, phase=args.phase)
    rows = [json.loads(line) for line in (receipts / "runtime.stdout.log").read_text().splitlines() if line.strip()]
    result["checks"] = rows
    result["scope"] = "macOS_host_not_iOS"
    result["g0"] = "not_accepted"
    result["g1"] = "incomplete_physical_device_and_full_producer_rebuild"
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
