import contextlib
import importlib.util
import io
import hashlib
import json
import sys
import os
from pathlib import Path
import shlex
import shutil
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location("hanlin_metadata_wrapper", ROOT / "Scripts/NativeScript/build-step-metadata-generator-wrapper.py")
WRAPPER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(WRAPPER)
HEADER_SPEC = importlib.util.spec_from_file_location("metadata_public_headers", ROOT / "Scripts/NativeScript/metadata_public_headers.py")
HEADERS = importlib.util.module_from_spec(HEADER_SPEC)
HEADER_SPEC.loader.exec_module(HEADERS)


class NativeScriptMetadataWrapperTests(unittest.TestCase):
    def test_host_baseline_keeps_real_host_headers_without_expanding_expo_cpp_roots(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            sdk = root / "sdk"
            frameworks = sdk / "System/Library/Frameworks"
            ui = self.framework(frameworks, "UIKit")
            foundation = self.framework(frameworks, "Foundation")
            webkit = self.framework(frameworks, "WebKit")
            capture = self.framework(frameworks, "AVFoundation")
            location = self.framework(frameworks, "CoreLocation")
            speech = self.framework(frameworks, "Speech")
            spotlight = self.framework(frameworks, "CoreSpotlight")
            (spotlight / "Headers/Exported.h").write_text("@interface CSSearchableItemAttributeSet\n@end\n")
            expo = self.framework(root / "products", "ExpoModulesCore")
            (expo / "Headers/Exported.h").write_text("namespace facebook { class CallInvoker; }\n")
            provider = root / "ActualProvider-Swift.h"
            provider.write_text("@interface SwiftUIProvider\n@end\n"
                                "extern CSSearchableItemAttributeSet *installedMiniAppAttributeSet(void);\n")
            host = root / "host.h"
            records = HEADERS.write_public_umbrella(
                sdk, host, [provider], [expo.parent], framework_names=WRAPPER.HOST_FRAMEWORKS)
            self.assertEqual({record["framework"] for record in records}, WRAPPER.HOST_FRAMEWORKS)
            for header in [p / "Headers/Entry.h" for p in [ui, foundation, webkit, capture, location, speech, spotlight]] + [provider]:
                self.assertIn(str(header), host.read_text())
            self.assertLess(host.read_text().index(str(spotlight / "Headers/Entry.h")),
                            host.read_text().index(str(provider)))
            self.assertNotIn(str(expo), host.read_text())
            # The explicit full-SDK path remains unchanged and observable.
            full = root / "full.h"
            HEADERS.write_public_umbrella(sdk, full, [provider], [expo.parent])
            self.assertIn(str(expo), full.read_text())

    def framework(self, directory, name="ExpoModulesCore", module=None):
        framework = directory / (name + ".framework")
        (framework / "Modules").mkdir(parents=True)
        (framework / "Headers").mkdir()
        (framework / "Headers/Entry.h").write_text('#include "Exported.h"\n')
        (framework / "Headers/Exported.h").write_text("@interface EXExportedModule\n@end\n")
        (framework / "Modules/module.modulemap").write_text(
            'framework module ' + (module or name) + ' { umbrella header "Entry.h" export * }')
        return framework

    def test_metadata_search_view_deduplicates_plain_module_copies_and_retains_unique_frameworks(self):
        with tempfile.TemporaryDirectory(prefix="Hanlin metadata ") as name:
            root = Path(name)
            # Xcode stages the same binary in Products and PackageFrameworks.
            # The plain libssh2 module is then also an upstream -idirafter input.
            products = root / "Debug-iphonesimulator"
            packages = products / "PackageFrameworks"
            first = self.framework(packages, "libssh2")
            (first / "Modules/module.modulemap").write_text(
                'module libssh2 { header "../Headers/Entry.h" export * }')
            second = products / first.name
            shutil.copytree(first, second)
            package_only = self.framework(packages, "PackageOnly")
            host_only = self.framework(products, "HostOnly")
            before = {str(p): p.read_bytes() for d in [first, second, package_only, host_only]
                      for p in d.rglob("*") if p.is_file()}
            view = root / "owned metadata" / "frameworks"
            inventory = root / "search.inventory.json"
            search_roots = HEADERS.write_framework_search_view(
                [packages, products, packages], view, inventory)
            entries = {p.name: p for directory in search_roots for p in directory.iterdir()}
            self.assertEqual(set(entries), {"libssh2.framework", "PackageOnly.framework", "HostOnly.framework"})
            self.assertEqual(len(search_roots), 3)
            self.assertTrue(entries[first.name].samefile(first))
            self.assertTrue(entries[host_only.name].samefile(host_only))
            records = json.loads(inventory.read_text())
            copies = [v for v in records if v["framework"] == "libssh2.framework"]
            self.assertEqual([v["status"] for v in copies],
                             ["SELECTED", "DEDUPLICATED_IDENTICAL"])
            self.assertEqual(copies[1]["selectedFrameworkPath"], str(first.resolve()))
            self.assertEqual(copies[0]["inputSHA256"], copies[1]["inputSHA256"])
            # Source products and the actual binary/link graph are never mutated.
            self.assertEqual(before, {str(p): p.read_bytes() for d in [first, second, package_only, host_only]
                                      for p in d.rglob("*") if p.is_file()})

    def test_metadata_search_view_rejects_a_changed_transitive_header_before_exposing_a_view(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            first = self.framework(root / "first", "libssh2")
            second = root / "second" / first.name
            shutil.copytree(first, second)
            (second / "Headers/Exported.h").write_text("// changed libssh2 API")
            view = root / "owned-view"
            inventory = root / "search.inventory.json"
            with self.assertRaisesRegex(RuntimeError, "Conflicting framework/module headers"):
                HEADERS.write_framework_search_view([first.parent, second.parent], view, inventory)
            self.assertFalse(view.exists())
            records = json.loads(inventory.read_text())
            self.assertEqual(records[-1]["status"], "CONFLICT")
            self.assertNotEqual(records[0]["inputSHA256"], records[1]["inputSHA256"])

    def test_metadata_search_view_keeps_identical_module_aliases_on_one_physical_owner(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            first = self.framework(root / "first", "Canonical")
            alias = root / "second/Alias.framework"
            shutil.copytree(first, alias)
            view = root / "owned-view"
            search_roots = HEADERS.write_framework_search_view([first.parent, alias.parent], view,
                                                               root / "search.inventory.json")
            entries = {p.name: p for directory in search_roots for p in directory.iterdir()}
            self.assertEqual(set(entries), {"Canonical.framework", "Alias.framework"})
            self.assertTrue(entries["Canonical.framework"].samefile(entries["Alias.framework"]))

    def test_metadata_search_view_preserves_a_real_symlink_alias_spelling(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            first = self.framework(root / "first", "Canonical")
            alias = root / "second/Alias.framework"
            alias.parent.mkdir()
            alias.symlink_to(first, target_is_directory=True)
            search_roots = HEADERS.write_framework_search_view([first.parent, alias.parent],
                root / "view", root / "search.inventory.json")
            entries = {p.name: p for directory in search_roots for p in directory.iterdir()}
            self.assertEqual(set(entries), {"Canonical.framework", "Alias.framework"})
            self.assertTrue(entries["Alias.framework"].samefile(first))

    def test_metadata_search_view_separates_existing_case_distinct_frameworks(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            upper = self.framework(root / "products", "React")
            lower = self.framework(root / "modular-headers", "react")
            (lower / "Modules/module.modulemap").unlink()
            (lower / "Headers/Exported.h").write_text("// distinct non-modular React support")
            search_roots = HEADERS.write_framework_search_view([upper.parent, lower.parent],
                root / "view", root / "search.inventory.json")
            self.assertEqual(len(search_roots), 2)
            entries = {p.name: p for directory in search_roots for p in directory.iterdir()}
            self.assertTrue(entries["React.framework"].samefile(upper))
            self.assertTrue(entries["react.framework"].samefile(lower))
            # Each directory has one spelling, so case folding cannot co-locate
            # the original two owners on the macOS metadata build volume.
            self.assertNotEqual(entries["React.framework"].parent, entries["react.framework"].parent)

    def test_identical_framework_copies_keep_search_order_and_all_unique_frameworks(self):
        with tempfile.TemporaryDirectory(prefix="Hanlin metadata ") as name:
            root = Path(name)
            # Lexical path order deliberately opposes compiler search priority.
            first = self.framework(root / "z-first")
            second = root / "a-second" / first.name
            shutil.copytree(first, second)
            unique = self.framework(root / "a-second", "OtherModule")
            umbrella = root / "input.h"
            records = HEADERS.write_public_umbrella(root, umbrella, [], [first.parent, second.parent, first.parent])
            self.assertEqual([r["status"] for r in records],
                             ["SELECTED", "DEDUPLICATED_IDENTICAL", "SELECTED"])
            self.assertIn(str(first / "Headers/Entry.h"), umbrella.read_text())
            self.assertNotIn(str(second / "Headers/Entry.h"), umbrella.read_text())
            self.assertIn(str(unique / "Headers/Entry.h"), umbrella.read_text())
            self.assertEqual(records[1]["selectedFrameworkPath"], str(first.resolve()))
            self.assertEqual(records[0]["inputSHA256"], records[1]["inputSHA256"])
            self.assertEqual(records[0]["modules"], ["ExpoModulesCore"])
            self.assertEqual(json.loads(umbrella.with_suffix(".inventory.json").read_text()), records)

    def test_differing_transitive_header_copy_fails_and_retains_both_manifests(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            first = self.framework(root / "first")
            second = root / "second" / first.name
            shutil.copytree(first, second)
            (second / "Headers/Exported.h").write_text("@interface DifferentExportedModule\n@end\n")
            umbrella = root / "input.h"
            with self.assertRaisesRegex(RuntimeError, "Conflicting framework/module headers") as error:
                HEADERS.write_public_umbrella(root, umbrella, [], [first.parent, second.parent])
            self.assertIn(str(first.resolve()), str(error.exception))
            self.assertIn(str(second.resolve()), str(error.exception))
            self.assertFalse(umbrella.exists())
            records = json.loads(umbrella.with_suffix(".inventory.json").read_text())
            self.assertEqual(records[1]["status"], "CONFLICT")
            self.assertEqual(records[0]["inputSHA256"]["Headers/Entry.h"], records[1]["inputSHA256"]["Headers/Entry.h"])
            self.assertNotEqual(records[0]["inputSHA256"]["Headers/Exported.h"], records[1]["inputSHA256"]["Headers/Exported.h"])

    def test_changed_module_map_or_missing_private_header_is_not_an_identical_copy(self):
        for change in ["module-map", "private-header"]:
            with self.subTest(change=change), tempfile.TemporaryDirectory() as name:
                root = Path(name)
                first = self.framework(root / "first")
                (first / "PrivateHeaders").mkdir()
                (first / "PrivateHeaders/Internal.h").write_text("// private declaration")
                second = root / "second" / first.name
                shutil.copytree(first, second)
                if change == "module-map":
                    with (second / "Modules/module.modulemap").open("a") as stream:
                        stream.write("\n// changed module map")
                else:
                    (second / "PrivateHeaders/Internal.h").unlink()
                with self.assertRaisesRegex(RuntimeError, "Conflicting framework/module headers"):
                    HEADERS.write_public_umbrella(root, root / "input.h", [], [first.parent, second.parent])

    def test_module_identity_collision_across_framework_names_fails(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            first = self.framework(root / "first")
            second = self.framework(root / "second", "Renamed", module="ExpoModulesCore")
            (second / "Headers/Exported.h").write_text("// different declaration")
            with self.assertRaisesRegex(RuntimeError, "Conflicting framework/module headers"):
                HEADERS.write_public_umbrella(root, root / "input.h", [], [first.parent, second.parent])

    def test_explicit_framework_paths_precede_sdk_default_without_importing_duplicates(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            explicit = self.framework(root / "build-products")
            sdk_copy = root / "System/Library/Frameworks" / explicit.name
            shutil.copytree(explicit, sdk_copy)
            records = HEADERS.write_public_umbrella(root, root / "input.h", [], [explicit.parent])
            self.assertEqual(records[0]["path"], str(explicit.resolve()))
            self.assertEqual(records[1]["status"], "DEDUPLICATED_IDENTICAL")

    def test_nested_submodules_do_not_conflict_with_unrelated_framework_owners(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            for framework_name in ["One", "Two"]:
                framework = self.framework(root / "products", framework_name)
                (framework / "Modules/module.modulemap").write_text(
                    '/* module Wrong {} */ framework module ' + framework_name +
                    ' { umbrella header "Entry.h" module Common { export * } }\n'
                    'extern module Shared "External{Map}.modulemap"')
            records = HEADERS.write_public_umbrella(root, root / "input.h", [], [root / "products"])
            self.assertEqual([r["modules"] for r in records], [["One"], ["Two"]])
            self.assertTrue(all(r["status"] == "SELECTED" for r in records))

    def test_framework_entry_selection_excludes_internal_roots_and_explicit_private_headers(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            public = root / "System/Library/Frameworks/Public.framework"
            internal = root / "System/Library/SubFrameworks/FocusEngine.framework"
            for framework in [public, internal]:
                (framework / "Modules").mkdir(parents=True)
                (framework / "Headers").mkdir()
                (framework / "Headers/Entry.h").write_text("// public header fixture")
                (framework / "Headers/Private.h").write_text("// explicit private header fixture")
                (framework / "Modules/module.modulemap").write_text('framework module Entry {\n umbrella "."\n private header "Private.h"\n}')
            umbrella = root / "input.h"
            records = HEADERS.write_public_umbrella(root, umbrella, [])
            self.assertEqual(len(records), 1)
            self.assertIn(str(public / "Headers/Entry.h"), umbrella.read_text())
            self.assertNotIn("FocusEngine", umbrella.read_text())
            self.assertNotIn("Private.h", umbrella.read_text())

    def test_real_clang_errors_reject_partial_metadata_even_when_required_classes_exist(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            binary = b"\0".join(n.encode() for n in WRAPPER.REQUIRED_METADATA_NAMES) + b"\0"
            (root / "metadata-arm64.bin").write_bytes(binary)
            diagnostic = root / "metadata-generation-stderr-arm64.txt"
            with patch.dict(os.environ, {"SRCROOT": str(root), "CONFIGURATION_BUILD_DIR": str(root)}), \
                 contextlib.redirect_stdout(io.StringIO()):
                for text in ["/SDK/Header.h:12:3: error: bad declaration\n", "fatal error: missing SDK header\n"]:
                    diagnostic.write_text(text)
                    self.assertFalse(WRAPPER.retain_and_check_metadata("arm64", "iphonesimulator"))
                diagnostic.write_text("verbose: selector initWithValue:error: is available\n")
                self.assertTrue(WRAPPER.retain_and_check_metadata("arm64", "iphonesimulator"))

    def test_objc_headers_keep_their_existing_owner_and_import_paths_roundtrip_spaces(self):
        with tempfile.TemporaryDirectory(prefix="Hanlin metadata ") as name:
            root = Path(name)
            header = root / "Runtime-Swift.h"
            header.write_text("// generated header")
            module = root / "module.modulemap"
            WRAPPER.write_swift_module_map(module, header, "arm64")
            text = module.read_text()
            self.assertIn(str(header.resolve()), text)
            self.assertNotIn("HanlinNativeServicesBridge.h", text)
            flags = shlex.split(WRAPPER.metadata_flags(root, module, ROOT / "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport/include"))
            self.assertEqual(flags[0], "-fno-modules")
            self.assertIn(f"-fmodule-map-file={module}", flags)
            self.assertNotIn("-include", flags)

    def test_pinned_compiler_resources_survive_an_unrelated_working_directory(self):
        with tempfile.TemporaryDirectory(prefix="Hanlin metadata ") as name:
            root = Path(name)
            tool = root / "tool with spaces"
            resources = tool / "bin/lib/clang/17"
            (resources / "include").mkdir(parents=True)
            for header_name in ["stdbool.h", "stddef.h", "stdarg.h"]:
                (resources / "include" / header_name).write_text("// pinned builtin header fixture")
            launcher = root / "restored npm launcher"
            launcher.mkdir()
            with contextlib.chdir(launcher):
                flags = shlex.split(WRAPPER.metadata_resource_flags(tool))
            self.assertEqual(flags, ["-resource-dir", str(resources.resolve())])
            self.assertTrue((Path(flags[1]) / "include/stdbool.h").is_file())
            self.assertFalse((launcher / "lib/clang/17").exists())

    def test_missing_pinned_builtin_header_is_rejected_before_generator_dispatch(self):
        for missing in ["stdbool.h", "stddef.h", "stdarg.h"]:
            with self.subTest(missing=missing), tempfile.TemporaryDirectory() as name:
                tool = Path(name)
                headers = tool / "bin/lib/clang/17/include"
                headers.mkdir(parents=True)
                for header_name in ["stdbool.h", "stddef.h", "stdarg.h"]:
                    if header_name != missing:
                        (headers / header_name).write_text("// pinned builtin header fixture")
                with self.assertRaisesRegex(RuntimeError, "builtin headers missing:.*" + missing):
                    WRAPPER.metadata_resource_flags(tool)

    def test_upstream_success_without_bridge_metadata_fails_and_keeps_diagnostics(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            generator = root / "generator"
            generator.mkdir()
            upstream_source = 'def generate_metadata():\n    generator_call = ["./objc-metadata-generator", "-verbose",]\n    # clang arguments\n'
            (generator / "build-step-metadata-generator-upstream.py").write_text(upstream_source)
            installed_generator = generator / "build-step-metadata-generator.py"
            objroot = root / "intermediates"
            header = objroot / "GeneratedModuleMaps-iphonesimulator/HanlinNativeScriptRuntime-Swift.h"
            header.parent.mkdir(parents=True)
            header.write_text("// generated header")
            products = root / "products"
            products.mkdir()
            selected_framework = self.framework(products / "PackageFrameworks", "libssh2")
            shutil.copytree(selected_framework, products / selected_framework.name)
            diagnostic = products / "metadata-generation-stderr-arm64.txt"
            diagnostic.write_text("error: missing native module\n")
            (products / "metadata-arm64.bin").write_bytes(b"NSObject\0UIView\0")
            tool = root / "build/nativescript-metadata-tool"
            (tool / "bin").mkdir(parents=True)
            (tool / "bin/objc-metadata-generator").write_bytes(b"tool fixture")
            resource_dir = tool / "bin/lib/clang/17"
            (resource_dir / "include").mkdir(parents=True)
            for header_name in ["stdbool.h", "stddef.h", "stdarg.h"]:
                (resource_dir / "include" / header_name).write_text("// pinned builtin header fixture\n")
            scripts = root / "Scripts/NativeScript"
            scripts.mkdir(parents=True)
            (scripts / "build-metadata-tool.py").write_text("# pinned source fixture")
            (tool / "provenance.json").write_text(json.dumps({
                "generatorSHA256": hashlib.sha256(b"tool fixture").hexdigest(),
                "patchSourceSHA256": hashlib.sha256((scripts / "build-metadata-tool.py").read_bytes()).hexdigest()}))
            # This fixture exercises host metadata failure handling without
            # additional Core frameworks; their closure is explicit, as in a
            # prepared app, instead of relying on the repository's artifacts.
            artifacts = root / "Packages/HanlinNativeScriptRuntime/Artifacts"
            artifacts.mkdir(parents=True)
            (artifacts / "dependency-closure.json").write_text(json.dumps({"artifacts": []}))
            (artifacts / "native-api-usage.json").write_text(json.dumps({"uses": []}))
            sdk = root / "sdk"
            framework = sdk / "System/Library/Frameworks/UIKit.framework"
            (framework / "Modules").mkdir(parents=True)
            (framework / "Headers").mkdir()
            (framework / "Headers/UIKit.h").write_text("// SDK fixture")
            (framework / "Modules/module.modulemap").write_text('framework module UIKit { umbrella header "UIKit.h" }')
            env = {"OBJROOT": str(objroot), "SRCROOT": str(root), "TARGET_TEMP_DIR": str(root / "target"),
                   "PLATFORM_NAME": "iphonesimulator", "CONFIGURATION_BUILD_DIR": str(products), "SDKROOT": str(sdk),
                   "FRAMEWORK_SEARCH_PATHS": shlex.join([str(selected_framework.parent), str(products)])}
            for prepared in [False, True]:
                with self.subTest(prepared=prepared):
                    installed_generator.write_text("# HANLIN_METADATA_WRAPPER_V1\n" if prepared else upstream_source)
                    installed_before = installed_generator.read_bytes()
                    with patch.dict(os.environ, env), \
                         patch.object(WRAPPER.sys, "argv", ["wrapper", "arm64", "--generator-root", str(generator)]), \
                         patch.dict(sys.modules, {"metadata_public_headers": HEADERS}), \
                         patch.object(WRAPPER.subprocess, "run") as run, contextlib.redirect_stdout(io.StringIO()):
                        run.return_value.returncode = 0
                        self.assertEqual(WRAPPER.main(), 1)
                        self.assertEqual(run.call_args.args[0][-1], "arm64")
                        self.assertNotIn("--generator-root", run.call_args.args[0])
                        self.assertEqual(run.call_args.kwargs["cwd"], generator)
                        child_environment = run.call_args.kwargs["env"]
                        expected_view = root / "target/HanlinNativeScriptSwiftMetadata-arm64/Frameworks/0000"
                        self.assertEqual(shlex.split(child_environment["FRAMEWORK_SEARCH_PATHS"]), [str(expected_view)])
                        self.assertIn("-fno-modules", child_environment["OTHER_CFLAGS"])
                        compiler_flags = shlex.split(child_environment["OTHER_CFLAGS"])
                        self.assertIn("-resource-dir", compiler_flags)
                        self.assertEqual(compiler_flags[compiler_flags.index("-resource-dir") + 1],
                                         str(resource_dir.resolve()))
                        self.assertEqual(child_environment["HANLIN_METADATA_GENERATOR"], str(tool / "bin/objc-metadata-generator"))
                    self.assertEqual(installed_generator.read_bytes(), installed_before)
            retained = root / "build/acceptance/nativescript-metadata/iphonesimulator-arm64"
            self.assertTrue((retained / "FrameworkSearchView.inventory.json").is_file())
            self.assertEqual((retained / diagnostic.name).read_bytes(), diagnostic.read_bytes())
            self.assertEqual((retained / "metadata-arm64.bin").read_bytes(), b"NSObject\0UIView\0")
            self.assertIn('"HanlinNativeServicesBridge": false', (retained / "visibility.json").read_text())
            # Discovery errors must also keep their provenance before cleanup;
            # the generator must never run after differing copies are found.
            duplicate = root / "duplicate-products/UIKit.framework"
            shutil.copytree(framework, duplicate)
            (duplicate / "Headers/UIKit.h").write_text("// conflicting SDK declaration")
            env["FRAMEWORK_SEARCH_PATHS"] = shlex.quote(str(duplicate.parent))
            with patch.dict(os.environ, env), patch.object(WRAPPER, "__file__", str(generator / "wrapper.py")), \
                 patch.object(WRAPPER.sys, "argv", ["wrapper", "arm64"]), \
                 patch.dict(sys.modules, {"metadata_public_headers": HEADERS}), \
                 patch.object(WRAPPER.subprocess, "run") as run:
                with self.assertRaisesRegex(RuntimeError, "Conflicting framework/module headers"):
                    WRAPPER.main()
                run.assert_not_called()
            inventory = json.loads((retained / "HanlinMetadataInput.inventory.json").read_text())
            self.assertEqual(inventory[-1]["status"], "CONFLICT")
            self.assertEqual(inventory[0]["path"], str(duplicate.resolve()))


if __name__ == "__main__":
    unittest.main()
