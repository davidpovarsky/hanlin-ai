from pathlib import Path
import argparse,ast,base64,datetime,errno,hashlib,json,os,re,selectors,subprocess,sys,time,types,uuid
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
controller=root/"controller-existing-device-readiness02"
bootstrap_cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument("--phase",choices=["device-readiness"],required=True);ap.add_argument("--peer-reserve-bytes",type=int,required=True);ap.add_argument("--root-admission-sha256",required=True)
args=ap.parse_args();run=str(uuid.uuid4())
assert bootstrap_cfg["deviceReadinessAuthorized"] is True
assert bootstrap_cfg["rootAdmissionSHA256"]==args.root_admission_sha256 and re.fullmatch(r"[0-9a-f]{64}",args.root_admission_sha256)
assert args.peer_reserve_bytes>=bootstrap_cfg["minimumPeerReserveBytes"]
assert bootstrap_cfg["owner"]=="/root/presentation_sdk" and bootstrap_cfg["sourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727"
for row in bootstrap_cfg["controllerFiles"]:
 p=controller/row["path"];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row["bytes"] and sha(p)==row["sha256"]
prior=root/"controller-runtime-packaging03-build"
original=root/"controller-test-packaging03-source01"
assert sha(original/"run_phase.py")=="d497913bcd5ff2f4b6476b741f9f1a6f31e3e11b7be27e7caa0194b254244db6"
assert sha(original/"RUN_CONFIG.json")=="9e968ae76918ecadad4e5587a7dece18e9575b837aa7b8a9d97984296bedc5b9"
cfg=json.loads((original/"RUN_CONFIG.json").read_text())
decoded={"run_phase.py":(original/"run_phase.py").read_bytes()}
fixture=root/"fixture-runtime-packaging03"
locked_paths=[root/"PACKAGING03-LIFECYCLE-ADMISSION.json",root/"PACKAGING03-DEVICE-HANDOFF.json",root/"execution-test-packaging03-01"]
for row in bootstrap_cfg["historicalEvidence"]:
 p=root/row["path"];assert p.is_file() and not p.is_symlink() and sha(p)==row["sha256"]
phase=root/"dedicated-device-readiness02"
assert not phase.exists() and not phase.is_symlink()
ownership_path=root/bootstrap_cfg["existingOwnershipPath"]
assert ownership_path==root/"dedicated-device-bootstrap01/CREATED-DEVICE.json"
assert ownership_path.is_file() and not ownership_path.is_symlink()
assert sha(ownership_path)==bootstrap_cfg["existingOwnershipSHA256"]=="531536f1fe9e71a95dee162455becdbea23a3f905e7d92b2f3ae8db2c83e9804"
owned=json.loads(ownership_path.read_text())
assert owned["owner"]==bootstrap_cfg["owner"] and owned["sourceCommit"]==bootstrap_cfg["sourceCommit"]
assert owned["udid"]==bootstrap_cfg["existingDeviceID"]=="F240BF28-7B1A-45F1-9388-4D3065E2E15B"
assert owned["name"]==bootstrap_cfg["deviceName"] and owned["deviceType"]==bootstrap_cfg["deviceType"] and owned["runtime"]==bootstrap_cfg["runtime"]
assert owned["createGroupState"]=="ABSENT_ESRCH" and owned["oldDeviceAcceptanceInherited"] is False
def source_fences():
    assert sha(fixture/'FIXTURE_COMPLETE_MANIFEST.json')==cfg['fixtureManifestSHA256']
    rows=json.loads((fixture/'FIXTURE_COMPLETE_MANIFEST.json').read_text())['files']
    assert len(rows)==175
    original_stage=root/'STAGE-RUNTIME-PACKAGING03.json'
    assert sha(original_stage)=='4ae88a0615133691b1a2f2f69eed4db87fe78d8602c62cf56904b7738bd71f7b'
    original_rows=json.loads(original_stage.read_text())['fixturePayloads']
    mode_rows={item['path']:item for item in original_rows}
    assert len(original_rows)==len(mode_rows)==175 and set(mode_rows)=={item['path'] for item in rows}
    for row in rows:
        mode_source=mode_rows[row['path']]
        assert mode_source['bytes']==row['bytes'] and mode_source['sha256']==row['sha256']
        assert type(mode_source['mode']) is int
        p=fixture/row['path']
        assert p.is_file() and not p.is_symlink()
        assert p.stat().st_size==row['bytes'] and p.stat().st_mode&0o777==mode_source['mode'] and sha(p)==row['sha256'],row['path']
    names={'verify_lookup_inputs','verify_cached_inputs','verify_original_products','verify_signed_runtime_products'}
    selected=[n for n in ast.parse(decoded['run_phase.py']).body if isinstance(n,ast.FunctionDef) and n.name in names]
    assert len(selected)==4
    ns={'root':root,'controller':prior,'fixture':fixture,'cfg':cfg,'Path':Path,'json':json,'hashlib':hashlib,'sha':sha,'re':re,'uuid':uuid,
        'args':types.SimpleNamespace(phase='test'),'selected_run_path':None}
    exec(compile(ast.Module(body=selected,type_ignores=[]),'<reviewed-original-input-fences-only>','exec'),ns)
    assert ns['verify_cached_inputs']() and ns['verify_original_products']() and ns['verify_signed_runtime_products']()
    assert sha(prior/'run_phase.py')=='4c2cf4f75c690fa6bf11699576abb1f276d6e9c47728ef5cd9865ed38a6a93f7'
    assert sha(prior/'RUN_CONFIG.json')=='cde1d03e60b484c9453057f8e67948c688c773f900b357cc7dc6fa0aefc483cd'
    assert all(not p.exists() and not p.is_symlink() for p in locked_paths),'Stage-only must not admit or invoke test lifecycle'
source_fences()
phase.mkdir()
child_pgid=None;created_event={"deviceID":owned["udid"],"ownershipSHA256":bootstrap_cfg["existingOwnershipSHA256"]};owned_event_received=False
probe_sequence=0
probe_diagnostic_files=[]
PROBE_DIAGNOSTIC_WRAPPER='import faulthandler,json,os,runpy,sys,time\nprobe=sys.argv[1]\nsys.argv=sys.argv[1:]\nsys.path.insert(0,os.path.dirname(probe))\nprint(json.dumps({"diagnostic":"START","pid":os.getpid(),"pgid":os.getpgrp(),"clock":time.clock_gettime(time.CLOCK_MONOTONIC)}),file=sys.stderr,flush=True)\nfaulthandler.dump_traceback_later(3,repeat=False,file=sys.stderr)\ntry:runpy.run_path(probe,run_name="__main__")\nfinally:\n faulthandler.cancel_dump_traceback_later()\n print(json.dumps({"diagnostic":"END","clock":time.clock_gettime(time.CLOCK_MONOTONIC)}),file=sys.stderr,flush=True)\n'
def probe():
 global probe_sequence
 probe_sequence+=1
 original_command=[sys.executable,str(controller/"resource_probe.py"),str(root),str(child_pgid) if child_pgid is not None else "none"]
 if created_event is not None:original_command.extend([created_event["deviceID"],created_event["ownershipSHA256"]])
 command=[sys.executable,"-c",PROBE_DIAGNOSTIC_WRAPPER,*original_command[1:]]
 started=clock()
 diagnostic={"owner":bootstrap_cfg["owner"],"runUUID":run,"sequence":probe_sequence,"startedAtUTC":now(),"startedClock":started,"originalProbeArgv":original_command,"actualWrapperArgv":command,"observedTargetGroup":child_pgid,"originalProbeSHA256":"5e2c0d410c285ce18b481a9bbc5ec8d85421cd746d655ea192e6dc87c10d4cd7","wrapperSHA256":hashlib.sha256(PROBE_DIAGNOSTIC_WRAPPER.encode()).hexdigest(),"outerBoundSeconds":4,"faulthandlerAfterSeconds":3,"partialOutputIsAdmissionSample":False,"status":"STARTED"}
 def captured(value):
  if isinstance(value,bytes):return {"type":"bytes","bytes":len(value),"base64":base64.b64encode(value).decode("ascii")}
  if isinstance(value,str):return {"type":"str","text":value}
  if value is None:return {"type":"NoneType","value":None}
  return {"type":type(value).__name__,"repr":repr(value)}
 try:
  p=subprocess.run(command,text=True,capture_output=True,timeout=4)
  diagnostic.update(returnCode=p.returncode,stdout=captured(p.stdout),stderr=captured(p.stderr),status="COMPLETED")
  assert p.returncode==0,p.stderr
  return json.loads(p.stdout)
 except subprocess.TimeoutExpired as exc:
  diagnostic.update(status="ORIGINAL_PROBE_OUTER_TIMEOUT",exceptionType=type(exc).__name__,exceptionMessage=str(exc),timeoutSeconds=exc.timeout,stdout=captured(exc.stdout),stderr=captured(exc.stderr))
  raise
 except BaseException as exc:
  diagnostic.update(status="ORIGINAL_PROBE_FAILED",exceptionType=type(exc).__name__,exceptionMessage=str(exc))
  raise
 finally:
  diagnostic.update(finishedAtUTC=now(),finishedClock=clock(),elapsedSeconds=clock()-started)
  path=phase/("PROBE-DIAGNOSTIC-%03d.json"%probe_sequence)
  raw=(json.dumps(diagnostic,indent=2)+"\n").encode()
  with path.open("xb") as handle:handle.write(raw)
  probe_diagnostic_files.append({"path":path.name,"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()})
pre=probe()
(phase/"RESOURCE-ADMISSION-FIRST.json").write_text(json.dumps(pre,indent=2)+"\n")
own_cap=cfg["ownAllocationCapBytes"];margin=cfg["osPeerDiskMarginBytes"];device_cap=bootstrap_cfg["deviceGrowthCapBytes"];device_baseline=pre["deviceAllocatedBytes"];metadata_cap=bootstrap_cfg["metadataIncrementCapBytes"]
def budget_gate(sample,admission=False):
 growth=max(0,sample["ownAllocatedBytes"]-pre["ownAllocatedBytes"])
 assert growth<=metadata_cap,"METADATA_16_MIB_GROWTH_CAP"
 assert sample["ownAllocatedBytes"]<=own_cap,"ABSOLUTE_OWN_CAP"
 assert sample["deviceAllocatedBytes"]<=device_cap,"OWN_DEVICE_4_GIB_GROWTH_CAP"
 required=margin+args.peer_reserve_bytes+max(0,device_cap-sample["deviceAllocatedBytes"])+max(0,metadata_cap-growth)
 assert sample["freeBytes"]>=required,"REMAINING_DEVICE_METADATA_AND_OS_PEER_MARGIN"
 assert sample["pressure"]==1,"MEMORY_PRESSURE"
 assert sample["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"AVAILABLE_RAM"
 assert sample["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"OWN_RSS"
 if admission:assert not sample["observedOwnCompilerPIDs"],"Own producer already active"
budget_gate(pre,True)
time.sleep(1)
fresh=probe()
(phase/"RESOURCE-ADMISSION-SECOND.json").write_text(json.dumps(fresh,indent=2)+"\n")
budget_gate(fresh,True)
swap_growth=(fresh["swapouts"]-pre["swapouts"])*fresh["pageSize"]
assert swap_growth<=64*1024**2,"PAIRED_SWAP_GROWTH"
(phase/"PREFLIGHT.json").write_text(json.dumps({"first":pre,"second":fresh,"peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":own_cap,"minimumMarginBytes":margin,"deviceBaselineAllocatedBytes":device_baseline,"deviceGrowthCapBytes":device_cap,"metadataIncrementCapBytes":metadata_cap,"rootAdmissionSHA256":args.root_admission_sha256},indent=2)+"\n")
env=dict(os.environ);env["DEVELOPER_DIR"]="/Applications/Xcode_27.2.app/Contents/Developer";env["NSUnbufferedIO"]="YES"
start=clock();observation_budget=180
argv=["/usr/bin/xcrun","simctl","boot",owned["udid"]]
spec={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":"device-readiness","runUUID":run,"argv":argv,"cwd":str(phase),"logPath":str(phase/"device-preparation.log"),"env":env,"budgetSeconds":180,"startClock":start,"deadlineClock":start+180,"workflowBudgetSeconds":180,"root":str(root),"deviceReadiness":{"approved":True,"name":bootstrap_cfg["deviceName"],"deviceType":bootstrap_cfg["deviceType"],"runtime":bootstrap_cfg["runtime"],"deviceID":owned["udid"],"ownershipPath":str(ownership_path),"ownershipSHA256":bootstrap_cfg["existingOwnershipSHA256"]}}
specpath=phase/"private-phase-spec.json"
fd=os.open(specpath,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
with os.fdopen(fd,"w") as f:json.dump(spec,f)
records=[];resources=[];errors=[];guardian=None;result=None;abort_sent=False;pending=b""
def consume(data):
 global pending,result,child_pgid,armed,created_event,owned_event_received
 pending+=data
 while b"\n" in pending:
  line,pending=pending.split(b"\n",1)
  if not line:continue
  record=json.loads(line);assert record["runUUID"]==run;records.append(record)
  if record["event"]=="WATCHDOG_ARMED":armed=True
  if record["event"]=="OWN_CHILD_STARTED":
   assert armed;child_pgid=record["pgid"];assert child_pgid==record["pid"]
  if record["event"]=="OWN_DEVICE_BOUND":
   assert not owned_event_received and record["deviceID"]==owned["udid"]
   assert record["ownershipPath"]==str(ownership_path) and record["ownershipSHA256"]==bootstrap_cfg["existingOwnershipSHA256"]
   assert created_event=={"deviceID":record["deviceID"],"ownershipSHA256":record["ownershipSHA256"]}
   owned_event_received=True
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
    measure=probe();resources.append(measure);budget_gate(measure)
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
   errors.append("Guardian completion observation exceeded workflow180s+10s");break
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
   budget_gate(postflight)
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
 source_ok=False
 try:source_fences();source_ok=True
 except BaseException as exc:errors.append("Original source/cache/product identity: "+str(exc))
 history_ok=True
 for row in bootstrap_cfg["historicalEvidence"]:
  try:history_ok=history_ok and sha(root/row["path"])==row["sha256"]
  except BaseException as exc:history_ok=False;errors.append("Historical custody: "+str(exc))
 ownership_ok=False
 if result is not None and result.get("createdDevice") is not None:
  try:
   p=ownership_path
   assert p.is_file() and not p.is_symlink() and sha(p)==result["ownershipSHA256"]
   assert json.loads(p.read_text())==result["createdDevice"]
   assert owned_event_received and created_event is not None and created_event["deviceID"]==result["createdDevice"]["udid"] and created_event["ownershipSHA256"]==result["ownershipSHA256"]
   ownership_ok=True
  except BaseException as exc:errors.append("Created device receipt binding: "+str(exc))
 final={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":"device-readiness","runUUID":run,"rootAdmissionSHA256":args.root_admission_sha256,"argv":argv,"guardianTerminalObserved":guardian_terminal,"guardianProcessGroupState":guardian_group_state,"privateSpecRetained":spec_retained,"postflightResourceSample":postflight,"postflightResourceChecksPassed":postflight_ok,"guardianExit":guardian.returncode if guardian else None,"guardianResult":result,"ownGroupObserved":observed,"events":records,"resourceSamples":resources,"probeDiagnosticFiles":probe_diagnostic_files,"errors":errors,"originalSourceCacheProductsUnchanged":source_ok,"historicalEvidenceUnchanged":history_ok,"existingOwnershipReceiptVerified":ownership_ok,"createAttempted":False,"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"runtimeTestsExecuted":0,"appInstalls":0,"oldDeviceAcceptanceInherited":False}
 final["status"]="EXISTING_DEVICE_READY_REQUIRES_ROOT_HANDOFF" if guardian and guardian.returncode==0 and result and result.get("childReturnCode")==0 and result.get("status")=="CHILD_FINISHED_GROUP_ABSENT" and result.get("finalGroupState")=="ABSENT_ESRCH" and result.get("terminationReason") is None and not result.get("signals") and not result.get("errors") and result.get("actualDeviceFinal",{}).get("state")=="Shutdown" and observed=="ABSENT_ESRCH" and source_ok and history_ok and ownership_ok and guardian_terminal and guardian_group_state=="ABSENT_ESRCH" and helper_groups_closed and postflight_ok and not spec_retained and not errors else "EXISTING_DEVICE_READINESS_FAILED_OR_BLOCKED"
 (phase/"RESULT.json").write_text(json.dumps(final,indent=2)+"\n")
 print(json.dumps({"phase":"device-readiness","status":final["status"],"resultPath":str(phase/"RESULT.json"),"resultSHA256":sha(phase/"RESULT.json"),"ownedDeviceID":result["createdDevice"]["udid"] if result and result.get("createdDevice") else None,"errors":errors}),flush=True)
sys.exit(0 if final["status"]=="EXISTING_DEVICE_READY_REQUIRES_ROOT_HANDOFF" else 1)
