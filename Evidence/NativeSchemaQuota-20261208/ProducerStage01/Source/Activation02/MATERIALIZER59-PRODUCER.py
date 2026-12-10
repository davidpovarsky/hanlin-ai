
import os,sys,pathlib,json,hashlib,tarfile,stat,subprocess,re,time,datetime,signal
ROOT=pathlib.Path("/Users/m1/builds/hanlin-schema-quota-e16e1618-3be487f3/native-attempt01")
UPLOAD=pathlib.Path("/Users/m1/sentinelx/uploads/shortcuts-request-file-3be487f3/schema-quota59-producer-stage01/source-payload-408e45b2.tar.gz")
ARCHIVE_SHA="408e45b2c83724b4c106262b5454d33b3091ec6dafe7ded7c9eee11ae2f809ae"
MANIFEST_SHA="3a1ab5d1af65a2b3ae7a90e9c074638b4f9caaefcd4184931e184e488083af77"
STAGE_CONFIG=UPLOAD.parent/"STAGE-CONFIG.json"
STAGE_CONFIG_SHA="3044ac94fe1f1d3e790dcb84460f7882713802154a770e48b568969df611c5f8"
CAP=16*1024**2;PEER=None;OS=4*1024**3
started=time.monotonic();created=False;parent_created=False;verified=0;peak=0
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(b):return hashlib.sha256(b).hexdigest()
def call(a):
 p=subprocess.run(a,capture_output=True,text=True,timeout=3)
 if p.returncode:raise RuntimeError(str(a)+":"+p.stderr)
 return p.stdout
def sample():
 vm=call(["/usr/bin/vm_stat"]);page=int(re.search(r"page size of (\d+)",vm).group(1))
 def n(x):return int(re.search(re.escape(x)+r":\s+(\d+)",vm).group(1))
 s=os.statvfs("/Users/m1/builds")
 return {"utc":utc(),"freeBytes":s.f_bavail*s.f_frsize,"pressure":int(call(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"])),"availableBytes":(n("Pages free")+n("Pages inactive"))*page,"swapouts":n("Swapouts"),"pageSize":page}
def allocated(p):
 if not p.exists():return 0
 total=p.lstat().st_blocks*512
 if p.is_dir():
  for base,dirs,files in os.walk(p,followlinks=False):
   for name in dirs+files:total+=(pathlib.Path(base)/name).lstat().st_blocks*512
 return total
def scope_bytes():
 return allocated(ROOT)+allocated(UPLOAD.parent)+(ROOT.parent.lstat().st_blocks*512 if parent_created else 0)
def check_cap():
 global peak
 value=scope_bytes();peak=max(peak,value)
 if value>CAP:raise RuntimeError("OWN_STAGE_16_MIB_CAP")
 return value
def deadline(signum,frame):raise TimeoutError("Source staging30s deadline")
signal.signal(signal.SIGALRM,deadline);signal.alarm(30)
result={"scope":"SOURCE_MATERIALIZATION_ONLY","sourceCommit":"e16e1618d059975aafb97f210b173d04c41d9c43","controllerOwner":"/root/miniapps_share","owner":"/root/miniapps_share","agentID":"agent-9c293c1cf55e4140a146da3aff2a16c1","conversationID":"conv-3be487f363704f81bcec61339386b15f","startedAtUTC":utc(),"pid":os.getpid(),"uid":os.getuid(),"root":str(ROOT),"upload":str(UPLOAD),"archiveSHA256":ARCHIVE_SHA,"stageCapBytes":CAP,"peerReserveBytes":PEER,"osMarginBytes":OS,"prepareExecuted":False,"producerObjectsCopied":False,"compileExecuted":False,"testsExecuted":0,"deviceAction":False,"nativeBuildAuthorized":False}
try:
 assert STAGE_CONFIG.is_file() and not STAGE_CONFIG.is_symlink()
 stage_config_bytes=STAGE_CONFIG.read_bytes();assert sha(stage_config_bytes)==STAGE_CONFIG_SHA
 stage_config=json.loads(stage_config_bytes)
 assert stage_config["stageAuthorized"] is True,"SOURCE_STAGE_NOT_ADMITTED"
 assert stage_config["owner"]==result["owner"] and stage_config["controllerOwner"]==result["controllerOwner"]
 assert stage_config["sourceCommit"]==result["sourceCommit"]
 assert stage_config["sourcePayloadSHA256"]==ARCHIVE_SHA and stage_config["payloadManifestSHA256"]==MANIFEST_SHA
 assert stage_config["stageCapBytes"]==CAP and stage_config["stageBudgetSeconds"]==30 and stage_config["osMarginBytes"]==OS
 assert stage_config["minimumAvailableBytes"]==int(2.5*1024**3) and stage_config["requiredMemoryPressure"]==1 and stage_config["maximumNewSwapoutBytes"]==0
 assert stage_config["rootAdmissionReference"] and stage_config["currentOwnerLedgerReference"],"Current reviewed root admission and owner ledger required"
 PEER=stage_config["peerReserveBytes"];assert isinstance(PEER,int) and not isinstance(PEER,bool) and PEER>=0
 result["peerReserveBytes"]=PEER;result["rootAdmissionReference"]=stage_config["rootAdmissionReference"];result["currentOwnerLedgerReference"]=stage_config["currentOwnerLedgerReference"]
 result["stageConfigSHA256"]=STAGE_CONFIG_SHA
 assert os.getuid()==501
 assert not ROOT.exists() and not ROOT.is_symlink(),"Target already exists"
 assert not ROOT.parent.exists() and not ROOT.parent.is_symlink(),"Dedicated parent already exists"
 for p in [ROOT.parent.parent,pathlib.Path("/Users/m1")]:
  assert p.is_dir() and not p.is_symlink() and p.resolve()==p and p.stat().st_uid==501
 assert UPLOAD.is_file() and not UPLOAD.is_symlink() and UPLOAD.stat().st_size==427115
 assert sha(UPLOAD.read_bytes())==ARCHIVE_SHA
 first=sample();result["admission"]={"first":first,"processCountsAreNotAdmissionGates":True}
 time.sleep(1);second=sample();result["admission"]["second"]=second
 assert first["pressure"]==second["pressure"]==1
 assert min(first["availableBytes"],second["availableBytes"])>=int(2.5*1024**3)
 assert first["swapouts"]==second["swapouts"]
 assert min(first["freeBytes"],second["freeBytes"])>=PEER+OS+CAP
 result["admission"]["requiredFreeBytes"]=PEER+OS+CAP
 with tarfile.open(UPLOAD,"r:gz") as archive:
  members=archive.getmembers();names=[m.name for m in members]
  assert len(names)==203 and len(set(names))==203 and len({x.casefold() for x in names})==203
  for m in members:
   p=pathlib.PurePosixPath(m.name)
   assert m.isfile() and not m.issym() and not m.islnk()
   assert not p.is_absolute() and ".." not in p.parts and p.as_posix()==m.name and m.size>=0
   assert 0<=m.mode<=0o777
  manifest_bytes=archive.extractfile("SOURCE-PAYLOAD-MANIFEST.json").read()
  assert sha(manifest_bytes)==MANIFEST_SHA
  manifest=json.loads(manifest_bytes);rows=manifest["files"]
  assert len(rows)==manifest["fileCount"]==202
  assert manifest["owner"]==result["owner"] and manifest["controllerOwner"]==result["controllerOwner"] and manifest["sourceCommit"]==result["sourceCommit"]
  for field in ("nativeBuildAuthorized","nativeTestAuthorized","preparationAuthorized","projectGenerationAuthorized","localSimulatorSigningAuthorized"):assert manifest[field] is False
  assert manifest["fixtureManifestRows"]==190 and manifest["fixtureFilesIncludingManifest"]==191 and manifest["originalSourceRows"]==173
  expected={x["path"]:x for x in rows};assert len(expected)==202
  assert set(names)==set(expected)|{"SOURCE-PAYLOAD-MANIFEST.json"}
  assert sum(x["bytes"] for x in rows)==manifest["totalBytes"]==2102310
  assert sum(m.size for m in members)<3*1024**2
  blobs={}
  for m in members:
   b=archive.extractfile(m).read()
   assert len(b)==m.size
   if m.name in expected:
    row=expected[m.name]
    assert len(b)==row["bytes"] and sha(b)==row["sha256"] and m.mode==row["mode"],m.name
   blobs[m.name]=(b,m.mode)
  assert sha(blobs["controller/RUN_CONFIG.json"][0])=="67aeb7d431dbac0bf3bf308ee0b8d8a7c286db95678df24275e6ec9682f32d45"
  controller_config=json.loads(blobs["controller/RUN_CONFIG.json"][0])
  for field in ("nativeBuildAuthorized","nativeTestAuthorized","preparationAuthorized","projectGenerationAuthorized","localSimulatorSigningAuthorized"):assert controller_config[field] is False
  assert controller_config["acceptedPreparationResultSHA256"] is None and controller_config["acceptedGenerationResultSHA256"] is None
  assert sha(blobs["SourceOnly/CONTROL-SOURCE-REVERSE.json"][0])=="7e018a82d4dfa6045d5223cb07ba8584d4edcfa5e2f1a74f04fdf7fa1009f067"
  assert sha(blobs["SourceOnly/RESOURCE-PROPOSAL-02.json"][0])=="649e86554dd57cebfd48825e3aef7c09c649728df6242602a9e1ae42ae1eb239"
  assert sha(blobs["fixture/FIXTURE_COMPLETE_MANIFEST.json"][0])=="07ad77b01944ced3314b3167bb605ca0f1f3e83a398afbd0f892199f39192240"
  assert sha(blobs["fixture/SOURCE_MANIFEST.json"][0])=="cb9b63be180bd351ac8cd3caa03789f1c799b91a4c2c03e26c38dedaa772de53"
  fixture_rows=json.loads(blobs["fixture/FIXTURE_COMPLETE_MANIFEST.json"][0])["files"]
  assert len(fixture_rows)==190
  assert {x["path"] for x in rows if x["path"].startswith("fixture/")}=={"fixture/"+x["path"] for x in fixture_rows}|{"fixture/FIXTURE_COMPLETE_MANIFEST.json"}
  for row in fixture_rows:
   file_bytes,file_mode=blobs["fixture/"+row["path"]]
   assert len(file_bytes)==row["bytes"] and sha(file_bytes)==row["sha256"] and file_mode==int(row["mode"],8)
  controls=json.loads(blobs["SourceOnly/CONTROLLER-MANIFEST.json"][0])["files"];assert len(controls)==7
  for row in controls:
   file_bytes,file_mode=blobs[row["path"]]
   assert len(file_bytes)==row["bytes"] and sha(file_bytes)==row["sha256"] and file_mode==int(row["mode"],8)
  archive_plan=json.loads(blobs["fixture/PROJECTION.json"][0])["retainedArchive"]
  assert archive_plan["sourceMembers"]==113 and archive_plan["members"]==112 and archive_plan["remove"]==["HanlinMiniAppCore.o"]
  assert archive_plan["sha256"] is None and archive_plan["status"]=="NOT_CREATED_SOURCE_PLAN_ONLY"
  assert archive_plan["sourceSHA256"]=="e8a48bbd1c54e1f7fb6244da57c16cc211abaa932aacf6e40766b43408f2666e"
  swift_paths={x["path"] for x in rows if x["path"].endswith(".swift")}
  source_rows=json.loads(blobs["fixture/SOURCE_MANIFEST.json"][0])["sourceFiles"]
  assert len(source_rows)==173
  original_swift={"fixture/"+x["path"] for x in source_rows if x["path"].endswith(".swift") and not x["path"].startswith("provenance/")}
  private_swift={"fixture/host/Sources/HanlinSchemaQuotaHost.swift","fixture/host/Sources/NativeLinkIdentity.swift","fixture/packages/HanlinSchemaQuotaNativeHost/Sources/HanlinSchemaQuotaNativeHost/NativeHost.swift"}
  projected_manifests={"fixture/packages/HanlinPlatform/Package.swift","fixture/packages/HanlinSchemaQuotaNativeHost/Package.swift"}
  original_manifest={"fixture/provenance/OriginalHanlinPlatformPackage.swift"}
  assert len(original_swift)==159 and len(swift_paths)==165,"Swift target/test/provenance count"
  assert swift_paths==original_swift|private_swift|projected_manifests|original_manifest,"Exact original/private/manifest Swift paths"
  assert not any(x["path"].endswith((".o",".swiftmodule",".a",".dylib")) for x in rows)
  assert not ROOT.exists() and not ROOT.parent.exists()
  ROOT.parent.mkdir(mode=0o755);parent_created=True
  ROOT.mkdir(mode=0o755);created=True
  for name,(b,mode) in blobs.items():
   p=ROOT/name
   p.parent.mkdir(parents=True,exist_ok=True)
   assert p.parent.resolve().is_relative_to(ROOT) and not p.exists()
   fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,mode)
   with os.fdopen(fd,"wb") as f:f.write(b)
   os.chmod(p,mode)
   assert p.is_file() and not p.is_symlink() and sha(p.read_bytes())==sha(b) and stat.S_IMODE(p.stat().st_mode)==mode
   verified+=1;check_cap()
  for row in rows:
   p=ROOT/row["path"]
   assert p.stat().st_size==row["bytes"] and sha(p.read_bytes())==row["sha256"] and stat.S_IMODE(p.stat().st_mode)==row["mode"]
  assert sha(UPLOAD.read_bytes())==ARCHIVE_SHA
 result["all202FilesBytesHashesModesMatch"]=True
 result["additionalPayloadManifestVerified"]=verified==203
 result["fixtureFilesIncludingManifest"]=191
 result["swiftFilesIncludingManifestsAndProvenance"]=165
 result["privateHarnessSwiftFiles"]=3
 result["projectedPackageManifests"]=2
 result["originalPackageManifestProvenanceFiles"]=1
 result["originalSwiftSuffixRowsBoundBySourceManifest"]=160
 result["originalTargetAndTestSwiftFiles"]=159
 result["originalSourceManifestRows"]=173
 result["freshWholeOriginalTargetSwiftCount"]=104
 result["freshWholeScriptExtensionsSwiftCount"]=88
 result["frozenControllerFlagsRemainFalse"]=True
 result["sourceModesExplicitlyNormalizedToFrozenManifest0644"]=True
 result["controllerConfigSHA256"]=sha((ROOT/"controller/RUN_CONFIG.json").read_bytes())
 result["controlSourceReverseReviewSHA256"]=sha((ROOT/"SourceOnly/CONTROL-SOURCE-REVERSE.json").read_bytes())
 post=sample();result["postflight"]=post
 assert post["pressure"]==1 and post["availableBytes"]>=int(2.5*1024**3) and post["swapouts"]==second["swapouts"]
 assert post["freeBytes"]>=PEER+OS
 result["status"]="MATERIALIZED_SOURCE_ONLY_FULL_HASH_MODE_MATCH"
except BaseException as exc:
 result["status"]="STAGE_FAILED_OR_BLOCKED"
 result["error"]=type(exc).__name__+": "+str(exc)
finally:
 signal.alarm(0)
 result["finishedAtUTC"]=utc();result["elapsedSeconds"]=time.monotonic()-started
 result["targetCreated"]=created;result["parentCreated"]=parent_created;result["verifiedWrittenFiles"]=verified
 result["observedPeakAllocatedBytes"]=peak
 if created:
  out=ROOT/"MATERIALIZATION.json"
  assert not out.exists()
  out.write_text(json.dumps(result,indent=2)+"\n")
  total=check_cap()
  result["allocatedBytesIncludingReceiptAndUpload"]=total
  result["observedPeakAllocatedBytes"]=peak
  out.write_text(json.dumps(result,indent=2)+"\n")
  assert scope_bytes()<=CAP
  print(json.dumps({"status":result["status"],"receipt":str(out),"receiptSHA256":sha(out.read_bytes()),"allocatedBytes":scope_bytes(),"verifiedFiles":verified,"all202":result.get("all202FilesBytesHashesModesMatch",False),"configSHA256":result.get("controllerConfigSHA256"),"controlSourceReverseReviewSHA256":result.get("controlSourceReverseReviewSHA256"),"elapsedSeconds":result["elapsedSeconds"],"nativeBuildAuthorized":False,"prepareExecuted":False,"compileExecuted":False,"testsExecuted":0,"error":result.get("error")}))
 else:print(json.dumps(result))
sys.exit(0 if result["status"]=="MATERIALIZED_SOURCE_ONLY_FULL_HASH_MODE_MATCH" else 1)
