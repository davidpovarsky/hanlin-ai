import os,sys,time,json,hashlib,subprocess,datetime,re,fcntl,importlib.util,traceback,types,signal
from pathlib import Path
sys.dont_write_bytecode=True
START=time.monotonic();WHOLE=1200;G=1024**3
ROOT=Path("/Users/m1/builds/notebook-authoring-e56-5d1c1ec6");SOURCE=ROOT/"source";STAGE=ROOT/"source-stage-02";RESOLVE=ROOT/"original-swiftpm-resolve-04";EV=ROOT/"original-swiftpm-build20-04"
EXPECTED="e56f8ef72f94cf532d12acf0b8f0256c279bad22"
EXPECTED_METHODS=["commitReturnsOnlyAfterLatestDocumentCallbackAndAuthoringKeepsThatInput","onePresentationCommitsTaskAndIndependentReminderSessions","explicitReplacementWhileWaitingPreventsTheOldSave","reentrantHostActionsFailBeforeWaitingOnTheirOwnAcknowledgement","cancellationOrUnmountCannotReportASuccessfulCommit","detachingPendingContentBeforeSaveStillBlocksFalseSuccess","firstMountWaitsForExpectedPartRegistrationBeforeSaving","firstMountWaitsForOriginalBridgeReadinessBeforeSaving","cancellationClosureReplacementAndLoadErrorsRejectAnUnreadySave","sourceReplacementBeforeInitialReadinessCannotSaveTheOldDocument","readinessAndEveryInterpreterAcknowledgementShareOneDeadline","expiredReadinessNeverEntersTheInterpreter","readinessSuccessCannotHideDetachmentBeforeTheSaveResumes","readinessDeadlineRejectsLateMountAndAllowsANewExplicitSave","authoredBindingIsAcceptedBeforeTheOriginalControllerChanges","rejectedAuthoredBindingNeverReplacesTheOriginalController","synchronousUndoAndSameValueReplacementRetireTheAuthoredWrite","synchronousHostRetirementRejectsEvenAnIdenticalAcceptedValue","authoringRechecksItsHostAfterTheOriginalInputFrontier","authoredSameValueNativeFailureDoesNotAcknowledgeOrBlockRetry"]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def metadata(command,timeout=10,env=None):
 left=WHOLE-(time.monotonic()-START);assert left>0,"Original whole-phase bound reached"
 p=subprocess.run(command,text=True,capture_output=True,timeout=min(timeout,left),env=env,cwd=SOURCE)
 assert p.returncode==0,(command,p.returncode,p.stderr)
 return p.stdout
def save(name,data):
 p=EV/name;assert not p.exists(),("Prior evidence exists",name)
 b=(json.dumps(data,indent=2)+"\n").encode();p.write_bytes(b);return hashlib.sha256(b).hexdigest()
assert os.getuid()==501 and not EV.exists()
assert sha(ROOT/"original-swiftpm-build20-01/PHYSICAL-CLOSURE.json")=="48ba9015a4b1817698e000f4ca7983e2333841d9555d00381ce6c957e7760d38"
assert sha(ROOT/"original-swiftpm-build20-02/PHYSICAL-CLOSURE.json")=="24162c8d9febe545314cbd49e3a25572cc1866b3df5fdfe2405361c9cc3d644f"
assert sha(ROOT/"original-swiftpm-build20-03/PHYSICAL-CLOSURE.json")=="5807e0e4d3ce300ab50a18525d46ca06aaba0e5363a029101ce26bf23651a34e"
assert sha(Path("/Users/m1/builds/notebook-editor-uikit-5d1c1ec6/native-uikit4-test-01/PHYSICAL-CLOSURE.json"))=="347f7ae6abcf400779a07c0769d6f36fc4883aac6d650c2a5c32ba26360f4bee"
assert sha(Path("/Users/m1/builds/hanlin-ipad-window-mode-f0c3921f/evidence/gauge-original-encrypted-proof-write-readback-20261211/20261211T185026724742Z/PHYSICAL-CLOSURE-B01.json"))=="46a770a71a566ffcbbf3dc8dc3f02c639337dbcf4337eefb192433a4b820fd53"
ORIGINAL_MARGIN_HELPER=Path("/Users/m1/builds/hanlin-unit-controller-f0c3921f/successors/8d902d1c-sdk-picker6/run_original_sdk_picker6_attempt02_resolved.py")
assert sha(ORIGINAL_MARGIN_HELPER)=="bd10b4acbd36d90bfca3c5939086dddcbb39679250370b89aa367f608b2c1b15"
assert ORIGINAL_MARGIN_HELPER.read_text().splitlines()[28]=="NEED_GIB, MARGIN_GIB = 6, 2"
assert sha(Path("/Users/m1/builds/notebook-editor-uikit-5d1c1ec6/native-uikit4-resolve-01/PHYSICAL-CLOSURE.json"))=="75b0ffcde9f9f715e1e4305809ca2cd4b70f2ed8b1fe72ca60baa3197134043a"
assert sha(STAGE/"SOURCE.json")=="e97558c406c8cab355ded91befe92bf615cfbd67a8ed1dd4e16a1e064ed463e5"
assert sha(RESOLVE/"RESULT.json")=="584a4cae4c400b101e9436952c742d9d3e6ad5894dbff4428b8ff534486c980d"
assert sha(RESOLVE/"PHYSICAL-CLOSURE.json")=="18983f3eb96ba523930cb774e633b585ed682bce32becfda201b2dec4f65ff57"
assert sha(RESOLVE/"PRISTINE-DEPENDENCIES.json")=="c4fc0febbd7b0f41410b6410e126ea386d024534f2d077fa75ec145e8cb345fd"
resolved=json.loads((RESOLVE/"RESULT.json").read_text());assert resolved["outcome"]=="RESOLVED" and resolved["sourceSHA"]==EXPECTED and resolved["pinCount"]==resolved["pristineCheckoutCount"]==20
manifest=json.loads((STAGE/"SOURCE.json").read_text());assert manifest["sourceSHA"]==EXPECTED and len(manifest["files"])==1561
def source_check():
 bad=[r["path"] for r in manifest["files"] if not (SOURCE/r["path"]).is_file() or sha(SOURCE/r["path"])!=r["sha256"] or ((SOURCE/r["path"]).stat().st_mode&0o777)!=(int(r["mode"],8)&0o777)]
 assert not bad,("Frozen original source changed",bad)
source_check()
test_file=SOURCE/"Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/HanlinRichDocumentCommitTests.swift"
assert sha(test_file)=="66b9c07c2ebcce34b3bc707193cf2be623fb20bd702b062bf73f460b2c6659f4"
storage_file=Path("/Users/m1/.local/share/mac-storage/mac_storage.py");assert sha(storage_file)=="612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9"
sys.path.insert(0,str(storage_file.parent))
spec=importlib.util.spec_from_file_location("original_mac_storage_e56_build",storage_file);storage=importlib.util.module_from_spec(spec);sys.modules[spec.name]=storage;spec.loader.exec_module(storage)
owned_file=Path("/Users/m1/builds/notebook-torah-final-010da439/native-workspace14-b0f404c/run_workspace14.py");assert sha(owned_file)=="cc0d31a462584e8a0ac7fcea931aa4ae482ec923b7820423408eb67f10ed3059"
spec=importlib.util.spec_from_file_location("original_owned_e56_build",owned_file);owned=importlib.util.module_from_spec(spec);sys.modules[spec.name]=owned;spec.loader.exec_module(owned)
selected=metadata(["/usr/bin/python3",str(SOURCE/"Scripts/CI/select_stable_xcode.py")],15).strip();assert selected=="/Applications/Xcode_27.2.app",selected
env=dict(os.environ,DEVELOPER_DIR=selected+"/Contents/Developer",GIT_TERMINAL_PROMPT="0",GIT_OPTIONAL_LOCKS="0",GIT_NO_LAZY_FETCH="1",PYTHONDONTWRITEBYTECODE="1")
for key in ["GITHUB_RUN_ID","GITHUB_RUN_ATTEMPT","GITHUB_ACTIONS"]:env.pop(key,None)
os.environ.update({k:env[k] for k in ["DEVELOPER_DIR","GIT_TERMINAL_PROMPT","GIT_OPTIONAL_LOCKS","GIT_NO_LAZY_FETCH"]})
plan=storage.plan(types.SimpleNamespace(workspace=str(SOURCE),project="Hanlin",profile="macOS-HanlinPresentation-OriginalCommitTests-Debug",dependency_file=[str(SOURCE/p/"Package.swift") for p in ["Packages/HanlinPresentationSDK","Packages/HanlinPlatform","Packages/HanlinAgentSDK"]]))
assert plan==json.loads((RESOLVE/"SELECTED-ORIGINAL-PLAN.json").read_text()),"Use the same original compatible plan"
assert plan["job_key"]=="5ac85251f1ff18b5db02f17f" and plan["package_key"]=="a5dafbcf4b1ba5bafb9c4720"
package=SOURCE/"Packages/HanlinPresentationSDK";lock=package/"Package.resolved";state=Path(plan["derived"])/"workspace-state.json"
assert sha(lock)=="47e5c7f4a5bd6277f7abffeaab2f9c60f879f05a3a2d6ec7a6603953a89c3f92"
pins=json.loads(lock.read_text())["pins"];pinmap={p["identity"]:p for p in pins};assert len(pinmap)==20
before_state=json.loads(state.read_text())
def dependencies_check():
 assert sha(lock)=="47e5c7f4a5bd6277f7abffeaab2f9c60f879f05a3a2d6ec7a6603953a89c3f92"
 records=[]
 for item in json.loads(state.read_text())["object"]["dependencies"]:
  checkout=item.get("state",{}).get("checkoutState")
  if checkout is None:continue
  identity=item["packageRef"]["identity"];assert identity in pinmap
  path=Path(plan["derived"])/"checkouts"/item["subpath"]
  assert path.resolve().is_relative_to((Path(plan["derived"])/"checkouts").resolve())
  head=metadata(["/usr/bin/git","-C",str(path),"rev-parse","HEAD"],5,env).strip()
  dirty=metadata(["/usr/bin/git","-C",str(path),"status","--porcelain"],5,env)
  assert head==pinmap[identity]["state"]["revision"]==checkout["revision"] and not dirty,(identity,head,dirty)
  records.append({"identity":identity,"path":str(path),"revision":head,"clean":True})
 assert len(records)==20 and {r["identity"] for r in records}==set(pinmap)
 return records
def capacity():
 pressure=int(metadata(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],5).strip())
 total=int(metadata(["/usr/sbin/sysctl","-n","hw.memsize"],5).strip());report=metadata(["/usr/bin/memory_pressure","-Q"],5)
 m=re.search(r"System-wide memory free percentage:\s*(\d+)%",report);assert m,report
 available=total*int(m.group(1))//100;free=storage.free()
 census=metadata(["/bin/ps","-axo","pid,ppid,pgid,comm,args"],5);heavy=[]
 for row in census.splitlines()[1:]:
  a=row.strip().split(None,4)
  if len(a)>=4 and Path(a[3]).name in {"xcodebuild","swift-frontend","swiftc","swift-package","swift-build","swift-test","clang","clang++","ld","ld-classic"}:heavy.append(row)
 return {"at":utc(),"freeBytes":free,"availableRAMBytes":available,"pressure":pressure,"heavy":heavy,"memoryObservation":report}
EV.mkdir();(EV/"CONTROLLER.py").write_bytes(Path(__file__).read_bytes());owned.EV=EV
entry={"at":utc(),"pid":os.getpid(),"pgid":os.getpgid(0),"sourceSHA":EXPECTED,"wholeSecondsIncludingClosure":WHOLE,"originalBuildSeconds":900,"originalListSeconds":60,"nativeAutochain":False,"resolverInvocations":0,"ownRAMBytes":4*G,"ownNEWBytes":3*G,"osRAMBytes":int(2.5*G),"osNEWBytes":2*G,"ordinaryRAMBytes":int(.5*G),"ordinaryNEWBytes":int(.5*G),"peerRAMBytes":0,"peerNEWBytes":0,"peerEvidence":"Actual P2 Settings FULL53d1618e and source03 ad650/284835 returned; editor native4 FULL347f7ae6 at20:24:57 returns all3RAM3NEW; original Gauge349 FULL46a770 at20:09:49 and exact40 FULL720e both returned. No current known peer allocation. Every phase joined by actual return, not a nominal deadline.","forecastEvidence":"Root accepts unchanged current3GiB NEW/4GiB RAM from measured SDK6 post-resolve growth2017275904B/smaller current graph/18samepins. Restore ACTUAL original SDK6 OS disk margin2GiB from authenticatedbd10 literal NEED_GIB,MARGIN_GIB=6,2; remove only our added0.5GiB, not the original margin. RAM OS2.5 and ordinary0.5 unchanged.","plan":plan,"nativeExecuted":0}
save("ENTRY.json",entry);print(json.dumps({"entry":entry,"evidence":str(EV)}),flush=True)
ownlock=None;normal=None;lease=storage.STATE/"leases"/(plan["job_key"]+".json");rec=None
result={"sourceSHA":EXPECTED,"startedAt":entry["at"],"outcome":"NOT_ENTERED","buildInvocations":0,"listInvocations":0,"resolverInvocations":0,"nativeExecuted":0,"expectedMethodCount":20}
def interrupted(signum,frame):raise KeyboardInterrupt("Owned original compiler phase interrupted: "+str(signum))
for signum in [signal.SIGINT,signal.SIGTERM]:signal.signal(signum,interrupted)
try:
 current=capacity();current["requiredDiskBytes"]=int(5.5*G);current["requiredRAMBytes"]=7*G;current["originalCompilerDiskMargin"]={"path":str(ORIGINAL_MARGIN_HELPER),"sha256":sha(ORIGINAL_MARGIN_HELPER),"literal":"NEED_GIB, MARGIN_GIB = 6, 2","restoredOSMarginGiB":2,"ownCurrentNEWGiB":3};save("FRESH-ADMISSION.json",current)
 assert current["pressure"]==1 and not current["heavy"],("Current unjoined compiler or pressure",current)
 assert current["freeBytes"]>=current["requiredDiskBytes"] and current["availableRAMBytes"]>=current["requiredRAMBytes"],("Current original compiler and genuine peers do not fit",current)
 ownlock=(ROOT/".operation.lock").open("a");fcntl.flock(ownlock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 normal=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(normal,fcntl.LOCK_EX|fcntl.LOCK_NB)
 active=storage.leases();collisions=[{k:j.get(k) for k in ["workspace","derived","sources","packages","pid","child_pid"]} for j in active if any(j.get(k)==plan[k] for k in ["workspace","derived","sources","packages"])]
 assert not collisions,("Managed current lane has an owner",collisions)
 assert all(Path(plan[k]).is_dir() and not Path(plan[k]).is_symlink() and Path(plan[k]).stat().st_uid==501 for k in ["derived","sources","packages"])
 oldlease=json.loads(lease.read_text());assert oldlease["state"]=="finished" and oldlease["pid"]==71104 and oldlease["sourceSHA"]==EXPECTED
 before=dependencies_check();source_check();save("CHECKOUTS-BEFORE.json",{"records":before,"lockSHA256":sha(lock),"workspaceStateSHA256":sha(state)})
 fresh=capacity();fresh["requiredDiskBytes"]=current["requiredDiskBytes"];fresh["requiredRAMBytes"]=current["requiredRAMBytes"];fresh["originalCompilerDiskMargin"]=current["originalCompilerDiskMargin"]
 assert fresh["pressure"]==1 and not fresh["heavy"] and fresh["freeBytes"]>=fresh["requiredDiskBytes"] and fresh["availableRAMBytes"]>=fresh["requiredRAMBytes"],("Fresh same-script compiler fit changed",fresh)
 assert WHOLE-(time.monotonic()-START)>1080,"Preserve original build/list bounds and closure time"
 save("ACTUAL-COMPILE-ADMISSION.json",fresh)
 rec={**plan,"state":"running","pid":os.getpid(),"started":storage.utc(),"estimate_incremental_bytes":3*G,"before_bytes":fresh["freeBytes"],"ephemeral":False,"ownerAgentID":"agent-137d4f38ed924d66aa5f89274edc929a","scope":"original-presentation-build-and-list20","sourceSHA":EXPECTED}
 storage.atomic(lease,rec);save("LEASE-START.json",rec)
 def identified(pid):
  value=owned.process_identity(pid)
  if value is not None and value["pid"]==value["pgid"]==pid and value["ppid"]==os.getpid():
   rec["child_pid"]=pid;rec["child_identity"]=value;storage.atomic(lease,rec)
  return value
 common=["--jobs","2","--package-path",str(package),"--scratch-path",plan["derived"],"--cache-path",plan["packages"],"--disable-automatic-resolution","--skip-update"]
 build=["/usr/bin/xcrun","swift","build",*common,"--build-tests"];result["buildInvocations"]=1;result["buildCommand"]=build
 print(json.dumps({"actualCompileAdmission":fresh,"sourceSHA":EXPECTED,"command":build}),flush=True)
 rc,closed=owned.run_owned(build,SOURCE,env,timeout=900,identify=identified,phase="swift-build-tests")
 result.update(buildExitCode=rc,buildClosure=closed);assert rc==0,("Original build failed",rc)
 source_check();after_build=dependencies_check()
 assert json.loads(state.read_text())==before_state,"Original resolved dependency state changed"
 assert WHOLE-(time.monotonic()-START)>150,"Preserve original list and closure bounds"
 result["listInvocations"]=1
 listing=["/usr/bin/xcrun","swift","test",*common,"list","--skip-build"];result["listCommand"]=listing
 rc,closed=owned.run_owned(listing,SOURCE,env,timeout=60,identify=identified,phase="swift-test-list")
 result.update(listExitCode=rc,listClosure=closed);assert rc==0,("Original test discovery failed",rc)
 text=(EV/"swift-test-list.log").read_text();lines=[s.strip() for s in text.splitlines() if s.strip().startswith(("HanlinChatUITests.HanlinRichDocumentCommitTests/","HanlinChatUITests/HanlinRichDocumentCommitTests/"))]
 names=[s.rsplit("/",1)[1].split("(",1)[0] for s in lines]
 save("ORIGINAL20-DISCOVERY.json",{"lines":lines,"names":names,"expected":EXPECTED_METHODS,"listedCount":len(names),"nativeExecuted":0})
 assert len(names)==len(set(names))==20 and set(names)==set(EXPECTED_METHODS),("Actual original20 discovery differs",lines)
 source_check();after=dependencies_check();save("CHECKOUTS-AFTER.json",{"records":after,"lockSHA256":sha(lock),"workspaceStateSHA256":sha(state)})
 result.update(outcome="ORIGINAL_BUILD_AND_LIST20_PASS",pinCount=20,sourceFilesVerified=1561,listedMethodCount=20,lockSHA256=sha(lock),workspaceStateSHA256=sha(state),nativeExecuted=0)
except BaseException as error:
 result["error"]=repr(error);result["outcome"]="COMPILER_OR_DISCOVERY_FAILED" if result["buildInvocations"] else "ADMISSION_REFUSED"
 (EV/"EXCEPTION.txt").write_text(traceback.format_exc())
finally:
 try:source_check();result["sourceFilesVerified"]=1561
 except BaseException as error:result["sourceVerificationError"]=repr(error);result["outcome"]="SOURCE_VERIFICATION_FAILED"
 exits=[json.loads(p.read_text()) for p in EV.glob("OWNED-PHASE-EXIT-*.json")];paired=len(exits)==len(list(EV.glob("PROCESS-*.json")));custody=paired and all(x.get("ownedGroupClosed") is True for x in exits)
 result["ownedChildrenClosureQualified"]=custody
 if rec is not None:
  rec.update(state="finished" if custody else "closure_unproved",finished=storage.utc(),outcome=result["outcome"]);storage.atomic(lease,rec);result["leasePath"]=str(lease)
 for handle in [normal,ownlock]:
  if handle is not None:fcntl.flock(handle,fcntl.LOCK_UN);handle.close()
 result.update(endedAt=utc(),seconds=time.monotonic()-START,freeBytesAfter=storage.free(),nextPhaseAllocation=0)
 resultSHA=save("RESULT.json",result);print(json.dumps({"result":result,"resultSHA256":resultSHA,"evidence":str(EV)}),flush=True)
raise SystemExit(0 if result["outcome"]=="ORIGINAL_BUILD_AND_LIST20_PASS" else 1)
