"""Task-local independent guardian. Own child group only; no product or OS changes."""
from pathlib import Path
from owned_workers import OwnedWorkers
import os,sys,json,time,signal,subprocess,select,datetime,errno
def clock(): return time.clock_gettime(time.CLOCK_MONOTONIC)
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
cfg=json.loads(Path(sys.argv[1]).read_text())
assert cfg["owner"]=="/root/miniapps_share" and cfg["sourceCommit"]=="af437518b474f38bacec7325d0fc888d1b79483c"
assert cfg["phase"] in {"prepare","generate","build","test"}
assert cfg["budgetSeconds"]=={"prepare":90,"generate":30,"build":600,"test":240}[cfg["phase"]]
root=Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
assert Path(cfg["cwd"]).is_relative_to(root) and Path(cfg["logPath"]).is_relative_to(root)
assert cfg["deadlineClock"]-cfg["startClock"]==cfg["budgetSeconds"]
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
