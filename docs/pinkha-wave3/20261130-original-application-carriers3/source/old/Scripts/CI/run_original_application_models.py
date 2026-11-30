#!/usr/bin/env python3
"""Build and test the full original AI_Hanlin catalog/store source carriers.

An old4f run writes one real old-schema store. A separately authorized current
run consumes that closed store, executes the three original catalog methods and
the separate original NativeScript handler/state method, then migrates and
reopens in two distinct App processes. This is not the Anytype
host, a replacement schema, a SwiftPM stand-in or accepted-suite replay.
"""
from __future__ import annotations
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import platform
import re
import shlex
import shutil
import stat
import sys
import time
from types import SimpleNamespace
import uuid

ROOT = Path(__file__).resolve().parents[2]
CONTROL = ROOT / "Scripts/CI/OriginalApplicationAcceptance"
EVIDENCE = ROOT / "build/original-application-models"
LOGS = EVIDENCE / "simulator-logs"
DERIVED = ROOT / "build/OriginalApplicationDerivedData"
PACKAGES = ROOT / "build/SourcePackages"
LOCK = "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
PROVENANCE = "AI_HLY/Downstream/AgentDiagnostics/HanlinDiagnosticsBuildProvenance.json"
OWNER_SOURCE = ROOT / "Scripts/ProductSplit/original_application_owner.py"
ADMISSION_BYTES = 35582036122
LIVE_FLOOR = 1073741824
GROWTH_CAP = 12 * 1024**3
PRODUCT_CAP = 6 * 1024**3
STARTED = float(os.environ.get("APPLICATION_MODEL_ACCEPTANCE_STARTED_UNIX", "0"))
RECEIPT = {"schema": "hanlin-original-application-model-acceptance-v1", "status": "NOT_STARTED",
           "commands": [], "cleanupFailures": [], "acceptedSuitesReplayed": [],
           "focusedMethodsExecuted": [], "realGGUFInference": "NOT_RUN",
           "oldStoreReplacedByNewSchemaFixture": False, "productionDeclarationsChanged": False}
OWNERS = []


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def metadata(value):
    return tuple(getattr(value, "st_" + name) for name in
                 ("dev", "ino", "mode", "uid", "gid", "nlink", "size", "mtime_ns", "ctime_ns"))


def whole(path, maximum=2 * 1024**2):
    path = Path(path)
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_uid == os.getuid()
            and before.st_nlink == 1 and before.st_size <= maximum, "Owned source admission: " + str(path))
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        require(metadata(os.fstat(fd)) == metadata(before), "Input changed before open")
        raw = bytearray()
        while len(raw) < before.st_size:
            part = os.read(fd, min(1048576, before.st_size - len(raw)))
            require(part, "Input became short")
            raw.extend(part)
        require(os.read(fd, 1) == b"" and metadata(os.fstat(fd)) == metadata(before), "Input changed while read")
    finally:
        os.close(fd)
    require(metadata(path.lstat()) == metadata(before), "Input path changed after read")
    return bytes(raw)


def identity(path, maximum=128 * 1024**2):
    path = Path(path)
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and not stat.S_ISLNK(before.st_mode)
            and before.st_uid == os.getuid() and before.st_nlink > 0 and before.st_size <= maximum,
            "File identity admission: " + str(path))
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    hashed = hashlib.sha256()
    git = hashlib.sha1(b"blob " + str(before.st_size).encode() + b"\0")
    count = 0
    try:
        require(metadata(os.fstat(fd)) == metadata(before), "File changed before hashing")
        while True:
            block = os.read(fd, 1048576)
            if not block:
                break
            count += len(block)
            require(count <= before.st_size, "File grew during hashing")
            hashed.update(block)
            git.update(block)
        require(count == before.st_size and metadata(os.fstat(fd)) == metadata(before), "File changed during hashing")
    finally:
        os.close(fd)
    require(metadata(path.lstat()) == metadata(before), "File path changed after hashing")
    return {"path": str(path), "bytes": count, "sha256": hashed.hexdigest(), "gitBlob": git.hexdigest(),
            "mode": "100755" if before.st_mode & 0o111 else "100644"}


def ref(path, maximum=128 * 1024**2):
    row = identity(path, maximum)
    return {key: row[key] for key in ("path", "bytes", "sha256")}


def put(path, raw):
    path = Path(path)
    require(path.parent.is_dir() and not path.parent.is_symlink(), "Output parent is not owned")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        view = memoryview(raw)
        while view:
            count = os.write(fd, view)
            require(count > 0, "Short output write")
            view = view[count:]
        os.fsync(fd)
    finally:
        os.close(fd)
    require(whole(path, max(2 * 1024**2, len(raw))) == raw, "Output readback differs")
    return ref(path, max(128 * 1024**2, len(raw)))


def json_put(path, value):
    return put(path, (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode())


def module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    result = importlib.util.module_from_spec(spec)
    sys.modules[name] = result
    spec.loader.exec_module(result)
    return result


def live():
    require(0 < STARTED <= time.time() < STARTED + 12480, "Original active deadline and cleanup margin")
    require(shutil.disk_usage(ROOT).free >= LIVE_FLOOR, "Original 1GiB live free-space floor")
    require(sum(len(owner.rows) for owner in OWNERS) <= 80, "Combined original direct-command bound")


def allocation(label):
    live()
    total, count, started = 0, 0, time.monotonic()
    for root in (ROOT / "build", ROOT / "Packages", ROOT / "Vendor"):
        if not root.exists():
            continue
        for directory, directories, files in os.walk(root, followlinks=False):
            for name in directories + files:
                value = (Path(directory) / name).lstat()
                total += value.st_blocks * 512
                count += 1
                require(count <= 250000 and time.monotonic() - started < 30,
                        "Owned allocation census exceeded its finite bound")
            directories[:] = [name for name in directories if not (Path(directory) / name).is_symlink()]
    baseline = RECEIPT.setdefault("initialOwnedAllocatedBytes", total)
    require(total - baseline <= GROWTH_CAP, "Original12GiB allocation growth bound")
    RECEIPT.setdefault("allocationCheckpoints", []).append(
        {"stage": label, "allocatedBytes": total, "growthBytes": total - baseline,
         "freeBytes": shutil.disk_usage(ROOT).free})


def tree_rows(raw):
    result = {}
    for value in raw.split(b"\0"):
        if not value:
            continue
        header, name = value.split(b"\t", 1)
        mode, kind, git_blob = header.decode().split()
        path = name.decode()
        require(kind == "blob" and mode in ("100644", "100755", "120000") and path not in result
                and not Path(path).is_absolute() and all(part not in ("", ".", "..") for part in path.split("/")),
                "Unexpected original source tree row")
        result[path] = {"gitBlob": git_blob, "mode": mode}
    require(0 < len(result) <= 25000, "Original source tree count exceeds its finite bound")
    return result


def snapshot(tree, expected, *, additions=None):
    result, total = {}, 0
    for path, git_row in sorted(tree.items()):
        live()
        if git_row["mode"] == "120000":
            target = ROOT / path
            before = target.lstat()
            require(stat.S_ISLNK(before.st_mode) and before.st_uid == os.getuid(), "Tracked symlink type/owner differs")
            value = os.readlink(target)
            raw = value.encode()
            require(not Path(value).is_absolute() and len(raw) <= 4096
                    and (target.parent / value).resolve().is_relative_to(ROOT)
                    and metadata(target.lstat()) == metadata(before), "Tracked source link escapes or changed")
            actual = {"bytes": len(raw), "sha256": sha(raw),
                      "gitBlob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest(),
                      "mode": "120000"}
        else:
            actual = identity(ROOT / path)
        total += actual["bytes"]
        require(total <= 2 * 1024**3, "Complete tracked source exceeds its fixed logical-byte bound")
        wanted = expected.get(path, git_row)
        require(all(actual[key] == wanted[key] for key in wanted), "Physical tracked source differs: " + path)
        result[path] = {key: actual[key] for key in ("bytes", "sha256", "gitBlob", "mode")}
    for path, wanted in sorted((additions or {}).items()):
        require(path not in result, "Generated source role aliases tracked input")
        actual = identity(ROOT / path)
        require(all(actual[key] == wanted[key] for key in wanted), "Declared untracked effective input changed: " + path)
        result[path] = {key: actual[key] for key in ("bytes", "sha256", "gitBlob", "mode")}
    return {"schema": "hanlin-original-application-effective-source-v1", "sourceCommit": os.environ["GITHUB_SHA"],
            "rows": result, "trackedFiles": len(tree), "declaredGeneratedInputs": sorted(additions or {}),
            "generatedTrackedDifferences": sorted(expected), "logicalBytes": total}


def physical_products(path, maximum):
    path = Path(path)
    require(path.is_dir() and not path.is_symlink(), "Actual product directory is absent")
    rows, total = [], 0
    for directory, directories, files in os.walk(path, followlinks=False):
        for name in sorted(directories + files):
            item = Path(directory) / name
            observed = item.lstat()
            relative = item.relative_to(path).as_posix()
            require(len(rows) < 100000, "Actual product inventory count bound")
            row = {"path": relative, "mode": stat.S_IMODE(observed.st_mode)}
            if stat.S_ISLNK(observed.st_mode):
                target = os.readlink(item)
                require(not Path(target).is_absolute() and (item.parent / target).resolve().is_relative_to(path.resolve()),
                        "Original product symlink escapes its owned tree")
                row.update(type="symlink", target=target)
            elif stat.S_ISDIR(observed.st_mode):
                row["type"] = "directory"
            elif stat.S_ISREG(observed.st_mode):
                original = identity(item, maximum)
                total += original["bytes"]
                require(total <= maximum, "Actual product inventory byte bound")
                row.update(type="file", bytes=original["bytes"], sha256=original["sha256"])
            else:
                raise ValueError("Unexpected original product file type")
            rows.append(row)
        directories[:] = [name for name in directories if not (Path(directory) / name).is_symlink()]
    return {"root": str(path), "rows": rows, "logicalBytes": total,
            "source": os.environ["GITHUB_SHA"], "prunedOrRebuiltForRetention": False}


def compiler_filelists(required):
    root = DERIVED / "Build/Intermediates.noindex"
    require(root.is_dir() and not root.is_symlink(), "Actual compiler intermediates are absent")
    rows, total, visited = [], 0, 0
    require(set(required) == {"AI_Hanlin", "HanlinApp", "AI_HLYTests"},
            "Original full library, actual App host and test compiler targets are required")
    # The original PBX target is AI_HLY and its explicit Swift module is
    # HanlinApp. Retain the real file list rather than assume those names are
    # identical. Both names remain scoped to that one original build target.
    filelist_names = {"AI_Hanlin": {"AI_Hanlin.SwiftFileList"},
                      "HanlinApp": {"AI_HLY.SwiftFileList", "HanlinApp.SwiftFileList"},
                      "AI_HLYTests": {"AI_HLYTests.SwiftFileList"}}
    target_directories = {"AI_Hanlin": "AI_Hanlin.build", "HanlinApp": "AI_HLY.build",
                          "AI_HLYTests": "AI_HLYTests.build"}
    joins = {name: [] for name in required}
    output = EVIDENCE / "original-compiler-filelists"
    output.mkdir(mode=0o700)
    for directory, directories, files in os.walk(root, followlinks=False):
        visited += len(directories) + len(files)
        require(visited <= 200000, "Compiler file-list inventory exceeds its finite bound")
        directories[:] = [name for name in directories if not (Path(directory) / name).is_symlink()]
        for name in sorted(files):
            if not name.endswith((".SwiftFileList", ".LinkFileList")):
                continue
            path = Path(directory) / name
            raw = whole(path, 4 * 1024**2)
            total += len(raw)
            require(total <= 32 * 1024**2 and len(rows) < 2048, "Compiler file-list retention bound")
            copied = put(output / ("%04d.original" % len(rows)), raw)
            rows.append({"original": ref(path, 4 * 1024**2), "relativePath": path.relative_to(root).as_posix(),
                         "retained": copied})
            for target, sources in required.items():
                if name not in filelist_names[target] or target_directories[target] not in path.parts:
                    continue
                tokens = shlex.split(raw.decode("utf-8"))
                require(len(tokens) == len(set(tokens)), "The original compiler list has duplicate inputs")
                actual = set()
                for token in tokens:
                    source = Path(token)
                    require(source.is_absolute() and source.resolve(strict=True) == source,
                            "Actual compiler input path is not absolute and canonical")
                    if source.is_relative_to(ROOT):
                        actual.add(source.relative_to(ROOT).as_posix())
                require(len(sources) == len(set(sources)) and set(sources).issubset(actual),
                        "The genuine original compiler omitted a selected source: " + target)
                joins[target].append({"fileList": copied, "requiredSourceCount": len(sources),
                                      "requiredSources": list(sources)})
    require(rows, "No genuine original compiler file lists were produced")
    require(all(joins.values()), "An actual AI_Hanlin, HanlinApp or AI_HLYTests compiler list is absent")
    return json_put(EVIDENCE / "compiler-filelists.original.json",
                    {"rows": rows, "bytes": total, "originalTargetSourceJoins": joins})


def native_compiler_identity(inputs, catalog):
    """Require the genuine internal modules' own literal same-Xcode contract."""
    selected = inputs["nativeCompilerReceipts"]
    require(set(selected) == {"ExpoUI", "ExpoAsset"}, "Exactly the two original Expo compiler receipts are required")
    observed_xcode = whole(Path(RECEIPT["toolchain"]["xcode-version"]["path"]), 4096).decode().strip()
    output = EVIDENCE / "native-compiler-originals"
    output.mkdir(mode=0o700)
    rows = []
    for name in ("ExpoUI", "ExpoAsset"):
        records = [row for row in catalog["artifacts"] if row["target"] == name]
        require(len(records) == 1, "Original Expo catalog record is absent or ambiguous")
        record = records[0]
        path = ROOT / record["installPath"] / ".source-build-receipt.json"
        raw = whole(path, 8192)
        expected = selected[name]
        require(len(raw) == expected["bytes"] and sha(raw) == expected["sha256"],
                "The actual original Expo producer receipt differs: " + name)
        original = json.loads(raw)
        retained = put(output / (name + ".source-build-receipt.original.json"), raw)
        rows.append({"target": name, "original": retained, "installed": ref(path, 8192),
                     "catalogRecord": record, "producerXcode": original.get("xcode"),
                     "consumerXcode": observed_xcode,
                     "sameLiteralXcode": original.get("xcode") == observed_xcode})
    result = json_put(EVIDENCE / "native-compiler-identity.original.json",
        {"schema": "hanlin-original-application-native-compiler-identity-v1",
         "status": "LITERAL_ORIGINAL_PRODUCER_AND_CONSUMER_IDENTITIES",
         "rows": rows, "interfaceGeneratedHere": False, "compilerOrRuntimeAccepted": False})
    RECEIPT["nativeCompilerIdentity"] = result
    require(all(row["sameLiteralXcode"] for row in rows),
            "Original Expo internal Swift modules require the literal producer Xcode; no ABI bypass is allowed")
    return result


def retain_original_products(run):
    """Retain one genuine unpruned archive after original product admission.

    The complete physical before/after inventory remains the source of product
    identity. This archive has not been restored or accepted by another job.
    """
    require("builtProducts" in RECEIPT and "productArchiveAttempted" not in RECEIPT,
            "Only one admitted original product archive may be attempted")
    RECEIPT["productArchiveAttempted"] = True
    products = DERIVED / "Build/Products"
    before = physical_products(products, PRODUCT_CAP)
    require(before == json.loads(whole(Path(RECEIPT["builtProducts"]["path"]), 16 * 1024**2)),
            "The complete original products changed before archive creation")
    allocation("before-product-retention")
    # The original product limit remains6GiB. This separately declared64MiB
    # transport allowance covers ZIP headers/resource metadata and is charged
    # inside, never added to, the original12GiB total growth bound.
    archive_bound = before["logicalBytes"] + 64 * 1024**2
    require(archive_bound <= PRODUCT_CAP + 64 * 1024**2
            and RECEIPT["allocationCheckpoints"][-1]["growthBytes"] + archive_bound <= GROWTH_CAP
            and shutil.disk_usage(ROOT).free >= LIVE_FLOOR + archive_bound,
            "Original product archive does not fit the unchanged growth/live bounds")
    archive = ROOT / "build/OriginalApplicationProducts.zip"
    require(not archive.exists() and not archive.is_symlink(), "Fresh original product archive required")
    argv = ["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(products), str(archive)]
    log = run(argv, "archive-unpruned-original-products", 120)
    after = physical_products(products, PRODUCT_CAP)
    require(after == before, "The original product bytes or modes changed during archive creation")
    RECEIPT["productArchive"] = {"status": "GENUINE_UNPRUNED_ARCHIVE_CREATED_NOT_RESTORED",
        "archive": ref(archive, archive_bound), "originalCommand": RECEIPT["commands"][-1],
        "originalLog": ref(log), "physicalInventory": RECEIPT["builtProducts"],
        "logicalProductBytes": before["logicalBytes"], "archiveUpperBoundBytes": archive_bound,
        "futureProductReuseAccepted": False}
    allocation("after-product-retention")


def admit_old_artifact(request, run, transport, store):
    old = request["oldWriter"]
    require(isinstance(old, dict)
            and re.fullmatch(r"[1-9][0-9]*", old["origin"]["runAttempt"]) is not None
            and old["artifactID"] > 0 and old["artifact"]["bytes"] <= transport.MAX_PACKED,
            "A concrete authenticated old writer artifact is required before the current build")
    base = "repos/davidpovarsky/hanlin-ai/actions"
    run_log = run(["gh", "api", base + "/runs/" + old["origin"]["runID"]],
                  "old-writer-run-metadata", 60, capture_stdout=True, maximum=131072)
    run_value = json.loads(whole(run_log, 131072))
    require(str(run_value["id"]) == old["origin"]["runID"]
            and str(run_value["run_attempt"]) == old["origin"]["runAttempt"]
            and run_value["head_sha"] == old["origin"]["sourceCommit"]
            and run_value["event"] == "workflow_dispatch" and run_value["status"] == "completed"
            and run_value["conclusion"] == "success", "Original old-writer workflow did not actually succeed")
    jobs_log = run(["gh", "api", base + "/runs/" + old["origin"]["runID"] + "/jobs?per_page=100"],
                   "old-writer-job-metadata", 60, capture_stdout=True, maximum=131072)
    jobs = json.loads(whole(jobs_log, 131072))
    selected = [row for row in jobs["jobs"] if row["id"] == old["jobID"]]
    require(jobs["total_count"] <= 100 and len(selected) == 1 and selected[0]["conclusion"] == "success"
            and selected[0]["head_sha"] == old["origin"]["sourceCommit"], "Original writer job identity differs")
    meta_log = run(["gh", "api", base + "/artifacts/" + str(old["artifactID"])],
                   "old-writer-artifact-metadata", 60, capture_stdout=True, maximum=131072)
    meta = json.loads(whole(meta_log, 131072))
    require(meta["id"] == old["artifactID"] and meta["name"] == old["artifactName"]
            and meta["expired"] is False and meta["size_in_bytes"] == old["artifact"]["bytes"]
            and meta["digest"] == "sha256:" + old["artifact"]["sha256"]
            and str(meta["workflow_run"]["id"]) == old["origin"]["runID"]
            and meta["workflow_run"]["head_sha"] == old["origin"]["sourceCommit"],
            "Original closed-store artifact metadata differs")
    zipped = run(["gh", "api", base + "/artifacts/" + str(old["artifactID"]) + "/zip"],
                 "old-writer-original-transport", 120, capture_stdout=True, maximum=transport.MAX_PACKED)
    result = transport.import_closed_store(zipped, old, EVIDENCE / "old-writer-originals", store)
    return {**result, "rawOriginMetadata": [ref(run_log), ref(jobs_log), ref(meta_log)],
            "originalArtifact": ref(zipped, transport.MAX_PACKED)}


def main():
    owner = None
    run = None
    simulator_module = None
    simulator = None
    hooks = None
    error = None
    transfer_roles = None
    before_test = None
    graph = None
    graph_attempted = set()
    require(platform.system() == "Darwin" and platform.machine() == "arm64" and os.getuid() > 0,
            "Original hosted Darwin arm64 environment is required")
    require(sys.version_info[:3] == (3, 12, 10) and sys.dont_write_bytecode,
            "Original Python3.12.10 with bytecode disabled is required")
    require(os.environ.get("GITHUB_REPOSITORY") == "davidpovarsky/hanlin-ai"
            and os.environ.get("GITHUB_JOB") == "original-application-models"
            and Path(os.environ["GITHUB_WORKSPACE"]).resolve() == ROOT,
            "Wrong original repository, job or checkout")
    require(os.environ.get("DEVELOPER_DIR") == "/Applications/Xcode_27.2.app/Contents/Developer",
            "Exact original hosted Xcode selection is required")
    require(0 < STARTED <= time.time() < STARTED + 12480, "Original shared job clock is absent")
    request_raw = whole(CONTROL / "request.json")
    request = json.loads(request_raw)
    require(request["schema"] == "hanlin-original-application-model-request-v1"
            and request["ready"] is True and request["role"] in ("old", "current"),
            "Inactive original App acceptance request")
    require(os.environ.get("APPLICATION_MODEL_REQUESTED_ROLE") == request["role"],
            "The manual workflow selected a different original source role")
    inputs_raw = whole(CONTROL / "inputs.json")
    require(sha(inputs_raw) == request["inputsSHA256"], "Exact original input specification differs")
    inputs = json.loads(inputs_raw)
    require(inputs["schema"] == "hanlin-original-application-model-inputs-v1"
            and inputs["role"] == request["role"], "The exact old/current source role differs")
    for relative, expected in inputs["fixedSources"].items():
        actual = identity(ROOT / relative)
        require(all(actual[key] == expected[key] for key in ("bytes", "sha256", "gitBlob", "mode")),
                "Pinned original/new control source differs: " + relative)
    require(shutil.disk_usage(ROOT).free >= ADMISSION_BYTES, "Unchanged35.58GB fresh admission not met")
    require(all(not path.exists() and not path.is_symlink() for path in (EVIDENCE, DERIVED, PACKAGES)),
            "A fresh original build workspace and SourcePackages are required")
    EVIDENCE.mkdir(mode=0o700, parents=True)
    LOGS.mkdir(mode=0o700)
    sys.path.insert(0, str(CONTROL))
    original = module(OWNER_SOURCE, "original_application_process_owner")
    monitor = module(CONTROL / "darwin_owned_descendants.py", "original_application_descendants")
    test_hooks = module(CONTROL / "original_application_test_hooks.py", "original_application_test_hooks")
    transport = module(CONTROL / "original_store_transport.py", "original_application_store_transport")
    store = module(CONTROL / "store_custody.py", "original_application_store_custody")
    simulator_module = module(ROOT / "Scripts/CI/owned_simulator_receipts.py", "original_application_simulator")
    owner = original.Owner(EVIDENCE, "application", STARTED)
    OWNERS.append(owner)
    require(original.ROOT == ROOT and original.ACTIVE_SECONDS == 12480 and original.LIVE_FLOOR == LIVE_FLOOR,
            "Original process owner location or resource contract differs")

    def command(argv, label, seconds, *, capture_stdout=False, maximum=None):
        live()
        require(re.fullmatch(r"[a-z0-9-]+", label) is not None, "Invalid owned command label")
        observer = monitor.DescendantMonitor(EVIDENCE / (label + "-descendants.original.jsonl"), live=owner.live)
        owner.diagnostic_descendants = observer
        try:
            return owner.run(argv, label, seconds,
                             binary=(EVIDENCE / (label + ".stdout.original")) if capture_stdout else None,
                             maximum=maximum, environment=os.environ.copy())
        finally:
            owner.diagnostic_descendants = None
            RECEIPT["commands"] = owner.rows
    run = command
    try:
        RECEIPT.update(status="RUNNING", role=request["role"], runID=os.environ["GITHUB_RUN_ID"],
                       runAttempt=os.environ["GITHUB_RUN_ATTEMPT"], request=ref(CONTROL / "request.json"),
                       inputs=ref(CONTROL / "inputs.json"), productionSource=inputs["productionSource"])
        allocation("before-source-admission")
        head_log = run(["git", "rev-parse", "HEAD", "HEAD^{tree}", "HEAD^1", "HEAD^1^{tree}"], "source-lineage", 30)
        heads = whole(head_log, 4096).decode().splitlines()
        require(len(heads) == 4 and heads[0] == os.environ["GITHUB_SHA"]
                and heads[2] == inputs["productionSource"]["commit"]
                and heads[3] == inputs["productionSource"]["tree"], "The source carrier is not the exact reviewed direct child")
        RECEIPT["source"] = {"commit": heads[0], "tree": heads[1], "parent": heads[2], "parentTree": heads[3]}
        changed = run(["git", "diff", "--name-status", "--no-renames", "HEAD^1", "HEAD"], "source-carrier-delta", 30)
        changes = [line.split("\t") for line in whole(changed, 65536).decode().splitlines()]
        require(changes == inputs["sourceCarrierChanges"], "An undeclared production, test or control source changed")
        pristine = run(["git", "-c", "core.fsmonitor=false", "status", "--porcelain=v1", "-z", "--untracked-files=no"],
                       "source-pristine", 30)
        require(whole(pristine, 65536) == b"", "Initial tracked source is not pristine")
        tree_log = run(["git", "ls-tree", "-r", "-z", "HEAD"], "whole-source-tree", 30)
        tree = tree_rows(whole(tree_log, 8 * 1024**2))
        before = snapshot(tree, {})
        RECEIPT["sourceBeforePreparation"] = json_put(EVIDENCE / "source-before-preparation.original.json", before)
        for label, argv in (("xcode-version", ["xcodebuild", "-version"]),
                            ("swift-version", ["swift", "--version"]), ("macos-version", ["sw_vers"])):
            output = run(argv, label, 30)
            raw = whole(output, 4096)
            require(raw.decode() == inputs["toolchain"][label], "Actual original toolchain differs: " + label)
            RECEIPT.setdefault("toolchain", {})[label] = ref(output)
        old_import = None
        if request["role"] == "current":
            old_import = admit_old_artifact(request, run, transport, store)
            RECEIPT["oldStoreOrigin"] = old_import
        # Reinstall authentic existing binaries; none of their accepted Host or
        # foreground tests and none of the accepted five/four methods run here.
        # The original native verifier also consults this canonical repository
        # path when authenticating managed Widget source outputs. The old4f
        # carrier therefore includes the explicit catalog-only source follower;
        # its old catalog remains a whole beforeimage, never a rewritten receipt.
        catalog_path = ROOT / "docs/native-artifacts.json"
        require(sha(whole(catalog_path, 131072)) == inputs["catalogSHA256"],
                "Canonical original native catalog differs from the reviewed source follower")
        native_path = ROOT / "Scripts/SDK/native_artifacts.py"
        run(["python3", str(CONTROL / "original_application_native.py"),
             "--native-source", str(native_path), "--native-sha256", inputs["fixedSources"]["Scripts/SDK/native_artifacts.py"]["sha256"],
             "--catalog", str(catalog_path), "--catalog-sha256", inputs["catalogSHA256"],
             "--output", str(EVIDENCE / "original-native")], "original-native-downloads", 1200)
        native = module(native_path, "original_application_native_artifacts")
        catalog = native.load_catalog(catalog_path)
        observed_owner = SimpleNamespace(run=run, live=owner.live, evidence=EVIDENCE)
        tracked = original.TrackedNativeInputs(observed_owner, EVIDENCE, catalog,
                                                EVIDENCE / "original-native/assets", native)
        for root in tracked.roots:
            tracked.preserve(root)
        run(["python3", str(native_path), "install", "--root", str(ROOT), "--catalog", str(catalog_path),
             "--cache", str(EVIDENCE / "original-native/cache")], "original-native-install", 1200)
        RECEIPT["trackedNativeInputs"] = tracked.installed()
        source_native = run(["python3", str(native_path), "verify-source", "--root", str(ROOT),
                             "--catalog", str(catalog_path)], "original-native-source-check", 600,
                            capture_stdout=True, maximum=131072)
        verified_native = json.loads(whole(source_native, 131072))
        require(verified_native["sourceCommit"] == heads[0] and verified_native["declaredPreparationInputs"] == 16
                and verified_native["nodeHostSourceValidated"] is True
                and set(verified_native["selectedRecords"]) == {row["target"] for row in catalog["artifacts"] + catalog["supportArtifacts"]},
                "Original physical native source/support qualification is incomplete")
        RECEIPT["nativeSourceQualification"] = ref(source_native)
        RECEIPT["nativeSignatures"] = original.verify_native_signatures(observed_owner, ROOT, catalog, "original-native-signature")
        native_compiler_identity(inputs, catalog)
        allocation("after-native-installation")
        expected_changes = {path: {key: row[key] for key in ("bytes", "sha256", "gitBlob")}
                            for path, row in tracked.expected.items()}
        for path, row in expected_changes.items():
            row["mode"] = tracked.expected[path]["gitMode"]
        generated = {}
        config = ROOT / "Config.xcconfig"
        if config.exists():
            RECEIPT["configBefore"] = put(EVIDENCE / "Config.before.original", whole(config))
            config.write_bytes(original.CONFIG)
        else:
            put(config, original.CONFIG)
        selected_config = {key: identity(config)[key] for key in ("bytes", "sha256", "gitBlob", "mode")}
        (expected_changes if "Config.xcconfig" in tree else generated)["Config.xcconfig"] = selected_config
        RECEIPT["actualConfig"] = ref(config)
        RECEIPT["originalLockSeed"] = put(EVIDENCE / "Package.resolved.before.original", whole(ROOT / LOCK, 131072))
        resolve = ["xcodebuild", "-resolvePackageDependencies", "-project", "AI_HLY.xcodeproj", "-scheme", "AI_HLY",
                   "-clonedSourcePackagesDirPath", str(PACKAGES), "-skipPackagePluginValidation", "-skipMacroValidation"]
        run(resolve, "original-full-application-resolver", 1800)
        RECEIPT["resolvedLock"] = put(EVIDENCE / "Package.resolved.after-resolve.original", whole(ROOT / LOCK, 131072))
        expected_changes[LOCK] = {key: identity(ROOT / LOCK)[key] for key in ("bytes", "sha256", "gitBlob", "mode")}

        def graph(stage):
            require(stage not in graph_attempted, "The same graph observation must not be retried")
            graph_attempted.add(stage)
            output = EVIDENCE / (stage + "-full41")
            current_source = json_put(EVIDENCE / (stage + "-source-for-graph.original.json"),
                                      snapshot(tree, expected_changes, additions=generated))
            run(["python3", str(CONTROL / "original_application_graph.py"), "--repository", str(ROOT),
                 "--packages", str(PACKAGES), "--lock", str(ROOT / LOCK), "--pins", str(CONTROL / "expected-pins.json"),
                 "--pins-sha256", inputs["expectedPinsSHA256"], "--source-snapshot", current_source["path"],
                 "--output", str(output)],
                stage + "-whole-resolved-graph", 1500)
            return ref(output / "receipt.original.json", 16 * 1024**2)
        RECEIPT["graphAfterResolve"] = graph("after-resolve")
        run(["python3", "Scripts/CI/write_diagnostics_build_provenance.py", "--retain-safe-lock",
             str(EVIDENCE / "Package.resolved.safe.original")], "original-diagnostics-provenance", 120)
        put(LOGS / "06-diagnostics-build-provenance.json", whole(ROOT / PROVENANCE))
        expected_changes[PROVENANCE] = {key: identity(ROOT / PROVENANCE)[key] for key in ("bytes", "sha256", "gitBlob", "mode")}
        # The original helper authenticates the actual resolved A2UI commit and
        # its source generator before producing the original Swift build inputs.
        run(["python3", "Scripts/CI/stage_a2ui_schemas.py", "--source-packages-path", str(PACKAGES),
             "--derived-data-path", str(DERIVED), "--evidence", str(EVIDENCE / "original-a2ui-schemas")],
            "original-a2ui-generator", 360)
        selected = ",".join(request["buildSelectors"])
        created = run(["python3", "Scripts/CI/select_installed_simulator.py", "--output", str(LOGS / "verified-simulator-environment.json"),
                       "--create-owned", "Hanlin-Phase2-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"],
                       "--selectors", selected, "--family", "iPad"], "create-owned-original-ipad", 120,
                      capture_stdout=True, maximum=4096)
        observed_uuid = whole(created, 4096).decode().strip()
        require(str(uuid.UUID(observed_uuid)).upper() == observed_uuid, "Original creation returned an invalid UUID")
        put(LOGS / "simulator-udid.txt", (observed_uuid + "\n").encode())
        # Ownership is assigned only after the original before/after native
        # creation receipt proves this UUID was fresh and belongs to this run.
        admitted = simulator_module.verify_owned_simulator_creation(LOGS, os.environ["GITHUB_RUN_ID"], os.environ["GITHUB_RUN_ATTEMPT"])
        simulator = admitted["simulator"]
        RECEIPT["simulatorCreation"] = admitted
        run(["xcrun", "simctl", "boot", simulator], "boot-owned-original-ipad", 60)
        boot_argv = ["xcrun", "simctl", "bootstatus", simulator, "-b"]
        boot = run(boot_argv, "bootstatus-owned-original-ipad", 300)
        boot_row = owner.rows[-1]
        require(boot_row["argv"] == boot_argv and boot_row["exitCode"] == 0 and boot_row["closed"], "Actual bootstatus command failed")
        RECEIPT["simulatorBoot"] = simulator_module.record_owned_boot(LOGS, simulator,
            SimpleNamespace(args=boot_row["argv"], returncode=boot_row["exitCode"], stdout=whole(boot).decode(), stderr=""))
        before_test = snapshot(tree, expected_changes, additions=generated)
        RECEIPT["sourceBeforeTest"] = json_put(EVIDENCE / "source-before-test.original.json", before_test)
        unit = ROOT / "Scripts/CI/current_unit_xctestrun.py"
        unit_args = ["--repository", str(ROOT), "--derived-data", str(DERIVED), "--log-dir", str(LOGS),
                     "--configuration", "Debug", "--selectors", selected]
        run(["python3", str(unit), "prepare", *unit_args], "original-unit-prepare", 300)
        # Same full original project/scheme and signing choices as the original
        # paired AI build. One cold first-product3600s build replaces its prior
        # warm1800s placement after MiniApps; the original job cap is unchanged.
        build = ["xcodebuild", "-project", "AI_HLY.xcodeproj", "-destination", "platform=iOS Simulator,id=" + simulator,
                 "-parallel-testing-enabled", "NO", "-derivedDataPath", str(DERIVED),
                 "-clonedSourcePackagesDirPath", str(PACKAGES), "-skipPackagePluginValidation", "-skipMacroValidation",
                 "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
                 "-scheme", "AI_HLY", "-configuration", "Debug", "build-for-testing",
                 "-resultBundlePath", str(LOGS / "OriginalAIBuild.xcresult"),
                 *["-only-testing:" + selector for selector in request["buildSelectors"]]]
        build_log = run(build, "original-full-ai-build-for-testing", 3600)
        RECEIPT["buildCommand"] = owner.rows[-1]
        put(LOGS / "06-xcodebuild-simulator.log", whole(build_log, 128 * 1024**2))
        run(["python3", str(unit), "seal", *unit_args], "original-unit-seal", 300)
        RECEIPT["compilerFileLists"] = compiler_filelists(inputs["requiredCompilerSources"])
        RECEIPT["builtProducts"] = json_put(EVIDENCE / "products-before-tests.original.json",
                                            physical_products(DERIVED / "Build/Products", PRODUCT_CAP))
        require(snapshot(tree, expected_changes, additions=generated) == before_test,
                "Original build changed an undeclared effective tracked/compiler input")
        allocation("after-original-full-build")
        hooks = test_hooks.OriginalApplicationHooks(root=ROOT, evidence=EVIDENCE, logs=LOGS, derived_data=DERIVED,
            configuration="Debug", owner=owner, run_command=run, unit_source=unit, owned_simulator=simulator_module,
            store_helper=store, source=RECEIPT["source"], request=request)
        RECEIPT["originalHostInstallation"] = hooks.install_exact_host()
        host = DERIVED / "Build/Products/Debug-iphonesimulator/AI_Hanlin.app"
        run(["codesign", "--verify", "--strict", "--verbose=2", str(host)], "original-unpruned-host-signature", 120)
        RECEIPT["compiledMethodIdentifiers"] = hooks.enumerate_exact_methods()
        if request["role"] == "old":
            run_uuid = str(uuid.uuid4()).upper()
            phase = hooks.disk_phase("old-writer", None, run_uuid=run_uuid)
            RECEIPT["diskPhases"] = [phase]
            result = hooks.phase_rows[-1]
            transfer_roles = {"capture": phase["capture"], "testResult": result["receipt"],
                "unitAdmission": result["originalUnitAdmission"],
                "testCommand": json_put(EVIDENCE / "old-writer-command.original.json", result["originalCommand"]),
                "testLog": result["originalLog"], "xcresultTests": result["originalXCResultTests"]}
        else:
            hooks.nonces.add(str(uuid.UUID(old_import["oldProcessNonce"])).upper())
            hooks.test("application-three", test_hooks.APP_METHODS)
            hooks.test("native-handler-state", test_hooks.NATIVE_METHODS)
            migrated = hooks.disk_phase("candidate-migrate", old_import["capture"], run_uuid=old_import["runUUID"])
            reopened = hooks.disk_phase("candidate-reopen", migrated["capture"], run_uuid=old_import["runUUID"])
            RECEIPT["diskPhases"] = [migrated, reopened]
            require(len(hooks.nonces) == 3, "The old writer, migration and reopen did not retain three distinct process nonces")
        RECEIPT["focusedMethodsRequested"] = [selector for row in hooks.phase_rows for selector in row["selectors"]]
        RECEIPT["focusedMethodsExecuted"] = [case["selector"] for row in hooks.phase_rows
            for case in row.get("methodOutcomes", {}).get("cases", []) if case["selector"] is not None]
        RECEIPT["graphAfterTests"] = graph("after-tests")
        after = snapshot(tree, expected_changes, additions=generated)
        require(after == before_test, "Effective original source changed during test execution")
        RECEIPT["sourceAfterTest"] = json_put(EVIDENCE / "source-after-test.original.json", after)
        final_products = physical_products(DERIVED / "Build/Products", PRODUCT_CAP)
        require(json.loads(whole(Path(RECEIPT["builtProducts"]["path"]), 16 * 1024**2)) == final_products,
                "The unpruned original built products changed during separate test processes")
        RECEIPT["productsAfterTests"] = json_put(EVIDENCE / "products-after-tests.original.json", final_products)
        RECEIPT["status"] = ("PASS_ORIGINAL_APPLICATION_OLD_WRITER" if request["role"] == "old"
                             else "PASS_ORIGINAL_APPLICATION_THREE_NATIVE_HANDLER_AND_REAL_STORE_MIGRATION")
    except BaseException as caught:
        error = caught
        RECEIPT["status"] = "FAIL"
        RECEIPT["failure"] = {"type": type(caught).__name__, "message": str(caught)}
    finally:
        if hooks is not None:
            RECEIPT["originalTestPhases"] = hooks.phase_rows
            RECEIPT["focusedMethodsRequested"] = [selector for row in hooks.phase_rows for selector in row["selectors"]]
            RECEIPT["focusedMethodsExecuted"] = [case["selector"] for row in hooks.phase_rows
                for case in row.get("methodOutcomes", {}).get("cases", []) if case["selector"] is not None]
        # Preserve real effective inputs even when a later selected method fails.
        # This is a source/graph read, not acceptance of a failed command or a
        # replay of an earlier test. Unknown process closure forbids the read.
        if before_test is not None and all(row.get("closed") is True
                and row.get("descendantClosure", {}).get("closed") is True for row in owner.rows):
            try:
                if "sourceAfterTest" not in RECEIPT:
                    after = snapshot(tree, expected_changes, additions=generated)
                    RECEIPT["sourceAfterTest"] = json_put(EVIDENCE / "source-after-test.original.json", after)
                    require(after == before_test, "Effective original source changed during the failed scope")
                if hooks is not None and hooks.phase_rows and "after-tests" not in graph_attempted:
                    RECEIPT["graphAfterTests"] = graph("after-tests")
                if "builtProducts" in RECEIPT and "productsAfterTests" not in RECEIPT:
                    final_products = physical_products(DERIVED / "Build/Products", PRODUCT_CAP)
                    RECEIPT["productsAfterTests"] = json_put(EVIDENCE / "products-after-tests.original.json", final_products)
                    require(json.loads(whole(Path(RECEIPT["builtProducts"]["path"]), 16 * 1024**2)) == final_products,
                            "Original product bytes changed during the failed scope")
                if "builtProducts" in RECEIPT and "productArchiveAttempted" not in RECEIPT:
                    retain_original_products(run)
            except BaseException as caught:
                RECEIPT["postExecutionFailure"] = {"type": type(caught).__name__, "message": str(caught)}
                RECEIPT["status"] = "FAIL"
                if error is None:
                    error = caught
        if simulator is not None:
            try:
                require(all(row.get("closed") is True and row.get("descendantClosure", {}).get("closed") is True
                            for row in owner.rows),
                        "Unresolved original process ownership forbids another simulator command")
                ownership = simulator_module.verify_owned_simulator_creation(LOGS, os.environ["GITHUB_RUN_ID"], os.environ["GITHUB_RUN_ATTEMPT"])
                require(ownership["simulator"] == simulator, "Original cleanup ownership changed")
                # A shutdown failure remains literal but does not suppress the
                # one targeted deletion of this already-admitted owned device.
                shutdown_error = None
                try:
                    run(["xcrun", "simctl", "shutdown", simulator], "shutdown-owned-original-ipad", 60)
                except BaseException as caught:
                    shutdown_error = {"type": type(caught).__name__, "message": str(caught)}
                run(["xcrun", "simctl", "delete", simulator], "delete-owned-original-ipad", 60)
                RECEIPT["simulatorCleanup"] = {"status": "DELETED", "ownership": ownership,
                                                "shutdownFailure": shutdown_error}
                if shutdown_error is not None:
                    RECEIPT["cleanupFailures"].append(shutdown_error)
            except BaseException as caught:
                RECEIPT["cleanupFailures"].append({"type": type(caught).__name__, "message": str(caught)})
        RECEIPT["knownDirectGroupsClosed"] = all(row.get("closed") is True for row in owner.rows)
        witnessed = [row["descendantClosure"] for row in owner.rows if "descendantClosure" in row]
        RECEIPT["witnessedDescendantsClosed"] = (len(witnessed) == len(owner.rows)
            and all(row.get("closed") is True and row.get("failures") == [] for row in witnessed))
        if RECEIPT["cleanupFailures"] or not RECEIPT["knownDirectGroupsClosed"] or not RECEIPT["witnessedDescendantsClosed"]:
            RECEIPT["status"] = "FAIL"
            if error is None:
                error = ValueError("Original ownership/cleanup is not closed")
        try:
            allocation("final")
        except BaseException as caught:
            RECEIPT["status"] = "FAIL"
            RECEIPT["cleanupFailures"].append({"type": type(caught).__name__, "message": str(caught)})
            if error is None:
                error = caught
        RECEIPT["finishedUnix"] = time.time()
        if error is None and request["role"] == "old":
            # The closed producer record is immutable and has no recursive
            # reference to the later transport. Export failure is retained in
            # the final aggregate receipt and never relabels test/closure data.
            closed = json_put(EVIDENCE / "producer-closed.original.json", RECEIPT)
            RECEIPT["producerClosure"] = closed
            try:
                transfer_roles.update(producer=closed, sourceBeforeTest=RECEIPT["sourceBeforeTest"],
                                      sourceAfterTest=RECEIPT["sourceAfterTest"], resolvedLock=RECEIPT["resolvedLock"])
                RECEIPT["oldStoreExport"] = transport.export_closed_store(
                    ROOT / "build/original-old-store-transfer", transfer_roles,
                    {"sourceCommit": RECEIPT["source"]["commit"], "runID": RECEIPT["runID"],
                     "runAttempt": RECEIPT["runAttempt"]}, store)
                allocation("after-closed-store-export")
            except BaseException as caught:
                error = caught
                RECEIPT["status"] = "FAIL"
                RECEIPT["exportFailure"] = {"type": type(caught).__name__, "message": str(caught)}
        RECEIPT["finishedUnix"] = time.time()
        json_put(EVIDENCE / "receipt.original.json", RECEIPT)
        if os.environ.get("GITHUB_OUTPUT"):
            with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as stream:
                stream.write("products=" + ("true" if "productArchive" in RECEIPT else "false") + "\n")
                stream.write("old_store=" + ("true" if error is None and request["role"] == "old" else "false") + "\n")
    if error is not None:
        raise error


if __name__ == "__main__":
    main()
