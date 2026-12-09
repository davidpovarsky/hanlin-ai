import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
P=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/finite-openui-root-integration01");D=P/"audits02remaining";D.mkdir(exist_ok=False);(D/"RUN.py").write_bytes(pathlib.Path(__file__).read_bytes())
sha=lambda b:hashlib.sha256(b).hexdigest();now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(n,d):
 b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();f=D/n;assert not f.exists();f.write_bytes(b);return sha(b)
def git(*args):
 r=subprocess.run(["git","-C",str(W),*args],capture_output=True,timeout=15);assert r.returncode==0,r.stderr.decode();return r.stdout
old=json.loads((P/"audits01/PRE.json").read_bytes());head=git("rev-parse","HEAD").decode().strip();assert head==old["head"]=="57d53ea69dc5ba43ea943c6e9b7006c504e76dbe"
assert git("diff","--name-only").decode().splitlines()==["docs/miniapp-sdk/source-inventory.json"]
assert sha((W/"Scripts/ProductSplit/extension_inventory.py").read_bytes())=="020031dea84ec3e5b5f09e399807b9fc1ea594c5bc0b7053b1fcade17cf4e3b0"
assert {p:sha((W/p).read_bytes()) for p in old["inputHashes"]}==old["inputHashes"]
assert sha((P/"audits01/source-inventory-write.json").read_bytes())=="fd9db1584dd905bd7e6f9404b13d7ca5b8572ba546769faba864adffa7737f63"
for p,h in [("Scripts/Audit/audit-miniapp-sdk.mjs","8c52aa054a2993e0ae93685cc2031eb769c63ca217ee1c709da2a1b499a1b404"),("Scripts/Audit/audit_miniapp_reachability.py","fab81b0899d2fe13cf5130c8ed26130ebca4621d02aa6d83c6b69877098f2892")]:assert sha((W/p).read_bytes())==h
for key in ["compilerAlias","reportedCompiler"]:
 x=old[key];assert sha(pathlib.Path(x["path"]).read_bytes())==x["sha256"]
free=shutil.disk_usage(W).free;mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
commands=old["commands"][1:];assert len(commands)==3
write("PRE.json",{"atUTC":now(),"head":head,"freeBytes":free,"memAvailableBytes":mem,"originalPreSHA256":sha((P/"audits01/PRE.json").read_bytes()),"dependencyMaterializationSHA256":sha((P/"AUDIT-DEPENDENCY-MATERIALIZATION.json").read_bytes()),"commands":commands,"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"successfulSourceWriteNotReplayed":True,"same104InputsExact":True,"sameResourceCommit":"msg-95bff772b2bf4a63aa414b88f1072c37"})
records=[]
for name,argv in commands:
 start=now();t=time.monotonic();signals=[];timed=False
 with (D/(name+".stdout")).open("xb") as out,(D/(name+".stderr")).open("xb") as err:
  child=subprocess.Popen(argv,cwd=W,stdout=out,stderr=err,start_new_session=True,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"});pgid=os.getpgid(child.pid)
  try:rc=child.wait(timeout=60)
  except subprocess.TimeoutExpired:
   timed=True;signals.append("TERM");os.killpg(pgid,signal.SIGTERM)
   try:rc=child.wait(timeout=5)
   except subprocess.TimeoutExpired:signals.append("KILL");os.killpg(pgid,signal.SIGKILL);rc=child.wait(timeout=2)
 closure={}
 for kind,ident in [("pid",child.pid),("pgid",pgid)]:
  try:
   if kind=="pid":os.kill(ident,0)
   else:os.killpg(ident,0)
   closure[kind]="PRESENT"
  except ProcessLookupError:closure[kind]="ESRCH"
 out=(D/(name+".stdout")).read_bytes();err=(D/(name+".stderr")).read_bytes();rec={"argv":argv,"cwd":str(W),"startedUTC":start,"endedUTC":now(),"elapsedSeconds":time.monotonic()-t,"pid":child.pid,"pgid":pgid,"knownClosure":closure,"returncode":rc,"timedOut":timed,"signals":signals,"stdoutSHA256":sha(out),"stderrSHA256":sha(err),"stdout":out.decode(),"stderr":err.decode()}
 h=write(name+".json",rec);records.append({"name":name,"resultSHA256":h,"returncode":rc,"knownClosure":closure})
 print(json.dumps({"name":name,"returncode":rc,"elapsedSeconds":rec["elapsedSeconds"],"resultSHA256":h,"stdout":rec["stdout"]}),flush=True)
 if rc or timed or closure!={"pid":"ESRCH","pgid":"ESRCH"}:write("FAILED.json",{"atUTC":now(),"records":records});raise SystemExit(1)
assert git("rev-parse","HEAD").decode().strip()==head and {p:sha((W/p).read_bytes()) for p in old["inputHashes"]}==old["inputHashes"]
changed=git("diff","--name-only").decode().splitlines();assert set(changed)<=set(old["beforeOutputs"])
after={p:sha((W/p).read_bytes()) for p in old["beforeOutputs"]}
summary={"atUTC":now(),"head":head,"beforeOutputs":old["beforeOutputs"],"afterOutputs":after,"changedOutputs":changed,"currentContinuationCommands":3,"originalFourCommandsCompletedAcrossRecords":True,"successfulSourceWriteSHA256":"fd9db1584dd905bd7e6f9404b13d7ca5b8572ba546769faba864adffa7737f63","initialReachabilityFailurePreserved":"c7c73570487ad8ab9b86cfe66ce537ed0c4b08d712c92ddf8929fbee51d09669","records":records,"success":True,"all104ProductInputsUnchanged":True,"testsReplayed":False,"nativeAcceptance":"NOT_INFERRED","OpenUIIncluded":False}
h=write("SUMMARY.json",summary);print(json.dumps({"summarySHA256":h,"changedOutputs":changed,"success":True}),flush=True)
