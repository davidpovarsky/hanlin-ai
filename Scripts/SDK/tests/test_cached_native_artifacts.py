"""Real Git/sparse installer regressions; packaging fixtures are not native acceptance."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import shutil
import stat
import subprocess
import tempfile
import unittest
from unittest.mock import patch


SDK = Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location("cached_artifact_" + name, SDK / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


native, installer = load("native_artifacts"), load("install")


def tree(root):
    result = {}
    for path in [root, *sorted(root.rglob("*"))]:
        info = path.lstat()
        data = {"mode": stat.S_IMODE(info.st_mode), "kind": stat.S_IFMT(info.st_mode)}
        if path.is_symlink():
            data["link"] = os.readlink(path)
        elif path.is_file():
            data["sha256"] = native.digest(path)
        result[str(path.relative_to(root))] = data
    return result


class CachedLibffiFixture:
    """The five tracked metadata files and two ignored archives share a real Git tree."""
    def __init__(self, directory, directory_mode=None):
        self.sdk, self.cache = directory / "sdk", directory / "cache"
        self.sdk.mkdir()
        self.cache.mkdir()
        (self.sdk / ".gitignore").write_text("**/*.a\n/.hanlin-sdk/\n")
        for name in native.INPUTS:
            path = self.sdk / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("packaging regression input: " + name + "\n")
        self.destination = self.sdk / native.TARGETS["Libffi"]
        self.destination.mkdir(parents=True)
        libraries = []
        self.headers, self.binaries = [], []
        for identifier, simulator in (("ios-arm64", False), ("ios-arm64_x86_64-simulator", True)):
            headers = self.destination / identifier / "Headers"
            headers.mkdir(parents=True)
            for name in ("ffi.h", "ffitarget.h"):
                path = headers / name
                path.write_text("/* packaging-only original header: " + identifier + "/" + name + " */\n")
                self.headers.append(path)
            binary = headers.parent / "libffi.a"
            binary.write_bytes(b"!<arch>\npackaging-only-test-fixture; not a compiled native library\n")
            self.binaries.append(binary)
            libraries.append({"LibraryIdentifier": identifier, "LibraryPath": "libffi.a",
                "HeadersPath": "Headers", "SupportedPlatform": "ios", "SupportedArchitectures": ["arm64"],
                **({"SupportedPlatformVariant": "simulator"} if simulator else {})})
        self.metadata = self.destination / "Info.plist"
        self.metadata.write_bytes(plistlib.dumps({"AvailableLibraries": libraries}))
        if directory_mode is not None:
            self.destination.chmod(directory_mode)
        self.git("init", "--quiet")
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "Original tracked Libffi metadata packaging fixture")
        self.revision = self.git("rev-parse", "HEAD")
        # Only this temporary test catalog is marked published. No production
        # release, binary, catalog, receipt or source tree is replaced by a fixture.
        archive = directory / "Libffi.xcframework.zip"
        native.archive_paths(archive, [(self.destination, native.PurePosixPath("Libffi.xcframework"))])
        item = native.artifact_record("Libffi", archive, native.framework_libraries(self.destination, "Libffi"))
        identity = hashlib.sha256(json.dumps({"Libffi": item["checksum"]},
            sort_keys=True, separators=(",", ":")).encode()).hexdigest()
        tag = "sdk-native-v1-" + identity
        item["url"] = f"https://github.com/{native.REPOSITORY}/releases/download/{tag}/{item['archive']}"
        self.catalog = {"schemaVersion": 1, "state": "published", "repository": native.REPOSITORY,
            "sourceCommit": self.revision, "releaseTag": tag, "contentSHA256": identity,
            "requiredTargets": list(native.TARGETS), "artifacts": [item], "supportArtifacts": [],
            "inputSHA256": native.source_inputs(self.sdk)}
        self.archive = self.cache / (item["checksum"] + "-" + item["archive"])
        shutil.copyfile(archive, self.archive)
        self.archive_sha = native.digest(self.archive)
        self.original_tree = tree(self.destination)
        self.destination.rename(directory / "preserved-original-Libffi.xcframework")
        # Establish the real original installer receipt through an actual fresh
        # install, not by writing a receipt that claims installation happened.
        self.install()
        self.receipt = self.sdk / ".hanlin-sdk/native-artifacts-installed.json"
        self.receipt_bytes = self.receipt.read_bytes()

    def git(self, *arguments):
        return subprocess.check_output(["git", "-C", str(self.sdk), "-c", "user.name=SDK packaging control",
            "-c", "user.email=noreply@openai.com", *arguments], text=True, stderr=subprocess.PIPE).strip()

    def install(self):
        with patch.object(native.urllib.request, "urlopen", side_effect=AssertionError("unexpected network")):
            native.install(self.catalog, self.sdk, self.cache, ["Libffi"], False)

    def prune(self):
        # prepare_checkout performs the original ownership/status refresh before
        # sparse materialization; without that refresh Git can retain recently
        # reinstalled files whose index stat cache has not caught up yet.
        installer.verify_owned_changes(self.sdk, None)
        installer.reset_generated(self.sdk)
        installer.sparse_checkout(self.sdk, installer.BOOTSTRAP_PATTERNS, materialize=True)


class CachedNativeArtifactsTests(unittest.TestCase):
    def fixture(self, **options):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-cached-libffi-",
            dir=os.environ.get("HANLIN_SDK_TEST_ROOT"))
        self.addCleanup(temporary.cleanup)
        return CachedLibffiFixture(Path(temporary.name), **options)

    def assert_receipts_and_source_preserved(self, fixture):
        self.assertEqual(fixture.receipt.read_bytes(), fixture.receipt_bytes)
        self.assertEqual(fixture.git("rev-parse", "HEAD"), fixture.revision)
        self.assertEqual(native.digest(fixture.archive), fixture.archive_sha)

    def test_original_sparse_bootstrap_restores_five_tracked_files_and_two_header_directories(self):
        fixture = self.fixture()
        self.assertEqual(tree(fixture.destination), fixture.original_tree)
        self.assertEqual(len(fixture.git("ls-files", "--", native.TARGETS["Libffi"]).splitlines()), 5)
        fixture.prune()
        self.assertTrue(fixture.destination.is_dir())
        self.assertTrue(all(path.is_file() for path in fixture.binaries))
        self.assertFalse(fixture.metadata.exists())
        self.assertTrue(all(not path.exists() for path in fixture.headers))
        partial = tree(fixture.destination)
        missing = set(fixture.original_tree) - set(partial)
        self.assertEqual(missing, {"Info.plist", "ios-arm64/Headers", "ios-arm64/Headers/ffi.h",
            "ios-arm64/Headers/ffitarget.h", "ios-arm64_x86_64-simulator/Headers",
            "ios-arm64_x86_64-simulator/Headers/ffi.h", "ios-arm64_x86_64-simulator/Headers/ffitarget.h"})
        self.assert_receipts_and_source_preserved(fixture)
        fixture.install()
        self.assertEqual(tree(fixture.destination), fixture.original_tree)
        self.assert_receipts_and_source_preserved(fixture)

    def test_single_missing_header_is_restored_even_when_info_and_receipt_exist(self):
        fixture = self.fixture()
        fixture.headers[0].unlink()
        self.assertTrue(fixture.metadata.is_file())
        fixture.install()
        self.assertEqual(tree(fixture.destination), fixture.original_tree)
        self.assert_receipts_and_source_preserved(fixture)

    def test_complete_cached_tree_reuses_existing_members_and_preserves_extra_inputs(self):
        fixture = self.fixture()
        extra = fixture.destination / ".artifact-manifest.json"
        extra.write_text("retained original metadata outside this historical archive\n")
        before = tree(fixture.destination)
        identities = {str(p): (p.lstat().st_ino, p.lstat().st_mtime_ns)
            for p in [fixture.destination, *fixture.destination.rglob("*")]}
        with patch.object(native, "extract_verified", side_effect=AssertionError("complete tree must not be replaced")):
            fixture.install()
        self.assertEqual(tree(fixture.destination), before)
        self.assertEqual({str(p): (p.lstat().st_ino, p.lstat().st_mtime_ns)
            for p in [fixture.destination, *fixture.destination.rglob("*")]}, identities)
        self.assert_receipts_and_source_preserved(fixture)

    def test_modified_member_rejects_before_replacing_any_cached_bytes(self):
        for change in ("bytes", "permissions", "symlink"):
            with self.subTest(change=change):
                fixture = self.fixture()
                path = fixture.headers[0]
                if change == "bytes":
                    path.write_text("local modified header, preserve me\n")
                elif change == "permissions":
                    path.chmod(0o600)
                else:
                    path.unlink()
                    path.symlink_to("ffitarget.h")
                fixture.headers[-1].unlink()
                before = tree(fixture.destination)
                with self.assertRaisesRegex(ValueError, "member differs"):
                    fixture.install()
                self.assertEqual(tree(fixture.destination), before)
                self.assert_receipts_and_source_preserved(fixture)

    def test_partial_tree_with_additional_inputs_is_preserved_instead_of_discarded(self):
        for name in (".artifact-manifest.json", ".DS_Store", "original-extra.txt"):
            with self.subTest(name=name):
                fixture = self.fixture()
                fixture.headers[0].unlink()
                (fixture.destination / name).write_bytes(b"preserve extra input unchanged")
                before = tree(fixture.destination)
                with self.assertRaisesRegex(ValueError, "additional inputs"):
                    fixture.install()
                self.assertEqual(tree(fixture.destination), before)
                self.assert_receipts_and_source_preserved(fixture)

    def test_original_directory_permissions_survive_extract_and_cached_reuse(self):
        fixture = self.fixture(directory_mode=0o2750)
        self.assertEqual(stat.S_IMODE(fixture.destination.stat().st_mode), 0o2750)
        with patch.object(native, "extract_verified", side_effect=AssertionError("original mode is not an edit")):
            fixture.install()
        self.assertEqual(tree(fixture.destination), fixture.original_tree)
        self.assert_receipts_and_source_preserved(fixture)


if __name__ == "__main__":
    unittest.main()
