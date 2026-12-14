import pathlib,json,hashlib,subprocess,datetime
repo=pathlib.Path("/Users/m1/builds/hanlin-linux-ci-controls-ff770f81")
commit="5773ba9be29a93161c055f54b399319abdff7986";prefix="docs/runtime/linux/remaining53-local-source-20261209"
root=pathlib.Path("/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81")
assert not root.exists()
def git(*args):return subprocess.check_output(["git",*args],cwd=str(repo),timeout=20)
rows=[]
for item in git("ls-tree","-r","-z",commit,"--",prefix).split(b"\0"):
    if not item:continue
    meta,path=item.split(b"\t",1);mode,kind,oid=meta.decode().split()
    assert mode=="100644" and kind=="blob"
    b=git("cat-file","blob",oid);assert len(b)<512*1024
    t=b.decode();assert "\x00" not in t
    rows.append({"path":path.decode()[len(prefix)+1:],"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"gitBlobID":oid,"text":t})
assert len(rows)==61 and sum(x["bytes"] for x in rows)==803525
F={x["path"]:x for x in rows}
assert F["manifest.json"]["sha256"]=="31549db321b763bb7438ca85ba5f7d150fb0592a5ddd9ea9e8b65e040d3aee9c"
assert F["batch-plan.json"]["sha256"]=="9223ff51fbf60bd3121f24fb5a420ef708413e19da4d678d746f6e8b8f3e6553"
m=json.loads(F["manifest.json"]["text"])
assert len(m["files"])==60 and set(x["path"] for x in m["files"])==set(F)-{"manifest.json"}
for row in m["files"]:assert row["bytes"]==F[row["path"]]["bytes"] and row["sha256"]==F[row["path"]]["sha256"]
out={"schema":1,"commit":commit,"prefix":prefix,"readAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"files":rows,"allManifestPayloadsMatch":True}
(root/"observations").mkdir(parents=True)
p=root/"observations/01-frozen-source-map.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
with p.open("xb") as f:f.write(b)
plan=json.loads(F["batch-plan.json"]["text"])
display={"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"fileCount":61,"sourceBytes":803525,"allManifestPayloadsMatch":True,"topLevel":[{k:x[k] for k in ("path","bytes","sha256")} for x in rows if "/" not in x["path"]],"plan":plan}
print(json.dumps(display,sort_keys=True))
