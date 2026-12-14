"""Exercise the SDK's original edit guard with real Git index flags.

These local fixtures need neither Swift nor native artifacts and do not claim
native consumer acceptance. Git status alone omits edits in flagged entries.
"""
import importlib.util
import json
import os
from pathlib import Path
import shlex
import stat
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "install.py"
spec = importlib.util.spec_from_file_location("sdk_install_index_flags", SCRIPT)
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


class SDKIndexFlagTests(unittest.TestCase):
    def fixture(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-sdk-index-flags-")
        self.addCleanup(temporary.cleanup)
        self.host = Path(temporary.name) / "host"
        self.root = self.host / "Vendor/HanlinSDK"
        self.root.mkdir(parents=True)
        originals = {
            "Package.swift": b"// committed full manifest\n",
            "docs/agent-sdk/unified-package-manifest.json": b"{}\n",
            "Sources/Original/Value.swift": b"// original host source\n",
            ".gitignore": b"/.hanlin-sdk/\n",
            ".gitattributes": b"*.swift text eol=lf\n",
        }
        for name, data in originals.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        self.git("init", "-b", "main")
        self.git("config", "user.name", "SDK test fixture")
        self.git("config", "user.email", "sdk-fixture@example.invalid")
        self.git("config", "core.filemode", "true")
        self.git("add", ".")
        self.git("commit", "-m", "Original selected SDK fixture")
        self.revision = self.git("rev-parse", "HEAD")
        self.git("remote", "add", "origin", str(self.root))
        (self.root / "Package.swift").write_text("// installer generated profile\n")
        (self.root / "docs/agent-sdk/unified-package-manifest.json").write_text(
            '{"products":["Original"]}\n')
        self.receipt = {"generatedSHA256": installer.generated_hashes(self.root)}
        installer.write_json(self.root / installer.RECEIPT, self.receipt)

    def git(self, *arguments):
        return subprocess.check_output(
            ["git", "-C", str(self.root), *arguments],
            text=True, stderr=subprocess.PIPE).rstrip("\n")

    def flag(self, name, flag):
        self.git("update-index", "--" + flag, "--", name)

    def test_hidden_source_content_edits_are_refused_without_changing_flags(self):
        for flag in ("assume-unchanged", "skip-worktree"):
            with self.subTest(flag=flag):
                self.fixture()
                name = "Sources/Original/Value.swift"
                self.flag(name, flag)
                path = self.root / name
                path.write_text("// user's source edit must survive\n")
                before = path.read_bytes()
                flags = self.git("ls-files", "-v", "--", name)
                self.assertNotIn(name, self.git("status", "--porcelain=v1"))
                with self.assertRaisesRegex(ValueError, "actual source edit"):
                    installer.verify_owned_changes(self.root, self.receipt)
                self.assertEqual(path.read_bytes(), before)
                self.assertEqual(self.git("ls-files", "-v", "--", name), flags)

    def test_hidden_generated_edit_is_not_reset_by_prepare_checkout(self):
        for flag in ("assume-unchanged", "skip-worktree"):
            with self.subTest(flag=flag):
                self.fixture()
                name = "Package.swift"
                self.flag(name, flag)
                path = self.root / name
                path.write_text("// user's profile edit must survive\n")
                before = path.read_bytes()
                flags = self.git("ls-files", "-v", "--", name)
                with self.assertRaisesRegex(ValueError, "edited outside the installer"):
                    installer.prepare_checkout(
                        self.host, {"revision": self.revision}, "Vendor/HanlinSDK",
                        repository=str(self.root))
                self.assertEqual(path.read_bytes(), before)
                self.assertEqual(self.git("ls-files", "-v", "--", name), flags)
                self.assertEqual(self.git("rev-parse", "HEAD"), self.revision)

    def test_clean_flagged_sources_and_exact_generated_profile_remain_accepted(self):
        for flag in ("assume-unchanged", "skip-worktree"):
            with self.subTest(flag=flag):
                self.fixture()
                names = ("Sources/Original/Value.swift", *installer.GENERATED)
                for name in names:
                    self.flag(name, flag)
                before = self.git("ls-files", "-v")
                installer.verify_owned_changes(self.root, self.receipt)
                self.assertEqual(self.git("ls-files", "-v"), before)
                self.assertEqual(installer.generated_hashes(self.root),
                                 self.receipt["generatedSHA256"])

    def test_legitimate_sparse_omission_remains_accepted(self):
        self.fixture()
        name = "Sources/Original/Value.swift"
        self.flag(name, "skip-worktree")
        (self.root / name).unlink()
        before = self.git("ls-files", "-v", "--", name)
        installer.verify_owned_changes(self.root, self.receipt)
        self.assertFalse((self.root / name).exists())
        self.assertEqual(self.git("ls-files", "-v", "--", name), before)

    def test_exact_generated_profile_can_be_prepared_with_either_index_flag(self):
        for flag in ("assume-unchanged", "skip-worktree"):
            with self.subTest(flag=flag):
                self.fixture()
                for name in installer.GENERATED:
                    self.flag(name, flag)
                root, receipt = installer.prepare_checkout(
                    self.host, {"revision": self.revision}, "Vendor/HanlinSDK",
                    repository=str(self.root))
                self.assertEqual(root, self.root)
                self.assertEqual(receipt, self.receipt)
                for name in installer.GENERATED:
                    self.assertEqual((root / name).read_text(),
                                     self.git("show", "HEAD:" + name) + "\n")


    def test_unavailable_revision_preserves_installed_profile_and_sources(self):
        self.fixture()
        installer.sparse_checkout(
            self.root,
            ["/.gitignore", "/.gitattributes", "/Package.swift",
             "/docs/agent-sdk/", "/Sources/Original/"],
            materialize=True)
        paths = (*installer.GENERATED, "Sources/Original/Value.swift",
                 installer.RECEIPT, ".git/info/sparse-checkout")
        before = {name: (self.root / name).read_bytes() for name in paths}
        flags = self.git("ls-files", "-v")

        with self.assertRaises(RuntimeError):
            installer.prepare_checkout(
                self.host, {"revision": "0" * 40}, "Vendor/HanlinSDK",
                repository=str(self.root))

        self.assertEqual(self.git("rev-parse", "HEAD"), self.revision)
        self.assertEqual(self.git("ls-files", "-v"), flags)
        for name, original in before.items():
            with self.subTest(path=name):
                self.assertTrue((self.root / name).is_file())
                self.assertEqual((self.root / name).read_bytes(), original)
        installer.verify_owned_changes(self.root, self.receipt)

    def test_preparation_fetches_new_revision_then_resets_owned_profile(self):
        self.fixture()
        origin = self.host.parent / "next-canonical-source"
        subprocess.run(
            ["git", "clone", "--no-hardlinks", str(self.root), str(origin)],
            check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)

        def origin_git(*arguments):
            return subprocess.check_output(
                ["git", "-C", str(origin), "-c", "user.name=SDK test fixture",
                 "-c", "user.email=sdk-fixture@example.invalid", *arguments],
                text=True, stderr=subprocess.PIPE).rstrip("\n")

        source = origin / "Sources/Original/Value.swift"
        source.write_text("// next canonical source\n")
        origin_git("add", str(source))
        origin_git("commit", "-m", "Next original SDK fixture")
        next_revision = origin_git("rev-parse", "HEAD")
        self.git("remote", "set-url", "origin", str(origin))
        self.assertFalse(installer.has_commit(self.root, next_revision))

        root, receipt = installer.prepare_checkout(
            self.host, {"revision": next_revision}, "Vendor/HanlinSDK",
            repository=str(origin))

        self.assertEqual(root, self.root)
        self.assertEqual(receipt, self.receipt)
        self.assertEqual(self.git("rev-parse", "HEAD"), next_revision)
        self.assertEqual(self.git("show", "HEAD:Sources/Original/Value.swift"),
                         "// next canonical source")
        for name in installer.GENERATED:
            self.assertEqual((root / name).read_text(),
                             self.git("show", "HEAD:" + name) + "\n")

    def test_unflagged_external_source_edit_still_blocks_preparation(self):
        self.fixture()
        path = self.root / "Sources/Original/Value.swift"
        path.write_text("// ordinary user edit\n")
        with self.assertRaisesRegex(ValueError, "actual source edit"):
            installer.prepare_checkout(
                self.host, {"revision": self.revision}, "Vendor/HanlinSDK",
                repository=str(self.root))
        self.assertEqual(path.read_text(), "// ordinary user edit\n")

    def test_git_filemode_false_remains_respected(self):
        self.fixture()
        self.git("config", "core.filemode", "false")
        name = "Sources/Original/Value.swift"
        self.flag(name, "assume-unchanged")
        (self.root / name).chmod(0o755)
        installer.verify_owned_changes(self.root, self.receipt)

    def test_assume_unchanged_deletion_is_refused(self):
        self.fixture()
        name = "Sources/Original/Value.swift"
        self.flag(name, "assume-unchanged")
        (self.root / name).unlink()
        with self.assertRaisesRegex(ValueError, "actual source edit"):
            installer.verify_owned_changes(self.root, self.receipt)
        self.assertFalse((self.root / name).exists())

    def test_flagged_executable_bit_change_is_refused_when_git_tracks_modes(self):
        self.fixture()
        name = "Sources/Original/Value.swift"
        self.flag(name, "assume-unchanged")
        (self.root / name).chmod(0o755)
        with self.assertRaisesRegex(ValueError, "actual source edit"):
            installer.verify_owned_changes(self.root, self.receipt)
        self.assertTrue((self.root / name).stat().st_mode & 0o111)

    def test_hidden_owner_execute_removal_is_refused(self):
        for flag in ("assume-unchanged", "skip-worktree"):
            with self.subTest(flag=flag):
                self.fixture()
                name = "Sources/Original/Value.swift"
                path = self.root / name
                path.chmod(0o755)
                self.git("add", name)
                self.git("commit", "-m", "Original executable source")
                self.flag(name, flag)
                path.chmod(0o655)
                before = self.git("ls-files", "-v", "--", name)
                with self.assertRaisesRegex(ValueError, "actual source edit"):
                    installer.verify_owned_changes(self.root, self.receipt)
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o655)
                self.assertEqual(self.git("ls-files", "-v", "--", name), before)

    def test_nonowner_execute_bits_follow_git_filemode_semantics(self):
        for flag in ("assume-unchanged", "skip-worktree"):
            with self.subTest(flag=flag):
                self.fixture()
                name = "Sources/Original/Value.swift"
                path = self.root / name
                self.flag(name, flag)
                path.chmod(0o655)
                before = self.git("ls-files", "-v", "--", name)
                installer.verify_owned_changes(self.root, self.receipt)
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o655)
                self.assertEqual(self.git("ls-files", "-v", "--", name), before)

    def test_external_filters_are_refused_before_status_or_hashing(self):
        cases = ((None, "clean", "sdk-test"),
                 ("assume-unchanged", "clean", "sdk-test"),
                 ("skip-worktree", "process", "sdk-test"),
                 ("skip-worktree", "clean", "unspecified"))
        for flag, kind, driver in cases:
            with self.subTest(flag=flag, kind=kind, driver=driver):
                self.fixture()
                name = "Sources/Original/Value.swift"
                path = self.root / name
                marker = self.root / ".git/filter-ran"
                script = self.root / ".git/filter-probe.py"
                script.write_text(
                    "from pathlib import Path\nimport sys\n"
                    "Path('.git/filter-ran').write_text('invoked')\n"
                    "if len(sys.argv) > 1: sys.exit(1)\n"
                    "sys.stdout.buffer.write(sys.stdin.buffer.read())\n")
                command = [sys.executable, str(script)]
                if kind == "process":
                    command.append("exit-before-handshake")
                if flag:
                    self.flag(name, flag)
                self.git("config", f"filter.{driver}.{kind}", shlex.join(command))
                (self.root / ".git/info/attributes").write_text(f"{name} filter={driver}\n")
                path.write_text("// preserve user's filtered source edit\n")
                self.assertFalse(marker.exists(), "Fixture setup must not execute the filter")
                before = path.read_bytes()
                index = (self.root / ".git/index").read_bytes()
                error = None
                try:
                    installer.verify_owned_changes(self.root, self.receipt)
                except Exception as caught:
                    error = caught
                self.assertFalse(marker.exists(), "The edit guard must not execute the filter")
                self.assertIsInstance(error, ValueError)
                self.assertIn("external Git filter", str(error))
                self.assertEqual(path.read_bytes(), before)
                self.assertEqual((self.root / ".git/index").read_bytes(), index)

    def test_cr_filenames_keep_materialized_hidden_edits_visible(self):
        for flag in ("assume-unchanged", "skip-worktree"):
            for separator in ("\r", "\r\n"):
                with self.subTest(flag=flag, separator=repr(separator)):
                    self.fixture()
                    name = "Sources/Original/Value" + separator + "Name.swift"
                    path = self.root / name
                    path.write_text("// original source\n")
                    self.git("add", name)
                    self.git("commit", "-m", "Original control-character filename")
                    self.flag(name, flag)
                    installer.verify_owned_changes(self.root, self.receipt)
                    path.write_text("// user's edit in the exact filename\n")
                    before = path.read_bytes()
                    flags = self.git("ls-files", "-v", "--", name)
                    with self.assertRaisesRegex(ValueError, "actual source edit"):
                        installer.verify_owned_changes(self.root, self.receipt)
                    self.assertEqual(path.read_bytes(), before)
                    self.assertEqual(self.git("ls-files", "-v", "--", name), flags)

    def test_git_normalized_line_endings_do_not_look_like_source_edits(self):
        self.fixture()
        name = "Sources/Original/Value.swift"
        self.flag(name, "assume-unchanged")
        path = self.root / name
        path.write_bytes(path.read_bytes().replace(b"\n", b"\r\n"))
        before = path.read_bytes()
        installer.verify_owned_changes(self.root, self.receipt)
        self.assertEqual(path.read_bytes(), before)

    def test_flagged_symlink_target_change_is_refused(self):
        self.fixture()
        name = "Sources/Original/Current.swift"
        path = self.root / name
        path.symlink_to("Value.swift")
        self.git("add", name)
        self.git("commit", "-m", "Original source symlink")
        self.flag(name, "assume-unchanged")
        path.unlink()
        path.symlink_to("../../missing.swift")
        with self.assertRaisesRegex(ValueError, "actual source edit"):
            installer.verify_owned_changes(self.root, self.receipt)
        self.assertEqual(os.readlink(path), "../../missing.swift")

    def test_git_symlinks_false_keeps_literal_target_files_and_refuses_edits(self):
        self.fixture()
        name = "Sources/Original/Current.swift"
        path = self.root / name
        path.symlink_to("Value.swift")
        self.git("add", name)
        self.git("commit", "-m", "Original source symlink")
        self.git("config", "core.symlinks", "false")
        path.unlink()
        path.write_text("Value.swift")
        self.flag(name, "assume-unchanged")
        installer.verify_owned_changes(self.root, self.receipt)
        self.assertEqual(path.read_text(), "Value.swift")
        path.write_text("Another.swift")
        with self.assertRaisesRegex(ValueError, "actual source edit"):
            installer.verify_owned_changes(self.root, self.receipt)
        self.assertEqual(path.read_text(), "Another.swift")

    def test_generated_file_replaced_by_identical_symlink_is_preserved(self):
        self.fixture()
        path = self.root / "Package.swift"
        original = path.read_bytes()
        target = self.host / "UserProfile.swift"
        target.write_bytes(original)
        self.flag("Package.swift", "assume-unchanged")
        path.unlink()
        path.symlink_to(target)
        with self.assertRaisesRegex(ValueError, "edited outside the installer"):
            installer.prepare_checkout(
                self.host, {"revision": self.revision}, "Vendor/HanlinSDK",
                repository=str(self.root))
        self.assertTrue(path.is_symlink())
        self.assertEqual(target.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
