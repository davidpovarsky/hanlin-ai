"""Task-local independent guardian. Own child group only; no product or OS changes."""
from pathlib import Path
from owned_workers import OwnedWorkers
import os,sys,json,time,signal,subprocess,select,datetime,errno
def clock(): return time.clock_gettime(time.CLOCK_MONOTONIC)
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
cfg=json.loads(Path(sys.argv[1]).read_text())
assert cfg["owner"]=="/root/presentation_sdk" and cfg["sourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727"
assert cfg["phase"] in {"prepare","generate","build","test"}
assert cfg["budgetSeconds"]=={"prepare":90,"generate":30,"build":180,"test":240}[cfg["phase"]]
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
assert Path(cfg["cwd"]).is_relative_to(root) and Path(cfg["logPath"]).is_relative_to(root)
assert cfg["deadlineClock"]-cfg["startClock"]==(cfg["workflowBudgetSeconds"] if cfg["phase"]=="test" else cfg["budgetSeconds"])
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

def run_test_lifecycle():
 """Test-only phases of this same guardian; helper groups and app lifetime are separate."""
 global abort
 import math
 life=cfg["testLifecycle"]
 assert life["approved"] is True and life["deviceID"]=="1BD85C21-37D8-42FB-85A8-369C6D01FE63"
 assert life["bundleIdentifier"]=="com.hanlin.richstate.lower19.conv3be487f3"
 assert cfg["workflowBudgetSeconds"]==440
 assert cfg["deadlineClock"]-cfg["startClock"]==440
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
 try:
  small_emit("WATCHDOG_ARMED",deadlineClock=cfg["deadlineClock"],guardianPID=os.getpid(),nativeBudgetSeconds=240,workflowBudgetSeconds=440)
  helper_command("initial-device-state","device-shutdown",6)
  boot_attempted=True
  checked("boot",["/usr/bin/xcrun","simctl","boot",life["deviceID"]],20)
  checked("readiness",["/usr/bin/xcrun","simctl","bootstatus",life["deviceID"],"-b"],60)
  absent=helper_command("preinstall-absence","preinstall",6)
  assert absent["status"]=="UNIQUE_BUNDLE_ABSENT_BEFORE_INSTALL"
  unique_absence=True
  install_attempted=True
  checked("install",["/usr/bin/xcrun","simctl","install",life["deviceID"],life["appPath"]],20)
  installed=helper_command("installed-product","installed",10)
  assert installed["status"]=="OWNED_INSTALLED_PRODUCT_VERIFIED"
  app_owned=True
  native_record=command("native-test",cfg["argv"],240,native=True)
  # A short read-only observation drain can establish the original app record after Xcode exits.
  if observer is not None and not observer_record.get("collected"):
   end=min(clock()+2,cfg["deadlineClock"]-52)
   while clock()<end and not observer_record.get("collected"):
    observer_poll();time.sleep(.05)
  assert native_record["childReturnCode"]==0,"Native test command failed"
 except BaseException as exc:test_errors.append(type(exc).__name__+": "+str(exc))
 finally:
  cleanup_started=clock();cleanup_deadline=min(cleanup_started+52,cfg["deadlineClock"])
  # All process children are direct children. No stdout/report write can block this cleanup.
  if observer is not None:
   try:
    observer_poll()
    if not observer_record.get("collected"):drain(observer,observer_record)
    observer_poll()
   except BaseException as exc:test_errors.append("Observer cleanup: "+str(exc))
  for process,record in all_children:
   if state(process)!="ABSENT_ESRCH":drain(process,record)
  if boot_attempted:
   if unique_absence and install_attempted:
    try:
     current=helper_command("cleanup-installed-product","validate",10,cleanup=True)
     app_owned=current["status"]=="OWNED_INSTALLED_PRODUCT_VERIFIED"
    except BaseException as exc:
     app_owned=False;test_errors.append("Current installed ownership unknown: "+str(exc))
    if app_owned:
     try:termination=checked("terminate",["/usr/bin/xcrun","simctl","terminate",life["deviceID"],life["bundleIdentifier"]],3,cleanup=True)
     except BaseException as exc:test_errors.append("Public exact-bundle terminate: "+str(exc))
   # The exact released device lease permits shutdown even if app installation/identity failed.
   try:shutdown=checked("shutdown",["/usr/bin/xcrun","simctl","shutdown",life["deviceID"]],20,cleanup=True)
   except BaseException as exc:test_errors.append("Public exact-device shutdown: "+str(exc))
   try:device_final=helper_command("final-device-state","device-shutdown",3,cleanup=True)
   except BaseException as exc:test_errors.append("Final device state: "+str(exc))
   if app_observation is not None:
    try:app_final=helper_command("final-app-process","process",3,cleanup=True,extra=["--observed-json",json.dumps(app_observation,separators=(",",":"))])
    except BaseException as exc:test_errors.append("Final app process: "+str(exc))
  if clock()-cleanup_started>52:test_errors.append("EXPLICIT_POST_NATIVE_CLEANUP_BOUND_EXCEEDED")
  for process,record in all_children:
   drain(process,record)
  native_log.close()
  if observer_record and (observer_record.get("signals") or observer_record.get("finalGroupState")!="ABSENT_ESRCH"):test_errors.append("Observer group not cleanly closed")
  if app_observation is None:test_errors.append("Missing actual fresh app identity; no clean app closure inferred")
  if app_final is None or app_final.get("status")!="ABSENT_ESRCH":test_errors.append("Actual app PID absence not established")
  if device_final is None or device_final.get("state")!="Shutdown":test_errors.append("Exact device Shutdown not established")
  if clock()>cfg["deadlineClock"]:test_errors.append("WORKFLOW_BOUND_EXCEEDED")
  groups=[{"stage":rec["stage"],"pid":p.pid,"pgid":p.pid,"childReturnCode":p.poll(),"finalGroupState":state(p),"signals":rec.get("signals",[])} for p,rec in all_children]
  good=(native_record is not None and native_record["childReturnCode"]==0 and not abort and not test_errors and
        all(x["finalGroupState"]=="ABSENT_ESRCH" and not x["signals"] for x in groups) and
        termination is not None and shutdown is not None)
  result={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":"test","runUUID":cfg["runUUID"],
    "guardianPID":os.getpid(),"parentPID":parent,"uid":os.getuid(),"euid":os.geteuid(),"startClock":cfg["startClock"],
    "deadlineClock":cfg["deadlineClock"],"workflowBudgetSeconds":440,"nativeBudgetSeconds":240,"cleanupBudgetSeconds":52,
    "targetPID":native_process.pid if native_process else None,"targetPGID":native_process.pid if native_process else None,
    "childReturnCode":native_process.returncode if native_process else None,"finalGroupState":state(native_process) if native_process else "NOT_LAUNCHED",
    "status":"CHILD_FINISHED_GROUP_ABSENT" if good else "CONTROL_OR_LIFECYCLE_FAILURE","terminationReason":abort,
    "signals":[s for _,rec in all_children for s in rec.get("signals",[])],"errors":test_errors,
    "stages":stages,"groups":groups,"observer":observer_record,"actualAppIdentity":app_observation,
    "currentInstalledOwnershipVerified":app_owned,"uniqueBundleAbsentBeforeInstall":unique_absence,
    "appTermination":termination,"actualAppFinal":app_final,"deviceShutdown":shutdown,"actualDeviceFinal":device_final,
    "bootAttempted":boot_attempted,"installAttempted":install_attempted,"finishedAtUTC":now(),
    "elapsedSeconds":clock()-cfg["startClock"],"nativeTestsExecuted":"REQUIRES_XCRESULT_NAMED_CASE_RECONCILIATION"}
  # Full reporting is after native/app/device cleanup. The active deadline loop used only bounded nonblocking events.
  os.set_blocking(sys.stdout.fileno(),True)
  emit("GUARDIAN_RESULT",report=result)
 return 0 if good else 125

if cfg["phase"]=="test":
 sys.exit(run_test_lifecycle())

workers=OwnedWorkers(root) if cfg["phase"]=="build" else None
worker_clear=True
next_worker_probe=0.0
try:
 if workers is not None:
  assert workers.observe(), "Own-output compiler unexpectedly predates this one-shot phase"
 with open(cfg["logPath"],"xb",buffering=0) as log:
  # Guardian is armed before native creation; no directory walk or report write follows launch.
  emit("WATCHDOG_ARMED",deadlineClock=cfg["deadlineClock"],guardianPID=os.getpid())
  child=subprocess.Popen(cfg["argv"],cwd=cfg["cwd"],env=cfg["env"],stdin=subprocess.DEVNULL,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  try:assert os.getpgid(child.pid)==child.pid
  except ProcessLookupError:
   assert child.poll() is not None
   report["leaderExitedBeforePGIDRead"]=True
  report["targetPID"]=child.pid;report["targetPGID"]=child.pid
  emit("OWN_CHILD_STARTED",pid=child.pid,pgid=child.pid)
  soft=cfg["deadlineClock"]-3;hard=cfg["deadlineClock"];term=False;kill=False;last_state=None;normal_exit_clock=None
  while True:
   code=child.poll() # Parent reaps its leader; poll does not assert descendant closure.
   state=group_state();current=clock()
   if state!=last_state:
    observations.append({"state":state,"clock":current,"childReturnCode":code});last_state=state
   if workers is not None and current>=next_worker_probe:
    try: worker_clear=workers.observe()
    except BaseException as exc:
     workers.errors.append(type(exc).__name__+": "+str(exc));worker_clear=False;abort=abort or "WORKER_IDENTITY_PROBE_FAILURE"
    next_worker_probe=clock()+0.25
    current=clock()
   if state=="ABSENT_ESRCH" and code is not None and worker_clear:break
   if os.getppid()!=parent:abort=abort or "CONTROLLER_GONE"
   ready,_,_=select.select([sys.stdin],[],[],0)
   if ready:
    message=sys.stdin.readline()
    if message=="" or message.strip()=="ABORT":abort=abort or "CONTROLLER_ABORT_OR_EOF"
   if code is not None:
    if normal_exit_clock is None:normal_exit_clock=current
    # Allow ordinary reap visibility to settle. Unknown EPERM never means closed.
    if current-normal_exit_clock>=1.0:abort=abort or "GROUP_OR_OWN_WORKERS_UNKNOWN_AFTER_LEADER_EXIT"
   if abort:
    soft=min(soft,current);hard=min(hard,soft+3)
   if current>=soft and not term:
    if not abort:abort="INDEPENDENT_DEADLINE"
    send(signal.SIGTERM,"SIGTERM_OWN_GROUP");term=True
    if workers is not None:workers.send(signal.SIGTERM,"SIGTERM_VERIFIED_OWN_COMPILERS",child.pid)
   if current>=hard and not kill:
    send(signal.SIGKILL,"SIGKILL_OWN_GROUP");kill=True
    if workers is not None:workers.send(signal.SIGKILL,"SIGKILL_VERIFIED_OWN_COMPILERS",child.pid)
   if kill and current>=hard+2:break
   time.sleep(0.05)
  report["childReturnCode"]=child.poll();report["groupState"]=group_state()
  report["terminationReason"]=abort
  report["status"]="CHILD_FINISHED_GROUP_ABSENT" if report["groupState"]=="ABSENT_ESRCH" and report["childReturnCode"] is not None and abort is None and worker_clear else "CONTROL_OR_DEADLINE_FAILURE"
except BaseException as exc:
 report["error"]=type(exc).__name__+": "+str(exc);report["status"]="GUARDIAN_ERROR"
finally:
 if child is not None:
  child.poll()
  if group_state()!="ABSENT_ESRCH":
   send(signal.SIGTERM,"SIGTERM_FINALLY_OWN_GROUP")
   end=clock()+0.5
   while clock()<end and group_state()!="ABSENT_ESRCH":child.poll();time.sleep(0.05)
   if group_state()!="ABSENT_ESRCH":send(signal.SIGKILL,"SIGKILL_FINALLY_OWN_GROUP")
   end=clock()+1
   while clock()<end and group_state()!="ABSENT_ESRCH":child.poll();time.sleep(0.05)
  report["finalGroupState"]=group_state();report["childReturnCode"]=child.poll()
 if workers is not None:
  try:
   worker_clear=workers.observe()
   if not worker_clear:
    workers.send(signal.SIGTERM,"SIGTERM_FINALLY_VERIFIED_OWN_COMPILERS",child.pid if child else None)
    end=clock()+0.5
    while clock()<end and not worker_clear:
     time.sleep(0.05);worker_clear=workers.observe()
    if not worker_clear:workers.send(signal.SIGKILL,"SIGKILL_FINALLY_VERIFIED_OWN_COMPILERS",child.pid if child else None)
    end=clock()+1
    while clock()<end and not worker_clear:
     time.sleep(0.05);worker_clear=workers.observe()
   # A second fresh full-identity scan must independently agree with closure.
   time.sleep(0.1);worker_clear=workers.observe() and worker_clear
  except BaseException as exc:
   workers.errors.append(type(exc).__name__+": "+str(exc));worker_clear=False
  report["compilerWorkers"]=workers.report()
  if not worker_clear or workers.errors or workers.signals:report["status"]="CONTROL_OR_DEADLINE_FAILURE"
 report["finishedAtUTC"]=now();report["elapsedSeconds"]=clock()-cfg["startClock"]
 # First report only after owned group cleanup. Parent independently preserves stdout.
 emit("GUARDIAN_RESULT",report=report)
sys.exit(0 if report["status"]=="CHILD_FINISHED_GROUP_ABSENT" and report.get("childReturnCode")==0 and report.get("finalGroupState")=="ABSENT_ESRCH" else 125)
