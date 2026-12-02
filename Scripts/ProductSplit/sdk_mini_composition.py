#!/usr/bin/env python3
"""Adopt the closed current5fa preparation, then execute only pending phases.

The original preparation producers below remain preserved as source history.
This continuation installs the exact actual current catalog and reuses closed
Host191/foreground53 evidence only after full source/runtime/archive admission.
Original receipts keep their literal source identities and aggregate failures.
"""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import shutil
import stat
import sys
import time
import zipfile

ROOT = Path(__file__).resolve().parents[2]
BASE = "1cc4ec3d8035798de15473251f1b867430864efe"
SDK = "b9992972a5d384db299da53a20eb2d52c0608b16"
SOURCE_BASE = "e1d649ead2b081b8051b547822c79fa0d7acc770"
SOURCE_BASE_TREE = "746ec347c93030f95ed43920cb274d03f1343e28"
PREVIOUS_ROUTE = "012f11647d6a3d67cbeefdfc0f40a2d9357a0407"
PREVIOUS_ROUTE_TREE = "412c4f2f17f23b0d1a2e943d916f83c622129311"
SCHEMA_ROUTE = "927d3f77c7844a2d0ab822ca9607d927c59bda23"
SCHEMA_ROUTE_TREE = "83cae3d07bcabbeccd8849fa560fde8a4223e95b"
FAILED_PREPARATION = "2aeabcff4035ae1c2b2171a884e977faea7005c5"
FAILED_PREPARATION_TREE = "a9a6dcd11a25e09175d1b3592abbf0b46eee50d0"
FAILED_REGRESSION = "956f499481e97c292242e9ecd103ef8d239985ed"
FAILED_REGRESSION_TREE = "e8a1fa7d9125f5c1366c49c82bbc8835c7b53c69"
FAILED_SDK_ADMISSION = "e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815"
FAILED_SDK_ADMISSION_TREE = "48cfcd2cdde3ffae06b6197e08e22c85b626c589"
FAILED_LIFETIME = "5fa883b7437fb05fbea843b26322c1a37872fa89"
FAILED_LIFETIME_TREE = "5a61e90a0f796bdf689f38d9bc2aaa117ab899fd"
FAILED_CURRENT_ADMISSION = "b77a1aad9e32be4449095cd1cdda1be586db2792"
FAILED_CURRENT_ADMISSION_TREE = "4f32a07302df67c486b2316678a04569c8da615a"
FAILED_FIXTURE_STARTUP = "63bc8aa918cae7bf3ec0b6d2e6a868564afe39e5"
FAILED_FIXTURE_STARTUP_TREE = "b75653d21286bcaa4c854927894b1fc69945f0c7"
FAILED_FIXTURE_FAMILY = "aa992d9685af97c45ab15891eed3f6ea3d17293a"
FAILED_FIXTURE_FAMILY_TREE = "de81f1ca3f00653607129fdce34175b1f85f4275"
COMPANION_PARENT = "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
COMPANION_PARENT_TREE = "f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf"
FAILED_COMPANION = "19a2914573ae281f2cb41510abd78e4543d63734"
FAILED_COMPANION_TREE = "3b9d810aa94619e679911d0cf54eee212a8d1ec5"
FAILED_HOST_REFRESH = "48a0f040c6fa9c63c6c81946dee8586da55b3339"
FAILED_HOST_REFRESH_TREE = "61b2df3697b4445570d6b6a6b5222be0d71e257f"
COMPLETED_HOST_SOURCE = "441b0cb4ca01e4bbd4db477cb5ca9e68a514f868"
COMPLETED_HOST_TREE = "07ef07fb106c7f17ecdccf4c70ba9c7dcc8c4c51"
REUSED_HOST_SOURCE = "56f06088a05dae88bc1a4dbc9fb691cde267cf51"
REUSED_HOST_TREE = "63cdd8caa05a82425e4f3088986a7cce04c2d5e5"
SHARED_ASSISTANT_PATHS = {
    "AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift",
    "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppAssistantToolRuntime.swift",
}
LIFETIME_REUSE_HELPER = "Scripts/Runtime/lifetime_unmodified_reuse.py"
OBSERVED_OWNER = "Scripts/ProductSplit/query_isolation_route_observed.py"
DESCENDANT_MONITOR = "Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py"
LIFETIME_FIXTURE = "Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinScriptWidgetExecutionLifetimeTests.swift"
PREPARATION_REUSE_HELPER = "Scripts/Runtime/current_preparation_reuse.py"
COMPANION_EXPORTER = "Scripts/ProductSplit/export_cross_app_simulator.py"
PAIRED_RUNNER = "Scripts/ProductSplit/run_paired_acceptance.py"
HOST_REUSE_RUN = "46291525373"
HOST_REUSE_ARTIFACT = 15323220233
HOST_REUSE_JOB = 141435987203
HOST_REUSE_HELPER = "Scripts/Runtime/host191_verified_reuse.py"
HOST_REUSE_MODE = "host191-verified-reuse-v1"
HOST_REUSE_ALLOWANCE_BYTES = 2 * 1024**3
WIDGET_SCHEMA = "Scripts/MiniApps/scriptwidget/widget-manifest.schema.json"
SPEC = ROOT / "Scripts/ProductSplit/sdk_mini_composition_inputs.json"
ORIGINAL = ROOT / "Scripts/ProductSplit/query_isolation_route.py"
ORIGINAL_SHA256 = "2f0670a53e752dcc266e2b9cd961a35735f6531330a10a25eaa200ab60e11143"
LOCK = "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
PLATFORM_LOCK = "Packages/HanlinPlatform/Package.resolved"
PHASE_MAX_DIRECT_CALLS = {"restore": 62, "lifetime-reuse": 7, "paired": 5}
ICU_ALLOWANCE_BYTES = 2 * 1024**3
ICU_RUN = "46130310047"
ICU_ARTIFACT = 15267116282
CURRENT_LIFETIME = "025bb01c6fc83bb62616999e59525dc0285600ab"
CURRENT_LIFETIME_TREE = "ddc740836d521f146904c625d6fb13c484cacbe6"
PR23 = "c1f3941f96b20a465b43a5e24b9ac75be2506e6e"
RUNTIME_MANIFEST = "AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json"
PACKAGE_ROOTS = (
    "Packages/HanlinAgentSDK", "Packages/HanlinPlatform",
    "Packages/HanlinPresentationSDK", "Packages/HanlinMiniAppsBridge",
)
ROUTE_PATHS = {
    ".github/workflows/validate-app-split.yml",
    "Scripts/ProductSplit/sdk_mini_composition.py",
    "Scripts/ProductSplit/sdk_mini_composition_inputs.json",
    "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh",
    "Scripts/Runtime/host_test_proof_sdk_mini.py",
    "docs/ci/HOST_TEST_PROOF_SDK_MINI_191.md",
    HOST_REUSE_HELPER,
    "Scripts/Runtime/Tests/test_host191_verified_reuse.py",
    "Scripts/Runtime/Tests/test_sdk_installation_relocation.py",
    PREPARATION_REUSE_HELPER,
    LIFETIME_REUSE_HELPER, OBSERVED_OWNER, DESCENDANT_MONITOR,
    "Scripts/Runtime/Tests/test_current_preparation_reuse.py",
    "Scripts/Runtime/Tests/test_system_compiler_admission.py",
}
ARCHIVE_CORRECTION_PATHS = {
    "Scripts/SDK/native_artifacts.py",
    "Scripts/SDK/tests/test_native_artifacts.py",
    "Scripts/Runtime/prepare-runtime-core.sh",
}
DONOR_RUN = "46252130074"
MAX_CATALOG_BYTES = 256 * 1024
MAX_ASSET_BYTES = 1024**3


NATIVE_CHANGED_INPUTS = (
    "RuntimeDependencies.lock.json",
    "Scripts/NativeScript/build-step-metadata-generator-wrapper.py",
    "Scripts/NativeScript/prepare-ios-dependencies.mjs",
    "Scripts/Runtime/prepare-runtime-core.sh",
)
CURRENT_REUSED_TARGETS = ["ReactNativeHeaders","React","ReactNativeDependencies","hermesvm","ExpoModulesJSI","ExpoModulesCore","ExpoModulesWorklets","ExpoUI","ExpoAsset","ExpoBrownfield","Libffi","TNSWidgets","NSCWinterTC","Python","HanlinExpoHeaderSupport","HanlinExpoWidgetRuntimeSupport","HanlinPythonHostSupport"]
GENERATED_DOCUMENTS = ["docs/miniapp-sdk/source-inventory.json","docs/miniapp-sdk/MANIFEST_REFERENCE.md","docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"]
WIDGET_ARCHIVES = ["Hanlin-Expo-Widget-Counter.hanlinExpo","Hanlin-Expo-Widget-Visuals.hanlinExpo","Hanlin-ScriptWidget-Dashboard.scripting","Hanlin-ScriptWidget-Actions.scripting","Hanlin-Mixed-Native-Widget.hanlinExpo","Hanlin-Widget-Legacy-Regression.scripting","Hanlin-Widget-Invalid-Cases.hanlinExpo","Hanlin-Expo-Widget-Interactive-Matrix.hanlinExpo"]
WIDGET_OUTPUT_ROOTS = ["Fixtures/Widgets","AI_HLYUITests/Fixtures","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle"]
WIDGET_GENERATED_PATHS = ["AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-Expo-Widget-Counter.hanlinExpo","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-Expo-Widget-Interactive-Matrix.hanlinExpo","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-Expo-Widget-Visuals.hanlinExpo","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-Mixed-Native-Widget.hanlinExpo","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-ScriptWidget-Actions.scripting","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-ScriptWidget-Dashboard.scripting","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-Widget-Invalid-Cases.hanlinExpo","AI_HLYTests/Fixtures/WidgetEngineFixtures.bundle/Hanlin-Widget-Legacy-Regression.scripting","AI_HLYUITests/Fixtures/Hanlin-Expo-Widget-Counter.hanlinExpo","AI_HLYUITests/Fixtures/Hanlin-Expo-Widget-Interactive-Matrix.hanlinExpo","AI_HLYUITests/Fixtures/Hanlin-Expo-Widget-Visuals.hanlinExpo","AI_HLYUITests/Fixtures/Hanlin-Mixed-Native-Widget.hanlinExpo","AI_HLYUITests/Fixtures/Hanlin-ScriptWidget-Actions.scripting","AI_HLYUITests/Fixtures/Hanlin-ScriptWidget-Dashboard.scripting","AI_HLYUITests/Fixtures/Hanlin-Widget-Invalid-Cases.hanlinExpo","AI_HLYUITests/Fixtures/Hanlin-Widget-Legacy-Regression.scripting","Fixtures/Widgets/Hanlin-Expo-Widget-Counter.hanlinExpo","Fixtures/Widgets/Hanlin-Expo-Widget-Interactive-Matrix.hanlinExpo","Fixtures/Widgets/Hanlin-Expo-Widget-Visuals.hanlinExpo","Fixtures/Widgets/Hanlin-Mixed-Native-Widget.hanlinExpo","Fixtures/Widgets/Hanlin-ScriptWidget-Actions.scripting","Fixtures/Widgets/Hanlin-ScriptWidget-Dashboard.scripting","Fixtures/Widgets/Hanlin-Widget-Invalid-Cases.hanlinExpo","Fixtures/Widgets/Hanlin-Widget-Legacy-Regression.scripting","Fixtures/Widgets/SHA256.json"]

def require(value, message):
    if not value:
        raise ValueError(message)


def original_route():
    require(ORIGINAL.is_file() and not ORIGINAL.is_symlink(), "Original route is absent")
    require(hashlib.sha256(ORIGINAL.read_bytes()).hexdigest() == ORIGINAL_SHA256,
            "Original route or owner source changed")
    spec = importlib.util.spec_from_file_location("original_query_route", ORIGINAL)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


def metadata(value):
    return {name: getattr(value, "st_" + name) for name in
            ("dev", "ino", "mode", "uid", "gid", "nlink", "size", "mtime_ns", "ctime_ns")}


def file_identity(path, maximum, owner):
    path = Path(path)
    descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        before = os.fstat(descriptor)
        require(stat.S_ISREG(before.st_mode) and before.st_uid == os.geteuid()
                and before.st_nlink == 1 and 0 <= before.st_size <= maximum,
                "Expected a bounded owned single-link source file: " + str(path))
        git = hashlib.sha1(b"blob " + str(before.st_size).encode() + b"\0")
        whole = hashlib.sha256()
        size = 0
        while True:
            owner.live()
            block = os.read(descriptor, 1024 * 1024)
            if not block:
                break
            size += len(block)
            require(size <= before.st_size, "Source grew while being read")
            git.update(block)
            whole.update(block)
        after = os.fstat(descriptor)
        require(size == before.st_size and metadata(before) == metadata(after),
                "Source changed while being read: " + str(path))
        return {"bytes": size, "sha256": whole.hexdigest(), "gitBlob": git.hexdigest(),
                "mode": "100755" if before.st_mode & 0o111 else "100644",
                "metadata": metadata(after)}
    finally:
        os.close(descriptor)

def load_inputs(original):
    require(sys.platform == "darwin" and platform.machine() == "arm64"
            and sys.version_info >= (3, 12), "Original Darwin arm64 Python3.12 environment required")
    require(os.environ.get("HOST_PROOF_MODE") == "host441-completed-reuse-v1"
            and not os.environ.get("HOST_PROOF_RUN_ID")
            and not os.environ.get("FOREGROUND_PROOF_RUN_ID")
            and os.environ.get("PAIRED_PROOF_REUSE_REQUIRED") == "false"
            and os.environ.get("HOST_PREREQUISITES_DEFERRED", "false") != "true",
            "Only exact completed441 Host199 and unchanged foreground/unmodified-five evidence may be reused")
    require(os.environ.get("PAIRED_TEST_SCOPE") == "cross_product",
            "Only the unchanged original paired3 cohort is selected")
    require(SPEC.is_file() and not SPEC.is_symlink() and SPEC.stat().st_size <= 4 * 1024**2,
            "Bound composition source table is absent")
    value = json.loads(SPEC.read_text())
    require(value["schemaVersion"] == 2 and value["ready"] is True
            and value["miniCommit"] == BASE and value["sdkCommit"] == SDK
            and value["shippingCommit"] and value["shippingTree"]
            and value["shippingParents"] == [BASE, SDK]
            and value["sourceBaseCommit"] == SOURCE_BASE
            and value["sourceBaseTree"] == SOURCE_BASE_TREE
            and value["previousRouteCommit"] == PREVIOUS_ROUTE
            and value["previousRouteTree"] == PREVIOUS_ROUTE_TREE
            and value["schemaRouteCommit"] == SCHEMA_ROUTE
            and value["schemaRouteTree"] == SCHEMA_ROUTE_TREE
            and value["failedPreparationCommit"] == FAILED_PREPARATION
            and value["failedPreparationTree"] == FAILED_PREPARATION_TREE
            and value["failedRegressionCommit"] == FAILED_REGRESSION
            and value["failedRegressionTree"] == FAILED_REGRESSION_TREE
            and value["failedSDKAdmissionCommit"] == FAILED_SDK_ADMISSION
            and value["failedSDKAdmissionTree"] == FAILED_SDK_ADMISSION_TREE
            and value["failedLifetimeCommit"] == FAILED_LIFETIME
            and value["failedLifetimeTree"] == FAILED_LIFETIME_TREE
            and value["companionContinuation"]["source"]["commit"] == COMPANION_PARENT
            and value["companionContinuation"]["source"]["tree"] == COMPANION_PARENT_TREE
            and value["preparationEvidenceReuse"]["sharedAssistantSourceCorrection"]["source"] == {
                "commit": FAILED_COMPANION, "tree": FAILED_COMPANION_TREE, "parent": COMPANION_PARENT}
            and value["failedFixtureFamilyCommit"] == FAILED_FIXTURE_FAMILY
            and value["failedFixtureFamilyTree"] == FAILED_FIXTURE_FAMILY_TREE
            and value["preparationEvidenceReuse"]["fixtureFamilyCorrection"]["source"]["commit"] == FAILED_FIXTURE_FAMILY
            and value["preparationEvidenceReuse"]["fixtureFamilyCorrection"]["source"]["tree"] == FAILED_FIXTURE_FAMILY_TREE
            and value["failedFixtureStartupCommit"] == FAILED_FIXTURE_STARTUP
            and value["failedFixtureStartupTree"] == FAILED_FIXTURE_STARTUP_TREE
            and value["preparationEvidenceReuse"]["fixtureStartupCorrection"]["source"]["commit"] == FAILED_FIXTURE_STARTUP
            and value["preparationEvidenceReuse"]["fixtureStartupCorrection"]["source"]["tree"] == FAILED_FIXTURE_STARTUP_TREE
            and value["failedCurrentAdmissionCommit"] == FAILED_CURRENT_ADMISSION
            and value["failedCurrentAdmissionTree"] == FAILED_CURRENT_ADMISSION_TREE
            and value["preparationEvidenceReuse"]["systemCompilerCorrection"]["source"]["commit"] == FAILED_CURRENT_ADMISSION
            and value["preparationEvidenceReuse"]["systemCompilerCorrection"]["source"]["tree"] == FAILED_CURRENT_ADMISSION_TREE
            and value["preparationEvidenceReuse"]["origin"]["sourceCommit"] == FAILED_LIFETIME
            and value["preparationEvidenceReuse"]["origin"]["sourceTree"] == FAILED_LIFETIME_TREE
            and value["preparationEvidenceReuse"]["status"] == "EXACT_ORIGINAL_EVIDENCE_BOUND"
            and value["hostEvidenceReuse"]["runID"] == HOST_REUSE_RUN
            and value["hostEvidenceReuse"]["artifactID"] == HOST_REUSE_ARTIFACT
            and value["sourceBaseParents"] == [CURRENT_LIFETIME, PR23]
            and value["currentLifetimeCommit"] == CURRENT_LIFETIME
            and value["currentLifetimeTree"] == CURRENT_LIFETIME_TREE,
            "Composition source inputs are inactive or refer to another endpoint")
    require(value["packageRoots"] == list(PACKAGE_ROOTS), "Four imported package roots differ")
    require(value["nativeDonor"] is not None and value["nativeDonor"]["runID"] == DONOR_RUN
            and value["nativeDonor"]["sourceCommit"] == BASE
            and value["nativeDonor"]["publicationStatus"] ==
                "ACTUAL_PUBLISHED_CATALOG_AND_ASSETS_READBACK",
            "Exact original native publication and asset readback required")
    require(set(value["nativeInputs"]) == set(value["nativeDonor"]["inputSHA256"])
            and len(value["nativeInputs"]) == 16
            and sorted(name for name in value["nativeInputs"]
                       if value["nativeInputs"][name] != value["nativeDonor"]["inputSHA256"][name])
                == sorted(NATIVE_CHANGED_INPUTS),
            "The exact twelve unchanged and four declared changed native inputs are required")
    donor = value["runtimeArtifactDonor"]
    require(donor["runID"] == int(ICU_RUN) and donor["artifact"]["id"] == ICU_ARTIFACT
            and donor["status"] == "ORIGINAL_ARTIFACT_DONOR_ONLY_RELEASE_UNPUBLISHED",
            "The actual original full-ICU artifact must remain separate from release publication")
    refresh = original.module(ROOT / PREPARATION_REUSE_HELPER, "current_host_refresh_policy")
    refresh.host_refresh_policy(value)
    refresh.completed_host_policy(value)
    refresh.inventory_order_policy(value)
    return value


def fixed_sources(original, value, owner, label, prepared_outputs=None, resolved_lock=None):
    prepared_outputs = prepared_outputs or {}
    require(original.digest(ORIGINAL) == ORIGINAL_SHA256, "Original owner/controller source changed")
    for name, expected in value["fixedSources"].items():
        actual = original.record(ROOT / name)
        if name == LOCK and resolved_lock is not None:
            expected = {key: resolved_lock[key] for key in ("bytes", "sha256")}
        require({key: actual[key] for key in ("bytes", "sha256")} == expected,
                "Selected original helper/source changed: " + name)
    require(original.digest(ROOT / original.ENTITY) == value["entitySHA256"],
            "Selected synchronous nonisolated query and reconciliation body changed")
    rows = value["sharedSourceRows"] + value["outsideSourceRows"]
    require(len(rows) == value["sourceCount"] and len({row["path"] for row in rows}) == len(rows),
            "Source row count or uniqueness differs")
    paths = list(PACKAGE_ROOTS) + [row["path"] for row in value["outsideSourceRows"]] + sorted(ROUTE_PATHS)
    raw = owner.run(["git", "ls-tree", "-r", "-z", "HEAD", "--", *paths],
                    label + "-git-source-tree", 30).read_bytes()
    actual_tree = {}
    for entry in raw.split(b"\0"):
        if not entry:
            continue
        declaration, encoded_path = entry.split(b"\t", 1)
        mode, kind, blob = declaration.decode().split()
        path = encoded_path.decode()
        require(kind == "blob" and path not in actual_tree, "Unexpected source tree entry")
        actual_tree[path] = {"gitBlob": blob, "mode": mode}
    expected_tree = {row["path"]: {"gitBlob": row["gitBlob"], "mode": row["mode"]} for row in rows}
    require(not ROUTE_PATHS.intersection(expected_tree), "Current route binds through its own actual Git tree")
    require(set(actual_tree) == set(expected_tree) | ROUTE_PATHS
            and {name: actual_tree[name] for name in expected_tree} == expected_tree,
            "Complete declared composed-source Git inventory differs")
    require(set(prepared_outputs).issubset(set(GENERATED_DOCUMENTS) | set(WIDGET_GENERATED_PATHS)
                                         | {PLATFORM_LOCK}
                                         | {row["path"] for row in original.TRACKED_NATIVE_INPUTS}),
            "An undeclared generated output cannot replace a source predicate")
    whole = {}
    for name, expected in prepared_outputs.items():
        observed = file_identity(ROOT / name, 8 * 1024**2, owner)
        require(all(observed[key] == expected[key] for key in ("bytes", "sha256", "gitBlob", "mode")),
                "Authenticated generated output changed outside its original producer: " + name)
    for name in sorted(ROUTE_PATHS):
        actual = file_identity(ROOT / name, 4 * 1024**2, owner)
        require(actual["gitBlob"] == actual_tree[name]["gitBlob"]
                and actual["mode"] == actual_tree[name]["mode"],
                "Current route bytes differ from its exact candidate Git tree: " + name)
        whole[name] = actual
    for row in rows:
        path = Path(row["path"])
        require(not path.is_absolute() and all(part not in ("", ".", "..") for part in path.parts),
                "Invalid source-relative path")
        actual = file_identity(ROOT / path, 8 * 1024**2, owner)
        if row["path"] in prepared_outputs:
            expected = prepared_outputs[row["path"]]
            require(all(actual[key] == expected[key] for key in ("bytes", "sha256", "gitBlob", "mode")),
                    "Previously authenticated original generated output changed: " + str(path))
        elif row["path"] == LOCK and resolved_lock is not None:
            require(actual["bytes"] == resolved_lock["bytes"] and actual["sha256"] == resolved_lock["sha256"],
                    "Genuine resolved lock changed")
        else:
            require(actual["bytes"] == row["bytes"] and actual["gitBlob"] == row["gitBlob"]
                    and actual["mode"] == row["mode"], "Whole composed source differs: " + str(path))
            if "sha256" in row:
                require(actual["sha256"] == row["sha256"], "Source SHA256 differs: " + str(path))
        whole[row["path"]] = actual
    return original.json_put(original.evidence_root() / (label + "-whole-source.json"),
        {"head": os.environ["GITHUB_SHA"], "sourceBaseCommit": value["sourceBaseCommit"],
         "sourceBaseTree": value["sourceBaseTree"], "shippingCommit": value["shippingCommit"],
         "shippingTree": value["shippingTree"], "rows": whole, "count": len(whole),
         "physicalScope": "Four complete imported roots plus all declared changed shipping/build/test sources.",
         "wholeRepositoryIdentity": "Exact published sourceBase tree and finite route-child delta; unrelated tracked changes forbidden.",
         "generatedOverrides": sorted(prepared_outputs),
         "generatedInputIdentities": prepared_outputs, "resolvedXcodeLock": resolved_lock})


def head_scope(original, value, owner):
    identities = owner.run(['git', 'rev-parse', 'HEAD', 'HEAD^{tree}', 'HEAD^1', 'HEAD^1^{tree}', 'HEAD^1^1', 'HEAD^1^1^{tree}', 'HEAD^1^1^1', 'HEAD^1^1^1^{tree}', 'HEAD^1^1^1^1', 'HEAD^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1', 'HEAD^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^2', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^2^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^{tree}', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1', 'HEAD^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^1^2'],
                           "composition-source-identities", 30).read_text().splitlines()
    require(len(identities) == 40, "The exact custody-order child and all nineteen original ancestor generations are required")
    inventory_head, identities = identities[:2], identities[2:]
    require(inventory_head[0] == os.environ["GITHUB_SHA"]
            and identities[:2] == [REUSED_HOST_SOURCE, REUSED_HOST_TREE],
            "Canonical custody ordering must be the exact direct child of56f")
    reuse_head, identities = identities[:2], identities[2:]
    require(reuse_head[0] == REUSED_HOST_SOURCE
            and identities[:2] == [COMPLETED_HOST_SOURCE, COMPLETED_HOST_TREE],
            "Current Host reuse must be the exact direct child of441")
    refresh_head, identities = identities[:2], identities[2:]
    require(refresh_head[0] == COMPLETED_HOST_SOURCE
            and identities[:2] == [FAILED_HOST_REFRESH, FAILED_HOST_REFRESH_TREE],
            "The actual fresh Host source must be the exact direct child of failed48")
    shared_head, companion_head, identities = identities[:2], identities[2:4], identities[4:]
    require(shared_head[0] == FAILED_HOST_REFRESH
            and companion_head == [FAILED_COMPANION, FAILED_COMPANION_TREE],
            "Actual shared-validator source or exact failed19a predecessor differs")
    current_head, family_parent, identities = identities[:2], identities[2:4], identities[4:]
    require(current_head == [COMPANION_PARENT, COMPANION_PARENT_TREE]
            and family_parent == [FAILED_FIXTURE_FAMILY, FAILED_FIXTURE_FAMILY_TREE]
            and identities[:2] == [FAILED_FIXTURE_STARTUP, FAILED_FIXTURE_STARTUP_TREE]
            and identities[2:4] == [FAILED_CURRENT_ADMISSION, FAILED_CURRENT_ADMISSION_TREE]
            and identities[4:6] == [FAILED_LIFETIME, FAILED_LIFETIME_TREE]
            and identities[6:8] == [FAILED_SDK_ADMISSION, FAILED_SDK_ADMISSION_TREE]
            and identities[8:10] == [FAILED_REGRESSION, FAILED_REGRESSION_TREE]
            and identities[10:12] == [FAILED_PREPARATION, FAILED_PREPARATION_TREE]
            and identities[12:14] == [SCHEMA_ROUTE, SCHEMA_ROUTE_TREE]
            and identities[14:16] == [PREVIOUS_ROUTE, PREVIOUS_ROUTE_TREE]
            and identities[16:18] == [value["sourceBaseCommit"], value["sourceBaseTree"]]
            and identities[18:20] == [CURRENT_LIFETIME, CURRENT_LIFETIME_TREE]
            and identities[20:22] == [PR23, value["pr23Tree"]]
            and identities[22:24] == [value["shippingCommit"], value["shippingTree"]]
            and identities[24:] == [BASE, SDK],
            "Exact aa992/63bc/b77/5fa/e77/956/2ae and every original route/source generation required")
    raw = owner.run(["git", "diff", "--no-renames", "--name-status", identities[16], inventory_head[0]],
                    "composition-exact-delta", 30).read_text().splitlines()
    expected = {row["status"] + "\t" + row["path"] for row in value["changedPaths"]}
    require(len(raw) == len(expected) == len(value["changedPaths"]) and set(raw) == expected
            and {row["path"] for row in value["changedPaths"]} ==
                ROUTE_PATHS | ARCHIVE_CORRECTION_PATHS | SHARED_ASSISTANT_PATHS |
                {WIDGET_SCHEMA, COMPANION_EXPORTER, LIFETIME_FIXTURE, PAIRED_RUNNER},
            "Only the original finite route/schema and explicit preparation continuation are allowed")
    child = owner.run(["git", "diff", "--no-renames", "--name-status", FAILED_LIFETIME, FAILED_CURRENT_ADMISSION],
                      "composition-exact-preparation-child", 30).read_text().splitlines()
    required_child = {"M\t.github/workflows/validate-app-split.yml",
        "M\tScripts/ProductSplit/sdk_mini_composition.py",
        "M\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
        "A\tScripts/Runtime/current_preparation_reuse.py",
        "A\tScripts/Runtime/Tests/test_current_preparation_reuse.py",
        "M\tScripts/ProductSplit/export_cross_app_simulator.py"}
    require(len(child) == 6 and set(child) == required_child
            and {row.split("\t", 1)[1] for row in child} ==
                set(value["preparationEvidenceReuse"]["continuationSourcePaths"]) -
                    {"Scripts/Runtime/Tests/test_system_compiler_admission.py",
                     LIFETIME_REUSE_HELPER, OBSERVED_OWNER, DESCENDANT_MONITOR},
            "The original immediate5fa child must retain its exact4M2A continuation")
    correction = owner.run(["git", "diff", "--no-renames", "--name-status",
                            FAILED_CURRENT_ADMISSION, identities[0]],
                           "composition-exact-system-compiler-child", 30).read_text().splitlines()
    require(len(correction) == 5 and set(correction) == {
                "M\t.github/workflows/validate-app-split.yml",
                "M\tScripts/ProductSplit/sdk_mini_composition.py",
                "M\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
                "M\tScripts/Runtime/current_preparation_reuse.py",
                "A\tScripts/Runtime/Tests/test_system_compiler_admission.py"},
            "The direct b77 child may contain only the exact4M1A compiler-admission correction")
    fixture_child = owner.run(["git", "diff", "--no-renames", "--name-status",
                               FAILED_FIXTURE_FAMILY, current_head[0]],
                              "composition-exact-family-fixture-child", 30).read_text().splitlines()
    require(len(fixture_child) == 5 and set(fixture_child) == {
                "M\t.github/workflows/validate-app-split.yml",
                "M\tScripts/ProductSplit/sdk_mini_composition.py",
                "M\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
                "M\tScripts/Runtime/current_preparation_reuse.py",
                "M\t" + LIFETIME_FIXTURE},
            "The direct aa992 child may contain only the exact five reviewed fixture/control modifications")
    companion_child = owner.run(["git", "diff", "--no-renames", "--name-status",
                                 FAILED_COMPANION, shared_head[0]],
                                "composition-exact-companion-child", 30).read_text().splitlines()
    require(len(companion_child) == 6 and set(companion_child) == {
                "M\t.github/workflows/validate-app-split.yml",
                "M\tScripts/ProductSplit/sdk_mini_composition.py",
                "M\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
                "M\tScripts/Runtime/current_preparation_reuse.py", *{"M\t" + name for name in SHARED_ASSISTANT_PATHS}},
            "Only the exact four-control/two-source direct19a correction is allowed")
    refresh_child = owner.run(["git", "diff", "--no-renames", "--name-status",
                               FAILED_HOST_REFRESH, refresh_head[0]],
                              "composition-exact-host-refresh-child", 30).read_text().splitlines()
    require(len(refresh_child) == 4 and set(refresh_child) == {
        "M\t.github/workflows/validate-app-split.yml",
        "M\tScripts/ProductSplit/sdk_mini_composition.py",
        "M\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
        "M\tScripts/Runtime/current_preparation_reuse.py"},
        "Only the exact four control files may change in the direct48 Host refresh")
    reuse_child = owner.run(["git", "diff", "--no-renames", "--name-status",
                             COMPLETED_HOST_SOURCE, reuse_head[0]],
                            "composition-exact-completed-host-child", 30).read_text().splitlines()
    require(len(reuse_child) == 4 and set(reuse_child) == {
        "M\t.github/workflows/validate-app-split.yml",
        "M\tScripts/ProductSplit/sdk_mini_composition.py",
        "M\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
        "M\tScripts/Runtime/current_preparation_reuse.py"},
        "Only the exact four control files may change in the direct441 Host reuse")
    inventory_child = owner.run(["git", "diff", "--no-renames", "--name-status",
                                 REUSED_HOST_SOURCE, inventory_head[0]],
                                "composition-exact-inventory-order-child", 30).read_text().splitlines()
    require(len(inventory_child) == 4 and set(inventory_child) == {
        "M\t.github/workflows/validate-app-split.yml",
        "M\tScripts/ProductSplit/sdk_mini_composition.py",
        "M\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
        "M\tScripts/Runtime/current_preparation_reuse.py"},
        "Only the exact four control files may change in the direct56f inventory-order correction")
    require(not owner.run(["git", "status", "--porcelain", "--untracked-files=normal"],
                          "composition-initial-status", 30).read_text().strip(),
            "The composition requires a clean fresh checkout")
    previous = {"commit": identities[2], "tree": identities[3], "parent": identities[4],
            "failedLifetimeTree": identities[5],
            "failedSDKAdmissionCommit": identities[6], "failedSDKAdmissionTree": identities[7],
            "failedRegressionCommit": identities[8], "failedRegressionTree": identities[9],
            "failedPreparationCommit": identities[10], "failedPreparationTree": identities[11],
            "schemaRouteCommit": identities[12], "schemaRouteTree": identities[13],
            "previousRouteCommit": identities[14], "previousRouteTree": identities[15],
            "sourceBaseCommit": identities[16], "sourceBaseTree": identities[17],
            "sourceBaseParents": [identities[18], identities[20]],
            "currentLifetimeCommit": identities[18], "currentLifetimeTree": identities[19],
            "pr23Commit": identities[20], "pr23Tree": identities[21],
            "shippingCommit": identities[22], "shippingTree": identities[23],
            "shippingParents": identities[24:]}
    fixture_previous = {**previous, "commit": identities[0], "tree": identities[1],
                        "parent": identities[2], "preparationPredecessor": previous}
    family_previous = {**fixture_previous, "commit": family_parent[0], "tree": family_parent[1],
                       "parent": identities[0], "fixturePredecessor": fixture_previous}
    companion_previous = {**family_previous, "commit": current_head[0], "tree": current_head[1],
                          "parent": family_parent[0], "familyPredecessor": family_previous}
    failed_companion = {**companion_previous, "commit": companion_head[0], "tree": companion_head[1],
                        "parent": current_head[0], "companionPredecessor": companion_previous}
    host_predecessor = {**failed_companion, "commit": shared_head[0], "tree": shared_head[1],
                        "parent": companion_head[0], "sharedAssistantPredecessor": failed_companion}
    completed_host = {**host_predecessor, "commit": refresh_head[0], "tree": refresh_head[1],
                      "parent": shared_head[0], "hostRefreshPredecessor": host_predecessor}
    reused_host = {**completed_host, "commit": reuse_head[0], "tree": reuse_head[1],
                   "parent": refresh_head[0], "completedHostPredecessor": completed_host}
    return {**reused_host, "commit": inventory_head[0], "tree": inventory_head[1],
            "parent": reuse_head[0], "inventoryOrderPredecessor": reused_host}


def current_inputs(original, value, owner, evidence):
    """One original package generation and one exact immutable Runtime artifact."""
    require(shutil.disk_usage(ROOT).free >= original.ADMISSION_BYTES + ICU_ALLOWANCE_BYTES + HOST_REUSE_ALLOWANCE_BYTES,
            "Original admission plus the finite full-ICU transfer allowance is unavailable")
    identity = head_scope(original, value, owner)
    before = fixed_sources(original, value, owner, "composition-inputs-before")
    generated_names = ("Package.swift", "docs/agent-sdk/unified-package-manifest.json")
    generated_before = {}
    for name in generated_names:
        generated_before[name] = file_identity(ROOT / name, 4 * 1024**2, owner)
        copy_original_file(original, owner, ROOT / name,
                           evidence / "retained-package-generation" / name, 4 * 1024**2)
    generation = owner.run(["python3", "Scripts/SDK/generate_manifest.py"],
                           "original-current-nineteen-package-generation", 1200)
    generated_after = {}
    for name in generated_names:
        generated_after[name] = file_identity(ROOT / name, 4 * 1024**2, owner)
        require(all(generated_after[name][key] == generated_before[name][key]
                    for key in ("bytes", "sha256", "gitBlob", "mode")),
                "Original package generator disagrees with the reviewed source: " + name)
    package_proof = original.json_put(evidence / "composition-current-package-generation.json",
        {"status": "ORIGINAL_GENERATOR_EXECUTED_BOTH_SELECTED_OUTPUTS_EQUAL",
         "command": original.record(generation), "before": generated_before,
         "after": generated_after, "sourceCommit": identity["commit"],
         "packageDumpCommands": 19, "originalMaximumConcurrentDumpCommands": 2,
         "testsExecuted": 0})
    private = Path(os.environ["RUNNER_TEMP"]).resolve() / (
        "hanlin-sdk-mini-runtime-input-" + os.environ["GITHUB_RUN_ID"] + "-" +
        os.environ["GITHUB_RUN_ATTEMPT"])
    require(not private.exists() and not private.is_symlink(), "Fresh Runtime input root required")
    private.mkdir(mode=0o700)
    require(private.stat().st_dev == ROOT.stat().st_dev, "Runtime input volume differs")
    donor = value["runtimeArtifactDonor"]
    run_path = owner.run(["gh", "api", f"repos/{original.REPOSITORY}/actions/runs/{ICU_RUN}"],
                         "full-icu-original-run", 60)
    artifact_path = owner.run(["gh", "api", f"repos/{original.REPOSITORY}/actions/artifacts/{ICU_ARTIFACT}"],
                              "full-icu-original-artifact", 60)
    require(run_path.stat().st_size <= 1024**2 and artifact_path.stat().st_size <= 1024**2,
            "Runtime metadata bound exceeded")
    run, artifact = json.loads(run_path.read_text()), json.loads(artifact_path.read_text())
    source = original.module(ROOT / "Scripts/Runtime/runtime_bundle_source.py",
                             "original_composition_runtime_bundle_source")
    source.validate_source(run, [artifact], original.REPOSITORY, donor["artifactName"])
    require(run["id"] == int(ICU_RUN) and run["run_attempt"] == 1
            and run["head_sha"] == donor["sourceCommit"]
            and artifact["id"] == ICU_ARTIFACT and artifact["name"] == donor["artifactName"]
            and artifact["workflow_run"]["id"] == int(ICU_RUN)
            and artifact["workflow_run"]["head_sha"] == donor["sourceCommit"]
            and artifact["size_in_bytes"] == donor["artifact"]["bytes"]
            and artifact["digest"] == "sha256:" + donor["artifact"]["sha256"],
            "Exact full-ICU producer or artifact identity differs")
    outer = private / "runtime-artifact.original.zip"
    owner.run(["gh", "api", f"repos/{original.REPOSITORY}/actions/artifacts/{ICU_ARTIFACT}/zip"],
              "full-icu-original-artifact-zip", 600, binary=outer,
              maximum=donor["artifact"]["bytes"])
    outer_ref = file_identity(outer, 256 * 1024**2, owner)
    require(outer_ref["bytes"] == donor["artifact"]["bytes"]
            and outer_ref["sha256"] == donor["artifact"]["sha256"],
            "Whole original artifact ZIP differs")
    inner = private / donor["archiveName"]
    inventory = []
    with zipfile.ZipFile(outer) as archive:
        members = archive.infolist()
        require(0 < len(members) <= 128 and len({item.filename for item in members}) == len(members)
                and sum(item.file_size for item in members) <= 256 * 1024**2,
                "Bounded original artifact inventory required")
        selected = [item for item in members if item.filename == donor["archiveName"]]
        require(len(selected) == 1, "The exact original Runtime ZIP member is absent or ambiguous")
        for item in members:
            parts = Path(item.filename).parts
            require(not item.filename.startswith("/") and "\\" not in item.filename
                    and all(part not in ("", ".", "..") for part in parts)
                    and not item.flag_bits & 1,
                    "Invalid original artifact member path or encryption")
            if item.is_dir():
                require(item.file_size == 0, "Nonempty artifact directory")
                continue
            maximum = donor["innerRuntimeZIP"]["bytes"] if item == selected[0] else 8 * 1024**2
            require(0 <= item.file_size <= maximum, "Original artifact member size bound")
            whole, count = hashlib.sha256(), 0
            destination = inner.open("xb") if item == selected[0] else None
            try:
                with archive.open(item) as stream:
                    while True:
                        owner.live()
                        block = stream.read(1024**2)
                        if not block:
                            break
                        count += len(block)
                        require(count <= maximum, "Artifact member grew beyond its bound")
                        whole.update(block)
                        if destination is not None:
                            destination.write(block)
                if destination is not None:
                    destination.flush()
                    os.fsync(destination.fileno())
            finally:
                if destination is not None:
                    destination.close()
            require(count == item.file_size, "Incomplete original artifact member")
            inventory.append({"path": item.filename, "bytes": count, "sha256": whole.hexdigest(),
                              "crc32": item.CRC, "externalAttributes": item.external_attr})
        member = selected[0]
        require(member.file_size == donor["innerRuntimeZIP"]["bytes"]
                and member.CRC == int(donor["innerRuntimeZIP"]["crc32"], 16)
                and stat.S_IFMT(member.external_attr >> 16) == stat.S_IFREG,
                "The retained original inner member identity differs")
    require(file_identity(outer, 256 * 1024**2, owner) == outer_ref,
            "Original artifact changed during member reads")
    source.verify_archive(inner, donor["innerRuntimeZIP"]["sha256"])
    inner_ref = file_identity(inner, 256 * 1024**2, owner)
    require(inner_ref["bytes"] == donor["innerRuntimeZIP"]["bytes"],
            "The full Runtime ZIP length differs")
    native_proof = runtime_input_binding(original, value, owner, inner, ROOT)
    after = fixed_sources(original, value, owner, "composition-inputs-after")
    return {"source": identity, "sourceBefore": before, "sourceAfter": after,
            "packageGeneration": package_proof, "privateRoot": str(private),
            "runOriginal": original.record(run_path), "artifactOriginal": original.record(artifact_path),
            "artifactZIP": {"path": str(outer), **outer_ref},
            "runtimeZIP": {"path": str(inner), **inner_ref},
            "outerMemberInventory": inventory, "runtimeInputBinding": native_proof,
            "releasePublication": "ORIGINAL_RUNTIME_DONOR_UNPUBLISHED",
            "runtimeExecution": "NOT_RUN"}


def runtime_input_binding(original, value, owner, archive, source_root):
    """Read authentic original members and preserve their original producer scope."""
    donor = value["runtimeArtifactDonor"]
    lock = json.loads((source_root / "RuntimeDependencies.lock.json").read_text())
    require(lock["runtimeBundle"]["sha256"] == donor["innerRuntimeZIP"]["sha256"]
            and lock["runtimeBundle"]["artifactDependencyHash"] == donor["dependencyHash"]
            and lock["runtimeBundle"]["nativeInputSHA256"] == donor["nativeInputSHA256"]
            and lock["runtimeBundle"]["sourceCommit"] == donor["sourceCommit"]
            and lock["node"]["buildConfiguration"]["internationalization"] == "full-icu",
            "Current lock is not the exact full-ICU donor projection")
    native_identity = original.module(source_root / "Scripts/Runtime/runtime_native_identity.py",
                                       "original_composition_runtime_native_identity")
    require(native_identity.native_identity(source_root) == donor["nativeInputSHA256"],
            "Original native input guard rejects Runtime donor reuse")
    selected = {}
    with zipfile.ZipFile(archive) as packed:
        members = packed.infolist()
        require(len(members) == 4095 and len({item.filename for item in members}) == len(members)
                and sum(item.file_size for item in members) == 410242006,
                "Original complete Runtime ZIP inventory differs")
        table = {item.filename: item for item in members}
        for name, expected in donor["nativeBinaries"].items():
            require(name in table and table[name].file_size == expected["bytes"],
                    "An original full-ICU slice is absent")
            whole, count = hashlib.sha256(), 0
            with packed.open(table[name]) as stream:
                while True:
                    owner.live()
                    block = stream.read(1024**2)
                    if not block:
                        break
                    count += len(block)
                    require(count <= expected["bytes"], "Runtime slice grew")
                    whole.update(block)
            require(count == expected["bytes"] and whole.hexdigest() == expected["sha256"],
                    "Original full-ICU native slice hash differs")
            selected[name] = {"bytes": count, "sha256": whole.hexdigest(), "crc32": table[name].CRC}
        for name in ("RuntimeProvenance.json", "RuntimeManifest.json", "NodeMobile-smoke.json"):
            require(name in table and 0 < table[name].file_size <= 1024**2,
                    "Original Runtime evidence member is absent or unbounded")
            body = packed.read(table[name])
            selected[name] = {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest(),
                              "crc32": table[name].CRC, "value": json.loads(body)}
    provenance = selected["RuntimeProvenance.json"]["value"]
    require(provenance["dependencyHash"] == donor["dependencyHash"]
            and provenance["workflowRunID"] == ICU_RUN and provenance["workflowRunAttempt"] == 1
            and provenance["nodeXCFrameworkSha256"] == lock["node"]["xcframeworkSha256"]
            and provenance["nodeCommit"] == lock["node"]["commit"]
            and provenance["nodeSourceSha256"] == lock["node"]["sourceArchive"]["sha256"]
            and provenance["pythonArchiveSha256"] == lock["python"]["archive"]["sha256"]
            and provenance["nodeSourcePatches"] == lock["node"]["sourcePatches"]
            and provenance["nodeBuildConfiguration"] == lock["node"]["buildConfiguration"],
            "Original runtime producer/provenance differs from the selected source")
    smoke = selected["NodeMobile-smoke.json"]["value"]
    require(smoke["ok"] is True and smoke["intl"] is True and smoke["hebrew"] == "שלום"
            and smoke["descriptorOwnership"] is True and smoke["fdWarningCount"] == 0
            and smoke["wasmEvidence"]["passed"] is True and smoke["wasmEvidence"]["noJIT"] is True,
            "Retained original embedded smoke scope is incomplete")
    return {"nativeInputSHA256": donor["nativeInputSHA256"], "members": selected,
            "originalProducer": donor["sourceCommit"], "originalRun": ICU_RUN,
            "currentHostOrAppAcceptance": "NOT_IMPLIED"}


def prepare_current_runtime(original, native, value, owner, evidence, private, producer, donor, inputs):
    """Consume the original Runtime artifact after explicit unchanged-input Host reuse."""
    runtime = inputs["runtimeZIP"]
    archive = Path(runtime["path"])
    require(archive.parent == Path(inputs["privateRoot"])
            and file_identity(archive, 256 * 1024**2, owner) ==
                {key: runtime[key] for key in ("bytes", "sha256", "gitBlob", "mode", "metadata")},
            "Closed Runtime input changed before original preparation")
    require(runtime["sha256"] == value["runtimeArtifactDonor"]["innerRuntimeZIP"]["sha256"],
            "Wrong Runtime archive selected")
    observed = {}
    paths = ("build/runtime-host/RuntimeHostResources.zip", "build/runtime-host/host-metadata.json",
             "build/runtime-host/runtime-host.sha256", *GENERATED_DOCUMENTS)
    for name in paths:
        observed[name] = file_identity(producer / name, 256 * 1024**2, owner)
    for name in ("host-tests-current.log", "package-lifecycle.log", "miniapp-cli-relocation.log",
                 "host-test-evidence.json"):
        relative = evidence.relative_to(ROOT) / name
        observed[relative.as_posix()] = file_identity(producer / relative, original.LOG_CAP, owner)
    temporary = private / "original-runtime-tmp"
    temporary.mkdir(mode=0o700)
    environment = os.environ.copy()
    environment["GITHUB_WORKSPACE"] = str(producer)
    environment["SPLIT_EVIDENCE"] = str(producer / evidence.relative_to(ROOT))
    environment["TMPDIR"] = str(temporary)
    environment["RUNTIME_CORE_BUNDLE_ARCHIVE"] = str(archive)
    environment.pop("RUNTIME_CORE_ARTIFACT_RUN_ID", None)
    command = owner.run(["bash", "Scripts/Runtime/prepare-runtime-core.sh"],
                        "original-full-icu-runtime-preparation", 1200,
                        cwd=producer, environment=environment)
    require("Reusing authenticated original Host191 execution with current SDK; no current Host tests executed."
            in command.read_text(),
            "Runtime preparation did not take the explicit fail-closed original Host reuse path")
    for name, expected in observed.items():
        after = file_identity(producer / name, 256 * 1024**2, owner)
        require(all(after[key] == expected[key] for key in ("bytes", "sha256", "gitBlob", "mode")),
                "Original runtime preparation changed the genuine current Host proof/source: " + name)
    require(original.digest(producer / "AI_HLY/RuntimeHostResources.zip") ==
            observed["build/runtime-host/RuntimeHostResources.zip"]["sha256"],
            "Original core preparation did not install the genuinely tested current Host")
    host_verify = owner.run(["python3", HOST_REUSE_HELPER,
                             "verify", "build/runtime-host/host-metadata.json"],
                            "current-host191-after-original-core", 120, cwd=producer,
                            environment=environment)
    require(file_identity(archive, 256 * 1024**2, owner) ==
            {key: runtime[key] for key in ("bytes", "sha256", "gitBlob", "mode", "metadata")},
            "Original Runtime archive changed during preparation")
    expected_manifest = value["fixedSources"][RUNTIME_MANIFEST]
    manifest = file_identity(producer / RUNTIME_MANIFEST, 1024**2, owner)
    require(all(manifest[key] == expected_manifest[key] for key in ("bytes", "sha256")),
            "Original Runtime manifest generator disagrees with the reviewed consumer manifest")
    node_libraries = native.framework_libraries(
        producer / "Vendor/NodeMobile/NodeMobile.xcframework", "NodeMobile")
    expected_binaries = value["runtimeArtifactDonor"]["nativeBinaries"]
    require(len(node_libraries) == 2
            and {row["binary"]: row["binarySHA256"] for row in node_libraries} ==
                {name.removeprefix("NodeMobile.xcframework/"): row["sha256"]
                 for name, row in expected_binaries.items()}
            and all(row["architectures"] == ["arm64"] and row["platform"] == "ios"
                    for row in node_libraries),
            "Prepared full-ICU Node is not the two authentic original native slices")
    for item in donor["artifacts"]:
        if item["target"] != "NodeMobile":
            require(native.framework_libraries(producer / item["installPath"], item["target"]) ==
                    item["libraries"], "Original core preparation changed a retained native library")
    require(not list(temporary.iterdir()), "Original runtime temporary cleanup is incomplete")
    return original.json_put(evidence / "composition-current-runtime-artifact-preparation.json",
        {"status": "ORIGINAL_ARTIFACT_PREPARATION_AND_CURRENT_HOST_REUSE_VERIFIED",
         "command": original.record(command), "currentHostVerification": original.record(host_verify),
         "originalRuntimeArchive": runtime, "nodeLibraries": node_libraries,
         "consumerManifest": manifest, "preservedCurrentHostAndDocuments": observed,
         "nativeCompilerOrNativeTestReplay": False, "releaseFallbackUsed": False,
         "originalRuntimeDonorReleasePublished": False,
         "currentNativeCatalog": "PENDING_ORIGINAL_FULL_EXPORT_PUBLICATION_AND_READBACK"})


def donor_assets(original, value, owner, evidence, private):
    donor = value["nativeDonor"]
    raw = donor["catalogText"].encode()
    require(0 < len(raw) == donor["catalogBytes"] <= MAX_CATALOG_BYTES
            and hashlib.sha256(raw).hexdigest() == donor["catalogSHA256"],
            "Whole original donor catalog differs")
    catalog_path = evidence / "donor-native-catalog.published.original.json"
    original.put(catalog_path, raw)
    native = original.module(ROOT / "Scripts/SDK/native_artifacts.py", "original_composition_native")
    catalog = native.load_catalog(catalog_path)
    require(catalog["state"] == "published" and catalog["sourceCommit"] == BASE
            and catalog["scope"] == "full" and not catalog["missingTargets"]
            and len(catalog["artifacts"]) == 15 and len(catalog["supportArtifacts"]) == 5
            and len(catalog["inputSHA256"]) == 16,
            "Only the complete actual corrected native publication is admissible")
    require(catalog["inputSHA256"] == donor["inputSHA256"], "Original donor input table differs")
    for name, expected in value["nativeInputs"].items():
        require(original.digest(ROOT / name) == expected, "Current native preparation input differs: " + name)
    records = [item for item in catalog["artifacts"] if item["target"] != "NodeMobile"] + [
        item for item in catalog["supportArtifacts"] if item["target"] != "HanlinNodeHostSupport"]
    require(len(records) == 18 and 0 < sum(item["bytes"] for item in records) <= MAX_ASSET_BYTES,
            "Only the exact 18 donor archives may enter prepared-input staging")
    release_path = private / "donor-release.original.json"
    owner.run(["gh", "api", f"repos/{original.REPOSITORY}/releases/tags/{catalog['releaseTag']}"],
              "donor-release", 60, binary=release_path, maximum=1024**2)
    release = json.loads(release_path.read_text())
    require(release["id"] == donor["releaseID"] and release["tag_name"] == catalog["releaseTag"]
            and release["target_commitish"] == BASE and release["draft"] is False,
            "Actual immutable donor release identity differs")
    by_name = {item["name"]: item for item in release["assets"]}
    require(len(by_name) == len(release["assets"]) == 21, "Exact donor release asset set required")
    catalog_asset = by_name.get("native-artifacts.json")
    require(catalog_asset and catalog_asset["id"] == donor["catalogAssetID"]
            and catalog_asset["size"] == donor["catalogBytes"]
            and catalog_asset.get("digest") == "sha256:" + donor["catalogSHA256"],
            "Published catalog asset identity differs")
    assets = private / "donor-native-assets"
    assets.mkdir(mode=0o700)
    downloads = []
    for index, item in enumerate(records):
        asset = by_name.get(item["archive"])
        require(asset and asset["size"] == item["bytes"]
                and asset.get("digest") == "sha256:" + item["checksum"]
                and Path(item["archive"]).name == item["archive"],
                "Published donor asset metadata differs")
        target = assets / item["archive"]
        owner.run(["gh", "api", "-H", "Accept: application/octet-stream",
                   f"repos/{original.REPOSITORY}/releases/assets/{asset['id']}"],
                  f"donor-asset-{index:02d}", 300, binary=target, maximum=item["bytes"])
        actual = original.record(target)
        require(actual["bytes"] == item["bytes"] and actual["sha256"] == item["checksum"],
                "Whole published donor asset differs")
        downloads.append({"target": item["target"], "assetID": asset["id"], "original": actual})
    # This is a selected verification call, not a fabricated full catalog.
    # The original complete catalog was validated above and is preserved unchanged.
    native.verify({"artifacts": [item for item in catalog["artifacts"] if item["target"] != "NodeMobile"],
                   "supportArtifacts": [item for item in catalog["supportArtifacts"]
                                        if item["target"] != "HanlinNodeHostSupport"]}, assets)
    proof = original.json_put(evidence / "donor-native-18-readback.json",
                              {"scope": "18 authenticated PREPARED donors; final artifact-specific reuse is verified after original regeneration",
                               "catalogOriginal": original.record(catalog_path),
                               "releaseOriginal": original.record(release_path), "rows": downloads,
                               "oldNodeHostDownloadedOrInstalled": False,
                               "oldNodeMobileDownloadedOrInstalled": False})
    return native, catalog_path, catalog, assets, proof


def preserve_generated_support(original, owner, evidence, catalog, *, root=ROOT):
    rows = []
    for item in catalog["supportArtifacts"]:
        if item["target"] == "HanlinNodeHostSupport":
            continue
        for name in item["installPaths"]:
            path = root / name
            if path.exists() or path.is_symlink():
                require(name in original.COLLISIONS and path.resolve().is_relative_to(root)
                        and not path.is_symlink() and path.is_file(),
                        "Unexpected unmanaged support collision: " + name)
                identity = path.stat()
                require(identity.st_uid == os.geteuid() and identity.st_nlink == 1,
                        "Generated support ownership differs")
                before = original.record(path)
                destination = evidence / "retained-generated-support" / (
                    hashlib.sha256(name.encode()).hexdigest() + ".original")
                destination.parent.mkdir(parents=True, exist_ok=True)
                require(not destination.exists() and not destination.is_symlink(),
                        "Generated-support preservation already exists")
                owner.live()
                path.rename(destination)
                require(original.digest(destination) == before["sha256"]
                        and destination.stat().st_size == before["bytes"],
                        "Generated support preservation differs")
                rows.append({"original": before, "retained": original.record(destination),
                             "metadataBefore": metadata(identity), "metadataAfter": metadata(destination.stat())})
    return original.json_put(evidence / "composition-generated-support-preservation.json", rows)


def scoped_original(original, producer):
    path = producer / "Scripts/ProductSplit/query_isolation_route.py"
    require(original.digest(path) == ORIGINAL_SHA256, "Private original controller differs")
    return original.module(path, "original_private_composition_query")


class ProducerOwner:
    """Delegate every child and lifetime decision to the unchanged original owner."""
    def __init__(self, owner, producer):
        self.owner, self.producer = owner, producer

    def live(self):
        self.owner.live()

    def run(self, argv, label, seconds, **kwargs):
        require(kwargs.get("cwd") in (None, self.producer), "Private producer child escapes its source root")
        kwargs["cwd"] = self.producer
        return self.owner.run(argv, "private-" + label, seconds, **kwargs)


def copy_original_file(original, owner, source, destination, maximum, *, replacement=None):
    """Copy observed bytes; replace only a specifically authenticated original leaf."""
    source, destination = Path(source), Path(destination)
    before = file_identity(source, maximum, owner)
    require(not destination.is_symlink(), "Output alias is forbidden")
    if replacement is None:
        require(not destination.exists(), "Fresh original-output destination required")
    else:
        require(file_identity(destination, maximum, owner) == replacement,
                "The exact original output preimage changed")
    require(source.absolute().resolve() == source.absolute()
            and destination.absolute().resolve(strict=False) == destination.absolute(),
            "Original-output copy path contains an alias")
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_name(destination.name + ".composition-copy")
    descriptor = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        source_descriptor = os.open(source, os.O_RDONLY | os.O_NOFOLLOW)
        try:
            require(metadata(os.fstat(source_descriptor)) == before["metadata"],
                    "Original output identity changed before copy")
            while True:
                owner.live()
                block = os.read(source_descriptor, 1024 * 1024)
                if not block:
                    break
                view = memoryview(block)
                while view:
                    written = os.write(descriptor, view)
                    require(written > 0, "Original-output copy made no progress")
                    view = view[written:]
            require(metadata(os.fstat(source_descriptor)) == before["metadata"],
                    "Original output changed during descriptor copy")
        finally:
            os.close(source_descriptor)
        os.fchmod(descriptor, stat.S_IMODE(before["metadata"]["mode"]))
        os.fsync(descriptor)
    finally:
        os.close(descriptor)
    require(file_identity(source, maximum, owner) == before, "Original output changed during its copy")
    copied = file_identity(temporary, maximum, owner)
    require(all(copied[key] == before[key] for key in ("bytes", "sha256", "gitBlob", "mode")),
            "Original output whole-byte or mode copy differs")
    if replacement is None:
        require(not destination.exists() and not destination.is_symlink(),
                "Fresh original-output destination appeared")
    else:
        require(file_identity(destination, maximum, owner) == replacement,
                "Original destination changed before replacement")
    os.rename(temporary, destination)
    after = file_identity(destination, maximum, owner)
    require(all(after[key] == before[key] for key in ("bytes", "sha256", "gitBlob", "mode")),
            "Installed original-output copy differs")
    return {"source": str(source), "sourceIdentity": before,
            "destination": str(destination), "destinationIdentity": after}


def prepare_donor_assets(original, native, owner, producer, producer_evidence, catalog, assets, private):
    """Materialize PREPARED inputs only; the original installer is not called."""
    scoped = scoped_original(original, producer)
    view = ProducerOwner(owner, producer)
    tracked = scoped.TrackedNativeInputs(view, producer_evidence, catalog, assets, native)
    for root in tracked.roots:
        tracked.preserve(root)
    generated = preserve_generated_support(scoped, owner, producer_evidence, catalog, root=producer)
    rows = []
    for index, item in enumerate([item for item in catalog["artifacts"] if item["target"] != "NodeMobile"] + [
            row for row in catalog["supportArtifacts"] if row["target"] != "HanlinNodeHostSupport"]):
        owner.live()
        archive = assets / item["archive"]
        identity = original.record(archive)
        require(identity["bytes"] == item["bytes"] and identity["sha256"] == item["checksum"],
                "Prepared donor archive changed")
        extracted = private / ("prepared-extract-" + str(index))
        extracted.mkdir(mode=0o700)
        native.extract_verified(archive, item["checksum"], extracted, item["root"])
        installed = []
        paths = [item["installPath"]] if item["kind"] == "xcframework" else item["installPaths"]
        for name in paths:
            destination = producer / name
            native.inside(producer, destination)
            require(not destination.exists() and not destination.is_symlink(),
                    "Prepared donor destination is not fresh: " + name)
            source = extracted / item["root"]
            if item["kind"] == "host-support":
                source /= name
            native.inside(extracted, source)
            require(source.exists() and not source.is_symlink(), "Prepared archive root is invalid")
            destination.parent.mkdir(parents=True, exist_ok=True)
            require(source.stat().st_dev == destination.parent.stat().st_dev,
                    "Prepared asset transfer must remain on its owned volume")
            source.rename(destination)
            installed.append(name)
        require(original.record(archive) == identity, "Prepared donor archive changed during extraction")
        if item["kind"] == "xcframework":
            require(native.framework_libraries(producer / item["installPath"], item["target"]) == item["libraries"],
                    "Prepared donor native library differs")
        rows.append({"target": item["target"], "archive": identity, "preparedPaths": installed})
    require(len(rows) == 18 and not (producer / ".hanlin-sdk/native-artifacts-installed.json").exists(),
            "Prepared extraction must not claim an installed catalog")
    preserved = {}
    for root, value in tracked.retained.items():
        now = tracked.snapshot(value["path"], root)
        tracked.unchanged(value["snapshot"], now)
        preserved[root] = {"original": value["proof"], "after": now}
    proof = original.json_put(producer_evidence / "composition-prepared-donor.json",
        {"state": "PREPARED_ONLY", "catalog": catalog["releaseTag"], "rows": rows,
         "originalTrackedInputs": preserved, "generatedInputPreservation": generated,
         "installedReceiptCreated": False, "currentNativeOrHostAcceptance": False})
    return tracked, proof


def fresh_current_host(original, native, owner, evidence, producer, producer_evidence):
    environment = os.environ.copy()
    environment["GITHUB_WORKSPACE"] = str(producer)
    environment["SPLIT_EVIDENCE"] = str(producer_evidence)
    host_log = owner.run(["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"],
                         "current-original-host191", 3600, cwd=producer, environment=environment)
    copies = []
    for name in sorted(native.PREPARED_SDK_DOCUMENTS):
        destination = ROOT / name
        previous = file_identity(destination, 8 * 1024**2, owner)
        held = evidence / "retained-generated-documents" / name
        copy_original_file(original, owner, destination, held, 8 * 1024**2)
        copies.append(copy_original_file(original, owner, producer / name, destination,
                                        8 * 1024**2, replacement=previous))
    require(producer_evidence.relative_to(producer) == evidence.relative_to(ROOT),
            "Original Host proof repository-relative paths must remain exact")
    for name in ("host-tests-current.log", "package-lifecycle.log", "miniapp-cli-relocation.log",
                 "host-test-evidence.json"):
        copies.append(copy_original_file(original, owner, producer_evidence / name, evidence / name,
                                        original.LOG_CAP))
    for name in ("RuntimeHostResources.zip", "host-metadata.json", "runtime-host.sha256"):
        copies.append(copy_original_file(original, owner, producer / "build/runtime-host" / name,
                                        ROOT / "build/runtime-host" / name, 256 * 1024**2))
    copies.append(copy_original_file(original, owner, producer / "build/runtime-host/RuntimeHostResources.zip",
                                    producer / "AI_HLY/RuntimeHostResources.zip", 256 * 1024**2))
    os.link(host_log, evidence / "native-dependencies.log")
    verification = owner.run(["python3", "Scripts/Runtime/host_test_proof_sdk_mini.py",
                              "verify-metadata", "build/runtime-host/host-metadata.json"],
                             "current-host191-copy-verification", 120)
    current = json.loads((ROOT / "build/runtime-host/host-metadata.json").read_text())
    tests = json.loads((evidence / "host-test-evidence.json").read_text())
    require(current["hostTests"] == "EXECUTED_PASS" and current["jitlessArchiveSmoke"] == "passed"
            and tests["status"] == "EXECUTED_PASS" and tests["cohort"] == "sdk-mini-191-v1"
            and tests["executedCurrentHostTests"] is True
            and tests["currentSourceBinding"]["sourceCommit"] == os.environ["GITHUB_SHA"]
            and tests["results"]["host"]["counts"]["tests"] == 191
            and tests["results"]["lifecycle"]["counts"]["tests"] == 7
            and tests["results"]["relocatedCLI"]["counts"]["tests"] == 1,
            "Genuine fresh Host191, lifecycle7, relocatedCLI1 and packed Jitless proof required")
    return original.json_put(evidence / "composition-current-host-copies.json",
        {"status": "CURRENT_ORIGINAL_EXECUTION_AND_WHOLE_COPIES",
         "sourceCommit": os.environ["GITHUB_SHA"], "originalChild": original.record(host_log),
         "verification": original.record(verification), "copies": copies,
         "evidenceBodiesRewritten": False, "historicalHostProofReused": False})
def reuse_packaging_regressions(original, owner, evidence, producer, value):
    """Retain three actual method passes within a literal failed command."""
    proof = value["archiveRegressionReuse"]
    origin = proof["origin"]
    require(origin["sourceCommit"] == FAILED_REGRESSION
            and origin["sourceTree"] == FAILED_REGRESSION_TREE
            and origin["runID"] == "46302672551" and origin["jobID"] == 141470898712
            and origin["artifactID"] == 15326503308 and origin["runAttempt"] == 1
            and proof["originalOverallStatus"] == "FAIL",
            "Only the exact original failed regression run may supply method evidence")
    expected_sources = {
        "Scripts/SDK/native_artifacts.py":
            (51056, "7077bb4a58244fd9655af78a91b10faf889521a4a30c1584734a7d8c1c809065"),
        "Scripts/SDK/tests/test_native_artifacts.py":
            (21654, "1f328cfcc0f41229f116b119b43a491a53a6a23a7d8812f26ba21caf772dd26a"),
    }
    require(set(proof["sourceRows"]) == set(expected_sources),
            "Complete original packaging module and test file are required")
    current_sources = {}
    for name, (size, sha) in expected_sources.items():
        pin = proof["sourceRows"][name]
        require((pin["bytes"], pin["sha256"]) == (size, sha),
                "Original physical packaging source pin changed")
        observations = [file_identity(root / name, 1024**2, owner) for root in (ROOT, producer)]
        require(all(all(row[key] == pin[key] for key in ("bytes", "sha256", "gitBlob", "mode"))
                    for row in observations),
                "Packaging source differs from its original executed version: " + name)
        current_sources[name] = observations
    owner.live()
    with open("/System/Library/CoreServices/SystemVersion.plist", "rb") as stream:
        raw_system = stream.read(65537)
    require(len(raw_system) <= 65536, "Bounded original macOS identity required")
    system = plistlib.loads(raw_system)
    runtime = {"implementation": sys.implementation.name, "python": list(sys.version_info[:3]),
               "platform": sys.platform, "machine": platform.machine(),
               "macOS": system["ProductVersion"], "macOSBuild": system["ProductBuildVersion"]}
    expected_runtime = {"implementation": "cpython", "python": [3, 12, 10],
                        "platform": "darwin", "machine": "arm64",
                        "macOS": "27.0.1", "macOSBuild": "26A434"}
    require(runtime == proof["runtime"] == expected_runtime
            and Path(shutil.which("python3") or "").resolve() == Path(sys.executable).resolve(),
            "Actual Python/macOS runtime differs from the original packaging method execution")
    original_bodies = {}
    for role, size, sha in (
            ("log", 1275, "8ceadb14138d6459104ffbf4db99138dbfb9119ae8cb626f5f9c7c50b1c638e7"),
            ("command", 1383, "79095ba2d1b703821cf74aab9955a85d061ba8c5631ea0701c6f74e26bcb3d28")):
        row = proof["originals"][role]
        data = row["content"].encode("utf-8")
        require(len(data) == row["bytes"] == size
                and hashlib.sha256(data).hexdigest() == row["sha256"] == sha,
                "Whole original packaging " + role + " changed")
        original_bodies[role] = data
    command = json.loads(original_bodies["command"])
    methods = [
        "test_extract_reexport_preserves_every_unix_member_and_archive_digest",
        "test_extract_restores_directory_modes_independently_of_umask",
        "test_directory_mode_restoration_failure_is_refused",
    ]
    prefix = "Scripts.SDK.tests.test_native_artifacts.NativeArtifactsTests."
    require(command["argv"] == ["python3", "-B", "-m", "unittest", "-v"]
                + [prefix + name for name in methods]
                + ["Scripts.Runtime.tests.test_host191_verified_reuse.HostReuseTests"]
            and command["exitCode"] == 1 and command["closed"] is True
            and command["pid"] == command["pgid"] == 7046 and command["signals"] == []
            and command["original"]["bytes"] == 1275
            and command["original"]["sha256"] == proof["originals"]["log"]["sha256"],
            "Original failed command, selectors and positive closure must remain literal")
    lines = original_bodies["log"].decode("utf-8").splitlines()
    expected_lines = [name + " (" + prefix + name + ") ... ok" for name in methods]
    require(lines[:3] == expected_lines
            and [line for line in lines if line.endswith(" ... ok")] == expected_lines
            and lines.count("tests (unittest.loader._FailedTest.tests) ... ERROR") == 1
            and lines.count("ModuleNotFoundError: No module named 'Scripts.Runtime.tests'") == 1
            and lines.count("Ran 4 tests in 0.032s") == 1
            and lines.count("FAILED (errors=1)") == 1,
            "Exactly three original method passes and the original import failure are required")
    origin_root = evidence / "packaging-regression-origin-46302672551"
    origin_root.mkdir(mode=0o700)
    held = {}
    for role, data in original_bodies.items():
        destination = origin_root / ("original." + ("log" if role == "log" else "command.json"))
        original.put(destination, data)
        held[role] = original.record(destination)
        require(held[role]["bytes"] == len(data)
                and held[role]["sha256"] == hashlib.sha256(data).hexdigest(),
                "Original method evidence whole readback failed")
    return original.json_put(evidence / "composition-packaging-three-method-reuse.json",
        {"status": "REUSED_ORIGINAL_THREE_METHOD_PASS", "origin": origin,
         "methods": methods, "currentSources": current_sources, "currentRuntime": runtime,
         "originals": held, "originalCommandExitCode": 1, "originalOverallStatus": "FAIL",
         "executedCurrentPackagingTests": False, "fixtureNativeAcceptance": False,
         "originalArtifactAndWholeBundle": proof["custody"],
         "scope": "Three original packaging methods only; six original guard methods have a separate reuse join."})


def reuse_host_guard_regressions(original, owner, evidence, producer, value, packaging_reference):
    """Reuse only six actual method passes whose exercised source closure is unchanged."""
    import ast
    proof = value["hostGuardRegressionReuse"]
    origin = proof["origin"]
    require(origin["sourceCommit"] == FAILED_SDK_ADMISSION
            and origin["sourceTree"] == FAILED_SDK_ADMISSION_TREE
            and origin["runID"] == "46306224541" and origin["runAttempt"] == 1
            and origin["jobID"] == 141482085159 and origin["artifactID"] == 15327946464
            and proof["originalOverallStatus"] == "FAIL",
            "Exact failed e77 run is required for its six actual method passes")
    expected_sources = {
        "Scripts/Runtime/Tests/test_host191_verified_reuse.py": {
            "bytes": 6808,
            "sha256": "5019582729a5ff18a4ed74ae3ab731e4cb028029e95b000caae7f44e82801752",
            "gitBlob": "d864321c0d1d4a48b1212f8c18bb19e01f586862",
            "mode": "100644"
        },
        "Scripts/Runtime/host_test_proof_sdk_mini.py": {
            "bytes": 29896,
            "sha256": "3f268aab18d79c80fbe14dc7f6c3251700bffeb7d4abe32a1fc8c0d4f28c7593",
            "gitBlob": "f6bccf1acb599ed17990ae86e2916d0e082758dd",
            "mode": "100644"
        },
        "Scripts/Runtime/runtime_host_archive.py": {
            "bytes": 11341,
            "sha256": "c446a8bcd0bebb30193eab35e6588662d9c989c4e656be020259a94428c0c8c6",
            "gitBlob": "22e41aecb0e080c6c47af756f33a35b59929d531",
            "mode": "100644"
        }
    }
    require(proof["sourceRows"] == expected_sources,
            "Six-method original whole source identities changed")
    current_sources = {}
    for name, pin in expected_sources.items():
        observations = [file_identity(root / name, 1024**2, owner) for root in (ROOT, producer)]
        require(all(all(row[key] == pin[key] for key in ("bytes", "sha256", "gitBlob", "mode"))
                    for row in observations), "Tested whole source changed: " + name)
        current_sources[name] = observations
    expected_declarations = {
        "require": {
            "bytes": 80,
            "sha256": "c40d3ac8196e4ffcd6b0aab606bca6595c6543ec0f53f3274de08d4dd26b8445"
        },
        "same_sdk_inputs": {
            "bytes": 840,
            "sha256": "0e5edc2a8a2563547b80a9afb5f6d277f92108c13e0f66574a645f27a249d24b"
        },
        "current_admission": {
            "bytes": 1919,
            "sha256": "065551f4e43f2b0f50fdf721509eb0fa7ec15ed652b9aa410605686abb389d86"
        }
    }
    expected_prefix = {"bytes":5198,"sha256":"f9a300825d5a9827f9e59744b375358e3090c082bdc6d5a936e3675df6daa644"}
    require(proof["testedDeclarations"] == expected_declarations
            and proof["modulePrefix"] == expected_prefix,
            "Original six-method exercised closure pins changed")
    closure = []
    for root in (ROOT, producer):
        path = root / HOST_REUSE_HELPER
        pin = file_identity(path, 1024**2, owner)
        require({key: pin[key] for key in ("bytes", "sha256")} == value["fixedSources"][HOST_REUSE_HELPER],
                "Current reviewed reuse helper differs")
        source = path.read_text()
        require(file_identity(path, 1024**2, owner) == pin,
                "Reuse source changed during declaration authentication")
        nodes = [node for node in ast.parse(source).body if isinstance(node, ast.FunctionDef)]
        selected = {}
        for name in expected_declarations:
            matches = [node for node in nodes if node.name == name]
            require(len(matches) == 1, "Ambiguous tested declaration: " + name)
            body = ast.get_source_segment(source, matches[0]).encode("utf-8")
            selected[name] = {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()}
        first_function = min(node.lineno for node in nodes)
        module_prefix = "".join(source.splitlines(keepends=True)[:first_function - 1]).encode("utf-8")
        observed_prefix = {"bytes": len(module_prefix), "sha256": hashlib.sha256(module_prefix).hexdigest()}
        require(selected == expected_declarations and observed_prefix == expected_prefix,
                "A six-method tested declaration or imported module/global input changed")
        closure.append({"source": pin, "testedDeclarations": selected, "modulePrefix": observed_prefix})
    packaging_path = evidence / "composition-packaging-three-method-reuse.json"
    require(original.record(packaging_path) == packaging_reference,
            "Current real Python/macOS observation changed")
    packaging = json.loads(packaging_path.read_text())
    expected_runtime = {"implementation": "cpython", "python": [3, 12, 10],
                        "platform": "darwin", "machine": "arm64",
                        "macOS": "27.0.1", "macOSBuild": "26A434"}
    require(packaging["status"] == "REUSED_ORIGINAL_THREE_METHOD_PASS"
            and packaging["currentRuntime"] == proof["runtime"] == expected_runtime,
            "Six-method actual runtime must join the current original runtime check")
    bodies = {}
    for role, size, sha in (
            ("log", 1300, "ab2ae87a966332161c268b62a69fcaa1da248e3ee6e8b1895cc8dfcf1bc69766"),
            ("command", 820, "3732607a119c6c81fb65ebaea63d8268d0d9baa603e3caa4b9c5e076346c8f44")):
        row = proof["originals"][role]
        data = row["content"].encode("utf-8")
        require(len(data) == row["bytes"] == size
                and hashlib.sha256(data).hexdigest() == row["sha256"] == sha,
                "Whole original six-method " + role + " changed")
        bodies[role] = data
    command = json.loads(bodies["command"])
    methods = [
        "test_actual_runtime_drift_refuses_reuse",
        "test_changed_sdk_dependency_fingerprint_has_no_fresh_test_fallback",
        "test_original_archive_policy_refusal_cannot_be_reported_as_reuse",
        "test_original_documentation_policy_allows_only_named_provenance_change",
        "test_original_sdk_policy_rejects_changed_javascript_even_with_new_fingerprint",
        "test_source_drift_refuses_reuse_before_archive_validation",
    ]
    selector = "Scripts.Runtime.Tests.test_host191_verified_reuse.HostReuseTests"
    require(command["argv"] == ["python3", "-B", "-m", "unittest", "-v", selector]
            and command["exitCode"] == 0 and command["closed"] is True
            and command["pid"] == command["pgid"] == 7018 and command["signals"] == []
            and command["timeoutSeconds"] == 120
            and command["cwd"] == "/Users/runner/work/_temp/hanlin-sdk-mini-composition-46306224541-1/current-producer"
            and command["original"]["bytes"] == 1300
            and command["original"]["sha256"] == proof["originals"]["log"]["sha256"],
            "Original six-method command and positive closure differ")
    lines = bodies["log"].decode("utf-8").splitlines()
    expected_lines = [name + " (" + selector + "." + name + ") ... ok" for name in methods]
    require(lines[:6] == expected_lines
            and [line for line in lines if line.endswith(" ... ok")] == expected_lines
            and lines.count("Ran 6 tests in 0.018s") == 1 and lines.count("OK") == 1
            and not any(token in bodies["log"].decode("utf-8") for token in ("skipped", "ERROR", "FAILED")),
            "Exactly six actual original methods must have passed without skip")
    origin_root = evidence / "host-guard-regression-origin-46306224541"
    origin_root.mkdir(mode=0o700)
    held = {}
    for role, data in bodies.items():
        destination = origin_root / ("original." + ("log" if role == "log" else "command.json"))
        original.put(destination, data)
        held[role] = original.record(destination)
        require(held[role]["bytes"] == len(data)
                and held[role]["sha256"] == hashlib.sha256(data).hexdigest(),
                "Six-method whole original evidence readback failed")
    return original.json_put(evidence / "composition-host-guard-six-method-reuse.json",
        {"status": "REUSED_ORIGINAL_SIX_METHOD_PASS", "origin": origin, "methods": methods,
         "currentSources": current_sources, "currentTestedClosure": closure,
         "currentRuntime": expected_runtime, "currentRuntimeObservation": packaging_reference,
         "originals": held, "originalCommandExitCode": 0, "originalOverallStatus": "FAIL",
         "executedCurrentGuardTests": False, "hostAcceptance": False,
         "originalCustody": proof["custody"],
         "scope": "Six unchanged original refusal methods only; the new installation-relocation method executes separately."})


def copy_sdk_comparison_originals(original, owner, producer_evidence, evidence):
    """Copy only the three raw SDK comparison originals, including on refusal."""
    source = producer_evidence / "host191-sdk-comparison"
    if not source.exists() and not source.is_symlink():
        return {"status": "NOT_OBSERVED", "copies": [], "admission": False}
    require(source.is_dir() and not source.is_symlink()
            and source.resolve() == source.absolute(),
            "SDK comparison original directory contains an alias")
    limits = {"original.miniapp-sdk.original.json": 5272483,
              "current.miniapp-sdk.original.json": 16 * 1024**2,
              "observation.json": 64 * 1024}
    present = {path.name for path in source.iterdir()}
    require(present.issubset(limits), "Unexpected raw SDK comparison evidence role")
    copies = []
    for name, maximum in limits.items():
        if name in present:
            copies.append(copy_original_file(original, owner, source / name,
                evidence / "host191-sdk-comparison" / name, maximum))
    complete = present == set(limits)
    if "observation.json" in present:
        require(complete, "SDK comparison observation cannot omit a raw object")
        observation = json.loads((evidence / "host191-sdk-comparison/observation.json").read_text())
        require(observation["status"] == "RAW_INPUTS_RETAINED_NOT_ADMITTED"
                and observation["currentRunID"] == os.environ["GITHUB_RUN_ID"]
                and observation["currentRunAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
                and observation["originalHostRunID"] == HOST_REUSE_RUN
                and observation["historicalEvidenceRewritten"] is False
                and observation["comparisonOnly"] is True
                and set(observation["files"]) == {"original", "current"},
                "Raw SDK observation identity differs")
        for role in ("original", "current"):
            pin = observation["files"][role]
            name = role + ".miniapp-sdk.original.json"
            require(pin["name"] == name, "Raw SDK observation role differs")
            current = file_identity(evidence / "host191-sdk-comparison" / name, limits[name], owner)
            require(all(current[key] == pin[key] for key in ("bytes", "sha256")),
                    "Raw SDK observation does not bind its complete original object")
    return {"status": "COMPLETE_RAW_ORIGINALS" if complete else "PARTIAL_RAW_ORIGINALS",
            "copies": copies, "admission": False}


def reuse_current_host(original, native, owner, evidence, producer, producer_evidence, private, value):
    """One explicit reuse subphase; its original Owner/cap/clock remain visible."""
    started = float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"])
    reuse_owner = original.Owner(evidence, "composition-host-reuse", started)
    reuse_owner.deadline = min(owner.deadline, time.time() + 3600)
    result = {"schemaVersion": 1, "phase": "host-reuse", "status": "RUNNING",
              "startedUnix": started, "commands": reuse_owner.rows, "failure": None,
              "maximumDirectOwnerCalls": 15, "originalPerOwnerCallCap": 80,
              "executedCurrentHostTests": False, "allKnownGroupsClosed": False}
    copies = []
    try:
        environment = os.environ.copy()
        environment["GITHUB_WORKSPACE"] = str(producer)
        environment["SPLIT_EVIDENCE"] = str(producer_evidence)
        temporary = private / "packaging-regression-tmp"
        temporary.mkdir(mode=0o700)
        environment["TMPDIR"] = str(temporary)
        result["packagingRegressionReuse"] = reuse_packaging_regressions(
            original, reuse_owner, evidence, producer, value)
        result["hostGuardRegressionReuse"] = reuse_host_guard_regressions(
            original, reuse_owner, evidence, producer, value, result["packagingRegressionReuse"])
        regressions = reuse_owner.run(["python3", "-B", "-m", "unittest", "-v",
            "Scripts.Runtime.Tests.test_sdk_installation_relocation.SDKInstallationRelocationTests.test_only_authenticated_installation_prefixes_may_relocate"],
            "installation-relocation-regression", 120, cwd=producer, environment=environment)
        raw = regressions.read_text()
        expected_line = ("test_only_authenticated_installation_prefixes_may_relocate "
            "(Scripts.Runtime.Tests.test_sdk_installation_relocation.SDKInstallationRelocationTests."
            "test_only_authenticated_installation_prefixes_may_relocate) ... ok")
        lines = raw.splitlines()
        require([line for line in lines if line.endswith(" ... ok")] == [expected_line]
                and len(re.findall(r"(?m)^Ran 1 test in [0-9.]+s$", raw)) == 1
                and lines.count("OK") == 1
                and not any(token in raw for token in ("skipped", "FAILED", "ERROR")),
                "Exactly one new installation-relocation method must actually pass without skip")
        require(not list(temporary.iterdir()), "Packaging fixture temporary cleanup incomplete")
        run_path = reuse_owner.run(["gh", "api",
            f"repos/{original.REPOSITORY}/actions/runs/{HOST_REUSE_RUN}"],
            "original-host-run", 60)
        jobs_path = reuse_owner.run(["gh", "api",
            f"repos/{original.REPOSITORY}/actions/runs/{HOST_REUSE_RUN}/jobs?filter=all&per_page=100"],
            "original-host-jobs", 60)
        artifact_path = reuse_owner.run(["gh", "api",
            f"repos/{original.REPOSITORY}/actions/artifacts/{HOST_REUSE_ARTIFACT}"],
            "original-host-artifact", 60)
        require(all(path.stat().st_size <= 1024**2 for path in (run_path, jobs_path, artifact_path)),
                "Original Host metadata bound exceeded")
        run, jobs, artifact = [json.loads(path.read_text()) for path in (run_path, jobs_path, artifact_path)]
        require(run["id"] == int(HOST_REUSE_RUN) and run["run_attempt"] == 1
                and run["head_sha"] == FAILED_PREPARATION
                and run["status"] == "completed" and run["conclusion"] == "failure",
                "The literal failed original run must remain the selected Host origin")
        selected = [row for row in jobs["jobs"] if row["id"] == HOST_REUSE_JOB]
        require(len(jobs["jobs"]) == jobs["total_count"] and len(selected) == 1
                and selected[0]["status"] == "completed" and selected[0]["conclusion"] == "failure"
                and selected[0]["run_id"] == int(HOST_REUSE_RUN)
                and selected[0]["head_sha"] == FAILED_PREPARATION,
                "Exact original failed preparation job is absent or changed")
        require(artifact["id"] == HOST_REUSE_ARTIFACT
                and artifact["name"] == "app-split-" + HOST_REUSE_RUN
                and artifact["expired"] is False
                and artifact["size_in_bytes"] == 77398215
                and artifact["digest"] == "sha256:84d304fcf2eee3edbccba4a4acc44c53521ed05e205b2f3c14c450b79d1e95a5"
                and artifact["workflow_run"]["id"] == int(HOST_REUSE_RUN)
                and artifact["workflow_run"]["head_sha"] == FAILED_PREPARATION,
                "Exact original Host artifact is unavailable; no test fallback")
        archive = private / "host191-original-artifact.zip"
        reuse_owner.run(["gh", "api",
            f"repos/{original.REPOSITORY}/actions/artifacts/{HOST_REUSE_ARTIFACT}/zip"],
            "original-host-artifact-zip", 600, binary=archive, maximum=77398215)
        # Exact original current-source prerequisites only; no Host/lifecycle/CLI test.
        prerequisites = [
            ["node", "Scripts/MiniApps/install-tooling.mjs", "--repository=" + str(producer), "--engine=expo", "--ignore-scripts"],
            ["node", "Scripts/MiniApps/install-tooling.mjs", "--repository=" + str(producer), "--engine=nativescript", "--ignore-scripts"],
            ["node", "Scripts/Expo/prepare-types.mjs"],
            ["node", "Scripts/MiniApps/generate-scriptwidget-types.mjs", "--check"],
            ["node", "Scripts/Audit/audit-miniapp-sdk.mjs", "--write"],
            ["node", "Scripts/Audit/audit-miniapp-sdk.mjs", "--check"],
            ["python3", "Scripts/Audit/audit_miniapp_reachability.py"],
            ["python3", "Scripts/Audit/audit_miniapp_reachability.py", "--check"]]
        for number, argv in enumerate(prerequisites, 1):
            reuse_owner.run(argv, "original-host-prerequisite-" + str(number), 600,
                            cwd=producer, environment=environment)
        staged_sdk = producer / "build/host191-reuse-sdk/MiniAppSDK"
        require(not staged_sdk.exists() and not staged_sdk.is_symlink(),
                "Current SDK must be genuinely staged into a fresh bounded role")
        reuse_owner.run(["node", "Scripts/MiniApps/stage-sdk.mjs",
                         "--repository=" + str(producer), "--output=" + str(staged_sdk)],
                        "original-current-sdk-for-host-reuse", 600, cwd=producer, environment=environment)
        restore_failure = None
        try:
            restored = reuse_owner.run(["python3", HOST_REUSE_HELPER, "restore", str(archive)],
                "admit-original-host191", 600, cwd=producer, environment=environment)
        except BaseException as error:
            restore_failure = error
            raise
        finally:
            try:
                result["rawSDKComparisonOriginals"] = copy_sdk_comparison_originals(
                    original, owner, producer_evidence, evidence)
            except BaseException as error:
                result["rawSDKComparisonCustodyFailure"] = {
                    "type": type(error).__name__, "message": str(error)}
                # A custody failure cannot conceal the primary original refusal.
                if restore_failure is None:
                    raise
        require(result["rawSDKComparisonOriginals"]["status"] == "COMPLETE_RAW_ORIGINALS",
                "Current Host admission requires both whole raw SDK objects in uploaded evidence")
        require(producer_evidence.relative_to(producer) == evidence.relative_to(ROOT),
                "Historical proof relative paths must remain exact")
        helper = original.module(producer / HOST_REUSE_HELPER, "current_explicit_host_reuse")
        for name in sorted(native.PREPARED_SDK_DOCUMENTS):
            destination = ROOT / name
            previous = file_identity(destination, 8 * 1024**2, owner)
            held = evidence / "retained-generated-documents" / name
            copy_original_file(original, owner, destination, held, 8 * 1024**2)
            copies.append(copy_original_file(original, owner, producer / name, destination,
                                             8 * 1024**2, replacement=previous))
        origin_name = "host191-original-" + HOST_REUSE_RUN
        for name, pin in helper.PINS.items():
            copies.append(copy_original_file(original, owner,
                producer_evidence / origin_name / name, evidence / origin_name / name, pin["bytes"]))
        for name in ("host-tests-current.log", "package-lifecycle.log", "miniapp-cli-relocation.log",
                     "host-test-evidence.json", "host191-reuse.json"):
            copies.append(copy_original_file(original, owner, producer_evidence / name,
                                              evidence / name, original.LOG_CAP))
        for name in ("RuntimeHostResources.zip", "host-metadata.json", "runtime-host.sha256"):
            copies.append(copy_original_file(original, owner, producer / "build/runtime-host" / name,
                                              ROOT / "build/runtime-host" / name, 128 * 1024**2))
        copies.append(copy_original_file(original, owner, producer / "build/runtime-host/RuntimeHostResources.zip",
                                          producer / "AI_HLY/RuntimeHostResources.zip", 128 * 1024**2))
        os.link(restored, evidence / "native-dependencies.log")
        verification = owner.run(["python3", HOST_REUSE_HELPER, "verify",
                                  "build/runtime-host/host-metadata.json"],
                                 "current-original-host191-reuse-copy-verification", 600)
        admitted = json.loads(verification.read_text())
        require(admitted["status"] == "REUSED_VERIFIED_PASS"
                and admitted["executedCurrentHostTests"] is False
                and admitted["origin"]["runID"] == HOST_REUSE_RUN
                and admitted["origin"]["sourceCommit"] == FAILED_PREPARATION
                and admitted["currentSourceCommit"] == os.environ["GITHUB_SHA"],
                "Explicit original/current Host reuse join is required")
        require(len(reuse_owner.rows) == 15, "Exact visible Host reuse command count required")
        result.update(status="PASS_EXPLICIT_ORIGINAL_HOST_REUSE",
                      origin=admitted["origin"], originalOverallStatus="FAIL",
                      regressions=original.record(regressions),
                      runOriginal=original.record(run_path), jobsOriginal=original.record(jobs_path),
                      artifactOriginal=original.record(artifact_path),
                      originalArchive=original.record(archive), verification=original.record(verification),
                      copies=copies, historicalEvidenceRewritten=False, automaticTestFallback=False)
    except BaseException as error:
        result["status"] = "FAIL"
        result["failure"] = {"type": type(error).__name__, "message": str(error)}
        raise
    finally:
        result["finishedUnix"] = time.time()
        result["directOwnerCalls"] = len(reuse_owner.rows)
        result["allKnownGroupsClosed"] = all(row["closed"] for row in reuse_owner.rows)
        reference = original.json_put(evidence / "composition-host-reuse.receipt.json", result)
    require(result["allKnownGroupsClosed"], "Host reuse subphase has an unclosed owned group")
    return reference


def foreground(original, owner, evidence):
    owner.run(["python3", "Scripts/ProductSplit/run_portable.py", "--suite", "foreground"],
              "current-original-foreground53", 600)
    report_path = ROOT / "docs/product-split/foreground-results.json"
    report = json.loads(report_path.read_text())
    require(report["status"] == "EXECUTED_PASS" and report["count"] == 53
            and report["commit_base_at_execution"] == os.environ["GITHUB_SHA"],
            "Original current-source foreground53 did not pass")
    for name, digest in report["source_sha256"].items():
        require(original.digest(ROOT / name) == digest, "Foreground source differs after execution")
    origin = Path(report["raw_evidence_manifest"]["path"]).parent.resolve()
    require(origin.is_relative_to((ROOT / "docs/product-split/evidence").resolve()),
            "Original foreground evidence escaped its scope")
    destination = evidence / "foreground"
    destination.mkdir(mode=0o700)
    shutil.copy2(report_path, destination / report_path.name)
    shutil.copytree(origin, destination / "raw-origin")
    return original.record(destination / report_path.name)


def publish_current_native(original, native, value, owner, evidence, private, producer, donor):
    """One original current export and genuine publication; no catalog relabel."""
    before_signatures = original.verify_native_signatures(
        owner, producer, donor, "current-prepared-before-export-signatures")
    assets = private / "current-native-assets"
    require(not assets.exists() and not assets.is_symlink(), "Fresh current export root required")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "export", "--root", str(ROOT),
               "--prepared-root", str(producer), "--output", str(assets)],
              "original-current-complete-native-export", 1200)
    path = assets / "native-artifacts.json"
    raw = path.read_bytes()
    prepared_ref = original.put(evidence / "native-catalog.current.prepared.original.json", raw)
    current = json.loads(raw)
    require(current["state"] == "prepared" and current["sourceCommit"] == os.environ["GITHUB_SHA"]
            and current["scope"] == "full" and not current["missingTargets"]
            and len(current["artifacts"]) == 15 and len(current["supportArtifacts"]) == 5
            and current["inputSHA256"] == value["nativeInputs"]
            and current["releaseTag"] != donor["releaseTag"],
            "Genuine complete current prepared catalog required")
    all_rows = current["artifacts"] + current["supportArtifacts"]
    require(sum(row["bytes"] for row in all_rows) <= MAX_ASSET_BYTES,
            "Current original-export archive allowance exceeded")
    old_by_target = {row["target"]: row for row in donor["artifacts"] + donor["supportArtifacts"]}
    reused = []
    for row in all_rows:
        old = old_by_target[row["target"]]
        if row["target"] in CURRENT_REUSED_TARGETS:
            require(row["checksum"] == old["checksum"] and row["bytes"] == old["bytes"]
                    and row["root"] == old["root"],
                    "A declared unchanged native/support archive changed: " + row["target"])
            if row["kind"] == "xcframework":
                require(row["libraries"] == old["libraries"], "Original reused native library identity changed")
            reused.append(row["target"])
        else:
            require(row["target"] in ("NodeMobile", "HanlinNativeScriptHostSupport", "HanlinNodeHostSupport"),
                    "An undeclared archive was regenerated")
    require(set(reused) == set(CURRENT_REUSED_TARGETS) and len(reused) == 17,
            "All fourteen retained native and three unchanged support archive identities required")
    require(next(row for row in all_rows if row["target"] == "HanlinNativeScriptHostSupport")["checksum"]
                != old_by_target["HanlinNativeScriptHostSupport"]["checksum"]
            and next(row for row in all_rows if row["target"] == "HanlinNodeHostSupport")["checksum"]
                != old_by_target["HanlinNodeHostSupport"]["checksum"],
            "Current metadata-wrapper and composed Node support must be genuinely regenerated")
    node = next(row for row in all_rows if row["target"] == "NodeMobile")
    require(node["checksum"] != old_by_target["NodeMobile"]["checksum"]
            and {row["binary"]: row["binarySHA256"] for row in node["libraries"]} ==
                {name.removeprefix("NodeMobile.xcframework/"): row["sha256"]
                 for name, row in value["runtimeArtifactDonor"]["nativeBinaries"].items()},
            "Current export must contain the genuine full-ICU donor slices")
    sealed = original.verify_sealed_archive_resources(owner, producer, current, assets, native)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify", "--catalog", str(path),
               "--assets", str(assets)], "original-current-native-verify", 600)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "publish", "--catalog", str(path),
               "--assets", str(assets)], "original-current-native-publish", 1200)
    published_raw = path.read_bytes()
    published = json.loads(published_raw)
    require(published["state"] == "published" and published["sourceCommit"] == current["sourceCommit"]
            and published["releaseTag"] == current["releaseTag"]
            and published["inputSHA256"] == current["inputSHA256"]
            and published["artifacts"] == current["artifacts"]
            and published["supportArtifacts"] == current["supportArtifacts"],
            "Only original successful publication and asset readback may advance the catalog")
    published_ref = original.put(evidence / "prepared-native/native-artifacts.json", published_raw)
    return path, published, assets, {
        "preparedCatalog": prepared_ref, "publishedCatalog": published_ref,
        "releaseTag": published["releaseTag"], "reusedArchiveTargets": sorted(reused),
        "regeneratedArchiveTargets": ["NodeMobile", "HanlinNativeScriptHostSupport", "HanlinNodeHostSupport"],
        "nodeNativeBinaryScope": "Re-exported actual full-ICU donor; no current native compilation",
        "beforeExportSignatures": before_signatures, "sealedArchiveResources": sealed}


def generate_current_fixtures(original, owner, evidence):
    """Execute the original fixture generator once; retain every replaced body."""
    before = {}
    for name in WIDGET_GENERATED_PATHS:
        path = ROOT / name
        before[name] = file_identity(path, 8 * 1024**2, owner)
        copy_original_file(original, owner, path, evidence / "retained-widget-fixtures" / name, 8 * 1024**2)
    command = owner.run(["node", "Scripts/Widgets/build-sample-packages.mjs"],
                        "original-current-widget-fixture-generation", 120)
    rows = json.loads((ROOT / "Fixtures/Widgets/SHA256.json").read_text())
    require(len(rows) == len(WIDGET_ARCHIVES)
            and {row["archive"] for row in rows} == set(WIDGET_ARCHIVES),
            "Original fixture generator output set differs")
    after = {}
    for row in rows:
        require(isinstance(row["sources"], dict) and row["sources"], "Original fixture source manifest is absent")
        for prefix in WIDGET_OUTPUT_ROOTS:
            path = ROOT / prefix / row["archive"]
            actual = file_identity(path, 8 * 1024**2, owner)
            require(actual["bytes"] == row["bytes"] and actual["sha256"] == row["sha256"],
                    "Actual fixture archive differs from its original generated manifest")
            with zipfile.ZipFile(path) as archive:
                members = archive.infolist()
                require(len(members) == len({item.filename for item in members})
                        and {item.filename for item in members} == set(row["sources"]),
                        "Original generated fixture member inventory differs")
                for item in members:
                    require(not item.is_dir() and not item.flag_bits & 1 and item.file_size <= 1024**2,
                            "Generated fixture member is not a bounded ordinary source")
                    body = archive.read(item)
                    require(len(body) == item.file_size
                            and hashlib.sha256(body).hexdigest() == row["sources"][item.filename],
                            "Original generated fixture source or CRC differs")
            after[(Path(prefix) / row["archive"]).as_posix()] = actual
    after["Fixtures/Widgets/SHA256.json"] = file_identity(ROOT / "Fixtures/Widgets/SHA256.json", 8 * 1024**2, owner)
    require(set(after) == set(WIDGET_GENERATED_PATHS), "Complete original fixture output readback required")
    proof = original.json_put(evidence / "composition-current-widget-fixtures.json",
        {"status": "ORIGINAL_GENERATOR_EXECUTED_OUTPUTS_VERIFIED", "command": original.record(command),
         "before": before, "after": after, "sourceCommit": os.environ["GITHUB_SHA"],
         "actualWidgetImportOrRenderingAcceptance": "NOT_RUN"})
    return after, proof


def prepare(original, value, owner, evidence, inputs):
    require(shutil.disk_usage(ROOT).free >= original.ADMISSION_BYTES + ICU_ALLOWANCE_BYTES + HOST_REUSE_ALLOWANCE_BYTES,
            "Original conservative current-product admission is unavailable")
    identity = head_scope(original, value, owner)
    require(identity == inputs["source"], "Closed input phase belongs to another source")
    before = fixed_sources(original, value, owner, "composition-before")
    owner.run(["python3", "Scripts/ProductSplit/verify_targets.py"], "original-target-membership", 120)
    private = Path(os.environ["RUNNER_TEMP"]).resolve() / (
        "hanlin-sdk-mini-composition-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"])
    private.mkdir(mode=0o700)
    native, donor_path, donor, assets, donor_proof = donor_assets(original, value, owner, evidence, private)
    producer = private / "current-producer"
    require(not producer.exists() and not producer.is_symlink(), "Fresh private current producer required")
    owner.run(["git", "worktree", "add", "--detach", str(producer), identity["commit"]],
              "current-producer-worktree", 120)
    observed = owner.run(["git", "-C", str(producer), "rev-parse", "HEAD", "HEAD^{tree}"],
                         "current-producer-identity", 30).read_text().splitlines()
    require(observed == [identity["commit"], identity["tree"]]
            and producer.stat().st_dev == ROOT.stat().st_dev,
            "Private producer must be the exact current source on the admitted volume")
    producer_evidence = producer / evidence.relative_to(ROOT)
    producer_evidence.mkdir(parents=True, mode=0o700)
    for engine in ("expo", "nativescript"):
        owner.run(["node", "Scripts/MiniApps/install-tooling.mjs", "--engine=" + engine, "--ignore-scripts"],
                  "private-original-" + engine + "-tooling", 600, cwd=producer)
    private_tracked, prepared_donor = prepare_donor_assets(
        original, native, owner, producer, producer_evidence, donor, assets, private)
    preparation = owner.run(["node", "Scripts/NativeScript/prepare-ios-dependencies.mjs"],
                            "original-current-nativescript-preparation", 3600, cwd=producer)
    for name, expected in value["nativeInputs"].items():
        require(original.digest(producer / name) == original.digest(ROOT / name) == expected,
                "Current native preparation inputs changed: " + name)
    for item in donor["artifacts"]:
        if item["target"] == "NodeMobile":
            continue
        require(native.framework_libraries(producer / item["installPath"], item["target"]) == item["libraries"],
                "Original NativeScript preparation changed a declared reused native library")
    changes = owner.run(["git", "-C", str(producer), "diff", "--name-only", "HEAD"],
                        "private-original-preparation-source-changes", 30).read_text().splitlines()
    require(set(changes) == set(private_tracked.changed),
            "Original native preparation changed source beyond its exact authenticated tracked native outputs")
    for row in original.TRACKED_NATIVE_INPUTS:
        if row["root"].endswith("ExpoWidgets.bundle"):
            current = file_identity(producer / row["path"], 1024**2, owner)
            require(current["bytes"] == row["bytes"] and current["sha256"] == row["sha256"]
                    and current["mode"] == row["mode"],
                    "Prepared Widgets support must match the original current Host inputs")
    current_host = reuse_current_host(original, native, owner, evidence, producer, producer_evidence, private, value)
    runtime_preparation = prepare_current_runtime(
        original, native, value, owner, evidence, private, producer, donor, inputs)
    for name, expected in value["nativeInputs"].items():
        require(original.digest(producer / name) == original.digest(ROOT / name) == expected,
                "Original runtime preparation changed a current native input: " + name)
    catalog_path, catalog, current_assets, publication = publish_current_native(
        original, native, value, owner, evidence, private, producer, donor)
    for engine in ("expo", "nativescript"):
        owner.run(["node", "Scripts/MiniApps/install-tooling.mjs", "--engine=" + engine, "--ignore-scripts"],
                  "current-original-" + engine + "-tooling", 600)
    tracked = original.TrackedNativeInputs(owner, evidence, catalog, current_assets, native)
    for root in tracked.roots:
        tracked.preserve(root)
    support_preservation = preserve_generated_support(original, owner, evidence, catalog)
    cache = private / "current-native-cache"
    cache.mkdir(mode=0o700)
    for item in catalog["artifacts"] + catalog["supportArtifacts"]:
        os.link(current_assets / item["archive"], cache / (item["checksum"] + "-" + item["archive"]))
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(catalog_path),
               "--root", str(ROOT), "--cache", str(cache)], "original-current-full-native-install", 1200)
    tracked_proof = tracked.installed()
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify-source", "--catalog",
               str(catalog_path), "--root", str(ROOT)], "original-current-native-source-check", 120)
    installed_signatures = original.verify_native_signatures(
        owner, ROOT, catalog, "current-installed-native-signatures")
    for item in catalog["artifacts"]:
        require(native.framework_libraries(ROOT / item["installPath"], item["target"]) == item["libraries"],
                "Installed original native libraries differ from the published current catalog")
    require(original.digest(ROOT / "AI_HLY/RuntimeHostResources.zip") ==
            original.digest(ROOT / "build/runtime-host/RuntimeHostResources.zip"),
            "Installed Node Host differs from the input-matched original tested archive")
    current_foreground = foreground(original, owner, evidence)
    generated_outputs, fixture_proof = generate_current_fixtures(original, owner, evidence)
    for name in GENERATED_DOCUMENTS:
        generated_outputs[name] = file_identity(ROOT / name, 8 * 1024**2, owner)
    for row in original.TRACKED_NATIVE_INPUTS:
        generated_outputs[row["path"]] = file_identity(ROOT / row["path"], 1024**2, owner)
    for engine in ("expo", "nativescript"):
        owner.run(["node", "Scripts/MiniApps/install-tooling.mjs", "--engine=" + engine, "--verify"],
                  "current-" + engine + "-authoring-check", 300)
    owner.run(["node", "Scripts/MiniApps/check-authoring-examples.mjs", "--sdk-archive",
               "build/runtime-host/RuntimeHostResources.zip", "--require-sdk-docs", "--report",
               str(evidence / "miniapp-documentation-snippets.json")], "original-guide-blocks", 300)
    original.put(ROOT / "Config.xcconfig", original.CONFIG)
    after = fixed_sources(original, value, owner, "composition-after", generated_outputs)
    changes = owner.run(["git", "diff", "--name-only", "HEAD"],
                        "composition-prepared-source-changes", 30).read_text().splitlines()
    allowed = set(GENERATED_DOCUMENTS) | set(WIDGET_GENERATED_PATHS) | {
        "docs/product-split/foreground-results.json"} | set(tracked.changed)
    require(set(changes).intersection({row["path"] for row in original.TRACKED_NATIVE_INPUTS}) ==
            set(tracked.changed) and set(changes).issubset(allowed),
            "Preparation changed an undeclared tracked source")
    private_preserved = {}
    for root, kept in private_tracked.retained.items():
        current = private_tracked.snapshot(kept["path"], root)
        private_tracked.unchanged(kept["snapshot"], current)
        private_preserved[root] = {"original": kept["proof"], "after": current}
    publication.update(status="PASS_ORIGINAL_CURRENT_PUBLICATION_INSTALLATION",
        sourceCommit=identity["commit"], runID=os.environ["GITHUB_RUN_ID"],
        originalNativeScriptPreparation=original.record(preparation),
        originalRuntimeArtifactPreparation=runtime_preparation,
        originalRuntimeArtifactInput=inputs["runtimeZIP"],
        preparationScope="Original metadata/shared-JS preparation. Its original metadata-tool readiness/build guard remains active.",
        frameworkConstructionRequested=False, nativeCasesExecutedHere=0,
        installedSignatures=installed_signatures, originalInstallerReceipt=original.record(
            ROOT / ".hanlin-sdk/native-artifacts-installed.json"), currentHostCopies=current_host)
    publication_ref = original.json_put(evidence / "composition-current-native-publication.json", publication)
    return {"source": identity, "sourceBefore": before, "sourceAfter": after,
            "originalInputs": inputs, "runtimeArtifactPreparation": runtime_preparation,
            "donorNativeReadback": donor_proof, "preparedDonor": prepared_donor,
            "privatePreservedTrackedSources": private_preserved, "nativePublication": publication_ref,
            "trackedNativePreservation": tracked_proof, "generatedSupportPreservation": support_preservation,
            "generatedSourceOutputs": generated_outputs, "widgetFixtureGeneration": fixture_proof,
            "foreground": current_foreground, "hostTests": original.record(evidence / "host-test-evidence.json"),
            "hostReuse": original.record(evidence / "host191-reuse.json"),
            "hostTestsExecutedHere": False,
            "hostMetadata": original.record(ROOT / "build/runtime-host/host-metadata.json"),
            "hostArchive": original.record(ROOT / "AI_HLY/RuntimeHostResources.zip"),
            "pairedUI": "NOT_RUN", "assistant5Projection10Adapter2Engine": "NOT_RUN"}


def retain_native_compiler_receipts(original, owner, evidence, catalog, assets):
    """Retain original archive-bound producer identity; this is not an ABI probe."""
    expected = {
        "ExpoUI": (1333, "e3c85dacbb839c7996413cabf171a928550aba702071bad84b496d0ab2e2dddb"),
        "ExpoAsset": (1353, "3efd8378d5e3a65ceccaeb478ac127cb4c5da1e513981456ee2005402a6dc1ff"),
    }
    rows = []
    for target, (size, checksum) in expected.items():
        selected = [row for row in catalog["artifacts"] if row["target"] == target]
        require(len(selected) == 1, "Exact original Swift framework catalog row is required")
        item = selected[0]
        archive_path = assets / item["archive"]
        archive_ref = original.record(archive_path)
        require(archive_ref["bytes"] == item["bytes"] and archive_ref["sha256"] == item["checksum"],
                "Original Swift framework archive changed")
        source = ROOT / item["installPath"] / ".source-build-receipt.json"
        before = file_identity(source, 64 * 1024, owner)
        require((before["bytes"], before["sha256"]) == (size, checksum),
                "Installed original Swift producer receipt differs from qualified source custody")
        member = item["root"] + "/.source-build-receipt.json"
        with zipfile.ZipFile(archive_path) as archive:
            interface_members = [{"path": entry.filename, "bytes": entry.file_size, "crc32": entry.CRC}
                for entry in archive.infolist() if entry.filename.endswith(".swiftinterface")]
            matches = [entry for entry in archive.infolist() if entry.filename == member]
            require(len(matches) == 1 and not matches[0].is_dir()
                    and stat.S_IFMT(matches[0].external_attr >> 16) == stat.S_IFREG
                    and matches[0].file_size == size and not matches[0].flag_bits & 1,
                    "Unique bounded regular original producer receipt ZIP member required")
            info = matches[0]
            body = archive.read(info)
            require(len(body) == size and hashlib.sha256(body).hexdigest() == checksum
                    and body == source.read_bytes()
                    and stat.S_IMODE(before["metadata"]["mode"]) == ((info.external_attr >> 16) & 0o777),
                    "Whole CRC-verified native producer member differs from its installed file")
        require(file_identity(source, 64 * 1024, owner) == before
                and original.record(archive_path) == archive_ref,
                "Original native producer receipt or archive changed while read")
        destination = evidence / "host-refresh/native-compiler-originals" / (target + ".source-build-receipt.json")
        copy_original_file(original, owner, source, destination, 64 * 1024)
        receipt = json.loads(body)
        require(receipt["schemaVersion"] == 1 and isinstance(receipt["xcode"], str) and receipt["xcode"]
                and re.fullmatch(r"[0-9a-f]{64}", receipt["inputSHA256"])
                and re.fullmatch(r"[0-9a-f]{64}", receipt["podLockSHA256"])
                and receipt["swiftModuleDistribution"] ==
                    "same-Xcode internal build input; exact compiler identity is part of inputSHA256",
                "Original same-Xcode producer receipt shape differs")
        rows.append({"target": target, "archive": archive_ref, "member": member,
            "crc32": info.CRC, "mode": before["mode"], "installed": before,
            "retainedOriginal": original.record(destination), "literalProducerXcode": receipt["xcode"],
            "swiftInterfaceMembers": interface_members,
            "sourceBuildInputSHA256": receipt["inputSHA256"], "podLockSHA256": receipt["podLockSHA256"],
            "originalPackage": receipt["originalPackage"], "slices": receipt["slices"]})
    return original.json_put(evidence / "host-refresh/native-compiler-identities.original.json", {
        "schemaVersion": 1, "status": "WHOLE_ORIGINAL_ARCHIVE_AND_INSTALLED_RECEIPTS_RETAINED",
        "rows": rows, "newNativeBuild": False, "consumerABIOrCompilerCompatibility": "NOT_RUN",
        "sourceCommit": os.environ["GITHUB_SHA"], "runID": os.environ["GITHUB_RUN_ID"],
        "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"]})


def retain_original_nativescript_wrapper(original, native, owner, evidence, donor, donor_assets):
    """Require the original installed wrapper and upstream bytes from the same support ZIP."""
    rows = [row for row in donor["supportArtifacts"] if row["target"] == "HanlinNativeScriptHostSupport"]
    require(len(rows) == 1 and rows[0]["bytes"] == 12837976
            and rows[0]["checksum"] == "ba72f71a6b5f61c78e26857bad5155b6c119ac3234073417ff4d9de771aa9da4",
            "Exact original NativeScript support archive required")
    row = rows[0]
    archive = donor_assets / row["archive"]
    archive_stat = archive.lstat()
    cache_link = donor_assets.parent / "current-native-cache" / (row["checksum"] + "-" + row["archive"])
    require(stat.S_ISREG(archive_stat.st_mode) and archive_stat.st_uid == os.geteuid()
            and archive_stat.st_nlink == 2 and metadata(cache_link.lstat()) == metadata(archive_stat),
            "The original archive and its one owned cache hardlink must remain the exact same file")
    before = original.record(archive)
    require(before["bytes"] == row["bytes"] and before["sha256"] == row["checksum"],
            "Original NativeScript support archive changed")
    groups, provenance = native.support_paths(ROOT, ["TNSWidgets", "NSCWinterTC"])
    require(provenance["architecture"] == "arm64"
            and groups["HanlinNativeScriptHostSupport"] == row["installPaths"]
            and provenance == row["metadataTool"],
            "The unchanged original wrapper/tool/source exporter guard refused the installation")
    prefix = "Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/"
    names = [prefix + leaf for leaf in
             ("build-step-metadata-generator.py", "build-step-metadata-generator-upstream.py")]
    wrapper_source = ROOT / "Scripts/NativeScript/build-step-metadata-generator-wrapper.py"
    wrapper_before = file_identity(wrapper_source, 1024**2, owner)
    proof = []
    with zipfile.ZipFile(archive) as packed:
        for name in names:
            candidates = [item for item in packed.infolist()
                          if item.filename == row["root"] + "/" + name]
            require(len(candidates) == 1, "Original NativeScript launcher member is ambiguous")
            item = candidates[0]
            mode = item.external_attr >> 16
            require(not item.is_dir() and not item.flag_bits & 1
                    and stat.S_IFMT(mode) in (0, stat.S_IFREG) and mode & 0o777 == 0o755
                    and 0 < item.file_size <= 1024**2,
                    "Original launcher must be a bounded regular executable")
            body = packed.read(item)
            physical = file_identity(ROOT / name, 1024**2, owner)
            require(physical["bytes"] == len(body) == item.file_size
                    and physical["sha256"] == hashlib.sha256(body).hexdigest()
                    and physical["mode"] == "100755"
                    and (ROOT / name).read_bytes() == body,
                    "Installed wrapper/upstream differs from its exact CRC-verified original member")
            if name == names[0]:
                require(body == wrapper_source.read_bytes() and b"HANLIN_METADATA_WRAPPER_V1" in body,
                        "The installed wrapper must equal its whole original checked-in source")
            held = copy_original_file(original, owner, ROOT / name,
                evidence / "host-refresh/native-launcher-originals" / Path(name).name, 1024**2)
            require(file_identity(ROOT / name, 1024**2, owner) == physical,
                    "Installed original launcher changed during proof retention")
            proof.append({"path": name, "member": item.filename, "crc32": item.CRC,
                          "externalAttr": item.external_attr, "installed": physical, "retained": held})
    require(original.record(archive) == before
            and metadata(archive.lstat()) == metadata(cache_link.lstat()) == metadata(archive_stat)
            and file_identity(wrapper_source, 1024**2, owner) == wrapper_before,
            "Original support archive or wrapper source changed during admission")
    return original.json_put(evidence / "host-refresh/native-launcher-admission.json", {
        "status": "VERIFIED_ORIGINAL_WRAPPER_AND_UPSTREAM", "archive": original.record(archive),
        "sourceWrapper": original.record(wrapper_source), "metadataTool": provenance,
        "rows": proof, "wholeOriginalExporterGuardRetained": True,
        "sourceWrapperReconstructed": False, "upstreamSynthesized": False,
        "failed441LauncherBytesClaimed": False, "nativeCompilationRequested": False})


def refresh_host_support(original, native, value, owner, evidence, private, donor, donor_assets, cache):
    """Adopt genuine completed441 Host bytes over nineteen exact original native archives."""
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "host_refresh_configuration")
    refresh = helper.host_refresh_policy(value)
    completed = helper.completed_host_policy(value)
    selected = [row["target"] for row in donor["artifacts"] if row["target"] != "NodeMobile"]
    require(len(selected) == 14 and len(set(selected)) == 14,
            "Exactly fourteen non-Node native selections are required")
    records = native.selected_records(donor, selected, True)
    node_records = native.selected_records(donor, ["NodeMobile"], False)
    require(len(records) == 18 and len(node_records) == 1
            and {row["target"] for row in records + node_records} == set(refresh["reusedArchiveTargets"])
            and "HanlinNodeHostSupport" not in {row["target"] for row in records + node_records},
            "Original selective installers must materialize precisely the nineteen unchanged archives")
    donor_path = evidence / "prepared-native/native-artifacts.json"
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(donor_path),
               "--root", str(ROOT), "--cache", str(cache), "--targets", *selected],
              "original-current-nineteen-partial-install", 1200)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(donor_path),
               "--root", str(ROOT), "--cache", str(cache), "--targets", "NodeMobile", "--without-host-support"],
              "original-current-node-native-only-install", 1200)
    partial_path = ROOT / ".hanlin-sdk/native-artifacts-installed.json"
    partial = json.loads(partial_path.read_text())
    expected_paths = {name: row["checksum"] for row in records + node_records
        for name in ([row["installPath"]] if row["kind"] == "xcframework" else row["installPaths"])}
    require(partial["paths"] == expected_paths
            and partial["releaseTag"] == donor["releaseTag"],
            "The original partial installation receipt must name all and only the nineteen real inputs")
    partial_ref = original.put(evidence / "host-refresh/native-nineteen-install.original.json",
                               partial_path.read_bytes())
    for row in donor["artifacts"]:
        require(native.framework_libraries(ROOT / row["installPath"], row["target"]) == row["libraries"],
                "A materialized original native slice differs before the Host producer")
    signed_targets = sorted(row["target"] for row in donor["artifacts"]
        if (ROOT / row["installPath"] / "_CodeSignature/CodeResources").is_file())
    require(signed_targets == refresh["signedTargets"] and len(signed_targets) == 10,
            "The unchanged original ten signed roots are required within the reviewed61-call allocation")
    native_compilers = retain_native_compiler_receipts(original, owner, evidence, donor, donor_assets)
    work = Path(os.environ["RUNNER_TEMP"]).resolve() / "hanlin-runtime-host"
    for path in (work, Path(str(work) + "-grammar-tools"), ROOT / "build/runtime-host",
                 ROOT / "AI_HLY/RuntimeHostResources.zip"):
        require(not path.exists() and not path.is_symlink(), "Original fresh Host path is already occupied")
    before_documents = {}
    for name in GENERATED_DOCUMENTS:
        before_documents[name] = file_identity(ROOT / name, 8 * 1024**2, owner)
        copy_original_file(original, owner, ROOT / name,
                           evidence / "host-refresh/before-current-generation" / name, 8 * 1024**2)
    launcher_admission = retain_original_nativescript_wrapper(original, native, owner, evidence, donor, donor_assets)
    expected_monitor = value["fixedSources"][DESCENDANT_MONITOR]
    actual_monitor = original.record(ROOT / DESCENDANT_MONITOR)
    require({key: actual_monitor[key] for key in ("bytes", "sha256")} == expected_monitor
            and getattr(owner, "diagnostic_descendants", None) is None,
            "One unchanged ownership monitor must cover the complete transport command")
    monitor = original.module(ROOT / DESCENDANT_MONITOR, "completed_host441_transport_descendants")
    owner.diagnostic_descendants = monitor.DescendantMonitor(
        evidence / "composition-restore-completed-host441-original-custody.descendants.jsonl", live=owner.live)
    try:
        transport_log = owner.run(["python3", "-B", PREPARATION_REUSE_HELPER, "restore-host441"],
                                  "completed-host441-original-custody", 600)
    finally:
        owner.diagnostic_descendants = None
    require(owner.rows[-1]["closed"] is True and owner.rows[-1]["descendantClosure"]["closed"] is True
            and owner.rows[-1]["descendantClosure"]["failures"] == [],
            "Completed Host transport ownership did not close")
    transport = json.loads((helper.completed_host_root() / "transport.receipt.json").read_bytes())
    require(transport["status"] == "PASS_COMPLETE_ORIGINAL441_CUSTODY"
            and transport["origin"] == completed["origin"] and transport["apiGETs"] == 4
            and transport["childCommands"] == transport["testsExecuted"] == 0,
            "Actual four-request completed Host original custody is required")
    for leaf in ("RuntimeHostResources.zip", "host-metadata.json", "runtime-host.sha256"):
        original_name = "runtime-host/" + leaf
        source = helper.completed_host_original(original_name, completed)
        helper.checked(source, completed["originalMemberPins"][original_name])
        copy_original_file(original, owner, source, ROOT / "build/runtime-host" / leaf, 128 * 1024**2)
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    executed_path = helper.completed_host_original("app-split-evidence/host-test-evidence.json", completed)
    host_log = helper.completed_host_original("app-split-evidence/composition-restore-current-original-host191.log", completed)
    metadata_value = json.loads(metadata_path.read_bytes())
    executed = json.loads(executed_path.read_bytes())
    require(metadata_value["hostTests"] == executed["status"] == "EXECUTED_PASS"
            and executed["executedCurrentHostTests"] is True
            and {key: executed["currentSourceBinding"][key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")} ==
                {key: completed["origin"][key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")},
            "The original441 Host proof must retain its actual execution identity")
    copied_documents = []
    with zipfile.ZipFile(ROOT / "build/runtime-host/RuntimeHostResources.zip") as packed:
        require(len(packed.namelist()) == len(set(packed.namelist())) == 28821,
                "The exact completed Host packed member inventory differs")
        for name in GENERATED_DOCUMENTS:
            pin = completed["packedDocumentPins"][name]
            body = packed.read("MiniAppSDK/" + name)
            require(len(body) == pin["bytes"] and hashlib.sha256(body).hexdigest() == pin["sha256"],
                    "Original441 generated document differs from the packed archive")
            supplied = private / "completed-host441-documents" / name
            original.put(supplied, body)
            os.chmod(supplied, 0o755 if pin["mode"] == "100755" else 0o644)
            copied_documents.append(copy_original_file(original, owner, supplied, ROOT / name,
                8 * 1024**2, replacement=before_documents[name]))
    require(json.loads((ROOT / "docs/miniapp-sdk/source-inventory.json").read_bytes())["sourceCommit"] ==
            completed["origin"]["sourceCommit"], "Retained generated audit origin must remain441")
    host = ROOT / "build/runtime-host/RuntimeHostResources.zip"
    shipping = ROOT / "AI_HLY/RuntimeHostResources.zip"
    copied = copy_original_file(original, owner, host, shipping, 128 * 1024**2)
    shipping_identity = file_identity(shipping, 128 * 1024**2, owner)
    assets = private / "host-refreshed-native-assets"
    require(not assets.exists() and not assets.is_symlink(), "Fresh complete export root required")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "export", "--root", str(ROOT),
               "--prepared-root", str(ROOT), "--output", str(assets)],
              "original-host-refreshed-complete-native-export", 1200)
    catalog_path = assets / "native-artifacts.json"
    prepared_raw = catalog_path.read_bytes()
    current = native.load_catalog(catalog_path)
    require(current["state"] == "prepared" and current["scope"] == "full" and not current["missingTargets"]
            and current["sourceCommit"] == os.environ["GITHUB_SHA"]
            and current["inputSHA256"] == value["nativeInputs"]
            and len(current["artifacts"]) == 15 and len(current["supportArtifacts"]) == 5
            and current["releaseTag"] != donor["releaseTag"],
            "Only a genuine complete current Host/native export is admissible")
    rows = current["artifacts"] + current["supportArtifacts"]
    require(sum(row["bytes"] for row in rows) <= MAX_ASSET_BYTES,
            "Original complete archive capacity allowance exceeded")
    old = {row["target"]: row for row in donor["artifacts"] + donor["supportArtifacts"]}
    reused = []
    for row in rows:
        prior = old[row["target"]]
        if row["target"] == "HanlinNodeHostSupport":
            require(row["checksum"] != prior["checksum"]
                    and {key: row[key] for key in row if key not in ("bytes", "checksum", "url")} ==
                        {key: prior[key] for key in prior if key not in ("bytes", "checksum", "url")},
                    "Only actual Node Host payload bytes may change their support record")
        else:
            require({key: row[key] for key in row if key != "url"} ==
                    {key: prior[key] for key in prior if key != "url"},
                    "A declared unchanged native/support archive changed: " + row["target"])
            require(original.record(donor_assets / row["archive"])["sha256"] ==
                    original.record(assets / row["archive"])["sha256"] == row["checksum"],
                    "Whole re-export and whole original archive do not join")
            reused.append(row["target"])
    require(sorted(reused) == sorted(refresh["reusedArchiveTargets"]) and len(reused) == 19,
            "All fifteen native and four unchanged support archives must remain exact")
    sealed = original.verify_sealed_archive_resources(owner, ROOT, current, assets, native)
    prepared_ref = original.put(evidence / "host-refresh/native-catalog.prepared.original.json", prepared_raw)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify", "--catalog", str(catalog_path),
               "--assets", str(assets)], "original-host-refreshed-native-verify", 600)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "publish", "--catalog", str(catalog_path),
               "--assets", str(assets)], "original-host-refreshed-native-publish", 1200)
    published_raw = catalog_path.read_bytes()
    published = native.load_catalog(catalog_path)
    require(published["state"] == "published"
            and {key: published[key] for key in published if key != "state"} ==
                {key: current[key] for key in current if key != "state"},
            "Only the original complete publish/readback may change catalog state")
    # The export-only shipping copy has never been recorded as installed.
    # Retain it exactly before the original installer takes ownership itself.
    require(partial_path.read_bytes() == Path(partial_ref["path"]).read_bytes()
            and file_identity(shipping, 128 * 1024**2, owner) == shipping_identity,
            "The partial installer receipt or owned temporary export copy changed")
    held = private / "host-for-export.original.zip"
    require(not held.exists() and not held.is_symlink()
            and held.parent.stat().st_dev == shipping.stat().st_dev,
            "The original generated export copy must stay on its owned volume")
    shipping.rename(held)
    require({key: file_identity(held, 128 * 1024**2, owner)[key] for key in ("bytes", "sha256", "gitBlob", "mode")} ==
            {key: shipping_identity[key] for key in ("bytes", "sha256", "gitBlob", "mode")}
            and not shipping.exists(), "Owned export-copy retention failed")
    published_ref = original.put(evidence / "host-refresh/native-catalog.published.original.json", published_raw)
    before_catalog = file_identity(donor_path, MAX_CATALOG_BYTES, owner)
    original.put(evidence / "host-refresh/native-catalog.before.original.json", donor_path.read_bytes())
    copy_original_file(original, owner, catalog_path, donor_path, MAX_CATALOG_BYTES, replacement=before_catalog)
    node = next(row for row in rows if row["target"] == "HanlinNodeHostSupport")
    cached = cache / (node["checksum"] + "-" + node["archive"])
    require(not cached.exists() and not cached.is_symlink(), "Fresh Host cache member already exists")
    os.link(assets / node["archive"], cached)
    return published, {
        "status": "ORIGINAL_HOST441_RESTORED_AND_ORIGINAL_CATALOG_PUBLISHED",
        "hostExecutionOrigin": completed["origin"], "hostTestsExecutedHere": False,
        "originalTransportCommand": original.record(transport_log),
        "completedHostCustody": original.record(helper.completed_host_root() / "transport.receipt.json"),
        "nativeLauncherAdmission": launcher_admission, "restoredPreparedDocuments": copied_documents,
        "originalDonorCatalog": original.record(evidence / "host-refresh/native-catalog.before.original.json"),
        "preparedCatalog": prepared_ref, "publishedCatalog": published_ref,
        "originalHostCommand": original.record(host_log),
        "originalHostMetadata": original.record(metadata_path),
        "originalHostEvidence": original.record(executed_path),
        "metadataVerification": "LITERAL_ORIGINAL441_BIND_METADATA; CURRENT151_404_RUNTIME_ADMISSION_REQUIRED_BEFORE_CREDIT",
        "partialInstallerReceipt": partial_ref, "shippingExportCopy": copied,
        "nativeCompilerOriginals": native_compilers,
        "signedTargets": signed_targets,
        "retainedExportCopy": original.record(held), "originalGeneratedDocumentBefore": before_documents,
        "reusedArchiveTargets": sorted(reused), "regeneratedArchiveTargets": ["HanlinNodeHostSupport"],
        "sealedArchiveResources": sealed, "frameworkConstructionRequested": False,
        "nativeBinaryOrAppABIRequalified": False, "originalHostCounts": refresh["counts"],
        "sourceCommit": os.environ["GITHUB_SHA"], "runID": os.environ["GITHUB_RUN_ID"],
        "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"]}


def restore_preparation(original, value, owner, evidence):
    """Install native19 and actual441 Host, then qualify exact completed acceptance without replay."""
    require(shutil.disk_usage(ROOT).free >= original.ADMISSION_BYTES + ICU_ALLOWANCE_BYTES + HOST_REUSE_ALLOWANCE_BYTES,
            "Unchanged conservative current-product admission is unavailable")
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "current_preparation_reuse")
    cfg = value["preparationEvidenceReuse"]
    # Fail with the real fixed-tool metadata before any preparation download,
    # installation, fixture generation or expensive whole-source restoration.
    owner.run(["python3", "-B", PREPARATION_REUSE_HELPER, "observe-system-tool"],
              "current-system-compiler-observation", 30)
    system_observation = original.record(evidence / "composition-system-compiler-observation.json")
    swift_version = owner.run(["/usr/bin/swiftc", "--version"], "current-portable-toolchain", 30)
    correction = cfg["systemCompilerCorrection"]
    early_stream_join = helper.exact_merged_swift_version(swift_version.read_bytes(),
        helper.retained_original(correction["originalStreams"]["stdout"]),
        helper.retained_original(correction["originalStreams"]["stderr"]),
        correction["reportedToolchain"])
    identity = head_scope(original, value, owner)
    before = fixed_sources(original, value, owner, "composition-reuse-before")
    lineage = helper.lineage_regression_admission(value, write=True)
    four = helper.four_regression_admission(value, write=True)
    regression = Path(four["originals"]["regressionLog"]["path"])
    private = Path(os.environ["RUNNER_TEMP"]).resolve() / (
        "hanlin-preparation-adoption-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"])
    require(not private.exists() and not private.is_symlink(), "Fresh current adoption root required")
    private.mkdir(mode=0o700)
    require(private.stat().st_dev == ROOT.stat().st_dev, "Current adoption volume differs")
    origin = cfg["origin"]
    run_log = owner.run(["gh", "api", f"repos/{original.REPOSITORY}/actions/runs/{origin['runID']}"],
                        "preparation-original-run", 60)
    jobs_log = owner.run(["gh", "api",
        f"repos/{original.REPOSITORY}/actions/runs/{origin['runID']}/jobs?filter=all&per_page=100"],
        "preparation-original-jobs", 60)
    artifact_log = owner.run(["gh", "api",
        f"repos/{original.REPOSITORY}/actions/artifacts/{cfg['artifact']['id']}"],
        "preparation-original-artifact", 60)
    require(all(path.stat().st_size <= 1024**2 for path in (run_log, jobs_log, artifact_log)),
            "Original preparation metadata bound exceeded")
    run, jobs, artifact = [json.loads(path.read_text()) for path in (run_log, jobs_log, artifact_log)]
    selected = [row for row in jobs["jobs"] if row["id"] == origin["jobID"]]
    require(run["id"] == int(origin["runID"]) and run["run_attempt"] == 1
            and run["head_sha"] == origin["sourceCommit"]
            and run["status"] == "completed" and run["conclusion"] == "failure"
            and jobs["total_count"] == len(jobs["jobs"]) and len(selected) == 1
            and selected[0]["run_id"] == int(origin["runID"])
            and selected[0]["head_sha"] == origin["sourceCommit"]
            and selected[0]["status"] == "completed" and selected[0]["conclusion"] == "failure",
            "The literal failed5fa run/job must remain the successful-preparation origin")
    pin = cfg["artifact"]
    require(artifact["id"] == pin["id"] and artifact["name"] == pin["name"]
            and artifact["size_in_bytes"] == pin["bytes"] and artifact["expired"] is False
            and artifact["digest"] == "sha256:" + pin["sha256"]
            and artifact["workflow_run"]["id"] == int(origin["runID"])
            and artifact["workflow_run"]["head_sha"] == origin["sourceCommit"],
            "Exact current preparation artifact unavailable; no automatic test fallback")
    archive = private / "preparation.original.zip"
    owner.run(["gh", "api", f"repos/{original.REPOSITORY}/actions/artifacts/{pin['id']}/zip"],
              "preparation-original-zip", 600, binary=archive, maximum=pin["bytes"])
    custody = helper.extract(archive, helper.origin_root(), cfg, original, owner)
    initial, prior, prior_host, prior_foreground, prior_publication = helper.verify_originals(value, cfg)
    helper.join_companion_preparation_source(identity, prior["prepared"]["source"], value, os.environ["GITHUB_SHA"])
    before_join = helper.compare_census(json.loads(Path(before["path"]).read_text()),
        helper.original_json("app-split-evidence/composition-before-whole-source.json", cfg), cfg)
    owner.run(["python3", "Scripts/ProductSplit/verify_targets.py"], "current-original-target-membership", 120)
    native = original.module(ROOT / "Scripts/SDK/native_artifacts.py", "original_current_native_adoption")
    catalog_path = evidence / "prepared-native/native-artifacts.json"
    source_catalog = helper.original_path("app-split-evidence/prepared-native/native-artifacts.json")
    copy_original_file(original, owner, source_catalog, catalog_path, MAX_CATALOG_BYTES)
    catalog = native.load_catalog(catalog_path)
    current = cfg["currentCatalog"]
    require(catalog["state"] == "published" and catalog["scope"] == "full"
            and catalog["sourceCommit"] == origin["sourceCommit"]
            and catalog["releaseTag"] == current["releaseTag"]
            and not catalog["missingTargets"]
            and len(catalog["artifacts"]) == 15 and len(catalog["supportArtifacts"]) == 5
            and catalog["inputSHA256"] == value["nativeInputs"],
            "The genuine current15+5 catalog and all16 inputs must match")
    for name, checksum in value["nativeInputs"].items():
        require(original.digest(ROOT / name) == checksum, "Current native input changed: " + name)
    release_path = owner.run(["gh", "api",
        f"repos/{original.REPOSITORY}/releases/{current['releaseID']}"],
        "current-native-publication-original", 60)
    require(release_path.stat().st_size <= 1024**2, "Native release metadata exceeds its bound")
    release = json.loads(release_path.read_text())
    require(release["id"] == current["releaseID"] and release["tag_name"] == current["releaseTag"]
            and release["target_commitish"] == origin["sourceCommit"] and release["draft"] is False,
            "Original content-addressed publication identity changed")
    actual_assets = [{"id": row["id"], "name": row["name"], "bytes": row["size"],
                     "sha256": row.get("digest", "").removeprefix("sha256:")}
                    for row in release["assets"]]
    require(len(actual_assets) == len({row["name"] for row in actual_assets}) == 21
            and sorted(actual_assets, key=lambda row: row["name"]) ==
                sorted(current["assets"], key=lambda row: row["name"]),
            "Every original current release asset must retain its exact identity")
    by_name = {row["name"]: row for row in actual_assets}
    require(by_name["native-artifacts.json"] == {
        "id": current["catalogAssetID"], "name": "native-artifacts.json",
        "bytes": current["bytes"], "sha256": current["sha256"]},
        "Published catalog asset does not join the whole retained artifact member")
    assets = private / "current-native-assets"
    assets.mkdir(mode=0o700)
    downloads = []
    records = catalog["artifacts"] + catalog["supportArtifacts"]
    require(len(records) == 20 and sum(row["bytes"] for row in records) == 289407168,
            "Exact bounded current archive set differs")
    for index, item in enumerate(records):
        asset = by_name[item["archive"]]
        require(asset["bytes"] == item["bytes"] and asset["sha256"] == item["checksum"]
                and Path(item["archive"]).name == item["archive"], "Original archive metadata differs")
        path = assets / item["archive"]
        owner.run(["gh", "api", "-H", "Accept: application/octet-stream",
            f"repos/{original.REPOSITORY}/releases/assets/{asset['id']}"],
            f"current-native-adoption-asset-{index:02d}", 300, binary=path, maximum=item["bytes"])
        require(original.digest(path) == item["checksum"] and path.stat().st_size == item["bytes"],
                "Whole current native archive differs")
        downloads.append({"target": item["target"], "assetID": asset["id"],
                          "original": original.record(path)})
    native.verify(catalog, assets)
    held_documents = []
    # Historical packed Host bytes stay in original custody, never installed as current.
    with zipfile.ZipFile(helper.original_path("runtime-host/RuntimeHostResources.zip")) as host:
        names = host.namelist()
        require(len(names) == len(set(names)), "Current Host ZIP has duplicate members")
        for name in GENERATED_DOCUMENTS:
            expected = cfg["generatedSourceOutputs"][name]
            body = host.read("MiniAppSDK/" + name)
            require(len(body) == expected["bytes"] and hashlib.sha256(body).hexdigest() == expected["sha256"],
                    "Prepared documentation differs from actual5fa")
            supplied = private / "prepared-documents" / name
            original.put(supplied, body)
            before_document = file_identity(ROOT / name, 8 * 1024**2, owner)
            copy_original_file(original, owner, ROOT / name,
                evidence / "retained-generated-documents" / name, 8 * 1024**2)
            held_documents.append(copy_original_file(original, owner, supplied, ROOT / name,
                8 * 1024**2, replacement=before_document))
    # Completed441 retains its actual npm/compiler dependencies inside the whole Host archive.
    # No npm-ci replay may overwrite the freshly installed original NativeScript wrappers.
    tracked = original.TrackedNativeInputs(owner, evidence, catalog, assets, native)
    for root in tracked.roots:
        tracked.preserve(root)
    support_preservation = preserve_generated_support(original, owner, evidence, catalog)
    cache = private / "current-native-cache"
    cache.mkdir(mode=0o700)
    for item in records:
        os.link(assets / item["archive"], cache / (item["checksum"] + "-" + item["archive"]))
    donor_catalog = catalog
    catalog, host_refresh = refresh_host_support(
        original, native, value, owner, evidence, private, donor_catalog, assets, cache)
    tracked_expected_before, tracked_changed_before = dict(tracked.expected), list(tracked.changed)
    current_tracked_binding = original.bind_regenerated_tracked_inputs(
        tracked, catalog, private / "host-refreshed-native-assets", native)
    require(tracked.expected == tracked_expected_before and tracked.changed == tracked_changed_before
            and tracked.release_tag == catalog["releaseTag"],
            "Only the genuine new catalog tag may change; all ten tracked native leaf identities remain exact")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(catalog_path),
               "--root", str(ROOT), "--cache", str(cache)], "original-current-catalog-install", 1200)
    tracked_proof = tracked.installed()
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify-source", "--catalog", str(catalog_path),
               "--root", str(ROOT)], "original-current-catalog-source-check", 120)
    require(sorted(row["target"] for row in catalog["artifacts"]
            if (ROOT / row["installPath"] / "_CodeSignature/CodeResources").is_file()) ==
            host_refresh["signedTargets"], "Exact original signed-root membership changed before verification")
    signatures = original.verify_native_signatures(owner, ROOT, catalog, "current-adopted-native-signatures")
    for item in catalog["artifacts"]:
        require(native.framework_libraries(ROOT / item["installPath"], item["target"]) == item["libraries"],
                "Current installed native slices differ from the genuine catalog")
    require(original.digest(ROOT / "AI_HLY/RuntimeHostResources.zip") ==
            original.digest(ROOT / "build/runtime-host/RuntimeHostResources.zip") ==
                host_refresh["retainedExportCopy"]["sha256"],
            "Installed actual Host differs from its fresh original generated/exported bytes")
    generated_outputs, fixture_proof = generate_current_fixtures(original, owner, evidence)
    for name in GENERATED_DOCUMENTS:
        generated_outputs[name] = file_identity(ROOT / name, 8 * 1024**2, owner)
    for row in original.TRACKED_NATIVE_INPUTS:
        generated_outputs[row["path"]] = file_identity(ROOT / row["path"], 1024**2, owner)
    require(set(generated_outputs) == set(cfg["generatedSourceOutputs"])
            and all({key: generated_outputs[name][key] for key in helper.IDENTITY_KEYS} ==
                    cfg["generatedSourceOutputs"][name] for name in generated_outputs
                    if name not in GENERATED_DOCUMENTS),
            "Every non-document generated/native input must exactly match the closed5fa preparation")
    current_documents = {name: {key: generated_outputs[name][key] for key in helper.IDENTITY_KEYS}
                         for name in GENERATED_DOCUMENTS}
    original.put(ROOT / "Config.xcconfig", original.CONFIG)
    after = fixed_sources(original, value, owner, "composition-reuse-after", generated_outputs)
    after_join = helper.compare_census(json.loads(Path(after["path"]).read_text()),
        helper.original_json("app-split-evidence/composition-after-whole-source.json", cfg), cfg,
        generated_documents=current_documents)
    changes = owner.run(["git", "diff", "--name-only", "HEAD"],
                        "current-adopted-effective-source-changes", 30).read_text().splitlines()
    allowed = set(GENERATED_DOCUMENTS) | set(WIDGET_GENERATED_PATHS) | set(tracked.changed)
    require(set(changes).issubset(allowed) and
            set(changes).intersection({row["path"] for row in original.TRACKED_NATIVE_INPUTS}) == set(tracked.changed),
            "Current reconstruction changed an undeclared tracked source")
    context = original.json_put(evidence / "composition-preparation-reuse-context.json",
        {"schemaVersion": 1, "startedUnix": float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"]),
         "source": identity, "sourceBefore": before, "sourceAfter": after,
         "swiftVersion": original.record(swift_version), "origin": origin,
         "systemCompilerObservation": system_observation, "earlySwiftStreamJoin": early_stream_join,
         "lineageRegression": lineage, "fourRegressionReuse": four,
         "newAdmissionRegressionLog": original.record(regression),
         "originalCustody": custody, "sourceBeforeJoin": before_join, "sourceAfterJoin": after_join,
         "currentHostRefresh": host_refresh, "currentPreparedDocuments": current_documents})
    verified = owner.run(["python3", "-B", PREPARATION_REUSE_HELPER, "admit"],
                         "current-preparation-reuse-admission", 600)
    host_proof = json.loads(verified.read_text())
    require(host_proof["status"] == "REUSED_VERIFIED_COMPLETED_HOST441_PASS" and
            host_proof["preparationOrigin"] == origin and
            host_proof["currentSourceCommit"] == identity["commit"] and
            host_proof["origin"] == cfg["completedHostReuse"]["origin"] and
            host_proof["executedCurrentHostTests"] is False,
            "Current admission did not qualify the exact completed441 Host proof without replay")
    admission_path = evidence / "composition-preparation-reuse-admission.json"
    admission = json.loads(admission_path.read_text())
    require(admission["status"] == "VERIFIED_COMPLETED_HOST441_AND_NATIVE_REUSE" and admission["currentSource"] == identity
            and admission["foreground"]["count"] == 53
            and admission["foreground"]["executedCurrentForegroundTests"] is False,
            "Current preparation/foreground reuse admission is incomplete")
    publication_ref = original.json_put(evidence / "composition-current-native-adoption.json",
        {"status": "VERIFIED_CURRENT_HOST_PUBLICATION_AND_NATIVE19_REUSE",
         "sourceCommit": identity["commit"], "runID": os.environ["GITHUB_RUN_ID"],
         "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"], "publicationOrigin": origin,
         "originalPublication": original.record(helper.original_path(
             "app-split-evidence/composition-current-native-publication.json")),
         "publishedCatalog": original.record(catalog_path), "releaseOriginal": original.record(release_path),
         "originalInstallerReceipt": original.record(ROOT / ".hanlin-sdk/native-artifacts-installed.json"),
         "installedSignatures": signatures, "archiveReadbacks": downloads,
         "frameworkConstructionRequested": False, "publicationExecutedHere": True,
         "currentHostRefresh": host_refresh,
         "nativeCasesExecutedHere": 0, "currentPreparationAdmission": original.record(admission_path)})
    return {"source": identity, "sourceBefore": before, "sourceAfter": after,
            "originalInputs": original.record(helper.original_path("app-split-evidence/composition-inputs.receipt.json")),
            "originalPreparation": original.record(helper.original_path("app-split-evidence/composition-prepare.receipt.json")),
            "originalLifetimeFailure": original.record(helper.original_path("app-split-evidence/composition-lifetime.receipt.json")),
            "originalCustody": custody, "currentAdoptionContext": context,
            "currentPreparationAdmission": original.record(admission_path), "nativePublication": publication_ref,
            "trackedNativePreservation": tracked_proof, "generatedSupportPreservation": support_preservation,
            "currentTrackedCatalogBinding": current_tracked_binding,
            "generatedSourceOutputs": generated_outputs, "widgetFixtureGeneration": fixture_proof,
            "preparedDocumentationCopies": held_documents, "foreground": admission["foreground"],
            "hostTests": admission["host"], "hostTestsExecutedHere": False,
            "currentHostRefresh": host_refresh,
            "systemCompilerObservation": system_observation,
            "lineageRegression": admission["lineageRegression"],
            "fourRegressionReuse": admission["fourRegressionReuse"],
            "newAdmissionRegressionLog": original.record(regression),
            "unrelatedAcceptedSuitesReplayed": False, "currentSDKHostAcceptanceExecuted": False,
            "completedHostExecutionOrigin": cfg["completedHostReuse"]["origin"],
            "hostMetadata": original.record(ROOT / "build/runtime-host/host-metadata.json"),
            "hostArchive": original.record(ROOT / "AI_HLY/RuntimeHostResources.zip"),
            "pairedUI": "NOT_RUN", "assistant5Projection10Adapter2Engine": "NOT_RUN"}


def lifetime_results(raw, expected, suite):
    require(len(expected) == len(set(expected)) == 5
            and all(re.fullmatch(r"[A-Za-z_]\w*", name) for name in expected)
            and suite == "Current ScriptWidget preparation lifetime",
            "Exactly five source-matched methods in the current named suite required")
    starts, passes, summaries, preambles, suite_starts, suite_passes = [], [], [], [], [], []
    for number, line in enumerate(raw.splitlines()):
        if line == "◇ Test run started.":
            preambles.append(number)
            continue
        start = re.fullmatch(r"◇ Test ([A-Za-z_]\w*)\(\) started\.", line)
        passed = re.fullmatch(r"✔ Test ([A-Za-z_]\w*)\(\) passed after ([0-9]+(?:\.[0-9]+)?) seconds\.", line)
        summary = re.fullmatch(r"✔ Test run with (\d+) tests in 1 suite passed after ([0-9]+(?:\.[0-9]+)?) seconds\.", line)
        suite_start = re.fullmatch(r'◇ Suite "' + re.escape(suite) + r'" started\.', line)
        suite_pass = re.fullmatch(r'✔ Suite "' + re.escape(suite) + r'" passed after ([0-9]+(?:\.[0-9]+)?) seconds\.', line)
        if start:
            starts.append((start.group(1), number))
        elif passed:
            passes.append((passed.group(1), number))
        elif summary:
            summaries.append((int(summary.group(1)), number))
        elif suite_start:
            suite_starts.append(number)
        elif suite_pass:
            suite_passes.append(number)
        elif line.startswith(("◇ Test ", "✔ Test ", "◇ Suite ", "✔ Suite ", "✘", "↷")):
            raise ValueError("Unqualified Swift Testing event: " + line[:400])
    require(len(preambles) == len(suite_starts) == len(suite_passes) == 1
            and len(starts) == len(passes) == 5
            and {name for name, _ in starts} == {name for name, _ in passes} == set(expected)
            and len(summaries) == 1 and summaries[0][0] == 5,
            "Five unique actual starts/passes, one named suite and one exact terminal count required")
    start_by_name, pass_by_name = dict(starts), dict(passes)
    require(preambles[0] < suite_starts[0]
            and all(suite_starts[0] < start_by_name[name] < pass_by_name[name] < suite_passes[0]
                    for name in expected)
            and suite_passes[0] < summaries[0][1],
            "Current-contract test event order differs")
    return {"status": "PASS_FIVE_ORIGINAL_CURRENT_CONTRACT_METHODS", "tests": 5,
            "passed": 5, "failed": 0, "skipped": 0, "suites": 1, "suite": suite,
            "methods": expected, "startLines": start_by_name, "passLines": pass_by_name,
            "preambleLine": preambles[0], "suiteStartLine": suite_starts[0],
            "suitePassLine": suite_passes[0], "terminalLine": summaries[0][1],
            "xctestBoilerplate": "An unrelated zero-XCTest summary is not accepted as these five Swift Testing results."}


def lifetime(original, value, owner, evidence, prepared):
    cfg = value["lifetimePackage"]
    require(prepared["source"]["commit"] == os.environ["GITHUB_SHA"]
            and prepared["source"]["parent"] == value["failedFixtureFamilyCommit"]
            and prepared["source"]["familyPredecessor"]["commit"] == value["failedFixtureFamilyCommit"]
            and prepared["source"]["familyPredecessor"]["tree"] == value["failedFixtureFamilyTree"]
            and prepared["source"]["familyPredecessor"]["parent"] == value["failedFixtureStartupCommit"]
            and prepared["source"]["fixturePredecessor"]["commit"] == value["failedFixtureStartupCommit"]
            and prepared["source"]["fixturePredecessor"]["tree"] == value["failedFixtureStartupTree"]
            and prepared["source"]["fixturePredecessor"]["parent"] == value["failedCurrentAdmissionCommit"]
            and prepared["source"]["preparationPredecessor"]["commit"] == value["failedCurrentAdmissionCommit"]
            and prepared["source"]["preparationPredecessor"]["tree"] == value["failedCurrentAdmissionTree"]
            and prepared["source"]["preparationPredecessor"]["parent"] == value["failedLifetimeCommit"]
            and prepared["source"]["failedLifetimeTree"] == value["failedLifetimeTree"]
            and prepared["source"]["failedSDKAdmissionCommit"] == value["failedSDKAdmissionCommit"]
            and prepared["source"]["failedSDKAdmissionTree"] == value["failedSDKAdmissionTree"]
            and prepared["source"]["sourceBaseCommit"] == value["sourceBaseCommit"]
            and prepared["source"]["sourceBaseTree"] == value["sourceBaseTree"]
            and prepared["source"]["shippingCommit"] == value["shippingCommit"]
            and prepared["source"]["shippingTree"] == value["shippingTree"],
            "The focused phase must inherit the exact closed current preparation")
    require(cfg["path"] == "Packages/HanlinPlatform" and cfg["expectedTests"] == 5
            and cfg["status"] == "SOURCE_QUALIFIED_RUNTIME_NOT_RUN"
            and isinstance(cfg["filter"], str) and cfg["filter"],
            "The exact current-contract test selection is not bound")
    outputs = dict(prepared["generatedSourceOutputs"])
    before = fixed_sources(original, value, owner, "composition-before-lifetime", outputs)
    test_source = (ROOT / cfg["testSource"]["path"]).read_text()
    require(re.findall(r"@Test\s+func\s+([A-Za-z_]\w*)\(", test_source) == cfg["methods"]
            and '@Suite("Current ScriptWidget preparation lifetime", .serialized)' in test_source,
            "Selected method declarations or named suite differ from the whole authenticated source")
    original_lock = (ROOT / PLATFORM_LOCK).read_bytes()
    require(len(original_lock) == cfg["lock"]["bytes"]
            and hashlib.sha256(original_lock).hexdigest() == cfg["lock"]["sha256"],
            "Original HanlinPlatform lock changed before genuine resolution")
    before_lock = original.put(evidence / "lifetime-package-lock.before.original.json", original_lock)
    resolution = owner.run(["swift", "package", "--package-path", "Packages/HanlinPlatform", "resolve"],
                           "original-current-lifetime-package-resolution", 1200)
    resolved_raw = (ROOT / PLATFORM_LOCK).read_bytes()
    resolved = json.loads(resolved_raw)
    require(set(resolved) == {"version", "pins", "originHash"} and resolved["version"] == 3
            and len(resolved["pins"]) == len(cfg["resolvedPins"]) == 6
            and len({row["identity"] for row in resolved["pins"]}) == 6
            and {row["identity"]: row for row in resolved["pins"]} ==
                {row["identity"]: row for row in cfg["resolvedPins"]}
            and re.fullmatch(r"[0-9a-f]{64}", resolved["originHash"]),
            "Genuine focused-package resolution changed the exact six dependency pins")
    after_lock = original.put(evidence / "lifetime-package-lock.after.original.json", resolved_raw)
    outputs[PLATFORM_LOCK] = file_identity(ROOT / PLATFORM_LOCK, 1024**2, owner)
    test_log = owner.run(["swift", "test", "--package-path", "Packages/HanlinPlatform",
                          "--filter", cfg["filter"]],
                         "original-current-lifetime-five", 1200)
    tests = lifetime_results(test_log.read_text(), cfg["methods"], cfg["suiteDisplayName"])
    require((ROOT / PLATFORM_LOCK).read_bytes() == resolved_raw,
            "Focused-package lock changed after genuine resolution")
    after = fixed_sources(original, value, owner, "composition-after-lifetime", outputs)
    return {"source": prepared["source"], "sourceBefore": before, "sourceAfter": after,
            "resolveCommandLog": original.record(resolution), "testCommandLog": original.record(test_log),
            "packageLockBefore": before_lock, "packageLockAfter": after_lock,
            "tests": tests, "generatedSourceOutputs": outputs,
            "acceptedEarlier17Plus1Replayed": False,
            "releaseBehavior": "The separately reviewed DEBUG-only test seam is absent from Release."}


def observed_owner(original, value, evidence, phase, started):
    for path in (OBSERVED_OWNER, DESCENDANT_MONITOR, LIFETIME_REUSE_HELPER):
        expected = value["fixedSources"][path]
        actual = original.record(ROOT / path)
        require({key: actual[key] for key in ("bytes", "sha256")} == expected,
                "The exact qualified ownership/reuse source changed: " + path)
    selected = original.module(ROOT / OBSERVED_OWNER, "composition_observed_owner")
    require(selected.ROOT == ROOT and selected.ACTIVE_SECONDS == original.ACTIVE_SECONDS
            and selected.LIVE_FLOOR == original.LIVE_FLOOR and selected.LOG_CAP == original.LOG_CAP,
            "Observed owner must preserve the original root, clock, free-space and log bounds")
    return selected.Owner(evidence, phase, started)


def run_observed(original, value, owner, evidence, argv, label, seconds):
    require(label in ("original-xcode-package-resolution", "original-current-cross-product3")
            and getattr(owner, "diagnostic_descendants", None) is None,
            "Only the actual resolver/paired command may attach this one ownership observer")
    expected = value["fixedSources"][DESCENDANT_MONITOR]
    actual = original.record(ROOT / DESCENDANT_MONITOR)
    require({key: actual[key] for key in ("bytes", "sha256")} == expected,
            "Witnessed ownership source changed")
    monitor = original.module(ROOT / DESCENDANT_MONITOR, "composition_descendants_" + label.replace("-", "_"))
    owner.diagnostic_descendants = monitor.DescendantMonitor(
        evidence / ("composition-paired-" + label + ".descendants.jsonl"), live=owner.live)
    try:
        return owner.run(argv, label, seconds)
    finally:
        owner.diagnostic_descendants = None


def reuse_lifetime(original, value, owner, evidence, prepared):
    expected = value["fixedSources"][LIFETIME_REUSE_HELPER]
    actual = original.record(ROOT / LIFETIME_REUSE_HELPER)
    require({key: actual[key] for key in ("bytes", "sha256")} == expected,
            "Unmodified-five admission source changed")
    helper = original.module(ROOT / LIFETIME_REUSE_HELPER, "composition_unmodified_five")
    return helper.adopt(original, value, owner, evidence, prepared, sys.modules[__name__])


def resolve_dependencies(original, value, owner, evidence):
    before = (ROOT / LOCK).read_bytes()
    expected_original = value["fixedSources"][LOCK]
    require(len(before) == expected_original["bytes"]
            and hashlib.sha256(before).hexdigest() == expected_original["sha256"],
            "The original committed lock changed before genuine resolution")
    original.put(evidence / "composition-lock.before.original.json", before)
    run_observed(original, value, owner, evidence,
              ["xcodebuild", "-resolvePackageDependencies", "-project", "AI_HLY.xcodeproj",
               "-scheme", "HanlinMiniApps", "-clonedSourcePackagesDirPath", str(ROOT / "build/SourcePackages")],
              "original-xcode-package-resolution", 1200)
    raw = (ROOT / LOCK).read_bytes()
    resolved = json.loads(raw)
    require(len(resolved["pins"]) == len(value["expectedResolvedPins"])
            and len({row["identity"] for row in resolved["pins"]}) == len(resolved["pins"]),
            "Resolved package pin count or uniqueness differs")
    require({row["identity"]: row for row in resolved["pins"]} ==
            {row["identity"]: row for row in value["expectedResolvedPins"]},
            "Genuine resolver produced an unreviewed dependency pin")
    require(isinstance(resolved.get("originHash"), str) and len(resolved["originHash"]) == 64,
            "Original resolver originHash is missing")
    reuse = original.module(ROOT / LIFETIME_REUSE_HELPER, "composition_six_pin_join")
    original.json_put(evidence / "composition-lifetime-full-graph-join.json",
                      reuse.join_full_dependency_graph(value, raw))
    return original.put(evidence / "composition-lock.after.original.json", raw)


def paired(original, value, owner, evidence, prepared):
    producer = json.loads((evidence / "host-sdk-producer.json").read_text())
    require(producer["status"] == "VERIFIED_HOST_SDK" and producer["sourceCommit"] == os.environ["GITHUB_SHA"]
            and producer["hostTests"]["status"] == "REUSED_VERIFIED_COMPLETED_HOST441_PASS"
            and producer["hostTests"]["executedCurrentHostTests"] is False
            and producer["hostTests"]["origin"] == value["preparationEvidenceReuse"]["completedHostReuse"]["origin"]
            and producer["hostTests"]["currentSourceCommit"] == os.environ["GITHUB_SHA"],
            "Current input-qualified producer with explicit completed441 Host execution identity is required")
    reference = prepared["nativePublication"]
    require(original.record(reference["path"]) == reference, "Current native publication proof changed")
    publication = json.loads(Path(reference["path"]).read_text())
    require(publication["status"] == "VERIFIED_CURRENT_HOST_PUBLICATION_AND_NATIVE19_REUSE"
            and publication["sourceCommit"] == producer["sourceCommit"]
            and publication["runID"] == os.environ["GITHUB_RUN_ID"]
            and publication["publicationOrigin"] == value["preparationEvidenceReuse"]["origin"]
            and publication["publicationExecutedHere"] is True
            and publication["currentHostRefresh"]["regeneratedArchiveTargets"] == ["HanlinNodeHostSupport"]
            and len(publication["currentHostRefresh"]["reusedArchiveTargets"]) == 19
            and publication["frameworkConstructionRequested"] is False,
            "Current original-installer adoption and unchanged publication origin are required")
    catalog_ref = publication["publishedCatalog"]
    require(original.record(catalog_ref["path"]) == catalog_ref
            and producer["nativeCatalog"]["sha256"] == catalog_ref["sha256"],
            "Current producer/native catalog binding differs")
    require(original.record(ROOT / "AI_HLY/RuntimeHostResources.zip")["sha256"] ==
            producer["shippingHostArchive"]["sha256"], "Current shipping Host changed")
    lock = resolve_dependencies(original, value, owner, evidence)
    before = fixed_sources(original, value, owner, "composition-before-paired",
                           prepared["generatedSourceOutputs"], lock)
    execution_error = None
    try:
        run_observed(original, value, owner, evidence,
                     ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],
                  "original-current-cross-product3", 9000)
    except Exception as error:
        execution_error = error
    # Export a genuinely built MiniApps product even if a later paired UI gate
    # failed. The original failed receipt stays literal and is never promoted.
    paired_command = owner.rows[-1]
    if (not paired_command.get("closed") or paired_command.get("signals")
            or paired_command.get("descendantClosure", {}).get("closed") is not True
            or paired_command.get("descendantClosure", {}).get("failures") != []):
        if execution_error is not None:
            raise execution_error
        raise ValueError("The paired owner must close before source readback or export")
    try:
        acceptance_path = evidence / "paired-product/acceptance.json"
        if not acceptance_path.is_file():
            if execution_error is not None:
                raise execution_error
            raise ValueError("The actual original paired receipt is absent")
        acceptance = json.loads(acceptance_path.read_text())
        require(original.record(ROOT / LOCK)["sha256"] == lock["sha256"],
                "Dependency lock changed after the exact original resolver gate")
        after = fixed_sources(original, value, owner, "composition-after-paired",
                              prepared["generatedSourceOutputs"], lock)
        companion = None
        if acceptance.get("mini_build") == "EXECUTED_PASS":
            binding = original.json_put(evidence / "composition-companion-export-binding.json",
                {"schemaVersion": 1, "originKind": "paired-product",
                 "runID": os.environ["GITHUB_RUN_ID"], "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
                 "source": prepared["source"], "sourceBefore": before, "sourceAfter": after,
                 "resolvedLock": lock,
                 "pairedOwnerCommand": original.record(evidence /
                     "composition-paired-original-current-cross-product3.command.json")})
            environment = dict(os.environ, SPLIT_EVIDENCE=str(evidence / "paired-product"),
                               SPLIT_PAIRED_EXPORT_BINDING=binding["path"])
            try:
                owner.run(["python3", "-B", COMPANION_EXPORTER], "original-companion-export",
                          300, environment=environment)
                manifest_path = evidence / "paired-product/producer-manifest.json"
                manifest = json.loads(manifest_path.read_text())
                require(manifest["producer_origin"] == "paired-product"
                        and manifest["producer_sha"] == os.environ["GITHUB_SHA"]
                        and manifest["run_id"] == os.environ["GITHUB_RUN_ID"]
                        and manifest["build_status"] == "EXECUTED_PASS"
                        and manifest["native_acceptance_status"] == acceptance["status"]
                        and manifest["complete_sdk_inputs"]["files"] == 1025
                        and manifest["paired_origin"]["binding"] == binding,
                        "The actual companion export origin differs")
                companion = {"manifest": original.record(manifest_path),
                    "archive": original.record(evidence / "paired-product/HanlinMiniApps-simulator.zip"),
                    "rawPairedBuildReceipt": original.record(evidence / "paired-product/producer-build-receipt.json"),
                    "sourceIdentity": original.record(evidence / "paired-product/producer-source-identity.json"),
                    "originKind": "paired-product", "standaloneNativeAcceptance": "NOT_RUN"}
                original.json_put(evidence / "composition-companion-export.json", companion)
            except Exception as export_error:
                original.json_put(evidence / "composition-companion-export-failure.json",
                    {"status": "FAIL", "type": type(export_error).__name__, "message": str(export_error),
                     "originalPairedReceipt": original.record(acceptance_path),
                     "pairedAggregateStatus": acceptance["status"]})
                if execution_error is not None:
                    raise execution_error from export_error
                raise
    except Exception as secondary_error:
        if execution_error is not None and secondary_error is not execution_error:
            raise execution_error from secondary_error
        raise
    if execution_error is not None:
        raise execution_error
    summary = acceptance["summary"]
    require(acceptance["status"] == "EXECUTED_PASS" and acceptance["ui"] == "EXECUTED_PASS"
            and summary["passedTests"] == 3 and summary.get("failedTests", 0) == 0
            and summary.get("skippedTests", 0) == 0, "Original paired3 acceptance remains incomplete")
    require(companion is not None, "A passing current paired route must retain its actual companion archive")
    return {"originalAcceptance": original.record(acceptance_path), "resolvedLock": lock,
            "sourceBefore": before, "sourceAfter": after, "companionProduct": companion,
            "scope": "Original paired3 and one export of its actual MiniApps build; no standalone, device or other UI acceptance."}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("phase", choices=("restore", "lifetime-reuse", "paired"))
    args = parser.parse_args()
    original = original_route()
    evidence = original.evidence_root()
    evidence.mkdir(parents=True, exist_ok=True)
    started = float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"])
    require(0 <= time.time() - started < original.ACTIVE_SECONDS, "Original finite job clock expired")
    owner = original.Owner(evidence, "composition-" + args.phase, started)
    result = {"schemaVersion": 1, "phase": args.phase, "status": "RUNNING",
              "startedUnix": started, "commands": owner.rows, "failure": None,
              "maximumDirectOwnerCalls": PHASE_MAX_DIRECT_CALLS[args.phase],
              "originalPerOwnerCallCap": 80, "allKnownGroupsClosed": False}
    try:
        value = load_inputs(original)
        if args.phase in ("restore", "paired"):
            owner = observed_owner(original, value, evidence, "composition-" + args.phase, started)
            result["commands"] = owner.rows
        if args.phase == "restore":
            result["prepared"] = restore_preparation(original, value, owner, evidence)
            result["status"] = "PASS_COMPLETED_HOST441_AND_CURRENT_PREPARATION"
        else:
            preparation_path = evidence / "composition-restore.receipt.json"
            prior = json.loads(preparation_path.read_text())
            require(prior["status"] == "PASS_COMPLETED_HOST441_AND_CURRENT_PREPARATION" and prior["allKnownGroupsClosed"]
                    and prior["witnessedDescendantsClosed"] is True
                    and prior["startedUnix"] == started,
                    "Actual current owner closure and explicit original preparation adoption are required")
            result["preparationOriginal"] = original.record(preparation_path)
            if args.phase == "lifetime-reuse":
                result["lifetime"] = reuse_lifetime(original, value, owner, evidence, prior["prepared"])
                result["status"] = "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"
            else:
                lifetime_path = evidence / "composition-lifetime.receipt.json"
                focused = json.loads(lifetime_path.read_text())
                require(focused["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"
                        and focused["lifetime"]["status"] == focused["status"]
                        and focused["lifetime"]["origin"] == value["unmodifiedFiveReuse"]["origin"]
                        and focused["lifetime"]["testsExecutedHere"] == 0
                        and focused["lifetime"]["focusedResolverExecutedHere"] is False
                        and focused["allKnownGroupsClosed"] and focused["startedUnix"] == started
                        and focused["preparationOriginal"] == result["preparationOriginal"]
                        and focused["lifetime"]["source"] == prior["prepared"]["source"]
                        and focused["lifetime"]["tests"]["tests"] == 5
                        and focused["lifetime"]["tests"]["passed"] == 5
                        and focused["lifetime"]["tests"]["failed"] == 0
                        and focused["lifetime"]["tests"]["skipped"] == 0,
                        "The exact accepted unmodified five methods and closed current admission owner are required")
                result["lifetimeOriginal"] = original.record(lifetime_path)
                prepared = dict(prior["prepared"])
                prepared["generatedSourceOutputs"] = focused["lifetime"]["generatedSourceOutputs"]
                result["paired"] = paired(original, value, owner, evidence, prepared)
                result["status"] = "PASS_ORIGINAL_CURRENT_CROSS_PRODUCT_RUNNER"
        require(len(owner.rows) <= PHASE_MAX_DIRECT_CALLS[args.phase],
                "The reviewed direct Owner.run count was exceeded")
    except BaseException as error:
        result["status"] = "FAIL"
        result["failure"] = {"type": type(error).__name__, "message": str(error)}
    finally:
        result["finishedUnix"] = time.time()
        result["freeAfter"] = shutil.disk_usage(ROOT).free
        result["directOwnerCalls"] = len(owner.rows)
        result["allKnownGroupsClosed"] = all(row["closed"] for row in owner.rows)
        result["totalDirectOwnerCalls"] = len(owner.rows)
        observed = [row["descendantClosure"] for row in owner.rows if "descendantClosure" in row]
        expected_observed = {"restore": 1, "lifetime-reuse": 0, "paired": 2}[args.phase]
        result["witnessedDescendantsClosed"] = (len(observed) == expected_observed and
            all(row["closed"] is True and row["failures"] == [] for row in observed))
        result["unobservedDescendantClosureClaimed"] = False
        reference = original.json_put(evidence / ("composition-" + ("lifetime" if args.phase == "lifetime-reuse" else args.phase) + ".receipt.json"), result)
        print(json.dumps({"status": result["status"], "receipt": reference,
                          "allKnownGroupsClosed": result["allKnownGroupsClosed"]}), flush=True)
    if (result["status"] == "FAIL" or not result["allKnownGroupsClosed"]
            or not result["witnessedDescendantsClosed"]):
        raise SystemExit(1)

# Versioned activation. Historical phases above are deliberately left intact.
class MetadataV1Owner:
    """Fresh13+1 guard reads; the original direct80/aggregate82 ceilings stay."""
    def __init__(self, original, value, evidence, started):
        self.helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_v1_owner_helpers")
        self.helper.metadata_v1_paired_history(value["metadataResourceActivationV1"])
        self.reuse_policy = self.helper.metadata_v1_full20_policy(value["metadataResourceActivationV1"])
        # The immutable historical policy stays intact. Only this versioned
        # owner selects the whole reviewed successor monitor source.
        selected = dict(value, fixedSources=dict(value["fixedSources"]))
        selected["fixedSources"][DESCENDANT_MONITOR] = dict(self.helper.METADATA_V1_HISTORY_MONITOR)
        self.original, self.value, self.evidence = original, selected, evidence
        self.raw = observed_owner(original, selected, evidence, "composition-metadata-v1", started)
        self.rows, self.guard_children, self.labels = self.raw.rows, 0, set()
        self.guard_audits = []

    def live(self):
        self.raw.live()

    @property
    def diagnostic_descendants(self):
        return getattr(self.raw, "diagnostic_descendants", None)

    @diagnostic_descendants.setter
    def diagnostic_descendants(self, value):
        self.raw.diagnostic_descendants = value

    def run(self, argv, label, seconds, *, child_debit=0, **kwargs):
        route = self.reuse_policy["accounting"]
        require(len(self.rows) < route["maximumDirectCalls"]
                and label == route["orderedDirectLabels"][len(self.rows)]
                and child_debit == route["guardChildren"].get(label, 0),
                "Only the ordered38 original/adoption calls and fresh13+1 guard reads are admitted")
        self.helper.metadata_v1_budget(len(self.rows), self.guard_children, 1 + child_debit)
        require(label not in self.labels, "No command may be silently retried in this route")
        self.labels.add(label)
        self.guard_children += child_debit
        guard_row = None
        if child_debit:
            guard_row = {"label": label, "reservedChildren": child_debit, "observedAudit": None}
            self.guard_audits.append(guard_row)
        expected = self.value["fixedSources"][DESCENDANT_MONITOR]
        require({k: self.original.record(ROOT / DESCENDANT_MONITOR)[k] for k in ("bytes", "sha256")} == expected,
                "The source-pinned versioned descendant monitor changed")
        own_monitor = self.diagnostic_descendants is None
        history = self.helper.metadata_v1_command_history(
            self.value["metadataResourceActivationV1"], argv, label, seconds)
        require(history is None or own_monitor, "The original paired command must own its finite monitor")
        if own_monitor:
            monitor = self.original.module(ROOT / DESCENDANT_MONITOR, "metadata_v1_descendants_" + str(len(self.rows)))
            self.raw.diagnostic_descendants = monitor.DescendantMonitor(
                self.evidence / ("metadata-v1-" + label + ".descendants.jsonl"),
                live=self.live, history_policy=history)
        try:
            return self.raw.run(argv, label, seconds, **kwargs)
        finally:
            if own_monitor:
                self.raw.diagnostic_descendants = None
            if guard_row is not None:
                audit_name = {
                    "original-host151-sdk404-admission": "metadata-v1-host-command-audit.json",
                    "immutable-d16-full-catalog-qualification": "metadata-v1-qualifier-command-audit.json",
                    "original-companion-export": "metadata-v1-companion-command-audit.json",
                }[label]
                try:
                    path = self.evidence / audit_name
                    require(path.stat().st_size <= 1024**2 and not path.is_symlink(), "Bounded actual child audit required")
                    audit = json.loads(path.read_text())
                    require(audit["maximumChildren"] == child_debit
                            and audit["commandInvocationCount"] == len(audit["commands"]) <= child_debit,
                            "Actual guard child audit exceeds its reservation")
                    guard_row["observedAudit"] = {"reference": self.original.record(path), "value": audit}
                except Exception as error:
                    guard_row["observationError"] = str(error)

    def scoped(self, root, role):
        parent = self
        class Scope:
            evidence = parent.evidence
            def live(self):
                parent.live()
            def run(self, argv, label, seconds, **kwargs):
                require("cwd" not in kwargs, "Scoped original command cannot change its source role")
                return parent.run(argv, role + "-" + label, seconds, cwd=root, **kwargs)
        return Scope()



def metadata_v1_projection(value, policy, original, owner):
    """Select the reviewed finite source delta; never mutate the historical spec."""
    projected = json.loads(json.dumps(value))
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_v1_projection_helpers")
    correction = helper.metadata_v1_consumer_correction(value["metadataResourceActivationV1"])
    consumer = correction["path"]
    originals = [row for row in value["outsideSourceRows"] if row["path"] == consumer]
    require(len(originals) == 1
            and not any(row["path"] == consumer for row in value["sharedSourceRows"])
            and {key: originals[0][key] for key in helper.IDENTITY_KEYS} == correction["before"],
            "The historical consumer row must retain its exact original whole source")
    changes = (set(helper.METADATA_V1_CONTROL_PATHS) | set(helper.METADATA_V1_SUCCESSOR_PATHS)
               | set(policy["repairFiles"]))
    for name in changes:
        row = file_identity(ROOT / name, 4 * 1024**2, owner)
        if name == consumer:
            require({key: row[key] for key in helper.IDENTITY_KEYS} == correction["after"],
                    "The current consumer must equal its exact corrected whole source")
        if name in policy["repairFiles"]:
            require(row["sha256"] == policy["repairFiles"][name]["afterSHA256"],
                    "The accepted whole 5e78 repair changed")
        if name in projected["fixedSources"]:
            projected["fixedSources"][name] = {key: row[key] for key in ("bytes", "sha256")}
        for collection in ("sharedSourceRows", "outsideSourceRows"):
            for selected in projected[collection]:
                if selected["path"] == name:
                    selected.update({key: row[key] for key in ("bytes", "sha256", "gitBlob", "mode")})
    return projected


def metadata_v1_census(original, value, owner, label, generated=None, lock=None):
    # The original complete1882 census still verifies physical bytes against Git.
    proof = fixed_sources(original, value, owner, label, generated, lock)
    cfg = value["metadataResourceActivationV1"]
    additional = {}
    for name, pin in cfg["payloadQualificationFiles"].items():
        observed = file_identity(ROOT / name, 4 * 1024**2, owner)
        require({k: observed[k] for k in ("bytes", "sha256")} == pin,
                "Immutable d16 qualification source changed in the control checkout")
        additional[name] = observed
    original.json_put(owner.evidence / (label + "-payload-source.json"), additional)
    return proof


def metadata_v1_copy_tree(source, destination, owner):
    """Copy only an original-installer-managed root, retaining its exact modes."""
    source, destination = Path(source), Path(destination)
    require(source.resolve() == source and not source.is_symlink()
            and destination.resolve(strict=False) == destination
            and not destination.exists() and not destination.is_symlink(),
            "Prepared native copies require physical, absent, nonaliased roots")
    owner.live()
    destination.parent.mkdir(parents=True, exist_ok=True)
    if source.is_dir():
        shutil.copytree(source, destination, symlinks=True)
    else:
        shutil.copy2(source, destination, follow_symlinks=False)
    owner.live()


def metadata_v1_stage_host(original, value, owner, roots, custody):
    cfg = value["preparationEvidenceReuse"]["completedHostReuse"]
    held = custody / "runtime-host/RuntimeHostResources.zip"
    metadata_path = custody / "runtime-host/host-metadata.json"
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_v1_stage_helpers")
    helper.checked(held, cfg["hostArchive"], cfg["hostArchive"]["bytes"])
    helper.checked(metadata_path, cfg["originalMemberPins"]["runtime-host/host-metadata.json"])
    staged = {}
    for role, root in roots.items():
        if role == "payload":
            continue
        evidence = root / "build/app-split-evidence"
        evidence.mkdir(parents=True, exist_ok=True)
        rows = []
        with zipfile.ZipFile(held) as packed:
            for name, pin in cfg["packedDocumentPins"].items():
                body = packed.read("MiniAppSDK/" + name)
                require({"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()} ==
                        {key: pin[key] for key in ("bytes", "sha256")}, "Genuine packed document differs")
                before = file_identity(root / name, 8 * 1024**2, owner)
                copy_original_file(original, owner, root / name,
                    evidence / "metadata-v1-retained-documents" / name, 8 * 1024**2)
                supplied = evidence / "metadata-v1-original-documents" / name
                original.put(supplied, body)
                os.chmod(supplied, 0o755 if pin["mode"] == "100755" else 0o644)
                rows.append(copy_original_file(original, owner, supplied, root / name,
                                                8 * 1024**2, replacement=before))
        for source, relative in ((held, "build/runtime-host/RuntimeHostResources.zip"),
                                 (metadata_path, "build/runtime-host/host-metadata.json")):
            rows.append(copy_original_file(original, owner, source, root / relative, 128 * 1024**2))
        # Host admission reads the shipping copy before the final native install.
        # The real installer later takes ownership; preserve this temporary copy first.
        if role == "control":
            rows.append(copy_original_file(original, owner, held,
                root / "AI_HLY/RuntimeHostResources.zip", 128 * 1024**2))
        staged[role] = rows
    return original.json_put(owner.evidence / "metadata-v1-host-document-copies.json", staged)


def metadata_v1_current_host_sources(host, value, owner):
    require(host["currentSourceCommit"] == os.environ["GITHUB_SHA"], "Host adoption belongs to another control")
    for name, pin in host["currentSourceBinding"]["sourceInputs"].items():
        actual = file_identity(ROOT / name, 8 * 1024**2, owner)
        require({k: actual[k] for k in ("bytes", "sha256")} == pin,
                "A freshly admitted Host input changed before the consumer")
    selected = value["preparationEvidenceReuse"]["completedHostReuse"]
    with zipfile.ZipFile(ROOT / "AI_HLY/RuntimeHostResources.zip") as packed:
        manifest = json.loads(packed.read("MiniAppSDK/miniapp-sdk.json"))
    require(manifest["inputSHA256"] == selected["sdkInputSHA256"]
            and len(manifest["sourceInputs"]) == 404, "Whole original SDK404 manifest differs")
    for row in manifest["sourceInputs"]:
        require(file_identity(ROOT / row["path"], 8 * 1024**2, owner)["sha256"] == row["sha256"],
                "A genuine packed SDK input changed before the consumer")
    return {"hostInputs": 151, "sdkInputs": 404, "status": "FRESH_PHYSICAL_INPUTS_STILL_EQUAL",
            "testsExecuted": 0}


def metadata_v1_reuse_five(original, value, owner, evidence, source, census, host_admission, swift):
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_v1_five_helpers")
    reuse = original.module(ROOT / LIFETIME_REUSE_HELPER, "metadata_v1_original_five_reader")
    cfg = reuse.configuration(value)
    destination = evidence / "unmodified-five-originals"
    read = reuse.original_reader(destination, cfg, helper)
    receipt, snapshot, tests = reuse.verify_originals(value, cfg, read, lifetime_results)
    streams = host_admission["originalRuntimeStreams"]
    compiler = helper.system_compiler_identity()
    runtime = reuse.join_runtime(receipt, read, swift.read_bytes(),
        helper.checked(streams["sw_vers"]["path"], streams["sw_vers"]),
        helper.checked(streams["xcodebuild"]["path"], streams["xcodebuild"]), compiler)
    source_join = reuse.join_source(value, snapshot, json.loads(Path(census["path"]).read_text()))
    raw = helper.checked(ROOT / PLATFORM_LOCK, value["lifetimePackage"]["lock"])
    require(raw == reuse.reference(read, receipt["resolvedLock"]), "Current six-pin resolver output changed")
    lock = original.put(evidence / "lifetime-package-lock.after.original.json", raw)
    result = {"status": "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS", "source": source,
        "origin": cfg["origin"], "testsExecutedHere": 0, "focusedResolverExecutedHere": False,
        "tests": tests, "sourceJoin": source_join, "runtimeJoin": runtime,
        "packageLockAfter": lock,
        "acceptedOriginalResolvedLock": original.record(destination / "Package.resolved.after-resolve.original"),
        "compiledProductsReused": False, "automaticTestFallback": False,
        "custodyOrigin": {"runID": "46748436404", "runAttempt": "2", "overall": "FAIL"}}
    return original.json_put(evidence / "composition-lifetime.receipt.json",
        {"schema": helper.METADATA_V1_SCHEMA, "status": result["status"], "lifetime": result,
         "allKnownGroupsClosed": all(row["closed"] for row in owner.rows),
         "historicalSourceIdentitiesRewritten": False})


def metadata_v1_export_context(original, value, owner, roots, host, native, *, expected=None):
    """Bind the whole original export input domain; only four prepared docs differ."""
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_v1_export_context_helpers")
    paths = helper.metadata_v1_paths(roots)
    require(paths["control"] == ROOT, "The original current control role changed")
    cfg = value["metadataResourceActivationV1"]
    scope = cfg["exportSourceContext"]
    completed = value["preparationEvidenceReuse"]["completedHostReuse"]
    documents = completed["packedDocumentPins"]
    entrypoints = {"Scripts/SDK/native_artifacts.py", "Scripts/Runtime/runtime_host_archive.py",
                   "Scripts/MiniApps/stage-sdk.mjs"}
    require(scope["schema"] == helper.METADATA_V1_EXPORT_CONTEXT_REVISION
            and scope["rootRole"] == "prepared" and scope["immutablePayloadRootRole"] == "payload"
            and cfg["payload"]["commit"] == helper.METADATA_V1_PAYLOAD
            and cfg["payload"]["tree"] == helper.METADATA_V1_PAYLOAD_TREE
            and scope["hostSourceFiles"] == 151 and scope["sdkSourceFiles"] == 404
            and scope["nativeInputFiles"] == len(native.INPUTS) == 16
            and scope["completeInputFiles"] == 559
            and set(documents) == set(native.PREPARED_SDK_DOCUMENTS)
            == set(scope["exactPreparedDocumentDifferences"]) and len(documents) == 4
            and set(scope["sourceFilePins"]) == set(native.INPUTS) | entrypoints,
            "Only the complete reviewed d16 exporter input domain is admitted")
    require(host["status"] == "REUSED_VERIFIED_COMPLETED_HOST441_PASS"
            and host["currentSourceBinding"]["sourceCommit"] == os.environ["GITHUB_SHA"],
            "The genuine current Host admission is required before export")
    host_inputs = host["currentSourceBinding"]["sourceInputs"]
    require(len(host_inputs) == 151, "Complete original Host151 inputs required")
    archive = paths["prepared"] / "AI_HLY/RuntimeHostResources.zip"
    require(archive.resolve(strict=True) == archive, "Prepared Host archive alias is forbidden")
    archive_identity = file_identity(archive, 128 * 1024**2, owner)
    require({key: archive_identity[key] for key in ("bytes", "sha256")} ==
            {key: completed["hostArchive"][key] for key in ("bytes", "sha256")},
            "Prepared archive must be the whole genuine admitted Host")
    with zipfile.ZipFile(archive) as packed:
        manifest_info = packed.getinfo("MiniAppSDK/miniapp-sdk.json")
        require(manifest_info.file_size <= 8 * 1024**2, "Bounded whole original SDK manifest required")
        sdk = json.loads(packed.read(manifest_info))
    inputs = sdk["sourceInputs"]
    require(isinstance(inputs, list) and len(inputs) == 404
            and all(set(row) == {"path", "sha256"} and isinstance(row["path"], str)
                    and re.fullmatch(r"[0-9a-f]{64}", row["sha256"]) for row in inputs)
            and len({row["path"] for row in inputs}) == 404
            and hashlib.sha256(json.dumps(inputs, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()
                == sdk["inputSHA256"] == completed["sdkInputSHA256"],
            "The complete original SDK404 inventory and digest must remain exact")
    sdk_inputs = {row["path"]: row["sha256"] for row in inputs}
    names = set(host_inputs) | set(sdk_inputs) | set(scope["sourceFilePins"])
    require(len(names) == 559 and set(documents).issubset(sdk_inputs),
            "The whole exporter source domain must contain exactly 559 files")
    preimages = {row["path"]: row for group in ("sharedSourceRows", "outsideSourceRows")
                 for row in value[group] if row["path"] in documents}
    require(set(preimages) == set(documents), "All four clean d16 document preimages are required")
    fields = ("bytes", "sha256", "gitBlob", "mode")
    records, differences = {}, []
    for name in sorted(names):
        relative = Path(name)
        require(not relative.is_absolute() and relative.as_posix() == name
                and all(part not in ("", ".", "..") for part in relative.parts),
                "Invalid exporter source path")
        observed = {}
        for role in ("payload", "prepared"):
            path = paths[role] / name
            require(path.resolve(strict=True) == path, "Exporter source parent alias is forbidden")
            observed[role] = file_identity(path, 8 * 1024**2, owner)
        clean, prepared = observed["payload"], observed["prepared"]
        if name in documents:
            require({key: clean[key] for key in ("bytes", "gitBlob", "mode")} ==
                    {key: preimages[name][key] for key in ("bytes", "gitBlob", "mode")}
                    and {key: prepared[key] for key in fields} ==
                    {key: documents[name][key] for key in fields},
                    "Only the four exact genuine document overlays are permitted")
        else:
            require(all(clean[key] == prepared[key] for key in fields),
                    "A non-document exporter input differs from immutable d16: " + name)
        if any(clean[key] != prepared[key] for key in fields):
            differences.append(name)
        if name in sdk_inputs:
            require(prepared["sha256"] == sdk_inputs[name], "Prepared SDK source input differs: " + name)
        if name in host_inputs:
            require({key: prepared[key] for key in ("bytes", "sha256")} == host_inputs[name],
                    "Prepared Host input differs from the current genuine admission: " + name)
        if name in scope["sourceFilePins"]:
            require({key: clean[key] for key in fields} == scope["sourceFilePins"][name],
                    "Original exporter, validator or native input pin differs: " + name)
        records[name] = observed
    require(set(differences) == set(documents), "The source-context delta must be exactly four documents")
    proof = {"schema": scope["schema"], "sourceRole": "prepared",
             "immutablePayloadRole": "payload", "expectedPayloadCommit": helper.METADATA_V1_PAYLOAD,
             "expectedPayloadTree": helper.METADATA_V1_PAYLOAD_TREE,
             "roots": {role: str(path) for role, path in paths.items()},
             "hostArchive": archive_identity, "sdkInputSHA256": sdk["inputSHA256"],
             "exactPreparedDocumentDifferences": sorted(differences), "files": records,
             "nativeInputSHA256": {name: records[name]["prepared"]["sha256"] for name in native.INPUTS},
             "processesStartedByThisGuard": 0,
             "originalCompleteFingerprintStillRequired": True}
    if expected is not None:
        require(proof == expected, "Exporter source context changed during the original export")
    return proof


def metadata_v1_adopt_full20(original, value, owner, evidence, private, roots, source, host, native):
    """Adopt the actual completed d2d payload; never replay its producer."""
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_v1_full20_reuse_helpers")
    reuse = helper.metadata_v1_full20_policy(value["metadataResourceActivationV1"])
    origin, pin, published = reuse["origin"], reuse["artifact"], reuse["publication"]
    api = "repos/davidpovarsky/hanlin-ai/"
    run_path = owner.run(["gh", "api", api + "actions/runs/46833284586/attempts/1"],
                         "d2d-run-original", 60)
    job_path = owner.run(["gh", "api", api + "actions/jobs/143295416820"], "d2d-job-original", 60)
    artifact_path = owner.run(["gh", "api", api + "actions/artifacts/15584906909"],
                              "d2d-artifact-original", 60)
    run, job, artifact = [json.loads(path.read_text()) for path in (run_path, job_path, artifact_path)]
    helper.metadata_v1_full20_metadata(run, job, artifact, reuse)
    archive = private / "app-split-46833284586.original.zip"
    owner.run(["gh", "api", api + "actions/artifacts/15584906909/zip"],
              "d2d-artifact-zip", 600, binary=archive, maximum=pin["bytes"])
    custody_root = evidence / "metadata-v1-d2d-originals"
    custody = helper.metadata_v1_extract_full20(archive, custody_root, reuse)
    custody_ref = original.json_put(evidence / "metadata-v1-full20-reuse-custody.json", custody)
    originals = helper.metadata_v1_full20_originals(custody_root, reuse)
    held = custody_root / "app-split-evidence"
    new_assets = held / "metadata-v1-prepared-native"
    new_catalog_path = new_assets / "native-artifacts.json"
    published_catalog = native.load_catalog(new_catalog_path)
    release_path = owner.run(["gh", "api", api + "releases/465961092"],
                             "d2d-full20-release-current", 60)
    require(release_path.stat().st_size <= 1024**2, "Bounded existing publication metadata required")
    release = json.loads(release_path.read_text())
    helper.metadata_v1_full20_release(release, published_catalog, reuse)
    readback = evidence / "metadata-v1-full20-catalog-readback.original.json"
    owner.run(["gh", "api", "-H", "Accept: application/octet-stream",
               api + "releases/assets/821170037"], "d2d-full20-catalog-readback", 600,
              binary=readback, maximum=published["catalogBytes"])
    require(helper.checked(readback, {"bytes": published["catalogBytes"],
                "sha256": published["catalogSHA256"]}) == new_catalog_path.read_bytes(),
            "Fresh published catalog bytes must equal the complete original artifact member")
    native.verify(published_catalog, new_assets)
    prepared_copy = evidence / "metadata-v1-catalog.prepared.original.json"
    copy_original_file(original, owner, held / "metadata-v1-catalog.prepared.original.json",
                       prepared_copy, 1024**2)
    prepared_catalog = native.load_catalog(prepared_copy)
    roles = helper.metadata_v1_catalog_roles(prepared_catalog, published_catalog, source)
    # Fresh physical source verification uses the exact admitted Host and four
    # document overlays. No generator/exporter is invoked in this source role.
    metadata_v1_copy_tree(roots["prepared"] / "build/runtime-host/RuntimeHostResources.zip",
                         roots["prepared"] / "AI_HLY/RuntimeHostResources.zip", owner)
    context = metadata_v1_export_context(original, value, owner, roots, host, native)
    context_before = original.json_put(evidence / "metadata-v1-reuse-source.before.json", context)
    source_join = helper.metadata_v1_full20_source_join(context, originals, roots["payload"], host, value)
    after = metadata_v1_export_context(original, value, owner, roots, host, native, expected=context)
    context_after = original.json_put(evidence / "metadata-v1-reuse-source.after.json", after)
    cache = private / "reused-full20-native-cache"
    require(not cache.exists() and not cache.is_symlink(), "Fresh isolated full20 cache required")
    cache.mkdir(mode=0o700)
    for row in published_catalog["artifacts"] + published_catalog["supportArtifacts"]:
        os.link(new_assets / row["archive"], cache / (row["checksum"] + "-" + row["archive"]))
    qualification_log = held / "composition-metadata-v1-immutable-d16-full-catalog-qualification.log"
    return {"assets": new_assets, "catalogPath": new_catalog_path, "preparedCopy": prepared_copy,
        "catalog": published_catalog, "qualified": originals["qualification"], "roles": roles,
        "qualificationLog": qualification_log, "cache": cache,
        "oldGuard": originals["literalOldGuard"]["originalReference"],
        "contextReferences": {"before": context_before, "after": context_after},
        "originalBeforePaired": originals["beforePaired"],
        "adoption": {"schema": helper.METADATA_V1_FULL20_REUSE,
            "status": "REUSED_COMPLETED_D2D_FULL20_PENDING_CURRENT_INSTALL",
            "currentConsumerSource": source, "origin": origin, "originalOverall": "FAIL",
            "originalPublication": original.record(held / "metadata-v1-current-native-publication.json"),
            "originalQualification": original.record(qualification_log), "originalCustody": custody_ref,
            "literalOldGuardReferenceEnvelope": original.record(held / "metadata-v1-literal-original-wrapper-guard.json"),
            "literalOldGuardBodyRecovered": False,
            "freshRelease": original.record(release_path), "freshCatalogReadback": original.record(readback),
            "currentWholeSourceJoin": source_join, "sourceContexts": {"before": context_before, "after": context_after},
            "producerExecutedHere": False, "metadataGeneratorExecutedHere": False,
            "qualifierExecutedHere": False, "assetPublicationExecutedHere": False,
            "reusedQualifierGitCommandsNotStarted": 6, "miniAppBinaryReused": False,
            "currentPaired3": "NOT_RUN", "currentCompanion1025": "NOT_RUN"}}


def metadata_v1_execute(original, value, owner, evidence):
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_v1_execution_helpers")
    cfg = value["metadataResourceActivationV1"]
    helper.metadata_v1_accounting(cfg)
    inputs = json.loads(os.environ.get("SDK06_ORIGINAL_INPUTS", "{}"))
    require(inputs.get("metadata_resource_requalification_v1") is True
            and inputs.get("paired_product_acceptance") is True
            and inputs.get("paired_test_scope") == "sdk_mini_composition_cross_product"
            and inputs.get("metadata_resource_control_sha") == os.environ.get("GITHUB_SHA")
            and all(inputs.get(key) is False for key in ("prepare_miniapps_registration",
                "audit_release_resources", "signing_preflight_only", "signed_release_archives",
                "unsigned_release_archives")),
            "Versioned activation cannot fall through to a different original workflow scope")
    require(sys.platform == "darwin" and platform.machine() == "arm64"
            and sys.version_info >= (3, 12)
            and os.environ.get("DEVELOPER_DIR") == "/Applications/Xcode_27.2.app/Contents/Developer"
            and os.environ.get("SDK06_METADATA_RESOURCES_V1") == "1"
            and os.environ.get("SDK06_METADATA_CONTROL_SHA") == os.environ["GITHUB_SHA"]
            and os.environ.get("SDK06_METADATA_ACCOUNTING_REVISION") == helper.METADATA_V1_ACCOUNTING_REVISION
            and os.environ.get("SDK06_METADATA_EXPORT_CONTEXT_REVISION") == helper.METADATA_V1_EXPORT_CONTEXT_REVISION
            and os.environ.get("SDK06_DESCENDANT_HISTORY_REVISION") == helper.METADATA_V1_HISTORY_REVISION
            and os.environ.get("SDK06_FULL20_REUSE_REVISION") == helper.METADATA_V1_FULL20_REUSE
            and os.environ.get("PAIRED_TEST_SCOPE") == "cross_product"
            and os.environ.get("HANLIN_RUN_LONG_JOBS") == "1"
            and os.environ.get("HOST_PROOF_MODE") == "host441-completed-reuse-v1"
            and os.environ.get("HOST_PROOF_RUN_ID", "") == ""
            and os.environ.get("FOREGROUND_PROOF_RUN_ID", "") == ""
            and os.environ.get("PAIRED_PROOF_REUSE_REQUIRED") == "false",
            "Only the explicitly selected original compatible runtime/control is admitted")
    require(shutil.disk_usage(ROOT).free >= cfg["limits"]["admissionBytes"],
            "Original 35,582,036,122-byte admission is unavailable")
    initial = owner.run(helper.metadata_v1_identity_arguments(),
        "control-source-identity", 30).read_text().splitlines()
    changes = owner.run(["git", "diff", "--no-renames", "--name-status", helper.METADATA_V1_SUCCESSOR_BASE, "HEAD"],
                        "control-source-delta", 30).read_text().splitlines()
    source = helper.metadata_v1_identity(initial, changes, os.environ["SDK06_METADATA_CONTROL_SHA"])
    source.update(sourceBaseCommit=value["sourceBaseCommit"], sourceBaseTree=value["sourceBaseTree"])
    require(not owner.run(["git", "status", "--porcelain=v1", "--untracked-files=normal"],
                          "control-source-clean", 30).read_bytes().strip(),
            "Activation requires a fresh clean control checkout")
    qualifier = original.module(ROOT / "Scripts/ProductSplit/sdk06_metadata_resources_v1.py",
                                "metadata_v1_immutable_qualifier_helpers")
    policy = qualifier.load_policy()
    projected = metadata_v1_projection(value, policy, original, owner)
    before = metadata_v1_census(original, projected, owner, "metadata-v1-initial")
    private = Path(os.environ["RUNNER_TEMP"]).resolve() / (
        "hanlin-sdk06-metadata-v1-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"])
    require(not private.exists() and not private.is_symlink(), "An absent isolated activation root is required")
    private.mkdir(mode=0o700)
    roots = {"control": ROOT}
    for role, head in (("payload", helper.METADATA_V1_PAYLOAD),
                       ("prepared", helper.METADATA_V1_PAYLOAD), ("donor", helper.METADATA_V1_DONOR)):
        roots[role] = private / role
        owner.run(["git", "worktree", "add", "--detach", str(roots[role]), head],
                  "create-" + role + "-worktree", 60)
    helper.metadata_v1_paths(roots)
    payload_value = json.loads((roots["payload"] / "Scripts/ProductSplit/sdk_mini_composition_inputs.json").read_text())
    require({k: v for k, v in value.items() if k != "metadataResourceActivationV1"} == payload_value,
            "Historical source policy was changed instead of explicitly versioned")
    original.json_put(evidence / "metadata-v1-source-roles.json",
        {"source": source, "roots": {k: str(v) for k, v in roots.items()},
         "initialCensus": before, "v1QualifierRunsOnlyFrom": str(roots["payload"])})
    api = "repos/davidpovarsky/hanlin-ai/"
    run_raw = owner.run(["gh", "api", api + "actions/runs/46748436404/attempts/2"], "bfdf-run-original", 60)
    job_raw = owner.run(["gh", "api", api + "actions/jobs/143022635395"], "bfdf-job-original", 60)
    artifact_raw = owner.run(["gh", "api", api + "actions/artifacts/15547028031"], "bfdf-artifact-original", 60)
    run, job, artifact = [json.loads(path.read_text()) for path in (run_raw, job_raw, artifact_raw)]
    require(run["id"] == 46748436404 and run["run_attempt"] == 2 and run["workflow_id"] == 419196373
            and run["head_sha"] == source["donorCommit"] and run["status"] == "completed"
            and run["conclusion"] == "failure" and job["id"] == 143022635395
            and job["run_id"] == run["id"] and job["head_sha"] == run["head_sha"]
            and job["status"] == "completed" and job["conclusion"] == "failure"
            and artifact["id"] == cfg["artifact"]["id"] and artifact["name"] == cfg["artifact"]["name"]
            and artifact["size_in_bytes"] == cfg["artifact"]["bytes"] and artifact["expired"] is False
            and artifact["digest"] == "sha256:" + cfg["artifact"]["sha256"]
            and artifact["workflow_run"]["id"] == run["id"]
            and artifact["workflow_run"]["head_sha"] == run["head_sha"],
            "The literal original failed run/job and exact artifact are required")
    old_zip = private / "app-split-46748436404.original.zip"
    owner.run(["gh", "api", api + "actions/artifacts/15547028031/zip"], "bfdf-artifact-zip", 600,
              binary=old_zip, maximum=cfg["artifact"]["bytes"])
    custody_root = private / "original-custody"
    custody = helper.metadata_v1_extract(old_zip, custody_root, cfg)
    original.json_put(evidence / "metadata-v1-original-custody.json", custody)
    def held(name):
        return custody_root / "app-split-evidence" / name
    restore = json.loads(held("composition-restore.receipt.json").read_text())
    lifetime = json.loads(held("composition-lifetime.receipt.json").read_text())
    old_producer = json.loads(held("host-sdk-producer.json").read_text())
    adoption = helper.metadata_v1_original_preparation(restore, lifetime, old_producer)
    original.json_put(evidence / "metadata-v1-donor-phase-adoption.json", adoption)
    for name in ("host441-original-46464161362-2", "unmodified-five-originals"):
        metadata_v1_copy_tree(held(name), evidence / name, owner)
    metadata_v1_stage_host(original, value, owner, roots, custody_root)
    original.json_put(evidence / "metadata-v1-host-context.json", {"source": source, "custody": custody})
    host_log = owner.run(["python3", "-B", PREPARATION_REUSE_HELPER, "metadata-v1-host-admit"],
                        "original-host151-sdk404-admission", 600, child_debit=13)
    host_admission = json.loads(host_log.read_text())
    require(len(host_admission["actualChildCommands"]) == 13, "Original Host admission accounting absent")
    host = host_admission["host"]
    original.json_put(evidence / "metadata-v1-current-host-admission.json", host_admission)
    swift = owner.run(["/usr/bin/swiftc", "--version"], "original-current-swift-version", 30)
    native = original.module(ROOT / "Scripts/SDK/native_artifacts.py", "metadata_v1_original_native_exporter")
    reused = metadata_v1_adopt_full20(original, value, owner, evidence, private, roots, source, host, native)
    new_assets, new_catalog_path, prepared_copy = reused["assets"], reused["catalogPath"], reused["preparedCopy"]
    published_catalog, qualified, roles = reused["catalog"], reused["qualified"], reused["roles"]
    cache, qualification_log, old_guard = reused["cache"], reused["qualificationLog"], reused["oldGuard"]
    # The early actual Host proof used a byte-identical temporary shipping copy.
    # Preserve it so the unchanged installer sees a genuinely unmanaged-absent target.
    shipping = ROOT / "AI_HLY/RuntimeHostResources.zip"
    require(original.record(shipping)["sha256"] == host["currentArchive"]["sha256"], "Early original Host changed")
    shipping.rename(evidence / "metadata-v1-preinstall-host.original.zip")
    tracked_control = original.TrackedNativeInputs(owner, evidence, published_catalog, new_assets, native)
    for path in tracked_control.roots:
        tracked_control.preserve(path)
    preserve_generated_support(original, owner, evidence, published_catalog)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(new_catalog_path),
               "--root", str(ROOT), "--cache", str(cache)], "original-full20-final-consumer-install", 1200)
    tracked_control.installed()
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify-source", "--catalog", str(new_catalog_path),
               "--root", str(ROOT)], "original-final-consumer-source-verify", 120)
    installed_support = qualifier.verify_installed_support(ROOT, qualified["support"], policy)
    signed = sorted(row["target"] for row in published_catalog["artifacts"]
                    if (ROOT / row["installPath"] / "_CodeSignature/CodeResources").is_file())
    require(signed == cfg["signedTargets"] and len(signed) == 10, "Original signed framework inventory differs")
    signatures = original.verify_native_signatures(owner, ROOT, published_catalog, "metadata-v1-original-signatures")
    generated, fixtures = generate_current_fixtures(original, owner, evidence)
    for name in GENERATED_DOCUMENTS:
        generated[name] = file_identity(ROOT / name, 8 * 1024**2, owner)
    for row in original.TRACKED_NATIVE_INPUTS:
        generated[row["path"]] = file_identity(ROOT / row["path"], 1024**2, owner)
    expected_outputs = restore["prepared"]["generatedSourceOutputs"]
    require(set(generated) == set(expected_outputs) and all(
        {k: generated[name][k] for k in helper.IDENTITY_KEYS} ==
        {k: expected_outputs[name][k] for k in helper.IDENTITY_KEYS} for name in generated),
        "Original generated documents, native leaves and fixtures must remain exact")
    original.put(ROOT / "Config.xcconfig", original.CONFIG)
    # Restore the genuine focused lock without re-running its six-pin resolve.
    focused_raw = helper.checked(evidence / "unmodified-five-originals/Package.resolved.after-resolve.original",
                                 value["lifetimePackage"]["lock"])
    lock_path = ROOT / PLATFORM_LOCK
    if lock_path.read_bytes() != focused_raw:
        before_lock = file_identity(lock_path, 1024**2, owner)
        copy_original_file(original, owner, lock_path, evidence / "metadata-v1-platform-lock.before.original", 1024**2)
        supplied = evidence / "metadata-v1-platform-lock.accepted.original"
        original.put(supplied, focused_raw)
        copy_original_file(original, owner, supplied, lock_path, 1024**2, replacement=before_lock)
    generated[PLATFORM_LOCK] = file_identity(lock_path, 1024**2, owner)
    lock = resolve_dependencies(original, projected, owner, evidence)
    before_paired = metadata_v1_census(original, projected, owner, "composition-before-paired", generated, lock)
    metadata_v1_current_host_sources(host, value, owner)
    lifetime_ref = metadata_v1_reuse_five(original, value, owner, evidence, source, before_paired, host_admission, swift)
    prepared_join = helper.metadata_v1_full20_prepared_join(
        json.loads(Path(before_paired["path"]).read_text()), reused["originalBeforePaired"], cfg)
    reuse_proof = original.json_put(evidence / "metadata-v1-full20-reuse.json",
        {**reused["adoption"], "status": "REUSED_COMPLETED_D2D_FULL20_CURRENT_INSTALL_VERIFIED",
         "preparedSourceJoin": prepared_join, "currentBeforePaired": before_paired,
         "freshInstalledSupport": installed_support, "freshSignatures": signatures})
    native_proof = original.json_put(evidence / "metadata-v1-current-native-publication.json",
        {"schema": helper.METADATA_V1_SCHEMA, "status": "QUALIFIED_FULL20_REUSED_AND_INSTALLED",
         "source": source, "roles": roles, "preparedCatalog": original.record(prepared_copy),
         "publishedCatalog": original.record(new_catalog_path), "qualification": original.record(qualification_log),
         "literalOldGuard": old_guard, "installedSupport": installed_support,
         "exportSourceContext": reused["contextReferences"], "full20Reuse": reuse_proof,
         "signatures": signatures, "originalDonor": adoption["origin"],
         "nativeTestsExecutedByPreparation": 0, "pairedAcceptance": "NOT_RUN"})
    original.json_put(evidence / "host-sdk-producer.json", {"schemaVersion": 1,
        "status": "VERIFIED_HOST_SDK", "sourceCommit": source["commit"], "sourceTree": source["tree"],
        "runID": os.environ["GITHUB_RUN_ID"], "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
        "hostTests": host, "shippingHostArchive": original.record(ROOT / "AI_HLY/RuntimeHostResources.zip"),
        "nativeCatalog": original.record(new_catalog_path), "nativeQualification": native_proof,
        "payloadSourceCommit": helper.METADATA_V1_PAYLOAD, "compiledCompanionProduct": "NOT_RUN"})
    failure = None
    try:
        owner.run(["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],
                  "original-current-cross-product3", 9000)
    except Exception as error:
        failure = error
    command = owner.rows[-1]
    require(command["closed"] and command["signals"] == []
            and command.get("descendantClosure", {}).get("closed") is True
            and command["descendantClosure"]["failures"] == [],
            "The genuine paired owner must close before post-build source readback")
    acceptance_path = evidence / "paired-product/acceptance.json"
    if not acceptance_path.is_file():
        if failure is not None:
            raise failure
        raise ValueError("Original paired acceptance was not produced; remains NOT_RUN")
    acceptance = json.loads(acceptance_path.read_text())
    after_paired = metadata_v1_census(original, projected, owner, "composition-after-paired", generated, lock)
    metadata_v1_current_host_sources(host, value, owner)
    companion = None
    if acceptance.get("mini_build") == "EXECUTED_PASS":
        binding = original.json_put(evidence / "composition-companion-export-binding.json",
            {"schemaVersion": 1, "activationSchema": helper.METADATA_V1_SCHEMA, "originKind": "paired-product",
             "runID": os.environ["GITHUB_RUN_ID"], "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
             "source": source, "sourceBefore": before_paired, "sourceAfter": after_paired,
             "resolvedLock": lock, "nativeQualification": native_proof,
             "pairedOwnerCommand": original.record(evidence /
                 "composition-metadata-v1-original-current-cross-product3.command.json")})
        try:
            owner.run(["python3", "-B", COMPANION_EXPORTER], "original-companion-export", 300, child_debit=1,
                environment=dict(os.environ, SPLIT_EVIDENCE=str(evidence / "paired-product"),
                                 SPLIT_PAIRED_EXPORT_BINDING=binding["path"]))
        except Exception as export_error:
            original.json_put(evidence / "metadata-v1-companion-export-failure.json",
                {"status": "FAIL", "reason": str(export_error),
                 "originalPairedReceipt": original.record(acceptance_path),
                 "pairedAggregateStatus": acceptance["status"]})
            if failure is not None:
                raise failure from export_error
            raise
        companion = original.record(evidence / "paired-product/producer-manifest.json")
        manifest = json.loads(Path(companion["path"]).read_text())
        require(manifest["producer_sha"] == source["commit"]
                and manifest["producer_origin"] == "paired-product"
                and manifest["native_acceptance_status"] == acceptance["status"]
                and manifest["complete_sdk_inputs"]["files"] == 1025,
                "Original companion export must preserve its actual build and acceptance origin")
    if failure is not None:
        raise failure
    summary = acceptance["summary"]
    require(acceptance["status"] == acceptance["ui"] == "EXECUTED_PASS"
            and summary["passedTests"] == 3 and summary.get("failedTests", 0) == 0
            and summary.get("skippedTests", 0) == 0 and companion is not None,
            "Only the actual original paired3 and companion export establish completion")
    return {"source": source, "nativePublication": native_proof, "hostAdmission": original.record(host_log),
            "lifetime": lifetime_ref, "fixtures": fixtures, "acceptance": original.record(acceptance_path),
            "companion": companion, "physicalDevice": "NOT_RUN", "signingOrAppRelease": "NOT_RUN"}


def metadata_v1_main():
    original = original_route()
    value = json.loads(SPEC.read_text())
    evidence = original.evidence_root(); evidence.mkdir(parents=True, exist_ok=True)
    started = float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"])
    require(0 <= time.time() - started < 12480, "The original finite clock is missing or expired")
    owner = MetadataV1Owner(original, value, evidence, started)
    result = {"schema": "hanlin-sdk06-metadata-resources-activation-v1", "status": "RUNNING",
              "startedUnix": started, "commands": owner.rows, "failure": None,
              "physicalDevice": "NOT_RUN", "signingOrAppRelease": "NOT_RUN"}
    try:
        result["completed"] = metadata_v1_execute(original, value, owner, evidence)
        require(len(owner.rows) == 38 and len(owner.guard_audits) == 2 and owner.guard_children == 14
            and all(row["observedAudit"] is not None
            and row["observedAudit"]["value"]["commandInvocationCount"] == row["reservedChildren"]
            and row["observedAudit"]["value"]["actualStartedChildren"] == row["reservedChildren"]
            and row["observedAudit"]["value"]["allStartedChildrenClosed"] for row in owner.guard_audits),
            "All38 actual calls and fresh13+1 guard children must close before success")
        result["status"] = "PASS_ORIGINAL_PAIRED3_AND_REUSED_FULL20_PAYLOAD"
    except BaseException as error:
        result["status"] = "FAIL"
        result["failure"] = {"type": type(error).__name__, "message": str(error)}
    finally:
        result.update(finishedUnix=time.time(), directOwnerCalls=len(owner.rows),
            guardChildCommandsReserved=owner.guard_children, guardCommandAudits=owner.guard_audits,
            observedStartedGuardChildren=sum(row["observedAudit"]["value"]["actualStartedChildren"]
                for row in owner.guard_audits if row["observedAudit"] is not None),
            guardAccountingComplete=all(row["observedAudit"] is not None for row in owner.guard_audits),
            maximumChargedCalls=len(owner.rows) + owner.guard_children,
            originalPerOwnerCallCap=80, reviewedAggregateCallCap=82,
            accountingRevision=owner.helper.METADATA_V1_ACCOUNTING_REVISION,
            historyRevision=owner.helper.METADATA_V1_HISTORY_REVISION,
            full20ReuseRevision=owner.helper.METADATA_V1_FULL20_REUSE,
            reusedQualifierGitCommandsNotStarted=6,
            maximumDirectOwnerCalls=38, maximumFreshGuardChildren=14, maximumFreshChargedCalls=52, allKnownGroupsClosed=all(row["closed"] for row in owner.rows),
            witnessedDescendantsClosed=all(row.get("descendantClosure", {}).get("closed") is True
                and row["descendantClosure"]["failures"] == [] for row in owner.rows),
            unobservedDescendantClosureClaimed=False, freeAfter=shutil.disk_usage(ROOT).free)
        reference = original.json_put(evidence / "metadata-v1-activation.receipt.json", result)
        print(json.dumps({"status": result["status"], "receipt": reference}), flush=True)
    if result["status"] == "FAIL" or not result["allKnownGroupsClosed"] or not result["witnessedDescendantsClosed"]:
        raise SystemExit(1)



class MetadataCurrentOwner(MetadataV1Owner):
    """One explicit 46-call producer route, 24 Host reads and one companion read."""
    def __init__(self, original, value, evidence, started):
        super().__init__(original, value, evidence, started)
        self.current_policy = self.helper.metadata_current_policy(value)

    def run(self, argv, label, seconds, *, child_debit=0, **kwargs):
        self.helper.metadata_current_schedule_step(self.current_policy, len(self.rows), label, seconds, child_debit)
        self.helper.metadata_current_budget(len(self.rows), self.guard_children, 1 + child_debit)
        require(label not in self.labels, "No current producer command may be silently retried")
        self.labels.add(label)
        self.guard_children += child_debit
        guard_row = None
        if child_debit:
            guard_row = {"label": label, "reservedChildren": child_debit, "observedAudit": None}
            self.guard_audits.append(guard_row)
        expected = self.value["fixedSources"][DESCENDANT_MONITOR]
        require({k: self.original.record(ROOT / DESCENDANT_MONITOR)[k] for k in ("bytes", "sha256")} == expected,
                "The original source-pinned descendant monitor changed")
        own_monitor = self.diagnostic_descendants is None
        history = self.helper.metadata_v1_command_history(
            self.value["metadataResourceActivationV1"], argv, label, seconds)
        require(history is None or own_monitor, "The original paired command must own its finite monitor")
        if own_monitor:
            monitor = self.original.module(ROOT / DESCENDANT_MONITOR, "metadata_current_descendants_" + str(len(self.rows)))
            self.raw.diagnostic_descendants = monitor.DescendantMonitor(
                self.evidence / ("metadata-current-" + label + ".descendants.jsonl"),
                live=self.live, history_policy=history)
        try:
            return self.raw.run(argv, label, seconds, **kwargs)
        finally:
            if own_monitor:
                self.raw.diagnostic_descendants = None
            if guard_row is not None:
                audit_name = {"current-original-host191-admission": "metadata-current-host-command-audit.json",
                              "original-companion-export": "metadata-v1-companion-command-audit.json"}[label]
                try:
                    path = self.evidence / audit_name
                    require(path.stat().st_size <= 1024**2 and not path.is_symlink(), "Bounded actual child audit required")
                    audit = json.loads(path.read_text())
                    require(audit["maximumChildren"] == child_debit
                            and audit["commandInvocationCount"] == len(audit["commands"]) <= child_debit,
                            "Actual current guard audit exceeds its exact reservation")
                    guard_row["observedAudit"] = {"reference": self.original.record(path), "value": audit}
                except Exception as error:
                    guard_row["observationError"] = str(error)


def metadata_current_source_context(original, value, owner, source, host, originals, native, payload_root):
    helper = owner.helper
    sdk = helper.metadata_current_host_sources(host, value)
    cfg = value["metadataResourceActivationV1"]
    host_inputs = host["currentSourceBinding"]["sourceInputs"]
    sdk_inputs = {row["path"]: row["sha256"] for row in sdk["sourceInputs"]}
    scope = cfg["exportSourceContext"]
    names = set(host_inputs) | set(sdk_inputs) | set(scope["sourceFilePins"])
    old = originals["context"]
    require(len(host_inputs) == 151 and len(sdk_inputs) == 404 and len(names) == 559
            and names == set(old["files"])
            and set(scope["sourceFilePins"]) == set(native.INPUTS) | {
                "Scripts/SDK/native_artifacts.py", "Scripts/Runtime/runtime_host_archive.py", "Scripts/MiniApps/stage-sdk.mjs"},
            "The complete current559 exporter source domain must remain exact")
    correction = helper.metadata_v1_consumer_correction(cfg)
    documents = host["preparedDocumentOutputs"]
    records = {}
    for name in sorted(names):
        relative = Path(name)
        require(not relative.is_absolute() and relative.as_posix() == name
                and all(part not in ("", ".", "..") for part in relative.parts), "Invalid current export source path")
        actual = file_identity(ROOT / name, 8 * 1024**2, owner)
        observed = {key: actual[key] for key in helper.IDENTITY_KEYS}
        before = {key: old["files"][name]["prepared"][key] for key in helper.IDENTITY_KEYS}
        if name == correction["path"]:
            require(before == correction["before"] and observed == correction["after"],
                    "The current export domain requires both exact adapter images")
        elif name in documents:
            require(observed == documents[name], "Current exporter documentation lost its genuine producer")
        else:
            require(observed == before, "An unrelated export input changed: " + name)
        if name in sdk_inputs:
            require(actual["sha256"] == sdk_inputs[name], "Current physical SDK source differs: " + name)
        if name in host_inputs:
            require({k: actual[k] for k in ("bytes", "sha256")} == host_inputs[name],
                    "Current physical Host source differs: " + name)
        if name in scope["sourceFilePins"]:
            require(observed == scope["sourceFilePins"][name], "Immutable native/exporter input changed: " + name)
        records[name] = actual
    qualification_inputs = originals["qualification"]["sourceProof"]["files"]
    require(len(qualification_inputs) == len({row["path"] for row in qualification_inputs}) == 28,
            "All original immutable qualifier inputs remain required")
    for row in qualification_inputs:
        helper.checked(Path(payload_root) / row["path"], row, max(row["bytes"], 1))
    inputs = {name: records[name]["sha256"] for name in native.INPUTS}
    require(inputs == originals["published"]["inputSHA256"], "Current native16 inputs differ from the qualified components")
    return {"schema": helper.METADATA_CURRENT_SCHEMA, "source": source,
            "files": records, "exportInputFiles": 559, "HostInputFiles": 151, "SDKInputFiles": 404,
            "sdkInputSHA256": sdk["inputSHA256"], "nativeInputSHA256": inputs,
            "currentHostArchive": host["currentArchive"], "currentDocumentation": documents,
            "currentConsumerCorrection": correction, "historicalPayloadSource": helper.METADATA_V1_PAYLOAD,
            "immutableQualifierFiles": 28, "oldFull20Overall": "FAIL",
            "qualifierExecutedHere": False, "frameworkConstructionRequested": False}


def metadata_current_adopt_components(original, value, owner, evidence, private, native):
    helper = owner.helper
    reuse = helper.metadata_v1_full20_policy(value["metadataResourceActivationV1"])
    api = "repos/davidpovarsky/hanlin-ai/"
    raw = [owner.run(["gh", "api", api + path], label, 60) for path, label in (
        ("actions/runs/46833284586/attempts/1", "d2d-run-original"),
        ("actions/jobs/143295416820", "d2d-job-original"),
        ("actions/artifacts/15584906909", "d2d-artifact-original"))]
    helper.metadata_v1_full20_metadata(*(json.loads(path.read_text()) for path in raw), reuse)
    archive = private / "app-split-46833284586.original.zip"
    owner.run(["gh", "api", api + "actions/artifacts/15584906909/zip"], "d2d-artifact-zip", 600,
              binary=archive, maximum=reuse["artifact"]["bytes"])
    custody_root = evidence / "metadata-v1-d2d-originals"
    custody = helper.metadata_v1_extract_full20(archive, custody_root, reuse)
    custody_ref = original.json_put(evidence / "metadata-current-historical-full20-custody.json", custody)
    originals = helper.metadata_v1_full20_originals(custody_root, reuse)
    assets = custody_root / "app-split-evidence/metadata-v1-prepared-native"
    catalog_path = assets / "native-artifacts.json"
    catalog = native.load_catalog(catalog_path)
    release_path = owner.run(["gh", "api", api + "releases/465961092"], "d2d-full20-release-current", 60)
    require(release_path.stat().st_size <= 1024**2, "Bounded original release metadata required")
    helper.metadata_v1_full20_release(json.loads(release_path.read_text()), catalog, reuse)
    readback = evidence / "metadata-current-d2d-catalog-readback.original.json"
    owner.run(["gh", "api", "-H", "Accept: application/octet-stream", api + "releases/assets/821170037"],
              "d2d-full20-catalog-readback", 600, binary=readback, maximum=reuse["publication"]["catalogBytes"])
    require(helper.checked(readback, {"bytes": reuse["publication"]["catalogBytes"],
            "sha256": reuse["publication"]["catalogSHA256"]}) == catalog_path.read_bytes(),
            "Literal original full20 catalog readback differs")
    native.verify(catalog, assets)
    return {"originals": originals, "assets": assets, "catalogPath": catalog_path,
            "catalog": catalog, "custody": custody_ref, "release": original.record(release_path),
            "catalogReadback": original.record(readback), "originalOverall": "FAIL"}


def metadata_current_checkpoint_host(original, owner, evidence, source):
    """Retain actual producer bytes before admission/export can fail."""
    command_path = evidence / "composition-metadata-v1-current-original-host191.command.json"
    command = json.loads(command_path.read_text())
    require(command == owner.rows[-1]
            and command["argv"] == ["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"]
            and command["exitCode"] == 0 and command["closed"] is True
            and command["signals"] == [] and command["descendantClosure"]["closed"] is True
            and command["descendantClosure"]["failures"] == [],
            "Only the genuine closed current Host producer may enter its output checkpoint")
    archive = ROOT / "build/runtime-host/RuntimeHostResources.zip"
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    metadata_body = owner.helper.checked(metadata_path, owner.helper.ref(metadata_path), 1024**2)
    metadata_value = json.loads(metadata_body)
    archive_identity = file_identity(archive, 128 * 1024**2, owner)
    require(archive_identity["sha256"] == metadata_value["archiveSha256"],
            "Actual producer archive and its original metadata disagree before checkpoint")
    executed_path = evidence / "host-test-evidence.json"
    executed = json.loads(owner.helper.checked(executed_path,
        owner.helper.ref(executed_path, 4 * 1024**2), 4 * 1024**2))
    binding = executed["currentSourceBinding"]
    require(executed["status"] == "EXECUTED_PASS" and executed["executedCurrentHostTests"] is True
            and binding["sourceCommit"] == source["commit"]
            and binding["sourceTree"] == source["tree"]
            and binding["runID"] == os.environ["GITHUB_RUN_ID"]
            and binding["runAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"],
            "Checkpoint must preserve the producer's actual source/run identity")
    retained = evidence / "consumer-host-refresh-v1/Host-for-export.original.zip"
    copy_proof = copy_original_file(original, owner, archive, retained, 128 * 1024**2)
    held_metadata = evidence / "consumer-host-refresh-v1/host-metadata.original.json"
    copy_original_file(original, owner, metadata_path, held_metadata, 1024**2)
    require(held_metadata.read_bytes() == metadata_body
            and file_identity(archive, 128 * 1024**2, owner) == archive_identity,
            "Original Host bytes changed during pre-export custody")
    logs = {}
    for name in ("host-tests-current.log", "package-lifecycle.log", "miniapp-cli-relocation.log"):
        path = evidence / name
        require(executed["currentLogs"][name]["path"] == path.relative_to(ROOT).as_posix(),
                "Original current Host log must already lie under always-retained evidence")
        owner.helper.checked(path, executed["currentLogs"][name], 128 * 1024**2)
        logs[name] = original.record(path)
    owner.helper.checked(evidence / "composition-metadata-v1-current-original-host191.log",
                         command["original"], 128 * 1024**2)
    value = {"schema": owner.helper.METADATA_CURRENT_SCHEMA,
        "status": "ORIGINAL_PRODUCER_OUTPUTS_CUSTODIED_BEFORE_ADMISSION_AND_EXPORT",
        "source": source, "origin": binding,
        "archive": original.record(retained), "archiveCopy": copy_proof,
        "originalMetadata": original.record(held_metadata),
        "originalCommand": original.record(command_path),
        "originalLog": command["original"], "originalEvidence": original.record(executed_path),
        "originalCurrentLogs": logs, "admissionStillRequired": True,
        "export": "NOT_RUN", "publication": "NOT_RUN", "historicalEvidenceRewritten": False}
    require(len(json.dumps(value).encode()) <= 1024**2, "Bounded producer checkpoint receipt required")
    return original.json_put(evidence / "metadata-current-host-checkpoint.json", value)


def metadata_current_restore_launchers(original, native, owner, evidence, adopted, cache):
    """Restore only exact d2d launcher members after original npm replaces them."""
    expected = json.loads(owner.current_policy["originalCatalog"]["body"])
    require(adopted["catalog"] == expected,
            "Launcher recovery requires the exact already-admitted original full20 catalog")
    rows = [row for row in expected["supportArtifacts"]
            if row["target"] == "HanlinNativeScriptHostSupport"]
    require(len(rows) == 1 and rows[0]["metadataTool"]["architecture"] == "arm64",
            "One original arm64 NativeScript support archive required")
    row = rows[0]
    archive = adopted["assets"] / row["archive"]
    archive_stat = archive.lstat()
    require(stat.S_ISREG(archive_stat.st_mode) and archive_stat.st_uid == os.geteuid()
            and archive_stat.st_nlink == 2 and 0 < archive_stat.st_size <= 16 * 1024**2
            and archive.absolute().resolve() == archive.absolute(),
            "Bounded original archive and exactly one owned cache link required")
    archive_metadata = metadata(archive_stat)
    archive_before = original.record(archive)
    cache_link = cache / (row["checksum"] + "-" + row["archive"])
    require(archive_before["bytes"] == row["bytes"]
            and archive_before["sha256"] == row["checksum"]
            and archive.lstat().st_nlink == 2
            and metadata(archive.lstat()) == metadata(cache_link.lstat()) == archive_metadata,
            "Original support and its one owned cache hardlink must retain their whole identity")
    prefix = "Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/"
    names = [prefix + leaf for leaf in
             ("build-step-metadata-generator.py", "build-step-metadata-generator-upstream.py")]
    require(all(name in row["installPaths"] for name in names),
            "Both original launcher paths must belong to the unchanged support record")
    source = ROOT / "Scripts/NativeScript/build-step-metadata-generator-wrapper.py"
    source_before = file_identity(source, 1024**2, owner)
    require(source_before["sha256"] == expected["inputSHA256"][source.relative_to(ROOT).as_posix()],
            "Current checked-in wrapper differs from the authentic catalog input")
    bodies, members = {}, {}
    with zipfile.ZipFile(archive) as packed:
        for name in names:
            candidates = [item for item in packed.infolist() if item.filename == row["root"] + "/" + name]
            require(len(candidates) == 1, "Original launcher member is ambiguous")
            item = candidates[0]
            mode = item.external_attr >> 16
            require(not item.is_dir() and not item.flag_bits & 1
                    and stat.S_IFMT(mode) in (0, stat.S_IFREG) and mode & 0o777 == 0o755
                    and 0 < item.file_size <= 1024**2,
                    "Original launcher must be a bounded regular executable")
            bodies[name] = packed.read(item)
            members[name] = {"member": item.filename, "crc32": item.CRC,
                             "externalAttr": item.external_attr}
    require(bodies[names[0]] == source.read_bytes()
            and b"HANLIN_METADATA_WRAPPER_V1" in bodies[names[0]]
            and b"HANLIN_METADATA_WRAPPER_V1" not in bodies[names[1]],
            "Exact original wrapper and genuine upstream bodies required")
    preimages = {}
    for index, name in enumerate(names):
        path = ROOT / name
        require(not path.is_symlink() and path.absolute().resolve(strict=False) == path.absolute(),
                "Launcher recovery refuses aliases")
        if path.exists():
            before = file_identity(path, 1024**2, owner)
            allowed = (bodies[names[0]], bodies[names[1]]) if index == 0 else (bodies[names[1]],)
            require(path.read_bytes() in allowed, "Unknown launcher preimage cannot be replaced")
            preimages[name] = before
        else:
            require(index == 1, "The original npm launcher is missing; do not synthesize its provenance")
            preimages[name] = None
    proof = []
    for name in names:
        held = evidence / "consumer-host-refresh-v1/native-launcher-originals" / Path(name).name
        require(not held.exists() and not held.is_symlink(), "Fresh original launcher custody required")
        original.put(held, bodies[name]); held.chmod(0o755)
        desired = file_identity(held, 1024**2, owner)
        before = preimages[name]
        changed = before is None or any(before[key] != desired[key]
                                       for key in ("bytes", "sha256", "gitBlob", "mode"))
        if changed:
            copy_original_file(original, owner, held, ROOT / name, 1024**2, replacement=before)
        after = file_identity(ROOT / name, 1024**2, owner)
        require(all(after[key] == desired[key] for key in ("bytes", "sha256", "gitBlob", "mode")),
                "Restored launcher does not equal its original whole member and mode")
        proof.append({"path": name, **members[name], "before": before, "after": after,
                      "restored": changed, "retained": original.record(held)})
    groups, provenance = native.support_paths(ROOT, ["TNSWidgets", "NSCWinterTC"])
    require(groups["HanlinNativeScriptHostSupport"] == row["installPaths"]
            and provenance == row["metadataTool"],
            "Unchanged original exporter guard refused recovered NativeScript support")
    require(original.record(archive) == archive_before
            and metadata(archive.lstat()) == metadata(cache_link.lstat()) == archive_metadata
            and file_identity(source, 1024**2, owner) == source_before,
            "Original support archive, cache identity or checked-in wrapper changed")
    value = {"schema": owner.helper.METADATA_CURRENT_SCHEMA,
        "status": "EXACT_ORIGINAL_D2D_LAUNCHERS_RESTORED_AFTER_NPM",
        "archive": original.record(archive), "catalog": original.record(adopted["catalogPath"]),
        "sourceWrapper": original.record(source), "metadataTool": provenance, "rows": proof,
        "originalExporterGuardRetained": True, "upstreamSynthesized": False,
        "nativeCompilationRequested": False, "extraOwnerOrGuardCommands": 0}
    require(len(json.dumps(value).encode()) <= 1024**2, "Bounded launcher recovery receipt required")
    return original.json_put(evidence / "metadata-current-native-launcher-recovery.json", value)



def metadata_current_publish_host(original, value, owner, evidence, private, source, native, adopted, roots, custody):
    helper, policy = owner.helper, owner.current_policy
    old, assets, originals = adopted["catalog"], adopted["assets"], adopted["originals"]
    tracked = original.TrackedNativeInputs(owner, evidence, old, assets, native)
    for root in tracked.roots:
        tracked.preserve(root)
    preserve_generated_support(original, owner, evidence, old)
    cache = private / "native-cache"; cache.mkdir(mode=0o700)
    for row in old["artifacts"] + old["supportArtifacts"]:
        os.link(assets / row["archive"], cache / (row["checksum"] + "-" + row["archive"]))
    selected = [row["target"] for row in old["artifacts"] if row["target"] != "NodeMobile"]
    require(len(selected) == 14, "Exactly fourteen non-Node framework targets are required")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(adopted["catalogPath"]),
        "--root", str(ROOT), "--cache", str(cache), "--targets", *selected],
        "original-current-nineteen-partial-install", 1200)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(adopted["catalogPath"]),
        "--root", str(ROOT), "--cache", str(cache), "--targets", "NodeMobile", "--without-host-support"],
        "original-current-node-native-only-install", 1200)
    partial_path = ROOT / ".hanlin-sdk/native-artifacts-installed.json"
    partial_raw = partial_path.read_bytes()
    partial = json.loads(partial_raw)
    expected = {name: row["checksum"] for row in old["artifacts"] + old["supportArtifacts"]
        if row["target"] != "HanlinNodeHostSupport"
        for name in ([row["installPath"]] if row["kind"] == "xcframework" else row["installPaths"])}
    require(partial["paths"] == expected and partial["releaseTag"] == old["releaseTag"],
            "The original partial installer must name exactly the nineteen unchanged archives")
    original.put(evidence / "consumer-host-refresh-v1/partial19-install.original.json", partial_raw)
    work = Path(os.environ["RUNNER_TEMP"]).resolve() / "hanlin-runtime-host"
    for path in (work, Path(str(work) + "-grammar-tools"), ROOT / "build/runtime-host", ROOT / "AI_HLY/RuntimeHostResources.zip"):
        require(not path.exists() and not path.is_symlink(), "Fresh original Host producer path already occupied")
    for name in policy["preparedDocumentationPaths"]:
        copy_original_file(original, owner, ROOT / name,
            evidence / "consumer-host-refresh-v1/before-current-generation" / name, 8 * 1024**2)
    completed = value["preparationEvidenceReuse"]["completedHostReuse"]
    held_host = custody / "runtime-host/RuntimeHostResources.zip"
    helper.checked(held_host, completed["hostArchive"], 128 * 1024**2)
    with zipfile.ZipFile(held_host) as packed:
        old_sdk = packed.read("MiniAppSDK/miniapp-sdk.json")
    require(len(old_sdk) == completed["sdkManifest"]["bytes"]
            and hashlib.sha256(old_sdk).hexdigest() == completed["sdkManifest"]["sha256"]
            and json.loads(old_sdk)["inputSHA256"] == originals["context"]["sdkInputSHA256"],
            "The real historical SDK manifest must join the authenticated d2d context")
    old_sdk_ref = original.put(evidence / "consumer-host-refresh-v1/miniapp-sdk.historical.original.json", old_sdk)
    environment = dict(os.environ, HOST_PROOF_MODE="host191-composition-v1", HOST_PROOF_RUN_ID="",
        FOREGROUND_PROOF_RUN_ID="", PAIRED_PROOF_REUSE_REQUIRED="false", HOST_PREREQUISITES_DEFERRED="false",
        GITHUB_WORKSPACE=str(ROOT), SPLIT_EVIDENCE=str(evidence))
    require(not environment.get("HANLIN_AUTHORING_TYPESCRIPT"), "The original default TypeScript producer is required")
    owner.run(["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"],
              "current-original-host191", 3600, environment=environment)
    copy_original_file(original, owner, ROOT / "build/runtime-host/RuntimeHostResources.zip",
                       ROOT / "AI_HLY/RuntimeHostResources.zip", 128 * 1024**2)
    checkpoint = metadata_current_checkpoint_host(original, owner, evidence, source)
    original.json_put(evidence / "metadata-current-host-context.json", {
        "schema": helper.METADATA_CURRENT_SCHEMA, "source": source,
        "historicalHost": originals["host"], "originalSDKManifest": old_sdk_ref,
        "historicalCustody": adopted["custody"]})
    host_log = owner.run(["python3", "-B", PREPARATION_REUSE_HELPER, "metadata-current-host-admit-v1"],
                        "current-original-host191-admission", 600, child_debit=24)
    host_admission = json.loads(host_log.read_text()); host = host_admission["host"]
    require(len(host_admission["actualChildCommands"]) == 24 and host["executedCurrentHostTests"] is True,
            "Actual original fresh Host24 accounting and199 execution are required")
    host_ref = original.json_put(evidence / "metadata-current-host-admission.json", host_admission)
    launcher_recovery = metadata_current_restore_launchers(original, native, owner, evidence, adopted, cache)
    checkpoint_value = json.loads(Path(checkpoint["path"]).read_text())
    require(helper.whole(checkpoint_value["archive"]["path"], 128 * 1024**2) ==
            {k: host["currentArchive"][k] for k in ("bytes", "sha256")},
            "Early actual Host checkpoint differs from original Host24 admission")
    before = metadata_current_source_context(original, value, owner, source, host, originals, native, roots["payload"])
    before_ref = original.json_put(evidence / "metadata-current-export-source.before.json", before)
    current_assets = evidence / "consumer-host-refresh-v1/prepared-native"
    require(not current_assets.exists() and not current_assets.is_symlink(), "Fresh full current export path required")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "export", "--root", str(ROOT),
               "--prepared-root", str(ROOT), "--output", str(current_assets)], "original-current-full20-export", 1200)
    catalog_path = current_assets / "native-artifacts.json"
    prepared_raw = catalog_path.read_bytes(); prepared = native.load_catalog(catalog_path)
    relation = helper.metadata_current_catalog_relation(adopted["catalogPath"].read_bytes(), prepared, source, policy)
    old_records = {row["target"]: row for row in old["artifacts"] + old["supportArtifacts"]}
    for row in prepared["artifacts"] + prepared["supportArtifacts"]:
        current = original.record(current_assets / row["archive"])
        require(current["bytes"] == row["bytes"] and current["sha256"] == row["checksum"], "Actual whole current archive differs")
        if row["target"] != "HanlinNodeHostSupport":
            prior = old_records[row["target"]]
            require(current["bytes"] == prior["bytes"] and current["sha256"] == prior["checksum"]
                    and original.record(assets / prior["archive"])["sha256"] == current["sha256"],
                    "One of the nineteen unchanged full archives differs")
    node = next(row for row in prepared["supportArtifacts"] if row["target"] == "HanlinNodeHostSupport")
    with zipfile.ZipFile(current_assets / node["archive"]) as packed:
        info = packed.getinfo("HanlinNodeHostSupport/AI_HLY/RuntimeHostResources.zip")
        require(info.file_size == host["currentArchive"]["bytes"], "New support does not contain the actual current Host")
        with packed.open(info) as stream:
            require(hashlib.file_digest(stream, "sha256").hexdigest() == host["currentArchive"]["sha256"],
                    "New support lost the genuine generated and tested Host archive")
    after = metadata_current_source_context(original, value, owner, source, host, originals, native, roots["payload"])
    require(before == after, "Current559 source changed during original full export")
    after_ref = original.json_put(evidence / "metadata-current-export-source.after.json", after)
    prepared_ref = original.put(evidence / "metadata-current-catalog.prepared.original.json", prepared_raw)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify", "--catalog", str(catalog_path),
               "--assets", str(current_assets)], "original-current-full20-verify", 600)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "publish", "--catalog", str(catalog_path),
               "--assets", str(current_assets)], "original-current-full20-publish", 1200)
    published = native.load_catalog(catalog_path)
    require(published["state"] == "published" and {k: v for k, v in published.items() if k != "state"} ==
            {k: v for k, v in prepared.items() if k != "state"}, "Original publication may change only catalog state")
    helper.metadata_current_catalog_relation(adopted["catalogPath"].read_bytes(), published, source, policy)
    api = "repos/davidpovarsky/hanlin-ai/"
    release_path = owner.run(["gh", "api", api + "releases/tags/" + published["releaseTag"]],
                            "fresh-full20-release-readback", 60)
    require(release_path.stat().st_size <= 1024**2, "Bounded current release metadata required")
    release = json.loads(release_path.read_text()); rows = release["assets"]
    wanted = {row["archive"]: (row["bytes"], "sha256:" + row["checksum"])
              for row in published["artifacts"] + published["supportArtifacts"]}
    catalog_ref = original.record(catalog_path)
    wanted["native-artifacts.json"] = (catalog_ref["bytes"], "sha256:" + catalog_ref["sha256"])
    require(release["tag_name"] == published["releaseTag"] and release["target_commitish"] == source["commit"]
            and release["draft"] is False and len(rows) == 21
            and {row["name"]: (row["size"], row["digest"]) for row in rows} == wanted,
            "Actual current immutable release membership or whole asset metadata differs")
    asset = next(row for row in rows if row["name"] == "native-artifacts.json")
    require(type(asset["id"]) is int and asset["id"] > 0, "Actual catalog asset ID required")
    readback = evidence / "metadata-current-catalog.published-readback.original.json"
    owner.run(["gh", "api", "-H", "Accept: application/octet-stream", api + "releases/assets/" + str(asset["id"])],
              "fresh-full20-catalog-readback", 600, binary=readback, maximum=MAX_CATALOG_BYTES)
    require(readback.read_bytes() == catalog_path.read_bytes(), "Independent whole current catalog readback differs")
    require(partial_path.read_bytes() == partial_raw, "The nineteen-input partial receipt changed during production")
    shipping = ROOT / "AI_HLY/RuntimeHostResources.zip"
    held = evidence / "consumer-host-refresh-v1/Host-for-export.original.zip"
    previous_shipping = private / "Host-before-final-install.original.zip"
    require(held.is_file() and not held.is_symlink()
            and not previous_shipping.exists() and not previous_shipping.is_symlink()
            and held.parent.stat().st_dev == shipping.stat().st_dev == private.stat().st_dev,
            "Early original Host custody and absent owned final-install backup are required")
    require(helper.whole(shipping, 128 * 1024**2) == helper.whole(held, 128 * 1024**2),
            "Shipping package differs from its always-retained original checkpoint")
    shipping.rename(previous_shipping)
    require(helper.whole(held, 128 * 1024**2) == {k: host["currentArchive"][k] for k in ("bytes", "sha256")},
            "Retained actual current Host export copy changed")
    new_cache = cache / (node["checksum"] + "-" + node["archive"])
    require(not new_cache.exists() and not new_cache.is_symlink(), "Current Host cache identity must be new")
    os.link(current_assets / node["archive"], new_cache)
    # Both preserved tracked roots belong to the nineteen unchanged archives.
    # Bind the original validator to the verified new catalog only after that
    # whole-archive relation and the literal old partial receipt have joined.
    for root in tracked.roots:
        expected_leaf = next(row for row in tracked.expected.values() if row["root"] == root)
        actual = [row for row in published["artifacts"] + published["supportArtifacts"]
            if root in ([row["installPath"]] if row["kind"] == "xcframework" else row["installPaths"])]
        require(len(actual) == 1 and actual[0]["checksum"] == expected_leaf["archiveSHA256"],
                "Preserved tracked-root archive cannot change during current catalog adoption")
    require(tracked.release_tag == old["releaseTag"], "Original tracked catalog identity changed")
    original.json_put(evidence / "metadata-current-tracked-catalog-transition.json", {
        "oldReleaseTag": tracked.release_tag, "newReleaseTag": published["releaseTag"],
        "originalPreflight": tracked.preflight, "verifiedNineteenOneRelation": relation,
        "oldPartialReceipt": original.record(evidence / "consumer-host-refresh-v1/partial19-install.original.json")})
    tracked.release_tag = published["releaseTag"]
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(catalog_path),
               "--root", str(ROOT), "--cache", str(cache)], "original-full20-final-consumer-install", 1200)
    installed = tracked.installed()
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify-source", "--catalog", str(catalog_path),
               "--root", str(ROOT)], "original-final-consumer-source-verify", 120)
    return {"host": host, "hostAdmission": host_admission, "hostAdmissionReference": host_ref,
        "hostCheckpoint": checkpoint, "nativeLauncherRecovery": launcher_recovery,
        "preparedCatalog": prepared_ref, "publishedCatalog": original.record(catalog_path),
        "catalog": published, "catalogRelation": relation, "sourceContext": {"before": before_ref, "after": after_ref},
        "freshRelease": original.record(release_path), "freshCatalogReadback": original.record(readback),
        "trackedPreservation": installed, "originals": originals, "historicalCustody": adopted["custody"],
        "historicalCatalog": original.record(adopted["catalogPath"]), "oldOverall": "FAIL"}


def metadata_current_execute(original, value, owner, evidence):
    helper = original.module(ROOT / PREPARATION_REUSE_HELPER, "metadata_current_execution_helpers")
    cfg = value["metadataResourceActivationV1"]
    current_policy = helper.metadata_current_policy(value)
    inputs = json.loads(os.environ.get("SDK06_ORIGINAL_INPUTS", "{}"))
    require(inputs.get("metadata_resource_requalification_v1") is True
            and inputs.get("paired_product_acceptance") is True
            and inputs.get("paired_test_scope") == "sdk_mini_composition_cross_product"
            and inputs.get("metadata_resource_control_sha") == os.environ.get("GITHUB_SHA")
            and all(inputs.get(key) is False for key in ("prepare_miniapps_registration",
                "audit_release_resources", "signing_preflight_only", "signed_release_archives",
                "unsigned_release_archives")),
            "Versioned activation cannot fall through to a different original workflow scope")
    require(sys.platform == "darwin" and platform.machine() == "arm64"
            and sys.version_info >= (3, 12)
            and os.environ.get("DEVELOPER_DIR") == "/Applications/Xcode_27.2.app/Contents/Developer"
            and os.environ.get("SDK06_METADATA_RESOURCES_V1") == "1"
            and os.environ.get("SDK06_METADATA_CONTROL_SHA") == os.environ["GITHUB_SHA"]
            and os.environ.get("SDK06_METADATA_ACCOUNTING_REVISION") == helper.METADATA_CURRENT_ACCOUNTING
            and os.environ.get("SDK06_CURRENT_HOST_REVISION") == helper.METADATA_CURRENT_SCHEMA
            and os.environ.get("SDK06_METADATA_EXPORT_CONTEXT_REVISION") == helper.METADATA_V1_EXPORT_CONTEXT_REVISION
            and os.environ.get("SDK06_DESCENDANT_HISTORY_REVISION") == helper.METADATA_V1_HISTORY_REVISION
            and os.environ.get("SDK06_FULL20_REUSE_REVISION") == helper.METADATA_V1_FULL20_REUSE
            and os.environ.get("PAIRED_TEST_SCOPE") == "cross_product"
            and os.environ.get("HANLIN_RUN_LONG_JOBS") == "1"
            and os.environ.get("HOST_PROOF_MODE") == "host191-composition-v1"
            and os.environ.get("HOST_PREREQUISITES_DEFERRED") == "false"
            and os.environ.get("HOST_PROOF_RUN_ID", "") == ""
            and os.environ.get("FOREGROUND_PROOF_RUN_ID", "") == ""
            and os.environ.get("PAIRED_PROOF_REUSE_REQUIRED") == "false",
            "Only the explicitly selected original compatible runtime/control is admitted")
    require(shutil.disk_usage(ROOT).free >= current_policy["limits"]["admissionBytes"],
            "The reviewed current Host disk forecast is unavailable at actual admission")
    initial = owner.run(helper.metadata_current_identity_arguments(),
        "control-source-identity", 30).read_text().splitlines()
    changes = owner.run(["git", "diff", "--no-renames", "--name-status", helper.METADATA_CURRENT_BASE, "HEAD"],
                        "control-source-delta", 30).read_text().splitlines()
    source = helper.metadata_current_identity(initial, changes, os.environ["SDK06_METADATA_CONTROL_SHA"])
    source.update(sourceBaseCommit=value["sourceBaseCommit"], sourceBaseTree=value["sourceBaseTree"])
    require(not owner.run(["git", "status", "--porcelain=v1", "--untracked-files=normal"],
                          "control-source-clean", 30).read_bytes().strip(),
            "Activation requires a fresh clean control checkout")
    qualifier = original.module(ROOT / "Scripts/ProductSplit/sdk06_metadata_resources_v1.py",
                                "metadata_v1_immutable_qualifier_helpers")
    policy = qualifier.load_policy()
    projected = metadata_v1_projection(value, policy, original, owner)
    before = metadata_v1_census(original, projected, owner, "metadata-current-initial")
    private = Path(os.environ["RUNNER_TEMP"]).resolve() / (
        "hanlin-sdk06-current-host-v1-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"])
    require(not private.exists() and not private.is_symlink(), "An absent isolated activation root is required")
    private.mkdir(mode=0o700)
    roots = {"control": ROOT}
    for role, head in (("payload", helper.METADATA_V1_PAYLOAD),
                       ("prepared", helper.METADATA_V1_PAYLOAD), ("donor", helper.METADATA_V1_DONOR)):
        roots[role] = private / role
        owner.run(["git", "worktree", "add", "--detach", str(roots[role]), head],
                  "create-" + role + "-worktree", 60)
    helper.metadata_v1_paths(roots)
    payload_value = json.loads((roots["payload"] / "Scripts/ProductSplit/sdk_mini_composition_inputs.json").read_text())
    require({k: v for k, v in value.items() if k != "metadataResourceActivationV1"} == payload_value,
            "Historical source policy was changed instead of explicitly versioned")
    original.json_put(evidence / "metadata-v1-source-roles.json",
        {"source": source, "roots": {k: str(v) for k, v in roots.items()},
         "initialCensus": before, "historicalV1QualifierSource": str(roots["payload"]), "qualifierExecutedHere": False})
    api = "repos/davidpovarsky/hanlin-ai/"
    run_raw = owner.run(["gh", "api", api + "actions/runs/46748436404/attempts/2"], "bfdf-run-original", 60)
    job_raw = owner.run(["gh", "api", api + "actions/jobs/143022635395"], "bfdf-job-original", 60)
    artifact_raw = owner.run(["gh", "api", api + "actions/artifacts/15547028031"], "bfdf-artifact-original", 60)
    run, job, artifact = [json.loads(path.read_text()) for path in (run_raw, job_raw, artifact_raw)]
    require(run["id"] == 46748436404 and run["run_attempt"] == 2 and run["workflow_id"] == 419196373
            and run["head_sha"] == source["donorCommit"] and run["status"] == "completed"
            and run["conclusion"] == "failure" and job["id"] == 143022635395
            and job["run_id"] == run["id"] and job["head_sha"] == run["head_sha"]
            and job["status"] == "completed" and job["conclusion"] == "failure"
            and artifact["id"] == cfg["artifact"]["id"] and artifact["name"] == cfg["artifact"]["name"]
            and artifact["size_in_bytes"] == cfg["artifact"]["bytes"] and artifact["expired"] is False
            and artifact["digest"] == "sha256:" + cfg["artifact"]["sha256"]
            and artifact["workflow_run"]["id"] == run["id"]
            and artifact["workflow_run"]["head_sha"] == run["head_sha"],
            "The literal original failed run/job and exact artifact are required")
    old_zip = private / "app-split-46748436404.original.zip"
    owner.run(["gh", "api", api + "actions/artifacts/15547028031/zip"], "bfdf-artifact-zip", 600,
              binary=old_zip, maximum=cfg["artifact"]["bytes"])
    custody_root = private / "original-custody"
    custody = helper.metadata_v1_extract(old_zip, custody_root, cfg)
    original.json_put(evidence / "metadata-v1-original-custody.json", custody)
    def held(name):
        return custody_root / "app-split-evidence" / name
    restore = json.loads(held("composition-restore.receipt.json").read_text())
    lifetime = json.loads(held("composition-lifetime.receipt.json").read_text())
    old_producer = json.loads(held("host-sdk-producer.json").read_text())
    adoption = helper.metadata_v1_original_preparation(restore, lifetime, old_producer)
    original.json_put(evidence / "metadata-v1-donor-phase-adoption.json", adoption)
    metadata_v1_copy_tree(held("unmodified-five-originals"), evidence / "unmodified-five-originals", owner)
    swift = owner.run(["/usr/bin/swiftc", "--version"], "original-current-swift-version", 30)
    native = original.module(ROOT / "Scripts/SDK/native_artifacts.py", "metadata_current_original_native_exporter")
    adopted = metadata_current_adopt_components(original, value, owner, evidence, private, native)
    fresh = metadata_current_publish_host(
        original, value, owner, evidence, private, source, native, adopted, roots, custody_root)
    host_admission, host = fresh["hostAdmission"], fresh["host"]
    published_catalog = fresh["catalog"]
    installed_support = qualifier.verify_installed_support(
        ROOT, adopted["originals"]["qualification"]["support"], policy)
    signed = sorted(row["target"] for row in published_catalog["artifacts"]
                    if (ROOT / row["installPath"] / "_CodeSignature/CodeResources").is_file())
    require(signed == cfg["signedTargets"] and len(signed) == 10,
            "Original signed framework inventory differs")
    signatures = original.verify_native_signatures(
        owner, ROOT, published_catalog, "metadata-current-original-signatures")
    generated, fixtures = generate_current_fixtures(original, owner, evidence)
    for name in GENERATED_DOCUMENTS:
        generated[name] = file_identity(ROOT / name, 8 * 1024**2, owner)
    for row in original.TRACKED_NATIVE_INPUTS:
        generated[row["path"]] = file_identity(ROOT / row["path"], 1024**2, owner)
    expected_outputs = restore["prepared"]["generatedSourceOutputs"]
    require(set(generated) == set(expected_outputs)
            and set(host["preparedDocumentOutputs"]) == set(GENERATED_DOCUMENTS),
            "The original generated output membership must remain complete")
    for name, actual in generated.items():
        expected = (host["preparedDocumentOutputs"][name] if name in GENERATED_DOCUMENTS
                    else {key: expected_outputs[name][key] for key in helper.IDENTITY_KEYS})
        require({key: actual[key] for key in helper.IDENTITY_KEYS} == expected,
                "Current documentation or unchanged original fixture/native output differs: " + name)
    original.put(ROOT / "Config.xcconfig", original.CONFIG)
    # Restore the genuine focused lock without re-running its six-pin resolve.
    focused_raw = helper.checked(evidence / "unmodified-five-originals/Package.resolved.after-resolve.original",
                                 value["lifetimePackage"]["lock"])
    lock_path = ROOT / PLATFORM_LOCK
    if lock_path.read_bytes() != focused_raw:
        before_lock = file_identity(lock_path, 1024**2, owner)
        copy_original_file(original, owner, lock_path, evidence / "metadata-v1-platform-lock.before.original", 1024**2)
        supplied = evidence / "metadata-v1-platform-lock.accepted.original"
        original.put(supplied, focused_raw)
        copy_original_file(original, owner, supplied, lock_path, 1024**2, replacement=before_lock)
    generated[PLATFORM_LOCK] = file_identity(lock_path, 1024**2, owner)
    lock = resolve_dependencies(original, projected, owner, evidence)
    before_paired = metadata_v1_census(original, projected, owner, "composition-before-paired", generated, lock)
    helper.metadata_current_host_sources(host, value)
    lifetime_ref = metadata_v1_reuse_five(original, value, owner, evidence, source, before_paired, host_admission, swift)
    prepared_join = helper.metadata_current_prepared_join(
        json.loads(Path(before_paired["path"]).read_text()), adopted["originals"]["beforePaired"], cfg, host)
    native_proof = original.json_put(evidence / "metadata-current-native-publication.json",
        {"schema": helper.METADATA_CURRENT_SCHEMA, "status": "CURRENT_HOST_FULL20_PUBLISHED_AND_INSTALLED",
         "source": source, "freshHostAdmission": fresh["hostAdmissionReference"],
         "freshHostCheckpoint": fresh["hostCheckpoint"], "nativeLauncherRecovery": fresh["nativeLauncherRecovery"],
         "preparedCatalog": fresh["preparedCatalog"], "publishedCatalog": fresh["publishedCatalog"],
         "historicalCatalog": fresh["historicalCatalog"], "historicalCustody": fresh["historicalCustody"],
         "catalogRelation": fresh["catalogRelation"], "exportSourceContext": fresh["sourceContext"],
         "preparedSourceJoin": prepared_join, "installedSupport": installed_support,
         "signatures": signatures, "releaseReadback": fresh["freshRelease"],
         "catalogReadback": fresh["freshCatalogReadback"], "trackedPreservation": fresh["trackedPreservation"],
         "producerExecutedHere": True, "hostTestsExecutedHere": 199, "qualifierExecutedHere": False,
         "frameworkConstructionRequested": False, "historicalPayloadSource": helper.METADATA_V1_PAYLOAD,
         "oldOverall": "FAIL", "nativeTestsExecutedByPreparation": 0, "pairedAcceptance": "NOT_RUN"})
    original.json_put(evidence / "host-sdk-producer.json", {"schemaVersion": 1,
        "status": "VERIFIED_HOST_SDK", "sourceCommit": source["commit"], "sourceTree": source["tree"],
        "runID": os.environ["GITHUB_RUN_ID"], "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
        "hostTests": host, "shippingHostArchive": original.record(ROOT / "AI_HLY/RuntimeHostResources.zip"),
        "nativeCatalog": fresh["publishedCatalog"], "nativeQualification": native_proof,
        "historicalComponentPayload": helper.METADATA_V1_PAYLOAD,
        "currentCatalogSource": source["commit"], "compiledCompanionProduct": "NOT_RUN"})
    failure = None
    try:
        owner.run(["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],
                  "original-current-cross-product3", 9000)
    except Exception as error:
        failure = error
    command = owner.rows[-1]
    require(command["closed"] and command["signals"] == []
            and command.get("descendantClosure", {}).get("closed") is True
            and command["descendantClosure"]["failures"] == [],
            "The genuine paired owner must close before post-build source readback")
    acceptance_path = evidence / "paired-product/acceptance.json"
    if not acceptance_path.is_file():
        if failure is not None:
            raise failure
        raise ValueError("Original paired acceptance was not produced; remains NOT_RUN")
    acceptance = json.loads(acceptance_path.read_text())
    after_paired = metadata_v1_census(original, projected, owner, "composition-after-paired", generated, lock)
    helper.metadata_current_host_sources(host, value)
    companion = None
    if acceptance.get("mini_build") == "EXECUTED_PASS":
        binding = original.json_put(evidence / "composition-companion-export-binding.json",
            {"schemaVersion": 1, "activationSchema": helper.METADATA_CURRENT_SCHEMA, "originKind": "paired-product",
             "runID": os.environ["GITHUB_RUN_ID"], "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
             "source": source, "sourceBefore": before_paired, "sourceAfter": after_paired,
             "resolvedLock": lock, "nativeQualification": native_proof,
             "pairedOwnerCommand": original.record(evidence /
                 "composition-metadata-v1-original-current-cross-product3.command.json")})
        try:
            owner.run(["python3", "-B", COMPANION_EXPORTER], "original-companion-export", 300, child_debit=1,
                environment=dict(os.environ, SPLIT_EVIDENCE=str(evidence / "paired-product"),
                                 SPLIT_PAIRED_EXPORT_BINDING=binding["path"]))
        except Exception as export_error:
            original.json_put(evidence / "metadata-v1-companion-export-failure.json",
                {"status": "FAIL", "reason": str(export_error),
                 "originalPairedReceipt": original.record(acceptance_path),
                 "pairedAggregateStatus": acceptance["status"]})
            if failure is not None:
                raise failure from export_error
            raise
        companion = original.record(evidence / "paired-product/producer-manifest.json")
        manifest = json.loads(Path(companion["path"]).read_text())
        require(manifest["producer_sha"] == source["commit"]
                and manifest["producer_origin"] == "paired-product"
                and manifest["native_acceptance_status"] == acceptance["status"]
                and manifest["complete_sdk_inputs"]["files"] == 1025,
                "Original companion export must preserve its actual build and acceptance origin")
    if failure is not None:
        raise failure
    summary = acceptance["summary"]
    require(acceptance["status"] == acceptance["ui"] == "EXECUTED_PASS"
            and summary["passedTests"] == 3 and summary.get("failedTests", 0) == 0
            and summary.get("skippedTests", 0) == 0 and companion is not None,
            "Only the actual original paired3 and companion export establish completion")
    return {"source": source, "nativePublication": native_proof, "hostAdmission": fresh["hostAdmissionReference"],
            "lifetime": lifetime_ref, "fixtures": fixtures, "acceptance": original.record(acceptance_path),
            "companion": companion, "physicalDevice": "NOT_RUN", "signingOrAppRelease": "NOT_RUN"}


def metadata_current_main():
    original = original_route()
    value = json.loads(SPEC.read_text())
    evidence = original.evidence_root(); evidence.mkdir(parents=True, exist_ok=True)
    started = float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"])
    require(0 <= time.time() - started < 12480, "The original finite clock is missing or expired")
    owner = MetadataCurrentOwner(original, value, evidence, started)
    result = {"schema": owner.helper.METADATA_CURRENT_SCHEMA, "status": "RUNNING",
              "startedUnix": started, "commands": owner.rows, "failure": None,
              "physicalDevice": "NOT_RUN", "signingOrAppRelease": "NOT_RUN"}
    try:
        result["completed"] = metadata_current_execute(original, value, owner, evidence)
        require(len(owner.rows) == 46 and len(owner.guard_audits) == 2 and owner.guard_children == 25
            and all(row["observedAudit"] is not None
            and row["observedAudit"]["value"]["commandInvocationCount"] == row["reservedChildren"]
            and row["observedAudit"]["value"]["actualStartedChildren"] == row["reservedChildren"]
            and row["observedAudit"]["value"]["allStartedChildrenClosed"] for row in owner.guard_audits),
            "All46 actual calls and fresh24+1 guard children must close before success")
        result["status"] = "PASS_CURRENT_HOST_FULL20_AND_ORIGINAL_PAIRED3"
    except BaseException as error:
        result["status"] = "FAIL"
        result["failure"] = {"type": type(error).__name__, "message": str(error)}
    finally:
        result.update(finishedUnix=time.time(), directOwnerCalls=len(owner.rows),
            guardChildCommandsReserved=owner.guard_children, guardCommandAudits=owner.guard_audits,
            observedStartedGuardChildren=sum(row["observedAudit"]["value"]["actualStartedChildren"]
                for row in owner.guard_audits if row["observedAudit"] is not None),
            guardAccountingComplete=all(row["observedAudit"] is not None for row in owner.guard_audits),
            maximumChargedCalls=len(owner.rows) + owner.guard_children,
            originalPerOwnerCallCap=80, reviewedAggregateCallCap=82,
            accountingRevision=owner.helper.METADATA_CURRENT_ACCOUNTING,
            historyRevision=owner.helper.METADATA_V1_HISTORY_REVISION,
            historicalFull20Revision=owner.helper.METADATA_V1_FULL20_REUSE,
            reusedQualifierGitCommandsNotStarted=6,
            maximumDirectOwnerCalls=46, maximumFreshGuardChildren=25, maximumFreshChargedCalls=71, allKnownGroupsClosed=all(row["closed"] for row in owner.rows),
            witnessedDescendantsClosed=all(row.get("descendantClosure", {}).get("closed") is True
                and row["descendantClosure"]["failures"] == [] for row in owner.rows),
            unobservedDescendantClosureClaimed=False, freeAfter=shutil.disk_usage(ROOT).free)
        reference = original.json_put(evidence / "metadata-v1-activation.receipt.json", result)
        print(json.dumps({"status": result["status"], "receipt": reference}), flush=True)
    if result["status"] == "FAIL" or not result["allKnownGroupsClosed"] or not result["witnessedDescendantsClosed"]:
        raise SystemExit(1)



if __name__ == "__main__":
    if sys.argv[1:] == ["metadata-resources-v1"]:
        if os.environ.get("SDK06_CURRENT_HOST_REVISION") == "hanlin-sdk06-current-sdk-host-v2":
            metadata_current_main()
        else:
            metadata_v1_main()
    else:
        main()
