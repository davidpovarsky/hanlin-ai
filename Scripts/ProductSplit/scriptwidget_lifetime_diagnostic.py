#!/usr/bin/env python3
"""One isolated, instrumented five-method diagnostic over the exact 4f source."""
from __future__ import annotations
import configparser
import hashlib
import importlib.util
import json
import os
import platform
import re
import shutil
import stat
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONTROL = ROOT / "Scripts/ProductSplit/LifetimeDiagnostic"
EVIDENCE = ROOT / "build/scriptwidget-lifetime-diagnostic"
PLATFORM = ROOT / "Packages/HanlinPlatform"
ADMISSION_BYTES = 35582036122
LIVE_FLOOR = 1073741824
OWNED_GROWTH_BYTES = 12 * 1024**3
MARKER_BYTES = 2 * 1024**2
ARTIFACT_BYTES = 8 * 1024**2
STACK_BYTES = 8 * 1024**2
COMPILED_RETENTION_BYTES = 2 * 1024**3
OWNER_COMMAND_LIMIT = 80
BASE_COMMIT = "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
BASE_TREE = "f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf"
DEVELOPER = "/Applications/Xcode_27.2.app/Contents/Developer"
STARTED = float(os.environ.get("COMPOSITION_ROUTE_STARTED_UNIX", "0"))
RECEIPT = {"schema": "hanlin-scriptwidget-five-diagnostic-v1", "status": "NOT_STARTED",
           "historicalRun": "46355513518", "historicalStatus": "FAIL",
           "historicalKnownGroupsClosed": True, "historicalEscapedPID": 12695,
           "historicalEscapedAncestry": "NOT_OBSERVED",
           "unmodifiedCurrentAcceptanceClaimed": False,
           "hostOrNativePreparationReplayed": False, "compiledProductsReused": False,
           "diagnosticTestInvocations": 0, "commands": [], "cleanupFailures": []}
OWNERS = []


def require(value, message):
    if not value:
        raise ValueError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def metadata(value):
    return [value.st_dev, value.st_ino, value.st_mode, value.st_uid, value.st_gid,
            value.st_nlink, value.st_size, value.st_mtime_ns, value.st_ctime_ns]


def whole(path, maximum, expected=None, *, system=False):
    path = Path(path)
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and not stat.S_ISLNK(before.st_mode)
            and before.st_nlink > 0 and before.st_size <= maximum
            and (before.st_uid == 0 if system else before.st_uid == os.getuid()),
            "Whole-file type/owner/positive-link/size admission: " + str(path))
    if not system:
        require(before.st_nlink == 1, "Owned input has an unexpected hard link")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        require(metadata(os.fstat(fd)) == metadata(before), "Opened file identity changed")
        raw = b""
        while len(raw) < before.st_size:
            part = os.read(fd, min(1024 * 1024, before.st_size - len(raw)))
            require(part, "Whole file became short")
            raw += part
        require(os.read(fd, 1) == b"" and metadata(os.fstat(fd)) == metadata(before),
                "Whole file changed while read")
    finally:
        os.close(fd)
    require(metadata(path.lstat()) == metadata(before), "Whole path changed after read")
    value = {"path": str(path), "bytes": len(raw), "sha256": digest(raw),
             "gitBlob": blob(raw), "mode": stat.S_IMODE(before.st_mode),
             "metadata": metadata(before)}
    if expected is not None:
        for key in ("bytes", "sha256", "gitBlob"):
            if key in expected:
                require(value[key] == expected[key], "Whole input mismatch: " + key + ":" + str(path))
    return raw, value


def put(path, raw):
    path = Path(path)
    require(path.parent.is_dir() and not path.parent.is_symlink(), "Output parent is not owned")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        view = memoryview(raw)
        while view:
            count = os.write(fd, view)
            require(count > 0, "Short owned output")
            view = view[count:]
    finally:
        os.close(fd)
    return whole(path, len(raw), {"bytes": len(raw), "sha256": digest(raw)})[1]


def json_put(path, value):
    return put(path, (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())


def load_module(path, name):
    module_spec = importlib.util.spec_from_file_location(name, path)
    require(module_spec is not None and module_spec.loader is not None, "Python module unavailable")
    module = importlib.util.module_from_spec(module_spec)
    sys.modules[name] = module
    module_spec.loader.exec_module(module)
    return module


def census_bytes(root, maximum):
    if not root.exists():
        return 0
    total, count, started = 0, 0, time.monotonic()
    for directory, directories, files in os.walk(root, followlinks=False):
        for name in directories + files:
            value = (Path(directory) / name).lstat()
            count += 1
            require(count <= 200000 and time.monotonic() - started <= 20,
                    "Owned allocation census exceeded its finite bound")
            total += value.st_blocks * 512
            require(total <= maximum, "Owned allocation exceeds the retained growth bound")
        directories[:] = [name for name in directories if not (Path(directory) / name).is_symlink()]
    return total


def live():
    require(0 < STARTED <= time.time() < STARTED + 12480, "Original active job deadline")
    require(shutil.disk_usage(ROOT).free >= LIVE_FLOOR, "Original 1GiB live floor")
    require(sum(len(owner.rows) for owner in OWNERS) <= OWNER_COMMAND_LIMIT, "Combined direct owner command cap")


def allocation_checkpoint(label):
    # The original live loop remains constant-time. A bounded census is made
    # between owned commands, never while the test deadline/ancestry poll runs.
    live()
    used = census_bytes(EVIDENCE, OWNED_GROWTH_BYTES)
    used += census_bytes(PLATFORM / ".build", OWNED_GROWTH_BYTES - used)
    require(used <= OWNED_GROWTH_BYTES, "Original 12GiB owned growth allowance")
    RECEIPT.setdefault("allocationCheckpoints", []).append(
        {"stage": label, "allocatedBytes": used, "freeBytes": shutil.disk_usage(ROOT).free})


def physical_source(rows, selections=None, lock=None):
    selections = selections or {}
    expected = {row["path"]: row for row in rows}
    actual_paths = set()
    for directory, directories, files in os.walk(PLATFORM, followlinks=False):
        directories[:] = [name for name in directories
                          if not (Path(directory) == PLATFORM and name in (".build", ".swiftpm"))]
        for name in directories:
            value = (Path(directory) / name).lstat()
            require(stat.S_ISDIR(value.st_mode) and not stat.S_ISLNK(value.st_mode),
                    "Platform source directory is not a real directory")
        for name in files:
            actual_paths.add((Path(directory) / name).relative_to(ROOT).as_posix())
    require(actual_paths == set(expected), "Complete Platform source membership changed")
    result = []
    for relative in sorted(expected):
        row = dict(expected[relative])
        selected = selections.get(relative, row)
        if lock is not None and relative == "Packages/HanlinPlatform/Package.resolved":
            selected = lock
        raw, observed = whole(ROOT / relative, 64 * 1024**2, selected)
        expected_mode = 0o755 if row["mode"] == "100755" else 0o644
        require(observed["mode"] == expected_mode, "Platform source file mode changed")
        result.append({"path": relative, "bytes": len(raw), "sha256": digest(raw),
                       "gitBlob": blob(raw), "mode": row["mode"]})
    return {"files": len(result), "logicalBytes": sum(row["bytes"] for row in result), "rows": result}


def replace_exact(relative, expected, content, mode):
    path = ROOT / relative
    whole(path, 64 * 1024**2, expected)
    temporary = path.with_name(path.name + ".lifetime-diagnostic-new")
    require(not temporary.exists() and not temporary.is_symlink(), "Unexpected overlay temporary")
    put(temporary, content)
    os.chmod(temporary, int(mode, 8) & 0o777)
    os.replace(temporary, path)
    whole(path, len(content), {"bytes": len(content), "sha256": digest(content), "gitBlob": blob(content)})


def pin_rows(lock_raw):
    value = json.loads(lock_raw)
    require(value.get("version") == 3 and isinstance(value.get("originHash"), str),
            "Genuine Platform resolver lock schema changed")
    rows = value.get("pins")
    require(isinstance(rows, list) and len(rows) == 6
            and len({row["identity"] for row in rows}) == 6, "Exactly six Platform pins required")
    return sorted(rows, key=lambda row: row["identity"])


def authenticated_checkout_origin(path, pin, number):
    """Authenticate SwiftPM's direct remote or its owned shared mirror chain."""
    observation = {"schema": "swiftpm-checkout-origin-chain-v1",
                   "identity": pin["identity"], "revision": pin["state"]["revision"],
                   "checkout": str(path), "status": "FAIL"}
    try:
        git_directory = path / ".git"
        for directory in (PLATFORM / ".build", PLATFORM / ".build/checkouts", path, git_directory):
            value = directory.lstat()
            require(stat.S_ISDIR(value.st_mode) and not stat.S_ISLNK(value.st_mode)
                    and value.st_uid == os.getuid(), "Checkout origin directory identity changed")
        config_raw, config_ref = whole(git_directory / "config", 65536)
        observation["checkoutConfig"] = config_ref
        config = configparser.RawConfigParser()
        config.read_string(config_raw.decode())
        origin = config.get('remote "origin"', "url")
        observation["originValueSHA256"] = digest(origin.encode())
        require(not any(section.lower() == "include" or section.lower().startswith("includeif ")
                        for section in config.sections()), "Checkout origin includes are not admitted")
        if origin.removesuffix(".git") == pin["location"].removesuffix(".git"):
            observation.update(route="DIRECT_PINNED_REMOTE", origin=origin)
        else:
            repositories = PLATFORM / ".build/repositories"
            mirror = Path(origin)
            require(mirror.is_absolute() and mirror.parent == repositories
                    and str(mirror) == origin and mirror.name not in ("", ".", ".."),
                    "Resolved dependency origin is neither pinned remote nor an owned SwiftPM mirror")
            observation.update(route="OWNED_SWIFTPM_SHARED_MIRROR", origin=origin)
            identities = []
            for directory in (repositories, mirror, mirror / "objects",
                              git_directory / "objects", git_directory / "objects/info"):
                value = directory.lstat()
                require(stat.S_ISDIR(value.st_mode) and not stat.S_ISLNK(value.st_mode)
                        and value.st_uid == os.getuid(), "Shared mirror directory identity changed")
                identities.append({"path": str(directory), "metadata": metadata(value)})
            observation["directories"] = identities
            mirror_raw, mirror_ref = whole(mirror / "config", 65536)
            observation["mirrorConfig"] = mirror_ref
            mirror_config = configparser.RawConfigParser()
            mirror_config.read_string(mirror_raw.decode())
            require(not any(section.lower() == "include" or section.lower().startswith("includeif ")
                            for section in mirror_config.sections()), "Mirror origin includes are not admitted")
            require(mirror_config.getboolean("core", "bare"), "SwiftPM origin mirror is not bare")
            mirror_origin = mirror_config.get('remote "origin"', "url")
            observation["mirrorOriginValueSHA256"] = digest(mirror_origin.encode())
            require(mirror_origin.removesuffix(".git") == pin["location"].removesuffix(".git"),
                    "SwiftPM mirror remote differs from the exact original pin")
            observation["mirrorOrigin"] = mirror_origin
            alternates, alternates_ref = whole(git_directory / "objects/info/alternates", 65536)
            observation["alternates"] = alternates_ref
            require(alternates.decode().splitlines() == [str(mirror / "objects")],
                    "Checkout shared object store is not the authenticated mirror")
            for row in identities:
                require(metadata(Path(row["path"]).lstat()) == row["metadata"],
                        "Shared mirror directory changed during authentication")
            whole(mirror / "config", 65536, mirror_ref)
            whole(git_directory / "objects/info/alternates", 65536, alternates_ref)
        whole(git_directory / "config", 65536, config_ref)
        observation["status"] = "PASS"
    except BaseException as error:
        observation["failure"] = {"type": type(error).__name__, "message": str(error)}
        raise
    finally:
        reference = json_put(EVIDENCE / ("checkout-%02d-origin.original.json" % number), observation)
        RECEIPT.setdefault("checkoutOriginObservations", []).append(reference)
    return reference


def authenticated_checkouts(owner, inputs):
    checkouts = PLATFORM / ".build/checkouts"
    require(checkouts.is_dir() and not checkouts.is_symlink(), "Actual SwiftPM checkouts are unavailable")
    entries = sorted(checkouts.iterdir())
    require(len(entries) == 6 and all(path.is_dir() and not path.is_symlink() for path in entries),
            "Actual checkout membership is not the complete six-package closure")
    by_revision = {row["state"]["revision"]: row for row in inputs["pins"]}
    require(len(by_revision) == 6, "Pinned revisions are not unique")
    results = []
    for number, path in enumerate(entries, 1):
        output = owner.run(["git", "-C", str(path), "rev-parse", "HEAD"],
                           "checkout-%02d-revision" % number, 30)
        revision = whole(output, 1024)[0].decode().strip()
        require(revision in by_revision, "Actual checkout revision is outside the exact original six pins")
        pin = by_revision[revision]
        output = owner.run(["git", "-C", str(path), "-c", "core.fsmonitor=false",
                            "status", "--porcelain=v1", "-z", "--untracked-files=all"],
                           "checkout-%02d-clean" % number, 30)
        require(whole(output, 65536)[0] == b"", "Resolved dependency checkout is dirty")
        origin_ref = authenticated_checkout_origin(path, pin, number)
        manifests = []
        expected = inputs["dependencyManifests"][pin["identity"]]
        actual = {item.name for item in path.iterdir()
                  if item.name == "Package.swift" or re.fullmatch(r"Package@swift-[0-9.]+\.swift", item.name)}
        require(actual == set(inputs["dependencyManifestNames"][pin["identity"]]),
                "Dependency manifest variants changed")
        for manifest in expected:
            _, record = whole(path / manifest["name"], 1024 * 1024, manifest)
            manifests.append(record)
        results.append({"identity": pin["identity"], "revision": revision, "location": pin["location"],
                        "path": str(path), "manifests": manifests, "originAuthentication": origin_ref})
    require({row["identity"] for row in results} == {row["identity"] for row in inputs["pins"]},
            "Resolved checkout identity set changed")
    return results


class Checkpoint:
    def __init__(self, owner_module, markers, artifacts, test_log):
        self.markers, self.artifacts, self.test_log = markers, artifacts, test_log
        self.last_size = 0
        self.last_progress = time.monotonic()
        self.sample = None
        self.sample_module = owner_module
        self.sample_tool = None

    def __call__(self, monitor):
        marker = self.markers.lstat()
        require(stat.S_ISREG(marker.st_mode) and marker.st_uid == os.getuid()
                and marker.st_nlink == 1 and marker.st_size <= MARKER_BYTES, "Marker identity or byte bound")
        if marker.st_size != self.last_size:
            self.last_size, self.last_progress = marker.st_size, time.monotonic()
        artifact_files = list(self.artifacts.iterdir())
        require(len(artifact_files) <= 16, "Diagnostic fixture artifact count bound")
        require(sum(path.lstat().st_size for path in artifact_files) <= ARTIFACT_BYTES,
                "Diagnostic fixture artifact aggregate bound")
        if self.sample is not None or time.monotonic() - self.last_progress < 30:
            return
        active = monitor.active()
        helpers = [row for row in active
                   if row["executable"] is not None
                   and Path(row["executable"]).name in ("swiftpm-testing", "swiftpm-testing-helper")
                   and row["executable"].startswith(DEVELOPER + "/")]
        target, reason = None, None
        if helpers:
            eligible = [row for row in helpers
                        if time.monotonic() - row["firstObservedMonotonic"] >= 30]
            if eligible:
                target = min(eligible, key=lambda row: row["firstObservedMonotonic"])
                reason = "Actual witnessed Swift Testing helper has no new flushed stage for 30 seconds"
        if target is None:
            return
        actual = monitor.api.snapshot(target["pid"])
        require(actual is not None
                and (actual["pid"], actual["startSeconds"], actual["startMicroseconds"], actual["uid"], actual["executable"])
                    == (target["pid"], target["startSeconds"], target["startMicroseconds"], target["uid"], target["executable"]),
                "Stack target identity changed; no sampling authority")
        _, self.sample_tool = whole("/usr/bin/sample", 16 * 1024**2, system=True)
        stack = EVIDENCE / "stalled-runner.sample.original.txt"
        sample = {"status": "STARTED", "reason": reason, "target": actual,
                  "tool": self.sample_tool, "stackPath": str(stack),
                  "sampleSeconds": 3, "maximumCommandSeconds": 10}
        self.sample = sample
        owner = self.sample_module.Owner(EVIDENCE, "stack", STARTED)
        OWNERS.append(owner)
        original_live = owner.live
        def stack_live():
            original_live()
            live()
            if stack.exists():
                require(stack.lstat().st_size <= STACK_BYTES, "Original sampled stack byte bound")
        owner.live = stack_live
        try:
            owner.run(["/usr/bin/sample", str(actual["pid"]), "3", "1", "-file", str(stack)],
                      "owned-stalled-runner", 10)
            _, sample["originalStack"] = whole(stack, STACK_BYTES)
            _, tool_after = whole("/usr/bin/sample", 16 * 1024**2, system=True)
            require(tool_after == self.sample_tool, "Actual sample executable changed")
            sample["status"] = "PASS_ORIGINAL_STACK_CAPTURE"
        except BaseException as error:
            sample["status"] = "FAIL"
            sample["failure"] = {"type": type(error).__name__, "message": str(error)}
            raise
        finally:
            sample["commands"] = owner.rows
            sample["targetAfter"] = monitor.api.snapshot(actual["pid"])
            json_put(EVIDENCE / "stack-capture.original.json", sample)


def source_markers(path, monitor_records, methods):
    raw, reference = whole(path, MARKER_BYTES)
    rows = []
    known = {}
    for closure in monitor_records:
        for row in closure.get("processes", []):
            known[row["first"]["pid"]] = row
    for line in raw.decode("utf-8").splitlines():
        parts = line.split("\t")
        require(len(parts) == 9 and parts[0] == "HLD1", "Malformed raw diagnostic stage")
        pid, ppid, pgid, thread, main, timestamp = map(int, parts[1:7])
        require(pid in known and thread > 0 and main in (0, 1) and timestamp > 0,
                "Diagnostic stage PID was not independently witnessed")
        require(re.fullmatch(r"[a-z][a-z0-9.-]{0,99}", parts[7]) is not None,
                "Unqualified diagnostic stage label")
        detail = bytes.fromhex(parts[8]).decode("utf-8")
        rows.append({"pid": pid, "ppid": ppid, "pgid": pgid, "thread": thread, "mainThread": bool(main),
                     "uptimeNanoseconds": timestamp, "stage": parts[7], "detail": detail,
                     "processBirth": [known[pid]["first"]["startSeconds"], known[pid]["first"]["startMicroseconds"]]})
    starts = [row["detail"] for row in rows if row["stage"] == "method.begin"]
    endings = [row["detail"] for row in rows if row["stage"] == "method.end"]
    require(all(name in methods for name in starts + endings), "Unexpected instrumented test method")
    require(not any(row["stage"].startswith("diagnostic.artifact.")
                    and row["stage"] != "diagnostic.artifact.written" for row in rows),
            "A diagnostic artifact failed its original write/bound")
    return {"original": reference, "rows": rows, "startedMethods": starts, "endedMethods": endings,
            "observedMethods": len(starts), "methodCompletionIsNotAssertionPass": True}



def compiled_file_reference(path):
    """Stream compiled bytes; do not allocate a potential2GiB product in RAM."""
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and not stat.S_ISLNK(before.st_mode)
            and before.st_uid == os.getuid() and before.st_nlink > 0
            and before.st_size <= COMPILED_RETENTION_BYTES,
            "Compiled input type/owner/link/size admission")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    hashed, count = hashlib.sha256(), 0
    try:
        require(metadata(os.fstat(fd)) == metadata(before), "Compiled input changed before open")
        while True:
            block = os.read(fd, 1024 * 1024)
            if not block:
                break
            count += len(block)
            require(count <= before.st_size, "Compiled input grew while read")
            hashed.update(block)
        require(count == before.st_size and metadata(os.fstat(fd)) == metadata(before),
                "Compiled input changed while read")
    finally:
        os.close(fd)
    require(metadata(path.lstat()) == metadata(before), "Compiled input changed after read")
    return {"bytes": count, "sha256": hashed.hexdigest(), "metadata": metadata(before)}

def retained_compilation():
    directory = PLATFORM / ".build/arm64-apple-macosx/debug"
    if not directory.is_dir() or directory.is_symlink():
        return {"status": "NOT_PRESENT", "productAcceptance": False}
    rows, total = [], 0
    for root, directories, files in os.walk(directory, followlinks=False):
        for name in sorted(directories + files):
            path = Path(root) / name
            value = path.lstat()
            relative = path.relative_to(directory).as_posix()
            require(len(rows) < 50000, "Compiled input retention count exceeds declared bound")
            row = {"path": relative, "mode": stat.S_IMODE(value.st_mode)}
            if stat.S_ISLNK(value.st_mode):
                target = os.readlink(path)
                resolved = (path.parent / target).resolve()
                require(resolved.is_relative_to(directory.resolve()), "Compiled symlink leaves the retained tree")
                row.update(type="symlink", target=target)
            elif stat.S_ISDIR(value.st_mode):
                row.update(type="directory")
            elif stat.S_ISREG(value.st_mode):
                reference = compiled_file_reference(path)
                total += reference["bytes"]
                require(total <= COMPILED_RETENTION_BYTES, "Compiled input retention exceeds 2GiB")
                row.update(type="file", bytes=reference["bytes"], sha256=reference["sha256"],
                           originalMetadata=reference["metadata"])
            else:
                raise ValueError("Unsupported actual compiled input type")
            rows.append(row)
        directories[:] = [name for name in directories if not (Path(root) / name).is_symlink()]
    return {"status": "WHOLE_EXISTING_INSTRUMENTED_COMPILED_INPUT_INVENTORY", "root": str(directory),
            "files": sum(row["type"] == "file" for row in rows), "logicalBytes": total, "rows": rows,
            "sourceIsInstrumented": True, "unmodifiedRuntimeAcceptance": False, "productAcceptance": False}

def lifetime_results(raw, expected, suite):
    require(len(expected) == len(set(expected)) == 5
            and all(re.fullmatch(r"[A-Za-z_]\w*", name) for name in expected)
            and suite == "Current ScriptWidget preparation lifetime",
            "Exactly five source-matched methods in the current named suite required")
    starts, passes, summaries, preambles, suite_starts, suite_passes = [], [], [], [], [], []
    for number, line in enumerate(raw.splitlines()):
        if line == "◇ Test run started.":
            preambles.append(number)
            continue
        start = re.fullmatch(r"◇ Test ([A-Za-z_]\w*)\(\) started\.", line)
        passed = re.fullmatch(r"✔ Test ([A-Za-z_]\w*)\(\) passed after ([0-9]+(?:\.[0-9]+)?) seconds\.", line)
        summary = re.fullmatch(r"✔ Test run with (\d+) tests in 1 suite passed after ([0-9]+(?:\.[0-9]+)?) seconds\.", line)
        suite_start = re.fullmatch(r'◇ Suite "' + re.escape(suite) + r'" started\.', line)
        suite_pass = re.fullmatch(r'✔ Suite "' + re.escape(suite) + r'" passed after ([0-9]+(?:\.[0-9]+)?) seconds\.', line)
        if start:
            starts.append((start.group(1), number))
        elif passed:
            passes.append((passed.group(1), number))
        elif summary:
            summaries.append((int(summary.group(1)), number))
        elif suite_start:
            suite_starts.append(number)
        elif suite_pass:
            suite_passes.append(number)
        elif line.startswith(("◇ Test ", "✔ Test ", "◇ Suite ", "✔ Suite ", "✘", "↷")):
            raise ValueError("Unqualified Swift Testing event: " + line[:400])
    require(len(preambles) == len(suite_starts) == len(suite_passes) == 1
            and len(starts) == len(passes) == 5
            and {name for name, _ in starts} == {name for name, _ in passes} == set(expected)
            and len(summaries) == 1 and summaries[0][0] == 5,
            "Five unique actual starts/passes, one named suite and one exact terminal count required")
    start_by_name, pass_by_name = dict(starts), dict(passes)
    require(preambles[0] < suite_starts[0]
            and all(suite_starts[0] < start_by_name[name] < pass_by_name[name] < suite_passes[0]
                    for name in expected)
            and suite_passes[0] < summaries[0][1],
            "Current-contract test event order differs")
    return {"status": "PASS_FIVE_ORIGINAL_CURRENT_CONTRACT_METHODS", "tests": 5,
            "passed": 5, "failed": 0, "skipped": 0, "suites": 1, "suite": suite,
            "methods": expected, "startLines": start_by_name, "passLines": pass_by_name,
            "preambleLine": preambles[0], "suiteStartLine": suite_starts[0],
            "suitePassLine": suite_passes[0], "terminalLine": summaries[0][1],
            "xctestBoilerplate": "An unrelated zero-XCTest summary is not accepted as these five Swift Testing results."}


def main():
    error = None
    applied = []
    original_lock = None
    resolved_lock = None
    inputs = None
    checkpoint = None
    owner = None
    monitor_module = None
    require(platform.system() == "Darwin" and platform.machine() == "arm64" and os.getuid() > 0,
            "This diagnostic requires the existing hosted Darwin arm64 runner")
    require(sys.version_info[:3] == (3, 12, 10) and sys.dont_write_bytecode,
            "Original Python3.12.10 with bytecode disabled required")
    require(os.environ.get("DEVELOPER_DIR") == DEVELOPER, "Exact original Xcode selection required")
    require(os.environ.get("GITHUB_REPOSITORY") == "davidpovarsky/hanlin-ai"
            and os.environ.get("GITHUB_JOB") == "scriptwidget-lifetime-diagnostic",
            "Exact hosted repository/job required")
    require(re.fullmatch(r"[0-9a-f]{40}", os.environ.get("GITHUB_SHA", "")) is not None,
            "Current source SHA missing")
    require(os.environ.get("OTEL_ENABLE_SWIFTLINT") is None, "Optional external manifest plugin must stay absent")
    require(0 < STARTED <= time.time() < STARTED + 12480, "Original shared clock unavailable")
    require(shutil.disk_usage(ROOT).free >= ADMISSION_BYTES, "Unchanged current35.58GB admission not met")
    require(not EVIDENCE.exists() and not EVIDENCE.is_symlink(), "Diagnostic evidence directory already exists")
    require(not (PLATFORM / ".build").exists() and not (PLATFORM / ".build").is_symlink(),
            "A genuine fresh diagnostic compile is required; no compiled product was retained")
    raw, request_ref = whole(CONTROL / "request.json", 1024 * 1024)
    request = json.loads(raw)
    require(request["schema"] == "hanlin-scriptwidget-five-diagnostic-request-v1"
            and request["ready"] is True and request["baseCommit"] == BASE_COMMIT
            and request["baseTree"] == BASE_TREE, "Root-bound diagnostic request is inactive or different")
    input_raw, input_ref = whole(CONTROL / "inputs.json", 2 * 1024**2, request["inputs"])
    inputs = json.loads(input_raw)
    require(inputs["baseCommit"] == BASE_COMMIT and inputs["baseTree"] == BASE_TREE
            and len(inputs["sourceRows"]) == 384 and len(inputs["overlays"]) == 5,
            "Exact original Platform/diagnostic source closure missing")
    for relative, reference in request["controlFiles"].items():
        whole(ROOT / relative, 2 * 1024**2, reference)
    EVIDENCE.mkdir(mode=0o700, parents=True)
    artifacts = EVIDENCE / "fixture-originals"
    artifacts.mkdir(mode=0o700)
    marker_path = EVIDENCE / "stages.original.tsv"
    put(marker_path, b"")
    RECEIPT.update(status="RUNNING_DIAGNOSTIC", startedUnix=time.time(), sourceCommit=os.environ["GITHUB_SHA"],
                   workflowRun=os.environ["GITHUB_RUN_ID"], workflowAttempt=os.environ["GITHUB_RUN_ATTEMPT"],
                   request=request_ref, inputs=input_ref, limits=request["limits"])
    try:
        owner_module = load_module(ROOT / "Scripts/ProductSplit/query_isolation_route_observed.py",
                                   "scriptwidget_original_owner_observed")
        monitor_module = load_module(CONTROL / "darwin_owned_processes.py", "scriptwidget_darwin_observer")
        require(owner_module.ROOT == ROOT and owner_module.ACTIVE_SECONDS == 12480
                and owner_module.LIVE_FLOOR == LIVE_FLOOR
                and owner_module.REGENERATION_ALLOWANCE_BYTES == OWNED_GROWTH_BYTES,
                "Original owner routing or resource declarations changed")
        owner = owner_module.Owner(EVIDENCE, "diagnostic", STARTED)
        OWNERS.append(owner)
        original_live = owner.live
        def combined_live():
            original_live()
            live()
        owner.live = combined_live
        source = owner.run(["git", "log", "-2", "--first-parent", "--format=tformat:%H%n%P%n%T", "HEAD"],
                           "source-lineage", 30)
        identity = whole(source, 4096)[0].decode().splitlines()
        require(len(identity) == 6 and identity[0] == os.environ["GITHUB_SHA"]
                and identity[1] == BASE_COMMIT and identity[3] == BASE_COMMIT
                and identity[4] == "aa992d9685af97c45ab15891eed3f6ea3d17293a"
                and identity[5] == BASE_TREE,
                "Diagnostic source must be the exact isolated sole-parent child of4f")
        RECEIPT["sourceTree"] = identity[2]
        changed = owner.run(["git", "diff", "--name-status", "-z", BASE_COMMIT, "HEAD", "--"],
                            "source-scope", 30)
        fields = whole(changed, 65536)[0].decode().split("\0")
        require(fields[-1] == "" and len(fields[:-1]) % 2 == 0, "Changed source tuple shape")
        actual_changes = dict(zip(fields[1:-1:2], fields[:-1:2]))
        require(actual_changes == request["publishedChanges"], "Isolated diagnostic source path set changed")
        whole(ROOT / "Scripts/ProductSplit/query_isolation_route.py", 128 * 1024, inputs["originalOwner"])
        original_lock = whole(PLATFORM / "Package.resolved", 65536, inputs["originalLock"])[0]
        RECEIPT["originalLock"] = put(EVIDENCE / "Package.resolved.before.original", original_lock)
        before = physical_source(inputs["sourceRows"])
        RECEIPT["sourceBefore"] = json_put(EVIDENCE / "source-before.original.json", before)
        tool = owner.run(["/usr/bin/sw_vers"], "macos-version", 30)
        observed_os = dict(line.split(":", 1) for line in whole(tool, 4096)[0].decode().splitlines())
        require({key: value.strip() for key, value in observed_os.items()}
                == {"ProductName": "macOS", "ProductVersion": "27.0.1", "BuildVersion": "26A434"},
                "Actual original4f macOS identity changed")
        RECEIPT["macOS"] = whole(tool, 4096)[1]
        tool = owner.run(["xcodebuild", "-version"], "xcode-version", 30)
        require(whole(tool, 4096)[0] == b"Xcode 27.2\nBuild version 27B52\n", "Original Xcode27B52 differs")
        RECEIPT["systemCompilerBefore"] = whole("/usr/bin/swiftc", 1024 * 1024,
                                                inputs["systemCompiler"], system=True)[1]
        tool = owner.run(["/usr/bin/swiftc", "--version"], "swift-version", 30)
        _, swift_ref = whole(tool, 4096, inputs["originalSwiftVersion"])
        RECEIPT["swiftVersion"] = swift_ref
        source_tree = owner.run(["git", "ls-tree", "-r", "-z", "HEAD", "--", "Packages/HanlinPlatform"],
                                "platform-tree-before", 30)
        tree_records = whole(source_tree, 256 * 1024)[0].split(b"\0")
        parsed = []
        for value in tree_records:
            if not value:
                continue
            prefix, path = value.decode().split("\t", 1)
            mode, kind, git_sha = prefix.split(" ")
            require(kind == "blob", "Unexpected Platform tree object")
            parsed.append({"path": path, "mode": mode, "gitBlob": git_sha})
        require(sorted(parsed, key=lambda row: row["path"]) == sorted(
            ({key: row[key] for key in ("path", "mode", "gitBlob")} for row in inputs["sourceRows"]),
            key=lambda row: row["path"]), "Actual384-row Platform Git tree differs")
        for row in inputs["overlays"]:
            before_raw = row["beforeContent"].encode()
            after_raw = row["afterContent"].encode()
            require(blob(before_raw) == row["before"]["gitBlob"] and digest(before_raw) == row["before"]["sha256"]
                    and blob(after_raw) == row["after"]["gitBlob"] and digest(after_raw) == row["after"]["sha256"],
                    "Diagnostic whole source overlay content differs")
            put(EVIDENCE / ("before-" + Path(row["repositoryPath"]).name), before_raw)
            put(EVIDENCE / ("after-" + Path(row["repositoryPath"]).name), after_raw)
            replace_exact(row["repositoryPath"], row["before"], after_raw, row["before"]["mode"])
            applied.append(row)
        selected = {row["repositoryPath"]: row["after"] for row in inputs["overlays"]}
        effective = physical_source(inputs["sourceRows"], selected)
        RECEIPT["instrumentedSource"] = json_put(EVIDENCE / "source-instrumented.original.json", effective)
        allocation_checkpoint("before-resolve")
        owner.diagnostic_descendants = monitor_module.DescendantMonitor(
            EVIDENCE / "resolve-descendants.original.jsonl", live=live)
        owner.run(["swift", "package", "--package-path", "Packages/HanlinPlatform", "resolve"],
                  "original-six-pin-resolve", 1200)
        owner.diagnostic_descendants = None
        resolved_lock, lock_ref = whole(PLATFORM / "Package.resolved", 65536)
        require(pin_rows(resolved_lock) == sorted(inputs["pins"], key=lambda row: row["identity"]),
                "Genuine resolver did not retain the exact original six package pins")
        RECEIPT["resolvedLock"] = put(EVIDENCE / "Package.resolved.after-resolve.original", resolved_lock)
        RECEIPT["checkouts"] = json_put(EVIDENCE / "six-checkouts.original.json",
                                      authenticated_checkouts(owner, inputs))
        effective = physical_source(inputs["sourceRows"], selected, lock=lock_ref)
        RECEIPT["sourceBeforeTest"] = json_put(EVIDENCE / "source-before-test.original.json", effective)
        test_log = EVIDENCE / "diagnostic-original-current-lifetime-five.log"
        allocation_checkpoint("before-test")
        checkpoint = Checkpoint(owner_module, marker_path, artifacts, test_log)
        monitor = monitor_module.DescendantMonitor(EVIDENCE / "test-descendants.original.jsonl",
                                                   checkpoint=checkpoint, live=live)
        owner.diagnostic_descendants = monitor
        environment = dict(os.environ)
        environment["PYTHONDONTWRITEBYTECODE"] = "1"
        environment["HANLIN_LIFETIME_DIAGNOSTIC_MARKERS"] = str(marker_path)
        environment["HANLIN_LIFETIME_DIAGNOSTIC_ARTIFACTS"] = str(artifacts)
        RECEIPT["diagnosticTestInvocations"] = 1
        output = owner.run(["swift", "test", "--package-path", "Packages/HanlinPlatform",
                            "--filter", inputs["filter"]], "original-current-lifetime-five",
                           1200, environment=environment)
        raw, reference = whole(output, 128 * 1024**2)
        RECEIPT["originalTestLog"] = reference
        RECEIPT["instrumentedMethodResults"] = lifetime_results(raw.decode(), inputs["methods"], inputs["suite"])
        RECEIPT["status"] = "PASS_INSTRUMENTED_FIVE_METHOD_DIAGNOSTIC"
    except BaseException as caught:
        error = caught
        RECEIPT["status"] = "FAIL"
        RECEIPT["failure"] = {"type": type(caught).__name__, "message": str(caught)}
    finally:
        RECEIPT["commands"] = [row for current in OWNERS for row in current.rows]
        RECEIPT["directOwnerCalls"] = len(RECEIPT["commands"])
        RECEIPT["knownDirectGroupsClosed"] = all(row.get("closed") is True for row in RECEIPT["commands"])
        closures = [row["descendantClosure"] for row in RECEIPT["commands"] if "descendantClosure" in row]
        RECEIPT["witnessedDescendantsClosed"] = bool(closures) and all(value["closed"] for value in closures)
        if checkpoint is not None:
            RECEIPT["stackCapture"] = checkpoint.sample
        try:
            if inputs is not None:
                RECEIPT["stages"] = json_put(EVIDENCE / "stages.qualified.json",
                                             source_markers(marker_path, closures, inputs["methods"]))
                RECEIPT["fixtureOriginals"] = [whole(path, 1024**2)[1] for path in sorted(artifacts.iterdir())]
                selected = {row["repositoryPath"]: row["after"] for row in applied}
                lock_ref = whole(PLATFORM / "Package.resolved", 65536)[1]
                if resolved_lock is not None:
                    require(whole(PLATFORM / "Package.resolved", 65536)[0] == resolved_lock,
                            "The compiler changed the genuine resolved lock")
                observed_after = physical_source(inputs["sourceRows"], selected, lock=lock_ref)
                RECEIPT["sourceAfterTest"] = json_put(EVIDENCE / "source-after-test.original.json", observed_after)
                if resolved_lock is not None:
                    require(observed_after == effective, "Instrumented compiler source changed during tests")
                allocation_checkpoint("after-test")
                compiled = retained_compilation()
                RECEIPT["compiledInputs"] = json_put(EVIDENCE / "compiled-inputs.original.json", compiled)
                if compiled["status"] == "WHOLE_EXISTING_INSTRUMENTED_COMPILED_INPUT_INVENTORY":
                    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
                        output.write("compiled_inputs=true\n")
        except BaseException as caught:
            RECEIPT["cleanupFailures"].append({"stage": "original-evidence-retention",
                                               "type": type(caught).__name__, "message": str(caught)})
            if error is None:
                error = caught
                RECEIPT["status"] = "FAIL"
        for row in reversed(applied):
            try:
                replace_exact(row["repositoryPath"], row["after"], row["beforeContent"].encode(),
                              row["before"]["mode"])
            except BaseException as caught:
                RECEIPT["cleanupFailures"].append({"path": row["repositoryPath"], "type": type(caught).__name__,
                                                   "message": str(caught)})
                if error is None:
                    error = caught
                    RECEIPT["status"] = "FAIL"
        if original_lock is not None:
            try:
                current = whole(PLATFORM / "Package.resolved", 65536)[1]
                require(pin_rows(whole(PLATFORM / "Package.resolved", 65536)[0])
                        == sorted(inputs["pins"], key=lambda row: row["identity"]),
                        "Unexpected lock pins; refuse to overwrite")
                replace_exact("Packages/HanlinPlatform/Package.resolved", current, original_lock, "100644")
                RECEIPT["sourceRestored"] = json_put(EVIDENCE / "source-restored.original.json",
                                                    physical_source(inputs["sourceRows"]))
            except BaseException as caught:
                RECEIPT["cleanupFailures"].append({"stage": "source-restoration", "type": type(caught).__name__,
                                                   "message": str(caught)})
                if error is None:
                    error = caught
                    RECEIPT["status"] = "FAIL"
        try:
            if "systemCompilerBefore" in RECEIPT:
                RECEIPT["systemCompilerAfter"] = whole("/usr/bin/swiftc", 1024 * 1024,
                                                       inputs["systemCompiler"], system=True)[1]
                require(RECEIPT["systemCompilerAfter"] == RECEIPT["systemCompilerBefore"],
                        "Fixed original compiler changed during the diagnostic")
        except BaseException as caught:
            RECEIPT["cleanupFailures"].append({"stage": "system-tool-stability",
                                               "type": type(caught).__name__, "message": str(caught)})
            if error is None:
                error = caught
                RECEIPT["status"] = "FAIL"
        RECEIPT["finishedUnix"], RECEIPT["freeAfter"] = time.time(), shutil.disk_usage(ROOT).free
        RECEIPT["instrumentationAdoptedIntoShippingSource"] = False
        json_put(EVIDENCE / "receipt.original.json", RECEIPT)
    if error is not None:
        raise error


if __name__ == "__main__":
    main()
