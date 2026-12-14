import pathlib,json
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81")
f={x["path"]:x for x in json.loads((root/"observations/01-frozen-payload-map.json").read_text())["files"]}
out={}
for n in ("alpine-baselayout","icu","nodejs"):
    rows=[json.loads(s) for s in f[n+"/dispatch/collector.stdout"]["text"].splitlines()]
    out[n]={"rowCount":len(rows),"lastRow":rows[-1]}
copies=json.loads(f["copy-map.json"]["text"])["copies"]
out["nonProfileCopyRows"]=[x for x in copies if not x["path"].startswith(("alpine-baselayout/","icu/","nodejs/"))]
print(json.dumps(out,sort_keys=True))
