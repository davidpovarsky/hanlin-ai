"""Focused installation-location regression; no Host execution evidence."""
from copy import deepcopy
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("host191_relocation_under_test",
                                            SCRIPTS / "host191_verified_reuse.py")
reuse = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reuse)


class SDKInstallationRelocationTests(unittest.TestCase):
    def test_only_authenticated_installation_prefixes_may_relocate(self):
        sys.path.insert(0, str(SCRIPTS))
        policy_spec = importlib.util.spec_from_file_location(
            "original_sdk_policy_for_relocation", SCRIPTS / "host_test_proof_sdk_mini.py")
        reader = importlib.util.module_from_spec(policy_spec)
        policy_spec.loader.exec_module(reader)
        old_root = "/Users/runner/work/_temp/hanlin-sdk-mini-composition-46291525373-1/current-producer"
        argv = ["npm", "ci", "--ignore-scripts", "--no-audit", "--no-fund", "--prefix"]
        with tempfile.TemporaryDirectory(prefix="sdk-installation-relocation-") as folder:
            temporary = Path(folder).resolve()
            producer = temporary / "hanlin-sdk-mini-composition-999-1/current-producer"
            producer.mkdir(parents=True)
            prior = {"commands": [
                {"argv": ["node", "Scripts/MiniApps/install-tooling.mjs",
                          "--engine=" + engine, "--ignore-scripts"],
                 "cwd": old_root, "exitCode": 0, "closed": True, "signals": []}
                for engine in ("expo", "nativescript")]}
            environment = {"GITHUB_RUN_ID": "999", "GITHUB_RUN_ATTEMPT": "1",
                           "RUNNER_TEMP": str(temporary), "GITHUB_WORKSPACE": str(producer)}
            with patch.dict(os.environ, environment), patch.object(reuse, "ROOT", producer), \
                 patch.object(reuse, "original_file", return_value=Path("original-receipt.json")), \
                 patch.object(reuse, "checked", return_value=json.dumps(prior).encode()):
                roots = reuse.sdk_installation_roots()
            self.assertEqual(roots["originalProducer"], old_root)
            self.assertEqual(roots["currentProducer"], str(producer))
            self.assertEqual(roots["currentRunID"], "999")
            changed_prior = deepcopy(prior)
            changed_prior["commands"][0]["cwd"] += "-other"
            with patch.dict(os.environ, environment), patch.object(reuse, "ROOT", producer), \
                 patch.object(reuse, "original_file", return_value=Path("original-receipt.json")), \
                 patch.object(reuse, "checked", return_value=json.dumps(changed_prior).encode()):
                with self.assertRaisesRegex(ValueError, "Original exact npm producer"):
                    reuse.sdk_installation_roots()
            original = {
                "schemaVersion": 1, "inputSHA256": "fixture-sdk",
                "engines": {
                    engine: {"installation": {
                        "command": argv + [old_root + "/Scripts/" + name],
                        "contentSHA256": "unchanged-content-" + engine, "files": 7,
                        "inputs": {"lockSHA256": "locked", "node": "24.5.0",
                                   "platform": "darwin", "architecture": "arm64"}},
                        "typescript": {"compilerVersion": "unchanged"},
                        "packageVersions": {"upstream": "1.0.0"}}
                    for engine, name in (("expo", "Expo"), ("nativescript", "NativeScript"))
                },
                "upstream": {"original": "fixed"},
                "files": [{"path": "original.js", "bytes": 7, "sha256": "original-js"}],
                "sourceInputs": [{"path": "original.js", "sha256": "original-js"}],
            }
            original["engines"]["scriptwidget"] = {"nativeAPISummary": {"methods": 5}}
            current = deepcopy(original)
            for engine, name in (("expo", "Expo"), ("nativescript", "NativeScript")):
                current["engines"][engine]["installation"]["command"][-1] = \
                    str(producer / "Scripts" / name)
            original_before, current_before = deepcopy(original), deepcopy(current)
            result = reuse.same_sdk_after_installation_relocation(reader, original, current, roots)
            self.assertEqual(result["documentationChanges"], [])
            self.assertTrue(result["allOtherContractFieldsUnchanged"])
            self.assertEqual([row["engine"] for row in result["installationRelocations"]],
                             ["expo", "nativescript"])
            self.assertEqual(original, original_before)
            self.assertEqual(current, current_before)
            mutations = [
                ("compiler", ("engines", "expo", "typescript", "compilerVersion"), "changed"),
                ("lock", ("engines", "expo", "installation", "inputs", "lockSHA256"), "changed"),
                ("installed-content", ("engines", "expo", "installation", "contentSHA256"), "changed"),
                ("upstream-version", ("engines", "nativescript", "packageVersions", "upstream"), "2.0.0"),
                ("native-api", ("engines", "scriptwidget", "nativeAPISummary", "methods"), 6),
                ("upstream-contract", ("upstream", "original"), "changed"),
                ("javascript", ("files", 0, "sha256"), "changed"),
                ("source-input", ("sourceInputs", 0, "sha256"), "changed"),
                ("wrong-new-prefix", ("engines", "expo", "installation", "command", 6),
                 str(producer / "Scripts/Expo-other")),
                ("extra-install-flag", ("engines", "expo", "installation", "command"),
                 argv + [str(producer / "Scripts/Expo"), "--force"]),
                ("additional-engine", ("engines", "unreviewed"), {"version": "new"}),
            ]
            for label, path, value in mutations:
                with self.subTest(refusal=label):
                    changed = deepcopy(current)
                    target = changed
                    for part in path[:-1]:
                        target = target[part]
                    target[path[-1]] = value
                    unchanged = deepcopy(changed)
                    with self.assertRaises(ValueError):
                        reuse.same_sdk_after_installation_relocation(reader, original, changed, roots)
                    self.assertEqual(original, original_before)
                    self.assertEqual(changed, unchanged)
            wrong_old = deepcopy(original)
            wrong_old["engines"]["nativescript"]["installation"]["command"][-1] += "-other"
            with self.assertRaisesRegex(ValueError, "Only the exact original/current"):
                reuse.same_sdk_after_installation_relocation(reader, wrong_old, current, roots)


if __name__ == "__main__":
    unittest.main()
