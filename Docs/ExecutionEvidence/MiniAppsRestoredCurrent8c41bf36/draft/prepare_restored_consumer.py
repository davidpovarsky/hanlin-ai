"""Pure byte preparation for the separately reviewed restored-current consumer.

No file access, process, installation, grant creation or native operation occurs.
Callers provide genuine reviewed source/grant/coordination/closed-authority bytes.
The returned candidate files require exclusive installation by the original owner.
"""
import ast
import hashlib
import json

B = "/Users/m1/builds/hanlin-miniapps-release-8c41bf36"
PACKET = B + "/evidence/mini8403-restored-current-source01"
UI_ROOT = B + "/evidence/mini8403-original-ui12-restored-current-runtime01"
AUTHORITY_PATH = B + "/evidence/mini8403-products13-restored-current-actual-closure01/RESTORED-CURRENT-AUTHORITY.json"
SOURCE = "22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3"
TREE = "b9f96d9a621b12306c191abe453993d93960984c"
ORIGINAL_PLAN_SHA = "3569ae8d687c398dbc4671f93600481eca00fcf8da01e7d5758f9d16f28ecd7f"
ORIGINAL_UI_SHA = "b5b99ee5beef9712d0054372fd0aab488e7c8c6f282103178aed7084f869e1af"
TOKENS = {
    "__BUILD_RECEIPT_SHA256__": "buildReceiptSHA256",
    "__PRODUCTS_CUSTODY_SHA256__": "productsCustodySHA256",
    "__RUNTIME_PLAN_SHA256__": "runtimePlanSHA256",
    "__RUNTIME_PHASE_BINDING_SHA256__": "selfSHA256",
}


def require(value, message):
    if not value:
        raise ValueError(message)


def digest(raw):
    require(isinstance(raw, bytes), "Exact bytes required")
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, indent=2, sort_keys=True) + "\n").encode("utf-8")


def ref(path, raw):
    return {"path": path, "bytes": len(raw), "sha256": digest(raw)}


def object_bytes(raw):
    require(0 < len(raw) <= 4 * 1024**2, "Bounded nonempty metadata required")
    value = json.loads(raw)
    require(isinstance(value, dict), "Object required")
    return value


def original_values(original_plan_raw, packet_plan_raw):
    require(len(original_plan_raw) == 7081 and digest(original_plan_raw) == ORIGINAL_PLAN_SHA,
            "Original complete UI17 plan changed")
    original = object_bytes(original_plan_raw)
    plan = object_bytes(packet_plan_raw)
    require(plan["source"] == original["source"] == SOURCE
            and plan["tree"] == original["tree"] == TREE,
            "Fixed source changed")
    require(plan["originalRuntimePlan"] == original, "Packet rewrote the original runtime plan")
    require(original["selection"]["expectedTests"] == 12
            and len(set(original["selection"]["selectors"])) == 12,
            "Original exact selector set changed")
    return original, plan


def prepare_runtime_plan(original_plan_raw, packet_plan_raw, restored_authority_raw):
    """Add only the actual independently closed restored authority reference."""
    original, plan = original_values(original_plan_raw, packet_plan_raw)
    authority = object_bytes(restored_authority_raw)
    require(authority["schema"] == "HANLIN_MINI_RESTORED_CURRENT_PRODUCTS_AUTHORITY_V1"
            and authority["status"] == "ACTUAL_CLOSED_RESTORED_CURRENT_PRODUCTS_AUTHORITY",
            "A closed actual restoration authority is required")
    require(authority["source"] == SOURCE and authority["tree"] == TREE
            and authority["originalCustody"]["sha256"] == original["productsCustodySHA256"]
            and authority["originalBuildReceiptSHA256"] == original["buildReceiptSHA256"],
            "Original content provenance changed")
    require(authority["sourcePlan"] == ref(PACKET + "/PLAN.json", packet_plan_raw),
            "Restoration used another source plan")
    require(authority["fixedManifest"]["sha256"] == plan["originalContent"]["manifestSHA256"]
            and authority["preservedRoot"] == plan["paths"]["preserved"]
            and authority["currentRoot"] == plan["paths"]["current"],
            "Restoration roots or fixed baseline changed")
    result = dict(original)
    result["restoredCurrentAuthority"] = ref(AUTHORITY_PATH, restored_authority_raw)
    return encoded(result)


def prepare_consumer(*, original_plan_raw, packet_plan_raw, manifest_raw, peer_raw,
                     source_files, ui_manifest_raw, restored_authority_raw,
                     runtime_plan_raw, verifier_coordination_raw,
                     runtime_coordination_raw, consumer_grant_raw):
    """Return exact phase-binding/runtime bytes; never manufacture review or admission.

    Order is acyclic: reviewed packet -> actual restoration -> authority -> runtime
    plan -> fresh coordination -> consumer grant -> phase binding -> four tokens.
    The consumer grant must not contain the later phase-binding digest.
    """
    original, plan = original_values(original_plan_raw, packet_plan_raw)
    manifest = object_bytes(manifest_raw)
    peer = object_bytes(peer_raw)
    grant = object_bytes(consumer_grant_raw)
    ui = object_bytes(ui_manifest_raw)
    require(len(ui_manifest_raw) == 50307 and digest(ui_manifest_raw) == ORIGINAL_UI_SHA,
            "Original UI17 metadata changed")
    refs = {"sourceManifest": ref(PACKET + "/MANIFEST.json", manifest_raw),
            "sourcePeer": ref(PACKET + "/REVIEW.json", peer_raw),
            "sourcePlan": ref(PACKET + "/PLAN.json", packet_plan_raw)}
    require(manifest["schema"] == "HANLIN_MINI_RESTORED_CURRENT_SOURCE_PACKET_V1"
            and manifest["source"] == peer["source"] == SOURCE
            and manifest["tree"] == TREE
            and manifest["planSHA256"] == digest(packet_plan_raw), "Source packet mismatch")
    require(peer["status"] == "SOURCE_PROCEDURE_PEER_PASS"
            and peer["sourceManifest"] == refs["sourceManifest"]
            and peer["sourcePlan"] == refs["sourcePlan"]
            and peer["sourceFiles"] == manifest["files"], "Complete genuine source review required")
    names = [row["file"] for row in manifest["files"]]
    require(len(names) == len(set(names)) and set(names) == set(source_files),
            "Exact complete source-file byte map required")
    for row in manifest["files"]:
        raw = source_files[row["file"]]
        require(len(raw) == row["bytes"] and digest(raw) == row["sha256"],
                "Source file changed: " + row["file"])
    runtime_plan = object_bytes(runtime_plan_raw)
    require(runtime_plan_raw == prepare_runtime_plan(original_plan_raw, packet_plan_raw,
                                                    restored_authority_raw),
            "Only the exact permitted runtime-plan extension is allowed")
    require(grant["schema"] == "HANLIN_MINI_RESTORED_CURRENT_PHASE_BINDING_V1"
            and grant["status"] == "GRANTED_ONCE" and grant["issuer"] == "/root"
            and grant["phase"] == "consumer" and grant["callsAlreadyInvoked"] == 0,
            "A fresh distinct once grant is required")
    require(grant["source"] == SOURCE and grant["tree"] == TREE
            and grant["workspaceLock"] == plan["workspaceLock"], "Grant scope mismatch")
    for key, row in refs.items():
        require(grant[key] == row, "Grant did not bind " + key)
    require(grant["limits"] == plan["requestedLimits"]["consumer"]
            and grant["admission"]["originalOwnerJoined"] is True
            and grant["admission"]["historicalBudgetsReused"] is False
            and grant["admission"]["currentResourceAdmissionRequired"] is True,
            "Owner/resource admission is not current")
    require(grant["runtimePlan"] == ref(UI_ROOT + "/plan.json", runtime_plan_raw)
            and grant["restoredCurrentAuthority"] == runtime_plan["restoredCurrentAuthority"],
            "Actual runtime/authority inputs diverge")
    require("runtimePhaseBinding" not in grant and "runtimePhaseBindingSHA256" not in grant,
            "Consumer grant must precede the phase binding, avoiding a hash cycle")
    verifier_ref = ref(PACKET + "/VERIFIER-COORDINATION.json", verifier_coordination_raw)
    runtime_ref = ref(PACKET + "/RUNTIME-COORDINATION.json", runtime_coordination_raw)
    verifier_coord = object_bytes(verifier_coordination_raw)
    runtime_coord = object_bytes(runtime_coordination_raw)
    require(verifier_coord["phase"] == "products-verification-restored-current"
            and runtime_coord["phase"] == "runtime", "Wrong fresh coordinated phases")
    for value, row in [(verifier_coord, verifier_ref), (runtime_coord, runtime_ref)]:
        require(value["source"] == SOURCE and value["gateDispatchAuthorized"] is True
                and value["remainingAllocationsScope"] == "OTHER_OWNERS_ONLY"
                and value["restoredCurrentAuthority"] == runtime_plan["restoredCurrentAuthority"],
                "New coordination is incomplete")
        require(row in grant["admission"]["coordinationInputs"],
                "Grant does not bind this actual coordination input")
        for required in [*refs.values(), runtime_plan["restoredCurrentAuthority"]]:
            require(sum(item["path"] == required["path"] and item["sha256"] == required["sha256"]
                        for item in value["authorityReceiptBindings"]) == 1,
                    "Coordination omits a source/authority input")
    require(sum(item["path"] == verifier_ref["path"] and item["sha256"] == verifier_ref["sha256"]
                for item in runtime_coord["authorityReceiptBindings"]) == 1,
            "UI resource coordination must include its one verifier")
    phase = {key: original[key] for key in [
        "source", "tree", "sourcePlanSHA256", "buildReceiptSHA256", "productsCustodySHA256",
        "resolveQualificationSHA256", "dependencyQualificationSHA256",
        "postBuildConsumerManifestSHA256", "postBuildConsumerPeerSHA256",
        "uiConsumerManifestSHA256", "uiConsumerPeerSHA256", "productsClosure",
        "freshCustodyAuthority", "currentPackageCacheAuthority"]}
    phase.update(procedureManifestSHA256=original["sourceProcedureManifestSHA256"],
                 resourcesQualificationSHA256=original["device"]["resourcesQualificationSHA256"],
                 runtimePlanSHA256=digest(runtime_plan_raw),
                 productsVerification=ui["productsVerification"],
                 productsVerificationCoordination=verifier_ref,
                 coordinationSHA256=digest(runtime_coordination_raw),
                 restoredCurrentAuthority=runtime_plan["restoredCurrentAuthority"],
                 restoredCurrentConsumerBindingSHA256=digest(consumer_grant_raw))
    phase_raw = encoded(phase)
    template = source_files["run-original-mini8403-ui-restored-current.template.py"]
    text = template.decode("utf-8")
    values = dict(phase, selfSHA256=digest(phase_raw))
    counts = {}
    for token, key in TOKENS.items():
        counts[token] = text.count(token)
        value = values[key]
        require(counts[token] > 0 and isinstance(value, str) and len(value) == 64
                and all(c in "0123456789abcdef" for c in value), "Invalid four-token expansion")
        text = text.replace(token, value)
    require(not any(token in text for token in TOKENS), "Unexpanded runtime token")
    ast.parse(text)
    runtime_raw = text.encode("utf-8")
    return {"phaseBinding": phase_raw, "runtimeProgram": runtime_raw,
            "preparation": encoded({
                "status": "SOURCE_CANDIDATE_BYTES_ONLY_NO_INSTALL_OR_EXECUTION",
                "sourceManifest": refs["sourceManifest"], "sourcePeer": refs["sourcePeer"],
                "sourcePlan": refs["sourcePlan"],
                "runtimePlan": grant["runtimePlan"],
                "consumerGrant": ref(PACKET + "/CONSUMER-BINDING.json", consumer_grant_raw),
                "phaseBinding": ref(PACKET + "/ACTUAL-PHASE-BINDING.json", phase_raw),
                "runtimeProgram": ref(plan["roots"]["runtimeProgram"], runtime_raw),
                "restoredCurrentAuthority": runtime_plan["restoredCurrentAuthority"],
                "replacementCounts": counts, "installationPerformed": False,
                "runtimePerformed": False, "nativeAuthorityCreated": False})}
