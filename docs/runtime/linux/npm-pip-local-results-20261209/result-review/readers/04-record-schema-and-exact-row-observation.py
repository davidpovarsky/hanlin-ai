import json,pathlib,hashlib
root=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81")
r=json.loads((root/"observations/02-frozen-payload-record-map.json").read_text())["records"]
c=json.loads((root/"observations/03-canonical-and-ledger-reference-records.json").read_text())["records"]
def role(name):return next(x["record"] for x in c.values() if name in x["roles"])
out={"request":{},"specifications":{},"originalLedger":{}}
for p in ["npm","py3-pip"]:
    summary=r[p+"/capture/summary.json"]["record"]
    d=p+"/capture/"+summary["inputs"][0]["requestDirectory"]
    out["request"][p]={k:r[d+"/"+k]["record"] for k in ["request.json","authenticated-source.json","response-receipt.json"]}
    api=r[d+"/response.body"]["record"];out["request"][p]["apiWithoutContent"]={k:v for k,v in api.items() if k!="content"}
    spec=next(x["record"] for x in c.values() if x["reference"]["path"].endswith("/"+p+"/specification.json"));out["specifications"][p]=spec
original=role("originalSourceLedger")
out["originalLedger"]["counts"]=original["counts"]
out["originalLedger"]["firstGroupKeys"]=list(original["originGroups"][0])
out["originalLedger"]["matchingGroups"]=[x for x in original["originGroups"] if "npm" in [x.get("originPackage"),x.get("origin")] or "py3-pip" in [x.get("originPackage"),x.get("origin")]]
out["sourceReviewDisposition"]=role("sourceReview")["disposition"]
q=root/"observations/04-record-schema-and-exact-row-observation.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode();q.write_bytes(b)
print(json.dumps({"observation":{"path":str(q),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"data":out},sort_keys=True))
