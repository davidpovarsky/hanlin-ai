#!/usr/bin/env python3
"""Regenerate original host graphs using unchanged, source-verified native inputs."""
from pathlib import Path
import ast, copy, datetime, hashlib, json, subprocess, sys
ROOT = Path(__file__).resolve().parents[2]
PROOF = Path(__file__).resolve().parent
BASE = "95c90952ba69ecacea5617266016484dbbdc0613"
def sha(data): return hashlib.sha256(data).hexdigest()
def git(path):
    return subprocess.run(["git", "-C", str(ROOT), "show", BASE + ":" + path],
                          capture_output=True, check=True, timeout=20).stdout
replay = ROOT / "Evidence/NativeOutputSchema-20261208/Graph/replay_original_generator.py"
raw = replay.read_bytes()
assert sha(raw) == "d9983d3929938f410766675e12d7cd786e3773773e3fce9d2b2eb0f04c2013b6"
# Execute the unchanged verification/input-loading prefix only. Its historical
# output writes are excluded, so earlier acceptance records stay immutable.
tree = ast.parse(raw, filename=str(replay))
prefix = []
for node in tree.body:
    if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "before_package" for t in node.targets):
        break
    prefix.append(node)
else:
    raise AssertionError("Original replay boundary changed")
scope = {"__file__": str(replay), "__name__": "verified_original_graph_inputs"}
exec(compile(ast.Module(body=prefix, type_ignores=[]), str(replay), "exec"), scope)
generator = scope["generator"]
assert generator.ROOT == ROOT and len(scope["verified"]) == 27
before = git("Package.swift").decode()
text, receipt = generator.generate()
expected = before.replace('"HanlinMiniAppCore", "HanlinNativeScriptRuntime"',
                          '"HanlinMiniAppCore", "HanlinSchemaValidation", "HanlinNativeScriptRuntime"')
assert expected != before and text == expected, "Unexpected generated graph change"
assert receipt["applicationSourceCount"] == 761 and receipt["targets"] == 133 and len(receipt["products"]) == 60
again, again_receipt = generator.generate()
assert (text, receipt) == (again, again_receipt)
(ROOT / "Package.swift").write_text(text)
(ROOT / "docs/agent-sdk/unified-package-manifest.json").write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + "\n")
generator.check_generated_outputs(text, receipt)
# The original project updater consumes reachability and C++ import settings.
# Both are unchanged by adding an already-reachable direct application edge.
# Reuse its genuine JSON with only the recorded source-root prefix relocated.
native_raw = git("Evidence/NativeOutputSchema-20261208/Graph/RootNative/dump-package.json")
assert sha(native_raw) == "c5a0f4723cbc5027c3d0db5c307f122029f9acfb9d827a08132b86d41a3dcf96"
native_result_raw = git("Evidence/NativeOutputSchema-20261208/Graph/RootNative/RESULT.json")
assert sha(native_result_raw) == "e5185a976992badc4175099ec4f01471e6fe9e4dc1b8b6ee39f98a8f61fae2fd"
native_result = json.loads(native_result_raw)
assert native_result["dump"]["sha256"] == sha(native_raw)
assert native_result["nativeSourceRoot"] == native_result["nativePackagePath"]
native = scope["relocate"](json.loads(native_raw), native_result["nativeSourceRoot"])
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
import update_project
closure = update_project.application_product_closure(native)
assert "HanlinSchemaValidation" in closure[0]
old_pbx = git("AI_HLY.xcodeproj/project.pbxproj").decode()
new_pbx = update_project.update(package=native)
assert native_result["nativeSourceRoot"] not in new_pbx
(ROOT / "AI_HLY.xcodeproj/project.pbxproj").write_text(new_pbx)
assert update_project.update(package=native) == new_pbx
from project_graph import parse_project
old_objects = parse_project(old_pbx)["objects"]
objects = parse_project(new_pbx)["objects"]
changed = sorted(k for k in set(old_objects) | set(objects) if old_objects.get(k) != objects.get(k))
target_id, target = next((k, v) for k, v in objects.items() if v.get("isa") == "PBXNativeTarget" and v.get("name") == "HanlinMiniApps")
phase_id = next(k for k in target["buildPhases"] if objects[k]["isa"] == "PBXFrameworksBuildPhase")
expected_ids = {"AC1900000000000000000065", "AC1900000000000000000066", target_id, phase_id}
assert set(changed) == expected_ids, ("Unexpected project wiring changes", changed)
assert "AC1900000000000000000065" in target["packageProductDependencies"]
assert objects["AC1900000000000000000065"]["productName"] == "HanlinSchemaValidation"
assert objects["AC1900000000000000000066"]["productRef"] == "AC1900000000000000000065"
assert "AC1900000000000000000066" in objects[phase_id]["files"]
# Recheck generation with the newly wired project; no unrelated graph may shift.
final_text, final_receipt = generator.generate()
assert (final_text, final_receipt) == (text, receipt)
generator.check_generated_outputs(final_text, final_receipt)
for item in scope["verified"]:
    assert sha((ROOT / item["path"]).read_bytes()) == item["sourceSHA256"]
paths = ["Scripts/SDK/generate_manifest.py", "Scripts/SDK/application_products.json",
         "Scripts/SDK/update_project.py", "Package.swift",
         "docs/agent-sdk/unified-package-manifest.json", "AI_HLY.xcodeproj/project.pbxproj",
         "Scripts/SDK/generate_app_intents_resources.py",
         "Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/Localizable.xcstrings",
         "Packages/HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings"]
result = {
    "atUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "sourceBase": BASE,
    "nativeManifestInputs": 27, "newNativeEvaluations": 0,
    "originalReplaySHA256": sha(raw), "reusedOriginalNativeRootDumpSHA256": sha(native_raw),
    "scopeOfRootDumpReuse": "Existing application reachability and C++ import settings only; exact nativeSourceRoot relocated, new direct edge requires fresh root native validation.",
    "rootNativeResultSHA256": sha(native_result_raw),
    "relocatedNativeSourceRoot": native_result["nativeSourceRoot"],
    "sourceInputs": scope["verified"], "originalGeneratorUnmodified": True,
    "freshnessAndIdempotence": True, "products": 60, "targets": 133,
    "applicationSourceCount": 761, "changedProjectObjectIDs": changed,
    "newRootNativeEvaluation": "NOT_RUN", "nativeCompilation": "NOT_RUN",
    "nativeTests": "NOT_RUN",
    "files": [{"path": p, "sha256": sha((ROOT / p).read_bytes()), "bytes": (ROOT / p).stat().st_size} for p in paths]
}
out = PROOF / "GRAPH-GENERATION.json"
out.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
print(json.dumps({k:v for k,v in result.items() if k != "sourceInputs"}))
