"""Task-local independent guardian. Own child group only; no product or OS changes."""
from pathlib import Path
import os,sys,json,time,signal,subprocess,select,datetime,errno
def clock(): return time.clock_gettime(time.CLOCK_MONOTONIC)
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
cfg=json.loads(Path(sys.argv[1]).read_text())
assert cfg["owner"]=="/root/presentation_sdk" and cfg["sourceCommit"]=="c3e137f61a54b46e0cdb7160d8c9e9d2c33c58d8"
assert cfg["phase"] in {"prepare","generate","build","test"}
assert cfg["budgetSeconds"]=={"prepare":90,"generate":30,"build":600,"test":240}[cfg["phase"]]
root=Path("/Users/m1/builds/hanlin-openui-share-3be487f3/native-ui-attempt01")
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
try:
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
   if state=="ABSENT_ESRCH" and code is not None:break
   if os.getppid()!=parent:abort=abort or "CONTROLLER_GONE"
   ready,_,_=select.select([sys.stdin],[],[],0)
   if ready:
    message=sys.stdin.readline()
    if message=="" or message.strip()=="ABORT":abort=abort or "CONTROLLER_ABORT_OR_EOF"
   if code is not None:
    if normal_exit_clock is None:normal_exit_clock=current
    # Allow ordinary reap visibility to settle. Unknown EPERM never means closed.
    if current-normal_exit_clock>=0.25:abort=abort or "DESCENDANTS_OR_UNKNOWN_AFTER_LEADER_EXIT"
   if abort:
    soft=min(soft,current);hard=min(hard,soft+3)
   if current>=soft and not term:
    if not abort:abort="INDEPENDENT_DEADLINE"
    send(signal.SIGTERM,"SIGTERM_OWN_GROUP");term=True
   if current>=hard and not kill:
    send(signal.SIGKILL,"SIGKILL_OWN_GROUP");kill=True
   if kill and current>=hard+2:break
   time.sleep(0.05)
  report["childReturnCode"]=child.poll();report["groupState"]=group_state()
  report["terminationReason"]=abort
  report["status"]="CHILD_FINISHED_GROUP_ABSENT" if report["groupState"]=="ABSENT_ESRCH" and report["childReturnCode"] is not None and abort is None else "CONTROL_OR_DEADLINE_FAILURE"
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
 report["finishedAtUTC"]=now();report["elapsedSeconds"]=clock()-cfg["startClock"]
 # First report only after owned group cleanup. Parent independently preserves stdout.
 emit("GUARDIAN_RESULT",report=report)
sys.exit(0 if report["status"]=="CHILD_FINISHED_GROUP_ABSENT" and report.get("childReturnCode")==0 and report.get("finalGroupState")=="ABSENT_ESRCH" else 125)
