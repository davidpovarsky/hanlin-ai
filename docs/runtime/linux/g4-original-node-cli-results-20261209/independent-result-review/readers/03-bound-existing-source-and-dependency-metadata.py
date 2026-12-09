import pathlib,json,hashlib,os
review=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-cli-result-review-ff770f81")
paths={
 "sourceManifest":("/Users/m1/builds/hanlin-linux-g4-node-results-ff770f81/public/receipts/source-manifest.json","237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0"),
 "priorNpmStaging":("/Users/m1/builds/hanlin-linux-g4-node-results-ff770f81/public/receipts/g4-npm-install-r2-operation.json","dddfb6147e624f4a56d39122510299b49db5ae2cf39a1c74d6454e11841ae095"),
 "installedLockSnapshot":("/Users/m1/builds/hanlin-linux-g4-node-results-ff770f81/public/dependency-staging/installed-lock.snapshot.json","b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2"),
 "maintainedSourceReconciliation":("/Users/m1/builds/hanlin-linux-g4-host-reconciliation-ff770f81-82b6/reconciliation.json","f43b0c49869de5a6a2e02bf664639067bc7cef72934618ad2c441375c75f12c7"),
 "consumedAlternateSourceReview":("/Users/m1/builds/hanlin-linux-g4-cli-alternate-qualification-ff770f81/closed/g4-node-helper-gap-and-alternate-cli-qualification.json","a6364edd6132adb6bdbdc39d68626c85baa0cb744962ff4d083d549249d8d0a9")
}
out={"scope":"Existing retained metadata only. No current source, binary or dependency payload is rehashed; no original audit is repeated.","records":{}}
for label,(name,want) in paths.items():
 p=pathlib.Path(name)
 if p.is_symlink() or not p.is_file() or p.stat().st_size>1000000:raise ValueError("bounded saved metadata")
 raw=p.read_bytes();digest=hashlib.sha256(raw).hexdigest()
 if digest!=want:raise ValueError("saved metadata identity "+label)
 o=json.loads(raw);rec={"path":name,"bytes":len(raw),"sha256":digest,"keys":list(o)}
 if label=="sourceManifest":
  rec["metadata"]={k:v for k,v in o.items() if k!="files"};rec["fileCount"]=len(o["files"])
  rec["selectedRows"]=[x for x in o["files"] if x["stagedPath"] in ("Host/Tests/cli-entry-resolution.test.mjs","Host/Tests/execution-jobs.test.mjs","Host/cli-preload.mjs","Host/package.json","Host/package-lock.json") or x["stagedPath"].startswith("original-poc/")]
 elif label=="installedLockSnapshot":
  rec["lockfileVersion"]=o.get("lockfileVersion");rec["packageCount"]=len(o.get("packages",{}));rec["rootMetadata"]={k:v for k,v in o.items() if k!="packages"}
 elif label=="priorNpmStaging":
  rec["record"]=o
 elif label=="maintainedSourceReconciliation":
  rec["record"]=o
 else:
  rec["disposition"]=o.get("disposition");rec["declaredVersionScope"]=o.get("parentScopeDecision");rec["priorActualEvidence"]=o.get("reusedActualEvidence")
 out["records"][label]=rec
path=review/"observations/03-bound-existing-source-and-dependency-metadata.json"
with path.open("x") as f:json.dump(out,f,sort_keys=True,indent=2);f.write("\n")
os.chmod(path,0o444)
print(json.dumps({"observation":{"path":str(path),"bytes":path.stat().st_size,"sha256":hashlib.sha256(path.read_bytes()).hexdigest()},"records":out["records"]},sort_keys=True))
