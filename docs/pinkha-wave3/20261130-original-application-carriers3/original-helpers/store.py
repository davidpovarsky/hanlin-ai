#!/usr/bin/env python3
"""Finite file staging/custody for the original app-hosted H6 disk probes.

No build, simulator, subprocess, SQL, account, keychain, or network operation is
performed. Root's original workflow/owner must first admit the exact products
and owned simulator. Capture additionally requires the probe process to be
absent, and retains observations without calling them overall acceptance.
"""
from __future__ import annotations

import argparse
import errno
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import uuid

OLD = "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
CURRENT = "648130787fb9cdf1b893635dd9f3931bd9b5eaba"
MAX_BYTES = 8 * 1024 * 1024
MAX_FILE = 4 * 1024 * 1024
MAX_ENTRIES = 128
PHASES = {
    "old-writer": ("old", "HanlinOriginalStoreWriterTests/writeOriginal4fSchemaToDisk", "old-observation.json"),
    "candidate-migrate": ("candidate", "HanlinH6StoreMigrationTests/migrateOriginalStoreAndPersistStableSelection", "migrated-observation.json"),
    "candidate-reopen": ("candidate", "HanlinH6StoreMigrationTests/reopenMigratedStoreInFreshProcess", "reopened-observation.json"),
}
PREVIOUS = {"candidate-migrate": "old-writer", "candidate-reopen": "candidate-migrate"}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def stable(st):
    return (st.st_dev, st.st_ino, st.st_uid, st.st_gid, st.st_mode, st.st_nlink,
            st.st_size, st.st_mtime_ns, st.st_ctime_ns)


def read(path, cap=MAX_FILE):
    path = Path(path)
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1,
            "Input must be a regular, nonlinked file: " + str(path))
    require(0 <= before.st_size <= cap, "Input exceeds its finite bound")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        require(stable(os.fstat(fd)) == stable(before), "Input changed before read")
        with os.fdopen(fd, "rb", closefd=False) as stream:
            data = stream.read(cap + 1)
        require(len(data) == before.st_size and stable(os.fstat(fd)) == stable(before), "Input changed during read")
    finally:
        os.close(fd)
    require(stable(path.lstat()) == stable(before), "Input pathname changed during read")
    return data


def digest(data):
    return hashlib.sha256(data).hexdigest()


def json_bytes(value):
    return (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()


def ref(path, cap=MAX_FILE):
    data = read(path, cap)
    return {"path": str(Path(path).resolve(strict=True)), "bytes": len(data), "sha256": digest(data)}


def bound_ref(item, cap=MAX_FILE):
    require(set(item) == {"path", "bytes", "sha256"}, "Malformed original file reference")
    data = read(item["path"], cap)
    require(len(data) == item["bytes"] and digest(data) == item["sha256"], "Original file reference differs")
    return data


def write_new(path, data, mode=0o600):
    path = Path(path)
    with path.open("xb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(path, mode)
    require(read(path, max(MAX_FILE, len(data))) == data, "Whole readback failed")


def inventory(root):
    root = Path(root)
    require(root.resolve(strict=True) == root and stat.S_ISDIR(root.lstat().st_mode), "Store root is redirected")
    rows, total, aliases = [], 0, set()
    for path in sorted(root.rglob("*")):
        require(len(rows) < MAX_ENTRIES, "Store entry count exceeds bound")
        relative = path.relative_to(root).as_posix()
        require(relative.casefold() not in aliases, "Case-alias store path")
        aliases.add(relative.casefold())
        observed = path.lstat()
        require(stat.S_ISDIR(observed.st_mode) or stat.S_ISREG(observed.st_mode), "Store contains a nonregular entry")
        row = {"path": relative, "mode": stat.S_IMODE(observed.st_mode)}
        if stat.S_ISDIR(observed.st_mode):
            row["type"] = "directory"
        else:
            data = read(path)
            total += len(data)
            require(total <= MAX_BYTES, "Store byte total exceeds bound")
            row.update(type="file", bytes=len(data), sha256=digest(data))
        rows.append(row)
    require(any(row["path"] == "Chat.store" and row["type"] == "file" for row in rows), "No actual disk store")
    return {"entries": rows, "bytes": total}


def copy_new(source, target, expected):
    source, target = Path(source), Path(target)
    require(inventory(source) == expected, "Closed source inventory differs")
    target.mkdir(mode=0o700, parents=False, exist_ok=False)
    for row in expected["entries"]:
        destination = target / row["path"]
        if row["type"] == "directory":
            destination.mkdir(mode=row["mode"], exist_ok=False)
        else:
            write_new(destination, read(source / row["path"]), row["mode"])
    require(inventory(source) == expected and inventory(target) == expected, "Closed store copy differs")


def phase_binding(contract, phase, *, create_documents=False):
    require(contract.get("schemaVersion") == 1 and contract.get("ready") is True,
            "Inactive request; Root must bind actual source carriers and qualified original products")
    require(contract["oldProductionCommit"] == OLD and contract["candidateProductionCommit"] == CURRENT,
            "Different production source pair")
    run_id = str(uuid.UUID(contract["runID"])).upper()
    require(run_id == contract["runID"], "Noncanonical run UUID")
    require(str(uuid.UUID(contract["ownedSimulatorUDID"])).upper() == contract["ownedSimulatorUDID"],
            "Noncanonical owned simulator UUID")
    role, method, _ = PHASES[phase]
    carrier = contract["sourceCarriers"][role]
    require(re.fullmatch(r"[0-9a-f]{40}", carrier["commit"]) is not None, "Missing actual source carrier")
    binding = contract["phases"][phase]
    admission_raw = bound_ref(binding["originalUnitAdmission"], 16 * 1024 * 1024)
    admission = json.loads(admission_raw)
    require(admission["schema_version"] == 1 and admission["status"] == "ADMITTED_NOT_EXECUTED",
            "Original current_unit_xctestrun admission is missing")
    context = admission["context"]
    require(context["source_sha"] == carrier["commit"] and
            context["selectors"] == carrier["buildSelectors"], "Product/source/selector admission differs")
    require("AI_HLYTests/" + method in context["selectors"], "Probe was omitted from the genuine test build")
    require(context["tracked_diff_sha256"] == carrier["effectiveTrackedDiffSHA256"],
            "Effective generated input changes are not explicitly bound")
    require(admission["ownership"]["simulator"] == contract["ownedSimulatorUDID"], "Simulator owner differs")
    require(context["run_id"] == binding["originalRunID"] and context["run_attempt"] == binding["originalRunAttempt"],
            "Original product invocation differs")
    require(admission["products"]["host_path"].endswith("/AI_Hanlin.app"), "Wrong original app host")
    # The exact stdout below is produced by the original owner's successful
    # xcrun simctl get_app_container <owned UDID> com.itorah.chavrusachat data.
    container_raw = bound_ref(binding["originalGetAppContainerStdout"], 4096)
    container_text = container_raw.decode("utf-8").rstrip("\n")
    require(container_raw.decode("utf-8") == container_text + "\n", "Unexpected app-container output")
    container = Path(container_text)
    require(container.is_absolute() and container.resolve(strict=True) == container,
            "Observed app container is not an exact absolute directory")
    marker = "/" + contract["ownedSimulatorUDID"] + "/data/Containers/Data/"
    require(marker in container.as_posix() and re.fullmatch(r"[0-9A-Fa-f-]{36}", container.name),
            "App container is outside this owned simulator")
    require(binding["originalGetAppContainerArgv"] == ["xcrun", "simctl", "get_app_container",
            contract["ownedSimulatorUDID"], "com.itorah.chavrusachat", "data"], "Different container command")
    documents = container / "Documents"
    if not documents.exists() and create_documents:
        documents.mkdir(mode=0o700, exist_ok=False)
    require(documents.resolve(strict=True) == documents and stat.S_ISDIR(documents.lstat().st_mode),
            "The admitted app Documents directory is redirected")
    root = documents / "H6OriginalModelMigration"
    return run_id, carrier, binding, root


def stage(contract, phase, previous_capture):
    run_id, carrier, binding, root = phase_binding(contract, phase, create_documents=True)
    if phase == "old-writer":
        require(previous_capture is None, "Old writer must start without a prior store")
        root.mkdir(mode=0o700, parents=False, exist_ok=False)
        write_new(root / "run-id.txt", (run_id + "\n").encode())
    else:
        if not root.exists():
            root.mkdir(mode=0o700, parents=False, exist_ok=False)
            write_new(root / "run-id.txt", (run_id + "\n").encode())
        require(root.resolve(strict=True) == root and read(root / "run-id.txt", 64) == (run_id + "\n").encode(),
                "Another run owns the fixture directory")
    parent = root / phase
    parent.mkdir(mode=0o700, exist_ok=False)
    previous_hash = None
    if phase != "old-writer":
        require(previous_capture is not None, "The actual closed prior store is required")
        prior_raw = bound_ref(previous_capture, 131072)
        prior = json.loads(prior_raw)
        require(prior["status"] == "CLOSED_CAPTURE_REQUIRES_ORIGINAL_OWNER_ACCEPTANCE" and
                prior["phase"] == PREVIOUS[phase] and prior["runID"] == run_id, "Wrong closed store predecessor")
        source = Path(prior["directory"])
        copy_new(source, parent / run_id, prior["inventory"])
        previous_hash = prior["observation"]["sha256"]
    request = {"formatVersion": 1, "phase": phase, "runID": run_id,
               "oldProductionCommit": OLD, "candidateProductionCommit": CURRENT,
               "carrierCommit": carrier["commit"], "previousObservationSHA256": previous_hash}
    output = root / ("request-" + phase + ".json")
    write_new(output, json_bytes(request))
    return {"status": "STAGED_NOT_EXECUTED", "request": ref(output), "directory": str(parent / run_id),
            "originalUnitAdmission": binding["originalUnitAdmission"], "previousCapture": previous_capture}


def capture(contract, phase, destination):
    run_id, carrier, binding, root = phase_binding(contract, phase)
    directory = root / phase / run_id
    observation_path = directory / PHASES[phase][2]
    observation_raw = read(observation_path, 524288)
    observation = json.loads(observation_raw)
    require(observation["formatVersion"] == 1 and
            observation["status"] == "OBSERVATION_REQUIRES_XCRESULT_AND_CLOSURE" and
            observation["request"]["phase"] == phase and observation["request"]["runID"] == run_id and
            observation["request"]["carrierCommit"] == carrier["commit"], "Observation origin differs")
    require(observation["productionOrigin"] == (OLD if phase == "old-writer" else CURRENT), "Wrong compiled production origin")
    pid = observation["processID"]
    require(type(pid) is int and pid > 1, "Probe PID is invalid")
    try:
        os.kill(pid, 0)
    except OSError as error:
        require(error.errno == errno.ESRCH, "Probe process absence is unproven")
    else:
        raise RuntimeError("Probe process is still present; no store capture or next phase is allowed")
    before = inventory(directory)
    destination = Path(destination)
    require(destination.is_absolute() and destination.parent.resolve(strict=True) == destination.parent,
            "Capture parent must be an existing owned absolute directory")
    copy_new(directory, destination, before)
    result = {"schemaVersion": 1, "status": "CLOSED_CAPTURE_REQUIRES_ORIGINAL_OWNER_ACCEPTANCE",
              "phase": phase, "runID": run_id, "directory": str(destination), "inventory": before,
              "observation": {"bytes": len(observation_raw), "sha256": digest(observation_raw)},
              "process": {"pid": pid, "absence": "ESRCH", "signalsSent": []},
              "originalUnitAdmission": binding["originalUnitAdmission"],
              "acceptance": {"originalCommandExitAndGroupClosure": "REQUIRED_SEPARATELY",
                             "originalXCResultExactPassedSelector": "REQUIRED_SEPARATELY"}}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("stage", "capture"))
    parser.add_argument("--contract", type=Path, required=True)
    parser.add_argument("--phase", choices=tuple(PHASES), required=True)
    parser.add_argument("--previous-capture-ref", type=Path)
    parser.add_argument("--destination", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    contract = json.loads(read(args.contract, 131072))
    if args.action == "stage":
        previous = json.loads(read(args.previous_capture_ref, 8192)) if args.previous_capture_ref else None
        result = stage(contract, args.phase, previous)
    else:
        require(args.destination is not None and args.previous_capture_ref is None, "Capture arguments differ")
        result = capture(contract, args.phase, args.destination)
    write_new(args.output, json_bytes(result))
    print(json.dumps({"status": result["status"], "receipt": ref(args.output)}, sort_keys=True))


if __name__ == "__main__":
    main()
