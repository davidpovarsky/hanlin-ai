"""Real Git checkout/update tests; fixture generator is not Hanlin host acceptance."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

SCRIPT = Path(__file__).resolve().parents[1] / "install.py"
spec = importlib.util.spec_from_file_location("sdk_install", SCRIPT)
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)

GENERATOR = r'''import argparse,json
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument("--products",nargs="+");a=p.parse_args()
root=Path(__file__).resolve().parents[2]
products=", ".join('.library(name: "'+name+'", targets: ["CanonicalCore"])' for name in a.products)
native="HanlinRuntimeCore" in a.products
dependencies='dependencies: ["NodeMobile"], ' if native else ""
binary=', .binaryTarget(name: "NodeMobile", path: "Vendor/NodeMobile/NodeMobile.xcframework")' if native else ""
(root/"Package.swift").write_text('// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: "HanlinSDK", products: ['+products+'], targets: [.target(name: "CanonicalCore", '+dependencies+'path: "Sources/CanonicalCore")'+binary+'])\n')
(root/"docs/agent-sdk/unified-package-manifest.json").write_text(json.dumps({"products":a.products}))
'''


class SDKInstallTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(
            prefix="hanlin-sdk-install-test-", dir=os.environ.get("HANLIN_SDK_TEST_ROOT"))
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.repository = self.root / "canonical"
        self.host = self.root / "host"
        self.host.mkdir()
        (self.repository / "Scripts/SDK").mkdir(parents=True)
        (self.repository / "Sources/CanonicalCore").mkdir(parents=True)
        (self.repository / "docs/agent-sdk").mkdir(parents=True)
        (self.repository / "Scripts/SDK/generate_manifest.py").write_text(GENERATOR)
        (self.repository / "Scripts/SDK/native_artifacts.py").write_text(
            'from pathlib import Path\nPath(".hanlin-sdk/native-attempted").write_text("selected")\n'
            'raise SystemExit("Native assets have not been published")\n')
        (self.repository / "Sources/CanonicalCore/Value.swift").write_text(
            "public func canonicalValue() -> Int { 42 }\n")
        (self.repository / "Package.swift").write_text("// original full manifest\n")
        (self.repository / "docs/agent-sdk/unified-package-manifest.json").write_text("{}\n")
        (self.repository / "docs/native-artifacts.json").write_text(
            json.dumps({"state": "unpublished", "requiredTargets": ["NodeMobile"]}))
        (self.repository / ".gitignore").write_text("/.build/\n/Vendor/\n")
        self.git("init", "-b", "main")
        self.git("add", ".")
        self.git("commit", "-m", "Canonical source fixture")
        self.revision = self.git("rev-parse", "HEAD")
        self.lock = self.host / "HanlinSDK.lock.json"
        self.lock_products(["HanlinAgentCore"])

    def git(self, *arguments):
        return subprocess.check_output(
            ["git", "-C", str(self.repository), "-c", "user.name=ChatGPT",
             "-c", "user.email=noreply@openai.com", *arguments],
            text=True, stderr=subprocess.PIPE).strip()

    def lock_products(self, products, revision=None):
        self.lock.write_text(json.dumps({"revision": revision or self.revision, "products": products}))

    def install(self):
        return installer.install(self.host, self.lock, "Vendor/HanlinSDK", self.root / "cache",
                                 repository=str(self.repository))

    def test_source_only_profile_uses_pinned_git_without_native_preparation(self):
        receipt = self.install()
        sdk = self.host / "Vendor/HanlinSDK"
        self.assertEqual(receipt["revision"], self.revision)
        self.assertEqual(receipt["state"], "installed")
        self.assertEqual(receipt["binaryTargets"], [])
        self.assertEqual(receipt["managedNativeTargets"], [])
        self.assertFalse((sdk / ".hanlin-sdk/native-attempted").exists())
        self.assertIn("/Vendor/HanlinSDK/", (self.host / ".gitignore").read_text())
        self.assertEqual(installer.check(self.host, self.lock, "Vendor/HanlinSDK")["state"], "installed")

    def test_product_update_replaces_only_expected_generated_files(self):
        self.install()
        sdk = self.host / "Vendor/HanlinSDK"
        original = (sdk / "Sources/CanonicalCore/Value.swift").read_bytes()
        self.lock_products(["HanlinChatUI"])
        receipt = self.install()
        self.assertEqual(receipt["products"], ["HanlinChatUI"])
        self.assertEqual((sdk / "Sources/CanonicalCore/Value.swift").read_bytes(), original)
        self.assertIn("HanlinChatUI", (sdk / "Package.swift").read_text())
        self.assertNotIn("HanlinAgentCore", (sdk / "Package.swift").read_text())

    def test_revision_update_reuses_the_canonical_checkout(self):
        self.install()
        source = self.repository / "Sources/CanonicalCore/Value.swift"
        source.write_text("public func canonicalValue() -> Int { 43 }\n")
        self.git("add", str(source))
        self.git("commit", "-m", "Next canonical SDK revision")
        revision = self.git("rev-parse", "HEAD")
        self.lock_products(["HanlinAgentCore"], revision)
        receipt = self.install()
        self.assertEqual(receipt["revision"], revision)
        self.assertIn("43", (self.host / "Vendor/HanlinSDK/Sources/CanonicalCore/Value.swift").read_text())

    def test_actual_source_edit_is_preserved_and_blocks_update(self):
        self.install()
        source = self.host / "Vendor/HanlinSDK/Sources/CanonicalCore/Value.swift"
        source.write_text("host source edit must be preserved\n")
        with self.assertRaisesRegex(ValueError, "actual source edit"):
            self.install()
        self.assertEqual(source.read_text(), "host source edit must be preserved\n")

    def test_manual_generated_manifest_edit_is_not_silently_overwritten(self):
        self.install()
        manifest = self.host / "Vendor/HanlinSDK/Package.swift"
        manifest.write_text("// host deliberately changed its profile\n")
        with self.assertRaisesRegex(ValueError, "edited outside the installer"):
            self.install()
        self.assertEqual(manifest.read_text(), "// host deliberately changed its profile\n")

    def interrupt_selected_source_materialization(self):
        original_sparse_checkout = installer.sparse_checkout

        def fail_selected_sources(root, patterns, *, materialize):
            if materialize and "/Sources/CanonicalCore/" in patterns:
                # The real pinned generator and SwiftPM manifest evaluation have
                # completed. Inject only the subsequent source-fetch failure.
                self.assertIn("CanonicalCore", (root / "Package.swift").read_text())
                self.assertEqual(
                    json.loads((root / "docs/agent-sdk/unified-package-manifest.json").read_text())["products"],
                    json.loads(self.lock.read_text())["products"])
                raise RuntimeError("Selected source fetch interrupted")
            return original_sparse_checkout(root, patterns, materialize=materialize)

        with mock.patch.object(installer, "sparse_checkout", side_effect=fail_selected_sources):
            with self.assertRaisesRegex(RuntimeError, "Selected source fetch interrupted"):
                self.install()
        return self.host / "Vendor/HanlinSDK"

    def test_interrupted_selected_source_update_is_retryable(self):
        self.install()
        source = self.repository / "Sources/CanonicalCore/Value.swift"
        source.write_text("public func canonicalValue() -> Int { 43 }\n")
        self.git("add", str(source))
        self.git("commit", "-m", "New canonical revision before interrupted update")
        revision = self.git("rev-parse", "HEAD")
        self.lock_products(["HanlinAgentCore"], revision)

        sdk = self.interrupt_selected_source_materialization()
        self.assertEqual(installer.git(sdk, "rev-parse", "HEAD"), revision)
        with self.assertRaises(ValueError):
            installer.check(self.host, self.lock, "Vendor/HanlinSDK")

        receipt = self.install()
        self.assertEqual(receipt["state"], "installed")
        self.assertEqual(receipt["revision"], revision)
        self.assertEqual((sdk / "Sources/CanonicalCore/Value.swift").read_bytes(), source.read_bytes())
        self.assertEqual(installer.check(self.host, self.lock, "Vendor/HanlinSDK")["state"], "installed")
        self.assertFalse((sdk / ".hanlin-sdk/native-attempted").exists())

    def test_interrupted_install_preserves_external_generated_and_source_edits(self):
        sdk = self.interrupt_selected_source_materialization()
        cases = [
            ("Package.swift", "edited outside the installer"),
            ("docs/agent-sdk/unified-package-manifest.json", "edited outside the installer"),
            ("Scripts/SDK/generate_manifest.py", "actual source edit"),
        ]
        for relative, error in cases:
            with self.subTest(path=relative):
                path = sdk / relative
                original = path.read_bytes()
                edited = original + b"\n# deliberate external edit must survive\n"
                path.write_bytes(edited)
                try:
                    with self.assertRaisesRegex(ValueError, error):
                        self.install()
                    self.assertEqual(path.read_bytes(), edited)
                finally:
                    # Restore this test's own edit before checking the next
                    # independently rejected edit against the same interruption.
                    path.write_bytes(original)

    def test_selected_native_product_requires_published_assets(self):
        self.lock_products(["HanlinRuntimeCore"])
        with self.assertRaisesRegex(RuntimeError, "Native assets have not been published"):
            self.install()
        sdk = self.host / "Vendor/HanlinSDK"
        self.assertTrue((sdk / ".hanlin-sdk/native-attempted").is_file())
        receipt = json.loads((sdk / ".hanlin-sdk/installation.json").read_text())
        self.assertEqual(receipt["state"], "profile-ready")
        self.assertEqual(receipt["binaryTargets"], ["NodeMobile"])

    def test_shared_source_cache_borrows_existing_objects_and_preserves_canonical_origin(self):
        self.git("remote", "add", "origin", str(self.repository))
        receipt = installer.install(self.host, self.lock, "Vendor/HanlinSDK", self.root / "cache",
                                    repository=str(self.repository), source_cache=self.repository)
        sdk = self.host / "Vendor/HanlinSDK"
        self.assertEqual(receipt["revision"], self.revision)
        self.assertEqual(installer.git(sdk, "remote", "get-url", "origin"), str(self.repository))
        alternates = sdk / ".git/objects/info/alternates"
        self.assertTrue(alternates.is_file())
        self.assertIn(str(self.repository / ".git/objects"), alternates.read_text())


    def test_sparse_bootstrap_loads_original_project_graph_dependencies(self):
        canonical_root = SCRIPT.parents[2]
        graph_inputs = (
            "Scripts/CI/IntegrationValidation/project_graph.py",
            "Scripts/ProductSplit/extension_inventory.py",
        )
        for relative in graph_inputs:
            destination = self.repository / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes((canonical_root / relative).read_bytes())
        generator = self.repository / "Scripts/SDK/generate_manifest.py"
        root_statement = "root=Path(__file__).resolve().parents[2]"
        generator.write_text(GENERATOR.replace(
            root_statement,
            root_statement + "\nimport sys\n"
            'sys.path.insert(0, str(root/"Scripts/CI/IntegrationValidation"))\n'
            "from project_graph import parse_project\n"
            'assert parse_project("{ name = CanonicalCore; }")["name"] == "CanonicalCore"'))
        self.git("add", ".")
        self.git("commit", "-m", "Exercise original project graph during sparse bootstrap")
        self.revision = self.git("rev-parse", "HEAD")
        self.lock_products(["HanlinAgentCore"])

        receipt = self.install()
        sdk = self.host / "Vendor/HanlinSDK"
        self.assertEqual(receipt["state"], "installed")
        for relative in graph_inputs:
            self.assertEqual((sdk / relative).read_bytes(),
                             (canonical_root / relative).read_bytes())
        self.assertEqual(installer.check(self.host, self.lock, "Vendor/HanlinSDK")["state"], "installed")

    def test_sparse_bootstrap_never_materializes_unselected_application_payload(self):
        payload = self.repository / "AI_HLY/Unselected/large-runtime.dat"
        payload.parent.mkdir(parents=True)
        payload.write_bytes(b"unselected application resource" * 1024)
        generator = self.repository / "Scripts/SDK/generate_manifest.py"
        generator.write_text(GENERATOR.replace(
            'root=Path(__file__).resolve().parents[2]',
            'root=Path(__file__).resolve().parents[2]\n'
            'assert not (root/"AI_HLY/Unselected/large-runtime.dat").exists(), "unselected payload materialized before product filtering"'))
        self.git("add", ".")
        self.git("commit", "-m", "Guard against full checkout before profile selection")
        self.revision = self.git("rev-parse", "HEAD")
        self.lock_products(["HanlinAgentCore"])
        receipt = self.install()
        sdk = self.host / "Vendor/HanlinSDK"
        self.assertEqual(receipt["checkoutMode"], "sparse")
        self.assertFalse((sdk / "AI_HLY/Unselected/large-runtime.dat").exists())
        self.assertTrue((sdk / "Sources/CanonicalCore/Value.swift").is_file())
        self.assertEqual(installer.git(sdk, "ls-files", "-t", "--", "AI_HLY/Unselected/large-runtime.dat"),
                         "S AI_HLY/Unselected/large-runtime.dat")
        self.assertEqual(installer.check(self.host, self.lock, "Vendor/HanlinSDK")["state"], "installed")

    def test_mutable_ref_and_destination_escape_are_rejected(self):
        self.lock.write_text(json.dumps({"revision": "main", "products": ["HanlinAgentCore"]}))
        with self.assertRaisesRegex(ValueError, "immutable"):
            installer.read_lock(self.lock)
        with self.assertRaisesRegex(ValueError, "inside the host"):
            installer.destination_path(self.host, "../another-project")

    def test_nested_source_closure_materializes_pinned_files_and_calls_original_native_target_interface(self):
        # The Git checkout, sparse materialization and installer are real. Only
        # Swift manifest evaluation and native payload installation use fixtures;
        # this does not claim an original Apple/SDK consumer run.
        from test_dynamic_package_boundaries import target, product, edge, local, CORE, LIBFFI, NODE, NODE_BINARY
        manifests = {
            CORE: {"name": "HanlinExpoNativeCore", "products": [product("NativeCore", ["OriginalNative"])],
                   "dependencies": [local("NativeBinary", "artifacts", "../Artifacts")],
                   "targets": [target("OriginalNative", "OriginalNative", [edge("Libffi", "NativeBinary")]),
                               target("UnselectedNative", "UnselectedNative")]},
            LIBFFI: {"name": "NativeBinary", "products": [product("Libffi", ["Libffi"])],
                     "dependencies": [], "targets": [target("Libffi", "Libffi.xcframework", kind="binary")]},
            NODE: {"name": "HanlinNodeBridge", "products": [product("HanlinNodeBridge", ["HanlinNodeBridge"])],
                   "dependencies": [local("NodeBinary", "nodemobile", "../../../../Vendor/NodeMobile")],
                   "targets": [target("HanlinNodeBridge", "Native", [edge("NodeMobile", "NodeBinary")])]},
            NODE_BINARY: {"name": "NodeBinary", "products": [product("NodeMobile", ["NodeMobile"])],
                          "dependencies": [], "targets": [target("NodeMobile", "NodeMobile.xcframework", kind="binary")]}}
        for folder, manifest in manifests.items():
            path = self.repository / folder / "Package.swift"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("// fixture metadata for " + manifest["name"] + "\n")
        native = self.repository / CORE / "OriginalNative/Original.mm"
        native.parent.mkdir(parents=True)
        native.write_bytes(b"// exact pinned native fixture\n")
        unused = self.repository / CORE / "UnselectedNative/large.dat"
        unused.parent.mkdir(parents=True)
        unused.write_bytes(b"unselected native payload" * 1024)
        node_source = self.repository / NODE / "Native/NodeRunner.mm"
        node_source.parent.mkdir()
        node_source.write_text("// pinned Node fixture\n")
        host_source = self.repository / NODE / "Host/unselected.mjs"
        host_source.parent.mkdir()
        host_source.write_text("// unselected host fixture\n")
        (self.repository / "docs/native-artifacts.json").write_text(json.dumps({
            "state": "published", "requiredTargets": ["Libffi", "NodeMobile"]}))
        (self.repository / "Scripts/SDK/native_artifacts.py").write_text(
            'import json,sys\nfrom pathlib import Path\n'
            'assert sys.argv[1] == "install"\n'
            'targets=sys.argv[sys.argv.index("--targets")+1:]\n'
            'Path(".hanlin-sdk/observed-targets.json").write_text(json.dumps(targets))\n')
        self.git("add", ".")
        self.git("add", "--force", str(self.repository / NODE_BINARY / "Package.swift"))
        self.git("commit", "-m", "Pinned nested package and binary source fixtures")
        self.revision = self.git("rev-parse", "HEAD")
        self.lock_products(["HanlinAgentCore"])
        description = {"name": "HanlinSDK", "products": [product("HanlinAgentCore", ["CanonicalCore"])],
                       "dependencies": [local("NativeCore", "sources", CORE), local("HanlinNodeBridge", "node", NODE)],
                       "targets": [target("CanonicalCore", "Sources/CanonicalCore",
                                          [edge("NativeCore", "NativeCore"), edge("HanlinNodeBridge", "HanlinNodeBridge")])]}

        def generate(root, products):
            self.assertFalse((root / CORE / "UnselectedNative/large.dat").exists())
            (root / "Package.swift").write_text("// generated selected fixture graph\n")
            (root / "docs/agent-sdk/unified-package-manifest.json").write_text(json.dumps({"products": products}))
            return description

        def describe(path):
            return manifests[path.relative_to(self.host / "Vendor/HanlinSDK").as_posix()]

        with mock.patch.object(installer, "generate_profile", side_effect=generate), \
             mock.patch.object(installer, "package_description", side_effect=describe):
            receipt = self.install()
        sdk = self.host / "Vendor/HanlinSDK"
        self.assertEqual((sdk / CORE / "OriginalNative/Original.mm").read_bytes(), native.read_bytes())
        self.assertEqual((sdk / NODE / "Native/NodeRunner.mm").read_bytes(), node_source.read_bytes())
        self.assertFalse((sdk / NODE / "Host/unselected.mjs").exists())
        self.assertFalse((sdk / CORE / "UnselectedNative/large.dat").exists())
        self.assertEqual(set(receipt["managedNativeTargets"]), {"Libffi", "NodeMobile"})
        self.assertEqual(set(json.loads((sdk / ".hanlin-sdk/observed-targets.json").read_text())),
                         {"Libffi", "NodeMobile"})
        self.assertEqual({item["path"] for item in receipt["filesystemPackages"]}, set(manifests))
        installer.verify_package_closure(sdk, receipt)
        manifest = sdk / LIBFFI / "Package.swift"
        manifest.write_text("// external source edit\n")
        with self.assertRaisesRegex(ValueError, "actual source edit"):
            installer.verify_owned_changes(sdk, receipt)


    def test_sparse_bootstrap_keeps_nativescript_manifest_without_payload(self):
        canonical_root = SCRIPT.parents[2]
        manifest_paths = (
            "Packages/HanlinNativeScriptRuntime/Package.swift",
            "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport/Package.swift",
        )
        expected = {}
        for relative in manifest_paths:
            expected[relative] = (canonical_root / relative).read_bytes()
            destination = self.repository / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(expected[relative])
        payload_paths = (
            "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport/Unselected.mm",
            "Packages/HanlinNativeScriptRuntime/Artifacts/TNSWidgets.xcframework/unselected.dat",
            "Packages/HanlinNativeScriptRuntime/Artifacts/NSCWinterTC.xcframework/unselected.dat",
        )
        for relative in payload_paths:
            destination = self.repository / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(b"unselected native payload\n")
        self.git("add", ".")
        self.git("commit", "-m", "Pinned nested NativeScript bootstrap manifest")
        self.revision = self.git("rev-parse", "HEAD")
        self.lock_products(["HanlinAgentCore"])

        sdk, receipt = installer.prepare_checkout(
            self.host, installer.read_lock(self.lock), "Vendor/HanlinSDK",
            repository=str(self.repository))
        self.assertIsNone(receipt)
        self.assertEqual(installer.git(sdk, "rev-parse", "HEAD"), self.revision)
        for relative, original in expected.items():
            self.assertTrue((sdk / relative).is_file(), relative)
            self.assertEqual((sdk / relative).read_bytes(), original)
        for relative in payload_paths:
            self.assertFalse((sdk / relative).exists())
            self.assertEqual(installer.git(sdk, "ls-files", "-t", "--", relative),
                             "S " + relative)
        self.assertFalse((sdk / "Sources/CanonicalCore/Value.swift").exists())
        self.assertFalse((sdk / ".hanlin-sdk/installation.json").exists())
        self.assertFalse((sdk / ".hanlin-sdk/native-attempted").exists())

    def interrupt_full_application_validation(self):
        # The original installer must regenerate a full application profile after
        # its selected source tree is materialized. Use a real pinned fixture
        # generator and SwiftPM evaluation, with metadata that changes at that
        # boundary; inject only the following validation failure.
        generator = GENERATOR.replace("CanonicalCore", "AI_Hanlin")
        generator += (
            '\nmetadata_path = root / "docs/agent-sdk/unified-package-manifest.json"\n'
            'metadata = json.loads(metadata_path.read_text())\n'
            'metadata["applicationSourcesMaterialized"] = (root / "Sources/AI_Hanlin/Value.swift").is_file()\n'
            'metadata_path.write_text(json.dumps(metadata))\n'
        )
        (self.repository / "Scripts/SDK/generate_manifest.py").write_text(generator)
        source = self.repository / "Sources/AI_Hanlin/Value.swift"
        source.parent.mkdir(parents=True)
        source.write_text("public func applicationValue() -> Int { 42 }\n")
        self.git("add", ".")
        self.git("commit", "-m", "Original full application fixture")
        self.revision = self.git("rev-parse", "HEAD")
        self.lock_products(["HanlinApplication"])

        original_graph = installer.selected_package_graph
        calls = 0

        def fail_after_regeneration(root, description):
            nonlocal calls
            graph = original_graph(root, description)
            calls += 1
            if calls == 2:
                metadata = json.loads(
                    (root / "docs/agent-sdk/unified-package-manifest.json").read_text())
                self.assertTrue(metadata["applicationSourcesMaterialized"])
                raise ValueError("Full application validation interrupted")
            return graph

        with mock.patch.object(installer, "selected_package_graph",
                               side_effect=fail_after_regeneration):
            with self.assertRaisesRegex(ValueError, "Full application validation interrupted"):
                self.install()
        self.assertEqual(calls, 2)
        return self.host / "Vendor/HanlinSDK"

    def test_interrupted_full_application_validation_is_retryable(self):
        sdk = self.interrupt_full_application_validation()
        receipt = json.loads((sdk / installer.RECEIPT).read_text())
        self.assertNotEqual(receipt["state"], "installed")
        self.assertEqual(receipt["generatedSHA256"], installer.generated_hashes(sdk))
        installer.verify_owned_changes(sdk, receipt)
        installed = self.install()
        self.assertEqual(installed["state"], "installed")
        self.assertEqual(
            installer.check(self.host, self.lock, "Vendor/HanlinSDK")["revision"],
            self.revision)

    def test_interrupted_full_application_validation_preserves_later_manual_edits(self):
        sdk = self.interrupt_full_application_validation()
        manifest = sdk / "Package.swift"
        manifest.write_text("// user's profile edit after interrupted installation\n")
        before = manifest.read_bytes()
        with self.assertRaisesRegex(ValueError, "edited outside the installer"):
            self.install()
        self.assertEqual(manifest.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
