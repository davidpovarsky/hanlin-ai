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

base=pathlib.Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-shortcuts-apple-ui-driver-0d2878a6-attempt01")
parent=base.parent/"system-shortcuts-routing-1900eb22-attempt01"
env=dict(os.environ,DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",SWIFTC_MAXIMUM_DETERMINISM="1")
os.environ["DEVELOPER_DIR"]=env["DEVELOPER_DIR"]
lab=base/"itorah-source/Examples/ActionsLab"
run=base/"native-driver-build01"
assert not run.exists()
prep=json.loads((base/"PREPARATION.json").read_text())
assert prep["sourceCut"]=="1900eb228f76fa6cb57753db1f5750c2ac55e558"
assert len(prep["sourceHashes"])==535
assert all(sha(base/"hanlin-source"/rel)==h for rel,h in prep["sourceHashes"].items())
qualified=json.loads((parent/"metadata-qualification01/QUALIFIED-CANDIDATE.json").read_text())
parentProducts=parent/"xcode-derived/Build/Products/Debug-iphonesimulator"
assert len(qualified["candidateFiles"])==429
assert all(sha(parentProducts/rel)==h for rel,h in qualified["candidateFiles"].items())
assert sha(lab/"HanlinShareSystemTests/HanlinShareSystemTests.swift")=="0d2878a67c0270b443a80b610315e96b0ce001d3156326562f230c155e096f32"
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
receipt={"owner":"/root/miniapps_share","sourceCut":prep["sourceCut"],"phase":"original selected diagnostic test producer; no shipping app change or UI execution","before":before,"current":current,"growth":growth,"pageoutDeltaDiagnosticOnly":pageoutDelta,"budgets":budgets,"requiredMemoryBytes":requiredMemory,"requiredDiskBytes":requiredDisk,"admitted":admitted,"scopeCollision":scopeCollision,"activeProcesses":active,"jobs":1,"capSeconds":240,"policy":"Measured incremental demand, concurrent growth, OS margin, pressure and actual swap; no fixed foreign job count or CPU-idle gate.","basis":"Owned full original fixture build took190.664s at jobs2 previously; relocated modules invalidate paths, allow up to1.25GiB compiler/driver RSS and4GiB disk. Existing APFS clone reused only exact dependency/cached sources."}
(base/"NATIVE-DRIVER-ADMISSION01.json").write_text(json.dumps(receipt,indent=2))
if not admitted:
 print(json.dumps({"admitted":False,"receipt":str(base/"NATIVE-DRIVER-ADMISSION01.json"),"sourceCut":prep["sourceCut"],"memory":current["reclaimableBytesConservative"],"requiredMemory":requiredMemory,"growth":growth,"pressure":current["pressureLevel"],"freeBytes":current["freeBytes"],"scopeCollision":scopeCollision,"nativeStarted":False}))
 sys.exit(3)
run.mkdir();(run/"runner.py").write_text(pathlib.Path(__file__).read_text())
protocol={"sourceCut":prep["sourceCut"],"driverSHA256":"0d2878a67c0270b443a80b610315e96b0ce001d3156326562f230c155e096f32","obligations":["Compile original diagnostic target with reviewed Apple UI-service inspection only","Preserve immutable parent535 inputs and parent429 app/runner files","Select exact original parent host+appex and actual newly built XCTest runner in a separately qualified nonshipping test product set","No manual host install, foreground launch, data reseed, selector action or test execution in this build"],"notExecuted":["Accepted native104","Accepted nativeOutcome11","Accepted generic Share3","Physical devices","Cold Shortcuts complete roundtrip"],"newTestScope":"Original driver allowlist and explicit running-service inspection; selector and product source unchanged"}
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
groupObservations=[]
signalAttempts=[]
def note_error(error,phase):
 monitorErrors.append({"at":time.time(),"type":type(error).__name__,"message":str(error),"phase":phase})

def group_status(pgid):
 try:
  os.killpg(pgid,0)
  status={"state":"present"}
 except ProcessLookupError:
  status={"state":"absent"}
 except OSError as error:
  status={"state":"unknown","errno":error.errno,"message":str(error)}
 except BaseException as error:
  status={"state":"unknown","type":type(error).__name__,"message":str(error)}
 status.update({"at":time.time(),"pgid":pgid})
 groupObservations.append(status)
 return status

def signal_owned(sig):
 if p is None:return
 observed=group_status(p.pid)
 event={"at":time.time(),"signal":int(sig),"observation":observed,"sent":False}
 if observed["state"]=="present":
  try:os.killpg(p.pid,sig);event["sent"]=True
  except ProcessLookupError:event["race"]="group exited before signal"
  except BaseException as error:
   event["error"]={"type":type(error).__name__,"message":str(error)}
   note_error(error,"owned group signal")
 signalAttempts.append(event)

def stop_owned(cause, expired=False):
 global reason,timed
 with stopLock:
  if reason is None: reason=cause
  timed=timed or expired
  signal_owned(signal.SIGTERM)

def allocated_snapshot():
 # Task-local lstat only. Each scan has an absolute bound and follows no symlinks.
 # Changed files are conservatively charged their WHOLE allocated size (APFS
 # sharing is not subtracted); deleted paths never refund an observed charge.
 scanDeadline=time.monotonic()+15
 values={}
 for root,dirs,files in os.walk(base,followlinks=False):
  if time.monotonic()>scanDeadline:raise TimeoutError("Owned allocated-block scan exceeded15s")
  dirs[:]=[d for d in dirs if not pathlib.Path(root,d).is_symlink()]
  for name in files:
   if time.monotonic()>scanDeadline:raise TimeoutError("Owned allocated-block scan exceeded15s")
   path=pathlib.Path(root,name)
   try:s=path.lstat()
   except FileNotFoundError:continue
   values[str(path.relative_to(base))]=(s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns,s.st_ctime_ns,s.st_blocks*512)
 return values
allocationBaseline=allocated_snapshot()
allocationPeakByPath={}
def observed_growth():
 values=allocated_snapshot()
 for path,v in values.items():
  if allocationBaseline.get(path)!=v:
   allocationPeakByPath[path]=max(allocationPeakByPath.get(path,0),v[-1])
 return {"conservativeChangedAllocatedBytes":sum(allocationPeakByPath.values()),
         "chargedPaths":len(allocationPeakByPath),
         "currentAllocatedBytes":sum(v[-1] for v in values.values()),
         "basis":"Observed changed/new-file whole allocated blocks; no APFS sharing discount or deletion credit; not instantaneous physical allocation."}

def observe_owned():
 while not stopEvent.wait(10):
  try:
   now=memory()
   rows=command(["ps","-g",str(p.pid),"-o","pid=,ppid=,pgid=,rss="],timeout=5)
   now["ownedProcessGroupRSSBytesLowerBound"]=sum(int(v.split()[3]) for v in rows["out"].splitlines() if len(v.split())==4 and int(v.split()[2])==p.pid)*1024
   now["ownedGrowth"]=observed_growth()
   samples.append(now)
   # Enforce observed own growth before any evidence write or parent-exit return.
   if now["ownedGrowth"]["conservativeChangedAllocatedBytes"]>budgets["incrementalDiskBytes"]: stop_owned("observed own allocation growth exceeded4GiB cap")
   elif now["pressureLevel"]>=4: stop_owned("critical memory pressure")
   elif now["swapUsedBytes"]>current["swapUsedBytes"] or now["vm"].get("Swapouts",0)>current["vm"].get("Swapouts",0): stop_owned("observed swap growth during own phase")
   elif now["freeBytes"]<budgets["OSDiskMarginBytes"]: stop_owned("OS disk margin exhausted")
   (run/"RESOURCE-SAMPLES.json").write_text(json.dumps(samples,indent=2))
   if p.poll() is not None: return
  except BaseException as error:
   note_error(error,"resource observer")
   stop_owned("bounded resource observation failed")
   try:(run/"MONITOR-ERRORS.json").write_text(json.dumps(monitorErrors,indent=2))
   except BaseException as writeError:note_error(writeError,"monitor evidence")
   return
observer=threading.Thread(target=observe_owned,name="owned-build-resource-observer",daemon=True)
observerStarted=False
timer=None
timerStarted=False
code=None
producerDeadlineMonotonic=None
cleanup={}
with (run/"build.log").open("w") as log:
 try:
  # CLOCK_MONOTONIC deadline includes Popen and every subsequent operation.
  producerStartedMonotonic=time.monotonic()
  producerDeadlineMonotonic=producerStartedMonotonic+240
  p=subprocess.Popen(args,cwd=lab,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  timer=threading.Timer(max(0,producerDeadlineMonotonic-time.monotonic()),lambda:stop_owned("original240s absolute monotonic time budget",expired=True))
  timer.daemon=True
  timer.start();timerStarted=True
  # Watchdog is already armed before any post-Popen filesystem operation.
  (run/"RUNNING.json").write_text(json.dumps({"owner":"/root/miniapps_share","pid":p.pid,"pgid":p.pid,"args":args,"startedAt":started,"producerStartedMonotonic":producerStartedMonotonic,"deadlineMonotonic":producerDeadlineMonotonic,"capSeconds":240,"sourceCut":prep["sourceCut"],"environmentOverrides":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SWIFTC_MAXIMUM_DETERMINISM":env["SWIFTC_MAXIMUM_DETERMINISM"]}}))
  observer.start();observerStarted=True
  code=p.wait(timeout=max(0,producerDeadlineMonotonic-time.monotonic()))
 except subprocess.TimeoutExpired:
  stop_owned("original240s absolute monotonic time budget",expired=True)
 except BaseException as error:
  note_error(error,"controller")
  stop_owned("controller exception")
 finally:
  # Receipt failures and unknown group state must never bypass bounded cleanup.
  stopEvent.set()
  if timer is not None:
   try:timer.cancel()
   except BaseException as error:note_error(error,"timer cancellation")
  if timerStarted:
   try:timer.join(timeout=2)
   except BaseException as error:note_error(error,"timer drain")
  if p is not None:
   try:
    status=group_status(p.pid)
    if status["state"]=="present":
     stop_owned(reason or "controller cleanup")
     until=time.monotonic()+8
     while time.monotonic()<until:
      status=group_status(p.pid)
      if status["state"]!="present":break
      time.sleep(0.1)
     if status["state"]=="present":signal_owned(signal.SIGKILL)
    if p.poll() is None:
     try:p.wait(timeout=8)
     except subprocess.TimeoutExpired:monitorErrors.append({"at":time.time(),"phase":"cleanup","message":"Owned producer did not reap after bounded cleanup"})
    code=p.returncode
   except BaseException as error:note_error(error,"cleanup")
  if observerStarted:
   try:observer.join(timeout=45)
   except BaseException as error:note_error(error,"observer drain")
  finalGroup=group_status(p.pid) if p is not None else {"state":"not_started"}
  cleanup={"at":time.time(),"pid":p.pid if p else None,"pgid":p.pid if p else None,"exitCode":code,
           "observerDrained":not observer.is_alive(),"timerDrained":timer is None or not timer.is_alive(),
           "monitorErrors":monitorErrors,"ownedGroupState":finalGroup,
           "ownedPGIDAbsent":finalGroup["state"]=="absent","elapsed":time.time()-started,
           "deadlineMonotonic":producerDeadlineMonotonic,"signalAttempts":signalAttempts,
           "groupObservations":groupObservations}
  try:(run/"CLEANUP.json").write_text(json.dumps(cleanup,indent=2))
  except BaseException as error:
   note_error(error,"cleanup evidence")
   print(json.dumps({"cleanupEvidenceWriteFailed":True,"cleanup":cleanup}),flush=True)

lines=(run/"build.log").read_text(errors="replace").splitlines()
oldprep=json.loads((parent/"PREPARATION.json").read_text())
record={"code":code,"timeout":timed,"stopReason":reason,"seconds":time.time()-started,"sourceCut":prep["sourceCut"],
"monitorErrors":monitorErrors,"observerDrained":not observer.is_alive(),
"source535MatchFrozen":all(sha(base/"hanlin-source"/rel)==h for rel,h in prep["sourceHashes"].items()),
"baseline535Unchanged":all(sha(parent/"hanlin-source"/rel)==h for rel,h in oldprep["sourceHashes"].items()),
"baseline429Unchanged":all(sha(parentProducts/rel)==h for rel,h in qualified["candidateFiles"].items()),
"driverSHA256":sha(lab/"HanlinShareSystemTests/HanlinShareSystemTests.swift"),"ownPGIDAbsent":cleanup["ownedPGIDAbsent"],"ownedGroupState":cleanup["ownedGroupState"],"timerDrained":cleanup["timerDrained"],"environmentOverrides":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SWIFTC_MAXIMUM_DETERMINISM":env["SWIFTC_MAXIMUM_DETERMINISM"]},"maxObservedConservativeOwnGrowthBytes":sum(allocationPeakByPath.values()),
"baselineMainMetadataSHA256":sha(parent/"xcode-derived/Build/Products/Debug-iphonesimulator/ActionsLab.app/Metadata.appintents/extract.actionsdata"),
"sourceCompileLines":[line[:500] for line in lines if line.startswith("SwiftCompile ")],
"errors":[line[:1500] for line in lines if "error:" in line][-30:],"tail":lines[-15:],"resourceSamples":len(samples),
"maxObservedOwnedGroupRSSBytesLowerBound":max([s["ownedProcessGroupRSSBytesLowerBound"] for s in samples] or [0])}
(run/"RESULT.json").write_text(json.dumps(record,indent=2));print(json.dumps(record))