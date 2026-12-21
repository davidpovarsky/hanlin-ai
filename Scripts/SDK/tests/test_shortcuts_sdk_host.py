"""Checks the actual consumer graph, preserving the independent SDK boundary."""
import json
from pathlib import Path
import plistlib
import re
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
import update_project
from project_graph import parse_project, validate_shipping_extension_inventory, validate_miniapps_extension_targets


class ShortcutsSDKHostTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = update_project.FILE.read_text()
        cls.project = parse_project(cls.text)
        cls.manifest = json.loads((ROOT / "Scripts/SDK/miniapps_shortcuts.json").read_text())

    def target(self, name):
        return next(value for value in self.project["objects"].values()
                    if value.get("isa") == "PBXNativeTarget" and value.get("name") == name)

    def test_original_sdk_links_only_into_miniapps(self):
        objects = self.project["objects"]
        expected = {"iTorahShortcutsKit", "iTorahShortcutsActions"}
        consumers = {}
        for value in objects.values():
            if value.get("isa") != "PBXNativeTarget":
                continue
            declared = [objects[key]["productName"] for key in value.get("packageProductDependencies", [])]
            sdk = [name for name in declared if name in expected]
            if sdk:
                consumers[value["name"]] = sdk
        self.assertEqual(consumers, {"HanlinMiniApps": ["iTorahShortcutsKit", "iTorahShortcutsActions"]})
        phase = next(objects[key] for key in self.target("HanlinMiniApps")["buildPhases"]
                     if objects[key]["isa"] == "PBXFrameworksBuildPhase")
        linked = [objects[objects[key]["productRef"]]["productName"]
                  for key in phase["files"] if "productRef" in objects[key]]
        for name in expected:
            self.assertEqual(linked.count(name), 1)
        self.assertNotIn("iTorahShortcutsKit", (ROOT / "Package.swift").read_text())

    def test_immutable_pin_and_generator_idempotency(self):
        matches = [value for value in self.project["objects"].values()
                   if value.get("isa") == "XCRemoteSwiftPackageReference"
                   and value.get("repositoryURL") == self.manifest["repositoryURL"]]
        self.assertEqual(len(matches), 1)
        self.assertEqual(matches[0]["requirement"], {"kind": "revision", "revision": self.manifest["revision"]})
        self.assertRegex(self.manifest["revision"], r"^[0-9a-f]{40}$")
        self.assertEqual(update_project.wire_miniapps_shortcuts(self.text), self.text)

    def test_pin_update_preserves_every_other_graph_object(self):
        changed = dict(self.manifest, revision="a" * 40)
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / "Scripts/SDK/miniapps_shortcuts.json"
            path.parent.mkdir(parents=True)
            path.write_text(json.dumps(changed))
            with patch.object(update_project, "ROOT", root):
                rendered = update_project.wire_miniapps_shortcuts(self.text)
                self.assertEqual(update_project.wire_miniapps_shortcuts(rendered), rendered)
        after = parse_project(rendered)
        self.assertEqual(set(after["objects"]), set(self.project["objects"]))
        differences = [key for key, value in self.project["objects"].items() if value != after["objects"][key]]
        self.assertEqual(len(differences), 1)
        self.assertEqual(after["objects"][differences[0]]["requirement"]["revision"], changed["revision"])

    def test_moving_ref_is_rejected(self):
        changed = dict(self.manifest, revision="main")
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / "Scripts/SDK/miniapps_shortcuts.json"
            path.parent.mkdir(parents=True)
            path.write_text(json.dumps(changed))
            with patch.object(update_project, "ROOT", root), self.assertRaisesRegex(ValueError, "immutable"):
                update_project.wire_miniapps_shortcuts(self.text)

    def test_compile_opt_in_has_one_executable_owner(self):
        objects = self.project["objects"]
        enabled = set()
        for value in objects.values():
            if value.get("isa") != "PBXNativeTarget":
                continue
            configs = objects[value["buildConfigurationList"]]["buildConfigurations"]
            for key in configs:
                settings = objects[key]["buildSettings"]
                flags = settings.get("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "")
                if "HANLIN_MINIAPPS_SHORTCUTS" in flags:
                    enabled.add(value["name"])
                    self.assertEqual(flags.split().count("HANLIN_MINIAPPS_SHORTCUTS"), 1)
                    self.assertIn("$(inherited)", flags)
        self.assertEqual(enabled, {"HanlinMiniApps"})

    def test_existing_extension_and_signing_inventory_is_preserved(self):
        self.assertEqual(validate_shipping_extension_inventory(self.project),
                         {"applications": 2, "extensions": 11, "shippingTargets": 13})
        validate_miniapps_extension_targets(self.project)

    def test_storage_namespace_uses_existing_entitled_group(self):
        info = plistlib.loads((ROOT / "HanlinMiniAppsApp/Info.plist").read_bytes())
        entitlements = plistlib.loads((ROOT / "HanlinMiniAppsApp/HanlinMiniApps.entitlements").read_bytes())
        self.assertEqual(info["iTorahShortcutsAppGroup"], self.manifest["appGroupIdentifier"])
        self.assertIn(info["iTorahShortcutsAppGroup"], entitlements["com.apple.security.application-groups"])
        namespace = info["iTorahShortcutsActionsNamespace"]
        self.assertEqual(namespace, self.manifest["actionsNamespace"])
        self.assertRegex(namespace, r"^[A-Za-z0-9._-]{1,200}$")
        self.assertNotEqual(namespace, info["HanlinExtensionHost"]["StorageNamespace"])
        self.assertTrue(info["NSBluetoothAlwaysUsageDescription"].strip())

    def test_hanlin_keeps_its_original_snippet_and_share_owners(self):
        generated = ROOT / self.manifest["generatedDirectory"]
        expected = {"HostBindings.swift", "Pickers.swift", "NativeData.swift",
                    "Devices.swift", "Spotlight.swift", "Diagnostics.swift"}
        self.assertEqual({path.name for path in generated.glob("*.swift")}, expected)
        self.assertNotIn("snippets", self.manifest["modules"])
        self.assertNotIn("compose", self.manifest["modules"])
        for path in generated.glob("*.swift"):
            self.assertTrue(path.read_text().startswith("// GENERATED from iTorahShortcutsKit/"))


if __name__ == "__main__":
    unittest.main()
