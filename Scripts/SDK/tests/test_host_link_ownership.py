import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
import update_project
import generate_manifest
from project_graph import parse_project


class HostLinkOwnershipTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = update_project.FILE.read_text()
        cls.project = parse_project(cls.text)

    def host_phases(self, project):
        objects = project["objects"]
        return {target["name"]: next(key for key in target["buildPhases"]
                    if objects[key]["isa"] == "PBXFrameworksBuildPhase")
                for target in objects.values() if target.get("isa") == "PBXNativeTarget"
                and target.get("name") in {"HanlinApp", "AI_HLYTests"}}

    def assert_single_owner(self, project):
        objects = project["objects"]
        phases = self.host_phases(project)
        self.assertEqual(set(phases), {"HanlinApp", "AI_HLYTests"})
        targets = {obj["name"]: obj for obj in objects.values() if obj.get("isa") == "PBXNativeTarget"}
        for name, phase in phases.items():
            declared = [objects[key]["productName"] for key in targets[name]["packageProductDependencies"]]
            self.assertEqual(declared, ["HanlinApplication"], name)
            products = [objects[objects[key]["productRef"]]["productName"]
                        for key in objects[phase]["files"] if "productRef" in objects[key]]
            self.assertEqual(products, ["HanlinApplication"], name)

    def test_host_target_name_disambiguates_the_sdk_and_preserves_the_app_product(self):
        objects = self.project["objects"]
        app_id = "D7B6C3C02D50A55D004E3AD6"
        app = objects[app_id]
        self.assertEqual(app["name"], "HanlinApp")
        self.assertEqual(app["productReference"], "D7B6C3C12D50A55D004E3AD6")
        self.assertEqual(objects[app["productReference"]]["path"], "AI_Hanlin.app")
        for key in objects[app["buildConfigurationList"]]["buildConfigurations"]:
            settings = objects[key]["buildSettings"]
            self.assertEqual(settings["PRODUCT_NAME"], "AI_Hanlin")
            self.assertEqual(settings["PRODUCT_MODULE_NAME"], "HanlinApp")
            self.assertEqual(settings["PRODUCT_BUNDLE_IDENTIFIER"], "com.itorah.chavrusachat")
        ui = next(target for target in objects.values()
                  if target.get("productType") == "com.apple.product-type.bundle.ui-testing")
        for key in objects[ui["buildConfigurationList"]]["buildConfigurations"]:
            self.assertEqual(objects[key]["buildSettings"]["TEST_TARGET_NAME"], app["name"])
        proxies = [obj for obj in objects.values()
                   if obj.get("isa") == "PBXContainerItemProxy"
                   and obj.get("remoteGlobalIDString") == app_id]
        self.assertEqual(len(proxies), 2)
        self.assertTrue(all(obj["remoteInfo"] == app["name"] for obj in proxies))
        references = []
        for scheme in (ROOT / "AI_HLY.xcodeproj/xcshareddata/xcschemes").glob("*.xcscheme"):
            references += [ref for ref in ET.parse(scheme).iter("BuildableReference")
                           if ref.get("BlueprintIdentifier") == app_id]
        self.assertEqual(len(references), 6)
        for ref in references:
            self.assertEqual(ref.get("BlueprintName"), app["name"])
            self.assertEqual(ref.get("BuildableName"), "AI_Hanlin.app")

    def test_checked_in_hosts_link_only_the_shared_application_image(self):
        self.assert_single_owner(self.project)

    def test_share_and_rich_ack_fixtures_use_the_original_ios_host_once(self):
        objects = self.project["objects"]
        targets = {key: value for key, value in objects.items()
                   if value.get("isa") == "PBXNativeTarget"}
        unit = next(value for value in targets.values() if value.get("name") == "AI_HLYTests")
        app_id = next(key for key, value in targets.items() if value.get("name") == "HanlinApp")
        self.assertEqual(unit["productType"], "com.apple.product-type.bundle.unit-test")
        self.assertIn(app_id, [objects[key].get("target") for key in unit["dependencies"]])
        phases = [key for key in unit["buildPhases"] if objects[key].get("isa") == "PBXSourcesBuildPhase"]
        self.assertEqual(len(phases), 1)
        expected_paths = (
            "Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/HanlinMiniAppShareSessionTests.swift",
            "Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/HanlinMiniAppOpenUIPresentationTests.swift",
            "Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/HanlinMiniAppOutputSchemaValidationTests.swift",
            "Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/HanlinMiniAppShareProviderTests.swift",
            "Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/HanlinRichDocumentCommitTests.swift",
        )
        for path in expected_paths:
            with self.subTest(path=path):
                self.assertTrue((ROOT / path).is_file(), "Keep the original package fixture available")
                references = [key for key, value in objects.items()
                              if value.get("isa") == "PBXFileReference" and value.get("path") == path]
                self.assertEqual(len(references), 1)
                reference = objects[references[0]]
                self.assertEqual(reference.get("sourceTree"), "SOURCE_ROOT")
                self.assertEqual(reference.get("lastKnownFileType"), "sourcecode.swift")
                builds = [key for key, value in objects.items()
                          if value.get("isa") == "PBXBuildFile" and value.get("fileRef") == references[0]]
                self.assertEqual(len(builds), 1)
                self.assertEqual(objects[phases[0]]["files"].count(builds[0]), 1)
                owners = [(target["name"], phase) for target in targets.values()
                          for phase in target["buildPhases"]
                          if objects[phase].get("isa") == "PBXSourcesBuildPhase"
                          and builds[0] in objects[phase]["files"]]
                self.assertEqual(owners, [("AI_HLYTests", phases[0])])
        configurations = objects[unit["buildConfigurationList"]]["buildConfigurations"]
        self.assertTrue(configurations)
        for key in configurations:
            settings = objects[key]["buildSettings"]
            self.assertEqual(settings.get("BUNDLE_LOADER"), "$(TEST_HOST)")
            self.assertEqual(settings.get("TEST_HOST"), "$(BUILT_PRODUCTS_DIR)/AI_Hanlin.app/AI_Hanlin")
        self.assert_single_owner(self.project)

    def test_generator_preserves_declared_source_closure_and_all_unrelated_objects(self):
        # Reintroduce the actual duplicate products observed in the native log.
        # Xcode uses both product declarations and framework phase membership.
        # Reintroduce both edges without changing the SDK implementation seed.
        text = self.text
        objects = self.project["objects"]
        phases = self.host_phases(self.project)
        host_targets = {obj["name"]: key for key, obj in objects.items()
                        if obj.get("isa") == "PBXNativeTarget" and obj.get("name") in phases}
        for host, product in [("HanlinApp", "HanlinChatUI"), ("HanlinApp", "HanlinScriptStore"),
                              ("HanlinApp", "HanlinScriptDeviceServices"),
                              ("AI_HLYTests", "HanlinExpoWidgetNative")]:
            build = next(key for key, obj in objects.items()
                         if obj.get("isa") == "PBXBuildFile" and
                         objects.get(obj.get("productRef"), {}).get("productName") == product)
            reference = objects[build]["productRef"]
            declared = parse_project(text)["objects"][host_targets[host]]["packageProductDependencies"]
            if reference not in declared:
                text = update_project.edit_object(text, host_targets[host],
                    lambda block: update_project.replace_list(block, "packageProductDependencies", declared + [reference]))
            current = parse_project(text)["objects"][phases[host]]["files"]
            if build not in current:
                text = update_project.edit_object(text, phases[host],
                    lambda block: update_project.replace_list(block, "files", current + [build]))
        before = parse_project(text)
        with tempfile.TemporaryDirectory() as folder:
            project_path = Path(folder) / "project.pbxproj"
            project_path.write_text(text)
            with patch.object(update_project, "FILE", project_path):
                rendered = update_project.update()
                project_path.write_text(rendered)
                self.assertEqual(update_project.update(), rendered)
        after = parse_project(rendered)
        self.assert_single_owner(after)
        self.assertEqual(set(before["objects"]), set(after["objects"]))
        for key, obj in before["objects"].items():
            if key in host_targets.values():
                old = {k: v for k, v in obj.items() if k != "packageProductDependencies"}
                new = {k: v for k, v in after["objects"][key].items() if k != "packageProductDependencies"}
                self.assertEqual(old, new, key)
            elif key not in phases.values():
                self.assertEqual(after["objects"][key], obj, key)
            else:
                # Preserve every native/system file reference in the two phases.
                old = [f for f in obj["files"] if "productRef" not in objects[f]]
                new = [f for f in after["objects"][key]["files"] if "productRef" not in objects[f]]
                self.assertEqual(old, new)

    def test_every_declared_host_product_remains_reachable_and_unknown_products_are_kept(self):
        manifest = json.loads(subprocess.check_output(
            ["swift", "package", "--package-path", str(ROOT), "dump-package"], text=True))
        # The public graph must preserve every canonical module and test
        # target. New public UI products must not require freezing old counts.
        canonical = [value for _, value in generate_manifest.get_manifests()]
        expected_products = {p["name"] for source in canonical for p in source["products"]
                             if "library" in p["type"]}
        expected_products.add("HanlinApplication")
        expected_targets = {t["name"] for source in canonical for t in source["targets"]}
        expected_targets.update({"Python", "HanlinPythonBridge", "AI_Hanlin"})
        self.assertEqual({p["name"] for p in manifest["products"]}, expected_products)
        target_names = {target["name"] for target in manifest["targets"]}
        self.assertEqual(target_names, expected_targets)
        self.assertEqual(len(target_names), len(manifest["targets"]))
        retained_dependencies = {}
        for value in manifest["dependencies"]:
            if "fileSystem" in value:
                item = generate_manifest.filesystem_dependency(value, ".")
                generate_manifest.add_filesystem_dependency(retained_dependencies, item)
        retained, edge_count = generate_manifest.retained_package_manifests(retained_dependencies, target_names)
        self.assertEqual(set(retained_dependencies), {"hanlinexponativecore", "hanlinnodebridge",
                                                       "hanlinnativescriptcoresupport"})
        self.assertEqual(edge_count, 5)
        nested_targets = [name for package in retained for name in package["targets"]]
        self.assertEqual(set(nested_targets), {"HanlinExpoNativeAPICore", "HanlinExpoWorklets",
                                               "Libffi", "HanlinNodeBridge", "NodeMobile",
                                               "HanlinNativeScriptCoreSupport", "TNSWidgets", "NSCWinterTC"})
        self.assertEqual(len(nested_targets), len(set(nested_targets)))
        self.assertFalse(target_names & set(nested_targets))
        self.assertIn("AI_Hanlin", target_names)
        self.assertIn("ExpoAsset", target_names)
        self.assertNotIn("HanlinApp", target_names)
        closure = update_project.application_product_closure(manifest)
        objects = self.project["objects"]
        definition = json.loads(generate_manifest.APPLICATION_PRODUCTS.read_text())
        self.assertEqual(definition["module"], "AI_Hanlin")
        self.assertEqual(len(definition["products"]), len({(item["package"], item["product"])
                          for item in definition["products"]}))
        app_target = next(target for target in manifest["targets"] if target["name"] == "AI_Hanlin")
        self.assertIn({"product": ["HanlinNodeBridge", "HanlinNodeBridge", None, None]},
                      app_target["dependencies"])
        self.assertNotIn("Downstream/RuntimeCore/Node/Package.swift", app_target["sources"])
        self.assertIn("Downstream/RuntimeCore/Node/Native/NodeRuntimeBridge.swift", app_target["sources"])
        canonical_products = {product["name"]: product["targets"] for product in manifest["products"]}
        direct_local = {value[0] for dependency in app_target["dependencies"]
                        for kind, value in dependency.items() if kind in {"target", "byName"}}
        direct_remote = {(dependency["product"][0], dependency["product"][1].lower())
                         for dependency in app_target["dependencies"] if "product" in dependency}
        for entry in definition["products"]:
            # Every original product must remain in the actual Application
            # graph. Thin Xcode hosts do not need dead objects for each SDK module.
            if entry["package"] == "HanlinSDK":
                self.assertIn(entry["product"], closure[0])
                self.assertTrue(set(canonical_products[entry["product"]]) <= direct_local, entry)
            else:
                edge = (entry["product"], entry["package"].lower())
                self.assertIn(edge, closure[1])
                self.assertIn(edge, direct_remote)
            matches = [obj for obj in objects.values()
                       if obj.get("isa") == "XCSwiftPackageProductDependency"
                       and obj["productName"] == entry["product"]
                       and ((entry["package"] == "HanlinSDK" and obj.get("package") == update_project.ROOT_PACKAGE)
                            or (entry["package"] != "HanlinSDK"
                                and objects[obj["package"]].get("repositoryURL", "").rstrip("/").removesuffix(".git")
                                    .rsplit("/", 1)[-1].lower() == entry["package"].lower()))]
            if entry["product"] in {"HanlinChatPresentation", "HanlinAgentTestingUI",
                                    "HanlinExternalBridge", "HanlinExternalBridgeUI"}:
                self.assertEqual(entry["package"], "HanlinSDK")
                self.assertFalse(matches)
            if entry["product"] == "SwiftStreamingMarkdown":
                self.assertEqual(entry["package"], "hanlin-streaming-markdown")
                self.assertFalse(matches)
            self.assertTrue(all(update_project.product_is_covered(obj, objects, closure) for obj in matches), entry)
        streaming = [item for dependency in manifest["dependencies"]
                     for item in dependency.get("sourceControl", [])
                     if item["identity"] == "hanlin-streaming-markdown"]
        self.assertEqual(len(streaming), 1)
        self.assertEqual(streaming[0]["requirement"],
                         {"revision": ["104aebfa14f30c6e516fff446e39d4e9d5ebd04b"]})
        self.assertFalse(any(obj.get("isa") == "XCRemoteSwiftPackageReference"
                             and obj.get("repositoryURL", "").rstrip("/").removesuffix(".git")
                                 == "https://github.com/davidpovarsky/hanlin-streaming-markdown"
                             for obj in objects.values()))
        self.assertFalse(update_project.product_is_covered(
            {"productName": "IndependentHostLibrary", "package": "separate"},
            {"separate": {"isa": "XCRemoteSwiftPackageReference",
                          "repositoryURL": "https://example.invalid/independent.git"}}, closure))
        self.assertIn("HanlinScriptStore", closure[0])
        self.assertIn("HanlinScriptDeviceServices", closure[0])
        self.assertIn("HanlinExpoWidgetNative", closure[0])
        self.assertIn("HanlinTranslationUI", closure[0])
        self.assertIn("HanlinExpoWidgetsOriginal", closure[0])
        self.assertIn("HanlinCameraCaptureUI", closure[0])
        self.assertTrue({"HanlinMiniAppsBridge", "HanlinMiniAppsPicker"} <= target_names)

    def test_node_package_root_keeps_custom_clang_map_below_regular_target(self):
        package_root = ROOT / generate_manifest.NODE_BRIDGE_PACKAGE
        self.assertFalse((package_root / "module.modulemap").exists(),
                         "A root modulemap makes SwiftPM infer a legacy system package")
        manifest = generate_manifest.read_manifest(package_root)
        self.assertEqual(manifest["name"], "HanlinNodeBridge")
        self.assertEqual(manifest["products"], [{"name": "HanlinNodeBridge",
                                               "settings": [],
                                               "targets": ["HanlinNodeBridge"],
                                               "type": {"library": ["dynamic"]}}])
        self.assertEqual(len(manifest["targets"]), 1)
        target = manifest["targets"][0]
        self.assertEqual((target["name"], target["type"], target["path"]),
                         ("HanlinNodeBridge", "regular", "Native"))
        self.assertEqual(target["exclude"], ["NodeRuntimeBridge.swift"])
        headers = (package_root / target["path"] / target["publicHeadersPath"]).resolve()
        self.assertEqual(headers, ROOT / "AI_HLY/Downstream/RuntimeCore/Node/Native")
        self.assertEqual((headers / "module.modulemap").read_text(),
                         'module HanlinNodeBridge {\n    header "NodeRunner.h"\n    export *\n}\n')
        self.assertTrue((headers / "NodeRunner.h").is_file())
        self.assertTrue((headers / "NodeRunner.mm").is_file())
        self.assertFalse((headers / "Package.swift").exists())

    def test_nested_node_manifest_is_excluded_from_the_actual_synchronized_app_target(self):
        objects = self.project["objects"]
        app = objects["D7B6C3C02D50A55D004E3AD6"]
        self.assertIn("D7B6C3C32D50A55D004E3AD6", app["fileSystemSynchronizedGroups"])
        group = objects["D7B6C3C32D50A55D004E3AD6"]
        self.assertEqual(group["path"], "AI_HLY")
        excluded = set()
        for key in group["exceptions"]:
            value = objects[key]
            if value.get("target") == "D7B6C3C02D50A55D004E3AD6":
                excluded.update(value.get("membershipExceptions", []))
        self.assertIn("Downstream/RuntimeCore/Node/Package.swift", excluded)
        self.assertNotIn("Downstream/RuntimeCore/Node/Native/Package.swift", excluded)
        self.assertIn("Downstream/RuntimeCore/Node/Native/NodeRuntimeBridge.swift", excluded)
        self.assertNotIn("AI_HLY.swift", excluded)


    def test_unknown_independent_host_product_is_preserved_in_both_link_surfaces(self):
        text = self.text
        root = self.project["rootObject"]
        package, product, build = "FA0000000000000000000001", "FA0000000000000000000002", "FA0000000000000000000003"
        text = update_project.insert_object(text, "XCRemoteSwiftPackageReference", package,
            '\t\t\tisa = XCRemoteSwiftPackageReference;\n\t\t\trepositoryURL = "https://example.invalid/independent.git";\n')
        text = update_project.insert_object(text, "XCSwiftPackageProductDependency", product,
            f'\t\t\tisa = XCSwiftPackageProductDependency;\n\t\t\tpackage = {package};\n\t\t\tproductName = IndependentHostLibrary;\n')
        text = update_project.insert_object(text, "PBXBuildFile", build,
            f'\t\t\tisa = PBXBuildFile;\n\t\t\tproductRef = {product};\n')
        text = update_project.edit_object(text, root, lambda block: update_project.replace_list(
            block, "packageReferences", self.project["objects"][root]["packageReferences"] + [package]))
        app_id = next(key for key, obj in self.project["objects"].items()
                      if obj.get("isa") == "PBXNativeTarget" and obj.get("name") == "HanlinApp")
        app = self.project["objects"][app_id]
        phase = self.host_phases(self.project)["HanlinApp"]
        text = update_project.edit_object(text, app_id, lambda block: update_project.replace_list(
            block, "packageProductDependencies", app["packageProductDependencies"] + [product]))
        text = update_project.edit_object(text, phase, lambda block: update_project.replace_list(
            block, "files", self.project["objects"][phase]["files"] + [build]))
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "project.pbxproj"
            path.write_text(text)
            with patch.object(update_project, "FILE", path):
                after = parse_project(update_project.update())["objects"]
        self.assertIn(product, after[app_id]["packageProductDependencies"])
        self.assertIn(build, after[phase]["files"])

    def legacy_streaming_reference_fixture(self):
        text = self.text
        root = self.project["rootObject"]
        package, product, build = ("C60000000000000000000003",
                                   "C60000000000000000000002", "C60000000000000000000001")
        bodies = [
            ("XCRemoteSwiftPackageReference", package,
             '            isa = XCRemoteSwiftPackageReference;\n'
             '            repositoryURL = "https://github.com/davidpovarsky/hanlin-streaming-markdown";\n'
             '            requirement = { kind = revision; revision = a5b5448cbc375089618cf7d465c456501c759481; };\n'),
            ("XCSwiftPackageProductDependency", product,
             f'            isa = XCSwiftPackageProductDependency;\n            package = {package};\n'
             '            productName = SwiftStreamingMarkdown;\n'),
            ("PBXBuildFile", build,
             f'            isa = PBXBuildFile;\n            productRef = {product};\n'),
        ]
        for section, key, body in bodies:
            if key not in parse_project(text)["objects"]:
                text = update_project.insert_object(text, section, key, body)
            # Reproduce the original space-indented legacy object headers.
            text = text.replace("\t\t" + key, "        " + key)
        refs = list(self.project["objects"][root]["packageReferences"])
        if package not in refs:
            refs.append(package)
        text = update_project.edit_object(text, root,
            lambda block: update_project.replace_list(block, "packageReferences", refs))
        return text, package, product, build

    def test_unused_legacy_streaming_chain_does_not_change_any_live_project_object(self):
        text, package, product, build = self.legacy_streaming_reference_fixture()
        before = parse_project(text)
        closure = (set(), {("SwiftStreamingMarkdown", "hanlin-streaming-markdown")})
        rendered = update_project.prune_unused_sdk_streaming_reference(text, closure)
        after = parse_project(rendered)
        expected = parse_project(text)
        for key in (package, product, build):
            del expected["objects"][key]
        root = expected["rootObject"]
        expected["objects"][root]["packageReferences"].remove(package)
        self.assertEqual(after, expected)
        self.assertEqual(len(before["objects"]) - len(after["objects"]), 3)
        self.assertEqual(update_project.prune_unused_sdk_streaming_reference(rendered, closure), rendered)

    def test_legacy_streaming_cleanup_refuses_live_declaration_and_framework_edges(self):
        text, _, product, build = self.legacy_streaming_reference_fixture()
        objects = parse_project(text)["objects"]
        app_id = next(key for key, obj in objects.items()
                      if obj.get("isa") == "PBXNativeTarget" and obj.get("name") == "HanlinMiniApps")
        app = objects[app_id]
        phase = next(key for key in app["buildPhases"] if objects[key]["isa"] == "PBXFrameworksBuildPhase")
        closure = (set(), {("SwiftStreamingMarkdown", "hanlin-streaming-markdown")})
        for owner, field, reference in ((app_id, "packageProductDependencies", product), (phase, "files", build)):
            with self.subTest(owner=owner):
                live = update_project.edit_object(text, owner, lambda block: update_project.replace_list(
                    block, field, objects[owner][field] + [reference]))
                with self.assertRaisesRegex(ValueError, "live consumer"):
                    update_project.prune_unused_sdk_streaming_reference(live, closure)

    def test_legacy_streaming_cleanup_requires_original_sdk_ownership(self):
        text, _, _, _ = self.legacy_streaming_reference_fixture()
        with self.assertRaisesRegex(ValueError, "SDK must own streaming"):
            update_project.prune_unused_sdk_streaming_reference(text, (set(), set()))

    def test_canonical_seed_rejects_missing_ambiguous_recursive_and_duplicate_dependencies(self):
        valid = [{"product": "SharedUI", "package": "HanlinSDK"},
                 {"product": "RemoteUI", "package": "remote"}]
        local = {"shared": {"SharedUI": ["OriginalUI"]}}
        invalid = [[], valid + [valid[0]], [{"product": "HanlinApplication", "package": "HanlinSDK"}],
                   [{"product": "Missing", "package": "HanlinSDK"}],
                   [{"product": "RemoteUI", "package": "absent"}], [{"product": "SharedUI"}]]
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "application_products.json"
            def write(entries):
                path.write_text(json.dumps({"schemaVersion": 1, "module": "AI_Hanlin", "products": entries}))
            with patch.object(generate_manifest, "APPLICATION_PRODUCTS", path):
                write(valid)
                self.assertEqual(generate_manifest.application_dependencies(local, {"remote": None}),
                    ['"OriginalUI"', '.product(name: "RemoteUI", package: "remote")'])
                with self.assertRaises(ValueError):
                    generate_manifest.application_dependencies({**local, "duplicate": local["shared"]}, {"remote": None})
                for entries in invalid:
                    with self.subTest(entries=entries):
                        write(entries)
                        with self.assertRaises(ValueError):
                            generate_manifest.application_dependencies(local, {"remote": None})


if __name__ == "__main__":
    unittest.main()
