#!/usr/bin/env python3
"""Focused source-admission controls; no installer, Swift, resolver or native run.

Each fixture uses real Git/index/filesystem operations and the authenticated
original installer's PURE functions/catalog parser. Only its external execution
boundary is replaced. Tiny native members are explicitly constructed fixtures.
"""
import copy
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("application_guard", HERE / "hanlin_application_source.py")
app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(app)


def command(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], check=True,
                          stdin=subprocess.DEVNULL, timeout=30,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          env={**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_NO_LAZY_FETCH": "1"}).stdout


def commit(root, message="fixture"):
    command(root, "-c", "user.name=Source Fixture", "-c", "user.email=fixture@localhost",
            "commit", "--quiet", "-m", message)


def write(root, name, body):
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(body if isinstance(body, bytes) else body.encode())
    return path


class ApplicationSourceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source = os.environ.get("HANLIN_APPLICATION_TEST_SOURCE")
        if not source:
            raise RuntimeError("Set HANLIN_APPLICATION_TEST_SOURCE to the existing original Hanlin repository; no fetch occurs")
        cls.actual = json.loads((HERE / "hanlin-application-source.inputs.json").read_bytes())
        cls.original_source = Path(source).resolve(strict=True)
        app.verify_source(cls.original_source, cls.actual)
        revision = cls.actual["revision"]
        names = set(app.source_rows(cls.actual)) | set(cls.actual["manifestInputs"])
        cls.original_bytes = {name: app.git(cls.original_source, "show", revision + ":" + name) for name in names}
        cls.original_default = json.loads(app.git(cls.original_source, "show", revision + ":" + app.GENERATED[1]))
        cls.tools = tempfile.TemporaryDirectory(prefix="maktabah-original-pure-tools-")
        root = Path(cls.tools.name)
        for name in app.BOOTSTRAP:
            write(root, name, cls.original_bytes[name])
        cls.original = app.original_module(root / app.BOOTSTRAP[0], "fixture_original_installer")
        cls.native = cls.original.native_artifact_tools()
        cls.catalog = cls.native.load_catalog(write(root, app.CATALOG, cls.original_bytes[app.CATALOG]))
        artifact_source = os.environ.get("HANLIN_APPLICATION_WIDGET_SOURCE")
        if not artifact_source:
            raise RuntimeError("Set HANLIN_APPLICATION_WIDGET_SOURCE to the existing shared original widget qualification; no fetch occurs")
        artifact_root = Path(artifact_source).resolve(strict=True)
        proof_raw = (artifact_root / "ORIGINAL-WIDGET-ARCHIVE-QUALIFICATION.json").read_bytes()
        expected = cls.actual["profileQualification"]["nativePreparedSourceQualification"]
        if app.digest(proof_raw) != expected["bindingSHA256"]:
            raise AssertionError("Original shared widget qualification identity differs")
        proof = json.loads(proof_raw)
        archive = (artifact_root / proof["archive"]["filename"]).read_bytes()
        if len(archive) != expected["archiveBytes"] or app.digest(archive) != expected["archiveSHA256"]:
            raise AssertionError("Original shared widget archive identity differs")
        if set(proof["preparedSourceFiles"]) != cls.native.PREPARED_WIDGET_FILES:
            raise AssertionError("Original shared widget source inventory differs")
        with zipfile.ZipFile(io.BytesIO(archive)) as packed:
            cls.original_widget_bytes = {
                name: packed.read(row["archiveMember"]) for name, row in proof["preparedSourceFiles"].items()}
        if {name: app.digest(body) for name, body in cls.original_widget_bytes.items()} != expected["filesSHA256"]:
            raise AssertionError("Original shared widget payload hashes differ")

    @classmethod
    def tearDownClass(cls):
        cls.tools.cleanup()

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="maktabah-application-guard-")
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.host = self.base / "host"
        self.host.mkdir()
        command(self.host, "init", "--quiet")
        self.sdk = self.host / app.DESTINATION
        self.sdk.mkdir(parents=True)
        command(self.sdk, "init", "--quiet")
        command(self.sdk, "remote", "add", "origin", app.REPOSITORY)
        for name, body in self.original_bytes.items():
            write(self.sdk, name, body)
        write(self.sdk, ".gitignore", "/.hanlin-sdk/\n/.build/\n/.swiftpm/\n")
        write(self.sdk, "Sources/Fixture/Source.swift", "// original source fixture\n")
        write(self.sdk, "Sources/Fixture/tool.sh", "#!/bin/sh\nexit 0\n")
        (self.sdk / "Sources/Fixture/tool.sh").chmod(0o755)
        for name in self.native.PREPARED_WIDGET_FILES:
            write(self.sdk, name, "Original tracked resource fixture; no native credit\n")
        metadata = copy.deepcopy(self.original_default)
        metadata["applicationSourceCount"] = 8
        write(self.sdk, app.GENERATED[0], "// original fixture DEFAULT; never Swift compiled\n")
        write(self.sdk, app.GENERATED[1], json.dumps(metadata, sort_keys=True))
        command(self.sdk, "add", ".")
        commit(self.sdk)
        self.contract = copy.deepcopy(self.actual)
        self.contract["revision"] = command(self.sdk, "rev-parse", "HEAD").decode().strip()
        self.contract["tree"] = command(self.sdk, "rev-parse", "HEAD^{tree}").decode().strip()
        self.contract["applicationSourceCount"] = 8
        managed_name = "ExpoUI"  # The original support closure owns prepared widget resources.
        artifact = next(item for item in self.catalog["artifacts"] if item["target"] == managed_name)
        self.description = {
            "name": "HanlinSDK",
            "packageKind": {"root": [str(self.sdk)]},
            "products": [{"name": name, "targets": ["AI_Hanlin"]} for name in app.PRODUCTS],
            "targets": [
                {"name": "AI_Hanlin", "type": "regular", "path": "AI_HLY", "settings": []},
                {"name": "Fixture", "type": "regular", "path": "Sources/Fixture", "settings": []},
                {"name": managed_name, "type": "binary", "path": artifact["installPath"]},
                {"name": "RemoteFixture", "type": "binary", "url": "https://example.invalid/fixture.zip", "checksum": "a" * 64},
            ],
        }
        selected = copy.deepcopy(metadata)
        selected.update(selectedProducts=list(app.PRODUCTS), products=list(app.PRODUCTS), targets=4,
                        applicationModule="AI_Hanlin", localPackageEdgesRemaining=0)
        write(self.sdk, app.GENERATED[0], "// qualified fixture profile14; never Swift compiled\n")
        write(self.sdk, app.GENERATED[1], json.dumps(selected, sort_keys=True))
        profile = self.contract["profileQualification"]
        profile.update(status="QUALIFIED_ORIGINAL_GENERATOR",
                       sourceRevision=self.contract["revision"], sourceTree=self.contract["tree"],
                       description=self.description,
                       descriptionSHA256=app.digest(json.dumps(self.description, sort_keys=True, separators=(",", ":")).encode()),
                       originalDescriptionSHA256=app.digest(json.dumps(self.description, indent=2).encode()),
                       targetCount=4, receiptSHA256=app.digest(b"constructed graph fixture"),
                       generatedSHA256={name: app.digest((self.sdk / name).read_bytes()) for name in app.GENERATED},
                       binaryTargets=[item for item in self.description["targets"] if item["type"] == "binary"],
                       managedNativeTargets=[managed_name],
                       sourcePaths=self.original.selected_source_paths(self.sdk, self.description))
        profile["nativePreparedSourceQualification"].update(
            sourceRevision=self.contract["revision"], sourceTree=self.contract["tree"])
        self.receipt = {
            "state": "installed", "packageName": "HanlinSDK", "hostRelativePath": app.DESTINATION,
            "revision": self.contract["revision"], "products": list(app.PRODUCTS),
            "generatedSHA256": profile["generatedSHA256"],
            "sourcePaths": profile["sourcePaths"],
            "sparsePatterns": self.original.source_patterns(profile["sourcePaths"]),
            "binaryTargets": [item["name"] for item in profile["binaryTargets"]],
            "managedNativeTargets": profile["managedNativeTargets"],
        }
        paths = {}
        for record in self.native.selected_records(self.catalog, profile["managedNativeTargets"], True):
            names = [record["installPath"]] if record["kind"] == "xcframework" else record["installPaths"]
            for name in names:
                paths[name] = record["checksum"]
                write(self.sdk, name + "/fixture-member", b"CONSTRUCTED NATIVE FIXTURE; NO NATIVE CREDIT\n")
        write(self.sdk, app.INSTALLATION, json.dumps(self.receipt, sort_keys=True))
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps({"paths": paths}, sort_keys=True))
        write(self.host, ".gitignore", "/" + app.DESTINATION + "/\n")
        self.prepare_native_widget_fixture()
        self.commit_contract()
        self.seal_marker()

    def commit_contract(self):
        write(self.host, app.CONTRACT, json.dumps(self.contract, sort_keys=True))
        command(self.host, "add", ".gitignore", app.CONTRACT)
        command(self.host, "update-index", "--add", "--cacheinfo",
                "160000," + self.contract["revision"] + "," + app.DESTINATION)
        commit(self.host)

    def inspect(self):
        raw = (self.host / app.CONTRACT).read_bytes()
        return app.inspect_application(self.host, self.contract, raw,
                                       Path(self.tools.name) / app.BOOTSTRAP[0], self.base / "unused-lock",
                                       self.original, self.native)

    def seal_marker(self):
        with patch.object(app, "invoke_original", return_value=self.receipt):
            result = self.inspect()
        write(self.sdk, app.MARKER, json.dumps(result, indent=2, sort_keys=True))

    def check(self):
        return app.prepare_application(self.host, self.contract["revision"], check=True)

    def rejected_before_original(self, action, pattern):
        with patch.object(app, "invoke_original", side_effect=AssertionError("original execution must not be reached")) as invoke:
            with self.assertRaisesRegex((ValueError, FileNotFoundError), pattern):
                action()
            invoke.assert_not_called()

    def test_real_public_contract_source_closure_without_execution(self):
        actual_host = self.base / "actual-contract-host"
        actual_host.mkdir()
        command(actual_host, "init", "--quiet")
        write(actual_host, app.CONTRACT, json.dumps(self.actual))
        command(actual_host, "add", ".")
        commit(actual_host)
        with patch.object(app, "invoke_original", side_effect=AssertionError("no execution")) as invoke:
            result = app.prepare_application(actual_host, self.actual["revision"],
                                             source=self.original_source, contract_only=True)
            self.assertEqual(result["manifestInputCount"], 22)
            self.assertEqual(result["verifiedSourceFiles"], 34)
            self.assertEqual(result["profileStatus"], self.actual["profileQualification"]["status"])
            self.assertFalse(result["materializationExecuted"])
            invoke.assert_not_called()

    def test_pending_profile_blocks_before_destination_or_execution(self):
        self.contract["profileQualification"]["status"] = "PENDING_ORIGINAL_GENERATOR"
        for key in app.PROFILE_FIELDS:
            self.contract["profileQualification"][key] = None
        self.commit_contract()
        before = command(self.host, "ls-files", "--stage", "-z")
        self.rejected_before_original(self.check, "pending")
        self.assertEqual(command(self.host, "ls-files", "--stage", "-z"), before)

    def test_existing_managed_checkout_uses_only_original_check(self):
        with patch.object(app, "invoke_original", return_value=self.receipt) as invoke:
            result = self.check()
            self.assertEqual(result["acceptance"], "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY")
            self.assertFalse(result["originalAppAdmission"])
            invoke.assert_called_once()
            self.assertTrue(invoke.call_args.kwargs["check"])

    def test_real_git_file_is_authenticated_without_conversion(self):
        git_directory = self.base / "sdk-git"
        (self.sdk / ".git").rename(git_directory)
        (self.sdk / ".git").write_text("gitdir: " + str(git_directory) + "\n")
        before = (self.sdk / ".git").read_bytes()
        with patch.object(app, "invoke_original", return_value=self.receipt):
            self.check()
        self.assertEqual((self.sdk / ".git").read_bytes(), before)
        self.assertTrue((self.sdk / ".git").is_file())

    def test_legacy_gitlink_is_preserved_and_refused(self):
        old = "9bcdecfc829d446a773a78b249e894e204b1bcaa"
        command(self.host, "update-index", "--cacheinfo", "160000," + old + "," + app.DESTINATION)
        commit(self.host, "legacy fixture")
        before = command(self.host, "ls-files", "--stage", "-z")
        self.rejected_before_original(self.check, "gitlink")
        self.assertEqual(command(self.host, "ls-files", "--stage", "-z"), before)

    def test_staged_gitlink_is_refused_without_rewriting(self):
        command(self.host, "update-index", "--cacheinfo", "160000," + "1" * 40 + "," + app.DESTINATION)
        before = command(self.host, "ls-files", "--stage", "-z")
        self.rejected_before_original(self.check, "gitlink")
        self.assertEqual(command(self.host, "ls-files", "--stage", "-z"), before)

    def test_tracked_gitlink_with_committed_ignore_is_admitted(self):
        self.assertNotEqual(subprocess.run(["git", "-C", str(self.host), "check-ignore", "--quiet",
                                           "--", app.DESTINATION + "/"], capture_output=True).returncode, 0)
        self.assertEqual(app.parent_destination_guard(self.host, self.contract), self.sdk)

    def test_missing_ignore_rule_is_not_added(self):
        write(self.host, ".gitignore", "# preserve original host\n")
        command(self.host, "add", ".gitignore")
        commit(self.host)
        self.rejected_before_original(self.check, "ignore line")
        self.assertEqual((self.host / ".gitignore").read_text(), "# preserve original host\n")

    def test_unmanaged_destination_is_never_relabelled(self):
        (self.sdk / app.MARKER).unlink()
        before = (self.sdk / app.INSTALLATION).read_bytes()
        self.rejected_before_original(self.check, "Unmanaged/interrupted")
        self.assertEqual((self.sdk / app.INSTALLATION).read_bytes(), before)
        self.assertFalse((self.sdk / app.MARKER).exists())

    def test_wrong_origin_and_parent_repository_are_rejected(self):
        command(self.sdk, "remote", "set-url", "origin", "https://example.invalid/wrong.git")
        self.rejected_before_original(self.check, "canonical")
        command(self.sdk, "remote", "set-url", "origin", app.REPOSITORY)
        (self.sdk / ".git").rename(self.base / "hidden-git")
        self.rejected_before_original(self.check, "Unmanaged")

    def test_hidden_source_edit_is_caught_by_actual_blob(self):
        path = "Sources/Fixture/Source.swift"
        command(self.sdk, "update-index", "--assume-unchanged", path)
        write(self.sdk, path, "// altered while status suppresses it\n")
        self.assertNotIn(path.encode(), command(self.sdk, "status", "--porcelain"))
        self.rejected_before_original(self.check, "physical source bytes")

    def test_missing_skip_worktree_source_is_caught(self):
        path = "Sources/Fixture/Source.swift"
        command(self.sdk, "update-index", "--skip-worktree", path)
        (self.sdk / path).unlink()
        self.rejected_before_original(self.check, "inventory is missing")

    def test_source_executable_mode_is_checked_independently(self):
        path = "Sources/Fixture/tool.sh"
        command(self.sdk, "update-index", "--assume-unchanged", path)
        (self.sdk / path).chmod(0o644)
        self.rejected_before_original(self.check, "mode/type")

    def test_staged_source_blob_cannot_be_hidden_by_matching_worktree(self):
        path = "Sources/Fixture/Source.swift"
        changed = command(self.sdk, "hash-object", "-w", "--stdin")  # empty blob is a distinct actual Git object
        command(self.sdk, "update-index", "--cacheinfo", "100644," + changed.decode().strip() + "," + path)
        self.rejected_before_original(self.check, "index differs")

    def test_self_consistent_generated_receipt_forgery_is_rejected(self):
        write(self.sdk, app.GENERATED[0], "// forged graph paired with forged receipt\n")
        forged = copy.deepcopy(self.receipt)
        forged["generatedSHA256"][app.GENERATED[0]] = app.digest((self.sdk / app.GENERATED[0]).read_bytes())
        write(self.sdk, app.INSTALLATION, json.dumps(forged))
        write(self.sdk, app.MARKER, "{}")
        self.rejected_before_original(self.check, "independently qualified")

    def test_native_empty_set_cannot_disable_original_validation(self):
        for field in ("managedNativeTargets", "binaryTargets"):
            with self.subTest(field=field):
                forged = copy.deepcopy(self.receipt)
                forged[field] = []
                write(self.sdk, app.INSTALLATION, json.dumps(forged))
                self.rejected_before_original(self.check, "qualified source/native")
        write(self.sdk, app.INSTALLATION, json.dumps(self.receipt))

    def test_source_paths_cannot_be_shortened_in_receipt(self):
        forged = copy.deepcopy(self.receipt)
        forged["sourcePaths"] = []
        write(self.sdk, app.INSTALLATION, json.dumps(forged))
        self.rejected_before_original(self.check, "qualified source/native")

    def test_forged_native_support_receipt_is_rejected(self):
        forged = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        header = next(row for row in self.catalog["supportArtifacts"]
                      if row["target"] == "HanlinExpoHeaderSupport")
        del forged["paths"][header["installPaths"][0]]
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(forged))
        self.rejected_before_original(self.check, "native/support receipt")

    def test_native_member_change_breaks_retained_inventory(self):
        paths = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())["paths"]
        path = next(iter(paths)) + "/fixture-member"
        write(self.sdk, path, b"changed native fixture")
        with patch.object(app, "invoke_original", return_value=self.receipt):
            with self.assertRaisesRegex(ValueError, "retained full inventory"):
                self.check()

    def test_native_mutation_during_original_check_is_rejected(self):
        paths = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())["paths"]
        path = next(iter(paths)) + "/fixture-member"
        def checked(*args, **kwargs):
            write(self.sdk, path, b"changed during check")
            return self.receipt
        with patch.object(app, "invoke_original", side_effect=checked):
            with self.assertRaisesRegex(ValueError, "changed during original validation"):
                self.check()

    def test_untracked_source_and_escaping_symlink_are_rejected(self):
        path = write(self.sdk, "Sources/Fixture/injected.swift", "// unexpected\n")
        self.rejected_before_original(self.check, "Unexpected untracked")
        path.unlink()
        path.symlink_to(self.host / ".gitignore")
        self.rejected_before_original(self.check, "escapes")

    def test_contract_tampering_is_not_an_application_admission(self):
        raw = (self.host / app.CONTRACT).read_bytes()
        (self.host / app.CONTRACT).write_bytes(raw + b" ")
        self.rejected_before_original(self.check, "committed host input")

    def test_original_failure_propagates_without_rewriting_marker(self):
        marker = (self.sdk / app.MARKER).read_bytes()
        with patch.object(app, "invoke_original", side_effect=subprocess.CalledProcessError(7, ["original", "--check"])):
            with self.assertRaises(subprocess.CalledProcessError):
                self.check()
        self.assertEqual((self.sdk / app.MARKER).read_bytes(), marker)

    def test_partial_original_install_is_retained_without_completion_marker(self):
        source = self.base / "original-source"
        self.sdk.rename(source)
        def failed(installer, root, lock, cache, *, check):
            self.assertFalse(check)
            write(root / app.DESTINATION, app.INSTALLATION, b'{"state":"profile-generated"}\n')
            raise subprocess.CalledProcessError(9, ["original", "install"])
        with patch.object(app, "invoke_original", side_effect=failed):
            with self.assertRaises(subprocess.CalledProcessError):
                app.prepare_application(self.host, self.contract["revision"], source=source, cache=self.base / "cache")
        self.assertEqual((self.sdk / app.INSTALLATION).read_bytes(), b'{"state":"profile-generated"}\n')
        self.assertFalse((self.sdk / app.MARKER).exists())


    def prepare_native_widget_fixture(self):
        # Reuse only the existing checksum-verified original archive's five
        # payloads as temporary fixture data. No installer or native code runs.
        placeholder = self.sdk / self.native.WIDGET_RUNTIME_ROOT / "fixture-member"
        if placeholder.exists():
            placeholder.unlink()
        for name, body in self.original_widget_bytes.items():
            write(self.sdk, name, body)
        receipt = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        receipt["preparedSourceSHA256"] = self.native.widget_source_hashes(self.sdk)
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(receipt, sort_keys=True))
        return receipt["preparedSourceSHA256"]

    def test_exact_original_native_prepared_resources_are_admitted(self):
        owned = self.prepare_native_widget_fixture()
        self.assertEqual(set(owned), self.native.PREPARED_WIDGET_FILES)
        with patch.object(app, "invoke_original", return_value=self.receipt) as invoke:
            result = self.inspect()
        self.assertEqual(result["nativeManagedSourceSHA256"], owned)
        self.assertEqual({name: result["inventory"][name]["sha256"] for name in owned}, owned)
        self.assertFalse(result["nativeAcceptance"])
        invoke.assert_called_once()
        self.assertTrue(invoke.call_args.kwargs["check"])

    def test_altered_native_prepared_resource_is_denied_before_original_check(self):
        self.prepare_native_widget_fixture()
        name = sorted(self.native.PREPARED_WIDGET_FILES)[0]
        write(self.sdk, name, "Changed after the original recorded hash\n")
        self.rejected_before_original(self.inspect, "Managed native source output")

    def test_native_prepared_receipt_cannot_admit_an_arbitrary_tracked_source(self):
        self.prepare_native_widget_fixture()
        name = "Sources/Fixture/Source.swift"
        write(self.sdk, name, "// unauthorized source substitute\n")
        receipt = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        receipt["preparedSourceSHA256"][name] = app.digest((self.sdk / name).read_bytes())
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(receipt, sort_keys=True))
        self.rejected_before_original(self.inspect, "Managed native source output")

    def test_native_prepared_resources_require_the_selected_original_support_owner(self):
        self.prepare_native_widget_fixture()
        # This genuine original target owns header support, not widget support.
        target = next(row for row in self.catalog["artifacts"] if row["target"] == "ReactNativeHeaders")
        self.description["targets"][2] = {
            "name": target["target"], "type": "binary", "path": target["installPath"]}
        profile = self.contract["profileQualification"]
        profile["descriptionSHA256"] = app.digest(
            json.dumps(self.description, sort_keys=True, separators=(",", ":")).encode())
        profile["originalDescriptionSHA256"] = app.digest(json.dumps(self.description, indent=2).encode())
        profile["binaryTargets"] = [row for row in self.description["targets"] if row["type"] == "binary"]
        profile["managedNativeTargets"] = [target["target"]]
        self.receipt["binaryTargets"] = [row["name"] for row in profile["binaryTargets"]]
        self.receipt["managedNativeTargets"] = profile["managedNativeTargets"]
        write(self.sdk, app.INSTALLATION, json.dumps(self.receipt, sort_keys=True))
        self.rejected_before_original(self.inspect, "no selected original support owner")


    def test_paired_prepared_resource_and_mutable_receipt_edit_is_denied(self):
        self.prepare_native_widget_fixture()
        name = sorted(self.native.PREPARED_WIDGET_FILES)[0]
        write(self.sdk, name, "Paired mutation outside the immutable published artifact\n")
        receipt = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        receipt["preparedSourceSHA256"] = self.native.widget_source_hashes(self.sdk)
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(receipt, sort_keys=True))
        self.rejected_before_original(self.inspect, "immutable published")

    def test_skip_worktree_selected_blob_cannot_be_replaced_by_a_directory(self):
        name = "Sources/Fixture/Source.swift"
        command(self.sdk, "update-index", "--skip-worktree", "--", name)
        (self.sdk / name).unlink()
        (self.sdk / name).mkdir()
        self.assertEqual(command(self.sdk, "status", "--porcelain", "--", name), b"")
        self.rejected_before_original(self.inspect, "directory")


    def test_missing_or_wrong_native_archive_qualification_blocks_fresh_installation(self):
        source = self.base / "original-source"
        self.sdk.rename(source)
        original = copy.deepcopy(self.contract["profileQualification"]["nativePreparedSourceQualification"])
        for missing in (True, False):
            with self.subTest(missing=missing):
                qualification = None if missing else {**original, "archiveSHA256": "f" * 64}
                self.contract["profileQualification"]["nativePreparedSourceQualification"] = qualification
                self.commit_contract()
                self.rejected_before_original(
                    lambda: app.prepare_application(self.host, self.contract["revision"],
                        source=source, cache=self.base / "unused-cache"),
                    "qualification")
                self.assertFalse(self.sdk.exists())


class LegacyEntrypointTests(unittest.TestCase):
    def test_legacy_verify_and_initialize_callables_stay_on_original_route(self):
        spec = importlib.util.spec_from_file_location("original_preparer", HERE / "prepare-hanlin-sdk.py")
        legacy = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(legacy)
        with tempfile.TemporaryDirectory() as temporary:
            for verify_only in (False, True):
                with self.subTest(verify_only=verify_only):
                    output = Path(temporary) / ("verify.json" if verify_only else "initialize.json")
                    arguments = ["prepare-hanlin-sdk.py", "--sha", "a" * 40, "--output", str(output)]
                    if verify_only:
                        arguments.append("--verify-only")
                    proof = {"sha": "a" * 40, "git_blobs": {"original": "b" * 40}}
                    with patch.object(sys, "argv", arguments), patch.object(legacy, "verify", return_value=proof) as verify, patch.object(legacy, "initialize", return_value=proof) as initialize:
                        legacy.main()
                    (verify if verify_only else initialize).assert_called_once_with("a" * 40)
                    (initialize if verify_only else verify).assert_not_called()
                    self.assertEqual(json.loads(output.read_bytes()), proof)


if __name__ == "__main__":
    unittest.main(verbosity=2)
