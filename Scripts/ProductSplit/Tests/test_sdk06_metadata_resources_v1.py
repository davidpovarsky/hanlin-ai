#!/usr/bin/env python3
"""Portable synthetic-fixture checks for the read-only SDK06 v1 qualifier.

These small archives/opaque assets are test data, never native producer evidence.
No genuine support archive, native tool, build, publisher or workflow is run.
"""
from __future__ import annotations

import contextlib
import copy
import importlib.util
import io
import json
from pathlib import Path
import stat
import tempfile
import unittest
from unittest import mock
import warnings
import zipfile

ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location(
    "sdk06_metadata_resources_v1", ROOT / "Scripts/ProductSplit/sdk06_metadata_resources_v1.py")
Q = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(Q)


def packed(entries):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as archive:
        for name, body, mode in entries:
            entry = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = mode << 16
            entry.compress_type = zipfile.ZIP_DEFLATED
            archive.writestr(entry, body)
    return out.getvalue()


class QualificationTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.old_wrapper = b"ORIGINAL COMPLETE WRAPPER\n"
        self.new_wrapper = b"CORRECTED COMPLETE WRAPPER: ABSOLUTE RESOURCE DIRECTORY\n"
        prefix = Q.SUPPORT + "/"
        directories = ["build/tool/bin/", "build/tool/bin/lib/", "build/tool/bin/lib/clang/",
                       "build/tool/bin/lib/clang/17/", "build/tool/bin/lib/clang/17/include/"]
        self.entries = [(prefix + name, b"", stat.S_IFDIR | 0o755) for name in directories]
        self.entries += [
            (prefix + "build/tool/bin/objc-metadata-generator", b"original pinned binary", stat.S_IFREG | 0o755),
            (prefix + "build/tool/bin/lib/clang/17/include/stdbool.h", b"original builtin header", stat.S_IFREG | 0o644),
            (prefix + "build/tool/provenance.json", b'{"tool":"original"}\n', stat.S_IFREG | 0o644),
            (Q.MEMBER, self.old_wrapper, stat.S_IFREG | 0o755),
        ]
        self.old = packed(self.entries)
        self.new_entries = [(name, self.new_wrapper if name == Q.MEMBER else body, mode)
                            for name, body, mode in self.entries]
        self.new = packed(self.new_entries)
        self.policy = Q.load_policy()
        self.policy["support"].update(
            bytes=len(self.old), sha256=Q.sha(self.old), members=len(self.entries),
            regularFiles=4, decodedBytes=sum(len(body) for _, body, _ in self.entries),
            newDecodedBytes=sum(len(body) for _, body, _ in self.new_entries),
            newWrapperBytes=len(self.new_wrapper), newWrapperSHA256=Q.sha(self.new_wrapper),
            maximumCompressedGrowthBytes=65536,
            installPaths=["build/tool/bin", "build/tool/provenance.json",
                          Q.MEMBER.removeprefix(prefix)])
        self.policy["nativeInputs"][Q.WRAPPER] = Q.sha(self.old_wrapper)
        self.head = "1" * 40

    def relation(self, current=None):
        return Q.qualify_support(self.old, self.new if current is None else current,
                                 self.new_wrapper, self.policy)

    def test_complete_one_wrapper_relation(self):
        result = self.relation()
        self.assertEqual(result["changedMembers"], [Q.MEMBER])
        self.assertEqual(result["unchangedRegularFiles"], 3)
        self.assertEqual(result["nativeExecution"], "NOT_RUN")

    def test_each_other_member_tampering_is_rejected(self):
        for target in [name for name, _, mode in self.entries
                       if stat.S_ISREG(mode) and name != Q.MEMBER]:
            with self.subTest(member=target):
                changed = [(name, b"X" * len(body) if name == target else body, mode)
                           for name, body, mode in self.new_entries]
                with self.assertRaisesRegex(Q.Rejection, "Unapproved support member"):
                    self.relation(packed(changed))

    def test_wrong_whole_wrapper_and_permissions_are_rejected(self):
        bad_body = [(name, b"X" * len(body) if name == Q.MEMBER else body, mode)
                    for name, body, mode in self.new_entries]
        with self.assertRaisesRegex(Q.Rejection, "whole tracked source"):
            self.relation(packed(bad_body))
        bad_mode = [(name, body, stat.S_IFREG | 0o644 if name == Q.MEMBER else mode)
                    for name, body, mode in self.new_entries]
        with self.assertRaisesRegex(Q.Rejection, "metadata/permissions"):
            self.relation(packed(bad_mode))
        with self.assertRaisesRegex(Q.Rejection, "Whole candidate wrapper"):
            Q.qualify_support(self.old, self.new, self.old_wrapper, self.policy)

    def test_old_archive_cannot_masquerade_as_corrected_archive(self):
        with self.assertRaises(Q.Rejection):
            self.relation(self.old)

    def test_duplicate_traversal_and_symlink_members_are_rejected(self):
        duplicate = list(self.new_entries)
        duplicate[-2] = duplicate[-1]
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            duplicate_zip = packed(duplicate)
        with self.assertRaisesRegex(Q.Rejection, "Duplicate|decoded-byte"):
            self.relation(duplicate_zip)
        traversal = list(self.new_entries)
        traversal[0] = (Q.SUPPORT + "/../escape/", b"", stat.S_IFDIR | 0o755)
        with self.assertRaisesRegex(Q.Rejection, "Unsafe"):
            self.relation(packed(traversal))
        symlink = [(name, body, stat.S_IFLNK | 0o755 if name == Q.MEMBER else mode)
                   for name, body, mode in self.new_entries]
        with self.assertRaisesRegex(Q.Rejection, "regular files"):
            self.relation(packed(symlink))

    def test_changed_original_archive_is_rejected(self):
        with self.assertRaisesRegex(Q.Rejection, "Genuine original"):
            Q.qualify_support(self.old + b"extra", self.new, self.new_wrapper, self.policy)

    def test_duplicate_json_and_unsafe_paths_are_rejected(self):
        with self.assertRaisesRegex(Q.Rejection, "Duplicate JSON"):
            Q.strict_json(b'{"state":"prepared","state":"published"}')
        for name in [".", "../escape", "/absolute", "C:/escape", "a\\b", "a\nb", "a//b"]:
            with self.subTest(path=name), self.assertRaises(Q.Rejection):
                Q.safe_relative(name)

    def test_external_source_sha_is_validated_before_any_git_command(self):
        with mock.patch.object(Q.subprocess, "run") as invoked:
            with self.assertRaisesRegex(Q.Rejection, "before any Git"):
                Q.inspect_source(self.root, "--output=unexpected", self.policy)
            invoked.assert_not_called()

    def test_exact_source_lineage_and_scope(self):
        values = [self.head, "2" * 40, self.policy["repairSource"]["commit"],
                  self.policy["originalSource"]["tree"], self.policy["repairSource"]["tree"]]
        repair = sorted("M\t" + name for name in self.policy["repairFiles"])
        added = sorted("A\t" + name for name in Q.NEW_FILES)
        result = Q.validate_lineage(values, repair, added, self.policy, self.head)
        self.assertEqual(result["parent"], Q.REPAIR_SHA)
        for changed, before, after, admitted in [
            ([self.head, "2" * 40, Q.ORIGINAL_SHA, *values[3:]], repair, added, self.head),
            (values, repair[:-1], added, self.head),
            (values, repair, added + ["M\tScripts/SDK/native_artifacts.py"], self.head),
            (values, repair, added, "3" * 40),
        ]:
            with self.subTest(admitted=admitted, scope=after), self.assertRaises(Q.Rejection):
                Q.validate_lineage(changed, before, after, self.policy, admitted)

    def catalog_fixture(self):
        assets = self.root / "assets"
        assets.mkdir()
        old_records = []
        for number in range(15):
            body = ("opaque original native archive fixture " + str(number)).encode()
            row = {"target": "native" + str(number), "archive": "native" + str(number) + ".zip",
                   "bytes": len(body), "checksum": Q.sha(body), "kind": "xcframework",
                   "libraries": [{"binarySHA256": "f" * 64}]}
            old_records.append(row)
            (assets / row["archive"]).write_bytes(body)
        supports = []
        for number in range(4):
            body = ("opaque original support archive fixture " + str(number)).encode()
            row = {"target": "support" + str(number), "archive": "support" + str(number) + ".zip",
                   "bytes": len(body), "checksum": Q.sha(body), "kind": "host-support"}
            supports.append(row)
            (assets / row["archive"]).write_bytes(body)
        supports.append({"target": Q.SUPPORT, "archive": Q.SUPPORT + ".zip",
                         "bytes": len(self.old), "checksum": Q.sha(self.old),
                         "kind": "host-support", "metadataTool": {"binary": "original"}})
        (assets / (Q.SUPPORT + ".zip")).write_bytes(self.new)
        old = {"state": "published", "sourceCommit": Q.ORIGINAL_SHA,
               "repository": "davidpovarsky/hanlin-ai", "scope": "full", "missingTargets": [],
               "artifacts": old_records, "supportArtifacts": supports,
               "requiredTargets": [x["target"] for x in old_records],
               "inputSHA256": copy.deepcopy(self.policy["nativeInputs"])}
        self.seal_catalog_identity(old)
        old_raw = Q.canonical(old)
        self.policy["originalCatalog"].update(
            bytes=len(old_raw), sha256=Q.sha(old_raw), releaseTag=old["releaseTag"])
        source = {"source": {"commit": self.head},
                  "nativeInputs": copy.deepcopy(self.policy["nativeInputs"])}
        source["nativeInputs"][Q.WRAPPER] = Q.sha(self.new_wrapper)
        current = copy.deepcopy(old)
        current.update(state="prepared", sourceCommit=self.head, inputSHA256=source["nativeInputs"])
        row = current["supportArtifacts"][-1]
        row.update(bytes=len(self.new), checksum=Q.sha(self.new))
        self.seal_catalog_identity(current)
        return assets, old_raw, source, current

    @staticmethod
    def seal_catalog_identity(catalog):
        records = catalog["artifacts"] + catalog["supportArtifacts"]
        identity = Q.sha(Q.canonical({row["target"]: row["checksum"] for row in records}))
        catalog["contentSHA256"] = identity
        catalog["releaseTag"] = "sdk-native-v1-" + identity
        for row in records:
            row["url"] = ("https://github.com/" + catalog["repository"] + "/releases/download/"
                          + catalog["releaseTag"] + "/" + row["archive"])

    def test_full_catalog_relation_uses_whole_nineteen_archive_bytes(self):
        assets, old, source, current = self.catalog_fixture()
        result = Q.qualify_catalog(old, Q.canonical(current), assets, self.relation(), source, self.policy)
        self.assertEqual(result["unchangedWholeArchives"], 19)
        self.assertFalse(result["publisherExecuted"])
        self.assertFalse(result["installerExecuted"])
        (assets / "native0.zip").write_bytes(b"replaced")
        with self.assertRaisesRegex(Q.Rejection, "Prepared whole archive"):
            Q.qualify_catalog(old, Q.canonical(current), assets, self.relation(), source, self.policy)

    def test_extra_catalog_changes_old_inputs_and_selected_scope_reject(self):
        assets, old, source, current = self.catalog_fixture()
        variants = []
        modified = copy.deepcopy(current)
        modified["artifacts"][0]["libraries"][0]["binarySHA256"] = "0" * 64
        variants.append(modified)
        modified = copy.deepcopy(current)
        modified["inputSHA256"][Q.WRAPPER] = Q.sha(self.old_wrapper)
        variants.append(modified)
        modified = copy.deepcopy(current)
        modified["scope"] = "selected-targets"
        variants.append(modified)
        modified = copy.deepcopy(current)
        modified["sourceCommit"] = Q.REPAIR_SHA
        variants.append(modified)
        for modified in variants:
            with self.subTest(state=modified["scope"]), self.assertRaises(Q.Rejection):
                Q.qualify_catalog(old, Q.canonical(modified), assets,
                                  self.relation(), source, self.policy)

    def materialize_support(self, root):
        for name, body, mode in self.new_entries:
            path = root / name.removeprefix(Q.SUPPORT + "/").rstrip("/")
            if stat.S_ISDIR(mode):
                path.mkdir(parents=True, exist_ok=True)
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(body)
            path.chmod(stat.S_IMODE(mode))

    def test_full_installed_membership_and_wrapper_equality(self):
        installed = self.root / "installed"
        installed.mkdir()
        self.materialize_support(installed)
        result = Q.verify_installed_support(installed, self.relation(), self.policy)
        self.assertEqual(len(result["files"]), 4)
        wrapper = installed / Q.MEMBER.removeprefix(Q.SUPPORT + "/")
        wrapper.write_bytes(self.old_wrapper)
        with self.assertRaisesRegex(Q.Rejection, "Installed support file"):
            Q.verify_installed_support(installed, self.relation(), self.policy)

    def test_extra_installed_header_is_rejected(self):
        installed = self.root / "installed"
        installed.mkdir()
        self.materialize_support(installed)
        (installed / "build/tool/bin/lib/clang/17/include/unreviewed.h").write_text("extra")
        with self.assertRaisesRegex(Q.Rejection, "Extra installed"):
            Q.verify_installed_support(installed, self.relation(), self.policy)

    def test_symlink_file_is_not_accepted_as_physical_input(self):
        real = self.root / "real"
        real.write_bytes(b"content")
        link = self.root / "link"
        link.symlink_to(real)
        with self.assertRaisesRegex(Q.Rejection, "regular file"):
            Q.regular_file(link, 100)

    def test_cli_has_no_execution_operation(self):
        with mock.patch.object(Q.subprocess, "run") as invoked:
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as failure:
                Q.main(["execute", "--root", str(self.root), "--expected-head", self.head])
            self.assertEqual(failure.exception.code, 2)
            invoked.assert_not_called()


if __name__ == "__main__":
    unittest.main()
