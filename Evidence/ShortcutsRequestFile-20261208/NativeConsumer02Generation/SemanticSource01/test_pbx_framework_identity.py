"""Focused synthetic control-source checks, not native Hanlin runtime tests."""
from pathlib import Path
import copy
import hashlib
import os
import stat
import tempfile
import unittest

from pbx_framework_identity import validate_framework_reference


class FrameworkReferenceGuardTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name).resolve()
        self.producer = self.root / "producer"
        self.project_directory = self.producer / "consumer-framework02" / "fixture" / "host"
        self.project_directory.mkdir(parents=True)
        self.expected = self.producer / "xcode-derived" / "PackageFrameworks" / "HanlinRequestFileNativeHost.framework"
        self.expected.mkdir(parents=True)
        self.binary = self.expected / "HanlinRequestFileNativeHost"
        self.binary.write_bytes(b"explicit synthetic guard fixture, not a Mach-O or native product")
        self.binary.chmod(0o755)
        self.rows = [{"path": str(self.binary), "bytes": self.binary.stat().st_size,
                      "mode": 0o755, "sha256": hashlib.sha256(self.binary.read_bytes()).hexdigest()}]
        self.project = {"rootObject": "PROJECT", "objects": {
            "PROJECT": {"isa": "PBXProject", "mainGroup": "ROOT"},
            "ROOT": {"isa": "PBXGroup", "sourceTree": "<group>", "children": ["FRAMEWORKS"]},
            "FRAMEWORKS": {"isa": "PBXGroup", "name": "Frameworks", "sourceTree": "<group>", "children": ["FILE"]},
            "FILE": {"isa": "PBXFileReference", "name": self.expected.name,
                     "lastKnownFileType": "wrapper.framework", "sourceTree": "<group>",
                     "path": "../../../xcode-derived/PackageFrameworks/HanlinRequestFileNativeHost.framework"}}}

    def tearDown(self):
        self.temp.cleanup()

    def verify(self, project=None):
        return validate_framework_reference(project or self.project, self.project_directory, self.expected, self.rows)

    def test_actual_relative_path_shape_resolves_through_display_group(self):
        result = self.verify()
        self.assertEqual(result["resolvedFramework"], str(self.expected))
        self.assertEqual([row["id"] for row in result["ancestorResolution"]], ["ROOT", "FRAMEWORKS", "FILE"])
        self.assertEqual(result["verifiedFiles"], self.rows)

    def test_wrong_existing_sibling_with_identical_bytes_is_rejected(self):
        wrong = self.producer / "wrong" / self.expected.name
        wrong.mkdir(parents=True)
        (wrong / self.binary.name).write_bytes(self.binary.read_bytes())
        self.project["objects"]["FILE"]["path"] = "../../../wrong/" + self.expected.name
        with self.assertRaisesRegex(ValueError, "not the expected producer target"):
            self.verify()

    def test_escaped_existing_target_with_identical_bytes_is_rejected(self):
        wrong = self.root / "foreign" / self.expected.name
        wrong.mkdir(parents=True)
        (wrong / self.binary.name).write_bytes(self.binary.read_bytes())
        self.project["objects"]["FILE"]["path"] = "../../../../foreign/" + self.expected.name
        with self.assertRaisesRegex(ValueError, "not the expected producer target"):
            self.verify()

    def test_symbolic_link_and_binary_tampering_are_rejected(self):
        original = self.binary.read_bytes()
        elsewhere = self.root / "elsewhere"
        elsewhere.write_bytes(original)
        self.binary.unlink()
        self.binary.symlink_to(elsewhere)
        with self.assertRaisesRegex(ValueError, "regular non-symlink"):
            self.verify()
        self.binary.unlink()
        self.binary.write_bytes(b"x" * len(original))
        self.binary.chmod(0o755)
        with self.assertRaisesRegex(ValueError, "hash differs"):
            self.verify()

    def test_ambiguous_and_cyclic_group_ancestry_are_rejected(self):
        ambiguous = copy.deepcopy(self.project)
        ambiguous["objects"]["ROOT"]["children"].append("FILE")
        with self.assertRaisesRegex(ValueError, "ambiguous"):
            self.verify(ambiguous)
        cycle = copy.deepcopy(self.project)
        cycle["objects"]["ROOT"]["children"] = []
        cycle["objects"]["FRAMEWORKS"]["children"].append("OTHER")
        cycle["objects"]["OTHER"] = {"isa": "PBXGroup", "sourceTree": "<group>", "children": ["FRAMEWORKS"]}
        with self.assertRaisesRegex(ValueError, "Cyclic"):
            self.verify(cycle)

    def test_wrong_bytes_and_unsupported_dynamic_source_tree_do_not_pass(self):
        self.rows[0]["sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "hash differs"):
            self.verify()
        self.project["objects"]["FILE"]["sourceTree"] = "BUILT_PRODUCTS_DIR"
        with self.assertRaisesRegex(ValueError, "Unsupported PBX sourceTree"):
            self.verify()


if __name__ == "__main__":
    unittest.main(verbosity=2)
