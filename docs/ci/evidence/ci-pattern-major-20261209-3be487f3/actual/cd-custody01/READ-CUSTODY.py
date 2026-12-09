import pathlib,json,hashlib,stat,os,time,datetime,subprocess,resource,traceback,re,base64
resource.setrlimit(resource.RLIMIT_AS,(128*1024*1024,128*1024*1024))
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/ci-pattern-major-validation01")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-ci-pattern-major-3be487f3")
G=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git/worktrees/hanlin-ci-pattern-major-3be487f3")
D=E/"candidate-cd01";O=E/"cd-custody01";O.mkdir(exist_ok=False)
(O/"READ-CUSTODY.py").write_bytes(pathlib.Path(__file__).read_bytes())
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(name,obj):
 p=O/name;assert not p.exists()
 b=(json.dumps(obj,ensure_ascii=False,indent=2)+"\n").encode();p.write_bytes(b)
 return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def exact(path,wanted):
 p=pathlib.Path(path);s=p.lstat();assert stat.S_ISREG(s.st_mode)
 b=p.read_bytes();q=p.lstat()
 assert (s.st_dev,s.st_ino,s.st_mode,s.st_size,s.st_uid,s.st_nlink,s.st_mtime_ns,s.st_ctime_ns)==(q.st_dev,q.st_ino,q.st_mode,q.st_size,q.st_uid,q.st_nlink,q.st_mtime_ns,q.st_ctime_ns)
 assert sha(b)==wanted,(str(p),sha(b),wanted)
 return b,{"path":str(p),"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"nlink":s.st_nlink,"device":s.st_dev,"inode":s.st_ino,"allocatedBytes":s.st_blocks*512}
record={"schema":"CI_PATTERN_MAJOR_CD_POSTRUN_CUSTODY_1","atUTC":now(),"status":"INCOMPLETE","scope":"Authenticated original C48 and D22 child PID/PGID observations plus exact six source and six metadata inputs; no global process or native acceptance.","knownScopeClosed":False,"inputCustodyVerified":False,"signalsSentByThisObservation":[]}
out={}
try:
 pb,prow=exact(E/"cd-admission01/PROVIDER-TERMINAL.json","177c4eae20bba485df437087e3dbaf5103757f5183539d8b17f939e2347899a5")
 provider=json.loads(pb)["structuredContent"]["job"]
 assert provider["id"]=="job_e2d5cd60f840" and provider["status"]=="succeeded" and provider["exit_code"]==0 and not provider["output_truncated"] and provider["timeout_s"]==180
 record["provider"]=prow;record["providerNaturalExit"]=0;record["providerDurationSeconds"]=provider["duration_s"]
 vb,vrow=exact(E/"driver-source01/INPUTS.json","d1c8e2c01194296038572b3e24819ccb4c76cec125c6c40469275184da0558b1");v=json.loads(vb)
 sb,srow=exact(E/"cd-binding01/SELECTION-CD.json","47c2f8263da97b3e08039102fec9f43bbe979f71562e176fec268009ead1b2a3");selection=json.loads(sb)
 preB,preRow=exact(D/"PRE.json","a3701e065c86341dd226b0edf043e9195ed19a7eca6a0ef12204243066b54f8e");pre=json.loads(preB)
 runB,runRow=exact(D/"RUN.py","f0889f355b2d74205e1413253a605767158af6f2e7ee29e295fab98a6d1abfe9")
 summaryB,summaryRow=exact(D/"SUMMARY.json","74076523fb2ebb9abd1381bae5e3ac6aa22643e9cabe1a767daf2a1f331bcad1");summary=json.loads(summaryB)
 assert summary["success"] and pre["resourceCommit"]=="msg-a1fc1027f2cd436bac4d466277e26b15"
 assert summary["selectedMethods"]==70 and summary["phase"]==selection["phase"]=="candidate-cd01"
 records=[];ledgerRows=[];phaseRows=[preRow,runRow,summaryRow]
 expected=[("affected-validation-planner-c48","77f71b514396d7b3dce7d963deddb88797bd4d361f4621ce9f0538ae8c75e348"),("affected-validation-infrastructure22","a31be0a6799f57c93fc1dfe2ed6aef459e10984f555ec375c0eb5d496d9f84df")]
 for i,(name,h) in enumerate(expected):
  rb,rr=exact(D/(name+".json"),h);r=json.loads(rb);phaseRows.append(rr)
  assert r["argv"]==selection["commands"][i]["argv"] and name==selection["commands"][i]["name"]
  assert r["returncode"]==0 and not r["timedOut"] and r["signals"]==[] and r["cwd"]==str(W)
  assert type(r["pid"]) is int and r["pid"]>1 and type(r["pgid"]) is int and r["pgid"]>1
  assert summary["records"][i]["resultSHA256"]==h and summary["records"][i]["returncode"]==0
  for stream in ("stdout","stderr"):
   raw,rawRow=exact(D/(name+"."+stream),r[stream+"SHA256"]);phaseRows.append(rawRow)
   assert raw.decode()==r[stream]
  matches=list(re.finditer(r"^(\w+) \(([^)]+)\) \.\.\. (ok|FAIL|ERROR|skipped(?: .*)?)$",r["stderr"],re.MULTILINE))
  planned=r["argv"][5:];actual=[m.group(2) for m in matches]
  expectedCount=[48,22][i]
  assert len(planned)==expectedCount and actual==planned and len(set(actual))==expectedCount,(name,len(matches))
  assert all(m.group(3)=="ok" and m.group(1)==m.group(2).rsplit(".",1)[1] for m in matches)
  ran=re.findall(r"^Ran (\d+) tests in ([\d.]+)s$",r["stderr"],re.MULTILINE);assert len(ran)==1 and int(ran[0][0])==expectedCount
  assert r["stderr"].endswith("\n\nOK\n") and r["stdout"]==""
  for index,m in enumerate(matches):
   ledgerRows.append({"command":name,"order":index+1,"method":m.group(2),"outcome":"PASS","rawLine":m.group(0),"resultSHA256":h,"stderrSHA256":r["stderrSHA256"]})
  records.append({"name":name,"result":rr,"pid":r["pid"],"pgid":r["pgid"],"returncode":r["returncode"],"elapsedSeconds":r["elapsedSeconds"],"unittestSeconds":float(ran[0][1]),"timedOut":False,"signals":[]})
 assert len(ledgerRows)==len(set(x["method"] for x in ledgerRows))==70
 plannedAll=v["candidateAllMethods"];assert len(plannedAll)==130
 abBytes,abRow=exact(E/"ab-custody01/CASE-LEDGER.json","ab385418f8b1671ebb6a1b3565a620c06ec6e67a1dd678fc93d6fec49a70c231");abLedger=json.loads(abBytes)
 rootBytes,rootRow=exact(E.parent/"ci-pattern-major-root-ab-review01.json","ca9643f1e174778c8f017307e274538325a7c88d00e478f38d9dee9524b3477c");rootAB=json.loads(rootBytes)
 assert rootAB["verdict"]=="ACCEPT_ACTUAL_AB_60_DISTINCT_PASS_ONLY" and abLedger["pass"]==60 and abLedger["testSHA256"]==v["testSHA256"]
 currentNames=[r["method"] for r in ledgerRows];priorNames=[r["method"] for r in abLedger["rows"]]
 assert not set(currentNames)&set(priorNames) and set(currentNames+priorNames)==set(plannedAll) and len(currentNames+priorNames)==130
 assert currentNames==abLedger["remainingNotRun"]
 remaining=[m for m in plannedAll if m not in set(currentNames+priorNames)];assert remaining==[]
 newMethods=[m for m in currentNames if ".test_routing_" in m];assert len(newMethods)==5
 ledger={"schema":"CI_PATTERN_MAJOR_CD_ACTUAL_METHOD_LEDGER_1","atUTC":now(),"base":v["base"],"phase":"candidate-cd01","sourceSHA256":v["files"][-1]["phase"]["candidate01"]["sha256"],"testSHA256":v["testSHA256"],"selection":srow,"provider":prow,"summary":summaryRow,"commands":records,"planned":70,"pass":70,"fail":0,"error":0,"skipped":0,"rows":ledgerRows,"remainingNotRun":remaining,"remainingCount":0,"acceptedABLedger":abRow,"acceptedABRoot":rootRow,"disjointUnionPass":130,"newFiveMethodsPass":newMethods,"reportingBoundary":"Two disjoint original unittest commands C48 and D22 passed. With the separately accepted AB60, all130 distinct methods have current PASS outcomes across four cohorts/two invocations. This is not a single full130-method run, standalone planner success, measured cache-cause proof, or native acceptance.","operationalBaseline":abLedger["operationalBaseline"]}
 out["ledger"]=write("CASE-LEDGER.json",ledger)
 record["authenticatedResultIdentityBinding"]=True;record["results"]=records
 samples=[]
 for sample in range(2):
  rows=[]
  for r in records:
   row={"name":r["name"],"pid":r["pid"],"pgid":r["pgid"]}
   for kind,ident in (("pid",r["pid"]),("pgid",r["pgid"])):
    try:
     (os.kill if kind=="pid" else os.killpg)(ident,0);row[kind+"Observation"]="PRESENT"
    except ProcessLookupError:row[kind+"Observation"]="ESRCH"
    except PermissionError:row[kind+"Observation"]="EPERM"
   rows.append(row)
  samples.append({"atUTC":now(),"rows":rows})
  if sample==0:time.sleep(0.2)
 record["physicalObservations"]=samples
 record["knownScopeClosed"]=all(r["pidObservation"]==r["pgidObservation"]=="ESRCH" for s in samples for r in s["rows"])
 assert record["knownScopeClosed"]
 files=[]
 for row in v["files"]:
  want=row["phase"]["candidate01"];b,actual=exact(W/row["path"],want["sha256"])
  assert actual["bytes"]==want["bytes"] and actual["mode"]==row["physicalMode"] and actual["uid"]==row["physicalUID"] and actual["nlink"]==row["physicalNlink"]
  actual["relativePath"]=row["path"];files.append(actual)
 metadata=[]
 for row in v["protected"]:
  b,actual=exact(row["path"],row["sha256"])
  assert all(actual[k]==row[k] for k in ("bytes","mode","uid","nlink"));metadata.append(actual)
 tools=[]
 for row in v["tools"]:
  p=pathlib.Path(row["requestedPath"]);assert str(p.resolve())==row["resolvedPath"]
  b,actual=exact(p.resolve(),row["sha256"])
  assert all(actual[k]==row[k] for k in ("bytes","mode","uid","nlink"));actual["requestedPath"]=str(p);tools.append(actual)
 env={k:x for k,x in os.environ.items() if not k.startswith("GIT_")}
 env.update(GIT_OPTIONAL_LOCKS="0",GIT_CONFIG_NOSYSTEM="1",GIT_CONFIG_GLOBAL="/dev/null",GIT_NO_REPLACE_OBJECTS="1",GIT_NO_LAZY_FETCH="1")
 gitbase=["/usr/bin/git","--no-optional-locks","-c","core.preloadIndex=false","-c","index.threads=1","-c","core.packedGitWindowSize=1m","-c","core.packedGitLimit=8m","-C",str(W)]
 gitrows=[]
 for args in (["rev-parse","HEAD"],["status","--porcelain=v1","-z"]):
  p=subprocess.run(gitbase+args,env=env,capture_output=True,timeout=15)
  assert p.returncode==0,p.stderr.decode()
  gitrows.append({"argv":gitbase+args,"returncode":p.returncode,"stdoutBase64":base64.b64encode(p.stdout).decode(),"stdoutSHA256":sha(p.stdout),"stderrSHA256":sha(p.stderr)})
  if args[0]=="rev-parse":assert p.stdout.decode().strip()==v["base"]==pre["head"]
  else:assert p.stdout==b" M Scripts/CI/Tests/test_affected_validation.py\0 M Scripts/CI/plan_affected_validation.py\0"
 tmp=list((D/"tmp").iterdir());assert not tmp
 assert not (D/"FAILED.json").exists()
 phaseAgain=[]
 for row in phaseRows:
  b,again=exact(row["path"],row["sha256"]);assert all(again[k]==row[k] for k in ("bytes","mode","uid","nlink","device","inode"))
  phaseAgain.append(again)
 protectedAgain=[]
 for row in v["protected"]:
  b,actual=exact(row["path"],row["sha256"]);assert all(actual[k]==row[k] for k in ("bytes","mode","uid","nlink"));protectedAgain.append(actual)
 allocations={str(base):sum(p.lstat().st_blocks*512 for p in [base,*base.rglob("*")]) for base in (E,W,G)}
 assert sum(allocations.values())<64*1024*1024
 record.update(status="CD_KNOWN_SCOPE_CLOSED_AND_INPUT_CUSTODY_VERIFIED",inputCustodyVerified=True,inputs=files,protectedMetadata=metadata,protectedAfterGit=protectedAgain,tools=tools,gitReads=gitrows,inputVector=vrow,selection=srow,pre=preRow,summary=summaryRow,phaseRows=phaseAgain,temporaryRootEmpty=True,failedRecordAbsent=True,allocatedByRootBytes=allocations,allocatedTotalBytes=sum(allocations.values()),reservationBytes=64*1024*1024,reservationRAMBytes=256*1024*1024,scopeClaims={"all6Inputs":True,"all6ProtectedRows":True,"twoTools":True,"twoKnownPIDsAndTwoKnownPGIDsAbsentTwice":True,"arbitraryDescendantsOrGlobalIdle":False,"nativeAcceptance":False,"standalonePlannerSuccess":False,"full130ModuleSuccess":False})
except BaseException as e:
 record["error"]={"type":type(e).__name__,"message":str(e),"traceback":traceback.format_exc()}
finally:
 record["endedUTC"]=now();out["custody"]=write("POSTRUN-CUSTODY.json",record)
print(json.dumps({"outputs":out,"status":record["status"],"knownScopeClosed":record["knownScopeClosed"],"inputCustodyVerified":record["inputCustodyVerified"],"physicalObservations":record.get("physicalObservations"),"allocation":record.get("allocatedTotalBytes"),"error":record.get("error")}))
raise SystemExit(0 if record["status"]=="CD_KNOWN_SCOPE_CLOSED_AND_INPUT_CUSTODY_VERIFIED" else 1)
