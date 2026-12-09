import pathlib,json,hashlib,stat,os,time,datetime,subprocess,resource,traceback,re,base64
resource.setrlimit(resource.RLIMIT_AS,(128*1024*1024,128*1024*1024))
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/ci-pattern-major-validation01")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-ci-pattern-major-3be487f3")
G=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git/worktrees/hanlin-ci-pattern-major-3be487f3")
D=E/"candidate-ab01";O=E/"ab-custody01";O.mkdir(exist_ok=False)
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
record={"schema":"CI_PATTERN_MAJOR_AB_POSTRUN_CUSTODY_1","atUTC":now(),"status":"INCOMPLETE","scope":"Authenticated original A30 and B30 child PID/PGID observations plus exact six source and six metadata inputs; no global process or native acceptance.","knownScopeClosed":False,"inputCustodyVerified":False,"signalsSentByThisObservation":[]}
out={}
try:
 pb,prow=exact(E/"ab-admission01/PROVIDER-TERMINAL.json","4d717dd8a7f02b9182d8921370a094697f996c195f307242ad8710f0496f4078")
 provider=json.loads(pb)["structuredContent"]["job"]
 assert provider["id"]=="job_6d22df3b3ca4" and provider["status"]=="succeeded" and provider["exit_code"]==0 and not provider["output_truncated"] and provider["timeout_s"]==180
 record["provider"]=prow;record["providerNaturalExit"]=0;record["providerDurationSeconds"]=provider["duration_s"]
 vb,vrow=exact(E/"driver-source01/INPUTS.json","d1c8e2c01194296038572b3e24819ccb4c76cec125c6c40469275184da0558b1");v=json.loads(vb)
 sb,srow=exact(E/"driver-source01/SELECTION-AB.UNBOUND.json","cec4f7c12f478a6da730954684d32f206b9f936648043e0af11f3c867c3924c3");selection=json.loads(sb)
 preB,preRow=exact(D/"PRE.json","0dbfd19f0b02204bb1fcb210cc9ade2af7a85d9b044d473a9f59d0ff74dc6f5e");pre=json.loads(preB)
 runB,runRow=exact(D/"RUN.py","5fabb378183a94050ce871eab4a723ba72b2db8df6142272730ee0538db60bd8")
 summaryB,summaryRow=exact(D/"SUMMARY.json","364f838549580db9928892d021ace8b4cd327fb13cacac7d180eee1873bfd78d");summary=json.loads(summaryB)
 assert summary["success"] and pre["resourceCommit"]=="msg-bcb5f2f7d8914a0696e79b33c909a448"
 assert summary["selectedMethods"]==60 and summary["phase"]==selection["phase"]=="candidate-ab01"
 records=[];ledgerRows=[];phaseRows=[preRow,runRow,summaryRow]
 expected=[("affected-validation-planner-a30","f4834fe0019c6dab2a1b78ce0531880690c90e7af160d0c73a3a57992cf20d0b"),("affected-validation-planner-b30","7ca663d7ebe2283501f6bcf4c9aea8d91ff3242299ca0053615165ebd5c5cf6f")]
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
  assert len(planned)==30 and actual==planned and len(set(actual))==30,(name,len(matches))
  assert all(m.group(3)=="ok" and m.group(1)==m.group(2).rsplit(".",1)[1] for m in matches)
  ran=re.findall(r"^Ran (\d+) tests in ([\d.]+)s$",r["stderr"],re.MULTILINE);assert len(ran)==1 and int(ran[0][0])==30
  assert r["stderr"].endswith("\n\nOK\n") and r["stdout"]==""
  for index,m in enumerate(matches):
   ledgerRows.append({"command":name,"order":index+1,"method":m.group(2),"outcome":"PASS","rawLine":m.group(0),"resultSHA256":h,"stderrSHA256":r["stderrSHA256"]})
  records.append({"name":name,"result":rr,"pid":r["pid"],"pgid":r["pgid"],"returncode":r["returncode"],"elapsedSeconds":r["elapsedSeconds"],"unittestSeconds":float(ran[0][1]),"timedOut":False,"signals":[]})
 assert len(ledgerRows)==len(set(x["method"] for x in ledgerRows))==60
 plannedAll=v["candidateAllMethods"];assert len(plannedAll)==130
 remaining=[m for m in plannedAll if m not in {x["method"] for x in ledgerRows}];assert len(remaining)==70
 ledger={"schema":"CI_PATTERN_MAJOR_AB_ACTUAL_METHOD_LEDGER_1","atUTC":now(),"base":v["base"],"phase":"candidate-ab01","sourceSHA256":v["files"][-1]["phase"]["candidate01"]["sha256"],"testSHA256":v["testSHA256"],"selection":srow,"provider":prow,"summary":summaryRow,"commands":records,"planned":60,"pass":60,"fail":0,"error":0,"skipped":0,"rows":ledgerRows,"remainingNotRun":remaining,"remainingCount":70,"reportingBoundary":"Two disjoint 30-method original unittest commands passed. C48 and D22, including five new methods, have not run. This is not a full130-method run, standalone planner success, measured cache-cause proof, or native acceptance.","operationalBaseline":{"path":selection["previousResult"]["path"],"sha256":selection["previousResult"]["sha256"],"outcome":"TIMEOUT_RETAINED"}}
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
 assert not (E/"candidate-cd01").exists()
 phaseAgain=[]
 for row in phaseRows:
  b,again=exact(row["path"],row["sha256"]);assert all(again[k]==row[k] for k in ("bytes","mode","uid","nlink","device","inode"))
  phaseAgain.append(again)
 protectedAgain=[]
 for row in v["protected"]:
  b,actual=exact(row["path"],row["sha256"]);assert all(actual[k]==row[k] for k in ("bytes","mode","uid","nlink"));protectedAgain.append(actual)
 allocations={str(base):sum(p.lstat().st_blocks*512 for p in [base,*base.rglob("*")]) for base in (E,W,G)}
 assert sum(allocations.values())<64*1024*1024
 record.update(status="AB_KNOWN_SCOPE_CLOSED_AND_INPUT_CUSTODY_VERIFIED",inputCustodyVerified=True,inputs=files,protectedMetadata=metadata,protectedAfterGit=protectedAgain,tools=tools,gitReads=gitrows,inputVector=vrow,selection=srow,pre=preRow,summary=summaryRow,phaseRows=phaseAgain,temporaryRootEmpty=True,cdNamespaceAbsent=True,allocatedByRootBytes=allocations,allocatedTotalBytes=sum(allocations.values()),reservationBytes=64*1024*1024,reservationRAMBytes=256*1024*1024,scopeClaims={"all6Inputs":True,"all6ProtectedRows":True,"twoTools":True,"twoKnownPIDsAndTwoKnownPGIDsAbsentTwice":True,"arbitraryDescendantsOrGlobalIdle":False,"nativeAcceptance":False,"standalonePlannerSuccess":False,"full130ModuleSuccess":False})
except BaseException as e:
 record["error"]={"type":type(e).__name__,"message":str(e),"traceback":traceback.format_exc()}
finally:
 record["endedUTC"]=now();out["custody"]=write("POSTRUN-CUSTODY.json",record)
print(json.dumps({"outputs":out,"status":record["status"],"knownScopeClosed":record["knownScopeClosed"],"inputCustodyVerified":record["inputCustodyVerified"],"physicalObservations":record.get("physicalObservations"),"allocation":record.get("allocatedTotalBytes"),"error":record.get("error")}))
raise SystemExit(0 if record["status"]=="AB_KNOWN_SCOPE_CLOSED_AND_INPUT_CUSTODY_VERIFIED" else 1)
