"""Authenticated test-only continuation of an original completed Gauge build.

This module does not build, resolve, create, boot, or sample anything by itself.
A separate original owned-device preparation must provide real readiness and
physical closure. The runner still executes its original readiness/test phases.
"""
from __future__ import annotations

import copy
import json
import math
import os
from pathlib import Path
import plistlib
import re
import stat

import run_original_native as native
from original_native import gauge

MODE = "ORIGINAL_GAUGE_TEST_ONLY"
SELF = "Scripts/CI/IntegrationValidation/original_native/gauge_continuation.py"
SOURCE_CHANGES = {
    "Scripts/CI/IntegrationValidation/run_original_native.py": "M",
    "Scripts/CI/IntegrationValidation/run_original_native_local_gauge.py": "M",
    SELF: "A",
    "Scripts/CI/Tests/test_original_native_gauge_continuation.py": "A",
    "Scripts/CI/Tests/fixtures/gauge05-build-boot-failure.json": "A",
}
REFERENCE_KEYS = {"kind", "buildReceipt", "buildClosure", "deviceReady", "deviceClosure"}


def regular(path):
    path = Path(path)
    native.require(path.is_absolute() and path.resolve() == path and path.is_file()
                   and not path.is_symlink() and stat.S_ISREG(path.lstat().st_mode),
                   "Missing/aliased continuation input: " + str(path))
    return path


def reference_bytes(reference):
    native.require(isinstance(reference, dict) and set(reference) == {"path", "sha256"}
                   and isinstance(reference["sha256"], str)
                   and re.fullmatch(r"[0-9a-f]{64}", reference["sha256"]),
                   "Invalid immutable continuation reference")
    path = regular(reference["path"])
    raw = path.read_bytes()
    native.require(native.sha_bytes(raw) == reference["sha256"],
                   "Continuation input bytes changed: " + str(path))
    return raw


def document(reference):
    return json.loads(reference_bytes(reference))


def successful_phase(row, name, command=None):
    ending = row.get("termination", {})
    duration = row.get("elapsedSeconds")
    native.require(row.get("name") == name and row.get("status") == "PASSED"
                   and type(row.get("exitCode")) is int and row["exitCode"] == 0
                   and type(row.get("processExitCode")) is int and row["processExitCode"] == 0
                   and bool(row.get("finishedAt"))
                   and isinstance(duration, (float, int)) and not isinstance(duration, bool)
                   and math.isfinite(duration) and duration > 0
                   and type(row.get("pgid")) is int and row["pgid"] > 1
                   and type(ending.get("exit_code")) is int and ending["exit_code"] == 0
                   and ending.get("owned_process_group") == row["pgid"]
                   and ending.get("owned_process_group_empty") is True
                   and ending.get("owned_group_status") == "CONFIRMED_EMPTY"
                   and ending.get("signal_sent") is False and ending.get("forced_kill") is False,
                   "Original phase did not naturally pass/close: " + name)
    if command is not None:
        native.require(row.get("command") == command, "Original phase command differs: " + name)


def closed_observations(closure, receipt_reference, controller, groups):
    native.require(type(controller) is int and controller > 1
                   and all(type(group) is int and group > 1 for group in groups),
                   "Missing original controller/group identity")
    native.require(closure.get("receipt") == receipt_reference
                   and closure.get("controllerPID") == controller
                   and closure.get("controllerPGID") == controller
                   and closure.get("canonicalWorkspaceLockAvailable") is True,
                   "Physical closure does not bind this original controller")
    observations = closure.get("observations")
    native.require(isinstance(observations, list) and len(observations) == 2,
                   "Require two actual physical closure observations")
    expected = set(groups) | {controller}
    for observation in observations:
        rows = observation.get("groups", [])
        native.require(bool(observation.get("at")) and len(rows) == len(expected)
                       and {row.get("group") for row in rows} == expected
                       and all(row.get("state") == "EMPTY" for row in rows),
                       "Original controller/child group has unproved physical closure")


def phase_named(receipt, name):
    rows = [row for row in receipt["phases"] if row["name"] == name]
    native.require(len(rows) == 1, "Missing/duplicate original phase: " + name)
    return rows[0]


def expand_command(argv, bindings):
    result = []
    for value in argv:
        for key, replacement in bindings.items():
            value = value.replace(key, str(replacement))
        native.require(not re.search(r"<[A-Z0-9_]+>", value), "Unbound original continuation command")
        result.append(value)
    return result


def validate_build_provenance(receipt, closure, lease, prepared, report, contract, receipt_reference):
    """Pure checks over authentic retained records; FAILED boot remains FAILED."""
    native.require(receipt.get("lane") == "ios-gauge" and receipt.get("executionKind") == "local"
                   and receipt.get("githubIdentityClaimed") is False
                   and receipt.get("status") == "FAILED"
                   and receipt.get("buildCommandsStarted") == 1
                   and receipt.get("testCommandsStarted") == 0
                   and receipt.get("contractSHA256") == gauge.CONTRACT_SHA256,
                   "Not the closed, pre-test original Gauge build boundary")
    native.require(receipt["selection"] == {key: contract[key] for key in
                   ("originalSelectors", "expectedTests", "excludedCollateralIdentifiers",
                    "sourceOnlyExcludedAdditions")}, "Original Gauge selection changed")
    native.require(not any(row["name"] == "original-native-test-without-building"
                           for row in receipt["phases"]), "Prior native test already started")
    failed = [row for row in receipt["phases"] if row.get("status") != "PASSED"]
    native.require(len(failed) == 1 and failed[0]["name"] == "owned-simulator-ready"
                   and failed[0]["status"] == "FAILED", "Failure was not the original pre-test readiness phase")
    native.require(receipt.get("allKnownOwnedGroupsClosed") is True
                   and receipt.get("canonicalWorkspaceLockReleased") is True
                   and receipt.get("ownedCleanup", {}).get("status") == "PASSED"
                   and receipt["ownedCleanup"].get("absentAfterDelete") is True,
                   "Prior attempt has unresolved custody/cleanup")
    native.require(lease.get("kind") == "LOCAL_ORIGINAL_GAUGE_CONTROLLER"
                   and lease.get("controllerPID") == receipt["controllerPID"]
                   and lease.get("sourceSHA") == receipt["source"]
                   and lease.get("status") == "FAILED" and bool(lease.get("finishedAt"))
                   and lease.get("receipt") == receipt_reference["path"]
                   and lease.get("request") == receipt["localRequest"]
                   and lease.get("allKnownGroupsClosed") is True
                   and lease.get("canonicalWorkspaceLockReleased") is True
                   and closure.get("sourceSHA") == receipt["source"]
                   and closure.get("testCommandsStarted") == 0
                   and closure.get("buildCommandsStarted") == 1,
                   "Original failed lease/closure join differs")
    native.require(all(row.get("pgid") in lease["ownedGroups"] for row in receipt["phases"]),
                   "An original phase is absent from the physically closed lease")
    closed_observations(closure, receipt_reference, receipt["controllerPID"], lease["ownedGroups"])
    native.require(prepared == receipt["sourceBefore"]
                   and prepared.get("state") == "AUTHENTICATED_ORIGINAL_PREPARED_SOURCE"
                   and prepared.get("head") == receipt["source"]
                   and prepared.get("preparedChanges") == receipt["originalResolver"]["preparedChanges"]
                   and prepared.get("resolverReportSHA256") == receipt["originalResolver"]["reportSHA256"]
                   and bool(prepared.get("trackedAndAddedInputs")),
                   "Original compiled source manifest differs")
    native.require(receipt["controllerSHA256"] == prepared["context"][
                       "Scripts/CI/IntegrationValidation/run_original_native.py"]
                   and receipt["gaugeAdapterSHA256"] == prepared["context"][
                       "Scripts/CI/IntegrationValidation/original_native/gauge.py"],
                   "Original producer/controller context differs")
    original = receipt["originalResolver"]
    native.require(original["source"] == receipt["source"] and original["runID"] == receipt["runID"]
                   and original["runAttempt"] == receipt["runAttempt"] and original["exitCode"] == 0
                   and original["scriptSHA256"] == contract["preparation"]["resolverSHA256"]
                   and report.get("status") == "applied-awaiting-native-build"
                   and report.get("sourceUpdates") == original["sourceUpdates"],
                   "Original resolver provenance is incomplete")
    successful_phase(phase_named(receipt, original["phaseName"]), original["phaseName"])
    same = receipt["sameProducts"]
    descriptor = Path(same["originalDescriptor"])
    derived = descriptor.parent.parent.parent
    proof = Path(receipt_reference["path"]).parent
    bindings = {"<IOS79_DERIVED_DATA>": derived, "<GENERATED_SCHEME>": receipt["generatedScheme"],
                "<OWNED_DEVICE_UUID>": receipt["ownedSimulator"]["udid"], "<EVIDENCE>": proof}
    phase = phase_named(receipt, "original-package-build-for-testing")
    build_spec = contract["ios"]["buildPhases"][-1]
    successful_phase(phase, build_spec["name"], expand_command(build_spec["argv"], bindings))
    native.require(phase.get("originalLimitSeconds") == build_spec["limitSeconds"]
                   and phase.get("cwd") == str(Path(lease["workspace"]) / "Packages/HanlinPlatform"),
                   "Original build scope/limit differs")
    native.validate_pin_rows(contract["pins"], receipt["resolvedPins"]["after-original-discovery"])
    targets = [row["identifier"].split("/")[0] for row in contract["expectedTests"]]
    native.require([row["target"] for row in same["selectedProducts"]] == targets,
                   "Original selected product set differs")
    return {"derivedData": str(derived), "priorProof": str(proof),
            "priorSession": str(Path(lease["receipt"]).parent.parent.parent),
            "priorBuildPhase": phase, "priorSource": receipt["source"]}


def validate_ready_device(ready, closure, reference, request, contract, before, after, current, create_output):
    """A real separately prepared device is transferred, never relabelled fresh."""
    native.require(ready.get("schemaVersion") == 1
                   and ready.get("status") == "ORIGINAL_GAUGE_OWNED_SIMULATOR_READY"
                   and ready.get("host") == request["host"]
                   and ready.get("ownerConversation") == request["ownerConversation"]
                   and ready.get("workspace") == request["workspace"]
                   and ready.get("retainedForSessionRoot") == request["sessionRoot"]
                   and ready.get("simulator") == contract["simulator"]
                   and ready.get("allKnownOwnedGroupsClosed") is True
                   and ready.get("canonicalWorkspaceLockReleased") is True
                   and ready.get("deviceRetainedForContinuation") is True and bool(ready.get("finishedAt")),
                   "No authentic matching owned-device readiness/custody")
    owner = ready["owner"]
    created = native.bind_created_device(before, after, create_output, owner["name"], contract["simulator"])
    native.require(all(owner.get(key) == value for key, value in created.items()),
                   "Prepared device is not the actual newly created original device")
    runtime = ready["runtimeObservation"]
    native.require(runtime.get("identifier") == contract["simulator"]["runtimeIdentifier"]
                   and runtime.get("version") == contract["simulator"]["version"]
                   and runtime.get("buildversion") == contract["simulator"]["build"]
                   and runtime.get("isAvailable") is True, "Prepared device runtime/build differs")
    successful_phase(ready["creationPhase"], "hosted-device-create",
                     ["xcrun", "simctl", "create", owner["name"],
                      contract["simulator"]["deviceTypeIdentifier"], contract["simulator"]["runtimeIdentifier"]])
    successful_phase(ready["readinessPhase"], "owned-simulator-ready",
                     ["xcrun", "simctl", "bootstatus", owner["udid"], "-b"])
    native.require(ready["readinessPhase"].get("originalLimitSeconds") == 300
                   and ready["readinessPhase"].get("elapsedSeconds") <= 300
                   and native.owned_device(current, owner, contract["simulator"])["state"] == "Booted",
                   "Original finite readiness did not genuinely complete")
    native.require(ready["creationPhase"]["pgid"] in ready["ownedGroups"]
                   and ready["readinessPhase"]["pgid"] in ready["ownedGroups"]
                   and ready["creationPhase"].get("originalLimitSeconds") == 120
                   and ready["creationPhase"]["elapsedSeconds"] <= 120,
                   "Prepared device phase/custody bounds differ")
    closed_observations(closure, reference, ready["controllerPID"], ready["ownedGroups"])
    return owner


def load_context(request, contract):
    spec = request["testOnlyContinuation"]
    native.require(isinstance(spec, dict) and set(spec) == REFERENCE_KEYS and spec["kind"] == MODE,
                   "Invalid explicit test-only continuation")
    previous, closure = document(spec["buildReceipt"]), document(spec["buildClosure"])
    lease = document(closure["lease"])
    prepared = document(previous["preparedSourceManifests"]["before"])
    report_reference = {"path": previous["originalResolver"]["report"],
                        "sha256": previous["originalResolver"]["reportSHA256"]}
    report = document(report_reference)
    facts = validate_build_provenance(previous, closure, lease, prepared, report, contract, spec["buildReceipt"])
    native.require(previous["actualHost"] == request["host"]
                   and lease["workspace"] == request["workspace"]
                   and lease["ownerConversation"] == request["ownerConversation"],
                   "Build belongs to another actual host/workspace/owner")
    ready, device_closure = document(spec["deviceReady"]), document(spec["deviceClosure"])
    before, after, current = [document(ready[name]) for name in
                              ("beforeInventory", "createdInventory", "readyInventory")]
    create_output = reference_bytes({"path": ready["creationPhase"]["log"],
                                     "sha256": ready["creationPhase"]["logSHA256"]}).decode()
    reference_bytes({"path": ready["readinessPhase"]["log"], "sha256": ready["readinessPhase"]["logSHA256"]})
    owner = validate_ready_device(ready, device_closure, spec["deviceReady"], request, contract,
                                  before, after, current, create_output)
    native.require(owner["udid"] != previous["ownedSimulator"]["udid"],
                   "Deleted failed-boot device cannot be reused")
    return {"spec": spec, "previous": previous, "closure": closure, "lease": lease,
            "prepared": prepared, "report": report, "reportReference": report_reference,
            "ready": ready, "deviceClosure": device_closure, **facts}


def adopt_prepared_source(runner):
    data = runner.execution_binding["continuationData"]
    previous, prepared = data["previous"], data["prepared"]
    native.require(runner.read(["git", "rev-parse", "HEAD"]).decode().strip() == runner.data["source"],
                   "Continuation source changed")
    runner.read(["git", "merge-base", "--is-ancestor", previous["source"], runner.data["source"]])
    delta = runner.read(["git", "diff", "--name-status", "-z", "--no-renames",
                         previous["source"], runner.data["source"]]).split(b"\0")
    delta = [value.decode() for value in delta if value]
    native.require(len(delta) % 2 == 0, "Incomplete continuation source delta")
    actual = dict(zip(delta[1::2], delta[::2]))
    native.require(len(actual) == len(delta) // 2 and actual == SOURCE_CHANGES,
                   "Only the reviewed five continuation source/test paths may differ")
    runner.git_before = runner.git_inputs()
    runner.changes = copy.deepcopy(prepared["preparedChanges"])
    runner.report_sha256 = prepared["resolverReportSHA256"]
    runner.prepared_artifacts = copy.deepcopy(previous["originalResolver"]["retainedPreparedArtifacts"])
    prior_proof = Path(data["priorProof"])
    for relative, digest in {"upstream-resolution.json": runner.report_sha256,
                             **runner.prepared_artifacts}.items():
        gauge.relative_path(relative)
        original = regular(prior_proof / relative)
        raw = reference_bytes({"path": str(original), "sha256": digest})
        target = runner.proof / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("xb") as stream:
            stream.write(raw)
        target.chmod(stat.S_IMODE(original.stat().st_mode))
    runner.execution_context = {}
    for path, digest in prepared["context"].items():
        current = native.sha_file(runner.input_file(path))
        native.require(current == digest or path in SOURCE_CHANGES,
                       "Unreviewed prepared execution context changed: " + path)
        runner.execution_context[path] = current
    runner.execution_context[SELF] = native.sha_file(runner.input_file(SELF))
    runner.check_anchors()
    runner.data["originalResolver"] = copy.deepcopy(previous["originalResolver"])
    runner.data["checkoutBeforePreparation"] = copy.deepcopy(previous["checkoutBeforePreparation"])
    runner.data["continuation"] = {"kind": MODE, "previousAttemptStatus": previous["status"],
                                  "previousNativeTestCommands": 0, "previousDeviceDeleted": True,
                                  "deviceReady": data["spec"]["deviceReady"],
                                  "deviceClosure": data["spec"]["deviceClosure"],
                                  "newNativeAcceptance": "PENDING"}
    runner.data["originalPreparationAdoption"] = {
        "buildReceipt": data["spec"]["buildReceipt"], "buildClosure": data["spec"]["buildClosure"],
        "preparedSnapshot": previous["preparedSourceManifests"]["before"],
        "originalBuildSource": previous["source"], "currentExecutionSource": runner.data["source"],
        "currentGitDelta": actual, "resolverRerun": False, "buildRerun": False}
    runner.prepared = True
    runner.save()


def verify_compiled_snapshot(runner, snapshot):
    old = runner.execution_binding["continuationData"]["prepared"]
    native.require(snapshot["trackedAndAddedInputs"] == old["trackedAndAddedInputs"]
                   and snapshot["preparedChanges"] == old["preparedChanges"]
                   and snapshot["resolverReportSHA256"] == old["resolverReportSHA256"],
                   "Continuation compiler inputs differ from the actual completed build")


def run_test_only(runner):
    data = runner.execution_binding["continuationData"]
    previous, same = data["previous"], data["previous"]["sameProducts"]
    runner.toolchain()
    native.require(runner.data["actualToolchain"] == previous["actualToolchain"],
                   "Actual continuation toolchain differs from the original build")
    original_path = regular(same["originalDescriptor"])
    original_bytes = reference_bytes({"path": str(original_path), "sha256": same["originalSHA256"]})
    reference_bytes({"path": same["executionDescriptor"], "sha256": same["executionSHA256"]})
    derived = Path(data["derivedData"])
    native.require(original_path.parent == derived / "Build/Products"
                   and original_path.is_relative_to(Path(data["priorSession"])),
                   "Retained descriptor escapes the owned original products")
    original = plistlib.loads(original_bytes)
    targets = {row["identifier"].split("/")[0] for row in runner.contract["expectedTests"]}
    products = native.selected_products(original, original_path, targets)
    native.require(products == same["selectedProducts"], "Actual retained test binary/host identity changed")
    runner.pins(derived / "SourcePackages/checkouts", "before-original-native-continuation")
    for row in products:
        native.require(row["bytes"] > 0, "Retained selected binary is empty")
    owner = copy.deepcopy(data["ready"]["owner"])
    owner.update(createdByThisAttempt=False, createdByOriginalPreparation=True,
                 creationProof=data["spec"]["deviceReady"], creationRunID=data["ready"]["owner"]["runID"],
                 creationRunAttempt=data["ready"]["owner"]["runAttempt"],
                 runID=runner.run_id, runAttempt=runner.attempt, source=runner.data["source"])
    runner.owner = owner
    runner.data["ownedSimulator"] = owner
    runner.bindings.update({"<OWNED_DEVICE_UUID>": owner["udid"], "<IOS79_DERIVED_DATA>": str(derived),
                            "<GENERATED_SCHEME>": previous["generatedScheme"]})
    runner.data["generatedScheme"] = previous["generatedScheme"]
    runner.data["retainedBuild"] = {"receipt": data["spec"]["buildReceipt"],
                                  "phase": data["priorBuildPhase"], "newBuildCommands": 0}
    (runner.proof / "ios79/test").mkdir(parents=True, exist_ok=False)
    evidence = runner.proof / "raster-evidence"
    evidence.mkdir()
    modified = native.evidence_descriptor(original, evidence)
    execution_path = original_path.parent / (
        "HanlinPlatform-gauge-continuation-" + runner.run_id + "-" + runner.attempt + ".xctestrun")
    native.require(not execution_path.exists() and not execution_path.is_symlink(),
                   "Continuation descriptor already exists")
    with execution_path.open("xb") as stream:
        stream.write(plistlib.dumps(modified, fmt=plistlib.FMT_XML))
    native.require(plistlib.loads(execution_path.read_bytes()) == modified, "Descriptor serialization changed")
    runner.bindings["<SAME_PRODUCTS_DERIVED_DESCRIPTOR>"] = str(execution_path)
    (runner.proof / "original.xctestrun").write_bytes(original_bytes)
    (runner.proof / "evidence.xctestrun").write_bytes(execution_path.read_bytes())
    runner.data["sameProducts"] = {**copy.deepcopy(same), "executionDescriptor": str(execution_path),
                                  "executionSHA256": native.sha_file(execution_path)}
    runner.save()
    runner.run_ios_test_phases(derived, original_path, original_bytes, execution_path, products)
