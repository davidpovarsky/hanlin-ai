"""Portable checks of target scope and preservation; no Apple/native operations."""
import copy
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

import bind_local_distribution_profiles as binding


class LocalProfileBindingTests(unittest.TestCase):
    def setUp(self):
        self.text = (binding.ROOT / binding.PROJECT).read_text()
        self.project = binding.parse_project(self.text)
        self.current = {role: binding.original_release(self.project, role)[1]["PROVISIONING_PROFILE_SPECIFIER"]
                        for role in binding.ROLES}
        self.desired = {"ai": "Unit Binding Main", "widgets": "Unit Binding Widgets"}

    def replace_setting(self, text, role, name, value):
        key, _ = binding.original_release(binding.parse_project(text), role)

        def change(block):
            pattern = r'(?m)^([ \t]*' + re.escape(name) + r'[ \t]*=[ \t]*)[^\n]*;[ \t]*$'
            result, count = re.subn(pattern, lambda m: m[1] + json.dumps(value) + ";", block)
            self.assertEqual(count, 1)
            return result

        return binding.edit_object(text, key, change)

    def test_real_project_changes_only_two_release_profile_values(self):
        updated, changes = binding.bind_project(self.text, self.desired, self.current)
        before, after = self.project, binding.parse_project(updated)
        expected = copy.deepcopy(before)
        self.assertEqual(len(changes), 2)
        for role in binding.ROLES:
            key, _ = binding.original_release(before, role)
            expected["objects"][key]["buildSettings"]["PROVISIONING_PROFILE_SPECIFIER"] = self.desired[role]
        self.assertEqual(after, expected)
        self.assertEqual(len(self.text.splitlines()), len(updated.splitlines()))
        self.assertEqual(sum(a != b for a, b in zip(self.text.splitlines(), updated.splitlines())), 2)

    def test_already_bound_project_is_byte_identical(self):
        updated, _ = binding.bind_project(self.text, self.desired, self.current)
        repeated, changes = binding.bind_project(updated, self.desired, self.current)
        self.assertEqual(updated, repeated)
        self.assertEqual(changes, [])

    def test_literal_profile_values_reject_interpolation_and_control_text(self):
        for value in ["", "$(UNVERIFIED_PROFILE)", "name\nOTHER_SETTING=YES", 'name";', "a\\b"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                binding.bind_project(self.text, self.desired | {"ai": value}, self.current)

    def test_unexpected_local_profile_is_preserved(self):
        altered = self.replace_setting(self.text, "ai", "PROVISIONING_PROFILE_SPECIFIER", "Other owner profile")
        with self.assertRaisesRegex(ValueError, "Preserving an unexpected"):
            binding.bind_project(altered, self.desired, self.current)

    def test_wrong_bundle_team_entitlement_and_automatic_signing_are_rejected(self):
        for name, value in [("PRODUCT_BUNDLE_IDENTIFIER", "com.example.other"),
                            ("DEVELOPMENT_TEAM", "OTHERTEAM1"),
                            ("CODE_SIGN_ENTITLEMENTS", "Other.entitlements"),
                            ("CODE_SIGN_STYLE", "Automatic")]:
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "Original signing identity changed"):
                binding.bind_project(self.replace_setting(self.text, "widgets", name, value),
                                     self.desired, self.current)

    def test_shared_release_configuration_is_rejected(self):
        objects = self.project["objects"]
        selected = next(key for key, obj in objects.items() if obj.get("name") == "HanlinApp"
                        and obj.get("isa") == "PBXNativeTarget")
        other = next(key for key, obj in objects.items() if obj.get("name") == "ChavrusaChatShare"
                     and obj.get("isa") == "PBXNativeTarget")
        shared = objects[selected]["buildConfigurationList"]
        altered = binding.edit_object(self.text, other, lambda block: re.sub(
            r'(?m)^([ \t]*buildConfigurationList[ \t]*=[ \t]*)[^\n]*;',
            lambda match: match[1] + shared + ";", block))
        with self.assertRaisesRegex(ValueError, "Shared target configuration"):
            binding.bind_project(altered, self.desired, self.current)

    def readiness(self, root):
        return {"status": "HASH_BOUND_SIGNING_READINESS_RECHECK", "sourceSHA": "1" * 40,
                "expectedDistributionIdentityPresent": True,
                "profiles": [{"product": "ai", "role": role, "bundleID": bundle,
                              "entitlementsPath": path,
                              "currentEntitlementsSHA256": binding.digest((root / path).read_bytes()),
                              "compatiblePriorProfilesRechecked": [{
                                  "name": self.desired[role], "uuid": "00000000-0000-4000-8000-000000000001",
                                  "sha256": "a" * 64, "expiration": "2099-01-01T00:00:00+00:00",
                                  "sameInstalledBytes": True, "notExpiredNow": True}]}
                             for role, (_, bundle, path) in binding.ROLES.items()]}

    def test_readiness_requires_exact_entitlements_matching_profile_and_valid_date(self):
        original = self.readiness(binding.ROOT)
        self.assertEqual(len(binding.validate_readiness(original, binding.ROOT, self.desired)), 2)
        for kind in ["source", "name", "bytes", "expiry", "identity"]:
            value = copy.deepcopy(original)
            row = value["profiles"][0]
            if kind == "source": row["currentEntitlementsSHA256"] = "0" * 64
            if kind == "name": row["compatiblePriorProfilesRechecked"][0]["name"] = "Other profile"
            if kind == "bytes": row["compatiblePriorProfilesRechecked"][0]["sameInstalledBytes"] = False
            if kind == "expiry": row["compatiblePriorProfilesRechecked"][0]["expiration"] = "2000-01-01T00:00:00+00:00"
            if kind == "identity": value["expectedDistributionIdentityPresent"] = False
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                binding.validate_readiness(value, binding.ROOT, self.desired)

    def prepare_cli_repository(self, temporary):
        root = Path(temporary) / "repo"
        root.mkdir()
        text = self.text
        for role, name in binding.LEGACY.items():
            text = self.replace_setting(text, role, "PROVISIONING_PROFILE_SPECIFIER", name)
        project = root / binding.PROJECT
        project.parent.mkdir()
        project.write_text(text)
        for _, _, path in binding.ROLES.values():
            destination = root / path
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(binding.ROOT / path, destination)
        subprocess.run(["git", "init", "--quiet", str(root)], check=True)
        subprocess.run(["git", "-C", str(root), "add", "."], check=True)
        subprocess.run(["git", "-C", str(root), "-c", "user.name=Hanlin Test", "-c", "user.email=tests@hanlin.local",
                        "commit", "--quiet", "-m", "Isolated original project fixture"], check=True)
        sha = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
        readiness = Path(temporary) / "fixture-readiness.json"
        readiness.write_text(json.dumps(self.readiness(root)))
        argv = [sys.executable, str(Path(binding.__file__)), "--repository", str(root),
                "--expected-source-sha", sha, "--readiness", str(readiness),
                "--main-profile", self.desired["ai"], "--widgets-profile", self.desired["widgets"]]
        return root, argv

    def test_actual_cli_preview_apply_and_idempotent_preserve_bytes(self):
        with tempfile.TemporaryDirectory() as temporary:
            root, argv = self.prepare_cli_repository(temporary)
            project = root / binding.PROJECT
            original = project.read_bytes()
            for name, flags, expected in [("preview", [], "PREVIEW_ONLY"),
                                           ("apply", ["--apply"], "BOUND_SOURCE_ONLY"),
                                           ("idempotent", ["--apply"], "ALREADY_BOUND")]:
                evidence = Path(temporary) / name
                previous = project.stat().st_mtime_ns
                result = subprocess.run([*argv, "--evidence", str(evidence), *flags], capture_output=True, text=True, timeout=30)
                self.assertEqual(result.returncode, 0, result.stderr)
                receipt = json.loads(result.stdout)
                self.assertEqual(receipt["status"], expected)
                self.assertEqual(receipt["apple_operations"], "NONE")
                if name == "preview": self.assertEqual(project.read_bytes(), original)
                if name == "idempotent":
                    self.assertEqual(project.stat().st_mtime_ns, previous)
                    self.assertEqual(receipt["applied_fields"], [])

    def test_actual_cli_preserves_unrelated_dirty_project(self):
        with tempfile.TemporaryDirectory() as temporary:
            root, argv = self.prepare_cli_repository(temporary)
            project = root / binding.PROJECT
            content = project.read_bytes() + b"\n// Existing owner note must survive\n"
            project.write_bytes(content)
            result = subprocess.run([*argv, "--apply", "--evidence", str(Path(temporary) / "blocked")],
                                    capture_output=True, text=True, timeout=30)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Preserving preexisting unrelated project changes", result.stderr)
            self.assertEqual(project.read_bytes(), content)


if __name__ == "__main__":
    unittest.main()
