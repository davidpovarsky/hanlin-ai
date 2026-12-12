"""Fail-closed source and input binding for the separate restoration successor.

UNREVIEWED DRAFT. Root must supply genuine reviewed manifest/peer/plan references
and a fresh phase grant. This file creates no permission or execution receipt.
"""
from pathlib import Path
import datetime
import hashlib
import json
import os
import sys
import time

B = Path("/Users/m1/builds/hanlin-miniapps-release-8c41bf36")
PACKET = B / "evidence/mini8403-restored-current-source01"
VERIFIER_OLD = B / "evidence/mini8403-products13-fresh-custody-verifier-source08"
UI_OLD = B / "evidence/mini8403-ui17-fresh-custody-source07"
SOURCE = "22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3"
TREE = "b9f96d9a621b12306c191abe453993d93960984c"
LOCK = "/Users/m1/.local/state/mac-storage/locks/4ea2051dd05c608a53531aca.workspace.lock"
ORIGINAL_AUTHORITY_HELPER = "bae75d0ccafd4c4828cea575e76fec24e8384c7aa913ff06a587911b75229b85"
ROLES = {
    "restore": "restore-products-current.py",
    "verify": "verify-products-restored-current.py",
    "gate": "restored_products_gate_receipts.py",
    "admission": "admit-original-mini8403-ui-restored-current.py",
    "fixtures": "manage-original-mini8403-fixtures-restored-current.py",
    "runtime-template": "run-original-mini8403-ui-restored-current.template.py",
}
RESTORE_ROOT = B / "evidence/mini8403-products13-restored-current-runtime01"
VERIFY_ROOT = B / "evidence/mini8403-products13-restored-current-verifier-runtime01"
UI_ROOT = B / "evidence/mini8403-original-ui12-restored-current-runtime01"
RUNTIME_PROGRAM = B / "run-original-mini8403-ui-restored-current.py"
AUTHORITY_PATH = B / "evidence/mini8403-products13-restored-current-actual-closure01/RESTORED-CURRENT-AUTHORITY.json"
PYTHON = "/opt/homebrew/opt/python@3.12/bin/python3.12"


def require(value, message):
    if not value:
        raise ValueError(message)


def _hex(value):
    return isinstance(value, str) and len(value) == 64 and all(c in "0123456789abcdef" for c in value)


def original_reader():
    # Import only the exact previously reviewed metadata reader. No payload is read.
    path = VERIFIER_OLD / "fresh_custody_authority.py"
    require(path.resolve(strict=True) == path and not path.is_symlink(), "Original helper path changed")
    raw = path.read_bytes()
    require(hashlib.sha256(raw).hexdigest() == ORIGINAL_AUTHORITY_HELPER, "Original helper changed")
    namespace = {"__name__": "_restored_original_authority", "__file__": str(path)}
    exec(compile(raw, str(path), "exec"), namespace)
    return namespace["saved_bytes"], namespace["saved_object"]


def read_pinned(path, digest, deadline, limit=65536):
    require(_hex(digest) and time.monotonic() < deadline, "Invalid or stale source input")
    path = Path(path)
    size = path.lstat().st_size
    require(0 < size <= limit, "Input exceeds its explicit metadata cap")
    reader, _ = original_reader()
    row = {"path": str(path), "bytes": size, "sha256": digest}
    return json.loads(reader(row, deadline)), row


def load_packet(binding_sha, phase, role, deadline):
    require(phase in ("restore", "consumer") and role in ROLES, "Unexpected phase or entrypoint")
    path = PACKET / (phase.upper() + "-BINDING.json")
    grant, grant_ref = read_pinned(path, binding_sha, deadline)
    require(grant["schema"] == "HANLIN_MINI_RESTORED_CURRENT_PHASE_BINDING_V1"
            and grant["status"] == "GRANTED_ONCE"
            and grant["issuer"] == "/root" and grant["phase"] == phase,
            "A distinct Root once grant is required")
    require(grant["source"] == SOURCE and grant["tree"] == TREE
            and grant["workspaceLock"] == LOCK, "Source or original lock changed")
    require(isinstance(grant["executorOwner"], str) and grant["executorOwner"],
            "Original native owner not joined")
    reader, object_reader = original_reader()
    manifest = object_reader(grant["sourceManifest"], deadline)
    peer = object_reader(grant["sourcePeer"], deadline)
    plan = object_reader(grant["sourcePlan"], deadline)
    require(grant["sourceManifest"]["path"] == str(PACKET / "MANIFEST.json")
            and grant["sourcePeer"]["path"] == str(PACKET / "REVIEW.json")
            and grant["sourcePlan"]["path"] == str(PACKET / "PLAN.json"), "Wrong source packet")
    require(manifest["schema"] == "HANLIN_MINI_RESTORED_CURRENT_SOURCE_PACKET_V1"
            and manifest["source"] == peer["source"] == plan["source"] == SOURCE
            and manifest["tree"] == plan["tree"] == TREE, "Source packet mismatch")
    require(peer["status"] == "SOURCE_PROCEDURE_PEER_PASS"
            and peer["sourceManifest"] == grant["sourceManifest"]
            and peer["sourcePlan"] == grant["sourcePlan"]
            and peer["reviewedEntrypoints"] == ROLES, "No complete source peer")
    require(manifest["planSHA256"] == grant["sourcePlan"]["sha256"]
            and plan["workspaceLock"] == LOCK, "Plan is not bound")
    require(plan["originalContent"]["source"] == SOURCE
            and plan["originalContent"]["tree"] == TREE
            and plan["originalContent"]["buildReceiptSHA256"] == "d785f7ca85759335da08f81dd3031cd9f53031f4b4ee6c167499c432dab5ff92"
            and plan["originalContent"]["custodySHA256"] == "6f3efb68c4a9354676c5fc0804e6f260d1778130abbadc534494078c3aa8e73a"
            and plan["originalContent"]["manifestSHA256"] == "ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450",
            "Fixed original content identities changed")
    require(plan["roots"] == {"restore": str(RESTORE_ROOT), "verify": str(VERIFY_ROOT),
                              "ui": str(UI_ROOT), "runtimeProgram": str(RUNTIME_PROGRAM)},
            "Output namespaces changed")
    files = {}
    total = 0
    for row in manifest["files"]:
        relative = Path(row["file"])
        require(not relative.is_absolute() and ".." not in relative.parts
                and relative.as_posix() == row["file"] and row["file"] not in files,
                "Ambiguous source member")
        ref = {"path": str(PACKET / relative), "bytes": row["bytes"], "sha256": row["sha256"]}
        total += row["bytes"]
        require(total <= 4 * 1024**2, "Source packet cap exceeded")
        reader(ref, deadline)
        files[row["file"]] = ref
    require(set(ROLES.values()).issubset(files)
            and "restored_current_products_boundary.py" in files
            and "successor_packet.py" in files, "Incomplete implementation")
    require(peer["sourceFiles"] == manifest["files"], "Peer did not bind the complete source set")
    require(grant["limits"] == plan["requestedLimits"][phase],
            "This source version requires its exact reviewed finite limits")
    require(grant["admission"]["originalOwnerJoined"] is True
            and grant["admission"]["currentResourceAdmissionRequired"] is True
            and grant["admission"]["historicalBudgetsReused"] is False,
            "Missing new native admission contract")
    for row in grant["admission"]["coordinationInputs"]:
        object_reader(row, deadline)
    require(grant["admission"]["coordinationInputs"], "Empty current owner/resource evidence")
    if phase == "consumer":
        require(grant["restoredCurrentAuthority"]["path"] == str(AUTHORITY_PATH),
                "Separate actual restoration authority missing")
        require(grant["restorationExpected"]["sourceManifest"] == grant["sourceManifest"]
                and grant["restorationExpected"]["sourcePeer"] == grant["sourcePeer"]
                and grant["restorationExpected"]["sourcePlan"] == grant["sourcePlan"],
                "Restoration was performed by another source packet")
    return {"grant": grant, "grantRef": grant_ref, "manifest": manifest,
            "peer": peer, "plan": plan, "files": files, "phase": phase, "role": role}


def fresh_entry(packet):
    grant = packet["grant"]
    now = datetime.datetime.now(datetime.timezone.utc)
    start = datetime.datetime.fromisoformat(grant["issuedAtUTC"])
    end = datetime.datetime.fromisoformat(grant["entryDeadlineUTC"])
    require(start.tzinfo is not None and end.tzinfo is not None
            and start <= now <= end and (end - start).total_seconds() <= 900,
            "Once entry deadline is not current")
    require(grant["callsAlreadyInvoked"] == 0, "Grant was already consumed")
    return {"grant": packet["grantRef"], "enteredAtUTC": now.isoformat(),
            "executorOwner": grant["executorOwner"], "phase": packet["phase"]}


def require_phase_binding(packet, phase, runtime_plan):
    require(phase["restoredCurrentConsumerBindingSHA256"] == packet["grantRef"]["sha256"],
            "Runtime phase did not bind this new consumer grant")
    require(phase["restoredCurrentAuthority"] == packet["grant"]["restoredCurrentAuthority"]
            == runtime_plan["restoredCurrentAuthority"], "Restoration authority diverges")
    require(packet["grant"]["runtimePlan"]["path"] == str(UI_ROOT / "plan.json")
            and phase["runtimePlanSHA256"] == packet["grant"]["runtimePlan"]["sha256"],
            "Current runtime plan is not in the new grant")
    _, object_reader = original_reader()
    require(object_reader(packet["grant"]["runtimePlan"], time.monotonic() + 30) == runtime_plan,
            "Actual current runtime plan changed")
    original = packet["plan"]["originalRuntimePlan"]
    for key, value in original.items():
        require(runtime_plan[key] == value, "Original runtime plan field changed: " + key)
    require(set(runtime_plan) == set(original) | {"restoredCurrentAuthority"},
            "Unexpected new runtime-plan fields")
    require(runtime_plan["selection"]["expectedTests"] == 12, "Selector scope changed")


def restoration_context(packet, fresh_context, deadline):
    from restored_current_products_boundary import authenticate_restored_current
    return authenticate_restored_current(packet["grant"]["restoredCurrentAuthority"],
                                        fresh_context, packet["grant"]["restorationExpected"], deadline)
