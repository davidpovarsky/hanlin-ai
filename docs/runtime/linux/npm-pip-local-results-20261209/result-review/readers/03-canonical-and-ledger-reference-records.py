import json,hashlib,pathlib,subprocess,datetime
root=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81")
repo="/Users/m1/builds/hanlin-linux-ci-controls-ff770f81"
capt=json.loads((root/"observations/02-frozen-payload-record-map.json").read_text())["records"]
refs=capt["canonical-input-references.json"]["record"]
ledger=capt["ledger-delta.json"]["record"]
needed={}
def add(role,r):
    key=r["gitCommit"]+":"+r["path"]
    if key not in needed: needed[key]={"reference":r,"roles":[]}
    needed[key]["roles"].append(role)
for i,r in enumerate(refs["references"]): add("canonical-payload-"+str(i+1),r["canonical"])
for key in ["rootAuthorization","sourceBatch","sourceReview","previousFullCustodyBinding"]:add(key,refs[key])
for key in ["originalSourceLedger","precedingAdditiveDelta"]:add(key,ledger[key])
for attempt in capt["closure.json"]["record"]["attempts"]:add(attempt["profile"]+"-sourceScope",attempt["sourceScope"])
ordered=sorted(needed)
p=subprocess.run(["git","cat-file","--batch"],cwd=repo,input="".join(k+"\n" for k in ordered).encode(),stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20,check=False)
assert p.returncode==0 and len(p.stdout)<2097152 and not p.stderr
pos=0; records={}
for key in ordered:
    eol=p.stdout.index(b"\n",pos);header=p.stdout[pos:eol].decode().split()
    oid,kind,size=header;size=int(size);start=eol+1;b=p.stdout[start:start+size];pos=start+size
    assert p.stdout[pos:pos+1]==b"\n";pos+=1
    ref=needed[key]["reference"];sha=hashlib.sha256(b).hexdigest()
    assert kind=="blob" and size==len(b)==ref["bytes"] and sha==ref["sha256"] and oid==ref["gitBlobID"],key
    assert hashlib.sha1(b"blob "+str(size).encode()+b"\0"+b).hexdigest()==oid
    row={"reference":ref,"roles":needed[key]["roles"],"bytes":len(b),"sha256":sha,"gitBlobID":oid}
    if ref["path"].endswith(".json"):
        row["record"]=json.loads(b)
    else:row["scope"]="Exact canonical identity only; source/controller not executed, imported or independently audited again."
    records[key]=row
assert pos==len(p.stdout)
out={"schema":1,"observedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":"Read only explicitly referenced immutable text blobs; no source behavior analysis, source download, archive, signatures, tests, live API or collector execution.","recordCount":len(records),"records":records}
q=root/"observations/03-canonical-and-ledger-reference-records.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode();q.write_bytes(b)
summary=[]
for key,row in records.items():
    doc=row.get("record")
    summary.append({"key":key,"roles":row["roles"],"bytes":row["bytes"],"sha256":row["sha256"],"keys":list(doc) if isinstance(doc,dict) else None,"arrayLengths":{k:len(v) for k,v in doc.items() if isinstance(v,list)} if isinstance(doc,dict) else {}})
print(json.dumps({"observation":{"path":str(q),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"summary":summary,"selected":{key:row for key,row in records.items() if any(r in row["roles"] for r in ["previousFullCustodyBinding","npm-sourceScope","py3-pip-sourceScope","rootAuthorization"])}},sort_keys=True))
