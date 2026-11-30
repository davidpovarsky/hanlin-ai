#!/usr/bin/env python3
"""Original AI_Hanlin app-hosted catalog and closed-store migration hooks.

The producer supplies its exact admitted build, original command owner and
unchanged store helper. No fixture, process runtime, test result or product is
manufactured here. The three disk probes each execute in a separate original
test-without-building command; the source assertions remain in AI_HLYTests.
"""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import stat
from urllib.parse import unquote, urlparse
import uuid

APP_METHODS = (
    "AI_HLYTests/ProviderModelCatalogTests/originalAgentPresetKeepsWireProviderAndRefusesChangedPersonality",
    "AI_HLYTests/ProviderModelCatalogTests/originalLocalOutputProjectionKeepsReasoningPrefixAndStopRules",
    "AI_HLYTests/ProviderModelCatalogTests/localFileGenerationChangeDoesNotMasqueradeAsOriginalModel",
)
NATIVE_METHODS = (
    "AI_HLYTests/HanlinUnifiedHostServicesE2ETests/nativeScriptActionDeclarationsPreserveRegisteredJavaScriptState",
)
DISK_METHODS = {
    "old-writer": "AI_HLYTests/HanlinOriginalStoreWriterTests/writeOriginal4fSchemaToDisk",
    "candidate-migrate": "AI_HLYTests/HanlinH6StoreMigrationTests/migrateOriginalStoreAndPersistStableSelection",
    "candidate-reopen": "AI_HLYTests/HanlinH6StoreMigrationTests/reopenMigratedStoreInFreshProcess",
}
APP_ID = "com.itorah.chavrusachat"
MAX_JSON = 16 * 1024 * 1024


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def stable(value):
    return tuple(getattr(value, "st_" + name) for name in
                 ("dev", "ino", "mode", "uid", "gid", "nlink", "size", "mtime_ns", "ctime_ns"))


def read_whole(path, maximum=MAX_JSON):
    path = Path(path)
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1
            and before.st_uid == os.getuid() and 0 <= before.st_size <= maximum,
            "Original evidence must be a bounded owned regular single-link file")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        require(stable(os.fstat(fd)) == stable(before), "Original evidence changed before read")
        parts, size = [], 0
        while size < before.st_size:
            part = os.read(fd, min(65536, before.st_size - size))
            require(part, "Original evidence was shortened")
            parts.append(part)
            size += len(part)
        require(os.read(fd, 1) == b"" and stable(os.fstat(fd)) == stable(before),
                "Original evidence changed during read")
    finally:
        os.close(fd)
    require(stable(path.lstat()) == stable(before), "Original evidence path changed after read")
    return b"".join(parts)


def file_ref(path, maximum=MAX_JSON):
    raw = read_whole(path, maximum)
    return {"path": str(Path(path).resolve(strict=True)), "bytes": len(raw), "sha256": sha(raw)}


def new_file(path, raw):
    path = Path(path)
    require(path.parent.is_dir() and not path.parent.is_symlink(), "Owned output parent is absent")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        view = memoryview(raw)
        while view:
            count = os.write(fd, view)
            require(count > 0, "Short original output write")
            view = view[count:]
        os.fsync(fd)
    finally:
        os.close(fd)
    require(read_whole(path, max(MAX_JSON, len(raw))) == raw, "Whole original output readback differs")
    return file_ref(path, max(MAX_JSON, len(raw)))


def new_json(path, value):
    return new_file(path, (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode())


def observed_method_outcomes(raw, expected):
    """Retain genuine leaves before the separate exact-Passed admission."""
    expected = tuple(expected)
    require(expected and len(set(expected)) == len(expected), "Unique exact methods are required")
    value = json.loads(raw)
    require(isinstance(value, dict) and isinstance(value.get("testNodes"), list),
            "Actual xcresulttool test node output is absent")
    queue, cases, count = list(value["testNodes"]), [], 0
    while queue:
        node = queue.pop()
        count += 1
        require(count <= 20000 and isinstance(node, dict), "XCResult node structure exceeds its bound")
        children = node.get("children", [])
        require(isinstance(children, list), "Malformed XCResult child list")
        queue.extend(children)
        if node.get("nodeType") != "Test Case":
            continue
        identity = node.get("nodeIdentifierURL") or node.get("nodeIdentifier")
        require(isinstance(identity, str) and identity, "An actual test case has no identity")
        if identity.startswith("test://"):
            identity = unquote(urlparse(identity).path).strip("/")
        identity = identity.removesuffix("()")
        matches = [selector for selector in expected
                   if identity == selector or identity.endswith("/" + selector)
                   or identity == selector.split("/", 1)[1]]
        cases.append({"selector": matches[0] if len(matches) == 1 else None,
                      "originalIdentifier": identity, "result": node.get("result"), "node": node})
    return {"status": "ORIGINAL_METHOD_OUTCOMES_OBSERVED_NOT_ACCEPTANCE", "count": len(cases),
            "cases": cases, "actualXCResultTestsSHA256": sha(raw)}


def exact_passed_selectors(raw, expected):
    """Admit exactly the requested method leaves, each with literal Passed."""
    observed = observed_method_outcomes(raw, expected)
    cases = observed["cases"]
    require(all(row["selector"] is not None and row["result"] == "Passed" for row in cases),
            "Actual XCResult contains an unexpected, failed or skipped method")
    require(len(cases) == len(expected) and sorted(row["selector"] for row in cases) == sorted(expected),
            "Actual XCResult does not contain exactly one pass for every selected method")
    return {"status": "EXACT_ORIGINAL_METHODS_PASSED", "count": len(cases), "cases": cases,
            "actualXCResultTestsSHA256": sha(raw), "realModelInference": False}


def exact_enumerated_selectors(raw, expected):
    """Admit the original flat identifier output without treating it as a test."""
    expected = tuple(expected)
    require(expected and len(expected) == len(set(expected)), "Unique exact methods are required")
    text = raw.decode("utf-8")
    observed = text.splitlines()
    require(text.endswith("\n") and observed and len(observed) == len(set(observed))
            and all(value and value == value.strip() and not any(c.isspace() for c in value)
                    for value in observed), "Original flat test identifiers are ambiguous")
    rows = []
    for value in observed:
        canonical = value.removesuffix("()")
        require(canonical in expected, "Original compiled bundle enumerated an unrequested method: " + value)
        rows.append({"selector": canonical, "originalIdentifier": value})
    require(len(rows) == len(expected) and {row["selector"] for row in rows} == set(expected),
            "Original compiled bundle omitted or duplicated a requested method")
    return {"status": "EXACT_ORIGINAL_COMPILED_IDENTIFIERS_OBSERVED_NOT_TEST_ACCEPTANCE",
            "rows": rows, "originalFlatOutputSHA256": sha(raw), "testsExecuted": 0}


class OriginalApplicationHooks:
    def __init__(self, *, root, evidence, logs, derived_data, configuration, owner,
                 run_command, unit_source, owned_simulator, store_helper, source, request):
        self.root, self.evidence, self.logs = map(Path, (root, evidence, logs))
        self.products = Path(derived_data) / "Build" / "Products"
        self.derived_data, self.configuration = Path(derived_data), configuration
        self.owner, self.run = owner, run_command
        self.unit_source, self.simulators, self.store = Path(unit_source), owned_simulator, store_helper
        self.source, self.request = source, request
        self.run_id, self.attempt = os.environ["GITHUB_RUN_ID"], os.environ["GITHUB_RUN_ATTEMPT"]
        self.phase_rows, self.nonces = [], set()
        require(source["commit"] == os.environ["GITHUB_SHA"], "Current workflow and built source must agree")
        require(configuration == "Debug", "This original test-host profile has one reviewed configuration")
        self.build_selectors = tuple(request["buildSelectors"])
        wanted = ((DISK_METHODS["old-writer"],) if request["role"] == "old"
                  else APP_METHODS + NATIVE_METHODS
                  + (DISK_METHODS["candidate-migrate"], DISK_METHODS["candidate-reopen"]))
        require(self.build_selectors == wanted, "The original full test-host build selectors differ")
        self.identity = self.simulators.verify_owned_simulator(self.logs, self.run_id, self.attempt)
        self.simulator = self.identity["simulator"]
        self.first_products = None
        self.enumeration = None

    def admission(self, phase):
        output = self.run(["python3", str(self.unit_source), "admit", "--repository", str(self.root),
                           "--derived-data", str(self.derived_data), "--log-dir", str(self.logs),
                           "--configuration", self.configuration,
                           "--selectors", ",".join(self.build_selectors), "--simulator-udid", self.simulator],
                          phase + "-original-unit-admission", 120,
                          capture_stdout=True, maximum=16384)
        manifest_raw = read_whole(output, 16384)
        manifest_text = manifest_raw.decode().rstrip("\n")
        require(manifest_raw.decode() == manifest_text + "\n", "Original unit helper output is ambiguous")
        manifest = Path(manifest_text)
        require(manifest.is_absolute() and manifest.resolve(strict=True) == manifest
                and manifest.parent == self.products.resolve(strict=True), "Original descriptor is outside its built products")
        raw = read_whole(self.logs / "08-current-unit-xctestrun-admission.json")
        admission = json.loads(raw)
        require(admission["status"] == "ADMITTED_NOT_EXECUTED"
                and admission["context"]["source_sha"] == self.source["commit"]
                and admission["context"]["selectors"] == list(self.build_selectors)
                and admission["ownership"] == self.identity,
                "Original product admission differs from this exact source, run or owned device")
        if self.first_products is None:
            self.first_products = admission["products"]
        require(admission["products"] == self.first_products, "Original products changed between separate processes")
        reference = new_file(self.evidence / (phase + "-unit-admission.original.json"), raw)
        return manifest, admission, reference

    def install_exact_host(self):
        _, admission, reference = self.admission("before-install")
        host = self.products / admission["products"]["host_path"]
        require(host.name == "AI_Hanlin.app" and host.resolve(strict=True) == host,
                "The admitted unpruned original test host is required")
        output = self.run(["xcrun", "simctl", "install", self.simulator, str(host)],
                          "install-exact-original-unit-host", 120)
        return {"originalAdmission": reference, "host": str(host), "installationLog": file_ref(output),
                "prunedRuntimeCopyUsed": False, "testHostLaunchedByInstaller": False}

    def enumerate_exact_methods(self):
        require(self.enumeration is None, "Original compiled identifiers must not be enumerated twice")
        manifest, _, admission = self.admission("before-enumeration")
        output = self.evidence / "compiled-test-identifiers.original.txt"
        require(not output.exists() and not output.is_symlink(), "Fresh enumeration output is required")
        argv = ["xcodebuild", "test-without-building", "-enumerate-tests", "-xctestrun", str(manifest),
                "-destination", "platform=iOS Simulator,id=" + self.simulator,
                "-parallel-testing-enabled", "NO", "-test-enumeration-style", "flat",
                "-test-enumeration-format", "text", "-test-enumeration-output-path", str(output),
                *["-only-testing:" + selector for selector in self.build_selectors]]
        log = self.run(argv, "enumerate-original-compiled-methods", 300)
        command = self.owner.rows[-1]
        require(command["argv"] == argv and command["exitCode"] == 0 and command["closed"] is True
                and command.get("descendantClosure", {}).get("closed") is True,
                "Original method enumeration or process closure failed")
        observed = exact_enumerated_selectors(read_whole(output, 65536), self.build_selectors)
        self.enumeration = {**observed, "originalUnitAdmission": admission,
                            "originalCommand": command, "originalLog": file_ref(log),
                            "originalFlatOutput": file_ref(output, 65536)}
        return new_json(self.evidence / "compiled-test-identifiers.receipt.json", self.enumeration)

    def container(self, phase):
        argv = ["xcrun", "simctl", "get_app_container", self.simulator, APP_ID, "data"]
        output = self.run(argv, phase + "-actual-app-container", 60)
        raw = read_whole(output, 4096)
        text = raw.decode().rstrip("\n")
        require(raw.decode() == text + "\n", "The original container output is ambiguous")
        container = Path(text)
        require(container.is_absolute() and container.resolve(strict=True) == container
                and "/" + self.simulator + "/data/Containers/Data/" in container.as_posix(),
                "Actual installed App container is outside the owned simulator")
        return container, argv, file_ref(output, 4096)

    def test(self, phase, selectors):
        wanted = (APP_METHODS if phase == "application-three" else NATIVE_METHODS
                  if phase == "native-handler-state" else (DISK_METHODS[phase],))
        require(tuple(selectors) == wanted,
                "No broad selector or additional original method may run")
        require(self.enumeration is not None
                and all(selector in {row["selector"] for row in self.enumeration["rows"]}
                        for selector in selectors),
                "The requested method was not observed in the original compiled test bundle")
        manifest, admission, reference = self.admission(phase)
        result_path = self.logs / (phase + ".xcresult")
        require(not result_path.exists() and not result_path.is_symlink(), "Fresh XCResult path is required")
        allowance_output = self.run(["python3", str(self.root / "Scripts/CI/simulator_test_allowance.py"),
                                     "--selectors", ",".join(selectors)], phase + "-original-test-allowance", 30,
                                    capture_stdout=True, maximum=4096)
        allowance = read_whole(allowance_output, 4096).decode().strip()
        require(re.fullmatch(r"[1-9][0-9]*", allowance) is not None and int(allowance) == 300,
                "Original selected method per-test allowance changed")
        argv = ["xcodebuild", "test-without-building", "-xctestrun", str(manifest),
                "-destination", "platform=iOS Simulator,id=" + self.simulator,
                "-resultBundlePath", str(result_path), "-parallel-testing-enabled", "NO",
                "-test-timeouts-enabled", "YES", "-maximum-test-execution-time-allowance", allowance,
                *["-only-testing:" + selector for selector in selectors]]
        row = {"phase": phase, "selectors": list(selectors), "status": "RUNNING",
               "originalUnitAdmission": reference, "argv": argv, "resultBundlePath": str(result_path)}
        self.phase_rows.append(row)
        command = None
        error = None
        try:
            output = self.run(argv, phase + "-original-xctest", 1200)
            command = self.owner.rows[-1]
            row["originalLog"] = file_ref(output, 128 * 1024 * 1024)
        except BaseException as caught:
            error = caught
            command = self.owner.rows[-1] if self.owner.rows else None
            row["failure"] = {"type": type(caught).__name__, "message": str(caught)}
        finally:
            row["originalCommand"] = command
            closed = (command is not None and command.get("closed") is True
                      and command.get("descendantClosure", {}).get("closed") is True)
            if closed and result_path.is_dir() and not result_path.is_symlink():
                try:
                    nodes = self.run(["xcrun", "xcresulttool", "get", "test-results", "tests",
                                      "--path", str(result_path), "--format", "json"],
                                     phase + "-original-xcresult-tests", 120,
                                     capture_stdout=True, maximum=MAX_JSON)
                    raw = read_whole(nodes)
                    row["originalXCResultTests"] = file_ref(nodes)
                    row["methodOutcomes"] = observed_method_outcomes(raw, selectors)
                    row["methodResults"] = exact_passed_selectors(raw, selectors)
                except BaseException as caught:
                    row["resultInspectionFailure"] = {"type": type(caught).__name__, "message": str(caught)}
                    if error is None:
                        error = caught
            else:
                row["resultInspectionFailure"] = {"message": (
                    "Original process closure does not permit another command" if not closed
                    else "No actual original XCResult directory")}
                if error is None:
                    error = ValueError(row["resultInspectionFailure"]["message"])
            row["status"] = "FAIL" if error is not None else "PASSED_REQUIRES_SOURCE_AND_CLOSURE"
            row["receipt"] = new_json(self.evidence / (phase + "-original-test-result.json"), row)
        if error is not None:
            raise error
        require(command is not None and command.get("exitCode") == 0 and command.get("closed") is True
                and command.get("descendantClosure", {}).get("closed") is True,
                "Original test command or witnessed descendant closure is incomplete")
        return row, admission, reference

    def disk_phase(self, phase, previous_capture, *, run_uuid):
        require(phase in DISK_METHODS, "Unknown disk migration phase")
        _, admitted, admission_ref = self.admission(phase + "-before-stage")
        container, argv, container_ref = self.container(phase + "-before-stage")
        binding = {"originalUnitAdmission": admission_ref, "originalRunID": self.run_id,
                   "originalRunAttempt": self.attempt, "originalGetAppContainerStdout": container_ref,
                   "originalGetAppContainerArgv": argv}
        carrier = {"commit": self.source["commit"], "buildSelectors": list(self.build_selectors),
                   "effectiveTrackedDiffSHA256": admitted["context"]["tracked_diff_sha256"]}
        contract = {"schemaVersion": 1, "ready": True, "oldProductionCommit": self.store.OLD,
                    "candidateProductionCommit": self.store.CURRENT, "runID": run_uuid,
                    "ownedSimulatorUDID": self.simulator,
                    "sourceCarriers": {"old" if phase == "old-writer" else "candidate": carrier},
                    "phases": {phase: binding}}
        contract_ref = new_json(self.evidence / (phase + "-actual-binding.json"), contract)
        staged = self.store.stage(contract, phase, previous_capture)
        staged_ref = new_json(self.evidence / (phase + "-staged.original.json"), staged)
        result, _, _ = self.test(phase, (DISK_METHODS[phase],))
        current_container, _, after_container_ref = self.container(phase + "-after-test")
        require(current_container == container, "Xcode test installation replaced the staged data container")
        # The unchanged helper reads the original observation and demands actual
        # positive ESRCH before reading/copying any SQLite store or sidecar.
        capture = self.store.capture(contract, phase, self.evidence / (phase + "-closed-store"))
        observation = json.loads(read_whole(Path(capture["directory"]) / self.store.PHASES[phase][2], 524288))
        nonce = str(uuid.UUID(observation["processNonce"])).upper()
        require(nonce not in self.nonces, "The migration phases did not produce distinct process observations")
        self.nonces.add(nonce)
        capture_ref = new_json(self.evidence / (phase + "-closed-capture.original.json"), capture)
        self.admission(phase + "-after-capture")
        return {"status": "EXECUTED_ORIGINAL_DISK_PHASE_PASS", "phase": phase,
                "binding": contract_ref, "staged": staged_ref, "test": result["receipt"],
                "afterContainer": after_container_ref, "capture": capture_ref,
                "processID": observation["processID"], "processNonce": nonce,
                "positiveProcessAbsence": capture["process"], "storeBytes": capture["inventory"]["bytes"]}
