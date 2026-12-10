"""Independent immutable-byte and inventory review; no candidate code executes."""
from pathlib import Path
import hashlib
import json
import re

ROOT = Path(__file__).resolve().parent
P = ROOT / "readset"

def sha(data):
    return hashlib.sha256(data).hexdigest()

manifest_bytes = (P / "MANIFEST.json").read_bytes()
assert sha(manifest_bytes) == "6087e46e7135f6389c7616f093b6b8b7e07e66ae054f8009e02df7d56874fa45"
manifest = json.loads(manifest_bytes)
for row in manifest["payloads"]:
    path = P / row["path"]
    data = path.read_bytes()
    assert not path.is_symlink()
    assert len(data) == row["bytes"] and sha(data) == row["sha256"]
    assert format(path.stat().st_mode & 0o777, "04o") == row["mode"]

identity = json.loads((P / "SOURCE-IDENTITY.json").read_bytes())
operations = json.loads((P / "REVERSE-OPERATIONS.json").read_bytes())["operations"]
original = {row["path"]: (P / "original" / row["path"]).read_bytes() for row in identity["files"]}
candidate = {row["path"]: (P / "source" / row["path"]).read_bytes() for row in identity["files"]}
reversed_bytes = dict(candidate)
reverse_rows = []
for operation in reversed(operations):
    path = operation["path"]
    old = operation["old"].encode()
    new = operation["new"].encode()
    assert reversed_bytes[path].count(new) == 1
    reversed_bytes[path] = reversed_bytes[path].replace(new, old, 1)
    reverse_rows.append({"path": path, "removedBytes": len(new), "restoredBytes": len(old)})
assert reversed_bytes == original

product = identity["productPath"]
tests = identity["testPath"]
old = original[product].decode()
new = candidate[product].decode()
old_tests = original[tests].decode()
new_tests = candidate[tests].decode()
matches = lambda text: re.findall(r'definition\("([^"]+)", semanticID: "([^"]+)"', text)
old_defs, new_defs = matches(old), matches(new)
assert len(old_defs) == 16 and new_defs == [("Tabs", "hanlin.component.tabs"), ("TabItem", "hanlin.component.tab-item")] + old_defs
descriptor_start = '            definition("Input",'
assert old[old.index(descriptor_start):] == new[new.index(descriptor_start):]
tuple_start = "    private static let reviewedResourceTuples:"
tuple_end = "    /// The manifest, selected catalog's prompt"
old_tuple_bytes = old.split(tuple_start, 1)[1].split(tuple_end, 1)[0].encode()
new_tuple_bytes = new.split(tuple_start, 1)[1].split(tuple_end, 1)[0].encode()
assert old_tuple_bytes == new_tuple_bytes and old_tuple_bytes.count(b'"catalog-manifest.json":') == 4
method_pattern = r'@Test(?:\(arguments: \["original", "torah"\]\))?\s+func\s+(\w+)'
old_methods, new_methods = re.findall(method_pattern, old_tests), re.findall(method_pattern, new_tests)
added = "tabsMetadataPreservesOriginalChildAndSelectionBoundaries"
assert len(old_methods) == 6 and len(new_methods) == 7
assert [name for name in new_methods if name != added] == old_methods
assert old_tests.count('@Test(arguments: ["original", "torah"])') == 1
assert new_tests.count('@Test(arguments: ["original", "torah"])') == 2

catalog_path = ROOT / "consumers/Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/catalog-manifest.json"
catalog = json.loads(catalog_path.read_bytes())
catalog_membership = {}
for key in ("original", "torah"):
    names = set(catalog[key]["components"])
    assert {"Tabs", "TabItem"}.issubset(names)
    catalog_membership[key] = {name: name in names for name in ("Tabs", "TabItem")}
assert {"Tabs", "TabItem"}.issubset(set(catalog["native"]))

prior = ROOT.parents[1] / "a2ui_current_input_intersections01"
readset1 = json.loads((prior / "READSET01.json").read_bytes())
readset2 = json.loads((prior / "READSET02.json").read_bytes())
manifest_row = next(row for row in readset1["files"] if row["path"].endswith("/SOURCE-MANIFEST.json"))
assert sha(manifest_row["text"].encode()) == "db1a7ef04e5ef264f3fe3b19f8ff54c127c87cd4e497115ceacbfdded56b4338"
packet_manifest = json.loads(manifest_row["text"])
packet_paths = {row["path"] for row in packet_manifest["files"]}
assert len(packet_paths) == 837
authored_manifest_row = next(row for row in readset1["files"] if row["path"].endswith("/presentation-a2ui-original-extraction-source03/MANIFEST.json"))
assert sha(authored_manifest_row["text"].encode()) == "4aa3bd0db1d9879dd7691641149734e7e3e3b8538367a032eafbff2b1de6b7d2"
authored_row = next(row for row in readset2 if row["path"].endswith("/SOURCE-FILES.json"))
assert sha(authored_row["text"].encode()) == "818268e6f1db7757d9e0bfb5329bf89894be8245f910901c145951d3cca237a4"
authored = json.loads(authored_row["text"])
authored_paths = {row["path"] for row in authored["files"]}
assert len(authored_paths) == 14
membership = [{"path": path, "inFrozen837": path in packet_paths, "inAuthored14": path in authored_paths} for path in (product, tests)]
assert not any(row["inFrozen837"] or row["inAuthored14"] for row in membership)

report = {
    "kind": "INDEPENDENT_SOURCE_BYTES_AND_MEMBERSHIP_ONLY",
    "reviewer": "/root/shortcuts_source",
    "sourceManifestSHA256": sha(manifest_bytes),
    "payloadCount": len(manifest["payloads"]),
    "payloadBytes": sum(row["bytes"] for row in manifest["payloads"]),
    "reverseOperations": reverse_rows,
    "restoredOriginals": [{"path": path, "bytes": len(data), "sha256": sha(data)} for path, data in reversed_bytes.items()],
    "originalDefinitions": old_defs,
    "newDefinitions": new_defs[:2],
    "original16CompleteBodiesAndOrderUnchanged": True,
    "fourCompleteResourceTuplesUnchanged": True,
    "resourceTupleBlockSHA256": sha(old_tuple_bytes),
    "oldTestNames": old_methods,
    "newTestName": added,
    "methodsBeforeAfter": [6, 7],
    "authoredCasesBeforeAfter": [7, 9],
    "catalogMembership": catalog_membership,
    "nativeAllowlistContainsBoth": True,
    "catalogManifestSHA256": sha(catalog_path.read_bytes()),
    "frozenA2UIMembership": {
        "sourceManifestPath": manifest_row["path"],
        "sourceManifestSHA256": manifest_row["sha256"],
        "sourceCount": 837,
        "authoredManifestPath": authored_manifest_row["path"],
        "authoredManifestSHA256": authored_manifest_row["sha256"],
        "authoredFilesPath": authored_row["path"],
        "authoredFilesSHA256": authored_row["sha256"],
        "authoredCount": 14,
        "paths": membership,
        "scope": "Membership-only check for these exact two existing package source/test paths; no packet refresh or whole-source-equivalence claim."
    },
    "candidateExecutions": 0,
    "originalSourceCheckerReplayed": False,
    "swiftTestRuns": 0,
    "macCalls": 0
}
(ROOT / "INDEPENDENT-CHECKS.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
print(json.dumps({"payloads": report["payloadCount"], "bytes": report["payloadBytes"], "reverseOperations": len(reverse_rows), "originalDefinitions": 16, "tuples": 4, "methods": [6, 7], "authoredCases": [7, 9], "a2uiMembership": membership, "reportSHA256": sha((ROOT / "INDEPENDENT-CHECKS.json").read_bytes())}))
