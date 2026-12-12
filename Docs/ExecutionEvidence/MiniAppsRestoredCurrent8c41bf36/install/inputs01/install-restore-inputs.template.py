"""Install exactly two genuine restoration inputs into the existing source packet.

No source/payload execution or restoration occurs. A distinct current metadata
grant and genuine current restoration coordination/binding are required.
"""
import sys
sys.dont_write_bytecode = True
import base64
import datetime
import hashlib
import json
import os
from pathlib import Path
import stat
import time

B = "/Users/m1/builds/hanlin-miniapps-release-8c41bf36"
PARENT = B + "/evidence"
NAME = "mini8403-restored-current-source01"
TARGET = PARENT + "/" + NAME
PYTHON = "/opt/homebrew/opt/python@3.12/bin/python3.12"
SOURCE = "22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3"
TREE = "b9f96d9a621b12306c191abe453993d93960984c"
OWNER = "agent-9c19f2bbacf14d8287c58455fe2947e9"
LOCK = "/Users/m1/.local/state/mac-storage/locks/4ea2051dd05c608a53531aca.workspace.lock"
RUNTIME = B + "/evidence/mini8403-products13-restored-current-runtime01"
INSTALL_EVIDENCE = "9006620e7d25ba5c833dc1de10fdb5da49a783d2"
DIRECTORY_IDENTITY = {"device": 16777233, "gid": 20, "inode": 63966756, "mode": 16832, "uid": 501}
INPUTS_BASE64 = "__ACTUAL_INPUTS_BASE64__"
LIMITS = {"newBytes": 2097152, "rssBytes": 134217728,
          "workSeconds": 20, "cleanupSeconds": 10, "outerSeconds": 30,
          "maxInputBytes": 131072, "files": 2, "maxResultBytes": 32768}
RESTORE_LIMITS = {"workSeconds": 600, "cleanupSeconds": 60, "outerSeconds": 660,
                  "newBytes": 536870912, "rssBytes": 1073741824,
                  "evidenceBytes": 33554432, "cloneSeconds": 110}
SOURCE_REFS = {
    "sourceManifest": {"path": TARGET + "/MANIFEST.json", "bytes": 1915,
        "sha256": "1e29d47a7c723a4e38e07dd6a0b3bc215cb217296fc550ff2bac038563b2f06f"},
    "sourcePeer": {"path": TARGET + "/REVIEW.json", "bytes": 6383,
        "sha256": "c2ad2a9481d0c70d9494bb28ddcc00ea69b3d9beaa1ebf970c53ee2f1993c64c"},
    "sourcePlan": {"path": TARGET + "/PLAN.json", "bytes": 17703,
        "sha256": "1bbff6949041b94bfb45ba09a936897722d3a815b0564f25353ee2d08fa3558a"},
}
SOURCE_NAMES = frozenset([
    "restored_current_products_boundary.py", "successor_packet.py",
    "restore-products-current.py", "verify-products-restored-current.py",
    "restored_products_gate_receipts.py",
    "run-original-mini8403-ui-restored-current.template.py",
    "admit-original-mini8403-ui-restored-current.py",
    "manage-original-mini8403-fixtures-restored-current.py",
    "prepare_restored_consumer.py", "MANIFEST.json", "PLAN.json", "REVIEW.json",
])
INPUT_NAMES = ("RESTORE-COORDINATION.json", "RESTORE-BINDING.json")
START = time.monotonic()
DEADLINE = START + LIMITS["workSeconds"]
opened = []
chain = []
result = {"schema": "HANLIN_MINI_RESTORE_INPUT_INSTALL_RESULT_V1", "status": "PREPARING",
          "source": SOURCE, "tree": TREE, "target": TARGET,
          "createdFiles": [], "readback": [], "existingSourceFilesRead": 0,
          "packetModulesExecuted": 0, "subprocessesStarted": 0,
          "payloadActions": 0, "overwrites": 0, "deletions": 0,
          "restorationEntered": False,
          "pid": os.getpid(), "ppid": os.getppid(), "pgid": os.getpgrp()}

def require(value, message):
    if not value:
        raise ValueError(message)

def tick():
    require(time.monotonic() < DEADLINE, "Source-install work deadline exceeded")

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def identity(info):
    return {"device": info.st_dev, "inode": info.st_ino, "mode": info.st_mode,
            "uid": info.st_uid, "gid": info.st_gid}

def reference(raw):
    return {"bytes": len(raw), "sha256": digest(raw)}

def unique_object(pairs):
    value = {}
    for key, item in pairs:
        require(key not in value, "Duplicate JSON key")
        value[key] = item
    return value

def parse(raw):
    return json.loads(raw, object_pairs_hook=unique_object)

def open_directory_chain():
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
    fd = os.open("/", flags)
    opened.append(fd)
    current = ""
    for name in PARENT.strip("/").split("/"):
        tick()
        current += "/" + name
        before = os.stat(name, dir_fd=fd, follow_symlinks=False)
        require(stat.S_ISDIR(before.st_mode), "Non-directory or symbolic-link ancestor")
        child = os.open(name, flags, dir_fd=fd)
        opened.append(child)
        info = os.fstat(child)
        after = os.stat(name, dir_fd=fd, follow_symlinks=False)
        require(identity(before) == identity(info) == identity(after), "Ancestor changed during open")
        if current in (B, PARENT):
            require(info.st_uid == 501, "Build/evidence owner mismatch")
        chain.append((fd, name, child, identity(info)))
        fd = child
    return fd

def unchanged_chain():
    for parent, name, child, expected in chain:
        require(identity(os.fstat(child)) == expected
                and identity(os.stat(name, dir_fd=parent, follow_symlinks=False)) == expected,
                "Ancestor or private directory was replaced")

def bounded_readback(fd, size):
    tick()
    before = os.fstat(fd)
    require(stat.S_ISREG(before.st_mode) and before.st_uid == 501
            and stat.S_IMODE(before.st_mode) == 0o600 and before.st_nlink == 1
            and before.st_size == size, "Unexpected installed source file")
    chunks = []
    remaining = size
    while remaining:
        tick()
        piece = os.read(fd, min(65536, remaining))
        require(piece, "Short installed source readback")
        chunks.append(piece)
        remaining -= len(piece)
    require(os.read(fd, 1) == b"", "Installed source grew")
    after = os.fstat(fd)
    require(identity(before) == identity(after)
            and (before.st_size, before.st_mtime_ns, before.st_ctime_ns)
                == (after.st_size, after.st_mtime_ns, after.st_ctime_ns),
            "Installed source changed during readback")
    return b"".join(chunks), identity(after)


def current_entry(value, now):
    issued = datetime.datetime.fromisoformat(value["issuedAtUTC"])
    deadline = datetime.datetime.fromisoformat(value["entryDeadlineUTC"])
    require(issued.tzinfo is not None and deadline.tzinfo is not None
            and issued <= now <= deadline
            and 0 < (deadline - issued).total_seconds() <= 900,
            "Actual grant entry interval is not current")
    require(type(value["callsAlreadyInvoked"]) is int and value["callsAlreadyInvoked"] == 0,
            "Grant was already entered")


try:
    require(sys.platform == "darwin" and os.getuid() == os.geteuid() == 501,
            "Expected the original unprivileged Mac owner")
    require(sys.version_info >= (3, 12)
            and Path(sys.executable).resolve() == Path(PYTHON).resolve()
            and os.getcwd() == B, "Wrong input-install interpreter or workspace")
    require(len(sys.argv) == 3 and len(sys.argv[1]) <= 43692,
            "Expected bounded actual metadata grant and digest")
    grant_raw = base64.b64decode(sys.argv[1], validate=True)
    require(0 < len(grant_raw) <= 32768 and digest(grant_raw) == sys.argv[2],
            "Metadata grant digest differs")
    grant = parse(grant_raw)
    require(grant["schema"] == "HANLIN_MINI_RESTORE_INPUT_INSTALL_BINDING_V1"
            and grant["status"] == "GRANTED_ONCE" and grant["issuer"] == "/root"
            and grant["phase"] == "restored-current-input-install",
            "A distinct genuine metadata grant is required")
    require(grant["source"] == SOURCE and grant["tree"] == TREE
            and grant["target"] == TARGET and grant["executorOwner"] == OWNER
            and grant["limits"] == LIMITS
            and grant["sourceInstallEvidenceGitCommit"] == INSTALL_EVIDENCE
            and grant["directoryIdentity"] == DIRECTORY_IDENTITY,
            "Metadata scope differs from the actual installed packet")
    require(grant["admission"]["originalOwnerJoined"] is True
            and grant["admission"]["freshMetadataPhase"] is True
            and grant["admission"]["borrowedFromSourceInstall"] is False
            and grant["admission"]["borrowedFromRestore"] is False
            and isinstance(grant["admission"]["coordinationEvidence"], dict)
            and bool(grant["admission"]["coordinationEvidence"]),
            "Missing separate current metadata admission")
    now = datetime.datetime.now(datetime.timezone.utc)
    current_entry(grant, now)
    raw = base64.b64decode(INPUTS_BASE64, validate=True)
    require(0 < len(raw) <= LIMITS["maxInputBytes"] and reference(raw) == grant["bundle"],
            "Actual input bundle exceeds its pin or finite cap")
    bundle = parse(raw)
    require(bundle["schema"] == "HANLIN_MINI_RESTORE_INPUT_BUNDLE_V1"
            and bundle["source"] == SOURCE and bundle["tree"] == TREE
            and bundle["target"] == TARGET, "Input bundle belongs to another packet")
    files = {}
    for row in bundle["files"]:
        name = row["file"]
        require(name in INPUT_NAMES and name not in files, "Unexpected input member")
        body = row["content"].encode("utf-8")
        require(0 < len(body) <= 65536
                and reference(body) == {"bytes": row["bytes"], "sha256": row["sha256"]},
                "Input member differs from its exact bytes")
        files[name] = body
    require(set(files) == set(INPUT_NAMES) and len(files) == 2,
            "Two exact restoration inputs are required")
    coord_ref = {"path": TARGET + "/RESTORE-COORDINATION.json",
                 **reference(files["RESTORE-COORDINATION.json"])}
    binding_ref = {"path": TARGET + "/RESTORE-BINDING.json",
                   **reference(files["RESTORE-BINDING.json"])}
    require(grant["restorationInputs"] == [coord_ref, binding_ref],
            "Metadata grant does not bind these exact two files")
    coord = parse(files["RESTORE-COORDINATION.json"])
    restore = parse(files["RESTORE-BINDING.json"])
    require(coord["schema"] == "HANLIN_MINI_RESTORED_CURRENT_COORDINATION_V1"
            and coord["status"] == "AUTHORIZED_CURRENT_RESTORE_COORDINATION"
            and coord["owner"] == "/root"
            and coord["phase"] == "products-restoration-current"
            and coord["source"] == SOURCE and coord["tree"] == TREE
            and coord["executorOwner"] == OWNER and coord["workspaceLock"] == LOCK
            and coord["runtimeRoot"] == RUNTIME and coord["limits"] == RESTORE_LIMITS
            and coord["gateDispatchAuthorized"] is True
            and coord["restorationAllowed"] is True
            and coord["custodyPhaseAllowed"] is False
            and coord["nativeBuildOrTestAllowed"] is False
            and coord["remainingAllocationsScope"] == "OTHER_OWNERS_ONLY",
            "Coordination is not the genuine reviewed restoration scope")
    at = datetime.datetime.fromisoformat(coord["atUTC"])
    require(at.tzinfo is not None and 0 <= (now - at).total_seconds() <= 600,
            "Restoration coordination expired before installation")
    require(restore["schema"] == "HANLIN_MINI_RESTORED_CURRENT_PHASE_BINDING_V1"
            and restore["status"] == "GRANTED_ONCE" and restore["issuer"] == "/root"
            and restore["phase"] == "restore" and restore["source"] == SOURCE
            and restore["tree"] == TREE and restore["executorOwner"] == OWNER
            and restore["workspaceLock"] == LOCK and restore["limits"] == RESTORE_LIMITS
            and all(restore[key] == value for key, value in SOURCE_REFS.items())
            and restore["admission"]["coordinationInputs"] == [coord_ref]
            and restore["admission"]["originalOwnerJoined"] is True
            and restore["admission"]["currentResourceAdmissionRequired"] is True
            and restore["admission"]["historicalBudgetsReused"] is False
            and restore["noConsumerAdmission"] is True,
            "Restoration binding differs from the prepared original phase")
    current_entry(restore, now)
    result.update(grant=reference(grant_raw), enteredAtUTC=now.isoformat(),
                  executorOwner=OWNER, limits=LIMITS,
                  coordination=coord_ref, restorationBinding=binding_ref,
                  sourceInstallEvidenceGitCommit=INSTALL_EVIDENCE)
    parent = open_directory_chain()
    before = os.stat(NAME, dir_fd=parent, follow_symlinks=False)
    require(identity(before) == DIRECTORY_IDENTITY and stat.S_ISDIR(before.st_mode),
            "Original source directory identity changed")
    target_fd = os.open(NAME, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC,
                        dir_fd=parent)
    opened.append(target_fd)
    require(identity(os.fstat(target_fd)) == DIRECTORY_IDENTITY
            and identity(os.stat(NAME, dir_fd=parent, follow_symlinks=False)) == DIRECTORY_IDENTITY,
            "Original source directory changed during open")
    chain.append((parent, NAME, target_fd, DIRECTORY_IDENTITY))
    require(set(os.listdir(target_fd)) == SOURCE_NAMES,
            "Original source namespace has unexpected or already-installed inputs")
    result["directoryIdentity"] = DIRECTORY_IDENTITY
    for name in INPUT_NAMES:
        tick()
        unchanged_chain()
        fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC,
                     0o600, dir_fd=target_fd)
        result["createdFiles"].append(name)
        try:
            body = files[name]
            offset = 0
            while offset < len(body):
                tick()
                count = os.write(fd, body[offset:offset + 65536])
                require(count > 0, "Short restoration-input write")
                offset += count
            os.fsync(fd)
        finally:
            os.close(fd)
        reader = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=target_fd)
        try:
            readback, info = bounded_readback(reader, len(body))
            require(readback == body, "Actual restoration input differs")
            require(info == identity(os.stat(name, dir_fd=target_fd, follow_symlinks=False)),
                    "Restoration-input path changed after readback")
        finally:
            os.close(reader)
        result["readback"].append({"file": name, "path": TARGET + "/" + name,
                                  **reference(readback), "identity": info})
    os.fsync(target_fd)
    os.fsync(parent)
    unchanged_chain()
    require(set(os.listdir(target_fd)) == SOURCE_NAMES | set(INPUT_NAMES)
            and len(result["readback"]) == 2, "Incomplete restoration-input readback")
    tick()
    result.update(status="EXCLUSIVE_RESTORATION_INPUTS_INSTALLED",
                  inputBytesReadBack=sum(map(len, files.values())),
                  allMemberReadbacksExact=True)
except BaseException as error:
    result.update(status="FAILED_PRESERVED", error=repr(error)[:2048],
                  anyPartialInputsRetained=bool(result["createdFiles"]))
finally:
    close_errors = []
    for fd in reversed(opened):
        try:
            os.close(fd)
        except OSError as error:
            close_errors.append({"fd": fd, "error": repr(error)[:256]})
    result["directoryDescriptorCloseErrors"] = close_errors
    if close_errors:
        result["status"] = "FAILED_PRESERVED"
        result["descriptorClosureUncertain"] = True
    result["endedAtUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    result["elapsedSeconds"] = time.monotonic() - START
    rendered = json.dumps(result, indent=2, sort_keys=True).encode("utf-8") + b"\n"
    require(len(rendered) <= LIMITS["maxResultBytes"], "Result exceeds explicit cap")
    sys.stdout.buffer.write(rendered)
    sys.stdout.buffer.flush()
sys.exit(0 if result["status"] == "EXCLUSIVE_RESTORATION_INPUTS_INSTALLED" else 1)
