#!/usr/bin/env python3
"""Derive one public package graph from canonical Hanlin module manifests.

No implementation is copied: targets retain their original source directories.
Top-level module packages are flattened; nested dynamic packages keep product edges.
Run after changing any module manifest; --check detects stale generation.
"""
from pathlib import Path
import argparse, collections, concurrent.futures, hashlib, json, os, subprocess, sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts/CI/IntegrationValidation"))
from project_graph import parse_project

APPLICATION_PRODUCTS = ROOT / "Scripts/SDK/application_products.json"
DEFAULT_PROFILE = "default"
COREAI_APPLICATION_PROFILE = "application-coreai27"
PROFILES = (DEFAULT_PROFILE, COREAI_APPLICATION_PROFILE)
COREAI_URL = "https://github.com/apple/coreai-models"
COREAI_REVISION = "d18e4ac0cd0f98ae086ad6d7294da8e14c7f235f"


def validate_profile(profile, selected_products=None):
    if profile not in PROFILES:
        raise ValueError("Unknown application build profile: " + str(profile))
    if profile != DEFAULT_PROFILE and selected_products is not None:
        raise ValueError("The CoreAI application profile requires the complete original graph; --products is unsupported")


def profile_definition(profile):
    validate_profile(profile)
    if profile == DEFAULT_PROFILE:
        return None
    return {"name": COREAI_APPLICATION_PROFILE,
            "platforms": {"iOS": "27.0", "macOS": "27.0"},
            "applicationTarget": "AI_Hanlin", "runtimeTarget": "HanlinCoreAI",
            "dependency": {"url": COREAI_URL, "revision": COREAI_REVISION,
                           "product": "CoreAILM", "module": "CoreAILanguageModels"}}

NODE_BRIDGE_PACKAGE = "AI_HLY/Downstream/RuntimeCore/Node"


def read_manifest(path):
    run = subprocess.run(["swift", "package", "--package-path", str(path), "dump-package"],
                         capture_output=True, text=True, check=True)
    return json.loads(run.stdout)


def filesystem_dependency(value, folder, root=None):
    """Keep the declared resolution name, not a generic Sources/Native basename."""
    root = (ROOT if root is None else Path(root)).resolve()
    item = value["fileSystem"][0]
    path = Path(item["path"])
    if not path.is_absolute():
        path = root / folder / path
    lexical = Path(os.path.abspath(path))
    resolved = path.resolve()
    if resolved != lexical or not resolved.is_relative_to(root) or resolved == root:
        raise ValueError("Filesystem package escapes canonical source ownership: " + str(path))
    if not (resolved / "Package.swift").is_file():
        raise ValueError("Missing canonical package manifest: " + str(resolved))
    identity = item["identity"].lower()
    name = item.get("nameForTargetDependencyResolutionOnly") or item["identity"]
    return {"name": name, "identity": identity, "path": resolved.relative_to(root).as_posix()}


def add_filesystem_dependency(packages, value):
    key = value["name"].lower()
    existing = packages.get(key)
    if existing and existing != value:
        raise ValueError("Conflicting filesystem package name: " + value["name"])
    for other in packages.values():
        if other["identity"] == value["identity"] and other["path"] != value["path"]:
            raise ValueError("Ambiguous filesystem package identity: " + value["identity"])
        if other["path"] == value["path"] and other["name"].lower() != key:
            raise ValueError("Ambiguous filesystem package alias: " + value["path"])
    packages[key] = value


def retained_package_manifests(packages, root_targets):
    """Record the real declared nested graph without flattening its modules."""
    pending = list(packages.values())
    visited, identities, owners, result = {}, {}, {name: "." for name in root_targets}, []
    edge_count = len(pending)
    while pending:
        item = pending.pop(0)
        folder = item["path"]
        if folder in visited:
            if visited[folder] != item["identity"]:
                raise ValueError("Conflicting retained package identity: " + folder)
            continue
        prior = identities.get(item["identity"])
        if prior and prior != folder:
            raise ValueError("Duplicate retained package identity: " + item["identity"])
        identities[item["identity"]] = folder
        visited[folder] = item["identity"]
        manifest = read_manifest(ROOT / folder)
        for target in manifest["targets"]:
            name = target["name"]
            if name in owners:
                raise ValueError("Duplicate module across package boundary: " + name)
            owners[name] = folder
        children = {}
        for dependency in manifest["dependencies"]:
            if "fileSystem" in dependency:
                child = filesystem_dependency(dependency, folder)
                add_filesystem_dependency(children, child)
        edge_count += len(children)
        pending.extend(children.values())
        result.append({**item, "packageName": manifest["name"],
                       "manifestSHA256": hashlib.sha256((ROOT / folder / "Package.swift").read_bytes()).hexdigest(),
                       "targets": [target["name"] for target in manifest["targets"]],
                       "dependencies": list(children.values())})
    return sorted(result, key=lambda item: item["path"]), edge_count

def quoted(value):
    # Absolute package-directory arguments are evaluated at consumer location.
    encoded = json.dumps(value, ensure_ascii=False)
    return encoded.replace(str(ROOT), r"\(Context.packageDirectory)")

def array(values):
    return "[" + ", ".join(values) + "]"

PLATFORMS = {"ios":"iOS","macos":"macOS","tvos":"tvOS","watchos":"watchOS",
             "visionos":"visionOS","maccatalyst":"macCatalyst","linux":"linux","windows":"windows"}

def condition(value):
    if not value: return ""
    args=[]
    if value.get("platformNames"):
        args.append("platforms: "+array("."+PLATFORMS[x] for x in value["platformNames"]))
    if value.get("config"): args.append("configuration: ."+value["config"])
    if value.get("traits"): args.append("traits: "+array(quoted(x) for x in value["traits"]))
    return ".when("+", ".join(args)+")"

def get_manifests(profile=DEFAULT_PROFILE):
    validate_profile(profile)
    paths=sorted((ROOT/"Packages").glob("*/Package.swift"))
    # Keep the optional Apple 27 runtime outside shared macOS 26 product closures.
    excluded = {"HanlinSwiftUIBridgeGenerator"}
    if profile == DEFAULT_PROFILE:
        excluded.add("HanlinCoreAI")
    elif not (ROOT/"Packages/HanlinCoreAI/Package.swift").is_file():
        raise ValueError("The optional CoreAI application manifest is missing")
    paths=[p for p in paths if p.parent.name not in excluded]
    # A focused native run may override the nested Torah package's dependency.
    # The public graph must always retain its declared source-control pin.
    manifest_environment = dict(os.environ)
    manifest_environment.pop("TORAH_INSPECTOR_KIT_PATH", None)
    def read(path):
        run=subprocess.run(["swift","package","--package-path",str(path.parent),"dump-package"],
                           capture_output=True,text=True,check=True,env=manifest_environment)
        return path.parent.relative_to(ROOT).as_posix(),json.loads(run.stdout)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        return list(pool.map(read,paths))

def source_dependency(dep):
    obj=dep["sourceControl"][0]
    url=obj["location"]["remote"][0]["urlString"]
    req=obj["requirement"]
    if "revision" in req: rule="revision: "+quoted(req["revision"][0])
    elif "exact" in req: rule="exact: "+quoted(req["exact"][0])
    elif "branch" in req: rule="branch: "+quoted(req["branch"][0])
    elif "range" in req:
        v=req["range"][0];rule=quoted(v["lowerBound"])+"..<"+quoted(v["upperBound"])
    else: raise ValueError("Unsupported dependency "+repr(dep))
    return obj["identity"].lower(),url,rule

def setting(value):
    kind,args=next(iter(value["kind"].items()))
    raw=args.get("_0")
    suffix=condition(value.get("condition"))
    if kind=="unsafeFlags": first=array(quoted(x) for x in raw)
    elif kind=="interoperabilityMode": first="."+raw
    elif kind=="swiftLanguageMode": first=".v"+raw
    else: first=quoted(raw)
    if args.get("_1") is not None: first+=", to: "+quoted(args["_1"])
    return "."+kind+"("+first+(", "+suffix if suffix else "")+")"

def dependency(value, local_products):
    if "product" in value:
        name,package,aliases,cond=value["product"]
        if package.lower() in local_products:
            targets=local_products[package.lower()][name]
            return [".target(name: "+quoted(n)+(", condition: "+condition(cond) if cond else "")+")" for n in targets]
        out=".product(name: "+quoted(name)+", package: "+quoted(package)
        if aliases: out+=", moduleAliases: "+repr(aliases)
        if cond: out+=", condition: "+condition(cond)
        return [out+")"]
    key,parts=next(iter(value.items()))
    name,cond=parts
    return [".target(name: "+quoted(name)+(", condition: "+condition(cond) if cond else "")+")"]

def target(value, folder, local_products):
    kind=value["type"]
    path=folder+"/"+value.get("path",("Tests/" if kind=="test" else "Sources/")+value["name"])
    if kind=="binary":
        if value.get("url"):
            return ".binaryTarget(name: "+quoted(value["name"])+", url: "+quoted(value["url"])+", checksum: "+quoted(value["checksum"])+")"
        return ".binaryTarget(name: "+quoted(value["name"])+", path: "+quoted(path)+")"
    functions={"regular":"target","test":"testTarget","executable":"executableTarget","system":"systemLibrary"}
    args=["name: "+quoted(value["name"])]
    deps=[d for item in value["dependencies"] for d in dependency(item,local_products)]
    if deps: args.append("dependencies: "+array(deps))
    args.append("path: "+quoted(path))
    if kind == "system" and value.get("pkgConfig"):
        args.append("pkgConfig: " + quoted(value["pkgConfig"]))
    if value["exclude"]: args.append("exclude: "+array(quoted(x) for x in value["exclude"]))
    if value.get("sources") is not None: args.append("sources: "+array(quoted(x) for x in value["sources"]))
    if value["resources"]:
        resources=[]
        for res in value["resources"]:
            name,options=next(iter(res["rule"].items()))
            extra=", localization: ."+options["localization"] if options.get("localization") else ""
            resources.append("."+name+"("+quoted(res["path"])+extra+")")
        args.append("resources: "+array(resources))
    if value.get("publicHeadersPath") is not None: args.append("publicHeadersPath: "+quoted(value["publicHeadersPath"]))
    tools={"c":"cSettings","cxx":"cxxSettings","swift":"swiftSettings","linker":"linkerSettings"}
    for tool,key in tools.items():
        values=[setting(x) for x in value["settings"] if x["tool"]==tool]
        if values: args.append(key+": "+array(values))
    return "."+functions[kind]+"(\n            "+",\n            ".join(args)+"\n        )"

def application_dependencies(local_products, dependencies):
    """The SDK implementation owns its dependencies, independently of thin hosts."""
    definition = json.loads(APPLICATION_PRODUCTS.read_text())
    if definition.get("schemaVersion") != 1 or definition.get("module") != "AI_Hanlin":
        raise ValueError("Unsupported canonical application dependency definition")
    entries = definition.get("products")
    if not isinstance(entries, list) or not entries:
        raise ValueError("Canonical application products must not be empty")
    result, seen = [], set()
    for entry in entries:
        if not isinstance(entry, dict) or set(entry) != {"product", "package"}:
            raise ValueError("Malformed canonical application product")
        name, owner = entry["product"], entry["package"]
        if not isinstance(name, str) or not name or not isinstance(owner, str) or not owner:
            raise ValueError("Canonical application product requires a name and package")
        identity = (name, owner.lower())
        if identity in seen or name == "HanlinApplication":
            raise ValueError("Duplicate or recursive application product: " + name)
        seen.add(identity)
        if owner == "HanlinSDK":
            matches = [products[name] for products in local_products.values() if name in products]
            if len(matches) != 1:
                raise ValueError("Missing or ambiguous canonical application product: " + name)
            result.extend(quoted(target_name) for target_name in matches[0])
        else:
            if owner.lower() not in dependencies:
                raise ValueError("Missing canonical application package: " + owner)
            result.append(".product(name: " + quoted(name) + ", package: " + quoted(owner) + ")")
    return result


def application_external_packages():
    """App-owned library pins live beside the canonical application products."""
    definition = json.loads(APPLICATION_PRODUCTS.read_text())
    result = []
    seen = set()
    for item in definition.get("externalPackages", []):
        if not isinstance(item, dict) or set(item) != {"url", "exact"}:
            raise ValueError("Malformed canonical application package")
        url, version = item["url"], item["exact"]
        if not isinstance(url, str) or not url.startswith("https://") or not isinstance(version, str) or not version:
            raise ValueError("Application package requires HTTPS URL and exact version")
        identity = url.rstrip("/").removesuffix(".git").split("/")[-1].lower()
        if not identity or identity in seen:
            raise ValueError("Duplicate canonical application package: " + identity)
        seen.add(identity)
        result.append((identity, url, "exact: " + quoted(version)))
    return result



def standalone_miniapps_package_references(objects, canonical_packages=()):
    """Keep proven exclusive standalone libraries outside the shared SDK graph.

    Declared Swift and application dependencies remain authoritative. Unknown,
    orphaned or shared Xcode products retain the original lock-pin requirement.
    """
    consumers = collections.defaultdict(set)
    claimed_products = set()
    for target in objects.values():
        if target.get("isa") != "PBXNativeTarget":
            continue
        products = set(target.get("packageProductDependencies", []))
        for phase_key in target.get("buildPhases", []):
            if phase_key not in objects:
                return set()
            phase = objects[phase_key]
            # A second host can consume a package through an embed/copy phase
            # without a duplicate target declaration or framework link.
            for build_key in phase.get("files", []):
                if build_key not in objects:
                    return set()
                product = objects[build_key].get("productRef")
                if product:
                    products.add(product)
        for product_key in products:
            product = objects.get(product_key, {})
            if product.get("isa") != "XCSwiftPackageProductDependency":
                return set()
            claimed_products.add(product_key)
            reference = product.get("package")
            if reference:
                consumers[reference].add((target.get("name"), target.get("productType")))
    for product_key, product in objects.items():
        reference = product.get("package")
        if (product.get("isa") == "XCSwiftPackageProductDependency"
                and reference and product_key not in claimed_products):
            consumers[reference].add((None, None))
    canonical = {name.lower() for name in canonical_packages}
    exclusive = set()
    for reference, owners in consumers.items():
        package = objects.get(reference, {})
        if package.get("isa") != "XCRemoteSwiftPackageReference":
            continue
        url = package.get("repositoryURL", "")
        identity = url.rstrip("/").removesuffix(".git").split("/")[-1].lower()
        if (identity and identity not in canonical
                and owners == {("HanlinMiniApps", "com.apple.product-type.application")}):
            exclusive.add(reference)
    return exclusive


def generate(selected_products=None, *, profile=DEFAULT_PROFILE, include_test_targets=None):
    validate_profile(profile, selected_products)
    import re
    if include_test_targets is None:
        include_test_targets = []
    if not isinstance(include_test_targets, list) or not all(
            isinstance(name, str) and re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", name)
            for name in include_test_targets):
        raise ValueError("SDK test targets must be an array of exact canonical target names")
    if len(set(include_test_targets)) != len(include_test_targets):
        raise ValueError("SDK test target selection contains duplicate names")
    if include_test_targets and (profile != DEFAULT_PROFILE or not selected_products):
        raise ValueError("Explicit test targets require a default selected-product profile")
    manifests=get_manifests(profile)
    products={};local_products={};targets=[];deps={};product_targets={};target_edges={};target_remote={}
    filesystem = {}
    flattened_folders = {folder for folder, _ in manifests}
    for folder,manifest in manifests:
        local_products[manifest["name"].lower()]={p["name"]:p["targets"] for p in manifest["products"]}
        for p in manifest["products"]:
            product_targets[p["name"]]=p["targets"]
            if p["name"] in products: raise ValueError("Duplicate product "+p["name"])
            if "library" in p["type"]:
                mode=p["type"]["library"][0]
                extra="" if mode=="automatic" else ", type: ."+mode
                products[p["name"]]=".library(name: "+quoted(p["name"])+extra+", targets: "+array(quoted(x) for x in p["targets"])+")"
        for dep in manifest["dependencies"]:
            if "sourceControl" in dep:
                identity,url,rule=source_dependency(dep)
                existing=deps.get(identity)
                if existing and existing[1]!=rule: raise ValueError("Conflicting dependency requirements: "+identity)
                deps[identity]=(url,rule)
            elif "fileSystem" in dep:
                item = filesystem_dependency(dep, folder)
                if item["path"] not in flattened_folders:
                    add_filesystem_dependency(filesystem, item)
    add_filesystem_dependency(filesystem, {"name": "HanlinNodeBridge", "identity": "node",
                                          "path": NODE_BRIDGE_PACKAGE})
    if set(filesystem) & set(deps):
        raise ValueError("Filesystem package name conflicts with remote package")
    for identity, url, rule in application_external_packages():
        existing = deps.get(identity)
        if existing and existing != (url, rule):
            raise ValueError("Conflicting application dependency: " + identity)
        deps[identity] = (url, rule)
    project=parse_project((ROOT/"AI_HLY.xcodeproj/project.pbxproj").read_text())
    objects=project["objects"]
    # Keep the actual pinned app dependencies, including frameworks used only
    # by its original full application implementation.
    locks=json.loads((ROOT/"AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved").read_text())
    pins={p["identity"].lower():p for p in locks["pins"]}
    canonical_application_packages = {
        item["package"].lower()
        for item in json.loads(APPLICATION_PRODUCTS.read_text()).get("products", [])
        if isinstance(item, dict) and isinstance(item.get("package"), str)
    }
    standalone_references = standalone_miniapps_package_references(
        objects, canonical_application_packages)
    for reference, obj in objects.items():
        if obj.get("isa")!="XCRemoteSwiftPackageReference": continue
        if reference in standalone_references: continue
        url=obj["repositoryURL"]
        identity=url.rstrip("/").removesuffix(".git").split("/")[-1].lower()
        pin=pins.get(identity)
        if identity not in deps:
            if not pin: raise ValueError("No original lock pin for "+identity)
            deps[identity]=(url,"revision: "+quoted(pin["state"]["revision"]))
    if profile == COREAI_APPLICATION_PROFILE:
        expected = (COREAI_URL, "revision: " + quoted(COREAI_REVISION))
        if deps.get("coreai-models") != expected:
            raise ValueError("CoreAI application profile requires the exact official CoreAILM URL and revision")
    all_target_names=set()
    test_target_names=set()
    for folder,manifest in manifests:
        for t in manifest["targets"]:
            if t["name"] in all_target_names: raise ValueError("Duplicate target "+t["name"])
            all_target_names.add(t["name"])
            if t["type"] == "test":
                test_target_names.add(t["name"])
            edges=[];remote=set()
            for item in t["dependencies"]:
                if "product" in item:
                    name,owner,_,_=item["product"]
                    if owner.lower() in local_products:edges.extend(local_products[owner.lower()][name])
                    else:remote.add(owner.lower())
                else:edges.append(next(iter(item.values()))[0])
            target_edges[t["name"]]=edges
            target_remote[t["name"]]=remote
            targets.append(target(t,folder,local_products))
    unknown_tests=set(include_test_targets)-test_target_names
    if unknown_tests:
        raise ValueError("Unknown or non-test canonical targets: " + ", ".join(sorted(unknown_tests)))
    app_deps=application_dependencies(local_products, deps)
    if profile == COREAI_APPLICATION_PROFILE:
        runtime = local_products.get("hanlincoreai", {}).get("HanlinCoreAI")
        if runtime != ["HanlinCoreAI"] or not {"HanlinAgentCore", "HanlinChatCore"} <= set(target_edges.get("HanlinCoreAI", [])):
            raise ValueError("CoreAI must use the original flattened AgentCore and ChatCore targets")
        app_deps.append(quoted("HanlinCoreAI"))
    app_deps.append('.product(name: "HanlinNodeBridge", package: "HanlinNodeBridge")')
    app_deps.extend([quoted("HanlinPythonBridge"),quoted("HanlinA2UI"),quoted("HanlinLocalization"),
                     quoted("HanlinAgentActivityCore"),quoted("HanlinAgentActivityUI"),quoted("HanlinExtensionContracts"),quoted("HanlinWidgetUI"),quoted("HanlinMiniAppsUI"),quoted("HanlinMiniAppsBridge"),quoted("HanlinMiniAppsPicker")])
    # Every original application Swift file remains a single authoritative
    # implementation. The executable only owns its tiny @main declaration.
    app_sources=sorted(p.relative_to(ROOT/"AI_HLY").as_posix()
                       for p in (ROOT/"AI_HLY").rglob("*.swift")
                       if p.name!="AI_HLY.swift" and
                       p.relative_to(ROOT).as_posix()!=NODE_BRIDGE_PACKAGE+"/Package.swift")
    # Shared resources use the same original files; no runtime or UI replicas.
    app_resources=[
        '.copy("RuntimeHostResources.zip")'
    ]
    resource_files=list((ROOT/"AI_HLY/Resource").glob("*.json"))
    resource_files+=list((ROOT/"AI_HLY/Downstream/AgentSkills/Analysis/Resources").glob("*"))
    resource_files+=list((ROOT/"AI_HLY/Downstream/RuntimeCore/Python/Resources").rglob("*"))
    resource_files+=[ROOT/"AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json",
                     ROOT/"AI_HLY/Downstream/RuntimeCore/Resources/RuntimeLinkDependencyNotices.txt",
                     ROOT/"AI_HLY/Downstream/AgentDiagnostics/HanlinDiagnosticsBuildProvenance.json"]
    for file in sorted(resource_files):
        if file.is_file():
            app_resources.append('.copy('+quoted(file.relative_to(ROOT/"AI_HLY").as_posix())+')')
    targets.extend([
        '.binaryTarget(name: "Python", path: "Vendor/Python/Python.xcframework")',
        '.target(name: "HanlinPythonBridge", dependencies: ["Python"], path: "AI_HLY/Downstream/RuntimeCore/Python/Native", publicHeadersPath: ".", linkerSettings: [.linkedFramework("Foundation")])',
        '.target(name: "AI_Hanlin", dependencies: '+array(list(dict.fromkeys(app_deps)))+',\n'
        '            path: "AI_HLY", exclude: ["AI_HLY.swift", "AI_HLY.entitlements", "Assets.xcassets", "Base.lproj", "mul.lproj"],\n'
        '            sources: '+array(quoted(x) for x in app_sources)+',\n'
        '            resources: '+array(app_resources)+',\n'
        '            swiftSettings: [.define("HANLIN_A2UI_POC"), .define("HANLIN_SKILL_ANALYSIS_POC"), .interoperabilityMode(.Cxx), .enableUpcomingFeature("NonisolatedNonsendingByDefault")],\n'
        '            linkerSettings: [.linkedLibrary("icucore"), .linkedLibrary("z"), .linkedLibrary("c++")])'
    ])
    products["HanlinApplication"]='.library(name: "HanlinApplication", targets: ["AI_Hanlin"])'
    product_targets["HanlinApplication"]=["AI_Hanlin"]
    target_edges["HanlinPythonBridge"]=["Python"]
    target_edges["Python"]=[]
    target_edges["AI_Hanlin"]=[json.loads(x) for x in app_deps if x.startswith('"')]
    target_remote["AI_Hanlin"]={re.search(r'package: "([^"]+)"',x)[1].lower()
                                for x in app_deps if x.startswith(".product(")}
    chosen_targets=set(target_edges)
    if selected_products:
        unknown=set(selected_products)-set(products)
        if unknown:raise ValueError("Unknown public SDK products: "+", ".join(sorted(unknown)))
        chosen_targets=set()
        def include(name):
            if name in chosen_targets:return
            if name not in target_edges:raise ValueError("Missing canonical target: "+name)
            chosen_targets.add(name)
            for child in target_edges[name]:include(child)
        for name in selected_products:
            for child in product_targets[name]:include(child)
        for name in include_test_targets:
            include(name)
        products={name:value for name,value in products.items() if name in selected_products}
        targets=[value for value in targets
                 if re.search(r'name: "([^"]+)"',value)[1] in chosen_targets]
        remote=set().union(*(target_remote.get(name,set()) for name in chosen_targets))
        # The approved EsuissUI revision depends on Phosphor from 2.1.0.
        # Preserve its canonical exact constraint without linking a second product.
        if "uim-swift" in remote:
            expected = ("https://github.com/phosphor-icons/swift", 'exact: "2.1.0"')
            if deps.get("swift") != expected:
                raise ValueError("EsuissUI requires the canonical Phosphor 2.1.0 constraint")
            remote.add("swift")
        deps={name:value for name,value in deps.items() if name.lower() in remote}
        filesystem={name:value for name,value in filesystem.items() if name in remote}
    retained, local_edges = retained_package_manifests(filesystem, chosen_targets)
    dependency_text=[".package(url: "+quoted(url)+", "+rule+")" for _,(url,rule) in sorted(deps.items())]
    dependency_text += [".package(name: " + quoted(value["name"]) + ", path: " + quoted(value["path"]) + ")"
                        for _, value in sorted(filesystem.items())]
    text="// swift-tools-version: 6.2\n// Generated by Scripts/SDK/generate_manifest.py. Source implementations are never copied.\nimport PackageDescription\n\n"
    macos = '.macOS("27.0")' if profile == COREAI_APPLICATION_PROFILE else '.macOS(.v26)'
    text+='let package = Package(\n    name: "HanlinSDK",\n    defaultLocalization: "zh-Hans",\n    platforms: [.iOS("27.0"), '+macos+'],\n'
    text+="    products: [\n        "+",\n        ".join(products.values())+"\n    ],\n"
    text+="    dependencies: [\n        "+",\n        ".join(dependency_text)+"\n    ],\n"
    text+="    targets: [\n        "+",\n        ".join(targets)+"\n    ],\n"
    text+="    swiftLanguageModes: [.v6],\n    cLanguageStandard: .gnu11,\n    cxxLanguageStandard: .gnucxx20\n)\n"
    receipt={"schemaVersion":1,"sourceOwnership":"one original source path per target",
             "applicationModule":"AI_Hanlin" if "AI_Hanlin" in chosen_targets else None,
             "applicationSourceCount":len(app_sources) if "AI_Hanlin" in chosen_targets else 0,
             "selectedProducts":list(selected_products) if selected_products else None,
             "products":list(products),"targets":len(targets),
             "localPackageEdgesRemaining":len(filesystem),
             "localPackageEdgesInClosure":local_edges,
             "retainedPackages":retained,
             "inputs":{**{folder+"/Package.swift":hashlib.sha256((ROOT/folder/"Package.swift").read_bytes()).hexdigest() for folder,_ in manifests},
                       **{item["path"]+"/Package.swift":item["manifestSHA256"] for item in retained},
                       APPLICATION_PRODUCTS.relative_to(ROOT).as_posix(): hashlib.sha256(APPLICATION_PRODUCTS.read_bytes()).hexdigest()}}
    if profile != DEFAULT_PROFILE:
        receipt["buildProfile"] = profile_definition(profile)
    if include_test_targets:
        receipt["includeTestTargets"] = list(include_test_targets)
    return text,receipt

def check_generated_outputs(text, receipt, root=None):
    """Check both generated code and the provenance used by SDK consumers."""
    root = ROOT if root is None else Path(root)
    target = root / "Package.swift"
    if not target.exists() or target.read_text() != text:
        raise SystemExit("Unified SDK manifest is stale; run Scripts/SDK/generate_manifest.py")
    output = root / "docs/agent-sdk/unified-package-manifest.json"
    try:
        recorded = json.loads(output.read_text())
    except (OSError, ValueError):
        raise SystemExit("Unified SDK provenance receipt is missing or invalid; run Scripts/SDK/generate_manifest.py") from None
    if recorded != receipt:
        raise SystemExit("Unified SDK provenance receipt is stale; run Scripts/SDK/generate_manifest.py")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--check",action="store_true")
    parser.add_argument("--products",nargs="+",help="Install only these public product closures, retaining canonical sources")
    parser.add_argument("--include-test-target", action="append", dest="include_test_targets",
                        help="Include an exact canonical test target; requires default --products selection")
    parser.add_argument("--profile", choices=PROFILES, default=DEFAULT_PROFILE,
                        help="Explicit application build graph; ordinary SDK installs retain default")
    args=parser.parse_args()
    selection=list(dict.fromkeys(part for item in args.products for part in item.split(","))) if args.products else None
    text,receipt=generate(selection, profile=args.profile, include_test_targets=args.include_test_targets)
    target=ROOT/"Package.swift"
    if args.check:
        check_generated_outputs(text, receipt)
    else:
        target.write_text(text)
        output=ROOT/"docs/agent-sdk/unified-package-manifest.json"
        output.parent.mkdir(parents=True,exist_ok=True)
        output.write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps(receipt,ensure_ascii=False))
