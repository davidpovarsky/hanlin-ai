#!/usr/bin/env python3
"""One explicitly released hosted execution of the genuine f45 -> c118 pilot.

The infrastructure checkout is not either application source. The old prefix,
current paired runner, fixture CLI, observer and upgrade owner execute from
their own pinned sources. A workflow conclusion never replaces their receipts.
"""
from __future__ import annotations

import argparse
import datetime
import gzip
import hashlib
import importlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import signal
import stat
import subprocess
import sys
import time
import unicodedata
import zipfile

from owned_simulator_cleanup import CLEANUP_BOUNDS, run_native_with_cleanup
from generated_audit_roundtrip import AUDIT_BOUNDS, GeneratedAuditRoundTrip


OLD = "f45d6edcf20ab18f31fb7b25e33358754e3602d0"
OLD_CODE = "445e2cb514012110cd865bdd33a3dbb8e6b8143d"
CURRENT = "c118fe44b112b1dcaeca0457b86902fab1200a6e"
SCOPE = "miniapp_shortcut_migration_nativescript_os"
RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
OLD_REQUIRED = 13_331_146_624
CURRENT_REQUIRED = 15_987_791_872
OLD_FLOOR = 750_000_000
CURRENT_FLOOR = 1_073_741_824
OLD_SECONDS = 5400
CURRENT_SECONDS = 12600
HOSTED_JOB_SECONDS = 21600
RETENTION_RESERVE_SECONDS = 3600
UPLOAD_RESERVE_SECONDS = 600
SOURCE_COMMAND_SECONDS = 30
ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
INFRASTRUCTURE_REVIEW_NAME = "root-execution-review.json"
STOP = None
JOB_STARTED = None

PREPARED_TREES = (
    "Vendor/NodeMobile", "Vendor/Python",
    "Packages/HanlinNativeScriptRuntime/Artifacts",
    "Packages/HanlinExpoRuntime/Artifacts", "Packages/HanlinExpoNativeAPI/Artifacts",
    "build/nativescript-metadata-tool",
)
PREPARED_FILES = (
    "AI_HLY/RuntimeHostResources.zip", "build/runtime-host/RuntimeHostResources.zip",
    "build/runtime-host/host-metadata.json", "Config.xcconfig",
    "AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json",
    "RuntimeDependencies.lock.json", "Scripts/NativeScript/build-metadata-tool.py",
    "Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/build-step-metadata-generator.py",
)


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def record(path):
    path = Path(path)
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1,
            "A proof/source file is not a single regular file: " + str(path))
    value = {"bytes": before.st_size, "sha256": digest(path)}
    after = path.lstat()
    require((before.st_dev, before.st_ino, before.st_size, before.st_mtime_ns,
             before.st_ctime_ns, before.st_mode, before.st_nlink)
            == (after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns,
                after.st_ctime_ns, after.st_mode, after.st_nlink),
            "A proof/source file changed during reading: " + str(path))
    return value


def bound_file(path):
    return {"path": str(Path(path).resolve(strict=True)), **record(path)}


def installed_tool(path):
    """Bind actual installed bytes without inventing a singleton link count."""
    path = Path(path).resolve(strict=True)
    before = path.stat()
    require(stat.S_ISREG(before.st_mode) and before.st_nlink >= 1,
            "Installed tool is not a regular file")
    checksum = digest(path)
    after = path.stat()
    require((before.st_dev, before.st_ino, before.st_mode, before.st_size, before.st_nlink,
             before.st_uid, before.st_gid, before.st_mtime_ns, before.st_ctime_ns)
            == (after.st_dev, after.st_ino, after.st_mode, after.st_size, after.st_nlink,
                after.st_uid, after.st_gid, after.st_mtime_ns, after.st_ctime_ns),
            "Installed tool changed during its actual identity capture")
    return {"path": str(path), "device": after.st_dev, "inode": after.st_ino,
            "uid": after.st_uid, "gid": after.st_gid, "mode": stat.S_IMODE(after.st_mode),
            "links": after.st_nlink, "bytes": after.st_size, "sha256": checksum,
            "mtimeNS": after.st_mtime_ns, "ctimeNS": after.st_ctime_ns}


def exclusive_json(path, value):
    raw = (json.dumps(value, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()
    require(len(raw) <= 64 * 1024 * 1024, "An individual JSON proof exceeds 64 MiB")
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(descriptor, "wb") as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())
    require(Path(path).read_bytes() == raw, "Exclusive JSON readback differs")
    return bound_file(path)


def directory(path, absent=False):
    path = Path(path)
    require(path.is_absolute() and ".." not in path.parts, "Directory is not absolute/canonical")
    for parent in reversed(path.parents):
        require(parent.is_dir() and not parent.is_symlink(), "Linked/absent directory ancestor")
    if absent:
        require(not path.exists() and not path.is_symlink(), "Output already exists: " + str(path))
    else:
        value = path.lstat()
        require(stat.S_ISDIR(value.st_mode) and value.st_uid == os.getuid(),
                "Missing, linked or foreign directory: " + str(path))
    return path


def empty_directory_identity(path):
    directory(path)
    before = path.lstat()
    require(list(path.iterdir()) == [], "New DerivedData is no longer empty")
    after = path.lstat()
    require((before.st_dev, before.st_ino, before.st_mode, before.st_uid, before.st_gid,
             before.st_size, before.st_nlink, before.st_mtime_ns, before.st_ctime_ns)
            == (after.st_dev, after.st_ino, after.st_mode, after.st_uid, after.st_gid,
                after.st_size, after.st_nlink, after.st_mtime_ns, after.st_ctime_ns),
            "New empty DerivedData identity changed during admission")
    return {"path": str(path), "device": after.st_dev, "inode": after.st_ino,
            "uid": after.st_uid, "gid": after.st_gid, "mode": stat.S_IMODE(after.st_mode),
            "size": after.st_size, "linkCount": after.st_nlink,
            "mtimeNS": after.st_mtime_ns, "ctimeNS": after.st_ctime_ns, "entries": []}


def free_bytes(path):
    value = os.statvfs(path)
    return value.f_bavail * value.f_frsize


def read_command(argv, cwd, cap=SOURCE_COMMAND_SECONDS):
    require(STOP is None, "Owner stopped before the next read-only command")
    require(JOB_STARTED is None or HOSTED_JOB_SECONDS - (time.time() - JOB_STARTED)
            > cap + UPLOAD_RESERVE_SECONDS,
            "A read-only command would consume the final artifact-upload reserve")
    result = subprocess.run(argv, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            timeout=cap, check=False,
                            env=dict(os.environ, GIT_OPTIONAL_LOCKS="0", GIT_NO_LAZY_FETCH="1",
                                     GIT_TERMINAL_PROMPT="0"))
    require(result.returncode == 0, "Read-only command failed: " + repr(argv))
    require(len(result.stdout) <= 32 * 1024 * 1024 and len(result.stderr) <= 1024 * 1024,
            "Read-only command output exceeds its limit")
    return result.stdout


def git(root, *args):
    return read_command(["git", "--no-optional-locks", "-C", str(root), *args], root)


def source(root, revision, rows):
    directory(root)
    require(git(root, "rev-parse", "HEAD").decode().strip() == revision,
            "An application checkout is not its exact admitted revision")
    require(git(root, "-c", "core.filemode=true", "diff", "--no-ext-diff", "--name-only", "HEAD") == b"",
            "Tracked application source changed")
    flags = git(root, "ls-files", "-v", "-z").split(b"\0")
    require(all(not item or item.startswith(b"H ") for item in flags),
            "Sparse/assume-unchanged application source is not admitted")
    for name, expected in rows.items():
        require(record(root / name) == expected,
                "A pinned source input differs: " + name)
        raw = git(root, "show", revision + ":" + name)
        require({"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()} == expected,
                "A consumed input differs from the exact Git blob: " + name)
    return {"sourceSHA": revision, "tree": git(root, "rev-parse", "HEAD^{tree}").decode().strip(),
            "root": str(root), "sourceFiles": rows, "trackedDiff": "EMPTY"}


def process_state():
    raw = read_command(["/bin/ps", "-axo", "pid=,ppid=,pgid=,uid=,command="], ROOT)
    result = []
    for line in raw.decode(errors="replace").splitlines():
        fields = line.strip().split(None, 4)
        if len(fields) == 5 and all(value.isdigit() for value in fields[:4]):
            result.append({"pid": int(fields[0]), "ppid": int(fields[1]),
                           "pgid": int(fields[2]), "uid": int(fields[3]), "command": fields[4]})
    return result


def no_consumers(paths):
    result = [row for row in process_state() if row["pid"] != os.getpid()
              and any(str(path) in row["command"] for path in paths)]
    require(not result, "An owned source/output still has a process consumer")
    return {"matchingProcesses": 0, "paths": [str(path) for path in paths]}


def request_stop(number, _frame):
    global STOP
    STOP = "OWNER_SIGNAL_" + str(number)


class Owner:
    def __init__(self, evidence, job_started):
        self.evidence = evidence
        self.job_started = job_started
        self.events = []
        self.launched = []
        self.retention_attempts = set()
        self.process_handles = {}
        self.device_cleanup = []

    def job_remaining(self):
        return HOSTED_JOB_SECONDS - (time.time() - self.job_started)

    def run(self, name, argv, cwd, seconds, env, floor=CURRENT_FLOOR,
            reserve_seconds=RETENTION_RESERVE_SECONDS, growing_file=None, maximum_bytes=None):
        require(STOP is None, "Owner was interrupted before the next command")
        require(self.job_remaining() > seconds + reserve_seconds,
                "The original command ceiling does not fit the remaining hosted job")
        require(free_bytes(cwd) >= floor, "Continuous disk floor failed before command")
        output = self.evidence / (name + ".log")
        intent = self.evidence / (name + ".intent.json")
        terminal = self.evidence / (name + ".json")
        exclusive_json(intent, {"argv": argv, "cwd": str(cwd), "timeoutSeconds": seconds,
                                "continuousFloorBytes": floor, "startedUTC": utc()})
        started = time.monotonic()
        reason, child, code, failure = None, None, None, None
        actions = []
        before = free_bytes(cwd)
        with output.open("xb") as stream:
            try:
                child = subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                                         stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
                actual_launch = {"name": name, "pid": child.pid, "pgid": child.pid, "uid": os.getuid(),
                                 "argv": argv, "cwd": str(cwd), "startedUTC": utc()}
                self.launched.append(actual_launch)
                self.process_handles[name] = child
                exclusive_json(self.evidence / (name + ".child.json"), actual_launch)
                while True:
                    code = child.poll()
                    if code is not None:
                        break
                    if STOP is not None:
                        reason = STOP
                    elif time.monotonic() - started >= seconds:
                        reason = "ORIGINAL_COMMAND_DEADLINE"
                    elif free_bytes(cwd) < floor:
                        reason = "CONTINUOUS_DISK_FLOOR"
                    elif (growing_file is not None and growing_file.exists()
                          and growing_file.stat().st_size > maximum_bytes):
                        reason = "NEW_RETENTION_CONTAINER_BYTE_LIMIT"
                    if reason:
                        break
                    time.sleep(0.25)
            except BaseException as error:
                failure = type(error).__name__ + ": " + str(error)
                reason = reason or "OWNED_COMMAND_INFRASTRUCTURE_ERROR"
            finally:
                if child is not None and code is None and child.returncode is not None:
                    code = child.returncode
                if child is not None and code is None:
                    # The direct child has not been reaped. Its PID/PGID cannot
                    # be reused while we retain it through both signal steps.
                    for action in (signal.SIGTERM, signal.SIGKILL):
                        try:
                            os.killpg(child.pid, action)
                            actions.append({"signal": action.name, "ownedPGID": child.pid})
                        except ProcessLookupError:
                            pass
                        if action == signal.SIGTERM:
                            deadline = time.monotonic() + 5
                            while time.monotonic() < deadline:
                                time.sleep(max(0, min(0.1, deadline - time.monotonic())))
                    try:
                        code = child.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        reason = (reason or "OWNER_STOP") + ":OWNED_CHILD_UNREAPED"
        result = {"name": name, "argv": argv, "cwd": str(cwd), "exitCode": code,
                  "timeoutSeconds": seconds, "durationSeconds": time.monotonic() - started,
                  "stopReason": reason, "childPID": child.pid if child else None,
                  "exception": failure, "stopActions": actions, "continuousFloorBytes": floor,
                  "freeBytesBefore": before, "freeBytesAfter": free_bytes(cwd),
                  "log": bound_file(output), "completedUTC": utc()}
        try:
            remaining = [{key: row[key] for key in ("pid", "ppid", "pgid", "uid")}
                         for row in process_state()
                         if child is not None and row["pgid"] == child.pid and row["uid"] == os.getuid()]
        except BaseException as error:
            remaining = None
            result["remainingProcessReadError"] = type(error).__name__ + ": " + str(error)
        result["remainingOwnedGroupProcesses"] = remaining
        if growing_file is not None:
            result["retentionByteCeiling"] = maximum_bytes
            result["retentionActualBytes"] = growing_file.stat().st_size if growing_file.exists() else None
            if result["retentionActualBytes"] is not None and result["retentionActualBytes"] > maximum_bytes:
                result["stopReason"] = reason = reason or "NEW_RETENTION_CONTAINER_BYTE_LIMIT"
        self.events.append(result)
        exclusive_json(terminal, result)
        require(code == 0 and reason is None and remaining == [], "Owned command failed: " + name)
        return result


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def native_environment(evidence, expected):
    evidence.mkdir(exist_ok=False)
    commands = {"xcode": ["xcodebuild", "-version"],
                "sdk": ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"],
                "sdkPath": ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"],
                "swiftPath": ["xcrun", "--sdk", "iphonesimulator", "--find", "swiftc"],
                "xcodebuildPath": ["xcrun", "--find", "xcodebuild"],
                "runtimes": ["xcrun", "simctl", "list", "runtimes", "-j"],
                "deviceTypes": ["xcrun", "simctl", "list", "devicetypes", "-j"],
                "os": ["sw_vers"], "node": ["node", "--version"]}
    outputs = {}
    for name, argv in commands.items():
        raw = read_command(argv, ROOT)
        with (evidence / ("actual-" + name + ".txt")).open("xb") as stream:
            stream.write(raw)
        outputs[name] = raw.decode().strip()
    require(outputs["xcode"] == expected["xcodeVersion"],
            "Hosted Xcode is outside the separately reviewed infrastructure profile")
    require(outputs["sdk"] == expected["simulatorSDK"] and outputs["node"] == "v24.5.0",
            "Hosted SDK or original Node version changed")
    require(platform.machine() == expected["architecture"], "Hosted architecture changed")
    runtime = [row for row in json.loads(outputs["runtimes"])["runtimes"]
               if row.get("identifier") == RUNTIME and row.get("isAvailable") is True]
    require(len(runtime) == 1 and runtime[0].get("version") == "27.2"
            and runtime[0].get("buildversion") == expected["runtimeBuild"],
            "The original current iOS 27.2 runtime is not available")
    require(outputs["sdk"] == runtime[0]["version"],
            "The unchanged old prefix requires an available SDK-matching runtime")
    tools = {"python": installed_tool(sys.executable),
             "swiftc": installed_tool(outputs["swiftPath"]),
             "xcodebuild": installed_tool(outputs["xcodebuildPath"]),
             "sdkSettings": installed_tool(Path(outputs["sdkPath"]) / "SDKSettings.plist")}
    for name in ("git", "node", "xcrun"):
        resolved = shutil.which(name)
        require(resolved is not None, "Original installed tool is absent: " + name)
        tools[name] = installed_tool(resolved)
    return {"xcode": outputs["xcode"], "sdk": outputs["sdk"], "node": outputs["node"],
            "architecture": platform.machine(), "runtime": runtime[0], "os": outputs["os"],
            "pythonVersion": sys.version, "actualInstalledTools": tools,
            "runnerEnvironment": os.environ["HANLIN_MIGRATION_RUNNER_ENVIRONMENT"],
            "attribution": "FRESH_HOSTED_INFRASTRUCTURE_NOT_MAC_27_0_EQUIVALENCE"}


def preparation_checkpoint(deadline, path):
    require(STOP is None and time.monotonic() < deadline,
            "New bounded preparation-copy deadline or owner stop")
    require(free_bytes(path) >= CURRENT_FLOOR, "Preparation-copy continuous disk floor")
    require(JOB_STARTED is None or HOSTED_JOB_SECONDS - (time.time() - JOB_STARTED)
            > UPLOAD_RESERVE_SECONDS,
            "Bounded preparation reached the final artifact-upload reserve")


def timed_digest(path, deadline, floor_path):
    checksum = hashlib.sha256()
    with Path(path).open("rb") as stream:
        while True:
            preparation_checkpoint(deadline, floor_path)
            chunk = stream.read(1024 * 1024)
            if not chunk:
                break
            checksum.update(chunk)
    return checksum.hexdigest()


def tree_records(root, deadline):
    rows = {}
    root = Path(root)
    pending = [root]
    while pending:
        path = pending.pop()
        preparation_checkpoint(deadline, root)
        status = path.lstat()
        value = {"mode": stat.S_IMODE(status.st_mode)}
        if stat.S_ISDIR(status.st_mode):
            value["kind"] = "directory"
            pending.extend(reversed(sorted(path.iterdir())))
        elif stat.S_ISREG(status.st_mode):
            value.update(kind="file", bytes=status.st_size,
                         sha256=timed_digest(path, deadline, root))
        elif stat.S_ISLNK(status.st_mode):
            require(path.resolve(strict=True).is_relative_to(root.resolve()),
                    "A prepared cache link escapes the original cache")
            value.update(kind="symlink", target=os.readlink(path))
        else:
            raise RuntimeError("Unsupported prepared cache node")
        after = path.lstat()
        require((status.st_dev, status.st_ino, status.st_mode, status.st_size,
                 status.st_mtime_ns, status.st_ctime_ns, status.st_nlink)
                == (after.st_dev, after.st_ino, after.st_mode, after.st_size,
                    after.st_mtime_ns, after.st_ctime_ns, after.st_nlink),
                "Prepared cache node changed while inventoried")
        rows[path.relative_to(root).as_posix()] = value
    return rows


def copy_independent_tree(origin, destination):
    # This is new infrastructure, with its own 900-second copy/readback ceiling.
    # It does not borrow time from or modify either original native command.
    deadline = time.monotonic() + 900
    before = tree_records(origin, deadline)
    directory(destination, absent=True)
    total = sum(row.get("bytes", 0) for row in before.values())
    require(free_bytes(destination.parent) >= total + CURRENT_FLOOR,
            "Full independent prepared-input copy does not fit")
    for name, row in before.items():
        preparation_checkpoint(deadline, destination.parent)
        target = destination / name
        if row["kind"] == "directory":
            target.mkdir()
        elif row["kind"] == "symlink":
            target.symlink_to(row["target"])
        else:
            with (origin / name).open("rb") as source_file, target.open("xb") as output:
                while True:
                    preparation_checkpoint(deadline, destination.parent)
                    chunk = source_file.read(1024 * 1024)
                    if not chunk:
                        break
                    output.write(chunk)
            target.chmod(row["mode"])
    for name, row in reversed(list(before.items())):
        if row["kind"] == "directory":
            (destination / name).chmod(row["mode"])
    require(tree_records(origin, deadline) == before == tree_records(destination, deadline),
            "Independent prepared cache copy differs")
    for name, row in before.items():
        if row["kind"] == "file":
            left, right = (origin / name).lstat(), (destination / name).lstat()
            require((left.st_dev, left.st_ino) != (right.st_dev, right.st_ino),
                    "Independent copy shares a mutable file inode")
    raw = json.dumps(before, sort_keys=True, separators=(",", ":")).encode()
    return {"source": str(origin), "destination": str(destination), "nodes": len(before),
            "logicalRegularBytes": total, "newPreparationCopySeconds": 900,
            "semanticInventorySHA256": hashlib.sha256(raw).hexdigest(), "sharedMutableInodes": 0}


def package_pins(root, expected):
    path = root / "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    require(record(path) == expected, "Original Package.resolved changed")
    pins = json.loads(path.read_bytes())["pins"]
    require(len(pins) == 41, "Original complete 41-package pin count changed")
    candidates = []
    for path in sorted((root / "build/SourcePackages/checkouts").iterdir()):
        require(path.is_dir() and not path.is_symlink(), "Unexpected package checkout node")
        origin = git(path, "remote", "get-url", "origin").decode().strip().removesuffix(".git")
        candidates.append((path, origin))
    rows = []
    for pin in pins:
        choices = [path for path, url in candidates
                   if url == pin["location"].removesuffix(".git")]
        require(len(choices) == 1, "Original package location missing/ambiguous: " + pin["identity"])
        path = choices[0]
        head = git(path, "rev-parse", "HEAD").decode().strip()
        status = git(path, "status", "--porcelain=v1", "--untracked-files=all")
        require(head == pin["state"]["revision"] and status == b"",
                "Original package checkout HEAD/status changed: " + pin["identity"])
        rows.append({"identity": pin["identity"], "path": str(path), "origin": pin["location"],
                     "head": head, "status": "EMPTY", "eachCallSeconds": 30})
    return rows


def prepared_resources(owner, label, root, historical_current_profile=False, expected=None):
    """Fresh producer bytes, with the original current resource coverage retained.

    The hosted toolchain is a new producer. Historical Mac byte hashes are not
    relabeled as hosted output. Every actual row is sealed and must remain equal
    across native execution; the old 20,780 file / two-link path/mode coverage is
    also required for the current source, with the full metadata-tool bin/lib
    and other actual generated-tree entries included in the fresh inventory.
    """
    deadline = time.monotonic() + 900
    require(owner.job_remaining() > 900 + UPLOAD_RESERVE_SECONDS,
            "Full prepared-resource qualification does not fit the hosted job")
    rows = {}
    for name in PREPARED_TREES:
        path = root / name
        directory(path)
        for child, value in tree_records(path, deadline).items():
            relative = name if child == "." else name + "/" + child
            require(relative not in rows, "Prepared resource roots overlap")
            rows[relative] = value
    names = list(PREPARED_FILES)
    if historical_current_profile:
        names.append("Scripts/ProductSplit/observe_shortcut_native_lists.py")
    for name in names:
        preparation_checkpoint(deadline, root)
        path = root / name
        before = path.lstat()
        require(stat.S_ISREG(before.st_mode), "Prepared input is missing/linked: " + name)
        value = {"kind": "file", "mode": stat.S_IMODE(before.st_mode),
                 "bytes": before.st_size, "sha256": timed_digest(path, deadline, root)}
        after = path.lstat()
        require((before.st_dev, before.st_ino, before.st_mode, before.st_size,
                 before.st_mtime_ns, before.st_ctime_ns, before.st_nlink)
                == (after.st_dev, after.st_ino, after.st_mode, after.st_size,
                    after.st_mtime_ns, after.st_ctime_ns, after.st_nlink),
                "Prepared file changed while inventoried: " + name)
        require(name not in rows, "Prepared standalone file overlaps a tree")
        rows[name] = value
    widget = "Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle"
    if (root / widget).exists() or (root / widget).is_symlink():
        directory(root / widget)
        for child, value in tree_records(root / widget, deadline).items():
            name = widget if child == "." else widget + "/" + child
            require(name not in rows, "Prepared resource bundle overlaps another root")
            rows[name] = value
    profile = None
    if historical_current_profile:
        profile_path = HERE / "prepared-resource-membership.json.gz"
        profile = json.loads(gzip.decompress(profile_path.read_bytes()))
        require(len(profile["originalRegularFiles"]) == 20780
                and len(profile["originalLinks"]) == 2,
                "Historical prepared-resource coverage changed")
        for row in profile["originalRegularFiles"]:
            actual = rows.get(row["path"])
            require(actual is not None and actual["kind"] == "file" and actual["mode"] == row["mode"],
                    "An original prepared file/mode is absent or changed: " + row["path"])
        for row in profile["originalLinks"]:
            actual = rows.get(row["path"])
            path = root / row["path"]
            require(actual == {"kind": "symlink", "mode": row["mode"], "target": row["target"]}
                    and path.resolve(strict=True) == root / row["resolvedRelative"],
                    "An original prepared link differs")
    value = {"schema": 1, "root": str(root), "rows": rows,
             "historicalRequiredFiles": 20780 if profile else None,
             "historicalRequiredLinks": 2 if profile else None,
             "attribution": "ACTUAL_FRESH_HOSTED_PRODUCER_BYTES_NOT_HISTORICAL_MAC_BYTE_EQUIVALENCE"}
    proof = exclusive_json(owner.evidence / (label + "-prepared-resources.json"), value)
    if expected is not None:
        require(value == expected, "Fresh prepared resources changed across the original native phase")
    return value, proof


def copy_producer_file(origin, destination, replace_bound=None):
    """Bounded copy of an authentic producer output; no provenance rewrite."""
    deadline = time.monotonic() + 300
    before = bound_file(origin)
    if replace_bound is None:
        require(not destination.exists() and not destination.is_symlink(),
                "Producer copy output already exists")
    else:
        require(bound_file(destination) == replace_bound,
                "The original replacement target changed")
    require(free_bytes(destination.parent) >= before["bytes"] + CURRENT_FLOOR,
            "Producer copy does not fit its actual byte count and floor")
    flags = os.O_WRONLY | os.O_NOFOLLOW
    flags |= os.O_CREAT | os.O_EXCL if replace_bound is None else os.O_TRUNC
    descriptor = os.open(destination, flags, stat.S_IMODE(origin.stat().st_mode))
    with origin.open("rb") as input_file, os.fdopen(descriptor, "wb") as output:
        while True:
            preparation_checkpoint(deadline, destination.parent)
            chunk = input_file.read(1024 * 1024)
            if not chunk:
                break
            output.write(chunk)
        output.flush()
        os.fsync(output.fileno())
    destination.chmod(stat.S_IMODE(origin.stat().st_mode))
    require(bound_file(origin) == before and record(destination) == record(origin),
            "Producer bytes changed during the original copy")
    return {"source": before, "destination": bound_file(destination),
            "newCopySeconds": 300, "replaced": replace_bound}


def prepare(owner, label, root, env, old_donor=None):
    """Original workflow producers, serialized in distinct owned temp trees."""
    phase = owner.evidence / (label + "-prepared")
    phase.mkdir()
    temporary = root.parent / (label + "-preparation-temp")
    directory(temporary, absent=True).mkdir()
    env = dict(env, RUNNER_TEMP=str(temporary))
    owner.run(label + "-nativescript-tooling",
              ["node", "Scripts/MiniApps/install-tooling.mjs", "--engine=nativescript", "--ignore-scripts"],
              root, 900, env)
    tool = root / "build/nativescript-metadata-tool"
    if old_donor is not None:
        origin = old_donor / "build/nativescript-metadata-tool"
        tool.mkdir(parents=True, exist_ok=False)
        copied = copy_independent_tree(origin / "bin", tool / "bin")
        copied["rawProvenanceCopy"] = copy_producer_file(
            origin / "provenance.json", tool / "provenance.json")
        exclusive_json(phase / "metadata-tool-copy.json", copied)
    else:
        owner.run(label + "-metadata-tool", [sys.executable, "Scripts/NativeScript/build-metadata-tool.py"],
                  root, 1800, env)
    provenance = json.loads((tool / "provenance.json").read_bytes())
    require(provenance["architecture"] == platform.machine()
            and provenance["patchSourceSHA256"] == digest(root / "Scripts/NativeScript/build-metadata-tool.py")
            and provenance["generatorSHA256"] == digest(tool / "bin/objc-metadata-generator")
            and provenance["xcode"] == read_command(["xcodebuild", "-version"], root).decode().strip(),
            "Actual metadata tool does not match its authentic builder/provenance")
    # prepare-ios-dependencies independently checks its exact Xcode/architecture
    # provenance as in the original workflow. Do not synthesize that provenance.
    commands = [
        ("nativescript-inputs", ["npm", "run", "prepare:ios-dependencies", "--prefix", "Scripts/NativeScript"], 1800),
        ("expo-tooling", ["node", "Scripts/MiniApps/install-tooling.mjs", "--engine=expo", "--ignore-scripts"], 900),
        ("expo-inputs", ["node", "Scripts/Expo/prepare-ios-dependencies.mjs"], 1800),
        ("expo-types", ["node", "Scripts/Expo/prepare-types.mjs"], 900),
        ("expo-probe", ["node", "Scripts/Expo/build-probe.mjs"], 900),
        ("expo-native-probes", ["node", "Scripts/ExpoNativeAPI/build-probes.mjs"], 900),
        ("runtime-core", ["bash", "Scripts/Runtime/prepare-runtime-core.sh"], 1800),
    ]
    for name, argv, seconds in commands:
        owner.run(label + "-" + name, argv, root, seconds, env)
    # The unchanged RuntimeCore producer deliberately creates this generated
    # shipping path; the original workflow then replaces it with the verified
    # current Host ZIP. Bind that producer output before the same replacement.
    destination = root / "AI_HLY/RuntimeHostResources.zip"
    native_host_before = bound_file(destination)
    require(git(root, "ls-files", "--", "AI_HLY/RuntimeHostResources.zip") == b"",
            "The generated Host output unexpectedly became tracked source")
    if old_donor is not None:
        # The original reuse validator decides compatibility. The raw producer
        # metadata and archive are copied, never rewritten as current passes.
        host_destination = root / "build/runtime-host"
        if not host_destination.exists():
            exclusive_json(phase / "host-donor-copy.json",
                           copy_independent_tree(old_donor / "build/runtime-host", host_destination))
    audit = GeneratedAuditRoundTrip(
        root, phase / "generated-audit-roundtrip", label, OLD if label == "old" else CURRENT,
        read_command, preparation_checkpoint).begin()
    try:
        owner.run(label + "-runtime-host", ["bash", "Scripts/Runtime/prepare-runtime-host.sh"],
                  root, 3600, env)
    except BaseException as error:
        audit.failed(error)
        raise
    audit_receipt = audit.complete()
    archive = root / "build/runtime-host/RuntimeHostResources.zip"
    require(bound_file(destination) == native_host_before,
            "The RuntimeCore shipping Host changed before the original replacement")
    host_copy = copy_producer_file(archive, destination, native_host_before)
    config = ("SWIFT_ENABLE_EXPLICIT_MODULES = NO\nSWIFT_OBJC_INTEROP_MODE = objcxx\n"
              "CLANG_CXX_LANGUAGE_STANDARD = gnu++20\n"
              "CLANG_ALLOW_NON_MODULAR_INCLUDES_IN_FRAMEWORK_MODULES = YES\n"
              "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = NO\n")
    with (root / "Config.xcconfig").open("x") as stream:
        stream.write(config)
    require(not (root / "AI_HLY/Downstream/RuntimeCore/Node/Host/node_modules").exists(),
            "A temporary Host npm tree would enter synchronized application resources")
    result = {"root": str(root), "hostArchive": bound_file(destination),
              "runtimeCoreHostBeforeOriginalReplacement": native_host_before,
              "originalShippingHostCopy": host_copy,
              "hostMetadata": bound_file(root / "build/runtime-host/host-metadata.json"),
              "metadataToolProvenance": bound_file(tool / "provenance.json"),
              "generatedAuditProvenance": audit_receipt,
              "config": bound_file(root / "Config.xcconfig"),
              "status": "ORIGINAL_PRODUCERS_COMPLETED_NOT_APP_ACCEPTANCE"}
    exclusive_json(phase / "receipt.json", result)
    return result


def fixture(owner, old_root, current_root, evidence, env, contract):
    import observe_shortcut_native_lists as lists
    selected = lists.engine_contract("nativescript")
    work = evidence / "old-compatible-fixture"
    work.mkdir()
    project = work / "source"
    project.mkdir()
    rows = {}
    for name in selected["fixtureFiles"]:
        relative = selected["fixture"] + "/" + name
        original = current_root / relative
        rows[relative] = record(original)
        target = project / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(original, target)
        require(record(target) == rows[relative], "Fixture source copy changed")
    extracted = work / "old-shipping-sdk"
    extracted.mkdir()
    packed_path = old_root / "AI_HLY/RuntimeHostResources.zip"
    with zipfile.ZipFile(packed_path) as packed:
        members = [info for info in packed.infolist()
                   if info.filename.startswith(("MiniAppSDK/", "node_modules/typescript/"))]
        names = [info.filename for info in members]
        require(names and len(names) == len(set(names)), "SDK members absent or duplicated")
        aliases = set()
        for info in members:
            path = PurePosixPath(info.filename)
            require(not path.is_absolute() and ".." not in path.parts and "\\" not in info.filename
                    and path.as_posix() == info.filename.rstrip("/")
                    and not stat.S_ISLNK(info.external_attr >> 16), "Unsafe original SDK entry")
            alias = unicodedata.normalize("NFD", path.as_posix()).casefold()
            require(alias not in aliases, "Original SDK contains a filesystem name collision")
            aliases.add(alias)
        require(sum(info.file_size for info in members) + CURRENT_FLOOR <= free_bytes(extracted),
                "Actual SDK extraction does not fit its disk floor")
        extraction_deadline = time.monotonic() + 300
        for info in members:
            preparation_checkpoint(extraction_deadline, extracted)
            target = extracted / info.filename
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with packed.open(info) as original, target.open("xb") as output:
                    while True:
                        preparation_checkpoint(extraction_deadline, extracted)
                        chunk = original.read(1024 * 1024)
                        if not chunk:
                            break
                        output.write(chunk)
    sdk = extracted / "MiniAppSDK"
    archive = work / selected["archive"]
    base = ["node", "Scripts/MiniApps/miniapp.mjs", "--sdk", str(sdk), "--project", str(project)]
    cli = {}
    for operation, seconds in (("validate", 300), ("build", 600)):
        report = work / (operation + ".json")
        argv = base[:2] + [operation] + base[2:] + ["--report", str(report)]
        if operation == "build":
            argv += ["--archive", str(archive)]
        compiler = extracted / "node_modules/typescript/lib/typescript.js"
        require(compiler.is_file(), "Original packed Host TypeScript compiler is absent")
        fixture_env = dict(env, HANLIN_AUTHORING_TYPESCRIPT=str(compiler))
        event = owner.run("old-fixture-" + operation, argv, old_root, seconds, fixture_env)
        require(json.loads(report.read_bytes()).get("succeeded") is True,
                "Original old-compatible fixture CLI did not succeed")
        cli[operation] = {"exitCode": event["exitCode"], "timeoutSeconds": seconds,
                          "report": bound_file(report), "log": event["log"], "argv": argv}
    for relative, row in rows.items():
        require(record(current_root / relative) == row
                and record(project / Path(relative).name) == row, "Fixture source changed")
    return {"engine": "nativescript", "sourceFiles": rows, "originalCLI": cli,
            "archive": bound_file(archive)}, bound_file(sdk / "miniapp-sdk.json")


def old_admission(owner, old_root, current_root, old_dd, old_evidence, prepared, env, contract):
    from old_build_prefix_adapter import verify_products
    acceptance = json.loads((old_evidence / "acceptance.json").read_bytes())
    require(acceptance["status"] == "BUILD_PREFIX_EXECUTED_PASS"
            and acceptance["build"] == "EXECUTED_PASS" and acceptance["ui"] == "NOT_RUN"
            and acceptance["selectors"] == [] and acceptance["sha"] == OLD,
            "Original genuine old prefix did not complete")
    rows = [json.loads(line) for line in (old_evidence / "commands.jsonl").read_text().splitlines()]
    build = [row for row in rows if row["log"] == "build.log"]
    require(len(build) == 1 and build[0]["exit"] == 0 and build[0]["seconds"] <= 2400
            and build[0]["argv"] == acceptance["build_command"], "Old original build event differs")
    proof = verify_products(old_evidence)
    app = contract.product(old_dd / "Build/Products/Debug-iphonesimulator/HanlinMiniApps.app", "old")
    require(app["runtimeArchive"]["archive"] == record(old_root / "AI_HLY/RuntimeHostResources.zip"),
            "The old-compatible fixture must use the actual old app's complete shipping Host bytes")
    fixture_proof, sdk = fixture(owner, old_root, current_root, owner.evidence, env, contract)
    source_files = {name: record(old_root / name) for name in contract.OLD_SOURCE_FILES}
    value = {"schema": 1, "status": "EXECUTED_PASS_OLD_APP_BUILD_ONLY", "sourceSHA": OLD,
             "productCodeSourceSHA": OLD_CODE, "sourceRoot": str(old_root),
             "sourceFiles": source_files,
             "build": {"argv": build[0]["argv"], "exitCode": 0, "timeoutSeconds": 2400,
                       "cwd": str(old_root), "stopReason": None,
                       "durationSeconds": build[0]["seconds"],
                       "log": bound_file(old_evidence / "build.log")},
             "producerReceipt": bound_file(old_evidence / "acceptance.json"),
             "preparedSourceAdmission": prepared,
             "app": app,
             "fixture": fixture_proof, "sdkManifest": sdk,
             "originalThreeProductVerification": proof,
             "origin": "THIS_HOSTED_JOB_ORIGINAL_F45_PREFIX_NOT_RELABELED_MAC_PROOF"}
    path = owner.evidence / "old-admission.json"
    result = exclusive_json(path, value)
    contract.admit_old(str(path), result["sha256"], "nativescript", current_root)
    return result


def retain_products(owner, label, derived, env):
    require(label not in owner.retention_attempts, "Product retention has already been attempted")
    owner.retention_attempts.add(label)
    products = derived / "Build/Products"
    if not products.is_dir():
        return {"status": "NOT_CREATED"}
    # A native PAX container preserves files, links and macOS metadata for later
    # independent inspection. This does not claim a filesystem restore test.
    total = sum(path.lstat().st_size for path in products.rglob("*")
                if stat.S_ISREG(path.lstat().st_mode))
    required = total + total // 16 + 64 * 1024 * 1024 + CURRENT_FLOOR
    require(free_bytes(products) >= required, "Full product retention container does not fit")
    target = owner.evidence / (label + "-products.tar.gz")
    require(not target.exists(), "Product retention output already exists")
    event = owner.run(label + "-product-retention",
                      ["/usr/bin/tar", "--format", "pax", "--mac-metadata", "-czf", str(target),
                       "-C", str(derived), "Build/Products"], derived, 600, env,
                      reserve_seconds=UPLOAD_RESERVE_SECONDS,
                      growing_file=target, maximum_bytes=required-CURRENT_FLOOR)
    return {"status": "ORIGINAL_PRODUCT_CONTAINER_CREATED_NOT_RESTORE_TESTED",
            "archive": bound_file(target), "command": event,
            "logicalSourceBytes": total, "admittedArchiveUpperBytes": required - CURRENT_FLOOR,
            "capacityPolicy": "Conservative admission plus 250ms size/floor monitoring; no compression-size theorem or reclaim credit"}


def verify_release(release_path, release_sha):
    release_path = Path(release_path).resolve(strict=True)
    require(release_path == HERE / "release.json" and record(release_path)["sha256"] == release_sha,
            "Release path/digest differs")
    release = json.loads(release_path.read_bytes())
    require(release["status"] == "ROOT_APPROVED_ONE_HOSTED_F45_C118_NATIVE_MIGRATION"
            and release["rootReviewSHA256"] and re.fullmatch(r"[0-9a-f]{64}", release["rootReviewSHA256"]),
            "Source proposal has no exact root execution release")
    review = release["rootReview"]
    require(review["path"] == INFRASTRUCTURE_REVIEW_NAME
            and record(HERE / review["path"]) == {"bytes": review["bytes"], "sha256": review["sha256"]}
            and review["sha256"] == release["rootReviewSHA256"],
            "The separately supplied root review is absent or changed")
    require(release["oldSource"] == OLD and release["oldCodeSource"] == OLD_CODE
            and release["currentSource"] == CURRENT and release["scope"] == SCOPE,
            "The original source/scope changed")
    require(release["originalBounds"] == {
        "oldOuterSeconds": 5400, "oldBuildSeconds": 2400, "oldTypecheckSeconds": 120,
        "oldBootSeconds": 300, "currentOuterSeconds": 12600, "miniBuildSeconds": 3600,
        "a2uiSeconds": 360, "aiBuildSeconds": 1800, "initialInstallEachSeconds": 300,
        "upgradeInstallSeconds": 300, "nativeInvocationSeconds": 2100,
        "observerSeconds": 2100, "uiCaseSeconds": 420,
        "oldRequiredFreeBytes": OLD_REQUIRED, "currentRequiredFreeBytes": CURRENT_REQUIRED,
        "oldContinuousFloorBytes": OLD_FLOOR, "currentContinuousFloorBytes": CURRENT_FLOOR},
        "Original native timing/capacity bounds changed")
    require(release["newInfrastructureBounds"]["ownedSimulatorCleanup"] == CLEANUP_BOUNDS,
            "Separate owned-device cleanup bounds changed")
    require(release["newInfrastructureBounds"]["generatedAuditRoundTrip"] == AUDIT_BOUNDS,
            "Separate exact generated-audit reconciliation bounds changed")
    for name, row in release["infrastructureFiles"].items():
        require(record(ROOT / name) == row, "Infrastructure source changed: " + name)
    require(git(ROOT, "rev-parse", "HEAD").decode().strip() == os.environ["GITHUB_SHA"],
            "Infrastructure checkout differs from the dispatched revision")
    require(all(os.environ.get(name, "") == "" for name in
                ("HOST_PROOF_RUN_ID", "FOREGROUND_PROOF_RUN_ID", "RUNTIME_CORE_ARTIFACT_RUN_ID",
                 "RUNTIME_CORE_BUNDLE_ARCHIVE")), "The fixed migration route admits no alternate proof/artifact override")
    return release_path, release


def run(release_path, release_sha):
    global JOB_STARTED
    require(sys.platform == "darwin" and os.getuid() != 0 and sys.version_info >= (3, 11),
            "Use the actual non-root hosted Apple Python 3.11+ owner")
    require(os.environ.get("GITHUB_ACTIONS") == "true"
            and os.environ.get("GITHUB_REPOSITORY") == "davidpovarsky/hanlin-ai"
            and os.environ.get("GITHUB_RUN_ATTEMPT") == "1"
            and os.environ.get("GITHUB_EVENT_NAME") == "workflow_dispatch"
            and os.environ.get("HANLIN_MIGRATION_RUNNER_ENVIRONMENT") in {"github-hosted", "self-hosted"},
            "Unadmitted hosted invocation/retry or missing actual runner environment")
    release_path, release = verify_release(release_path, release_sha)
    job_clock = json.loads(Path(os.environ["HANLIN_MIGRATION_JOB_CLOCK"]).read_bytes())
    require(job_clock["runID"] == int(os.environ["GITHUB_RUN_ID"])
            and job_clock["runAttempt"] == 1 and job_clock["headSHA"] == os.environ["GITHUB_SHA"]
            and job_clock["runnerName"] == os.environ["RUNNER_NAME"]
            and job_clock["jobName"] == "shortcut-migration", "Actual hosted job clock differs")
    require(job_clock["actualJob"]["labels"] == ["xcode-27"]
            and job_clock["actualJob"]["runner_group_name"] == release["hostedEnvironment"]["runnerGroupName"]
            and job_clock["actualJob"]["runner_group_id"] == release["hostedEnvironment"]["runnerGroupID"],
            "The fresh job does not use the retained supported runner group and label")
    job_started = datetime.datetime.fromisoformat(job_clock["startedAt"].replace("Z", "+00:00")).timestamp()
    require(0 <= time.time() - job_started < HOSTED_JOB_SECONDS, "Invalid actual job start time")
    JOB_STARTED = job_started
    base = directory(ROOT / "hosted-migration")
    old_root, current_root = directory(base / "old"), directory(base / "current")
    old_dd, current_dd = base / "old-derived-data", base / "current-derived-data"
    directory(old_dd, absent=True)
    directory(current_dd, absent=True)
    evidence = directory(ROOT / "build/hosted-shortcut-migration", absent=True)
    evidence.mkdir()
    owner = Owner(evidence, job_started)
    terminal = {"schema": 1, "status": "FAILED", "nativeAcceptance": "NOT_RUN",
                "oldSource": OLD, "currentSource": CURRENT, "scope": SCOPE,
                "release": bound_file(release_path), "runID": os.environ["GITHUB_RUN_ID"],
                "runAttempt": 1, "startedUTC": utc(), "originalPairedInvocations": 0}
    exclusive_json(evidence / "invocation-intent.json", terminal)
    env = dict(os.environ, GIT_OPTIONAL_LOCKS="0", GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0")
    try:
        require(free_bytes(base) >= OLD_REQUIRED + CURRENT_REQUIRED,
                "Both retained cold native budgets do not fit before preparation")
        terminal["environment"] = native_environment(evidence / "initial-environment", release["hostedEnvironment"])
        before_old = source(old_root, OLD, release["oldInputs"])
        before_current = source(current_root, CURRENT, release["currentInputs"])
        require(before_old["tree"] == release["oldTree"]
                and before_current["tree"] == release["currentTree"], "Exact application tree changed")
        exclusive_json(evidence / "actual-job-clock.json", job_clock)
        no_consumers([old_root, current_root, old_dd, current_dd])
        require(git(old_root, "diff", "--name-only", OLD_CODE, OLD).decode().splitlines()
                == release["originalFourDocumentDelta"], "Historical product code was relabeled")
        prepare(owner, "old", old_root, env)
        require(source(old_root, OLD, release["oldInputs"]) == before_old,
                "Old original preparation changed tracked source")
        prepared_old = exclusive_json(evidence / "old-prepared-source-admission.json", before_old)
        old_resources, terminal["oldPreparedResourcesBefore"] = prepared_resources(
            owner, "old-before-prefix", old_root)
        old_binding = {"source": OLD, "productCodeBaseline": OLD_CODE,
                       "originalRunnerSHA256": release["oldInputs"]["Scripts/ProductSplit/run_native_acceptance.py"]["sha256"],
                       "ownedSimulatorName": "HanlinOld-f45-" + os.environ["GITHUB_RUN_ID"],
                       "expectedOldMetadata": release["expectedOldMetadata"]}
        binding_path = evidence / "old-prefix-binding.json"
        exclusive_json(binding_path, old_binding)
        old_dd.mkdir()
        terminal["oldEmptyDerivedData"] = empty_directory_identity(old_dd)
        old_evidence = evidence / "original-old-prefix"
        require(free_bytes(base) >= OLD_REQUIRED, "Original f45 cold admission failed")
        prefix_env = dict(env, HANLIN_DIAGNOSTIC_ROOT=str(old_root),
                          HANLIN_DIAGNOSTIC_BINDING=str(binding_path),
                          SPLIT_NATIVE_TEST_SCOPE="old_five_parameter_build_prefix",
                          SPLIT_EVIDENCE=str(old_evidence), SPLIT_DERIVED_DATA=str(old_dd))
        run_native_with_cleanup(owner, "original-old-prefix",
                  [sys.executable, str(HERE / "old_build_prefix_adapter.py")],
                  old_root, OLD_SECONDS, prefix_env, OLD_FLOOR, old_evidence,
                  old_binding["ownedSimulatorName"], RUNTIME,
                  terminal["environment"]["actualInstalledTools"]["xcrun"],
                  installed_tool, free_bytes, lambda: STOP)
        no_consumers([old_root, old_dd, old_evidence])
        _, terminal["oldPreparedResourcesAfterPrefix"] = prepared_resources(
            owner, "old-after-prefix", old_root, expected=old_resources)
        pins_old = package_pins(old_root, release["packageResolved"])
        exclusive_json(evidence / "old-41-package-pins.json", pins_old)
        # Keep current preparation independent, with exact package versions and
        # byte-verified non-hardlinked cache inputs from the completed producer.
        (current_root / "build").mkdir(exist_ok=True)
        exclusive_json(evidence / "current-package-copy.json", copy_independent_tree(
            old_root / "build/SourcePackages", current_root / "build/SourcePackages"))
        prepare(owner, "current", current_root, env, old_root)
        require(source(current_root, CURRENT, release["currentInputs"]) == before_current,
                "Current original preparation changed tracked source")
        exclusive_json(evidence / "current-prepared-source-admission.json", before_current)
        current_resources, terminal["currentPreparedResourcesBefore"] = prepared_resources(
            owner, "current-before-native", current_root, historical_current_profile=True)
        sys.path.insert(0, str(current_root / "Scripts/ProductSplit"))
        contract = importlib.import_module("shortcut_migration_contract")
        old = old_admission(owner, old_root, current_root, old_dd, old_evidence,
                            prepared_old, env, contract)
        terminal["oldAdmission"] = old
        terminal["oldProductRetention"] = retain_products(owner, "old", old_dd, env)
        current_dd.mkdir()
        terminal["currentEmptyDerivedData"] = empty_directory_identity(current_dd)
        before_environment = native_environment(evidence / "current-environment", release["hostedEnvironment"])
        require(before_environment == terminal["environment"], "Native toolchain/runtime changed between stages")
        source(old_root, OLD, release["oldInputs"])
        source(current_root, CURRENT, release["currentInputs"])
        pins_current = package_pins(current_root, release["packageResolved"])
        exclusive_json(evidence / "current-41-package-pins.json", pins_current)
        contract.admit_old(old["path"], old["sha256"], "nativescript", current_root)
        no_consumers([old_root, old_dd, current_root, current_dd])
        require(free_bytes(base) >= CURRENT_REQUIRED, "Original c118 cold admission failed")
        require(owner.job_remaining() > CURRENT_SECONDS + RETENTION_RESERVE_SECONDS,
                "Full original 12600 plus the separately admitted retention margin does not fit this hosted job")
        require(empty_directory_identity(current_dd) == terminal["currentEmptyDerivedData"],
                "The independently created current DerivedData changed before native invocation")
        paired_env = dict(env, SPLIT_EVIDENCE=str(evidence / "original-current"),
                          SPLIT_DERIVED_DATA=str(current_dd), PAIRED_TEST_SCOPE=SCOPE,
                          PAIRED_SIM_RUNTIME=RUNTIME, SHORTCUT_MIGRATION_OLD_ADMISSION=old["path"],
                          SHORTCUT_MIGRATION_OLD_ADMISSION_SHA256=old["sha256"])
        run_native_with_cleanup(owner, "original-current-paired",
                  [sys.executable, str(current_root / "Scripts/ProductSplit/run_paired_acceptance.py")],
                  current_root, CURRENT_SECONDS, paired_env, CURRENT_FLOOR,
                  evidence / "original-current/paired-product",
                  "HanlinPaired-" + os.environ["GITHUB_RUN_ID"], RUNTIME,
                  terminal["environment"]["actualInstalledTools"]["xcrun"],
                  installed_tool, free_bytes, lambda: STOP)
        path = evidence / "original-current/paired-product/acceptance.json"
        actual = json.loads(path.read_bytes())
        terminal["originalAcceptance"] = bound_file(path)
        terminal["nativeAcceptance"] = actual.get("status")
        require(actual.get("status") == "EXECUTED_PASS" and actual.get("sha") == CURRENT
                and actual.get("test_scope") == SCOPE and actual.get("runtime") == RUNTIME,
                "Original migration did not establish an executed pass")
        source(old_root, OLD, release["oldInputs"])
        source(current_root, CURRENT, release["currentInputs"])
        require(contract.admit_old(old["path"], old["sha256"], "nativescript", current_root)["sha256"]
                == old["sha256"], "Old product/source changed during real migration")
        no_consumers([old_root, old_dd, current_root, current_dd])
        terminal["status"] = "EXECUTED_PASS_GENUINE_HOSTED_MIGRATION"
    except BaseException as error:
        terminal["error"] = type(error).__name__ + ": " + str(error)
        terminal["status"] = "FAILED"
    finally:
        # Preserve the actual native failure as primary. Retention is a distinct
        # infrastructure phase and does not retry any build or test command.
        terminal["actualProcessLaunches"] = owner.launched
        terminal["ownedDeviceCleanup"] = owner.device_cleanup
        terminal["originalOldPrefixInvocations"] = sum(
            row["name"] == "original-old-prefix" for row in owner.launched)
        terminal["originalPairedInvocations"] = sum(
            row["name"] == "original-current-paired" for row in owner.launched)
        actual_path = evidence / "original-current/paired-product/acceptance.json"
        try:
            if actual_path.is_file():
                terminal["originalAcceptance"] = bound_file(actual_path)
                actual = json.loads(actual_path.read_bytes())
                terminal["nativeAcceptance"] = actual.get("status")
        except BaseException as error:
            terminal["originalAcceptanceReadError"] = type(error).__name__ + ": " + str(error)
            terminal["status"] = "FAILED"
        try:
            no_consumers([old_root, old_dd, current_root, current_dd])
            if terminal["originalPairedInvocations"]:
                terminal["environmentAfter"] = native_environment(
                    evidence / "after-environment", release["hostedEnvironment"])
                require(terminal["environmentAfter"] == terminal["environment"],
                        "The actual installed toolchain/runtime changed during native work")
                _, terminal["currentPreparedResourcesAfter"] = prepared_resources(
                    owner, "current-after-native", current_root,
                    historical_current_profile=True, expected=current_resources)
                _, terminal["oldPreparedResourcesAfterMigration"] = prepared_resources(
                    owner, "old-after-migration", old_root, expected=old_resources)
                after_old_pins = package_pins(old_root, release["packageResolved"])
                after_current_pins = package_pins(current_root, release["packageResolved"])
                terminal["oldPackagePinsAfter"] = exclusive_json(
                    evidence / "old-41-package-pins-after.json", after_old_pins)
                terminal["currentPackagePinsAfter"] = exclusive_json(
                    evidence / "current-41-package-pins-after.json", after_current_pins)
                require(after_old_pins == pins_old,
                        "Old package pins changed during current preparation/native work")
                require(after_current_pins == pins_current, "Current package pins changed during native work")
        except BaseException as error:
            terminal["postQualificationError"] = type(error).__name__ + ": " + str(error)
            terminal["status"] = "FAILED"
        try:
            # A failed post-source check must not silently suppress the separate
            # bounded attempt to retain actual produced binaries for diagnosis.
            no_consumers([old_root, old_dd, current_root, current_dd])
            if "old" not in owner.retention_attempts:
                terminal["oldProductRetention"] = retain_products(owner, "old", old_dd, env)
            terminal["currentProductRetention"] = retain_products(owner, "current", current_dd, env)
        except BaseException as error:
            terminal["retentionError"] = type(error).__name__ + ": " + str(error)
            terminal["status"] = "FAILED"
        terminal["commands"] = owner.events
        terminal["completedUTC"] = utc()
        terminal["freeBytesAfter"] = free_bytes(base)
        terminal["macNativeFailuresRemainHistorical"] = True
        terminal["physicalDeviceAcceptance"] = "NOT_RUN"
        exclusive_json(evidence / "route-terminal.json", terminal)
    print(json.dumps({"status": terminal["status"], "terminal": bound_file(evidence / "route-terminal.json")}, sort_keys=True))
    return 0 if terminal["status"] == "EXECUTED_PASS_GENUINE_HOSTED_MIGRATION" else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", type=Path, required=True)
    parser.add_argument("--release-sha256", required=True)
    parser.add_argument("--verify-release-only", action="store_true")
    args = parser.parse_args()
    for number in (signal.SIGINT, signal.SIGTERM):
        signal.signal(number, request_stop)
    if args.verify_release_only:
        verify_release(args.release, args.release_sha256)
        print("ROOT_RELEASE_VERIFIED_NO_NATIVE_COMMAND")
        return 0
    return run(args.release, args.release_sha256)


if __name__ == "__main__":
    raise SystemExit(main())
