"""Admission failures use real private Git trees; no Apple build or fake provider."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
import generate_manifest as generator
import materialize_application_profile as subject


class ProfileGraphTests(unittest.TestCase):
    def test_unknown_or_partial_application_profile_rejects_before_manifest_execution(self):
        with mock.patch.object(generator, "get_manifests") as read:
            with self.assertRaisesRegex(ValueError, "Unknown"):
                generator.generate(profile="unrecorded")
            with self.assertRaisesRegex(ValueError, "complete original graph"):
                generator.generate(["HanlinApplication"], profile=subject.PROFILE)
            read.assert_not_called()

    def test_generator_and_admission_share_exact_optional_contract(self):
        self.assertIsNone(generator.profile_definition("default"))
        self.assertEqual(generator.profile_definition(subject.PROFILE), subject.profile_definition())

    def graph(self):
        return {"platforms": [{"platformName": "ios", "version": "27.0"},
                              {"platformName": "macos", "version": "27.0"}],
                "targets": [
                    {"name": "AI_Hanlin", "dependencies": [{"byName": ["HanlinCoreAI", None]}]},
                    {"name": "HanlinCoreAI", "dependencies": [
                        {"byName": ["HanlinAgentCore", None]}, {"byName": ["HanlinChatCore", None]}]},
                    {"name": "HanlinAgentCore"}, {"name": "HanlinChatCore"}],
                "dependencies": [{"sourceControl": [{"identity": "coreai-models",
                    "location": {"remote": [{"urlString": subject.COREAI_URL}]},
                    "requirement": {"revision": [subject.COREAI_REVISION]}}]}]}

    def test_graph_rejects_missing_app_edge_duplicate_owner_and_unflattened_leaf(self):
        subject.validate_graph(self.graph())
        cases = []
        missing = self.graph(); missing["targets"][0]["dependencies"] = []; cases.append(missing)
        duplicate = self.graph(); duplicate["targets"].append({"name": "HanlinAgentCore"}); cases.append(duplicate)
        leaf = self.graph(); leaf["dependencies"].append({"fileSystem": [{"path": "../HanlinAgentSDK"}]}); cases.append(leaf)
        for graph in cases:
            with self.subTest(graph=graph), self.assertRaises(ValueError):
                subject.validate_graph(graph)

    def test_graph_rejects_same_identity_with_wrong_official_url_revision_or_minimum(self):
        cases = []
        url = self.graph(); url["dependencies"][0]["sourceControl"][0]["location"]["remote"][0]["urlString"] = "https://example.invalid/coreai-models"; cases.append(url)
        revision = self.graph(); revision["dependencies"][0]["sourceControl"][0]["requirement"] = {"revision": ["0" * 40]}; cases.append(revision)
        minimum = self.graph(); minimum["platforms"][1]["version"] = "26.0"; cases.append(minimum)
        for graph in cases:
            with self.subTest(graph=graph), self.assertRaises(ValueError):
                subject.validate_graph(graph)



class DynamicProfileBoundaryTests(unittest.TestCase):
    """Real contained paths with fixture metadata; no native linkage acceptance."""
    def setUp(self):
        from test_dynamic_package_boundaries import target, product, edge, local
        self.edge = edge
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-coreai-boundary-control-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.core = "Packages/HanlinExpoNativeAPI/Sources"
        self.libffi = "Packages/HanlinExpoNativeAPI/Artifacts"
        self.node = "AI_HLY/Downstream/RuntimeCore/Node"
        self.binary = "Vendor/NodeMobile"
        self.nativescript = "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport"
        self.manifests = {
            self.core: {
                "name": "HanlinExpoNativeCore",
                "products": [product("HanlinExpoNativeCore", ["HanlinExpoNativeAPICore", "HanlinExpoWorklets"], True)],
                "dependencies": [local("HanlinExpoLibffi", "artifacts", "../Artifacts")],
                "targets": [
                    target("HanlinExpoWorklets", "HanlinExpoWorklets"),
                    target("HanlinExpoNativeAPICore", "HanlinExpoNativeAPICore",
                           [{"byName": ["HanlinExpoWorklets", None]}, edge("HanlinExpoLibffi", "HanlinExpoLibffi")])]},
            self.libffi: {
                "name": "HanlinExpoLibffi",
                "products": [product("HanlinExpoLibffi", ["Libffi"])], "dependencies": [],
                "targets": [target("Libffi", "Libffi.xcframework", kind="binary")]},
            self.node: {
                "name": "HanlinNodeBridge",
                "products": [product("HanlinNodeBridge", ["HanlinNodeBridge"], True)],
                "dependencies": [local("HanlinNodeMobileBinary", "nodemobile", "../../../../Vendor/NodeMobile")],
                "targets": [target("HanlinNodeBridge", "Native", [edge("NodeMobile", "HanlinNodeMobileBinary")])]},
            self.binary: {
                "name": "HanlinNodeMobileBinary",
                "products": [product("NodeMobile", ["NodeMobile"])], "dependencies": [],
                "targets": [target("NodeMobile", "NodeMobile.xcframework", kind="binary")]}}
        self.manifests[self.nativescript] = {
            "name": "HanlinNativeScriptCoreSupport",
            "products": [product("HanlinNativeScriptCoreSupport", ["HanlinNativeScriptCoreSupport"], True)],
            "dependencies": [{"sourceControl": [{
                "identity": "ios-spm",
                "location": {"remote": [{"urlString": "https://github.com/NativeScript/ios-spm.git"}]},
                "requirement": {"exact": ["9.1.1"]}}]}],
            "targets": [
                target("HanlinNativeScriptCoreSupport", ".", [
                    edge("NativeScript", "ios-spm"), {"byName": ["TNSWidgets", None]},
                    {"byName": ["NSCWinterTC", None]}]),
                target("TNSWidgets", "../../Artifacts/TNSWidgets.xcframework", kind="binary"),
                target("NSCWinterTC", "../../Artifacts/NSCWinterTC.xcframework", kind="binary")]}
        self.description = ProfileGraphTests().graph()
        self.description["dependencies"] += [
            local("HanlinExpoNativeCore", "sources", self.root / self.core),
            local("HanlinNodeBridge", "node", self.root / self.node),
            local("HanlinNativeScriptCoreSupport", "hanlinnativescriptcoresupport", self.root / self.nativescript)]
        self.description["targets"][0]["dependencies"].append(edge("HanlinNodeBridge", "HanlinNodeBridge"))
        self.description["targets"].append(target("HanlinExpoNativeAPI", "Packages/HanlinExpoNativeAPI/Sources/HanlinExpoNativeAPI",
                                                 [edge("HanlinExpoNativeCore", "HanlinExpoNativeCore")]))
        self.description["targets"].append(target("HanlinNativeScriptRuntime",
            "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime",
            [edge("HanlinNativeScriptCoreSupport", "HanlinNativeScriptCoreSupport")]))
        for folder in self.manifests:
            manifest = self.root / folder / "Package.swift"
            manifest.parent.mkdir(parents=True, exist_ok=True)
            manifest.write_text("// original retained package fixture\n")

    def describe(self, arguments, *, cwd=None):
        self.assertEqual(arguments[:3], ["swift", "package", "--package-path"])
        self.assertEqual(arguments[-1], "dump-package")
        folder = Path(arguments[3]).relative_to(self.root).as_posix()
        return json.dumps(self.manifests[folder]).encode()

    def validate(self, description=None):
        with mock.patch.object(subject, "ROOT", self.root), \
             mock.patch.object(subject, "run", side_effect=self.describe) as metadata:
            subject.validate_graph(self.description if description is None else description)
            return metadata

    def test_exact_dynamic_profile_is_admitted_from_source_manifests(self):
        metadata = self.validate()
        self.assertEqual(metadata.call_count, 5)
        self.assertEqual({Path(call.args[0][3]).relative_to(self.root).as_posix()
                          for call in metadata.call_args_list}, set(self.manifests))

    def test_root_alias_identity_path_and_extra_boundary_reject(self):
        mutations = [
            ("nameForTargetDependencyResolutionOnly", "UnownedCore"),
            ("identity", "unowned"),
            ("path", str(self.root.parent / "outside"))]
        for key, value in mutations:
            graph = copy.deepcopy(self.description)
            graph["dependencies"][1]["fileSystem"][0][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.validate(graph)
        graph = copy.deepcopy(self.description)
        node = next(value["fileSystem"][0] for value in graph["dependencies"]
                    if "fileSystem" in value
                    and value["fileSystem"][0]["nameForTargetDependencyResolutionOnly"] == "HanlinNodeBridge")
        self.assertEqual(node["path"], str(self.root / self.node))
        node["identity"] = "native"
        with self.subTest(identity="old-node-native"), self.assertRaises(ValueError):
            self.validate(graph)
        for change in ("missing", "duplicate", "unknown"):
            graph = copy.deepcopy(self.description)
            if change == "missing":
                graph["dependencies"] = [dependency for dependency in graph["dependencies"]
                    if dependency.get("fileSystem", [{}])[0].get("nameForTargetDependencyResolutionOnly")
                    != "HanlinNodeBridge"]
            else:
                extra = copy.deepcopy(graph["dependencies"][1])
                if change == "unknown":
                    extra["fileSystem"][0]["nameForTargetDependencyResolutionOnly"] = "Other"
                graph["dependencies"].append(extra)
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.validate(graph)

    def test_symlinked_source_directory_and_manifest_reject(self):
        original = self.root / self.core
        moved = original.with_name("RetainedElsewhere")
        original.rename(moved)
        original.symlink_to(moved, target_is_directory=True)
        try:
            with self.assertRaises(ValueError):
                self.validate()
        finally:
            original.unlink()
            moved.rename(original)
        manifest = original / "Package.swift"
        other = original / "Other.swift"
        manifest.rename(other)
        manifest.symlink_to(other)
        with self.assertRaises(ValueError):
            self.validate()

    def test_dynamic_product_type_owner_and_target_source_reject(self):
        originals = copy.deepcopy(self.manifests)
        mutations = [
            lambda: self.manifests[self.core]["products"][0]["type"].update(library=["automatic"]),
            lambda: self.manifests[self.node]["products"][0].update(name="DifferentBridge"),
            lambda: self.manifests[self.node]["targets"][0].update(path="."),
            lambda: self.manifests[self.core]["targets"].append({"name": "HanlinAgentCore", "type": "regular", "path": "."}),
            lambda: self.manifests[self.core]["targets"][0].update(path="../../Unowned")]
        for index, mutation in enumerate(mutations):
            self.manifests = copy.deepcopy(originals)
            mutation()
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.validate()

    def test_retained_transitive_identity_missing_manifest_and_cycle_reject(self):
        originals = copy.deepcopy(self.manifests)
        mutations = [
            lambda: self.manifests[self.node]["dependencies"][0]["fileSystem"][0].update(identity="unknown"),
            lambda: self.manifests[self.libffi]["dependencies"].append(
                {"fileSystem": [{"nameForTargetDependencyResolutionOnly": "HanlinExpoNativeCore",
                                 "identity": "sources", "path": "../Sources"}]}),
            lambda: self.manifests[self.binary]["targets"][0].update(url="https://example.invalid/unowned.zip"),
            lambda: self.manifests[self.core]["targets"][1]["dependencies"].clear()]
        for index, mutation in enumerate(mutations):
            self.manifests = copy.deepcopy(originals)
            mutation()
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.validate()
        self.manifests = originals
        (self.root / self.libffi / "Package.swift").unlink()
        with self.assertRaises(ValueError):
            self.validate()

    def test_static_root_bypass_and_wrong_dynamic_product_edge_reject(self):
        mutations = [
            lambda graph: graph["targets"].append({"name": "HanlinNodeBridge"}),
            lambda graph: graph["targets"][0]["dependencies"].append({"byName": ["HanlinExpoWorklets", None]}),
            lambda graph: graph["targets"][0]["dependencies"].pop(),
            lambda graph: next(target for target in graph["targets"]
                if target["name"] == "HanlinExpoNativeAPI")["dependencies"].__setitem__(
                0, self.edge("HanlinExpoNativeCore", "UnownedCore")),
            lambda graph: graph["targets"][0]["dependencies"].append(
                self.edge("NodeMobile", "HanlinNodeMobileBinary"))]
        for index, mutation in enumerate(mutations):
            graph = copy.deepcopy(self.description)
            mutation(graph)
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.validate(graph)


    def test_nativescript_remote_constraint_is_exact_and_cannot_authorize_other_packages(self):
        original = copy.deepcopy(self.manifests)
        changes = [
            lambda item: item.update(identity="other-runtime"),
            lambda item: item["location"]["remote"][0].update(urlString="https://example.invalid/ios-spm.git"),
            lambda item: item.update(requirement={"exact": ["9.1.2"]}),
            lambda item: item.update(requirement={"branch": ["main"]}),
            lambda item: item.update(nameForTargetDependencyResolutionOnly="OtherRuntime"),
        ]
        for index, change in enumerate(changes):
            self.manifests = copy.deepcopy(original)
            change(self.manifests[self.nativescript]["dependencies"][0]["sourceControl"][0])
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.validate()
        for folder in (self.nativescript, self.core, self.node):
            self.manifests = copy.deepcopy(original)
            self.manifests[folder]["dependencies"].append(
                copy.deepcopy(original[self.nativescript]["dependencies"][0]))
            with self.subTest(extra_remote=folder), self.assertRaises(ValueError):
                self.validate()

    def test_nativescript_sibling_binary_exception_is_exact_and_rejects_symlinks(self):
        original = copy.deepcopy(self.manifests)
        for name in ("TNSWidgets", "NSCWinterTC"):
            for path in ("../../Elsewhere/" + name + ".xcframework",
                         "../../../" + name + ".xcframework",
                         "../../Artifacts/../Artifacts/" + name + ".xcframework"):
                self.manifests = copy.deepcopy(original)
                selected = next(item for item in self.manifests[self.nativescript]["targets"]
                                if item["name"] == name)
                selected["path"] = path
                with self.subTest(name=name, path=path), self.assertRaises(ValueError):
                    self.validate()
        self.manifests = original
        artifacts = self.root / "Packages/HanlinNativeScriptRuntime/Artifacts"
        artifacts.mkdir(parents=True)
        elsewhere = self.root / "UnownedFramework"
        elsewhere.mkdir()
        (artifacts / "TNSWidgets.xcframework").symlink_to(elsewhere, target_is_directory=True)
        with self.assertRaises(ValueError):
            self.validate()

    def test_nativescript_cannot_be_flattened_or_linked_through_a_static_bypass(self):
        changes = [
            lambda graph: graph["targets"].append({"name": "HanlinNativeScriptCoreSupport"}),
            lambda graph: graph["targets"][0]["dependencies"].append({"byName": ["TNSWidgets", None]}),
            lambda graph: graph["targets"][-1]["dependencies"].__setitem__(
                0, self.edge("HanlinNativeScriptCoreSupport", "DifferentOwner")),
        ]
        for index, change in enumerate(changes):
            graph = copy.deepcopy(self.description)
            change(graph)
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.validate(graph)

class SourceAdmissionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.source = self.base / "source"
        self.source.mkdir()
        self.destination = self.base / "derived"
        self.receipt = self.base / "profile.json"
        files = {name: ("// original fixture " + name + "\n").encode()
                 for name in subject.RECIPE_INPUTS | set(subject.GENERATED)}
        files[subject.MATERIALIZER] = Path(subject.__file__).read_bytes()
        files["AI_HLY/Original.swift"] = b"struct Original {}\n"
        files[".gitignore"] = b".build/\nConfig.xcconfig\nAI_HLY/Hidden/\n"
        for name, data in files.items():
            path = self.source / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        self.git("init", "--quiet")
        self.git("config", "user.name", "Profile Fixture")
        self.git("config", "user.email", "profile-fixture@localhost")
        self.git("remote", "add", "origin", subject.REPOSITORY)
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "Original fixture")
        self.revision = self.git("rev-parse", "HEAD").strip()

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.source), *args], text=True,
                                       stderr=subprocess.PIPE)

    def snapshot(self):
        return {str(path.relative_to(self.base)): (path.read_bytes(), path.stat().st_mtime_ns)
                for path in self.base.rglob("*") if path.is_file() and ".git" not in path.parts}

    def derived_receipt(self):
        inventory = subject.source_inventory(self.source, self.revision)
        (self.source / subject.GENERATED[0]).write_text("// derived fixture; never compiled\n")
        (self.source / subject.GENERATED[1]).write_text(json.dumps({
            "buildProfile": subject.profile_definition(), "selectedProducts": None}))
        receipt = {"schemaVersion": 1, "repository": subject.REPOSITORY, "profile": subject.PROFILE,
                   "sourceSHA": self.revision, "materializedRoot": str(self.source),
                   "profileDefinition": subject.profile_definition(), "committedSource": inventory,
                   "generatedSHA256": subject.generated_hashes(self.source)}
        self.receipt.write_text(json.dumps(receipt))
        return receipt

    def test_inventory_verifies_real_git_bytes_and_modes(self):
        first = subject.source_inventory(self.source, self.revision)
        self.assertEqual(first, subject.source_inventory(self.source, self.revision))
        path = self.source / "AI_HLY/Original.swift"
        path.chmod(0o755)
        with self.assertRaisesRegex(ValueError, "mode changed"):
            subject.source_inventory(self.source, self.revision)

    def test_assume_unchanged_does_not_hide_an_actual_source_edit(self):
        self.git("update-index", "--assume-unchanged", "AI_HLY/Original.swift")
        (self.source / "AI_HLY/Original.swift").write_text("struct Unauthorized {}\n")
        self.assertFalse(self.git("status", "--porcelain"))
        with self.assertRaisesRegex(ValueError, "Unapproved tracked source edit"):
            subject.source_inventory(self.source, self.revision)

    def test_ignored_extra_swift_input_is_not_admitted(self):
        path = self.source / "AI_HLY/Hidden/Injected.swift"
        path.parent.mkdir(); path.write_text("struct Injected {}\n")
        self.assertFalse(self.git("status", "--porcelain"))
        with self.assertRaisesRegex(ValueError, "Unapproved source inputs"):
            subject.source_inventory(self.source, self.revision)

    def test_staged_deletion_and_uncommitted_helper_block_before_destination_creation(self):
        self.git("rm", "--quiet", "AI_HLY/Original.swift")
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, "index contains"):
            subject.materialize(self.source, self.revision, self.destination, self.receipt)
        self.assertEqual(before, self.snapshot())
        self.assertFalse(self.destination.exists())
        self.git("reset", "--hard", "--quiet", "HEAD")
        with (self.source / subject.MATERIALIZER).open("a") as stream:
            stream.write("\n# uncommitted helper change\n")
        with self.assertRaisesRegex(ValueError, "Unapproved tracked source edit"):
            subject.materialize(self.source, self.revision, self.destination, self.receipt)
        self.assertFalse(self.destination.exists())

    def test_mutable_revision_existing_destination_and_overlapping_paths_are_read_only(self):
        cases = [("main", self.destination, self.receipt),
                 (self.revision, self.source / "nested", self.receipt),
                 (self.revision, self.destination, self.source / "receipt.json")]
        self.destination.mkdir(); (self.destination / "user-data").write_text("preserve")
        cases.append((self.revision, self.destination, self.receipt))
        for revision, destination, receipt in cases:
            before = self.snapshot()
            with self.subTest(destination=destination, revision=revision), self.assertRaises(ValueError):
                subject.materialize(self.source, revision, destination, receipt)
            self.assertEqual(before, self.snapshot())

    def test_source_receipt_and_generated_hash_mismatch_reject_before_canonical_replay(self):
        receipt = self.derived_receipt()
        cases = []
        wrong_sha = copy.deepcopy(receipt); wrong_sha["sourceSHA"] = "0" * 40; cases.append(wrong_sha)
        wrong_profile = copy.deepcopy(receipt); wrong_profile["profile"] = "default"; cases.append(wrong_profile)
        wrong_hash = copy.deepcopy(receipt); wrong_hash["generatedSHA256"]["Package.swift"] = "0" * 64; cases.append(wrong_hash)
        wrong_inventory = copy.deepcopy(receipt); wrong_inventory["committedSource"]["sourceInventorySHA256"] = "0" * 64; cases.append(wrong_inventory)
        for value in cases:
            self.receipt.write_text(json.dumps(value))
            before = self.snapshot()
            with self.subTest(value=value), mock.patch.object(subject, "strict_check") as replay:
                with self.assertRaises(ValueError):
                    subject.validate_materialization(self.source, self.receipt, self.revision)
                replay.assert_not_called()
            self.assertEqual(before, self.snapshot())

    def test_self_consistent_output_receipt_still_requires_original_canonical_replay(self):
        self.derived_receipt()
        before = self.snapshot()
        with mock.patch.object(subject, "strict_check", side_effect=ValueError("canonical mismatch")) as replay:
            with self.assertRaisesRegex(ValueError, "canonical mismatch"):
                subject.validate_materialization(self.source, self.receipt, self.revision)
            replay.assert_called_once_with(self.source)
        self.assertEqual(before, self.snapshot())

    def test_generated_symlink_and_new_commit_cannot_reuse_receipt(self):
        self.derived_receipt()
        generated = self.source / "Package.swift"
        data = generated.read_bytes(); generated.unlink()
        outside = self.base / "outside.swift"; outside.write_bytes(data)
        generated.symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "regular file"):
            subject.validate_materialization(self.source, self.receipt, self.revision)
        generated.unlink(); generated.write_bytes(data)
        lock = self.source / "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        lock.write_text("reviewed new lock\n")
        self.git("add", str(lock.relative_to(self.source)))
        self.git("commit", "--quiet", "-m", "Reviewed lock successor")
        with self.assertRaisesRegex(ValueError, "rematerialize"):
            subject.validate_materialization(self.source, self.receipt, self.revision)


if __name__ == "__main__":
    unittest.main()
