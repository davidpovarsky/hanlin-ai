from pathlib import Path
import ast
import difflib
import hashlib
import importlib.util
import json
import shutil
import sys


ROOT = Path(__file__).parent
ORIGINAL = ROOT / "original"
CANDIDATE = ROOT / "candidate"
DOCROOT = "docs/hanlin-dock-v33-source-parity/"
OLD = DOCROOT + "SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_467cfcab.json"
ADDITIONS = [DOCROOT + "SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_" + c + ".json"
             for c in ("b8fbe35c", "8afb193e")]
changed = []


def sha(data):
    return hashlib.sha256(data).hexdigest()


def replace_once(text, before, after):
    assert text.count(before) == 1, before
    return text.replace(before, after, 1)


def save(relative, text):
    path = CANDIDATE / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    before = (ORIGINAL / relative).read_bytes()
    after = path.read_bytes()
    assert before != after
    changed.append({"path": relative, "beforeBytes": len(before), "beforeSHA256": sha(before),
                    "afterBytes": len(after), "afterSHA256": sha(after)})


relative = "Scripts/CI/original-source-fixtures.xcfilelist"
text = (ORIGINAL / relative).read_text()
old_line = "$(SRCROOT)/" + OLD + "\n"
text = replace_once(text, old_line, old_line + "".join("$(SRCROOT)/" + x + "\n" for x in ADDITIONS))
assert len(text.splitlines()) == 26
assert [x for x in text.splitlines() if x.removeprefix("$(SRCROOT)/") not in ADDITIONS] == (ORIGINAL / relative).read_text().splitlines()
save(relative, text)

relative = "Scripts/CI/affected-validation-map.json"
text = (ORIGINAL / relative).read_text()
before = json.loads(text)
needle = '        "' + OLD + '"\n'
text = replace_once(text, needle, needle.rstrip("\n") + ",\n" + ",\n".join('        "' + x + '"' for x in ADDITIONS) + "\n")
after = json.loads(text)
component = after["components"]["hanlin_organizer_dock_parity_unit_tests"]
assert component["patterns"][-2:] == ADDITIONS
component["patterns"] = component["patterns"][:-2]
assert after == before
save(relative, text)

relative = "Scripts/CI/Tests/test_original_source_fixtures.py"
text = (ORIGINAL / relative).read_text()
needle = '            "' + OLD + '",\n'
text = replace_once(text, needle, needle + "".join('            "' + x + '",\n' for x in ADDITIONS))
text = replace_once(text, "self.assertEqual(len(expected), 24)", "self.assertEqual(len(expected), 26)")
needle = "        self.assertEqual((self.output / amendment).read_bytes(), self.source_bytes[amendment])\n"
text = replace_once(text, needle, needle + "        for followup in (\n" +
                    "".join('            "' + x + '",\n' for x in ADDITIONS) +
                    "        ):\n            self.assertEqual((self.output / followup).read_bytes(), self.source_bytes[followup])\n")
text = replace_once(text, 'self.assertEqual(len([path for path in self.output.rglob("*") if path.is_file()]), 25)',
                    'self.assertEqual(len([path for path in self.output.rglob("*") if path.is_file()]), 27)')
save(relative, text)

relative = "Scripts/CI/Tests/test_affected_validation.py"
text = (ORIGINAL / relative).read_text()
needle = '            "' + OLD + '",\n'
text = replace_once(text, needle, needle + "".join('            "' + x + '",\n' for x in ADDITIONS))
save(relative, text)

# Use the existing canonical phase generator, without invoking update(), Swift,
# builds, unit tests or any other project transformation.
workspace = ROOT / "fixture-generator-workspace"
for relative in ("Scripts/SDK/update_project.py", "Scripts/CI/IntegrationValidation/project_graph.py",
                 "Scripts/ProductSplit/extension_inventory.py", "Scripts/CI/prepare_original_source_fixtures.py"):
    path = workspace / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ORIGINAL / relative, path)
relative = "Scripts/CI/original-source-fixtures.xcfilelist"
shutil.copyfile(CANDIDATE / relative, workspace / relative)
spec = importlib.util.spec_from_file_location("organizer_canonical_fixture_generator", workspace / "Scripts/SDK/update_project.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
relative = "AI_HLY.xcodeproj/project.pbxproj"
before = (ORIGINAL / relative).read_text()
after = module.wire_original_source_fixtures(before)
prefix = "$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/OriginalSourceFixtures.bundle/"
inverse = after
for addition in ADDITIONS:
    line = "\t\t\t\t" + json.dumps(prefix + addition) + ",\n"
    assert inverse.count(line) == 1
    inverse = inverse.replace(line, "", 1)
assert inverse == before, "Canonical generator changed more than the two output paths"
save(relative, after)

method_comparison = {}
for relative in ("Scripts/CI/Tests/test_original_source_fixtures.py", "Scripts/CI/Tests/test_affected_validation.py"):
    def methods(path):
        source = path.read_text()
        return {node.name: ast.get_source_segment(source, node) for node in ast.walk(ast.parse(source))
                if isinstance(node, ast.FunctionDef) and node.name.startswith("test_")}
    old = methods(ORIGINAL / relative)
    new = methods(CANDIDATE / relative)
    assert old.keys() == new.keys()
    method_comparison[relative] = {"count": len(old), "changedExistingMethods": [name for name in old if old[name] != new[name]],
                                   "addedMethods": [], "removedMethods": []}

patch = "".join("".join(difflib.unified_diff((ORIGINAL / row["path"]).read_text().splitlines(True),
                                         (CANDIDATE / row["path"]).read_text().splitlines(True),
                                         fromfile="a/" + row["path"], tofile="b/" + row["path"])) for row in changed)
(ROOT / "fixture-supply.patch").write_text(patch)
receipt = {"status": "SOURCE_ONLY_FIXTURE_SUPPLY_CANDIDATE", "source": "4d65907322b243bb96263a554ab0f19443224f38",
           "changedPaths": changed, "originalInputsRetained": 24, "additiveInputs": ADDITIONS,
           "declaredInputs": 26, "bundleFilesIncludingManifest": 27,
           "canonicalGeneratorSHA256": sha((ORIGINAL / "Scripts/SDK/update_project.py").read_bytes()),
           "canonicalProducerUnchanged": True, "generatorInvocation": "wire_original_source_fixtures(originalProjectText)",
           "projectInverse": "Remove exactly the two additive original-source fixture output paths",
           "onlyOriginalFixturePhaseChanged": True, "testMethods": method_comparison,
           "patchSHA256": sha(patch.encode()), "testsRun": 0, "nativeCommands": 0}
(ROOT / "fixture-supply-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
print(json.dumps(receipt, indent=2))
