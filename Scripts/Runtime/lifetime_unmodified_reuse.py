#!/usr/bin/env python3
"""Admit the exact closed, unmodified five-method run without executing it again.

The caller owns every current command. This module reads the pinned original
evidence and current physical inputs; it has no test, resolver or fallback entry.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import zipfile

STATUS = "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"
KEYS = ("bytes", "sha256", "gitBlob", "mode")
PLATFORM = "Packages/HanlinPlatform/"
OLD_ROOT = "/Users/runner/work/hanlin-ai/hanlin-ai"
OLD_EVIDENCE = OLD_ROOT + "/build/scriptwidget-lifetime-unmodified"
SOURCE = "003c212adb384a3211ad338496f73df00cd4de2f"
TREE = "fcf54080599fff226fe0523a1688064f94505205"
PARENT = "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
PARENT_TREE = "f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf"
RUN = "46390710577"
JOB = 141752172744


def require(value, message):
    if not value:
        raise ValueError(message)


def identity(raw):
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
            "gitBlob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}


def configuration(value):
    cfg = value["unmodifiedFiveReuse"]
    require(cfg["status"] == "EXACT_ORIGINAL_EVIDENCE_BOUND"
            and cfg["origin"] == {"repository": "davidpovarsky/hanlin-ai", "runID": RUN,
                "runAttempt": "1", "jobID": JOB, "sourceCommit": SOURCE, "sourceTree": TREE,
                "sourceParent": PARENT, "sourceParentTree": PARENT_TREE,
                "status": "PASS_UNMODIFIED_FIVE_METHODS"}
            and cfg["artifact"]["id"] == 15364151203
            and cfg["artifact"]["bytes"] == 293610
            and cfg["artifact"]["sha256"] ==
                "f28449ae6b4dff1f201cddc3d6465294c9f42dd674ea7498aa79deb44bc56a9c"
            and cfg["artifact"]["name"] == "scriptwidget-lifetime-unmodified-46390710577-1"
            and cfg["limits"] == {"members": 57, "expandedBytes": 5210418,
                "perMemberBytes": 2097152, "metadataBytes": 1048576,
                "downloadSeconds": 120, "currentToolReadSeconds": 30}
            and len(cfg["members"]) == 57
            and len({row["path"] for row in cfg["members"]}) == 57
            and sum(row["bytes"] for row in cfg["members"]) == 5210418,
            "Exact unmodified-five origin, complete inventory and finite limits required")
    return cfg


def extract(archive, destination, cfg, preparation, original, owner):
    archive = Path(archive)
    preparation.checked(archive, cfg["artifact"], cfg["artifact"]["bytes"])
    destination = Path(destination)
    require(not destination.exists() and not destination.is_symlink(),
            "Fresh lifetime original custody is required")
    destination.mkdir(mode=0o700)
    expected = {row["path"]: row for row in cfg["members"]}
    retained = {}
    with zipfile.ZipFile(archive) as source:
        infos = source.infolist()
        require(len(infos) == len(expected) and len({row.filename for row in infos}) == len(infos)
                and {row.filename for row in infos} == set(expected),
                "Complete original 57-member inventory differs")
        for info in infos:
            owner.live()
            pin = expected[info.filename]
            mode = info.external_attr >> 16
            require(Path(info.filename).name == info.filename and info.filename not in ("", ".", "..")
                    and not info.is_dir() and not info.flag_bits & 1
                    and stat.S_IFMT(mode) in (0, stat.S_IFREG)
                    and info.file_size == pin["bytes"] <= cfg["limits"]["perMemberBytes"]
                    and info.CRC == pin["crc32"],
                    "Unsafe or changed original lifetime ZIP member")
            raw = source.read(info)
            observed = identity(raw)
            require(observed["bytes"] == pin["bytes"] and observed["sha256"] == pin["sha256"],
                    "Whole original lifetime member changed: " + info.filename)
            path = destination / info.filename
            preparation.create(path, raw, 0o600)
            retained[info.filename] = {**original.record(path), "gitBlob": observed["gitBlob"],
                "zipCRC32": info.CRC, "zipExternalAttributes": info.external_attr,
                "zipCreateSystem": info.create_system, "zipCompression": info.compress_type}
    preparation.checked(archive, cfg["artifact"], cfg["artifact"]["bytes"])
    return {"archive": original.record(archive), "files": retained,
            "allOriginalMemberCRCAndSHA256": True, "originalMembers": 57,
            "expandedBytes": 5210418, "extractedTestsOrProductsExecuted": False}


def original_reader(destination, cfg, preparation):
    expected = {row["path"]: row for row in cfg["members"]}
    def read(name):
        require(name in expected and Path(name).name == name, "Unbound original lifetime member")
        return preparation.checked(Path(destination) / name, expected[name], cfg["limits"]["perMemberBytes"])
    return read


def reference(read, pin):
    path = Path(pin["path"])
    require(str(path.parent) == OLD_EVIDENCE, "Original lifetime reference left its actual evidence root")
    raw = read(path.name)
    actual = identity(raw)
    require(all(actual[key] == pin[key] for key in ("bytes", "sha256"))
            and ("gitBlob" not in pin or actual["gitBlob"] == pin["gitBlob"]),
            "Original receipt reference changed: " + path.name)
    return raw


def closure(row):
    require(row["closed"] is True and row["exitCode"] == 0 and row["signals"] == []
            and not any(key in row for key in ("failure", "cleanupFailure", "descendantCleanupFailure",
                                              "descendantPreCleanupFailure"))
            and row["pid"] == row["pgid"] > 0
            and 0 <= row["finishedUnix"] - row["startedUnix"] <= row["timeoutSeconds"] + 30,
            "Original direct command did not close successfully")
    detail = row.get("descendantClosure")
    if detail is not None:
        require(detail["schema"] == "darwin-witnessed-descendant-closure-v1"
                and detail["closed"] is True and detail["failures"] == []
                and detail["traceDescriptorClosed"] is True
                and detail["rootPID"] == row["pid"]
                and detail["unobservedDescendantClosureClaimed"] is False
                and detail["nameOrProcessGroupAdoption"] is False
                and detail["globalProcessEnumeration"] is False
                and all(item["closed"] is True and item["signals"] == [] for item in detail["processes"])
                and all(item["closed"] is True and item.get("signals", []) == []
                        for item in detail["unadmittedObservations"])
                and all(item["positiveAbsence"] is True and item["signalsSentToThisGroupByObserver"] == []
                        for item in detail["observedGroups"])
                and detail["processRecordAccounting"]["unclosedTotal"] == 0
                and detail["processRecordAccounting"]["closedRecordsEvicted"] is False,
                "Original witnessed process/group closure is incomplete")


def verify_originals(value, cfg, read, parse_results):
    receipt = json.loads(read("receipt.original.json"))
    require(receipt["schema"] == "hanlin-scriptwidget-five-unmodified-v1"
            and receipt["status"] == "PASS_UNMODIFIED_FIVE_METHODS"
            and receipt["sourceCommit"] == SOURCE and receipt["sourceTree"] == TREE
            and receipt["workflowRun"] == RUN and receipt["workflowAttempt"] == "1"
            and receipt["unmodifiedCurrentAcceptanceClaimed"] is True
            and receipt["instrumentedSourceOverlayFiles"] == 0
            and receipt["instrumentationAdoptedIntoShippingSource"] is False
            and receipt["unmodifiedTestInvocations"] == 1
            and receipt["hostOrNativePreparationReplayed"] is False
            and receipt["compiledProductsReused"] is False
            and receipt["cleanupFailures"] == []
            and receipt["knownDirectGroupsClosed"] is True
            and receipt["witnessedDescendantsClosed"] is True
            and len(receipt["commands"]) == receipt["directOwnerCalls"] == 20,
            "Only the genuinely executed, unmodified five-method acceptance can be reused")
    expected_logs = [row["path"] for row in cfg["members"] if row["path"].endswith(".command.json")]
    require(len(expected_logs) == 20, "Complete original direct-command set is required")
    by_log = {}
    monitored = []
    for name in expected_logs:
        row = json.loads(read(name))
        require(row in receipt["commands"] and row["cwd"] == OLD_ROOT,
                "Original command is outside the literal receipt/source root")
        closure(row)
        raw = reference(read, row["original"])
        require(row["log"] == row["original"]["path"] and row["log"] not in by_log,
                "Original command/log identity or uniqueness differs")
        by_log[row["log"]] = row
        if "descendantClosure" in row:
            monitored.append(Path(row["log"]).name)
            detail = row["descendantClosure"]
            trace_name = Path(detail["tracePath"]).name
            require(str(Path(detail["tracePath"]).parent) == OLD_EVIDENCE
                    and len(read(trace_name)) == detail["traceBytes"], "Original ancestry trace changed")
    require(set(monitored) == {"diagnostic-original-six-pin-resolve.log",
                              "diagnostic-original-current-lifetime-five.log"},
            "Both actual SwiftPM command ownership closures are required")
    cfg_test = value["lifetimePackage"]
    test = by_log[OLD_EVIDENCE + "/diagnostic-original-current-lifetime-five.log"]
    resolve = by_log[OLD_EVIDENCE + "/diagnostic-original-six-pin-resolve.log"]
    require(test["argv"] == ["swift", "test", "--package-path", "Packages/HanlinPlatform",
                              "--filter", cfg_test["filter"]] and test["timeoutSeconds"] == 1200
            and resolve["argv"] == cfg_test["originalResolveArgv"] and resolve["timeoutSeconds"] == 1200,
            "Original test/resolve command or deadline differs")
    results = parse_results(reference(read, receipt["originalTestLog"]).decode(),
                            cfg_test["methods"], cfg_test["suiteDisplayName"])
    require(results == receipt["methodResults"], "The five original result events differ")
    source_names = ("sourceBefore", "sourceBeforeTest", "sourceAfterTest", "sourceRestored")
    source_bodies = [reference(read, receipt[key]) for key in source_names]
    require(all(raw == source_bodies[0] for raw in source_bodies)
            and identity(source_bodies[0])["sha256"] ==
                "be2ea4935c4a3ff35e4882848504056cd54e18d0cfe97d8385866ccc64f723bc",
            "The complete exercised Platform source changed before/during/after the accepted run")
    before_lock = reference(read, receipt["originalLock"])
    after_lock = reference(read, receipt["resolvedLock"])
    require(before_lock == after_lock and identity(after_lock) ==
                {key: cfg_test["lock"][key] for key in ("bytes", "sha256", "gitBlob")},
            "The actual focused resolver's whole lock is no longer identical")
    lock = json.loads(after_lock)
    require(set(lock) == {"version", "pins", "originHash"} and lock["version"] == 3
            and re.fullmatch(r"[0-9a-f]{64}", lock["originHash"])
            and len(lock["pins"]) == 6 and len({row["identity"] for row in lock["pins"]}) == 6
            and {row["identity"]: row for row in lock["pins"]} ==
                {row["identity"]: row for row in cfg_test["resolvedPins"]},
            "The six actual resolver pins differ from the accepted package")
    checkouts = json.loads(reference(read, receipt["checkouts"]))
    require(Path(receipt["checkouts"]["path"]).name == "six-checkouts.original.json" and len(checkouts) == 6
            and len({row["identity"] for row in checkouts}) == 6,
            "Complete original six-checkout proof differs")
    pins = {row["identity"]: row for row in lock["pins"]}
    for row in checkouts:
        pin = pins[row["identity"]]
        proof = json.loads(reference(read, row["originAuthentication"]))
        require(row["revision"] == pin["state"]["revision"] and row["location"] == pin["location"]
                and proof["status"] == "PASS" and proof["identity"] == row["identity"]
                and proof["revision"] == row["revision"] and proof["checkout"] == row["path"]
                and proof["route"] == "OWNED_SWIFTPM_SHARED_MIRROR"
                and proof["mirrorOrigin"] == pin["location"],
                "An accepted checkout lost its actual remote/local-mirror source proof")
    require(receipt["systemCompilerBefore"] == receipt["systemCompilerAfter"],
            "Original fixed system compiler changed during accepted tests")
    return receipt, json.loads(source_bodies[0]), results


def join_source(value, snapshot, current):
    rows = snapshot["rows"]
    require(snapshot["files"] == len(rows) == 384 and len({row["path"] for row in rows}) == 384
            and snapshot["logicalBytes"] == sum(row["bytes"] for row in rows) == 14532092,
            "Complete 384-file original Platform snapshot required")
    selected = {row["path"]: row for row in value["sharedSourceRows"] if row["path"].startswith(PLATFORM)}
    physical = {name: row for name, row in current["rows"].items() if name.startswith(PLATFORM)}
    expected = {row["path"]: {key: row[key] for key in KEYS} for row in rows}
    require(set(selected) == set(physical) == set(expected),
            "Current Platform source membership differs from the exercised 384 files")
    for name, row in expected.items():
        require({key: selected[name][key] for key in ("bytes", "gitBlob", "mode")} ==
                    {key: row[key] for key in ("bytes", "gitBlob", "mode")}
                and ("sha256" not in selected[name] or selected[name]["sha256"] == row["sha256"])
                and {key: physical[name][key] for key in KEYS} == row,
                "An exercised source/dependency/fixture input changed: " + name)
    return {"status": "EXACT_384_WHOLE_EXERCISED_INPUTS", "files": 384,
            "logicalBytes": snapshot["logicalBytes"], "fixtureChangedSinceAcceptedRun": False,
            "currentSourceCommit": current["head"], "originalSourceCommit": SOURCE}


def join_runtime(receipt, read, current_swift, current_macos, current_xcode, current_compiler):
    require(current_swift == reference(read, receipt["swiftVersion"])
            and current_macos == reference(read, receipt["macOS"])
            and current_xcode == read("diagnostic-xcode-version.log"),
            "Current Swift/macOS/Xcode whole output differs from the executed five-method runtime")
    compiler = receipt["systemCompilerBefore"]
    require(current_compiler["status"] == "VERIFIED_FIXED_SYSTEM_COMPILER"
            and current_compiler["path"] == current_compiler["resolvedPath"] == compiler["path"] == "/usr/bin/swiftc"
            and current_compiler["platform"] == "darwin" and current_compiler["architecture"] == "arm64"
            and current_compiler["developerDirectory"] == "/Applications/Xcode_27.2.app/Contents/Developer"
            and current_compiler["identity"] == {key: compiler[key] for key in ("bytes", "sha256")}
            and current_compiler["metadata"] == current_compiler["openedBefore"] ==
                current_compiler["openedAfter"] == current_compiler["pathAfter"],
            "Current fixed compiler/Xcode identity is not the original exercised toolchain")
    return {"status": "EXACT_CURRENT_TOOLCHAIN_JOIN", "swiftVersion": identity(current_swift),
            "macOS": identity(current_macos), "xcodeVersion": identity(current_xcode),
            "compiler": current_compiler["identity"], "crossRunFileMetadataEqualityClaimed": False}


def join_full_dependency_graph(value, raw):
    resolved = json.loads(raw)
    require(len(resolved["pins"]) == len(value["expectedResolvedPins"])
            and len({row["identity"] for row in resolved["pins"]}) == len(resolved["pins"])
            and {row["identity"]: row for row in resolved["pins"]} ==
                {row["identity"]: row for row in value["expectedResolvedPins"]},
            "Genuine full Xcode resolver changed the approved graph")
    full = {row["identity"]: row for row in resolved["pins"]}
    observed = []
    for pin in value["lifetimePackage"]["resolvedPins"]:
        current = full[pin["identity"]]
        require(current["identity"] == pin["identity"] and current["kind"] == pin["kind"]
                and current["state"] == pin["state"], "An exercised six-pin revision differs in the companion graph")
        if pin["identity"] == "zipfoundation":
            require(pin["location"] == "https://github.com/weichsel/ZIPFoundation.git"
                    and current["location"] == "https://github.com/weichsel/ZIPFoundation",
                    "Only the recorded ZIPFoundation URL spelling pair is admitted")
        else:
            require(current["location"] == pin["location"], "An exercised dependency origin changed")
        observed.append({"identity": pin["identity"], "acceptedFocused": pin, "actualCompanion": current})
    return {"status": "EXACT_SIX_REVISIONS_IN_GENUINE_FULL_GRAPH", "rows": observed,
            "generalURLNormalization": False, "focusedResolverExecutedHere": False}


def adopt(original, value, owner, evidence, prepared, controller):
    cfg = configuration(value)
    preparation = original.module(controller.ROOT / controller.PREPARATION_REUSE_HELPER,
                                  "current_preparation_for_five_reuse")
    preparation.join_companion_preparation_source(prepared["source"],
        value["preparationEvidenceReuse"]["source"], value, os.environ["GITHUB_SHA"])
    paths = []
    for endpoint, label in ((f"runs/{RUN}", "run"),
            (f"runs/{RUN}/jobs?filter=all&per_page=100", "jobs"),
            ("artifacts/15364151203", "artifact")):
        path = owner.run(["gh", "api", "repos/davidpovarsky/hanlin-ai/actions/" + endpoint],
                         "unmodified-five-original-" + label, 60)
        require(path.stat().st_size <= cfg["limits"]["metadataBytes"], "Original metadata bound exceeded")
        paths.append(path)
    run, jobs, artifact = [json.loads(path.read_text()) for path in paths]
    selected = [row for row in jobs["jobs"] if row["id"] == JOB]
    require(run["id"] == int(RUN) and run["run_attempt"] == 1 and run["head_sha"] == SOURCE
            and run["workflow_id"] == 419196373
            and run["status"] == "completed" and run["conclusion"] == "success"
            and jobs["total_count"] == len(jobs["jobs"]) and len(selected) == 1
            and selected[0]["run_id"] == int(RUN) and selected[0]["head_sha"] == SOURCE
            and selected[0]["status"] == "completed" and selected[0]["conclusion"] == "success",
            "The literal original accepted run/job changed; no automatic test fallback")
    pin = cfg["artifact"]
    require(artifact["id"] == pin["id"] and artifact["name"] == pin["name"]
            and artifact["size_in_bytes"] == pin["bytes"] and artifact["expired"] is False
            and artifact["digest"] == "sha256:" + pin["sha256"]
            and artifact["workflow_run"]["id"] == int(RUN)
            and artifact["workflow_run"]["head_sha"] == SOURCE,
            "Exact original five-method artifact is unavailable")
    archive = evidence / "unmodified-five.original.zip"
    owner.run(["gh", "api", "repos/davidpovarsky/hanlin-ai/actions/artifacts/15364151203/zip"],
              "unmodified-five-original-zip", 120, binary=archive, maximum=pin["bytes"])
    destination = evidence / "unmodified-five-originals"
    custody = extract(archive, destination, cfg, preparation, original, owner)
    read = original_reader(destination, cfg, preparation)
    receipt, snapshot, results = verify_originals(value, cfg, read, controller.lifetime_results)
    macos = owner.run(["/usr/bin/sw_vers"], "unmodified-five-current-macos", 30)
    xcode = owner.run(["xcodebuild", "-version"], "unmodified-five-current-xcode", 30)
    context = json.loads(preparation.checked(prepared["currentAdoptionContext"]["path"],
                                             prepared["currentAdoptionContext"]))
    current_swift = preparation.checked(context["swiftVersion"]["path"], context["swiftVersion"])
    system = json.loads(preparation.checked(prepared["systemCompilerObservation"]["path"],
                                           prepared["systemCompilerObservation"]))
    runtime_join = join_runtime(receipt, read, current_swift, macos.read_bytes(), xcode.read_bytes(), system)
    outputs = dict(prepared["generatedSourceOutputs"])
    lock_raw = preparation.checked(controller.ROOT / controller.PLATFORM_LOCK, value["lifetimePackage"]["lock"])
    require(lock_raw == reference(read, receipt["resolvedLock"]),
            "Current physical package lock is not the actual accepted resolver output")
    lock_before = original.put(evidence / "lifetime-package-lock.before.original.json", lock_raw)
    lock_after = original.put(evidence / "lifetime-package-lock.after.original.json", lock_raw)
    outputs[controller.PLATFORM_LOCK] = controller.file_identity(controller.ROOT / controller.PLATFORM_LOCK,
                                                                1024**2, owner)
    after = controller.fixed_sources(original, value, owner, "composition-after-lifetime", outputs)
    source_join = join_source(value, snapshot, json.loads(Path(after["path"]).read_text()))
    return {"status": STATUS, "source": prepared["source"], "sourceBefore": prepared["sourceAfter"],
            "sourceAfter": after, "origin": cfg["origin"], "custody": custody,
            "originalRun": original.record(paths[0]), "originalJobs": original.record(paths[1]),
            "originalArtifact": original.record(paths[2]),
            "originalReceipt": original.record(destination / "receipt.original.json"),
            "testCommandLog": original.record(destination / "diagnostic-original-current-lifetime-five.log"),
            "resolveCommandLog": original.record(destination / "diagnostic-original-six-pin-resolve.log"),
            "packageLockBefore": lock_before, "packageLockAfter": lock_after,
            "acceptedOriginalResolvedLock": original.record(destination / "Package.resolved.after-resolve.original"),
            "tests": results, "sourceJoin": source_join, "runtimeJoin": runtime_join,
            "generatedSourceOutputs": outputs, "testsExecutedHere": 0, "focusedResolverExecutedHere": False,
            "compiledProductsReused": False, "automaticTestFallback": False,
            "currentAppOrCompanionAcceptance": "NOT_RUN"}
