import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
D=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/legacy-wait-cancellation-root-integration01/reachability01");D.mkdir(exist_ok=False)
(D/"RUN.py").write_bytes(pathlib.Path(__file__).read_bytes())
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(n,d):
 b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();p=D/n;assert not p.exists();p.write_bytes(b);return sha(b)
def git(*args):
 r=subprocess.run(["git","-C",str(W),*args],capture_output=True,timeout=15);assert r.returncode==0,r.stderr.decode();return r.stdout
head=git("rev-parse","HEAD").decode().strip();assert head=="7c2454c971953e31fa08090cbcec19e534f13123"
assert git("status","--porcelain=v1","-z")==b""
files=["docs/miniapp-sdk/source-inventory.json","docs/miniapp-sdk/MANIFEST_REFERENCE.md","docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"]
compiler="/mnt/development/projects/evidence/itorah-shortcuts-presentation-3be487f3/tooling/typescript-alias-6.0.2/package/lib/typescript.js"
reported="/mnt/development/projects/evidence/itorah-shortcuts-presentation-3be487f3/tooling/typescript-6.0.3/lib/typescript.js"
assert sha(pathlib.Path(compiler).read_bytes())=="d3f3cd2b04b7f466f4484df921b744223f7bd1f3e353ec9110bdf52695b983d5"
assert sha(pathlib.Path(reported).read_bytes())=="569177652966bd528c319171c7dd22860dbf72bde116cbc4f644f1d02bb12e39"
for p,h in [("Scripts/Audit/audit-miniapp-sdk.mjs","8c52aa054a2993e0ae93685cc2031eb769c63ca217ee1c709da2a1b499a1b404"),("Scripts/Audit/audit_miniapp_reachability.py","fab81b0899d2fe13cf5130c8ed26130ebca4621d02aa6d83c6b69877098f2892")]:assert sha((W/p).read_bytes())==h
before={p:sha((W/p).read_bytes()) for p in files}
sources=json.loads((W/files[0]).read_bytes())["sources"];inputs={x["path"]:sha((W/x["path"]).read_bytes()) for x in sources};assert len(inputs)==104
mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(W).free
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
commands=[("source-inventory-write",["/opt/nodejs/bin/node","Scripts/Audit/audit-miniapp-sdk.mjs","--typescript-module",compiler,"--write"]),("reachability-write",["python3","Scripts/Audit/audit_miniapp_reachability.py"]),("source-inventory-check",["/opt/nodejs/bin/node","Scripts/Audit/audit-miniapp-sdk.mjs","--typescript-module",compiler,"--check"]),("reachability-check",["python3","Scripts/Audit/audit_miniapp_reachability.py","--check"])]
commands=[commands[1],commands[3]]
pre={"atUTC":now(),"head":head,"beforeOutputs":before,"inputHashes":inputs,"freeBytes":free,"memAvailableBytes":mem,"minimumFreeBytes":5*1024**3,"minimumMemAvailableBytes":1024**3,"resourceCommit":"msg-89235bf0bf294d67a14a493cb61ff33d","compilerAlias":{"path":compiler,"sha256":"d3f3cd2b04b7f466f4484df921b744223f7bd1f3e353ec9110bdf52695b983d5","declaredVersion":"6.0.2"},"reportedCompiler":{"path":reported,"sha256":"569177652966bd528c319171c7dd22860dbf72bde116cbc4f644f1d02bb12e39","version":"6.0.3"},"commands":commands,"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"noInstall":True,"noNative":True,"OpenUIIncluded":True}
write("PRE.json",pre)
records=[]
for name,argv in commands:
 started=now();t=time.monotonic();signals=[];timed=False
 with (D/(name+".stdout")).open("xb") as out,(D/(name+".stderr")).open("xb") as err:
  child=subprocess.Popen(argv,cwd=W,stdout=out,stderr=err,start_new_session=True,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"})
  pgid=os.getpgid(child.pid)
  try:rc=child.wait(timeout=60)
  except subprocess.TimeoutExpired:
   timed=True;signals.append("TERM");os.killpg(pgid,signal.SIGTERM)
   try:rc=child.wait(timeout=5)
   except subprocess.TimeoutExpired:
    signals.append("KILL");os.killpg(pgid,signal.SIGKILL);rc=child.wait(timeout=2)
 closure={}
 for kind,ident in [("pid",child.pid),("pgid",pgid)]:
  try:
   if kind=="pid":os.kill(ident,0)
   else:os.killpg(ident,0)
   closure[kind]="PRESENT"
  except ProcessLookupError:closure[kind]="ESRCH"
 stdout=(D/(name+".stdout")).read_bytes();stderr=(D/(name+".stderr")).read_bytes()
 rec={"argv":argv,"cwd":str(W),"startedUTC":started,"endedUTC":now(),"elapsedSeconds":time.monotonic()-t,"pid":child.pid,"pgid":pgid,"knownClosure":closure,"returncode":rc,"timedOut":timed,"signals":signals,"stdoutSHA256":sha(stdout),"stderrSHA256":sha(stderr),"stdout":stdout.decode(),"stderr":stderr.decode()}
 h=write(name+".json",rec);records.append({"name":name,"resultSHA256":h,"returncode":rc,"knownClosure":closure})
 print(json.dumps({"name":name,"returncode":rc,"elapsedSeconds":rec["elapsedSeconds"],"resultSHA256":h,"stdout":rec["stdout"]}),flush=True)
 if rc or timed or closure!={"pid":"ESRCH","pgid":"ESRCH"}:
  write("FAILED.json",{"atUTC":now(),"records":records,"nativeAcceptance":False});raise SystemExit(1)
assert git("rev-parse","HEAD").decode().strip()==head
assert {p:sha((W/p).read_bytes()) for p in inputs}==inputs
changed=git("diff","--name-only").decode().splitlines();assert set(changed)<=set(files[2:])
after={p:sha((W/p).read_bytes()) for p in files}
assert all(after[p]==before[p] for p in files[:2])
summary={"atUTC":now(),"head":head,"beforeOutputs":before,"afterOutputs":after,"changedOutputs":changed,"originalCommands":2,"records":records,"success":True,"all104ProductInputsUnchangedDuringCommands":True,"sourceInventoryReusedUnchanged":True,"testsReplayed":False,"nativeAcceptance":"NOT_INFERRED","OpenUIIncluded":True}
h=write("SUMMARY.json",summary)
print(json.dumps({"summarySHA256":h,"changedOutputs":changed,"success":True}),flush=True)
