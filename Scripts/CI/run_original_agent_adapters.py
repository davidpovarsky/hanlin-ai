#!/usr/bin/env python3
"""Run only the four new original AgentSDK local-provider methods.

This is the original six-pin/owned-process route adapted to the real AgentSDK
package and its unchanged Platform dependency. No model inference, Application
method, original lifetime test, Host proof or native installer is executed here.
"""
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
CONTROL = ROOT / "Scripts/CI/OriginalModelAcceptance"
EVIDENCE = ROOT / "build/original-agent-adapters"
PLATFORM = ROOT / "Packages/HanlinAgentSDK"
SOURCE_ROOTS = (ROOT / "Packages/HanlinAgentSDK", ROOT / "Packages/HanlinPlatform")
ADMISSION_BYTES = 35582036122
LIVE_FLOOR = 1073741824
OWNED_GROWTH_BYTES = 12 * 1024**3
COMPILED_RETENTION_BYTES = 2 * 1024**3
OWNER_COMMAND_LIMIT = 80
BASE_COMMIT = "d07c467bd4f7fc18c81ab1a6ac543f3fc1e36830"
BASE_TREE = "4236363959c793bb3c3693d1495b5c3aa17c0eeb"
DEVELOPER = "/Applications/Xcode_27.2.app/Contents/Developer"
STARTED = float(os.environ.get("ADAPTER_ACCEPTANCE_STARTED_UNIX", "0"))
RECEIPT = {"schema": "hanlin-original-agent-adapters-four-v1", "status": "NOT_STARTED",
           "sourceMethodsChanged": False, "originalLifetimeMethodsExecuted": 0,
           "applicationMethodsExecuted": 0, "realModelInference": "NOT_RUN",
           "hostOrNativePreparationReplayed": False, "compiledProductsReused": False,
           "controlledBackendScope": "Real original provider/AgentSession with the original controlled fixture driver",
           "unmodifiedTestInvocations": 0, "commands": [], "cleanupFailures": []}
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
    for source_root in SOURCE_ROOTS:
        require(source_root.is_dir() and not source_root.is_symlink(), "Original source root is unavailable")
        for directory, directories, files in os.walk(source_root, followlinks=False):
            directories[:] = [name for name in directories
                              if not (Path(directory) == source_root and name in (".build", ".swiftpm"))]
            for name in directories:
                value = (Path(directory) / name).lstat()
                require(stat.S_ISDIR(value.st_mode) and not stat.S_ISLNK(value.st_mode),
                        "Original package source directory is not a real directory")
            for name in files:
                actual_paths.add((Path(directory) / name).relative_to(ROOT).as_posix())
    require(actual_paths == set(expected), "Complete AgentSDK and Platform source membership changed")
    result = []
    for relative in sorted(expected):
        row = dict(expected[relative])
        selected = selections.get(relative, row)
        if lock is not None and relative == "Packages/HanlinAgentSDK/Package.resolved":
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
    return {"status": "WHOLE_EXISTING_UNMODIFIED_COMPILED_INPUT_INVENTORY", "root": str(directory),
            "files": sum(row["type"] == "file" for row in rows), "logicalBytes": total, "rows": rows,
            "sourceIsInstrumented": False, "unmodifiedRuntimeAcceptance": False, "productAcceptance": False}

def adapter_results(raw, expected, suite):
    require(len(expected) == len(set(expected)) == 4
            and all(re.fullmatch(r"[A-Za-z_]\w*", name) for name in expected)
            and suite == "Original local text host adapter",
            "Exactly four original AgentSDK methods in the selected suite required")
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
            and len(starts) == len(passes) == 4
            and {name for name, _ in starts} == {name for name, _ in passes} == set(expected)
            and len(summaries) == 1 and summaries[0][0] == 4,
            "Four unique actual starts/passes, one named suite and one exact terminal count required")
    start_by_name, pass_by_name = dict(starts), dict(passes)
    require(preambles[0] < suite_starts[0]
            and all(suite_starts[0] < start_by_name[name] < pass_by_name[name] < suite_passes[0]
                    for name in expected)
            and suite_passes[0] < summaries[0][1],
            "Current-contract test event order differs")
    return {"status": "PASS_FOUR_ORIGINAL_AGENT_ADAPTER_METHODS", "tests": 4,
            "passed": 4, "failed": 0, "skipped": 0, "suites": 1, "suite": suite,
            "methods": expected, "startLines": start_by_name, "passLines": pass_by_name,
            "preambleLine": preambles[0], "suiteStartLine": suite_starts[0],
            "suitePassLine": suite_passes[0], "terminalLine": summaries[0][1],
            "xctestBoilerplate": "An unrelated zero-XCTest summary is not accepted as these four Swift Testing results."}


def main():
    error = None
    original_lock = None
    resolved_lock = None
    inputs = None
    owner = None
    monitor_module = None
    require(platform.system() == "Darwin" and platform.machine() == "arm64" and os.getuid() > 0,
            "This unmodified continuation requires the existing hosted Darwin arm64 runner")
    require(sys.version_info[:3] == (3, 12, 10) and sys.dont_write_bytecode,
            "Original Python3.12.10 with bytecode disabled required")
    require(os.environ.get("DEVELOPER_DIR") == DEVELOPER, "Exact original Xcode selection required")
    require(os.environ.get("GITHUB_REPOSITORY") == "davidpovarsky/hanlin-ai"
            and os.environ.get("GITHUB_JOB") == "original-agent-adapters",
            "Exact hosted repository/job required")
    require(re.fullmatch(r"[0-9a-f]{40}", os.environ.get("GITHUB_SHA", "")) is not None,
            "Current source SHA missing")
    require(os.environ.get("OTEL_ENABLE_SWIFTLINT") is None, "Optional external manifest plugin must stay absent")
    require(all(name not in os.environ for name in
                ("HANLIN_LIFETIME_DIAGNOSTIC_MARKERS", "HANLIN_LIFETIME_DIAGNOSTIC_ARTIFACTS")),
            "Unmodified acceptance does not admit diagnostic fixture environment variables")
    require(0 < STARTED <= time.time() < STARTED + 12480, "Original shared clock unavailable")
    require(shutil.disk_usage(ROOT).free >= ADMISSION_BYTES, "Unchanged current35.58GB admission not met")
    require(not EVIDENCE.exists() and not EVIDENCE.is_symlink(), "Unmodified evidence directory already exists")
    require(not (PLATFORM / ".build").exists() and not (PLATFORM / ".build").is_symlink(),
            "A genuine fresh unmodified compile is required; no reusable compiled product was retained")
    raw, request_ref = whole(CONTROL / "request.json", 1024 * 1024)
    request = json.loads(raw)
    require(request["schema"] == "hanlin-original-agent-adapters-request-v1"
            and request["ready"] is True and request["baseCommit"] == BASE_COMMIT
            and request["baseTree"] == BASE_TREE, "Root-bound unmodified request is inactive or different")
    input_raw, input_ref = whole(CONTROL / "inputs.json", 2 * 1024**2, request["inputs"])
    inputs = json.loads(input_raw)
    require(inputs["schema"] == "hanlin-original-agent-adapters-inputs-v1"
            and inputs["baseCommit"] == BASE_COMMIT and inputs["baseTree"] == BASE_TREE
            and len(inputs["sourceRows"]) == inputs["sourceCount"] and inputs["overlays"] == [],
            "Complete original AgentSDK/Platform source rows and zero source overlays required")
    for relative, reference in request["controlFiles"].items():
        whole(ROOT / relative, 2 * 1024**2, reference)
    EVIDENCE.mkdir(mode=0o700, parents=True)
    RECEIPT.update(status="RUNNING_ORIGINAL_AGENT_ADAPTERS", startedUnix=time.time(), sourceCommit=os.environ["GITHUB_SHA"],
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
        owner = owner_module.Owner(EVIDENCE, "agent-adapters", STARTED)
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
                and identity[4] == "2d70eff4f19403ccd81a0ef2e09557392e4e644a"
                and identity[5] == BASE_TREE,
                "Adapter acceptance source must be the exact isolated sole-parent child ofd07")
        RECEIPT["sourceTree"] = identity[2]
        changed = owner.run(["git", "diff", "--name-status", "-z", BASE_COMMIT, "HEAD", "--"],
                            "source-scope", 30)
        fields = whole(changed, 65536)[0].decode().split("\0")
        require(fields[-1] == "" and len(fields[:-1]) % 2 == 0, "Changed source tuple shape")
        actual_changes = dict(zip(fields[1:-1:2], fields[:-1:2]))
        require(actual_changes == request["publishedChanges"], "Isolated unmodified source path set changed")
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
        source_tree = owner.run(["git", "ls-tree", "-r", "-z", "HEAD", "--", "Packages/HanlinAgentSDK", "Packages/HanlinPlatform"],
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
            key=lambda row: row["path"]), "Actual complete two-package Git tree differs")
        allocation_checkpoint("before-resolve")
        owner.diagnostic_descendants = monitor_module.DescendantMonitor(
            EVIDENCE / "resolve-descendants.original.jsonl", live=live)
        owner.run(["swift", "package", "--package-path", "Packages/HanlinAgentSDK", "resolve"],
                  "original-six-pin-resolve", 1200)
        owner.diagnostic_descendants = None
        resolved_lock, lock_ref = whole(PLATFORM / "Package.resolved", 65536)
        require(pin_rows(resolved_lock) == sorted(inputs["pins"], key=lambda row: row["identity"]),
                "Genuine resolver did not retain the exact original six package pins")
        RECEIPT["resolvedLock"] = put(EVIDENCE / "Package.resolved.after-resolve.original", resolved_lock)
        RECEIPT["checkouts"] = json_put(EVIDENCE / "six-checkouts.original.json",
                                      authenticated_checkouts(owner, inputs))
        effective = physical_source(inputs["sourceRows"], lock=lock_ref)
        RECEIPT["sourceBeforeTest"] = json_put(EVIDENCE / "source-before-test.original.json", effective)
        allocation_checkpoint("before-test")
        monitor = monitor_module.DescendantMonitor(EVIDENCE / "test-descendants.original.jsonl", live=live)
        owner.diagnostic_descendants = monitor
        environment = dict(os.environ)
        environment["PYTHONDONTWRITEBYTECODE"] = "1"
        RECEIPT["unmodifiedTestInvocations"] = 1
        output = owner.run(["swift", "test", "--package-path", "Packages/HanlinAgentSDK",
                            "--filter", inputs["filter"]], "original-local-adapter-four",
                           1200, environment=environment)
        raw, reference = whole(output, 128 * 1024**2)
        RECEIPT["originalTestLog"] = reference
        RECEIPT["methodResults"] = adapter_results(raw.decode(), inputs["methods"], inputs["suite"])
        RECEIPT["status"] = "PASS_ORIGINAL_AGENT_ADAPTER_FOUR"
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
        try:
            if inputs is not None:
                lock_ref = whole(PLATFORM / "Package.resolved", 65536)[1]
                if resolved_lock is not None:
                    require(whole(PLATFORM / "Package.resolved", 65536)[0] == resolved_lock,
                            "The compiler changed the genuine resolved lock")
                observed_after = physical_source(inputs["sourceRows"], lock=lock_ref)
                RECEIPT["sourceAfterTest"] = json_put(EVIDENCE / "source-after-test.original.json", observed_after)
                if resolved_lock is not None:
                    require(observed_after == effective, "Unmodified compiler source changed during tests")
                allocation_checkpoint("after-test")
                compiled = retained_compilation()
                RECEIPT["compiledInputs"] = json_put(EVIDENCE / "compiled-inputs.original.json", compiled)
                if compiled["status"] == "WHOLE_EXISTING_UNMODIFIED_COMPILED_INPUT_INVENTORY":
                    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
                        output.write("compiled_inputs=true\n")
        except BaseException as caught:
            RECEIPT["cleanupFailures"].append({"stage": "original-evidence-retention",
                                               "type": type(caught).__name__, "message": str(caught)})
            if error is None:
                error = caught
                RECEIPT["status"] = "FAIL"
        if original_lock is not None:
            try:
                current = whole(PLATFORM / "Package.resolved", 65536)[1]
                require(pin_rows(whole(PLATFORM / "Package.resolved", 65536)[0])
                        == sorted(inputs["pins"], key=lambda row: row["identity"]),
                        "Unexpected lock pins; refuse to overwrite")
                replace_exact("Packages/HanlinAgentSDK/Package.resolved", current, original_lock, "100644")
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
                        "Fixed original compiler changed during the unmodified continuation")
        except BaseException as caught:
            RECEIPT["cleanupFailures"].append({"stage": "system-tool-stability",
                                               "type": type(caught).__name__, "message": str(caught)})
            if error is None:
                error = caught
                RECEIPT["status"] = "FAIL"
        RECEIPT["finishedUnix"], RECEIPT["freeAfter"] = time.time(), shutil.disk_usage(ROOT).free
        RECEIPT["instrumentationAdoptedIntoShippingSource"] = False
        RECEIPT["originalAgentAdapterAcceptanceClaimed"] = RECEIPT["status"] == "PASS_ORIGINAL_AGENT_ADAPTER_FOUR"
        json_put(EVIDENCE / "receipt.original.json", RECEIPT)
    if error is not None:
        raise error


if __name__ == "__main__":
    main()
