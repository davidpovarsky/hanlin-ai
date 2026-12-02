#!/usr/bin/env python3
"""Adopt the exact closed 5fa preparation without replaying completed acceptance.

Original receipts, generated documents, Host metadata and archives keep their
original source/run identities. This file emits a separate current adoption.
The original Host and archive validators are imported whole, never replaced.
"""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import sys
import time
import zipfile

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
SPEC = ROOT / "Scripts/ProductSplit/sdk_mini_composition_inputs.json"
ORIGIN_NAME = "preparation-original-46312010544"
STATUS = "REUSED_VERIFIED_CURRENT_PREPARATION"
IDENTITY_KEYS = ("bytes", "sha256", "gitBlob", "mode")


def require(value, message):
    if not value:
        raise ValueError(message)


def live():
    require(time.time() < float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"]) + 12480,
            "Original finite job deadline expired")
    require(shutil.disk_usage(ROOT).free >= 1024**3, "Original 1GiB live floor")


def physical(path):
    path = Path(path).absolute()
    require(path.resolve(strict=False) == path and not path.is_symlink(),
            "A preparation proof path is aliased")
    return path


def stable(value):
    return tuple(getattr(value, "st_" + key) for key in
                 ("dev", "ino", "size", "mtime_ns", "ctime_ns", "mode", "uid", "gid", "nlink"))


def whole(path, maximum=128 * 1024**2, *, system_tool=False):
    path = physical(path)
    descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        before = os.fstat(descriptor)
        require(stat.S_ISREG(before.st_mode)
                and (before.st_uid == os.geteuid() or
                     (system_tool and path in (Path("/usr/bin/swiftc"), Path(sys.executable).resolve(strict=True)) and before.st_uid == 0))
                and before.st_nlink == 1 and 0 <= before.st_size <= maximum,
                "Bounded owned regular original required")
        digest, count = hashlib.sha256(), 0
        while True:
            live()
            part = os.read(descriptor, 1024**2)
            if not part:
                break
            count += len(part)
            require(count <= before.st_size, "Original grew during read")
            digest.update(part)
        require(count == before.st_size and stable(before) == stable(os.fstat(descriptor)),
                "Original changed during read")
        return {"bytes": count, "sha256": digest.hexdigest()}
    finally:
        os.close(descriptor)


def system_compiler_metadata(value):
    return {key: getattr(value, "st_" + key) for key in
            ("dev", "ino", "size", "mtime_ns", "ctime_ns", "mode", "uid", "gid", "nlink")}


def require_system_compiler_metadata(value):
    require(stat.S_ISREG(value["mode"]), "The fixed system compiler must be regular")
    require(value["uid"] == 0, "The fixed system compiler must be root-owned")
    require(value["nlink"] > 0, "The fixed system compiler must have a positive link count")
    require(value["size"] == 200560 and value["size"] <= 1024**2,
            "The fixed system compiler must retain its exact original bounded size")


def system_compiler_identity(*, observe=False):
    """Only this fixed Apple tool may have multiple stable hard links."""
    live()
    path = Path("/usr/bin/swiftc")
    initial = path.lstat()
    resolved = path.resolve(strict=True)
    observation = {"path": str(path), "resolvedPath": str(resolved),
        "metadata": system_compiler_metadata(initial), "currentEUID": os.geteuid(),
        "platform": sys.platform, "architecture": os.uname().machine,
        "developerDirectory": os.environ.get("DEVELOPER_DIR")}
    if observe:
        print(json.dumps({"fixedSystemCompilerObservation": observation}, sort_keys=True), flush=True)
    require(observation["platform"] == "darwin" and observation["architecture"] == "arm64"
            and observation["developerDirectory"] ==
                "/Applications/Xcode_27.2.app/Contents/Developer",
            "The exact original Apple arm64/Xcode selection is required")
    require(resolved == path and not stat.S_ISLNK(initial.st_mode),
            "The fixed system compiler must not be aliased or symbolic")
    require_system_compiler_metadata(observation["metadata"])
    descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        before = os.fstat(descriptor)
        require(stable(initial) == stable(before),
                "The fixed system compiler changed before its no-follow open")
        require_system_compiler_metadata(system_compiler_metadata(before))
        count, digest = 0, hashlib.sha256()
        while True:
            live()
            part = os.read(descriptor, 64 * 1024)
            if not part:
                break
            count += len(part)
            require(count <= 200560, "The fixed system compiler grew during read")
            digest.update(part)
        after = os.fstat(descriptor)
        path_after = path.lstat()
        require(stable(initial) == stable(before) == stable(after) == stable(path_after),
                "The fixed system compiler metadata changed during read")
        identity = {"bytes": count, "sha256": digest.hexdigest()}
        require(identity == {"bytes": 200560,
            "sha256": "34129c71a01a74f7f3b2443521519b2e5447553fa187f5fcafaaf8c42cc192e2"},
            "The fixed system compiler differs from the whole original Apple tool")
        return {"schemaVersion": 1, "status": "VERIFIED_FIXED_SYSTEM_COMPILER",
            **observation, "openedBefore": system_compiler_metadata(before),
            "openedAfter": system_compiler_metadata(after),
            "pathAfter": system_compiler_metadata(path_after), "identity": identity,
            "genericOwnedFilePolicyChanged": False}
    finally:
        os.close(descriptor)


def exact_merged_swift_version(current, stdout, stderr, reported):
    require(all(isinstance(body, bytes) for body in (current, stdout, stderr)),
            "Whole original and current Swift streams are required")
    require(current == stderr + stdout and stdout.decode("utf-8").strip() == reported,
            "Fresh Swift output must equal the exact original stderr followed by stdout")
    return {"bytes": len(current), "sha256": hashlib.sha256(current).hexdigest(),
        "originalStdout": {"bytes": len(stdout), "sha256": hashlib.sha256(stdout).hexdigest()},
        "originalStderr": {"bytes": len(stderr), "sha256": hashlib.sha256(stderr).hexdigest()},
        "comparison": "Exact original stderr + stdout bytes; no current-stream normalization"}


def checked(path, pin, maximum=128 * 1024**2):
    require(whole(path, maximum) == {key: pin[key] for key in ("bytes", "sha256")},
            "Whole original differs: " + str(path))
    body = Path(path).read_bytes()
    require(len(body) == pin["bytes"] and hashlib.sha256(body).hexdigest() == pin["sha256"],
            "Returned original bytes differ from the authenticated body")
    return body


def ref(path, maximum=128 * 1024**2):
    return {"path": str(physical(path)), **whole(path, maximum)}


def create(path, body, permissions=0o644):
    path = physical(path)
    require(not path.exists(), "Create-only proof already exists")
    path.parent.mkdir(parents=True, exist_ok=True)
    physical(path.parent)
    with path.open("xb") as output:
        output.write(body)
        output.flush()
        os.fsync(output.fileno())
        os.fchmod(output.fileno(), permissions)
    require(whole(path, max(len(body), 1)) ==
            {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()},
            "Created whole proof differs")


def dump(path, value):
    create(path, (json.dumps(value, sort_keys=True, indent=2) + "\n").encode())
    return ref(path)


def configuration():
    value = json.loads(checked(SPEC, ref(SPEC, 4 * 1024**2), 4 * 1024**2))
    cfg = value["preparationEvidenceReuse"]
    require(value["ready"] is True and cfg["status"] == "EXACT_ORIGINAL_EVIDENCE_BOUND"
            and cfg["origin"]["runID"] == "46312010544"
            and cfg["origin"]["runAttempt"] == "1"
            and cfg["origin"]["jobID"] == 141500298979
            and cfg["origin"]["sourceCommit"] == "5fa883b7437fb05fbea843b26322c1a37872fa89"
            and cfg["origin"]["sourceTree"] == "5a61e90a0f796bdf689f38d9bc2aaa117ab899fd"
            and cfg["origin"]["overall"] == "FAIL"
            and cfg["origin"]["lifetime"] == "NOT_RUN",
            "The exact failed-run/successful-preparation origin is not active")
    correction = cfg["systemCompilerCorrection"]
    require(correction["origin"] == {"repository": "davidpovarsky/hanlin-ai",
                "runID": "46323228453", "runAttempt": "1", "jobID": 141535960713,
                "sourceCommit": "b77a1aad9e32be4449095cd1cdda1be586db2792",
                "sourceTree": "4f32a07302df67c486b2316678a04569c8da615a",
                "immediateParent": cfg["origin"]["sourceCommit"],
                "overall": "FAIL", "lifetime": "NOT_RUN", "paired": "NOT_RUN"}
            and correction["status"] == "SOURCE_CORRECTION_ACTUAL_SYSTEM_METADATA_PENDING"
            and correction["compiler"] == {"path": "/usr/bin/swiftc", "bytes": 200560,
                "sha256": "34129c71a01a74f7f3b2443521519b2e5447553fa187f5fcafaaf8c42cc192e2"}
            and correction["testSource"]["path"] ==
                "Scripts/Runtime/Tests/test_current_preparation_reuse.py"
            and set(correction["testedDefinitions"]) == {"require", "join_prepared_source"},
            "The exact b77 failure, original compiler and accepted lineage method are required")
    shared_assistant_source_selection(value)
    if "hostRefresh" in cfg:
        host_refresh_policy(value)
    if "completedHostReuse" in cfg:
        completed_host_policy(value)
    inventory_order_policy(value)
    return value, cfg


def origin_root():
    evidence = physical(Path(os.environ["SPLIT_EVIDENCE"]))
    require(evidence == ROOT / "build/app-split-evidence", "Fixed composition evidence role required")
    return evidence / ORIGIN_NAME


def original_path(name):
    parts = PurePosixPath(name)
    require(not parts.is_absolute() and str(parts) == name and
            all(part not in ("", ".", "..") for part in parts.parts),
            "Invalid original relative role")
    return physical(origin_root() / name)


def original_json(name, cfg):
    return json.loads(checked(original_path(name), cfg["originalMemberPins"][name]))


def extract(archive_path, destination, cfg, original, owner):
    """Whole outer ZIP authentication precedes any bounded create-only extraction."""
    require(physical(destination) == origin_root() and not destination.exists(),
            "Fresh fixed original-custody root required")
    pin = cfg["artifact"]
    require(original.record(archive_path)["bytes"] == pin["bytes"]
            and original.digest(archive_path) == pin["sha256"]
            and pin["bytes"] == 157454028,
            "Exact original 5fa artifact required")
    before = stable(archive_path.stat())
    inventory, names, folded = [], {}, set()
    with zipfile.ZipFile(archive_path) as archive:
        infos = archive.infolist()
        require(len(infos) == pin["inventory"]["members"] == 313, "Exact original ZIP count differs")
        total = 0
        for item in infos:
            owner.live()
            name = item.filename
            path = PurePosixPath(name)
            require(name and not path.is_absolute() and "\\" not in name
                    and str(path) == name.rstrip("/")
                    and all(part not in ("", ".", "..") for part in name.rstrip("/").split("/"))
                    and name not in names and name.casefold() not in folded
                    and not item.flag_bits & 1,
                    "Original ZIP path, case, duplicate or encryption refusal")
            mode = item.external_attr >> 16
            require(stat.S_IFMT(mode) in (0, stat.S_IFREG, stat.S_IFDIR)
                    and (not item.is_dir() or item.file_size == 0)
                    and 0 <= item.file_size <= 128 * 1024**2,
                    "Original ZIP type/member bound differs")
            total += item.file_size
            names[name] = item
            folded.add(name.casefold())
            inventory.append({"name": name, "bytes": item.file_size,
                "compressedBytes": item.compress_size, "CRC": item.CRC,
                "externalAttr": item.external_attr, "flags": item.flag_bits})
        require(total == pin["inventory"]["uncompressedBytes"] == 185180493
                and hashlib.sha256(json.dumps(inventory, sort_keys=True,
                    separators=(",", ":")).encode()).hexdigest() == pin["inventory"]["sha256"]
                and set(cfg["originalMemberPins"]).issubset(names),
                "Complete original ZIP inventory or selected custody differs")
        destination.mkdir(mode=0o700)
        observed = []
        for item in infos:
            owner.live()
            path = physical(destination / item.filename)
            if item.is_dir():
                path.mkdir(parents=True, exist_ok=True)
                continue
            path.parent.mkdir(parents=True, exist_ok=True)
            physical(path.parent)
            count, digest = 0, hashlib.sha256()
            with archive.open(item) as source, path.open("xb") as output:
                while True:
                    owner.live()
                    part = source.read(1024**2)
                    if not part:
                        break
                    count += len(part)
                    require(count <= item.file_size, "Original ZIP member grew")
                    digest.update(part)
                    output.write(part)
                output.flush()
                os.fsync(output.fileno())
                os.fchmod(output.fileno(), ((item.external_attr >> 16) & 0o777) or 0o644)
            require(count == item.file_size, "Original ZIP member incomplete")
            row = {"path": item.filename, "bytes": count, "sha256": digest.hexdigest(),
                   "externalAttr": item.external_attr, "CRC": item.CRC}
            if item.filename in cfg["originalMemberPins"]:
                require({key: row[key] for key in ("bytes", "sha256")} ==
                        cfg["originalMemberPins"][item.filename], "Named original body differs")
            require(whole(path) == {key: row[key] for key in ("bytes", "sha256")},
                    "Whole extracted original readback differs")
            observed.append(row)
    require(stable(archive_path.stat()) == before and original.digest(archive_path) == pin["sha256"],
            "Original ZIP changed during extraction")
    return original.json_put(destination.parent / "composition-predecessor-original-custody.json",
        {"schemaVersion": 1, "artifact": original.record(archive_path),
         "origin": cfg["origin"], "inventory": inventory, "originals": observed,
         "historicalEvidenceRewritten": False, "testsExecutedHere": 0})


def closed(value, status, count):
    require(value["status"] == status and value["allKnownGroupsClosed"] is True
            and len(value["commands"]) == value["directOwnerCalls"] == count
            and value["failure"] is None
            and all(row["closed"] is True and row["exitCode"] == 0 and row["signals"] == []
                    for row in value["commands"]), "Original command closure/status differs")


def join_prepared_source(current, historical, value, head):
    cfg = value["preparationEvidenceReuse"]
    require(historical == cfg["source"]
            and historical["commit"] == cfg["origin"]["sourceCommit"]
            and historical["tree"] == cfg["origin"]["sourceTree"]
            and historical["parent"] == value["failedSDKAdmissionCommit"],
            "Literal original immediate parent must remain e77, not sourceBaseCommit")
    require(current["commit"] == head and current["parent"] == cfg["origin"]["sourceCommit"]
            and current["failedLifetimeTree"] == cfg["origin"]["sourceTree"]
            and current["failedSDKAdmissionCommit"] == historical["parent"]
            and current["failedSDKAdmissionTree"] == historical["failedSDKAdmissionTree"],
            "Current preparation must be the explicit direct child of original 5fa")
    for key in ("sourceBaseCommit", "sourceBaseTree", "shippingCommit", "shippingTree",
                "shippingParents", "sourceBaseParents", "currentLifetimeCommit", "currentLifetimeTree",
                "pr23Commit", "pr23Tree", "previousRouteCommit", "previousRouteTree",
                "schemaRouteCommit", "schemaRouteTree", "failedRegressionCommit", "failedRegressionTree",
                "failedPreparationCommit", "failedPreparationTree"):
        require(current[key] == historical[key], "Current preparation source lineage changed: " + key)
    require(current["sourceBaseCommit"] == value["sourceBaseCommit"]
            and current["sourceBaseTree"] == value["sourceBaseTree"]
            and current["shippingCommit"] == value["shippingCommit"]
            and current["shippingTree"] == value["shippingTree"],
            "Source baseline and shipping identities must be compared as separate fields")


def shared_assistant_correction(cfg):
    """Only the exact reviewed two-file relocation is a production-source exception."""
    correction = cfg["sharedAssistantSourceCorrection"]
    expected_rows = [{'path': 'AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift', 'mode': '100644', 'before': {'bytes': 209116, 'sha256': '5f8d71fabf29931c32388e568d8e37fd18d75b116f3bd32a9b43eba406a0c3e4', 'gitBlob': 'bba88dc040c1bfc3f985d254498613b7022a00c6'}, 'after': {'bytes': 213014, 'sha256': '62b284f1c6d9b84b9b98c18847bd3d05c7e45d7f8ba530bb3d37822dc3aa1721', 'gitBlob': '5717997a9793d9df6932150cc7bfbb668cc54281'}}, {'path': 'AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppAssistantToolRuntime.swift', 'mode': '100644', 'before': {'bytes': 10419, 'sha256': 'cb4a6ecf79ab1e81c03fba9afe10ec30e34728ac48211e82c3b4636087d87fc5', 'gitBlob': 'acd0495840cf9ca31e05328c92cb2b2cb6a9988e'}, 'after': {'bytes': 7319, 'sha256': '7359d507bb7d2f211da8f95a1cc72726f45fa9f595443ce7120d50596ee26334', 'gitBlob': '64533f81f8fb24d4b273eb8860852defb0f20661'}}]
    require(correction["schema"] == "hanlin-companion-shared-validator-source-correction-v1"
            and correction["status"] == "EXACT_TWO_SOURCE_VALIDATOR_RELOCATION_ONLY"
            and correction["source"] == {
                "commit": "19a2914573ae281f2cb41510abd78e4543d63734",
                "tree": "3b9d810aa94619e679911d0cf54eee212a8d1ec5",
                "parent": "4f1be30b4ee52e1d7836eea87464cf082382a4bf"}
            and correction["rows"] == expected_rows
            and correction["originalOutsideSourceRows"] == {'count': 842, 'canonicalFormat': 'UTF8_JSON_SORTED_KEYS_COMPACT_NO_NEWLINE', 'bytes': 186145, 'sha256': '2f35f14fe31d5e660264d23115faa3e7413da9cf724d0f4e219486a8b43168b5', 'gitBlob': '624fe123a5b0923738181b8368f68bbb30016255'},
            "The exact failed19a parent and two whole validator-relocation bodies are required")
    return correction


def shared_assistant_source_selection(value):
    """Retain all 842 original outside rows, except exactly the two declared bodies."""
    correction = shared_assistant_correction(value["preparationEvidenceReuse"])
    selected = value["outsideSourceRows"]
    require(len(selected) == len({row["path"] for row in selected}) == 842,
            "Complete original outside-source membership is required")
    restored = [dict(row) for row in selected]
    by_path = {row["path"]: row for row in restored}
    for delta in correction["rows"]:
        require(delta["path"] in by_path and delta["path"] not in
                    {row["path"] for row in value["sharedSourceRows"]},
                "Validator relocation must remain outside the imported 1025 SDK rows")
        row = by_path[delta["path"]]
        require(row["mode"] == delta["mode"]
                and all(row[key] == delta["after"][key] for key in ("bytes", "gitBlob"))
                and ("sha256" not in row or row["sha256"] == delta["after"]["sha256"]),
                "A selected validator body differs from its whole reviewed afterimage")
        for key in ("bytes", "gitBlob", "sha256"):
            if key in row:
                row[key] = delta["before"][key]
    raw = json.dumps(restored, ensure_ascii=False, sort_keys=True,
                     separators=(",", ":")).encode("utf-8")
    pin = correction["originalOutsideSourceRows"]
    require(len(raw) == pin["bytes"] and hashlib.sha256(raw).hexdigest() == pin["sha256"]
            and hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() == pin["gitBlob"],
            "An outside row, attribution, mode or source changed beyond the exact two-body relocation")
    return {"status": "EXACT_840_UNCHANGED_OUTSIDE_ROWS_PLUS_TWO_VALIDATOR_RELOCATIONS",
            "originalOutsideSourceRows": pin, "rows": correction["rows"],
            "sharedSDKRowsAlteredByThisCorrection": 0}


def join_shared_assistant_preparation_source(current, historical, value, head):
    """Keep failed19a literal while admitting only its exact direct source correction."""
    shared_assistant_source_selection(value)
    correction = shared_assistant_correction(value["preparationEvidenceReuse"])
    base = value["companionContinuation"]["source"]
    previous = current["sharedAssistantPredecessor"]
    expected = {**base, **correction["source"], "companionPredecessor": base}
    require(previous == expected and "sharedAssistantPredecessor" not in previous,
            "The whole failed19a source record differs")
    join_companion_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"sharedAssistantPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "The validator correction must be the explicit direct child of failed19a")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A shared-validator source baseline changed: " + key)


def compare_census(current, predecessor, cfg, *, generated_documents=None):
    allowed = set(cfg["continuationSourcePaths"])
    require(len(allowed) == 10 and set(predecessor["rows"]).issubset(current["rows"])
            and set(current["rows"]) - set(predecessor["rows"]) ==
                {"Scripts/Runtime/current_preparation_reuse.py",
                 "Scripts/Runtime/Tests/test_current_preparation_reuse.py",
                 "Scripts/Runtime/Tests/test_system_compiler_admission.py",
                 "Scripts/Runtime/lifetime_unmodified_reuse.py", "Scripts/ProductSplit/query_isolation_route_observed.py",
                 "Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py"},
            "Complete physical source membership differs beyond the six reviewed control additions")
    fixture = {**cfg["fixtureStartupCorrection"]["fixture"],
               "after": cfg["fixtureFamilyCorrection"]["fixture"]["after"]}
    require(fixture["path"] not in allowed
            and fixture["path"] in predecessor["rows"] and fixture["path"] in current["rows"],
            "The test fixture is a distinct source change, not a control-path exception")
    require({key: predecessor["rows"][fixture["path"]][key] for key in IDENTITY_KEYS} ==
                {**fixture["before"], "mode": fixture["mode"]}
            and {key: current["rows"][fixture["path"]][key] for key in IDENTITY_KEYS} ==
                {**fixture["after"], "mode": fixture["mode"]},
            "Only the exact whole family-corrected fixture replacement is permitted")
    diagnostic = cfg["pairedProcessDiagnosticCorrection"]["runner"]
    require(diagnostic["path"] == "Scripts/ProductSplit/run_paired_acceptance.py"
            and diagnostic["mode"] == "100644" and diagnostic["path"] not in allowed
            and diagnostic["before"] == {"bytes": 123158,
                "sha256": "d13dd6305374a9bfa585d5eaabdbee6ab48c64a4dee708d1b233a83b70dded95",
                "gitBlob": "cc704a7cee2302a15ef3b0b00824dddceec9fdf2"}
            and {key: predecessor["rows"][diagnostic["path"]][key] for key in IDENTITY_KEYS} ==
                {**diagnostic["before"], "mode": diagnostic["mode"]}
            and {key: current["rows"][diagnostic["path"]][key] for key in IDENTITY_KEYS} ==
                {**diagnostic["after"], "mode": diagnostic["mode"]},
            "Only the exact diagnostic-only paired runner replacement is permitted")
    source_correction = shared_assistant_correction(cfg)
    relocated = {row["path"]: row for row in source_correction["rows"]}
    require(not set(relocated).intersection(allowed | {fixture["path"], diagnostic["path"]}),
            "Production validator relocation is distinct from all control and fixture exceptions")
    for name, delta in relocated.items():
        require(name in predecessor["rows"] and name in current["rows"]
                and {key: predecessor["rows"][name][key] for key in IDENTITY_KEYS} ==
                    {**delta["before"], "mode": delta["mode"]}
                and {key: current["rows"][name][key] for key in IDENTITY_KEYS} ==
                    {**delta["after"], "mode": delta["mode"]},
                "The physical shared validator relocation differs: " + name)
    generated = generated_documents or {}
    if generated:
        require("hostRefresh" in cfg and set(generated) == {
            "docs/miniapp-sdk/source-inventory.json", "docs/miniapp-sdk/MANIFEST_REFERENCE.md",
            "docs/miniapp-sdk/extension-reachability.json", "docs/miniapp-sdk/extension-reachability.md"},
            "Only four actual original fresh-Host documentation outputs may differ")
        for name, pin in generated.items():
            require(set(pin) == set(IDENTITY_KEYS)
                    and {key: predecessor["rows"][name][key] for key in IDENTITY_KEYS} == cfg["generatedSourceOutputs"][name]
                    and {key: current["rows"][name][key] for key in IDENTITY_KEYS} == pin
                    and pin["mode"] == cfg["generatedSourceOutputs"][name]["mode"],
                    "Both whole original/current generated documentation rows must join")
    unchanged = []
    for name, row in predecessor["rows"].items():
        if name not in allowed and name not in (fixture["path"], diagnostic["path"]) and name not in relocated and name not in generated:
            require({key: current["rows"][name][key] for key in IDENTITY_KEYS} ==
                    {key: row[key] for key in IDENTITY_KEYS},
                    "A preparation input/output changed: " + name)
            unchanged.append(name)
    for key in ("sourceBaseCommit", "sourceBaseTree", "shippingCommit", "shippingTree"):
        require(current[key] == predecessor[key], "Current complete source census baseline differs")
    result = {"unchangedPaths": unchanged, "reviewedControlPaths": sorted(allowed),
            "processDiagnosticDifference": diagnostic,
            "sharedAssistantSourceDifference": source_correction["rows"],
            "testFixtureDifference": {"path": fixture["path"], "before": fixture["before"],
                                      "after": fixture["after"], "mode": fixture["mode"]},
            "predecessorCount": predecessor["count"], "currentCount": current["count"]}
    if generated:
        result["originalGeneratedDocumentationDifferences"] = [
            {"path": name, "before": cfg["generatedSourceOutputs"][name], "after": generated[name]}
            for name in sorted(generated)]
    return result


def join_current_preparation_source(current, historical, value, head):
    """Keep the actual b77 parent and its actual 5fa parent as distinct records."""
    correction = value["preparationEvidenceReuse"]["systemCompilerCorrection"]
    previous = current["preparationPredecessor"]
    require(previous == correction["source"]
            and previous["commit"] == value["failedCurrentAdmissionCommit"] ==
                "b77a1aad9e32be4449095cd1cdda1be586db2792"
            and previous["tree"] == value["failedCurrentAdmissionTree"] ==
                "4f32a07302df67c486b2316678a04569c8da615a",
            "The exact failed b77 preparation predecessor is required")
    join_prepared_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"preparationPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "Current preparation must be the explicit direct child of b77")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A current preparation baseline changed: " + key)


def fixture_source_selection(value):
    """Admit one exact test fixture; preserve the other 1,024 repository rows."""
    cfg = value["preparationEvidenceReuse"]["fixtureStartupCorrection"]
    fixture = cfg["fixture"]
    require(fixture["path"] ==
                "Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinScriptWidgetExecutionLifetimeTests.swift"
            and fixture["mode"] == "100644"
            and fixture["before"] == {"bytes": 21405,
                "sha256": "a0ca823c19d3a748e7b49b6ab4970f3a00857e061897aba4d0a2332c5d58096b",
                "gitBlob": "452f09f4218ca93ac9ae171ff63a94fb7506f56b"}
            and fixture["after"] == {"bytes": 21658,
                "sha256": "3b7ed67db03e0bb94feeacef0a2e0cee7f54916ea16f7236495ca14c8f279954",
                "gitBlob": "e9f4db13c30d165bd6d7dfe37e7ff4594586d9ff"},
            "Only the reviewed no-DNS loopback fixture successor is allowed")
    family = value["preparationEvidenceReuse"]["fixtureFamilyCorrection"]["fixture"]
    require(family == {"path": fixture["path"], "mode": fixture["mode"],
                "before": fixture["after"],
                "after": {"bytes": 21870,
                    "sha256": "8a88b472aabaf0b7f29a024733f632a0a58497d2c4c6f82c44bea6ef0eb5037c",
                    "gitBlob": "7f0dfe0752bd86acb5286c75bcfd3df2cb2e2b06"},
                "compiledFamily": "systemLarge"},
            "Only the exact compiled-family fixture successor is allowed")
    rows = value["sharedSourceRows"]
    names = [row["path"] for row in rows]
    require(len(rows) == len(set(names)) == cfg["originalSharedRows"]["count"] == 1025,
            "The complete original shared SDK membership is required")
    index = names.index(fixture["path"])
    before = fixture["beforeSelection"]
    require(before["path"] == fixture["path"] and before["mode"] == fixture["mode"]
            and {key: before[key] for key in ("bytes", "sha256", "gitBlob")} == fixture["before"]
            and rows[index] == {**before, **family["after"]},
            "The selected test row differs beyond its exact whole source replacement")
    restored = list(rows)
    restored[index] = before
    canonical = json.dumps(restored, sort_keys=True, separators=(",", ":"),
                           ensure_ascii=False).encode("utf-8")
    pin = cfg["originalSharedRows"]
    require(pin["specGitBlob"] == "f5c7d01ff731c11a5fa86a2a9718b5a0ca17dc16"
            and len(canonical) == pin["bytes"] == 202593
            and hashlib.sha256(canonical).hexdigest() == pin["sha256"] ==
                "a07a78ed148cf1261d2d2883e30858ccd95761fd7fd40a38683e5ee75001982c",
            "A second shared SDK row or original source attribution changed")
    return {"files": 1025, "unchangedRepositoryRows": 1024,
        "changedRepositoryRows": 1, "changedPath": fixture["path"],
        "before": {**fixture["before"], "mode": fixture["mode"]},
        "after": {**family["after"], "mode": fixture["mode"]},
        "previousSelected": {**fixture["after"], "mode": fixture["mode"]},
        "compiledFamily": family["compiledFamily"],
        "originalSharedRows": pin, "productionAndResourceDifferences": [],
        "full1025EqualityClaimed": False}


def join_fixture_preparation_source(current, historical, value, head):
    """Keep 63bc, b77 and 5fa as distinct immutable generations."""
    cfg = value["preparationEvidenceReuse"]["fixtureStartupCorrection"]
    previous = current["fixturePredecessor"]
    require(previous == cfg["source"]
            and previous["commit"] == value["failedFixtureStartupCommit"] ==
                "63bc8aa918cae7bf3ec0b6d2e6a868564afe39e5"
            and previous["tree"] == value["failedFixtureStartupTree"] ==
                "b75653d21286bcaa4c854927894b1fc69945f0c7",
            "The exact failed 63bc fixture predecessor is required")
    join_current_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"fixturePredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "Current preparation must be the explicit direct child of 63bc")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A fixture continuation baseline changed: " + key)
    fixture_source_selection(value)


def join_family_preparation_source(current, historical, value, head):
    """Keep aa992's one-pass/four-fail fixture run separate from its current child."""
    cfg = value["preparationEvidenceReuse"]["fixtureFamilyCorrection"]
    previous = current["familyPredecessor"]
    require(previous == cfg["source"]
            and previous["commit"] == value["failedFixtureFamilyCommit"] ==
                "aa992d9685af97c45ab15891eed3f6ea3d17293a"
            and previous["tree"] == value["failedFixtureFamilyTree"] ==
                "de81f1ca3f00653607129fdce34175b1f85f4275",
            "The exact failed aa992 family-fixture predecessor is required")
    join_fixture_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"familyPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "Current preparation must be the explicit direct child of aa992")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A family continuation baseline changed: " + key)


def join_companion_preparation_source(current, historical, value, head):
    """Preserve failed4f and accepted003c as separate sources, not interchangeable heads."""
    if "inventoryOrderPredecessor" in current:
        join_inventory_order_preparation_source(current, historical, value, head)
        return
    if "completedHostPredecessor" in current:
        join_completed_host_preparation_source(current, historical, value, head)
        return
    if "hostRefreshPredecessor" in current:
        join_host_refresh_preparation_source(current, historical, value, head)
        return
    if "sharedAssistantPredecessor" in current:
        join_shared_assistant_preparation_source(current, historical, value, head)
        return
    previous = current["companionPredecessor"]
    require(previous == value["companionContinuation"]["source"]
            and previous["commit"] == "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
            and previous["tree"] == "f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf",
            "The exact composed4f source predecessor is required")
    join_family_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"companionPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "The companion continuation must be the explicit direct child of4f")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A companion source baseline changed: " + key)


def four_regression_admission(value, *, write):
    """Reuse only four actual method passes; retain the later five-method FAIL."""
    cfg = value["preparationEvidenceReuse"]["fixtureStartupCorrection"]
    require(cfg["origin"] == {"repository": "davidpovarsky/hanlin-ai",
                "runID": "46334890203", "runAttempt": "1", "jobID": 141572830875,
                "sourceCommit": "63bc8aa918cae7bf3ec0b6d2e6a868564afe39e5",
                "sourceTree": "b75653d21286bcaa4c854927894b1fc69945f0c7",
                "immediateParent": "b77a1aad9e32be4449095cd1cdda1be586db2792",
                "overall": "FAIL", "restore": "PASS_CURRENT_PREPARATION_REUSE",
                "lifetime": "FAIL", "paired": "NOT_RUN"}
            and cfg["status"] ==
                "EXACT_63BC_FAILURE_AND_FOUR_METHOD_PASS_BOUND_CURRENT_FIVE_PENDING",
            "The original 63bc outcomes must remain distinct")
    originals = cfg["originals"]
    require(set(originals) == {"restoreReceipt", "lifetimeReceipt", "lifetimeLog", "regressionLog"},
            "The four whole 63bc original evidence roles are required")
    bodies = {key: retained_original(pin) for key, pin in originals.items()}
    restored = json.loads(bodies["restoreReceipt"])
    closed(restored, "PASS_CURRENT_PREPARATION_REUSE", 54)
    require(restored["phase"] == "restore" and restored["totalDirectOwnerCalls"] == 54
            and restored["maximumDirectOwnerCalls"] == 59
            and restored["prepared"]["source"] == cfg["source"],
            "The actual closed 54-command restoration source differs")
    prior_failure = json.loads(bodies["lifetimeReceipt"])
    require(prior_failure["phase"] == "lifetime" and prior_failure["status"] == "FAIL"
            and prior_failure["failure"] == {"type": "ValueError",
                "message": "Original command failed: original-current-lifetime-five"}
            and prior_failure["allKnownGroupsClosed"] is True
            and prior_failure["directOwnerCalls"] == prior_failure["totalDirectOwnerCalls"] ==
                len(prior_failure["commands"]) == 3
            and [row["exitCode"] for row in prior_failure["commands"]] == [0, 0, 1]
            and all(row["closed"] is True and row["signals"] == []
                    for row in prior_failure["commands"])
            and prior_failure["commands"][2]["argv"] == [
                "swift", "test", "--package-path", "Packages/HanlinPlatform",
                "--filter", value["lifetimePackage"]["filter"]]
            and {key: prior_failure["commands"][2]["original"][key]
                 for key in ("bytes", "sha256")} ==
                {key: originals["lifetimeLog"][key] for key in ("bytes", "sha256")},
            "The later original failed lifetime command must remain literal")
    failure_log = bodies["lifetimeLog"].decode("utf-8")
    require(failure_log.splitlines().count(
                "✘ Test run with 5 tests in 1 suite failed after 25.165 seconds with 5 issues.") == 1
            and all(failure_log.splitlines().count("◇ Test " + name + "() started.") == 1
                    for name in value["lifetimePackage"]["methods"])
            and not any("✔ Test " + name + "() passed" in failure_log
                        for name in value["lifetimePackage"]["methods"]),
            "No original fixture failure may be counted as a lifetime pass")
    selected = cfg["regressions"]
    require(selected["methods"] ==
                value["preparationEvidenceReuse"]["systemCompilerCorrection"]["newRegressions"]["methods"]
            and len(selected["methods"]) == selected["tests"] == 4,
            "Only the original four compiler-admission methods may be reused")
    selectors = ["Scripts.Runtime.Tests.test_system_compiler_admission.SystemCompilerAdmissionTests." + name
                 for name in selected["methods"]]
    command = restored["commands"][13]
    require(command["argv"] == ["python3", "-B", "-m", "unittest", "-v", *selectors]
            and command["timeoutSeconds"] == selected["timeoutSeconds"] == 120
            and {key: command["original"][key] for key in ("bytes", "sha256")} ==
                {key: originals["regressionLog"][key] for key in ("bytes", "sha256")}
            and restored["prepared"]["newAdmissionRegressionLog"] == command["original"],
            "Original four-method stdout does not join its exact closed command")
    log = bodies["regressionLog"].decode("utf-8")
    expected = [name + " (" + selector + ") ... ok"
                for name, selector in zip(selected["methods"], selectors)]
    require([line for line in log.splitlines() if line.endswith(" ... ok")] == expected
            and len(re.findall(r"(?m)^Ran 4 tests in [0-9.]+s$", log)) == 1
            and log.splitlines().count("OK") == 1
            and not any(token in log for token in ("skipped", "FAILED", "ERROR")),
            "The exact original four unique passing methods are required")
    for role in ("source", "importedFixture"):
        checked(ROOT / selected[role]["path"], selected[role], 64 * 1024)
    source = (ROOT / "Scripts/Runtime/current_preparation_reuse.py").read_text()
    require(source[:source.index("def require(")].encode("utf-8") ==
                retained_original(selected["importsAndConstants"]),
            "The original test imports or helper constants changed")
    for name, pin in selected["testedDefinitions"].items():
        start = source.index("def " + name + "(")
        end = source.index("\n\ndef ", start + 1)
        body = source[start:end].encode("utf-8")
        require({"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()} == pin,
                "An exercised original four-test definition changed: " + name)
    require(set(selected["testedDefinitions"]) == {
                "require", "stable", "live", "system_compiler_metadata",
                "require_system_compiler_metadata", "system_compiler_identity",
                "exact_merged_swift_version", "join_prepared_source", "join_current_preparation_source"},
            "The complete original exercised helper boundary is required")
    runtime = selected["python"]
    require(runtime == value["preparationEvidenceReuse"]["systemCompilerCorrection"]["python"],
            "Original four-method runtime and admitted lineage runtime differ")
    executable = Path(sys.executable).resolve(strict=True)
    require(sys.version == runtime["version"]
            and executable == Path(runtime["executable"]["path"]).resolve(strict=True)
            and whole(executable, 1024**2, system_tool=True) ==
                {key: runtime["executable"][key] for key in ("bytes", "sha256")},
            "The current four-method Python runtime differs from its accepted original")
    directory = physical(Path(os.environ["SPLIT_EVIDENCE"])) / "preparation-original-46334890203"
    names = {"restoreReceipt": "composition-restore.receipt.original.json",
        "lifetimeReceipt": "composition-lifetime.receipt.original.json",
        "lifetimeLog": "lifetime-five.original.log", "regressionLog": "four-regressions.original.log"}
    references = {}
    for key, body in bodies.items():
        path = directory / names[key]
        if write:
            create(path, body)
        checked(path, originals[key], 2 * 1024**2)
        references[key] = ref(path, 2 * 1024**2)
    return {"status": "REUSED_VERIFIED_FOUR_METHOD_PASS", "origin": cfg["origin"],
        "originalAggregateStatus": "FAIL", "originalRestoreStatus": restored["status"],
        "originalLifetimeStatus": "FAIL", "originalLifetimePasses": 0,
        "count": 4, "selectors": selectors, "originals": references,
        "testedDefinitions": selected["testedDefinitions"], "python": runtime,
        "currentTestSource": ref(ROOT / selected["source"]["path"]),
        "importedFixture": ref(ROOT / selected["importedFixture"]["path"]),
        "repositorySDKComparison": fixture_source_selection(value),
        "executedCurrentFourRegressions": False, "automaticTestFallback": False}


def retained_original(pin):
    body = pin["body"].encode("utf-8")
    require(len(body) == pin["bytes"]
            and hashlib.sha256(body).hexdigest() == pin["sha256"]
            and hashlib.sha1(b"blob " + str(len(body)).encode() + b"\0" + body).hexdigest() ==
                pin["gitBlob"], "A whole retained b77 original differs")
    return body


def lineage_regression_admission(value, *, write):
    """Requalify the one executed method; retain the enclosing restore FAIL."""
    cfg = value["preparationEvidenceReuse"]["systemCompilerCorrection"]
    originals = cfg["originals"]
    require(set(originals) == {"restoreReceipt", "lineageLog", "failureLog", "swiftVersion"},
            "Exact four original b77 evidence roles are required")
    bodies = {key: retained_original(pin) for key, pin in originals.items()}
    receipt = json.loads(bodies["restoreReceipt"])
    require(receipt["status"] == "FAIL" and receipt["phase"] == "restore"
            and receipt["failure"] == {"type": "ValueError",
                "message": "Original command failed: current-preparation-reuse-admission"}
            and receipt["allKnownGroupsClosed"] is True
            and receipt["directOwnerCalls"] == receipt["totalDirectOwnerCalls"] ==
                len(receipt["commands"]) == 52
            and all(row["closed"] is True and row["signals"] == [] for row in receipt["commands"])
            and all(row["exitCode"] == 0 for row in receipt["commands"][:51])
            and receipt["commands"][-1]["exitCode"] == 1,
            "The literal failed b77 restoration and its closed command results changed")
    selector = ("Scripts.Runtime.Tests.test_current_preparation_reuse.CurrentPreparationSourceTests."
        "test_parent_and_source_baseline_are_distinct_authenticated_fields")
    command = receipt["commands"][10]
    require(command["argv"] == ["python3", "-B", "-m", "unittest", "-v", selector]
            and command["timeoutSeconds"] == 120,
            "The original one-method command is not the accepted lineage invocation")
    for index, role in ((10, "lineageLog"), (50, "swiftVersion"), (51, "failureLog")):
        require({key: receipt["commands"][index]["original"][key] for key in ("bytes", "sha256")} ==
                {key: originals[role][key] for key in ("bytes", "sha256")},
                "A whole b77 log does not join its actual closed owner command")
    log = bodies["lineageLog"].decode("utf-8")
    expected = ("test_parent_and_source_baseline_are_distinct_authenticated_fields "
        "(" + selector + ") ... ok")
    require([line for line in log.splitlines() if line.endswith(" ... ok")] == [expected]
            and len(re.findall(r"(?m)^Ran 1 test in [0-9.]+s$", log)) == 1
            and log.splitlines().count("OK") == 1
            and not any(token in log for token in ("skipped", "FAILED", "ERROR")),
            "The original lineage method does not have its exact unique pass")
    require(bodies["failureLog"].endswith(
                b"ValueError: Bounded owned regular original required\n"),
            "The original combined metadata refusal must remain literal")
    checked(ROOT / cfg["testSource"]["path"], cfg["testSource"], 64 * 1024)
    source = (ROOT / "Scripts/Runtime/current_preparation_reuse.py").read_text()
    for name, pin in cfg["testedDefinitions"].items():
        start = source.index("def " + name + "(")
        end = source.index("\n\ndef ", start + 1)
        body = source[start:end].encode("utf-8")
        require({"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()} == pin,
                "An exercised original lineage definition changed: " + name)
    runtime = cfg["python"]
    executable = Path(sys.executable).resolve(strict=True)
    require(sys.version == runtime["version"]
            and executable == Path(runtime["executable"]["path"]).resolve(strict=True)
            and whole(executable, 1024**2, system_tool=True) ==
                {key: runtime["executable"][key] for key in ("bytes", "sha256")},
            "The actual original lineage Python executable/runtime differs")
    destination = physical(Path(os.environ["SPLIT_EVIDENCE"])) / "preparation-original-46323228453"
    names = {"restoreReceipt": "composition-restore.receipt.original.json",
        "lineageLog": "lineage.original.log", "failureLog": "admission-failure.original.log",
        "swiftVersion": "swift-version.original.log"}
    references = {}
    for key, body in bodies.items():
        path = destination / names[key]
        if write:
            create(path, body)
        checked(path, originals[key], 2 * 1024**2)
        references[key] = ref(path, 2 * 1024**2)
    return {"status": "REUSED_VERIFIED_METHOD_PASS", "origin": cfg["origin"],
        "originalAggregateStatus": "FAIL", "originalCommandStatus": "PASS",
        "count": 1, "selector": selector, "originals": references,
        "currentTestSource": ref(ROOT / cfg["testSource"]["path"]),
        "testedDefinitions": cfg["testedDefinitions"], "python": runtime,
        "executedCurrentLineageTests": False, "automaticTestFallback": False}


def verify_originals(value, cfg):
    for name, pin in cfg["originalMemberPins"].items():
        checked(original_path(name), pin)
    initial = original_json("app-split-evidence/composition-inputs.receipt.json", cfg)
    prepared = original_json("app-split-evidence/composition-prepare.receipt.json", cfg)
    host = original_json("app-split-evidence/composition-host-reuse.receipt.json", cfg)
    lifetime = original_json("app-split-evidence/composition-lifetime.receipt.json", cfg)
    closed(initial, "PASS_CURRENT_INPUTS", 9)
    closed(prepared, "PASS_CURRENT_SOURCE_PREPARATION", 69)
    closed(host, "PASS_EXPLICIT_ORIGINAL_HOST_REUSE", 15)
    require(initial["startedUnix"] == prepared["startedUnix"] == host["startedUnix"] == lifetime["startedUnix"]
            and prepared["totalDirectOwnerCalls"] == 84
            and initial["inputs"]["source"] == prepared["prepared"]["source"] == cfg["source"]
            and lifetime["status"] == "FAIL" and lifetime["allKnownGroupsClosed"] is True
            and lifetime["commands"] == [] and lifetime["directOwnerCalls"] == 0
            and lifetime["failure"] == {"type": "ValueError",
                "message": "The focused phase must inherit the exact closed current preparation"},
            "Preserve the actual preparation PASS and literal zero-command lifetime FAIL")
    for key in ("generatedSourceOutputs",):
        actual = prepared["prepared"][key]
        require(set(actual) == set(cfg[key]) and all(
            {part: actual[name][part] for part in IDENTITY_KEYS} == cfg[key][name]
            for name in actual), "Original complete generated output table differs")
    generation = original_json("app-split-evidence/composition-current-package-generation.json", cfg)
    require(generation["status"] == "ORIGINAL_GENERATOR_EXECUTED_BOTH_SELECTED_OUTPUTS_EQUAL"
            and generation["sourceCommit"] == cfg["origin"]["sourceCommit"]
            and generation["packageDumpCommands"] == 19 and generation["testsExecuted"] == 0
            and set(generation["before"]) == set(generation["after"]) ==
                {"Package.swift", "docs/agent-sdk/unified-package-manifest.json"}
            and all({key: generation["before"][name][key] for key in IDENTITY_KEYS} ==
                    {key: generation["after"][name][key] for key in IDENTITY_KEYS}
                    for name in generation["after"]),
            "Original nineteen-package generation/output proof differs")
    require(any(row["argv"] == ["python3", "Scripts/SDK/generate_manifest.py"]
                and row["original"] == generation["command"] for row in initial["commands"]),
            "Package-generation proof is not an actual original command")
    foreground = original_json("app-split-evidence/foreground/foreground-results.json", cfg)
    require(foreground["status"] == "EXECUTED_PASS" and foreground["count"] == 53
            and foreground["scope"] ==
                "Actual local Swift and owned disk/process fixtures; Apple apps/SDK/device and production stores NOT_RUN",
            "Only the exact actual portable foreground cohort can be reused")
    require(any(row["argv"] == ["python3", "Scripts/ProductSplit/run_portable.py", "--suite", "foreground"]
                for row in prepared["commands"]), "The original foreground command is absent")
    publication = original_json("app-split-evidence/composition-current-native-publication.json", cfg)
    require(publication["status"] == "PASS_ORIGINAL_CURRENT_PUBLICATION_INSTALLATION"
            and publication["sourceCommit"] == cfg["origin"]["sourceCommit"]
            and publication["runID"] == cfg["origin"]["runID"]
            and publication["frameworkConstructionRequested"] is False
            and publication["nativeCasesExecutedHere"] == 0
            and publication["releaseTag"] == cfg["currentCatalog"]["releaseTag"]
            and {key: publication["publishedCatalog"][key] for key in ("bytes", "sha256")} ==
                {key: cfg["currentCatalog"][key] for key in ("bytes", "sha256")},
            "Original complete publication/installation provenance differs")
    return initial, prepared, host, foreground, publication


def foreground_admission(foreground, cfg, swift_version_path, system_observation):
    raw_base = Path(foreground["raw_evidence_manifest"]["path"]).parent
    local_base = original_path("app-split-evidence/foreground/raw-origin")
    manifest = json.loads(checked(local_base / "manifest.json", foreground["raw_evidence_manifest"]))
    require(len(manifest["files"]) == 18 and
            len({row["path"] for row in manifest["files"]}) == 18,
            "Complete original portable raw evidence inventory required")
    def raw(ref_value):
        path = Path(ref_value["path"])
        require(path.parent == raw_base, "Original portable evidence path left its exact recorded root")
        return checked(local_base / path.name, ref_value)
    for row in manifest["files"]:
        raw(row)
    events = [json.loads(line) for line in (local_base / "commands.jsonl").read_text().splitlines()]
    require(len(events) == 15 and events[0]["kind"] == "invocation"
            and events[0]["suite"] == "foreground", "Exact original portable invocation/events required")
    executable = events[0]["python_executable"]
    actual_python = Path(sys.executable).resolve(strict=True)
    require(sys.version == events[0]["python"]
            and Path(executable["path"]).resolve(strict=True) == actual_python
            and whole(actual_python, 1024**2, system_tool=True) ==
                {key: executable[key] for key in ("bytes", "sha256")},
            "Actual original Python executable/runtime differs")
    labels = ["toolchain", "compile-contracts", "compile-core", "link-foreground",
              "tests-foreground", "commit-base", "working-tree"]
    for index, label in enumerate(labels):
        start, finish = events[index * 2 + 1:index * 2 + 3]
        require(start["kind"] == "start" and start["label"] == label
                and finish["kind"] == "completed" and finish["exit_code"] == 0
                and start["argv"] == finish["argv"] and start["cwd"] == finish["cwd"],
                "Original portable command order/closure changed")
        raw(finish["stdout"])
        raw(finish["stderr"])
    group = json.loads(raw(events[10]["stdout"]))
    require(group["status"] == "EXECUTED_PASS" and group["count"] == 53
            and len(group["tests"]) == len(set(group["tests"])) == 53
            and foreground["groups"] == [{**group, "group": "foreground"}],
            "Original raw foreground result, case order or count differs")
    require(len(foreground["source_sha256"]) == 44, "Exact full portable source closure required")
    for name, checksum in foreground["source_sha256"].items():
        path = PurePosixPath(name)
        require(not path.is_absolute() and ".." not in path.parts and str(path) == name,
                "Invalid original portable source path")
        require(whole(ROOT / name)["sha256"] == checksum, "Portable source changed: " + name)
    old_root = Path(cfg["sourceRoot"])
    for row in foreground["runner_sources"]:
        name = Path(row["path"]).relative_to(old_root)
        checked(ROOT / name, row)
    require(len(foreground["compiler_tools"]) == 1
            and foreground["compiler_tools"][0]["path"] == "/usr/bin/swiftc",
            "Original compiler tool path differs")
    require(physical(system_observation["path"]) ==
                physical(Path(os.environ["SPLIT_EVIDENCE"])) / "composition-system-compiler-observation.json",
            "The fixed early system-compiler observation is required")
    observed = json.loads(checked(system_observation["path"], system_observation, 64 * 1024))
    require(system_compiler_identity() == observed
            and observed["identity"] ==
                {key: foreground["compiler_tools"][0][key] for key in ("bytes", "sha256")},
            "The actual fixed system compiler changed after early admission")
    require(events[1]["argv"] == events[2]["argv"] == ["/usr/bin/swiftc", "--version"],
            "Original exact Swift version command changed")
    current_toolchain = checked(swift_version_path, ref(swift_version_path, 64 * 1024), 64 * 1024)
    stream_join = exact_merged_swift_version(current_toolchain,
        raw(events[2]["stdout"]), raw(events[2]["stderr"]), foreground["toolchain"])
    for name, key in (("contracts-provenance.json", "contracts"),
                      ("core-provenance.json", "catalog_request")):
        declared = foreground["canonical_provenance"][key]
        provenance = json.loads(raw(declared["provenance"]))
        require(declared["status"] == "FRESH_COMPILED_RECORDED_LINEAGE"
                and Path(declared["provenance"]["path"]).name == name
                and provenance["outputs"] == declared["outputs"],
                "Original canonical module provenance differs")
    binary = json.loads((local_base / "foreground-binary-provenance.json").read_text())
    require(foreground["binaries"] == [binary] and binary["group"] == "foreground"
            and binary["compile_event"] == {key: events[8][key] for key in binary["compile_event"]},
            "Original linked binary/compile provenance differs")
    return {"status": "REUSED_VERIFIED_PASS", "origin": cfg["origin"],
            "originalStatus": "EXECUTED_PASS", "count": 53,
            "originalReport": ref(original_path("app-split-evidence/foreground/foreground-results.json")),
            "originalRawManifest": ref(local_base / "manifest.json"),
            "sourceCount": 44, "currentToolchain": ref(swift_version_path),
            "systemCompilerObservation": system_observation, "exactOriginalStreamJoin": stream_join,
            "executedCurrentForegroundTests": False,
            "scope": foreground["scope"], "automaticTestFallback": False}


def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def host_admission(value, cfg, current_source):
    helper = load_module(ROOT / "Scripts/Runtime/host191_verified_reuse.py",
                         "original_host191_reuse_for_preparation_adoption")
    reader = helper.original_reader()
    previous = original_json("app-split-evidence/host191-reuse.json", cfg)
    executed = original_json("app-split-evidence/host-test-evidence.json", cfg)
    current = reader.current_binding()
    require(current["sourceCommit"] == current_source["commit"] == os.environ["GITHUB_SHA"]
            and current["sourceTree"] == current_source["tree"]
            and current["sourceInputs"] == previous["currentSourceBinding"]["sourceInputs"] ==
                executed["currentSourceBinding"]["sourceInputs"]
            and current["inputSHA256"] == previous["currentSourceBinding"]["inputSHA256"] ==
                executed["currentSourceBinding"]["inputSHA256"]
            and len(current["sourceInputs"]) == 151
            and reader.validators() == previous["validatorSources"] == executed["validatorSources"],
            "All151 original Host inputs or unchanged validators differ")
    actual_runtime = reader.runtime()
    require(actual_runtime == previous["runtime"] == executed["runtime"],
            "Actual Node/Python/macOS/architecture/Xcode runtime differs; no test fallback")
    require(previous["status"] == "REUSED_VERIFIED_PASS"
            and previous["currentSourceBinding"]["sourceCommit"] == cfg["origin"]["sourceCommit"]
            and previous["currentSourceBinding"]["sourceTree"] == cfg["origin"]["sourceTree"]
            and previous["currentSourceBinding"]["runID"] == cfg["origin"]["runID"]
            and previous["currentSourceBinding"]["runAttempt"] == cfg["origin"]["runAttempt"]
            and previous["origin"] == helper.ORIGIN and previous["originalOverallStatus"] == "FAIL"
            and previous["originalHostStatus"] == "EXECUTED_PASS"
            and previous["executedCurrentHostTests"] is False
            and previous["historicalEvidenceRewritten"] is False
            and previous["automaticTestFallback"] is False
            and previous["results"] == executed["results"],
            "Original Host execution and 5fa's explicit reuse scopes differ")
    for key, name, count in helper.LOGS:
        pin = helper.PINS["app-split-evidence/" + name]
        raw = checked(original_path("app-split-evidence/host191-original-46291525373/app-split-evidence/" + name), pin)
        require(reader.summary(raw.decode(), count) == executed["results"][key],
                "Original Host case order or counts differ")
    archive = ROOT / "build/runtime-host/RuntimeHostResources.zip"
    shipping = ROOT / "AI_HLY/RuntimeHostResources.zip"
    checked(archive, cfg["originalMemberPins"]["runtime-host/RuntimeHostResources.zip"])
    checked(shipping, cfg["originalMemberPins"]["runtime-host/RuntimeHostResources.zip"])
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    metadata = json.loads(checked(metadata_path, cfg["originalMemberPins"]["runtime-host/host-metadata.json"]))
    require(metadata["tests"] == metadata["jitlessArchiveSmoke"] == "passed"
            and metadata["hostTests"] == metadata["jitlessArchiveSmokeStatus"] == "REUSED_VERIFIED_PASS"
            and metadata["executedCurrentJitlessSmoke"] is False
            and metadata["hostExecutionOrigin"] == helper.ORIGIN
            and metadata["archiveSha256"] == previous["packedArchive"]["sha256"],
            "Original current Host metadata lost its honest execution origin")
    policy = helper.archive_policy()
    source = ROOT / reader.HOST
    fingerprint = policy.input_hash(source, json.dumps(actual_runtime["node"]))
    require(fingerprint == metadata["sourceInputsHash"] == previous["sourceInputsHash"],
            "Current full original Host/SDK fingerprint changed")
    errors = policy.validate_archive(archive, source, check_sources=True)
    require(not errors, "Original complete archive/source validator refused reuse: " + repr(errors))
    with zipfile.ZipFile(archive) as packed:
        manifest_bytes = packed.read("MiniAppSDK/miniapp-sdk.json")
        held = previous["repacking"]["sdkContractObservation"]["files"]["current"]
        require({"bytes": len(manifest_bytes), "sha256": hashlib.sha256(manifest_bytes).hexdigest()} ==
                {key: held[key] for key in ("bytes", "sha256")},
                "Current Host is not the whole original 5fa SDK object")
        manifest = json.loads(manifest_bytes)
        for name in value["generatedEffectiveInputs"]["preparedDocumentationPaths"]:
            expected = cfg["generatedSourceOutputs"][name]
            body = checked(ROOT / name, expected)
            require(body == packed.read("MiniAppSDK/" + name),
                    "Current documentation differs from genuine prepared Host bytes")
    inventory = json.loads((ROOT / "docs/miniapp-sdk/source-inventory.json").read_text())
    require(inventory["sourceCommit"] == cfg["origin"]["sourceCommit"],
            "Retained original audit must keep its genuine 5fa source attribution")
    return {"status": "REUSED_VERIFIED_PASS", "origin": previous["origin"],
            "preparationOrigin": cfg["origin"], "originalOverallStatus": "FAIL",
            "reuseReceipt": ref(original_path("app-split-evidence/host191-reuse.json")),
            "currentSourceCommit": current["sourceCommit"], "currentSourceTree": current["sourceTree"],
            "currentRunID": os.environ["GITHUB_RUN_ID"],
            "currentRunAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
            "currentSourceBinding": current, "runtime": actual_runtime,
            "sourceInputSHA256": current["inputSHA256"],
            "currentArchive": ref(archive), "sourceInputsHash": fingerprint,
            "counts": {key: item["counts"] for key, item in executed["results"].items()},
            "executedCurrentHostTests": False, "historicalEvidenceRewritten": False,
            "packedArchiveValidation": "EXECUTED_PASS", "packedJitless": "REUSED_VERIFIED_PASS",
            "sameSDKPolicy": "The exact 5fa archive and whole raw SDK object are unchanged; its original comparison/relocation proof is retained, never reapplied to invented paths."}


def host_refresh_policy(value):
    """Only the source-only direct48 child may replace its stale Host fingerprint."""
    cfg = value["preparationEvidenceReuse"]
    refresh = cfg["hostRefresh"]
    require(refresh["schema"] == "hanlin-original-host-sdk-refresh-v1"
            and refresh["source"] == {
                "commit": "48a0f040c6fa9c63c6c81946dee8586da55b3339",
                "tree": "61b2df3697b4445570d6b6a6b5222be0d71e257f",
                "parent": "19a2914573ae281f2cb41510abd78e4543d63734"}
            and refresh["originalFailure"]["runID"] == "46432367634"
            and refresh["originalFailure"]["runAttempt"] == "2"
            and refresh["originalFailure"]["jobID"] == 141926850489
            and refresh["originalFailure"]["status"] == "FAIL"
            and refresh["originalFailure"]["message"] ==
                "Hanlin native artifacts: Node Host support differs from pinned source: MiniApp SDK differs from current host source inputs\n"
            and refresh["counts"] == {"host": 191, "lifecycle": 7, "relocatedCLI": 1}
            and refresh["hostMaximumSeconds"] == 3600
            and refresh["regeneratedArchiveTargets"] == ["HanlinNodeHostSupport"]
            and refresh["nativeInputSHA256"] == value["nativeInputs"]
            and len(refresh["nativeInputSHA256"]) == 16,
            "Only the exact failed48 source and original fresh Host contract are admissible")
    expected = {
        "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh",
        "Scripts/Runtime/host_test_proof_sdk_mini.py",
        "Scripts/Runtime/runtime_host_archive.py",
        "Scripts/MiniApps/stage-sdk.mjs",
        "Scripts/Audit/audit-miniapp-sdk.mjs",
        "Scripts/Audit/audit_miniapp_reachability.py",
        "Scripts/SDK/native_artifacts.py",
    }
    require(set(refresh["originalProducers"]) == expected,
            "Every exact original SDK/Host/export validator source is required")
    for name, pin in refresh["originalProducers"].items():
        require(value["fixedSources"][name] == {key: pin[key] for key in ("bytes", "sha256")},
                "Original producer must also be a fixed physical input: " + name)
        raw = checked(ROOT / name, pin, 1024**2)
        require(hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() == pin["gitBlob"],
                "Original producer Git identity differs: " + name)
    return refresh


def join_host_refresh_preparation_source(current, historical, value, head):
    refresh = host_refresh_policy(value)
    previous = current["hostRefreshPredecessor"]
    require({key: previous[key] for key in ("commit", "tree", "parent")} == refresh["source"]
            and "hostRefreshPredecessor" not in previous,
            "The literal failed48 predecessor must remain a separate whole source object")
    join_shared_assistant_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"hostRefreshPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "The fresh Host route must be the explicit direct child of48")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A prior source lineage field changed: " + key)


def fresh_host_admission(value, cfg, current_source, *, write):
    """Admit actual original199 execution and SDK bytes; never rewrite old Host evidence."""
    refresh = host_refresh_policy(value)
    evidence = physical(Path(os.environ["SPLIT_EVIDENCE"]))
    reader = load_module(ROOT / "Scripts/Runtime/host_test_proof_sdk_mini.py",
                         "original_current_host191_refresh")
    command_path = evidence / "composition-restore-current-original-host191.command.json"
    command = json.loads(checked(command_path, ref(command_path)))
    require(command["argv"] == ["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"]
            and command["timeoutSeconds"] == 3600 and command["exitCode"] == 0
            and command["closed"] is True and command["signals"] == []
            and command["descendantClosure"]["closed"] is True
            and command["descendantClosure"]["failures"] == [],
            "The fresh original Host command needs actual direct and witnessed descendant closure")
    checked(evidence / "composition-restore-current-original-host191.log", command["original"])
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    metadata = json.loads(checked(metadata_path, ref(metadata_path, 1024**2), 1024**2))
    executed_path = evidence / "host-test-evidence.json"
    executed = json.loads(checked(executed_path, ref(executed_path, 4 * 1024**2), 4 * 1024**2))
    verification = reader.verify_metadata(metadata_path)
    binding = reader.current_binding()
    require(verification["status"] == "EXECUTED_PASS"
            and executed["status"] == metadata["hostTests"] == "EXECUTED_PASS"
            and executed["executedCurrentHostTests"] is True
            and executed["cohort"] == "sdk-mini-191-v1"
            and binding == executed["currentSourceBinding"]
            and binding["sourceCommit"] == current_source["commit"] == os.environ["GITHUB_SHA"]
            and binding["sourceTree"] == current_source["tree"]
            and binding["runID"] == os.environ["GITHUB_RUN_ID"]
            and binding["runAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
            and len(binding["sourceInputs"]) == 151,
            "Genuine current original Host151 input and199 test provenance is required")
    for name, count in refresh["counts"].items():
        require(executed["results"][name]["counts"]["tests"] == count,
                "An original fresh Host cohort count changed")
    archive = ROOT / "build/runtime-host/RuntimeHostResources.zip"
    shipping = ROOT / "AI_HLY/RuntimeHostResources.zip"
    archive_ref, shipping_ref = ref(archive), ref(shipping)
    require(archive_ref["sha256"] == shipping_ref["sha256"] == metadata["archiveSha256"]
            and archive_ref["bytes"] == shipping_ref["bytes"]
            and archive_ref["sha256"] != cfg["originalMemberPins"]["runtime-host/RuntimeHostResources.zip"]["sha256"],
            "Current generated shipping/build Host archives must join and differ from the stale original")
    policy = load_module(ROOT / "Scripts/Runtime/runtime_host_archive.py", "original_host_refresh_archive_policy")
    source = ROOT / reader.HOST
    actual_runtime = reader.runtime()
    require(actual_runtime == executed["runtime"], "Current Host runtime changed after its original tests")
    fingerprint = policy.input_hash(source, json.dumps(actual_runtime["node"]))
    require(fingerprint == metadata["sourceInputsHash"]
            and not policy.validate_archive(archive, source, check_sources=True),
            "Unchanged original current Host/source/archive validator refused the generated archive")
    with zipfile.ZipFile(archive) as packed:
        names = packed.namelist()
        require(len(names) == len(set(names)), "Current Host archive has duplicate members")
        body = packed.read("MiniAppSDK/miniapp-sdk.json")
        require(len(body) <= 16 * 1024**2, "Current whole SDK manifest exceeds its original bound")
        sdk = json.loads(body)
        previous_name = "app-split-evidence/host191-sdk-comparison/current.miniapp-sdk.original.json"
        old_sdk = original_json(previous_name, cfg)
        old_inputs = {row["path"]: row["sha256"] for row in old_sdk["sourceInputs"]}
        new_inputs = {row["path"]: row["sha256"] for row in sdk["sourceInputs"]}
        require(len(old_inputs) == len(old_sdk["sourceInputs"]) ==
                len(new_inputs) == len(sdk["sourceInputs"]) == 404 and set(old_inputs) == set(new_inputs),
                "The original complete404 SDK input membership must remain exact")
        encoded = json.dumps(sdk["sourceInputs"], ensure_ascii=False, separators=(",", ":")).encode()
        require(hashlib.sha256(encoded).hexdigest() == sdk["inputSHA256"],
                "The actual original stage-sdk fingerprint differs from its complete input list")
        documents = value["generatedEffectiveInputs"]["preparedDocumentationPaths"]
        require(len(documents) == len(set(documents)) == 4 and set(documents) == {
            "docs/miniapp-sdk/source-inventory.json", "docs/miniapp-sdk/MANIFEST_REFERENCE.md",
            "docs/miniapp-sdk/extension-reachability.json", "docs/miniapp-sdk/extension-reachability.md"},
            "Only the original four generated documentation outputs may change")
        generated = {}
        for name in documents:
            raw = checked(ROOT / name, ref(ROOT / name, 8 * 1024**2), 8 * 1024**2)
            require(raw == packed.read("MiniAppSDK/" + name)
                    and hashlib.sha256(raw).hexdigest() == new_inputs[name],
                    "Actual generated SDK documentation does not join the physical source: " + name)
            generated[name] = {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
                "gitBlob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest(),
                "mode": "100755" if (ROOT / name).stat().st_mode & 0o111 else "100644"}
            require(generated[name]["mode"] == cfg["generatedSourceOutputs"][name]["mode"],
                    "Original generated documentation mode changed")
        changes = {row["path"]: row for row in shared_assistant_correction(cfg)["rows"]}
        for name, delta in changes.items():
            require(old_inputs[name] == delta["before"]["sha256"]
                    and new_inputs[name] == delta["after"]["sha256"],
                    "SDK source inventory must contain only the exact whole validator relocation")
        for name in set(old_inputs) - set(documents) - set(changes):
            require(new_inputs[name] == old_inputs[name], "An unrelated SDK input changed: " + name)
        inventory = json.loads((ROOT / "docs/miniapp-sdk/source-inventory.json").read_text())
        require(inventory["sourceCommit"] == current_source["commit"],
                "Genuine audit output must retain its actual current source identity")
    held_sdk = evidence / "host-refresh/miniapp-sdk.original.json"
    if write:
        create(held_sdk, body)
    checked(held_sdk, {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()}, 16 * 1024**2)
    return {"status": "EXECUTED_PASS", "origin": {
        "repository": os.environ["GITHUB_REPOSITORY"], "sourceCommit": current_source["commit"],
        "sourceTree": current_source["tree"], "runID": os.environ["GITHUB_RUN_ID"],
        "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"]},
        "preparationOrigin": cfg["origin"], "historicalHostOrigin": {
            key: value["hostEvidenceReuse"][key] for key in
            ("runID", "runAttempt", "jobID", "sourceCommit", "sourceTree", "artifactID", "artifactSHA256")},
        "currentSourceCommit": current_source["commit"], "currentSourceBinding": binding,
        "runtime": actual_runtime, "counts": verification["counts"],
        "executedCurrentHostTests": True, "currentArchive": archive_ref,
        "sourceInputsHash": fingerprint, "packedArchiveValidation": "EXECUTED_PASS",
        "packedJitless": "EXECUTED_PASS", "originalCommand": ref(command_path),
        "originalLog": ref(evidence / "composition-restore-current-original-host191.log"),
        "originalEvidence": ref(executed_path, 4 * 1024**2),
        "originalMetadata": ref(metadata_path, 1024**2), "originalSDKManifest": ref(held_sdk, 16 * 1024**2),
        "originalSDKBefore": ref(original_path(previous_name), 16 * 1024**2),
        "sdkInputCount": 404, "changedSDKInputPaths": sorted(name for name in old_inputs if old_inputs[name] != new_inputs[name]),
        "preparedDocumentOutputs": generated, "historicalEvidenceRewritten": False,
        "nativeFrameworkCompilation": False, "currentAppABIOrDeviceAcceptance": "NOT_RUN"}


def completed_host_policy(value):
    """Bind the one failed441 run's successful original199 command, never its aggregate."""
    refresh = host_refresh_policy(value)
    selected = value["preparationEvidenceReuse"]["completedHostReuse"]
    require(selected["schema"] == "hanlin-original-host441-reuse-v1"
            and selected["origin"] == {
                "repository": "davidpovarsky/hanlin-ai", "runID": "46464161362", "runAttempt": "2",
                "jobID": 142022329360, "workflowID": 419196373,
                "sourceCommit": "441b0cb4ca01e4bbd4db477cb5ca9e68a514f868",
                "sourceTree": "07ef07fb106c7f17ecdccf4c70ba9c7dcc8c4c51",
                "parent": "48a0f040c6fa9c63c6c81946dee8586da55b3339",
                "overall": "FAIL", "host": "EXECUTED_PASS", "paired": "NOT_RUN"}
            and selected["artifact"]["id"] == 15402863731
            and selected["artifact"]["name"] == "app-split-46464161362"
            and selected["artifact"]["bytes"] == 234618057
            and selected["artifact"]["sha256"] ==
                "c3d74f42f5cd110ffb083b73b5656a8b47c36b6997c869c9eab398a784f6ce8d"
            and selected["hostArchive"] == {
                "bytes": 81951109,
                "sha256": "a443719925fc6089eb9b81b5d338d3d2cbb07e21b688032b41d7a1eb4a214cf7"}
            and selected["sourceInputCount"] == 151 and selected["sdkSourceInputCount"] == 404
            and selected["sourceInputSHA256"] ==
                "51929eda52d31bce18601044f8311e8247bc1e3623e67b19c8d9f7d2aed2fdbb"
            and selected["sdkInputSHA256"] ==
                "0e93d8c8de9a684e9d3e65abf471b48616ece3c1193369a8f40a616d78807363"
            and selected["counts"] == refresh["counts"] == {"host": 191, "lifecycle": 7, "relocatedCLI": 1}
            and selected["transport"] == {
                "apiGETs": 4, "maximumTokenFreeStorageRedirects": 1, "maximumHTTPRequests": 5,
                "ownerCalls": 1, "childCommands": 0, "seconds": 600,
                "metadataBytes": 1048576, "packedBytes": 268435456,
                "expandedBytes": 536870912, "memberBytes": 134217728,
                "retainedBytes": 134217728},
            "Only the exact closed441 Host originals and finite transport are admissible")
    names = {
        "app-split-evidence/composition-restore.receipt.json",
        "app-split-evidence/composition-restore-current-original-host191.command.json",
        "app-split-evidence/composition-restore-current-original-host191.log",
        "app-split-evidence/composition-restore-current-original-host191.descendants.jsonl",
        "app-split-evidence/composition-restore-original-host-refreshed-complete-native-export.command.json",
        "app-split-evidence/composition-restore-original-host-refreshed-complete-native-export.log",
        "app-split-evidence/host-test-evidence.json", "app-split-evidence/host-tests-current.log",
        "app-split-evidence/package-lifecycle.log", "app-split-evidence/miniapp-cli-relocation.log",
        "app-split-evidence/sdk-mini-composition-workflow-outcomes.json",
        "runtime-host/RuntimeHostResources.zip", "runtime-host/host-metadata.json",
        "runtime-host/runtime-host.sha256",
    }
    require(set(selected["originalMemberPins"]) == names
            and {key: selected["originalMemberPins"]["runtime-host/RuntimeHostResources.zip"][key]
                 for key in ("bytes", "sha256")} == selected["hostArchive"]
            and selected["artifact"]["inventory"]["members"] == 449
            and selected["artifact"]["inventory"]["uncompressedBytes"] == 272477227
            and set(selected["packedDocumentPins"]) ==
                set(value["generatedEffectiveInputs"]["preparedDocumentationPaths"]),
            "The complete origin and finite selected original roles changed")
    return selected


def join_completed_host_preparation_source(current, historical, value, head):
    selected = completed_host_policy(value)
    previous = current["completedHostPredecessor"]
    require({key: previous[key] for key in ("commit", "tree", "parent")} == {
                "commit": selected["origin"]["sourceCommit"],
                "tree": selected["origin"]["sourceTree"], "parent": selected["origin"]["parent"]}
            and "completedHostPredecessor" not in previous,
            "The actual failed441 source must remain a distinct complete predecessor")
    join_host_refresh_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"completedHostPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "Completed Host adoption requires the exact direct441 child")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "An original source lineage field changed: " + key)


def inventory_order_policy(value):
    """Bind one direct56f correction without rewriting the original441 custody."""
    selected = value["preparationEvidenceReuse"]["inventoryOrderCorrection"]
    require(selected["schema"] == "hanlin-host441-canonical-inventory-order-v1"
            and selected["source"] == {
                "commit": "56f06088a05dae88bc1a4dbc9fb691cde267cf51",
                "tree": "63cdd8caa05a82425e4f3088986a7cce04c2d5e5",
                "parent": "441b0cb4ca01e4bbd4db477cb5ca9e68a514f868"}
            and set(selected["allowedChangedPaths"]) == {
                ".github/workflows/validate-app-split.yml",
                "Scripts/ProductSplit/sdk_mini_composition.py",
                "Scripts/ProductSplit/sdk_mini_composition_inputs.json",
                "Scripts/Runtime/current_preparation_reuse.py"}
            and len(selected["allowedChangedPaths"]) == 4
            and selected["previousHelper"] == {
                "bytes": 127872,
                "sha256": "569671d4863852712cbf8ad95a304d95510d105b36cf0b8557d3210c1f958033"}
            and selected["originalInventorySHA256"] ==
                value["preparationEvidenceReuse"]["completedHostReuse"]["artifact"]["inventory"]["sha256"] ==
                "4960f1d6828c2768de7e1d1b78ab4f8b57f9e4a210df5c608d733824e3e2f5c4"
            and selected["originalArchiveSHA256"] ==
                value["preparationEvidenceReuse"]["completedHostReuse"]["artifact"]["sha256"] ==
                "c3d74f42f5cd110ffb083b73b5656a8b47c36b6997c869c9eab398a784f6ce8d"
            and value["limits"]["maximumRestorationOwnedCommands"] == 62
            and value["limits"]["totalDirectOwnerRunCalls"] == 74
            and selected["originalPerOwnerCap"] == 80
            and selected["restorationMaximum"] == 62
            and selected["lifetimeReuseMaximum"] == 7
            and selected["pairedMaximum"] == 5
            and selected["exactAncestryOperands"] == 40
            and selected["checkoutFetchDepth"] == 19,
            "Only the exact direct56f lexical-order correction and unchanged441 pins are allowed")
    return selected


def join_inventory_order_preparation_source(current, historical, value, head):
    selected = inventory_order_policy(value)
    previous = current["inventoryOrderPredecessor"]
    require({key: previous[key] for key in ("commit", "tree", "parent")} == selected["source"]
            and "inventoryOrderPredecessor" not in previous,
            "The original56f source must remain a distinct complete predecessor")
    join_completed_host_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"inventoryOrderPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "Canonical custody ordering requires the explicit direct56f child")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "An original source lineage field changed: " + key)


def completed_host_root():
    evidence = physical(Path(os.environ["SPLIT_EVIDENCE"]))
    require(evidence == ROOT / "build/app-split-evidence", "Fixed current evidence root required")
    return physical(evidence / "host441-original-46464161362-2")


def completed_host_original(name, selected):
    require(name in selected["originalMemberPins"], "Undeclared completed Host original")
    return physical(completed_host_root() / "originals" / name)


def restore_completed_host_originals():
    """Four explicit API GETs, one optional token-free storage hop; no child or test."""
    import urllib.error
    import urllib.parse
    import urllib.request

    value, cfg = configuration()
    selected = completed_host_policy(value)
    origin, pin, bounds = selected["origin"], selected["artifact"], selected["transport"]
    require(os.environ.get("GITHUB_REPOSITORY") == origin["repository"],
            "Only the existing same-repository workflow credential may read the original")
    token = os.environ.get("GH_TOKEN")
    require(isinstance(token, str) and token and "\n" not in token and "\r" not in token,
            "The normal same-repository workflow token is absent")
    require(shutil.disk_usage(ROOT).free >= 1024**3 + bounds["packedBytes"] + bounds["retainedBytes"],
            "Original live floor plus the complete bounded transport retention must fit before custody")
    root = completed_host_root()
    require(not root.exists(), "Completed Host original custody must be fresh")
    root.mkdir(mode=0o700)
    private = physical(Path(os.environ["RUNNER_TEMP"]).resolve() /
        ("hanlin-preparation-adoption-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"]))
    require(private.is_dir() and private.stat().st_uid == os.geteuid()
            and private.stat().st_dev == ROOT.stat().st_dev, "The original owned preparation root is absent")
    archive_path = physical(private / "completed-host441.original.zip")
    require(not archive_path.exists(), "Completed Host artifact must not be downloaded twice")
    started = time.monotonic()
    deadline = started + bounds["seconds"]
    requests, api_gets, redirects = [], 0, 0
    result = {"schema": "hanlin-host441-original-transport-v1", "status": "RUNNING",
        "origin": origin, "httpRequests": requests, "apiGETs": 0, "storageRedirects": 0,
        "childCommands": 0, "testsExecuted": 0, "failure": None}

    def current():
        live()
        require(time.monotonic() < deadline, "Completed Host transport deadline expired")

    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, request, response, code, message, headers, location):
            return None

    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())

    def request(url, *, api, role):
        nonlocal api_gets
        current()
        parsed = urllib.parse.urlsplit(url)
        require(parsed.scheme == "https" and parsed.port in (None, 443)
                and parsed.username is None and parsed.password is None and not parsed.fragment,
                "Original transport endpoint identity differs")
        if api:
            require(parsed.hostname == "api.github.com"
                    and parsed.path.startswith("/repos/" + origin["repository"] + "/actions/"),
                    "Only the exact same-repository Actions endpoint is allowed")
            api_gets += 1
            require(api_gets <= 4, "Original API request budget exceeded")
        else:
            require(parsed.hostname is not None
                    and (re.fullmatch(r"[a-z0-9-]+\.blob\.core\.windows\.net", parsed.hostname)
                         or parsed.hostname == "results-receiver.actions.githubusercontent.com"),
                    "Unexpected Actions artifact storage host")
        require(len(requests) < bounds["maximumHTTPRequests"], "Transport HTTP request bound exceeded")
        headers = {"User-Agent": "hanlin-original-host441-custody", "Accept": "application/vnd.github+json"}
        if api:
            headers["Authorization"] = "Bearer " + token
            headers["X-GitHub-Api-Version"] = "2022-11-28"
        else:
            headers["Accept"] = "application/octet-stream"
        observation = {"role": role, "method": "GET", "host": parsed.hostname,
            "apiPath": parsed.path + ("?" + parsed.query if parsed.query else "") if api else None,
            "authorizationSent": api, "status": None}
        requests.append(observation)
        try:
            response = opener.open(urllib.request.Request(url, headers=headers, method="GET"),
                                   timeout=max(0.1, min(60, deadline - time.monotonic())))
        except urllib.error.HTTPError as error:
            response = error
        except Exception as error:
            observation["errorType"] = type(error).__name__
            raise ValueError("Original transport request failed; see bounded status record") from None
        observation["status"] = response.status
        return response, observation

    def retain_response(response, observation, destination, maximum, expected=None):
        current()
        require(response.status == 200, "Original transport response is not HTTP200")
        length = response.headers.get("Content-Length")
        if length is not None:
            require(length.isdecimal() and int(length) <= maximum
                    and (expected is None or int(length) == expected["bytes"]),
                    "Original response length differs")
        require(not destination.exists(), "Create-only original response already exists")
        count, digest = 0, hashlib.sha256()
        with destination.open("xb") as output:
            os.fchmod(output.fileno(), 0o600)
            while True:
                current()
                block = response.read(min(1024**2, maximum - count + 1))
                if not block:
                    break
                count += len(block)
                require(count <= maximum, "Original response body exceeds its bound")
                output.write(block)
                digest.update(block)
            output.flush()
            os.fsync(output.fileno())
        reference = {"bytes": count, "sha256": digest.hexdigest()}
        require((length is None or count == int(length))
                and (expected is None or reference == expected), "Whole original response differs")
        observation["original"] = ref(destination, maximum)
        return observation["original"]

    try:
        base = "https://api.github.com/repos/" + origin["repository"] + "/actions/"
        roles = (("run", "runs/" + origin["runID"]),
                 ("jobs", "runs/" + origin["runID"] + "/attempts/2/jobs?per_page=100"),
                 ("artifact", "artifacts/" + str(pin["id"])))
        originals = {}
        for role, suffix in roles:
            response, observation = request(base + suffix, api=True, role=role)
            with response:
                originals[role] = retain_response(response, observation, root / (role + ".original.json"),
                                                   bounds["metadataBytes"])
        run, jobs, artifact = [json.loads(checked(originals[name]["path"], originals[name], bounds["metadataBytes"]))
                               for name in ("run", "jobs", "artifact")]
        picked = [row for row in jobs["jobs"] if row["id"] == origin["jobID"]]
        require(run["id"] == int(origin["runID"]) and run["run_attempt"] == 2
                and run["workflow_id"] == origin["workflowID"] and run["head_sha"] == origin["sourceCommit"]
                and run["head_repository"]["full_name"] == origin["repository"]
                and run["status"] == "completed" and run["conclusion"] == "failure"
                and jobs["total_count"] == len(jobs["jobs"]) and len(picked) == 1
                and picked[0]["run_id"] == int(origin["runID"]) and picked[0]["run_attempt"] == 2
                and picked[0]["head_sha"] == origin["sourceCommit"] and picked[0]["runner_id"] > 0
                and picked[0]["status"] == "completed" and picked[0]["conclusion"] == "failure",
                "Literal failed441 attempt2/job must remain the successful Host origin")
        require(artifact["id"] == pin["id"] and artifact["name"] == pin["name"]
                and artifact["size_in_bytes"] == pin["bytes"] and artifact["expired"] is False
                and artifact["digest"] == "sha256:" + pin["sha256"]
                and artifact["workflow_run"]["id"] == int(origin["runID"])
                and artifact["workflow_run"]["head_sha"] == origin["sourceCommit"],
                "Exact original441 artifact identity differs")
        response, observation = request(base + "artifacts/" + str(pin["id"]) + "/zip", api=True, role="zip")
        if response.status == 302:
            with response:
                location = response.headers.get("Location")
                require(isinstance(location, str) and location, "Original artifact redirect is absent")
            redirects += 1
            require(redirects <= bounds["maximumTokenFreeStorageRedirects"], "Artifact redirect bound exceeded")
            response, observation = request(location, api=False, role="zip-storage")
        with response:
            archive_ref = retain_response(response, observation, archive_path, bounds["packedBytes"],
                {key: pin[key] for key in ("bytes", "sha256")})
        before = stable(archive_path.stat())
        inventory, retained, expanded, retained_bytes, seen, folded = [], [], 0, 0, set(), set()
        with zipfile.ZipFile(archive_path) as archive:
            infos = archive.infolist()
            require(len(infos) == 449, "Original441 complete ZIP membership differs")
            # The pinned original inventory uses lexical paths, not ZIP directory order.
            for item in sorted(infos, key=lambda entry: entry.filename):
                current()
                name, mode = item.filename, item.external_attr >> 16
                path = PurePosixPath(name)
                require(name and not path.is_absolute() and "\\" not in name
                        and str(path) == name.rstrip("/")
                        and all(part not in ("", ".", "..") for part in name.rstrip("/").split("/"))
                        and name not in seen and name.casefold() not in folded and not item.flag_bits & 1
                        and stat.S_IFMT(mode) in (0, stat.S_IFREG, stat.S_IFDIR)
                        and 0 <= item.file_size <= bounds["memberBytes"]
                        and (not item.is_dir() or item.file_size == 0), "Original441 ZIP member refused")
                seen.add(name); folded.add(name.casefold()); expanded += item.file_size
                require(expanded <= bounds["expandedBytes"], "Original441 expanded byte limit exceeded")
                digest, count = hashlib.sha256(), 0
                destination = None
                if name in selected["originalMemberPins"]:
                    destination = completed_host_original(name, selected)
                    destination.parent.mkdir(parents=True, exist_ok=True)
                    require(not destination.exists(), "Original441 selected member already exists")
                output = destination.open("xb") if destination is not None else None
                try:
                    if output is not None:
                        os.fchmod(output.fileno(), 0o644)
                    with archive.open(item) as member:
                        while True:
                            current()
                            block = member.read(1024**2)
                            if not block:
                                break
                            count += len(block)
                            require(count <= item.file_size, "Original441 member grew")
                            digest.update(block)
                            if output is not None:
                                retained_bytes += len(block)
                                require(retained_bytes <= bounds["retainedBytes"], "Original441 retention limit exceeded")
                                output.write(block)
                    require(count == item.file_size, "Original441 member is truncated")
                    if output is not None:
                        output.flush(); os.fsync(output.fileno())
                finally:
                    if output is not None:
                        output.close()
                row = {"path": name, "bytes": count, "compressedBytes": item.compress_size,
                    "sha256": digest.hexdigest(), "crc32": item.CRC, "compression": item.compress_type,
                    "headerOffset": item.header_offset, "externalAttr": item.external_attr,
                    "directory": item.is_dir(), "wholeCRCAndSHARead": True}
                inventory.append(row)
                if destination is not None:
                    expected = selected["originalMemberPins"][name]
                    require({key: row[key] for key in ("bytes", "sha256")} ==
                            {key: expected[key] for key in ("bytes", "sha256")}, "Original441 selected body differs")
                    retained.append({"member": name, "original": ref(destination)})
        require(stable(archive_path.stat()) == before and expanded == 272477227
                and hashlib.sha256(json.dumps(inventory, sort_keys=True, separators=(",", ":")).encode()).hexdigest() ==
                    pin["inventory"]["sha256"]
                and {row["member"] for row in retained} == set(selected["originalMemberPins"])
                and api_gets == 4 and len(requests) == api_gets + redirects,
                "Complete original441 custody or explicit request accounting differs")
        result.update(status="PASS_COMPLETE_ORIGINAL441_CUSTODY", originalArchive=archive_ref,
            metadata=originals, members=inventory, retained=retained,
            expandedBytes=expanded, retainedBytes=retained_bytes)
    except BaseException as error:
        result["status"] = "FAIL"
        result["failure"] = {"type": type(error).__name__, "message": str(error)}
        raise
    finally:
        result.update(apiGETs=api_gets, storageRedirects=redirects,
                      elapsedSeconds=time.monotonic() - started)
        receipt = dump(root / "transport.receipt.json", result)
        print(json.dumps({"status": result["status"], "receipt": receipt}, sort_keys=True), flush=True)


def completed_host_admission(value, cfg, current_source, *, write):
    """Join genuine original199 execution to current151/404 bytes and unchanged runtime."""
    selected = completed_host_policy(value)
    origin = selected["origin"]
    root = completed_host_root()
    custody = json.loads(checked(root / "transport.receipt.json", ref(root / "transport.receipt.json")))
    require(custody["status"] == "PASS_COMPLETE_ORIGINAL441_CUSTODY" and custody["origin"] == origin
            and custody["apiGETs"] == 4 and custody["storageRedirects"] in (0, 1)
            and len(custody["httpRequests"]) == 4 + custody["storageRedirects"]
            and custody["childCommands"] == custody["testsExecuted"] == 0,
            "Completed Host original transport is not closed successful custody")
    for name, pin in selected["originalMemberPins"].items():
        checked(completed_host_original(name, selected), pin)

    def held(name):
        return completed_host_original("app-split-evidence/" + name, selected)

    receipt = json.loads(held("composition-restore.receipt.json").read_bytes())
    commands = receipt["commands"]
    require(receipt["status"] == "FAIL" and receipt["phase"] == "restore"
            and len(commands) == receipt["directOwnerCalls"] == receipt["totalDirectOwnerCalls"] == 42
            and receipt["maximumDirectOwnerCalls"] == 60 and receipt["originalPerOwnerCallCap"] == 80
            and receipt["allKnownGroupsClosed"] is True and receipt["witnessedDescendantsClosed"] is True
            and receipt["unobservedDescendantClosureClaimed"] is False
            and all(row["closed"] is True and row["signals"] == [] for row in commands)
            and all(row["exitCode"] == 0 for row in commands[:-1]) and commands[-1]["exitCode"] == 1,
            "Literal failed441 aggregate and all42 original closed commands must remain exact")
    command = json.loads(held("composition-restore-current-original-host191.command.json").read_bytes())
    failure = json.loads(held("composition-restore-original-host-refreshed-complete-native-export.command.json").read_bytes())
    require(commands[-2] == command and commands[-1] == failure
            and command["argv"] == ["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"]
            and command["timeoutSeconds"] == 3600 and command["exitCode"] == 0
            and command["closed"] is True and command["signals"] == []
            and command["descendantClosure"]["closed"] is True
            and command["descendantClosure"]["failures"] == []
            and command["descendantClosure"]["traceDescriptorClosed"] is True,
            "Genuine original Host199 command or witnessed closure differs")
    accounting = command["descendantClosure"]["processRecordAccounting"]
    require(accounting == {"closedPIDsReprobedForAccounting": False, "closedRecordsEvicted": False,
                "cumulativeLimit": 2048, "retainedOwned": 102, "retainedProvisional": 0,
                "retainedTotal": 102, "unclosedLimit": 512, "unclosedOwned": 0,
                "unclosedTotal": 0, "unresolvedProvisional": 0}
            and command["descendantClosure"]["unadmittedObservations"] == []
            and all(row["closed"] is True and row["signals"] == []
                    for row in command["descendantClosure"]["processes"]),
            "Original Host process accounting and positive closure changed")
    checked(held("composition-restore-current-original-host191.log"), command["original"])
    checked(held("composition-restore-original-host-refreshed-complete-native-export.log"), failure["original"])
    require(held("composition-restore-original-host-refreshed-complete-native-export.log").read_bytes() ==
                b"Hanlin native artifacts: NativeScript launcher has not received Hanlin's original wrapper\n",
            "The actual original exporter refusal must remain literal")
    reader = load_module(ROOT / "Scripts/Runtime/host_test_proof_sdk_mini.py", "original_completed_host441_reader")
    executed = json.loads(held("host-test-evidence.json").read_bytes())
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    metadata = json.loads(checked(metadata_path, selected["originalMemberPins"]["runtime-host/host-metadata.json"]))
    original_binding = executed["currentSourceBinding"]
    current = reader.current_binding()
    require(executed["schemaVersion"] == 2 and executed["status"] == metadata["hostTests"] == "EXECUTED_PASS"
            and executed["cohort"] == "sdk-mini-191-v1" and executed["executedCurrentHostTests"] is True
            and reader.validators() == executed["validatorSources"]
            and {key: original_binding[key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")} ==
                {key: origin[key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")}
            and current["sourceCommit"] == current_source["commit"] == os.environ["GITHUB_SHA"]
            and current["sourceTree"] == current_source["tree"]
            and current["sourceInputs"] == original_binding["sourceInputs"]
            and current["inputSHA256"] == original_binding["inputSHA256"] == selected["sourceInputSHA256"]
            and len(current["sourceInputs"]) == 151,
            "All151 original source/test/fixture/lock/validator inputs must match the current materialized Git source")
    actual_runtime = reader.runtime()
    require(actual_runtime == executed["runtime"], "Current Host runtime differs from the genuine441 execution")
    for key, name, count in (("host", "host-tests-current.log", 191),
                             ("lifecycle", "package-lifecycle.log", 7),
                             ("relocatedCLI", "miniapp-cli-relocation.log", 1)):
        raw = checked(held(name), executed["currentLogs"][name])
        require(reader.summary(raw.decode(), count) == executed["results"][key],
                "Original Host case names/order/counts changed")
    require(metadata["tests"] == metadata["jitlessArchiveSmoke"] == "passed"
            and metadata["hostTestEvidence"] == {
                "path": "build/app-split-evidence/host-test-evidence.json",
                **{key: selected["originalMemberPins"]["app-split-evidence/host-test-evidence.json"][key]
                   for key in ("bytes", "sha256")}}, "Literal original Host metadata pointer changed")
    archive, shipping = ROOT / "build/runtime-host/RuntimeHostResources.zip", ROOT / "AI_HLY/RuntimeHostResources.zip"
    checked(archive, selected["hostArchive"]); checked(shipping, selected["hostArchive"])
    require(metadata["archiveSha256"] == selected["hostArchive"]["sha256"], "Original packed archive identity differs")
    policy = load_module(ROOT / "Scripts/Runtime/runtime_host_archive.py", "original_completed_host441_archive")
    fingerprint = policy.input_hash(ROOT / reader.HOST, json.dumps(actual_runtime["node"]))
    require(fingerprint == metadata["sourceInputsHash"]
            and not policy.validate_archive(archive, ROOT / reader.HOST, check_sources=True),
            "The unchanged original Host/archive/current404 source validator refused reuse")
    generated = {}
    with zipfile.ZipFile(archive) as packed:
        require(len(packed.namelist()) == len(set(packed.namelist())) == 28821,
                "Original packed Host member inventory differs")
        body = packed.read("MiniAppSDK/miniapp-sdk.json")
        require({"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()} == selected["sdkManifest"],
                "The whole original SDK manifest changed")
        sdk = json.loads(body)
        rows = {row["path"]: row["sha256"] for row in sdk["sourceInputs"]}
        require(len(rows) == len(sdk["sourceInputs"]) == 404
                and hashlib.sha256(json.dumps(sdk["sourceInputs"], ensure_ascii=False,
                    separators=(",", ":")).encode()).hexdigest() == sdk["inputSHA256"] == selected["sdkInputSHA256"],
                "Complete original404 SDK source inventory changed")
        for name, checksum in rows.items():
            require(whole(ROOT / name, 8 * 1024**2)["sha256"] == checksum,
                    "Current physical SDK fingerprint input differs: " + name)
        for name, pin in selected["packedDocumentPins"].items():
            raw = checked(ROOT / name, pin, 8 * 1024**2)
            require(raw == packed.read("MiniAppSDK/" + name)
                    and hashlib.sha256(raw).hexdigest() == rows[name]
                    and ("100755" if (ROOT / name).stat().st_mode & 0o111 else "100644") == pin["mode"],
                    "Whole original generated document or mode changed")
            generated[name] = {key: pin[key] for key in IDENTITY_KEYS}
    inventory = json.loads((ROOT / "docs/miniapp-sdk/source-inventory.json").read_bytes())
    require(inventory["sourceCommit"] == origin["sourceCommit"],
            "Reused generated documentation must keep its genuine441 source attribution")
    sdk_path = root / "miniapp-sdk.original.json"
    if write:
        create(sdk_path, body)
    checked(sdk_path, selected["sdkManifest"], 16 * 1024**2)
    return {"status": "REUSED_VERIFIED_COMPLETED_HOST441_PASS", "origin": origin,
        "preparationOrigin": cfg["origin"], "originalOverallStatus": "FAIL",
        "originalHostStatus": "EXECUTED_PASS", "currentSourceCommit": current["sourceCommit"],
        "currentSourceTree": current["sourceTree"], "currentRunID": os.environ["GITHUB_RUN_ID"],
        "currentRunAttempt": os.environ["GITHUB_RUN_ATTEMPT"], "currentSourceBinding": current,
        "originalSourceBinding": original_binding, "runtime": actual_runtime,
        "counts": {key: row["counts"] for key, row in executed["results"].items()},
        "executedCurrentHostTests": False, "sourceInputSHA256": current["inputSHA256"],
        "currentArchive": ref(archive), "sourceInputsHash": fingerprint,
        "packedArchiveValidation": "EXECUTED_PASS", "packedJitless": "REUSED_VERIFIED_PASS",
        "originalCommand": ref(held("composition-restore-current-original-host191.command.json")),
        "originalLog": ref(held("composition-restore-current-original-host191.log")),
        "originalEvidence": ref(held("host-test-evidence.json")), "originalMetadata": ref(metadata_path),
        "originalSDKManifest": ref(sdk_path, 16 * 1024**2), "sdkInputCount": 404,
        "sdkInputSHA256": selected["sdkInputSHA256"], "preparedDocumentOutputs": generated,
        "originalFailedPreparation": ref(held("composition-restore.receipt.json")),
        "originalFailureLog": ref(held("composition-restore-original-host-refreshed-complete-native-export.log")),
        "originalCustody": ref(root / "transport.receipt.json"),
        "historicalEvidenceRewritten": False, "automaticTestFallback": False,
        "nativeFrameworkCompilation": False, "currentAppABIOrDeviceAcceptance": "NOT_RUN"}


def verify(*, write):
    value, cfg = configuration()
    initial, prepared, old_host, foreground, publication = verify_originals(value, cfg)
    evidence = physical(Path(os.environ["SPLIT_EVIDENCE"]))
    context_path = evidence / "composition-preparation-reuse-context.json"
    context = json.loads(context_path.read_text())
    require(context["schemaVersion"] == 1 and context["startedUnix"] ==
            float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"]),
            "Current adoption context is from another owner clock")
    join_companion_preparation_source(context["source"], prepared["prepared"]["source"], value, os.environ["GITHUB_SHA"])
    lineage = lineage_regression_admission(value, write=False)
    require(context["lineageRegression"] == lineage,
            "The accepted lineage method's current source/runtime admission changed")
    four = four_regression_admission(value, write=False)
    require(context["fourRegressionReuse"] == four,
            "The four original method passes changed their current source/runtime admission")
    current_after = json.loads(checked(Path(context["sourceAfter"]["path"]), context["sourceAfter"]))
    previous_after = original_json("app-split-evidence/composition-after-whole-source.json", cfg)
    refreshed = "hostRefresh" in cfg
    completed = "completedHostReuse" in cfg
    host = (completed_host_admission(value, cfg, context["source"], write=write) if completed else
            fresh_host_admission(value, cfg, context["source"], write=write) if refreshed
            else host_admission(value, cfg, context["source"]))
    generated_documents = host["preparedDocumentOutputs"] if refreshed else None
    if refreshed:
        require(context["currentPreparedDocuments"] == generated_documents,
                "Current census documents differ from the actual generated packed SDK")
    census = compare_census(current_after, previous_after, cfg, generated_documents=generated_documents)
    outputs = {**cfg["generatedSourceOutputs"], **(generated_documents or {})}
    for name, pin in outputs.items():
        checked(ROOT / name, pin)
        require(("100755" if (ROOT / name).stat().st_mode & 0o111 else "100644") == pin["mode"],
                "Restored generated source mode differs")
    checked(Path(context["swiftVersion"]["path"]), context["swiftVersion"])
    proof = {"schemaVersion": 1, "status": ("VERIFIED_COMPLETED_HOST441_AND_NATIVE_REUSE" if completed else
                       "VERIFIED_CURRENT_HOST_REFRESH_AND_NATIVE_REUSE" if refreshed else STATUS), "origin": cfg["origin"],
             "currentSource": context["source"], "currentRunID": os.environ["GITHUB_RUN_ID"],
             "currentRunAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
             "sourceCensus": census, "host": host,
             "foreground": foreground_admission(foreground, cfg, Path(context["swiftVersion"]["path"]),
                                                   context["systemCompilerObservation"]),
             "lineageRegression": lineage, "fourRegressionReuse": four,
             "originalPreparation": ref(original_path("app-split-evidence/composition-prepare.receipt.json")),
             "originalLifetimeFailure": ref(original_path("app-split-evidence/composition-lifetime.receipt.json")),
             "originalPackageGeneration": ref(original_path("app-split-evidence/composition-current-package-generation.json")),
             "originalNativePublication": ref(original_path("app-split-evidence/composition-current-native-publication.json")),
             "originalScopeQualification": cfg["qualification"],
             "currentContext": ref(context_path), "automaticTestFallback": False,
             "completedAcceptanceReplayed": refreshed and not completed, "currentAppOrDeviceAcceptance": "NOT_RUN"}
    if completed:
        proof["completedHostOrigin"] = cfg["completedHostReuse"]["origin"]
        proof["currentHostSDKInputsChangedFrom441"] = False
    if refreshed:
        proof["currentHostSDKInputsChanged"] = True
        proof["unrelatedAcceptedSuitesReplayed"] = False
        proof["currentHostRefresh"] = context["currentHostRefresh"]
    path = evidence / "composition-preparation-reuse-admission.json"
    if write:
        dump(path, proof)
    else:
        held = json.loads(checked(path, ref(path)))
        require(held == proof, "Current whole preparation adoption proof changed")
    return proof



def paired_export_origin(binding_path):
    """Authenticate actual paired build originals without a standalone-receipt adapter."""
    value, cfg = configuration()
    evidence = physical(ROOT / "build/app-split-evidence")
    expected_binding = evidence / "composition-companion-export-binding.json"
    require(physical(binding_path) == expected_binding, "Unexpected paired export binding path")
    binding_ref = ref(expected_binding, 4 * 1024**2)
    binding = json.loads(checked(expected_binding, binding_ref, 4 * 1024**2))
    source = binding["source"]
    require(binding["schemaVersion"] == 1 and binding["originKind"] == "paired-product"
            and binding["runID"] == os.environ["GITHUB_RUN_ID"]
            and binding["runAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
            and source["commit"] == os.environ["GITHUB_SHA"]
            and source["parent"] == (cfg["completedHostReuse"]["origin"]["sourceCommit"] if "completedHostReuse" in cfg else
                                      cfg["hostRefresh"]["source"]["commit"] if "hostRefresh" in cfg
                                      else cfg["sharedAssistantSourceCorrection"]["source"]["commit"])
            and source["failedLifetimeTree"] == cfg["origin"]["sourceTree"]
            and source["sourceBaseCommit"] == value["sourceBaseCommit"]
            and source["sourceBaseTree"] == value["sourceBaseTree"],
            "Actual paired export source/run lineage differs")
    join_companion_preparation_source(source, cfg["source"], value, os.environ["GITHUB_SHA"])
    snapshots = []
    for key, name in (("sourceBefore", "composition-before-paired-whole-source.json"),
                      ("sourceAfter", "composition-after-paired-whole-source.json")):
        pin = binding[key]
        require(physical(pin["path"]) == evidence / name, "Unexpected paired source snapshot")
        snapshot = json.loads(checked(pin["path"], pin, 4 * 1024**2))
        require(snapshot["head"] == source["commit"]
                and snapshot["sourceBaseCommit"] == source["sourceBaseCommit"]
                and snapshot["sourceBaseTree"] == source["sourceBaseTree"]
                and snapshot["count"] == len(snapshot["rows"])
                and snapshot["resolvedXcodeLock"] == binding["resolvedLock"],
                "Paired source snapshot identity differs")
        snapshots.append(snapshot)
    before, after = snapshots
    require(set(before["rows"]) == set(after["rows"])
            and before["generatedOverrides"] == after["generatedOverrides"]
            and before["generatedInputIdentities"] == after["generatedInputIdentities"],
            "Compiled source membership or generated-source provenance changed")
    for name, row in before["rows"].items():
        require({key: row[key] for key in IDENTITY_KEYS} ==
                {key: after["rows"][name][key] for key in IDENTITY_KEYS},
                "A compiled source input changed during paired execution: " + name)
    sdk_paths = sorted(row["path"] for row in value["sharedSourceRows"])
    require(len(sdk_paths) == len(set(sdk_paths)) == 1025, "Complete SDK input set is required")
    original = value["companionExport"]["consumerSDKOriginal"]
    raw = original["body"].encode("utf-8")
    require(len(raw) == original["bytes"] == 181326
            and hashlib.sha256(raw).hexdigest() == original["sha256"] ==
                "8bfa9f1bb98b3611a7f3ea74568e216c9e6a6c6c22c7fb53e54d6fdbdb82f42b"
            and hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() ==
                original["gitBlob"] == "39a3f7a0cd314a45e3e85d617052da751cee4d3d",
            "Whole original actually imported SDK record differs")
    imported = json.loads(raw)
    require(imported["revision"] == "2aeabcff4035ae1c2b2171a884e977faea7005c5"
            and imported["files"] == 1025
            and imported["markerSHA256"] ==
                "e37fdae17371773f0238f4e4bcd6975ad49b9e8410c5c265a07674cd2dc9bb90"
            and sorted(imported["fileSHA256"]) == sdk_paths,
            "Complete imported SDK membership or original marker differs")
    repository_join = fixture_source_selection(value)
    fixture = {**cfg["fixtureStartupCorrection"]["fixture"],
               "after": cfg["fixtureFamilyCorrection"]["fixture"]["after"]}
    require(imported["fileSHA256"][fixture["path"]] == fixture["before"]["sha256"],
            "The actual imported SDK test is not the preserved whole beforeimage")
    sdk_rows = {name: {key: before["rows"][name][key] for key in IDENTITY_KEYS}
                for name in sdk_paths}
    differences = [name for name in sdk_paths
                   if sdk_rows[name]["sha256"] != imported["fileSHA256"][name]]
    platform_lock = "Packages/HanlinPlatform/Package.resolved"
    require(fixture["path"] in differences
            and set(differences).issubset({platform_lock, fixture["path"]})
            and sdk_rows[fixture["path"]] == {**fixture["after"], "mode": fixture["mode"]},
            "Compiled SDK inputs differ beyond the exact test and genuine focused lock")
    focused_path = evidence / "composition-lifetime.receipt.json"
    focused_ref = ref(focused_path, 4 * 1024**2)
    focused = json.loads(checked(focused_path, focused_ref, 4 * 1024**2))
    require(focused["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"
            and focused["lifetime"]["status"] == focused["status"]
            and focused["lifetime"]["origin"] == value["unmodifiedFiveReuse"]["origin"]
            and focused["lifetime"]["testsExecutedHere"] == 0
            and focused["lifetime"]["focusedResolverExecutedHere"] is False
            and focused["allKnownGroupsClosed"] is True
            and focused["lifetime"]["source"] == source,
            "Current admission of the actual unmodified focused result is missing")
    lock_pin = focused["lifetime"]["packageLockAfter"]
    require(sdk_rows[platform_lock]["sha256"] == lock_pin["sha256"]
            and sdk_rows[platform_lock]["bytes"] == lock_pin["bytes"],
            "Compiled Platform lock does not match the genuine focused resolver")
    lock = json.loads(checked(lock_pin["path"], lock_pin, 1024**2))
    require(len(lock["pins"]) == len(value["lifetimePackage"]["resolvedPins"]) == 6
            and {row["identity"]: row for row in lock["pins"]} ==
                {row["identity"]: row for row in value["lifetimePackage"]["resolvedPins"]},
            "Compiled SDK dependency closure changed")
    for name, row in sdk_rows.items():
        require(whole(ROOT / name, 8 * 1024**2) ==
                {key: row[key] for key in ("bytes", "sha256")},
                "A compiled SDK input changed before export: " + name)
    paired = evidence / "paired-product"
    require(physical(os.environ["SPLIT_EVIDENCE"]) == paired,
            "Paired export must retain the original paired evidence directory")
    receipt_path = paired / "acceptance.json"
    receipt_ref = ref(receipt_path, 4 * 1024**2)
    receipt = json.loads(checked(receipt_path, receipt_ref, 4 * 1024**2))
    require(receipt["sha"] == source["commit"]
            and receipt["test_scope"] == "cross_product"
            and receipt["mini_build"] == "EXECUTED_PASS"
            and receipt["build_commands"]["mini_build"] == {
                "log": "mini-build.log",
                "command_id": receipt["build_commands"]["mini_build"]["command_id"],
                "status": "completed", "completion_recorded": True,
                "exit": 0, "observed_returncode": 0},
            "The actual original MiniApps build did not complete successfully")
    owner_pin = binding["pairedOwnerCommand"]
    require(physical(owner_pin["path"]) ==
            evidence / "composition-paired-original-current-cross-product3.command.json",
            "Unexpected paired owner command")
    owned = json.loads(checked(owner_pin["path"], owner_pin, 1024**2))
    require(owned["closed"] is True and owned["signals"] == []
            and owned["argv"] == ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"]
            and owned.get("exitCode") in (0, 1),
            "The original paired process group is not positively closed")
    if owned["exitCode"] == 0:
        require(receipt["status"] == "EXECUTED_PASS" and receipt["ui"] == "EXECUTED_PASS"
                and receipt["summary"]["passedTests"] == 3
                and receipt["summary"].get("failedTests", 0) == 0
                and receipt["summary"].get("skippedTests", 0) == 0,
                "A successful paired owner needs its exact three actual passes")
    else:
        require(receipt["status"] != "EXECUTED_PASS",
                "A failed paired command cannot acquire aggregate success")
    commands_path = paired / "commands.jsonl"
    commands_ref = ref(commands_path, 4 * 1024**2)
    commands = [json.loads(line) for line in
                checked(commands_path, commands_ref, 4 * 1024**2).decode().splitlines()]
    build = [row for row in commands if row.get("log") == "mini-build.log"]
    require(len(build) == 1 and build[0]["exit"] == 0, "Original MiniApps build command is ambiguous")
    build = build[0]
    expected = ["xcodebuild", "-project", "AI_HLY.xcodeproj",
        "-destination", "platform=iOS Simulator,id=" + receipt["simulator"],
        "-parallel-testing-enabled", "NO", "-derivedDataPath", os.environ["SPLIT_DERIVED_DATA"],
        "-clonedSourcePackagesDirPath", str(ROOT / "build/SourcePackages"),
        "-skipPackagePluginValidation", "-skipMacroValidation",
        "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
        "-scheme", "HanlinMiniApps", "build",
        "-resultBundlePath", str(paired / "MiniBuild.xcresult")]
    require(build["argv"] == expected, "Original paired MiniApps compiler argv changed")
    build_log = paired / "mini-build.log"
    build_ref = ref(build_log)
    require(build["sha256"] == build_ref["sha256"], "Original successful build log changed")
    events_path = paired / "command-events.jsonl"
    events_ref = ref(events_path, 16 * 1024**2)
    events = [json.loads(line) for line in
              checked(events_path, events_ref, 16 * 1024**2).decode().splitlines()]
    terminal = [row for row in events if row.get("log") == "mini-build.log"
                and row.get("completion_recorded") is True]
    require(len(terminal) == 1 and terminal[0]["command_id"] ==
                receipt["build_commands"]["mini_build"]["command_id"]
            and terminal[0]["argv"] == expected and terminal[0]["status"] == "completed"
            and terminal[0]["exit"] == terminal[0]["observed_returncode"] == 0,
            "The actual compiler terminal event is missing or inconsistent")
    runtimes = [row for row in commands if row.get("log") == "runtimes.json"]
    require(len(runtimes) == 1 and runtimes[0]["exit"] == 0
            and runtimes[0]["argv"] == ["xcrun", "simctl", "list", "runtimes", "-j"],
            "Actual simulator runtime observation is missing")
    runtimes_path = paired / "runtimes.json"
    runtimes_ref = ref(runtimes_path, 4 * 1024**2)
    require(runtimes_ref["sha256"] == runtimes[0]["sha256"], "Runtime observation changed")
    selected = [row for row in json.loads(checked(runtimes_path, runtimes_ref, 4 * 1024**2))["runtimes"]
                if row["identifier"] == receipt["runtime"]]
    require(len(selected) == 1 and "arm64" in selected[0]["supportedArchitectures"]
            and selected[0]["version"] == receipt["simulator_runtime_selection"]["runtime_version"],
            "The actual selected runtime does not support the emitted native architecture")
    identity = {"commit": source["commit"], "tree": source["tree"],
        "originKind": "paired-product", "physicalScope": before["physicalScope"],
        "tracked_file_sha256": {name: row["sha256"] for name, row in before["rows"].items()},
        "sourceBefore": binding["sourceBefore"], "sourceAfter": binding["sourceAfter"],
        "generatedOverrides": before["generatedOverrides"],
        "generatedInputIdentities": before["generatedInputIdentities"],
        "resolvedXcodeLock": binding["resolvedLock"],
        "completeSDK": {"files": 1025, "rows": sdk_rows,
            "logicalBytes": sum(row["bytes"] for row in sdk_rows.values()),
            "consumerOriginal": {key: original[key] for key in ("repository", "gitBlob", "bytes", "sha256")},
            "consumerRevision": imported["revision"], "consumerMarkerSHA256": imported["markerSHA256"],
            "differencePaths": differences,
            "onlyPermittedDifferences": sorted([platform_lock, fixture["path"]]),
            "repositorySourceComparison": repository_join,
            "testFixtureDifference": {"path": fixture["path"], "before": fixture["before"],
                                      "after": fixture["after"], "mode": fixture["mode"]},
            "physicalRowsEqualToImported": 1025 - len(differences),
            "physicalRowsDifferentFromImported": len(differences),
            "full1025EqualityClaimed": False,
            "genuineFocusedLock": lock_pin, "focusedReceipt": focused_ref,
            "focusedAcceptanceOrigin": focused["lifetime"]["origin"],
            "originalFocusedResolvedLock": focused["lifetime"]["acceptedOriginalResolvedLock"],
            "focusedTestsExecutedHere": 0, "focusedResolverExecutedHere": False,
            "productionAndResourceDifferences": []}}
    return {"identity": identity, "sourceCommit": source["commit"], "buildLog": build_ref,
        "sdk": selected[0]["version"], "runtime": runtimes_ref,
        "origin": {"kind": "paired-product", "standaloneNativeReceiptSynthesized": False,
            "binding": binding_ref, "pairedReceipt": receipt_ref,
            "pairedOwnerCommand": owner_pin, "commands": commands_ref, "commandEvents": events_ref,
            "miniBuild": build, "miniBuildTerminal": terminal[0],
            "pairedAggregateStatus": receipt["status"], "pairedUIStatus": receipt["ui"],
            "pairedSummary": receipt.get("summary"), "sourceBefore": binding["sourceBefore"],
            "sourceAfter": binding["sourceAfter"]}}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=("observe-system-tool", "restore-host441", "admit", "verify"))
    args = parser.parse_args()
    if args.action == "restore-host441":
        restore_completed_host_originals()
    elif args.action == "observe-system-tool":
        configuration()
        observation = system_compiler_identity(observe=True)
        reference = dump(physical(Path(os.environ["SPLIT_EVIDENCE"])) /
            "composition-system-compiler-observation.json", observation)
        print(json.dumps({"systemCompilerObservation": reference}, sort_keys=True), flush=True)
    else:
        proof = verify(write=args.action == "admit")
        print(json.dumps(proof["host"], sort_keys=True), flush=True)

# Explicit successor control for the immutable d16 read-only qualification payload.
# Every earlier definition remains byte-for-byte above this versioned section.
METADATA_V1_SCHEMA = "hanlin-sdk06-metadata-resources-activation-v1"
METADATA_V1_ACCOUNTING_REVISION = "hanlin-sdk06-host13-aggregate82-v1"
METADATA_V1_CONTROL_BASE = "d2d93752f372cc64cafd601f95c58d1fcfca328e"
METADATA_V1_CONTROL_BASE_TREE = "46b31e41e8e5fcd168456a7992662a449d8414e0"
METADATA_V1_ACCOUNTING_BASE = "07d3f73dd371489fe5059fd8b0da34d9e950ada1"
METADATA_V1_ACCOUNTING_BASE_TREE = "e4df59eeb2b24904377b4a6cd1968c6ef5ab1024"
METADATA_V1_ACTIVATION_BASE = "4cec3413e16f19c551cefb64bdd6b4e38fab4111"
METADATA_V1_ACTIVATION_BASE_TREE = "dfb90877c4e8b885887049f243f0778e84641fd5"
METADATA_V1_EXPORT_CONTEXT_REVISION = "hanlin-sdk06-prepared-export-context-v1"
METADATA_V1_PAYLOAD = "d16f72d173aad01b0ec25baa340d6edcd84e332e"
METADATA_V1_PAYLOAD_TREE = "5f2977243473b0254e5656cc44e912d1b3b6dc41"
METADATA_V1_DONOR = "bfdfb6b0c077b38950d0a85827907ce42cb27792"
METADATA_V1_HISTORY_REVISION = "hanlin-sdk06-paired-history32768-v1"
METADATA_V1_HISTORY_MONITOR = {"bytes": 35739, "sha256": "443d4ad4535ec7666f41f108811f2fc2fa2133ddc4970dfddaff2f261de297c6"}
METADATA_V1_CONTROL_PATHS = frozenset((
    ".github/workflows/validate-app-split.yml",
    "Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py",
    "Scripts/ProductSplit/sdk_mini_composition.py",
    "Scripts/ProductSplit/sdk_mini_composition_inputs.json",
    "Scripts/Runtime/current_preparation_reuse.py",
    "Scripts/Runtime/Tests/test_current_preparation_reuse.py",
))


# The immediate consumer parent is distinct from the unchanged d2d full20 origin.
METADATA_V1_SUCCESSOR_BASE = "3d6d0d0cde0c89d3eb0d117d6a89aa6239f71e05"
METADATA_V1_SUCCESSOR_BASE_TREE = "7441fe1d2dc34940fc3795396918758bcc46c4bf"
METADATA_V1_CONSUMER_REVISION = "hanlin-sdk06-current-consumer-import-v1"
METADATA_V1_CONSUMER_PATH = "AI_HLY/Downstream/Scripting/HanlinScriptCanonicalAdapter.swift"
METADATA_V1_SUCCESSOR_PATHS = (
    METADATA_V1_CONTROL_PATHS - {"Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py"}
) | {METADATA_V1_CONSUMER_PATH}

METADATA_V1_FULL20_REUSE = "hanlin-sdk06-d2d-full20-reuse-v1"
METADATA_V1_FULL20_POLICY_SHA256 = "abc169e2df4d2750904353b08e3c51bdf3606e178a6fd10f810b8d4aa84c8999"


def metadata_v1_consumer_correction(cfg):
    """Only the exact current app import may differ from the historical consumer."""
    expected = {
        "schema": METADATA_V1_CONSUMER_REVISION,
        "parentCommit": METADATA_V1_SUCCESSOR_BASE,
        "path": METADATA_V1_CONSUMER_PATH,
        "before": {"bytes": 12227,
            "sha256": "a32cbddfd97b65f61cf9b741058b71bb4d8ece313aba15f5e74a558e5caf3483",
            "gitBlob": "c768df08ac0c3ee3c5144f8576683f3b2b25b4ba", "mode": "100644"},
        "after": {"bytes": 12250,
            "sha256": "ba5f87a066e53f1e15d1e76bb44feb2f11adc6698ccfd0bdf5b325d67bb06856",
            "gitBlob": "b16ebbfbf68c964551e031bae64fe34b079ef6ef", "mode": "100644"}}
    require(cfg.get("currentConsumerCorrection") == expected,
            "The exact versioned consumer import correction differs")
    return expected


def metadata_v1_full20_policy(cfg):
    """Only the whole reviewed original d2d publication may replace production."""
    selected = cfg["full20Reuse"]
    body = json.dumps(selected, sort_keys=True, separators=(",", ":")).encode()
    require(hashlib.sha256(body).hexdigest() == METADATA_V1_FULL20_POLICY_SHA256
            and selected["schema"] == METADATA_V1_FULL20_REUSE
            and selected["origin"]["sourceCommit"] == METADATA_V1_CONTROL_BASE,
            "The complete original failed d2d reuse policy differs")
    return selected


def metadata_v1_full20_metadata(run, job, artifact, reuse):
    origin, pin = reuse["origin"], reuse["artifact"]
    require(run["id"] == origin["runID"] and run["run_attempt"] == origin["runAttempt"]
            and run["workflow_id"] == origin["workflowID"]
            and run["head_sha"] == origin["sourceCommit"]
            and run["status"] == "completed" and run["conclusion"] == "failure"
            and job["id"] == origin["jobID"] and job["run_id"] == run["id"]
            and job["head_sha"] == run["head_sha"] and job["status"] == "completed"
            and job["conclusion"] == "failure"
            and artifact["id"] == pin["id"] and artifact["name"] == pin["name"]
            and artifact["size_in_bytes"] == pin["bytes"] and artifact["expired"] is False
            and artifact["digest"] == "sha256:" + pin["sha256"]
            and artifact["workflow_run"]["id"] == run["id"]
            and artifact["workflow_run"]["head_sha"] == run["head_sha"],
            "Literal failed d2d run/job and whole original artifact must remain exact")


def metadata_v1_full20_release(release, catalog, reuse):
    expected = reuse["publication"]
    actual = [{"id": row["id"], "name": row["name"], "bytes": row["size"],
               "sha256": row.get("digest", "").removeprefix("sha256:")}
              for row in release["assets"]]
    require(release["id"] == expected["releaseID"]
            and release["tag_name"] == expected["releaseTag"]
            and release["target_commitish"] == expected["targetCommit"] == METADATA_V1_PAYLOAD
            and release["draft"] is False
            and len(actual) == len({row["name"] for row in actual}) == 21
            and sorted(actual, key=lambda row: row["name"]) == expected["assets"],
            "Every immutable d2d publication asset must retain its actual identity")
    records = catalog["artifacts"] + catalog["supportArtifacts"]
    require(catalog["sourceCommit"] == METADATA_V1_PAYLOAD
            and catalog["scope"] == "full" and catalog["state"] == "published"
            and catalog["releaseTag"] == expected["releaseTag"]
            and not catalog["missingTargets"] and len(catalog["artifacts"]) == 15
            and len(catalog["supportArtifacts"]) == 5
            and len({row["archive"] for row in records}) == 20
            and sum(row["bytes"] for row in records) == expected["archiveBytes"],
            "The original complete published15+5 payload must remain intact")
    assets = {row["name"]: row for row in actual}
    require(assets["native-artifacts.json"] == {"id": expected["catalogAssetID"],
            "name": "native-artifacts.json", "bytes": expected["catalogBytes"],
            "sha256": expected["catalogSHA256"]}, "Published catalog identity differs")
    for row in records:
        require(Path(row["archive"]).name == row["archive"]
                and assets[row["archive"]]["bytes"] == row["bytes"]
                and assets[row["archive"]]["sha256"] == row["checksum"],
                "A native catalog archive differs from its immutable release asset")


def metadata_v1_extract_full20(archive_path, destination, reuse):
    """Retain one whole failed-run artifact and its finite40 original members."""
    pin = reuse["artifact"]
    before = ref(archive_path, pin["bytes"])
    require({key: before[key] for key in ("bytes", "sha256")} ==
            {key: pin[key] for key in ("bytes", "sha256")}, "Whole original d2d artifact differs")
    destination = physical(destination)
    require(not destination.exists(), "Original d2d custody destination must be absent")
    selected = {row["member"]: row for row in reuse["retainedMembers"]}
    require(len(selected) == len(reuse["retainedMembers"]) == 40
            and sum(row["bytes"] for row in selected.values()) == reuse["retainedDecodedBytes"],
            "Only the exact finite d2d proof and full20 archive set may be retained")
    destination.mkdir(mode=0o700)
    retained = {}
    with zipfile.ZipFile(archive_path) as packed:
        infos = packed.infolist()
        require(len(infos) == len({item.filename for item in infos}) == pin["members"] == 400
                and sum(item.file_size for item in infos) == pin["decodedBytes"] == 517651402,
                "Complete original d2d archive inventory differs")
        for item in infos:
            name = item.filename.rstrip("/") if item.is_dir() else item.filename
            path = PurePosixPath(name)
            require(not path.is_absolute() and str(path) == name and "\\" not in name
                    and all(part not in ("", ".", "..") for part in path.parts)
                    and not item.flag_bits & 1
                    and stat.S_IFMT(item.external_attr >> 16) in (0, stat.S_IFREG, stat.S_IFDIR),
                    "Original d2d member is aliased, encrypted or nonregular")
            if item.filename not in selected:
                continue
            wanted = selected[item.filename]
            require(not item.is_dir() and item.file_size == wanted["bytes"]
                    and item.CRC == int(wanted["crc32"], 16), "Original d2d member metadata differs")
            target = physical(destination / name)
            target.parent.mkdir(parents=True, exist_ok=True)
            digest, count = hashlib.sha256(), 0
            with packed.open(item) as source, target.open("xb") as output:
                while part := source.read(1024**2):
                    live(); count += len(part)
                    require(count <= wanted["bytes"], "Original d2d member exceeded its bound")
                    digest.update(part); output.write(part)
                output.flush(); os.fsync(output.fileno())
            require(count == wanted["bytes"] and digest.hexdigest() == wanted["sha256"],
                    "Whole original d2d member CRC/SHA256 differs")
            retained[item.filename] = ref(target, max(count, 1))
    require(set(retained) == set(selected) and ref(archive_path, pin["bytes"]) == before,
            "Original d2d custody is incomplete or changed during extraction")
    return {"schema": METADATA_V1_FULL20_REUSE, "archive": before, "members": retained,
            "origin": reuse["origin"], "originalOverall": "FAIL",
            "historicalEvidenceRewritten": False, "currentNativeAcceptance": "NOT_RUN"}


def metadata_v1_full20_guard_reference(reference, envelope):
    """The artifact retains the original reference, not its donor-private body."""
    require(reference == envelope and set(envelope) == {"path", "bytes", "sha256"}
            and envelope["bytes"] == 6760
            and envelope["sha256"] == "53f5b7034e46c9cc40b5d7c1f532f0f851e6f6f8723fb59db46ad0f0e77722d6",
            "The literal old guard reference envelope differs from the original publication")
    return {"originalReference": envelope, "referenceEnvelopeRecovered": True,
            "referencedBodyRecovered": False}


def metadata_v1_full20_originals(root, reuse):
    pins = {row["member"]: row for row in reuse["retainedMembers"]}
    def read(name):
        member = "app-split-evidence/" + name
        return checked(physical(root) / member, pins[member], max(pins[member]["bytes"], 1))
    def value(name):
        return json.loads(read(name))
    def joined(reference, name):
        body = read(name)
        require({key: reference[key] for key in ("bytes", "sha256")} ==
                {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()},
                "An original completed phase reference does not join its retained bytes")
    activation = value("metadata-v1-activation.receipt.json")
    require(activation["status"] == "FAIL" and activation["directOwnerCalls"] == 60
            and len(activation["commands"]) == 60
            and activation["failure"] == {"type": "ValueError",
                "message": "The genuine paired owner must close before post-build source readback"},
            "The original overall failure cannot be relabelled successful")
    for command in activation["commands"][:59]:
        require(command["exitCode"] == 0 and command["closed"] is True
                and command["signals"] == [] and command["descendantClosure"]["closed"] is True
                and command["descendantClosure"]["failures"] == [],
                "Only the original fully closed preparation/publication prefix may be reused")
    failed = activation["commands"][59]
    require(failed["argv"] == ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"]
            and failed["timeoutSeconds"] == 9000 and failed["closed"] is True
            and failed["signals"] == [15] and failed["descendantClosure"]["closed"] is False
            and "Cumulative process record bound exceeded" in failed["failure"]["message"],
            "The literal failed original paired owner must remain separate")
    publication = value("metadata-v1-current-native-publication.json")
    require(publication["status"] == "QUALIFIED_FULL20_PUBLISHED_AND_INSTALLED"
            and publication["source"]["commit"] == reuse["origin"]["sourceCommit"]
            and publication["source"]["tree"] == reuse["origin"]["sourceTree"]
            and publication["roles"]["payloadSource"] == METADATA_V1_PAYLOAD
            and publication["roles"]["consumerSource"] == reuse["origin"]["sourceCommit"]
            and publication["roles"]["sourceAttributionRewritten"] is False,
            "The actual full20 publication must retain its d16 payload and d2d consumer roles")
    for field, name in (("preparedCatalog", "metadata-v1-catalog.prepared.original.json"),
            ("publishedCatalog", "metadata-v1-prepared-native/native-artifacts.json"),
            ("qualification", "composition-metadata-v1-immutable-d16-full-catalog-qualification.log"),
            ("signatures", "metadata-v1-original-signatures.json")):
        joined(publication[field], name)
    old_guard = metadata_v1_full20_guard_reference(publication["literalOldGuard"],
        value("metadata-v1-literal-original-wrapper-guard.json"))
    for phase in ("before", "after"):
        joined(publication["exportSourceContext"][phase], "metadata-v1-export-source." + phase + ".json")
    require(read("metadata-v1-export-source.before.json") == read("metadata-v1-export-source.after.json"),
            "The genuine original whole export domain changed during production")
    qualification = value("composition-metadata-v1-immutable-d16-full-catalog-qualification.log")
    require(qualification["status"] == "PREPARED_RELATIONS_VERIFIED_NOT_NATIVE_ACCEPTANCE"
            and qualification["actualReadOnlyGitCommands"] == 6
            and qualification["sourceProof"]["source"] == {"commit": METADATA_V1_PAYLOAD,
                "tree": METADATA_V1_PAYLOAD_TREE, "parent": "5e78c697d77ef5cea5104abd0dc4d46635b2adf3"}
            and qualification["catalog"]["unchangedWholeArchives"] == 19
            and qualification["catalog"]["changedArchiveTargets"] == ["HanlinNativeScriptHostSupport"]
            and qualification["support"]["unchangedRegularFiles"] == 227
            and len(qualification["support"]["changedMembers"]) == 1,
            "The exact completed whole-wrapper/resource/full20 qualification is required")
    return {"publication": publication, "qualification": qualification,
            "prepared": value("metadata-v1-catalog.prepared.original.json"),
            "published": value("metadata-v1-prepared-native/native-artifacts.json"),
            "context": value("metadata-v1-export-source.before.json"),
            "host": value("metadata-v1-current-host-admission.json")["host"],
            "beforePaired": value("composition-before-paired-whole-source.json"),
            "literalOldGuard": old_guard,
            "prefixClosedCommands": 59, "originalOverall": "FAIL"}


def metadata_v1_full20_source_join(current, originals, payload_root, host, value):
    previous = originals["context"]
    require(current["schema"] == previous["schema"] == METADATA_V1_EXPORT_CONTEXT_REVISION
            and current["expectedPayloadCommit"] == previous["expectedPayloadCommit"] == METADATA_V1_PAYLOAD
            and current["expectedPayloadTree"] == previous["expectedPayloadTree"] == METADATA_V1_PAYLOAD_TREE
            and len(current["files"]) == len(previous["files"]) == 559
            and set(current["files"]) == set(previous["files"])
            and current["exactPreparedDocumentDifferences"] == previous["exactPreparedDocumentDifferences"]
            and current["sdkInputSHA256"] == previous["sdkInputSHA256"]
            and current["nativeInputSHA256"] == previous["nativeInputSHA256"]
                == originals["published"]["inputSHA256"],
            "The complete current559 source domain must equal the genuine qualified export")
    for name, row in current["files"].items():
        for role in ("payload", "prepared"):
            require({key: row[role][key] for key in IDENTITY_KEYS} ==
                    {key: previous["files"][name][role][key] for key in IDENTITY_KEYS},
                    "A complete export source identity changed: " + name)
    require({key: current["hostArchive"][key] for key in ("bytes", "sha256")} ==
            {key: previous["hostArchive"][key] for key in ("bytes", "sha256")},
            "The whole genuine Host archive changed")
    source_files = originals["qualification"]["sourceProof"]["files"]
    require(len(source_files) == len({row["path"] for row in source_files}) == 28,
            "All28 original immutable qualifier input files are required")
    for row in source_files:
        name = PurePosixPath(row["path"])
        require(not name.is_absolute() and str(name) == row["path"]
                and all(part not in ("", ".", "..") for part in name.parts),
                "Qualifier source path is outside its immutable payload")
        checked(physical(payload_root) / row["path"], row, max(row["bytes"], 1))
    old_host = originals["host"]
    require(host["status"] == old_host["status"] == "REUSED_VERIFIED_COMPLETED_HOST441_PASS"
            and host["runtime"] == old_host["runtime"]
            and host["currentSourceBinding"]["sourceInputs"] == old_host["currentSourceBinding"]["sourceInputs"]
            and host["sdkInputSHA256"] == old_host["sdkInputSHA256"] == current["sdkInputSHA256"]
            and host["origin"] == old_host["origin"] and host["counts"] == old_host["counts"],
            "Fresh Host151/SDK404, actual runtime and original199-test provenance must remain exact")
    return {"schema": METADATA_V1_FULL20_REUSE, "exportInputFiles": 559,
            "immutableQualifierFiles": 28, "freshRuntimeEqual": True,
            "freshHostInputs": 151, "freshSDKInputs": 404,
            "producerExecutedHere": False, "qualifierExecutedHere": False,
            "originalQualifierReadOnlyGitCommandsReused": 6, "nativeTestsExecutedHere": 0}



def metadata_v1_full20_prepared_join(current, previous, cfg):
    correction = metadata_v1_consumer_correction(cfg)
    consumer = correction["path"]
    require(set(current["rows"]) == set(previous["rows"])
            and current["count"] == previous["count"] == len(current["rows"]),
            "The original complete paired source inventory changed")
    require(consumer in current["rows"] and consumer in previous["rows"]
            and {key: previous["rows"][consumer][key] for key in IDENTITY_KEYS} == correction["before"]
            and {key: current["rows"][consumer][key] for key in IDENTITY_KEYS} == correction["after"],
            "The paired consumer must bind its exact original and corrected whole source")
    for name, row in current["rows"].items():
        if name not in METADATA_V1_CONTROL_PATHS and name != consumer:
            require({key: row[key] for key in IDENTITY_KEYS} ==
                    {key: previous["rows"][name][key] for key in IDENTITY_KEYS},
                    "A paired product/SDK input changed beyond the reviewed controls: " + name)
    require(set(current["generatedInputIdentities"]) == set(previous["generatedInputIdentities"]),
            "Original generated/native/fixture membership changed")
    for name, row in current["generatedInputIdentities"].items():
        require({key: row[key] for key in IDENTITY_KEYS} ==
                {key: previous["generatedInputIdentities"][name][key] for key in IDENTITY_KEYS},
                "A genuine original generated/native/fixture input changed: " + name)
    return {"sourceRows": len(current["rows"]),
            "generatedInputs": len(current["generatedInputIdentities"]),
            "currentConsumerCorrection": correction,
            "miniAppBinaryReused": False, "newNativeAcceptance": "NOT_RUN"}


def metadata_v1_identity_arguments():
    """One complete original Git read for both admission and companion readback."""
    return ["git", "rev-parse", "HEAD", "HEAD^{tree}", "HEAD^@",
        METADATA_V1_PAYLOAD + "^{tree}", METADATA_V1_PAYLOAD + "^@",
        "5e78c697d77ef5cea5104abd0dc4d46635b2adf3^{tree}", METADATA_V1_DONOR + "^{tree}",
        METADATA_V1_CONTROL_BASE + "^{tree}", METADATA_V1_CONTROL_BASE + "^@",
        "5e78c697d77ef5cea5104abd0dc4d46635b2adf3^@",
        METADATA_V1_ACTIVATION_BASE + "^{tree}", METADATA_V1_ACTIVATION_BASE + "^@",
        METADATA_V1_ACCOUNTING_BASE + "^{tree}", METADATA_V1_ACCOUNTING_BASE + "^@",
        METADATA_V1_SUCCESSOR_BASE + "^{tree}", METADATA_V1_SUCCESSOR_BASE + "^@"]



def metadata_v1_identity(values, changes, expected_head):
    """Bind immediate 3d6 separately from d2d full20 and immutable d16 payload."""
    require(re.fullmatch(r"[0-9a-f]{40}", expected_head or "") is not None,
            "An externally bound control SHA is required")
    require(len(values) == 16 and values[0] == expected_head
            and expected_head not in (METADATA_V1_SUCCESSOR_BASE, METADATA_V1_CONTROL_BASE,
                METADATA_V1_ACCOUNTING_BASE, METADATA_V1_ACTIVATION_BASE,
                METADATA_V1_PAYLOAD, METADATA_V1_DONOR)
            and re.fullmatch(r"[0-9a-f]{40}", values[1]) is not None
            and values[2] == METADATA_V1_SUCCESSOR_BASE
            and values[3] == METADATA_V1_PAYLOAD_TREE
            and values[4] == "5e78c697d77ef5cea5104abd0dc4d46635b2adf3"
            and values[5] == "a1299db2cf317e5b0c112301e5a5e4c04075015f"
            and values[6] == "f9e7c11a8557dfa1e2caefafd77752c9f66452ed"
            and values[7] == METADATA_V1_CONTROL_BASE_TREE
            and values[8] == METADATA_V1_ACCOUNTING_BASE and values[9] == METADATA_V1_DONOR
            and values[10] == METADATA_V1_ACTIVATION_BASE_TREE and values[11] == METADATA_V1_PAYLOAD
            and values[12] == METADATA_V1_ACCOUNTING_BASE_TREE and values[13] == METADATA_V1_ACTIVATION_BASE
            and values[14] == METADATA_V1_SUCCESSOR_BASE_TREE and values[15] == METADATA_V1_CONTROL_BASE,
            "Successor, actual 3d6/d2d/07d3/4cec controls, d16 payload, 5e78 repair and bfdf donor identities differ")
    require(sorted(changes) == sorted("M\t" + name for name in METADATA_V1_SUCCESSOR_PATHS),
            "Only the six reviewed consumer/control paths may differ from actual 3d6")
    return {"commit": values[0], "tree": values[1], "parent": values[2],
            "parentTree": values[14], "parentParent": values[15],
            "controlBaseTree": values[7], "controlBaseParent": values[8],
            "activationBaseTree": values[10], "activationBaseParent": values[11],
            "accountingBaseTree": values[12], "accountingBaseParent": values[13],
            "payloadCommit": METADATA_V1_PAYLOAD, "payloadTree": METADATA_V1_PAYLOAD_TREE,
            "donorCommit": METADATA_V1_DONOR, "schema": METADATA_V1_SCHEMA,
            "accountingRevision": METADATA_V1_ACCOUNTING_REVISION,
            "historyRevision": METADATA_V1_HISTORY_REVISION,
            "consumerCorrectionRevision": METADATA_V1_CONSUMER_REVISION,
            "full20ReuseRevision": METADATA_V1_FULL20_REUSE}


def metadata_v1_paired_history(cfg):
    """Bind the whole monitor and only the unchanged original paired command."""
    expected = {"revision": METADATA_V1_HISTORY_REVISION,
        "monitor": {"path": "Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py",
                    **METADATA_V1_HISTORY_MONITOR},
        "command": {"label": "original-current-cross-product3",
                    "argv": ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],
                    "timeoutSeconds": 9000},
        "limits": {"revision": METADATA_V1_HISTORY_REVISION,
                   "cumulativeProcessRecords": 32768, "events": 98304,
                   "traceBytes": 64 * 1024**2}}
    require(cfg["pairedHistoryPolicy"] == expected,
            "Only the source-pinned paired history policy is admitted")
    return dict(expected["limits"])


def metadata_v1_command_history(cfg, argv, label, seconds):
    policy = metadata_v1_paired_history(cfg)
    original = cfg["pairedHistoryPolicy"]["command"]
    if label == original["label"] or argv == original["argv"]:
        require(label == original["label"] and argv == original["argv"]
                and seconds == original["timeoutSeconds"],
                "Extended history belongs only to the exact original paired command")
        return policy
    return None  # Every other command retains 2048/8192/8MiB defaults.


def metadata_v1_limits(limits):
    expected = {"directOwnerCap": 80, "aggregateOwnerAndGuardCap": 82,
        "activeSeconds": 12480, "jobMinutes": 210,
        "cumulativeDescendants": 2048, "unclosedDescendants": 512,
        "logCapBytes": 128 * 1024**2, "admissionBytes": 35582036122,
        "liveFloorBytes": 1024**3, "transportSeconds": 600,
        "pairedSeconds": 9000, "qualificationGitCommands": 6,
        "hostAdmissionChildCommands": 13, "companionIdentityGitCommands": 1}
    require(limits == expected, "Only the explicit Host13 aggregate82 revision is admitted")
    return expected


def metadata_v1_accounting(cfg):
    metadata_v1_limits(cfg["limits"])
    metadata_v1_paired_history(cfg)
    metadata_v1_full20_policy(cfg)
    metadata_v1_consumer_correction(cfg)
    accounting = cfg["commandAccounting"]
    groups = accounting["groups"]
    require(cfg["accountingRevision"] == METADATA_V1_ACCOUNTING_REVISION
            and cfg["control"]["parentCommit"] == METADATA_V1_SUCCESSOR_BASE
            and cfg["control"]["parentTree"] == METADATA_V1_SUCCESSOR_BASE_TREE
            and len(cfg["control"]["paths"]) == len(METADATA_V1_SUCCESSOR_PATHS)
            and set(cfg["control"]["paths"]) == METADATA_V1_SUCCESSOR_PATHS
            and cfg["control"]["accountingBaseCommit"] == METADATA_V1_ACCOUNTING_BASE
            and cfg["control"]["accountingBaseTree"] == METADATA_V1_ACCOUNTING_BASE_TREE
            and cfg["control"]["activationBaseCommit"] == METADATA_V1_ACTIVATION_BASE
            and cfg["control"]["activationBaseTree"] == METADATA_V1_ACTIVATION_BASE_TREE
            and accounting["maximumDirectOwnerCalls"] == 62
            and accounting["additionalQualifiedGuardChildren"] == 20
            and accounting["maximumAccountedCalls"] == 82
            and len(groups) == len({row["role"] for row in groups}) == 28
            and all(type(row["maximumCalls"]) is int and row["maximumCalls"] > 0 for row in groups)
            and sum(row["maximumCalls"] for row in groups) == 62,
            "Reviewed accounting must remain 62 direct + 13 Host + 6 qualifier + 1 companion")
    return accounting


def metadata_v1_budget(direct, guard_children, requested=1):
    require(all(type(n) is int and n >= 0 for n in (direct, guard_children, requested)),
            "Command accounting must contain actual nonnegative integer counts")
    require(direct <= 62 and guard_children <= 20 and (requested == 0 or direct < 62),
            "The unchanged 62 direct calls and explicit20 guard allocation are finite")
    require(direct + guard_children + requested <= 82,
            "The reviewed aggregate82 allowance, including all original guard reads, is exhausted")
    return direct + guard_children + requested


def metadata_v1_paths(roots):
    require(set(roots) == {"control", "payload", "prepared", "donor"},
            "All four physical source roles must be explicit")
    paths = {name: physical(path) for name, path in roots.items()}
    require(len(set(paths.values())) == 4, "Source roles cannot share a checkout")
    require(all(not a.is_relative_to(b) and not b.is_relative_to(a)
                for index, a in enumerate(paths.values())
                for b in list(paths.values())[index + 1:]),
            "Source roles cannot overlap or nest")
    for path in paths.values():
        item = path.stat()
        require(stat.S_ISDIR(item.st_mode) and item.st_uid == os.geteuid(),
                "All source roles must be physical owned directories")
    require(len({path.stat().st_dev for path in paths.values()}) == 1,
            "The original same-volume preparation requirement is retained")
    return paths


def metadata_v1_original_preparation(restore, lifetime, producer):
    require(restore["status"] == "PASS_COMPLETED_HOST441_AND_CURRENT_PREPARATION"
            and restore["phase"] == "restore" and restore["failure"] is None
            and restore["directOwnerCalls"] == len(restore["commands"]) == 62
            and restore["prepared"]["source"]["commit"] == METADATA_V1_DONOR
            and lifetime["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"
            and lifetime["directOwnerCalls"] == len(lifetime["commands"]) == 7
            and lifetime["lifetime"]["source"]["commit"] == METADATA_V1_DONOR
            and producer["status"] == "VERIFIED_HOST_SDK"
            and producer["sourceCommit"] == METADATA_V1_DONOR
            and producer["sourceTree"] == "f9e7c11a8557dfa1e2caefafd77752c9f66452ed"
            and producer["runID"] == "46748436404" and producer["runAttempt"] == "2",
            "Only the completed bfdf preparation and lifetime phases may be adopted")
    for receipt in (restore, lifetime):
        require(receipt["allKnownGroupsClosed"] is True
                and receipt["witnessedDescendantsClosed"] is True
                and receipt["unobservedDescendantClosureClaimed"] is False
                and all(row["exitCode"] == 0 and row["closed"] is True
                        and row["signals"] == [] for row in receipt["commands"]),
                "An incomplete or failed donor phase cannot be reused")
    return {"origin": {"runID": "46748436404", "runAttempt": "2",
                "jobID": 143022635395, "sourceCommit": METADATA_V1_DONOR,
                "overall": "FAIL", "miniBuild": "EXECUTED_FAIL",
                "paired3": {"executed": 0, "notRun": 3}},
            "preparation": restore["status"], "lifetime": lifetime["status"],
            "newHostOrLifetimeTests": 0, "newAppAcceptance": "NOT_RUN"}


def metadata_v1_extract(archive_path, destination, cfg):
    """Retain exact original custody; never rewrite any original run/head/path."""
    pin = cfg["artifact"]
    before = ref(archive_path, pin["bytes"])
    require({key: before[key] for key in ("bytes", "sha256")} ==
            {key: pin[key] for key in ("bytes", "sha256")}, "Whole bfdf artifact differs")
    destination = physical(destination)
    require(not destination.exists(), "Original custody destination must be absent")
    destination.mkdir(mode=0o700)
    selected = {row["member"]: row for row in cfg["retainedMembers"]}
    require(len(selected) == len(cfg["retainedMembers"]) and selected,
            "Finite unique original member set required")
    retained = {}
    with zipfile.ZipFile(archive_path) as packed:
        infos = packed.infolist()
        require(len(infos) == pin["members"] == 681
                and len({item.filename for item in infos}) == len(infos)
                and sum(item.file_size for item in infos) == pin["decodedBytes"] == 416681624,
                "Complete original bfdf archive inventory differs")
        for item in infos:
            name = item.filename.rstrip("/") if item.is_dir() else item.filename
            path = PurePosixPath(name)
            require(not path.is_absolute() and str(path) == name and "\\" not in name
                    and all(part not in ("", ".", "..") for part in path.parts)
                    and not item.flag_bits & 1,
                    "Original artifact member is aliased, encrypted or outside its root")
            require(stat.S_IFMT(item.external_attr >> 16) in (0, stat.S_IFREG, stat.S_IFDIR),
                    "Original artifact contains a nonregular member")
            if item.filename not in selected:
                continue
            wanted = selected[item.filename]
            require(not item.is_dir() and item.file_size == wanted["bytes"]
                    and item.CRC == int(wanted["crc32"], 16), "Original member metadata differs")
            target = physical(destination / name)
            target.parent.mkdir(parents=True, exist_ok=True)
            digest, count = hashlib.sha256(), 0
            with packed.open(item) as source, target.open("xb") as output:
                while part := source.read(1024**2):
                    live()
                    count += len(part)
                    require(count <= wanted["bytes"], "Original member exceeded its admitted bound")
                    digest.update(part); output.write(part)
                output.flush(); os.fsync(output.fileno())
            require(count == wanted["bytes"] and digest.hexdigest() == wanted["sha256"],
                    "Complete original member CRC/SHA256 differs")
            retained[item.filename] = ref(target, max(count, 1))
    require(set(retained) == set(selected) and ref(archive_path, pin["bytes"]) == before,
            "Original custody is incomplete or changed during extraction")
    return {"status": "EXACT_BFDF_ORIGINAL_CUSTODY", "archive": before,
            "members": retained, "historicalEvidenceRewritten": False,
            "originalOverall": "FAIL", "currentNativeAcceptance": "NOT_RUN"}


def metadata_v1_tool_ready(root, policy, original_members, qualifier, xcode):
    """Reproduce the original preparer's entire toolReady predicate before it runs."""
    root = physical(root)
    proof = json.loads(checked(root / "build/nativescript-metadata-tool/provenance.json",
                              ref(root / "build/nativescript-metadata-tool/provenance.json")))
    require(proof == policy["support"]["metadataTool"] and proof["architecture"] == "arm64"
            and xcode.strip() == proof["xcode"] == "Xcode 27.2\nBuild version 27B52",
            "The actual metadata-tool runtime/provenance must remain original")
    require(whole(root / "Scripts/NativeScript/build-metadata-tool.py")["sha256"] == proof["patchSourceSHA256"]
            and whole(root / "build/nativescript-metadata-tool/bin/objc-metadata-generator")["sha256"] ==
                proof["generatorSHA256"], "A fallback compiler rebuild is outside this route")
    installed = qualifier.verify_installed_support(root, {"currentMembers": original_members}, policy)
    resources = physical(root / "build/nativescript-metadata-tool/bin/lib/clang/17")
    require(resources.is_dir() and not resources.is_symlink(), "Absolute original Clang resource root absent")
    prefix = "HanlinNativeScriptHostSupport/build/nativescript-metadata-tool/bin/lib/clang/17/"
    rows = [row for row in original_members if row["member"].startswith(prefix) and not row["directory"]]
    require(len(rows) == policy["support"]["resourceFiles"] == 222
            and sum(row["bytes"] for row in rows) == 12383964,
            "The complete original Clang resource inventory is required")
    for name in ("stdbool.h", "stddef.h", "stdarg.h"):
        require((resources / "include" / name).is_file(), "Original builtin header absent: " + name)
    return {"status": "EXACT_ORIGINAL_TOOL_READY", "resourceDirectory": str(resources),
            "resourceFiles": len(rows), "installed": installed,
            "fallbackCompilerBuildAllowed": False, "producerExecuted": False}


def metadata_v1_catalog_roles(prepared, published, source):
    require(source["parent"] == METADATA_V1_SUCCESSOR_BASE
            and source["parentTree"] == METADATA_V1_SUCCESSOR_BASE_TREE
            and source["parentParent"] == METADATA_V1_CONTROL_BASE
            and source["consumerCorrectionRevision"] == METADATA_V1_CONSUMER_REVISION
            and source["controlBaseParent"] == METADATA_V1_ACCOUNTING_BASE
            and source["accountingBaseTree"] == METADATA_V1_ACCOUNTING_BASE_TREE
            and source["accountingBaseParent"] == METADATA_V1_ACTIVATION_BASE
            and source["activationBaseTree"] == METADATA_V1_ACTIVATION_BASE_TREE
            and source["activationBaseParent"] == source["payloadCommit"] == METADATA_V1_PAYLOAD
            and source["accountingRevision"] == METADATA_V1_ACCOUNTING_REVISION
            and source["historyRevision"] == METADATA_V1_HISTORY_REVISION
            and source["full20ReuseRevision"] == METADATA_V1_FULL20_REUSE
            and source["commit"] != METADATA_V1_PAYLOAD
            and prepared["sourceCommit"] == published["sourceCommit"] == METADATA_V1_PAYLOAD
            and prepared["state"] == "prepared" and published["state"] == "published"
            and {k: v for k, v in prepared.items() if k != "state"} ==
                {k: v for k, v in published.items() if k != "state"},
            "Publication may change only catalog state; payload and consumer identities stay distinct")
    require(prepared["scope"] == "full" and not prepared["missingTargets"]
            and len(prepared["artifacts"]) == 15 and len(prepared["supportArtifacts"]) == 5,
            "Only the full 15+5 original exporter product can reach the consumer")
    return {"payloadSource": METADATA_V1_PAYLOAD, "consumerSource": source["commit"],
            "releaseTag": published["releaseTag"], "sourceAttributionRewritten": False}


def metadata_v1_host_commands(head):
    """Exact original Host source/runtime reads, then both real SDK fingerprints."""
    require(re.fullmatch(r"[0-9a-f]{40}", head or "") is not None,
            "Actual Host source head is required")
    host = "AI_HLY/Downstream/RuntimeCore/Node/Host"
    fingerprint = ["node", str(ROOT / "Scripts/MiniApps/stage-sdk.mjs"), "--fingerprint"]
    return [
        ["git", "rev-parse", "HEAD"],
        ["git", "ls-tree", "-rz", head, "--", host,
         "AI_HLYTests/Fixtures/RuntimeNetworkFixtures.bundle",
         "Scripts/MiniApps/miniapp.mjs", "Scripts/MiniApps/native-presentations.d.ts",
         "Scripts/MiniApps/system-surfaces/package.json", "docs/miniapp-sdk/SYSTEM_SURFACE_ACTIONS.md",
         "Scripts/MiniApps/assistant-tools.d.ts", "Scripts/MiniApps/assistant-tools.schema.json",
         "Scripts/Runtime/HostGrammarTools/package.json", "Scripts/Runtime/HostGrammarTools/package-lock.json",
         "Scripts/Runtime/generate-yarn-unicode-patch.mjs", "Scripts/Runtime/generate-yarn-multiline-patch.mjs",
         "Scripts/Runtime/runtime_host_archive.py"],
        ["git", "cat-file", "--batch"],
        ["git", "ls-files", "--others", "--exclude-standard", "--", host],
        ["git", "rev-parse", "HEAD"], ["git", "rev-parse", "HEAD^{tree}"],
        ["sw_vers"], ["uname", "-m"], ["xcodebuild", "-version"],
        ["node", "-p", "JSON.stringify({versions:process.versions,platform:process.platform,arch:process.arch})"],
        ["python3", "--version"], list(fingerprint), list(fingerprint),
    ]


def metadata_v1_observe_host_children(action, audit_path, head):
    expected = metadata_v1_host_commands(head)
    next_index = 0
    def admit(argv):
        nonlocal next_index
        if next_index >= len(expected) or argv != expected[next_index]:
            return False
        next_index += 1
        return True
    result, reference, audit = metadata_v1_observe_python_children(action, audit_path, 13, admit)
    require([row["argv"] for row in audit["commands"]] == expected
            and all(row["started"] and row["closed"] and row["returncode"] == 0
                    for row in audit["commands"]),
            "All13 original ordered Host children, including both SDK fingerprints, are required")
    return result, reference, audit


def metadata_v1_host_admit():
    """Run unchanged Host151/SDK404 admission and retain its actual thirteen children."""
    import subprocess
    streams = {}
    check_output = subprocess.check_output
    def observed_output(argv, *args, **kwargs):
        raw = check_output(argv, *args, **kwargs)
        executable = Path(argv[0]).name
        if executable in ("sw_vers", "xcodebuild"):
            require(executable not in streams, "Repeated original runtime stream")
            body = raw.encode() if isinstance(raw, str) else raw
            require(len(body) <= 4096, "Original runtime stdout exceeded its finite bound")
            path = ROOT / "build/app-split-evidence" / ("metadata-v1-current-" + executable + ".log")
            create(path, body)
            streams[executable] = ref(path)
        return raw
    value, cfg = configuration()
    context = json.loads(checked(ROOT / "build/app-split-evidence/metadata-v1-host-context.json",
        ref(ROOT / "build/app-split-evidence/metadata-v1-host-context.json")))
    source = context["source"]
    require(source["schema"] == METADATA_V1_SCHEMA and source["parent"] == METADATA_V1_SUCCESSOR_BASE
            and source["parentTree"] == METADATA_V1_SUCCESSOR_BASE_TREE
            and source["parentParent"] == METADATA_V1_CONTROL_BASE
            and source["consumerCorrectionRevision"] == METADATA_V1_CONSUMER_REVISION
            and source["controlBaseParent"] == METADATA_V1_ACCOUNTING_BASE
            and source["accountingBaseTree"] == METADATA_V1_ACCOUNTING_BASE_TREE
            and source["accountingBaseParent"] == METADATA_V1_ACTIVATION_BASE
            and source["activationBaseTree"] == METADATA_V1_ACTIVATION_BASE_TREE
            and source["activationBaseParent"] == source["payloadCommit"] == METADATA_V1_PAYLOAD
            and source["accountingRevision"] == METADATA_V1_ACCOUNTING_REVISION
            and source["historyRevision"] == METADATA_V1_HISTORY_REVISION
            and source["commit"] == os.environ["GITHUB_SHA"], "Actual control source context differs")
    subprocess.check_output = observed_output
    try:
        host, audit_ref, audit = metadata_v1_observe_host_children(
            lambda: completed_host_admission(value, cfg, source, write=False),
            ROOT / "build/app-split-evidence/metadata-v1-host-command-audit.json", source["commit"])
    finally:
        subprocess.check_output = check_output
    rows = audit["commands"]
    require(set(streams) == {"sw_vers", "xcodebuild"}, "Both actual runtime streams are required")
    return {"schema": METADATA_V1_SCHEMA, "host": host, "actualChildCommands": rows,
            "childAudit": audit_ref, "originalRuntimeStreams": streams,
            "nativeTestsExecuted": 0, "payloadSource": METADATA_V1_PAYLOAD,
            "consumerSource": source["commit"]}


# The companion exporter calls this public function. Its historical branch stays
# byte-for-byte above; only this explicit v1 invocation selects the new guard.
_metadata_v1_original_paired_export_origin = paired_export_origin


def paired_export_origin(binding_path):
    if os.environ.get("SDK06_METADATA_RESOURCES_V1") == "1":
        if os.environ.get("SDK06_CURRENT_HOST_REVISION") == METADATA_CURRENT_SCHEMA:
            return metadata_current_paired_export_origin(binding_path)
        return metadata_v1_paired_export_origin(binding_path)
    return _metadata_v1_original_paired_export_origin(binding_path)



def metadata_v1_paired_owner_receipt(owner_pin, cfg):
    """Read only the exact finite-history paired owner's authenticated receipt."""
    history = metadata_v1_paired_history(cfg)
    # The source-pinned 64 MiB trace selects the existing 128 MiB file envelope.
    # This independent ingestion cap does not promise every max-history record fits.
    owned = json.loads(checked(owner_pin["path"], owner_pin, 2 * history["traceBytes"]))
    require(owned["closed"] is True and owned["signals"] == []
            and owned["argv"] == ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"]
            and owned.get("exitCode") in (0, 1),
            "The original paired process group is not positively closed")
    require(owned["timeoutSeconds"] == cfg["pairedHistoryPolicy"]["command"]["timeoutSeconds"]
            and owned["descendantClosure"]["historyPolicy"] == history
            and owned["descendantClosure"]["closed"] is True
            and owned["descendantClosure"]["failures"] == [],
            "The paired owner receipt must retain its exact finite history and closure")
    return owned


def metadata_v1_paired_export_origin(binding_path):
    """Separate control admission; the original full build/1025/paired guards follow."""
    import subprocess
    value, cfg = configuration()
    evidence = physical(ROOT / "build/app-split-evidence")
    expected_binding = evidence / "composition-companion-export-binding.json"
    require(physical(binding_path) == expected_binding, "Unexpected paired export binding path")
    binding_ref = ref(expected_binding, 4 * 1024**2)
    binding = json.loads(checked(expected_binding, binding_ref, 4 * 1024**2))
    source = binding["source"]
    require(os.environ.get("SDK06_METADATA_RESOURCES_V1") == "1"
            and binding["activationSchema"] == METADATA_V1_SCHEMA
            and binding["schemaVersion"] == 1 and binding["originKind"] == "paired-product"
            and binding["runID"] == os.environ["GITHUB_RUN_ID"]
            and binding["runAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
            and source["commit"] == os.environ["SDK06_METADATA_CONTROL_SHA"] == os.environ["GITHUB_SHA"],
            "Current companion activation/source/run must be explicitly bound")
    argv = metadata_v1_identity_arguments()
    raw, child_audit_ref, child_audit = metadata_v1_observe_python_children(
        lambda: subprocess.check_output(argv, cwd=ROOT, timeout=30),
        evidence / "metadata-v1-companion-command-audit.json", 1, lambda command: command == argv)
    require(child_audit["actualStartedChildren"] == 1
            and child_audit["commands"][0]["returncode"] == 0, "Actual companion Git identity read failed")
    observed = metadata_v1_identity(raw.decode().splitlines(),
        ["M\t" + name for name in METADATA_V1_SUCCESSOR_PATHS], os.environ["SDK06_METADATA_CONTROL_SHA"])
    require(all(source[key] == val for key, val in observed.items())
            and source["sourceBaseCommit"] == value["sourceBaseCommit"]
            and source["sourceBaseTree"] == value["sourceBaseTree"],
            "Actual consumer HEAD changed after the frozen activation admission")
    qualification = json.loads(checked(binding["nativeQualification"]["path"], binding["nativeQualification"]))
    require(qualification["schema"] == METADATA_V1_SCHEMA
            and qualification["status"] == "QUALIFIED_FULL20_REUSED_AND_INSTALLED"
            and qualification["source"] == source, "The current final installer/qualification is absent")
    reuse_policy = metadata_v1_full20_policy(value["metadataResourceActivationV1"])
    reuse = json.loads(checked(qualification["full20Reuse"]["path"], qualification["full20Reuse"]))
    require(reuse["schema"] == METADATA_V1_FULL20_REUSE
            and reuse["status"] == "REUSED_COMPLETED_D2D_FULL20_CURRENT_INSTALL_VERIFIED"
            and reuse["currentConsumerSource"] == source and reuse["origin"] == reuse_policy["origin"]
            and reuse["originalOverall"] == "FAIL"
            and all(reuse[key] is False for key in ("producerExecutedHere", "metadataGeneratorExecutedHere",
                "qualifierExecutedHere", "assetPublicationExecutedHere", "miniAppBinaryReused")),
            "Companion must bind the explicit completed d2d artifact adoption")
    prepared = json.loads(checked(qualification["preparedCatalog"]["path"], qualification["preparedCatalog"]))
    published = json.loads(checked(qualification["publishedCatalog"]["path"], qualification["publishedCatalog"]))
    require(metadata_v1_catalog_roles(prepared, published, source) == qualification["roles"],
            "Actual companion payload/consumer relationship changed")
    dump(evidence / "metadata-v1-companion-git-read.json",
         {"argv": argv, "cwd": str(ROOT), "stdoutSHA256": hashlib.sha256(raw).hexdigest(),
          "values": raw.decode().splitlines(), "actualReadOnlyGitCommands": 1})
    snapshots = []
    for key, name in (("sourceBefore", "composition-before-paired-whole-source.json"),
                      ("sourceAfter", "composition-after-paired-whole-source.json")):
        pin = binding[key]
        require(physical(pin["path"]) == evidence / name, "Unexpected paired source snapshot")
        snapshot = json.loads(checked(pin["path"], pin, 4 * 1024**2))
        require(snapshot["head"] == source["commit"]
                and snapshot["sourceBaseCommit"] == source["sourceBaseCommit"]
                and snapshot["sourceBaseTree"] == source["sourceBaseTree"]
                and snapshot["count"] == len(snapshot["rows"])
                and snapshot["resolvedXcodeLock"] == binding["resolvedLock"],
                "Paired source snapshot identity differs")
        snapshots.append(snapshot)
    before, after = snapshots
    require(set(before["rows"]) == set(after["rows"])
            and before["generatedOverrides"] == after["generatedOverrides"]
            and before["generatedInputIdentities"] == after["generatedInputIdentities"],
            "Compiled source membership or generated-source provenance changed")
    for name, row in before["rows"].items():
        require({key: row[key] for key in IDENTITY_KEYS} ==
                {key: after["rows"][name][key] for key in IDENTITY_KEYS},
                "A compiled source input changed during paired execution: " + name)
    sdk_paths = sorted(row["path"] for row in value["sharedSourceRows"])
    require(len(sdk_paths) == len(set(sdk_paths)) == 1025, "Complete SDK input set is required")
    original = value["companionExport"]["consumerSDKOriginal"]
    raw = original["body"].encode("utf-8")
    require(len(raw) == original["bytes"] == 181326
            and hashlib.sha256(raw).hexdigest() == original["sha256"] ==
                "8bfa9f1bb98b3611a7f3ea74568e216c9e6a6c6c22c7fb53e54d6fdbdb82f42b"
            and hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() ==
                original["gitBlob"] == "39a3f7a0cd314a45e3e85d617052da751cee4d3d",
            "Whole original actually imported SDK record differs")
    imported = json.loads(raw)
    require(imported["revision"] == "2aeabcff4035ae1c2b2171a884e977faea7005c5"
            and imported["files"] == 1025
            and imported["markerSHA256"] ==
                "e37fdae17371773f0238f4e4bcd6975ad49b9e8410c5c265a07674cd2dc9bb90"
            and sorted(imported["fileSHA256"]) == sdk_paths,
            "Complete imported SDK membership or original marker differs")
    repository_join = fixture_source_selection(value)
    fixture = {**cfg["fixtureStartupCorrection"]["fixture"],
               "after": cfg["fixtureFamilyCorrection"]["fixture"]["after"]}
    require(imported["fileSHA256"][fixture["path"]] == fixture["before"]["sha256"],
            "The actual imported SDK test is not the preserved whole beforeimage")
    sdk_rows = {name: {key: before["rows"][name][key] for key in IDENTITY_KEYS}
                for name in sdk_paths}
    differences = [name for name in sdk_paths
                   if sdk_rows[name]["sha256"] != imported["fileSHA256"][name]]
    platform_lock = "Packages/HanlinPlatform/Package.resolved"
    require(fixture["path"] in differences
            and set(differences).issubset({platform_lock, fixture["path"]})
            and sdk_rows[fixture["path"]] == {**fixture["after"], "mode": fixture["mode"]},
            "Compiled SDK inputs differ beyond the exact test and genuine focused lock")
    focused_path = evidence / "composition-lifetime.receipt.json"
    focused_ref = ref(focused_path, 4 * 1024**2)
    focused = json.loads(checked(focused_path, focused_ref, 4 * 1024**2))
    require(focused["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"
            and focused["lifetime"]["status"] == focused["status"]
            and focused["lifetime"]["origin"] == value["unmodifiedFiveReuse"]["origin"]
            and focused["lifetime"]["testsExecutedHere"] == 0
            and focused["lifetime"]["focusedResolverExecutedHere"] is False
            and focused["allKnownGroupsClosed"] is True
            and focused["lifetime"]["source"] == source,
            "Current admission of the actual unmodified focused result is missing")
    lock_pin = focused["lifetime"]["packageLockAfter"]
    require(sdk_rows[platform_lock]["sha256"] == lock_pin["sha256"]
            and sdk_rows[platform_lock]["bytes"] == lock_pin["bytes"],
            "Compiled Platform lock does not match the genuine focused resolver")
    lock = json.loads(checked(lock_pin["path"], lock_pin, 1024**2))
    require(len(lock["pins"]) == len(value["lifetimePackage"]["resolvedPins"]) == 6
            and {row["identity"]: row for row in lock["pins"]} ==
                {row["identity"]: row for row in value["lifetimePackage"]["resolvedPins"]},
            "Compiled SDK dependency closure changed")
    for name, row in sdk_rows.items():
        require(whole(ROOT / name, 8 * 1024**2) ==
                {key: row[key] for key in ("bytes", "sha256")},
                "A compiled SDK input changed before export: " + name)
    paired = evidence / "paired-product"
    require(physical(os.environ["SPLIT_EVIDENCE"]) == paired,
            "Paired export must retain the original paired evidence directory")
    receipt_path = paired / "acceptance.json"
    receipt_ref = ref(receipt_path, 4 * 1024**2)
    receipt = json.loads(checked(receipt_path, receipt_ref, 4 * 1024**2))
    require(receipt["sha"] == source["commit"]
            and receipt["test_scope"] == "cross_product"
            and receipt["mini_build"] == "EXECUTED_PASS"
            and receipt["build_commands"]["mini_build"] == {
                "log": "mini-build.log",
                "command_id": receipt["build_commands"]["mini_build"]["command_id"],
                "status": "completed", "completion_recorded": True,
                "exit": 0, "observed_returncode": 0},
            "The actual original MiniApps build did not complete successfully")
    owner_pin = binding["pairedOwnerCommand"]
    require(physical(owner_pin["path"]) ==
            evidence / "composition-metadata-v1-original-current-cross-product3.command.json",
            "Unexpected paired owner command")
    owned = metadata_v1_paired_owner_receipt(owner_pin, value["metadataResourceActivationV1"])
    if owned["exitCode"] == 0:
        require(receipt["status"] == "EXECUTED_PASS" and receipt["ui"] == "EXECUTED_PASS"
                and receipt["summary"]["passedTests"] == 3
                and receipt["summary"].get("failedTests", 0) == 0
                and receipt["summary"].get("skippedTests", 0) == 0,
                "A successful paired owner needs its exact three actual passes")
    else:
        require(receipt["status"] != "EXECUTED_PASS",
                "A failed paired command cannot acquire aggregate success")
    commands_path = paired / "commands.jsonl"
    commands_ref = ref(commands_path, 4 * 1024**2)
    commands = [json.loads(line) for line in
                checked(commands_path, commands_ref, 4 * 1024**2).decode().splitlines()]
    build = [row for row in commands if row.get("log") == "mini-build.log"]
    require(len(build) == 1 and build[0]["exit"] == 0, "Original MiniApps build command is ambiguous")
    build = build[0]
    expected = ["xcodebuild", "-project", "AI_HLY.xcodeproj",
        "-destination", "platform=iOS Simulator,id=" + receipt["simulator"],
        "-parallel-testing-enabled", "NO", "-derivedDataPath", os.environ["SPLIT_DERIVED_DATA"],
        "-clonedSourcePackagesDirPath", str(ROOT / "build/SourcePackages"),
        "-skipPackagePluginValidation", "-skipMacroValidation",
        "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
        "-scheme", "HanlinMiniApps", "build",
        "-resultBundlePath", str(paired / "MiniBuild.xcresult")]
    require(build["argv"] == expected, "Original paired MiniApps compiler argv changed")
    build_log = paired / "mini-build.log"
    build_ref = ref(build_log)
    require(build["sha256"] == build_ref["sha256"], "Original successful build log changed")
    events_path = paired / "command-events.jsonl"
    events_ref = ref(events_path, 16 * 1024**2)
    events = [json.loads(line) for line in
              checked(events_path, events_ref, 16 * 1024**2).decode().splitlines()]
    terminal = [row for row in events if row.get("log") == "mini-build.log"
                and row.get("completion_recorded") is True]
    require(len(terminal) == 1 and terminal[0]["command_id"] ==
                receipt["build_commands"]["mini_build"]["command_id"]
            and terminal[0]["argv"] == expected and terminal[0]["status"] == "completed"
            and terminal[0]["exit"] == terminal[0]["observed_returncode"] == 0,
            "The actual compiler terminal event is missing or inconsistent")
    runtimes = [row for row in commands if row.get("log") == "runtimes.json"]
    require(len(runtimes) == 1 and runtimes[0]["exit"] == 0
            and runtimes[0]["argv"] == ["xcrun", "simctl", "list", "runtimes", "-j"],
            "Actual simulator runtime observation is missing")
    runtimes_path = paired / "runtimes.json"
    runtimes_ref = ref(runtimes_path, 4 * 1024**2)
    require(runtimes_ref["sha256"] == runtimes[0]["sha256"], "Runtime observation changed")
    selected = [row for row in json.loads(checked(runtimes_path, runtimes_ref, 4 * 1024**2))["runtimes"]
                if row["identifier"] == receipt["runtime"]]
    require(len(selected) == 1 and "arm64" in selected[0]["supportedArchitectures"]
            and selected[0]["version"] == receipt["simulator_runtime_selection"]["runtime_version"],
            "The actual selected runtime does not support the emitted native architecture")
    identity = {"commit": source["commit"], "tree": source["tree"],
        "originKind": "paired-product", "physicalScope": before["physicalScope"],
        "tracked_file_sha256": {name: row["sha256"] for name, row in before["rows"].items()},
        "sourceBefore": binding["sourceBefore"], "sourceAfter": binding["sourceAfter"],
        "generatedOverrides": before["generatedOverrides"],
        "generatedInputIdentities": before["generatedInputIdentities"],
        "resolvedXcodeLock": binding["resolvedLock"],
        "completeSDK": {"files": 1025, "rows": sdk_rows,
            "logicalBytes": sum(row["bytes"] for row in sdk_rows.values()),
            "consumerOriginal": {key: original[key] for key in ("repository", "gitBlob", "bytes", "sha256")},
            "consumerRevision": imported["revision"], "consumerMarkerSHA256": imported["markerSHA256"],
            "differencePaths": differences,
            "onlyPermittedDifferences": sorted([platform_lock, fixture["path"]]),
            "repositorySourceComparison": repository_join,
            "testFixtureDifference": {"path": fixture["path"], "before": fixture["before"],
                                      "after": fixture["after"], "mode": fixture["mode"]},
            "physicalRowsEqualToImported": 1025 - len(differences),
            "physicalRowsDifferentFromImported": len(differences),
            "full1025EqualityClaimed": False,
            "genuineFocusedLock": lock_pin, "focusedReceipt": focused_ref,
            "focusedAcceptanceOrigin": focused["lifetime"]["origin"],
            "originalFocusedResolvedLock": focused["lifetime"]["acceptedOriginalResolvedLock"],
            "focusedTestsExecutedHere": 0, "focusedResolverExecutedHere": False,
            "productionAndResourceDifferences": []}}
    return {"identity": identity, "sourceCommit": source["commit"], "buildLog": build_ref,
        "sdk": selected[0]["version"], "runtime": runtimes_ref,
        "origin": {"kind": "paired-product", "standaloneNativeReceiptSynthesized": False,
            "binding": binding_ref, "pairedReceipt": receipt_ref,
            "pairedOwnerCommand": owner_pin, "commands": commands_ref, "commandEvents": events_ref,
            "miniBuild": build, "miniBuildTerminal": terminal[0],
            "pairedAggregateStatus": receipt["status"], "pairedUIStatus": receipt["ui"],
            "pairedSummary": receipt.get("summary"), "sourceBefore": binding["sourceBefore"],
            "sourceAfter": binding["sourceAfter"]}}



def metadata_v1_observe_python_children(action, audit_path, maximum, admit):
    """Record actual Popen children, including a rejected/partially completed guard.

    The original Popen receives exactly the original positional/keyword arguments
    and returns its real process object. No command, stdin, cwd, environment or
    return value is rewritten. The original owner still supervises descendants.
    """
    import subprocess
    require(type(maximum) is int and 0 < maximum <= 13, "Finite original guard child limit required")
    original_popen, processes, rows = subprocess.Popen, [], []
    outcome = "RAISED"
    def observed(*args, **kwargs):
        argv = args[0] if args else kwargs.get("args")
        require(isinstance(argv, (list, tuple)) and argv and all(isinstance(x, str) for x in argv),
                "Guard child requires a literal argv vector")
        require(len(rows) < maximum and admit(list(argv)), "Unexpected or excess guard child command")
        row = {"argv": list(argv), "cwd": str(kwargs.get("cwd") or Path.cwd()),
               "started": False, "pid": None, "returncode": None, "closed": False}
        rows.append(row)
        try:
            process = original_popen(*args, **kwargs)
        except BaseException as error:
            row["launchError"] = {"type": type(error).__name__, "message": str(error)}
            raise
        row.update(started=True, pid=process.pid)
        processes.append((process, row))
        return process
    subprocess.Popen = observed
    try:
        result = action()
        outcome = "RETURNED"
    finally:
        subprocess.Popen = original_popen
        for process, row in processes:
            row["returncode"] = process.poll()
            row["closed"] = row["returncode"] is not None
        audit = {"schema": METADATA_V1_SCHEMA, "operation": outcome,
            "maximumChildren": maximum, "commandInvocationCount": len(rows),
            "actualStartedChildren": sum(row["started"] for row in rows),
            "allStartedChildrenClosed": all(row["closed"] for row in rows if row["started"]),
            "commands": rows, "argvOrEnvironmentRewritten": False,
            "descendantClosureAuthority": "Original owner and original bounded descendant monitor"}
        reference = dump(audit_path, audit)
    require(audit["allStartedChildrenClosed"], "An original guard child remains unclosed")
    return result, reference, audit


def metadata_v1_qualification_cli(argv):
    """Execute the whole immutable CLI entrypoint under a read-only child recorder."""
    import runpy
    evidence = physical(ROOT / "build/app-split-evidence")
    roles = json.loads(checked(evidence / "metadata-v1-source-roles.json", ref(evidence / "metadata-v1-source-roles.json")))
    payload = physical(roles["roots"]["payload"])
    script = payload / "Scripts/ProductSplit/sdk06_metadata_resources_v1.py"
    require(len(argv) >= 2 and argv[0] == str(script) and argv[1] == "qualify-prepared"
            and roles["source"]["payloadCommit"] == METADATA_V1_PAYLOAD
            and roles["source"]["commit"] == os.environ["GITHUB_SHA"],
            "Only the explicitly bound whole d16 CLI may run under this recorder")
    cfg = json.loads(SPEC.read_text())["metadataResourceActivationV1"]
    checked(script, cfg["payloadQualificationFiles"]["Scripts/ProductSplit/sdk06_metadata_resources_v1.py"])
    def execute():
        prior = list(sys.argv)
        sys.argv = list(argv)
        try:
            try:
                runpy.run_path(str(script), run_name="__main__")
            except SystemExit as error:
                require(type(error.code) is int, "The original qualifier must return its literal integer exit code")
                return error.code
            return 0
        finally:
            sys.argv = prior
    prefix = ["git", "-c", "safe.directory=" + str(payload), "-C", str(payload)]
    code, _, audit = metadata_v1_observe_python_children(execute,
        evidence / "metadata-v1-qualifier-command-audit.json", 6,
        lambda command: command[:5] == prefix and command[5] in
            ("rev-parse", "diff", "status", "cat-file"))
    if code == 0:
        require(audit["commandInvocationCount"] == audit["actualStartedChildren"] == 6
                and all(row["returncode"] == 0 for row in audit["commands"]),
                "A successful qualifier must retain all six actual closed Git children")
    return code



# Versioned current SDK/Host producer admission. Historical v1 remains intact.
METADATA_CURRENT_SCHEMA = "hanlin-sdk06-current-sdk-host-v2"
METADATA_CURRENT_ACCOUNTING = "hanlin-sdk06-current-host-71-v2"
METADATA_CURRENT_BASE = "f67b2ad3f237a9a204570c5a06954a41cecb99f5"
METADATA_CURRENT_BASE_TREE = "03f0040fd6883fbcb0851fd6c30adadc904e0722"
METADATA_CURRENT_PREVIOUS_BASE = "575d8c4d21e89bdafd332c5a0fcf79e465abc971"
METADATA_CURRENT_PREVIOUS_BASE_TREE = "b069e2ae99c91df987d610e1aac158e949065da5"
METADATA_CURRENT_POLICY_SHA256 = "990d320a3da8f8b0c193baf91ffbbac37f4ef16d2c408c17c3996fcdb858b7ab"
METADATA_CURRENT_PATHS = (
    ".github/workflows/validate-app-split.yml",
    "Scripts/ProductSplit/sdk_mini_composition.py",
    "Scripts/ProductSplit/sdk_mini_composition_inputs.json",
    "Scripts/Runtime/current_preparation_reuse.py",
    "Scripts/Runtime/Tests/test_current_preparation_reuse.py",
)


def metadata_current_policy(value):
    cfg = value["metadataResourceActivationV1"]
    metadata_v1_full20_policy(cfg)
    metadata_v1_consumer_correction(cfg)
    policy = cfg["currentSDKHostRefreshV1"]
    raw = json.dumps(policy, ensure_ascii=False, sort_keys=True,
                     separators=(",", ":")).encode()
    require(hashlib.sha256(raw).hexdigest() == METADATA_CURRENT_POLICY_SHA256,
            "The complete reviewed current Host producer policy changed")
    require(policy["schema"] == METADATA_CURRENT_SCHEMA
            and policy["parentCommit"] == METADATA_CURRENT_BASE
            and policy["parentTree"] == METADATA_CURRENT_BASE_TREE
            and set(policy["controlPaths"]) == set(METADATA_CURRENT_PATHS)
            and len(policy["controlPaths"]) == 5,
            "Only the exact five-control current producer successor is admitted")
    for name, pin in policy["originalProducers"].items():
        body = checked(ROOT / name, pin, 1024**2)
        require(hashlib.sha1(b"blob " + str(len(body)).encode() + b"\0" + body).hexdigest()
                == pin["gitBlob"], "Original producer Git body changed: " + name)
    correction = cfg["currentConsumerCorrection"]
    require(whole(ROOT / correction["path"], 1024**2) ==
            {key: correction["after"][key] for key in ("bytes", "sha256")},
            "The inherited exact consumer import changed")
    return policy


def metadata_current_schedule_step(policy, index, label, seconds, child_debit):
    route = policy["accounting"]
    require(type(index) is int and 0 <= index < 46
            and len(route["orderedDirectLabels"]) == len(set(route["orderedDirectLabels"])) == 46
            and route["orderedDirectLabels"][index] == label
            and type(seconds) is int and seconds == route["timeoutSecondsByLabel"][label]
            and type(child_debit) is int and child_debit == route["guardChildren"].get(label, 0),
            "Only the exact ordered current call, deadline and guard allocation are admitted")
    return {"label": label, "timeoutSeconds": seconds, "chargedCalls": 1 + child_debit}


def metadata_current_budget(direct, guard_children, requested=1):
    require(all(type(number) is int and number >= 0 for number in (direct, guard_children, requested))
            and direct <= 46 and guard_children <= 25 and (requested == 0 or direct < 46)
            and direct + guard_children + requested <= 71
            and direct <= 80 and direct + guard_children + requested <= 82,
            "The current46/25/71 allocation and original80/82 ceilings are finite")
    return direct + guard_children + requested


def metadata_current_identity_arguments():
    return metadata_v1_identity_arguments() + [
        METADATA_CURRENT_PREVIOUS_BASE + "^{tree}", METADATA_CURRENT_PREVIOUS_BASE + "^@",
        METADATA_CURRENT_BASE + "^{tree}", METADATA_CURRENT_BASE + "^@"]


def metadata_current_identity(values, changes, expected_head):
    require(re.fullmatch(r"[0-9a-f]{40}", expected_head or "") is not None
            and len(values) == 20 and values[0] == expected_head
            and expected_head not in (METADATA_CURRENT_BASE, METADATA_CURRENT_PREVIOUS_BASE, METADATA_V1_SUCCESSOR_BASE,
                METADATA_V1_CONTROL_BASE, METADATA_V1_ACCOUNTING_BASE,
                METADATA_V1_ACTIVATION_BASE, METADATA_V1_PAYLOAD, METADATA_V1_DONOR)
            and re.fullmatch(r"[0-9a-f]{40}", values[1]) is not None
            and values[2] == METADATA_CURRENT_BASE
            and values[3] == METADATA_V1_PAYLOAD_TREE
            and values[4] == "5e78c697d77ef5cea5104abd0dc4d46635b2adf3"
            and values[5] == "a1299db2cf317e5b0c112301e5a5e4c04075015f"
            and values[6] == "f9e7c11a8557dfa1e2caefafd77752c9f66452ed"
            and values[7] == METADATA_V1_CONTROL_BASE_TREE
            and values[8] == METADATA_V1_ACCOUNTING_BASE
            and values[9] == METADATA_V1_DONOR
            and values[10] == METADATA_V1_ACTIVATION_BASE_TREE
            and values[11] == METADATA_V1_PAYLOAD
            and values[12] == METADATA_V1_ACCOUNTING_BASE_TREE
            and values[13] == METADATA_V1_ACTIVATION_BASE
            and values[14] == METADATA_V1_SUCCESSOR_BASE_TREE
            and values[15] == METADATA_V1_CONTROL_BASE
            and values[16] == METADATA_CURRENT_PREVIOUS_BASE_TREE
            and values[17] == METADATA_V1_SUCCESSOR_BASE
            and values[18] == METADATA_CURRENT_BASE_TREE
            and values[19] == METADATA_CURRENT_PREVIOUS_BASE,
            "Actual current/f67/575d/3d6/d2d/07d3/4cec/d16/5e78/bfdf lineage differs")
    require(sorted(changes) == sorted("M\t" + name for name in METADATA_CURRENT_PATHS),
            "Only the five recovery controls may change from actual f67")
    return {"commit": values[0], "tree": values[1], "parent": values[2],
            "parentTree": values[18], "parentParent": values[19],
            "originalCurrentProducerBaseTree": values[16],
            "consumerCorrectionBaseTree": values[14],
            "controlBaseTree": values[7], "controlBaseParent": values[8],
            "activationBaseTree": values[10], "activationBaseParent": values[11],
            "accountingBaseTree": values[12], "accountingBaseParent": values[13],
            "payloadCommit": METADATA_V1_PAYLOAD, "payloadTree": METADATA_V1_PAYLOAD_TREE,
            "donorCommit": METADATA_V1_DONOR, "schema": METADATA_CURRENT_SCHEMA,
            "accountingRevision": METADATA_CURRENT_ACCOUNTING,
            "historyRevision": METADATA_V1_HISTORY_REVISION,
            "consumerCorrectionRevision": METADATA_V1_CONSUMER_REVISION,
            "historicalFull20Revision": METADATA_V1_FULL20_REUSE}


def metadata_current_sdk_join(old, current, documents, cfg):
    correction = metadata_v1_consumer_correction(cfg)
    names = cfg["currentSDKHostRefreshV1"]["preparedDocumentationPaths"]
    require(set(documents) == set(names) and len(names) == len(set(names)) == 4,
            "Exactly four real current documentation outputs are required")
    maps = []
    for sdk in (old, current):
        rows = sdk["sourceInputs"]
        require(len(rows) == 404 and all(set(row) == {"path", "sha256"}
                and isinstance(row["path"], str)
                and re.fullmatch(r"[0-9a-f]{64}", row["sha256"]) for row in rows),
                "Complete original SDK404 source inventory required")
        selected = {row["path"]: row["sha256"] for row in rows}
        require(len(selected) == 404
                and hashlib.sha256(json.dumps(rows, ensure_ascii=False,
                    separators=(",", ":")).encode()).hexdigest() == sdk["inputSHA256"],
                "Whole SDK source inventory or its original digest differs")
        maps.append(selected)
    before, after = maps
    require(set(before) == set(after)
            and set(names).issubset(before)
            and before[correction["path"]] == correction["before"]["sha256"]
            and after[correction["path"]] == correction["after"]["sha256"]
            and old["inputSHA256"] != current["inputSHA256"],
            "The SDK must bind both exact consumer images and a genuinely new fingerprint")
    allowed = set(names) | {correction["path"]}
    for name in before:
        if name in documents:
            require(after[name] == documents[name]["sha256"],
                    "Current SDK document differs from its actual producer output: " + name)
        elif name not in allowed:
            require(before[name] == after[name], "An unrelated SDK404 input changed: " + name)
    return {"files": 404, "oldInputSHA256": old["inputSHA256"],
            "currentInputSHA256": current["inputSHA256"],
            "actualChangedPaths": sorted(name for name in before if before[name] != after[name]),
            "onlyPermittedPaths": sorted(allowed), "currentConsumerCorrection": correction}


def metadata_current_catalog_relation(old_raw, current, source, policy):
    pin = policy["originalCatalog"]
    require(len(old_raw) == pin["bytes"] and hashlib.sha256(old_raw).hexdigest() == pin["sha256"],
            "The literal authenticated d2d catalog is required")
    old = json.loads(old_raw)
    require(old["state"] == "published" and old["sourceCommit"] == METADATA_V1_PAYLOAD
            and current["state"] in ("prepared", "published")
            and source["schema"] == METADATA_CURRENT_SCHEMA
            and source["parent"] == METADATA_CURRENT_BASE
            and re.fullmatch(r"[0-9a-f]{40}", source["commit"]) is not None
            and source["commit"] not in (METADATA_CURRENT_BASE, METADATA_V1_PAYLOAD)
            and current["sourceCommit"] == source["commit"],
            "Historical payload and genuine current catalog source must remain distinct")
    records = current["artifacts"] + current["supportArtifacts"]
    old_records = old["artifacts"] + old["supportArtifacts"]
    require(len(current["artifacts"]) == len(old["artifacts"]) == 15
            and len(current["supportArtifacts"]) == len(old["supportArtifacts"]) == 5
            and len({row["target"] for row in records}) == 20
            and {row["target"] for row in records} == {row["target"] for row in old_records},
            "The full fifteen-native/five-support catalog is required")
    new_node = next(row for row in records if row["target"] == "HanlinNodeHostSupport")
    old_node = next(row for row in old_records if row["target"] == "HanlinNodeHostSupport")
    require(type(new_node["bytes"]) is int and 0 < new_node["bytes"] <= 128 * 1024**2
            and re.fullmatch(r"[0-9a-f]{64}", new_node["checksum"]) is not None
            and new_node["checksum"] != old_node["checksum"]
            and set(new_node) == set(old_node)
            and {k: v for k, v in new_node.items() if k not in ("bytes", "checksum", "url")} ==
                {k: v for k, v in old_node.items() if k not in ("bytes", "checksum", "url")},
            "Only genuinely regenerated Node Host support bytes may change their record")
    expected = json.loads(old_raw)
    expected.update(state=current["state"], sourceCommit=source["commit"])
    all_expected = expected["artifacts"] + expected["supportArtifacts"]
    node = next(row for row in all_expected if row["target"] == "HanlinNodeHostSupport")
    node.update(bytes=new_node["bytes"], checksum=new_node["checksum"])
    identity = hashlib.sha256(json.dumps({row["target"]: row["checksum"] for row in all_expected},
        sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    expected["contentSHA256"] = identity
    expected["releaseTag"] = "sdk-native-v1-" + identity
    for row in all_expected:
        row["url"] = "https://github.com/" + old["repository"] + "/releases/download/" + \
            expected["releaseTag"] + "/" + row["archive"]
    require(current == expected and expected["releaseTag"] != old["releaseTag"]
            and sum(row["bytes"] for row in records) <= 1024**3,
            "Current full20 catalog differs beyond the exact nineteen/one relationship")
    return {"schema": METADATA_CURRENT_SCHEMA, "source": source,
            "oldCatalogSHA256": pin["sha256"], "currentReleaseTag": current["releaseTag"],
            "unchangedWholeArchives": 19, "changedArchiveTargets": ["HanlinNodeHostSupport"],
            "nativeInputSHA256": current["inputSHA256"],
            "archiveRows": [{"target": row["target"], "bytes": row["bytes"],
                             "sha256": row["checksum"]} for row in records]}


def metadata_current_prepared_join(current, previous, cfg, host):
    correction = metadata_v1_consumer_correction(cfg)
    docs = host["preparedDocumentOutputs"]
    require(set(docs) == set(cfg["currentSDKHostRefreshV1"]["preparedDocumentationPaths"])
            and set(current["rows"]) == set(previous["rows"])
            and current["count"] == previous["count"] == len(current["rows"])
            and set(current["generatedInputIdentities"]) == set(previous["generatedInputIdentities"]),
            "Complete original prepared-source membership must remain exact")
    for name, row in current["rows"].items():
        actual = {key: row[key] for key in IDENTITY_KEYS}
        old = {key: previous["rows"][name][key] for key in IDENTITY_KEYS}
        if name == correction["path"]:
            require(old == correction["before"] and actual == correction["after"],
                    "Both exact prepared consumer images are required")
        elif name in docs:
            require(actual == docs[name], "Prepared documentation differs from the genuine current producer")
        elif name not in set(METADATA_V1_CONTROL_PATHS) | set(METADATA_CURRENT_PATHS):
            require(actual == old, "An unrelated prepared product/source changed: " + name)
    require(correction["path"] in current["rows"], "The actual consumer is missing from the census")
    for name, row in current["generatedInputIdentities"].items():
        expected = docs[name] if name in docs else previous["generatedInputIdentities"][name]
        require({key: row[key] for key in IDENTITY_KEYS} ==
                {key: expected[key] for key in IDENTITY_KEYS},
                "An original generated fixture/native leaf changed: " + name)
    return {"schema": METADATA_CURRENT_SCHEMA, "currentConsumerCorrection": correction,
            "currentDocumentation": docs, "completePreparedRows": current["count"],
            "miniAppBinaryReused": False, "newNativeAcceptance": "NOT_RUN"}


def metadata_current_host_commands(head):
    old = metadata_v1_host_commands(head)
    # Original verify_metadata: binding6 + runtime5; then the original fresh
    # admission repeats binding6/runtime5 and both real SDK fingerprint reads.
    return old[:11] + old[:11] + old[11:]


def metadata_current_observe_host(action, audit_path, head):
    import subprocess
    expected = metadata_current_host_commands(head)
    require(len(expected) == 24, "Exactly twenty-four original current Host reads are required")
    original_popen, processes, rows = subprocess.Popen, [], []
    outcome = "RAISED"
    def observed(*args, **kwargs):
        argv = args[0] if args else kwargs.get("args")
        require(isinstance(argv, (list, tuple)) and len(rows) < 24
                and list(argv) == expected[len(rows)], "Unexpected or repeated current Host child")
        row = {"argv": list(argv), "cwd": str(kwargs.get("cwd") or Path.cwd()),
               "started": False, "pid": None, "returncode": None, "closed": False}
        rows.append(row)
        try:
            process = original_popen(*args, **kwargs)
        except BaseException as error:
            row["launchError"] = {"type": type(error).__name__, "message": str(error)}
            raise
        row.update(started=True, pid=process.pid)
        processes.append((process, row))
        return process
    subprocess.Popen = observed
    try:
        result = action()
        outcome = "RETURNED"
    finally:
        subprocess.Popen = original_popen
        for process, row in processes:
            row["returncode"] = process.poll()
            row["closed"] = row["returncode"] is not None
        audit = {"schema": METADATA_CURRENT_SCHEMA, "operation": outcome,
            "maximumChildren": 24, "commandInvocationCount": len(rows),
            "actualStartedChildren": sum(row["started"] for row in rows),
            "allStartedChildrenClosed": all(row["closed"] for row in rows if row["started"]),
            "commands": rows, "argvOrEnvironmentRewritten": False,
            "descendantClosureAuthority": "Original owner and original bounded descendant monitor"}
        reference = dump(audit_path, audit)
    require([row["argv"] for row in rows] == expected
            and all(row["started"] and row["closed"] and row["returncode"] == 0 for row in rows),
            "All twenty-four actual ordered current Host reads must complete and close")
    return result, reference, audit


def metadata_current_host_admission(value, context):
    policy = metadata_current_policy(value)
    cfg = value["metadataResourceActivationV1"]
    source = context["source"]
    evidence = physical(ROOT / "build/app-split-evidence")
    require(context["schema"] == METADATA_CURRENT_SCHEMA and source["schema"] == METADATA_CURRENT_SCHEMA
            and source["parent"] == METADATA_CURRENT_BASE
            and source["parentTree"] == METADATA_CURRENT_BASE_TREE
            and source["commit"] == os.environ["GITHUB_SHA"] == os.environ["SDK06_METADATA_CONTROL_SHA"],
            "Actual current Host source context differs")
    command_path = evidence / "composition-metadata-v1-current-original-host191.command.json"
    command = json.loads(checked(command_path, ref(command_path, 128 * 1024**2), 128 * 1024**2))
    require(command["argv"] == ["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"]
            and command["timeoutSeconds"] == 3600 and command["exitCode"] == 0
            and command["closed"] is True and command["signals"] == []
            and command["descendantClosure"]["closed"] is True
            and command["descendantClosure"]["failures"] == []
            and command["descendantClosure"]["processRecordAccounting"]["cumulativeLimit"] == 2048,
            "The original fresh Host producer and all witnessed descendants must actually succeed and close")
    checked(evidence / "composition-metadata-v1-current-original-host191.log", command["original"], 128 * 1024**2)
    reader = load_module(ROOT / "Scripts/Runtime/host_test_proof_sdk_mini.py", "current_original_host191")
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    metadata = json.loads(checked(metadata_path, ref(metadata_path), 1024**2))
    executed_path = evidence / "host-test-evidence.json"
    executed = json.loads(checked(executed_path, ref(executed_path, 4 * 1024**2), 4 * 1024**2))
    verification = reader.verify_metadata(metadata_path)
    binding = reader.current_binding()
    require(verification["status"] == executed["status"] == metadata["hostTests"] == "EXECUTED_PASS"
            and executed["executedCurrentHostTests"] is True and executed["cohort"] == "sdk-mini-191-v1"
            and binding == executed["currentSourceBinding"]
            and binding["sourceCommit"] == source["commit"] and binding["sourceTree"] == source["tree"]
            and binding["runID"] == os.environ["GITHUB_RUN_ID"]
            and binding["runAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
            and len(binding["sourceInputs"]) == 151,
            "Genuine current Host151 and original fresh199 execution are required")
    for name, count in (("host", 191), ("lifecycle", 7), ("relocatedCLI", 1)):
        require(executed["results"][name]["counts"]["tests"] == count,
                "An original fresh Host cohort changed")
    runtime = reader.runtime()
    require(runtime == executed["runtime"] == context["historicalHost"]["runtime"]
            and binding["sourceInputs"] == context["historicalHost"]["currentSourceBinding"]["sourceInputs"],
            "Actual original runtime and unchanged Host151 domain must join")
    archive, shipping = ROOT / "build/runtime-host/RuntimeHostResources.zip", ROOT / "AI_HLY/RuntimeHostResources.zip"
    archive_ref, shipping_ref = ref(archive, 128 * 1024**2), ref(shipping, 128 * 1024**2)
    require({k: archive_ref[k] for k in ("bytes", "sha256")} ==
            {k: shipping_ref[k] for k in ("bytes", "sha256")}
            and archive_ref["sha256"] == metadata["archiveSha256"]
            and archive_ref["sha256"] != value["preparationEvidenceReuse"]["completedHostReuse"]["hostArchive"]["sha256"],
            "The current generated archive must join its metadata and shipping copy, without stale reuse")
    validator = load_module(ROOT / "Scripts/Runtime/runtime_host_archive.py", "current_original_archive_validator")
    fingerprint = validator.input_hash(ROOT / reader.HOST, json.dumps(runtime["node"]))
    require(fingerprint == metadata["sourceInputsHash"]
            and not validator.validate_archive(archive, ROOT / reader.HOST, check_sources=True),
            "The unchanged original Host source/archive equality refused the new package")
    old_pin = value["preparationEvidenceReuse"]["completedHostReuse"]["sdkManifest"]
    old_raw = checked(context["originalSDKManifest"]["path"], old_pin, 16 * 1024**2)
    old = json.loads(old_raw)
    generated = {}
    with zipfile.ZipFile(archive) as packed:
        require(len(packed.namelist()) == len(set(packed.namelist())), "Duplicate current Host archive members")
        body = packed.read("MiniAppSDK/miniapp-sdk.json")
        require(len(body) <= 16 * 1024**2, "Bounded whole current SDK manifest required")
        sdk = json.loads(body)
        for name in policy["preparedDocumentationPaths"]:
            content = (ROOT / name).read_bytes()
            require(len(content) <= 8 * 1024**2 and content == packed.read("MiniAppSDK/" + name),
                    "Current generated document differs from its real packed bytes")
            generated[name] = {"bytes": len(content), "sha256": hashlib.sha256(content).hexdigest(),
                "gitBlob": hashlib.sha1(b"blob " + str(len(content)).encode() + b"\0" + content).hexdigest(),
                "mode": "100755" if (ROOT / name).stat().st_mode & 0o111 else "100644"}
            require(generated[name]["mode"] ==
                    value["preparationEvidenceReuse"]["generatedSourceOutputs"][name]["mode"],
                    "An original generated documentation mode changed")
        joined = metadata_current_sdk_join(old, sdk, generated, cfg)
        reader.same_sdk(old, sdk)
        for row in sdk["sourceInputs"]:
            require(whole(ROOT / row["path"], 8 * 1024**2)["sha256"] == row["sha256"],
                    "A current SDK404 source body differs from the actual new package: " + row["path"])
    require(json.loads((ROOT / "docs/miniapp-sdk/source-inventory.json").read_bytes())["sourceCommit"]
            == source["commit"], "Current documentation must retain its genuine current source identity")
    manifest = evidence / "consumer-host-refresh-v1/miniapp-sdk.current.original.json"
    create(manifest, body)
    return {"status": "EXECUTED_PASS", "schema": METADATA_CURRENT_SCHEMA,
        "origin": {"repository": os.environ["GITHUB_REPOSITORY"], "sourceCommit": source["commit"],
            "sourceTree": source["tree"], "runID": os.environ["GITHUB_RUN_ID"],
            "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"]},
        "currentSourceCommit": source["commit"], "currentSourceTree": source["tree"],
        "currentSourceBinding": binding, "runtime": runtime, "counts": verification["counts"],
        "executedCurrentHostTests": True, "currentArchive": archive_ref,
        "sourceInputsHash": fingerprint, "packedArchiveValidation": "EXECUTED_PASS",
        "packedJitless": "EXECUTED_PASS", "originalCommand": ref(command_path, 128 * 1024**2),
        "originalLog": ref(evidence / "composition-metadata-v1-current-original-host191.log", 128 * 1024**2),
        "originalEvidence": ref(executed_path, 4 * 1024**2), "originalMetadata": ref(metadata_path),
        "originalSDKManifest": ref(manifest, 16 * 1024**2), "sdkInputCount": 404,
        "sdkInputSHA256": sdk["inputSHA256"], "currentSDKSourceJoin": joined,
        "preparedDocumentOutputs": generated, "historicalEvidenceRewritten": False,
        "nativeFrameworkCompilation": False, "currentAppABIOrDeviceAcceptance": "NOT_RUN"}


def metadata_current_host_admit():
    import subprocess
    value, _ = configuration()
    evidence = physical(ROOT / "build/app-split-evidence")
    context_path = evidence / "metadata-current-host-context.json"
    context = json.loads(checked(context_path, ref(context_path, 4 * 1024**2), 4 * 1024**2))
    streams, counts = {}, {}
    original_output = subprocess.check_output
    def observed_output(argv, *args, **kwargs):
        raw = original_output(argv, *args, **kwargs)
        executable = Path(argv[0]).name
        if executable in ("sw_vers", "xcodebuild"):
            body = raw.encode() if isinstance(raw, str) else raw
            require(len(body) <= 4096, "Bounded original runtime observation required")
            path = evidence / ("metadata-current-" + executable + ".log")
            counts[executable] = counts.get(executable, 0) + 1
            require(counts[executable] <= 2, "Unexpected repeated runtime observation")
            if executable not in streams:
                create(path, body)
                streams[executable] = ref(path)
            else:
                require(checked(path, streams[executable]) == body, "Runtime changed between original current reads")
        return raw
    subprocess.check_output = observed_output
    try:
        host, audit_ref, audit = metadata_current_observe_host(
            lambda: metadata_current_host_admission(value, context),
            evidence / "metadata-current-host-command-audit.json", context["source"]["commit"])
    finally:
        subprocess.check_output = original_output
    require(counts == {"sw_vers": 2, "xcodebuild": 2}, "Both original runtime observations must be retained twice")
    return {"schema": METADATA_CURRENT_SCHEMA, "host": host, "actualChildCommands": audit["commands"],
            "childAudit": audit_ref, "originalRuntimeStreams": streams,
            "nativeTestsExecuted": 0, "hostTestsExecuted": 199,
            "historicalPayloadSource": METADATA_V1_PAYLOAD, "consumerSource": context["source"]["commit"]}


def metadata_current_host_sources(host, value):
    metadata_current_policy(value)
    require(host["schema"] == METADATA_CURRENT_SCHEMA and host["status"] == "EXECUTED_PASS"
            and host["executedCurrentHostTests"] is True
            and host["currentSourceCommit"] == os.environ["GITHUB_SHA"],
            "Current actual Host execution binding is required")
    for name, pin in host["currentSourceBinding"]["sourceInputs"].items():
        require(whole(ROOT / name, 8 * 1024**2) == pin, "Current Host151 source changed: " + name)
    manifest = json.loads(checked(host["originalSDKManifest"]["path"],
                                host["originalSDKManifest"], 16 * 1024**2))
    require(len(manifest["sourceInputs"]) == 404 and manifest["inputSHA256"] == host["sdkInputSHA256"],
            "The actual current SDK manifest changed")
    for row in manifest["sourceInputs"]:
        require(whole(ROOT / row["path"], 8 * 1024**2)["sha256"] == row["sha256"],
                "Current SDK404 source changed: " + row["path"])
    for name in ("AI_HLY/RuntimeHostResources.zip", "build/runtime-host/RuntimeHostResources.zip"):
        require(whole(ROOT / name, 128 * 1024**2) ==
                {k: host["currentArchive"][k] for k in ("bytes", "sha256")},
                "Current materialized Host changed after its real admission")
    return manifest


def metadata_current_paired_export_origin(binding_path):
    """Bind actual current Host/catalog proof before the unchanged compiled1025 guards."""
    import subprocess
    value, cfg = configuration()
    policy = metadata_current_policy(value)
    evidence = physical(ROOT / "build/app-split-evidence")
    expected_binding = evidence / "composition-companion-export-binding.json"
    require(physical(binding_path) == expected_binding, "Unexpected paired export binding path")
    binding_ref = ref(expected_binding, 4 * 1024**2)
    binding = json.loads(checked(expected_binding, binding_ref, 4 * 1024**2))
    source = binding["source"]
    require(os.environ.get("SDK06_METADATA_RESOURCES_V1") == "1"
            and os.environ.get("SDK06_CURRENT_HOST_REVISION") == METADATA_CURRENT_SCHEMA
            and binding["activationSchema"] == METADATA_CURRENT_SCHEMA
            and binding["schemaVersion"] == 1 and binding["originKind"] == "paired-product"
            and binding["runID"] == os.environ["GITHUB_RUN_ID"]
            and binding["runAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
            and source["commit"] == os.environ["SDK06_METADATA_CONTROL_SHA"] == os.environ["GITHUB_SHA"],
            "Current companion activation/source/run must be explicitly bound")
    argv = metadata_current_identity_arguments()
    raw, child_audit_ref, child_audit = metadata_v1_observe_python_children(
        lambda: subprocess.check_output(argv, cwd=ROOT, timeout=30),
        evidence / "metadata-v1-companion-command-audit.json", 1, lambda command: command == argv)
    require(child_audit["actualStartedChildren"] == 1
            and child_audit["commands"][0]["returncode"] == 0, "Actual companion Git identity read failed")
    observed = metadata_current_identity(raw.decode().splitlines(),
        ["M\t" + name for name in METADATA_CURRENT_PATHS], os.environ["SDK06_METADATA_CONTROL_SHA"])
    require(all(source[key] == val for key, val in observed.items())
            and source["sourceBaseCommit"] == value["sourceBaseCommit"]
            and source["sourceBaseTree"] == value["sourceBaseTree"],
            "Actual current consumer HEAD changed after activation admission")
    qualification = json.loads(checked(binding["nativeQualification"]["path"], binding["nativeQualification"]))
    require(qualification["schema"] == METADATA_CURRENT_SCHEMA
            and qualification["status"] == "CURRENT_HOST_FULL20_PUBLISHED_AND_INSTALLED"
            and qualification["source"] == source and qualification["producerExecutedHere"] is True
            and qualification["hostTestsExecutedHere"] == 199
            and qualification["qualifierExecutedHere"] is False
            and qualification["frameworkConstructionRequested"] is False
            and qualification["historicalPayloadSource"] == METADATA_V1_PAYLOAD
            and qualification["oldOverall"] == "FAIL",
            "The real current producer/final installer and literal historical origin must remain distinct")
    host_pin = qualification["freshHostAdmission"]
    admission = json.loads(checked(host_pin["path"], host_pin, 4 * 1024**2))
    require(admission["schema"] == METADATA_CURRENT_SCHEMA and admission["hostTestsExecuted"] == 199
            and admission["consumerSource"] == source["commit"]
            and len(admission["actualChildCommands"]) == 24
            and all(row["started"] and row["closed"] and row["returncode"] == 0
                    for row in admission["actualChildCommands"]),
            "The actual complete fresh Host admission is required")
    host = admission["host"]
    metadata_current_host_sources(host, value)
    old_pin = qualification["historicalCatalog"]
    old_raw = checked(old_pin["path"], policy["originalCatalog"])
    prepared_pin, published_pin = qualification["preparedCatalog"], qualification["publishedCatalog"]
    prepared = json.loads(checked(prepared_pin["path"], prepared_pin))
    published = json.loads(checked(published_pin["path"], published_pin))
    require(prepared["state"] == "prepared" and published["state"] == "published"
            and {k: v for k, v in prepared.items() if k != "state"} ==
                {k: v for k, v in published.items() if k != "state"}
            and metadata_current_catalog_relation(old_raw, prepared, source, policy) ==
                qualification["catalogRelation"],
            "The current full20 catalog must keep its authentic nineteen/one relationship")
    contexts = [json.loads(checked(qualification["exportSourceContext"][phase]["path"],
                                  qualification["exportSourceContext"][phase], 4 * 1024**2))
                for phase in ("before", "after")]
    require(contexts[0] == contexts[1] and contexts[0]["source"] == source
            and contexts[0]["exportInputFiles"] == len(contexts[0]["files"]) == 559
            and contexts[0]["currentHostArchive"] == host["currentArchive"]
            and contexts[0]["sdkInputSHA256"] == host["sdkInputSHA256"],
            "The complete genuine current559 export source context changed")
    for name, pin in contexts[0]["files"].items():
        require(whole(ROOT / name, 8 * 1024**2) == {k: pin[k] for k in ("bytes", "sha256")},
                "A current exporter source changed before compiled export: " + name)
    dump(evidence / "metadata-v1-companion-git-read.json",
         {"argv": argv, "cwd": str(ROOT), "stdoutSHA256": hashlib.sha256(raw).hexdigest(),
          "values": raw.decode().splitlines(), "actualReadOnlyGitCommands": 1})
    snapshots = []
    for key, name in (("sourceBefore", "composition-before-paired-whole-source.json"),
                      ("sourceAfter", "composition-after-paired-whole-source.json")):
        pin = binding[key]
        require(physical(pin["path"]) == evidence / name, "Unexpected paired source snapshot")
        snapshot = json.loads(checked(pin["path"], pin, 4 * 1024**2))
        require(snapshot["head"] == source["commit"]
                and snapshot["sourceBaseCommit"] == source["sourceBaseCommit"]
                and snapshot["sourceBaseTree"] == source["sourceBaseTree"]
                and snapshot["count"] == len(snapshot["rows"])
                and snapshot["resolvedXcodeLock"] == binding["resolvedLock"],
                "Paired source snapshot identity differs")
        snapshots.append(snapshot)
    before, after = snapshots
    require(set(before["rows"]) == set(after["rows"])
            and before["generatedOverrides"] == after["generatedOverrides"]
            and before["generatedInputIdentities"] == after["generatedInputIdentities"],
            "Compiled source membership or generated-source provenance changed")
    for name, row in before["rows"].items():
        require({key: row[key] for key in IDENTITY_KEYS} ==
                {key: after["rows"][name][key] for key in IDENTITY_KEYS},
                "A compiled source input changed during paired execution: " + name)
    sdk_paths = sorted(row["path"] for row in value["sharedSourceRows"])
    require(len(sdk_paths) == len(set(sdk_paths)) == 1025, "Complete SDK input set is required")
    original = value["companionExport"]["consumerSDKOriginal"]
    raw = original["body"].encode("utf-8")
    require(len(raw) == original["bytes"] == 181326
            and hashlib.sha256(raw).hexdigest() == original["sha256"] ==
                "8bfa9f1bb98b3611a7f3ea74568e216c9e6a6c6c22c7fb53e54d6fdbdb82f42b"
            and hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() ==
                original["gitBlob"] == "39a3f7a0cd314a45e3e85d617052da751cee4d3d",
            "Whole original actually imported SDK record differs")
    imported = json.loads(raw)
    require(imported["revision"] == "2aeabcff4035ae1c2b2171a884e977faea7005c5"
            and imported["files"] == 1025
            and imported["markerSHA256"] ==
                "e37fdae17371773f0238f4e4bcd6975ad49b9e8410c5c265a07674cd2dc9bb90"
            and sorted(imported["fileSHA256"]) == sdk_paths,
            "Complete imported SDK membership or original marker differs")
    repository_join = fixture_source_selection(value)
    fixture = {**cfg["fixtureStartupCorrection"]["fixture"],
               "after": cfg["fixtureFamilyCorrection"]["fixture"]["after"]}
    require(imported["fileSHA256"][fixture["path"]] == fixture["before"]["sha256"],
            "The actual imported SDK test is not the preserved whole beforeimage")
    sdk_rows = {name: {key: before["rows"][name][key] for key in IDENTITY_KEYS}
                for name in sdk_paths}
    differences = [name for name in sdk_paths
                   if sdk_rows[name]["sha256"] != imported["fileSHA256"][name]]
    platform_lock = "Packages/HanlinPlatform/Package.resolved"
    require(fixture["path"] in differences
            and set(differences).issubset({platform_lock, fixture["path"]})
            and sdk_rows[fixture["path"]] == {**fixture["after"], "mode": fixture["mode"]},
            "Compiled SDK inputs differ beyond the exact test and genuine focused lock")
    focused_path = evidence / "composition-lifetime.receipt.json"
    focused_ref = ref(focused_path, 4 * 1024**2)
    focused = json.loads(checked(focused_path, focused_ref, 4 * 1024**2))
    require(focused["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"
            and focused["lifetime"]["status"] == focused["status"]
            and focused["lifetime"]["origin"] == value["unmodifiedFiveReuse"]["origin"]
            and focused["lifetime"]["testsExecutedHere"] == 0
            and focused["lifetime"]["focusedResolverExecutedHere"] is False
            and focused["allKnownGroupsClosed"] is True
            and focused["lifetime"]["source"] == source,
            "Current admission of the actual unmodified focused result is missing")
    lock_pin = focused["lifetime"]["packageLockAfter"]
    require(sdk_rows[platform_lock]["sha256"] == lock_pin["sha256"]
            and sdk_rows[platform_lock]["bytes"] == lock_pin["bytes"],
            "Compiled Platform lock does not match the genuine focused resolver")
    lock = json.loads(checked(lock_pin["path"], lock_pin, 1024**2))
    require(len(lock["pins"]) == len(value["lifetimePackage"]["resolvedPins"]) == 6
            and {row["identity"]: row for row in lock["pins"]} ==
                {row["identity"]: row for row in value["lifetimePackage"]["resolvedPins"]},
            "Compiled SDK dependency closure changed")
    for name, row in sdk_rows.items():
        require(whole(ROOT / name, 8 * 1024**2) ==
                {key: row[key] for key in ("bytes", "sha256")},
                "A compiled SDK input changed before export: " + name)
    paired = evidence / "paired-product"
    require(physical(os.environ["SPLIT_EVIDENCE"]) == paired,
            "Paired export must retain the original paired evidence directory")
    receipt_path = paired / "acceptance.json"
    receipt_ref = ref(receipt_path, 4 * 1024**2)
    receipt = json.loads(checked(receipt_path, receipt_ref, 4 * 1024**2))
    require(receipt["sha"] == source["commit"]
            and receipt["test_scope"] == "cross_product"
            and receipt["mini_build"] == "EXECUTED_PASS"
            and receipt["build_commands"]["mini_build"] == {
                "log": "mini-build.log",
                "command_id": receipt["build_commands"]["mini_build"]["command_id"],
                "status": "completed", "completion_recorded": True,
                "exit": 0, "observed_returncode": 0},
            "The actual original MiniApps build did not complete successfully")
    owner_pin = binding["pairedOwnerCommand"]
    require(physical(owner_pin["path"]) ==
            evidence / "composition-metadata-v1-original-current-cross-product3.command.json",
            "Unexpected paired owner command")
    owned = metadata_v1_paired_owner_receipt(owner_pin, value["metadataResourceActivationV1"])
    if owned["exitCode"] == 0:
        require(receipt["status"] == "EXECUTED_PASS" and receipt["ui"] == "EXECUTED_PASS"
                and receipt["summary"]["passedTests"] == 3
                and receipt["summary"].get("failedTests", 0) == 0
                and receipt["summary"].get("skippedTests", 0) == 0,
                "A successful paired owner needs its exact three actual passes")
    else:
        require(receipt["status"] != "EXECUTED_PASS",
                "A failed paired command cannot acquire aggregate success")
    commands_path = paired / "commands.jsonl"
    commands_ref = ref(commands_path, 4 * 1024**2)
    commands = [json.loads(line) for line in
                checked(commands_path, commands_ref, 4 * 1024**2).decode().splitlines()]
    build = [row for row in commands if row.get("log") == "mini-build.log"]
    require(len(build) == 1 and build[0]["exit"] == 0, "Original MiniApps build command is ambiguous")
    build = build[0]
    expected = ["xcodebuild", "-project", "AI_HLY.xcodeproj",
        "-destination", "platform=iOS Simulator,id=" + receipt["simulator"],
        "-parallel-testing-enabled", "NO", "-derivedDataPath", os.environ["SPLIT_DERIVED_DATA"],
        "-clonedSourcePackagesDirPath", str(ROOT / "build/SourcePackages"),
        "-skipPackagePluginValidation", "-skipMacroValidation",
        "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
        "-scheme", "HanlinMiniApps", "build",
        "-resultBundlePath", str(paired / "MiniBuild.xcresult")]
    require(build["argv"] == expected, "Original paired MiniApps compiler argv changed")
    build_log = paired / "mini-build.log"
    build_ref = ref(build_log)
    require(build["sha256"] == build_ref["sha256"], "Original successful build log changed")
    events_path = paired / "command-events.jsonl"
    events_ref = ref(events_path, 16 * 1024**2)
    events = [json.loads(line) for line in
              checked(events_path, events_ref, 16 * 1024**2).decode().splitlines()]
    terminal = [row for row in events if row.get("log") == "mini-build.log"
                and row.get("completion_recorded") is True]
    require(len(terminal) == 1 and terminal[0]["command_id"] ==
                receipt["build_commands"]["mini_build"]["command_id"]
            and terminal[0]["argv"] == expected and terminal[0]["status"] == "completed"
            and terminal[0]["exit"] == terminal[0]["observed_returncode"] == 0,
            "The actual compiler terminal event is missing or inconsistent")
    runtimes = [row for row in commands if row.get("log") == "runtimes.json"]
    require(len(runtimes) == 1 and runtimes[0]["exit"] == 0
            and runtimes[0]["argv"] == ["xcrun", "simctl", "list", "runtimes", "-j"],
            "Actual simulator runtime observation is missing")
    runtimes_path = paired / "runtimes.json"
    runtimes_ref = ref(runtimes_path, 4 * 1024**2)
    require(runtimes_ref["sha256"] == runtimes[0]["sha256"], "Runtime observation changed")
    selected = [row for row in json.loads(checked(runtimes_path, runtimes_ref, 4 * 1024**2))["runtimes"]
                if row["identifier"] == receipt["runtime"]]
    require(len(selected) == 1 and "arm64" in selected[0]["supportedArchitectures"]
            and selected[0]["version"] == receipt["simulator_runtime_selection"]["runtime_version"],
            "The actual selected runtime does not support the emitted native architecture")
    identity = {"commit": source["commit"], "tree": source["tree"],
        "originKind": "paired-product", "physicalScope": before["physicalScope"],
        "tracked_file_sha256": {name: row["sha256"] for name, row in before["rows"].items()},
        "sourceBefore": binding["sourceBefore"], "sourceAfter": binding["sourceAfter"],
        "generatedOverrides": before["generatedOverrides"],
        "generatedInputIdentities": before["generatedInputIdentities"],
        "resolvedXcodeLock": binding["resolvedLock"],
        "completeSDK": {"files": 1025, "rows": sdk_rows,
            "logicalBytes": sum(row["bytes"] for row in sdk_rows.values()),
            "consumerOriginal": {key: original[key] for key in ("repository", "gitBlob", "bytes", "sha256")},
            "consumerRevision": imported["revision"], "consumerMarkerSHA256": imported["markerSHA256"],
            "differencePaths": differences,
            "onlyPermittedDifferences": sorted([platform_lock, fixture["path"]]),
            "repositorySourceComparison": repository_join,
            "testFixtureDifference": {"path": fixture["path"], "before": fixture["before"],
                                      "after": fixture["after"], "mode": fixture["mode"]},
            "physicalRowsEqualToImported": 1025 - len(differences),
            "physicalRowsDifferentFromImported": len(differences),
            "full1025EqualityClaimed": False,
            "genuineFocusedLock": lock_pin, "focusedReceipt": focused_ref,
            "focusedAcceptanceOrigin": focused["lifetime"]["origin"],
            "originalFocusedResolvedLock": focused["lifetime"]["acceptedOriginalResolvedLock"],
            "focusedTestsExecutedHere": 0, "focusedResolverExecutedHere": False,
            "productionAndResourceDifferences": []}}
    return {"identity": identity, "sourceCommit": source["commit"], "buildLog": build_ref,
        "sdk": selected[0]["version"], "runtime": runtimes_ref,
        "origin": {"kind": "paired-product", "standaloneNativeReceiptSynthesized": False,
            "binding": binding_ref, "pairedReceipt": receipt_ref,
            "pairedOwnerCommand": owner_pin, "commands": commands_ref, "commandEvents": events_ref,
            "miniBuild": build, "miniBuildTerminal": terminal[0],
            "pairedAggregateStatus": receipt["status"], "pairedUIStatus": receipt["ui"],
            "pairedSummary": receipt.get("summary"), "sourceBefore": binding["sourceBefore"],
            "sourceAfter": binding["sourceAfter"]}}



if __name__ == "__main__":
    if sys.argv[1:2] == ["metadata-v1-qualifier"]:
        raise SystemExit(metadata_v1_qualification_cli(sys.argv[2:]))
    elif sys.argv[1:] == ["metadata-v1-host-admit"]:
        print(json.dumps(metadata_v1_host_admit(), sort_keys=True))
    elif sys.argv[1:] == ["metadata-current-host-admit-v1"]:
        require(os.environ.get("SDK06_CURRENT_HOST_REVISION") == METADATA_CURRENT_SCHEMA,
                "The current Host reader requires explicit current-source activation")
        print(json.dumps(metadata_current_host_admit(), sort_keys=True))
    else:
        main()
