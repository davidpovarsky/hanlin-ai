"""Preserve MiniApps' hosted tests without a second Extensions image."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
import update_project
from project_graph import parse_project


class MiniAppsHostedLinkOwnershipTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = update_project.FILE.read_text()
        cls.objects = parse_project(cls.text)["objects"]
        cls.targets = {value.get("name"): key for key, value in cls.objects.items()
                       if value.get("isa") == "PBXNativeTarget"}
        cls.unit = cls.targets["HanlinMiniAppsTests"]
        cls.host = cls.targets["HanlinMiniApps"]
        cls.phase = cls.framework_phase(cls.objects, cls.unit)
        cls.product = next(key for key, value in cls.objects.items()
                           if value.get("isa") == "XCSwiftPackageProductDependency"
                           and value.get("package") == update_project.ROOT_PACKAGE
                           and value.get("productName") == "HanlinScriptExtensions")
        # This is the original test link object, retained for stable project IDs.
        cls.build = "E40956A56BB0674B33B35099"

    @staticmethod
    def framework_phase(objects, target):
        return next(key for key in objects[target]["buildPhases"]
                    if objects[key]["isa"] == "PBXFrameworksBuildPhase")

    def test_shared_host_contracts_are_owned_once_by_the_original_miniapps_host(self):
        # The original shared call context and notification delegate import these
        # contracts. Their package product must be in MiniApps' declared graph
        # and link phase, without linking the AI application or agent engine.
        products = self.objects[self.host]["packageProductDependencies"]
        matches = [key for key in products
                   if self.objects[key].get("productName") == "HanlinHostContracts"]
        self.assertEqual(matches, ["AC1500000000000000000002"])
        self.assertEqual(self.objects[matches[0]]["package"], update_project.ROOT_PACKAGE)
        phase = self.framework_phase(self.objects, self.host)
        links = [key for key in self.objects[phase]["files"]
                 if self.objects[key].get("productRef") == matches[0]]
        self.assertEqual(links, ["AC1500000000000000000005"])
        declared = {self.objects[key]["productName"] for key in products}
        self.assertTrue({"HanlinAgentCore", "HanlinApplication"}.isdisjoint(declared))

    def original_duplicate_graph(self):
        text = self.text
        for key, field, value in [(self.unit, "packageProductDependencies", self.product),
                                  (self.phase, "files", self.build)]:
            values = list(self.objects[key][field])
            if value not in values:
                values.append(value)
            text = update_project.edit_object(text, key,
                lambda block, field=field, values=values: update_project.replace_list(block, field, values))
        return text

    def test_checked_in_test_resolves_extensions_from_the_original_app(self):
        objects = self.objects
        self.assertIn(self.product, objects[self.host]["packageProductDependencies"])
        host_phase = self.framework_phase(objects, self.host)
        self.assertIn(self.product, [objects[key].get("productRef") for key in objects[host_phase]["files"]])
        self.assertNotIn(self.product, objects[self.unit]["packageProductDependencies"])
        self.assertNotIn(self.build, objects[self.phase]["files"])
        self.assertEqual({objects[key]["productName"] for key in objects[self.unit]["packageProductDependencies"]},
                         {"HanlinTextStudioMiniApp", "HanlinMiniAppsBridge",
                          "HanlinProductSplit", "HanlinPlatformContracts"})

    def test_duplicate_graph_repair_preserves_every_other_object_and_is_idempotent(self):
        original = self.original_duplicate_graph()
        before = parse_project(original)["objects"]
        rendered = update_project.wire_miniapps_hosted_test_link_ownership(original)
        after = parse_project(rendered)["objects"]
        self.assertEqual(update_project.wire_miniapps_hosted_test_link_ownership(rendered), rendered)
        self.assertEqual(set(before), set(after))
        self.assertNotIn(self.product, after[self.unit]["packageProductDependencies"])
        self.assertNotIn(self.build, after[self.phase]["files"])
        for key, value in before.items():
            expected = dict(value)
            if key == self.unit:
                expected["packageProductDependencies"] = [
                    item for item in value["packageProductDependencies"] if item != self.product]
            elif key == self.phase:
                expected["files"] = [item for item in value["files"] if item != self.build]
            self.assertEqual(after[key], expected, key)

    def test_missing_original_host_link_is_rejected(self):
        host_phase = self.framework_phase(self.objects, self.host)
        files = [key for key in self.objects[host_phase]["files"]
                 if self.objects[key].get("productRef") != self.product]
        changed = update_project.edit_object(self.text, host_phase,
            lambda block: update_project.replace_list(block, "files", files))
        with self.assertRaisesRegex(ValueError, "retain its canonical HanlinScriptExtensions"):
            update_project.wire_miniapps_hosted_test_link_ownership(changed)

    def test_unhosted_or_different_host_configuration_is_rejected(self):
        configurations = self.objects[self.objects[self.unit]["buildConfigurationList"]]["buildConfigurations"]
        for configuration in configurations:
            for old, new in [('"BUNDLE_LOADER" = "$(TEST_HOST)";', '"BUNDLE_LOADER" = "";'),
                             ('HanlinMiniApps.app/HanlinMiniApps', 'Other.app/Other')]:
                with self.subTest(configuration=configuration, mutation=old):
                    block = update_project.object_span(self.text, configuration).group()
                    self.assertIn(old, block)
                    changed = update_project.edit_object(self.text, configuration,
                        lambda value: value.replace(old, new))
                    with self.assertRaisesRegex(ValueError, "original TEST_HOST"):
                        update_project.wire_miniapps_hosted_test_link_ownership(changed)

    def test_same_named_independent_package_product_is_preserved(self):
        package, product, build = "FB1900000000000000000001", "FB1900000000000000000002", "FB1900000000000000000003"
        text = self.original_duplicate_graph()
        text = update_project.insert_object(text, "XCRemoteSwiftPackageReference", package,
            '\t\t\tisa = XCRemoteSwiftPackageReference;\n\t\t\trepositoryURL = "https://example.invalid/independent.git";\n')
        text = update_project.insert_object(text, "XCSwiftPackageProductDependency", product,
            f'\t\t\tisa = XCSwiftPackageProductDependency;\n\t\t\tpackage = {package};\n\t\t\tproductName = HanlinScriptExtensions;\n')
        text = update_project.insert_object(text, "PBXBuildFile", build,
            f'\t\t\tisa = PBXBuildFile;\n\t\t\tproductRef = {product};\n')
        for key, field, extra in [(self.unit, "packageProductDependencies", product), (self.phase, "files", build)]:
            values = parse_project(text)["objects"][key][field] + [extra]
            text = update_project.edit_object(text, key,
                lambda block, field=field, values=values: update_project.replace_list(block, field, values))
        after = parse_project(update_project.wire_miniapps_hosted_test_link_ownership(text))["objects"]
        self.assertIn(product, after[self.unit]["packageProductDependencies"])
        self.assertIn(build, after[self.phase]["files"])
        self.assertNotIn(self.product, after[self.unit]["packageProductDependencies"])


if __name__ == "__main__":
    unittest.main()
