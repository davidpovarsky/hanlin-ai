#!/usr/bin/env python3
"""Wire the original Hanlin executable to its single shared SDK implementation."""
from pathlib import Path, PurePosixPath
import importlib.util
import subprocess
import argparse,json,os,re,shlex,sys,hashlib
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"Scripts/CI/IntegrationValidation"))
sys.path.insert(0,str(ROOT/"Scripts/ProductSplit"))
from project_graph import parse_project
FILE=ROOT/"AI_HLY.xcodeproj/project.pbxproj"
ROOT_PACKAGE="AC1900000000000000000001"
PRODUCTS={"HanlinApplication":"AC1900000000000000000002","HanlinA2UI":"AC1900000000000000000003",
          "HanlinHostContracts":"AC1500000000000000000002",
          "HanlinSchemaValidation":"AC1900000000000000000065",
          "HanlinLocalization":"AC1900000000000000000004",
          "HanlinAgentActivityCore":"AC1900000000000000000005",
          "HanlinExtensionContracts":"AC1900000000000000000040",
          "HanlinShareExtensionUI":"AC1900000000000000000041",
          "HanlinMiniAppShareUI":"AC1FFA1F42462B3BE19E1A6A",
          "HanlinNotificationExtension":"AC1900000000000000000042",
          "HanlinTranslationUI":"AC1900000000000000000043",
          "HanlinWidgetUI":"AC1900000000000000000044",
          "HanlinExpoWidgetsOriginal":"AC1900000000000000000050",
          "HanlinExpoWidgetsExtension":"AC1900000000000000000056",
          "HanlinKeyboardUI":"AC1900000000000000000060",
          "HanlinNotificationContentUI":"AC1900000000000000000061",
          "HanlinCameraCaptureUI":"AC1900000000000000000062",
           "HanlinMiniAppsUI":"AC1900000000000000000045",
           "HanlinPresentationKit":"AC1800000000000000000002",
           "HanlinRichUI":"AC1800000000000000000003",
           "TorahLibraryKit":"F70000000000000000000051"}

# Preserve existing target/build IDs. Four slots per target remain disjoint
# from product IDs, shared source IDs and the original localization test IDs.
# Additional products use explicit free IDs without shifting existing allocations.
EXTRA_PRODUCT_BUILDS = {
    ("HanlinMiniApps", "HanlinMiniAppsUI"): "AC1900000000000000000046",
    ("HanlinMiniApps", "HanlinPresentationKit"): "AC1900000000000000000047",
    ("HanlinMiniApps", "TorahLibraryKit"): "AC1900000000000000000048",
    ("HanlinApp", "HanlinTranslationUI"): "AC1900000000000000000049",
    ("HanlinMiniApps", "HanlinTranslationUI"): "AC190000000000000000004A",
    ("AI_HLYTests", "HanlinTranslationUI"): "AC190000000000000000004B",
    ("HanlinApp", "HanlinExpoWidgetsOriginal"): "AC1900000000000000000051",
    ("HanlinMiniApps", "HanlinExpoWidgetsOriginal"): "AC1900000000000000000052",
    ("AI_HLYTests", "HanlinExpoWidgetsOriginal"): "AC1900000000000000000053",
    ("HanlinScriptingWidgets", "HanlinExpoWidgetsExtension"): "AC1900000000000000000057",
    ("HanlinMiniApps", "HanlinWidgetUI"): "AC1900000000000000000055",
    ("HanlinMiniApps", "HanlinCameraCaptureUI"): "AC1900000000000000000063",
    ("HanlinMiniApps", "HanlinRichUI"): "AC1900000000000000000064",
    ("HanlinMiniApps", "HanlinHostContracts"): "AC1500000000000000000005",
    ("HanlinMiniApps", "HanlinSchemaValidation"): "AC1900000000000000000066"
}
TARGET_PRODUCTS={
    "HanlinApp": ["HanlinApplication"],
    "AI_HLYTests": ["HanlinApplication"],
    "HanlinMiniApps": ["HanlinA2UI", "HanlinLocalization", "HanlinAgentActivityCore", "HanlinExtensionContracts", "HanlinMiniAppsUI", "HanlinPresentationKit", "TorahLibraryKit", "HanlinTranslationUI", "HanlinExpoWidgetsOriginal", "HanlinWidgetUI", "HanlinCameraCaptureUI", "HanlinHostContracts", "HanlinRichUI", "HanlinSchemaValidation"],
    "ChavrusaChatShare": ["HanlinShareExtensionUI", "HanlinExtensionContracts"],
    "ChavrusaChatNotificationService": ["HanlinNotificationExtension", "HanlinExtensionContracts"],
    "ChavrusaChatTranslationProvider": ["HanlinTranslationUI", "HanlinExtensionContracts"],
    "HanlinScriptingWidgets": ["HanlinWidgetUI", "HanlinExtensionContracts", "HanlinExpoWidgetsExtension"],
}

class Span:
    def __init__(self,text,start,end):self.text,self.left,self.right=text,start,end
    def start(self):return self.left
    def end(self):return self.right
    def group(self):return self.text[self.left:self.right]

def object_span(text,key):
    pattern=r'(?m)^\t\t"?'+re.escape(key)+r'"?(?: /\*.*?\*/)? = \{'
    match=re.search(pattern,text)
    if not match:raise ValueError("Missing project object "+key)
    index=match.end();depth=1;quoted=False
    while index<len(text):
        char=text[index]
        if quoted:
            if char=="\\":index+=2;continue
            if char=='"':quoted=False
        elif char=='"':quoted=True
        elif text[index:index+2]=="/*":
            index=text.index("*/",index+2)+2;continue
        elif text[index:index+2]=="//":
            index=text.index("\n",index+2)+1;continue
        elif char=="{":depth+=1
        elif char=="}":
            depth-=1
            if depth==0:
                end=index+1
                while end<len(text) and text[end] in ";\n":end+=1
                return Span(text,match.start(),end)
        index+=1
    raise ValueError("Unclosed project object "+key)

def edit_object(text,key,fn):
    m=object_span(text,key)
    return text[:m.start()]+fn(m.group())+text[m.end():]

def replace_list(block,name,values):
    replacement=name+" = (\n"+"".join("\t\t\t\t"+json.dumps(v)+" ,\n" for v in values)+"\t\t\t);"
    pattern=r'"?'+re.escape(name)+r'"? = \([\s\S]*?\);'
    result,count=re.subn(pattern,lambda _:replacement,block,count=1)
    if count!=1:raise ValueError("Missing project list "+name)
    return result

def insert_object(text,section,key,body):
    if re.search(r"(?m)^\t\t"+key+r"\b",text):return text
    marker="/* End "+section+" section */"
    assert marker in text,section
    rendered="\t\t"+key+" = {\n"+body+"\t\t};\n"
    return text.replace(marker,rendered+marker,1)

# The SDK implementation dependencies live in application_products.json.
# These thin hosts declare and link only their owning Application image;
# other executables retain their independent products.
HOST_LINK_OWNERS = {"HanlinApp": "HanlinApplication", "AI_HLYTests": "HanlinApplication"}


def application_product_closure(manifest):
    targets = {target["name"]: target for target in manifest["targets"]}
    products = {product["name"]: product["targets"] for product in manifest["products"]}
    reachable, remote = set(), set()

    def include(name):
        if name in reachable:
            return
        if name not in targets:
            raise ValueError("Missing canonical application target: " + name)
        reachable.add(name)
        for dependency in targets[name].get("dependencies", []):
            if "product" in dependency:
                product, package, *_ = dependency["product"]
                if not package:
                    raise ValueError("Application dependency requires an explicit package: " + product)
                remote.add((product, package.lower()))
            elif "target" in dependency:
                include(dependency["target"][0])
            elif "byName" in dependency:
                include(dependency["byName"][0])
            else:
                raise ValueError("Unsupported application dependency: " + repr(dependency))

    for name in products["HanlinApplication"]:
        include(name)
    local = {name for name, members in products.items() if set(members) <= reachable}
    return local, remote


def product_is_covered(product, objects, closure):
    package = objects.get(product.get("package"), {})
    if package.get("isa") == "XCLocalSwiftPackageReference":
        return product["productName"] in closure[0]
    if package.get("isa") == "XCRemoteSwiftPackageReference":
        identity = package["repositoryURL"].rstrip("/").removesuffix(".git").rsplit("/", 1)[-1].lower()
        return (product["productName"], identity) in closure[1]
    return False



def wire_miniapps_hosted_test_link_ownership(text):
    """Resolve the hosted tests' Extensions symbols from their application."""
    objects = parse_project(text)["objects"]
    targets = {value.get("name"): (key, value) for key, value in objects.items()
               if value.get("isa") == "PBXNativeTarget"}
    host_id, host = targets["HanlinMiniApps"]
    unit_id, unit = targets["HanlinMiniAppsTests"]
    if unit.get("productType") != "com.apple.product-type.bundle.unit-test":
        raise ValueError("MiniApps package ownership requires a hosted unit-test bundle")
    configurations = objects[unit["buildConfigurationList"]]["buildConfigurations"]
    expected_host = "$(BUILT_PRODUCTS_DIR)/HanlinMiniApps.app/HanlinMiniApps"
    if not configurations or any(
        objects[key]["buildSettings"].get("BUNDLE_LOADER") != "$(TEST_HOST)"
        or objects[key]["buildSettings"].get("TEST_HOST") != expected_host
        for key in configurations
    ):
        raise ValueError("MiniApps tests must resolve symbols through their original TEST_HOST")
    if not any(objects[key].get("target") == host_id for key in unit.get("dependencies", [])):
        raise ValueError("MiniApps tests must retain their application target dependency")

    # The original app already owns this entire static module closure. A second
    # test product edge makes Xcode synthesize a PackageProduct framework while
    # the same objects also reach the app through its other SDK roots. Preserve
    # imports and test sources; BUNDLE_LOADER resolves their symbols from the host.
    # Match the canonical package identity as well as the name, so independent
    # libraries and every other test product keep their existing link behavior.
    covered = {key for key, value in objects.items()
               if value.get("isa") == "XCSwiftPackageProductDependency"
               and value.get("package") == ROOT_PACKAGE
               and value.get("productName") == "HanlinScriptExtensions"}
    host_phase = next(key for key in host["buildPhases"]
                      if objects[key]["isa"] == "PBXFrameworksBuildPhase")
    host_links = {objects[key].get("productRef") for key in objects[host_phase]["files"]}
    if not covered.intersection(host.get("packageProductDependencies", [])) or not covered.intersection(host_links):
        raise ValueError("MiniApps application must retain its canonical HanlinScriptExtensions product")
    phase = next(key for key in unit["buildPhases"]
                 if objects[key]["isa"] == "PBXFrameworksBuildPhase")
    declared = [key for key in unit.get("packageProductDependencies", []) if key not in covered]
    linked = [key for key in objects[phase]["files"] if objects[key].get("productRef") not in covered]
    text = edit_object(text, unit_id, lambda block: replace_list(block, "packageProductDependencies", declared))
    return edit_object(text, phase, lambda block: replace_list(block, "files", linked))


def widget_cxx_import_flags(package):
    # Read the genuine original producer from the evaluated unified manifest.
    producers = [target for target in package["targets"] if target["name"] == "ExpoWidgetsHost"]
    if len(producers) != 1:
        raise ValueError("Expected the original ExpoWidgets host registration producer")
    settings = [value["kind"] for value in producers[0]["settings"] if value["tool"] == "swift"]
    modes = [value["interoperabilityMode"]["_0"] for value in settings if "interoperabilityMode" in value]
    if modes != ["Cxx"]:
        raise ValueError("Expected ExpoWidgetsHost's original C++ interoperability contract")
    flags = [flag for value in settings if "unsafeFlags" in value for flag in value["unsafeFlags"]["_0"]]
    # Package-relative absolute paths become repository-relative Xcode inputs;
    # retain the producer's flags, definitions and fallback search paths.
    return [(flag[:2] + os.path.normpath(flag[2:]) if flag.startswith(("-I/", "-F/")) else flag)
            .replace(str(ROOT), "$(SRCROOT)") for flag in flags]


def wire_expo_cxx_imports(text, package, host_name):
    flags = widget_cxx_import_flags(package)
    if len(flags) % 2 or any(flags[index] != "-Xcc" for index in range(0, len(flags), 2)):
        raise ValueError("Unexpected ExpoWidgets Clang import flag shape")
    objects = parse_project(text)["objects"]
    host = next(value for value in objects.values()
                if value.get("isa") == "PBXNativeTarget" and value.get("name") == host_name)
    for key in objects[host["buildConfigurationList"]]["buildConfigurations"]:
        current = objects[key]["buildSettings"].get("OTHER_SWIFT_FLAGS", ["$(inherited)"])
        values = shlex.split(current) if isinstance(current, str) else list(current)
        for index in range(0, len(flags), 2):
            pair = flags[index:index + 2]
            if not any(values[offset:offset + 2] == pair for offset in range(len(values) - 1)):
                values.extend(pair)
        def settings(block):
            replacements = {
                "SWIFT_OBJC_INTEROP_MODE": "objcxx",
                # Match the original SwiftPM producer's explicit dependency scan.
                # Implicit .swiftinterface loading drops the producer's -Xcc
                # header/framework paths when importing ExpoModulesCore.
                "SWIFT_ENABLE_EXPLICIT_MODULES": "YES",
                "OTHER_SWIFT_FLAGS": "(" + ", ".join(json.dumps(value) for value in values) + ",)",
            }
            for name, value in replacements.items():
                line = name + " = " + value + ";"
                pattern = r'"?' + name + r'"? = [^;]+;'
                if re.search(pattern, block):
                    block = re.sub(pattern, lambda _: line, block, count=1)
                else:
                    block = re.sub(r'("?buildSettings"? = \{)',
                                   lambda match: match[1] + "\n\t\t\t\t" + line, block, count=1)
            return block
        text = edit_object(text, key, settings)
    return text


def validate_widget_extension_boundary(package):
    """Fail before generation if an original WidgetKit product reaches app Core."""
    targets = {target["name"]: target for target in package["targets"]}
    products = {product["name"]: product["targets"] for product in package["products"]}
    if products.get("HanlinExpoWidgetsExtension") != ["ExpoWidgets"]:
        raise ValueError("The widget extension must retain the original ExpoWidgets module")
    if products.get("HanlinExpoWidgetsOriginal") != ["ExpoWidgets", "ExpoWidgetsHost"]:
        raise ValueError("The application must retain original ExpoWidgets host registration")
    core = targets["ExpoWidgets"]
    settings = [value["kind"] for value in core["settings"] if value["tool"] == "swift"]
    flags = [flag for value in settings if "unsafeFlags" in value for flag in value["unsafeFlags"]["_0"]]
    if "-application-extension" not in flags or any("interoperabilityMode" in value for value in settings):
        raise ValueError("Original ExpoWidgets must compile with extension-safe native imports")
    forbidden = {"ExpoWidgetsHost", "HanlinExpoRuntime", "ReactNativeHeaders", "React",
                 "ReactNativeDependencies", "hermesvm", "ExpoModulesJSI", "ExpoModulesCore",
                 "ExpoModulesWorklets", "ExpoUI", "ExpoBrownfield", "ExpoAsset"}
    visited = set()

    def visit(name):
        if name in forbidden:
            raise ValueError("Widget extension reaches app-only target: " + name)
        if name in visited:
            return
        if name not in targets:
            raise ValueError("Missing canonical widget target: " + name)
        visited.add(name)
        for dependency in targets[name].get("dependencies", []):
            if "target" in dependency:
                visit(dependency["target"][0])
            elif "byName" in dependency:
                visit(dependency["byName"][0])
            elif "product" in dependency:
                product, owner, *_ = dependency["product"]
                if product in forbidden:
                    raise ValueError("Widget extension reaches app-only product: " + product)
                if not owner:
                    raise ValueError("Widget dependency requires an explicit package: " + product)
            else:
                raise ValueError("Unsupported widget dependency: " + repr(dependency))

    for product in ("HanlinExpoWidgetsExtension", "HanlinWidgetUI", "HanlinCameraCaptureUI"):
        for name in products[product]:
            visit(name)
    return visited


def wire_widget_cxx_imports(text, package):
    validate_widget_extension_boundary(package)
    objects = parse_project(text)["objects"]
    apps = {"HanlinApp", "HanlinMiniApps", "AI_HLYTests", "HanlinMiniAppsTests"}
    widgets = {"HanlinScriptingWidgets", "HanlinMiniAppsWidgets"}
    consumers = apps | widgets
    actual = {value.get("name") for value in objects.values()
              if value.get("isa") == "PBXNativeTarget" and value.get("name") in consumers}
    if actual != consumers:
        raise ValueError("Missing native consumer of the original Expo import contract")
    for name in sorted(apps):
        text = wire_expo_cxx_imports(text, package, name)

    # Remove only the original producer's app-only Clang flag pairs from the
    # extension consumers. Preserve unrelated flags and explicit module scanning.
    flags = widget_cxx_import_flags(package)
    pairs = {tuple(flags[index:index + 2]) for index in range(0, len(flags), 2)}
    for host in objects.values():
        if host.get("isa") != "PBXNativeTarget" or host.get("name") not in widgets:
            continue
        for key in objects[host["buildConfigurationList"]]["buildConfigurations"]:
            settings = objects[key]["buildSettings"]
            if settings.get("APPLICATION_EXTENSION_API_ONLY") != "YES":
                raise ValueError("Widget host must retain APPLICATION_EXTENSION_API_ONLY")
            current = settings.get("OTHER_SWIFT_FLAGS", ["$(inherited)"])
            values = shlex.split(current) if isinstance(current, str) else list(current)
            retained, index = [], 0
            while index < len(values):
                if tuple(values[index:index + 2]) in pairs:
                    index += 2
                else:
                    retained.append(values[index])
                    index += 1

            def extension_settings(block):
                block = re.sub(r'\n[ \t]*"?SWIFT_OBJC_INTEROP_MODE"? = [^;]+;', '', block, count=1)
                line = "OTHER_SWIFT_FLAGS = (" + ", ".join(json.dumps(value) for value in retained) + ",);"
                pattern = r'"?OTHER_SWIFT_FLAGS"? = [^;]+;'
                if re.search(pattern, block):
                    return re.sub(pattern, lambda _: line, block, count=1)
                return re.sub(r'("?buildSettings"? = \{)',
                              lambda match: match[1] + "\n\t\t\t\t" + line, block, count=1)

            text = edit_object(text, key, extension_settings)
    return text


def wire_miniapps_ios_system_resources(text):
    """Copy the original ios_system main-bundle dictionaries into MiniApps."""
    project = parse_project(text)
    objects = project["objects"]
    targets = [objects[key] for key in objects[project["rootObject"]]["targets"]
               if objects[key].get("isa") == "PBXNativeTarget"
               and objects[key].get("name") == "HanlinMiniApps"
               and objects[key].get("productType") == "com.apple.product-type.application"]
    if len(targets) != 1:
        raise ValueError("Expected one HanlinMiniApps application target")
    phases = [key for key in targets[0]["buildPhases"]
              if objects[key].get("isa") == "PBXResourcesBuildPhase"]
    if len(phases) != 1:
        raise ValueError("Expected one HanlinMiniApps resource phase")
    files = list(objects[phases[0]]["files"])
    for name, build_id in [("commandDictionary.plist", "AC1900000000000000000140"),
                           ("extraCommandsDictionary.plist", "AC1900000000000000000141")]:
        path = "Packages/IOSSystemLite/Sources/IOSSystemLite/Resources/" + name
        references = [key for key, value in objects.items()
                      if value.get("isa") == "PBXFileReference" and value.get("path") == path]
        if len(references) != 1:
            raise ValueError("Expected one canonical ios_system resource reference: " + name)
        reference = objects[references[0]]
        if reference.get("sourceTree") != "SOURCE_ROOT" or reference.get("explicitFileType") != "text":
            raise ValueError("ios_system dictionaries must retain canonical raw source bytes")
        copies = [key for key in files if objects[key].get("fileRef") == references[0]]
        if len(copies) > 1:
            raise ValueError("Duplicate MiniApps ios_system resource: " + name)
        if not copies:
            if build_id in objects and (objects[build_id].get("isa") != "PBXBuildFile"
                                        or objects[build_id].get("fileRef") != references[0]):
                raise ValueError("MiniApps ios_system build ID is already owned by another resource")
            text = insert_object(text, "PBXBuildFile", build_id,
                "\t\t\tisa = PBXBuildFile;\n\t\t\tfileRef = " + references[0] + ";\n")
            objects[build_id] = {"isa": "PBXBuildFile", "fileRef": references[0]}
            files.append(build_id)
    return edit_object(text, phases[0], lambda block: replace_list(block, "files", files))


SOURCE_FIXTURE_PHASE = "AC1F" + hashlib.sha256(b"original-source-fixtures").hexdigest()[:20].upper()


def original_source_fixture_outputs():
    """Declare every path created inside the sandboxed, test-only bundle."""
    producer = ROOT / "Scripts/CI/prepare_original_source_fixtures.py"
    spec = importlib.util.spec_from_file_location("hanlin_original_source_fixture_inputs", producer)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    relative_files = (*module.input_paths(), "manifest.json")
    directories = {PurePosixPath(".")}
    for relative in relative_files:
        directories.update(PurePosixPath(relative).parents)
    output_root = "$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/OriginalSourceFixtures.bundle"
    # A directory-only output did not grant creation of its children in the
    # observed Xcode sandbox. Include the exact owned directories and files.
    return ([output_root] +
            [output_root + "/" + str(path) for path in sorted(directories) if str(path) != "."] +
            [output_root + "/" + relative for relative in relative_files])


def wire_original_source_fixtures(text):
    """Make original source audits independent of compiler-host paths at runtime."""
    objects = parse_project(text)["objects"]
    unit_id, unit = next((key, value) for key, value in objects.items()
                         if value.get("isa") == "PBXNativeTarget" and value.get("name") == "AI_HLYTests")
    for key, value in objects.items():
        if key != unit_id and SOURCE_FIXTURE_PHASE in value.get("buildPhases", []):
            raise ValueError("Original source fixtures belong only to AI_HLYTests")
    if SOURCE_FIXTURE_PHASE in objects:
        existing = objects[SOURCE_FIXTURE_PHASE]
        if existing.get("isa") != "PBXShellScriptBuildPhase" or existing.get("name") != "Prepare Original Source Fixtures":
            raise ValueError("The source fixture phase ID belongs to another object")
    script = ('set -eu\n/usr/bin/env python3 "$SRCROOT/Scripts/CI/prepare_original_source_fixtures.py" '
              '--source-root "$SRCROOT" --output "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/OriginalSourceFixtures.bundle"\n')
    body = (
        '\t\t\tisa = PBXShellScriptBuildPhase;\n'
        '\t\t\talwaysOutOfDate = 1;\n'
        '\t\t\tbuildActionMask = 2147483647;\n'
        '\t\t\tfiles = ();\n'
        '\t\t\tinputFileListPaths = ("$(SRCROOT)/Scripts/CI/original-source-fixtures.xcfilelist",);\n'
        '\t\t\tinputPaths = ("$(SRCROOT)/Scripts/CI/prepare_original_source_fixtures.py", '
        '"$(SRCROOT)/Scripts/CI/original-source-fixtures.xcfilelist",);\n'
        '\t\t\tname = "Prepare Original Source Fixtures";\n'
        '\t\t\toutputPaths = (\n' +
        ''.join('\t\t\t\t' + json.dumps(path) + ',\n' for path in original_source_fixture_outputs()) +
        '\t\t\t);\n'
        '\t\t\trunOnlyForDeploymentPostprocessing = 0;\n'
        '\t\t\tshellPath = /bin/sh;\n'
        '\t\t\tshellScript = ' + json.dumps(script) + ';\n'
    )
    if SOURCE_FIXTURE_PHASE in objects:
        text = edit_object(text, SOURCE_FIXTURE_PHASE,
                           lambda _: "\t\t" + SOURCE_FIXTURE_PHASE + " = {\n" + body + "\t\t};\n")
    else:
        text = insert_object(text, "PBXShellScriptBuildPhase", SOURCE_FIXTURE_PHASE, body)
    phases = [key for key in unit["buildPhases"] if key != SOURCE_FIXTURE_PHASE]
    resources = next(key for key in phases if objects[key]["isa"] == "PBXResourcesBuildPhase")
    phases.insert(phases.index(resources) + 1, SOURCE_FIXTURE_PHASE)
    return edit_object(text, unit_id, lambda block: replace_list(block, "buildPhases", phases))


def wire_miniapps_shortcuts(text):
    """Link the standalone Shortcuts SDK only into its opted-in executable."""
    manifest = json.loads((ROOT / "Scripts/SDK/miniapps_shortcuts.json").read_text())
    if manifest.get("schemaVersion") != 1:
        raise ValueError("Unsupported MiniApps Shortcuts dependency manifest")
    revision = manifest["revision"]
    if not re.fullmatch(r"[0-9a-f]{40}", revision):
        raise ValueError("Shortcuts SDK requires an immutable source revision")
    repository = manifest["repositoryURL"]
    if repository != "https://github.com/davidpovarsky/iTorahShortcutsKit":
        raise ValueError("Unexpected Shortcuts SDK source")
    products = ("iTorahShortcutsKit", "iTorahShortcutsActions")
    flag = "HANLIN_MINIAPPS_SHORTCUTS"

    def stable_id(kind, name):
        return "AC1E" + hashlib.sha256(("shortcuts:" + kind + ":" + name).encode()).hexdigest()[:20].upper()

    project = parse_project(text)
    objects = project["objects"]
    matches = [key for key, value in objects.items()
               if value.get("isa") == "XCRemoteSwiftPackageReference"
               and value.get("repositoryURL", "").removesuffix(".git") == repository]
    if len(matches) > 1:
        raise ValueError("Duplicate Shortcuts SDK package reference")
    package_id = matches[0] if matches else stable_id("package", repository)
    text = insert_object(text, "XCRemoteSwiftPackageReference", package_id,
        "\t\t\tisa = XCRemoteSwiftPackageReference;\n"
        "\t\t\trepositoryURL = " + json.dumps(repository) + ";\n"
        "\t\t\trequirement = { kind = revision; revision = " + revision + "; };\n")
    def pin(block):
        return re.sub(r'("?(?:requirement)"? = )\{[\s\S]*?\};',
                      lambda match: match[1] + "{ kind = revision; revision = " + revision + "; };",
                      block, count=1)
    text = edit_object(text, package_id, pin)
    refs = list(objects[project["rootObject"]]["packageReferences"])
    if package_id not in refs:
        refs.append(package_id)
    text = edit_object(text, project["rootObject"],
                       lambda block: replace_list(block, "packageReferences", refs))
    target_id, target = next((key, value) for key, value in objects.items()
                            if value.get("isa") == "PBXNativeTarget" and value.get("name") == "HanlinMiniApps")
    declared = list(target["packageProductDependencies"])
    phase = next(key for key in target["buildPhases"] if objects[key]["isa"] == "PBXFrameworksBuildPhase")
    linked = list(objects[phase]["files"])
    for product in products:
        product_id = stable_id("product", product)
        build_id = stable_id("build", product)
        text = insert_object(text, "XCSwiftPackageProductDependency", product_id,
            "\t\t\tisa = XCSwiftPackageProductDependency;\n"
            "\t\t\tpackage = " + package_id + ";\n\t\t\tproductName = " + product + ";\n")
        text = insert_object(text, "PBXBuildFile", build_id,
            "\t\t\tisa = PBXBuildFile;\n\t\t\tproductRef = " + product_id + ";\n")
        if product_id not in declared:
            declared.append(product_id)
        if build_id not in linked:
            linked.append(build_id)
    text = edit_object(text, target_id, lambda block: replace_list(block, "packageProductDependencies", declared))
    text = edit_object(text, phase, lambda block: replace_list(block, "files", linked))
    for config_id in objects[target["buildConfigurationList"]]["buildConfigurations"]:
        previous = objects[config_id]["buildSettings"].get("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "$(inherited)")
        values = list(previous) if isinstance(previous, list) else shlex.split(previous)
        if flag not in values:
            values.append(flag)
        setting = "SWIFT_ACTIVE_COMPILATION_CONDITIONS = " + json.dumps(" ".join(values)) + ";"
        def set_flag(block):
            pattern = r'"?SWIFT_ACTIVE_COMPILATION_CONDITIONS"? = (?:\([\s\S]*?\)|[^;]+);'
            if re.search(pattern, block):
                return re.sub(pattern, lambda _: setting, block, count=1)
            return re.sub(r'("?buildSettings"? = \{)', lambda match: match[1] + "\n\t\t\t\t" + setting,
                          block, count=1)
        text = edit_object(text, config_id, set_flag)
    return text


def update(package=None):
    if package is None:
        package = json.loads(subprocess.check_output(
            ["swift", "package", "--package-path", str(ROOT), "dump-package"], text=True, timeout=120))
    closure = application_product_closure(package)
    text=FILE.read_text();project=parse_project(text);objects=project["objects"]
    root=objects[project["rootObject"]]
    old=[key for key in root["packageReferences"] if objects[key]["isa"]=="XCLocalSwiftPackageReference" and key!=ROOT_PACKAGE]
    for key in old:
        text=re.sub(r'("?package"? = )"?'+key+r'"?(?: /\*.*?\*/)?;',r"\g<1>"+ROOT_PACKAGE+" /* HanlinSDK */;",text)
    refs=[key for key in root["packageReferences"] if key not in old]
    if ROOT_PACKAGE not in refs:refs.append(ROOT_PACKAGE)
    text=edit_object(text,project["rootObject"],lambda b:replace_list(b,"packageReferences",refs))
    text=insert_object(text,"XCLocalSwiftPackageReference",ROOT_PACKAGE,
        "\t\t\tisa = XCLocalSwiftPackageReference;\n\t\t\trelativePath = \".\";\n")
    for key in old:
        m=object_span(text,key);text=text[:m.start()]+text[m.end():]
    for name,key in PRODUCTS.items():
        existing = objects.get(key)
        if existing and (existing.get("isa") != "XCSwiftPackageProductDependency"
                         or existing.get("productName") != name):
            raise ValueError("SDK product identifier is occupied: " + name + " / " + key)
        text=insert_object(text,"XCSwiftPackageProductDependency",key,
            "\t\t\tisa = XCSwiftPackageProductDependency;\n\t\t\tpackage = "+ROOT_PACKAGE+";\n\t\t\tproductName = "+name+";\n")
    objects=parse_project(text)["objects"]
    targets={v["name"]:(k,v) for k,v in objects.items() if v.get("isa")=="PBXNativeTarget"}
    for index,(name,required) in enumerate(TARGET_PRODUCTS.items()):
        key,target=targets[name]
        products=list(target.get("packageProductDependencies",[]))
        if name == "HanlinScriptingWidgets":
            products = [ref for ref in products if ref != PRODUCTS["HanlinExpoWidgetsOriginal"]]
        for product in required:
            if PRODUCTS[product] not in products:products.append(PRODUCTS[product])
        owner = HOST_LINK_OWNERS.get(name)
        if owner:
            # Xcode also derives product graph/link inputs from declarations.
            # Keep independent products; only remove proven Application members.
            products = [ref for ref in products
                        if objects[ref]["productName"] == owner
                        or not product_is_covered(objects[ref], objects, closure)]
        def set_products(block):
            if "packageProductDependencies" not in block:
                marker = "\t\t\tproductType = "
                assert marker in block, name
                block = block.replace(marker, "\t\t\tpackageProductDependencies = ();\n" + marker, 1)
            return replace_list(block,"packageProductDependencies",products)
        text=edit_object(text,key,set_products)
        phase=next(k for k in target["buildPhases"] if objects[k]["isa"]=="PBXFrameworksBuildPhase")
        linked=list(objects[phase]["files"])
        if name == "HanlinScriptingWidgets":
            linked = [key for key in linked
                      if objects[key].get("productRef") != PRODUCTS["HanlinExpoWidgetsOriginal"]]
        if owner:
            # Preserve native/system references and independent host products.
            linked = [key for key in linked
                      if "productRef" not in objects[key]
                      or objects[objects[key]["productRef"]]["productName"] == owner
                      or not product_is_covered(objects[objects[key]["productRef"]], objects, closure)]
        if name=="HanlinApp":
            linked=[k for k in linked if objects[k].get("fileRef") not in {"A10000000000000000000020","A10000000000000000000021"}]
        for offset,product in enumerate(required):
            if owner and product != owner and product in closure[0]:
                continue
            build_id=EXTRA_PRODUCT_BUILDS.get((name,product))
            if build_id is None:
                assert offset < 4, "Allocate an explicit free ID for an additional target product"
                build_id="AC19"+f"{10+index*4+offset:020X}"
            if build_id not in linked:linked.append(build_id)
            text=insert_object(text,"PBXBuildFile",build_id,
                "\t\t\tisa = PBXBuildFile;\n\t\t\tproductRef = "+PRODUCTS[product]+";\n")
        text=edit_object(text,phase,lambda b:replace_list(b,"files",linked))
        if name == "HanlinMiniApps":
            # The genuine Expo Widgets push switch uses the same APNs signing
            # environments as the original AI app, with its own bundle identity.
            ai_target = targets["HanlinApp"][1]
            ai_configs = {objects[c]["name"]: objects[c] for c in
                          objects[ai_target["buildConfigurationList"]]["buildConfigurations"]}
            for config in objects[target["buildConfigurationList"]]["buildConfigurations"]:
                config_name = objects[config]["name"]
                environment = ai_configs[config_name]["buildSettings"]["APS_ENVIRONMENT"]
                def push_setting(block, value=environment):
                    setting = "APS_ENVIRONMENT = " + json.dumps(value) + ";"
                    pattern = r'"?APS_ENVIRONMENT"? = [^;]+;'
                    if re.search(pattern, block):
                        return re.sub(pattern, lambda _: setting, block, count=1)
                    return re.sub(r'("?buildSettings"? = \{)',
                                  lambda match: match.group(1) + "\n\t\t\t\t" + setting,
                                  block, count=1)
                text = edit_object(text, config, push_setting)
        host_modules={"HanlinApp":"HanlinApp", "HanlinScriptingWidgets":"HanlinScriptingWidgetsHost"}
        if name in host_modules:
            # The SDK owns the original implementation module names, preserving
            # SwiftData and persisted AppIntent/AppEntity/ActivityAttributes identity.
            for config in objects[target["buildConfigurationList"]]["buildConfigurations"]:
                def settings(b):
                    module=host_modules[name]
                    if name == "HanlinApp":
                        b,count=re.subn(r'"?PRODUCT_NAME"? = [^;]+;',
                                        "PRODUCT_NAME = AI_Hanlin;",b,count=1)
                        if count != 1:
                            raise ValueError("Missing original app product name")
                    if "PRODUCT_MODULE_NAME" in b:
                        return re.sub(r'"?PRODUCT_MODULE_NAME"? = [^;]+;',
                                      "PRODUCT_MODULE_NAME = "+module+";",b)
                    return re.sub(r'("?PRODUCT_NAME"? = [^;]+;)',
                                  lambda match: match[0]+'\n\t\t\t\tPRODUCT_MODULE_NAME = '+module+';',b,count=1)
                text=edit_object(text,config,settings)
    # The standalone MiniApps executable compiles the same small original
    # runtime/provider closure. Runtime configuration must not pull the chat
    # model or AgentCore into this product.
    mini=targets["HanlinMiniApps"][1]
    source_phase=next(k for k in mini["buildPhases"] if objects[k]["isa"]=="PBXSourcesBuildPhase")
    source_files=list(objects[source_phase]["files"])
    shared=["AI_HLY/Downstream/SDK/HanlinApplicationResources.swift",
            "AI_HLY/Downstream/RuntimeCore/Core/HanlinApplicationRuntimeConfiguration.swift",
            "AI_HLY/Downstream/ProductSplitIntegration/HanlinMiniAppsForegroundBridge.swift",
            "AI_HLY/Downstream/ProductSplitIntegration/HanlinMiniAppsCatalogView.swift",
            "AI_HLY/Downstream/TorahStudy/TorahOCRService.swift",
            "AI_HLY/Downstream/TorahStudy/TorahPhotoStudyCaptureView.swift",
            "AI_HLY/Downstream/TorahStudy/TorahSourceReaderView.swift",
            "AI_HLY/Downstream/TorahStudy/TorahStudyNavigationRouter.swift",
            "AI_HLY/NativeAppPlatform/AppsHub/MiniAppCardView.swift",
            "AI_HLY/NativeAppPlatform/AppsHub/NativeAppsAddSheet.swift",
            "AI_HLY/NativeAppPlatform/AppsHub/NativeAppsCatalogView.swift",
            "AI_HLY/NativeAppPlatform/Support/NativeAppColor.swift",
            "AI_HLY/Downstream/ProductSplitIntegration/MiniAppAuthoringDelivery.swift",
            "AI_HLY/Downstream/ScriptingPlatform/MiniAppImportDiagnosticsView.swift",
            "AI_HLY/Downstream/RuntimeCore/Core/MiniAppAuthoringService.swift",
            "AI_HLY/Downstream/ScriptingPlatform/HanlinNotificationApplicationDelegate.swift"]
    # The original sixteen slots end immediately before reserved test/resource
    # IDs. New system-entrypoint sources get stable, disjoint identities.
    system_sources = (
        "AI_HLY/Downstream/ScriptingPlatform/HanlinInstalledMiniAppEntity.swift",
        "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppCaptureCoordinator.swift",
        "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppCaptureInbox.swift",
        "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppSpotlightIndex.swift",
        "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppSystemCatalog.swift",
        "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppSystemEntrypointsView.swift",
    )
    shared.extend(system_sources)
    # The original Apple native screens and sealed workspace services are shared
    # by both executables. AI adapter and context-owner extensions remain in the
    # Application target; these are the same original implementation files.
    shared_runtime_sources = (
        "AI_HLY/Downstream/AgentSkills/ToolResultStore.swift",
        "AI_HLY/Downstream/Agents/HanlinAgentArtifactDescriptor.swift",
        "AI_HLY/Downstream/Agents/HanlinAgentWorkspaceCommand.swift",
        "AI_HLY/Downstream/HostServices/Adapters/SwiftMiniAppHostServicesAdapter.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+AccessorySetup.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+Bluetooth.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+Cloud.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+ContactsPresentation.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+Health.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+Media.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+MediaAudioConversion.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+MediaVideoCodec.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+MessageCompose.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+NFC.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+RoomPlan.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+ScreenCapture.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+SpeechSynthesis.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker+VisionKit.swift",
        "AI_HLY/Downstream/HostServices/System/HanlinSystemServicesBroker.swift",
        "AI_HLY/Downstream/RuntimeCore/Core/HanlinRuntimeAppleBinding.swift",
        "AI_HLY/Downstream/RuntimeCore/Core/RuntimeBackgroundContinuation.swift",
        "AI_HLY/Downstream/RuntimeCore/Core/Skills/SkillRuntimeContract.swift",
        "AI_HLY/Downstream/RuntimeCore/Core/Skills/SkillRuntimeRequirements.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/ApplePlaygroundSupport.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/ApplePlaygroundSavedSourcesView.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/HanlinAppleCodePlaygroundView.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/HanlinAppleDeveloperPlaygroundView.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/HanlinApplePlaygroundModel.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/RuntimeLogsView.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/MiniAppsCodeEditor.swift",
        "AI_HLY/Downstream/RuntimeCore/UI/MiniAppsDeveloperWorkspace.swift",
        "AI_HLY/Downstream/SDK/HanlinAgentWorkspaceAccess.swift",
        "AI_HLY/NativeAgentExtensions/UI/NativeUIBlock.swift",
        "AI_HLY/NativeAgentExtensions/UI/NativeUIRenderer.swift",
        "AI_HLY/NativeAgentExtensions/UI/NativeUIRetainedFileAccess.swift",
        "AI_HLY/NativeAgentExtensions/UI/NativeUIImageAnalysisView.swift",
        "AI_HLY/NativeAgentExtensions/UI/NativeUIImagePreviewDecoder.swift",
        "AI_HLY/NativeAppPlatform/Support/ActivityViewController.swift",
        "AI_HLY/NativeAgentExtensions/UI/NativeUIRetainedFileResolver.swift",
        "AI_HLY/NativeAppPlatform/Actions/NativeAppAction.swift",
        "AI_HLY/NativeAppPlatform/Actions/NativeAppActionBus.swift",
        "AI_HLY/NativeAppPlatform/AppsHub/NativeAppSessionContainerView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleAlarms/HanlinAppleAlarmRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleAlarms/HanlinAppleAlarmsController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleAlarms/HanlinAppleAlarmsNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleAlarms/HanlinAppleAlarmsView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothAccessorySetupController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothAccessorySetupView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothNativeAppController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothNativeAppView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothRoute+AccessorySetup.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleContacts/HanlinAppleContactsController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleContacts/HanlinAppleContactsNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleContacts/HanlinAppleContactsNativeViews.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleContacts/HanlinAppleContactsRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleContacts/HanlinAppleContactsView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMessageCompose/HanlinAppleMessageComposeController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMessageCompose/HanlinAppleMessageComposeNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMessageCompose/HanlinAppleMessageComposeNativeViews.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMessageCompose/HanlinAppleMessageComposeRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMessageCompose/HanlinAppleMessageComposeView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMusic/HanlinAppleMusicAccessState.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMusic/HanlinAppleMusicController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMusic/HanlinAppleMusicNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMusic/HanlinAppleMusicRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleMusic/HanlinAppleMusicView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleNFC/HanlinAppleNFCController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleNFC/HanlinAppleNFCNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleNFC/HanlinAppleNFCRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleNFC/HanlinAppleNFCView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/ApplePhotos/HanlinApplePhotosController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/ApplePhotos/HanlinApplePhotosNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/ApplePhotos/HanlinApplePhotosRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/ApplePhotos/HanlinApplePhotosView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleScreenCapture/HanlinAppleScreenCaptureController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleScreenCapture/HanlinAppleScreenCaptureNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleScreenCapture/HanlinAppleScreenCaptureRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleScreenCapture/HanlinAppleScreenCaptureView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleTranslation/HanlinAppleTranslationController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleTranslation/HanlinAppleTranslationDraft.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleTranslation/HanlinAppleTranslationNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleTranslation/HanlinAppleTranslationRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleTranslation/HanlinAppleTranslationView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleRoomPlanController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleRoomPlanView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleVisionKitController.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleVisionKitNativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleVisionKitNativeViews.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleVisionKitRoute+RoomPlan.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleVisionKitRoute.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleVisionKitView.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/BuiltinAppsIndex.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Sefaria/NativeAppSefariaAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Sefaria/NativeAppSefariaExports.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Sefaria/NativeAppSefariaImports.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Sefaria/NativeAppSefariaIndex.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/TextStudio/NativeAppTextStudioAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/TextStudio/NativeAppTextStudioExports.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/TextStudio/NativeAppTextStudioImports.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/TextStudio/NativeAppTextStudioIndex.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Wikipedia/NativeAppWikipediaAppModule.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Wikipedia/NativeAppWikipediaExports.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Wikipedia/NativeAppWikipediaImports.swift",
        "AI_HLY/NativeAppPlatform/BuiltinApps/Wikipedia/NativeAppWikipediaIndex.swift",
        "AI_HLY/NativeAppPlatform/Capabilities/NativeCapabilityRegistry.swift",
        "AI_HLY/NativeAppPlatform/Capabilities/NativeCapabilityRequest.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppAppearance.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppCategory.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppContext.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppEntryPointKind.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppManifest.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppModule.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppPresentation.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppRegistry.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppSession.swift",
        "AI_HLY/NativeAppPlatform/Core/NativeAppSessionEnvironment.swift",
        "AI_HLY/NativeAppPlatform/Routing/NativeAppRoute.swift",
        "AI_HLY/NativeAppPlatform/Routing/NativeAppRouter.swift",
        "AI_HLY/NativeAppPlatform/Services/NativeAppNetworkBroker.swift",
        "AI_HLY/NativeAppPlatform/Services/NativeAppOpenURLBroker.swift",
        "AI_HLY/NativeAppPlatform/Services/NativeAppPasteboardBroker.swift",
        "AI_HLY/NativeAppPlatform/Services/NativeAppPlatformServices.swift",
        "AI_HLY/NativeAppPlatform/Services/NativeAppStorageBroker.swift",
        "AI_HLY/NativeAppPlatform/Support/NativeAppJSON.swift",
    )
    shared.extend(shared_runtime_sources)
    shared_group="F9F4C452EBF2FA6B1274B4D7"
    shared_children=list(objects[shared_group]["children"])
    for index,path in enumerate(shared):
        file_id="AC19"+f"{256+index*2:020X}"
        build_id="AC19"+f"{257+index*2:020X}"
        if path in system_sources or path in shared_runtime_sources:
            file_id = "AC1C" + hashlib.sha256(("file:" + path).encode()).hexdigest()[:20].upper()
            build_id = "AC1C" + hashlib.sha256(("build:" + path).encode()).hexdigest()[:20].upper()
        text=insert_object(text,"PBXFileReference",file_id,
            "\t\t\tisa = PBXFileReference;\n\t\t\tlastKnownFileType = sourcecode.swift;\n\t\t\tpath = "+json.dumps(path)+";\n\t\t\tsourceTree = SOURCE_ROOT;\n")
        text=insert_object(text,"PBXBuildFile",build_id,
            "\t\t\tisa = PBXBuildFile;\n\t\t\tfileRef = "+file_id+";\n")
        if build_id not in source_files:source_files.append(build_id)
        if file_id not in shared_children:shared_children.append(file_id)
    text=edit_object(text,source_phase,lambda b:replace_list(b,"files",source_files))
    text=edit_object(text,shared_group,lambda b:replace_list(b,"children",shared_children))
    resource_phase=next(k for k in mini["buildPhases"] if objects[k]["isa"]=="PBXResourcesBuildPhase")
    # Original shared translations now belong to HanlinLocalization. The
    # executable keeps its original AppIcon, AccentColor and launch logo only.
    resource_files=[k for k in objects[resource_phase]["files"]
                    if objects[objects[k]["fileRef"]]["path"] != "AI_HLY/Downstream/RuntimeCore/Resources/RuntimeLocalizable.xcstrings"]
    text=edit_object(text,resource_phase,lambda b:replace_list(b,"files",resource_files))
    # Run the canonical public-bundle tests in the actual application scheme as
    # well as the package scheme, without maintaining another test source.
    unit=targets["AI_HLYTests"][1]
    unit_phase=next(k for k in unit["buildPhases"] if objects[k]["isa"]=="PBXSourcesBuildPhase")
    unit_files=list(objects[unit_phase]["files"])
    test_file="AC1900000000000000000120"
    test_build="AC1900000000000000000121"
    text=insert_object(text,"PBXFileReference",test_file,
        "\t\t\tisa = PBXFileReference;\n\t\t\tlastKnownFileType = sourcecode.swift;\n\t\t\tpath = \"Packages/HanlinPresentationSDK/Tests/HanlinLocalizationTests/HanlinLocalizationTests.swift\";\n\t\t\tsourceTree = SOURCE_ROOT;\n")
    text=insert_object(text,"PBXBuildFile",test_build,
        "\t\t\tisa = PBXBuildFile;\n\t\t\tfileRef = "+test_file+";\n")
    if test_build not in unit_files:unit_files.append(test_build)
    # Run the unchanged mounted-input SDK cases in the original app host,
    # whose real foreground UIWindowScene is required by those five cases.
    rich_test_file="AC1900000000000000000122"
    rich_test_build="AC1900000000000000000123"
    text=insert_object(text,"PBXFileReference",rich_test_file,
        "\t\t\tisa = PBXFileReference;\n\t\t\tlastKnownFileType = sourcecode.swift;\n\t\t\tpath = \"Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/HanlinRichDocumentMountedInputTests.swift\";\n\t\t\tsourceTree = SOURCE_ROOT;\n")
    text=insert_object(text,"PBXBuildFile",rich_test_build,
        "\t\t\tisa = PBXBuildFile;\n\t\t\tfileRef = "+rich_test_file+";\n")
    if rich_test_build not in unit_files:unit_files.append(rich_test_build)
    text=edit_object(text,unit_phase,lambda b:replace_list(b,"files",unit_files))
    # Native binary targets are linked/embedded by the SDK graph. Retain the
    # standalone MiniApps target's original independent framework phases.
    text=edit_object(text,"D79AD5752DB545F9000646D4",lambda b:replace_list(b,"files",[]))
    exception="A10000000000000000000030"
    excluded=set(objects[exception]["membershipExceptions"])
    for file in (ROOT/"AI_HLY").rglob("*"):
        if file.is_file() and file.suffix in {".swift",".mm",".m",".h",".hpp"} and file.name!="AI_HLY.swift":
            excluded.add(file.relative_to(ROOT/"AI_HLY").as_posix())
    # These originals are packaged once by the SDK. App icons, launch screen and
    # host InfoPlist localizations remain executable-owned.
    excluded.update(["Downstream","Resource","RuntimeHostResources.zip"])
    text=edit_object(text,exception,lambda b:replace_list(b,"membershipExceptions",sorted(excluded)))
    # AppIntents' compiler accepts .main for statically linked package metadata.
    # Project the single SDK catalog into a namespaced table in each executable;
    # never copy translations into host source or change general SDK localization.
    from generate_app_intents_resources import OUTPUT, render
    if not OUTPUT.exists() or OUTPUT.read_text() != render():
        raise ValueError("Run Scripts/SDK/generate_app_intents_resources.py first")
    intents_file = "AC1900000000000000000130"
    text=insert_object(text,"PBXFileReference",intents_file,
        "\t\t\tisa = PBXFileReference;\n\t\t\tlastKnownFileType = text.json.xcstrings;\n"
        "\t\t\tpath = \"Packages/HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings\";\n"
        "\t\t\tsourceTree = SOURCE_ROOT;\n")
    for name, build in [("HanlinApp", "AC1900000000000000000131"),
                        ("HanlinScriptingWidgets", "AC1900000000000000000132"),
                        ("HanlinMiniApps", "AC1900000000000000000133")]:
        target=targets[name][1]
        phase=next(k for k in target["buildPhases"] if objects[k]["isa"]=="PBXResourcesBuildPhase")
        files=list(objects[phase]["files"])
        text=insert_object(text,"PBXBuildFile",build,
            "\t\t\tisa = PBXBuildFile;\n\t\t\tfileRef = "+intents_file+";\n")
        if build not in files: files.append(build)
        text=edit_object(text,phase,lambda b:replace_list(b,"files",files))
    group=root["mainGroup"]
    children=list(objects[group]["children"])
    if intents_file not in children: children.append(intents_file)
    text=edit_object(text,group,lambda b:replace_list(b,"children",children))
    sys.path.insert(0, str(ROOT / "Scripts/ProductSplit"))
    from miniapps_extensions import wire_miniapps_extensions
    # Clone standalone extensions first, then preserve the same original
    # Expo import context for every app, unit-test and widget consumer.
    text = wire_miniapps_extensions(text, edit_object, replace_list, insert_object, sdk_products=PRODUCTS)
    text = wire_widget_cxx_imports(text, package)
    text = wire_miniapps_ios_system_resources(text)
    text = wire_original_source_fixtures(text)
    text = wire_miniapps_hosted_test_link_ownership(text)
    text = wire_miniapps_shortcuts(text)
    parse_project(text)
    return text

if __name__=="__main__":
    parser=argparse.ArgumentParser();parser.add_argument("--check",action="store_true");args=parser.parse_args()
    text=update()
    if args.check:
        if text!=FILE.read_text():raise SystemExit("SDK project wiring is stale; run Scripts/SDK/update_project.py")
    else:FILE.write_text(text)
    print("Original application source ownership: SDK; executable entry point: AI_HLY/AI_HLY.swift")
