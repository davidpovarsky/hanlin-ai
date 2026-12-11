import pathlib,json,hashlib,subprocess,datetime
repo=pathlib.Path("/Users/m1/builds/hanlin-linux-ci-controls-ff770f81")
commit="b8b14d4c57571406a65121ca63f596809ca3d45e"
prefix="docs/runtime/linux/baselayout-icu-node-local-results-20261209"
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81")
assert not root.exists(),"New review destination must be absent"
def git(*args):return subprocess.check_output(["git",*args],cwd=str(repo),timeout=20)
raw=git("ls-tree","-r","-z",commit,"--",prefix)
rows=[]
for item in raw.split(b"\0"):
    if not item:continue
    meta,path=item.split(b"\t",1);mode,kind,oid=meta.decode().split()
    assert kind=="blob" and mode=="100644"
    p=path.decode();assert p.startswith(prefix+"/")
    b=git("cat-file","blob",oid);assert len(b)<=512*1024
    text=b.decode("utf-8");assert "\x00" not in text
    rows.append({"path":p[len(prefix)+1:],"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"gitBlobID":oid,"text":text})
assert len(rows)==192 and sum(x["bytes"] for x in rows)<=3*1024**2
by={x["path"]:x for x in rows}
assert by["manifest.json"]["bytes"]==37920 and by["manifest.json"]["sha256"]=="010a749aae4b0519f9d6e314422a80bdf1cd92fbe4d34ccbeea7a1a2d7be12ea"
assert by["closure.json"]["sha256"]=="c07d11ad03d5b41a4bf4365f6c0702515666955bca68918b43587e8edfd25770"
assert by["ledger-delta.json"]["sha256"]=="4ee7e2d3422be298d5dd266e5d05714fa2237fb7b68db836e2473173893789ec"
manifest=json.loads(by["manifest.json"]["text"])
out={"schema":1,"readAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"commit":commit,"prefix":prefix,"files":rows,"manifestSchemaKeys":list(manifest)}
(root/"observations").mkdir(parents=True)
p=root/"observations/01-frozen-payload-map.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
with p.open("xb") as f:f.write(b)
summary={"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"fileCount":len(rows),"payloadBytes":sum(x["bytes"] for x in rows),"manifestKeys":list(manifest),"manifestNonListFields":{k:v for k,v in manifest.items() if not isinstance(v,(dict,list))},"manifestFirstRows":{k:v[:2] for k,v in manifest.items() if isinstance(v,list)},"topLevelFiles":[{"path":x["path"],"bytes":x["bytes"],"sha256":x["sha256"]} for x in rows if x["path"].count("/")<=1],"allNestedPaths":[x["path"] for x in rows if x["path"].count("/")>1]}
print(json.dumps(summary,sort_keys=True))
