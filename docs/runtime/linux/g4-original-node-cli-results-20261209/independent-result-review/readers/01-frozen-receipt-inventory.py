import pathlib,json,hashlib,os,stat
root=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-node-cli-ff770f81-r1/receipts")
review=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-cli-result-review-ff770f81")
if review.exists():raise RuntimeError("new review root must not exist")
entries=sorted(root.iterdir(),key=lambda p:p.name)
if len(entries)!=12:raise ValueError("expected exactly twelve frozen receipt files")
records=[];total=0
for path in entries:
 s=path.lstat()
 if not stat.S_ISREG(s.st_mode) or s.st_size>2000000:raise ValueError("regular bounded receipt")
 raw=path.read_bytes();total+=len(raw)
 if total>6000000:raise ValueError("aggregate text bound")
 o=None
 if path.suffix==".json":o=json.loads(raw)
 elif path.suffix==".jsonl":o=[json.loads(x) for x in raw.splitlines() if x.strip()]
 records.append({"name":path.name,"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"keys":list(o) if isinstance(o,dict) else None,"rowCount":len(o) if isinstance(o,list) else None,"text":raw.decode() if len(raw)<5000 and o is None else None})
review.mkdir(mode=0o700);obs=review/"observations";obs.mkdir()
result={"scope":"Frozen saved receipt files only; no operation replay or live source/process/job check.","receiptRoot":str(root),"inventory":records,"count":len(records),"totalBytes":total}
p=obs/"01-frozen-receipt-inventory.json"
with p.open("x") as f:json.dump(result,f,sort_keys=True,indent=2);f.write("\n")
os.chmod(p,0o444)
print(json.dumps({"reviewRoot":str(review),"observation":{"path":str(p),"bytes":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()},"inventory":records,"totalBytes":total},sort_keys=True))
