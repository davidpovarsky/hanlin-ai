import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location("cache_generate_manifest", ROOT / "Scripts/SDK/generate_manifest.py")
generator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(generator)


class ApplicationExternalPackageTests(unittest.TestCase):
    def evaluate(self, packages):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "application_products.json"
            source.write_text(json.dumps({"externalPackages": packages}))
            with patch.object(generator, "APPLICATION_PRODUCTS", source):
                return generator.application_external_packages()

    def test_original_lru_library_is_exactly_owned_by_application(self):
        self.assertEqual(generator.application_external_packages(), [
            ("lrucache", "https://github.com/nicklockwood/LRUCache.git", 'exact: "1.3.0"')
        ])

    def test_missing_optional_app_dependencies_preserve_old_graph(self):
        self.assertEqual(self.evaluate([]), [])

    def test_duplicate_package_identity_and_unpinned_entries_are_rejected(self):
        original = {"url": "https://github.com/nicklockwood/LRUCache.git", "exact": "1.3.0"}
        for entries in [[original, original], [{"url": original["url"]}],
                        [{"url": "http://example.com/library", "exact": "1.0.0"}]]:
            with self.subTest(entries=entries), self.assertRaises(ValueError):
                self.evaluate(entries)


    def test_standalone_library_stays_outside_shared_sdk_fallback(self):
        objects = {
            "package": {"isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/Standalone"},
            "product": {"isa": "XCSwiftPackageProductDependency", "package": "package"},
            "mini": {"isa": "PBXNativeTarget", "name": "HanlinMiniApps", "productType": "com.apple.product-type.application",
                     "packageProductDependencies": ["product"]},
            "unused": {"isa": "XCRemoteSwiftPackageReference"}
        }
        self.assertEqual(generator.standalone_miniapps_package_references(objects), {"package"})
        objects["app"] = {"isa": "PBXNativeTarget", "name": "HanlinApp",
                          "packageProductDependencies": ["product"]}
        self.assertEqual(generator.standalone_miniapps_package_references(objects), set())

    def test_framework_only_consumer_preserves_original_lock_requirement(self):
        objects = {
            "package": {"isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/Standalone"},
            "product": {"isa": "XCSwiftPackageProductDependency", "package": "package"},
            "mini": {"isa": "PBXNativeTarget", "name": "HanlinMiniApps", "productType": "com.apple.product-type.application",
                     "packageProductDependencies": ["product"]},
            "app": {"isa": "PBXNativeTarget", "name": "HanlinApp", "buildPhases": ["frameworks"]},
            "frameworks": {"isa": "PBXFrameworksBuildPhase", "files": ["build"]},
            "build": {"isa": "PBXBuildFile", "productRef": "product"}
        }
        self.assertEqual(generator.standalone_miniapps_package_references(objects), set())
        objects["frameworks"]["isa"] = "PBXCopyFilesBuildPhase"
        self.assertEqual(generator.standalone_miniapps_package_references(objects), set())
        objects["app"]["name"] = "HanlinMiniApps"
        objects["app"]["productType"] = "com.apple.product-type.application"
        self.assertEqual(generator.standalone_miniapps_package_references(objects), {"package"})

    def test_orphaned_unknown_or_extension_consumers_keep_strict_pins(self):
        objects = {
            "package": {"isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/Standalone"},
            "product": {"isa": "XCSwiftPackageProductDependency", "package": "package"},
            "mini": {"isa": "PBXNativeTarget", "name": "HanlinMiniApps",
                     "productType": "com.apple.product-type.application",
                     "packageProductDependencies": ["product"]}
        }
        self.assertEqual(generator.standalone_miniapps_package_references(objects, {"standalone"}), set())
        objects["orphan"] = {"isa": "XCSwiftPackageProductDependency", "package": "package"}
        self.assertEqual(generator.standalone_miniapps_package_references(objects), set())
        del objects["orphan"]
        objects["mini"]["packageProductDependencies"].append("unknown")
        self.assertEqual(generator.standalone_miniapps_package_references(objects), set())
        objects["mini"]["packageProductDependencies"].remove("unknown")
        objects["mini"]["productType"] = "com.apple.product-type.app-extension"
        self.assertEqual(generator.standalone_miniapps_package_references(objects), set())

    def test_actual_shortcuts_package_has_exclusive_standalone_owner(self):
        objects = generator.parse_project((ROOT / "AI_HLY.xcodeproj/project.pbxproj").read_text())["objects"]
        matching = {key for key, value in objects.items()
                    if value.get("isa") == "XCRemoteSwiftPackageReference"
                    and value.get("repositoryURL") == "https://github.com/davidpovarsky/iTorahShortcutsKit"}
        self.assertEqual(len(matching), 1)
        self.assertTrue(matching <= generator.standalone_miniapps_package_references(objects))


if __name__ == "__main__":
    unittest.main()
