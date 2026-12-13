"""Source graph controls; these fixtures are not native or SDK consumer acceptance."""
import copy
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import generate_manifest as generator

spec = importlib.util.spec_from_file_location("boundary_installer", SCRIPTS / "install.py")
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)

CORE = "Packages/HanlinExpoNativeAPI/Sources"
LIBFFI = "Packages/HanlinExpoNativeAPI/Artifacts"
NODE = "AI_HLY/Downstream/RuntimeCore/Node"
NODE_BINARY = "Vendor/NodeMobile"


def target(name, path=None, dependencies=(), kind="regular"):
    return {"name": name, "path": path or "Sources/" + name, "type": kind,
            "dependencies": list(dependencies), "exclude": [], "resources": [], "settings": []}


def product(name, targets, dynamic=False):
    return {"name": name, "targets": targets,
            "type": {"library": ["dynamic" if dynamic else "automatic"]}}


def edge(name, owner):
    return {"product": [name, owner, None, None]}


def local(name, identity, path):
    # SwiftPM PackageDependencyDescription.FileSystem's encoded field. The
    # filesystem identity can differ from the explicit product-resolution name.
    return {"fileSystem": [{"nameForTargetDependencyResolutionOnly": name,
                            "identity": identity, "path": str(path)}]}


class DynamicPackageBoundaryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-dynamic-package-control-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.core = {
            "name": "HanlinExpoNativeCore",
            "products": [product("HanlinExpoNativeCore", ["HanlinExpoNativeAPICore", "HanlinExpoWorklets"], True),
                         product("UnusedProduct", ["UnusedNative"])],
            "dependencies": [local("HanlinExpoLibffi", "artifacts", "../Artifacts")],
            "targets": [target("HanlinExpoWorklets", "HanlinExpoWorklets"),
                        target("HanlinExpoNativeAPICore", "HanlinExpoNativeAPICore",
                               [{"byName": ["HanlinExpoWorklets", None]}, edge("HanlinExpoLibffi", "HanlinExpoLibffi")]),
                        target("UnusedNative", "UnusedNative")]}
        self.libffi = {"name": "HanlinExpoLibffi", "products": [product("HanlinExpoLibffi", ["Libffi"])],
                       "dependencies": [], "targets": [target("Libffi", "Libffi.xcframework", kind="binary")]}
        self.node = {"name": "HanlinNodeBridge", "products": [product("HanlinNodeBridge", ["HanlinNodeBridge"], True)],
                     "dependencies": [local("HanlinNodeMobileBinary", "nodemobile", "../../../../Vendor/NodeMobile")],
                     "targets": [target("HanlinNodeBridge", "Native", [edge("NodeMobile", "HanlinNodeMobileBinary")])]}
        self.node_binary = {"name": "HanlinNodeMobileBinary", "products": [product("NodeMobile", ["NodeMobile"])],
                            "dependencies": [], "targets": [target("NodeMobile", "NodeMobile.xcframework", kind="binary")]}
        self.manifests = {CORE: self.core, LIBFFI: self.libffi, NODE: self.node, NODE_BINARY: self.node_binary}
        self.description = {"name": "HanlinSDK", "products": [product("HanlinApplication", ["AI_Hanlin"])],
                            "dependencies": [local("HanlinExpoNativeCore", "sources", CORE),
                                             local("HanlinNodeBridge", "node", NODE)],
                            "targets": [target("AI_Hanlin", "AI_HLY",
                                               [edge("HanlinExpoNativeCore", "HanlinExpoNativeCore"),
                                                edge("HanlinNodeBridge", "HanlinNodeBridge")])]}
        for folder, manifest in self.manifests.items():
            path = self.root / folder / "Package.swift"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("// immutable fixture for " + manifest["name"] + "\n")
            for value in manifest["targets"]:
                if value["type"] != "binary":
                    source = path.parent / value["path"] / "Original.mm"
                    source.parent.mkdir(parents=True, exist_ok=True)
                    source.write_text("// original fixture source\n")

    def describe(self, path):
        return self.manifests[Path(path).relative_to(self.root).as_posix()]

    def graph(self, description=None):
        with patch.object(installer, "package_description", side_effect=self.describe):
            return installer.selected_package_graph(self.root, description or self.description)

    def generator_inputs(self):
        root_manifest = {"name": "HanlinExpoNativeAPI",
                         "products": [product("HanlinExpoNativeAPI", ["HanlinExpoNativeAPI"])],
                         "dependencies": [local("HanlinExpoNativeCore", "sources", "Sources")],
                         "targets": [target("HanlinExpoNativeAPI", "Sources/HanlinExpoNativeAPI",
                                            [edge("HanlinExpoNativeCore", "HanlinExpoNativeCore")])]}
        (self.root / "Packages/HanlinExpoNativeAPI/Package.swift").write_text("// canonical fixture\n")
        project = self.root / "AI_HLY.xcodeproj"
        project.mkdir(exist_ok=True)
        (project / "project.pbxproj").write_text("// parsed fixture project\n")
        resolved = project / "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        resolved.parent.mkdir(parents=True, exist_ok=True)
        resolved.write_text(json.dumps({"pins": []}))
        definition = self.root / "application_products.json"
        definition.write_text(json.dumps({"schemaVersion": 1, "module": "AI_Hanlin",
                                         "products": [{"product": "HanlinExpoNativeAPI", "package": "HanlinSDK"}]}))
        (self.root / "AI_HLY/AI_HLY.swift").write_text("// entry point fixture\n")
        (self.root / "AI_HLY/Original.swift").write_text("// original app source fixture\n")
        (self.root / NODE / "Native/NodeRuntimeBridge.swift").write_text("// original Swift bridge fixture\n")
        return root_manifest, definition

    def generate(self, products=None, duplicate=False):
        manifest, definition = self.generator_inputs()
        if duplicate:
            manifest["targets"].append(target("HanlinExpoWorklets"))
        with patch.object(generator, "ROOT", self.root), \
             patch.object(generator, "APPLICATION_PRODUCTS", definition), \
             patch.object(generator, "get_manifests", return_value=[("Packages/HanlinExpoNativeAPI", manifest)]), \
             patch.object(generator, "parse_project", return_value={"objects": {}}), \
             patch.object(generator, "read_manifest", side_effect=self.describe):
            return generator.generate(products)

    def test_actual_generator_retains_two_dynamic_product_edges_and_excludes_only_new_app_manifest(self):
        text, receipt = self.generate()
        self.assertIn('.package(name: "HanlinExpoNativeCore", path: "' + CORE + '")', text)
        self.assertIn('.package(name: "HanlinNodeBridge", path: "' + NODE + '")', text)
        self.assertIn('.product(name: "HanlinExpoNativeCore", package: "HanlinExpoNativeCore")', text)
        self.assertIn('.product(name: "HanlinNodeBridge", package: "HanlinNodeBridge")', text)
        for name in ("HanlinExpoNativeAPICore", "HanlinExpoWorklets", "HanlinNodeBridge", "NodeMobile", "Libffi"):
            self.assertNotRegex(text, r'\.(?:target|binaryTarget)\(\s*name: "' + name + '"')
        self.assertIn('"Downstream/RuntimeCore/Node/Native/NodeRuntimeBridge.swift"', text)
        self.assertNotIn('"Downstream/RuntimeCore/Node/Package.swift"', text)
        self.assertEqual(receipt["applicationSourceCount"], 2)
        self.assertEqual(receipt["localPackageEdgesRemaining"], 2)
        self.assertEqual(receipt["localPackageEdgesInClosure"], 4)
        self.assertEqual({item["path"] for item in receipt["retainedPackages"]}, set(self.manifests))
        self.assertEqual({item["path"]: item["name"] for item in receipt["retainedPackages"]},
                         {CORE: "HanlinExpoNativeCore", LIBFFI: "HanlinExpoLibffi",
                          NODE: "HanlinNodeBridge", NODE_BINARY: "HanlinNodeMobileBinary"})
        self.assertEqual({item["name"] for package in receipt["retainedPackages"]
                          for item in package["dependencies"]},
                         {"HanlinExpoLibffi", "HanlinNodeMobileBinary"})

    def test_selected_native_api_profile_does_not_retain_node_or_its_binary(self):
        text, receipt = self.generate(["HanlinExpoNativeAPI"])
        self.assertIn('.product(name: "HanlinExpoNativeCore"', text)
        self.assertNotIn('name: "HanlinNodeBridge"', text)
        self.assertEqual(receipt["localPackageEdgesRemaining"], 1)
        self.assertEqual({item["path"] for item in receipt["retainedPackages"]}, {CORE, LIBFFI})

    def test_generator_rejects_a_static_bypass_to_a_retained_module(self):
        with self.assertRaisesRegex(ValueError, "Duplicate module across package boundary"):
            self.generate(duplicate=True)

    def test_existing_flattened_modules_still_flatten_but_retained_product_does_not(self):
        old = generator.dependency(edge("Existing", "ExistingPackage"),
                                   {"existingpackage": {"Existing": ["OriginalModule"]}})
        self.assertEqual(old, ['.target(name: "OriginalModule")'])
        retained = generator.dependency(edge("HanlinExpoNativeCore", "HanlinExpoNativeCore"), {})
        self.assertEqual(retained, ['.product(name: "HanlinExpoNativeCore", package: "HanlinExpoNativeCore")'])

    def test_installer_selects_transitive_packages_original_sources_and_binaries_once(self):
        graph = self.graph()
        self.assertEqual({item["path"] for item in graph["filesystemPackages"]}, set(self.manifests))
        self.assertEqual({item["path"]: item["name"] for item in graph["filesystemPackages"]},
                         {CORE: "HanlinExpoNativeCore", LIBFFI: "HanlinExpoLibffi",
                          NODE: "HanlinNodeBridge", NODE_BINARY: "HanlinNodeMobileBinary"})
        self.assertEqual({item["name"] for item in graph["binaryTargets"]}, {"Libffi", "NodeMobile"})
        self.assertEqual(len(graph["binaryTargets"]), 2)
        for folder in self.manifests:
            self.assertIn(folder + "/Package.swift", graph["sourcePaths"])
        self.assertIn(CORE + "/HanlinExpoNativeAPICore", graph["sourcePaths"])
        self.assertIn(CORE + "/HanlinExpoWorklets", graph["sourcePaths"])
        self.assertNotIn(CORE + "/UnusedNative", graph["sourcePaths"])
        self.assertNotIn("UnusedNative", graph["targetOwners"])
        self.assertNotIn(LIBFFI, graph["sourcePaths"])
        self.assertNotIn(NODE_BINARY, graph["sourcePaths"])
        self.assertIn(NODE + "/Native", graph["sourcePaths"])
        self.assertNotIn(NODE, graph["sourcePaths"])
        for path in graph["sourcePaths"]:
            self.assertNotIn(".xcframework", path)
        patterns = installer.source_patterns(graph["sourcePaths"])
        self.assertIn("/" + NODE_BINARY + "/Package.swift", patterns)
        self.assertNotIn("/" + NODE_BINARY + "/Package.swift/", patterns)


    def test_nativescript_dynamic_owner_keeps_original_sibling_binary_locations(self):
        folder = "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport"
        runtime = "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime"
        native = {"name": "HanlinNativeScriptCoreSupport",
                  "products": [product("HanlinNativeScriptCoreSupport", ["HanlinNativeScriptCoreSupport"], True)],
                  "dependencies": [{"sourceControl": [{
                      "identity": "ios-spm",
                      "location": {"remote": [{"urlString": "https://github.com/NativeScript/ios-spm.git"}]},
                      "requirement": {"exact": ["9.1.1"]}}]}],
                  "targets": [
                      target("HanlinNativeScriptCoreSupport", ".", [
                          edge("NativeScript", "ios-spm"),
                          {"byName": ["TNSWidgets", None]}, {"byName": ["NSCWinterTC", None]}]),
                      target("TNSWidgets", "../../Artifacts/TNSWidgets.xcframework", kind="binary"),
                      target("NSCWinterTC", "../../Artifacts/NSCWinterTC.xcframework", kind="binary")]}
        self.manifests[folder] = native
        for name, text in ((folder + "/Package.swift", "// original package fixture"),
                           (folder + "/Original.mm", "// original native bridge"),
                           (runtime + "/Original.swift", "// original Runtime consumer")):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text + "\n")
        self.description["dependencies"].append(
            local("HanlinNativeScriptCoreSupport", "hanlinnativescriptcoresupport", folder))
        self.description["targets"][0]["dependencies"].append({"byName": ["HanlinNativeScriptRuntime", None]})
        self.description["targets"].append(target("HanlinNativeScriptRuntime", runtime,
            [edge("HanlinNativeScriptCoreSupport", "HanlinNativeScriptCoreSupport")]))
        graph = self.graph()
        self.assertEqual({item["name"] for item in graph["binaryTargets"]},
                         {"Libffi", "NodeMobile", "TNSWidgets", "NSCWinterTC"})
        self.assertEqual(len(graph["binaryTargets"]), 4)
        self.assertIn(folder, graph["sourcePaths"])
        self.assertIn(folder + "/Package.swift", graph["sourcePaths"])
        self.assertIn(runtime, graph["sourcePaths"])
        self.assertEqual(graph["targetOwners"]["HanlinNativeScriptCoreSupport"]["packagePath"], folder)
        for name in ("TNSWidgets", "NSCWinterTC"):
            binary = next(item for item in graph["binaryTargets"] if item["name"] == name)
            self.assertEqual(binary["path"], "../../Artifacts/" + name + ".xcframework")
            self.assertEqual(graph["targetOwners"][name]["targetPath"],
                "Packages/HanlinNativeScriptRuntime/Artifacts/" + name + ".xcframework")

    def test_unreferenced_nested_product_never_materializes_its_sources(self):
        description = copy.deepcopy(self.description)
        description["targets"][0]["dependencies"] = [edge("HanlinExpoNativeCore", "HanlinExpoNativeCore")]
        graph = self.graph(description)
        self.assertEqual({item["path"] for item in graph["filesystemPackages"]}, {CORE, LIBFFI})
        self.assertEqual([item["name"] for item in graph["binaryTargets"]], ["Libffi"])

    def test_installer_rejects_missing_product_and_duplicate_module_owner(self):
        description = copy.deepcopy(self.description)
        description["targets"].append(target("HanlinNodeBridge", "DuplicateNode"))
        with self.assertRaisesRegex(ValueError, "Duplicate module"):
            self.graph(description)
        description = copy.deepcopy(self.description)
        description["targets"][0]["dependencies"][0] = edge("MissingCore", "HanlinExpoNativeCore")
        with self.assertRaisesRegex(ValueError, "Missing or ambiguous product"):
            self.graph(description)

    def test_installer_rejects_unavailable_transitive_manifest(self):
        (self.root / LIBFFI / "Package.swift").unlink()
        with self.assertRaisesRegex(ValueError, "Missing selected package manifest"):
            self.graph()

    def test_path_escape_and_symlink_boundary_are_rejected_before_evaluation(self):
        description = copy.deepcopy(self.description)
        description["dependencies"][0] = local("HanlinExpoNativeCore", "sources", "../escape")
        with self.assertRaisesRegex(ValueError, "escapes canonical"):
            self.graph(description)
        alias = self.root / "Alias"
        alias.symlink_to(self.root / CORE, target_is_directory=True)
        description["dependencies"][0] = local("HanlinExpoNativeCore", "sources", "Alias")
        with self.assertRaisesRegex(ValueError, "escapes canonical"):
            self.graph(description)

    def test_installer_detects_transitive_product_cycle(self):
        self.libffi["dependencies"] = [local("HanlinExpoNativeCore", "sources", "../Sources")]
        self.libffi["targets"][0]["dependencies"] = [edge("HanlinExpoNativeCore", "HanlinExpoNativeCore")]
        with self.assertRaisesRegex(ValueError, "Cyclic target/product"):
            self.graph()

    def test_read_only_closure_check_detects_missing_sources_and_manifest_drift(self):
        graph = self.graph()
        installer.verify_package_closure(self.root, graph)
        manifest = self.root / LIBFFI / "Package.swift"
        original = manifest.read_bytes()
        manifest.write_bytes(original + b"// changed\n")
        with self.assertRaisesRegex(ValueError, "manifest differs"):
            installer.verify_package_closure(self.root, graph)
        manifest.write_bytes(original)
        graph["sourcePaths"].append("Missing/Source")
        with self.assertRaisesRegex(ValueError, "source path is missing"):
            installer.verify_package_closure(self.root, graph)

    def test_generator_rejects_ambiguous_package_names_and_generic_path_identities(self):
        packages = {}
        generator.add_filesystem_dependency(packages, {"name": "Core", "identity": "sources", "path": CORE})
        with self.assertRaisesRegex(ValueError, "Conflicting filesystem package name"):
            generator.add_filesystem_dependency(packages, {"name": "Core", "identity": "other", "path": "Other"})
        with self.assertRaisesRegex(ValueError, "Ambiguous filesystem package identity"):
            generator.add_filesystem_dependency(packages, {"name": "Other", "identity": "sources", "path": "Other/Sources"})


if __name__ == "__main__":
    unittest.main()
