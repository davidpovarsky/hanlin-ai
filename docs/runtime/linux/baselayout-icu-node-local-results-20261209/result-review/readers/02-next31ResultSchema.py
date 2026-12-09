import pathlib,json,hashlib
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81")
snap=json.loads((root/"observations/01-frozen-payload-map.json").read_text())
files={r["path"]:r for r in snap["files"]}
def j(path):return json.loads(files[path]["text"])
manifest=j("manifest.json");rows=manifest["files"]
assert len(rows)==manifest["fileCount"]==191
assert set(x["path"] for x in rows)==set(files)-{"manifest.json"}
for row in rows:
    actual=files[row["path"]]
    assert row["bytes"]==actual["bytes"] and row["sha256"]==actual["sha256"]
assert sum(x["bytes"] for x in rows)==manifest["totalBytes"]==518676
closure=j("closure.json");refs=j("canonical-input-references.json");ledger=j("ledger-delta.json");copy=j("copy-map.json")
def shape(x,depth=1):
    if isinstance(x,dict):return {k:shape(v,depth-1) if depth>0 else type(v).__name__ for k,v in x.items()}
    if isinstance(x,list):return {"count":len(x),"first":shape(x[0],depth-1) if x and depth>0 else None}
    if isinstance(x,(bool,int,float)) or x is None:return x
    return "str"
profile={}
for name in ("alpine-baselayout","icu","nodejs"):
    profile[name]={"summaryShape":shape(j(name+"/capture/summary.json"),2),"manifestShape":shape(j(name+"/capture/manifest.json"),2),"marker":j(name+"/capture/one-campaign-marker.json"),"dispatchStart":j(name+"/dispatch/dispatch-start.json"),"dispatchResult":j(name+"/dispatch/dispatch-result.json"),"rootCloseout":j(name+"/dispatch/root-closeout.json"),"sentinelShape":shape(j(name+"/dispatch/sentinel-job.json"),2)}
first="alpine-baselayout/capture/requests/01-crontab/"
out={"manifestMatchedAll191Payloads":True,"closure":closure,"canonicalReferenceShape":shape(refs,3),"canonicalReferences":refs,"ledgerShape":shape(ledger,2),"ledgerNonRows":{k:v for k,v in ledger.items() if k!="rows"},"copyMapShape":shape(copy,2),"firstRequest":{"request":j(first+"request.json"),"response":j(first+"response-receipt.json"),"authenticated":j(first+"authenticated-source.json"),"apiKeys":list(j(first+"response.body"))},"profiles":profile}
p=root/"observations/02-record-schema-and-manifest-parity.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
with p.open("xb") as f:f.write(b)
display={"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"manifestMatchedAll191Payloads":True,"closure":closure,"canonicalReferenceShape":out["canonicalReferenceShape"],"ledgerShape":out["ledgerShape"],"ledgerNonRows":out["ledgerNonRows"],"copyMapShape":out["copyMapShape"],"firstRequest":out["firstRequest"],"profiles":profile}
print(json.dumps(display,sort_keys=True))
