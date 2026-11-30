#!/usr/bin/env python3
"""Finite transport of the actual closed old-schema store and its raw proof.

This module performs no network operation, child process, SQL access, test or
simulator action. The producer and receiver separately authenticate their real
GitHub run/source and original command/XCResult records.
"""
from __future__ import annotations
import io
import json
from pathlib import Path, PurePosixPath
import stat
import zipfile

from original_application_test_hooks import (
    DISK_METHODS, exact_passed_selectors, file_ref, new_file, new_json,
    read_whole, require, sha,
)

MAX_PACKED = 64 * 1024 * 1024
MAX_EXPANDED = 32 * 1024 * 1024
MAX_ROLE = 16 * 1024 * 1024
MAX_MEMBERS = 256
OLD = "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
ROLES = (
    "producer", "capture", "testResult", "unitAdmission", "testCommand",
    "testLog", "xcresultTests", "sourceBeforeTest", "sourceAfterTest", "resolvedLock",
)


def safe_name(value):
    require(isinstance(value, str) and value and "\\" not in value and "\x00" not in value,
            "Invalid transport member name")
    path = PurePosixPath(value)
    require(not path.is_absolute() and all(part not in ("", ".", "..") for part in value.split("/")),
            "Transport member escapes its owned root")
    return value


def bound(raw, expected):
    require(set(expected) >= {"bytes", "sha256"} and len(raw) == expected["bytes"]
            and sha(raw) == expected["sha256"], "Whole original transport record differs")
    return raw


def check_old_roles(values, expected):
    """Preserve raw old origin and require actual one-method execution/closure."""
    require(set(values) == set(ROLES), "All ten original old-store roles are required")
    producer = json.loads(values["producer"])
    capture = json.loads(values["capture"])
    result = json.loads(values["testResult"])
    admission = json.loads(values["unitAdmission"])
    command = json.loads(values["testCommand"])
    require(producer["schema"] == "hanlin-original-application-model-acceptance-v1"
            and producer["status"] == "PASS_ORIGINAL_APPLICATION_OLD_WRITER"
            and producer["productionSource"]["commit"] == OLD
            and producer["source"]["commit"] == expected["sourceCommit"]
            and producer["runID"] == expected["runID"]
            and producer["runAttempt"] == expected["runAttempt"],
            "The closed store was not written by the authenticated whole original4f product")
    require(producer["knownDirectGroupsClosed"] is True
            and producer["witnessedDescendantsClosed"] is True
            and producer["cleanupFailures"] == []
            and producer["simulatorCleanup"]["status"] == "DELETED",
            "The original writer producer has unresolved ownership or cleanup")
    require(capture["status"] == "CLOSED_CAPTURE_REQUIRES_ORIGINAL_OWNER_ACCEPTANCE"
            and capture["phase"] == "old-writer" and capture["process"]["absence"] == "ESRCH"
            and capture["process"]["signalsSent"] == [], "Original old-store process closure is absent")
    require(result["phase"] == "old-writer"
            and result["status"] == "PASSED_REQUIRES_SOURCE_AND_CLOSURE"
            and result["selectors"] == [DISK_METHODS["old-writer"]], "Wrong original writer selector/result")
    require(command == result["originalCommand"] and command.get("exitCode") == 0
            and command.get("closed") is True
            and command.get("descendantClosure", {}).get("closed") is True
            and command.get("descendantClosure", {}).get("failures") == [],
            "Original writer command or witnessed process closure is incomplete")
    require(command["argv"][:2] == ["xcodebuild", "test-without-building"]
            and [arg for arg in command["argv"] if arg.startswith("-only-testing:")] ==
                ["-only-testing:" + DISK_METHODS["old-writer"]], "The original writer command selected another method")
    bound(values["testLog"], command["original"])
    bound(values["xcresultTests"], result["originalXCResultTests"])
    require(exact_passed_selectors(values["xcresultTests"], [DISK_METHODS["old-writer"]]) ==
            result["methodResults"], "Original writer XCResult proof changed")
    bound(values["unitAdmission"], result["originalUnitAdmission"])
    require(admission["status"] == "ADMITTED_NOT_EXECUTED"
            and admission["context"]["source_sha"] == expected["sourceCommit"]
            and admission["context"]["run_id"] == expected["runID"]
            and admission["context"]["run_attempt"] == expected["runAttempt"]
            and admission["context"]["selectors"] == [DISK_METHODS["old-writer"]]
            and admission["products"]["host_path"].endswith("/AI_Hanlin.app"),
            "The original writer was not the genuine full original unit-test App")
    require(values["sourceBeforeTest"] == values["sourceAfterTest"],
            "The original writer's effective compiler source changed during execution")
    for role, field in (("sourceBeforeTest", "sourceBeforeTest"), ("sourceAfterTest", "sourceAfterTest"),
                        ("resolvedLock", "resolvedLock")):
        bound(values[role], producer[field])
    require(producer["focusedMethodsExecuted"] == [DISK_METHODS["old-writer"]]
            and producer["acceptedSuitesReplayed"] == [], "The producer scope is not the one original writer")
    return producer, capture


def export_closed_store(destination, roles, expected, store_helper):
    destination = Path(destination)
    destination.mkdir(mode=0o700, parents=False, exist_ok=False)
    require(set(roles) == set(ROLES), "Complete explicit old-store transport roles are required")
    values = {name: bound(read_whole(roles[name]["path"], MAX_ROLE), roles[name]) for name in ROLES}
    producer, capture = check_old_roles(values, expected)
    root = Path(capture["directory"])
    actual = store_helper.inventory(root)
    require(actual == capture["inventory"], "Actual closed old store changed before transport")
    role_rows, store_rows = [], []
    (destination / "roles").mkdir(mode=0o700)
    total = 0
    for name in ROLES:
        relative = "roles/" + name + ".original"
        ref = new_file(destination / relative, values[name])
        total += ref["bytes"]
        require(total <= MAX_EXPANDED, "Old-store transport exceeds its whole evidence bound")
        role_rows.append({"role": name, "path": relative, "original": roles[name],
                          "bytes": ref["bytes"], "sha256": ref["sha256"]})
    store_helper.copy_new(root, destination / "store", actual)
    for row in actual["entries"]:
        if row["type"] == "file":
            total += row["bytes"]
        store_rows.append({**row, "path": "store/" + row["path"]})
    require(total <= MAX_EXPANDED and len(store_rows) + len(role_rows) + 3 <= MAX_MEMBERS,
            "Old-store transport exceeds its member/expanded bounds")
    manifest = {"schema": "hanlin-original-closed-store-transport-v1",
                "status": "EXPORTED_ACTUAL_OLD_STORE_REQUIRES_AUTHENTICATED_RUN",
                "origin": expected, "productionSource": producer["productionSource"],
                "runUUID": capture["runID"], "roles": role_rows, "store": store_rows,
                "storeInventory": actual, "expandedBytes": total,
                "originalCaptureDirectory": capture["directory"],
                "claims": {"newStoreSynthesized": False, "SQLRewritten": False,
                           "laterMigrationAccepted": False, "testResultsReplayed": False}}
    return new_json(destination / "manifest.json", manifest)


def import_closed_store(artifact, expected, destination, store_helper):
    """Read one already-downloaded original ZIP; never download or retry here."""
    raw = read_whole(artifact, MAX_PACKED)
    bound(raw, expected["artifact"])
    prefix = expected["memberPrefix"]
    require(isinstance(prefix, str) and (prefix == "" or prefix.endswith("/")), "Observed original member prefix required")
    if prefix:
        safe_name(prefix[:-1])
    destination = Path(destination)
    require(not destination.exists() and destination.parent.resolve(strict=True) == destination.parent,
            "Fresh owned old-store transport destination is required")
    # Parse only the exact stable bytes authenticated above, never reopen a
    # pathname that could have changed after whole-artifact verification.
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        entries = archive.infolist()
        require(0 < len(entries) <= MAX_MEMBERS and len({entry.filename for entry in entries}) == len(entries),
                "Ambiguous or excessive original store archive membership")
        names, total = set(), 0
        for entry in entries:
            name = safe_name(entry.filename.rstrip("/"))
            require(name.casefold() not in names and entry.filename.startswith(prefix),
                    "Aliased or out-of-prefix original transport member")
            names.add(name.casefold())
            mode = entry.external_attr >> 16
            require(not entry.flag_bits & 1 and stat.S_IFMT(mode) in (0, stat.S_IFREG, stat.S_IFDIR),
                    "Encrypted, linked or special transport member is forbidden")
            total += entry.file_size
            require(total <= MAX_EXPANDED + 131072 and entry.file_size <= MAX_ROLE,
                    "Original store archive expansion exceeds its fixed bounds")
        require(archive.getinfo(prefix + "manifest.json").file_size <= 131072,
                "Original store manifest exceeds its fixed metadata bound")
        manifest_raw = archive.read(prefix + "manifest.json")
        bound(manifest_raw, expected["manifest"])
        manifest = json.loads(manifest_raw)
        require(manifest["schema"] == "hanlin-original-closed-store-transport-v1"
                and manifest["status"] == "EXPORTED_ACTUAL_OLD_STORE_REQUIRES_AUTHENTICATED_RUN"
                and manifest["origin"] == expected["origin"] and manifest["productionSource"]["commit"] == OLD,
                "Original store transport has another source/run origin")
        roles = manifest["roles"]
        require(len(roles) == len(ROLES) and {row["role"] for row in roles} == set(ROLES)
                and all(row["path"] == "roles/" + row["role"] + ".original" for row in roles),
                "Complete unique original store proof roles are required")
        values = {row["role"]: bound(archive.read(prefix + safe_name(row["path"])), row) for row in roles}
        _, capture = check_old_roles(values, expected["origin"])
        require(capture["inventory"] == manifest["storeInventory"]
                and capture["runID"] == manifest["runUUID"], "Old-store identity changed inside its transport")
        require(manifest["store"] == [{**row, "path": "store/" + row["path"]}
                                      for row in capture["inventory"]["entries"]],
                "Transport paths must map the complete original closed-store inventory")
        expected_files = {prefix + "manifest.json", *[prefix + row["path"] for row in roles],
                          *[prefix + row["path"] for row in manifest["store"] if row["type"] == "file"]}
        require({entry.filename for entry in entries if not entry.is_dir()} == expected_files,
                "Missing or additional original store transport payload")
        destination.mkdir(mode=0o700)
        (destination / "roles").mkdir(mode=0o700)
        (destination / "store").mkdir(mode=0o700)
        new_file(destination / "manifest.original.json", manifest_raw)
        for row in roles:
            new_file(destination / row["path"], values[row["role"]])
        for row in manifest["store"]:
            path = safe_name(row["path"])
            require(path.startswith("store/"), "Old-store path is outside its explicit role")
            target = destination / path
            require(0 <= row["mode"] <= 0o777, "Old-store permissions are invalid")
            if row["type"] == "directory":
                target.mkdir(mode=row["mode"], exist_ok=False)
            else:
                require(row["type"] == "file" and not row["mode"] & 0o111, "Old-store file type changed")
                data = bound(archive.read(prefix + path), row)
                store_helper.write_new(target, data, row["mode"])
        require(store_helper.inventory(destination / "store") == capture["inventory"],
                "Transported old-schema store is not a lossless physical copy")
    # Preserve the whole producer receipt, deriving only the local directory
    # operand required by the original file-only stage helper.
    relocated = {**capture, "directory": str(destination / "store")}
    require({**relocated, "directory": capture["directory"]} == capture,
            "A non-location original capture field changed")
    relocated_ref = new_json(destination / "closed-capture.location-only.json", relocated)
    inverse = new_json(destination / "capture-location-inverse.json",
        {"schema": "hanlin-closed-store-location-only-inverse-v1",
         "original": file_ref(destination / "roles/capture.original"), "after": relocated_ref,
         "jsonOperation": {"path": "/directory", "before": capture["directory"],
                           "after": relocated["directory"]},
         "originalStatusAndSourceUnchanged": True, "testOrSQLExecution": False})
    observation = json.loads(read_whole(destination / "store" / store_helper.PHASES["old-writer"][2], 524288))
    require(observation["request"]["runID"] == capture["runID"]
            and observation["processID"] == capture["process"]["pid"],
            "Transported original process observation differs from its closed capture")
    return {"status": "AUTHENTICATED_OLD_STORE_TRANSPORT_NOT_MIGRATION_ACCEPTANCE",
            "capture": relocated_ref, "locationInverse": inverse,
            "manifest": file_ref(destination / "manifest.original.json"),
            "runUUID": capture["runID"], "oldProducer": expected["origin"],
            "oldProcessNonce": observation["processNonce"]}
