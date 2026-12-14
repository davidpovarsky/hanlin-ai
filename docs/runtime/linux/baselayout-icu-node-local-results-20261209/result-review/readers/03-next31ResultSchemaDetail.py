import pathlib,json,hashlib
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81")
data=json.loads((root/"observations/01-frozen-payload-map.json").read_text())
f={x["path"]:x for x in data["files"]}
def j(p):return json.loads(f[p]["text"])
out={"canonical":j("canonical-input-references.json"),"copyFirst":j("copy-map.json")["copies"][:3],"copyLast":j("copy-map.json")["copies"][-3:],"ledgerFirst":j("ledger-delta.json")["rows"][0],"readerHistory":j("analysis/schema-reading-observation.json"),"retentionMethod":j("analysis/retention-method.json"),"README":f["README.md"]["text"]}
for name in ("alpine-baselayout","icu","nodejs"):
    s=j(name+"/capture/summary.json")
    out[name]={"captureNonRequestRows":[x for x in j(name+"/capture/manifest.json")["files"] if not x["path"].startswith("requests/")],"summaryFirstInput":s["inputs"][0],"stdoutRows":[json.loads(line) for line in f[name+"/dispatch/collector.stdout"]["text"].splitlines()][:2],"jobOutput":j(name+"/dispatch/sentinel-job.json")["job"]["output"]}
print(json.dumps(out,sort_keys=True))
