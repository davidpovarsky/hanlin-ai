from pathlib import Path
import ast
import datetime
import difflib
import hashlib
import json
import re

BASE = Path(__file__).resolve().parent.parent
OUT = Path(__file__).resolve().parent
DOCROOT = "docs/hanlin-dock-v33-source-parity/"
ADDITIONS = [DOCROOT + "SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_" + x + ".json"
             for x in ("b8fbe35c", "8afb193e")]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def desc(path):
    data = path.read_bytes()
    return {"path": str(path), "bytes": len(data), "sha256": sha(data)}


def apply_fragment(source, patch, reverse=False):
    source_lines = source.decode().splitlines(True)
    lines = patch.decode().splitlines(True)
    assert lines[0].startswith("--- a/") and lines[1].startswith("+++ b/")
    out, position, cursor = [], 0, 2
    while cursor < len(lines):
        match = re.fullmatch(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@\n", lines[cursor])
        assert match, lines[cursor]
        old_start, old_count, new_start, new_count = (
            int(match[1]), int(match[2] or 1), int(match[3]), int(match[4] or 1))
        start, count = (new_start, new_count) if reverse else (old_start, old_count)
        assert start - 1 >= position
        out.extend(source_lines[position:start - 1])
        position = start - 1
        cursor += 1
        consumed = emitted = 0
        while cursor < len(lines) and not lines[cursor].startswith("@@ "):
            kind, text = lines[cursor][0], lines[cursor][1:]
            assert kind in " +-"
            if reverse:
                kind = {" ": " ", "+": "-", "-": "+"}[kind]
            if kind in " -":
                assert source_lines[position] == text
                position += 1
                consumed += 1
            if kind in " +":
                out.append(text)
                emitted += 1
            cursor += 1
        assert consumed == count
        assert emitted == (old_count if reverse else new_count)
    out.extend(source_lines[position:])
    return "".join(out).encode()


receipt = json.loads((BASE / "fixture-supply-receipt.json").read_bytes())
patch = (BASE / "fixture-supply.patch").read_bytes()
assert sha(patch) == "0f92a241bf35f638b2ca767bdf0100e4b391bff3112f162dea50c6d9419f105f"
fragments = [x for x in re.split(rb"(?=^--- a/)", patch, flags=re.M) if x]
assert len(fragments) == len(receipt["changedPaths"]) == 5
source_rows = []
recreated = b""
for row, fragment in zip(receipt["changedPaths"], fragments):
    path = row["path"]
    before = (BASE / "original" / path).read_bytes()
    after = (BASE / "candidate" / path).read_bytes()
    assert fragment.splitlines()[0] == ("--- a/" + path).encode()
    assert len(before) == row["beforeBytes"] and sha(before) == row["beforeSHA256"]
    assert len(after) == row["afterBytes"] and sha(after) == row["afterSHA256"]
    assert apply_fragment(before, fragment) == after
    assert apply_fragment(after, fragment, reverse=True) == before
    recreated += "".join(difflib.unified_diff(before.decode().splitlines(True), after.decode().splitlines(True),
                                              fromfile="a/" + path, tofile="b/" + path)).encode()
    source_rows.append({**row, "forwardExact": True, "wholeFileInverseExact": True})
assert recreated == patch

list_path = "Scripts/CI/original-source-fixtures.xcfilelist"
old_list = (BASE / "original" / list_path).read_text().splitlines()
new_list = (BASE / "candidate" / list_path).read_text().splitlines()
assert len(old_list) == 24 and len(new_list) == len(set(new_list)) == 26
assert [line for line in new_list if line not in ["$(SRCROOT)/" + p for p in ADDITIONS]] == old_list
assert all(new_list.count("$(SRCROOT)/" + path) == 1 for path in ADDITIONS)

map_path = "Scripts/CI/affected-validation-map.json"
before_map = json.loads((BASE / "original" / map_path).read_bytes())
after_map = json.loads((BASE / "candidate" / map_path).read_bytes())
component = after_map["components"]["hanlin_organizer_dock_parity_unit_tests"]
assert component["patterns"][-2:] == ADDITIONS
assert component["direct_validation_groups"] == ["app_unit_tests"]
component["patterns"] = component["patterns"][:-2]
assert after_map == before_map

project_path = "AI_HLY.xcodeproj/project.pbxproj"
before_project = (BASE / "original" / project_path).read_text()
after_project = (BASE / "candidate" / project_path).read_text()
inverse_project = after_project
for path in ADDITIONS:
    line = '\t\t\t\t"$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/OriginalSourceFixtures.bundle/' + path + '",\n'
    assert inverse_project.count(line) == 1
    inverse_project = inverse_project.replace(line, "", 1)
assert inverse_project == before_project

expected_changed = {
    "Scripts/CI/Tests/test_original_source_fixtures.py": [
        "test_declared_inputs_cover_the_original_contract_and_final12",
        "test_rebuild_copies_changed_source_without_regenerating_the_expectation",
        "test_sandbox_outputs_cover_the_actual_copied_tree_with_sandboxing_enabled"],
    "Scripts/CI/Tests/test_affected_validation.py": [
        "test_original_source_amendment_routes_to_the_native_preservation_guard"],
}
tests = []
for path, expected in expected_changed.items():
    before_text = (BASE / "original" / path).read_text()
    after_text = (BASE / "candidate" / path).read_text()
    before_tree, after_tree = ast.parse(before_text), ast.parse(after_text)
    def method_map(tree):
        return {node.name: node for node in ast.walk(tree)
                if isinstance(node, ast.FunctionDef) and node.name.startswith("test_")}
    old, new = method_map(before_tree), method_map(after_tree)
    assert list(old) == list(new)
    changed = [name for name in old if ast.dump(old[name], include_attributes=False) != ast.dump(new[name], include_attributes=False)]
    assert changed == expected
    class RestoreOriginalMethods(ast.NodeTransformer):
        def visit_FunctionDef(self, node):
            if node.name in expected:
                return old[node.name]
            return self.generic_visit(node)
    restored = RestoreOriginalMethods().visit(after_tree)
    assert ast.dump(restored, include_attributes=False) == ast.dump(before_tree, include_attributes=False)
    tests.append({"path": path, "originalMethods": len(old), "candidateMethods": len(new),
                  "changedExistingMethods": changed, "wholeModuleASTInverseExact": True,
                  "unchangedMethods": len(old) - len(changed)})
assert sum(row["originalMethods"] for row in tests) == 125

prior = {
    "AI_HLYTests/HanlinOrganizerDockParityTests.swift": "a6f92485c8a196cea7fd6d2f65bc2f127d9f6603a2b2a4cc84a9a757cc0d056e",
    ADDITIONS[0]: "b47472c935494d4ffb756fed153f4ce14a7de27264ba50a6c4066bba1be53c3a",
    ADDITIONS[1]: "3091c78bfc4f6868a4bdb59d9e7846dc759e86398d4f9e64da116f2506ddd7c6",
}
for path, expected in prior.items():
    assert sha((BASE / "candidate" / path).read_bytes()) == expected
actual_candidate_paths = [p.relative_to(BASE / "candidate").as_posix() for p in (BASE / "candidate").rglob("*") if p.is_file()]
assert set(actual_candidate_paths) == set(prior) | {row["path"] for row in source_rows}

git = json.loads((OUT / "git-object-readback.json").read_bytes())
for row in git["rows"]:
    p = BASE / "original" / row["path"]
    if p.exists():
        for identity in row["objects"].values():
            assert identity == {"bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
    assert len({(v["bytes"], v["sha256"]) for v in row["objects"].values()}) == 1
stage = json.loads((OUT / "staged-source-and-chain-readback.json").read_bytes())
assert {row["path"] for row in stage["stagedPaths"]} == set(actual_candidate_paths)
for row in stage["stagedPaths"]:
    p = BASE / "candidate" / row["path"]
    assert row["bytes"] == p.stat().st_size and row["sha256"] == sha(p.read_bytes())
chain = stage["apiSourceChain"]
for doc_path, indexes in zip(ADDITIONS, [(1, 2), (3, 4)]):
    transition = json.loads((BASE / "candidate" / doc_path).read_bytes())["transitions"][0]
    for field, index in zip(["from", "to"], indexes):
        actual = chain[index]
        assert transition[field] == {"normalizedBytes": actual["normalizedBytes"], "normalizedSHA256": actual["normalizedSHA256"]}
assert all(row["normalizedSHA256"] == chain[4]["normalizedSHA256"] for row in chain[5:])

for path in ("Scripts/SDK/update_project.py", "Scripts/CI/IntegrationValidation/project_graph.py",
             "Scripts/ProductSplit/extension_inventory.py", "Scripts/CI/prepare_original_source_fixtures.py"):
    assert (BASE / "fixture-generator-workspace" / path).read_bytes() == (BASE / "original" / path).read_bytes()
assert sha((BASE / "original/Scripts/SDK/update_project.py").read_bytes()) == receipt["canonicalGeneratorSHA256"]

result = {
    "recordedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "kind": "Independent static source/hash/patch verification; no test, producer, or generator execution",
    "sourceRows": source_rows,
    "priorThreeCandidateFilesUnchanged": prior,
    "candidatePathCount": len(actual_candidate_paths),
    "wholeFivePathForwardAndInverseExact": True,
    "fixtureInputsBeforeAfter": [24, 26],
    "bundleFileCountFromUnchangedProducer": [25, 27],
    "allOriginalInputsInOriginalOrder": True,
    "onlyTwoPBXOutputLinesAdded": True,
    "onlyTwoExactOrganizerPatternsAdded": True,
    "pythonMethods": tests,
    "all125PythonMethodIdentitiesPreserved": True,
    "actualGitOriginalsAtPAndC6dEqual": True,
    "actualStagedEightFilesEqualLocalCandidate": True,
    "actualApprovedAPIManagerBlobChainMatchesLiteralTuples": True,
    "canonicalProducerGeneratorAndDependenciesUnchanged": True,
    "candidateInputs": [desc(BASE / "candidate" / p) for p in sorted(actual_candidate_paths)],
    "patch": desc(BASE / "fixture-supply.patch"),
    "compilerTestsNativeGeneratorInvocations": 0,
    "sourceEdits": 0,
}
out = OUT / "mechanical-verification.json"
out.write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps({"receipt": desc(out), "candidatePaths": len(actual_candidate_paths), "oldPythonMethods": 125,
                  "changedExistingPythonMethods": 4, "sourceOrTestExecution": False}))
