"""Frozen original component gate; explicit one-shot phases, no implicit simulator use."""
from pathlib import Path
import os,sys,json,time,uuid,subprocess,selectors,signal,re,hashlib,argparse,datetime,plistlib
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
controller=root/"controller-test-build06-proposal-v2";fixture=root/"fixture-lookup02"
cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument("--phase",choices=["test"],required=True);ap.add_argument("--peer-reserve-bytes",type=int,required=True);ap.add_argument("--device-id");ap.add_argument("--lifecycle-admission-sha256",required=True)
args=ap.parse_args();run=str(uuid.uuid4())
assert cfg["sourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727" and cfg["owner"]=="/root/presentation_sdk"
assert args.peer_reserve_bytes>=cfg["minimumPeerReserveBytes"]

# This test-only controller remains locked until a separate source/link/signing/device admission exists.
assert args.phase=="test" and args.device_id=="1BD85C21-37D8-42FB-85A8-369C6D01FE63"
gate_path=root/"BUILD_ADMISSION.json"
assert args.lifecycle_admission_sha256 and sha(gate_path)==args.lifecycle_admission_sha256
gate=json.loads(gate_path.read_text())
assert gate["sourceCommit"]==cfg["sourceCommit"] and gate["packageIdentitiesVerified"] and gate["singleImageLinkMapsVerified"] and gate["resourcesVerified"] and gate["signaturesVerified"]
test_life=dict(gate["testLifecycle"])
assert test_life["approved"] is True
assert gate["originalBuildResultSHA256"]==cfg["originalBuildResultSHA256"]
assert sha(root/"execution-build-observer06/RESULT.json")==cfg["originalBuildResultSHA256"]
assert gate["originalProductReviewSHA256"]==cfg["originalProductReviewSHA256"]
assert sha(root/"build06-proof/PRODUCT-LINK-RESOURCE-REVIEW.json")==cfg["originalProductReviewSHA256"]
assert gate["testSupportClosureVerified"] is True,"Original XCTest support closure requires separate actual qualification"
assert test_life["deviceID"]==args.device_id and test_life["bundleIdentifier"]==cfg["hostBundleIdentifier"]
assert test_life["sourceCandidateRunMarker"]=="lower19-7e906e280cf60ff4ddb4121aca8b480706fa3727-reuse01"
test_life["runMarker"]=run
lease_path=root/"DEVICE_HANDOFF.json"
assert sha(lease_path)==test_life["deviceLeaseSHA256"]
lease=json.loads(lease_path.read_text())
assert lease["owner"]==cfg["owner"] and lease["deviceID"]==args.device_id and lease["approved"] is True and lease.get("postTestLifecycleApproved") is True
assert type(test_life["deviceGrowthCapBytes"]) is int and test_life["deviceGrowthCapBytes"]>0
for key in ("runtimeManifestPath","appPath","xctestrunPath"):
 assert Path(test_life[key]).resolve().is_relative_to(root)
assert sha(Path(test_life["runtimeManifestPath"]))==test_life["runtimeManifestSHA256"]
assert sha(Path(test_life["xctestrunPath"]))==test_life["xctestrunSHA256"]
runtime_manifest=json.loads(Path(test_life["runtimeManifestPath"]).read_text())
assert runtime_manifest["owner"]==cfg["owner"] and runtime_manifest["sourceCommit"]==cfg["sourceCommit"]
assert runtime_manifest["bundleIdentifier"]==test_life["bundleIdentifier"]
app_path=Path(test_life["appPath"]).resolve()
def runtime_unchanged():
 for row in runtime_manifest["files"]:
  rel=Path(row["path"]);assert not rel.is_absolute() and ".." not in rel.parts
  p=(app_path/rel).resolve();assert p.is_relative_to(app_path)
  if p.stat().st_size!=row["bytes"] or sha(p)!=row["sha256"]:return False
 return {str(p.relative_to(app_path)) for p in app_path.rglob("*") if p.is_file()}=={row["path"] for row in runtime_manifest["files"]}
assert runtime_unchanged(),"Qualified runtime app payload changed"
with Path(test_life["xctestrunPath"]).open("rb") as stream:run_file=plistlib.load(stream)
assert run_file["__xctestrun_metadata__"]["FormatVersion"]==1
assert set(run_file)=={"HanlinScriptExtensionsTests","__xctestrun_metadata__"}
target=run_file["HanlinScriptExtensionsTests"]
assert target["BlueprintName"]=="HanlinScriptExtensionsTests" and target["IsAppHostedTestBundle"] is True
assert target["TestHostBundleIdentifier"]==cfg["hostBundleIdentifier"]
assert target["TestBundlePath"]=="__TESTHOST__/PlugIns/HanlinScriptExtensionsTests.xctest"
assert target["DependentProductPaths"]==[
 "__TESTROOT__/Debug-iphonesimulator/HanlinRichStateHost.app",
 "__TESTROOT__/Debug-iphonesimulator/HanlinRichStateHost.app/PlugIns/HanlinScriptExtensionsTests.xctest"]
assert sha(Path(test_life["xctestrunPath"]))==cfg["originalBuildXctestrunSHA256"],"Runtime-copy descriptor must retain exact original producer bytes"
assert target["EnvironmentVariables"]["HANLIN_RICH_STATE_ADMISSION_RUN"]==test_life["sourceCandidateRunMarker"]
resolved_host=Path(target["TestHostPath"].replace("__TESTROOT__",str(Path(test_life["xctestrunPath"]).parent))).resolve()
assert resolved_host==app_path and not target.get("IsUITestBundle",False)
for row in cfg["controllerFiles"]:
 assert sha(controller/row["path"])==row["sha256"],row["path"]
assert sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
 p=fixture/row["path"];assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"],row["path"]
def verify_lookup_inputs():
 if sha(root/"PREPARED_INPUTS.json")!=cfg["originalPreparedInputsSHA256"]:return False
 if sha(root/"PREPARED_CONSUMER_BINDING.json")!=cfg["originalConsumerBindingSHA256"]:return False
 binding_path=root/"PREPARED_LOOKUP02_BINDING.json"
 if not binding_path.exists():return False
 binding=json.loads(binding_path.read_text())
 if binding["sourceCommit"]!=cfg["sourceCommit"] or binding["fixtureManifestSHA256"]!=cfg["fixtureManifestSHA256"] or binding["sourceManifestSHA256"]!=cfg["sourceManifestSHA256"]:return False
 expected=json.loads((controller/"LOOKUP_EXPECTED.json").read_text())
 for row in expected["paths"]:
  p=Path(row["path"])
  if (row["kind"]=="file" and not p.is_file()) or (row["kind"]=="directory" and not p.is_dir()):return False
 for dependency in expected["dependencies"]:
  base=Path(dependency["root"])
  for row in dependency["files"]:
   p=base/row["path"]
   if not p.is_file() or p.is_symlink() or p.stat().st_size!=row["bytes"] or sha(p)!=row["sha256"]:return False
  current={str(p.relative_to(base)) for scope in dependency["scopes"] for p in (base/scope).rglob("*") if p.is_file()}
  if current!={row["path"] for row in dependency["files"]}:return False
 return True
def verify_cached_inputs():
 if not (root/"PREPARED_INPUTS.json").exists():return args.phase=="prepare"
 prepared=json.loads((root/"PREPARED_INPUTS.json").read_text())
 def stream_sha(path):
  digest=hashlib.sha256()
  with Path(path).open("rb") as f:
   for block in iter(lambda:f.read(1024*1024),b""):digest.update(block)
  return digest.hexdigest()
 archive=prepared["retainedArchive"]
 if stream_sha(archive["path"])!=archive["sha256"]:return False
 for row in prepared["moduleFileHashes"]+prepared["originalResourceFiles"]+prepared["reusedInputFiles"]:
  if stream_sha(row["path"])!=row["sha256"] or Path(row["path"]).stat().st_size!=row["bytes"]:return False
 for row in prepared["reusedInputFiles"]:
  if stream_sha(row["producerPath"])!=row["sha256"] or Path(row["producerPath"]).stat().st_size!=row["bytes"]:return False
 return prepared["sourceCommit"]==cfg["sourceCommit"] and verify_lookup_inputs()
assert verify_cached_inputs(),"Retained exact dependency inputs changed"
phase=root/("execution-"+args.phase+"01");phase.mkdir(exist_ok=False)

# Derive one private descriptor beside its producer so __TESTROOT__ retains its documented meaning.
producer_run_path=Path(test_life["xctestrunPath"])
producer_run_sha=test_life["xctestrunSHA256"]
original_run_file=plistlib.loads(producer_run_path.read_bytes())
target["EnvironmentVariables"]["HANLIN_RICH_STATE_ADMISSION_RUN"]=run
reconciled=plistlib.loads(plistlib.dumps(run_file))
reconciled["HanlinScriptExtensionsTests"]["EnvironmentVariables"]["HANLIN_RICH_STATE_ADMISSION_RUN"]=test_life["sourceCandidateRunMarker"]
assert reconciled==original_run_file,"Runtime descriptor delta exceeded the existing environment key"
selected_run_path=producer_run_path.with_name("Admission-"+run+".xctestrun")
with selected_run_path.open("xb") as stream:plistlib.dump(run_file,stream,fmt=plistlib.FMT_BINARY,sort_keys=False)
test_life["producerXctestrunPath"]=str(producer_run_path)
test_life["producerXctestrunSHA256"]=producer_run_sha
test_life["xctestrunPath"]=str(selected_run_path)
test_life["xctestrunSHA256"]=sha(selected_run_path)
(phase/"XCTESTRUN-RUNTIME-DELTA.json").write_text(json.dumps({
 "producerPath":str(producer_run_path),"producerSHA256":producer_run_sha,
 "selectedPath":str(selected_run_path),"selectedSHA256":sha(selected_run_path),
 "onlyChangedKey":"HanlinScriptExtensionsTests.EnvironmentVariables.HANLIN_RICH_STATE_ADMISSION_RUN",
 "oldCandidateMarker":test_life["sourceCandidateRunMarker"],"newPerExecutionUUID":run,
 "originalProducerBytesUnchanged":sha(producer_run_path)==producer_run_sha,
 "sourceAndProductChanges":0,"runtimePropagation":"NOT_YET_OBSERVED"},indent=2)+"\n")

child_pgid=None
def probe():
 command=[sys.executable,str(controller/"resource_probe.py"),str(root)]
 command.extend([str(child_pgid) if child_pgid is not None else "none",args.device_id])
 p=subprocess.run(command,text=True,capture_output=True,timeout=4)
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
pre=probe()
(phase/"RESOURCE-ADMISSION-FIRST.json").write_text(json.dumps(pre,indent=2)+"\n")
own_cap=cfg["ownAllocationCapBytes"];margin=4*1024**3;device_cap=test_life["deviceGrowthCapBytes"];device_baseline=pre["deviceAllocatedBytes"]
assert pre["ownAllocatedBytes"]<own_cap
assert pre["freeBytes"] >= (own_cap-pre["ownAllocatedBytes"])+margin+args.peer_reserve_bytes+device_cap
assert pre["pressure"]==1,"Measured memory pressure is not normal"
assert pre["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"Insufficient measured available-page estimate"
time.sleep(1)
fresh=probe()
(phase/"RESOURCE-ADMISSION-SECOND.json").write_text(json.dumps(fresh,indent=2)+"\n")
assert fresh["ownAllocatedBytes"]<own_cap
assert fresh["freeBytes"] >= (own_cap-fresh["ownAllocatedBytes"])+margin+args.peer_reserve_bytes+device_cap
assert fresh["pressure"]==1,"Second admission memory pressure"
assert fresh["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"Second admission available-page estimate"
swap_growth=(fresh["swapouts"]-pre["swapouts"])*fresh["pageSize"]
assert swap_growth<=64*1024**2,"Active swap-out burst exceeds bounded admission"
(phase/"PREFLIGHT.json").write_text(json.dumps({"first":pre,"second":fresh,"swapoutGrowthBytes":swap_growth,"peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":own_cap,"minimumMarginBytes":margin,"deviceBaselineAllocatedBytes":device_baseline,"deviceGrowthCapBytes":device_cap,"lifecycleAdmissionSHA256":args.lifecycle_admission_sha256},indent=2)+"\n")
xcode="/Applications/Xcode_27.2.app/Contents/Developer/usr/bin/xcodebuild"
common=[xcode,"-project",str(fixture/"host/HanlinRichStateLab.xcodeproj"),"-scheme","HanlinRichStateLab","-configuration","Debug","-derivedDataPath",str(root/"xcode-derived"),"-disableAutomaticPackageResolution","-skipPackageUpdates","-jobs","2","CODE_SIGNING_ALLOWED=NO","ENABLE_TESTABILITY=YES","COMPILER_INDEX_STORE_ENABLE=NO","LD_GENERATE_MAP_FILE=YES","ARCHS=arm64"]
if args.phase=="prepare":argv=[sys.executable,str(controller/"prepare_native.py")];cwd=root;budget=90
elif args.phase=="generate":
 assert (root/"PREPARED_INPUTS.json").exists()
 argv=["/opt/homebrew/bin/xcodegen","generate","--spec",str(fixture/"host/project.yml"),"--project",str(fixture/"host")];cwd=fixture/"host";budget=30
elif args.phase=="build":
 assert (root/"PREPARED_INPUTS.json").exists() and (fixture/"host/HanlinRichStateLab.xcodeproj").exists()
 argv=[common[0],"build-for-testing",*common[1:],"-sdk","iphonesimulator","-destination","generic/platform=iOS Simulator","-resultBundlePath",str(phase/"Build.xcresult")];cwd=fixture/"host";budget=180
else:
 argv=[xcode,"test-without-building","-xctestrun",test_life["xctestrunPath"],"-destination","platform=iOS Simulator,id="+args.device_id,"-resultBundlePath",str(phase/"Tests.xcresult"),"-parallel-testing-enabled","NO","-maximum-concurrent-test-simulator-destinations","1"]
 cwd=fixture/"host";budget=240
env=dict(os.environ);env["DEVELOPER_DIR"]="/Applications/Xcode_27.2.app/Contents/Developer";env["SWIFTC_MAXIMUM_DETERMINISM"]="1";env["NSUnbufferedIO"]="YES"
start=clock();observation_budget=440
spec={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":args.phase,"runUUID":run,"argv":argv,"cwd":str(cwd),"logPath":str(phase/"native.log"),"env":env,"budgetSeconds":budget,"startClock":start,"deadlineClock":start+observation_budget,"workflowBudgetSeconds":440,"root":str(root),"testLifecycle":test_life}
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
  if record["event"]=="GUARDIAN_RESULT":
   result=record["report"]
   if result.get("targetPGID") is not None:child_pgid=result["targetPGID"]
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
    assert measure["ownAllocatedBytes"]<=own_cap,"OWN_ALLOCATION_CAP"
    assert measure["deviceAllocatedBytes"]-device_baseline<=device_cap,"OWN_DEVICE_GROWTH_CAP"
    assert measure["freeBytes"]>=margin+args.peer_reserve_bytes,"OS_AND_PEER_MARGIN"
    assert measure["pressure"]==1,"MEMORY_PRESSURE"
    assert measure["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"OWN_GROUP_AND_VERIFIED_COMPILER_RSS_CAP"
    assert (measure["swapouts"]-fresh["swapouts"])*measure["pageSize"]<=64*1024**2,"ACTIVE_SWAPOUT_GROWTH"
   except BaseException as exc:
    errors.append(type(exc).__name__+": "+str(exc))
    if not abort_sent:guardian.stdin.write(b"ABORT\n");guardian.stdin.flush();abort_sent=True
   next_probe=clock()+2
  if not armed and clock()-start>2:
   errors.append("Guardian arm acknowledgement exceeded2s")
   if not abort_sent:guardian.stdin.write(b"ABORT\n");guardian.stdin.flush();abort_sent=True
  if clock()>start+observation_budget+10:
   errors.append("Guardian completion observation exceeded workflow440s+10s");break
 tail,stderr=guardian.communicate(timeout=5)
 consume(tail)
 if stderr:errors.append("Guardian stderr: "+stderr.decode(errors="replace"))
except BaseException as exc:errors.append(type(exc).__name__+": "+str(exc))
finally:
 if guardian is not None and guardian.poll() is None:
  try:guardian.stdin.write(b"ABORT\n");guardian.stdin.flush()
  except BaseException as exc:errors.append("Guardian abort request: "+str(exc))
  # The existing guardian may need its full52s teardown. Never remove a live cleanup input.
  drain_deadline=min(clock()+52,spec["deadlineClock"])
  remaining=max(0,drain_deadline-clock())
  try:
   if remaining<=0:raise TimeoutError("Existing workflow deadline reached before guardian drain")
   tail,stderr=guardian.communicate(timeout=remaining)
   consume(tail)
   if stderr:errors.append("Guardian drain stderr: "+stderr.decode(errors="replace"))
  except BaseException as exc:errors.append("Guardian drain: "+type(exc).__name__+": "+str(exc))
 guardian_terminal=guardian is None or guardian.poll() is not None
 guardian_group_state="NOT_LAUNCHED"
 if guardian is not None:
  try:os.killpg(guardian.pid,0);guardian_group_state="PRESENT"
  except OSError as exc:guardian_group_state="ABSENT_ESRCH" if exc.errno==3 else "INDETERMINATE_EPERM" if exc.errno==1 else "ERROR_"+str(exc.errno)
  if not guardian_terminal or guardian_group_state!="ABSENT_ESRCH":
   errors.append("Guardian remains active or closure unknown: pid="+str(guardian.pid)+" state="+guardian_group_state)
 # Normal EOF/leader termination is never accepted as descendant closure.
 observed=None
 if child_pgid is not None:
  try:os.killpg(child_pgid,0);observed="PRESENT"
  except OSError as e:observed="ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_EPERM" if e.errno==1 else "ERROR_"+str(e.errno)
  if observed!="ABSENT_ESRCH":errors.append("Owned group not proven absent: "+str(observed))
 helper_groups_closed=True
 for record in records:
  if record["event"] in {"OWN_CHILD_STARTED","APP_OBSERVER_STARTED"}:
   try:os.killpg(record["pgid"],0);helper_groups_closed=False;errors.append("Test helper group remains present: "+str(record["pgid"]))
   except OSError as exc:
    if exc.errno!=3:helper_groups_closed=False;errors.append("Test helper closure unknown: "+str(record["pgid"])+" errno="+str(exc.errno))
 # A crashed/active guardian or any unknown helper keeps its private0o600 spec intact.
 reported_groups_closed=result is not None and all(row.get("finalGroupState")=="ABSENT_ESRCH" for row in result.get("groups",[]))
 spec_cleanup_allowed=guardian is None or (guardian_terminal and guardian_group_state=="ABSENT_ESRCH" and helper_groups_closed and reported_groups_closed)
 if spec_cleanup_allowed:
  try:specpath.unlink()
  except BaseException as exc:errors.append("Private environment spec cleanup: "+str(exc))
 else:errors.append("Private environment spec retained for unresolved guardian/helper cleanup")
 spec_retained=specpath.exists()
 postflight=None;postflight_ok=False
 if guardian_terminal:
  try:
   postflight=probe()
   (phase/"RESOURCE-POSTFLIGHT.json").write_text(json.dumps(postflight,indent=2)+"\n")
   assert postflight["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_ALLOCATION_CAP"
   assert postflight["deviceAllocatedBytes"]-device_baseline<=device_cap,"POSTFLIGHT_OWN_DEVICE_GROWTH_CAP"
   assert postflight["freeBytes"]>=margin+args.peer_reserve_bytes,"POSTFLIGHT_OS_AND_PEER_MARGIN"
   assert postflight["pressure"]==1,"POSTFLIGHT_MEMORY_PRESSURE"
   assert postflight["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"POSTFLIGHT_AVAILABLE_PAGES"
   assert postflight["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"POSTFLIGHT_OWN_RSS_CAP"
   assert (postflight["swapouts"]-fresh["swapouts"])*postflight["pageSize"]<=64*1024**2,"POSTFLIGHT_ACTIVE_SWAPOUT_GROWTH"
   postflight_ok=True
  except BaseException as exc:errors.append("Postflight: "+type(exc).__name__+": "+str(exc))
 else:errors.append("Postflight scope acceptance blocked while guardian remains active")
 runtime_ok=runtime_unchanged() and sha(producer_run_path)==producer_run_sha and sha(Path(test_life["xctestrunPath"]))==test_life["xctestrunSHA256"] and sha(gate_path)==args.lifecycle_admission_sha256
 source_ok=sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
 for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
  p=fixture/row["path"];source_ok=source_ok and sha(p)==row["sha256"]
 cached_ok=False
 try:cached_ok=(root/"PREPARED_INPUTS.json").exists() and verify_cached_inputs()
 except BaseException as exc:errors.append("Cached dependency verification: "+str(exc))
 final={"guardianTerminalObserved":guardian_terminal,"guardianProcessGroupState":guardian_group_state,"privateSpecRetained":spec_retained,"postflightResourceSample":postflight,"postflightResourceChecksPassed":postflight_ok,"runtimeInputsUnchanged":runtime_ok,"lifecycleAdmissionSHA256":args.lifecycle_admission_sha256,"cachedInputsUnchanged":cached_ok,"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"fixtureManifestSHA256":cfg["fixtureManifestSHA256"],"phase":args.phase,"runUUID":run,"argv":argv,"taskLocalEnvironment":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SWIFTC_MAXIMUM_DETERMINISM":"1","NSUnbufferedIO":"YES"},"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"guardianExit":guardian.returncode if guardian else None,"guardianResult":result,"ownGroupObserved":observed,"events":records,"resourceSamples":resources,"errors":errors,"originalSourceUnchanged":source_ok,"nativeTestsExecuted":"NOT_YET_RECONCILED" if args.phase=="test" else 0}
 final["status"]="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" if guardian and guardian.returncode==0 and result and result.get("childReturnCode")==0 and result.get("status")=="CHILD_FINISHED_GROUP_ABSENT" and result.get("finalGroupState")=="ABSENT_ESRCH" and result.get("terminationReason") is None and not result.get("signals") and not result.get("error") and (args.phase!="build" or (result.get("compilerWorkers",{}).get("finalStatus")=="NO_OWN_COMPILER_WORKERS" and not result.get("compilerWorkers",{}).get("unknown") and not result.get("compilerWorkers",{}).get("errors") and not result.get("compilerWorkers",{}).get("signals"))) and observed=="ABSENT_ESRCH" and source_ok and cached_ok and runtime_ok and guardian_terminal and guardian_group_state=="ABSENT_ESRCH" and helper_groups_closed and postflight_ok and not spec_retained and not errors else "PHASE_FAILED_OR_BLOCKED"
 (phase/"RESULT.json").write_text(json.dumps(final,indent=2)+"\n")
 print(json.dumps({"phase":args.phase,"status":final["status"],"resultPath":str(phase/"RESULT.json"),"resultSHA256":sha(phase/"RESULT.json"),"guardianResult":result,"errors":errors}),flush=True)
sys.exit(0 if final["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" else 1)
