import json,hashlib,pathlib,subprocess,datetime
root=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81")
repo="/Users/m1/builds/hanlin-linux-ci-controls-ff770f81"
commit="872973f39cd81e480f87a6a770c5476479fd3a4f"
prefix="docs/runtime/linux/npm-pip-local-results-20261209"
overview=json.loads((root/"observations/01-frozen-result-overview.json").read_text())
manifest=overview["records"]["manifest.json"]["record"]
expected={x["path"]:x for x in manifest["files"]}
expected["manifest.json"]={"path":"manifest.json","bytes":7746,"sha256":"4a98a19b3260a526a2bc936f396469092bbb12c3690b6695c1198ce3e3e41769"}
r=subprocess.run(["git","ls-tree","-rz","--full-tree",commit,"--",prefix],cwd=repo,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=False)
assert r.returncode==0 and len(r.stdout)<65536 and not r.stderr
tree={}
for row in r.stdout.split(b"\0"):
    if not row: continue
    header,path=row.split(b"\t",1);mode,kind,oid=header.decode().split()
    relative=path.decode()[len(prefix)+1:]
    assert mode=="100644" and kind=="blob" and relative in expected and relative not in tree
    tree[relative]=oid
assert set(tree)==set(expected) and len(tree)==43
order=sorted(tree)
request="".join(tree[p]+"\n" for p in order).encode()
r=subprocess.run(["git","cat-file","--batch"],cwd=repo,input=request,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=False)
assert r.returncode==0 and len(r.stdout)<2097152 and not r.stderr
pos=0;records={};parity=[]
for name in order:
    eol=r.stdout.index(b"\n",pos);header=r.stdout[pos:eol].decode().split()
    oid,kind,size=header;size=int(size)
    assert oid==tree[name] and kind=="blob" and 0<=size<=131072
    start=eol+1;b=r.stdout[start:start+size];pos=start+size
    assert r.stdout[pos:pos+1]==b"\n";pos+=1
    sha=hashlib.sha256(b).hexdigest();git=hashlib.sha1(b"blob "+str(size).encode()+b"\0"+b).hexdigest()
    assert len(b)==size==expected[name]["bytes"] and sha==expected[name]["sha256"] and git==oid,name
    row={"bytes":size,"sha256":sha,"gitBlobID":oid}
    parity.append({"path":name,**row})
    if name.endswith(".json"): row["record"]=json.loads(b)
    elif name.endswith(".stdout") or name.endswith(".stderr") or name=="README.md": row["text"]=b.decode()
    elif name.endswith("response.body"): row["record"]=json.loads(b)
    elif name.endswith("decoded-source.txt"): row["sha512"]=hashlib.sha512(b).hexdigest()
    else: row["interpretation"]="Hash/identity only; no source behavior or retained authoring script execution."
    records[name]=row
assert pos==len(r.stdout)
out={"schema":1,"observedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"commit":commit,"prefix":prefix,"fileCount":len(parity),"totalBytes":sum(x["bytes"] for x in parity),"manifestPayloadCount":manifest["fileCount"],"manifestPayloadBytes":manifest["totalBytes"],"gitBlobParity":True,"records":records,"parity":parity,"scope":"Fixed retained text blobs and exact manifest/Git identity only; no archive, original collector/source behavior, live request, process or test operation."}
p=root/"observations/02-frozen-payload-record-map.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
p.write_bytes(b)
selected={k:records[k] for k in records if k in ["canonical-input-references.json","copy-map.json","analysis/schema-reading-observation.json","analysis/root-terminal-handoff.json","analysis/retention-method.json"] or k.endswith("capture/summary.json") or k.endswith("capture/manifest.json") or "/dispatch/" in k}
print(json.dumps({"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"fileCount":len(parity),"totalBytes":out["totalBytes"],"selected":selected},sort_keys=True))
