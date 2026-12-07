"""Regression checks for optional MiniApp Share ownership and generation."""
from copy import deepcopy
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
sys.path.insert(0, str(ROOT / "Scripts/ProductSplit"))
import update_project
from miniapps_extensions import wire_miniapps_extensions
from project_graph import (parse_project, validate_miniapps_extension_targets,
                           validate_shipping_extension_inventory)


class MiniAppShareAdapterTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = update_project.FILE.read_text()
        cls.project = parse_project(cls.text)

    def target(self, project, name):
        return next(value for value in project["objects"].values()
                    if value.get("isa") == "PBXNativeTarget" and value.get("name") == name)

    def test_optional_adapter_has_one_shipping_owner(self):
        self.assertEqual(validate_shipping_extension_inventory(self.project),
                         {"applications": 2, "extensions": 11, "shippingTargets": 13})
        validate_miniapps_extension_targets(self.project)
        objects = self.project["objects"]
        legacy = self.target(self.project, "ChavrusaChatShare")
        mini = self.target(self.project, "HanlinMiniAppsShare")
        names = lambda target: [objects[key]["productName"]
                                for key in target["packageProductDependencies"]]
        self.assertIn("HanlinShareExtensionUI", names(legacy))
        self.assertNotIn("HanlinMiniAppShareUI", names(legacy))
        self.assertEqual(names(mini).count("HanlinMiniAppShareUI"), 1)
        self.assertNotIn("HanlinShareExtensionUI", names(mini))

    def test_original_extension_generator_is_idempotent(self):
        rendered = wire_miniapps_extensions(
            self.text, update_project.edit_object, update_project.replace_list,
            update_project.insert_object, sdk_products=update_project.PRODUCTS)
        # The complete project pipeline formats widget Swift flags afterward.
        # This helper must preserve every parsed object and be byte-idempotent
        # on its own output, independently of that later formatter.
        self.assertEqual(parse_project(rendered), self.project)
        repeated = wire_miniapps_extensions(
            rendered, update_project.edit_object, update_project.replace_list,
            update_project.insert_object, sdk_products=update_project.PRODUCTS)
        self.assertEqual(repeated, rendered)
        validate_miniapps_extension_targets(parse_project(rendered))

    def test_stale_plain_share_dependency_is_rejected(self):
        project = deepcopy(self.project)
        target = self.target(project, "HanlinMiniAppsShare")
        target["packageProductDependencies"] = [
            update_project.PRODUCTS["HanlinShareExtensionUI"]
            if key == update_project.PRODUCTS["HanlinMiniAppShareUI"] else key
            for key in target["packageProductDependencies"]]
        with self.assertRaises(AssertionError):
            validate_miniapps_extension_targets(project)

    def test_adding_adapter_to_legacy_share_or_main_app_is_rejected(self):
        for name in ("ChavrusaChatShare", "HanlinApp", "HanlinMiniApps"):
            with self.subTest(target=name):
                project = deepcopy(self.project)
                self.target(project, name)["packageProductDependencies"].append(
                    update_project.PRODUCTS["HanlinMiniAppShareUI"])
                with self.assertRaisesRegex(AssertionError, "Optional MiniApps adapter"):
                    validate_shipping_extension_inventory(project)

    def test_duplicate_adapter_declaration_is_rejected(self):
        project = deepcopy(self.project)
        self.target(project, "HanlinMiniAppsShare")["packageProductDependencies"].append(
            update_project.PRODUCTS["HanlinMiniAppShareUI"])
        with self.assertRaisesRegex(AssertionError, "Optional MiniApps adapter"):
            validate_shipping_extension_inventory(project)


if __name__ == "__main__":
    unittest.main()
