#!/usr/bin/env python3
"""Read-only byte/scope checks. This does not compile or run Swift tests."""
import hashlib
import json
from pathlib import Path
import re
import shutil

base = Path(__file__).resolve().parent
identity = json.loads((base / "SOURCE-IDENTITY.json").read_text())
operations = json.loads((base / "REVERSE-OPERATIONS.json").read_text())["operations"]
old = {}
new = {}
for row in identity["files"]:
    p = row["path"]
    old[p] = (base / "original" / p).read_bytes()
    new[p] = (base / "source" / p).read_bytes()
    assert hashlib.sha256(old[p]).hexdigest() == row["beforeSHA256"]
    assert hashlib.sha256(new[p]).hexdigest() == row["sha256"]
reversed_source = {p: b.decode() for p, b in new.items()}
for operation in reversed(operations):
    p = operation["path"]
    assert reversed_source[p].count(operation["new"]) == 1
    reversed_source[p] = reversed_source[p].replace(operation["new"], operation["old"])
assert all(reversed_source[p].encode() == old[p] for p in old)
product, tests = identity["productPath"], identity["testPath"]
original_product, current_product = old[product].decode(), new[product].decode()
original_tests, current_tests = old[tests].decode(), new[tests].decode()
pattern = r'definition\("([^"]+)", semanticID: "([^"]+)"'
old_definitions = re.findall(pattern, original_product)
new_definitions = re.findall(pattern, current_product)
assert len(old_definitions) == 16 and len(new_definitions) == 18
assert new_definitions[2:] == old_definitions
assert new_definitions[:2] == [
    ("Tabs", "hanlin.component.tabs"), ("TabItem", "hanlin.component.tab-item")
]
# Every complete original descriptor body, including its order, remains exact.
original_tail = original_product[original_product.index('            definition("Input",'):]
current_tail = current_product[current_product.index('            definition("Input",'):]
assert current_tail == original_tail
tuple_start = "    private static let reviewedResourceTuples:"
tuple_end = "    /// The manifest, selected catalog's prompt"
old_tuples = original_product.split(tuple_start, 1)[1].split(tuple_end, 1)[0]
new_tuples = current_product.split(tuple_start, 1)[1].split(tuple_end, 1)[0]
assert old_tuples == new_tuples
assert old_tuples.count('"catalog-manifest.json":') == 4
method_pattern = r'@Test(?:\(arguments: \["original", "torah"\]\))?\s+func\s+(\w+)'
old_methods = re.findall(method_pattern, original_tests)
new_methods = re.findall(method_pattern, current_tests)
assert len(old_methods) == 6 and len(new_methods) == 7
new_method = "tabsMetadataPreservesOriginalChildAndSelectionBoundaries"
assert [m for m in new_methods if m != new_method] == old_methods
old_parameterized = original_tests.count('@Test(arguments: ["original", "torah"])')
new_parameterized = current_tests.count('@Test(arguments: ["original", "torah"])')
assert old_parameterized == 1 and new_parameterized == 2
result = {
    "kind": "SOURCE_BYTES_AND_SCOPE_ONLY",
    "status": "PASS",
    "fullFileReverseOperations": len(operations),
    "originalDefinitions": len(old_definitions),
    "candidateDefinitions": len(new_definitions),
    "original16DefinitionBodiesAndOrderExact": True,
    "completeResourceTuplesRetainedExact": 4,
    "originalMethods": old_methods,
    "candidateMethods": new_methods,
    "originalAuthoredCases": len(old_methods) + old_parameterized,
    "candidateAuthoredCases": len(new_methods) + new_parameterized,
    "newParameterizedCases": ["original", "torah"],
    "originalAssertions": "Preserved; exact child-only expectation gains TabItem.",
    "swiftExecutableObserved": shutil.which("swift"),
    "swiftTests": "NOT_RUN",
    "nativeUI": "NOT_RUN",
    "macAction": False
}
print(json.dumps(result, ensure_ascii=False, indent=2))
