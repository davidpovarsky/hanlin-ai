import pathlib,json,subprocess,hashlib,os,time,signal,datetime,fcntl,shutil,sys
root=pathlib.Path(__file__).resolve().parent
spec=json.loads((root/"PREPARATION.json").read_text()); repo=pathlib.Path(spec["sourceRepository"]); plan=spec["managedPlan"]
assert os.getuid()==501 and os.geteuid()==501
assert not (root/"RESULT.json").exists()
for name,row in spec["sourceFiles"].items():
 assert hashlib.sha256((repo/name).read_bytes()).hexdigest()==row["sha256"],name
for path,digest in spec["frozenModules"].items():
 assert hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()==digest,path
lock=(pathlib.Path("/Users/m1/.local/state/mac-storage/locks")/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
fresh=subprocess.run(spec["planCommand"],capture_output=True,text=True,timeout=25,check=True)
assert json.loads(fresh.stdout)==plan
free=shutil.disk_usage(root).free
assert free>=5*1024**3,{"available":free,"minimum":5*1024**3}
derived=pathlib.Path(plan["derived"]); out=derived/"share-ios-proof"; modules=out/"Modules"; cache=out/"ModuleCache"
modules.mkdir(parents=True,exist_ok=True);cache.mkdir(parents=True,exist_ok=True)
assert not list(modules.iterdir())
developer="/Applications/Xcode_27.2.app/Contents/Developer";env=dict(os.environ);env["DEVELOPER_DIR"]=developer
sdk=subprocess.check_output(["/usr/bin/xcrun","--sdk","iphonesimulator","--show-sdk-path"],env=env,text=True,timeout=20).strip()
swift=subprocess.check_output(["/usr/bin/xcrun","--find","swiftc"],env=env,text=True,timeout=20).strip()
version=subprocess.check_output([swift,"--version"],env=env,text=True,timeout=20).strip()
assert "6.4.2" in version and "iPhoneSimulator27.2.sdk" in sdk
frozen=spec["frozenProducts"]
common=[swift,"-swift-version","6","-target","arm64-apple-ios27.0-simulator","-sdk",sdk,"-module-cache-path",str(cache),"-package-name","source","-D","SWIFT_PACKAGE","-D","DEBUG","-enable-testing","-parse-as-library","-I",str(modules),"-I",frozen,"-F",frozen+"/PackageFrameworks"]
storeSources=[str(repo/p) for p in spec["sourceFiles"] if "/HanlinScriptStore/" in p]
assert len(storeSources)==6
vc=next(str(repo/p) for p in spec["sourceFiles"] if p.endswith("/HanlinShareViewController.swift"))
stages=[("emit-original-updated-script-store",common+["-emit-module","-module-name","HanlinScriptStore","-emit-module-path",str(modules/"HanlinScriptStore.swiftmodule")]+storeSources),("typecheck-original-share-controller",common+["-typecheck","-module-name","HanlinShareExtensionUI",vc])]
pins=[]
for directory in (repo,derived):
 pin=directory/".storage-active";assert not pin.exists(),str(pin)
 owner={"owner":"/root/hanlin_release","run":"share-ios-proof-8c41bf36","pid":os.getpid(),"sourceSHA":spec["sourceSHA"],"at":datetime.datetime.now(datetime.timezone.utc).isoformat()}
 pin.write_text(json.dumps(owner,indent=2)+chr(10));pins.append((pin,owner))
admission={"schemaVersion":1,"sourceSHA":spec["sourceSHA"],"sourceFiles":spec["sourceFiles"],"managedPlan":plan,"globalManagerModified":False,"availableBeforeBytes":free,"estimateIncrementalBytes":1024**3,"marginBytes":4*1024**3,"swiftVersion":version,"sdk":sdk,"developerDir":developer,"stages":[{"name":n,"argv":a} for n,a in stages],"runtimeTests":0,"uiAcceptance":False}
(root/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+chr(10))
records=[];allEmpty=True
try:
 for name,argv in stages:
  start=time.monotonic();log=root/(name+".log");timedOut=False
  with log.open("w") as outlog:
   proc=subprocess.Popen(argv,cwd=repo,env=env,stdout=outlog,stderr=subprocess.STDOUT,start_new_session=True)
   (root/"RUNNING.json").write_text(json.dumps({"stage":name,"pid":proc.pid,"pgid":proc.pid,"at":datetime.datetime.now(datetime.timezone.utc).isoformat()})+chr(10))
   try:rc=proc.wait(timeout=150)
   except subprocess.TimeoutExpired:
    timedOut=True
    if proc.poll() is None and os.getpgid(proc.pid)==proc.pid:
     os.killpg(proc.pid,signal.SIGTERM)
     try:proc.wait(timeout=10)
     except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);proc.wait(timeout=10)
    rc=proc.returncode
  ps=subprocess.check_output(["/bin/ps","-axo","pid,ppid,pgid,ruid,args"],text=True,timeout=20).splitlines()
  control=[line for line in ps if line.split() and line.split()[0]==str(os.getpid())];assert control
  remaining=[line for line in ps if len(line.split())>3 and line.split()[2]==str(proc.pid)]
  try:os.killpg(proc.pid,0); groupEmpty=False
  except ProcessLookupError:groupEmpty=True
  allEmpty=allEmpty and not remaining and groupEmpty
  record={"name":name,"exitCode":rc,"seconds":round(time.monotonic()-start,3),"timedOut":timedOut,"ownedProcessGroup":proc.pid,"ownedProcessGroupEmpty":groupEmpty,"psOwnedGroupRemaining":remaining,"psPositiveControl":control,"log":str(log),"logSHA256":hashlib.sha256(log.read_bytes()).hexdigest(),"logBytes":log.stat().st_size}
  records.append(record);print(json.dumps(record),flush=True)
  if rc!=0 or timedOut or not allEmpty:break
finally:
 unchanged=all(hashlib.sha256((repo/p).read_bytes()).hexdigest()==row["sha256"] for p,row in spec["sourceFiles"].items())
 frozenUnchanged=all(hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()==digest for p,digest in spec["frozenModules"].items())
 passed=len(records)==2 and all(x["exitCode"]==0 and not x["timedOut"] for x in records) and allEmpty and unchanged and frozenUnchanged
 outputs={str(p.relative_to(out)):{"bytes":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()} for p in modules.rglob("*") if p.is_file()}
 result={"schemaVersion":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"PASS" if passed else "FAILED","sourceSHA":spec["sourceSHA"],"sourceUnchanged":unchanged,"frozenInputsUnchanged":frozenUnchanged,"stages":records,"ownedGroupsEmpty":allEmpty,"emittedModules":outputs,"nativeRuntimeTests":0,"shareExtensionUIAcceptance":"NOT_RUN","nativeMacOS9Evidence":"docs/share/cancellation-20261206/native-result.json","preparationSHA256":hashlib.sha256((root/"PREPARATION.json").read_bytes()).hexdigest(),"admissionSHA256":hashlib.sha256((root/"ADMISSION.json").read_bytes()).hexdigest(),"availableAfterBytes":shutil.disk_usage(root).free}
 if allEmpty:
  for pin,owner in pins:
   if pin.exists() and json.loads(pin.read_text())==owner:pin.unlink()
  (root/"RUNNING.json").unlink(missing_ok=True)
 else:result["retention"]="Active pins retained because owned process group remains"
 (root/"RESULT.json").write_text(json.dumps(result,indent=2)+chr(10));lock.close()
 print(json.dumps(result),flush=True)
raise SystemExit(0 if passed else 1)
