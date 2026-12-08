from pathlib import Path
import json,hashlib,shutil,os,datetime
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
producer=Path("/Users/m1/builds/hanlin-rich-state-d411-3be487f3/native-attempt01")
fixture=root/"fixture"
def sha(p):
    h=hashlib.sha256()
    with Path(p).open("rb") as f:
        for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
    return h.hexdigest()
old_manifest=producer/"fixture/FIXTURE_COMPLETE_MANIFEST.json"
assert sha(old_manifest)=="deafa9aa27db480a7e0b8748aadb4023acb56d688d1db1f763384c12933b1c48"
for row in json.loads(old_manifest.read_text())["files"]:
    p=producer/"fixture"/row["path"];assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"],row["path"]
assert sha(producer/"execution-build01/RESULT.json")=="9fadb1d3803f2788641359e50362f36ef3e43f1088df69f0184945fded327ee9"
manifest=json.loads((fixture/"provenance/SUCCESSOR_INPUT_MANIFEST.json").read_text())
assert manifest["producerSourceCommit"]=="d411be118c972ab4bc13c38caf6ce216fb70876d"
assert manifest["successorSourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727"
inputs=root/"Inputs";inputs.mkdir(exist_ok=False)
copies=[]
for row in manifest["files"]:
    src=Path(row["source"]);rel=Path(row["destination"])
    assert producer in src.parents and not rel.is_absolute() and ".." not in rel.parts
    assert sha(src)==row["sha256"] and src.stat().st_size==row["bytes"],str(src)
    target=inputs/rel;target.parent.mkdir(parents=True,exist_ok=True)
    shutil.copy2(src,target)
    assert sha(target)==row["sha256"] and target.stat().st_size==row["bytes"],str(target)
    copies.append({"path":str(target),"producerPath":str(src),"bytes":row["bytes"],"sha256":row["sha256"],"kind":row["kind"]})
old_prepared=producer/"PREPARED_INPUTS.json"
assert sha(old_prepared)=="5839d452d6010ba3dbacb0dba8773d3c29714a411a52326eab734667556cb8e5"
prepared=json.loads(old_prepared.read_text())
prepared["producerPreparationUTC"]=prepared["utc"]
prepared["producerSourceCommit"]=prepared["sourceCommit"]
prepared["sourceCommit"]="7e906e280cf60ff4ddb4121aca8b480706fa3727"
prepared["producerRoot"]=str(producer)
prepared["reusedInputFiles"]=copies
prepared["producerFixtureManifestSHA256"]=sha(old_manifest)
prepared["utc"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
prepared["fixtureManifestSHA256"]=sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")
prepared["sourceManifestSHA256"]=sha(fixture/"SOURCE_MANIFEST.json")
assert prepared["fixtureManifestSHA256"]=="a83a8c5f0e8b83357ba5696f49aed8e0c53579a702ac7af09c7c10cc31439933"
assert prepared["sourceManifestSHA256"]=="f431afe69bccfac6ac0463d15c69c26d4be30d1d830406346595eb6cf5ce1bc5"
prepared["singleDynamicProductSHA256"]=manifest["frameworkSHA256"]
prepared["freshSwiftCompilationInputs"]=3
prepared["scope"]="Unchanged original six-module native product reused; whole original corrected test only, two unchanged harness files. No production recompile and no extra static archive link."
for entry in prepared["moduleFileHashes"]+prepared["originalResourceFiles"]:
    assert sha(entry["path"])==entry["sha256"] and Path(entry["path"]).stat().st_size==entry["bytes"],entry["path"]
assert sha(prepared["retainedArchive"]["path"])==prepared["retainedArchive"]["sha256"]
for name in ["module-cache","clang-module-cache"]: (root/name).mkdir(exist_ok=True)
p=root/"PREPARED_INPUTS.json";p.write_text(json.dumps(prepared,indent=2)+"\n")
print(json.dumps({"prepared":str(p),"sha256":sha(p),"reusedFiles":len(copies),"reusedBytes":sum(x["bytes"] for x in copies),"nativeCompilerInvocations":0}))
