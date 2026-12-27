"""A current package must not conceal a stale SDK source-provenance receipt."""
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location(
    "receipt_generate_manifest", ROOT / "Scripts/SDK/generate_manifest.py"
)
generator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(generator)


class ManifestReceiptTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="hanlin-manifest-receipt-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.text = "// current generated package\n"
        self.package = self.root / "Package.swift"
        self.package.write_text(self.text)
        self.output = self.root / "docs/agent-sdk/unified-package-manifest.json"
        self.output.parent.mkdir(parents=True)
        self.receipt = {
            "schemaVersion": 1,
            "selectedProducts": ["HanlinChatUI"],
            "inputs": {"Packages/HanlinPresentationSDK/Package.swift": "current-source-sha"},
        }

    def snapshot(self):
        return {
            p.relative_to(self.root).as_posix(): (p.read_bytes(), p.stat().st_mtime_ns)
            for p in self.root.rglob("*") if p.is_file()
        }

    def test_checked_in_receipt_matches_canonical_sources(self):
        receipt = json.loads((ROOT / "docs/agent-sdk/unified-package-manifest.json").read_text())
        for path, digest in receipt["inputs"].items():
            with self.subTest(path=path):
                self.assertEqual(hashlib.sha256((ROOT / path).read_bytes()).hexdigest(), digest)

    def test_semantically_equal_receipt_accepts_different_json_format_without_writes(self):
        self.output.write_text(json.dumps(self.receipt, sort_keys=True))
        before = self.snapshot()
        generator.check_generated_outputs(self.text, self.receipt, self.root)
        self.assertEqual(self.snapshot(), before)

    def test_unchanged_package_does_not_hide_changed_source_hash(self):
        stale = json.loads(json.dumps(self.receipt))
        stale["inputs"]["Packages/HanlinPresentationSDK/Package.swift"] = "earlier-source-sha"
        self.output.write_text(json.dumps(stale))
        before = self.snapshot()
        with self.assertRaisesRegex(SystemExit, "provenance receipt is stale"):
            generator.check_generated_outputs(self.text, self.receipt, self.root)
        self.assertEqual(self.package.read_text(), self.text)
        self.assertEqual(self.snapshot(), before)

    def test_missing_receipt_rejects_without_creating_it(self):
        before = self.snapshot()
        with self.assertRaisesRegex(SystemExit, "provenance receipt is missing or invalid"):
            generator.check_generated_outputs(self.text, self.receipt, self.root)
        self.assertEqual(self.snapshot(), before)

    def test_malformed_receipt_rejects_without_rewriting_it(self):
        self.output.write_text("{not-json")
        before = self.snapshot()
        with self.assertRaisesRegex(SystemExit, "provenance receipt is missing or invalid"):
            generator.check_generated_outputs(self.text, self.receipt, self.root)
        self.assertEqual(self.snapshot(), before)

    def test_original_stale_package_gate_remains_read_only(self):
        self.package.write_text("// stale generated package\n")
        self.output.write_text(json.dumps(self.receipt))
        before = self.snapshot()
        with self.assertRaisesRegex(SystemExit, "SDK manifest is stale"):
            generator.check_generated_outputs(self.text, self.receipt, self.root)
        self.assertEqual(self.snapshot(), before)


if __name__ == "__main__":
    unittest.main()
