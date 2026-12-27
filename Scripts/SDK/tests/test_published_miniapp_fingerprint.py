"""Check the NodeMobile installer inputs without installing native dependencies.

Set HANLIN_SDK_NATIVE_CACHE to the installer's --cache directory to check the
published ZIP itself. The offline receipt is valid only for the same outer ZIP.
"""
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[3]


def sdk_module(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "Scripts/SDK" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


native = sdk_module("native_artifacts")
# HanlinNodeHostSupport/AI_HLY/RuntimeHostResources.zip -> MiniAppSDK/miniapp-sdk.json.
# Only these prepared documentation bytes differ from the checked-in sources.
OUTER_SHA256 = "fec39c43f93dee9d816e110ddeb4f07accb30435e893d04010610dd22a8ec1a0"
INPUT_SHA256 = "6fc659a24ededc6d612e487ece7650034a6393b947b587f7a4eaaf949ef16163"
PREPARED = {
    "docs/miniapp-sdk/extension-reachability.json": "a50ecc9890ee439437f25cb5f0cbfa6d93dac39fcd864aa81b647b39ee940059",
    "docs/miniapp-sdk/extension-reachability.md": "f5bd8ab55353da95d7ac8fba08062f5849b91d3853a624051e1335e40c067df0",
    "docs/miniapp-sdk/MANIFEST_REFERENCE.md": "fd8f35e0f20b0ae59a0d972e42a3b80d1f969f27ad2889f48dd9e3096cfc1018",
    "docs/miniapp-sdk/source-inventory.json": "40140a3957c3222722da004a3a0e0b48714105792a5373258aa580281c11b4bd",
}


def fingerprint(root):
    return json.loads(subprocess.check_output([
        "node", str(ROOT / "Scripts/MiniApps/stage-sdk.mjs"), "--fingerprint", f"--repository={root}"
    ]))


class PublishedMiniAppFingerprintTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        catalog = native.load_catalog(ROOT / "docs/native-artifacts.json")
        selected = native.selected_records(catalog, ["NodeMobile"], True)
        cls.host, = [item for item in selected if item["target"] == "HanlinNodeHostSupport"]
        cls.inputs = fingerprint(ROOT)["files"]

    def test_offline_receipt_matches_locked_host(self):
        self.assertEqual(self.host["checksum"], OUTER_SHA256, "Refresh the receipt from the new locked ZIP")
        self.assertEqual(set(PREPARED), native.PREPARED_SDK_DOCUMENTS)
        # Preserve the producer's ordering and complete inventory, including new files.
        files = [dict(item, sha256=PREPARED.get(item["path"], item["sha256"])) for item in self.inputs]
        encoded = json.dumps(files, ensure_ascii=False, separators=(",", ":")).encode()
        self.assertEqual(hashlib.sha256(encoded).hexdigest(), INPUT_SHA256)

    def test_published_archive_matches_current_producer(self):
        cache = Path(os.environ.get("HANLIN_SDK_NATIVE_CACHE", sdk_module("install").default_cache()))
        archive = cache / (self.host["checksum"] + "-" + self.host["archive"])
        if not archive.is_file():
            self.skipTest("Locked HanlinNodeHostSupport.zip missing from installer cache (HANLIN_SDK_NATIVE_CACHE)")
        self.assertEqual(native.digest(archive), self.host["checksum"])
        with zipfile.ZipFile(archive) as outer:
            inner = outer.read(self.host["root"] + "/AI_HLY/RuntimeHostResources.zip")
        with zipfile.ZipFile(io.BytesIO(inner)) as host, tempfile.TemporaryDirectory() as temp:
            names = {name.removeprefix("./"): name for name in host.namelist()}
            sdk = json.loads(host.read(names["MiniAppSDK/miniapp-sdk.json"]))
            self.assertEqual(sdk["inputSHA256"], INPUT_SHA256)
            # Mirror node_sdk_source_files: use archive bytes only for the four
            # prepared documents. Never take Swift or JS sources from the ZIP.
            for item in self.inputs:
                path = item["path"]
                target = Path(temp) / native.relative(path)
                target.parent.mkdir(parents=True, exist_ok=True)
                if path in native.PREPARED_SDK_DOCUMENTS:
                    data = host.read(names["MiniAppSDK/" + path])
                    self.assertEqual(hashlib.sha256(data).hexdigest(), PREPARED[path])
                else:
                    data = (ROOT / path).read_bytes()
                target.write_bytes(data)
            actual = fingerprint(temp)
            expected = {f["path"]: f["sha256"] for f in sdk["sourceInputs"]}
            changed = [f["path"] for f in actual["files"] if expected.get(f["path"]) != f["sha256"]]
            self.assertEqual(actual["sha256"], sdk["inputSHA256"], f"Changed MiniApp inputs: {changed}")


if __name__ == "__main__":
    unittest.main()
