"""Additive one-case Gauge admission for the original native package runner.

The original resolver prepares its real source graph. Its successful process,
receipt and exact source inventory are retained separately from the clean Git
checkout; the original 87-case contract is neither replaced nor credited.
"""
from __future__ import annotations

import copy
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import stat

import run_original_native as native

MODE = "HanlinScriptWidgetGaugeNative"
SELECTOR = ("HanlinScriptExtensionsTests/HanlinOriginalScriptWidgetRenderingTests/"
            "originalGaugeRejectsUnsafeNumbersAndPreservesValidNeedle()")
CONTRACT_PATH = Path(__file__).with_name("gauge_contract.json")
CONTRACT_SHA256 = "4e1caf7162bab80ca43a090851f71992355fa5550bfe1694373fb09e47bdb9aa"
INPUT_ROOTS = ("Packages/HanlinPlatform", "Fixtures/Widgets", "Packages/HanlinWidgetSDK")
EMPTY_SHA256 = native.sha_bytes(b"")


def relative_path(value):
    native.require(isinstance(value, str) and value and "\\" not in value
                   and not PurePosixPath(value).is_absolute()
                   and all(part not in ("", ".", "..") for part in value.split("/")),
                   "Unsafe prepared source path")
    return value


def selected_ios(original, selectors):
    """Keep every original phase/flag/bound, replacing only test selection."""
    result = copy.deepcopy(original)
    for phase in result["buildPhases"] + result["testPhases"]:
        argv = phase["argv"]
        positions = [i for i, value in enumerate(argv) if value.startswith("-only-testing:")]
        if positions:
            first = positions[0]
            argv[:] = [value for value in argv
                       if not value.startswith(("-only-testing:", "-skip-testing:"))]
            argv[first:first] = selectors
    return result


def load_contract():
    raw = CONTRACT_PATH.read_bytes()
    native.require(native.sha_bytes(raw) == CONTRACT_SHA256, "Gauge contract bytes changed")
    contract = json.loads(raw)
    original = native.load_contract()
    native.require(contract["schemaVersion"] == 1 and contract["mode"] == MODE
                   and contract["originalSelectors"] == ["-only-testing:" + SELECTOR]
                   and contract["expectedTests"] == [{"identifier": SELECTOR, "invocations": 1,
                        "parameterValues": None, "historical": False}], "Gauge one-case selection changed")
    native.require(contract["ios"] == selected_ios(original["ios"], contract["originalSelectors"])
                   and contract["toolchain"] == original["toolchain"]
                   and contract["simulator"] == original["simulator"],
                   "Original native phases/toolchain/owned-device contract changed")
    return contract


def admit_request(environment, inputs):
    native.require(inputs.get("exact_test_selector") == MODE, "Wrong Gauge dispatch scope")
    # Reuse the original hosted-only/current-run/conflicting-input checks. This
    # pure admission function launches nothing and does not select old tests.
    native.admit_request(environment, {**inputs, "exact_test_selector": native.MODE})


def validate_prepared_changes(report, baseline, current, dirty_paths, post_apply_outputs):
    """Reconcile the actual resolver delta, including its documented generators."""
    native.require(report.get("schemaVersion") == 1
                   and report.get("status") == "applied-awaiting-native-build",
                   "Original resolver has not applied a complete source graph")
    rows = report.get("changes")
    native.require(isinstance(rows, list), "Missing original resolver changes")
    changes = {}
    for row in rows:
        path = relative_path(row["path"])
        native.require(path not in changes, "Duplicate resolver output: " + path)
        before = baseline.get(path, EMPTY_SHA256)
        native.require(row.get("beforeSHA256") == before
                       and row.get("afterSHA256") == current.get(path)
                       and before != current.get(path), "Resolver byte delta differs: " + path)
        changes[path] = {"beforeSHA256": before, "afterSHA256": current[path],
                         "authority": "original-resolver-change"}
    for path in post_apply_outputs:
        relative_path(path)
        native.require(path in current, "Missing original post-apply output: " + path)
        before = baseline.get(path, EMPTY_SHA256)
        if before != current[path]:
            changes.setdefault(path, {"beforeSHA256": before, "afterSHA256": current[path],
                                      "authority": "original-post-apply-generator"})
    native.require(set(dirty_paths) == set(changes), {
        "unexplainedDirtyPaths": sorted(set(dirty_paths) - set(changes)),
        "missingPreparedChanges": sorted(set(changes) - set(dirty_paths))})
    return changes


def one_case(tree):
    found = []

    def visit(node, bundle=None):
        if node.get("nodeType") == "Unit test bundle":
            bundle = node.get("name")
        native.require(node.get("nodeType") != "Arguments", "Gauge must not expand argument cases")
        if node.get("nodeType") == "Test Case":
            found.append((bundle, node))
        for child in node.get("children", []):
            visit(child, bundle)

    for node in tree["testNodes"]:
        visit(node)
    native.require(len(found) == 1 and isinstance(found[0][0], str)
                   and found[0][0] + "/" + found[0][1]["nodeIdentifier"] == SELECTOR,
                   "Require exactly the selected native Gauge method")
    return found[0][1]


def reconcile(summary, tree, detail, owner, simulator, phase):
    case = one_case(tree)
    native.require(phase.get("status") == "PASSED" and phase.get("exitCode") == 0
                   and not phase.get("stopReason"), "Original Gauge native phase failed or stopped")
    native.require(case.get("result") == detail.get("testResult") == "Passed"
                   and detail.get("testIdentifier") == case.get("nodeIdentifier")
                   and detail.get("testIdentifierURL") == case.get("nodeIdentifierURL")
                   and isinstance(case.get("nodeIdentifierURL"), str) and case["nodeIdentifierURL"]
                   and detail.get("testDescription") == "Test case with 1 run"
                   and not detail.get("arguments") and not detail.get("testFailures"),
                   "Actual one-case identity/result disagrees")
    duration = detail.get("durationInSeconds")
    native.require(isinstance(duration, (int, float)) and not isinstance(duration, bool)
                   and math.isfinite(duration) and duration > 0
                   and duration == case.get("durationInSeconds"), "No positive native execution duration")
    native.require(summary.get("totalTestCount") == 1, "Native summary must contain one method")
    configurations = summary.get("devicesAndConfigurations", [])
    native.require(len(configurations) == 1, "Require one actual native device/configuration")
    config = configurations[0]
    device = config["device"]
    native.require(device.get("deviceId", "").upper() == owner["udid"]
                   and device.get("osVersion") == simulator["version"]
                   and device.get("osBuildNumber") == simulator["build"], "Wrong Gauge device/runtime/build")
    for document in (summary, config):
        native.require(all(document.get(key) == value for key, value in
                           (("passedTests", 1), ("failedTests", 0), ("skippedTests", 0), ("expectedFailures", 0))),
                       "Gauge summary must show one pass and no skipped/failed cases")
    devices = detail.get("devices", [])
    native.require(len(devices) == 1 and devices[0].get("deviceId", "").upper() == owner["udid"]
                   and devices[0].get("osVersion") == simulator["version"], "Gauge detail device differs")
    runs = detail.get("testRuns", [])
    native.require(len(runs) == 1 and runs[0].get("nodeType") == "Device"
                   and runs[0].get("nodeIdentifier", "").upper() == owner["udid"]
                   and runs[0].get("result") == "Passed", "Missing actual Gauge device execution")
    leaves = runs[0].get("children", [])
    native.require(len(leaves) == 1 and leaves[0].get("nodeType") == "Test Plan Configuration"
                   and leaves[0].get("nodeIdentifier") == "1" and leaves[0].get("result") == "Passed"
                   and leaves[0].get("nodeIdentifierURL") == case["nodeIdentifierURL"]
                   and leaves[0].get("durationInSeconds") == duration and not leaves[0].get("children"),
                   "Missing terminal same-case Gauge execution leaf")
    return {"status": "PASSED", "acceptancePassed": True, "actualDefinitions": 1,
            "actualInvocations": 1, "parameterInvocations": 0, "device": device,
            "tests": [{"identifier": SELECTOR, "nodeIdentifierURL": case["nodeIdentifierURL"],
                       "result": "Passed", "invocations": 1, "durationSeconds": duration,
                       "executionLeaf": "Test Plan Configuration"}], "old87AcceptanceClaimed": False}


def raster_inventory(directory, names):
    native.require(directory.is_dir() and not directory.is_symlink(), "Gauge raster evidence missing")
    native.require(sorted(path.name for path in directory.iterdir()) == sorted(names),
                   "Gauge native raster output is incomplete or contains unexpected files")
    rows = []
    for name in names:
        path = directory / name
        native.require(path.is_file() and not path.is_symlink(), "Gauge raster is not a regular file")
        raw = path.read_bytes()
        native.require(len(raw) > 32 and raw[:8] == b"\x89PNG\r\n\x1a\n" and raw[12:16] == b"IHDR",
                       "Gauge raster has no native PNG header")
        width, height = int.from_bytes(raw[16:20], "big"), int.from_bytes(raw[20:24], "big")
        native.require(width > 0 and height > 0, "Gauge raster has empty dimensions")
        rows.append({"name": name, "bytes": len(raw), "sha256": native.sha_bytes(raw),
                     "width": width, "height": height})
    return rows


class GaugeRunner(native.Runner):
    def __init__(self, lane, contract, *, execution_context=None):
        self.prepared = False
        super().__init__(lane, contract, contract_sha256=CONTRACT_SHA256, execution_context=execution_context)
        self.data["gaugeAdapterSHA256"] = native.sha_file(Path(__file__))
        self.save()

    def input_file(self, relative):
        path = self.root / relative_path(relative)
        native.require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                       "Missing/aliased prepared input: " + relative)
        return path

    def dirty_paths(self):
        raw = self.read(["git", "status", "--porcelain=v1", "-z", "--untracked-files=all"])
        paths = []
        for row in filter(None, raw.split(b"\0")):
            native.require(row[:3] in (b" M ", b"?? "), "Unexpected index/deletion/rename in prepared source")
            paths.append(relative_path(row[3:].decode()))
        native.require(len(paths) == len(set(paths)), "Duplicate dirty source path")
        return sorted(paths)

    def git_inputs(self):
        rows = {}
        for entry in filter(None, self.read(["git", "ls-tree", "-r", "-z", "HEAD"]).split(b"\0")):
            metadata, path = entry.split(b"\t", 1)
            mode, kind, blob = metadata.decode().split()
            rows[path.decode()] = {"mode": mode, "kind": kind, "blob": blob}
        return rows

    def prepare_source(self):
        spec = self.contract["preparation"]
        checkout = super().source_snapshot()
        self.data["checkoutBeforePreparation"] = checkout
        self.git_before = self.git_inputs()
        for path, tree in spec["inputTrees"].items():
            native.require(self.read(["git", "rev-parse", "HEAD:" + path]).decode().strip() == tree,
                           "Original source preparer tree changed")
        context_paths = ("Scripts/CI/IntegrationValidation/run_original_native.py",
                         "Scripts/CI/IntegrationValidation/original_native/gauge.py",
                         "Scripts/CI/IntegrationValidation/original_native/gauge_contract.json",
                         ".github/workflows/build-ios26-unsigned-ipa.yml", ".github/workflows/testflight.yml",
                         spec["resolver"], spec["refresh"], "Scripts/SDK/generate_manifest.py") + self.execution_source_paths()
        self.execution_context = {path: native.sha_file(self.input_file(path)) for path in context_paths}
        for name in ("resolver", "refresh"):
            native.require(self.execution_context[spec[name]] == spec[name + "SHA256"],
                           "Original resolver implementation changed")
        self.check_anchors()
        self.save()
        node = self.phase("gauge-original-node-version", ["node", "--version"], 30,
                          cwd=self.root, preparation=True)
        native.require(Path(node["log"]).read_text().strip() == spec["nodeVersion"], "Original Node version differs")
        cache = self.temporary_root() / ("hanlin-gauge-upstreams-" + self.run_id + "-" + self.attempt)
        native.require(not cache.exists(), "Gauge resolver cache is not fresh")
        report_path = self.proof / "upstream-resolution.json"
        phase = self.phase("gauge-original-upstream-resolution", ["node", spec["resolver"], "--apply",
                           "--cache=" + str(cache), "--report=" + str(report_path)],
                           spec["limitSeconds"], cwd=self.root, preparation=True)
        native.require(report_path.is_file() and not report_path.is_symlink(), "Original resolver report missing")
        report = json.loads(report_path.read_bytes())
        paths = {relative_path(row["path"]) for row in report.get("changes", [])} | set(spec["postApplyOutputs"])
        baseline, current = {}, {}
        for path in sorted(paths):
            if path in self.git_before:
                entry = self.git_before[path]
                native.require(entry["kind"] == "blob" and entry["mode"] in ("100644", "100755"),
                               "Unsupported original resolver input")
                baseline[path] = native.sha_bytes(self.read(["git", "cat-file", "blob", entry["blob"]]))
            current[path] = native.sha_file(self.input_file(path))
        self.changes = validate_prepared_changes(report, baseline, current, self.dirty_paths(), spec["postApplyOutputs"])
        receipt = json.loads(self.input_file("Scripts/MiniApps/upstream-resolution.json").read_bytes())
        native.require(all(report.get(key) == value for key, value in receipt.items()),
                       "Applied source receipt differs from the actual resolver report")
        sources = report["sourceUpdates"]
        native.require(re.fullmatch(r"[0-9a-f]{40}", sources["scriptWidgetCommit"]), "Missing immutable original revision")
        for path, key in (("docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json", "manifestSHA256"),
                          ("Scripts/MiniApps/scriptwidget/upstream/provenance.json", "catalogSHA256")):
            native.require(native.sha_file(self.input_file(path)) == sources[key], "Prepared original provenance differs")
        for engine in ("Expo", "NativeScript"):
            native.require(native.sha_file(self.input_file("Scripts/" + engine + "/package-lock.json"))
                           == report["packageLockSHA256"][engine], "Original package-lock producer did not close")
        manifest = json.loads(self.input_file("docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json").read_bytes())
        for entry in manifest["files"]:
            if entry["local"].startswith("Packages/HanlinPlatform/"):
                native.require(native.sha_file(self.input_file(entry["local"])) == entry["localSHA256"],
                               "Prepared original native source differs from its manifest")
        self.check_anchors()
        self.report_sha256 = native.sha_file(report_path)
        patch = self.proof / "prepared-source.patch"
        patch.write_bytes(self.read(["git", "diff", "--binary", "--full-index", "--no-ext-diff", "--no-renames"]))
        self.prepared_artifacts = {str(patch.relative_to(self.proof)): native.sha_file(patch)}
        for path in sorted(set(self.changes) - set(self.git_before)):
            source = self.input_file(path)
            retained = self.proof / "prepared-added-inputs" / path
            retained.parent.mkdir(parents=True, exist_ok=True)
            retained.write_bytes(source.read_bytes())
            retained.chmod(stat.S_IMODE(source.stat().st_mode))
            self.prepared_artifacts[str(retained.relative_to(self.proof))] = native.sha_file(retained)
        self.data["originalResolver"] = {"source": checkout["head"], "runID": self.run_id,
            "runAttempt": self.attempt, "phaseName": phase["name"], "exitCode": phase["exitCode"],
            "logSHA256": phase["logSHA256"], "report": str(report_path), "reportSHA256": self.report_sha256,
            "scriptSHA256": spec["resolverSHA256"], "scriptWidgetCommit": sources["scriptWidgetCommit"],
            "sourceUpdates": sources, "preparedChanges": self.changes,
            "retainedPreparedArtifacts": self.prepared_artifacts}
        self.prepared = True
        self.save()

    def check_anchors(self):
        for path, digest in self.contract["preparation"]["anchors"].items():
            native.require(native.sha_file(self.input_file(path)) == digest, "Reviewed Gauge/test bytes changed: " + path)
        native.require(native.sha_file(self.package / "Package.swift") == self.contract["packageManifestSHA256"]
                       and native.sha_file(self.package / "Package.resolved") == self.contract["packageLockSHA256"],
                       "Gauge package manifest/pins changed")

    def source_snapshot(self):
        if not self.prepared:
            self.prepare_source()
        native.require(self.read(["git", "rev-parse", "HEAD"]).decode().strip() == self.data["source"],
                       "Dispatched source changed")
        native.require(self.dirty_paths() == sorted(self.changes), "Prepared source/index changed")
        for path, row in self.changes.items():
            native.require(native.sha_file(self.input_file(path)) == row["afterSHA256"], "Prepared output changed: " + path)
        for path, digest in self.execution_context.items():
            native.require(native.sha_file(self.input_file(path)) == digest, "Execution context changed: " + path)
        native.require(native.sha_file(self.proof / "upstream-resolution.json") == self.report_sha256,
                       "Original resolver evidence changed")
        for relative, digest in self.prepared_artifacts.items():
            native.require(native.sha_file(self.proof / relative) == digest, "Retained prepared input changed")
        self.check_anchors()
        paths = {path for path in self.git_before if any(path.startswith(root + "/") for root in INPUT_ROOTS)}
        paths.update(path for path in self.changes if any(path.startswith(root + "/") for root in INPUT_ROOTS))
        rows = []
        for path in sorted(paths):
            file = self.input_file(path)
            raw = file.read_bytes()
            entry = self.git_before.get(path)
            mode = entry["mode"] if entry else "100644"
            native.require(mode in ("100644", "100755") and bool(file.stat().st_mode & stat.S_IXUSR) == (mode == "100755"),
                           "Prepared input executable mode changed")
            digest = native.sha_bytes(raw)
            if path not in self.changes:
                blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
                native.require(entry and entry["kind"] == "blob" and blob == entry["blob"], "Unexplained source change: " + path)
            rows.append({"path": path, "mode": mode, "gitBlobBeforePreparation": entry["blob"] if entry else None,
                         "bytes": len(raw), "sha256": digest})
        snapshot = {"head": self.data["source"], "state": "AUTHENTICATED_ORIGINAL_PREPARED_SOURCE",
                    "resolverReportSHA256": self.report_sha256, "preparedChanges": self.changes,
                    "trackedAndAddedInputs": rows, "context": self.execution_context}
        label = "before" if not self.data.get("preparedSourceManifests") else "after"
        path = self.proof / ("prepared-source-" + label + ".json")
        native.require(not path.exists(), "Prepared source snapshot already exists")
        native.write_json(path, snapshot)
        self.data.setdefault("preparedSourceManifests", {})[label] = {"path": str(path), "sha256": native.sha_file(path)}
        self.save()
        return snapshot

    def reconcile_native(self, summary, tree, phase):
        case = one_case(tree)
        result = self.proof / "ios79/test/PlatformTests.xcresult"
        detail_phase = self.phase("gauge-native-test-detail", ["xcrun", "xcresulttool", "get", "test-results",
                                  "test-details", "--path", str(result), "--test-id", case["nodeIdentifierURL"],
                                  "--format", "json"], 60, preparation=True)
        detail = json.loads(Path(detail_phase["log"]).read_bytes())
        value = reconcile(summary, tree, detail, self.owner, self.contract["simulator"], phase)
        value["actualDetailSHA256"] = detail_phase["logSHA256"]
        value["rasterEvidence"] = raster_inventory(self.proof / "raster-evidence", self.contract["rasterEvidence"]["names"])
        value["visualReview"] = "PENDING_ACTUAL_PIXEL_REVIEW"
        return value
