"""Regression coverage for the real React metadata staging failure."""
from __future__ import annotations

import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[3]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


STAGE = load("stage_modular_headers", ROOT / "Scripts/CI/stage_modular_headers.py")
HEADERS = load("metadata_public_headers", ROOT / "Scripts/NativeScript/metadata_public_headers.py")


class ReactModuleMapStagingTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="Hanlin React module map ")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.artifacts = self.root / "Artifacts"
        self.packages = self.root / "SourcePackages"
        self.packages.mkdir()
        self.derived = self.root / "DerivedData"
        self.products = self.derived / "Build/Products/Release-iphonesimulator"
        self.react = self.artifacts / "React.xcframework/ios-arm64_x86_64-simulator/React.framework"
        self.module_map = self.react / "Modules/module.modulemap"
        self.module_map.parent.mkdir(parents=True)
        self.original_map = b'framework module React { umbrella header "React-umbrella.h" export * }\n'
        self.module_map.write_bytes(self.original_map)
        for header_root in [
            self.react / "Headers",
            self.artifacts / "ReactNativeHeaders.xcframework/ios-arm64_x86_64-simulator/Headers",
        ]:
            (header_root / "folly").mkdir(parents=True)
            (header_root / "React-umbrella.h").write_text("// original React entry\n")
            (header_root / "folly/dynamic.h").write_text("// original Folly declaration\n")
        self.signing = mock.patch.object(STAGE, "resign_xcframework", return_value=True)
        self.signing.start()
        self.addCleanup(self.signing.stop)

    def stage(self):
        return STAGE.stage_modular_headers(
            self.packages, self.artifacts, self.derived,
            configurations=["Release"], run_patch_hash_combine=False,
        )

    def destinations(self):
        return [
            self.products / "React.framework/Modules/module.modulemap",
            self.products / "PackageFrameworks/React.framework/Modules/module.modulemap",
        ]

    def test_original_module_map_is_staged_in_both_product_locations(self):
        self.stage()
        for destination in self.destinations():
            with self.subTest(destination=destination):
                self.assertEqual(destination.read_bytes(), self.original_map)
        records = HEADERS.framework_inventory(
            [self.products / "PackageFrameworks", self.products],
            self.root / "frameworks.inventory.json",
        )
        react = [record for record in records if record["framework"] == "React.framework"]
        self.assertEqual([record["status"] for record in react],
                         ["SELECTED", "DEDUPLICATED_IDENTICAL"])
        self.assertEqual(react[0]["inputSHA256"], react[1]["inputSHA256"])

    def test_matching_stamp_repairs_a_missing_packaged_module_map(self):
        self.stage()
        # Reproduce actual Xcode output: complete headers in both locations,
        # a map in Products, and no map in PackageFrameworks.
        regular, packaged = self.destinations()
        regular.parent.mkdir(parents=True, exist_ok=True)
        regular.write_bytes(self.original_map)
        if packaged.exists():
            packaged.unlink()
        result = self.stage()
        self.assertEqual(result["status"], "SUCCESS")
        self.assertEqual(packaged.read_bytes(), self.original_map)

    def test_matching_stamp_repairs_a_changed_packaged_module_map(self):
        self.stage()
        for destination in self.destinations():
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(self.original_map)
        self.destinations()[1].write_bytes(b"framework module StaleReact {}\n")
        result = self.stage()
        self.assertEqual(result["status"], "SUCCESS")
        self.assertEqual(self.destinations()[1].read_bytes(), self.original_map)

    def test_original_module_map_content_invalidates_the_input_stamp(self):
        first = self.stage()
        changed = self.original_map + b"// updated original module declarations\n"
        self.module_map.write_bytes(changed)
        second = self.stage()
        self.assertNotEqual(first["inputs_hash"], second["inputs_hash"])
        self.assertEqual(second["status"], "SUCCESS")
        for destination in self.destinations():
            self.assertEqual(destination.read_bytes(), changed)

    def test_exact_stamp_hit_preserves_module_map_mtime(self):
        self.stage()
        before = {destination: destination.stat().st_mtime_ns
                  for destination in self.destinations()}
        result = self.stage()
        self.assertEqual(result["status"], "SKIPPED_STAMP_MATCH")
        self.assertEqual(before, {destination: destination.stat().st_mtime_ns
                                  for destination in self.destinations()})

    def test_missing_original_module_map_fails_before_staging_or_stamps(self):
        self.module_map.unlink()
        with self.assertRaises(FileNotFoundError):
            self.stage()
        self.assertFalse(self.derived.exists())
        self.assertFalse((self.packages / ".modular_headers_staged").exists())

    def test_distinct_lowercase_nonmodular_framework_is_preserved(self):
        self.stage()
        for directory in [self.products, self.products / "PackageFrameworks"]:
            upper = directory / "React.framework"
            lower = directory / "react.framework"
            self.assertTrue((lower / "Headers/React-umbrella.h").is_file())
            if upper.samefile(lower):
                self.assertEqual((lower / "Modules/module.modulemap").read_bytes(), self.original_map)
            else:
                self.assertFalse((lower / "Modules/module.modulemap").exists())
                self.assertEqual((upper / "Modules/module.modulemap").read_bytes(), self.original_map)

    def assert_signing_failure_is_retryable(self, target):
        target.mkdir(parents=True, exist_ok=True)
        stamps = [self.packages / ".modular_headers_staged",
                  self.derived / "CacheMetadata/.modular_headers_staged"]
        for previous_success in (False, True):
            with self.subTest(previous_success=previous_success):
                if previous_success:
                    self.assertTrue(all(stamp.is_file() for stamp in stamps))
                    # A missing output requires real staging even with matching stamps.
                    self.destinations()[1].unlink()
                with mock.patch.object(STAGE, "resign_xcframework",
                                       side_effect=lambda path: path != target) as signing:
                    with self.assertRaises(RuntimeError) as failure:
                        self.stage()
                    self.assertIn(str(target), str(failure.exception))
                    self.assertIn(mock.call(target), signing.call_args_list)
                self.assertTrue(all(not stamp.exists() for stamp in stamps))
                # Headers are complete again, but a failed signature still needs retry.
                self.assertTrue(all(path.is_file() for path in self.destinations()))
                self.assertEqual(self.stage()["status"], "SUCCESS")
                self.assertTrue(all(stamp.is_file() for stamp in stamps))

    def test_root_signing_failure_blocks_stamps_and_retries(self):
        self.assert_signing_failure_is_retryable(self.artifacts / "ExpoUI.xcframework")

    def test_checkout_signing_failure_blocks_stamps_and_retries(self):
        self.assert_signing_failure_is_retryable(
            self.packages / "checkouts/native/Artifacts/ExpoUI.xcframework")


if __name__ == "__main__":
    unittest.main()
