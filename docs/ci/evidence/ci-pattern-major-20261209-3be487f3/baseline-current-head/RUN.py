from pathlib import Path
import os,sys,subprocess,json,hashlib,time,signal,datetime,shutil,resource
H=Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
W=Path("/mnt/development/projects/worktrees/hanlin-finite-openui-integration-3be487f3")
D=H/"media-manual-validation-root-integration01/ci-plan01"
sha=lambda b:hashlib.sha256(b).hexdigest()
head="b9a1eab8e564c3c705f78f294854eb87a86df153"
def git(*a):return subprocess.check_output(["git","--no-optional-locks","-C",str(W),*a],timeout=30)
assert git("rev-parse","HEAD").decode().strip()==head
assert git("status","--porcelain=v1","-z")==b""
p=W/"Scripts/CI/plan_affected_validation.py";assert sha(p.read_bytes())=="7df3dceeed65bb0fef4b70d4072dc9fcc0cdd33e275a0f740fe03d065181ca37"
assert p.read_bytes()==git("show","HEAD:Scripts/CI/plan_affected_validation.py")
assert shutil.disk_usage(H).free>=5*1024**3
mem={l.split(":")[0]:int(l.split()[1])*1024 for l in Path("/proc/meminfo").read_text().splitlines()};assert mem["MemAvailable"]>=1024**3
assert not (D/"STARTED.json").exists() and not (D/"CI-PLAN.json").exists()
argv=["/usr/bin/python3","-B","Scripts/CI/plan_affected_validation.py","--base-sha","1f05e66d2d8a3cc2d4e8499eac516070a8dd3227","--head-sha",head,"--event-name","workflow_dispatch","--json-output",str(D/"CI-PLAN.json")]
env=os.environ.copy();env["PYTHONDONTWRITEBYTECODE"]="1";env["GIT_OPTIONAL_LOCKS"]="0"
record={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"head":head,"argv":argv,"cwd":str(W),"plannerSHA256":sha(p.read_bytes()),"purpose":"Original affected-validation planning only; no workflow dispatch or tests","limits":{"seconds":60,"TERMDrain":5,"KILLWait":2,"childAddressSpaceBytes":536870912,"perFileBytes":8388608,"diskCapBytes":33554432},"preflight":{"freeBytes":shutil.disk_usage(H).free,"availableRAMBytes":mem["MemAvailable"]}}
(D/"STARTED.json").write_text(json.dumps(record,indent=2)+"\n")
def limits():
 resource.setrlimit(resource.RLIMIT_AS,(536870912,536870912));resource.setrlimit(resource.RLIMIT_FSIZE,(8388608,8388608))
signals=[];timed=False
with (D/"stdout.original").open("xb") as out,(D/"stderr.original").open("xb") as err:
 start=time.monotonic();child=subprocess.Popen(argv,cwd=W,env=env,stdout=out,stderr=err,start_new_session=True,preexec_fn=limits)
 pid=child.pid;pgid=os.getpgid(pid)
 try:rc=child.wait(timeout=60)
 except subprocess.TimeoutExpired:
  timed=True
  try:os.killpg(pgid,signal.SIGTERM);signals.append("TERM")
  except ProcessLookupError:pass
  try:rc=child.wait(timeout=5)
  except subprocess.TimeoutExpired:
   try:os.killpg(pgid,signal.SIGKILL);signals.append("KILL")
   except ProcessLookupError:pass
   rc=child.wait(timeout=2)
elapsed=time.monotonic()-start
known={}
for name,fn,arg in [("pid",os.kill,pid),("pgid",os.killpg,pgid)]:
 try:fn(arg,0);known[name]="PRESENT"
 except ProcessLookupError:known[name]="ESRCH"
stdout=(D/"stdout.original").read_bytes();stderr=(D/"stderr.original").read_bytes()
record.update(endedUTC=datetime.datetime.now(datetime.timezone.utc).isoformat(),pid=pid,pgid=pgid,returncode=rc,elapsedSeconds=elapsed,timedOut=timed,signals=signals,knownPostWaitClosure=known,stdoutSHA256=sha(stdout),stderrSHA256=sha(stderr),stdoutBytes=len(stdout),stderrBytes=len(stderr))
if (D/"CI-PLAN.json").exists():
 b=(D/"CI-PLAN.json").read_bytes();record["planFile"]={"bytes":len(b),"sha256":sha(b)}
record["rootHeadUnchanged"]=git("rev-parse","HEAD").decode().strip()==head
record["rootClean"]=git("status","--porcelain=v1","-z")==b""
b=(json.dumps(record,indent=2)+"\n").encode();(D/"RESULT.json").write_bytes(b)
print(json.dumps({"result":record,"receipt":{"path":str(D/"RESULT.json"),"bytes":len(b),"sha256":sha(b)},"stderr":stderr.decode()},ensure_ascii=False))
assert rc==0 and not timed and record["rootHeadUnchanged"] and record["rootClean"]
