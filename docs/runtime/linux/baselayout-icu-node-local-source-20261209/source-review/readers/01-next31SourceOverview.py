import json,hashlib,pathlib,subprocess,datetime
review=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
review.mkdir(exist_ok=False);(review/"observations").mkdir();(review/"readers").mkdir()
repo="/Users/m1/builds/hanlin-linux-ci-controls-ff770f81"
commit="d30e9ee98b56263bf6fdc29b8bd4020cae36b6d6"
prefix="docs/runtime/linux/baselayout-icu-node-local-source-20261209"
expectedManifest="a623dda4ca2e37e554f13e8a5bb5a3a4fa3cee6335b06fb875aa72782ab9055c"
def git(args,limit):
    r=subprocess.run(["git",*args],cwd=repo,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=False)
    assert r.returncode==0 and len(r.stdout)<=limit and not r.stderr,{"args":args,"returncode":r.returncode,"stderr":r.stderr.decode("utf8","replace")}
    return r.stdout
mb=git(["show",commit+":"+prefix+"/manifest.json"],65536)
assert hashlib.sha256(mb).hexdigest()==expectedManifest
m=json.loads(mb)
expected={x["path"]:x for x in m["files"]};expected["manifest.json"]={"path":"manifest.json","bytes":len(mb),"sha256":expectedManifest}
tree={}
for line in git(["ls-tree","-rz","--full-tree",commit,"--",prefix],65536).split(b"\0"):
    if not line:continue
    header,path=line.split(b"\t",1);mode,kind,oid=header.decode().split()
    p=path.decode();assert p.startswith(prefix+"/")
    rel=p[len(prefix)+1:];assert mode=="100644" and kind=="blob" and rel in expected and rel not in tree
    tree[rel]=oid
assert set(tree)==set(expected) and len(tree)==32
baselineCommit="8d0ae363524dfd3f16233b7bad224a4143b963a6"
baselinePath="docs/runtime/linux/musl-local-inputs-unit6-20261208/collect_support.py"
ordered=sorted(tree)
inputData="".join(tree[p]+"\n" for p in ordered)+baselineCommit+":"+baselinePath+"\n"
r=subprocess.run(["git","cat-file","--batch"],cwd=repo,input=inputData.encode(),stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20,check=False)
assert r.returncode==0 and not r.stderr and len(r.stdout)<1048576
pos=0;records={}
for name in ordered+["BASELINE"]:
    eol=r.stdout.index(b"\n",pos);oid,kind,size=r.stdout[pos:eol].decode().split();size=int(size)
    start=eol+1;b=r.stdout[start:start+size];pos=start+size;assert r.stdout[pos:pos+1]==b"\n";pos+=1
    assert kind=="blob" and size==len(b) and size<=131072
    sha=hashlib.sha256(b).hexdigest();assert hashlib.sha1(b"blob "+str(size).encode()+b"\0"+b).hexdigest()==oid
    if name=="BASELINE":
        assert sha=="6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb"
    else:assert oid==tree[name] and sha==expected[name]["sha256"] and size==expected[name]["bytes"],name
    row={"bytes":size,"sha256":sha,"gitBlobID":oid}
    if name.endswith(".json"):row["record"]=json.loads(b)
    else:row["text"]=b.decode("utf8")
    records[name]=row
assert pos==len(r.stdout)
out={"schema":1,"observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":"Fixed immutable source text only; Python AST parsing is not yet performed, no original module import, collector, request, helper, preflight, test or native operation.","commit":commit,"prefix":prefix,"sourceFileCount":32,"sourceBytes":sum(records[k]["bytes"] for k in ordered),"manifestSHA256":expectedManifest,"baseline":{"commit":baselineCommit,"path":baselinePath,"sha256":records["BASELINE"]["sha256"]},"records":records}
q=review/"observations/01-frozen-source-payload-map.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode();q.write_bytes(b)
selected={k:v for k,v in records.items() if "/" not in k or k.endswith("reuse-analysis.json") or k.endswith("collector-delta.patch")}
print(json.dumps({"observation":{"path":str(q),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"sourceFileCount":32,"sourceBytes":out["sourceBytes"],"records":{k:{"bytes":v["bytes"],"sha256":v["sha256"],"keys":list(v["record"]) if "record" in v else None} for k,v in records.items()},"selected":selected},sort_keys=True))
