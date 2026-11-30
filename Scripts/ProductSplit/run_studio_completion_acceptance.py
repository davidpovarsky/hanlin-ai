"""Run the unchanged MiniApps Studio completion suite as a separate native scope.

This first dedicated route has two definitions and nine invocations. It does
not execute or satisfy the original paired54 or its gated extra26 continuation.
The existing workflow performs the original runtime/SDK preparation.
"""
from pathlib import Path
import collections
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import traceback
import uuid
import zipfile

from paired_extra26 import product_snapshot, record, require, sha256, source_snapshot, write_json

SCOPE = "miniapp_studio_completion"
SELECTOR = "HanlinMiniAppsTests/MiniAppsStudioCompletionTests"
TEST_FILE = "HanlinMiniAppsTests/MiniAppsStudioProjectTests.swift"
TEST_FILE_SHA256 = "7f0fa5b6a37cc5752e0d9231a6db97dcaa9f88df9b0b2c3e3206a889f53da0f7"
PREFIX_METHOD = SELECTOR + "/completionPrefixUsesTheActualUTF16Caret(beforeCaret:afterCaret:expected:)"
DISPLAY_METHOD = SELECTOR + "/completionDisplayPreservesOriginalEntriesAndReplacementMetadata()"
ORIGINAL_TUPLES = (
    ("", "", ""),
    ("greeting.", "", ""),
    ("greeting.toU", "pperCase()", "toU"),
    ('const emoji = "😀";\ngreeting.toU', "", "toU"),
    ("אבג.תו", "ספת", "תו"),
    ("value.e\u0301", "cho", "e\u0301"),
    ("value.$_", "name", "$_"),
    ("value.toU ", "pper", ""),
)
# The build and unit-phase budgets match the existing MiniApps build and
# app-hosted-unit mechanisms. This is a new scope, not a changed old deadline.
BUILD_SECONDS = 3600
NATIVE_SECONDS = 2400
ADMISSION_FREE_BYTES = 3_000_000_000
CONTINUOUS_FREE_BYTES = 1_073_741_824
SUPPORTED_XCODE = "Xcode 27.2\nBuild version 27B52"
SUPPORTED_SDK = "27.2"
SUPPORTED_RUNTIME_BUILD = "24B8117"


def native_argument_records(path, receipt):
    """Read full original Swift Testing values from the exact owned native log."""
    path = Path(path)
    require(isinstance(receipt, dict) and receipt.get("path") == str(path),
            "Completion native-log path differs from the original command receipt")
    require(type(receipt.get("bytes")) is int and receipt["bytes"] >= 0,
            "Completion native-log byte count is unavailable")
    marker = "◇ Test case passing 3 arguments "
    ending = " to " + PREFIX_METHOD.split("/", 2)[2] + " started."
    records, pending = [], None
    digest, byte_count = hashlib.sha256(), 0
    with path.open("rb") as stream:
        for raw_line in stream:
            digest.update(raw_line)
            byte_count += len(raw_line)
            line = raw_line.decode("utf-8")
            if marker in line:
                require(pending is None and line.count(marker) == 1,
                        "Overlapping completion native argument records")
                pending = line.split(marker, 1)[1]
            elif pending is not None:
                pending += line
            if pending is None:
                continue
            require(len(pending.encode("utf-8")) <= 8192,
                    "Completion native argument record exceeded its finite evidence bound")
            if ending not in pending:
                continue
            text = pending.rstrip("\r\n")
            require(text.endswith(ending), "Trailing completion native argument record data")
            text = text[:-len(ending)]
            before_label = 'beforeCaret → "'
            after_label = '", afterCaret → "'
            expected_label = '", expected → "'
            require(text.startswith(before_label) and text.endswith('"')
                    and text.count(after_label) == text.count(expected_label) == 1,
                    "Unknown completion native argument field representation")
            before, remaining = text[len(before_label):].split(after_label)
            after, expected = remaining.split(expected_label)
            records.append((before, after, expected[:-1]))
            require(len(records) <= 8, "Unexpected additional completion native argument record")
            pending = None
    require(pending is None, "Incomplete completion native argument record")
    require(byte_count == receipt["bytes"] and digest.hexdigest() == receipt.get("sha256"),
            "Completion native-log bytes differ from the original command receipt")
    require(collections.Counter(records) == collections.Counter(ORIGINAL_TUPLES),
            "Full native argument values differ from the unchanged original eight tuples")
    return tuple(records)


def argument_triple(display, native_values=None):
    """Decode complete values; native human displays require full owned-log records."""
    if native_values is not None:
        require(isinstance(display, str), "Argument display is not text")
        # xcresult's actual human display flattens LF and retains inner quotes.
        # Recover values only from the separately hash-bound full native records.
        matches = [values for values in native_values
                   if display == ", ".join('"' + value.replace("\n", " ") + '"' for value in values)]
        require(len(matches) == 1, "Native display has no unique full native argument record")
        return matches[0]
    require(isinstance(display, str), "Argument display is not text")
    text = display.strip()
    if text.startswith("("):
        require(text.endswith(")"), "Unbalanced argument tuple display")
        text = text[1:-1].strip()
    position = 0
    values = []
    labels = ("beforeCaret", "afterCaret", "expected")
    labelled = None

    def whitespace():
        nonlocal position
        while position < len(text) and text[position].isspace():
            position += 1

    for number, label in enumerate(labels):
        whitespace()
        match = re.match(r"([A-Za-z_][A-Za-z_0-9]*)\s*:\s*", text[position:])
        has_label = match is not None
        if labelled is None:
            labelled = has_label
        require(has_label == labelled, "Mixed labelled and unlabelled argument display")
        if match:
            require(match.group(1) == label, "Unexpected completion argument label")
            position += match.end()
        require(position < len(text) and text[position] == '"', "Argument string is missing or abbreviated")
        position += 1
        decoded = []
        closed = False
        while position < len(text):
            value = text[position]
            position += 1
            if value == '"':
                closed = True
                break
            if value != "\\":
                decoded.append(value)
                continue
            require(position < len(text), "Incomplete string escape")
            escape = text[position]
            position += 1
            simple = {'"': '"', "\\": "\\", "/": "/", "n": "\n", "r": "\r", "t": "\t", "0": "\0"}
            if escape in simple:
                decoded.append(simple[escape])
            elif escape == "u" and position < len(text) and text[position] == "{":
                end = text.find("}", position + 1)
                require(end >= 0, "Incomplete Swift Unicode escape")
                digits = text[position + 1:end]
                require(re.fullmatch(r"[0-9A-Fa-f]{1,8}", digits) is not None, "Invalid Unicode escape")
                scalar = int(digits, 16)
                require(scalar <= 0x10FFFF and not 0xD800 <= scalar <= 0xDFFF, "Invalid Unicode scalar")
                decoded.append(chr(scalar))
                position = end + 1
            else:
                raise RuntimeError("Unrecognized native argument string escape")
        require(closed, "Unclosed native argument string")
        values.append("".join(decoded))
        whitespace()
        if number < 2:
            require(position < len(text) and text[position] == ",", "Missing argument separator")
            position += 1
    whitespace()
    require(position == len(text), "Unexpected trailing argument data")
    return tuple(values)


def reconcile(summary, tree, simulator, runtime, phase, native_values=None):
    actual = {}

    def walk(node, target=None):
        if node.get("nodeType") == "Unit test bundle":
            target = node["name"]
        if node.get("nodeType") == "Test Case":
            require(target is not None, "Test case has no native bundle identity")
            identifier = target + "/" + node["nodeIdentifier"]
            require(identifier not in actual, "Duplicate completion test definition")
            actual[identifier] = node
        for child in node.get("children", []):
            walk(child, target)

    for node in tree["testNodes"]:
        walk(node)
    require(set(actual) == {PREFIX_METHOD, DISPLAY_METHOD}, "Missing or unexpected completion definitions")
    methods, invocations = collections.Counter(), collections.Counter()
    outcomes = ("Passed", "Failed", "Skipped", "Expected Failure")
    rows, urls, observed_tuples = [], [], []
    for identifier in (PREFIX_METHOD, DISPLAY_METHOD):
        node = actual[identifier]
        require(node["result"] in outcomes, "Unknown completion method outcome")
        methods[node["result"]] += 1
        arguments = [child for child in node.get("children", []) if child.get("nodeType") == "Arguments"]
        row = {"identifier": identifier, "result": node["result"], "nodeIdentifierURL": node["nodeIdentifierURL"]}
        if identifier == PREFIX_METHOD:
            require(len(arguments) == 8, "A completion prefix tuple is missing or duplicated")
            row["arguments"] = []
            for child in arguments:
                require(child["result"] in outcomes, "Unknown completion argument outcome")
                values = argument_triple(child["name"], native_values=native_values)
                url = child["nodeIdentifierURL"]
                require(url.startswith(node["nodeIdentifierURL"] + "?args=") and url.split("?args=", 1)[1],
                        "Native completion argument identity is absent")
                observed_tuples.append(values)
                urls.append(url)
                invocations[child["result"]] += 1
                row["arguments"].append({"values": list(values), "display": child["name"],
                                         "result": child["result"], "nodeIdentifierURL": url})
        else:
            require(not arguments, "The display method became parameterized")
            invocations[node["result"]] += 1
        rows.append(row)
    require(collections.Counter(observed_tuples) == collections.Counter(ORIGINAL_TUPLES),
            "Native argument values differ from the unchanged original eight tuples")
    require(len(urls) == len(set(urls)) == 8 and sum(methods.values()) == 2
            and sum(invocations.values()) == 9, "Exact completion2/9/8 reconciliation failed")
    require(summary["totalTestCount"] == 2 and len(summary["devicesAndConfigurations"]) == 1,
            "Native completion summary has another method set or device")
    device = summary["devicesAndConfigurations"][0]
    require(device["device"]["deviceId"] == simulator
            and device["device"]["osVersion"] == runtime["version"]
            and device["device"]["osBuildNumber"] == runtime["buildversion"],
            "Completion ran on another simulator/runtime/build")
    for key, outcome in (("passedTests", "Passed"), ("failedTests", "Failed"),
                         ("skippedTests", "Skipped"), ("expectedFailures", "Expected Failure")):
        require(summary.get(key, 0) == methods[outcome] and device.get(key, 0) == invocations[outcome],
                "Completion summary disagrees with method/argument outcomes")
    passed = (phase["status"] == "COMPLETED" and phase["exitCode"] == 0
              and not phase.get("stopReason") and methods["Passed"] == 2
              and invocations["Passed"] == 9 and not any(invocations[key] for key in outcomes[1:]))
    return {"status": "PASS" if passed else "FAIL", "actualDefinitions": 2, "actualInvocations": 9,
            "methodResults": dict(methods), "invocationResults": dict(invocations),
            "actualParameterInvocations": 8, "originalTupleValuesExactlyReconciled": True,
            "device": device["device"], "tests": rows}


class Runner:
    def __init__(self, root, evidence):
        self.root = root
        self.evidence = evidence
        self.processes = []

    def command(self, argv, name, timeout=120, allow_failure=False, read_output=True, resource_guard=False):
        log = self.evidence / name
        receipt_path = self.evidence / (name + ".receipt.json")
        require(not log.exists() and not receipt_path.exists(), "A command output already exists; no implicit retry")
        phase = {"argv": argv, "timeoutSeconds": timeout, "startedAt": time.time(), "status": "STARTING"}
        write_json(receipt_path, phase)
        process = None
        started = time.monotonic()
        stop_attempted = False

        def stop_once():
            nonlocal stop_attempted
            if stop_attempted:
                return
            stop_attempted = True
            phase["stopSequenceAttempts"] = 1
            self.stop(process)

        try:
            with log.open("xb") as output:
                process = subprocess.Popen(argv, cwd=self.root, stdin=subprocess.DEVNULL,
                                           stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
                self.processes.append(process)
                phase.update(pid=process.pid, pgid=process.pid, status="RUNNING")
                write_json(receipt_path, phase)
                while True:
                    remaining = timeout - (time.monotonic() - started)
                    if remaining <= 0:
                        phase["stopReason"] = "PHASE_TIMEOUT"
                        break
                    if resource_guard and shutil.disk_usage(self.evidence).free < CONTINUOUS_FREE_BYTES:
                        phase["stopReason"] = "RESOURCE_FLOOR"
                        break
                    try:
                        process.wait(timeout=min(10, remaining))
                        if time.monotonic() - started > timeout:
                            phase["stopReason"] = "PHASE_TIMEOUT"
                        break
                    except subprocess.TimeoutExpired:
                        phase["lastObservation"] = {"elapsedSeconds": time.monotonic() - started,
                                                    "freeBytes": shutil.disk_usage(self.evidence).free,
                                                    "logBytes": log.stat().st_size}
                        write_json(receipt_path, phase)
                if phase.get("stopReason") and process.poll() is None:
                    stop_once()
        except BaseException as error:
            phase.setdefault("stopReason", "INTERRUPTED")
            phase.update(errorType=type(error).__name__, error=str(error))
            if process is not None and process.poll() is None:
                try:
                    stop_once()
                except BaseException as stop_error:
                    phase["stopError"] = type(stop_error).__name__ + ": " + str(stop_error)
            raise
        finally:
            reaped = process.poll() is not None if process is not None else None
            phase.update(finishedAt=time.time(), elapsedSeconds=time.monotonic() - started,
                         exitCode=process.returncode if process is not None else None,
                         childReaped=reaped,
                         status="UNREAPED" if reaped is False else "STOPPED" if phase.get("stopReason") else "COMPLETED")
            if log.exists():
                phase["log"] = record(log)
            write_json(receipt_path, phase)
        if not allow_failure:
            require(phase["status"] == "COMPLETED" and phase["exitCode"] == 0, "Command did not pass: " + name)
        return phase, log.read_text(errors="replace") if read_output else None

    @staticmethod
    def stop(process):
        for sig, seconds in ((signal.SIGINT, 30), (signal.SIGTERM, 15), (signal.SIGKILL, 10)):
            if process.poll() is not None:
                return
            try:
                os.killpg(process.pid, sig)
            except ProcessLookupError:
                pass
            try:
                process.wait(timeout=seconds)
                return
            except subprocess.TimeoutExpired:
                continue
        raise RuntimeError("Owned command did not reap within the bounded stop sequence")


def cleanup_owned_device(runner, state, simulator):
    """Never mutate the owned device while an owned command is still unreaped."""
    if simulator is None:
        return
    state["cleanup"] = []
    for operation in ("shutdown", "delete"):
        live = [process.pid for process in runner.processes if process.poll() is None]
        if live:
            state.update(cleanupHeldForUnreapedOwnedPIDs=live, cleanupStatus="HELD_UNREAPED", status="INFRA_ERROR")
            break
        try:
            phase, _ = runner.command(["xcrun", "simctl", operation, simulator],
                                       "owned-device-" + operation + ".log",
                                       timeout=120, allow_failure=True, read_output=False)
            state["cleanup"].append(phase)
            if phase["status"] != "COMPLETED" or phase["exitCode"] != 0:
                state.update(cleanupStatus="FAILED", status="INFRA_ERROR")
                break
        except Exception as error:
            state["cleanup"].append({"operation": operation, "error": str(error)})
            state.update(cleanupStatus="FAILED", status="INFRA_ERROR")
            break
    live = [process.pid for process in runner.processes if process.poll() is None]
    if live:
        state.update(cleanupHeldForUnreapedOwnedPIDs=live, cleanupStatus="HELD_UNREAPED", status="INFRA_ERROR")
    elif len(state["cleanup"]) == 2 and all(x.get("status") == "COMPLETED" and x.get("exitCode") == 0
                                           for x in state["cleanup"]):
        state["cleanupStatus"] = "PASS"


def input_binding(root, runner, label):
    require(sha256(root / TEST_FILE) == TEST_FILE_SHA256, "Original completion source file changed")
    scope = {"exactMethods": [{"sourceFile": TEST_FILE}], "currentSourcePaths": [
        "HanlinMiniAppsApp/MiniAppsStudioProject.swift",
        "HanlinMiniAppsApp/MiniAppsDeveloperStudio.swift",
        "AI_HLY.xcodeproj/xcshareddata/xcschemes/HanlinMiniApps.xcscheme",
        "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
        "RuntimeDependencies.lock.json", ".github/workflows/validate-app-split.yml",
        "Scripts/ProductSplit/run_studio_completion_acceptance.py",
    ]}
    source = source_snapshot(root, scope)
    require(source["head"] == os.environ["GITHUB_SHA"], "Current workflow source changed")
    _, raw = runner.command(["node", "Scripts/MiniApps/stage-sdk.mjs", "--fingerprint",
                             "--repository", str(root)], label + "-sdk.json")
    fingerprint = json.loads(raw)
    host = root / "AI_HLY/RuntimeHostResources.zip"
    with zipfile.ZipFile(host) as packed:
        sdk_bytes = packed.read("MiniAppSDK/miniapp-sdk.json")
    require(json.loads(sdk_bytes)["inputSHA256"] == fingerprint["sha256"],
            "The packed shipping SDK differs from the actual prepared source")
    toolchain = {}
    for name, argv in (("xcode", ["xcodebuild", "-version"]),
                       ("swift", ["xcrun", "swift", "--version"]),
                       ("sdkPath", ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"]),
                       ("sdkVersion", ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"]),
                       ("node", ["node", "--version"])):
        _, raw = runner.command(argv, label + "-" + name + ".txt", timeout=60)
        toolchain[name] = raw.strip()
    require(toolchain["xcode"] == SUPPORTED_XCODE and toolchain["sdkVersion"] == SUPPORTED_SDK,
            "This dedicated proof requires the admitted Xcode27.2/iOS27.2 toolchain")
    return {"source": source, "hostArchive": record(host), "sdkInputSHA256": fingerprint["sha256"],
            "packedSDKManifestSHA256": hashlib.sha256(sdk_bytes).hexdigest(), "toolchain": toolchain,
            "originalTestFileSHA256": TEST_FILE_SHA256}


def main():
    root = Path(os.environ["GITHUB_WORKSPACE"]).resolve(strict=True)
    parent = Path(os.environ["SPLIT_EVIDENCE"]).resolve(strict=True)
    evidence = parent / "studio-completion"
    evidence.mkdir(exist_ok=False)
    runner = Runner(root, evidence)
    state = {"schema": 1, "test_scope": SCOPE, "status": "INFRA_ERROR", "build": "NOT_RUN",
             "native": "NOT_RUN", "nativeJobsStarted": 0, "selectedTests": [SELECTOR],
             "scope": "Unchanged standalone MiniApps Studio completion:2 definitions/9 invocations/8 original tuples",
             "acceptanceBoundary": "App-hosted Simulator unit suite only; no paired54,extra26,AI target,Editor UI,physical or signing credit",
             "budgets": {"buildSeconds": BUILD_SECONDS, "unitPhaseSeconds": NATIVE_SECONDS,
                         "jobMinutesIncludingPreparation": 210, "bootStatusSeconds": 300},
             "startedAt": time.time(), "runID": os.environ["GITHUB_RUN_ID"],
             "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"], "sha": os.environ["GITHUB_SHA"]}
    simulator = None
    result = evidence / "StudioCompletion.xcresult"
    try:
        require(os.environ.get("PAIRED_TEST_SCOPE") == SCOPE, "Wrong dedicated completion scope")
        require(re.fullmatch(r"[0-9a-f]{40}", state["sha"]) is not None, "Source is not an exact commit")
        require(shutil.disk_usage(evidence).free >= ADMISSION_FREE_BYTES, "Completion admission disk floor")
        before = input_binding(root, runner, "before-build")
        state["beforeInputs"] = write_json(evidence / "before-build-inputs.json", before)
        _, raw = runner.command(["xcrun", "simctl", "list", "runtimes", "-j"], "runtimes.json")
        runtimes = [x for x in json.loads(raw)["runtimes"] if x.get("isAvailable")
                    and x.get("version") == SUPPORTED_SDK and x.get("buildversion") == SUPPORTED_RUNTIME_BUILD
                    and "iOS" in x.get("identifier", "")]
        require(len(runtimes) == 1, "Admitted iOS27.2 runtime missing or ambiguous")
        runtime = runtimes[0]
        _, raw = runner.command(["xcrun", "simctl", "list", "devicetypes", "-j"], "device-types.json")
        supported = {x["identifier"] for x in runtime["supportedDeviceTypes"]}
        devices = [x for x in json.loads(raw)["devicetypes"]
                   if x.get("productFamily") == "iPad" and x["identifier"] in supported]
        require(devices, "No supported original iPad simulator type")
        device = devices[0]
        name = "Hanlin-StudioCompletion-" + state["runID"] + "-" + state["runAttempt"]
        _, raw = runner.command(["xcrun", "simctl", "list", "devices", "-j"], "devices-before.json")
        require(not any(x.get("name") == name for values in json.loads(raw)["devices"].values() for x in values),
                "This run/attempt already has a completion simulator; no implicit replay")
        _, raw = runner.command(["xcrun", "simctl", "create", name, device["identifier"], runtime["identifier"]],
                                "created-simulator.txt")
        created_id = raw.strip()
        require(str(uuid.UUID(created_id)).upper() == created_id.upper(), "Unexpected created simulator identity")
        simulator = created_id
        state.update(simulator=simulator, simulatorName=name, runtime=runtime, device=device)
        write_json(evidence / "acceptance.json", state)
        runner.command(["xcrun", "simctl", "boot", simulator], "boot.log")
        runner.command(["xcrun", "simctl", "bootstatus", simulator, "-b"], "bootstatus.log", timeout=300)
        derived = Path(os.environ["SPLIT_DERIVED_DATA"]).resolve()
        base = ["xcodebuild", "-project", "AI_HLY.xcodeproj",
                "-destination", "platform=iOS Simulator,id=" + simulator,
                "-parallel-testing-enabled", "NO", "-derivedDataPath", str(derived),
                "-clonedSourcePackagesDirPath", str(root / "build/SourcePackages"),
                "-skipPackagePluginValidation", "-skipMacroValidation",
                "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-"]
        phase, _ = runner.command(base + ["-scheme", "HanlinMiniApps", "build-for-testing"],
                                  "mini-build.log", timeout=BUILD_SECONDS, read_output=False, resource_guard=True)
        state["build"] = "EXECUTED_PASS"
        state["buildPhase"] = phase
        products = product_snapshot(derived)
        state["beforeProducts"] = write_json(evidence / "before-test-products.json", products)
        current = input_binding(root, runner, "before-test")
        state["admissionInputs"] = write_json(evidence / "before-test-inputs.json", current)
        require(before == current, "Source/compiler/SDK changed during the current MiniApps build")
        _, raw = runner.command(["xcrun", "simctl", "list", "devices", "-j"], "owned-device-before-test.json")
        actual = [x for x in json.loads(raw)["devices"].get(runtime["identifier"], [])
                  if x["udid"] == simulator and x["name"] == name and x["state"] == "Booted"]
        require(len(actual) == 1, "Current owned simulator is missing, changed or not booted")
        require(shutil.disk_usage(evidence).free >= ADMISSION_FREE_BYTES, "Completion test admission disk floor")
        argv = ["xcodebuild", "-xctestrun", products["descriptor"]["path"],
                "-destination", "platform=iOS Simulator,id=" + simulator,
                "-parallel-testing-enabled", "NO", "-derivedDataPath", str(derived),
                "-clonedSourcePackagesDirPath", str(root / "build/SourcePackages"),
                "-skipPackagePluginValidation", "-skipMacroValidation",
                "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
                "-collect-test-diagnostics", "never", "test-without-building",
                "-resultBundlePath", str(result), "-only-testing:" + SELECTOR]
        state.update(native="START_REQUESTED_UNQUALIFIED", nativeInvocationAttempted=True)
        write_json(evidence / "acceptance.json", state)
        phase, _ = runner.command(argv, "completion-tests.log", timeout=NATIVE_SECONDS,
                                  allow_failure=True, read_output=False, resource_guard=True)
        state["nativePhase"] = phase
        require(result.is_dir(), "The native completion execution produced no xcresult")
        _, raw = runner.command(["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(result)],
                                "completion-summary.json", timeout=60)
        summary = json.loads(raw)
        _, raw = runner.command(["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(result)],
                                "completion-nodes.json", timeout=60)
        tree = json.loads(raw)
        runner.command([sys.executable, "Scripts/CI/verify_selected_tests.py", "--results",
                        str(evidence / "completion-nodes.json"), "--selectors", SELECTOR],
                       "selected-tests.log", timeout=60)
        native_values = native_argument_records(evidence / "completion-tests.log", phase["log"])
        reconciliation = reconcile(summary, tree, simulator, runtime, phase, native_values=native_values)
        state["reconciliation"] = write_json(evidence / "reconciliation.json", reconciliation)
        after = input_binding(root, runner, "after-test")
        after_products = product_snapshot(derived)
        state["afterInputs"] = write_json(evidence / "after-test-inputs.json", after)
        state["afterProducts"] = write_json(evidence / "after-test-products.json", after_products)
        require(before == after and products == after_products,
                "Source/compiler/SDK or current app/test/descriptor changed during completion execution")
        state.update(status=reconciliation["status"], native="EXECUTED_" + reconciliation["status"],
                     sourceAndProductsUnchanged=True)
    except BaseException as error:
        state.update(errorType=type(error).__name__, error=str(error), traceback=traceback.format_exc())
    finally:
        # Reconcile actual process creation even when Popen, a build or result parsing failed.
        for key, filename in (("build", "mini-build.log"), ("native", "completion-tests.log")):
            receipt_path = evidence / (filename + ".receipt.json")
            if receipt_path.exists():
                observed = json.loads(receipt_path.read_text())
                state[key + "Phase"] = observed
                launched = type(observed.get("pid")) is int and observed["pid"] > 0
                if key == "native":
                    state["nativeJobsStarted"] = 1 if launched else 0
                    if state["native"] == "START_REQUESTED_UNQUALIFIED":
                        state["native"] = "EXECUTED_UNQUALIFIED" if launched else "NOT_STARTED"
                elif launched:
                    state["build"] = ("EXECUTED_PASS" if observed["status"] == "COMPLETED" and observed["exitCode"] == 0
                                      else "TIMED_OUT" if observed.get("stopReason") == "PHASE_TIMEOUT"
                                      else "EXECUTED_STOPPED" if observed.get("stopReason") else "EXECUTED_FAIL")
        unreaped = [process.pid for process in runner.processes if process.poll() is None]
        if unreaped:
            state.update(cleanupHeldForUnreapedOwnedPIDs=unreaped, status="INFRA_ERROR")
        if result.exists() and not unreaped:
            try:
                phase, _ = runner.command(["xcrun", "xcresulttool", "export", "attachments",
                                            "--path", str(result), "--output-path", str(evidence / "attachments")],
                                           "attachments-export.log", timeout=60, allow_failure=True, read_output=False)
                state["attachmentExport"] = phase
            except Exception as error:
                state["attachmentExportError"] = str(error)
        cleanup_owned_device(runner, state, simulator)
        state["finishedAt"] = time.time()
        write_json(evidence / "acceptance.json", state)
        write_json(parent / "acceptance.json", state)
    return 0 if state["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
