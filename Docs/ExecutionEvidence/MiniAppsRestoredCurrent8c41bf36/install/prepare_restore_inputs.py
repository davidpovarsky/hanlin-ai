"""Pure preparation of exact prospective inputs. No files, network or processes.

The caller supplies genuine Root/coordinator decisions. Templates contain null
current values and are never accepted as grants. Returned strings are not installed.
"""
import base64
import copy
import datetime
import hashlib
import json

B = "/Users/m1/builds/hanlin-miniapps-release-8c41bf36"
P = B + "/evidence/mini8403-restored-current-source01"
D = B + "/evidence/mini8403-products13-fresh-custody-verifier-source08"
SOURCE = "22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3"
TREE = "b9f96d9a621b12306c191abe453993d93960984c"
LOCK = "/Users/m1/.local/state/mac-storage/locks/4ea2051dd05c608a53531aca.workspace.lock"
RESTORE_ROOT = B + "/evidence/mini8403-products13-restored-current-runtime01"
ORIGINAL_PLAN = (59548, "1ef85436d22019e33c72dd4328e1fbbac1089138ec9b5eea13f485d2ac654539")
ORIGINAL_SOURCE_PLAN_SHA256 = "798a5020203346d90f3bba88b66d49f2b45338d5a08af54674fb4ab2567e77fc"
RESTORE_LIMITS = {"workSeconds": 600, "cleanupSeconds": 60, "outerSeconds": 660,
                  "newBytes": 536870912, "rssBytes": 1073741824,
                  "evidenceBytes": 33554432, "cloneSeconds": 110}
INSTALL_LIMITS = {"newBytes": 2097152, "rssBytes": 134217728,
                  "workSeconds": 20, "cleanupSeconds": 10, "outerSeconds": 30,
                  "sourceBytes": 255151, "files": 12, "maxResultBytes": 32768}
SOURCE_REFS = {
    "sourceManifest": {"path": P + "/MANIFEST.json", "bytes": 1915,
        "sha256": "1e29d47a7c723a4e38e07dd6a0b3bc215cb217296fc550ff2bac038563b2f06f"},
    "sourcePeer": {"path": P + "/REVIEW.json", "bytes": 6383,
        "sha256": "c2ad2a9481d0c70d9494bb28ddcc00ea69b3d9beaa1ebf970c53ee2f1993c64c"},
    "sourcePlan": {"path": P + "/PLAN.json", "bytes": 17703,
        "sha256": "1bbff6949041b94bfb45ba09a936897722d3a815b0564f25353ee2d08fa3558a"},
}
DIAGNOSTIC_REFS = [
    {"path": D + "/MANIFEST.json", "bytes": 39716,
     "sha256": "b1f8a8c4d697defbbff04134d437ca0938f7b62a74f02bf1be50cac7a651944f"},
    {"path": D + "/REVIEW.json", "bytes": 2828,
     "sha256": "45d0b46d75c92a527a526c8f42050e3940b80d4a06a4fdfa8fc3ba2c0e918c98"},
    {"path": D + "/PLAN.json", "bytes": ORIGINAL_PLAN[0], "sha256": ORIGINAL_PLAN[1]},
]
SOURCE_INSTALL_REQUEST = (365555, "fdc96c8693d4eb9f31b842464c6d7c5bef223477190c57ec415848ea4e4bfb97")
RESTORE_REQUEST = (4872, "ad78b558e808f397261f68f8bde0ec0654eba60279b3c79204ac9ea801c1b5de")
INSTALL_BUNDLE = {"bytes": 263642, "sha256": "cf22f5dcfd560842b18ad2a32e54d8c6bf271678ee8434c8d00126463f0abbcc"}


def require(value, message):
    if not value:
        raise ValueError(message)


def raw(value):
    require(isinstance(value, (str, bytes)), "Exact serialized input required")
    return value.encode("utf-8") if isinstance(value, str) else value


def pin(value):
    body = raw(value)
    return {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()}


def unique_object(pairs):
    value = {}
    for key, item in pairs:
        require(key not in value, "Duplicate JSON key")
        value[key] = item
    return value


def decode(value):
    return json.loads(raw(value), object_pairs_hook=unique_object)


def encode(value):
    return json.dumps(value, indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def pinned(value, expected):
    observed = pin(value)
    require((observed["bytes"], observed["sha256"]) == expected, "Pinned input changed")
    return decode(value)


def nonempty(value, label):
    require(isinstance(value, str) and bool(value.strip()), "Missing actual " + label)
    require("$ACTUAL_" not in value, "Unfilled " + label)
    return value


def timestamp(value):
    nonempty(value, "time")
    parsed = datetime.datetime.fromisoformat(value)
    require(parsed.tzinfo is not None, "Naive timestamp")
    return parsed


def interval(actual, prepared_at_utc):
    now = timestamp(prepared_at_utc)
    start, end = timestamp(actual["issuedAtUTC"]), timestamp(actual["entryDeadlineUTC"])
    require(start <= now <= end and 0 < (end - start).total_seconds() <= 900,
            "Actual once entry interval is not current")
    require(type(actual["callsAlreadyInvoked"]) is int and actual["callsAlreadyInvoked"] == 0,
            "An entered grant cannot be prepared again")


def nonnegative(value, label):
    require(type(value) is int and value >= 0, "Invalid actual " + label)
    return value


def historical_ref(row):
    require(isinstance(row, dict) and set(row) in (
        {"path", "sha256"}, {"path", "bytes", "sha256"}), "Invalid historical reference shape")
    path, digest = row["path"], row["sha256"]
    require(isinstance(path, str) and path.startswith("/Users/m1/builds/")
            and "/../" not in path and "/./" not in path and "\\" not in path
            and "\n" not in path, "Unexpected historical path")
    require(isinstance(digest, str) and len(digest) == 64
            and all(x in "0123456789abcdef" for x in digest), "Invalid historical digest")
    if "bytes" in row:
        nonnegative(row["bytes"], "reference size")
        if row["bytes"] == 0:
            require(digest == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
                    and path.endswith((".stdout.log", ".stderr.log")), "Unexpected empty reference")
    return copy.deepcopy(row)


def required_bindings(original_source08_plan):
    original = pinned(original_source08_plan, ORIGINAL_PLAN)
    require(original["source"] == SOURCE and original["tree"] == TREE
            and len(original["requiredCoordinationBindings"]) == 94,
            "Wrong original source08 plan")
    rows = original["requiredCoordinationBindings"] + [
        original["currentPackageCacheAuthority"], original["freshCustodyAuthority"]
    ] + DIAGNOSTIC_REFS + list(SOURCE_REFS.values())
    result, seen = [], {}
    for supplied in rows:
        row = historical_ref(supplied)
        previous = seen.get(row["path"])
        if previous is not None:
            require(previous["sha256"] == row["sha256"], "Conflicting binding digest")
            require("bytes" not in previous or "bytes" not in row
                    or previous["bytes"] == row["bytes"], "Conflicting binding size")
            continue
        seen[row["path"]] = row
        result.append(row)
    require(len(result) == 100, "Original binding set unexpectedly changed")
    return result


def build_restore_coordination(original_source08_plan, actual, prepared_at_utc):
    """actual is the genuine coordinator decision, never a proposed status."""
    require(actual["status"] == "AUTHORIZED_CURRENT_RESTORE_COORDINATION"
            and actual["issuer"] == "/root" and actual["phase"] == "products-restoration-current",
            "An actual coordinator decision is required")
    require(actual["gateDispatchAuthorized"] is True and actual["restorationAllowed"] is True
            and actual["originalOwnerJoined"] is True, "Restoration is not currently admitted")
    require(actual["source"] == SOURCE and actual["tree"] == TREE
            and actual["workspaceLock"] == LOCK and actual["runtimeRoot"] == RESTORE_ROOT
            and actual["limits"] == RESTORE_LIMITS, "Coordinator decision covers another scope")
    owner = nonempty(actual["executorOwner"], "executor owner")
    require(isinstance(actual["originalOwnerJoin"], dict) and actual["originalOwnerJoin"]
            and isinstance(actual["currentResourceAdmission"], dict) and actual["currentResourceAdmission"],
            "Retain the actual owner and resource evidence")
    now, at = timestamp(prepared_at_utc), timestamp(actual["atUTC"])
    require(0 <= (now - at).total_seconds() <= 600, "Stale restoration coordination")
    require(actual["remainingAllocationsScope"] == "OTHER_OWNERS_ONLY",
            "Own allocation must not be double-counted")
    value = {
        "schema": "HANLIN_MINI_RESTORED_CURRENT_COORDINATION_V1",
        "status": actual["status"], "phase": "products-restoration-current",
        "owner": "/root", "source": SOURCE, "tree": TREE, "workspaceLock": LOCK,
        "runtimeRoot": RESTORE_ROOT, "limits": copy.deepcopy(RESTORE_LIMITS),
        "sourcePlanSHA256": ORIGINAL_SOURCE_PLAN_SHA256, "atUTC": actual["atUTC"],
        "gateDispatchAuthorized": True,
        "remainingFutureDiskBytes": nonnegative(actual["remainingFutureDiskBytes"], "other-owner disk"),
        "remainingFutureRSSBytes": nonnegative(actual["remainingFutureRSSBytes"], "other-owner RSS"),
        "remainingAllocationsScope": "OTHER_OWNERS_ONLY",
        "runtimeEvidenceBudgetBytes": RESTORE_LIMITS["evidenceBytes"],
        "authorityReceiptBindings": required_bindings(original_source08_plan),
        "custodyPhaseAllowed": False, "nativeBuildOrTestAllowed": False,
        "restorationAllowed": True, "executorOwner": owner,
        "originalOwnerJoin": copy.deepcopy(actual["originalOwnerJoin"]),
        "currentResourceAdmission": copy.deepcopy(actual["currentResourceAdmission"]),
    }
    text = encode(value)
    return {"text": text, "reference": {"path": P + "/RESTORE-COORDINATION.json", **pin(text)}}


def build_restore_binding(original_source08_plan, coordination_text, actual_grant_text, prepared_at_utc):
    """Validate and preserve the exact genuine Root grant bytes without rewriting them."""
    actual = decode(actual_grant_text)
    coord = decode(coordination_text)
    require(coord["status"] == "AUTHORIZED_CURRENT_RESTORE_COORDINATION"
            and coord["phase"] == "products-restoration-current"
            and coord["owner"] == "/root" and coord["source"] == SOURCE
            and coord["tree"] == TREE and coord["workspaceLock"] == LOCK
            and coord["limits"] == RESTORE_LIMITS and coord["runtimeRoot"] == RESTORE_ROOT
            and coord["sourcePlanSHA256"] == ORIGINAL_SOURCE_PLAN_SHA256
            and coord["gateDispatchAuthorized"] is True and coord["restorationAllowed"] is True
            and coord["custodyPhaseAllowed"] is False and coord["nativeBuildOrTestAllowed"] is False
            and coord["runtimeEvidenceBudgetBytes"] == RESTORE_LIMITS["evidenceBytes"]
            and coord["remainingAllocationsScope"] == "OTHER_OWNERS_ONLY"
            and coord["authorityReceiptBindings"] == required_bindings(original_source08_plan),
            "Coordination does not bind this exact restoration")
    nonnegative(coord["remainingFutureDiskBytes"], "other-owner disk")
    nonnegative(coord["remainingFutureRSSBytes"], "other-owner RSS")
    require(0 <= (timestamp(prepared_at_utc) - timestamp(coord["atUTC"])).total_seconds() <= 600,
            "Coordination expired before grant preparation")
    require(actual["schema"] == "HANLIN_MINI_RESTORED_CURRENT_PHASE_BINDING_V1"
            and actual["status"] == "GRANTED_ONCE" and actual["issuer"] == "/root"
            and actual["phase"] == "restore", "A genuine Root restore grant is required")
    interval(actual, prepared_at_utc)
    coord_ref = {"path": P + "/RESTORE-COORDINATION.json", **pin(coordination_text)}
    require(actual["source"] == SOURCE and actual["tree"] == TREE
            and actual["workspaceLock"] == LOCK and actual["limits"] == RESTORE_LIMITS
            and all(actual[key] == value for key, value in SOURCE_REFS.items())
            and actual["admission"]["coordinationInputs"] == [coord_ref]
            and actual["outerCaller"] == {"bytes": 3876, "sha256": "94e0e016368c9e1b8cb9f955b0b9685a62f79f61444a388eecf45212a7d800e1"}
            and actual["outerRequestTemplate"] == {"bytes": RESTORE_REQUEST[0], "sha256": RESTORE_REQUEST[1]}
            and actual["noConsumerAdmission"] is True,
            "Actual Root grant does not cover these exact inputs and limits")
    owner = nonempty(actual["executorOwner"], "executor owner")
    require(owner == coord["executorOwner"], "Actual executor owner changed")
    require(actual["admission"]["originalOwnerJoined"] is True
            and actual["admission"]["currentResourceAdmissionRequired"] is True
            and actual["admission"]["historicalBudgetsReused"] is False,
            "Actual restore admission is incomplete")
    text = raw(actual_grant_text).decode("utf-8")
    require(0 < len(raw(text)) <= 65536, "Actual Root grant exceeds64KiB")
    return {"text": text, "reference": {"path": P + "/RESTORE-BINDING.json", **pin(text)}}


def build_restore_request(original_source08_plan, template_text, coordination_text,
                          actual_grant_text, prepared_at_utc):
    """Returns tool arguments only after validating the exact current Root grant."""
    request = pinned(template_text, RESTORE_REQUEST)
    grant = build_restore_binding(original_source08_plan, coordination_text,
                                  actual_grant_text, prepared_at_utc)
    coord_ref = {"path": P + "/RESTORE-COORDINATION.json", **pin(coordination_text)}
    require(request["args"] == ["$ACTUAL_RESTORE_BINDING_SHA256", "$ACTUAL_RESTORE_COORDINATION_SHA256"],
            "Restore template placeholders changed")
    request["args"] = [grant["reference"]["sha256"], coord_ref["sha256"]]
    return request


def build_source_install_request(template_text, actual_grant_text, prepared_at_utc):
    """Use only after Root separately issues the tiny metadata phase grant."""
    request = pinned(template_text, SOURCE_INSTALL_REQUEST)
    actual = decode(actual_grant_text)
    require(actual["schema"] == "HANLIN_MINI_SOURCE_INSTALL_BINDING_V1"
            and actual["status"] == "GRANTED_ONCE" and actual["issuer"] == "/root"
            and actual["phase"] == "restored-current-source-install",
            "A real source-install grant is required")
    interval(actual, prepared_at_utc)
    require(actual["source"] == SOURCE and actual["tree"] == TREE
            and actual["target"] == P and actual["bundle"] == INSTALL_BUNDLE
            and actual["limits"] == INSTALL_LIMITS, "Wrong source-install scope")
    nonempty(actual["executorOwner"], "source-install owner")
    require(actual["admission"]["originalOwnerJoined"] is True
            and actual["admission"]["freshTinyMetadataPhase"] is True
            and actual["admission"]["borrowedFromRestore"] is False
            and actual["admission"]["coordinationEvidence"],
            "Source installation has no separate current admission")
    grant_bytes = raw(actual_grant_text)
    require(0 < len(grant_bytes) <= 32768, "Source-install grant exceeds32KiB")
    require(request["args"] == ["$ACTUAL_SOURCE_INSTALL_GRANT_BASE64", "$ACTUAL_SOURCE_INSTALL_GRANT_SHA256"],
            "Source-install placeholders changed")
    request["args"] = [base64.b64encode(grant_bytes).decode("ascii"), pin(grant_bytes)["sha256"]]
    return request
