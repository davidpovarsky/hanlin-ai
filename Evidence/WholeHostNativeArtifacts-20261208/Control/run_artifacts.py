"""Original native_artifacts15 CLI task; existing reviewed guardian and resource control."""
from pathlib import Path
import os,sys,json,time,uuid,subprocess,selectors,signal,re,hashlib,argparse,datetime,stat
root=Path("/Users/m1/builds/hanlin-response-wholehost-47b3-3be487f3")
controller=root/"controller-artifacts01"
cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument("--phase",choices=["artifacts"],required=True);ap.add_argument("--peer-reserve-bytes",type=int,required=True)
ap.add_argument("--root-admission-sha256",required=True);ap.add_argument("--peer-ledger-reference",required=True)
args=ap.parse_args()
assert cfg["sourceCommit"]=="85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005" and cfg["owner"]=="/root/shortcuts_source"
assert cfg["sourceStageAuthorized"] is False and cfg["installAuthorized"] is True and cfg["resolveAuthorized"] is False
assert cfg["nativeBuildAuthorized"] is False and cfg["runtimeAuthorized"] is False
assert args.peer_reserve_bytes>=cfg["minimumPeerReserveBytes"]
assert re.fullmatch(r"[0-9a-f]{64}",args.root_admission_sha256) and args.peer_ledger_reference
assert sha(root/"controller-update85-tip-source02/SOURCE-MANIFEST.json")==cfg["sourceManifestSHA256"]
for row in cfg["controllerFiles"]:
 assert sha(controller/row["path"])==row["sha256"],row["path"]
source_manifest=json.loads((root/"controller-update85-tip-source02/SOURCE-MANIFEST.json").read_text())
source_rows=source_manifest["files"]
assert source_manifest["sourceCommit"]==cfg["sourceCommit"] and source_manifest["tree"]==cfg["sourceTree"]
assert len(source_rows)==23846 and source_manifest["logicalBlobBytes"]==741727678
def accepted_source_exact():
 bound=cfg["acceptedSourceUpdate"]
 assert re.fullmatch(r"[a-f0-9]{64}",bound["rootReviewSHA256"])
 for row in cfg["acceptedS1Proof"]:assert sha(root/row["path"])==row["sha256"],row["path"]
 for name,key in [("RESULT.json","resultSHA256"),("SOURCE-CUSTODY.json","custodySHA256"),("INDEPENDENT-CLOSURE.json","closureSHA256")]:
  assert sha(root/"execution-source-update02"/name)==bound[key]
 previous=json.loads((root/"execution-source-update02/RESULT.json").read_text())
 assert previous["sourceCommit"]==cfg["sourceCommit"] and previous["runUUID"]==bound["runUUID"]
 assert previous["status"]=="SOURCE_CHECKOUT_COMPLETED_REQUIRES_SCOPE_REVIEW" and previous["errors"]==[]
 return True
assert accepted_source_exact()
def source_exact():
 if sha(root/"controller-update85-tip-source02/SOURCE-MANIFEST.json")!=cfg["sourceManifestSHA256"]:return False
 if any(sha(controller/row["path"])!=row["sha256"] for row in cfg["controllerFiles"]):return False
 if not accepted_source_exact():return False
 p=phase/"ARTIFACT-CUSTODY.json"
 if not p.is_file() or p.is_symlink():return False
 d=json.loads(p.read_text())
 return d.get("status")=="ORIGINAL_NATIVE_ARTIFACTS_VERIFIED" and d.get("sourceCommit")==cfg["sourceCommit"] and d.get("tree")==cfg["sourceTree"] and d.get("owner")==cfg["owner"] and d.get("runUUID")==run and d.get("sourceManifestSHA256")==cfg["sourceManifestSHA256"] and d.get("verifiedFiles")==23846 and d.get("verifiedBlobBytes")==741727678 and all(d.get(k) is True for k in ["gitIndexExact","trackedSourceBytesModesUnchanged","acceptedSourceProofUnchanged","acceptedCurrentSourceVerifiedBeforeInstall"]) and d.get("declaredPreparationInputs")==16 and d.get("catalogSliceIdentitiesValidatedByOriginalVerifier")==36 and d.get("hostSupportInstalled") is False and d.get("installerSHA256")==cfg["installerSHA256"] and d.get("catalogSHA256")==cfg["catalogSHA256"] and len(d.get("selectedRecords",[]))==15 and len(d.get("cacheArchives",[]))==15 and len(d.get("commands",[]))==11 and all(row.get("returncode")==0 for row in d["commands"])
fixture=root/"source"
assert fixture.is_dir() and not fixture.is_symlink(),"Accepted current source must exist"
assert not os.path.lexists(root/"native-artifact-cache")
assert not os.path.lexists(fixture/".hanlin-sdk/native-artifacts-installed.json")
phase=root/("execution-"+args.phase+"01");phase.mkdir(exist_ok=False)
def probe():
 p=subprocess.run([sys.executable,str(controller/"resource_probe.py"),str(root)],text=True,capture_output=True,timeout=4)
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
pre=probe()
(phase/"PREFLIGHT-FIRST.json").write_text(json.dumps(pre,indent=2)+"\n")
increment=cfg["ownIncrementalAllocationCapBytes"];margin=4*1024**3
assert increment==1342177280
allocation_baseline=pre["ownAllocatedBytes"];own_cap=allocation_baseline+increment
assert pre["ownAllocatedBytes"]<own_cap
assert pre["freeBytes"] >= (own_cap-pre["ownAllocatedBytes"])+margin+args.peer_reserve_bytes
assert pre["pressure"]==1,"Measured memory pressure is not normal"
assert pre["availablePageEstimateBytes"]>=4*1024**3,"Insufficient measured RAM for bounded source preparation and peer margin"
time.sleep(1)
fresh=probe()
(phase/"PREFLIGHT-SECOND.json").write_text(json.dumps(fresh,indent=2)+"\n")
swap_growth=(fresh["swapouts"]-pre["swapouts"])*fresh["pageSize"]
assert fresh["ownAllocatedBytes"]<own_cap
assert fresh["freeBytes"] >= (own_cap-fresh["ownAllocatedBytes"])+margin+args.peer_reserve_bytes
assert fresh["pressure"]==1,"Fresh measured memory pressure is not normal"
assert fresh["availablePageEstimateBytes"]>=4*1024**3,"Fresh measured RAM no longer admits source preparation"
assert swap_growth==0,"Fresh shared swap-out activity blocks this source preparation"
(phase/"PREFLIGHT.json").write_text(json.dumps({"first":pre,"second":fresh,"swapoutGrowthBytes":swap_growth,"peerReserveBytes":args.peer_reserve_bytes,"ownCapBytes":own_cap,"ownIncrementCapBytes":increment,"allocationBaselineBytes":allocation_baseline,"S1AndSourceUpdateCapsAreHistorical":True,"minimumMarginBytes":margin,"rootAdmissionSHA256":args.root_admission_sha256,"peerLedgerReference":args.peer_ledger_reference},indent=2)+"\n")
run=str(uuid.uuid4())
argv=["/usr/bin/time","-l",sys.executable,str(controller/"install_artifacts.py"),"--run-uuid",run]
cwd=root;budget=600
env=dict(os.environ);env["DEVELOPER_DIR"]="/Applications/Xcode_27.2.app/Contents/Developer"
env["NSUnbufferedIO"]="YES"
version=subprocess.run(["/usr/bin/git","--version"],env=env,text=True,capture_output=True,timeout=3)
assert version.returncode==0,version.stderr
(phase/"GIT-TOOLCHAIN.json").write_text(json.dumps({"argv":version.args,"exit":version.returncode,"stdout":version.stdout,"stderr":version.stderr,"DEVELOPER_DIR":env["DEVELOPER_DIR"],"noCompilerInvoked":True},indent=2)+"\n")
start=clock()
spec={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"phase":args.phase,"runUUID":run,"argv":argv,"cwd":str(cwd),"stdoutPath":str(phase/"source.stdout.log"),"stderrPath":str(phase/"source.stderr.log"),"env":env,"budgetSeconds":budget,"startClock":start,"deadlineClock":start+budget}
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
    assert measure["ownAllocatedBytes"]<=own_cap,"OWN_ARTIFACT_1_25_GIB_INCREMENT_CAP"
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
  assert post["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_ARTIFACT_1_25_GIB_INCREMENT_CAP"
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
 dump=None
 try:
  receipt=phase/"ARTIFACT-CUSTODY.json"
  raw=receipt.read_bytes();value=json.loads(raw)
  assert source_exact(),"Source custody failed"
  dump={"sha256":hashlib.sha256(raw).hexdigest(),"bytes":len(raw),"verifiedFiles":value["verifiedFiles"],"verifiedBlobBytes":value["verifiedBlobBytes"],"status":value["status"],"commands":len(value["commands"]),"tree":value["tree"],"originalNativeArtifactInstaller":True,"selectedRecords":value["selectedRecords"],"declaredPreparationInputs":16,"catalogSliceIdentitiesValidatedByOriginalVerifier":36,"installerSHA256":value["installerSHA256"],"catalogSHA256":value["catalogSHA256"],"installerReceiptSHA256":value["installerReceiptSHA256"]}
 except BaseException as exc:errors.append("Source custody inspection: "+str(exc))
 final={"owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"sourceManifestSHA256":cfg["sourceManifestSHA256"],"nativeSourceRoot":str(root/"source"),"nativePackagePath":str(fixture),"sourceFileCount":len(source_rows),"sourceLogicalBytes":source_manifest["logicalBlobBytes"],"sourceTree":cfg["sourceTree"],"ownIncrementCapBytes":increment,"allocationBaselineBytes":allocation_baseline,"phase":args.phase,"runUUID":run,"argv":argv,"taskLocalEnvironment":{"DEVELOPER_DIR":env["DEVELOPER_DIR"],"NSUnbufferedIO":"YES","credentialMechanism":"original configured credentials; values never included"},"startedClock":start,"finishedAtUTC":now(),"elapsedSeconds":clock()-start,"guardianExit":guardian.returncode if guardian else None,"guardianResult":result,"ownGroupObserved":observed,"events":records,"resourceSamples":resources,"errors":errors,"originalSourceUnchanged":source_ok,"nativeProductBuild":False,"nativeTestsExecuted":0,"resolve":False,"simulator":False,"dump":dump,"guardianGroupObserved":guardian_group}
 final["status"]="ARTIFACT_INSTALL_COMPLETED_REQUIRES_SCOPE_REVIEW" if guardian and guardian.returncode==0 and result and result.get("childReturnCode")==0 and result.get("status")=="CHILD_FINISHED_GROUP_ABSENT" and result.get("finalGroupState")=="ABSENT_ESRCH" and result.get("terminationReason") is None and not result.get("signals") and not result.get("error") and observed=="ABSENT_ESRCH" and guardian_group=="ABSENT_ESRCH" and dump is not None and source_ok and not errors else "PHASE_FAILED_OR_BLOCKED"
 (phase/"RESULT.json").write_text(json.dumps(final,indent=2)+"\n")
 print(json.dumps({"phase":args.phase,"status":final["status"],"resultPath":str(phase/"RESULT.json"),"resultSHA256":sha(phase/"RESULT.json"),"guardianResult":result,"errors":errors}),flush=True)
sys.exit(0 if final["status"]=="ARTIFACT_INSTALL_COMPLETED_REQUIRES_SCOPE_REVIEW" else 1)
