"""Task-local independent guardian. Own child group only; no product or OS changes."""
from pathlib import Path
from owned_workers import OwnedWorkers
import os,sys,json,time,signal,subprocess,select,datetime,errno,hashlib,uuid
def clock(): return time.clock_gettime(time.CLOCK_MONOTONIC)
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
cfg=json.loads(Path(sys.argv[1]).read_text())
assert cfg["owner"]=="/root/presentation_sdk" and cfg["sourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727"
assert cfg["phase"]=="device-readiness"
assert cfg["budgetSeconds"]==cfg["workflowBudgetSeconds"]==180
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
assert Path(cfg["cwd"]).is_relative_to(root) and Path(cfg["logPath"]).is_relative_to(root)
assert cfg["deadlineClock"]-cfg["startClock"]==180
assert clock()<cfg["deadlineClock"]
parent=os.getppid();child=None;events=[];abort=None;signals=[];observations=[]
def emit(event,**values):
 print(json.dumps({"event":event,"runUUID":cfg["runUUID"],"atUTC":now(),"clock":clock(),**values}),flush=True)
def group_state():
 try: os.killpg(child.pid,0);return "PRESENT"
 except OSError as e:
  if e.errno==errno.ESRCH:return "ABSENT_ESRCH"
  if e.errno==errno.EPERM:return "INDETERMINATE_EPERM"
  return "ERROR_"+str(e.errno)
def send(sig,label):
 state=group_state()
 if state=="ABSENT_ESRCH":return
 if state!="PRESENT":
  signals.append({"label":label,"clock":clock(),"stateBefore":state,"signalSkipped":"INDETERMINATE_GROUP_STATE"});return
 try:
  os.killpg(child.pid,sig);signals.append({"label":label,"clock":clock(),"stateBefore":state})
 except OSError as e:
  signals.append({"label":label,"clock":clock(),"stateBefore":state,"errno":e.errno})
def stop_requested(signum,frame):
 global abort
 abort=abort or "GUARDIAN_SIGNAL_"+str(signum)
signal.signal(signal.SIGTERM,stop_requested);signal.signal(signal.SIGINT,stop_requested)
report={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":cfg["phase"],"runUUID":cfg["runUUID"],"guardianPID":os.getpid(),"parentPID":parent,"uid":os.getuid(),"euid":os.geteuid(),"deadlineClock":cfg["deadlineClock"],"startClock":cfg["startClock"],"signals":signals,"closureObservations":observations,"status":"NOT_LAUNCHED"}

def run_device_lifecycle():
 """Readiness of the exact previously created owned device, using the original helper lifecycle."""
 global abort
 life=dict(cfg["deviceReadiness"])
 assert life["approved"] is True
 assert life["name"]=="Hanlin-Lower19-7e906-3be487f3-20261208-01"
 assert life["deviceType"]=="com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
 assert life["runtime"]=="com.apple.CoreSimulator.SimRuntime.iOS-27-2"
 assert cfg["workflowBudgetSeconds"]==180
 assert cfg["deadlineClock"]-cfg["startClock"]==180
 phase=Path(cfg["logPath"]).parent
 helper=Path(__file__).with_name("test_app_identity.py")
 stages=[];all_children=[];test_errors=[];small_events=[]
 native_record=None;native_process=None;observer=None;observer_output=bytearray();app_observation=None
 boot_attempted=False;unique_absence=False;install_attempted=False;app_owned=False
 termination=None;shutdown=None;device_final=None;app_final=None;observer_record=None
 cleanup_deadline=None
 native_log=open(cfg["logPath"],"xb",buffering=0)
 os.set_blocking(sys.stdout.fileno(),False)
 os.set_blocking(sys.stdin.fileno(),False)
 def small_emit(event,**values):
  raw=(json.dumps({"event":event,"runUUID":cfg["runUUID"],"atUTC":now(),"clock":clock(),**values})+"\n").encode()
  assert len(raw)<=4096
  try:
   count=os.write(sys.stdout.fileno(),raw)
   if count!=len(raw):test_errors.append("PARTIAL_NONBLOCKING_EVENT_WRITE")
  except (BlockingIOError,BrokenPipeError) as exc:test_errors.append("NONBLOCKING_EVENT_DELIVERY_"+type(exc).__name__)
  small_events.append(event)
 def state(process):
  process.poll()  # Reap this direct child before checking the process group.
  try:os.killpg(process.pid,0);return "PRESENT"
  except OSError as exc:
   return "ABSENT_ESRCH" if exc.errno==errno.ESRCH else "INDETERMINATE_EPERM" if exc.errno==errno.EPERM else "ERROR_"+str(exc.errno)
 def send_to_owned(process,sig,record,label):
  current=state(process)
  if current=="ABSENT_ESRCH":return
  if current!="PRESENT":
   record["signals"].append({"label":label,"stateBefore":current,"signalSkipped":"INDETERMINATE_GROUP_STATE"});return
  try:os.killpg(process.pid,sig);record["signals"].append({"label":label,"stateBefore":current,"clock":clock()})
  except OSError as exc:record["signals"].append({"label":label,"stateBefore":current,"errno":exc.errno})
 def input_abort():
  global abort
  if os.getppid()!=parent:abort=abort or "CONTROLLER_GONE"
  try:
   data=os.read(sys.stdin.fileno(),4096)
   if data==b"" or b"ABORT" in data:abort=abort or "CONTROLLER_ABORT_OR_EOF"
  except BlockingIOError:pass
 def read_output(process,buffer,limit=131072):
  if process.stdout is None:return
  while True:
   try:data=os.read(process.stdout.fileno(),min(65536,limit+1-len(buffer)))
   except BlockingIOError:return
   if not data:return
   buffer.extend(data)
   if len(buffer)>limit:raise RuntimeError("BOUNDED_HELPER_OUTPUT_EXCEEDED")
 def observer_poll():
  nonlocal app_observation,observer_record
  if observer is None or observer_record.get("collected"):return
  read_output(observer,observer_output)
  code=observer.poll();current=state(observer)
  if code is not None and current=="ABSENT_ESRCH":
   observer_record.update(childReturnCode=code,finalGroupState=current,collected=True,stdout=observer_output.decode(errors="replace"))
   if code==0:
    value=json.loads(observer_output)
    assert value["status"]=="LIVE_ORIGINAL_APP_IDENTITY_VERIFIED"
    assert value["liveIdentity"] is not None
    app_observation=value
   else:test_errors.append("ORIGINAL_APP_IDENTITY_OBSERVER_FAILED")
 def drain(process,record):
  if state(process)!="ABSENT_ESRCH":
   send_to_owned(process,signal.SIGTERM,record,"SIGTERM_FINALLY_OWN_GROUP")
   end=min(clock()+.5,cleanup_deadline or cfg["deadlineClock"])
   while clock()<end and state(process)!="ABSENT_ESRCH":time.sleep(.05)
   if state(process)!="ABSENT_ESRCH":send_to_owned(process,signal.SIGKILL,record,"SIGKILL_FINALLY_OWN_GROUP")
   end=min(clock()+1,cleanup_deadline or cfg["deadlineClock"])
   while clock()<end and state(process)!="ABSENT_ESRCH":time.sleep(.05)
  record["finalGroupState"]=state(process);record["childReturnCode"]=process.poll()
 def command(stage,argv,budget,cleanup=False,native=False):
  nonlocal observer,observer_record,native_process
  global abort
  if not cleanup:
   input_abort()
   if abort:raise RuntimeError(abort)
  started=clock()
  # Reserve the explicit 52-second teardown interval; it does not extend native tests.
  hard=min(started+budget,(cleanup_deadline or cfg["deadlineClock"]) if cleanup else cfg["deadlineClock"]-52)
  if hard<=started:raise RuntimeError("NO_TIME_LEFT_FOR_"+stage)
  soft=hard-(3 if native else min(1,budget/2))
  wall=time.time()
  process=subprocess.Popen(argv,cwd=cfg["cwd"],env=cfg["env"],stdin=subprocess.DEVNULL,
    stdout=native_log if native else subprocess.PIPE,stderr=subprocess.STDOUT,bufsize=0,start_new_session=True)
  record={"stage":stage,"argv":argv,"pid":process.pid,"pgid":process.pid,"startedClock":started,"hardDeadlineClock":hard,"budgetSeconds":budget,"signals":[],"observations":[]}
  all_children.append((process,record));stages.append(record)
  if process.stdout is not None:os.set_blocking(process.stdout.fileno(),False)
  small_emit("OWN_CHILD_STARTED",pid=process.pid,pgid=process.pid,stage=stage)
  if native:
   native_process=process
   observer_argv=[sys.executable,str(helper),sys.argv[1],"observe","--native-start-epoch",str(wall),"--deadline-clock",str(hard)]
   observer=subprocess.Popen(observer_argv,cwd=cfg["cwd"],env=cfg["env"],stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,bufsize=0,start_new_session=True)
   os.set_blocking(observer.stdout.fileno(),False)
   observer_record={"stage":"original-app-identity-observer","argv":observer_argv,"pid":observer.pid,"pgid":observer.pid,"startedClock":clock(),"hardDeadlineClock":hard,"signals":[]}
   all_children.append((observer,observer_record))
   small_emit("APP_OBSERVER_STARTED",pid=observer.pid,pgid=observer.pid)
  output=bytearray();term=False;kill=False;normal_exit=None;last_state=None;local_abort=None
  try:
   while True:
    input_abort()
    if not cleanup and abort:local_abort=local_abort or abort
    read_output(process,output)
    if native:
     try:observer_poll()
     except BaseException as exc:
      test_errors.append("App observer: "+type(exc).__name__+": "+str(exc));local_abort=local_abort or "APP_IDENTITY_OBSERVATION_ERROR"
    current=state(process);code=process.poll();instant=clock()
    if current!=last_state:
     record["observations"].append({"state":current,"clock":instant,"childReturnCode":code});last_state=current
    if code is not None and current=="ABSENT_ESRCH":break
    if code is not None:
     normal_exit=normal_exit if normal_exit is not None else instant
     if instant-normal_exit>=1:local_abort=local_abort or "OWN_GROUP_UNKNOWN_AFTER_LEADER_EXIT"
    if local_abort:
     soft=min(soft,instant);hard=min(hard,soft+3)
    if instant>=soft and not term:
     local_abort=local_abort or "INDEPENDENT_STAGE_DEADLINE"
     send_to_owned(process,signal.SIGTERM,record,"SIGTERM_OWN_GROUP");term=True
    if instant>=hard and not kill:
     send_to_owned(process,signal.SIGKILL,record,"SIGKILL_OWN_GROUP");kill=True
    if kill and instant>=hard+2:break
    time.sleep(.05)
  except BaseException as exc:
   local_abort=local_abort or type(exc).__name__+": "+str(exc)
  finally:
   drain(process,record)
   if process.stdout is not None:
    try:read_output(process,output)
    except BaseException as exc:local_abort=local_abort or str(exc)
   record.update(finishedClock=clock(),elapsedSeconds=clock()-started,terminationReason=local_abort,stdout=output.decode(errors="replace"))
  if record["finalGroupState"]!="ABSENT_ESRCH" or record["signals"] or local_abort:
   raise RuntimeError("OWN_STAGE_CONTROL_FAILURE_"+stage)
  return record
 def checked(stage,argv,budget,cleanup=False):
  result=command(stage,argv,budget,cleanup)
  assert result["childReturnCode"]==0,stage+" exit "+str(result["childReturnCode"])
  return result
 def helper_command(stage,mode,budget,cleanup=False,extra=None):
  rec=checked(stage,[sys.executable,str(helper),sys.argv[1],mode,*(extra or [])],budget,cleanup)
  return json.loads(rec["stdout"])
 readiness=None;initial_device=None;ready_device=None
 ownership_path=Path(life["ownershipPath"])
 assert phase==root/"dedicated-device-readiness02"
 assert ownership_path==root/"dedicated-device-bootstrap01/CREATED-DEVICE.json"
 assert ownership_path.is_file() and not ownership_path.is_symlink()
 assert hashlib.sha256(ownership_path.read_bytes()).hexdigest()==life["ownershipSHA256"]=="531536f1fe9e71a95dee162455becdbea23a3f905e7d92b2f3ae8db2c83e9804"
 created=json.loads(ownership_path.read_text())
 assert created["owner"]==cfg["owner"] and created["sourceCommit"]==cfg["sourceCommit"]
 assert created["udid"]==life["deviceID"]=="F240BF28-7B1A-45F1-9388-4D3065E2E15B"
 assert created["name"]==life["name"] and created["deviceType"]==life["deviceType"] and created["runtime"]==life["runtime"]
 assert created["createGroupState"]=="ABSENT_ESRCH" and created["oldDeviceAcceptanceInherited"] is False
 def devices_from(rec):
  obj=json.loads(rec["stdout"])
  return [{"runtime":runtime,**row} for runtime,rows in obj["devices"].items() for row in rows]
 def exact_device(stage,budget,cleanup=False):
  assert created is not None
  rec=checked(stage,["/usr/bin/xcrun","simctl","list","-j","devices",created["udid"]],budget,cleanup)
  matches=[row for row in devices_from(rec) if row["udid"]==created["udid"]]
  assert len(matches)==1,"Exact created UUID is absent or ambiguous"
  row=matches[0]
  assert row["name"]==created["name"] and row["runtime"]==created["runtime"]
  assert row["deviceTypeIdentifier"]==created["deviceType"] and row["isAvailable"] is True
  assert row["dataPath"]==str(Path("/Users/m1/Library/Developer/CoreSimulator/Devices")/created["udid"]/"data")
  return row
 try:
  small_emit("WATCHDOG_ARMED",deadlineClock=cfg["deadlineClock"],guardianPID=os.getpid(),nativeBudgetSeconds=0,workflowBudgetSeconds=180)
  types=json.loads(checked("installed-device-type",["/usr/bin/xcrun","simctl","list","-j","devicetypes"],4)["stdout"])
  assert len([row for row in types["devicetypes"] if row["identifier"]==life["deviceType"]])==1
  runtimes=json.loads(checked("installed-runtime",["/usr/bin/xcrun","simctl","list","-j","runtimes"],4)["stdout"])
  matches=[row for row in runtimes["runtimes"] if row["identifier"]==life["runtime"]]
  assert len(matches)==1 and matches[0]["isAvailable"] is True
  assert matches[0]["buildversion"]=="24B8117" and "arm64" in matches[0]["supportedArchitectures"]
  assert life["deviceType"] in {row["identifier"] for row in matches[0]["supportedDeviceTypes"]}
  identifier=created["udid"]
  initial_device=exact_device("existing-device-identity",4)
  assert initial_device["state"]=="Shutdown"
  small_emit("OWN_DEVICE_BOUND",deviceID=identifier,ownershipPath=str(ownership_path),ownershipSHA256=life["ownershipSHA256"])
  assert not test_errors,"Existing ownership event must be delivered before boot"
  boot_attempted=True
  checked("boot",["/usr/bin/xcrun","simctl","boot",identifier],20)
  readiness=checked("readiness",["/usr/bin/xcrun","simctl","bootstatus",identifier,"-b"],60)
  ready_device=exact_device("ready-device-identity",4)
  assert ready_device["state"]=="Booted"
 except BaseException as exc:test_errors.append(type(exc).__name__+": "+str(exc))
 finally:
  cleanup_started=clock();cleanup_deadline=min(cleanup_started+52,cfg["deadlineClock"])
  for process,record in all_children:
   if state(process)!="ABSENT_ESRCH":drain(process,record)
  if created is not None:
   try:
    assert ownership_path.is_file() and not ownership_path.is_symlink()
    assert json.loads(ownership_path.read_text())==created
    current=exact_device("pre-shutdown-created-identity",4,cleanup=True)
    if current["state"]!="Shutdown":
     shutdown=checked("shutdown",["/usr/bin/xcrun","simctl","shutdown",created["udid"]],20,cleanup=True)
    else:shutdown={"status":"ALREADY_SHUTDOWN","deviceID":created["udid"],"publicMutation":False}
    device_final=exact_device("final-created-device-state",4,cleanup=True)
    assert device_final["state"]=="Shutdown"
   except BaseException as exc:test_errors.append("Owned device cleanup: "+str(exc))
  if clock()-cleanup_started>52:test_errors.append("EXPLICIT_DEVICE_CLEANUP_BOUND_EXCEEDED")
  for process,record in all_children:drain(process,record)
  native_log.close()
  if created is None:test_errors.append("Existing actual ownership binding unavailable")
  if device_final is None or device_final.get("state")!="Shutdown":test_errors.append("Exact created device Shutdown not established")
  if clock()>cfg["deadlineClock"]:test_errors.append("WORKFLOW_BOUND_EXCEEDED")
  groups=[{"stage":rec["stage"],"pid":p.pid,"pgid":p.pid,"childReturnCode":p.poll(),"finalGroupState":state(p),"signals":rec.get("signals",[])} for p,rec in all_children]
  good=(readiness is not None and ready_device is not None and shutdown is not None and not abort and not test_errors and all(x["finalGroupState"]=="ABSENT_ESRCH" and not x["signals"] and x["childReturnCode"]==0 for x in groups))
  result={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":"device-readiness","runUUID":cfg["runUUID"],"guardianPID":os.getpid(),"parentPID":parent,"uid":os.getuid(),"euid":os.geteuid(),"startClock":cfg["startClock"],"deadlineClock":cfg["deadlineClock"],"workflowBudgetSeconds":180,"nativeBudgetSeconds":0,"cleanupBudgetSeconds":52,"targetPID":readiness["pid"] if readiness else None,"targetPGID":readiness["pgid"] if readiness else None,"childReturnCode":readiness["childReturnCode"] if readiness else None,"finalGroupState":readiness["finalGroupState"] if readiness else "NOT_LAUNCHED","status":"CHILD_FINISHED_GROUP_ABSENT" if good else "CONTROL_OR_DEVICE_READINESS_FAILURE","terminationReason":abort,"signals":[s for _,rec in all_children for s in rec.get("signals",[])],"errors":test_errors,"stages":stages,"groups":groups,"createdDevice":created,"ownershipPath":str(ownership_path) if created else None,"ownershipSHA256":hashlib.sha256(ownership_path.read_bytes()).hexdigest() if created and ownership_path.is_file() else None,"initialDevice":initial_device,"readyDevice":ready_device,"deviceShutdown":shutdown,"actualDeviceFinal":device_final,"createAttempted":False,"existingOwnershipBinding":True,"bootAttempted":boot_attempted,"installAttempted":False,"finishedAtUTC":now(),"elapsedSeconds":clock()-cfg["startClock"],"nativeTestsExecuted":0,"oldDeviceAcceptanceInherited":False}
  os.set_blocking(sys.stdout.fileno(),True)
  emit("GUARDIAN_RESULT",report=result)
 return 0 if good else 125

sys.exit(run_device_lifecycle())
