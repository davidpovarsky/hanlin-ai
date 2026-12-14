import json,pathlib,hashlib,subprocess,datetime
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
S=json.loads((root/"observations/01-frozen-source-payload-map.json").read_text())["records"]
prior=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/03-canonical-and-ledger-reference-records.json")
pb=prior.read_bytes();assert hashlib.sha256(pb).hexdigest()=="7511d1c4dff13e87e8c5342b405c2fae91570aecfb9199d2a5e0a44b361db588"
P=json.loads(pb)["records"];ledgerRow=next(v for v in P.values() if "originalSourceLedger" in v["roles"])
oldLedger=ledgerRow["record"];oldCumulative=next(v["record"] for v in P.values() if "previousFullCustodyBinding" in v["roles"])
priorResults=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/02-frozen-payload-record-map.json")
rb=priorResults.read_bytes();assert hashlib.sha256(rb).hexdigest()=="ba02efce00433b05c0ae079723ed1e71eab77069839ba497608f941fec3cbbd4"
latestLedger=json.loads(rb)["records"]["ledger-delta.json"]
needed={}
for profile in ["alpine-baselayout","icu","nodejs"]:
    for ref in S[profile+"/reference-bindings.json"]["record"]["documents"]:
        if ref["path"]==ledgerRow["reference"]["path"]:
            assert ref==ledgerRow["reference"]
            continue
        needed[ref["gitCommit"]+":"+ref["path"]]=ref
assert len(needed)==12
order=sorted(needed)
r=subprocess.run(["git","cat-file","--batch"],cwd="/Users/m1/builds/hanlin-linux-ci-controls-ff770f81",input="".join(x+"\n" for x in order).encode(),stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20,check=False)
assert r.returncode==0 and not r.stderr and len(r.stdout)<262144
pos=0;refs={}
for key in order:
    eol=r.stdout.index(b"\n",pos);oid,kind,n=r.stdout[pos:eol].decode().split();n=int(n);start=eol+1;b=r.stdout[start:start+n];pos=start+n
    assert r.stdout[pos:pos+1]==b"\n";pos+=1
    ref=needed[key];sha=hashlib.sha256(b).hexdigest()
    assert kind=="blob" and n==len(b)==ref["bytes"] and sha==ref["sha256"] and oid==ref["gitBlobID"]
    assert hashlib.sha1(b"blob "+str(n).encode()+b"\0"+b).hexdigest()==oid
    row={"reference":ref,"bytes":len(b),"sha256":sha,"gitBlobID":oid}
    if ref["path"].endswith(".json"):row["record"]=json.loads(b)
    else:row["text"]=b.decode()
    refs[key]=row
assert pos==len(r.stdout)
baseKeys=[{"origin":g["originPackage"],"filename":v["filename"],"declaredSHA512":v["declaredSHA512"]} for g in oldLedger["originGroups"] for v in g["literalChecksumRows"] if v["custody"]!="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE"]
out={"schema":1,"observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":"Twelve exact retained recipe/API/lexical/request Git text blobs, plus hash-bound reuse of the completed prior literal ledger review. No original collector, network, archive, signature, test or preflight operation.","references":refs,"reusedLedger":{"observationPath":str(prior),"observationSHA256":hashlib.sha256(pb).hexdigest(),"canonicalReference":ledgerRow["reference"],"counts":oldLedger["counts"],"originGroups":[g for g in oldLedger["originGroups"] if g["originPackage"] in ["alpine-baselayout","icu","nodejs"]],"originalReferencedKeys":baseKeys,"priorEightInputCumulativeRecord":oldCumulative},"reusedLatestAcceptedResult":{"observationPath":str(priorResults),"observationSHA256":hashlib.sha256(rb).hexdigest(),"ledgerIdentity":{k:latestLedger[k] for k in ["bytes","sha256","gitBlobID"]},"ledgerRecord":latestLedger["record"]}}
q=root/"observations/03-exact-recipe-and-ledger-reference-binding.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode();q.write_bytes(b)
print(json.dumps({"observation":{"path":str(q),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"referenceCount":len(refs),"referenceIdentities":[v["reference"] for v in refs.values()],"reusedLedgerCounts":oldLedger["counts"],"reusedOriginalReferencedRows":len(baseKeys),"matchedOriginGroups":[g["originPackage"] for g in out["reusedLedger"]["originGroups"]],"latestAcceptedCoverage":latestLedger["record"]["literalChecksumRowAccountingOnly"]},sort_keys=True))
