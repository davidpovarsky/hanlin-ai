"""Frozen original component gate; explicit one-shot phases, no implicit simulator use."""
from pathlib import Path
import os,sys,json,time,uuid,subprocess,selectors,signal,re,hashlib,argparse,datetime
root=Path("/Users/m1/builds/hanlin-lean-schema-3be487f3/35ebb151")
controller=root/"controller";fixture=root/"source"/"HanlinAgentSDK"
cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument("--phase",choices=["test"],required=True);ap.add_argument("--peer-reserve-bytes",type=int,required=True)
args=ap.parse_args()
assert cfg["sourceCommit"]=="35ebb1519fa9725f8309d0f1187827710654fd07" and cfg["owner"]=="/root/shortcuts_source"
assert args.peer_reserve_bytes>=14*1024**3
assert sha(root/"SOURCE-MANIFEST.json")==cfg["sourceManifestSHA256"]
assert sha(root/"OriginalPackage.swift")==cfg["originalPackageSHA256"]
for row in cfg["controllerFiles"]:
 assert sha(controller/row["path"])==row["sha256"],row["path"]
assert sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
 p=fixture/row["path"];assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"],row["path"]
phase=root/("execution-"+args.phase+"01");phase.mkdir(exist_ok=False)
def probe():
 p=subprocess.run([sys.executable,str(controller/"resource_probe.py"),str(root)],text=True,capture_output=True,timeout=4)
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
pre=probe()
own_cap=512*1024**2;margin=4*1024**3
assert pre["ownAllocatedBytes"]<own_cap
assert pre["freeBytes"] >= (own_cap-pre["ownAllocatedBytes"])+margin+args.peer_reserve_bytes
assert pre["pressure"]==1,"Measured memory pressure is not normal"
assert pre["availablePageEstimateBytes"]>=2*1024**3,"Insufficient measured RAM for estimated 1GiB compiler plus 1GiB margin"
time.sleep(1)
fresh=probe();swap_growth=(fresh["swapouts"]-pre["swapouts"])*fresh["pageSize"]
assert fresh["ownAllocatedBytes"]<own_cap
assert fresh["freeBytes"] >= (own_cap-fresh["ownAllocatedBytes"])+margin+args.peer_reserve_bytes
assert fresh["pressure"]==1,"Fresh measured memory pressure is not normal"
assert fresh["availablePageEstimateBytes"]>=2*1024**3,"Fresh measured RAM no longer admits estimated compiler plus margin"
assert swap_growth==0,"Fresh shared swap-out activity blocks this small compiler admission"
(phase/"PREFLIGHT.json").write_text(json.dumps({"first":pre,"second":fresh,"swapoutGrowthBytes":swap_growth,"peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":own_cap,"minimumMarginBytes":margin},indent=2)+"\n")
swift="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"
argv=["/usr/bin/time","-l",swift,"test","-v","--package-path",str(fixture),
      "--scratch-path",str(root/"swift-build"),"--cache-path",str(root/"swift-cache"),
      "--config-path",str(root/"swift-config"),"--security-path",str(root/"swift-security"),
      "--disable-automatic-resolution","--skip-update","--jobs","1",
      "--filter","HanlinSchemaValidationTests","--xunit-output",str(phase/"tests.xml")]
cwd=fixture;budget=180
env=dict(os.environ);env["DEVELOPER_DIR"]="/Applications/Xcode.app/Contents/Developer";env["SWIFTC_MAXIMUM_DETERMINISM"]="1";env["NSUnbufferedIO"]="YES"
env["CLANG_MODULE_CACHE_PATH"]=str(root/"clang-module-cache")
env["SWIFTPM_MODULECACHE_OVERRIDE"]=str(root/"swiftpm-module-cache")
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
    assert measure["ownAllocatedBytes"]<=own_cap,"OWN_512_MIB_CAP"
    assert measure["freeBytes"]>=margin+args.peer_reserve_bytes,"OS_AND_PEER_MARGIN"
    assert measure["pressure"]==1,"MEMORY_PRESSURE"
    assert measure["availablePageEstimateBytes"]>=1024**3,"ESTIMATED_AVAILABLE_RAM_BELOW_1_GIB"
    assert (measure["swapouts"]-fresh["swapouts"])*measure["pageSize"]<=64*1024**2,"FRESH_SWAPOUT_GROWTH_OVER_64_MIB"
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
  try:guardian.communicate(timeout=6)
  except BaseException as exc:errors.append("Guardian drain: "+str(exc))
 # Normal EOF/leader termination is never accepted as descendant closure.
 observed=None
 if child_pgid is not None:
  try:os.killpg(child_pgid,0);observed="PRESENT"
  except OSError as e:observed="ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_EPERM" if e.errno==1 else "ERROR_"+str(e.errno)
  if observed!="ABSENT_ESRCH":errors.append("Owned group not proven absent: "+str(observed))
 try:specpath.unlink()
 except BaseException as exc:errors.append("Private environment spec cleanup: "+str(exc))
 source_ok=sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"] and sha(root/"SOURCE-MANIFEST.json")==cfg["sourceManifestSHA256"] and sha(root/"OriginalPackage.swift")==cfg["originalPackageSHA256"]
 for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
  p=fixture/row["path"];source_ok=source_ok and sha(p)==row["sha256"] and p.stat().st_size==row["bytes"]
 final={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"fixtureManifestSHA256":cfg["fixtureManifestSHA256"],"phase":args.phase,"runUUID":run,"argv":argv,"taskLocalEnvironment":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SWIFTC_MAXIMUM_DETERMINISM":"1","NSUnbufferedIO":"YES"},"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"guardianExit":guardian.returncode if guardian else None,"guardianResult":result,"ownGroupObserved":observed,"events":records,"resourceSamples":resources,"errors":errors,"originalSourceUnchanged":source_ok,"nativeTestsExecuted":"NOT_YET_RECONCILED"}
 final["status"]="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" if guardian and guardian.returncode==0 and result and result.get("childReturnCode")==0 and result.get("status")=="CHILD_FINISHED_GROUP_ABSENT" and result.get("finalGroupState")=="ABSENT_ESRCH" and result.get("terminationReason") is None and not result.get("signals") and not result.get("error") and observed=="ABSENT_ESRCH" and source_ok and not errors else "PHASE_FAILED_OR_BLOCKED"
 (phase/"RESULT.json").write_text(json.dumps(final,indent=2)+"\n")
 print(json.dumps({"phase":args.phase,"status":final["status"],"resultPath":str(phase/"RESULT.json"),"resultSHA256":sha(phase/"RESULT.json"),"guardianResult":result,"errors":errors}),flush=True)
sys.exit(0 if final["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" else 1)
