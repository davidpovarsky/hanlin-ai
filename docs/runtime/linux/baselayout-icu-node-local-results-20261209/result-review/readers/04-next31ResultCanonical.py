import pathlib,json,hashlib,subprocess
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81")
sourceRoot=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
files={x["path"]:x for x in json.loads((root/"observations/01-frozen-payload-map.json").read_text())["files"]}
refs=json.loads(files["canonical-input-references.json"]["text"])
sourceSnapshot=json.loads((sourceRoot/"observations/01-frozen-source-payload-map.json").read_text())
sourceRecords=sourceSnapshot["records"];sourcePrefix=sourceSnapshot["prefix"]
bindingPath=sourceRoot/"observations/04-structural-validator-and-input-binding.json"
bb=bindingPath.read_bytes();assert hashlib.sha256(bb).hexdigest()=="70e840f4f5289a32ab604ec21597ed971b04f8901506e1d8d6ac47674bd5e6be"
binding=json.loads(bb)
allRefs=[x["canonical"] for x in refs["references"]]+[refs[k] for k in ("rootAuthorization","sourceBatch","sourceReview","previousFullCustodyBinding")]
unique={r["gitCommit"]+":"+r["path"]:r for r in allRefs}
out={}
repo=pathlib.Path("/Users/m1/builds/hanlin-linux-admission-ff770f81")
for key,r in unique.items():
    if r["gitCommit"]==sourceSnapshot["commit"]:
        rel=r["path"][len(sourcePrefix)+1:];old=sourceRecords[rel]
        assert all(old[k]==r[k] for k in ("bytes","sha256","gitBlobID"))
        content={"text":old["text"]} if "text" in old else {"record":old["record"]}
        method="REUSED_EXACT_PRIOR_REVIEW_SOURCE_BLOB_OBSERVATION"
    else:
        assert r["gitCommit"]=="f1b17fbda8cd0deace0afbb67cbe88f783ec4953"
        oid=subprocess.check_output(["git","rev-parse",r["gitCommit"]+":"+r["path"]],cwd=str(repo),timeout=20).decode().strip()
        assert oid==r["gitBlobID"]
        b=subprocess.check_output(["git","cat-file","blob",oid],cwd=str(repo),timeout=20)
        assert len(b)==r["bytes"] and hashlib.sha256(b).hexdigest()==r["sha256"]
        t=b.decode();assert "\x00" not in t
        content={"record":json.loads(t)} if r["path"].endswith(".json") else {"text":t}
        method="READ_IMMUTABLE_CANONICAL_ROOT_GIT_BLOB"
    out[key]={"reference":r,"method":method,**content}
review=out[refs["sourceReview"]["gitCommit"]+":"+refs["sourceReview"]["path"]]["record"]
auth=out[refs["rootAuthorization"]["gitCommit"]+":"+refs["rootAuthorization"]["path"]]["record"]
assert refs["sourceReview"]["sha256"]=="97d6e09a84a8c083b3a4e8887afd09db6c882a9a30cf5fa65db16fa55a650408"
assert review["disposition"]=="NO_BLOCKING_SOURCE_FINDINGS" and review["sourceFreeze"]["commit"]==sourceSnapshot["commit"]
result={"canonicalReferences":out,"reusedSourceBinding":{"path":str(bindingPath),"bytes":len(bb),"sha256":hashlib.sha256(bb).hexdigest(),"priorCoverage":binding["priorCoverage"],"profiles":binding["profiles"]},"sourceAuditRepeated":False,"privateCapturedPayloadsReread":False}
p=root/"observations/03-canonical-and-source-binding.json";b=(json.dumps(result,indent=2,sort_keys=True)+"\n").encode()
with p.open("xb") as f:f.write(b)
print(json.dumps({"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"referenceRows":len(refs["references"]),"uniqueCanonicalRecords":len(out),"newRootGitBlobsRead":sum(x["method"]=="READ_IMMUTABLE_CANONICAL_ROOT_GIT_BLOB" for x in out.values()),"reusedPriorSourceRecords":sum(x["method"]=="REUSED_EXACT_PRIOR_REVIEW_SOURCE_BLOB_OBSERVATION" for x in out.values()),"rootAuthorization":auth,"sourceReviewDisposition":review["disposition"]},sort_keys=True))
