"""Focused exporter integrity tests; fixture bytes are never native acceptance evidence."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import shutil
import stat
import tempfile
import unittest
from unittest.mock import patch
import zipfile

SCRIPT = Path(__file__).resolve().parents[1] / "native_artifacts.py"
spec = importlib.util.spec_from_file_location("native_artifacts", SCRIPT)
native = importlib.util.module_from_spec(spec)
spec.loader.exec_module(native)


def versioned_fixture(root):
    # This small fixture checks packaging behavior only. The source-bound
    # acceptance also exports both genuine, locked NativeScript frameworks.
    source = root / "Versioned.xcframework"
    source.mkdir()
    libraries = []
    for variant in ("device", "simulator", "maccatalyst"):
        identifier = "ios-arm64" + ("-" + variant if variant != "device" else "")
        framework = source / identifier / "Versioned.framework"
        version = framework / "Versions/A" if variant == "maccatalyst" else framework
        metadata = version / "Resources/Info.plist" if variant == "maccatalyst" else version / "Info.plist"
        metadata.parent.mkdir(parents=True)
        metadata.write_bytes(plistlib.dumps({"CFBundleExecutable": "Versioned"}))
        (version / "Versioned").write_bytes(b"!<arch>\npackaging-only-test-fixture")
        (version / "Versioned").chmod(0o755)
        if variant == "maccatalyst":
            (framework / "Versions/Current").symlink_to("A")
            (framework / "Resources").symlink_to("Versions/Current/Resources")
        binary = "Versioned.framework/" + ("Versions/Current/" if variant == "maccatalyst" else "") + "Versioned"
        libraries.append({"LibraryIdentifier": identifier, "LibraryPath": "Versioned.framework",
                          "BinaryPath": binary, "SupportedPlatform": "ios", "SupportedArchitectures": ["arm64"],
                          **({"SupportedPlatformVariant": variant} if variant != "device" else {})})
    (source / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": libraries}))
    return source, libraries


def same_xcode_swift_fixture(root, target):
    """Original published layout; bytes exercise validation, never native import."""
    source = root / f"{target}.xcframework"
    source.mkdir(parents=True)
    libraries, members = [], []
    for identifier, variant, triples in (
        ("ios-arm64", None, ("arm64-apple-ios",)),
        ("ios-arm64_x86_64-simulator", "simulator",
         ("arm64-apple-ios-simulator", "x86_64-apple-ios-simulator")),
    ):
        framework = source / identifier / f"{target}.framework"
        modules = framework / "Modules" / f"{target}.swiftmodule"
        (modules / "Project").mkdir(parents=True)
        (framework / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": target}))
        (framework / target).write_bytes(b"!<arch>\npackaging-only-swift-metadata-fixture")
        (framework / "Modules/module.modulemap").write_text(f"framework module {target} {{}}\n")
        for triple in triples:
            (modules / f"{triple}.abi.json").write_text("{}\n")
            for member in (f"{triple}.swiftmodule", f"{triple}.swiftdoc",
                           f"Project/{triple}.swiftsourceinfo"):
                path = modules / member
                path.write_bytes(b"packaging-only-metadata: " + member.encode())
                members.append(path)
        libraries.append({"LibraryIdentifier": identifier, "LibraryPath": f"{target}.framework",
                          "SupportedPlatform": "ios",
                          "SupportedArchitectures": ["arm64", "x86_64"] if variant else ["arm64"],
                          **({"SupportedPlatformVariant": variant} if variant else {})})
    (source / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": libraries}))
    return source, members


class NativeArtifactsTests(unittest.TestCase):
    def test_same_xcode_swift_metadata_roundtrip_preserves_catalog_slice_schema(self):
        for target in ("ExpoUI", "ExpoAsset"):
            with self.subTest(target=target), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                source, members = same_xcode_swift_fixture(root, target)
                libraries = native.framework_libraries(source, target)
                self.assertFalse(list(source.rglob("*.swiftinterface")))
                self.assertTrue(all(set(item) == {"identifier", "platform", "variant",
                    "architectures", "binary", "binarySHA256"} for item in libraries))
                archive = root / f"{target}.zip"
                native.archive_paths(archive, [(source, native.PurePosixPath(source.name))])
                output = root / "installed"
                output.mkdir()
                native.extract_verified(archive, native.digest(archive), output, source.name)
                restored = output / source.name
                self.assertEqual(native.framework_libraries(restored, target), libraries)
                for member in members:
                    self.assertEqual((restored / member.relative_to(source)).read_bytes(), member.read_bytes())

    def test_same_xcode_swift_metadata_requires_each_architecture_and_original_kind(self):
        for target in ("ExpoUI", "ExpoAsset"):
            for member_index in range(9):
                for mutation in ("missing", "empty"):
                    with self.subTest(target=target, member=member_index, mutation=mutation):
                        with tempfile.TemporaryDirectory() as directory:
                            source, members = same_xcode_swift_fixture(Path(directory), target)
                            libraries = native.framework_libraries(source, target)
                            member = members[member_index]
                            member.unlink() if mutation == "missing" else member.write_bytes(b"")
                            with self.assertRaisesRegex(ValueError, "same-Xcode Swift metadata"):
                                native.verify_framework_identity(source, {"target": target, "libraries": libraries})
                            for library in libraries:
                                self.assertEqual(native.digest(source / library["binary"]), library["binarySHA256"])

    def test_same_xcode_swift_metadata_rejects_abi_only_missing_tree_and_foreign_link(self):
        for mutation in ("abi-only", "missing-tree", "foreign-link"):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                source, members = same_xcode_swift_fixture(root, "ExpoUI")
                libraries = native.framework_libraries(source, "ExpoUI")
                if mutation == "abi-only":
                    for member in members:
                        member.unlink()
                    self.assertEqual(len(list(source.rglob("*.abi.json"))), 3)
                elif mutation == "missing-tree":
                    shutil.rmtree(members[0].parent)
                else:
                    foreign = root / "foreign.swiftmodule"
                    foreign.write_bytes(members[0].read_bytes())
                    members[0].unlink()
                    members[0].symlink_to(foreign)
                with self.assertRaises(ValueError):
                    native.verify_framework_identity(source, {"target": "ExpoUI", "libraries": libraries})

    def test_check_and_cached_install_reject_missing_swift_module_without_io(self):
        for operation in ("check", "install"):
            with self.subTest(operation=operation), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                source, members = same_xcode_swift_fixture(root / "Packages/HanlinExpoRuntime/Artifacts", "ExpoUI")
                item = {"target": "ExpoUI", "kind": "xcframework", "installPath": native.TARGETS["ExpoUI"],
                        "checksum": "a" * 64, "libraries": native.framework_libraries(source, "ExpoUI")}
                catalog = {"state": "published", "releaseTag": "fixture-release",
                           "artifacts": [item], "supportArtifacts": []}
                receipt = root / ".hanlin-sdk/native-artifacts-installed.json"
                native.json_write(receipt, {"paths": {item["installPath"]: item["checksum"]}})
                before = receipt.read_bytes()
                members[3].unlink()  # Actual arm64 Simulator import is absent; native bytes still match.
                with patch.object(native, "verify_source_inputs", return_value="source-fixture"), \
                        patch.object(native, "source_commit", return_value="source-fixture"), \
                        patch.object(native, "download", side_effect=AssertionError("Must not download")):
                    with self.assertRaisesRegex(ValueError, "same-Xcode Swift metadata"):
                        if operation == "check":
                            native.verify_installed_source(catalog, root, ["ExpoUI"], False)
                        else:
                            native.install(catalog, root, root / "cache", ["ExpoUI"], False)
                self.assertEqual(receipt.read_bytes(), before)
                self.assertFalse((root / "cache").exists())

    def test_archive_roundtrip_preserves_bytes_permissions_and_internal_symlinks(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "Native.xcframework"
            source.mkdir()
            binary = source / "binary"
            binary.write_bytes(b"archive-integrity-fixture")
            binary.chmod(0o755)
            (source / "current").symlink_to("binary")
            first, second = root / "first.zip", root / "second.zip"
            native.archive_paths(first, [(source, native.PurePosixPath(source.name))])
            os.utime(binary, (1_700_000_000, 1_700_000_000))
            native.archive_paths(second, [(source, native.PurePosixPath(source.name))])
            self.assertEqual(native.digest(first), native.digest(second))
            output = root / "installed"
            output.mkdir()
            native.extract_verified(first, native.digest(first), output, source.name)
            self.assertEqual((output / source.name / "current").read_bytes(), binary.read_bytes())
            self.assertTrue((output / source.name / "current").is_symlink())
            self.assertTrue((output / source.name / "binary").stat().st_mode & stat.S_IXUSR)

    def test_extract_reexport_preserves_every_unix_member_and_archive_digest(self):
        # Real packaging semantics only; this fixture is not native acceptance.
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "Native.xcframework"
            sealed = source / "Versions/A/_CodeSignature"
            sealed.mkdir(parents=True)
            (source / "Versions/A/binary").write_bytes(b"packaging-only-fixture")
            (source / "Versions/A/binary").chmod(0o751)
            manifest = b'{"fixture":"original-prepared-bytes"}\n'
            (source / "Versions/A/.artifact-manifest.json").write_bytes(manifest)
            (sealed / "CodeResources").write_bytes(plistlib.dumps({
                "files2": {".artifact-manifest.json": {
                    "hash2": hashlib.sha256(manifest).digest()}}}))
            (source / "Versions/Current").symlink_to("A")
            (source / "binary").symlink_to("Versions/Current/binary")
            source.chmod(0o750)
            (source / "Versions").chmod(0o700)
            (source / "Versions/A").chmod(0o550)
            sealed.chmod(0o700)
            first, second = root / "first.zip", root / "second.zip"
            installed = root / "installed"
            installed.mkdir()
            try:
                native.archive_paths(first, [(source, native.PurePosixPath(source.name))])
                native.extract_verified(first, native.digest(first), installed, source.name)
                native.archive_paths(second, [(installed / source.name, native.PurePosixPath(source.name))])
                with zipfile.ZipFile(first) as left, zipfile.ZipFile(second) as right:
                    # Prepared manifests are original sealed resources, even when they
                    # contain timestamps. Retain their exact bytes and original seal.
                    manifest_name = "Native.xcframework/Versions/A/.artifact-manifest.json"
                    seal_name = "Native.xcframework/Versions/A/_CodeSignature/CodeResources"
                    self.assertEqual(left.read(manifest_name), manifest)
                    self.assertEqual(left.read(seal_name), (sealed / "CodeResources").read_bytes())
                    seal = plistlib.loads(left.read(seal_name))
                    self.assertEqual(hashlib.sha256(left.read(manifest_name)).digest(),
                                     seal["files2"][".artifact-manifest.json"]["hash2"])
                    self.assertEqual((installed / source.name / "Versions/A/.artifact-manifest.json").read_bytes(),
                                     manifest)
                    left_rows = [(item.filename, item.external_attr, item.create_system,
                                  item.date_time, item.compress_type, left.read(item))
                                 for item in left.infolist()]
                    right_rows = [(item.filename, item.external_attr, item.create_system,
                                   item.date_time, item.compress_type, right.read(item))
                                  for item in right.infolist()]
                    self.assertEqual(left_rows, right_rows)
                self.assertEqual(first.read_bytes(), second.read_bytes())
                self.assertEqual(native.digest(first), native.digest(second))
                self.assertEqual((installed / source.name / "binary").read_bytes(),
                                 b"packaging-only-fixture")
            finally:
                # Restore traversal/write access only within the disposable fixture.
                for tree in (source, installed / source.name):
                    if tree.exists():
                        for path in (tree, tree / "Versions", tree / "Versions/A",
                                     tree / "Versions/A/_CodeSignature"):
                            if path.is_dir() and not path.is_symlink():
                                path.chmod(0o755)


    def test_extract_restores_directory_modes_independently_of_umask(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "Native.xcframework"
            (source / "Headers").mkdir(parents=True)
            (source / "Headers/header.h").write_bytes(b"original-header")
            source.chmod(0o755)
            (source / "Headers").chmod(0o700)
            archive = root / "native.zip"
            native.archive_paths(archive, [(source, native.PurePosixPath(source.name))])
            installed = root / "installed"
            installed.mkdir()
            prior_umask = os.umask(0o077)
            try:
                native.extract_verified(archive, native.digest(archive), installed, source.name)
            finally:
                os.umask(prior_umask)
            self.assertEqual(stat.S_IMODE((installed / source.name).stat().st_mode), 0o755)
            self.assertEqual(stat.S_IMODE((installed / source.name / "Headers").stat().st_mode), 0o700)
            self.assertEqual((installed / source.name / "Headers/header.h").read_bytes(),
                             b"original-header")


    def test_directory_mode_restoration_failure_is_refused(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            archive = root / "native.zip"
            with zipfile.ZipFile(archive, "w") as stream:
                item = zipfile.ZipInfo("Native.xcframework/")
                item.create_system = 3
                item.external_attr = (stat.S_IFDIR | 0o700) << 16
                stream.writestr(item, b"")
            installed = root / "installed"
            installed.mkdir()
            prior_umask = os.umask(0o022)
            try:
                with patch.object(Path, "chmod", return_value=None):
                    with self.assertRaisesRegex(ValueError, "directory permissions changed"):
                        native.extract_verified(archive, native.digest(archive), installed,
                                                "Native.xcframework")
            finally:
                os.umask(prior_umask)


    def test_versioned_framework_metadata_binary_paths_and_link_chain_roundtrip(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source, _ = versioned_fixture(root)
            libraries = native.framework_libraries(source, "Versioned")
            self.assertEqual(len(libraries), 3)
            catalyst = next(item for item in libraries if item["variant"] == "maccatalyst")
            self.assertEqual(catalyst["binary"], "ios-arm64-maccatalyst/Versioned.framework/Versions/A/Versioned")
            archive = root / "Versioned.xcframework.zip"
            native.archive_paths(archive, [(source, native.PurePosixPath(source.name))])
            catalog = {"artifacts": [{"archive": archive.name, "checksum": native.digest(archive),
                "bytes": archive.stat().st_size, "kind": "xcframework", "root": source.name,
                "target": "Versioned", "libraries": libraries}], "supportArtifacts": []}
            native.verify(catalog, root)
            output = root / "installed"
            output.mkdir()
            native.extract_verified(archive, native.digest(archive), output, source.name)
            self.assertEqual(native.framework_libraries(output / source.name, "Versioned"), libraries)
            framework = output / source.name / "ios-arm64-maccatalyst/Versioned.framework"
            self.assertTrue((framework / "Resources").is_symlink())
            self.assertTrue((framework / "Versions/Current").is_symlink())
            self.assertEqual((framework / "Resources/Info.plist").read_bytes(),
                             (framework / "Versions/A/Resources/Info.plist").read_bytes())
            self.assertTrue((framework / "Versions/A/Versioned").stat().st_mode & stat.S_IXUSR)

    def test_versioned_framework_rejects_foreign_binary_metadata_and_missing_platform(self):
        for mutation in ("foreign_binary", "executable_mismatch", "foreign_metadata", "missing_simulator"):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                source, libraries = versioned_fixture(root)
                item = libraries[-1]
                framework = source / item["LibraryIdentifier"] / item["LibraryPath"]
                if mutation == "foreign_binary":
                    item["BinaryPath"] = "Other.framework/Versioned"
                elif mutation == "executable_mismatch":
                    item["BinaryPath"] = "Versioned.framework/Versions/A/AnotherName"
                elif mutation == "foreign_metadata":
                    (framework / "Resources").unlink()
                    (framework / "Resources").symlink_to(root)
                    (root / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": "Versioned"}))
                else:
                    libraries[:] = [value for value in libraries if value.get("SupportedPlatformVariant") != "simulator"]
                (source / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": libraries}))
                with self.assertRaises(ValueError):
                    native.framework_libraries(source, "Versioned")

    def test_deferred_internal_links_still_reject_a_resolved_escape(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            archive = root / "chain.zip"
            with zipfile.ZipFile(archive, "w") as stream:
                stream.writestr("Native.xcframework/deep/keep", b"fixture")
                for name, target in (("alias", ".."), ("escape", "alias/../../outside")):
                    info = zipfile.ZipInfo("Native.xcframework/deep/" + name)
                    info.create_system = 3
                    info.external_attr = (stat.S_IFLNK | 0o777) << 16
                    stream.writestr(info, target)
            output = root / "installed"
            output.mkdir()
            with self.assertRaisesRegex(ValueError, "escapes its root"):
                native.extract_verified(archive, native.digest(archive), output, "Native.xcframework")

    def test_corrupt_checksum_stops_before_installing_any_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            archive = root / "artifact.zip"
            with zipfile.ZipFile(archive, "w") as stream:
                stream.writestr("Native.xcframework/Info.plist", b"data")
            output = root / "installed"
            output.mkdir()
            with self.assertRaisesRegex(ValueError, "checksum mismatch"):
                native.extract_verified(archive, "0" * 64, output, "Native.xcframework")
            self.assertEqual(list(output.iterdir()), [])

    def test_archive_paths_and_symlinks_cannot_escape_installation(self):
        cases = [
            [("../outside", b"bad", False)],
            [("Native.xcframework/../outside", b"bad", False)],
            [("Native.xcframework/link", b"../../outside", True)],
            [("Native.xcframework/link", b"target", True),
             ("Native.xcframework/link/child", b"bad", False)],
        ]
        for members in cases:
            with self.subTest(members=members), tempfile.TemporaryDirectory() as directory:
                archive = Path(directory) / "bad.zip"
                with zipfile.ZipFile(archive, "w") as stream:
                    for name, data, symlink in members:
                        info = zipfile.ZipInfo(name)
                        info.create_system = 3
                        info.external_attr = ((stat.S_IFLNK | 0o777) if symlink else (stat.S_IFREG | 0o644)) << 16
                        stream.writestr(info, data)
                with zipfile.ZipFile(archive) as stream:
                    with self.assertRaises(ValueError):
                        native.archive_members(stream, "Native.xcframework")

    def test_missing_or_non_native_slices_are_not_publishable(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "NodeMobile.xcframework"
            source.mkdir()
            libraries = []
            for variant in ("device", "simulator"):
                identifier = "ios-arm64" + ("-simulator" if variant == "simulator" else "")
                libraries.append({"LibraryIdentifier": identifier, "LibraryPath": "libNodeMobile.a",
                                  "SupportedPlatform": "ios", "SupportedArchitectures": ["arm64"],
                                  **({"SupportedPlatformVariant": "simulator"} if variant == "simulator" else {})})
                (source / identifier).mkdir()
            (source / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": libraries}))
            with self.assertRaisesRegex(ValueError, "Missing prepared library"):
                native.framework_libraries(source, "NodeMobile")
            for item in libraries:
                (source / item["LibraryIdentifier"] / item["LibraryPath"]).write_text("not a real native binary")
            with self.assertRaisesRegex(ValueError, "Not a native"):
                native.framework_libraries(source, "NodeMobile")

    def test_selected_install_does_not_download_unrelated_runtime_or_host_support(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            spec = importlib.util.spec_from_file_location("native_selection_fixture",
                Path(__file__).with_name("test_native_provenance.py"))
            fixture_module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(fixture_module)
            fixture = fixture_module.NativeSourceFixture(root)
            sdk = fixture.sdk
            fixture.catalog["artifacts"].append({"target": "Python"})
            fixture.catalog["supportArtifacts"].append({"target": "HanlinExpoHeaderSupport"})
            shutil.rmtree(sdk / "Vendor")
            fixture.host_archive.unlink()
            fixture.native_receipt.unlink()
            requested = []
            def get(item, cache):
                requested.append(item["target"])
                return fixture.archives[item["target"]]
            # Slice acceptance remains bound to the genuine frozen Node artifact.
            # The fixture now also carries pinned sources and a valid Host ZIP.
            with patch.object(native, "download", side_effect=get):
                native.install(fixture.catalog, sdk, root / "cache", ["NodeMobile"], True)
            self.assertEqual(requested, ["NodeMobile", "HanlinExpoWidgetRuntimeSupport", "HanlinNodeHostSupport"])
            self.assertTrue((sdk / "AI_HLY/RuntimeHostResources.zip").is_file())
            self.assertFalse((sdk / "Vendor/Python").exists())
            # Node's canonical SDK fingerprint needs this small resource
            # carrier, but no Expo framework, headers or other source payload.
            expo_root = sdk / "Packages/HanlinExpoRuntime"
            self.assertEqual({str(path.relative_to(sdk)) for path in expo_root.rglob("*") if path.is_file()},
                             native.PREPARED_WIDGET_FILES)
            self.assertFalse((expo_root / "Artifacts").exists())

    def test_catalog_rejects_retargeted_url_and_changed_content_identity(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            checksum = "a" * 64
            identity = hashlib.sha256(json.dumps({"NodeMobile": checksum}, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
            tag = "sdk-native-v1-" + identity
            item = {"target": "NodeMobile", "kind": "xcframework",
                    "installPath": native.TARGETS["NodeMobile"], "root": "NodeMobile.xcframework",
                    "archive": "NodeMobile.xcframework.zip", "checksum": checksum,
                    "url": f"https://github.com/{native.REPOSITORY}/releases/download/{tag}/NodeMobile.xcframework.zip"}
            catalog = {"schemaVersion": 1, "repository": native.REPOSITORY, "releaseTag": tag,
                       "artifacts": [item], "supportArtifacts": []}
            path = root / "catalog.json"
            native.json_write(path, catalog)
            self.assertEqual(native.load_catalog(path)["releaseTag"], tag)
            item["url"] = "https://example.invalid/unpinned.zip"
            native.json_write(path, catalog)
            with self.assertRaisesRegex(ValueError, "URL does not match"):
                native.load_catalog(path)
            item["url"] = f"https://github.com/{native.REPOSITORY}/releases/download/{tag}/NodeMobile.xcframework.zip"
            item["checksum"] = "b" * 64
            native.json_write(path, catalog)
            with self.assertRaisesRegex(ValueError, "content identity mismatch"):
                native.load_catalog(path)


class NativeLibffiInstallTests(unittest.TestCase):
    """Real Git/ZIP installation checks; tiny library bytes are protocol fixtures only."""

    def fixture(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-libffi-install-")
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        spec = importlib.util.spec_from_file_location("libffi_source_fixture",
            Path(__file__).with_name("test_native_provenance.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        fixture = module.NativeSourceFixture(root)
        fixture.libffi = fixture.sdk / native.TARGETS["Libffi"]
        fixture.prepared_libffi = root / "Libffi.xcframework"
        fixture.prepared_libffi.mkdir()
        libraries = []
        for variant in ("device", "simulator"):
            identifier = "ios-arm64" + ("-simulator" if variant == "simulator" else "")
            headers = fixture.prepared_libffi / identifier / "Headers"
            headers.mkdir(parents=True)
            for name in ("ffi.h", "ffitarget.h"):
                (headers / name).write_text("original tracked " + variant + " " + name + "\n")
            libraries.append({"LibraryIdentifier": identifier, "LibraryPath": "libffi.a",
                "SupportedPlatform": "ios", "SupportedArchitectures": ["arm64"],
                **({"SupportedPlatformVariant": "simulator"} if variant == "simulator" else {})})
        (fixture.prepared_libffi / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": libraries}))
        shutil.copytree(fixture.prepared_libffi, fixture.libffi)
        fixture.git("add", native.TARGETS["Libffi"])
        fixture.git("commit", "-m", "Original tracked Libffi scaffold without binaries")
        for library in libraries:
            (fixture.prepared_libffi / library["LibraryIdentifier"] / "libffi.a").write_bytes(
                b"!<arch>\nLibffi-install-protocol-fixture-only")
        fixture.libffi_item = {"target": "Libffi", "kind": "xcframework",
            "root": "Libffi.xcframework", "installPath": native.TARGETS["Libffi"],
            "archive": "Libffi.xcframework.zip",
            "libraries": native.framework_libraries(fixture.prepared_libffi, "Libffi")}
        fixture.catalog["artifacts"] = [fixture.libffi_item]
        fixture.catalog["supportArtifacts"] = []
        self.repack(fixture)
        fixture.native_receipt.unlink()
        return fixture

    def repack(self, fixture):
        archive = fixture.root / "Libffi.xcframework.zip"
        native.archive_paths(archive, [(fixture.prepared_libffi, native.PurePosixPath("Libffi.xcframework"))])
        item = fixture.libffi_item
        item.update(checksum=native.digest(archive), bytes=archive.stat().st_size)
        identity = hashlib.sha256(json.dumps({"Libffi": item["checksum"]},
            sort_keys=True, separators=(",", ":")).encode()).hexdigest()
        tag = "sdk-native-v1-" + identity
        item["url"] = f"https://github.com/{native.REPOSITORY}/releases/download/{tag}/{item['archive']}"
        fixture.catalog.update(releaseTag=tag, contentSHA256=identity)
        native.json_write(fixture.sdk / "docs/native-artifacts.json", fixture.catalog)
        fixture.git("add", "docs/native-artifacts.json")
        fixture.git("commit", "--allow-empty", "-m", "Immutable Libffi fixture catalog")
        fixture.cache.mkdir(exist_ok=True)
        shutil.copyfile(archive, fixture.cache / (item["checksum"] + "-" + item["archive"]))
        fixture.catalog = native.load_catalog(fixture.sdk / "docs/native-artifacts.json")
        fixture.libffi_item = fixture.catalog["artifacts"][0]

    def snapshot(self, root):
        result = {}
        for path in (root, *root.rglob("*")):
            mode = path.lstat().st_mode
            result[str(path.relative_to(root))] = (
                stat.S_IMODE(mode),
                ("link", os.readlink(path)) if stat.S_ISLNK(mode) else
                ("file", path.read_bytes()) if stat.S_ISREG(mode) else ("directory",))
        return result

    def install(self, fixture):
        # Preloaded immutable ZIPs exercise the real downloader/cache verification;
        # no network, native compiler, replacement installer, or slice-validator stub.
        with patch.object(native.urllib.request, "urlopen", side_effect=AssertionError("Unexpected network")):
            native.install(fixture.catalog, fixture.sdk, fixture.cache, ["Libffi"], False)

    def refused_unchanged(self, fixture):
        before = self.snapshot(fixture.libffi)
        with self.assertRaises((ValueError, OSError)):
            self.install(fixture)
        self.assertEqual(self.snapshot(fixture.libffi), before)
        self.assertFalse(fixture.native_receipt.exists())
        self.assertFalse(list(fixture.sdk.glob("hanlin-sdk-install-*")))

    def test_pristine_tracked_libffi_gains_slices_preserving_source_and_modes(self):
        fixture = self.fixture()
        before = self.snapshot(fixture.libffi)
        with self.assertRaisesRegex(ValueError, "Missing prepared library"):
            native.verify_installed_source(fixture.catalog, fixture.sdk, ["Libffi"], False)
        self.install(fixture)
        after = self.snapshot(fixture.libffi)
        self.assertEqual({name: after[name] for name in before}, before)
        self.assertEqual(set(after) - set(before), {"ios-arm64/libffi.a", "ios-arm64-simulator/libffi.a"})
        self.assertEqual(native.framework_libraries(fixture.libffi, "Libffi"), fixture.libffi_item["libraries"])
        verified = native.verify_installed_source(fixture.catalog, fixture.sdk, None, False)
        self.assertEqual(verified["selectedRecords"], ["Libffi"])
        receipt = fixture.native_receipt.read_bytes()
        self.assertEqual(json.loads(receipt)["paths"], {native.TARGETS["Libffi"]: fixture.libffi_item["checksum"]})
        fixture.git("diff", "--exit-code", "HEAD", "--", native.TARGETS["Libffi"])
        with patch.object(native, "download", side_effect=AssertionError("Managed Libffi should be reused")):
            self.install(fixture)
        self.assertEqual(fixture.native_receipt.read_bytes(), receipt)

    def sparse_cached_libffi(self, fixture):
        with (fixture.sdk / ".git/info/exclude").open("a") as excludes:
            excludes.write(f"\n/{native.TARGETS['Libffi']}/**/*.a\n")
        fixture.git("status", "--short")
        fixture.git("sparse-checkout", "set", "--no-cone", "/.gitignore")
        self.assertFalse((fixture.libffi / "Info.plist").exists())
        for library in fixture.libffi_item["libraries"]:
            self.assertTrue((fixture.libffi / library["binary"]).is_file())

    def test_cached_libffi_repairs_sparse_checkout_only_from_matching_release(self):
        fixture = self.fixture()
        self.install(fixture)
        before = self.snapshot(fixture.libffi)
        receipt = fixture.native_receipt.read_bytes()
        self.sparse_cached_libffi(fixture)
        with self.assertRaisesRegex(ValueError, "Incomplete cached Libffi"):
            native.verify_installed_source(fixture.catalog, fixture.sdk, ["Libffi"], False)
        self.assertFalse((fixture.libffi / "Info.plist").exists())
        self.install(fixture)
        self.assertEqual(self.snapshot(fixture.libffi), before)
        self.assertEqual(fixture.native_receipt.read_bytes(), receipt)
        with patch.object(native, "download", side_effect=AssertionError("no repeat download")):
            self.install(fixture)
            native.verify_installed_source(fixture.catalog, fixture.sdk, ["Libffi"], False)

        self.sparse_cached_libffi(fixture)
        binary = fixture.libffi / fixture.libffi_item["libraries"][0]["binary"]
        original = binary.read_bytes()
        binary.write_bytes(b"changed archive")
        with self.assertRaisesRegex(ValueError, "modified installed Libffi slice"):
            self.install(fixture)
        self.assertFalse((fixture.libffi / "Info.plist").exists())
        self.assertEqual(binary.read_bytes(), b"changed archive")

        binary.write_bytes(original)
        header = fixture.libffi / "ios-arm64/Headers/ffi.h"
        header.parent.mkdir(parents=True, exist_ok=True)
        header.write_bytes(b"edited")
        with self.assertRaises(ValueError):
            self.install(fixture)
        self.assertFalse((fixture.libffi / "Info.plist").exists())
        self.assertEqual(header.read_bytes(), b"edited")

    def test_cached_libffi_refuses_archive_metadata_that_disagrees_with_git(self):
        fixture = self.fixture()
        self.install(fixture)
        header = fixture.prepared_libffi / "ios-arm64/Headers/ffi.h"
        header.write_bytes(b"different published header")
        self.repack(fixture)
        native.json_write(fixture.native_receipt, {"releaseTag": fixture.catalog["releaseTag"], "paths": {
            native.TARGETS["Libffi"]: fixture.libffi_item["checksum"]}})
        self.sparse_cached_libffi(fixture)
        before = self.snapshot(fixture.libffi)
        receipt = fixture.native_receipt.read_bytes()
        with self.assertRaisesRegex(ValueError, "Published Libffi metadata differs from pinned source"):
            self.install(fixture)
        self.assertEqual(self.snapshot(fixture.libffi), before)
        self.assertEqual(fixture.native_receipt.read_bytes(), receipt)

    def test_dirty_missing_extra_and_mode_changed_source_are_refused(self):
        for mutation in ("dirty", "staged_dirty", "missing", "extra_file", "extra_directory", "mode"):
            with self.subTest(mutation=mutation):
                fixture = self.fixture()
                header = fixture.libffi / "ios-arm64/Headers/ffi.h"
                if mutation in ("dirty", "staged_dirty"):
                    header.write_text("edited source\n")
                    if mutation == "staged_dirty":
                        fixture.git("add", str(header.relative_to(fixture.sdk)))
                elif mutation == "missing":
                    header.unlink()
                elif mutation == "extra_file":
                    (fixture.libffi / "untracked").write_text("owned data must survive")
                elif mutation == "extra_directory":
                    (fixture.libffi / "untracked-empty-directory").mkdir()
                else:
                    fixture.git("config", "core.filemode", "false")
                    header.chmod(0o755)
                self.refused_unchanged(fixture)

    def test_symlinked_tracked_files_directories_and_root_are_refused(self):
        for mutation in ("file", "directory", "root"):
            with self.subTest(mutation=mutation):
                fixture = self.fixture()
                if mutation == "file":
                    header = fixture.libffi / "ios-arm64/Headers/ffi.h"
                    header.unlink()
                    header.symlink_to("ffitarget.h")
                elif mutation == "directory":
                    directory = fixture.libffi / "ios-arm64/Headers"
                    saved = fixture.sdk / "original-headers"
                    directory.rename(saved)
                    directory.symlink_to(saved)
                else:
                    saved = fixture.sdk / "original-libffi"
                    fixture.libffi.rename(saved)
                    fixture.libffi.symlink_to(saved)
                self.refused_unchanged(fixture)

    def test_archive_cannot_change_tracked_source_bytes_or_modes(self):
        for mutation in ("header_bytes", "header_mode", "missing_header", "directory_mode"):
            with self.subTest(mutation=mutation):
                fixture = self.fixture()
                header = fixture.prepared_libffi / "ios-arm64/Headers/ffi.h"
                if mutation == "header_bytes":
                    header.write_text("published but different header\n")
                elif mutation == "header_mode":
                    header.chmod(0o755)
                elif mutation == "missing_header":
                    header.unlink()
                else:
                    header.parent.chmod(0o700)
                self.repack(fixture)
                self.refused_unchanged(fixture)

    def test_missing_or_changed_published_binary_rejects_before_replacement(self):
        for mutation in ("missing_binary", "changed_binary"):
            with self.subTest(mutation=mutation):
                fixture = self.fixture()
                library = fixture.prepared_libffi / "ios-arm64-simulator/libffi.a"
                if mutation == "missing_binary":
                    library.unlink()
                else:
                    library.write_bytes(b"!<arch>\ndifferent-library-bytes")
                # Updating the ZIP identity must not replace the expected slice identity.
                self.repack(fixture)
                with patch.object(Path, "rename", side_effect=AssertionError("Replacement before slice validation")):
                    self.refused_unchanged(fixture)

    def test_untracked_or_already_completed_libffi_without_receipt_is_not_adopted(self):
        for mutation in ("untracked_scaffold", "unmanaged_binaries"):
            with self.subTest(mutation=mutation):
                fixture = self.fixture()
                if mutation == "untracked_scaffold":
                    fixture.git("rm", "-r", "--cached", native.TARGETS["Libffi"])
                    fixture.git("commit", "-m", "No tracked Libffi scaffold")
                else:
                    for library in fixture.libffi_item["libraries"]:
                        shutil.copyfile(fixture.prepared_libffi / library["binary"], fixture.libffi / library["binary"])
                self.refused_unchanged(fixture)

    def test_failed_staged_rename_restores_pristine_tree_and_omits_receipt(self):
        fixture = self.fixture()
        before = self.snapshot(fixture.libffi)
        original_rename = Path.rename
        attempted = []
        def fail_replacement(path, target):
            if path.name == "Libffi.xcframework" and path.parent.name.startswith("hanlin-sdk-install-"):
                attempted.append(str(path))
                raise OSError("injected staged rename failure")
            return original_rename(path, target)
        with patch.object(Path, "rename", new=fail_replacement):
            with self.assertRaisesRegex(OSError, "injected staged rename failure"):
                self.install(fixture)
        self.assertEqual(len(attempted), 1)
        self.assertEqual(self.snapshot(fixture.libffi), before)
        self.assertFalse(fixture.native_receipt.exists())
        self.assertFalse(list(fixture.sdk.glob("hanlin-sdk-install-*")))

    def test_other_unmanaged_frameworks_are_still_refused(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-other-artifact-")
        self.addCleanup(temporary.cleanup)
        spec = importlib.util.spec_from_file_location("other_source_fixture",
            Path(__file__).with_name("test_native_provenance.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        fixture = module.NativeSourceFixture(Path(temporary.name))
        fixture.native_receipt.unlink()
        before = self.snapshot(fixture.sdk / native.TARGETS["NodeMobile"])
        with patch.object(native, "download", return_value=fixture.archives["NodeMobile"]):
            with self.assertRaisesRegex(ValueError, "unmanaged prepared input"):
                native.install(fixture.catalog, fixture.sdk, fixture.cache, ["NodeMobile"], False)
        self.assertEqual(self.snapshot(fixture.sdk / native.TARGETS["NodeMobile"]), before)
        self.assertFalse(fixture.native_receipt.exists())


if __name__ == "__main__":
    unittest.main()
