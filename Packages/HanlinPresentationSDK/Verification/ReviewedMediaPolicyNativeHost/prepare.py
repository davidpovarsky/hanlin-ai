"""Adapt the original native app-host graph to the unchanged original SDK tests.

No production Swift source is copied or altered. The exact original SPM package
and its declared dependencies/resources supply all component implementation.
"""
from pathlib import Path
import argparse
import hashlib
import os
import subprocess
import json
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[4]
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "Scripts/CI/IntegrationValidation"))
from project_graph import parse_project
from extract_target import render

PROJECT = "HanlinReviewedMediaPolicyNativeHost.xcodeproj"
SCHEME = "HanlinReviewedMediaPolicyNativeHost"
TEST_TARGET = "HanlinReviewedMediaPolicyNativeTests"
ORIGINAL = ROOT / "Scripts/CI/ComposerValidation/native_host/review/ComposerNativeHost.xcodeproj"
FILES = [
    "OpenUILocalPreviewTests.swift",
    "HanlinRichDocumentMountedInputTests.swift",
    "OpenUIInputCommitPublicTests.swift",
    "OpenUIActionCompletionTests.swift",
    "OpenUIToolInvocationWebKitTests.swift",
]

def identifier(name):
    return hashlib.sha256(("HanlinReviewedMediaPolicyNativeHost:" + name).encode()).hexdigest()[:24].upper()

SELECTED_SOURCE = "9ab2e541f0b1ceba0e49608c790949515b65a5d6"
SELECTED_PRODUCTS = [
    "HanlinMiniAppsBridge", "HanlinMiniAppsPicker", "HanlinPresentationKit",
    "HanlinRichUI", "HanlinChatUI", "HanlinExternalBridge",
    "HanlinExternalBridgeUI", "HanlinAgentCore", "HanlinHostContracts",
    "HanlinPlatformContracts",
]
HISTORICAL_INPUTS_SHA256 = "26b5a970b7bd03a01237f31944352171c5dae7979eb9fb8f6e65a42b43ac6194"
UNION_MANIFEST_SHA256 = "8e7b2c94dd8d4a32baaba1148bc570f028fffe23a2c866d6eba7fa97b3d6bc52"
UNION_GRAPH_SHA256 = "927bedfe188e7b74e41c5ac348dbde584f477c77b58f103d32fc7d33bf7bc64f"


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def git(root, *arguments):
    environment = dict(os.environ, GIT_OPTIONAL_LOCKS="0", GIT_NO_LAZY_FETCH="1")
    return subprocess.run(
        ["git", "-C", str(root), *arguments], check=True,
        capture_output=True, env=environment, timeout=30).stdout


def selected_profile(sdk_root, sdk_lock):
    """Bind a fresh fixture to the original installed ten-product graph.

    This validates an existing installation. It never generates SDK sources,
    changes its lock or rewrites the historical reviewed fixture.
    """
    sdk_root = Path(sdk_root).resolve(strict=True)
    sdk_lock = Path(sdk_lock).resolve(strict=True)
    assert digest(HERE / "INPUTS.json") == HISTORICAL_INPUTS_SHA256
    lock = json.loads(sdk_lock.read_text())
    assert lock["revision"] == SELECTED_SOURCE and lock["products"] == SELECTED_PRODUCTS
    assert git(sdk_root, "rev-parse", "HEAD").decode().strip() == SELECTED_SOURCE
    receipt_path = sdk_root / ".hanlin-sdk/installation.json"
    receipt = json.loads(receipt_path.read_text())
    graph_path = sdk_root / "docs/agent-sdk/unified-package-manifest.json"
    profile = json.loads(graph_path.read_text())
    assert receipt["schemaVersion"] == 1 and receipt["state"] == "installed"
    assert receipt["revision"] == SELECTED_SOURCE
    assert receipt["repository"] == "https://github.com/davidpovarsky/hanlin-ai.git"
    assert receipt["packageName"] == "HanlinSDK"
    assert receipt["hostRelativePath"] == "Vendor/HanlinSDK"
    assert receipt["products"] == SELECTED_PRODUCTS
    assert receipt["binaryTargets"] == receipt["filesystemPackages"] == receipt["managedNativeTargets"] == []
    assert profile["selectedProducts"] == SELECTED_PRODUCTS
    assert set(profile["products"]) == set(SELECTED_PRODUCTS)
    assert profile["targets"] == 15 and len(receipt["targetOwners"]) == 15
    assert profile["sourceOwnership"] == "one original source path per target"
    assert profile["applicationModule"] is None and profile["applicationSourceCount"] == 0
    assert profile["localPackageEdgesRemaining"] == profile["localPackageEdgesInClosure"] == 0
    assert profile["retainedPackages"] == []
    assert digest(sdk_root / "Package.swift") == UNION_MANIFEST_SHA256
    assert digest(graph_path) == UNION_GRAPH_SHA256
    assert receipt["generatedSHA256"] == {
        "Package.swift": UNION_MANIFEST_SHA256,
        "docs/agent-sdk/unified-package-manifest.json": UNION_GRAPH_SHA256,
    }
    paths = receipt["sourcePaths"]
    assert len(paths) == 15 and len(set(paths)) == 15
    assert set(paths) == {owner["targetPath"] for owner in receipt["targetOwners"].values()}
    assert all(owner["packagePath"] == "." for owner in receipt["targetOwners"].values())
    assert all((sdk_root / path).is_dir() for path in paths)
    for path, expected in profile["inputs"].items():
        assert digest(sdk_root / path) == expected, "Original manifest input changed: " + path
    # The generated Package.swift overlay is intentional. All selected original
    # implementation/resource paths must remain exactly at the selected commit.
    git(sdk_root, "diff", "--no-ext-diff", "--exit-code", SELECTED_SOURCE, "--", *paths)
    assert not git(sdk_root, "ls-files", "--others", "--exclude-standard", "--", *paths).strip()
    return {
        "source_revision": SELECTED_SOURCE,
        "selected_products": SELECTED_PRODUCTS,
        "sdk_root": str(sdk_root),
        "sdk_lock": str(sdk_lock),
        "sdk_lock_sha256": digest(sdk_lock),
        "installation_receipt_sha256": digest(receipt_path),
        "generated_manifest_sha256": UNION_MANIFEST_SHA256,
        "generated_graph_metadata_sha256": UNION_GRAPH_SHA256,
        "target_owners": receipt["targetOwners"],
        "source_paths": paths,
        "historical_inputs_sha256": HISTORICAL_INPUTS_SHA256,
        "native_acceptance": "NOT_RUN",
    }


def generate(sdk_root=None, output_dir=None, sdk_lock=None):
    selected = any(value is not None for value in (sdk_root, output_dir, sdk_lock))
    binding = None
    output = HERE
    package_root = ROOT / "Packages/HanlinPresentationSDK"
    if selected:
        assert all(value is not None for value in (sdk_root, output_dir, sdk_lock)), "Provide SDK root, SDK lock and a fresh output directory together"
        output = Path(output_dir).resolve()
        assert output != HERE and not output.exists(), "Never overwrite historical or earlier fixture output"
        binding = selected_profile(sdk_root, sdk_lock)
        package_root = Path(binding["sdk_root"])
        # Bind exact selected original revision bytes without requiring a Git store in the
        # original archived test-source snapshot used for Apple staging.
        original_inputs = json.loads((HERE / "INPUTS.json").read_text())["test_sources"]
        expected_sources = {entry["path"]: entry["sha256"] for entry in original_inputs}
        expected_sources["Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/OpenUILocalPreviewTests.swift"] = "c6a745f159813b877fb6ffabc8f9e67818baf12f18d463f0f4d7797c5423f3b4"
        assert set(expected_sources) == set(["Scripts/CI/ComposerValidation/native_host/ComposerNativeUnitHost.swift"] + [
            "Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/" + name for name in FILES
        ])
        for relative, expected in expected_sources.items():
            assert digest(ROOT / relative) == expected, relative
        output.mkdir(parents=True, exist_ok=False)
    graph = parse_project((ORIGINAL / "project.pbxproj").read_text())
    objects = graph["objects"]
    app = next(value for value in objects.values() if value.get("isa") == "PBXNativeTarget" and value["name"] == "AI_Hanlin")
    tests = next(value for value in objects.values() if value.get("isa") == "PBXNativeTarget" and value["name"] == "AI_HanlinTests")
    for target, name in [(app, SCHEME), (tests, TEST_TARGET)]:
        target["name"] = target["productName"] = name
        objects[target["productReference"]]["path"] = name + (".app" if target is app else ".xctest")
        for key in objects[target["buildConfigurationList"]]["buildConfigurations"]:
            settings = objects[key]["buildSettings"]
            settings["PRODUCT_NAME"] = settings["PRODUCT_MODULE_NAME"] = name
            # Match the original package products to the actual native simulator.
            # The fixture default otherwise adds an x86_64 test slice on Apple Silicon.
            if objects[key]["name"] == "Debug":
                settings["ONLY_ACTIVE_ARCH"] = "YES"
            # The actual accepted application uses normal Xcode simulator signing.
            # The old review fixture disabled sealing and produced invalid bundles.
            settings.pop("CODE_SIGNING_ALLOWED", None)
            settings.pop("CODE_SIGNING_REQUIRED", None)
            settings["CODE_SIGN_STYLE"] = "Automatic"
            settings["PRODUCT_BUNDLE_IDENTIFIER"] = "com.itorah.hanlin.reviewed-media-policy-native" + ("" if target is app else ".tests")
            if target is tests:
                settings["TEST_HOST"] = "$(BUILT_PRODUCTS_DIR)/" + SCHEME + ".app/" + SCHEME
                settings["BUNDLE_LOADER"] = "$(TEST_HOST)"
        for key in target["buildPhases"]:
            if objects[key]["isa"] in ["PBXSourcesBuildPhase", "PBXFrameworksBuildPhase"]:
                objects[key]["files"] = []
    # Keep the original host-loading dependency/proxy and settings.
    for value in objects.values():
        if value.get("isa") == "PBXContainerItemProxy":
            value["remoteInfo"] = SCHEME
    project = objects[graph["rootObject"]]
    group = objects[project["mainGroup"]]
    group["children"] = [project["productRefGroup"]]
    obsolete = [key for key,value in objects.items()
                if value.get("isa") == "PBXBuildFile" or
                   (value.get("isa") == "PBXFileReference" and value.get("lastKnownFileType") == "sourcecode.swift")]
    for key in obsolete:
        del objects[key]
    inputs = []
    def source(path, target):
        reference, build = identifier(path), identifier(path + ":build")
        objects[reference] = {"isa":"PBXFileReference","lastKnownFileType":"sourcecode.swift",
                              "path":os.path.relpath(ROOT / path, output) if binding is not None else "../../../../" + path,"sourceTree":"SOURCE_ROOT"}
        objects[build] = {"isa":"PBXBuildFile","fileRef":reference}
        group["children"].append(reference)
        phase = next(objects[x] for x in target["buildPhases"] if objects[x]["isa"] == "PBXSourcesBuildPhase")
        phase["files"].append(build)
        inputs.append({"path":path,"sha256":hashlib.sha256((ROOT/path).read_bytes()).hexdigest(),
                       "target":target["name"]})
    source("Scripts/CI/ComposerValidation/native_host/ComposerNativeUnitHost.swift", app)
    for filename in FILES:
        source("Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/" + filename, tests)
    package = identifier("original-package")
    objects[package] = {"isa":"XCLocalSwiftPackageReference","relativePath":os.path.relpath(package_root, output) if binding is not None else "../.."}
    project["packageReferences"] = [package]
    for name in ["HanlinChatUI", "HanlinPresentationKit", "HanlinRichUI"]:
        product, build = identifier(name), identifier(name+":link")
        objects[product] = {"isa":"XCSwiftPackageProductDependency","package":package,"productName":name}
        objects[build] = {"isa":"PBXBuildFile","productRef":product}
        tests["packageProductDependencies"].append(product)
        phase = next(objects[x] for x in tests["buildPhases"] if objects[x]["isa"]=="PBXFrameworksBuildPhase")
        phase["files"].append(build)
    destination = output / PROJECT
    destination.mkdir(exist_ok=True)
    (destination/"project.pbxproj").write_text("// !$*UTF8*$!\n" + render(graph) + "\n")
    scheme = ET.parse(ORIGINAL/"xcshareddata/xcschemes/ComposerNativeHost.xcscheme")
    # Exact TestAction route from the actual native-qualified original c806e88d
    # and its published e3a9e1f6 AI_HLY.xcscheme; retain the original LLDB debugger.
    test_action = scheme.find("TestAction")
    assert test_action.attrib["selectedDebuggerIdentifier"] == "Xcode.DebuggerFoundation.Debugger.LLDB"
    test_action.set("selectedLauncherIdentifier", "Xcode.DebuggerFoundation.Launcher.LLDB")
    test_action.set("shouldUseLaunchSchemeArgsEnv", "NO")
    for reference in scheme.findall(".//BuildableReference"):
        old = reference.attrib["BlueprintName"]
        name = SCHEME if old == "AI_Hanlin" else TEST_TARGET
        reference.attrib["BlueprintName"] = name
        reference.attrib["BuildableName"] = name + (".app" if old == "AI_Hanlin" else ".xctest")
        reference.attrib["ReferencedContainer"] = "container:" + PROJECT
    path=destination/"xcshareddata/xcschemes"
    path.mkdir(parents=True,exist_ok=True)
    scheme.write(path/(SCHEME+".xcscheme"),encoding="utf-8",xml_declaration=True)
    manifest = {
        "reviewed_base":"a1fd228fa409348940cc2ce3d6c700127e7c2f4a",
        "production_contribution":"51e2b2a3e8a9a024aaadfa0ab5d61fbcede68f08",
        "fixture_recipe_source":"4c82825f28eb539fa2ce22885dc9ac5c72aa935d",
        "case_inventory":{"whole_suites":5,"declarations":36,"expected_invocations":59,
            "basis":"All @Test declarations/arguments equal the original4c cohort; four whole files byte-identical. LocalPreview retains the previously documented Main-API applicability delta only.",
            "actual_runtime":"NOT_RUN; actual case identities and arguments must reconcile before acceptance"},
        "consumer_source_selection":"Original owner direction pending; no Notebook pin change or activation",
        "prior_test_action_is_main_runtime_acceptance":False,
        "visual_followup":{"source":"4c82825f28eb539fa2ce22885dc9ac5c72aa935d",
            "before":"51e source predates the later original screenshot/foreground helper; preparation review caught this before any native execution",
            "retained":"Both original recordMediaSurface callsites and its entire helper are byte-identical to4c; real visible key foreground scene, nonzero bounds, completed drawHierarchy and three original surfaces remain required",
            "production_unchanged_from":"51e2b2a3e8a9a024aaadfa0ab5d61fbcede68f08"},
        "purpose":"Original SDK component gate with a real application UIWindowScene; no product/full-app acceptance",
        "fixture":"Scripts/CI/ComposerValidation/native_host/review/ComposerNativeHost.xcodeproj",
        "fixture_sha256":hashlib.sha256((ORIGINAL/"project.pbxproj").read_bytes()).hexdigest(),
        "host_loading":"Original app target dependency, TEST_HOST and BUNDLE_LOADER retained with isolated names",
        "platform":"iOS Simulator 27, arm64, Debug, Swift 6; actual original SDK manifest bound below",
        "debug_architecture":"ONLY_ACTIVE_ARCH=YES; inspect Test-action settings for the actual selected destination",
        "signing_route":"Original Xcode Automatic simulator signing; no review-only NO overrides; verify actual app and test bundle before native launch",
        "production_source_route":"Local original HanlinPresentationSDK products and resources; resolved dependency identity recorded separately",
        "test_sources":inputs,
        "selected_suites":[Path(name).stem for name in FILES],
        "package_manifest_sha256":hashlib.sha256((ROOT/"Packages/HanlinPresentationSDK/Package.swift").read_bytes()).hexdigest(),
        "generated_graph_sha256":hashlib.sha256((destination/"project.pbxproj").read_bytes()).hexdigest(),
        "generated_scheme_sha256":hashlib.sha256((path/(SCHEME+".xcscheme")).read_bytes()).hexdigest(),
        "qualified_original_test_action":{"revision":"c806e88d37dee6667a5a23d173e22004f5a257c9",
            "published_revision":"e3a9e1f656647fb6c3f9608617e90df87569188a",
            "path":"AI_HLY.xcodeproj/xcshareddata/xcschemes/AI_HLY.xcscheme",
            "selectedDebuggerIdentifier":test_action.attrib["selectedDebuggerIdentifier"],
            "selectedLauncherIdentifier":test_action.attrib["selectedLauncherIdentifier"],
            "shouldUseLaunchSchemeArgsEnv":test_action.attrib["shouldUseLaunchSchemeArgsEnv"]},
        "test_status":"NOT_RUN"
    }
    if binding is not None:
        manifest.update({
            "reviewed_base": "26c0541c1504760f64ffed58d8a1dbc3bff033ef",
            "production_contribution": "e3e59a47e743f60c45f85c9cc43c80d0b79cd740",
            "test_fixture_contribution": "58a1999f3ab44b7d6f5ec99dd0afa0d02dd8c5fa",
            "native_image_identity_contribution": "b3184a0beeb9af105ab4f574cb175165d9bf9e92",
            "bundled_media_file_policy_contribution": "68fdb80c889aca7bdb85dd74dfea6f49b9a27f1a",
            "public_accessibility_fixture_contribution": SELECTED_SOURCE,
            "consumer_source_selection": "Exact selected original revision with the original installed Notebook union10 SDK profile; no runtime or storage substitute",
            "selected_profile": binding,
            "production_source_route": "One original installed HanlinSDK package reference; the three original test-linked products resolve within its unchanged ten-product graph",
            "package_manifest_sha256": digest(package_root / "Package.swift"),
            "historical_fixture": {
                "path": str(HERE / "INPUTS.json"),
                "sha256": HISTORICAL_INPUTS_SHA256,
                "unchanged": True,
            },
        })
        manifest["case_inventory"]["basis"] = "All five whole test files are exact selected original revision; all36 declarations/59 original argument invocations and the foreground/network/visual assertions are retained. The separate bounded HTTP fixture cleanup and documented absent legacy callback API remain explicit."
        manifest["visual_followup"].pop("production_unchanged_from")
        manifest["visual_followup"]["visual_assertions_unchanged_from"] = "26c0541c1504760f64ffed58d8a1dbc3bff033ef"
    (output/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n")
    # Check the actual authored graph before Xcode, not an assumed scheme.
    parsed=parse_project((destination/"project.pbxproj").read_text())
    built=parsed["objects"]
    assert len([v for v in built.values() if v.get("isa")=="PBXNativeTarget"])==2
    assert len([v for v in built.values() if v.get("isa")=="XCLocalSwiftPackageReference"])==1
    assert len(inputs)==len(FILES)+1
    for record in inputs:
        assert (ROOT/record["path"]).is_file()
    assert tests["dependencies"] and not app["packageProductDependencies"]
    for target in [app,tests]:
        for key in built[target["buildConfigurationList"]]["buildConfigurations"]:
            settings=built[key]["buildSettings"]
            assert settings["IPHONEOS_DEPLOYMENT_TARGET"]=="27.0"
            assert settings["SWIFT_VERSION"]=="6.0" and settings["ENABLE_TESTABILITY"]=="YES"
            if built[key]["name"]=="Debug":
                assert settings["ONLY_ACTIVE_ARCH"]=="YES"
    print(json.dumps(manifest,indent=2))

if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk-root", type=Path, help="Existing original installed selected original revision union10 SDK")
    parser.add_argument("--sdk-lock", type=Path, help="Original consumer HanlinSDK.lock.json selecting the exact original revision")
    parser.add_argument("--output-dir", type=Path, help="Fresh separate fixture directory; historical output is never reused")
    args = parser.parse_args()
    generate(args.sdk_root, args.output_dir, args.sdk_lock)
