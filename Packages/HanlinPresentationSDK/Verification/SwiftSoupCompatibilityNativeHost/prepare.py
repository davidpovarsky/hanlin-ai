"""Adapt the original native app-host graph to the unchanged original SDK tests.

No production Swift source is copied or altered. The exact original SPM package
and its declared dependencies/resources supply all component implementation.
"""
from pathlib import Path
import hashlib
import json
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[4]
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "Scripts/CI/IntegrationValidation"))
from project_graph import parse_project
from extract_target import render

PROJECT = "HanlinSwiftSoupCompatibilityNativeHost.xcodeproj"
SCHEME = "HanlinSwiftSoupCompatibilityNativeHost"
TEST_TARGET = "HanlinSwiftSoupCompatibilityNativeTests"
ORIGINAL = ROOT / "Scripts/CI/ComposerValidation/native_host/review/ComposerNativeHost.xcodeproj"
FILES = [
    "AI_HLYTests/HanlinRichMediaMetadataTests.swift",
    "AI_HLYTests/HanlinRichMediaMetadataTransactionTests.swift",
    "AI_HLYTests/HanlinRichMediaRetiredTransactionTests.swift",
]

def identifier(name):
    return hashlib.sha256(("HanlinSwiftSoupCompatibilityNativeHost:" + name).encode()).hexdigest()[:24].upper()

def generate():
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
            settings["PRODUCT_BUNDLE_IDENTIFIER"] = "com.itorah.hanlin.swiftsoup-compatibility-native" + ("" if target is app else ".tests")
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
                              "path":"../../../../" + path,"sourceTree":"SOURCE_ROOT"}
        objects[build] = {"isa":"PBXBuildFile","fileRef":reference}
        group["children"].append(reference)
        phase = next(objects[x] for x in target["buildPhases"] if objects[x]["isa"] == "PBXSourcesBuildPhase")
        phase["files"].append(build)
        inputs.append({"path":path,"sha256":hashlib.sha256((ROOT/path).read_bytes()).hexdigest(),
                       "target":target["name"]})
    source("Scripts/CI/ComposerValidation/native_host/ComposerNativeUnitHost.swift", app)
    for filename in FILES:
        source(filename, tests)
    package = identifier("original-package")
    objects[package] = {"isa":"XCLocalSwiftPackageReference","relativePath":"../.."}
    project["packageReferences"] = [package]
    for name in ["HanlinA2UI"]:
        product, build = identifier(name), identifier(name+":link")
        objects[product] = {"isa":"XCSwiftPackageProductDependency","package":package,"productName":name}
        objects[build] = {"isa":"PBXBuildFile","productRef":product}
        tests["packageProductDependencies"].append(product)
        phase = next(objects[x] for x in tests["buildPhases"] if objects[x]["isa"]=="PBXFrameworksBuildPhase")
        phase["files"].append(build)
    destination = HERE / PROJECT
    destination.mkdir(exist_ok=True)
    (destination/"project.pbxproj").write_text("// !$*UTF8*$!\n" + render(graph) + "\n")
    scheme = ET.parse(ORIGINAL/"xcshareddata/xcschemes/ComposerNativeHost.xcscheme")
    # Retain the actual original application's LLDB TestAction, as verified in
    # native-qualified c806 / published e3 and unchanged original f440 scheme.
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
        "purpose":"Original SDK component gate with a real application UIWindowScene; no product/full-app acceptance",
        "fixture":"Scripts/CI/ComposerValidation/native_host/review/ComposerNativeHost.xcodeproj",
        "fixture_sha256":hashlib.sha256((ORIGINAL/"project.pbxproj").read_bytes()).hexdigest(),
        "host_loading":"Original app target dependency, TEST_HOST and BUNDLE_LOADER retained with isolated names",
        "platform":"iOS Simulator 27, arm64, Debug, Swift 6, original SDK with the explicit SwiftSoup 2.14.4 candidate",
        "debug_architecture":"ONLY_ACTIVE_ARCH=YES; inspect Test-action settings for the actual selected destination",
        "signing_route":"Original Xcode Automatic simulator signing; no review-only NO overrides; verify actual app and test bundle before native launch",
        "production_source_route":"Local original HanlinPresentationSDK with only its explicit SwiftSoup 2.14.4 dependency change; original production sources/resources",
        "test_sources":inputs,
        "selected_suites":[Path(name).stem for name in FILES],
        "package_manifest_sha256":hashlib.sha256((ROOT/"Packages/HanlinPresentationSDK/Package.swift").read_bytes()).hexdigest(),
        "generated_graph_sha256":hashlib.sha256((destination/"project.pbxproj").read_bytes()).hexdigest(),
        "generated_scheme_sha256":hashlib.sha256((path/(SCHEME+".xcscheme")).read_bytes()).hexdigest(),
        "original_test_action":{
            "observed_revision":"f4403e72da6804de37cc30c2d4b7089d5821d54e",
            "prior_native_revision":"c806e88d37dee6667a5a23d173e22004f5a257c9",
            "published_revision":"e3a9e1f656647fb6c3f9608617e90df87569188a",
            "path":"AI_HLY.xcodeproj/xcshareddata/xcschemes/AI_HLY.xcscheme",
            "selectedDebuggerIdentifier":test_action.attrib["selectedDebuggerIdentifier"],
            "selectedLauncherIdentifier":test_action.attrib["selectedLauncherIdentifier"],
            "shouldUseLaunchSchemeArgsEnv":test_action.attrib["shouldUseLaunchSchemeArgsEnv"]},
        "test_status":"NOT_RUN"
    }
    (HERE/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n")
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
    generate()
