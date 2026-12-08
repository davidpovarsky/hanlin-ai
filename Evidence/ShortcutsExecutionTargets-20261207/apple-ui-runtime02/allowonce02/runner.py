import pathlib,subprocess,json,time,os,re,hashlib,signal,plistlib,sys,shutil,contextlib,datetime,threading
base=pathlib.Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-shortcuts-apple-ui-driver-0d2878a6-attempt01")
parent=base.parent/"system-shortcuts-routing-1900eb22-attempt01"
env=dict(os.environ,DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer")
udid="1BD85C21-37D8-42FB-85A8-369C6D01FE63"
a=json.loads(sys.argv[1]);name=a["runName"];assert re.fullmatch(r"shortcuts-apple-ui-allowonce\d\d",name)
sha=lambda p:hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def cmd(args,timeout=15):
 r=subprocess.run(args,env=env,capture_output=True,text=True,timeout=timeout)
 return {"code":r.returncode,"out":r.stdout,"err":r.stderr}
def sample():
 vm=cmd(["vm_stat"])["out"];page=int(re.search(r"page size of (\d+) bytes",vm).group(1))
 values={n.strip():int(v) for n,v in re.findall(r'^"?([^":\n]+)"?:\s+(\d+)\.',vm,re.M)}
 pressure=int(cmd(["sysctl","-n","kern.memorystatus_vm_pressure_level"])["out"].strip())
 swap=cmd(["sysctl","vm.swapusage"])["out"];used=float(re.search(r"used = ([0-9.]+)M",swap).group(1))*1024**2
 free=int(cmd(["df","-k","/System/Volumes/Data"])["out"].splitlines()[-1].split()[3])*1024
 reclaim=(values.get("Pages free",0)+values.get("Pages speculative",0)+min(values.get("Pages inactive",0),values.get("File-backed pages",0)))*page
 return {"at":time.time(),"pressureLevel":pressure,"swapUsedBytes":used,"swapouts":values.get("Swapouts",0),"pageouts":values.get("Pageouts",0),"reclaimableBytesConservative":reclaim,"freeBytes":free}
qualification=json.loads((base/"inspection-products01/QUALIFIED-CANDIDATE.json").read_text())
assert qualification["sourceCut"]=="1900eb228f76fa6cb57753db1f5750c2ac55e558"
native=json.loads((base/"native-driver-build01/RESULT.json").read_text())
assert native["code"]==0 and native["stopReason"] is None and not native["monitorErrors"] and native["observerDrained"] and native["timerDrained"] and native["ownPGIDAbsent"]
assert sha(qualification["parentMetadataObservation"])==qualification["metadataObservationSHA256"]
products=base/"inspection-products01/Debug-iphonesimulator"
assert all(sha(base/"hanlin-source"/p)==h for p,h in qualification["sourceHashes"].items())
assert all(sha(products/p)==h for p,h in qualification["candidateFiles"].items())
test=base/"itorah-source/Examples/ActionsLab/HanlinShareSystemTests/HanlinShareSystemTests.swift"
assert sha(test)=="0d2878a67c0270b443a80b610315e96b0ce001d3156326562f230c155e096f32"
admission=base/"APPLE-UI-ALLOWONCE-ADMISSION02.json"
if not admission.exists():
 assert a.get("coldInstall") is False and a.get("resumeRetainedEditor") is True
 priorResult=base/"shortcuts-apple-ui-selection01/RESULT.json"
 terminal=json.loads(priorResult.read_text());assert terminal["code"]==0 and terminal["sourceUnchanged"] and terminal["candidateUnchanged"]
 assert terminal["ownTestPGIDAbsent"] and terminal["ownRecorderPGIDAbsent"]
 before=sample();time.sleep(3);current=sample()
 ids=cmd(["pgrep","-x","xcodebuild"])["out"].split()
 processes=cmd(["ps","-p",",".join(ids),"-o","pid=,ppid=,pgid=,%cpu=,rss=,etime=,args="]) if ids else {"code":1,"out":"","err":""}
 collision=any(str(base) in line or udid in line for line in processes["out"].splitlines())
 devices=cmd(["xcrun","simctl","list","devices","--json"]);assert devices["code"]==0,devices
 own=[d for ds in json.loads(devices["out"])["devices"].values() for d in ds if d.get("udid")==udid];assert len(own)==1
 growth={k:current[k]-before[k] for k in ["swapUsedBytes","swapouts","pageouts"]}
 requiredMemory=(1024+384+384)*1024**2
 requiredDisk=(1+2+8)*1024**3
 admitted=not collision and own[0]["state"]=="Booted" and current["pressureLevel"] in [1,2] and growth["swapUsedBytes"]<=0 and growth["swapouts"]<=0 and current["reclaimableBytesConservative"]>=requiredMemory and current["freeBytes"]>=requiredDisk
 started=time.time()
 receipt={"owner":"/root/miniapps_share","sourceCut":qualification["sourceCut"],"coordination":a["coordination"],"before":before,"current":current,"growth":growth,"requiredMemoryBytes":requiredMemory,"requiredDiskBytes":requiredDisk,"scopeCollision":collision,"ownDevice":own[0],"processes":processes,"admitted":admitted,"maximumBurstSeconds":180,"controllerStart":started,"controllerDeadline":started+180,"noJobCountGate":True}
 admission.write_text(json.dumps(receipt,indent=2)+"\n")
 assert admitted,receipt
else:
 receipt=json.loads(admission.read_text());assert receipt["admitted"] and not a.get("coldInstall",False)
deadline=receipt["controllerDeadline"];assert time.time()<deadline-45,{"deadline":deadline,"now":time.time()}
assert deadline < 1796689626.047666, "The observed invocation must remain unexpired through this original window"
run=base/name;run.mkdir();(run/"runner.py").write_text(pathlib.Path(__file__).read_text())
original=pathlib.Path(qualification["originalDescriptor"]);assert sha(original)==qualification["originalDescriptorSHA256"]
data=plistlib.loads(original.read_bytes());target=data["HanlinShareSystemTests"];assert target["BlueprintName"]=="HanlinShareSystemTests"
steps=a["steps"]
assert steps==[{"bundle":"com.itorah.shortcuts.kit.actionslab","operation":"assertNotForeground"},{"bundle":"com.apple.springboard","operation":"assertExists","kind":"staticText","label":"{\"command\":{\"createdAt\":1796687826047.666,\"id\":\"8F728DCE-0056-418F-931A-43131F56E7D7\",\"invocation\":{\"continueInForeground\":false,\"identity\":{\"installedPackageID\":\"installed.system.share.qa\",\"generation\":1,\"entrypointID\":\"intents.systemShare\",\"packageID\":\"package.system.share.qa\",\"variantID\":\"default\"},\"delivery\":{\"source\":\"share\",\"schemaVersion\":1,\"appID\":\"app.system.share.qa\",\"canPresentUI\":true,\"idempotent\":false,\"maximumAttempts\":1,\"expiresAt\":1796689626047.666,\"expectedResult\":\"value\",\"userGesturePresent\":true},\"entityID\":\"action.systemShare\",\"parameters\":{\"type\":\"object\",\"value\":[{\"key\":\"inputText\",\"value\":{\"type\":\"string\",\"value\":\"שלום from system Share\"}},{\"key\":\"parameters\",\"value\":{\"type\":\"object\",\"value\":[{\"key\":\"seed\",\"value\":{\"type\":\"integer\",\"value\":\"41\"}}]}}]}}},\"format\":\"hanlin-miniapp-share\",\"schemaVersion\":1}"},{"bundle":"com.apple.springboard","operation":"tap","kind":"button","label":"Allow Once"},{"bundle":"com.itorah.shortcuts.kit.actionslab","operation":"assertNotForeground"},{"bundle":"com.apple.shortcuts","operation":"inspect"},{"bundle":"com.apple.springboard","operation":"inspect"},{"bundle":"com.itorah.shortcuts.kit.actionslab","operation":"assertNotForeground"}],steps
assert not a.get("seedCatalog",False) and not a.get("coldInstall",False) and a.get("inspectionOnly") is False
target.setdefault("EnvironmentVariables",{})["QA_SIGNED_SHORTCUT_UI_STEPS"]=json.dumps(steps)
target["EnvironmentVariables"]["QA_SEED_ORIGINAL_CATALOG"]="0"
descriptor=products.parent/("HanlinShareSystemLab-"+name+".xctestrun");assert not descriptor.exists();descriptor.write_bytes(plistlib.dumps(data,sort_keys=True))
record={"resumeRetainedEditor":True,"priorWindowTerminalSHA256":sha(base/"shortcuts-apple-ui-selection01/RESULT.json"),"sourceCut":qualification["sourceCut"],"steps":steps,"purpose":a["purpose"],"inspectionOnly":a.get("inspectionOnly",True),"sourceInputs":535,"sourceHashes":qualification["sourceHashes"],"candidateFiles":qualification["candidateFiles"],"candidateFileCount":qualification["candidateFileCount"],"originalDescriptorSHA256":sha(original),"diagnosticDescriptorSHA256":sha(descriptor),"diagnosticDescriptor":str(descriptor),"diagnosticTestSHA256":sha(test),"udid":udid,"admissionSHA256":sha(admission),"burstDeadline":deadline,"coldInstall":a.get("coldInstall",False),"seedCatalog":False}
(run/"PREPARATION.json").write_text(json.dumps(record,indent=2)+"\n")
owned=[];lock=threading.Lock();deadlineFired=threading.Event()
groupObservations=[];signalAttempts=[]
def group_state(p):
 try:os.killpg(p.pid,0);state={"state":"present"}
 except ProcessLookupError:state={"state":"absent"}
 except OSError as error:state={"state":"unknown","errno":error.errno,"message":str(error)}
 except BaseException as error:state={"state":"unknown","type":type(error).__name__,"message":str(error)}
 state.update({"at":time.time(),"pgid":p.pid});groupObservations.append(state);return state
def group_exists(p):return group_state(p)["state"]=="present"
def signal_owned(p,sig):
 observed=group_state(p);event={"at":time.time(),"pgid":p.pid,"signal":int(sig),"observation":observed,"sent":False}
 if observed["state"]=="present":
  try:os.killpg(p.pid,sig);event["sent"]=True
  except ProcessLookupError:event["race"]="group exited before signal"
  except BaseException as error:event["error"]={"type":type(error).__name__,"message":str(error)}
 signalAttempts.append(event)
def hard_stop():
 deadlineFired.set()
 with lock:
  for p in owned:signal_owned(p,signal.SIGTERM)
monotonicDeadline=time.monotonic()+max(0,deadline-time.time())
timer=threading.Timer(max(0,monotonicDeadline-time.monotonic()),hard_stop);timer.daemon=True;timer.start()

recording=None;p=None;video=None;failure=None;code=None;timed=False;started=time.time();operationReceipts=[]
try:
 movie=run/"ObservedWorkflow.mov"
 with (run/"recording.log").open("w") as videoLog:
  videoArgs=["xcrun","simctl","io",udid,"recordVideo","--codec=h264",str(movie)]
  video=subprocess.Popen(videoArgs,env=env,stdout=videoLog,stderr=subprocess.STDOUT,start_new_session=True)
  with lock:owned.append(video)
  if deadlineFired.is_set():signal_owned(video,signal.SIGTERM);raise TimeoutError("Original UI window expired during recorder start")
  recording={"pid":video.pid,"pgid":video.pid,"udid":udid,"args":videoArgs,"startedAt":time.time()}
  (run/"RECORDING-RUNNING.json").write_text(json.dumps(recording,indent=2)+"\n")
  until=min(time.time()+12,deadline)
  while video.poll() is None and time.time()<until and "Recording started" not in (run/"recording.log").read_text(errors="replace"):time.sleep(0.1)
  assert video.poll() is None and "Recording started" in (run/"recording.log").read_text(errors="replace")
  if a.get("coldInstall"):
   install=cmd(["xcrun","simctl","install",udid,str(products/"ActionsLab.app")],timeout=min(40,max(1,deadline-time.time()-30)));operationReceipts.append({"operation":"official-install","result":install});assert install["code"]==0,install
   for bundle in ["com.itorah.shortcuts.kit.actionslab","com.apple.shortcuts"]:
    stopped=cmd(["xcrun","simctl","terminate",udid,bundle],timeout=15);operationReceipts.append({"operation":"official-terminate","bundle":bundle,"result":stopped})
    assert stopped["code"]==0 or ("found nothing to terminate" in stopped["err"].lower() or "not running" in stopped["err"].lower()),stopped
   container=cmd(["xcrun","simctl","get_app_container",udid,"com.itorah.shortcuts.kit.actionslab","app"])
   assert container["code"]==0,container
   installed=pathlib.Path(container["out"].strip())
   match={rel:sha(installed/rel)==qualification["candidateFiles"]["ActionsLab.app/"+rel] for rel in ["ActionsLab","Metadata.appintents/extract.actionsdata","PlugIns/HanlinMiniAppsQA.appex/Metadata.appintents/extract.actionsdata"] if "ActionsLab.app/"+rel in qualification["candidateFiles"]}
   assert len(match)==3 and all(match.values()),match;operationReceipts.append({"operation":"installed-byte-qualification","matches":match,"path":str(installed)})
  if not a.get("coldInstall"):
   container=cmd(["xcrun","simctl","get_app_container",udid,"com.itorah.shortcuts.kit.actionslab","app"])
   assert container["code"]==0,container
   installed=pathlib.Path(container["out"].strip())
   match={rel:sha(installed/rel)==qualification["candidateFiles"]["ActionsLab.app/"+rel] for rel in ["ActionsLab","Metadata.appintents/extract.actionsdata","PlugIns/HanlinMiniAppsQA.appex/Metadata.appintents/extract.actionsdata"]}
   assert len(match)==3 and all(match.values()),match
   operationReceipts.append({"operation":"retained-installed-byte-qualification","matches":match,"path":str(installed)})
  (run/"SYSTEM-OPERATIONS.json").write_text(json.dumps(operationReceipts,indent=2)+"\n")
  args=["xcodebuild","test-without-building","-xctestrun",str(descriptor),"-destination","platform=iOS Simulator,id="+udid,"-resultBundlePath",str(run/"Tests.xcresult"),"-parallel-testing-enabled","NO","-maximum-concurrent-test-simulator-destinations","1","-test-timeouts-enabled","YES","-maximum-test-execution-time-allowance","180","-only-testing:HanlinShareSystemTests/HanlinShareSystemTests/testOperateObservedSignedShortcutRoute"]
  with (run/"test.log").open("w") as log:
   assert time.time()<deadline-30
   p=subprocess.Popen(args,cwd=base,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   with lock:owned.append(p)
   if deadlineFired.is_set():signal_owned(p,signal.SIGTERM);raise TimeoutError("Original UI window expired during test start")
   try:
    (run/"RUNNING.json").write_text(json.dumps({"owner":"/root/miniapps_share","pid":p.pid,"pgid":p.pid,"args":args,"startedAt":time.time(),"burstStart":receipt["controllerStart"],"burstDeadline":deadline})+"\n")
    try:code=p.wait(timeout=min(240,max(1,deadline-time.time()-30)))
    except subprocess.TimeoutExpired:
     timed=True;signal_owned(p,signal.SIGTERM)
     try:code=p.wait(timeout=8)
     except subprocess.TimeoutExpired:signal_owned(p,signal.SIGKILL);code=p.wait(timeout=8)
   finally:
    if group_exists(p):signal_owned(p,signal.SIGTERM)
    try:p.wait(timeout=8)
    except subprocess.TimeoutExpired:signal_owned(p,signal.SIGKILL);p.wait(timeout=8)
except BaseException as e:
 failure={"type":type(e).__name__,"message":str(e)}
finally:
 timer.cancel();timer.join(timeout=2)
 if p is not None and group_exists(p):
  signal_owned(p,signal.SIGTERM)
  try:p.wait(timeout=8)
  except subprocess.TimeoutExpired:signal_owned(p,signal.SIGKILL);p.wait(timeout=8)
 if video is not None:
  recording["stopRequestedAt"]=time.time();recording["stopSignal"]="SIGINT"
  signal_owned(video,signal.SIGINT)
  try:recording["code"]=video.wait(timeout=20)
  except subprocess.TimeoutExpired:
   recording["finalizationTimeout"]=True;signal_owned(video,signal.SIGTERM)
   try:recording["code"]=video.wait(timeout=8)
   except subprocess.TimeoutExpired:signal_owned(video,signal.SIGKILL);recording["code"]=video.wait(timeout=8)
  recording["finishedAt"]=time.time();recording["bytes"]=movie.stat().st_size if movie.exists() else 0;recording["sha256"]=sha(movie) if movie.exists() else None
  (run/"RECORDING.json").write_text(json.dumps(recording,indent=2)+"\n")
 (run/"SYSTEM-OPERATIONS.json").write_text(json.dumps(operationReceipts,indent=2)+"\n")
 lines=(run/"test.log").read_text(errors="replace").splitlines() if (run/"test.log").exists() else []
 out={"code":code,"timeout":timed,"failure":failure,"seconds":time.time()-started,"burstDeadline":deadline,"deadlineFired":deadlineFired.is_set(),"purpose":record["purpose"],"inspectionOnly":record["inspectionOnly"],"sourceUnchanged":all(sha(base/"hanlin-source"/rel)==h for rel,h in qualification["sourceHashes"].items()),"candidateUnchanged":all(sha(products/rel)==h for rel,h in qualification["candidateFiles"].items()),"events":[line for line in lines if any(v in line for v in ["SYSTEM_SHORTCUT_UI_STEP","SYSTEM_SHORTCUT_UI_STATES","SYSTEM_SHORTCUT_UI_REQUESTED_APP","error:","failed","passed"])][-60:],"tail":lines[-15:],"freeBytes":shutil.disk_usage(base).free,"recording":recording,"ownTestPGIDAbsent":p is None or group_state(p)["state"]=="absent","ownRecorderPGIDAbsent":video is None or group_state(video)["state"]=="absent","timerDrained":not timer.is_alive(),"monotonicDeadline":monotonicDeadline,"monotonicClock":vars(time.get_clock_info("monotonic")),"signalAttempts":signalAttempts,"groupObservations":groupObservations}
 (run/"RESULT.json").write_text(json.dumps(out,indent=2)+"\n")
 print(json.dumps(out))
