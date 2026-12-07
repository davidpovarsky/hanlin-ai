import pathlib,json,hashlib,subprocess,os,time,signal,sys,re,threading

def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()

def command(args,timeout=5):
 r=subprocess.run(args,capture_output=True,text=True,timeout=timeout)
 return {"code":r.returncode,"out":r.stdout,"err":r.stderr}

def memory():
 vm=command(["vm_stat"]);vmtext=vm["out"]
 page=int(re.search(r"page size of (\d+) bytes",vmtext).group(1))
 stats={}
 for name,value in re.findall(r'^"?([^":\n]+)"?:\s+(\d+)\.',vmtext,re.M):stats[name.strip()]=int(value)
 pressure=command(["sysctl","-n","kern.memorystatus_vm_pressure_level"])
 swap=command(["sysctl","vm.swapusage"])
 used=float(re.search(r"used = ([0-9.]+)M",swap["out"]).group(1))*1024**2
 disk=command(["df","-k","/System/Volumes/Data"]);free=int(disk["out"].splitlines()[-1].split()[3])*1024
 reclaim=(stats.get("Pages free",0)+stats.get("Pages speculative",0)+min(stats.get("Pages inactive",0),stats.get("File-backed pages",0)))*page
 return {"at":time.time(),"pageBytes":page,"vm":stats,"pressureLevel":int(pressure["out"].strip()),"swapUsedBytes":used,
 "reclaimableBytesConservative":reclaim,"freeBytes":free,"memoryPressure":command(["memory_pressure","-Q"])["out"]}

base=pathlib.Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-shortcuts-routing-1900eb22-attempt01")
parent=base.parent/"system-share-current-95dfb600-attempt01"
env=dict(os.environ,DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer")
os.environ["DEVELOPER_DIR"]=env["DEVELOPER_DIR"]
lab=base/"itorah-source/Examples/ActionsLab"
run=base/"native-routing-build02"
assert not run.exists()
prep=json.loads((base/"PREPARATION.json").read_text())
assert prep["sourceCut"]=="1900eb228f76fa6cb57753db1f5750c2ac55e558"
assert len(prep["sourceHashes"])==535
assert all(sha(base/"hanlin-source"/rel)==h for rel,h in prep["sourceHashes"].items())
before=memory()
time.sleep(3)
current=memory()
ps=command(["ps","-axo","pid=,ppid=,pgid=,rss=,%cpu=,etime=,command="],timeout=8)
active=[]
for line in ps["out"].splitlines():
 if any(t in line for t in ["/usr/bin/xcodebuild","/usr/bin/swift-frontend","/usr/bin/swiftc","XCTRunner"]) and "sentinelx_uploads" not in line:
  v=line.split(None,6)
  if len(v)==7:
   active.append({"pid":int(v[0]),"ppid":int(v[1]),"pgid":int(v[2]),"rssBytes":int(v[3])*1024,"cpuPercent":float(v[4]),"elapsed":v[5],"command":v[6]})
scopeCollision=[x for x in active if str(base) in x["command"] or str(parent) in x["command"]]
growth={"swapUsedBytes":current["swapUsedBytes"]-before["swapUsedBytes"],"Swapouts":current["vm"].get("Swapouts",0)-before["vm"].get("Swapouts",0)}
pageoutDelta=current["vm"].get("Pageouts",0)-before["vm"].get("Pageouts",0)
budgets={"incrementalRSSBytes":1280*1024**2,"concurrentRSSGrowthBytes":768*1024**2,"OSMemoryMarginBytes":384*1024**2,
"incrementalDiskBytes":4*1024**3,"concurrentDiskGrowthBytes":2*1024**3,"OSDiskMarginBytes":4*1024**3}
requiredMemory=sum(budgets[k] for k in ["incrementalRSSBytes","concurrentRSSGrowthBytes","OSMemoryMarginBytes"])
requiredDisk=sum(budgets[k] for k in ["incrementalDiskBytes","concurrentDiskGrowthBytes","OSDiskMarginBytes"])
admitted=not scopeCollision and ps["code"]==0 and current["pressureLevel"] in [1,2] and max(growth.values())<=0 and current["reclaimableBytesConservative"]>=requiredMemory and current["freeBytes"]>=requiredDisk
receipt={"owner":"/root/miniapps_share","sourceCut":prep["sourceCut"],"phase":"original modular host build + generated metadata","before":before,"current":current,"growth":growth,"pageoutDeltaDiagnosticOnly":pageoutDelta,"budgets":budgets,"requiredMemoryBytes":requiredMemory,"requiredDiskBytes":requiredDisk,"admitted":admitted,"scopeCollision":scopeCollision,"activeProcesses":active,"jobs":1,"capSeconds":240,"policy":"Measured incremental demand, concurrent growth, OS margin, pressure and actual swap; no fixed foreign job count or CPU-idle gate.","basis":"Owned full original fixture build took190.664s at jobs2 previously; relocated modules invalidate paths, allow up to1.25GiB compiler/driver RSS and4GiB disk. Existing APFS clone reused only exact dependency/cached sources."}
(base/"NATIVE-ROUTING-ADMISSION03.json").write_text(json.dumps(receipt,indent=2))
if not admitted:
 print(json.dumps({"admitted":False,"receipt":str(base/"NATIVE-ROUTING-ADMISSION03.json"),"sourceCut":prep["sourceCut"],"memory":current["reclaimableBytesConservative"],"requiredMemory":requiredMemory,"growth":growth,"pressure":current["pressureLevel"],"freeBytes":current["freeBytes"],"scopeCollision":scopeCollision,"nativeStarted":False}))
 sys.exit(3)
run.mkdir();(run/"runner.py").write_text(pathlib.Path(__file__).read_text())
protocol={"sourceCut":prep["sourceCut"],"affectedFiles":prep["changedOriginalFiles"],"obligations":["Original source compile/link in actual containing app and original Share appex","Actual regenerated AppIntents metadata routing restrictions and unchanged original IDs/modes","Following separate cold Shortcuts execution with official UI, exact output and foreground checkpoints"],"notExecuted":["Accepted native104 suites","Accepted nativeOutcome11","Accepted generic Share3","Physical devices","SDK26 compile/runtime"],"previousFailedGate":"95 Prepare1100 actual Shortcuts route, preserved in611044d5","newTestScope":"Build only existing observed UI driver; no runtime claim"}
(run/"VALIDATION-PLAN.json").write_text(json.dumps(protocol,indent=2))
args=["xcodebuild","build-for-testing","-project",str(lab/"iTorahActionsLab.xcodeproj"),"-scheme","HanlinShareSystemLab","-destination","generic/platform=iOS Simulator",
"-derivedDataPath",str(base/"xcode-derived"),"-resultBundlePath",str(run/"Build.xcresult"),"-parallelizeTargets","-jobs","1",
"-only-testing:HanlinShareSystemTests/HanlinShareSystemTests/testOperateObservedSignedShortcutRoute",
"CODE_SIGNING_ALLOWED=YES","CODE_SIGN_IDENTITY=-","CODE_SIGNING_REQUIRED=NO","DEVELOPMENT_TEAM=","ONLY_ACTIVE_ARCH=YES","ARCHS=arm64"]
started=time.time();samples=[];reason=None;timed=False
stopEvent=threading.Event()
monitorErrors=[]
stopLock=threading.Lock()
p=None
def stop_owned(cause, expired=False):
 global reason,timed
 with stopLock:
  if reason is None: reason=cause
  timed=timed or expired
  if p is not None and p.poll() is None:
   try: os.killpg(p.pid,signal.SIGTERM)
   except ProcessLookupError: pass
def observe_owned():
 while not stopEvent.wait(10):
  try:
   now=memory()
   # A targeted group read avoids the whole-host ps traversal.
   rows=command(["ps","-g",str(p.pid),"-o","pid=,ppid=,pgid=,rss="],timeout=5)
   now["ownedProcessGroupRSSBytesLowerBound"]=sum(int(v.split()[3]) for v in rows["out"].splitlines() if len(v.split())==4 and int(v.split()[2])==p.pid)*1024
   samples.append(now);(run/"RESOURCE-SAMPLES.json").write_text(json.dumps(samples,indent=2))
   if p.poll() is not None: return
   if now["pressureLevel"]>=4: stop_owned("critical memory pressure")
   elif now["swapUsedBytes"]>current["swapUsedBytes"] or now["vm"].get("Swapouts",0)>current["vm"].get("Swapouts",0): stop_owned("observed swap growth during own phase")
   elif now["freeBytes"]<budgets["OSDiskMarginBytes"]: stop_owned("OS disk margin exhausted")
  except Exception as error:
   monitorErrors.append({"at":time.time(),"type":type(error).__name__,"message":str(error)})
   (run/"MONITOR-ERRORS.json").write_text(json.dumps(monitorErrors,indent=2))
   stop_owned("bounded resource observation failed")
   return
with (run/"build.log").open("w") as log:
 observer=threading.Thread(target=observe_owned,name="owned-build-resource-observer",daemon=True)
 deadline=threading.Timer(240,lambda:stop_owned("original240s time budget",expired=True))
 deadline.daemon=True
 observerStarted=False
 p=subprocess.Popen(args,cwd=lab,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
 try:
  # Cover every operation after the producer starts, including receipt writes.
  (run/"RUNNING.json").write_text(json.dumps({"owner":"/root/miniapps_share","pid":p.pid,"pgid":p.pid,"args":args,"startedAt":started,"capSeconds":240,"sourceCut":prep["sourceCut"]}))
  observer.start();observerStarted=True;deadline.start()
  # This wait is independent of every diagnostic subprocess.
  code=p.wait(timeout=240)
 except subprocess.TimeoutExpired:
  stop_owned("original240s time budget",expired=True)
 except BaseException as error:
  monitorErrors.append({"at":time.time(),"type":type(error).__name__,"message":str(error),"phase":"controller"})
  stop_owned("controller exception")
 finally:
  deadline.cancel();stopEvent.set()
  if p.poll() is None:
   stop_owned(reason or "controller cleanup")
   try:p.wait(timeout=8)
   except subprocess.TimeoutExpired:
    if p.poll() is None:
     try:os.killpg(p.pid,signal.SIGKILL)
     except ProcessLookupError:pass
    p.wait(timeout=8)
  code=p.returncode
  if observerStarted:observer.join(timeout=30)
  cleanup={"at":time.time(),"pid":p.pid,"pgid":p.pid,"exitCode":code,"observerDrained":not observer.is_alive(),"monitorErrors":monitorErrors,"producerStoppedAtOrBefore":time.time(),"elapsed":time.time()-started}
  (run/"CLEANUP.json").write_text(json.dumps(cleanup,indent=2))
lines=(run/"build.log").read_text(errors="replace").splitlines()
oldprep=json.loads((parent/"PREPARATION.json").read_text())
record={"code":code,"timeout":timed,"stopReason":reason,"seconds":time.time()-started,"sourceCut":prep["sourceCut"],
"monitorErrors":monitorErrors,"observerDrained":not observer.is_alive(),
"source535MatchFrozen":all(sha(base/"hanlin-source"/rel)==h for rel,h in prep["sourceHashes"].items()),
"baseline535Unchanged":all(sha(parent/"hanlin-source"/rel)==h for rel,h in oldprep["sourceHashes"].items()),
"baselineMainMetadataSHA256":sha(parent/"xcode-derived/Build/Products/Debug-iphonesimulator/ActionsLab.app/Metadata.appintents/extract.actionsdata"),
"sourceCompileLines":[line[:500] for line in lines if line.startswith("SwiftCompile ")],
"errors":[line[:1500] for line in lines if "error:" in line][-30:],"tail":lines[-15:],"resourceSamples":len(samples),
"maxObservedOwnedGroupRSSBytesLowerBound":max([s["ownedProcessGroupRSSBytesLowerBound"] for s in samples] or [0])}
(run/"RESULT.json").write_text(json.dumps(record,indent=2));print(json.dumps(record))
