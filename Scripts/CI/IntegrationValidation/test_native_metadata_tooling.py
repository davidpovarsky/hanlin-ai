"""Regression controls for missing ignored NativeScript build-phase inputs."""
from pathlib import Path
import json
import shutil
import tempfile
import unittest
from unittest import mock
import native_metadata_tooling as tooling
import run_cache_app_native as runner

REPOSITORY = Path(__file__).resolve().parents[3]
XCODE = "Xcode test fixture\nBuild version test"
UPSTREAM = 'generator_call = ["./objc-metadata-generator", "-verbose",]\n    # clang arguments\n'


class NativeMetadataToolingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for relative in tooling.SOURCE_INPUTS:
            source = REPOSITORY / relative
            target = self.root / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
        package_lock = json.loads((self.root / "Scripts/NativeScript/package-lock.json").read_text())
        self.locked = package_lock["packages"]["node_modules/@nativescript/ios"]
        modules = self.root / "Scripts/NativeScript/node_modules"
        self.package = modules / "@nativescript/ios"
        self.package.mkdir(parents=True)
        (self.package / "package.json").write_text(json.dumps(
            {"name": "@nativescript/ios", "version": self.locked["version"]}))
        (modules / ".package-lock.json").write_text(json.dumps(
            {"packages": {"node_modules/@nativescript/ios": self.locked}}))
        self.generator = self.package / "framework/internal/metadata-generator-arm64/bin"
        self.generator.mkdir(parents=True)
        self.launcher = self.generator / "build-step-metadata-generator.py"
        self.launcher.write_text(UPSTREAM)
        self.launcher.chmod(0o755)
        self.tool = self.root / "build/nativescript-metadata-tool"
        (self.tool / "bin").mkdir(parents=True)
        binary = self.tool / "bin/objc-metadata-generator"
        binary.write_bytes(b"controlled compiler fixture, never executed")
        binary.chmod(0o755)
        for base in [self.generator, self.tool / "bin"]:
            header = base / "lib/clang/17/include/stdint.h"
            header.parent.mkdir(parents=True)
            header.write_text("controlled pinned builtin header fixture\n")
        (self.tool / "provenance.json").write_text(json.dumps({
            "patchSourceSHA256": tooling.digest(self.root / tooling.BUILDER),
            "generatorSHA256": tooling.digest(binary), "architecture": "arm64", "xcode": XCODE}))
        self.machine = mock.patch.object(tooling.platform, "machine", return_value="arm64")
        self.xcode = mock.patch.object(tooling.subprocess, "check_output", return_value=XCODE)
        self.machine.start(); self.xcode.start()
        self.addCleanup(self.machine.stop); self.addCleanup(self.xcode.stop)

    def facts(self):
        return tooling.inspect_tooling(self.root)

    def test_fresh_pinned_launcher_and_original_cache_are_ready(self):
        facts = self.facts()
        self.assertEqual(facts["npmPackage"],
                         {key: self.locked[key] for key in ("version", "resolved", "integrity")})
        self.assertEqual(tooling.require_reuse(self.root, facts), facts)
        self.assertTrue(tooling.tool_cache_ready(self.root))

    def test_missing_ignored_launcher_rejects_unchanged_tracked_inputs(self):
        before = self.facts()
        self.launcher.unlink()
        self.assertEqual(before["sourceInputs"], {
            name: tooling.file_fact(self.root, self.root / name) for name in tooling.SOURCE_INPUTS})
        with self.assertRaisesRegex(RuntimeError, "Missing"):
            tooling.require_reuse(self.root, before)
        self.assertFalse(tooling.tool_cache_ready(self.root))

    def test_nonexecutable_launcher_is_not_ready(self):
        self.launcher.chmod(0o644)
        with self.assertRaisesRegex(RuntimeError, "not executable"):
            self.facts()

    def test_installed_package_must_match_committed_lock(self):
        (self.package / "package.json").write_text(
            json.dumps({"name": "@nativescript/ios", "version": "0.0.0"}))
        with self.assertRaisesRegex(RuntimeError, "original npm lock"):
            self.facts()

    def test_wrapped_launcher_requires_exact_original_backup(self):
        self.launcher.write_bytes((self.root / tooling.WRAPPER).read_bytes())
        with self.assertRaisesRegex(RuntimeError, "Missing"):
            self.facts()
        backup = self.generator / "build-step-metadata-generator-upstream.py"
        backup.write_text(UPSTREAM); backup.chmod(0o755)
        self.assertEqual(self.facts()["files"][str(backup.relative_to(self.root))]["sha256"],
                         tooling.digest(backup))

    def test_surviving_compiler_binary_cannot_hide_lost_builtin_headers(self):
        before = self.facts()
        (self.tool / "bin/lib/clang/17/include/stdint.h").unlink()
        with self.assertRaises(RuntimeError):
            tooling.require_reuse(self.root, before)

    def test_old_preparation_without_ignored_input_receipt_is_rejected(self):
        with self.assertRaisesRegex(RuntimeError, "lacks original NativeScript"):
            tooling.require_reuse(self.root, None)

    def test_changed_native_npm_lock_and_wrapper_invalidate_preparation(self):
        names = ["Scripts/NativeScript/package.json", "Scripts/NativeScript/package-lock.json",
                 tooling.WRAPPER, tooling.BUILDER]
        before = {name: "before" for name in names}
        for name in names:
            after = {**before, name: "after"}
            self.assertNotEqual(runner.preparation_inputs(before), runner.preparation_inputs(after), name)


if __name__ == "__main__":
    unittest.main()
