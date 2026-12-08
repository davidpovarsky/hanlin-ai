"""Frozen original component gate; explicit one-shot phases, no implicit simulator use."""
from pathlib import Path
import os,sys,json,time,uuid,subprocess,selectors,signal,re,hashlib,argparse,datetime
root=Path("/Users/m1/builds/hanlin-schema-quota-e16e1618-3be487f3/native-attempt01")
controller=root/"controller";fixture=root/"fixture"
cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument("--phase",choices=["prepare","generate"],required=True);ap.add_argument("--peer-reserve-bytes",type=int,required=True);ap.add_argument("--device-id")
ap.add_argument("--attempt",choices=["01"],default="01")
ap.add_argument("--prepare-result-sha256")
args=ap.parse_args()
assert (args.phase,args.attempt) in {("prepare","01"),("generate","01")},"Only first original source preparation or generation is in scope"
assert args.device_id is None,"No device phase is admitted"
assert cfg["nativeBuildAuthorized"] is False and cfg["nativeTestAuthorized"] is False
assert cfg["preparationAuthorized"] if args.phase=="prepare" else cfg["projectGenerationAuthorized"],"Source-only phase remains unadmitted"
assert cfg["sourceCommit"]=="e16e1618d059975aafb97f210b173d04c41d9c43" and cfg["owner"]=="/root/shortcuts_source"
assert args.peer_reserve_bytes>=cfg["minimumPeerReserveBytes"]
for row in cfg["controllerFiles"]:
 assert sha(controller/row["path"])==row["sha256"],row["path"]
assert sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
 p=fixture/row["path"]
 assert p.is_relative_to(fixture) and ".." not in p.parts and p.is_file() and not p.is_symlink(),row["path"]
 assert p.stat().st_mode & 0o777==int(row["mode"],8),row["path"]
 assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"],row["path"]
assert sha(fixture/"SOURCE_MANIFEST.json")==cfg["sourceManifestSHA256"]
def verify_external_inputs():
 identity=json.loads((fixture/"provenance/EXTERNAL_LOOKUP_IDENTITY.json").read_text())
 assert identity["consumerSourceCommit"]==cfg["sourceCommit"]
 for dependency in identity["dependencies"]:
  directory=Path(dependency["root"])
  expected={row["path"] for row in dependency["files"]}
  actual={path.relative_to(directory).as_posix() for scope in dependency["scopes"] for path in (directory/scope).rglob("*") if path.is_file()}
  if actual!=expected:return False
  for row in dependency["files"]:
   path=directory/row["path"]
   if not path.is_file() or path.is_symlink() or path.stat().st_size!=row["bytes"] or sha(path)!=row["sha256"]:return False
 return True
def verify_cached_inputs():
 if not verify_external_inputs():return False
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
 return prepared["sourceCommit"]==cfg["sourceCommit"]
assert verify_cached_inputs(),"Retained exact dependency inputs changed"
source_prepare=args.phase=="prepare"
project_generate=args.phase=="generate"
phase_policy=cfg["sourcePreparation"] if source_prepare else cfg["projectOnlyGeneration"]
assert phase_policy["phase"]==args.phase and phase_policy["attempt"]=="01"
assert phase_policy["maximumIncrementBytes"]==({"prepare":512*1024**2,"generate":16*1024**2}[args.phase])
generation_project=fixture/"host/HanlinSchemaQuotaLab.xcodeproj"
prepared_path=root/"PREPARED_INPUTS.json"
generation_preparation_sha=None;generation_prepared_sha=None
projection=json.loads((fixture/"PROJECTION.json").read_text())
reuse=json.loads((fixture/"provenance/REUSED_ORIGINAL_TARGETS.json").read_text())
def verify_prepared_inputs():
 assert prepared_path.is_file() and not prepared_path.is_symlink()
 prepared=json.loads(prepared_path.read_text())
 assert prepared["status"]=="EXACT_SOURCE_AND_CACHED_INPUTS_PREPARED_NO_NATIVE_COMPILER"
 assert prepared["sourceCommit"]==cfg["sourceCommit"] and prepared["fixtureManifestSHA256"]==cfg["fixtureManifestSHA256"]
 assert prepared["freshOriginalSwiftFiles"]==cfg["freshOriginalSwiftFiles"]==104
 assert prepared["sourceOriginalSwiftFilesPresent"]==cfg["expectedOriginalSwiftInputs"]==160
 assert set(prepared["reusedWholeTargets"])==set(cfg["reusedWholeTargets"])==set(reuse["unchangedSourceTrees"])
 assert len(prepared["reusedInputFiles"])==cfg["expectedReusedInputFiles"]==27
 assert prepared["originalCacheMutations"]==0 and prepared["nativeTestsExecuted"]==0
 assert prepared["originalArchive"]==projection["retainedArchive"]
 assert prepared["removedObjects"]==["HanlinMiniAppCore.o"]
 producer_path=Path(cfg["originalPreparedInputsPath"])
 assert producer_path.is_file() and not producer_path.is_symlink()
 assert sha(producer_path)==cfg["originalPreparedInputsSHA256"]
 producer=json.loads(producer_path.read_text())
 expected={name:value for name,value in producer["retainedObjects"].items() if name!="HanlinMiniAppCore.o"}
 assert len(producer["retainedObjects"])==113 and len(expected)==112
 assert prepared["retainedObjects"]==expected
 archive=prepared["retainedArchive"];archive_path=Path(archive["path"])
 assert archive_path==root/"RetainedOriginalDependencies-112.a"
 assert archive_path.is_file() and not archive_path.is_symlink()
 assert archive_path.stat().st_size==archive["bytes"] and sha(archive_path)==archive["sha256"]
 assert sha(Path(projection["retainedArchive"]["sourcePath"]))==projection["retainedArchive"]["sourceSHA256"]
 assert {row["module"] for row in prepared["excludedFreshModuleFiles"]}=={"HanlinMiniAppCore"}
 for name in cfg["freshWholeTargets"]:
  assert not (root/"RetainedModules"/(name+".swiftmodule")).exists()
  assert name+".o" not in prepared["retainedObjects"]
 return prepared
if source_prepare:
 assert not prepared_path.exists() and not prepared_path.is_symlink(),"Preserve any previous preparation"
 assert not (root/"RetainedModules").exists() and not (root/"RetainedModules").is_symlink()
 assert not (root/"RetainedOriginalDependencies-112.a").exists() and not (root/"RetainedOriginalDependencies-112.a").is_symlink()
 assert args.prepare_result_sha256 is None,"Preparation never consumes a fabricated successor receipt"
else:
 assert phase_policy["requiredPreparationResult"]=="execution-prepare01/RESULT.json"
 assert re.fullmatch(r"[0-9a-f]{64}",args.prepare_result_sha256 or ""),"An exact accepted preparation receipt hash is required"
 assert args.prepare_result_sha256==cfg["acceptedPreparationResultSHA256"],"Generation requires separately accepted actual preparation"
 preparation_path=root/phase_policy["requiredPreparationResult"]
 assert preparation_path.is_file() and not preparation_path.is_symlink()
 assert sha(preparation_path)==args.prepare_result_sha256
 preparation=json.loads(preparation_path.read_text())
 assert preparation["owner"]==cfg["owner"] and preparation["sourceCommit"]==cfg["sourceCommit"]
 assert preparation["phase"]=="prepare" and preparation["attempt"]=="01"
 assert preparation["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW"
 assert preparation["sourceManifestSHA256"]==cfg["sourceManifestSHA256"] and preparation["fixtureManifestSHA256"]==cfg["fixtureManifestSHA256"]
 assert preparation["originalSourceUnchanged"] is True and preparation["cachedInputsUnchanged"] is True
 assert preparation["sourcePreparation"] is True and preparation["phasePostflightPassed"] is True
 assert preparation["phaseIncrementCapBytes"]==512*1024**2
 assert preparation["guardianExit"]==0 and preparation["ownGroupObserved"]=="ABSENT_ESRCH"
 assert preparation["guardianGroupObserved"]=="ABSENT_ESRCH" and preparation["privateSpecRemoved"] is True
 assert not preparation["errors"] and preparation["nativeTestsExecuted"]==0
 guard=preparation["guardianResult"]
 for key in ("owner","sourceCommit","phase","runUUID"):assert guard[key]==preparation[key],key
 assert guard["childReturnCode"]==0 and guard["status"]=="CHILD_FINISHED_GROUP_ABSENT"
 assert guard["finalGroupState"]=="ABSENT_ESRCH" and guard.get("terminationReason") is None
 assert not guard.get("signals") and not guard.get("error")
 assert sha(prepared_path)==preparation["preparedInputsSHA256"]
 verify_prepared_inputs()
 assert not generation_project.exists() and not generation_project.is_symlink(),"First generated project must be absent"
 generation_preparation_sha=sha(preparation_path);generation_prepared_sha=sha(prepared_path)
phase=root/("execution-"+args.phase+args.attempt);phase.mkdir(exist_ok=False)
child_pgid=None
def probe():
 command=[sys.executable,str(controller/"resource_probe.py"),str(root)]
 if child_pgid is not None:command.append(str(child_pgid))
 p=subprocess.run(command,text=True,capture_output=True,timeout=4)
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
pre=probe()
(phase/"ADMISSION-FIRST.json").write_text(json.dumps({
 "owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":args.phase,
 "attempt":args.attempt,"recordedAtUTC":now(),"sample":pre,
 "peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":cfg["ownAllocationCapBytes"],
 "minimumMarginBytes":4*1024**3
},indent=2)+"\n")
own_cap=cfg["ownAllocationCapBytes"];margin=4*1024**3
phase_baseline_bytes=pre["ownAllocatedBytes"]
phase_increment_bytes=phase_policy["maximumIncrementBytes"]
def remaining_phase_increment(sample):
 return max(0,phase_increment_bytes-max(0,sample["ownAllocatedBytes"]-phase_baseline_bytes))
def verify_phase_growth(sample):
 assert sample["ownAllocatedBytes"]-phase_baseline_bytes<=phase_increment_bytes,"ORIGINAL_PHASE_INCREMENT_CAP"
assert pre["ownAllocatedBytes"]<own_cap
assert pre["freeBytes"] >= remaining_phase_increment(pre)+margin+args.peer_reserve_bytes
assert pre["pressure"]==1,"Measured memory pressure is not normal"
assert pre["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"Insufficient measured available-page estimate"
time.sleep(1)
fresh=probe()
(phase/"ADMISSION-SECOND.json").write_text(json.dumps({
 "owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":args.phase,
 "attempt":args.attempt,"recordedAtUTC":now(),"sample":fresh,
 "peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":cfg["ownAllocationCapBytes"],
 "minimumMarginBytes":4*1024**3
},indent=2)+"\n")
assert fresh["ownAllocatedBytes"]<own_cap
verify_phase_growth(fresh)
assert fresh["freeBytes"] >= remaining_phase_increment(fresh)+margin+args.peer_reserve_bytes
assert fresh["pressure"]==1,"Second admission memory pressure"
assert fresh["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"Second admission available-page estimate"
swap_growth=(fresh["swapouts"]-pre["swapouts"])*fresh["pageSize"]
assert swap_growth<=cfg["maximumNewSwapoutBytes"],"Active swap-out burst exceeds bounded admission"
(phase/"PREFLIGHT.json").write_text(json.dumps({"first":pre,"second":fresh,"swapoutGrowthBytes":swap_growth,"peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":own_cap,"minimumMarginBytes":margin,"sourcePreparation":source_prepare,"projectOnlyGeneration":project_generate,"phaseBaselineBytes":phase_baseline_bytes,"phaseIncrementCapBytes":phase_increment_bytes,"admittedRemainingIncrementBytes":remaining_phase_increment(fresh),"generationPreparationResultSHA256":generation_preparation_sha,"generationPreparedInputsSHA256":generation_prepared_sha},indent=2)+"\n")
if args.phase=="prepare":
 argv=[sys.executable,str(controller/"prepare_native.py")];cwd=root;budget=90
else:
 assert (root/"PREPARED_INPUTS.json").exists()
 argv=["/opt/homebrew/bin/xcodegen","generate","--spec",str(fixture/"host/project.yml"),"--project",str(fixture/"host")];cwd=fixture/"host";budget=30
env=dict(os.environ);env["DEVELOPER_DIR"]="/Applications/Xcode_27.2.app/Contents/Developer";env["SWIFTC_MAXIMUM_DETERMINISM"]="1";env["NSUnbufferedIO"]="YES"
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
    assert measure["ownAllocatedBytes"]<=own_cap,"OWN_ALLOCATION_CAP"
    verify_phase_growth(measure)
    assert measure["freeBytes"]>=remaining_phase_increment(measure)+margin+args.peer_reserve_bytes,"BOUNDED_PHASE_REMAINING_INCREMENT_MARGIN"
    assert measure["freeBytes"]>=margin+args.peer_reserve_bytes,"OS_AND_PEER_MARGIN"
    assert measure["pressure"]==1,"MEMORY_PRESSURE"
    assert measure["availablePagesEstimateBytes"]>=cfg["minimumObservedAvailablePagesEstimateBytes"],"OBSERVED_AVAILABLE_RAM"
    assert measure["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"OWN_GROUP_AND_VERIFIED_COMPILER_RSS_CAP"
    assert (measure["swapouts"]-fresh["swapouts"])*measure["pageSize"]<=cfg["maximumNewSwapoutBytes"],"ACTIVE_SWAPOUT_GROWTH"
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
 if guardian is not None:guardian.poll() # Reap before independent closure observations.
 # Normal EOF/leader termination is never accepted as descendant closure.
 observed=None
 if child_pgid is not None:
  try:os.killpg(child_pgid,0);observed="PRESENT"
  except OSError as e:observed="ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_EPERM" if e.errno==1 else "ERROR_"+str(e.errno)
  if observed!="ABSENT_ESRCH":errors.append("Owned group not proven absent: "+str(observed))
 guardian_group=None
 if guardian is not None:
  try:os.killpg(guardian.pid,0);guardian_group="PRESENT"
  except OSError as e:guardian_group="ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_EPERM" if e.errno==1 else "ERROR_"+str(e.errno)
  if guardian_group!="ABSENT_ESRCH":errors.append("Guardian group not proven absent: "+str(guardian_group))
 workers_closed=args.phase!="build" or bool(result and result.get("compilerWorkers",{}).get("finalStatus")=="NO_OWN_COMPILER_WORKERS" and not result.get("compilerWorkers",{}).get("unknown") and not result.get("compilerWorkers",{}).get("errors") and not result.get("compilerWorkers",{}).get("signals"))
 spec_removed=False
 # An immutable private input must survive any unknown cleanup state.
 if guardian is not None and guardian.returncode is not None and guardian_group=="ABSENT_ESRCH" and observed=="ABSENT_ESRCH" and workers_closed:
  try:specpath.unlink();spec_removed=True
  except BaseException as exc:errors.append("Private environment spec cleanup: "+str(exc))
 else:errors.append("Private environment spec retained: guardian/native/worker closure not proven")
 source_ok=sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
 for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
  p=fixture/row["path"]
  source_ok=source_ok and p.is_relative_to(fixture) and ".." not in p.parts and p.is_file() and not p.is_symlink() and p.stat().st_size==row["bytes"] and p.stat().st_mode & 0o777==int(row["mode"],8) and sha(p)==row["sha256"]
 source_ok=source_ok and sha(fixture/"SOURCE_MANIFEST.json")==cfg["sourceManifestSHA256"]
 cached_ok=False
 try:cached_ok=(root/"PREPARED_INPUTS.json").exists() and verify_cached_inputs()
 except BaseException as exc:errors.append("Cached dependency verification: "+str(exc))
 phase_postflight_ok=False;prepared_sha=None;generation_output_rows=None
 try:
  prepared=verify_prepared_inputs();prepared_sha=sha(prepared_path)
  if project_generate:
   assert sha(root/phase_policy["requiredPreparationResult"])==generation_preparation_sha
   assert prepared_sha==generation_prepared_sha
   assert generation_project.is_dir() and not generation_project.is_symlink()
   expected={"project.pbxproj","project.xcworkspace/contents.xcworkspacedata","xcshareddata/xcschemes/HanlinSchemaQuotaLab.xcscheme"}
   paths=list(generation_project.rglob("*"))
   assert all(not path.is_symlink() for path in paths),"Generated project must not contain links"
   files=[path for path in paths if path.is_file()]
   assert {path.relative_to(generation_project).as_posix() for path in files}==expected
   assert sum(path.stat().st_size for path in files)<=phase_increment_bytes
   generation_output_rows=[{"path":path.relative_to(fixture).as_posix(),"bytes":path.stat().st_size,"sha256":sha(path)} for path in sorted(files)]
  post=probe();resources.append(post)
  assert post["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_ALLOCATION_CAP"
  verify_phase_growth(post)
  assert post["freeBytes"]>=remaining_phase_increment(post)+margin+args.peer_reserve_bytes,"POSTFLIGHT_PHASE_MARGIN"
  assert post["pressure"]==1,"POSTFLIGHT_MEMORY_PRESSURE"
  assert post["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"POSTFLIGHT_AVAILABLE_RAM"
  assert post["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"POSTFLIGHT_OWN_RSS_CAP"
  assert (post["swapouts"]-fresh["swapouts"])*post["pageSize"]<=cfg["maximumNewSwapoutBytes"],"POSTFLIGHT_SWAPOUT_GROWTH"
  phase_postflight_ok=True
 except BaseException as exc:errors.append("Original source preparation/generation postflight: "+type(exc).__name__+": "+str(exc))
 final={"attempt":args.attempt,"externalLookupIdentitySHA256":sha(fixture/"provenance/EXTERNAL_LOOKUP_IDENTITY.json"),"sourceManifestSHA256":sha(fixture/"SOURCE_MANIFEST.json"),"cachedInputsUnchanged":cached_ok,"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"fixtureManifestSHA256":cfg["fixtureManifestSHA256"],"phase":args.phase,"runUUID":run,"argv":argv,"taskLocalEnvironment":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SWIFTC_MAXIMUM_DETERMINISM":"1","NSUnbufferedIO":"YES"},"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"guardianExit":guardian.returncode if guardian else None,"guardianResult":result,"ownGroupObserved":observed,"guardianGroupObserved":guardian_group,"privateSpecRemoved":spec_removed,"sourcePreparation":source_prepare,"projectOnlyGeneration":project_generate,"phaseBaselineBytes":phase_baseline_bytes,"phaseIncrementCapBytes":phase_increment_bytes,"phasePostflightPassed":phase_postflight_ok,"preparedInputsSHA256":prepared_sha,"generationPreparationResultSHA256":generation_preparation_sha,"generationPreparedInputsSHA256":generation_prepared_sha,"generatedProjectFiles":generation_output_rows,"events":records,"resourceSamples":resources,"errors":errors,"originalSourceUnchanged":source_ok,"nativeTestsExecuted":0,"productCompilerInvocations":0,"growthGuardIsSampledNotFilesystemQuota":True}
 final["status"]="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" if guardian and guardian.returncode==0 and result and result.get("childReturnCode")==0 and result.get("status")=="CHILD_FINISHED_GROUP_ABSENT" and result.get("finalGroupState")=="ABSENT_ESRCH" and result.get("terminationReason") is None and not result.get("signals") and not result.get("error") and (args.phase!="build" or (result.get("compilerWorkers",{}).get("finalStatus")=="NO_OWN_COMPILER_WORKERS" and not result.get("compilerWorkers",{}).get("unknown") and not result.get("compilerWorkers",{}).get("errors") and not result.get("compilerWorkers",{}).get("signals"))) and observed=="ABSENT_ESRCH" and guardian_group=="ABSENT_ESRCH" and spec_removed and source_ok and cached_ok and phase_postflight_ok and not errors else "PHASE_FAILED_OR_BLOCKED"
 (phase/"RESULT.json").write_text(json.dumps(final,indent=2)+"\n")
 print(json.dumps({"phase":args.phase,"status":final["status"],"resultPath":str(phase/"RESULT.json"),"resultSHA256":sha(phase/"RESULT.json"),"guardianResult":result,"errors":errors}),flush=True)
sys.exit(0 if final["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" else 1)
