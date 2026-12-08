from pathlib import Path
import subprocess,json,hashlib,stat,shutil,difflib,collections,datetime
REPO=Path("/mnt/development/projects/worktrees/hanlin-schema-quota-fixture-3be487f3")
SOURCE="e16e1618d059975aafb97f210b173d04c41d9c43"
OLD_SOURCE="af437518b474f38bacec7325d0fc888d1b79483c"
PRIOR=Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/native-plan/af437518-reuse-attempt01")
BASE=PRIOR/"fixture"; OVERLAY=PRIOR/"prepare02-source-proposal/fixture"
OUT=REPO/"Evidence/NativeSchemaQuota-20261208"
FIXTURE=OUT/"candidate01/fixture"
OLD_ROOT="/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01"
NEW_ROOT="/Users/m1/builds/hanlin-schema-quota-e16e1618-3be487f3/native-attempt01"
FRESH=["HanlinMiniAppCore","HanlinScriptStore","HanlinScriptExtensions"]
def sha(b): return hashlib.sha256(b).hexdigest()
def git(*args):
    return subprocess.check_output(["git","-C",str(REPO),*args])
def blob(p): return blob_cache[p]
def write(path,data):
    path.parent.mkdir(parents=True,exist_ok=True)
    if isinstance(data,str): data=data.encode()
    assert not path.exists(),str(path)
    path.write_bytes(data);path.chmod(0o644)
def put_json(path,data):write(path,json.dumps(data,ensure_ascii=False,indent=2)+"\n")
assert git("rev-parse","HEAD").decode().strip()==SOURCE
assert not OUT.exists()
assert git("status","--porcelain=v1")==b""
old_manifest=json.loads((OVERLAY/"FIXTURE_COMPLETE_MANIFEST.json").read_bytes())
assert sha((OVERLAY/"FIXTURE_COMPLETE_MANIFEST.json").read_bytes())=="9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8"
baseline={}
for row in old_manifest["files"]:
    rel=row["path"];p=OVERLAY/rel if (OVERLAY/rel).is_file() else BASE/rel;b=p.read_bytes()
    assert len(b)==row["bytes"] and sha(b)==row["sha256"],rel
    assert stat.S_IMODE(p.stat().st_mode)==0o644,(rel,"mode")
    baseline[rel]=b
assert len(baseline)==176
old_sources=json.loads((BASE/"SOURCE_MANIFEST.json").read_bytes())
tree=git("ls-tree","-r","--name-only",SOURCE).decode().splitlines()
wanted={r["originalPath"] for r in old_sources["sourceFiles"]}
for module in FRESH:
    wanted.update(p for p in tree if p.startswith("Packages/HanlinPlatform/Sources/"+module+"/"))
wanted.update("Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/"+n for n in ["HanlinNativeSnippetConfirmationTests.swift","HanlinPreparedRequestStorageBudgetTests.swift"])
wanted=sorted(wanted)
batch=subprocess.run(["git","-C",str(REPO),"cat-file","--batch"],input=("".join(SOURCE+":"+p+"\n" for p in wanted)).encode(),stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)
blob_cache={};cursor=0
for p in wanted:
    end=batch.stdout.index(b"\n",cursor);header=batch.stdout[cursor:end].decode().split()
    assert len(header)==3 and header[1]=="blob",(p,header)
    size=int(header[2]);start=end+1
    blob_cache[p]=batch.stdout[start:start+size]
    assert batch.stdout[start+size:start+size+1]==b"\n"
    cursor=start+size+1
assert cursor==len(batch.stdout)

files=dict(baseline)
sources={}
for row in old_sources["sourceFiles"]:
    if row["path"].endswith("HanlinSharedMiniAppRequestFileTests.swift"):
        files.pop(row["path"]);continue
    current=blob(row["originalPath"])
    files[row["path"]]=current
    sources[row["path"]]={"path":row["path"],"originalPath":row["originalPath"],"bytes":len(current),"sha256":sha(current),"mode":"0644"}
tree=git("ls-tree","-r","--name-only",SOURCE).decode().splitlines()
for module in FRESH:
    prefix="Packages/HanlinPlatform/Sources/"+module+"/"
    for path in tree:
        if not path.startswith(prefix):continue
        dest="packages/"+path[len("Packages/"):]
        current=blob(path)
        files[dest]=current
        sources[dest]={"path":dest,"originalPath":path,"bytes":len(current),"sha256":sha(current),"mode":"0644"}
for name in ["HanlinNativeSnippetConfirmationTests.swift","HanlinPreparedRequestStorageBudgetTests.swift"]:
    path="Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/"+name
    dest="tests/HanlinScriptExtensionsTests/"+name;current=blob(path)
    files[dest]=current
    sources[dest]={"path":dest,"originalPath":path,"bytes":len(current),"sha256":sha(current),"mode":"0644"}
# Keep the original fixture's role and flags. Only private task names/paths change.
replacements=[
    (OLD_ROOT,NEW_ROOT),
    ("HanlinRequestFileNativeHost","HanlinSchemaQuotaNativeHost"),
    ("HanlinRequestFileHost","HanlinSchemaQuotaHost"),
    ("HanlinRequestFileLab","HanlinSchemaQuotaLab"),
    ("com.hanlin.requestfile.unit11","com.hanlin.schemaquota.unit59"),
    ("hanlin.requestFile.unit11","hanlin.schemaQuota.unit59"),
    ("HANLIN_REQUEST_FILE_ADMISSION_RUN","HANLIN_SCHEMA_QUOTA_ADMISSION_RUN"),
    ("HANLIN_REQUEST_FILE_NATIVE_LINK_IDENTITY","HANLIN_SCHEMA_QUOTA_NATIVE_LINK_IDENTITY"),
    ("request-file-"+OLD_SOURCE+"-attempt01","schema-quota-"+SOURCE+"-attempt01")]
for rel in list(files):
    if rel in sources or rel.endswith(".json"):continue
    if not (rel.startswith("host/") or rel.endswith("Package.swift") or rel.startswith("packages/HanlinRequestFileNativeHost/")):continue
    text=files.pop(rel).decode()
    dest=rel
    for old,new in replacements:text=text.replace(old,new);dest=dest.replace(old,new)
    text=text.replace("// PRIVATE original-source component projection. Source "+OLD_SOURCE+"; five unchanged full targets reused from d411be118c972ab4bc13c38caf6ce216fb70876d.",
        "// PRIVATE original-source component projection. Source "+SOURCE+"; current Core, ScriptStore and ScriptExtensions compile as whole targets.")
    files[dest]=text.encode()
platform="packages/HanlinPlatform/Package.swift";text=files[platform].decode()
old='    targets: [\n        .target(name: "HanlinScriptExtensions",\n            dependencies: [],'
new='''    targets: [
        .target(name: "HanlinMiniAppCore",
            dependencies: [],
            swiftSettings: [.unsafeFlags(flags)]),
        .target(name: "HanlinScriptStore",
            dependencies: ["HanlinMiniAppCore"],
            swiftSettings: [.unsafeFlags(flags)]),
        .target(name: "HanlinScriptExtensions",
            dependencies: ["HanlinScriptStore"],'''
assert text.count(old)==1;text=text.replace(old,new)
files[platform]=text.encode()
native="packages/HanlinSchemaQuotaNativeHost/Package.swift";text=files[native].decode()
old_store='"'+NEW_ROOT+'/ReusedOriginalTargets/HanlinScriptStore.o",'
assert text.count(old_store)==1;text=text.replace(old_store,"")
old_archive='"/Users/m1/builds/hanlin-openui-share-3be487f3/native-ui-attempt01/RetainedOriginalDependencies-113.a"'
new_archive='"'+NEW_ROOT+'/RetainedOriginalDependencies-112.a"'
assert text.count(old_archive)==1;text=text.replace(old_archive,new_archive)
files[native]=text.encode()
# Add the current whole Core module to the existing linkage identity anchor, not a substitute implementation.
anchor="packages/HanlinSchemaQuotaNativeHost/Sources/HanlinSchemaQuotaNativeHost/NativeHost.swift"
text=files[anchor].decode();assert "import HanlinMiniAppCore" not in text
files[anchor]=text.replace("import HanlinScriptStore\n","import HanlinScriptStore\nimport HanlinMiniAppCore\n").encode()
project="host/project.yml";text=files[project].decode()
old="      - path: ../tests/HanlinScriptExtensionsTests/HanlinSharedMiniAppRequestFileTests.swift"
new="      - path: ../tests/HanlinScriptExtensionsTests/HanlinNativeSnippetConfirmationTests.swift\n      - path: ../tests/HanlinScriptExtensionsTests/HanlinPreparedRequestStorageBudgetTests.swift"
assert text.count(old)==1;text=text.replace(old,new)
files[project]=text.encode()
old_reuse=json.loads(baseline["provenance/REUSED_ORIGINAL_TARGETS.json"])
reuse=dict(old_reuse)
reuse["consumerSource"]=SOURCE;reuse["consumerRoot"]=NEW_ROOT
reuse["status"]="SOURCE_ONLY_REUSE_CANDIDATE_NOT_NATIVE_READBACK"
reuse["freshWholeTargetExclusion"]=["HanlinMiniAppCore","HanlinScriptStore","HanlinScriptExtensions"]
reuse["excluded"]=list(dict.fromkeys(old_reuse["excluded"]+["HanlinMiniAppCore.o","HanlinScriptStore.o"]))
reuse["unchangedSourceTrees"]={k:v for k,v in old_reuse["unchangedSourceTrees"].items() if k!="HanlinScriptStore"}
reuse["files"]=[x for x in old_reuse["files"] if x.get("module")!="HanlinScriptStore"]
reuse["bytes"]=sum(x["bytes"] for x in reuse["files"])
reuse["baselineReceiptSHA256"]=sha(baseline["provenance/REUSED_ORIGINAL_TARGETS.json"])
reuse["whyStoreFresh"]="The current Core broker differs from the retained Core producer. ScriptStore is Core's direct consumer and is rebuilt with the current module despite unchanged Store source."
for name,expected in reuse["unchangedSourceTrees"].items():
    path="Packages/HanlinPlatform/Tests/Fixtures/LegacyWidgetStore" if name=="HanlinLegacyWidgetStoreFixture" else "Packages/HanlinPlatform/Sources/"+name
    assert git("rev-parse",SOURCE+":"+path).decode().strip()==expected,name
files["provenance/REUSED_ORIGINAL_TARGETS.json"]=(json.dumps(reuse,indent=2)+"\n").encode()
files["provenance/BASELINE_REUSED_ORIGINAL_TARGETS.json"]=baseline["provenance/REUSED_ORIGINAL_TARGETS.json"]
review=json.loads(baseline["provenance/COMPILED_DEPENDENCY_REVIEW.json"])
old_pairs=review["cachedArtifactEvidence"]["originalSourceTreePairs"]
tree_rows=[]
for row in old_pairs:
    actual=git("rev-parse",SOURCE+":"+row["originalPath"]).decode().strip()
    tree_rows.append({"module":row["name"],"path":row["originalPath"],"producerTree":row["gitTreeBefore"],"currentTree":actual,"sourceIdentical":actual==row["gitTreeBefore"],"action":"REBUILD_CURRENT_WHOLE_TARGET" if row["name"]=="HanlinMiniAppCore" else "REUSE_CANDIDATE_REQUIRES_LIVE_BYTES_AND_NATIVE_IMPORT_LINK"})
assert [x["module"] for x in tree_rows if not x["sourceIdentical"]]==["HanlinMiniAppCore"]
files["provenance/CURRENT_REUSE_SOURCE_TREES.json"]=(json.dumps({"sourceCommit":SOURCE,"producerSourceCommit":"7de4b7fd086e8278bfb1cd3de73205c2c20f019e","rows":tree_rows,"nativeReadbackPerformed":False},indent=2)+"\n").encode()
projection=json.loads(baseline["PROJECTION.json"])
projection.update({"status":"SOURCE_ONLY_SUCCESSOR_NOT_STAGED_NOT_RUN","sourceCommit":SOURCE,"freshWholeTargets":FRESH,
    "cachedWholeTargets":[x for x in projection["cachedWholeTargets"] if x not in FRESH],
    "additionalBuildOrder":["HanlinMiniAppCore -> HanlinScriptStore -> HanlinScriptExtensions"],
    "expectedMethods":34,"expectedExpandedCases":59,
    "selectedSuites":["HanlinScriptExtensionsTests/HanlinPreparedRequestStorageBudgetTests","HanlinScriptExtensionsTests/HanlinNativeSnippetConfirmationTests"],
    "fixtureOnlyUnselectedSuite":"HanlinScriptExtensionsTests/HanlinSharedMiniAppRequestTests",
    "scope":"Current whole Core10, ScriptStore6 and ScriptExtensions88; quota27 and NativeSnippetConfirmation32 only. Original SharedRequest whole file supplies its fixture but its24 cases are not selected. Adapter8, prior native25, lower19, af43711, Apple UI and physical tests are not selected.",
    "freshOriginalProductionSwiftFiles":104,"sourceManifestPreserved":False,"parentFixtureManifestSHA256":sha((OVERLAY/"FIXTURE_COMPLETE_MANIFEST.json").read_bytes()),
    "compiledWholeTargetReuse":"provenance/REUSED_ORIGINAL_TARGETS.json","sourceOnlyAdmission":True})
projection.pop("selectedSuite",None)
projection["retainedArchive"]={"path":NEW_ROOT+"/RetainedOriginalDependencies-112.a","sha256":None,"status":"NOT_CREATED_SOURCE_PLAN_ONLY",
    "sourcePath":"/Users/m1/builds/hanlin-openui-share-3be487f3/native-ui-attempt01/RetainedOriginalDependencies-113.a",
    "sourceSHA256":"e8a48bbd1c54e1f7fb6244da57c16cc211abaa932aacf6e40766b43408f2666e",
    "sourceMembers":113,"members":112,"remove":["HanlinMiniAppCore.o"],"linkedOnlyBy":"HanlinSchemaQuotaNativeHost","noForceLoad":True,
    "freshModulesMustBeAbsent":FRESH+list(reuse["unchangedSourceTrees"]),
    "originalProjectionRecipeSHA256":"8d3a1e0c3077b6b720e60c5d80464e6dc778c62f08546e726cb946527f096824"}
files["PROJECTION.json"]=(json.dumps(projection,indent=2)+"\n").encode()
source_rows=sorted(sources.values(),key=lambda x:x["path"])
swift_rows=[x for x in source_rows if x["path"].endswith(".swift")]
whole_tests=[x for x in swift_rows if x["path"].startswith("tests/")]
fresh_counts={n:sum(x["originalPath"].startswith("Packages/HanlinPlatform/Sources/"+n+"/") and x["path"].endswith(".swift") for x in source_rows) for n in FRESH}
assert fresh_counts=={"HanlinMiniAppCore":10,"HanlinScriptStore":6,"HanlinScriptExtensions":88},fresh_counts
assert len(whole_tests)==3
source_manifest={"sourceCommit":SOURCE,"sourceTree":git("rev-parse",SOURCE+"^{tree}").decode().strip(),"originalSwiftProductionAndFixtureFiles":len(swift_rows)-len(whole_tests),"wholeTestSwiftFiles":len(whole_tests),
    "freshWholeOriginalTargets":fresh_counts,"freshOriginalSwiftFiles":104,"sourceFiles":source_rows,"nativeTestsExecuted":0}
files["SOURCE_MANIFEST.json"]=(json.dumps(source_manifest,indent=2)+"\n").encode()
# The whole original source files are unchanged bytes; source target modes come from Git.
for row in source_rows: assert files[row["path"]]==blob(row["originalPath"])
# Original private host/project inputs are only namespace/test-selection/current-whole-target adaptations.
files.pop("FIXTURE_COMPLETE_MANIFEST.json",None)
for rel,data in sorted(files.items()):write(FIXTURE/rel,data)
fixture_rows=[{"path":rel,"bytes":len(data),"sha256":sha(data),"mode":"0644"} for rel,data in sorted(files.items())]
put_json(FIXTURE/"FIXTURE_COMPLETE_MANIFEST.json",{"sourceCommit":SOURCE,"files":fixture_rows})
OUT.mkdir(parents=True,exist_ok=True)
put_json(OUT/"BASELINE-FIXTURE.json",{"sourceCommit":OLD_SOURCE,"basePath":str(BASE),"overlayPath":str(OVERLAY),"overlayManifestSHA256":sha((OVERLAY/"FIXTURE_COMPLETE_MANIFEST.json").read_bytes()),"verifiedPayloads":176,"allBytesHashesModesVerified":True,"macReads":0,"nativeRuns":0})
changed=[]
for rel in sorted(set(baseline)|set(files)):
    before=baseline.get(rel);after=files.get(rel)
    if before!=after:changed.append({"path":rel,"beforeSHA256":sha(before) if before is not None else None,"afterSHA256":sha(after) if after is not None else None,"bytes":len(after) if after is not None else None})
put_json(OUT/"FIXTURE-DELTA.json",{"sourceCommit":SOURCE,"parentSourceCommit":OLD_SOURCE,"changedPaths":changed,"freshTargetCounts":fresh_counts,"wholeTestFiles":[x["originalPath"] for x in whole_tests],"nativeRun":False})
parts=[]
# Preserve reviewer-readable mapping, including renamed private host paths.
for old_rel,new_rel in [
    ("packages/HanlinPlatform/Package.swift","packages/HanlinPlatform/Package.swift"),
    ("packages/HanlinRequestFileNativeHost/Package.swift",native),
    ("packages/HanlinRequestFileNativeHost/Sources/HanlinRequestFileNativeHost/NativeHost.swift",anchor),
    ("host/project.yml","host/project.yml"),
    ("host/copy_original_resources.py","host/copy_original_resources.py"),
    ("host/Sources/HanlinRequestFileHost.swift","host/Sources/HanlinSchemaQuotaHost.swift"),
    ("host/Sources/NativeLinkIdentity.swift","host/Sources/NativeLinkIdentity.swift")]:
    parts.extend(difflib.unified_diff(baseline[old_rel].decode().splitlines(True),files[new_rel].decode().splitlines(True),fromfile="original/"+old_rel,tofile="candidate01/"+new_rel))
write(OUT/"FIXTURE-ADAPTATION.patch","".join(parts))
put_json(OUT/"PREPARATION.json",{"status":"SOURCE_ONLY_FIXTURE_FROZEN_NO_NATIVE","createdAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"sourceCommit":SOURCE,"fixturePath":str(FIXTURE),"fixtureFileCount":len(fixture_rows),"fixtureBytes":sum(x["bytes"] for x in fixture_rows),"fixtureManifestSHA256":sha((FIXTURE/"FIXTURE_COMPLETE_MANIFEST.json").read_bytes()),"sourceManifestSHA256":sha(files["SOURCE_MANIFEST.json"]),"freshWholeTargets":fresh_counts,"originalSwiftFilesPreserved":len(swift_rows),"selectedMethods":34,"expectedExpandedCases":59,"nativeTestsExecuted":0,"macCopy":False,"compiler":False,"resolve":False,"simulator":False})
print(json.dumps(json.loads((OUT/"PREPARATION.json").read_bytes())))
