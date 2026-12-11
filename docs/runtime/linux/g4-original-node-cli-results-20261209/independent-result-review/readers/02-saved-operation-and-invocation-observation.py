import pathlib,json,hashlib,os
root=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-node-cli-ff770f81-r1/receipts")
obs=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-cli-result-review-ff770f81/observations")
prior=json.loads((obs/"01-frozen-receipt-inventory.json").read_bytes())
byname={r["name"]:r for r in prior["inventory"]}
stem="g4-node-cli-alternate-24221"
records={}
for suffix in ("-intent.json","-operation.json","-resource-summary.json","-resources.jsonl","-running.json","-sentinel-job.json",".json","-invocation.py"):
 name=stem+suffix;raw=(root/name).read_bytes()
 if len(raw)!=byname[name]["bytes"] or hashlib.sha256(raw).hexdigest()!=byname[name]["sha256"]:raise ValueError("frozen receipt drift")
 if suffix.endswith(".py"):value=raw.decode()
 elif suffix.endswith(".jsonl"):value=[json.loads(line) for line in raw.splitlines() if line.strip()]
 else:value=json.loads(raw)
 records[name]={"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"record":value}
o={"scope":"Saved receipt/body observation only, no code import or execution.","records":records}
path=obs/"02-saved-operation-and-invocation-observation.json"
with path.open("x") as f:json.dump(o,f,sort_keys=True,indent=2);f.write("\n")
os.chmod(path,0o444)
print(json.dumps({"observation":{"path":str(path),"bytes":path.stat().st_size,"sha256":hashlib.sha256(path.read_bytes()).hexdigest()},"records":records},sort_keys=True))
