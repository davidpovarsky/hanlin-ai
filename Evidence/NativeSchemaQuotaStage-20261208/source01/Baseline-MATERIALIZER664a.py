
import os,sys,pathlib,json,hashlib,tarfile,stat,subprocess,re,time,datetime,signal
ROOT=pathlib.Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
UPLOAD=pathlib.Path("/Users/m1/sentinelx/uploads/shortcuts-request-file-3be487f3/native11-stage01/source-payload-682c5c96.tar.gz")
ARCHIVE_SHA="682c5c96a2030007a785301b1b7343a16914110e50dca4164204222c38636ff7"
MANIFEST_SHA="1bcbcc3e13cd2e8e81ba4c1991829f83aa293d23c2f2e1037747e534908b4a64"
CAP=16*1024**2;PEER=34*1024**3;OS=4*1024**3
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
result={"scope":"SOURCE_MATERIALIZATION_ONLY","sourceCommit":"af437518b474f38bacec7325d0fc888d1b79483c","owner":"/root/miniapps_share","agentID":"agent-9c293c1cf55e4140a146da3aff2a16c1","conversationID":"conv-3be487f363704f81bcec61339386b15f","startedAtUTC":utc(),"pid":os.getpid(),"uid":os.getuid(),"root":str(ROOT),"upload":str(UPLOAD),"archiveSHA256":ARCHIVE_SHA,"stageCapBytes":CAP,"peerReserveBytes":PEER,"osMarginBytes":OS,"prepareExecuted":False,"producerObjectsCopied":False,"compileExecuted":False,"testsExecuted":0,"deviceAction":False,"nativeBuildAuthorized":False}
try:
 assert os.getuid()==501
 assert not ROOT.exists() and not ROOT.is_symlink(),"Target already exists"
 assert not ROOT.parent.exists() and not ROOT.parent.is_symlink(),"Dedicated parent already exists"
 for p in [ROOT.parent.parent,pathlib.Path("/Users/m1")]:
  assert p.is_dir() and not p.is_symlink() and p.resolve()==p and p.stat().st_uid==501
 assert UPLOAD.is_file() and not UPLOAD.is_symlink() and UPLOAD.stat().st_size==378168
 assert sha(UPLOAD.read_bytes())==ARCHIVE_SHA
 first=sample();time.sleep(1);second=sample()
 raw=call(["/bin/ps","-axo","uid=,pid=,comm="]);rows=[x.split(None,2) for x in raw.splitlines()]
 assert all(len(x)==3 for x in rows)
 uid_count=sum(1 for x in rows if int(x[0])==501)
 uid_headroom=int(call(["/usr/sbin/sysctl","-n","kern.maxprocperuid"]))-uid_count
 global_headroom=int(call(["/usr/sbin/sysctl","-n","kern.maxproc"]))-len(rows)
 assert uid_headroom>=128 and global_headroom>=128
 assert first["pressure"]==second["pressure"]==1
 assert min(first["availableBytes"],second["availableBytes"])>=int(2.5*1024**3)
 assert first["swapouts"]==second["swapouts"]
 assert min(first["freeBytes"],second["freeBytes"])>=PEER+OS+CAP
 result["admission"]={"first":first,"second":second,"uidHeadroom":uid_headroom,"globalHeadroom":global_headroom,"requiredFreeBytes":PEER+OS+CAP}
 with tarfile.open(UPLOAD,"r:gz") as archive:
  members=archive.getmembers();names=[m.name for m in members]
  assert len(names)==193 and len(set(names))==193 and len({x.casefold() for x in names})==193
  for m in members:
   p=pathlib.PurePosixPath(m.name)
   assert m.isfile() and not m.issym() and not m.islnk()
   assert not p.is_absolute() and ".." not in p.parts and p.as_posix()==m.name and m.size>=0
   assert 0<=m.mode<=0o777
  manifest_bytes=archive.extractfile("SOURCE-PAYLOAD-MANIFEST.json").read()
  assert sha(manifest_bytes)==MANIFEST_SHA
  manifest=json.loads(manifest_bytes);rows=manifest["files"]
  assert len(rows)==manifest["fileCount"]==192 and manifest["nativeBuildAuthorized"] is False
  expected={x["path"]:x for x in rows};assert len(expected)==192
  assert set(names)==set(expected)|{"SOURCE-PAYLOAD-MANIFEST.json"}
  assert sum(x["bytes"] for x in rows)==manifest["totalBytes"]==1860879
  assert sum(m.size for m in members)<3*1024**2
  blobs={}
  for m in members:
   b=archive.extractfile(m).read()
   assert len(b)==m.size
   if m.name in expected:
    row=expected[m.name]
    assert len(b)==row["bytes"] and sha(b)==row["sha256"] and m.mode==row["mode"],m.name
   blobs[m.name]=(b,m.mode)
  assert sha(blobs["controller/RUN_CONFIG.json"][0])=="75b812d0e465d9f0d69d7012c38d2871a41880dffcbdfa176ba485963993fcab"
  assert json.loads(blobs["controller/RUN_CONFIG.json"][0])["nativeBuildAuthorized"] is False
  assert sha(blobs["ROOT-SOURCE-REVIEW.json"][0])=="b3d9d11d5e47730dc8b8660109cfe4d2e2ab3783182c1ed4258144911ced6985"
  assert sha(blobs["fixture/FIXTURE_COMPLETE_MANIFEST.json"][0])=="737a8de6ee29ff4e12b85af258029dfa629e22889730e13145be5b6a9645b966"
  assert sha(blobs["fixture/SOURCE_MANIFEST.json"][0])=="943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727"
  swift_paths={x["path"] for x in rows if x["path"].endswith(".swift")}
  source_rows=json.loads(blobs["fixture/SOURCE_MANIFEST.json"][0])["sourceFiles"]
  original_swift={"fixture/"+x["path"] for x in source_rows if x["path"].endswith(".swift") and not x["path"].startswith("provenance/")}
  private_swift={"fixture/host/Sources/HanlinRequestFileHost.swift","fixture/host/Sources/NativeLinkIdentity.swift","fixture/packages/HanlinRequestFileNativeHost/Sources/HanlinRequestFileNativeHost/NativeHost.swift"}
  projected_manifests={"fixture/packages/HanlinPlatform/Package.swift","fixture/packages/HanlinRequestFileNativeHost/Package.swift"}
  original_manifest={"fixture/provenance/OriginalHanlinPlatformPackage.swift"}
  assert len(original_swift)==147 and len(swift_paths)==153,"Swift source/manifest count"
  assert swift_paths==original_swift|private_swift|projected_manifests|original_manifest,"Exact original/private/manifest Swift paths"
  assert not any(x["path"].endswith((".o",".swiftmodule")) for x in rows)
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
 result["all192FilesBytesHashesModesMatch"]=True
 result["additionalPayloadManifestVerified"]=verified==193
 result["swiftFilesIncludingManifestsAndProvenance"]=153
 result["privateHarnessSwiftFiles"]=3
 result["projectedPackageManifests"]=2
 result["originalPackageManifestProvenanceFiles"]=1
 result["originalSwiftFilesBoundBySourceManifest"]=147
 result["originalSourceEntriesBoundByRootReview"]=161
 result["freshWholeScriptExtensionsSwiftCount"]=87
 result["controllerConfigSHA256"]=sha((ROOT/"controller/RUN_CONFIG.json").read_bytes())
 result["rootReviewSHA256"]=sha((ROOT/"ROOT-SOURCE-REVIEW.json").read_bytes())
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
  print(json.dumps({"status":result["status"],"receipt":str(out),"receiptSHA256":sha(out.read_bytes()),"allocatedBytes":scope_bytes(),"verifiedFiles":verified,"all192":result.get("all192FilesBytesHashesModesMatch",False),"configSHA256":result.get("controllerConfigSHA256"),"rootReviewSHA256":result.get("rootReviewSHA256"),"elapsedSeconds":result["elapsedSeconds"],"nativeBuildAuthorized":False,"prepareExecuted":False,"compileExecuted":False,"testsExecuted":0,"error":result.get("error")}))
 else:print(json.dumps(result))
sys.exit(0 if result["status"]=="MATERIALIZED_SOURCE_ONLY_FULL_HASH_MODE_MATCH" else 1)
