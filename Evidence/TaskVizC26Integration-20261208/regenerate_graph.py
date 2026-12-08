#!/usr/bin/env python3
"""Feed one fresh TaskVisualizationKit leaf evaluation to the original SDK generator."""
from pathlib import Path
import ast, copy, datetime, hashlib, io, json, subprocess, sys, tarfile
ROOT = Path(__file__).resolve().parents[2]
PROOF = Path(__file__).resolve().parent
BASE = "9b94a13dc964d214e19c950e2c5edf3d700bef65"
LEAF_COMMIT = "190b16a4667cd3baa770987fd8aefc0745a05f81"
LEAF_PATH = "Packages/HanlinPresentationSDK/Package.swift"
OLD_PIN = "6492b3bc8c72f1cd8d83f1443df73f0d98b839a0"
NEW_PIN = "c26ea9b07345e0950d2849830bb6e8883016d626"
LEAF_SHA = "a103f41c3a8432320b40fde08a2dc55c0c9658f7a5d16379571eaed6209e1586"
def sha(b): return hashlib.sha256(b).hexdigest()
def git(path, rev=BASE):
    return subprocess.run(["git", "-C", str(ROOT), "show", rev + ":" + path],
                          check=True, capture_output=True, timeout=20).stdout
replay = ROOT / "Evidence/NativeOutputSchema-20261208/Graph/replay_original_generator.py"
raw = replay.read_bytes()
assert sha(raw) == "d9983d3929938f410766675e12d7cd786e3773773e3fce9d2b2eb0f04c2013b6"
tree = ast.parse(raw, filename=str(replay))
prefix = []
for node in tree.body:
    if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "before_package" for t in node.targets):
        break
    prefix.append(node)
else:
    raise AssertionError("Original replay boundary changed")
archive_nodes = [i for i,n in enumerate(prefix) if isinstance(n, ast.With)
                 and len(n.items) == 1
                 and ast.unparse(n.items[0].context_expr) == "tarfile.open(fileobj=io.BytesIO(bundle))"]
assert len(archive_nodes) == 1
boundary = archive_nodes[0]
scope = {"__file__": str(replay), "__name__": "verified_original_taskviz_graph_inputs"}
# Preserve the original input loader. Replace only its one historical Presentation
# leaf-loading block with this independently verified actual successor evaluation.
exec(compile(ast.Module(body=prefix[:boundary], type_ignores=[]), str(replay), "exec"), scope)
old_matches = []
with tarfile.open(fileobj=io.BytesIO(scope["bundle"])) as archive:
    graph_inputs = json.loads(archive.extractfile("source/GRAPH-INPUTS.json").read())
    old_entry = next(f for f in graph_inputs["files"] if f["path"] == LEAF_PATH)
    assert sha(git(LEAF_PATH)) == old_entry["sha256"] == "ca35031cbb4e956f2580637bd049d1d7ebb0db914d6b4cf87008c43e836565f4"
    for member in archive.getnames():
        if "/native-manifests/" not in member or not member.endswith(".stdout.json"):
            continue
        data = archive.extractfile(member).read()
        value = json.loads(data)
        if value.get("name") != "HanlinPresentationSDK":
            continue
        receipt = json.loads(archive.extractfile(member.replace(".stdout.json", ".receipt.json")).read())
        assert receipt["exit"] == 0 and sha(data) == receipt["stdoutSHA256"] == "c80b5adfb5a633d07d0a6f0b516865fe7ebbc2b22d41d731993a36a091bd64e7"
        path = receipt["args"][receipt["args"].index("--package-path")+1]
        old_prefix = path.removesuffix("/Packages/HanlinPresentationSDK")
        old_matches.append((value, old_prefix))
assert len(old_matches) == 1
native = PROOF / "LeafNative"
manifest = json.loads((native / "MANIFEST.json").read_text())
assert sha((native / "MANIFEST.json").read_bytes()) == "e254f87341f3ef78602c36e3f24032528e2f9866eeb68c109b7bafa278a19a0a"
assert len(manifest["files"]) == 17 and manifest["sourceCommit"] == LEAF_COMMIT
for item in manifest["files"]:
    p = native / item["path"]
    assert p.is_file() and not p.is_symlink() and sha(p.read_bytes()) == item["sha256"] and p.stat().st_size == item["bytes"]
phase = native / "execution-presentationsdk01"
rr = (phase / "RESULT.json").read_bytes()
assert sha(rr) == "b844eaa5f338691f10d0954eacf3954101d0dd9e71e61a41bf47fb5823c6cd49"
result = json.loads(rr)
assert result["sourceCommit"] == LEAF_COMMIT and result["owner"] == "/root/shortcuts_source"
assert result["guardianExit"] == 0 and result["errors"] == [] and result["originalSourceUnchanged"]
guard = result["guardianResult"]
assert guard["childReturnCode"] == 0 and guard["signals"] == [] and guard["terminationReason"] is None
assert guard["finalGroupState"] == result["ownGroupObserved"] == result["guardianGroupObserved"] == "ABSENT_ESRCH"
assert all(guard[k] == result[k] for k in ["owner", "sourceCommit", "phase", "runUUID"])
assert not result["nativeProductBuild"] and result["nativeTestsExecuted"] == 0 and not result["resolve"] and not result["simulator"]
current_leaf = (ROOT / LEAF_PATH).read_bytes()
assert sha(current_leaf) == LEAF_SHA and current_leaf == git(LEAF_PATH, LEAF_COMMIT)
assert current_leaf == git(LEAF_PATH).replace(OLD_PIN.encode(), NEW_PIN.encode())
new_raw = (phase / "dump-package.json").read_bytes()
assert sha(new_raw) == result["dump"]["sha256"] == "d79e23bce9025fb9ed941b1465bdc332266ba9d82d8d7b56dd8900bff1cd8512"
new_native = json.loads(new_raw)
assert (len(new_native["targets"]), len(new_native["products"]), len(new_native["dependencies"])) == (20,12,8)
old_value, old_prefix = old_matches[0]
old_normal = scope["relocate"](old_value, old_prefix)
new_normal = scope["relocate"](new_native, result["nativeSourceRoot"])
def differences(a,b,path="$"):
    if type(a) is not type(b): return [{"path":path,"old":a,"new":b}]
    if isinstance(a,dict):
        assert a.keys() == b.keys(), path
        return [d for k in a for d in differences(a[k],b[k],path+"."+k)]
    if isinstance(a,list):
        assert len(a) == len(b), path
        return [d for i,(x,y) in enumerate(zip(a,b)) for d in differences(x,y,path+"["+str(i)+"]")]
    return [] if a == b else [{"path":path,"old":a,"new":b}]
leaf_diff = differences(old_normal,new_normal)
assert leaf_diff == [{"path":"$.dependencies[4].sourceControl[0].requirement.revision[0]","old":OLD_PIN,"new":NEW_PIN}]
scope["all_manifests"]["Packages/HanlinPresentationSDK"] = new_normal
scope["verified"].append({"path":LEAF_PATH,"sourceSHA256":LEAF_SHA,
    "evaluation":"reused-original-native-taskviz-c26","sourceCommit":LEAF_COMMIT,
    "receiptSHA256":sha(rr),"stdoutSHA256":sha(new_raw),"elapsedSeconds":result["elapsedSeconds"]})
# The remainder verifies the same original Agent/AppExtensions evaluations,
# package inventory and generator input callbacks. No historical evidence writes run.
exec(compile(ast.Module(body=prefix[boundary+1:], type_ignores=[]), str(replay), "exec"), scope)
generator = scope["generator"]
assert generator.ROOT == ROOT and len(scope["verified"]) == 27
assert sha((ROOT / "Scripts/SDK/generate_manifest.py").read_bytes()) == "2fe5defc14d3b2c803ca5408e2fd9052f9910464efcfbeb7029df0b606652303"
before = git("Package.swift").decode()
assert before.count(OLD_PIN) == 1
text, receipt = generator.generate()
assert text == before.replace(OLD_PIN,NEW_PIN), "Unexpected root manifest delta"
old_receipt = json.loads(git("docs/agent-sdk/unified-package-manifest.json"))
expected_receipt = copy.deepcopy(old_receipt)
assert expected_receipt["inputs"][LEAF_PATH] == old_entry["sha256"]
expected_receipt["inputs"][LEAF_PATH] = LEAF_SHA
assert receipt == expected_receipt, differences(old_receipt,receipt)
assert receipt["targets"] == 133 and len(receipt["products"]) == 60 and receipt["applicationSourceCount"] == 761
assert generator.generate() == (text,receipt)
(ROOT / "Package.swift").write_text(text)
(ROOT / "docs/agent-sdk/unified-package-manifest.json").write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+"\n")
generator.check_generated_outputs(text,receipt)
# Only app reachability and C++ import settings are consumed here. The independent
# leaf comparison proves all targets/settings unchanged; the root revision alone
# changed. Full native evaluation of the new root remains a separate gate.
old_root = ROOT / "Evidence/MiniAppResponseContract-20261208/Native-1d1c0af1/root30/execution-root01"
root_raw = (old_root / "dump-package.json").read_bytes()
assert sha(root_raw) == "c926f7d3a919cd47988054ad34afa5aebfddea0cc9ba05d323aeafbab065418c"
root_result = json.loads((old_root / "RESULT.json").read_text())
root_value = scope["relocate"](json.loads(root_raw),root_result["nativeSourceRoot"])
sys.path.insert(0,str(ROOT/"Scripts/SDK"))
import update_project
assert update_project.update(package=root_value) == (ROOT/"AI_HLY.xcodeproj/project.pbxproj").read_text()
assert (ROOT/"AI_HLY.xcodeproj/project.pbxproj").read_bytes() == git("AI_HLY.xcodeproj/project.pbxproj")
for item in scope["verified"]:
    assert sha((ROOT/item["path"]).read_bytes()) == item["sourceSHA256"]
result_record = {
 "atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"base":BASE,"leafSourceCommit":LEAF_COMMIT,
 "nativeInputs":27,"unchangedAcceptedEvaluationsReused":26,"changedLeafActualEvaluations":1,
 "originalGeneratorSHA256":"2fe5defc14d3b2c803ca5408e2fd9052f9910464efcfbeb7029df0b606652303",
 "originalInputReplaySHA256":sha(raw),"originalReplayBlockReplaced":"Historical PresentationSDK leaf only",
 "leafResultSHA256":sha(rr),"leafRawSHA256":sha(new_raw),"leafSemanticDifferences":leaf_diff,
 "sourceInputs":scope["verified"],"rootSourceOnlyDifference":{"oldRevision":OLD_PIN,"newRevision":NEW_PIN},
 "generatedReceiptOnlyDifference":"inputs."+LEAF_PATH,"originalProjectUpdaterByteUnchanged":True,
 "products":60,"targets":133,"applicationSourceCount":761,"freshnessAndIdempotence":True,
 "PackageSwiftSHA256":sha((ROOT/"Package.swift").read_bytes()),
 "GeneratedManifestSHA256":sha((ROOT/"docs/agent-sdk/unified-package-manifest.json").read_bytes()),
 "XcodeProjectSHA256":sha((ROOT/"AI_HLY.xcodeproj/project.pbxproj").read_bytes()),
 "newRootNativeEvaluation":"NOT_RUN","dependencyResolution":"NOT_RUN","fullConsumerBuild":"NOT_RUN",
 "priorKit11Scope":"Original TaskVisualizationKit c26 selected geometry tests only; not re-executed or assigned to full Hanlin/UI."
}
(PROOF/"GRAPH-GENERATION.json").write_text(json.dumps(result_record,indent=2)+"\n")
print(json.dumps({k:v for k,v in result_record.items() if k!="sourceInputs"}))
