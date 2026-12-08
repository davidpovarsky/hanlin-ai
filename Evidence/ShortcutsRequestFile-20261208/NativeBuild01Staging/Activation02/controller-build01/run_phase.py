"""Frozen original component gate; explicit one-shot phases, no implicit simulator use."""
from pathlib import Path
import os,sys,json,time,uuid,subprocess,selectors,signal,re,hashlib,argparse,datetime
root=Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
controller=root/"controller-build01";fixture=root/"fixture"
cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument("--phase",choices=["build"],required=True);ap.add_argument("--peer-reserve-bytes",type=int,required=True);ap.add_argument("--device-id")
ap.add_argument("--attempt",choices=["01"],default="01")
ap.add_argument("--prepare-result-sha256",required=True)
ap.add_argument("--generation-result-sha256",required=True)
args=ap.parse_args()
assert (args.phase,args.attempt)==("build","01"),"Only build01 is in this controller scope"
assert cfg["nativeBuildAuthorized"] is True,"Source-only build proposal remains unadmitted"
assert cfg["sourceCommit"]=="af437518b474f38bacec7325d0fc888d1b79483c" and cfg["owner"]=="/root/miniapps_share"
assert args.peer_reserve_bytes>=cfg["minimumPeerReserveBytes"]
for row in cfg["controllerFiles"]:
 assert sha(controller/row["path"])==row["sha256"],row["path"]
assert sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
 p=fixture/row["path"];assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"],row["path"]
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
metadata_prepare=args.phase=="prepare" and args.attempt=="04"
project_generate=args.phase=="generate" and args.attempt=="01"
if args.phase=="generate":assert project_generate,"Only the reviewed first project-generation attempt is admitted"
component_build=args.phase=="build" and args.attempt=="01"
metadata_policy=cfg.get("metadataOnlyPreparation") if metadata_prepare or project_generate or component_build else None
generation_policy=cfg.get("projectOnlyGeneration") if project_generate else None
build_policy=cfg.get("componentBuild") if component_build else None
generation_project=fixture/"host/HanlinRequestFileLab.xcodeproj"
def verify_existing_prepare_copies():
 if not (metadata_prepare or project_generate or component_build):return True
 assert metadata_policy["phase"]=="prepare" and metadata_policy["attempt"]=="04"
 assert metadata_policy["maximumIncrementBytes"]==16*1024**2
 inventory_path=root/metadata_policy["inventoryPath"]
 assert not inventory_path.is_symlink() and sha(inventory_path)==metadata_policy["inventorySHA256"]
 inventory=json.loads(inventory_path.read_text())
 assert inventory["sourceCommit"]==cfg["sourceCommit"] and inventory["owner"]==cfg["owner"]
 assert inventory["nativePrepareStarted"] is False and inventory["newCopyBytesRequired"]==0
 rows=inventory["records"]
 assert len(rows)==metadata_policy["expectedFiles"]==353
 assert sum(row["bytes"] for row in rows)==metadata_policy["expectedExistingBytes"]==102045596
 assert len({row["destination"] for row in rows})==len(rows)
 for row in rows:
  assert row["state"]=="EXISTING_BYTE_MODE_IDENTICAL" and row["destinationExists"] is True
  destination=Path(row["destination"]);source=Path(row["source"])
  assert destination.is_relative_to(root) and ".." not in destination.parts
  for path in (source,destination):
   assert path.is_file() and not path.is_symlink() and path.stat().st_size==row["bytes"]
   assert path.stat().st_mode & 0o777==row["sourceMode"]
   assert sha(path)==row["sha256"]
 return True
assert verify_existing_prepare_copies(),"Prepared copy inventory changed; no metadata-only admission"
generation_preparation_sha=None;generation_prepared_sha=None
build_generation_sha=None;build_project_rows=None
if project_generate or component_build:
 if project_generate:
  assert generation_policy["phase"]=="generate" and generation_policy["attempt"]=="01"
  assert generation_policy["maximumIncrementBytes"]==16*1024**2
  required_preparation_result=generation_policy["requiredPreparationResult"]
 else:
  assert build_policy["phase"]=="build" and build_policy["attempt"]=="01"
  assert build_policy["maximumIncrementBytes"]==3*1024**3//2
  assert args.prepare_result_sha256==build_policy["preparationResultSHA256"]
  required_preparation_result=build_policy["requiredPreparationResult"]
 assert required_preparation_result=="execution-prepare04/RESULT.json"
 assert re.fullmatch(r"[0-9a-f]{64}",args.prepare_result_sha256 or ""),"An exact accepted preparation receipt hash is required"
 preparation_path=root/required_preparation_result
 assert preparation_path.is_file() and not preparation_path.is_symlink()
 assert sha(preparation_path)==args.prepare_result_sha256,"Preparation receipt changed"
 preparation=json.loads(preparation_path.read_text())
 assert preparation["owner"]==cfg["owner"] and preparation["sourceCommit"]==cfg["sourceCommit"]
 assert preparation["phase"]=="prepare" and preparation["attempt"]=="04"
 assert preparation["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW"
 assert preparation["sourceManifestSHA256"]==cfg["sourceManifestSHA256"]
 assert preparation["fixtureManifestSHA256"]==cfg["fixtureManifestSHA256"]
 assert preparation["originalSourceUnchanged"] is True and preparation["cachedInputsUnchanged"] is True
 assert preparation["metadataOnlyPreparation"] is True and preparation["metadataPostflightPassed"] is True
 assert preparation["metadataIncrementCapBytes"]==16*1024**2 and preparation["metadataReusedCopyCount"]==353
 assert preparation["guardianExit"]==0 and preparation["ownGroupObserved"]=="ABSENT_ESRCH"
 assert preparation["guardianGroupObserved"]=="ABSENT_ESRCH" and preparation["privateSpecRemoved"] is True
 assert not preparation["errors"]
 guard=preparation["guardianResult"]
 for key in ("owner","sourceCommit","phase","runUUID"):assert guard[key]==preparation[key],key
 assert guard["childReturnCode"]==0 and guard["status"]=="CHILD_FINISHED_GROUP_ABSENT"
 assert guard["finalGroupState"]=="ABSENT_ESRCH" and guard.get("terminationReason") is None
 assert not guard.get("signals") and not guard.get("error")
 prepared_path=root/"PREPARED_INPUTS.json"
 assert prepared_path.is_file() and not prepared_path.is_symlink()
 assert sha(prepared_path)==preparation["metadataPreparedInputsSHA256"]
 prepared=json.loads(prepared_path.read_text())
 assert prepared["status"]=="EXACT_SOURCE_AND_CACHED_INPUTS_PREPARED_NO_NATIVE_COMPILER"
 assert prepared["sourceCommit"]==cfg["sourceCommit"] and prepared["producerSourceCommit"]==cfg["producerSourceCommit"]
 assert prepared["sourceManifestSHA256"]==cfg["sourceManifestSHA256"]
 assert prepared["fixtureManifestSHA256"]==cfg["fixtureManifestSHA256"]
 assert prepared["freshOriginalSwiftFiles"]==87 and prepared["sourceOriginalSwiftFilesPresent"]==147
 assert len(prepared["reusedInputFiles"])==32 and len(prepared["copyActions"])==353
 if project_generate:assert not generation_project.exists() and not generation_project.is_symlink(),"First generated project must be absent"
 generation_preparation_sha=sha(preparation_path);generation_prepared_sha=sha(prepared_path)
if component_build:
 assert generation_prepared_sha==build_policy["preparedInputsSHA256"]
 assert re.fullmatch(r"[0-9a-f]{64}",args.generation_result_sha256)
 assert args.generation_result_sha256==build_policy["generationResultSHA256"]
 generation_path=root/build_policy["requiredGenerationResult"]
 assert build_policy["requiredGenerationResult"]=="execution-generate01/RESULT.json"
 assert generation_path.is_file() and not generation_path.is_symlink()
 assert sha(generation_path)==args.generation_result_sha256
 generation=json.loads(generation_path.read_text())
 assert generation["owner"]==cfg["owner"] and generation["sourceCommit"]==cfg["sourceCommit"]
 assert generation["phase"]=="generate" and generation["attempt"]=="01"
 assert generation["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW"
 assert generation["sourceManifestSHA256"]==cfg["sourceManifestSHA256"]
 assert generation["fixtureManifestSHA256"]==cfg["fixtureManifestSHA256"]
 assert generation["originalSourceUnchanged"] is True and generation["cachedInputsUnchanged"] is True
 assert generation["projectOnlyGeneration"] is True and generation["generationPostflightPassed"] is True
 assert generation["generationIncrementCapBytes"]==16*1024**2
 assert generation["generationPreparationResultSHA256"]==generation_preparation_sha
 assert generation["generationPreparedInputsSHA256"]==generation_prepared_sha
 assert generation["guardianExit"]==0 and generation["ownGroupObserved"]=="ABSENT_ESRCH"
 assert generation["guardianGroupObserved"]=="ABSENT_ESRCH" and generation["privateSpecRemoved"] is True
 assert not generation["errors"] and generation["nativeTestsExecuted"]==0
 guard=generation["guardianResult"]
 for key in ("owner","sourceCommit","phase","runUUID"):assert guard[key]==generation[key],key
 assert guard["childReturnCode"]==0 and guard["status"]=="CHILD_FINISHED_GROUP_ABSENT"
 assert guard["finalGroupState"]=="ABSENT_ESRCH" and guard.get("terminationReason") is None
 assert not guard.get("signals") and not guard.get("error")
 assert generation["generatedProjectFiles"]==build_policy["generatedProjectFiles"]
 build_generation_sha=sha(generation_path);build_project_rows=generation["generatedProjectFiles"]
 prepared_derived=root/"xcode-derived"
 assert prepared_derived.is_dir() and not prepared_derived.is_symlink(),"Original prepare-derived directory must remain"
 expected_derived_dirs={"Build","Build/Products","Build/Products/Debug-iphonesimulator"}
 derived_entries=list(prepared_derived.rglob("*"))
 assert {path.relative_to(prepared_derived).as_posix() for path in derived_entries}==expected_derived_dirs,"Only the original empty prepared derived skeleton is allowed"
 assert all(path.is_dir() and not path.is_symlink() for path in derived_entries),"No prior build files or links in prepared derived skeleton"
def verify_build_inputs():
 if not component_build:return True
 assert verify_existing_prepare_copies()
 assert sha(root/build_policy["requiredPreparationResult"])==generation_preparation_sha
 assert sha(root/"PREPARED_INPUTS.json")==generation_prepared_sha
 assert sha(root/build_policy["requiredGenerationResult"])==build_generation_sha
 assert generation_project.is_dir() and not generation_project.is_symlink()
 paths=list(generation_project.rglob("*"))
 assert all(not path.is_symlink() for path in paths),"Generated project must not contain links"
 files=[path for path in paths if path.is_file()]
 assert {path.relative_to(fixture).as_posix() for path in files}=={row["path"] for row in build_project_rows}
 for row in build_project_rows:
  path=fixture/row["path"]
  assert path.is_relative_to(generation_project) and ".." not in path.parts
  assert path.stat().st_size==row["bytes"] and sha(path)==row["sha256"]
 return True
assert verify_build_inputs()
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
metadata_baseline_bytes=pre["ownAllocatedBytes"] if metadata_prepare else None
metadata_increment_bytes=metadata_policy["maximumIncrementBytes"] if metadata_prepare else None
generation_baseline_bytes=pre["ownAllocatedBytes"] if project_generate else None
generation_increment_bytes=generation_policy["maximumIncrementBytes"] if project_generate else None
build_baseline_bytes=pre["ownAllocatedBytes"] if component_build else None
build_increment_bytes=build_policy["maximumIncrementBytes"] if component_build else None
def remaining_phase_increment(sample):
 if component_build:return max(0,build_increment_bytes-max(0,sample["ownAllocatedBytes"]-build_baseline_bytes))
 if project_generate:return max(0,generation_increment_bytes-max(0,sample["ownAllocatedBytes"]-generation_baseline_bytes))
 if not metadata_prepare:return own_cap-sample["ownAllocatedBytes"]
 return max(0,metadata_increment_bytes-max(0,sample["ownAllocatedBytes"]-metadata_baseline_bytes))
def verify_metadata_growth(sample):
 if metadata_prepare:assert sample["ownAllocatedBytes"]-metadata_baseline_bytes<=metadata_increment_bytes,"METADATA_PREPARE_16_MIB_GROWTH_CAP"
 if project_generate:assert sample["ownAllocatedBytes"]-generation_baseline_bytes<=generation_increment_bytes,"PROJECT_GENERATE_16_MIB_GROWTH_CAP"
 if component_build:assert sample["ownAllocatedBytes"]-build_baseline_bytes<=build_increment_bytes,"COMPONENT_BUILD_INCREMENT_CAP"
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
verify_metadata_growth(fresh)
assert fresh["freeBytes"] >= remaining_phase_increment(fresh)+margin+args.peer_reserve_bytes
assert fresh["pressure"]==1,"Second admission memory pressure"
assert fresh["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"Second admission available-page estimate"
swap_growth=(fresh["swapouts"]-pre["swapouts"])*fresh["pageSize"]
assert swap_growth<=64*1024**2,"Active swap-out burst exceeds bounded admission"
(phase/"PREFLIGHT.json").write_text(json.dumps({"first":pre,"second":fresh,"swapoutGrowthBytes":swap_growth,"peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":own_cap,"minimumMarginBytes":margin,"metadataOnlyPreparation":metadata_prepare,"metadataBaselineBytes":metadata_baseline_bytes,"metadataIncrementCapBytes":metadata_increment_bytes,"admittedRemainingIncrementBytes":remaining_phase_increment(fresh),"projectOnlyGeneration":project_generate,"generationBaselineBytes":generation_baseline_bytes,"generationIncrementCapBytes":generation_increment_bytes,"generationPreparationResultSHA256":generation_preparation_sha,"generationPreparedInputsSHA256":generation_prepared_sha,"componentBuild":component_build,"buildBaselineBytes":build_baseline_bytes,"buildIncrementCapBytes":build_increment_bytes,"buildGenerationResultSHA256":build_generation_sha},indent=2)+"\n")
xcode="/Applications/Xcode_27.2.app/Contents/Developer/usr/bin/xcodebuild"
common=[xcode,"-project",str(fixture/"host/HanlinRequestFileLab.xcodeproj"),"-scheme","HanlinRequestFileLab","-configuration","Debug","-derivedDataPath",str(root/"xcode-derived"),"-disableAutomaticPackageResolution","-skipPackageUpdates","-jobs","1","CODE_SIGNING_ALLOWED=NO","ENABLE_TESTABILITY=YES","COMPILER_INDEX_STORE_ENABLE=NO","LD_GENERATE_MAP_FILE=YES","ARCHS=arm64"]
if args.phase=="prepare":argv=[sys.executable,str(controller/"prepare_native.py")];cwd=root;budget=90
elif args.phase=="generate":
 assert (root/"PREPARED_INPUTS.json").exists()
 argv=["/opt/homebrew/bin/xcodegen","generate","--spec",str(fixture/"host/project.yml"),"--project",str(fixture/"host")];cwd=fixture/"host";budget=30
elif args.phase=="build":
 assert cfg["nativeBuildAuthorized"] is True,"Native build remains unadmitted"
 assert (root/"PREPARED_INPUTS.json").exists() and (fixture/"host/HanlinRequestFileLab.xcodeproj").exists()
 argv=[common[0],"build-for-testing",*common[1:],"-sdk","iphonesimulator","-destination","generic/platform=iOS Simulator","-resultBundlePath",str(phase/"Build.xcresult")];cwd=fixture/"host";budget=600
else:
 assert cfg["nativeBuildAuthorized"] is True,"Native test remains unadmitted"
 assert args.device_id,"No implicit device ownership"
 lease=json.loads((root/"DEVICE_HANDOFF.json").read_text())
 assert lease["owner"]==cfg["owner"] and lease["deviceID"]==args.device_id and lease["approved"] is True
 assert lease.get("postTestLifecycleApproved") is True,"No test phase until explicit own test-host termination/retention review"
 gate=json.loads((root/"BUILD_ADMISSION.json").read_text())
 assert gate["sourceCommit"]==cfg["sourceCommit"] and gate["packageIdentitiesVerified"] and gate["singleImageLinkMapsVerified"] and gate["resourcesVerified"]
 argv=[common[0],"test-without-building",*common[1:],"-destination","platform=iOS Simulator,id="+args.device_id,"-resultBundlePath",str(phase/"Tests.xcresult"),"-parallel-testing-enabled","NO","-maximum-concurrent-test-simulator-destinations","1","-only-testing:HanlinScriptExtensionsTests/HanlinSharedMiniAppRequestFileTests"];cwd=fixture/"host";budget=240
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
    verify_metadata_growth(measure)
    if metadata_prepare or project_generate or component_build:assert measure["freeBytes"]>=remaining_phase_increment(measure)+margin+args.peer_reserve_bytes,"BOUNDED_PHASE_REMAINING_INCREMENT_MARGIN"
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
  p=fixture/row["path"];source_ok=source_ok and sha(p)==row["sha256"]
 cached_ok=False
 try:cached_ok=(root/"PREPARED_INPUTS.json").exists() and verify_cached_inputs()
 except BaseException as exc:errors.append("Cached dependency verification: "+str(exc))
 metadata_postflight_ok=not metadata_prepare
 metadata_prepared_sha=None;metadata_reused_copy_count=None
 if metadata_prepare:
  try:
   assert verify_existing_prepare_copies()
   inventory=json.loads((root/metadata_policy["inventoryPath"]).read_text())
   expected={row["destination"]:row["sha256"] for row in inventory["records"]}
   prepared_path=root/"PREPARED_INPUTS.json"
   prepared=json.loads(prepared_path.read_text())
   actions=prepared["copyActions"]
   assert len(actions)==len(expected)==353
   assert {row["path"] for row in actions}==set(expected)
   for action in actions:
    assert action["action"]=="REUSED_EXISTING_IDENTICAL","Unexpected artifact copy in metadata-only phase"
    assert action["sha256"]==expected[action["path"]]
   metadata_prepared_sha=sha(prepared_path);metadata_reused_copy_count=len(actions)
   post=probe();resources.append(post)
   assert post["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_ALLOCATION_CAP"
   verify_metadata_growth(post)
   assert post["freeBytes"]>=remaining_phase_increment(post)+margin+args.peer_reserve_bytes,"POSTFLIGHT_METADATA_MARGIN"
   assert post["pressure"]==1,"POSTFLIGHT_MEMORY_PRESSURE"
   assert post["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"POSTFLIGHT_AVAILABLE_RAM"
   assert post["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"POSTFLIGHT_OWN_RSS_CAP"
   assert (post["swapouts"]-fresh["swapouts"])*post["pageSize"]<=64*1024**2,"POSTFLIGHT_SWAPOUT_GROWTH"
   metadata_postflight_ok=True
  except BaseException as exc:errors.append("Metadata preparation postflight: "+type(exc).__name__+": "+str(exc))
 generation_postflight_ok=not project_generate
 generation_output_rows=None
 if project_generate:
  try:
   assert verify_existing_prepare_copies()
   assert sha(root/generation_policy["requiredPreparationResult"])==generation_preparation_sha
   assert sha(root/"PREPARED_INPUTS.json")==generation_prepared_sha
   assert generation_project.is_dir() and not generation_project.is_symlink()
   expected={"project.pbxproj","project.xcworkspace/contents.xcworkspacedata","xcshareddata/xcschemes/HanlinRequestFileLab.xcscheme"}
   paths=list(generation_project.rglob("*"))
   assert all(not path.is_symlink() for path in paths),"Generated project must not contain links"
   files=[path for path in paths if path.is_file()]
   assert {path.relative_to(generation_project).as_posix() for path in files}==expected,"Unexpected generated project file set"
   assert sum(path.stat().st_size for path in files)<=generation_increment_bytes,"Generated files exceed the phase budget"
   generation_output_rows=[{"path":path.relative_to(fixture).as_posix(),"bytes":path.stat().st_size,"sha256":sha(path)} for path in sorted(files)]
   post=probe();resources.append(post)
   assert post["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_ALLOCATION_CAP"
   verify_metadata_growth(post)
   assert post["freeBytes"]>=remaining_phase_increment(post)+margin+args.peer_reserve_bytes,"POSTFLIGHT_GENERATION_MARGIN"
   assert post["pressure"]==1,"POSTFLIGHT_MEMORY_PRESSURE"
   assert post["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"POSTFLIGHT_AVAILABLE_RAM"
   assert post["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"POSTFLIGHT_OWN_RSS_CAP"
   assert (post["swapouts"]-fresh["swapouts"])*post["pageSize"]<=64*1024**2,"POSTFLIGHT_SWAPOUT_GROWTH"
   generation_postflight_ok=True
  except BaseException as exc:errors.append("Project generation postflight: "+type(exc).__name__+": "+str(exc))
 build_postflight_ok=not component_build
 if component_build:
  try:
   assert verify_build_inputs()
   post=probe();resources.append(post)
   assert post["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_ALLOCATION_CAP"
   verify_metadata_growth(post)
   assert post["freeBytes"]>=remaining_phase_increment(post)+margin+args.peer_reserve_bytes,"POSTFLIGHT_BUILD_MARGIN"
   assert post["pressure"]==1,"POSTFLIGHT_MEMORY_PRESSURE"
   assert post["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"POSTFLIGHT_AVAILABLE_RAM"
   assert post["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"POSTFLIGHT_OWN_RSS_CAP"
   assert (post["swapouts"]-fresh["swapouts"])*post["pageSize"]<=64*1024**2,"POSTFLIGHT_SWAPOUT_GROWTH"
   build_postflight_ok=True
  except BaseException as exc:errors.append("Component build postflight: "+type(exc).__name__+": "+str(exc))
 final={"attempt":args.attempt,"externalLookupIdentitySHA256":sha(fixture/"provenance/EXTERNAL_LOOKUP_IDENTITY.json"),"sourceManifestSHA256":sha(fixture/"SOURCE_MANIFEST.json"),"cachedInputsUnchanged":cached_ok,"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"fixtureManifestSHA256":cfg["fixtureManifestSHA256"],"phase":args.phase,"runUUID":run,"argv":argv,"taskLocalEnvironment":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SWIFTC_MAXIMUM_DETERMINISM":"1","NSUnbufferedIO":"YES"},"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"guardianExit":guardian.returncode if guardian else None,"guardianResult":result,"ownGroupObserved":observed,"guardianGroupObserved":guardian_group,"privateSpecRemoved":spec_removed,"metadataOnlyPreparation":metadata_prepare,"metadataBaselineBytes":metadata_baseline_bytes,"metadataIncrementCapBytes":metadata_increment_bytes,"metadataPostflightPassed":metadata_postflight_ok,"metadataPreparedInputsSHA256":metadata_prepared_sha,"metadataReusedCopyCount":metadata_reused_copy_count,"projectOnlyGeneration":project_generate,"generationBaselineBytes":generation_baseline_bytes,"generationIncrementCapBytes":generation_increment_bytes,"generationPreparationResultSHA256":generation_preparation_sha,"generationPreparedInputsSHA256":generation_prepared_sha,"generationPostflightPassed":generation_postflight_ok,"generatedProjectFiles":generation_output_rows,"componentBuild":component_build,"buildBaselineBytes":build_baseline_bytes,"buildIncrementCapBytes":build_increment_bytes,"buildGenerationResultSHA256":build_generation_sha,"buildProjectFiles":build_project_rows,"buildPostflightPassed":build_postflight_ok,"events":records,"resourceSamples":resources,"errors":errors,"originalSourceUnchanged":source_ok,"nativeTestsExecuted":"NOT_YET_RECONCILED" if args.phase=="test" else 0}
 final["status"]="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" if guardian and guardian.returncode==0 and result and result.get("childReturnCode")==0 and result.get("status")=="CHILD_FINISHED_GROUP_ABSENT" and result.get("finalGroupState")=="ABSENT_ESRCH" and result.get("terminationReason") is None and not result.get("signals") and not result.get("error") and (args.phase!="build" or (result.get("compilerWorkers",{}).get("finalStatus")=="NO_OWN_COMPILER_WORKERS" and not result.get("compilerWorkers",{}).get("unknown") and not result.get("compilerWorkers",{}).get("errors") and not result.get("compilerWorkers",{}).get("signals"))) and observed=="ABSENT_ESRCH" and guardian_group=="ABSENT_ESRCH" and spec_removed and source_ok and cached_ok and metadata_postflight_ok and generation_postflight_ok and build_postflight_ok and not errors else "PHASE_FAILED_OR_BLOCKED"
 (phase/"RESULT.json").write_text(json.dumps(final,indent=2)+"\n")
 print(json.dumps({"phase":args.phase,"status":final["status"],"resultPath":str(phase/"RESULT.json"),"resultSHA256":sha(phase/"RESULT.json"),"guardianResult":result,"errors":errors}),flush=True)
sys.exit(0 if final["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" else 1)
