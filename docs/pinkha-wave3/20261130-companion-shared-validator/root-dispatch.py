import os,sys,time,json,subprocess,signal,hashlib,shutil
sys.dont_write_bytecode=True
START=time.monotonic()
REPO="davidpovarsky/hanlin-ai"
BRANCH="codex/chatgpt-wave3-companion-diagnostics-20261130"
EXPECTED="48a0f040c6fa9c63c6c81946dee8586da55b3339"
PAYLOAD={"ref":BRANCH,"inputs":{"paired_product_acceptance":True,"paired_test_scope":"sdk_mini_composition_cross_product"}}
R={"schema":"pinkha-root-single-reviewed-github-workflow-dispatch-v1","repository":REPO,"branch":BRANCH,"expectedSource":EXPECTED,"workflowID":"validate-app-split.yml","request":PAYLOAD,"commands":[],"dispatchAttempts":0,"failure":None,"status":"NOT_STARTED","beforeDispatchRead":"Root primary Git ref and complete head-SHA manual-run list observed exact expected source and zero manual runs; no retry is permitted by this controller."}
R["executionContextOriginal"]={"source":"App6 original observer dbbd4e6de2e2b210f3e9543b88d3b2b135835659","argvPrefix":["/usr/sbin/runuser","-u","ubuntu","--","/usr/local/bin/gh"],"credentialReadOrRelocation":False}
p=None
def absent(pid):
 try:os.killpg(pid,0)
 except ProcessLookupError:return True
 except PermissionError:return False
 return False
try:
 gh=shutil.which("gh")
 if gh is None:raise RuntimeError("Existing gh CLI unavailable; no install or dispatch")
 if shutil.disk_usage("/mnt/development/projects/worktrees/anytype-final-integration-20261125").free<268435456:raise RuntimeError("256MiB original source-control headroom unavailable")
 cmd=["/usr/sbin/runuser","-u","ubuntu","--",gh,"api","--hostname","github.com","--method","POST","repos/"+REPO+"/actions/workflows/validate-app-split.yml/dispatches","--input","-"]
 row={"argv":cmd,"startedUnix":time.time(),"timeoutSeconds":30}
 R["commands"].append(row)
 env=dict(os.environ);env["GH_PROMPT_DISABLED"]="1"
 R["dispatchAttempts"]=1
 p=subprocess.Popen(cmd,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,start_new_session=True,env=env)
 row["pid"]=p.pid;row["pgid"]=p.pid
 out,_=p.communicate(input=json.dumps(PAYLOAD,separators=(",",":")).encode(),timeout=30)
 row.update(exitCode=p.returncode,bytes=len(out),sha256=hashlib.sha256(out).hexdigest(),wholeOutput=out.decode("utf-8","replace"),finishedUnix=time.time())
 if len(out)>65536:raise RuntimeError("Original dispatch response exceeds bound")
 if p.returncode!=0:raise RuntimeError("Dispatch returned nonzero; preserve response and inspect, never retry automatically")
 if not absent(p.pid):raise RuntimeError("Owned dispatch group remains present")
 row["ownedGroupAbsent"]=True
 R["status"]="PASS_SINGLE_DISPATCH_ACCEPTED_RUNTIME_PENDING"
except BaseException as e:
 R["status"]="FAIL_DISPATCH_OUTCOME_REQUIRES_ORIGINAL_RECONCILIATION"
 R["failure"]={"type":type(e).__name__,"message":str(e)}
finally:
 if p is not None:
  R["termination"]=[]
  for sig in (signal.SIGTERM,signal.SIGKILL):
   if absent(p.pid):break
   try:os.killpg(p.pid,sig);R["termination"].append({"pgid":p.pid,"signal":int(sig)})
   except ProcessLookupError:pass
   try:p.wait(timeout=3)
   except subprocess.TimeoutExpired:pass
  R["ownedGroupAbsent"]=absent(p.pid)
  if not R["ownedGroupAbsent"]:
   R["status"]="FAIL_OWNED_DISPATCH_GROUP_NOT_CLOSED"
 R["elapsedSeconds"]=time.monotonic()-START;R["finishedUnix"]=time.time()
 print(json.dumps(R,sort_keys=True,separators=(",",":")))
sys.exit(0 if R["failure"] is None and R.get("ownedGroupAbsent") else 1)
