"""Read-only authority for a restored current Products physical boundary.

UNREVIEWED DRAFT. This module never creates an authority, restores Products,
changes a timestamp, or grants live content equality. Its caller must first
authenticate the original fresh-custody authority and the new reviewed grant.
The original SourceDirectoryGuard still supplies each live directory witness.
"""
from pathlib import Path
import json
import stat
import time

from fresh_custody_authority import saved_bytes, saved_object

B = Path("/Users/m1/builds/hanlin-miniapps-release-8c41bf36")
CURRENT = Path("/Users/m1/caches/managed/derived/2161a5230c399ca602d47aa6/Build/Products")
PRESERVED = B / "evidence/mini8403-products13-fresh-custody-runtime01/Products"
RUNTIME = B / "evidence/mini8403-products13-restored-current-runtime01"
CLOSURE_ROOT = B / "evidence/mini8403-products13-restored-current-actual-closure01"
AUTHORITY = CLOSURE_ROOT / "RESTORED-CURRENT-AUTHORITY.json"
SOURCE = "22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3"
TREE = "b9f96d9a621b12306c191abe453993d93960984c"
FIXED = "ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450"
BUILD = "d785f7ca85759335da08f81dd3031cd9f53031f4b4ee6c167499c432dab5ff92"
CUSTODY = "6f3efb68c4a9354676c5fc0804e6f260d1778130abbadc534494078c3aa8e73a"
CLONE_SOURCE = "621d93b167f7b5c7c41096a5ee345e6bb26a4859d31f3e4836ce935e5395e5e5"
CLONE_FUNCTION = "b90fbb9e3d55163961657691a89c6d0d4b644c3b4a39d0a7ec7093b02ebaf10b"
LOCK = "/Users/m1/.local/state/mac-storage/locks/4ea2051dd05c608a53531aca.workspace.lock"
FIXED_BYTES = 6_977_823
BOUNDARY_STATUS = "FRESH_SOURCE_NAME_AND_DIRECTORY_FDS_STABLE"


def _require(condition, message):
    if not condition:
        raise ValueError(message)


def _ref(row, path, allow_empty=False):
    _require(isinstance(row, dict) and set(row) == {"path", "sha256", "bytes"},
             "Exact complete receipt reference required")
    _require(row["path"] == str(path), "Unexpected receipt path")
    _require(type(row["bytes"]) is int and (0 if allow_empty else 1) <= row["bytes"] <= 20 * 1024**2,
             "Receipt size outside the original saved-reader cap")
    digest = row["sha256"]
    _require(isinstance(digest, str) and len(digest) == 64
             and all(c in "0123456789abcdef" for c in digest), "Invalid receipt digest")
    if row["bytes"] == 0:
        _require(allow_empty and digest == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
                 "An empty stream requires the exact empty digest")
    return row


def _boundary(value):
    _require(isinstance(value, dict)
             and set(value) == {"status", "path", "parent", "nativeRows"},
             "Complete original directory-guard witness required")
    _require(value["status"] == BOUNDARY_STATUS
             and value["path"] == str(CURRENT)
             and value["parent"] == str(CURRENT.parent), "Wrong restored boundary")
    rows = value["nativeRows"]
    _require(isinstance(rows, dict) and set(rows) == {"parent", "source"},
             "Both Build and Products identities are required")
    for row in rows.values():
        _require(isinstance(row, list) and len(row) == 10
                 and all(type(x) is int for x in row), "Invalid native identity tuple")
        _require(stat.S_ISDIR(row[2]) and row[3] == 501, "Unexpected directory type or owner")
    return value


def authenticate_restored_current(authority_row, fresh_context, expected, deadline):
    """Join closed restoration records to unchanged original custody.

    expected is supplied by a separately hash-bound Root consumer grant. It must
    bind the exact source manifest, review, plan, restore argv and executor owner.
    Neither a mutable branch name nor this module supplies that authority.
    """
    _require(time.monotonic() < deadline, "Expired receipt-read deadline")
    _require(fresh_context["liveProductsEqualityGranted"] is False,
             "Original saved custody must not be promoted to live equality")
    original = fresh_context["authority"]
    historical = _boundary(fresh_context["recordedSourcePhysicalBoundary"])
    _require(original["source"] == SOURCE
             and original["fixedManifestSHA256"] == FIXED
             and original["fixedManifestBytes"] == FIXED_BYTES, "Original content anchor changed")
    _require(original["custody"]["sha256"] == CUSTODY
             and fresh_context["custody"]["nativeReceiptSHA256"] == BUILD,
             "Original build or custody anchor changed")
    _require(expected["source"] == SOURCE and expected["tree"] == TREE,
             "New authority must retain the original source")
    _require(expected["runtimeRoot"] == str(RUNTIME)
             and expected["workspaceLock"] == LOCK, "Wrong recovery scope")
    _require(expected["historicalIdentityPrefix"] == ["device", "inode", "mode", "uid", "gid"]
             and expected["replacementPrefixFields"] == ["parent.inode", "source.inode"]
             and expected["liveNativeTupleRule"] == "ALL_10_FIELDS_STABLE_WITHIN_EACH_GUARDED_OPERATION",
             "Physical identity policy was widened")
    _require(isinstance(expected["executorOwner"], str) and expected["executorOwner"],
             "An explicit original-owner admission is required")

    authority = saved_object(_ref(authority_row, AUTHORITY), deadline)
    _require(authority["schema"] == "HANLIN_MINI_RESTORED_CURRENT_PRODUCTS_AUTHORITY_V1"
             and authority["status"] == "ACTUAL_CLOSED_RESTORED_CURRENT_PRODUCTS_AUTHORITY",
             "Restoration is not independently closed")
    _require(authority["source"] == SOURCE and authority["tree"] == TREE,
             "Restoration source mismatch")
    _require(authority["originalFreshCustodyAuthority"] == fresh_context["authorityRef"]
             and authority["originalCustody"] == original["custody"]
             and authority["originalBuildReceiptSHA256"] == BUILD,
             "Original authorities were replaced")
    _require(authority["historicalSourcePhysicalBoundary"] == historical,
             "Historical physical evidence must remain unchanged")
    _require(authority["fixedManifest"] == fresh_context["fixedManifest"]
             and authority["preservedRoot"] == str(PRESERVED)
             and authority["currentRoot"] == str(CURRENT), "Product roots or baseline changed")
    for key in ("sourceManifest", "sourcePeer", "sourcePlan", "executorOwner"):
        _require(authority[key] == expected[key], "Unbound restoration input: " + key)
    _require(authority["currentPackageCacheAuthority"] == original["currentPackageCacheAuthority"],
             "Cache authority changed")

    state_row = _ref(authority["state"], RUNTIME / "STATE.json")
    closure_row = _ref(authority["closure"], CLOSURE_ROOT / "CLOSURE.json")
    ack_row = _ref(authority["postReleaseCallerAck"], CLOSURE_ROOT / "POST-RELEASE-CALLER-ACK.json")
    state = saved_object(state_row, deadline)
    closed = saved_object(closure_row, deadline)
    ack = saved_object(ack_row, deadline)
    _require(closed["schema"] == "HANLIN_MINI_RESTORED_CURRENT_CLOSURE_V1"
             and closed["status"] == "RESTORATION_SUCCEEDED_AND_PROCESS_CLOSED",
             "Restoration closure missing")
    _require(closed["state"] == state_row
             and closed["executorOwner"] == expected["executorOwner"]
             and closed["sourceManifest"] == expected["sourceManifest"]
             and closed["sourcePeer"] == expected["sourcePeer"]
             and closed["sourcePlan"] == expected["sourcePlan"], "Closure input mismatch")
    _require(closed["allRecordedGroupsClosed"] is True
             and closed["writerReleased"] is True
             and closed["pending"] == 0 and closed["unknownEffects"] == 0,
             "Restoration process or writer remains unsettled")
    capture = saved_object(_ref(closed["capture"], CLOSURE_ROOT / "restore.process.json"), deadline)
    _require(capture["argv"] == expected["restoreArgv"]
             and capture["exit_code"] == 0 and capture["timed_out"] is False
             and capture.get("interrupted", False) is False
             and capture["termination"]["owned_process_group_empty"] is True
             and capture["termination"]["owned_group_status"] == "CONFIRMED_EMPTY",
             "Actual restoration command did not close successfully")
    _require(ack["status"] == "POST_RELEASE_OUTER_COMPLETION_OBSERVED"
             and ack["closure"] == closure_row and ack["state"] == state_row
             and ack["executorOwner"] == expected["executorOwner"]
             and ack["outerCompletionObserved"] is True
             and ack["writerReleased"] is True and ack["pending"] == 0,
             "Separate observed caller completion missing")

    stdout_row = _ref(closed["captureStdout"], CLOSURE_ROOT / "restore.stdout.log")
    stderr_row = _ref(closed["captureStderr"], CLOSURE_ROOT / "restore.stderr.log", allow_empty=True)
    _require(stdout_row["sha256"] == capture["stdout_sha256"]
             and stderr_row["sha256"] == capture["stderr_sha256"], "Capture stream pins diverge")
    for kind, row in (("stdout", stdout_row), ("stderr", stderr_row)):
        recorded = Path(capture[kind])
        recorded = recorded if recorded.is_absolute() else CLOSURE_ROOT / recorded
        _require(str(recorded) == row["path"], "Unexpected capture stream")
    _require(json.loads(saved_bytes(stdout_row, deadline)) == state,
             "Saved state is not the actual captured restoration result")
    saved_bytes(stderr_row, deadline)
    _require(state["producerSHA256"] == expected["restoreProgram"]["sha256"],
             "Unexpected restoration program")
    for key in ("sourceManifest", "sourcePeer", "sourcePlan"):
        _require(state[key] == expected[key], "Unbound state input: " + key)
    _require(state["status"] == "RESTORED_CURRENT_PRODUCTS_FIXED_AD0F"
             and state["phase"] == "restore"
             and state["source"] == SOURCE and state["tree"] == TREE,
             "Restoration state is not successful")
    _require("error" not in state and "activeCommand" not in state
             and not state.get("unsettledCaptures")
             and state["allCommandGroupsClosed"] is True
             and state["allInternalCommandsClosed"] is True,
             "Restoration state contains an unsettled command")
    _require(state["executorOwner"] == expected["executorOwner"], "Restoration owner mismatch")
    _require(state["originalFreshCustodyAuthority"] == fresh_context["authorityRef"]
             and state["historicalSourcePhysicalBoundary"] == historical,
             "Restoration rewrote its historical evidence")
    _require(state["workspaceLock"] == LOCK and state["workspaceLockHeldDuringMutation"] is True,
             "Original workspace lock was not held")
    _require(state["currentBuildAbsentBeforeCreate"] is True
             and state["productsDestinationExclusivelyAbsent"] is True
             and state["restoreSource"] == str(PRESERVED)
             and state["restoreDestination"] == str(CURRENT), "Unexpected restoration target")
    _require(state["cloneSourceSHA256"] == CLONE_SOURCE
             and state["cloneFunctionSHA256"] == CLONE_FUNCTION,
             "Original native clone implementation was replaced")
    clone = state["cloneResult"]
    _require(clone["return_code"] == 0 and clone["copy_state_read"] == 0
             and clone["data_bytes_copied"] == 0
             and clone["events"]["data_fallback_attempts"] == 0
             and clone["events"]["callback_errors"] == 0
             and clone["events"]["deadline_abort"] is False, "Clone fallback or failure")
    for key in ("newBuilds", "newResolves", "newUIInvocations", "timestampNormalizations",
                "preservedPayloadWrites", "historicalEvidenceWrites", "deletions"):
        _require(type(state[key]) is int and state[key] == 0, "Forbidden restoration effect: " + key)
    _require(state["preservedPhysicalBefore"] == state["preservedPhysicalAfter"],
             "Preserved root moved during restoration")
    manifests = state["savedManifests"]
    _require(set(manifests) == {"preserved-before", "restored-current", "preserved-after"},
             "All three complete restoration manifests are required")
    for label, row in manifests.items():
        _ref(row, RUNTIME / (label + ".json"))
        _require(row["sha256"] == FIXED and row["bytes"] == FIXED_BYTES,
                 "A restoration manifest adopted a new baseline")
        saved_bytes(row, deadline)
    _require(closed["savedManifests"] == manifests
             and authority["savedManifests"] == manifests, "Closed manifest references diverge")

    restored = _boundary(authority["restoredCurrentPhysicalBoundary"])
    _require(restored == state["currentPhysicalBeforeVerification"]
             == state["currentPhysicalAfterVerification"]
             == closed["restoredCurrentPhysicalBoundary"], "Restored boundary is not closed")
    # Fields 6-10 (nlink, size, mtime, ctime, flags) are newly recorded observations.
    # They are stable within each held-FD operation, not equated to old directories.
    for label in ("parent", "source"):
        before = historical["nativeRows"][label]
        after = restored["nativeRows"][label]
        _require(all(before[i] == after[i] for i in (0, 2, 3, 4)),
                 "Device, type/mode or ownership changed outside this draft")
    _require(time.monotonic() < deadline, "Receipt-read deadline exceeded")
    return {"authorityRef": authority_row, "authority": authority,
            "historicalSourcePhysicalBoundary": historical,
            "restoredCurrentPhysicalBoundary": restored,
            "liveProductsEqualityGranted": False}


def require_restored_boundary(context, live_witness):
    """Require a new live original-guard witness; no traversal or mutation here."""
    witness = _boundary(live_witness)
    expected = context["restoredCurrentPhysicalBoundary"]
    for label in ("parent", "source"):
        _require(witness["nativeRows"][label][:5] == expected["nativeRows"][label][:5],
                 "Current name no longer denotes the closed restored directory")
    return {"authority": context["authorityRef"], "boundary": witness,
            "historicalSourcePhysicalBoundary": context["historicalSourcePhysicalBoundary"],
            "liveProductsEqualityGranted": False}
