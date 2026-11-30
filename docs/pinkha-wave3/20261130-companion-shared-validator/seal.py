"""Seal the exact six-path source, actual new pure checks, and finite compatibility delta."""
from pathlib import Path
import copy
import hashlib
import json

ROOT = Path(__file__).resolve().parent
WORK = ROOT.parent


def identity(raw):
    if isinstance(raw, str):
        raw = raw.encode()
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
            "gitBlob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}


def ref(path):
    path = Path(path)
    return {"path": str(path.relative_to(ROOT)) if path.is_relative_to(ROOT) else str(path),
            **identity(path.read_bytes())}


def dump(name, value):
    path = ROOT / name
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")
    return ref(path)


inverse = json.loads((ROOT / "whole-source-inverse.json").read_text())
source_proof = json.loads((ROOT / "source-proof.json").read_text())
spec = json.loads((ROOT / "after/spec.json").read_text())
prior = json.loads((ROOT / "before/spec.json").read_text())
assert spec["ready"] is False
spec_inverse = next(row for row in inverse["files"] if row["kind"] == "typed-json")
current = copy.deepcopy(prior)


def apply(op, reverse=False):
    parent = current
    for part in op["path"][:-1]:
        parent = parent[part]
    key = op["path"][-1]
    if op["op"] == "replace":
        before, after = (op["after"], op["before"]) if reverse else (op["before"], op["after"])
        assert parent[key] == before
        parent[key] = copy.deepcopy(after)
    elif (op["op"] == "add") != reverse:
        assert key not in parent
        parent[key] = copy.deepcopy(op["after"] if not reverse else op["before"])
    else:
        assert parent[key] == (op["before"] if not reverse else op["after"])
        del parent[key]


for operation in spec_inverse["operations"]:
    apply(operation)
assert current == spec and json.dumps(current, indent=2, ensure_ascii=False)+"\n" == (ROOT / "after/spec.json").read_text()
for operation in reversed(spec_inverse["operations"]):
    apply(operation, reverse=True)
assert json.dumps(current, indent=2, ensure_ascii=False)+"\n" == (ROOT / "before/spec.json").read_text()

actual_root = ROOT / "pure-admission-actual1"
receipt = json.loads((actual_root / "receipt.json").read_text())
result = json.loads((actual_root / "result.json").read_text())
assert receipt["status"] == "PASS_THREE_NEW_PURE_SHARED_VALIDATOR_BOUNDARIES_ONLY" and receipt["exitCode"] == 0
assert result["testsRun"] == 3 and result["successful"] and not result["failures"] and not result["errors"] and not result["skipped"]
assert receipt["audit"]["denied"] == [] and receipt["audit"]["processAttempts"] == receipt["audit"]["networkAttempts"] == 0
assert [row["status"] for row in receipt["childObservations"]] == ["NO_CHILDREN_ECHILD", "NO_CHILDREN_ECHILD"]
before_inputs = json.loads((actual_root / "source-before.json").read_text())
after_inputs = json.loads((actual_root / "source-after.json").read_text())
assert before_inputs == after_inputs and receipt["sourceUnchanged"] is True
actual_refs = [ref(actual_root / name) for name in
               ("receipt.json", "result.json", "original.log", "process-exit.json", "source-before.json", "source-after.json", "policy.json")]
validation = {
    "schema": "hanlin-companion-shared-validator-new-admission-qualification-v1",
    "status": "PASS_THREE_NEW_PURE_BOUNDARIES_ONLY", "inputPlan": ref(ROOT / "validation-plan.json"),
    "controller": ref(ROOT / "run_pure_boundaries.py"), "ownerInverse": ref(ROOT / "pure-owner-full-inverse.json"),
    "tests": ref(ROOT / "test_shared_validator_admission.py"), "originals": actual_refs,
    "exactNewMethods": receipt["selectedMethods"], "testsRun": 3, "refusalSubcases": 12,
    "elapsedSeconds": receipt["durationSeconds"], "originalLogSeconds": 0.443,
    "sourceAndStagedMetadataUnchanged": True, "positiveECHILDBeforeAndAfter": True,
    "processAttempts": 0, "networkAttempts": 0, "ownedAllocationBytes": receipt["owned"]["allocatedBytes"],
    "limits": receipt["policy"], "swiftOrApplicationAcceptance": False,
    "acceptedHistoricalMethodsReplayed": 0,
}
validation_ref = dump("validation-qualification.json", validation)

original_compat = json.loads((WORK / "companion_compatibility1/packet/compatibility.json").read_text())
native_follower = json.loads((WORK / "companion_compatibility1/native-batch-successor/native-batch-follower.json").read_text())
platform = "AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift"
runtime = "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppAssistantToolRuntime.swift"
correction = spec["preparationEvidenceReuse"]["sharedAssistantSourceCorrection"]
changes = {row["path"]: row for row in correction["rows"]}
before_row = original_compat["receiverJoin"]["rows"][platform]
assert before_row["companion"] == before_row["application"] == {**changes[platform]["before"], "mode": "100644"}
after_row = copy.deepcopy(before_row)
after_row["companion"] = {**changes[platform]["after"], "mode": "100644"}
after_row["relation"] = "EXACT_ORIGINAL_VALIDATOR_RELOCATED_IN_COMPANION_SHARED_SOURCE"
assert len(original_compat["receiverJoin"]["rows"]) == 18
closure = json.loads((WORK / "companion_compatibility1/packet/source-closure.json").read_text())
closure_row = next(row for row in closure["allTrackedSourceAndResourceRows"] if row["path"] == platform)
assert not any(row["path"] == runtime for row in closure["allTrackedSourceAndResourceRows"])
selected_files = [{"path": row["path"], "mode": row["mode"], "before": row["before"], "after": row["after"]}
                  for row in inverse["files"]]
compatibility = {
    "schema": "hanlin-cross-app-shared-validator-relocation-follower-v1",
    "status": "PASS_SOURCE_SCOPE_PENDING_EXACT_CHILD_PUBLICATION_AND_PRODUCTS",
    "ready": False, "repository": "davidpovarsky/hanlin-ai",
    "applicationSDK": {"commit": "9e35545895e5da16fc7f8e961ee6d42cc75e2140",
                       "tree": "72a88a9a39b3d17939a0c264fcfc7cf44fb032bb", "changedByThisProposal": False},
    "companion": {"commit": None, "tree": None,
        "requiredSoleParent": "19a2914573ae281f2cb41510abd78e4543d63734",
        "requiredParentTree": "3b9d810aa94619e679911d0cf54eee212a8d1ec5",
        "baseProductSourceCommit": "4f1be30b4ee52e1d7836eea87464cf082382a4bf",
        "exactPublicationScope": selected_files,
        "noGenericDescendantAdmission": True},
    "originalCompatibility": native_follower["originalCompatibility"],
    "originalPacketIndex": native_follower["originalPacketIndex"],
    "declaredMembership": native_follower["declaredMembership"],
    "exactPriorFollowers": {"SDKInstaller": "77e9e45e7e0b09559f9ba3ff3a02806325086e8e",
        "companionDiagnostic": "899449bff40ea54336d6f1251d7524c5c7af52b5",
        "SDKNativeBatch": "f1d9d64a5e88d1ca553f03bf5b3b576881913157"},
    "approvedSpecification": ref(ROOT / "after/spec.json"),
    "activeSpecification": None,
    "onlyFutureActivationDifference": {"path": "/ready", "before": False, "after": True},
    "sharedAssistantSourceDifference": correction["rows"],
    "receiverJoinReplacement": {"path": platform, "before": before_row, "after": after_row},
    "additionalCompanionProductionWitness": {
        "path": runtime, "before": changes[runtime]["before"], "after": changes[runtime]["after"],
        "mode": "100644", "companionEvidence": "PAIRED_SOURCE_BEFORE_AFTER_ROW",
        "miniTargetMembership": "NOT_A_MINI_SOURCE_MEMBER",
        "AIHostMeaning": "Existing AI target entry forwards once to the exact original validator now in its shared source; four executor bodies remain whole.",
        "applicationOriginal": changes[runtime]["before"],
        "applicationSourceMutation": False},
    "declaredMiniClosureReplacement": {"before": closure_row,
        "after": {**closure_row, "bytes": changes[platform]["after"]["bytes"],
                  "gitBlob": changes[platform]["after"]["gitBlob"],
                  "comparison": "EXACT_SHARED_VALIDATOR_RELOCATION_SUCCESSOR"}},
    "sourceBehaviorProof": {"originalValidator": correction["validatorBody"],
        "originalError": correction["errorDeclaration"], "unchangedExecutors": correction["unchangedExecutorMethods"],
        "wholeExtractionInverse": "dc1ead80c6e260d1e8325e904d56484c3e4a9c7a",
        "sourceProof": "e7d11e10637cdac120bbb2cc53f514a1bf1f3d5a",
        "independentPeer": "3bb2a5fcbe527b41d2d728761325f08a99fcd31e"},
    "preserved": {"original51Payloads": True, "originalDeclaredMiniRows": 2201,
        "unchangedDeclaredMiniRows": 2200, "receiverRows": 18, "unchangedReceiverRows": 17,
        "all18ApplicationRowsUnchanged": True, "pairedPhysicalRows": 16, "companionPrimaryOnlyRows": 2,
        "sharedSDKRowsUnchanged": 1025, "nativeInputsUnchanged": 16, "HostSelectorsUnchanged": 69,
        "unmodifiedFivePlatformRowsUnchanged": 384, "unmodifiedFivePinsUnchanged": 6,
        "companionRemotePinsUnchanged": 41, "originalApplicationCandidatePinsUnchanged": 78,
        "manifestOrResourceChanges": 0, "allOriginalPairedMethodsAndDeadlinesUnchanged": True,
        "processCumulativeLimit": 2048, "processUnclosedLimit": 512},
    "allowedScopes": original_compat["allowedScopes"],
    "disallowedClaims": original_compat["disallowedClaims"],
    "physicalAdmission": "Require exact final commit/tree and one-Boolean active specification. Preserve the original18 Application/16 paired+2 primary-only roles; replace only the companion Platform row as declared and require both production rows in actual paired before/after snapshots and sourceCensus.sharedAssistantSourceDifference. Require the unchanged diagnostic difference and actual original-five reuse. Never treat source equivalence as a product or runtime pass.",
    "literalPredecessorFailure": correction["originalFailure"],
    "pureAdmissionChecks": validation_ref,
    "runtime": {"newCompanionCompile": None, "newCompanionProduct": None, "newPairedUI": None,
                "applicationProduct": None, "handlerMethod": None},
}
compatibility_ref = dump("compatibility-follower.json", compatibility)
plan = {
    "schema": "hanlin-companion-shared-validator-execution-plan-v1", "ready": False,
    "base": correction["source"], "sourcePaths": selected_files,
    "workflow": ".github/workflows/validate-app-split.yml", "registeredWorkflowID": 419196373,
    "selectedJob": "sdk-mini-composition", "phases": ["restore", "lifetime-reuse", "paired"],
    "sourceScope": "Direct19a six modifications: exact shared validator/error relocation plus four admission/checkout controls. SDK9e, all manifests, packages, resources and tests remain unchanged.",
    "originalLimits": spec["limits"], "perPhaseDirectCalls": {"restore": 60, "lifetime-reuse": 7, "paired": 5},
    "perOwnerCallCap": 80, "maximumAncestorDepth": 15, "selectedCheckoutDepth": 16,
    "requiredFreshPhysicalWork": "Install and qualify real preparation outputs and run the genuine complete Xcode resolve on the current runner; prior installed files are not inherited from receipts.",
    "acceptedBehavioralReuse": {"Host191": "Existing exact151-input/runtime/native-artifact gate",
        "foreground53": "Existing exact source/compiler/raw-result gate",
        "unmodifiedFive": {"run": "46390710577", "source": "003c212adb384a3211ad338496f73df00cd4de2f",
            "sourceRows": 384, "pins": 6, "testsExecutedHere": 0},
        "previousPureMethods": "No replay; exact original exercised definitions remain preserved"},
    "requiredNewWork": ["Original HanlinMiniApps build", "Original AI_Hanlin build",
        "Original three paired UI methods", "Export actual built MiniApps once with literal later UI failure retained if applicable"],
    "pairedSelectors": ["testCompanionReturnsActualPrivateValueToOriginalChat",
        "testCompanionCancellationReturnsWithoutChangingPrivateState",
        "testOriginalPackageAndSavedStateTransferThenRollback"],
    "separateNativeHandlerAcceptance": {"method": "nativeScriptActionDeclarationsPreserveRegisteredJavaScriptState",
        "sourcePath": "AI_HLYTests/NativeScriptRuntimeWireTests.swift",
        "sourceBlob": "ab113355ec8b87b34bc07216806b08f005dc1c36", "includedInPaired3": False,
        "status": "NOT_RUN_CURRENT; separate full AI_Hanlin/AI_HLYTests carrier requested"},
    "processBudgetRisk": {"actualFailed19aPairedHistories": 1917, "unchangedCumulativeCap": 2048,
        "originalAIBuildAndUIHadNotRun": True, "remainingCount": "NOT_OBSERVED",
        "policy": "Do not enlarge/reset bounds. If this becomes the actual failure, retain the genuine Mini build and determine exact stage/product reuse under original positive closure and source gates."},
    "activation": "Root whole source/inverse review, exact direct19a publication, ready false to true only, one Root dispatch; no automatic retry.",
    "productReferences": None,
}
plan_ref = dump("execution-plan.json", plan)
index = {
    "schema": "hanlin-companion-shared-validator-source-index-v1", "repository": "davidpovarsky/hanlin-ai",
    "ready": False, "publicationBase": correction["source"]["commit"],
    "publicationBaseTree": correction["source"]["tree"], "entries": selected_files,
    "sourceFileMapping": {row["path"]: "after/" + ("controller.py" if row["path"].endswith("sdk_mini_composition.py") else
        "helper.py" if row["path"].endswith("current_preparation_reuse.py") else
        "spec.json" if row["path"].endswith("sdk_mini_composition_inputs.json") else
        "workflow.yml" if row["path"].endswith("validate-app-split.yml") else Path(row["path"]).name)
        for row in selected_files},
    "wholeInverse": ref(ROOT / "whole-source-inverse.json"), "sourceProof": ref(ROOT / "source-proof.json"),
    "compatibility": compatibility_ref, "executionPlan": plan_ref, "actualValidation": validation_ref,
    "evidence": [ref(ROOT / name) for name in ("derive.py", "seal.py", "source.diff", "test_shared_validator_admission.py",
        "validation-plan.json", "run_pure_boundaries.py", "pure-owner.before.py", "pure-owner-full-inverse.json", "derive_pure_owner.py")] + actual_refs,
    "originalFailure": {"handoff": "dd784ddc1fdae76ecdc7ca4d2ab13bb0abf0a04d",
        "qualification": "5c68f3cd52a5d6a38bc98421e0cf73964a6c67eb", "wholeMemberInventory": "495fddeae0a305e935f6704a94324fea5030f7dc"},
    "independentSwiftExtractionReview": "3bb2a5fcbe527b41d2d728761325f08a99fcd31e",
    "nativeCompile": "NOT_RUN", "newPairedAcceptance": "NOT_RUN", "applicationSDKUnchanged": True,
}
index_ref = dump("SOURCE-INDEX.json", index)
handoff = {
    "schema": "hanlin-companion-shared-validator-complete-handoff-v1", "status": "READY_FOR_ROOT_SOURCE_REVIEW_INACTIVE",
    "repository": index["repository"], "base": correction["source"], "index": index_ref,
    "wholeInverse": index["wholeInverse"], "sourceProof": index["sourceProof"],
    "actualValidation": validation_ref, "compatibility": compatibility_ref, "executionPlan": plan_ref,
    "changes": "Two exact Swift validator/error relocation bodies; four source-admission/checkout followers; no target, dependency, package, resource, test or execution-limit change.",
    "sourceInverse": {"UTF8Splices": 20, "typedJSONOperations": 11, "wholeForwardAndReverse": True},
    "controllerDefinitionsChanged": source_proof["definitions"]["controller.py"]["changed"],
    "helperDefinitionsChanged": source_proof["definitions"]["helper.py"]["changed"],
    "newPureHelperDefinitions": source_proof["definitions"]["helper.py"]["added"],
    "actualPureScope": {"methods": 3, "refusalSubcases": 12, "positiveECHILDBeforeAfter": True,
        "durationSeconds": receipt["durationSeconds"], "priorTestsReplayed": 0, "productAcceptance": False},
    "acceptedSourceReuse": "1025 imported rows,384 Platform rows/six pins,151 Host inputs,foreground sources,41 companion pins,original owner/monitor/paired runner remain exact. Actual current physical/toolchain admissions still required.",
    "oldFailure": index["originalFailure"], "earlySwiftOnlyPacketPreserved": "c9668b5c2efd6ed03c2abc3066b0c20d0940c9e0",
    "pendingBinding": "Root actual child commit/tree and active ready-only spec; then finite receiver compatibility publication. No generic descendant admission.",
    "publicationAndDispatchOwner": "Root", "productReferences": None,
}
handoff_ref = dump("HANDOFF.json", handoff)
print(json.dumps({"handoff": handoff_ref, "index": index_ref, "validation": validation_ref,
                  "compatibility": compatibility_ref, "plan": plan_ref, "sourceFiles": 6}))
