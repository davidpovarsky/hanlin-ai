"""Protect original preparer gates without running Xcode or a native test."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/CI/IntegrationValidation"))
import run_cache_app_native as subject


class ProfilePreparerAdmissionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name) / "source"
        self.root.mkdir()
        self.evidence = self.root.parent / "evidence"
        self.derived = self.root.parent / "derived"
        self.addCleanup(mock.patch.stopall)
        mock.patch.object(subject, "ROOT", self.root).start()
        mock.patch.object(subject, "WORKFLOW", self.root / ".github/workflows/build-ios26-unsigned-ipa.yml").start()

    def test_default_contract_has_no_optional_receipt_or_profile_execution(self):
        self.assertIsNone(subject.admit_application_profile("default", None, None, "prepare", self.evidence, self.derived))
        with self.assertRaisesRegex(ValueError, "require application-coreai27"):
            subject.admit_application_profile("default", Path("unexpected"), "0" * 40, "prepare", self.evidence, self.derived)
        self.assertFalse(self.evidence.exists())
        self.assertFalse((self.root / "Config.xcconfig").exists())

    def test_missing_identity_and_nonempty_derived_data_fail_before_any_runner_writes(self):
        with self.assertRaisesRegex(ValueError, "requires"):
            subject.admit_application_profile("application-coreai27", None, None, "prepare", self.evidence, self.derived)
        self.derived.mkdir(); marker = self.derived / "other-profile"; marker.write_text("retain")
        with self.assertRaisesRegex(ValueError, "fresh empty"):
            subject.admit_application_profile("application-coreai27", Path("receipt"), "0" * 40, "prepare", self.evidence, self.derived)
        self.assertEqual(marker.read_text(), "retain")
        self.assertFalse(self.evidence.exists())
        self.assertFalse((self.root / "Config.xcconfig").exists())

    def test_original_project_check_precedes_config_creation(self):
        run = object.__new__(subject.Run)
        run.profile_admission = {"identity": {"profile": "application-coreai27"}}
        run.command = mock.Mock(side_effect=RuntimeError("project mismatch"))
        with self.assertRaisesRegex(RuntimeError, "project mismatch"):
            run.prepare()
        self.assertEqual(run.command.call_args.args[0], "project-check")
        self.assertFalse((self.root / "Config.xcconfig").exists())

    def test_optional_identity_cannot_bypass_admission_through_configure_simulator(self):
        for arguments in (["--profile", "application-coreai27"],
                          ["--profile-receipt", "receipt.json"],
                          ["--source-sha", "a" * 40]):
            with self.subTest(arguments=arguments), \
                    mock.patch.object(sys, "argv", ["run_cache_app_native.py", "--phase", "configure-simulator", *arguments]), \
                    mock.patch.object(subject, "ensure_original_config") as configure, \
                    mock.patch("sys.stderr"), self.assertRaises(SystemExit) as caught:
                subject.main()
            self.assertEqual(caught.exception.code, 2)
            configure.assert_not_called()
            self.assertFalse((self.root / "Config.xcconfig").exists())

    def test_admitted_prepare_retains_original_config_and_libffi_after_source_gates(self):
        for optional in (False, True):
            with self.subTest(optional=optional):
                events = []
                run = object.__new__(subject.Run)
                run.profile_admission = {"identity": {"profile": "application-coreai27"}} if optional else None

                def command(name, argv):
                    events.append(name)
                    if name == "libffi-artifacts":
                        self.assertEqual(argv, ["node", "Scripts/ExpoNativeAPI/prepare-ios-dependencies.mjs", "--libffi-only"])
                    if name == "resolve-packages":
                        raise RuntimeError("stop before native resolution")

                run.command = command
                with mock.patch.object(subject, "ensure_original_config", side_effect=lambda: events.append("original-config")), \
                        self.assertRaisesRegex(RuntimeError, "stop before native resolution"):
                    run.prepare()
                expected = [] if optional else ["manifest-check"]
                self.assertEqual(events, expected + ["project-check", "original-config", "libffi-artifacts", "resolve-packages"])
                self.assertFalse((self.root / "Config.xcconfig").exists())

    def test_changed_receipt_source_profile_or_cache_identity_blocks_test_before_descriptor_moves(self):
        identity = {"profile": "application-coreai27", "sourceSHA": "a" * 40,
                    "receiptSHA256": "b" * 64, "cacheInputSHA256": "c" * 64}
        (self.evidence / "prepare").mkdir(parents=True)
        run = object.__new__(subject.Run)
        run.evidence, run.derived = self.evidence, self.derived
        run.profile_admission = {"identity": identity}
        run.inventory = {"sourceFiles": {}}
        run.command = mock.Mock(side_effect=AssertionError("No native command may execute"))
        for key in identity:
            changed = dict(identity); changed[key] = "changed"
            (self.evidence / "prepare/receipt.json").write_text(json.dumps({
                "status": "PREPARED", "derivedData": str(self.derived), "applicationProfile": changed}))
            with self.subTest(field=key), self.assertRaisesRegex(RuntimeError, "identity changed"):
                run.test({"files": {}})
            run.command.assert_not_called()
            self.assertFalse(self.derived.exists())

    def test_canonical_provenance_is_a_preparation_input_and_lock_allowance_is_unchanged(self):
        name = "docs/agent-sdk/unified-package-manifest.json"
        self.assertNotEqual(subject.preparation_inputs({name: "old"}), subject.preparation_inputs({name: "new"}))
        for dependency in ("Scripts/ExpoNativeAPI/dependency-lock.json",
                           "Scripts/ExpoNativeAPI/prepare-ios-dependencies.mjs"):
            with self.subTest(dependency=dependency):
                self.assertNotEqual(subject.preparation_inputs({dependency: "old"}),
                                    subject.preparation_inputs({dependency: "new"}))
        lock = "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        before = {"sourceSHA": "same", "files": {lock: "old", name: "same"}}
        after_lock = {"sourceSHA": "same", "files": {lock: "new", name: "same"}}
        self.assertEqual(subject.compare_sources(before, after_lock, "prepare"), ([lock], [lock], False))
        self.assertEqual(subject.compare_sources(before, after_lock, "test"), ([lock], [lock], True))
        after_receipt = {"sourceSHA": "same", "files": {lock: "old", name: "changed"}}
        self.assertTrue(subject.compare_sources(before, after_receipt, "prepare")[2])


if __name__ == "__main__":
    unittest.main()
