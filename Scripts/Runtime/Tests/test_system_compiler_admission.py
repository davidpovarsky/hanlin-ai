"""Focused admission regressions; accepted lineage and behavioral cohorts are not replayed."""
import copy
import os
from pathlib import Path
import stat
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from Scripts.Runtime import current_preparation_reuse as reuse
from Scripts.Runtime.Tests.test_current_preparation_reuse import FIXTURE


STDOUT = (b"Apple Swift version 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1)\n"
          b"Target: arm64-apple-macosx27.0.0\n")
STDERR = b"swift-driver version: 1.168.6 "


class SystemCompilerAdmissionTests(unittest.TestCase):
    def test_fixed_system_metadata_requires_exact_root_regular_size_and_positive_links(self):
        original = {"dev": 1, "ino": 2, "size": 200560, "mtime_ns": 3, "ctime_ns": 4,
                    "mode": stat.S_IFREG | 0o755, "uid": 0, "gid": 0, "nlink": 2}
        before = copy.deepcopy(original)
        reuse.require_system_compiler_metadata(original)
        self.assertEqual(original, before)
        for field, changed in (("uid", 501), ("nlink", 0), ("nlink", -1),
                               ("mode", stat.S_IFDIR | 0o755),
                               ("mode", stat.S_IFLNK | 0o755),
                               ("size", 200559), ("size", 1024**2 + 1)):
            candidate = {**original, field: changed}
            with self.subTest(field=field, value=changed), self.assertRaises(ValueError):
                reuse.require_system_compiler_metadata(candidate)
        self.assertEqual(original, before)

    def test_fixed_system_reader_refuses_metadata_changes_before_and_after_read(self):
        original = SimpleNamespace(st_dev=1, st_ino=2, st_size=200560,
            st_mtime_ns=3, st_ctime_ns=4, st_mode=stat.S_IFREG | 0o755,
            st_uid=0, st_gid=0, st_nlink=2)
        for stage in ("open", "after-read"):
            for field in ("st_dev", "st_ino", "st_size", "st_mtime_ns", "st_ctime_ns",
                          "st_mode", "st_uid", "st_gid", "st_nlink"):
                changed = copy.copy(original)
                setattr(changed, field, getattr(changed, field) + 1)
                stats = [changed] if stage == "open" else [original, changed]
                message = ("changed before its no-follow open" if stage == "open"
                           else "metadata changed during read")
                with self.subTest(stage=stage, field=field), \
                        patch.object(reuse, "live"), \
                        patch.object(reuse.sys, "platform", "darwin"), \
                        patch.object(reuse.os, "uname", return_value=SimpleNamespace(machine="arm64")), \
                        patch.dict(os.environ, {"DEVELOPER_DIR": "/Applications/Xcode_27.2.app/Contents/Developer"}), \
                        patch.object(Path, "lstat", return_value=original), \
                        patch.object(Path, "resolve", return_value=Path("/usr/bin/swiftc")), \
                        patch.object(reuse.os, "open", return_value=99), \
                        patch.object(reuse.os, "fstat", side_effect=stats), \
                        patch.object(reuse.os, "read",
                            side_effect=[b"\0" * 65536] * 3 + [b"\0" * 3952, b""]) as read, \
                        patch.object(reuse.os, "close") as close:
                    with self.assertRaisesRegex(ValueError, message):
                        reuse.system_compiler_identity()
                    if stage == "open":
                        read.assert_not_called()
                    else:
                        self.assertEqual(read.call_count, 5)
                    close.assert_called_once_with(99)

    def test_merged_swift_streams_preserve_both_originals_and_refuse_drift(self):
        original = (STDOUT, STDERR)
        result = reuse.exact_merged_swift_version(STDERR + STDOUT, STDOUT, STDERR,
                                                 STDOUT.decode("utf-8").strip())
        self.assertEqual(result["bytes"], 128)
        self.assertEqual(result["sha256"],
                         "448e3f9c46706640fe62ea0140ecfccbb330baba2076b2916c0423af9642ee06")
        self.assertEqual(result["originalStdout"]["bytes"], 98)
        self.assertEqual(result["originalStderr"]["bytes"], 30)
        for changed in (STDOUT, STDERR, STDOUT + STDERR, STDERR + STDOUT + b"\n",
                        STDERR.rstrip() + STDOUT, (STDERR + STDOUT).replace(b"6.4.2", b"6.4.1"),
                        b"ignored prefix\n" + STDERR + STDOUT):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                reuse.exact_merged_swift_version(changed, STDOUT, STDERR,
                                                STDOUT.decode("utf-8").strip())
        with self.assertRaises(ValueError):
            reuse.exact_merged_swift_version(STDERR + STDOUT, STDOUT, STDERR,
                                            "different reported toolchain")
        self.assertEqual((STDOUT, STDERR), original)

    def test_current_child_keeps_b77_and_5fa_as_distinct_literal_ancestors(self):
        value = copy.deepcopy(FIXTURE)
        historical = copy.deepcopy(value["preparationEvidenceReuse"]["source"])
        previous = {**historical,
            "commit": "b77a1aad9e32be4449095cd1cdda1be586db2792",
            "tree": "4f32a07302df67c486b2316678a04569c8da615a",
            "parent": historical["commit"], "failedLifetimeTree": historical["tree"],
            "failedSDKAdmissionCommit": historical["parent"]}
        value["failedCurrentAdmissionCommit"] = previous["commit"]
        value["failedCurrentAdmissionTree"] = previous["tree"]
        value["preparationEvidenceReuse"]["systemCompilerCorrection"] = {
            "source": copy.deepcopy(previous)}
        head = "c" * 40
        current = {**copy.deepcopy(previous), "commit": head, "tree": "d" * 40,
                   "parent": previous["commit"], "preparationPredecessor": copy.deepcopy(previous)}
        original = copy.deepcopy((current, historical, value))
        reuse.join_current_preparation_source(current, historical, value, head)
        self.assertEqual(current["parent"], previous["commit"])
        self.assertEqual(current["preparationPredecessor"]["parent"], historical["commit"])
        for field in ("commit", "parent", "failedLifetimeTree", "failedSDKAdmissionCommit",
                      "sourceBaseCommit", "sourceBaseTree", "shippingTree", "pr23Tree"):
            changed = copy.deepcopy(current)
            changed[field] = "0" * 40
            with self.subTest(currentField=field), self.assertRaises(ValueError):
                reuse.join_current_preparation_source(changed, historical, value, head)
        for field in ("commit", "tree", "parent", "failedSDKAdmissionTree", "sourceBaseCommit"):
            changed = copy.deepcopy(current)
            changed["preparationPredecessor"][field] = "0" * 40
            with self.subTest(predecessorField=field), self.assertRaises(ValueError):
                reuse.join_current_preparation_source(changed, historical, value, head)
        relabeled = copy.deepcopy(current)
        relabeled["parent"] = historical["commit"]
        with self.assertRaises(ValueError):
            reuse.join_current_preparation_source(relabeled, historical, value, head)
        with self.assertRaises(ValueError):
            reuse.join_current_preparation_source(current, historical, value, "a" * 40)
        self.assertEqual((current, historical, value), original)


if __name__ == "__main__":
    unittest.main()
