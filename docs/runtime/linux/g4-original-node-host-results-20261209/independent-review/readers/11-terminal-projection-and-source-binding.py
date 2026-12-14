import json,pathlib,hashlib,datetime
P=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-node-results-ff770f81/public")
R=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-retained-review-ff770f81")
load=lambda p:json.loads(pathlib.Path(p).read_bytes())
checks=[];out={"scope":"Additive source-backed terminal print-projection disposition; no original operation replay","startedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"terminalProjection":[]}
def check(k,v):checks.append({"check":k,"passed":bool(v)})
for stem in ["g4-npm-install","g4-npm-install-r2","g4-node-lifecycle","g4-node-mcp-ordering","g4-node-typescript"]:
 D=P/"receipts";op=load(D/(stem+"-operation.json"));job=load(D/(stem+"-sentinel-job.json"))["job"]
 source=(D/(stem+"-invocation.py")).read_text()
 omitted=("environment","actualDesktopNode") if stem.startswith("g4-npm-install") else ("environment",)
 literal="if k not in ('environment','actualDesktopNode')" if stem.startswith("g4-npm-install") else "if k not in ('environment',)"
 check(stem+":original source qualifies omitted-field projection",literal in source)
 parsed,end=json.JSONDecoder().raw_decode(job["output"])
 expected={k:v for k,v in op.items() if k not in omitted}
 check(stem+":printed operation projection exact",parsed==expected)
 suffix=job["output"][end:]
 if stem=="g4-npm-install":
  check(stem+":preserved failure traceback",suffix.lstrip().startswith("Traceback (most recent call last):") and ("RuntimeError: "+op["error"]) in suffix)
 else:check(stem+":no trailing diagnostic",not suffix.strip())
 out["terminalProjection"].append({"stem":stem,"omittedFields":list(omitted),"projectionEqual":parsed==expected,"trailingBytes":len(suffix.encode()),"trailingSHA256":hashlib.sha256(suffix.encode()).hexdigest(),"trailingFailureTrace":stem=="g4-npm-install","sourceSHA256":hashlib.sha256(source.encode()).hexdigest(),"jobOutputSHA256":hashlib.sha256(job["output"].encode()).hexdigest()})
old=load(R/"observations/09-mechanical-and-functional-binding.json")
check("exact five preliminary mismatches were projection assumptions only",{x["check"] for x in old["failedChecks"]}=={stem+":terminal output equals saved operation" for stem in ["g4-npm-install","g4-npm-install-r2","g4-node-lifecycle","g4-node-mcp-ordering","g4-node-typescript"]})
m=load(P/"receipts/source-manifest.json")
check("source162 count/unique staged paths",m["fileCount"]==len(m["files"])==162 and len({x["stagedPath"] for x in m["files"]})==162)
check("source full-tree identity",m["hostRevision"]=="7b71827eaf285d8550cf5459d013105256fe314c" and m["hostTree"]=="68c3114d851d281ce67c57e16cb84a2c8d9f69fc" and m["computedHostTree"]==m["hostTree"])
q=load(P/"source-qualification/closed/g4-host-source-qualification.json")
for row in q["inputParity"]:
 candidates=[f for f in m["files"] if f["sourcePath"]=="AI_HLY/Downstream/RuntimeCore/Node/Host/"+row["path"]]
 check("source qualification to staged identity "+row["path"],len(candidates)==1 and candidates[0]["sha256"]==row["sha256"] and candidates[0]["bytes"]==row["bytes"])
selected={"package.json":"selected-0-before.stdout","package-lock.json":"selected-1-before.stdout","Tests/execution-jobs.test.mjs":"selected-2-before.stdout","Tests/mcp-cancellation-ordering.test.mjs":"selected-3-before.stdout","Tests/typescript-jobs.test.mjs":"selected-4-before.stdout"}
for name,filename in selected.items():
 b=(P/"latest-source-reconciliation/commands"/filename).read_bytes()
 row=next(f for f in m["files"] if f["sourcePath"]=="AI_HLY/Downstream/RuntimeCore/Node/Host/"+name)
 check("selected original Git blob "+name,hashlib.sha1(("blob "+str(len(b))+"\0").encode()+b).hexdigest()==row["gitID"])
helpers=[f for f in m["files"] if "/Scripts/Runtime/linux-poc/" in "/"+f["sourcePath"]]
out["helperRecords"]=helpers
check("four original helper identities staged",len(helpers)==4 and any(f["sha256"]=="69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4" for f in helpers) and any(f["sha256"]=="aa218760f02ca270c516123f373e2ec737c13bc6c00895db7574593c274b0578" for f in helpers))
out["checks"]=checks;out["failedChecks"]=[x for x in checks if not x["passed"]]
out["status"]="SOURCE_BACKED_PROJECTION_RECONCILED" if not out["failedChecks"] else "REVIEW_FINDINGS_REQUIRE_DISPOSITION"
out["finishedUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
dest=R/"observations/11-terminal-projection-and-source-binding.json"
with dest.open("x") as f:json.dump(out,f,indent=2,sort_keys=True);f.write("\n")
print(json.dumps({"status":out["status"],"count":len(checks),"failedChecks":out["failedChecks"],"terminalProjection":out["terminalProjection"],"path":str(dest),"sha256":hashlib.sha256(dest.read_bytes()).hexdigest()}))
