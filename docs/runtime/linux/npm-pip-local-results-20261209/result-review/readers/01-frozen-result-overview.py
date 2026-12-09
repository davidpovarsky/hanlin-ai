import json, hashlib, pathlib, subprocess, datetime
root=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81")
root.mkdir(exist_ok=False)
(root/"observations").mkdir()
(root/"readers").mkdir()
repo="/Users/m1/builds/hanlin-linux-ci-controls-ff770f81"
commit="872973f39cd81e480f87a6a770c5476479fd3a4f"
prefix="docs/runtime/linux/npm-pip-local-results-20261209"
expected={"manifest.json":(7746,"4a98a19b3260a526a2bc936f396469092bbb12c3690b6695c1198ce3e3e41769"),"closure.json":(8630,"55798c50c223cdf805b4221a58816e408c1f8706c9807113d9332fb5b539d638"),"ledger-delta.json":(6661,"8dd33e54dd835e175d3e978d501b989288b47f0c0a1c485b7dc70962ed50874c")}
out={"schema":1,"startedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"commit":commit,"prefix":prefix,"records":{},"commands":[],"scope":"Read fixed immutable retained text blobs only; no collector, API, process, job, archive or test execution."}
for name in ["manifest.json","closure.json","ledger-delta.json","README.md"]:
    cmd=["git","show",commit+":"+prefix+"/"+name]
    r=subprocess.run(cmd,cwd=repo,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=False)
    assert len(r.stdout)<=131072 and len(r.stderr)<=4096
    row={"command":cmd,"exit":r.returncode,"bytes":len(r.stdout),"sha256":hashlib.sha256(r.stdout).hexdigest(),"stderr":r.stderr.decode("utf-8","replace")}
    out["commands"].append(row)
    assert r.returncode==0,row
    if name in expected: assert (row["bytes"],row["sha256"])==expected[name],name
    out["records"][name]={"bytes":row["bytes"],"sha256":row["sha256"],"record":json.loads(r.stdout) if name.endswith(".json") else r.stdout.decode()}
out["finishedUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
p=root/"observations/01-frozen-result-overview.json"
b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
p.write_bytes(b)
print(json.dumps({"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"records":out["records"]},sort_keys=True))
