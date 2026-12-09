import pathlib,json,hashlib,subprocess,stat,datetime,resource,sys
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");D=H/"legacy-wait-cancellation-root-integration01/reachability01";E=H/"peer-root-docs-wait-reach-integration01";W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
sha=lambda b:hashlib.sha256(b).hexdigest()
expected=json.loads(sys.argv[1]);raws={}
for r in expected:
 b=(D/r["name"]).read_bytes();assert len(b)==r["bytes"] and sha(b)==r["sha256"],r["name"];raws[r["name"]]=b
summary=json.loads(raws["SUMMARY.json"]);pre=json.loads(raws["PRE.json"]);provider=json.loads(raws["PROVIDER-JOB.json"])["structuredContent"]["job"];closure=json.loads(raws["ROOT-PHYSICAL-CLOSURE.json"])
assert sha(raws["RUN.py"])=="9ab94c9d0d4b0df28454b22458260dacab106b07eb1d57cd8361854e307c6d39"
assert summary["success"] and summary["originalCommands"]==2 and summary["testsReplayed"] is False and summary["nativeAcceptance"]=="NOT_INFERRED"
assert pre["head"]==summary["head"]=="7c2454c971953e31fa08090cbcec19e534f13123"
assert pre["minimumFreeBytes"]==5368709120 and pre["minimumMemAvailableBytes"]==1073741824
assert pre["freeBytes"]>=pre["minimumFreeBytes"] and pre["memAvailableBytes"]>=pre["minimumMemAvailableBytes"]
assert [pre[k] for k in ["childSeconds","termDrainSeconds","killWaitSeconds"]]==[60,5,2]
assert provider["id"]=="job_4d3348f7ec2f" and provider["status"]=="succeeded" and provider["exit_code"]==0 and not provider["output_truncated"] and provider["error"] is None
lines=[json.loads(x) for x in provider["output"].splitlines()]
assert len(lines)==3 and lines[-1]["summarySHA256"]==sha(raws["SUMMARY.json"])
records=[];pairs=set()
for i,(name,argv) in enumerate(pre["commands"]):
 rec=json.loads(raws[name+".json"]);srec=summary["records"][i]
 assert srec["name"]==name and srec["resultSHA256"]==sha(raws[name+".json"])
 assert rec["argv"]==argv and rec["cwd"]==str(W)
 assert rec["returncode"]==0 and not rec["timedOut"] and rec["signals"]==[] and rec["elapsedSeconds"]<60
 assert rec["knownClosure"]=={"pid":"ESRCH","pgid":"ESRCH"}
 for stream in ["stdout","stderr"]:
  raw=raws[name+"."+stream]
  assert sha(raw)==rec[stream+"SHA256"] and raw.decode()==rec[stream]
 assert raws[name+".stderr"]==b""
 assert lines[i]["name"]==name and lines[i]["returncode"]==0 and lines[i]["resultSHA256"]==srec["resultSHA256"]
 pairs|={("pid",rec["pid"]),("pgid",rec["pgid"])}
 records.append({"name":name,"bytes":len(raws[name+".json"]),"sha256":srec["resultSHA256"],"pid":rec["pid"],"pgid":rec["pgid"],"startedUTC":rec["startedUTC"],"endedUTC":rec["endedUTC"],"elapsedSeconds":rec["elapsedSeconds"],"naturalReturnCode":0,"timeout":False,"signals":[],"stdoutSHA256":rec["stdoutSHA256"],"stderrSHA256":rec["stderrSHA256"]})
assert len(closure["observations"])==2 and closure["providerNaturalExit"]==0
for obs in closure["observations"]:
 assert {(r["kind"],r["id"]) for r in obs["rows"]}==pairs
 assert len(obs["rows"])==4 and all(r["state"]=="ESRCH" for r in obs["rows"])
assert datetime.datetime.fromisoformat(closure["observations"][1]["utc"])>datetime.datetime.fromisoformat(closure["observations"][0]["utc"])
oldpre=json.loads((H/"media-taskworkspace-root-integration01/PREMERGE.json").read_bytes())
assert pre["inputHashes"]==oldpre["all104AuditSourceHashes"] and len(pre["inputHashes"])==104
sourceRows=[]
for p,h in pre["inputHashes"].items():
 b=(W/p).read_bytes();assert sha(b)==h,p
 sourceRows.append({"path":p,"bytes":len(b),"sha256":h,"physicalExact":True})
def git(*args):
 r=subprocess.run(["git","--no-optional-locks","-C",str(W),*args],capture_output=True,timeout=20);assert r.returncode==0,r.stderr.decode();return r.stdout
assert git("rev-parse","HEAD").decode().strip()==summary["head"]
changed=git("diff","--name-only").decode().splitlines();assert changed==summary["changedOutputs"]==["docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"]
assert git("diff","--cached","--name-only")==b""
before={};after={};outputRows=[]
for p,h in summary["afterOutputs"].items():
 b=(W/p).read_bytes();assert sha(b)==h;after[p]=b
 old=git("show",summary["head"]+":"+p);assert sha(old)==summary["beforeOutputs"][p];before[p]=old
 outputRows.append({"path":p,"beforeSHA256":sha(old),"afterSHA256":h,"bytes":len(b),"changed":old!=b})
assert len(outputRows)==4
jp="docs/miniapp-sdk/extension-reachability.json";mp="docs/miniapp-sdk/extension-reachability.md"
oldjson=json.loads(before[jp]);newjson=json.loads(after[jp]);assert oldjson["sourceCommit"]=="be486ad2968add681ac046271069589c5d3cc447" and newjson["sourceCommit"]==summary["head"]
oldjson["sourceCommit"]=newjson["sourceCommit"];assert oldjson==newjson
assert len(newjson["matrix"])==100
assert after[mp].count(summary["head"].encode())==1
assert after[mp].replace(summary["head"].encode(),b"be486ad2968add681ac046271069589c5d3cc447")==before[mp]
for p in ["docs/miniapp-sdk/source-inventory.json","docs/miniapp-sdk/MANIFEST_REFERENCE.md"]:assert before[p]==after[p]
assert git("diff","--",*changed)==raws["OUTPUTS.patch"]
producer=(W/"Scripts/Audit/audit_miniapp_reachability.py").read_bytes();assert sha(producer)=="fab81b0899d2fe13cf5130c8ed26130ebca4621d02aa6d83c6b69877098f2892"
for x in ["compilerAlias","reportedCompiler"]:assert sha(pathlib.Path(pre[x]["path"]).read_bytes())==pre[x]["sha256"]
copied=[];(E/"ReachabilityActual").mkdir(exist_ok=False)
for r in expected:
 name=r["name"];p=E/"ReachabilityActual"/name
 with p.open("xb") as f:f.write(raws[name])
 copied.append({"path":str(p.relative_to(E)),"origin":str(D/name),"bytes":len(raws[name]),"sha256":sha(raws[name])})
for label,cohort in [("Before",before),("After",after)]:
 for p in changed:
  target=E/"Outputs"/label/pathlib.Path(p).name;target.parent.mkdir(parents=True,exist_ok=True)
  with target.open("xb") as f:f.write(cohort[p])
  copied.append({"path":str(target.relative_to(E)),"origin":summary["head"]+":"+p if label=="Before" else str(W/p),"bytes":len(cohort[p]),"sha256":sha(cohort[p])})
result={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"head":summary["head"],"actualSummarySHA256":sha(raws["SUMMARY.json"]),"actualProviderSHA256":sha(raws["PROVIDER-JOB.json"]),"providerJob":provider["id"],"providerStatus":"succeeded","providerNaturalExit":0,"providerOuterTimeoutSeconds":provider["timeout_s"],"providerElapsedSeconds":provider["duration_s"],"preflight":{"atUTC":pre["atUTC"],"freeBytes":pre["freeBytes"],"memAvailableBytes":pre["memAvailableBytes"],"minimumFreeBytes":5368709120,"minimumMemAvailableBytes":1073741824},"originalControls":{"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2},"records":records,"separateRootClosure":{"sha256":sha(raws["ROOT-PHYSICAL-CLOSURE.json"]),"observations":closure["observations"],"scope":closure["scope"],"distinctFromOriginalSinglePostWaitCheck":True},"all104ExactToOriginalAndPhysical":True,"inputRows":sourceRows,"producerSHA256":sha(producer),"compilerAlias":pre["compilerAlias"],"reportedCompiler":pre["reportedCompiler"],"compilerWasNotInvokedByThisPair":True,"outputs":outputRows,"wholeJSONEqualityAfterOnlySourceCommitNormalization":True,"wholeMarkdownEqualityAfterOnlyOneBaseCommitReplacement":True,"matrixCount":100,"allOtherFieldsAndQualificationsUnchanged":True,"inventoryTwoDocumentsByteExact":True,"onlyTwoExpectedPhysicalOutputsDirty":True,"indexEmpty":True,"outputPatchSHA256":sha(raws["OUTPUTS.patch"]),"copies":copied,"limits":"Review execution is metadata/hash/Git-read only. Actual original reachability pair was Root-owned; inventory commands and source/native tests were not replayed. Wait10methods/19cases and MediaReplay16methods remain NOT_RUN. Known leader/group observations do not establish arbitrary descendants or global idle.","resources":{"selfMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"childMaxRSSBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}}
b=(json.dumps(result,ensure_ascii=False,indent=2)+"\n").encode()
with (E/"REACHABILITY-ACTUAL-CHECKS.json").open("xb") as f:f.write(b)
with (E/"REACHABILITY-ACTUAL-READ.py").open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
print(json.dumps({"path":str(E/"REACHABILITY-ACTUAL-CHECKS.json"),"bytes":len(b),"sha256":sha(b),"originalCommands":2,"inputCount":len(sourceRows),"cells":100,"changedJSONLeaves":1,"changedMarkdownLines":1,"copies":len(copied),"resources":result["resources"]}))
