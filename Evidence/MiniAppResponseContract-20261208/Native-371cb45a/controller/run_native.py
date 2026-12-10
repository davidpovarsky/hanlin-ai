"""Original Core/Schema product selection and complete original test targets; one bounded native run."""
from pathlib import Path
import os,sys,json,time,uuid,subprocess,selectors,signal,re,hashlib,argparse,datetime,stat
root=Path("/Users/m1/builds/hanlin-broker-schema-371cb45a-3be487f3")
controller=root/"controller"
cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument("--phase",choices=["test"],required=True);ap.add_argument("--peer-reserve-bytes",type=int,required=True)
args=ap.parse_args()
assert cfg["sourceCommit"]=="371cb45a261322384ec7c17b16f6cfa47ddbcb08" and cfg["owner"]=="/root/shortcuts_source"
assert args.peer_reserve_bytes>=14*1024**3
assert sha(root/"SOURCE-MANIFEST.json")==cfg["sourceManifestSHA256"]
for row in cfg["controllerFiles"]:
 assert sha(controller/row["path"])==row["sha256"],row["path"]
source_rows=json.loads((root/"SOURCE-MANIFEST.json").read_text())["files"]
def source_exact():
 for row in source_rows:
  p=root/"source"/row["path"]
  if p.is_symlink() or not p.is_file() or sha(p)!=row["sha256"] or p.stat().st_size!=row["bytes"] or stat.S_IMODE(p.stat().st_mode)!=row["mode"]:return False
 return sha(root/"SOURCE-MANIFEST.json")==cfg["sourceManifestSHA256"]
assert source_exact()
package="HanlinSDK"
fixture=root/"source"
phase=root/("execution-"+args.phase+"01");phase.mkdir(exist_ok=False)
def probe():
 p=subprocess.run([sys.executable,str(controller/"resource_probe.py"),str(root)],text=True,capture_output=True,timeout=4)
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
pre=probe()
(phase/"PREFLIGHT-FIRST.json").write_text(json.dumps(pre,indent=2)+"\n")
own_cap=1024*1024**2;margin=4*1024**3
assert pre["ownAllocatedBytes"]<own_cap
assert pre["freeBytes"] >= (own_cap-pre["ownAllocatedBytes"])+margin+args.peer_reserve_bytes
assert pre["pressure"]==1,"Measured memory pressure is not normal"
assert pre["availablePageEstimateBytes"]>=4*1024**3,"Insufficient measured RAM for estimated 2GiB compiler/test RSS plus measured peer margin"
time.sleep(1)
fresh=probe()
(phase/"PREFLIGHT-SECOND.json").write_text(json.dumps(fresh,indent=2)+"\n")
swap_growth=(fresh["swapouts"]-pre["swapouts"])*fresh["pageSize"]
assert fresh["ownAllocatedBytes"]<own_cap
assert fresh["freeBytes"] >= (own_cap-fresh["ownAllocatedBytes"])+margin+args.peer_reserve_bytes
assert fresh["pressure"]==1,"Fresh measured memory pressure is not normal"
assert fresh["availablePageEstimateBytes"]>=4*1024**3,"Fresh measured RAM no longer admits this bounded compiler/test closure"
assert swap_growth==0,"Fresh shared swap-out activity blocks this small compiler admission"
(phase/"PREFLIGHT.json").write_text(json.dumps({"first":pre,"second":fresh,"swapoutGrowthBytes":swap_growth,"peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":own_cap,"minimumMarginBytes":margin},indent=2)+"\n")
argv=["/usr/bin/time","-l","/usr/bin/xcrun","swift","test","-v",
      "--package-path",str(fixture),"--scratch-path",str(root/"scratch"/package),
      "--cache-path",str(root/"cache"),"--config-path",str(root/"config"),
      "--security-path",str(root/"security"),
      "--disable-automatic-resolution","--skip-update","--jobs","1",
      "--filter","HanlinMiniAppResponseValidationTests|HanlinMiniAppRequestLifetimeTests|HanlinSchemaValidationTests|HanlinMiniAppCoreTests[./]broker",
      "--xunit-output",str(phase/"tests.xml")]
cwd=fixture;budget=180
env=dict(os.environ);env["DEVELOPER_DIR"]="/Applications/Xcode.app/Contents/Developer"
env["SWIFTC_MAXIMUM_DETERMINISM"]="1";env["NSUnbufferedIO"]="YES"
env["CLANG_MODULE_CACHE_PATH"]=str(root/"clang-module-cache")
env["SWIFTPM_MODULECACHE_OVERRIDE"]=str(root/"swiftpm-module-cache")
version=subprocess.run(["/usr/bin/xcrun","swift","--version"],env=env,text=True,capture_output=True,timeout=3)
assert version.returncode==0,version.stderr
(phase/"TOOLCHAIN.json").write_text(json.dumps({"argv":version.args,"exit":version.returncode,"stdout":version.stdout,"stderr":version.stderr,"DEVELOPER_DIR":env["DEVELOPER_DIR"]},indent=2)+"\n")
run=str(uuid.uuid4());start=clock()
spec={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":args.phase,"runUUID":run,"argv":argv,"cwd":str(cwd),"logPath":str(phase/"native.log"),"env":env,"budgetSeconds":budget,"startClock":start,"deadlineClock":start+budget}
# Environment is passed via private stdin-spec file with restrictive permissions; do not expose unrelated values in receipts.
specpath=phase/"private-phase-spec.json"
fd=os.open(specpath,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
with os.fdopen(fd,"w") as f:json.dump(spec,f)
records=[];resources=[];errors=[];guardian=None;result=None;child_pgid=None;abort_sent=False;pending=b""
def consume(data):
 global pending,result,child_pgid,armed
 pending+=data
 while b"\n" in pending:
  line,pending=pending.split(b"\n",1)
  if not line:continue
  record=json.loads(line);assert record["runUUID"]==run;records.append(record)
  if record["event"]=="WATCHDOG_ARMED":armed=True
  if record["event"]=="OWN_CHILD_STARTED":
   assert armed;child_pgid=record["pgid"];assert child_pgid==record["pid"]
  if record["event"]=="GUARDIAN_RESULT":result=record["report"]
try:
 guardian=subprocess.Popen([sys.executable,str(controller/"phase_guard.py"),str(specpath)],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,bufsize=0,start_new_session=True)
 selector=selectors.DefaultSelector();selector.register(guardian.stdout,selectors.EVENT_READ)
 next_probe=clock();armed=False
 while guardian.poll() is None:
  for key,mask in selector.select(timeout=.1):
   data=os.read(key.fileobj.fileno(),65536)
   if data:consume(data)
   else:selector.unregister(key.fileobj)
  if clock()>=next_probe:
   try:
    measure=probe();resources.append(measure)
    assert measure["ownAllocatedBytes"]<=own_cap,"OWN_1_GIB_CAP"
    assert measure["freeBytes"]>=margin+args.peer_reserve_bytes,"OS_AND_PEER_MARGIN"
    assert measure["pressure"]==1,"MEMORY_PRESSURE"
    assert measure["availablePageEstimateBytes"]>=3*1024**3,"ESTIMATED_AVAILABLE_RAM_BELOW_3_GIB"
    assert (measure["swapouts"]-fresh["swapouts"])*measure["pageSize"]==0,"FRESH_SWAPOUT_GROWTH"
   except BaseException as exc:
    errors.append(type(exc).__name__+": "+str(exc))
    if not abort_sent:guardian.stdin.write(b"ABORT\n");guardian.stdin.flush();abort_sent=True
   next_probe=clock()+2
  if not armed and clock()-start>2:
   errors.append("Guardian arm acknowledgement exceeded2s")
   if not abort_sent:guardian.stdin.write(b"ABORT\n");guardian.stdin.flush();abort_sent=True
  if clock()>start+budget+10:
   errors.append("Guardian completion observation exceeded budget+10s");break
 tail,stderr=guardian.communicate(timeout=5)
 consume(tail)
 if stderr:errors.append("Guardian stderr: "+stderr.decode(errors="replace"))
except BaseException as exc:errors.append(type(exc).__name__+": "+str(exc))
finally:
 if guardian is not None and guardian.poll() is None:
  try:guardian.stdin.write(b"ABORT\n");guardian.stdin.flush()
  except BaseException:pass
  try:
   drained,drained_stderr=guardian.communicate(timeout=8)
   consume(drained)
   if drained_stderr:errors.append("Guardian drain stderr: "+drained_stderr.decode(errors="replace"))
  except BaseException as exc:errors.append("Guardian drain: "+str(exc))
 if guardian is not None:guardian.poll() # Reap before independent closure probes.
 # Normal EOF/leader termination is never accepted as descendant closure.
 observed=None
 if child_pgid is not None:
  try:os.killpg(child_pgid,0);observed="PRESENT"
  except OSError as e:observed="ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_EPERM" if e.errno==1 else "ERROR_"+str(e.errno)
  if observed!="ABSENT_ESRCH":errors.append("Owned group not proven absent: "+str(observed))
 source_ok=False
 try:source_ok=source_exact()
 except BaseException as exc:errors.append("Source verification: "+str(exc))
 try:
  post=probe();resources.append(post)
  assert post["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_1_GIB_CAP"
  assert post["freeBytes"]>=margin+args.peer_reserve_bytes,"POSTFLIGHT_OS_PEER_MARGIN"
  assert post["pressure"]==1 and post["availablePageEstimateBytes"]>=3*1024**3,"POSTFLIGHT_MEMORY"
  assert post["swapouts"]==fresh["swapouts"],"POSTFLIGHT_FRESH_SWAPOUT_GROWTH"
 except BaseException as exc:errors.append("Postflight: "+str(exc))
 guardian_group=None
 if guardian is not None:
  try:os.killpg(guardian.pid,0);guardian_group="PRESENT"
  except OSError as e:guardian_group="ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_EPERM" if e.errno==1 else "ERROR_"+str(e.errno)
  if guardian_group!="ABSENT_ESRCH":errors.append("Guardian group not proven absent: "+str(guardian_group))
 # Retain immutable spec while either the direct guardian or native group lacks closure.
 if guardian is not None and guardian.returncode is not None and guardian_group=="ABSENT_ESRCH" and observed=="ABSENT_ESRCH":
  try:specpath.unlink()
  except BaseException as exc:errors.append("Private environment spec cleanup: "+str(exc))
 else:errors.append("Private environment spec retained: guardian/native closure not proven")
 test_artifacts=[]
 try:
  for artifact in sorted(phase.glob("tests*.xml")):
   raw=artifact.read_bytes()
   test_artifacts.append({"path":str(artifact),"sha256":hashlib.sha256(raw).hexdigest(),"bytes":len(raw)})
  assert test_artifacts,"No original Swift Testing/XCTest XML artifact was emitted"
 except BaseException as exc:errors.append("Native test artifact inspection: "+str(exc))

 final={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"sourceManifestSHA256":cfg["sourceManifestSHA256"],"nativeSourceRoot":str(root/"source"),"nativePackagePath":str(fixture),"sourceFiles":source_rows,"phase":args.phase,"runUUID":run,"argv":argv,"taskLocalEnvironment":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SWIFTC_MAXIMUM_DETERMINISM":"1","NSUnbufferedIO":"YES"},"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"guardianExit":guardian.returncode if guardian else None,"guardianResult":result,"ownGroupObserved":observed,"events":records,"resourceSamples":resources,"errors":errors,"originalSourceUnchanged":source_ok,"nativeProductBuild":True,"nativeTestsExecuted":"PENDING_ACTUAL_RECORD_RECONCILIATION","expectedSelectedFunctions":17,"expectedExpandedCases":25,"resolve":False,"simulator":False,"testArtifacts":test_artifacts,"guardianGroupObserved":guardian_group}
 final["status"]="NATIVE_TEST_PHASE_COMPLETED_REQUIRES_RECORD_RECONCILIATION" if guardian and guardian.returncode==0 and result and result.get("childReturnCode")==0 and result.get("status")=="CHILD_FINISHED_GROUP_ABSENT" and result.get("finalGroupState")=="ABSENT_ESRCH" and result.get("terminationReason") is None and not result.get("signals") and not result.get("error") and observed=="ABSENT_ESRCH" and guardian_group=="ABSENT_ESRCH" and bool(test_artifacts) and source_ok and not errors else "PHASE_FAILED_OR_BLOCKED"
 (phase/"RESULT.json").write_text(json.dumps(final,indent=2)+"\n")
 print(json.dumps({"phase":args.phase,"status":final["status"],"resultPath":str(phase/"RESULT.json"),"resultSHA256":sha(phase/"RESULT.json"),"guardianResult":result,"errors":errors}),flush=True)
sys.exit(0 if final["status"]=="NATIVE_TEST_PHASE_COMPLETED_REQUIRES_RECORD_RECONCILIATION" else 1)
