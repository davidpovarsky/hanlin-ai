"""Read-only SDK admission/source contract; original stable regular-file reader and installed manager APIs."""
from pathlib import Path
import argparse, base64, datetime, hashlib, json, os, re, stat, subprocess, sys, types

ROOT=Path("/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3")
SOURCE=ROOT/"sdk"
UPLOAD=Path("/Users/m1/sentinelx/uploads/shortcuts-share-e959-1f1-3be487f3/stage01")
OWNER="/root/miniapps_share"
SOURCE_COMMIT="1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8"
SOURCE_CLOSURE_SHA256="340bd7f900c4c0d51e771b3d421c13463c02f46caed0cf299ed3ab2701052a54"
HELPER_ROOT=Path("/Users/m1/.local/share/mac-storage")
HELPERS=(
 {"path":"/Users/m1/.local/bin/mac-storage","bytes":120,"sha256":"7c44295da9f650a6cebbc9fa155c2583592bf8b5da4aaf6a76301e47c4af8530"},
 {"path":str(HELPER_ROOT/"mac_storage.py"),"bytes":33379,"sha256":"612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9"},
 {"path":str(HELPER_ROOT/"storage_pressure_v4.py"),"bytes":12258,"sha256":"6444822d29833c700ef25d8cc73c9afc474d589a6b66851bee5d1f237f3218c3"},
 {"path":str(HELPER_ROOT/"storage_retire_v4.py"),"bytes":13112,"sha256":"7119ab0db1026d2537d855b16d807d01a6b8705549080dd605ef530ec33eb15a"},
)
PYTHON=Path("/opt/homebrew/opt/python@3.12/libexec/bin/python3")
XCODEGEN=Path("/opt/homebrew/bin/xcodegen")
LOCK=Path("/Users/m1/.local/state/mac-storage/locks")/(hashlib.sha256(str(SOURCE).encode()).hexdigest()[:24]+".workspace.lock")
PIN=(json.dumps({"owner":OWNER,"nativeDispatcher":"/root","sourceCommit":SOURCE_COMMIT,"workspace":str(SOURCE),"scope":"OWN_SDK_SOURCE_AND_EVIDENCE_PERSISTENT_PIN","cleanupAuthorized":False},sort_keys=True,indent=2)+"\n").encode()
def _resume_regular(path,row,uid):
 path=Path(path)
 assert path.is_absolute() and ".." not in path.parts and path.resolve(strict=True)==path,str(path)
 before=path.lstat()
 assert stat.S_ISREG(before.st_mode) and before.st_uid==uid and before.st_nlink==1,str(path)
 assert type(row["mode"]) is int and stat.S_IMODE(before.st_mode)==row["mode"],str(path)
 assert before.st_size==row["bytes"] and re.fullmatch(r"[0-9a-f]{64}",row["sha256"]),str(path)
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW)
 try:
  opened=os.fstat(fd)
  assert (opened.st_dev,opened.st_ino)==(before.st_dev,before.st_ino),str(path)
  digest=hashlib.sha256()
  with os.fdopen(fd,"rb",closefd=False) as stream:
   for block in iter(lambda:stream.read(1024*1024),b""):digest.update(block)
  after=os.fstat(fd)
 finally:os.close(fd)
 final=path.lstat()
 identity=lambda s:(s.st_dev,s.st_ino,s.st_size,s.st_mode,s.st_uid,s.st_nlink,s.st_mtime_ns)
 assert identity(before)==identity(opened)==identity(after)==identity(final),str(path)
 assert digest.hexdigest()==row["sha256"],str(path)
 return {"path":str(path),"bytes":before.st_size,"sha256":row["sha256"],"mode":row["mode"],"uid":before.st_uid,"nlink":before.st_nlink,"device":before.st_dev,"inode":before.st_ino,"mtimeNS":before.st_mtime_ns}

def _raw_exact(path,row,uid):
 first=_resume_regular(path,row,uid)
 data=Path(path).read_bytes()
 assert len(data)==row["bytes"] and hashlib.sha256(data).hexdigest()==row["sha256"],str(path)
 assert _resume_regular(path,row,uid)==first,str(path)
 return data

def _directory(path,uid=None):
 path=Path(path);before=path.lstat()
 assert path.is_absolute() and ".." not in path.parts and path.resolve(strict=True)==path and stat.S_ISDIR(before.st_mode),str(path)
 assert uid is None or before.st_uid==uid,str(path)
 return {"path":str(path),"mode":stat.S_IMODE(before.st_mode),"uid":before.st_uid,"device":before.st_dev,"inode":before.st_ino}

def _tool(path):
 requested=Path(path);canonical=requested.resolve(strict=True);info=canonical.lstat()
 assert stat.S_ISREG(info.st_mode) and info.st_uid in (0,501) and info.st_nlink==1 and 0<info.st_size<=64*1024**2,str(path)
 raw=canonical.read_bytes()
 row={"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"mode":stat.S_IMODE(info.st_mode)}
 observed=_resume_regular(canonical,row,info.st_uid)
 assert requested.resolve(strict=True)==canonical,str(path)
 return {"requestedPath":str(requested),"identity":observed}

def root_authority(encoded,expected_sha,scope,peer,ledger):
 raw=base64.b64decode(encoded,validate=True)
 assert 0<len(raw)<=65536 and hashlib.sha256(raw).hexdigest()==expected_sha,"Root authority bytes"
 value=json.loads(raw)
 assert value["owner"]=="/root" and value["sourceOwner"]==OWNER and value["sourceCommit"]==SOURCE_COMMIT
 assert value["scope"]==scope and value["authorized"] is True and value["workspace"]==str(ROOT)
 assert value["peerLedgerReference"]==ledger and ledger
 minimum=value["minimumPeerReserveBytes"]
 assert type(minimum) is int and minimum>=0 and type(peer) is int and peer>=minimum,"Exact Root same-host peer minimum"
 assert re.fullmatch(r"[0-9a-f]{64}",value["currentPeerLedgerSHA256"] or "")
 assert value["hostname"]==os.uname().nodename and value["expectedUID"]==os.getuid()==501
 return raw,value

def observe_qualification(expected_hostname,developer_dir):
 assert sys.platform=="darwin" and os.getuid()==501 and os.uname().nodename==expected_hostname
 assert sys.version_info[:2]==(3,12) and Path(sys.executable).resolve(strict=True)==PYTHON.resolve(strict=True)
 assert developer_dir in ("/Applications/Xcode.app/Contents/Developer","/Applications/Xcode_27.2.app/Contents/Developer")
 _directory(ROOT.parent,501);_directory(Path("/Users/m1"),501);_directory(HELPER_ROOT,501)
 _directory(LOCK.parent,501);_directory(Path(developer_dir))
 assert not os.path.lexists(ROOT) and not os.path.lexists(UPLOAD),"Future SDK target/upload namespace must be absent"
 helper_rows=[]
 for expected in HELPERS:
  info=Path(expected["path"]).lstat()
  row=dict(expected,mode=stat.S_IMODE(info.st_mode))
  helper_rows.append(_resume_regular(Path(expected["path"]),row,501))
 tools=[_tool(PYTHON),_tool(XCODEGEN),_tool(Path(developer_dir)/"usr/bin/xcodebuild"),_tool(Path(developer_dir).parent/"version.plist")]
 env=dict(os.environ);env["DEVELOPER_DIR"]=developer_dir;env["PYTHONDONTWRITEBYTECODE"]="1"
 versions=[]
 for argv in (["/usr/bin/xcodebuild","-version"],["/usr/bin/xcrun","swift","--version"],[str(XCODEGEN),"--version"]):
  p=subprocess.run(argv,env=env,text=True,capture_output=True,timeout=3)
  assert p.returncode==0 and 0<len(p.stdout)<=4096 and len(p.stderr)<=4096,str(argv)
  versions.append({"argv":argv,"returnCode":p.returncode,"stdout":p.stdout,"stderr":p.stderr,"timeoutSeconds":3})
 lock_observation={"path":str(LOCK),"exists":os.path.lexists(LOCK),"writes":0}
 if lock_observation["exists"]:
  s=LOCK.lstat()
  assert LOCK.resolve(strict=True)==LOCK and stat.S_ISREG(s.st_mode) and s.st_uid==501 and s.st_nlink==1
  lock_observation.update(mode=stat.S_IMODE(s.st_mode),bytes=s.st_size,device=s.st_dev,inode=s.st_ino)
 for row in helper_rows:assert _resume_regular(Path(row["path"]),row,501)==row
 for tool in tools:
  assert Path(tool["requestedPath"]).resolve(strict=True)==Path(tool["identity"]["path"])
  assert _resume_regular(Path(tool["identity"]["path"]),tool["identity"],tool["identity"]["uid"])==tool["identity"]
 assert not os.path.lexists(ROOT) and not os.path.lexists(UPLOAD)
 return {"status":"SDK_INSTALLED_HELPERS_AND_ROUTE_OBSERVED_READ_ONLY","owner":"/root","sourceOwner":OWNER,"sourceCommit":SOURCE_COMMIT,
  "sourceClosureSHA256":SOURCE_CLOSURE_SHA256,"hostname":expected_hostname,"uid":501,"pythonVersion":sys.version,
  "pythonExecutable":str(Path(sys.executable).resolve()),"developerDir":developer_dir,"helpers":helper_rows,"tools":tools,"versions":versions,
  "workspace":str(ROOT),"upload":str(UPLOAD),"namespaceAbsenceObserved":True,"lockObservation":lock_observation,
  "workspaceLockAcquired":False,"managerImported":False,"planExecuted":False,"maintenanceExecuted":False,"filesWritten":0,
  "stagingAuthorized":False,"generationAuthorized":False,"nativeBuildAuthorized":False,"nativeTestAuthorized":False}

def verify_qualification(raw,expected_sha,expected_hostname,require_absent):
 assert 0<len(raw)<=65536 and hashlib.sha256(raw).hexdigest()==expected_sha
 q=json.loads(raw)
 assert q["status"]=="SDK_INSTALLED_HELPERS_AND_ROUTE_OBSERVED_READ_ONLY"
 assert q["owner"]=="/root" and q["sourceOwner"]==OWNER and q["sourceCommit"]==SOURCE_COMMIT
 assert q["sourceClosureSHA256"]==SOURCE_CLOSURE_SHA256 and q["workspace"]==str(ROOT) and q["upload"]==str(UPLOAD)
 assert q["hostname"]==expected_hostname==os.uname().nodename and q["uid"]==os.getuid()==501 and sys.platform=="darwin"
 assert q["pythonExecutable"]==str(Path(sys.executable).resolve())==str(PYTHON.resolve()) and sys.version_info[:2]==(3,12)
 assert q["pythonVersion"]==sys.version and q["namespaceAbsenceObserved"] is True
 assert q["filesWritten"]==0 and all(q[key] is False for key in ("managerImported","planExecuted","maintenanceExecuted","workspaceLockAcquired","stagingAuthorized","generationAuthorized","nativeBuildAuthorized","nativeTestAuthorized"))
 assert len(q["helpers"])==4 and {x["path"] for x in q["helpers"]}=={x["path"] for x in HELPERS}
 for expected in HELPERS:
  row=next(x for x in q["helpers"] if x["path"]==expected["path"])
  assert all(row[key]==expected[key] for key in ("path","bytes","sha256"))
  assert _resume_regular(Path(row["path"]),row,501)==row
 assert q["developerDir"] in ("/Applications/Xcode.app/Contents/Developer","/Applications/Xcode_27.2.app/Contents/Developer")
 _directory(Path(q["developerDir"]));_directory(ROOT.parent,501);_directory(HELPER_ROOT,501)
 expected_tools={str(PYTHON),str(XCODEGEN),str(Path(q["developerDir"])/"usr/bin/xcodebuild"),str(Path(q["developerDir"]).parent/"version.plist")}
 assert len(q["tools"])==4 and {x["requestedPath"] for x in q["tools"]}==expected_tools
 for tool in q["tools"]:
  row=tool["identity"]
  assert Path(tool["requestedPath"]).resolve(strict=True)==Path(row["path"])
  assert _resume_regular(Path(row["path"]),row,row["uid"])==row
 if require_absent:assert not os.path.lexists(ROOT),"SDK target already exists"
 return q

def load_original_manager(q):
 assert q["sourceCommit"]==SOURCE_COMMIT
 modules={}
 for name in ("storage_pressure_v4","storage_retire_v4","mac_storage"):
  assert name not in sys.modules,"Preloaded storage helper is not the qualified source"
  path=HELPER_ROOT/(name+".py");row=next(x for x in q["helpers"] if x["path"]==str(path))
  raw=_raw_exact(path,row,501)
  module=types.ModuleType(name);module.__file__=str(path)
  sys.modules[name]=module
  try:exec(compile(raw,str(path),"exec"),module.__dict__)
  except BaseException:
   sys.modules.pop(name,None);raise
  modules[name]=module
 manager=modules["mac_storage"]
 assert manager.STATE==LOCK.parent.parent and manager.ROOT==ROOT.parent
 return manager

def verify_manual_context(raw,expected_sha,q,qualification_sha):
 assert 0<len(raw)<=65536 and hashlib.sha256(raw).hexdigest()==expected_sha
 value=json.loads(raw)
 assert value["status"]=="SDK_ORIGINAL_MANUAL_CONTEXT_ACCEPTED_FOR_GENERATION_ONLY"
 assert value["owner"]=="/root" and value["sourceCommit"]==SOURCE_COMMIT and value["workspace"]==str(SOURCE)
 assert value["qualificationSHA256"]==qualification_sha and value["hostname"]==q["hostname"]
 assert value["managerSHA256"]==HELPERS[1]["sha256"] and value["maintenanceExecuted"] is False and value["leaseWritten"] is False
 assert value["nativeBuildAuthorized"] is False and value["nativeTestAuthorized"] is False
 plan=value["plan"]
 assert plan["workspace"]==str(SOURCE) and plan["project"]=="iTorahShortcutsKit" and plan["profile"]=="share-e959-1f1-actions-iossim-source5"
 assert plan["workspace_lock_key"]==LOCK.name
 assert re.fullmatch(r"[0-9a-f]{24}",plan["job_key"]) and re.fullmatch(r"[0-9a-f]{24}",plan["package_key"])
 assert plan["derived"]=="/Users/m1/caches/managed/derived/"+plan["job_key"]
 assert plan["sources"]=="/Users/m1/caches/managed/sources/"+plan["job_key"]
 assert plan["packages"]=="/Users/m1/caches/managed/packages/"+plan["package_key"]
 assert value["dependencyFiles"]==[{'path': '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Package.swift', 'sha256': '4ec9bd793dcf3fca0e1a79dff942cb578f5b6a81c19418cfb34cd8a42cd5375e'}, {'path': '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab/Vendor/HanlinSDK/Package.swift', 'sha256': 'ee6f3d280606a96678b2f3342b2e17920e4c05fa5eaada28160024c5a569be8b'}, {'path': '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab/HanlinSDK.lock.json', 'sha256': 'f49f8f259228bfe5e2c23dde518b8e06ae69b58409974e1713a72bb7d64f023a'}]
 assert value["planToolVersion"]==next(x["stdout"] for x in q["versions"] if x["argv"]==["/usr/bin/xcodebuild","-version"])
 lock_row=value["lockIdentity"]
 assert lock_row["path"]==str(LOCK) and lock_row["bytes"]==0 and lock_row["sha256"]==hashlib.sha256(b"").hexdigest()
 assert _resume_regular(LOCK,lock_row,501)==lock_row
 pin_row={"bytes":len(PIN),"sha256":hashlib.sha256(PIN).hexdigest(),"mode":0o644}
 _resume_regular(ROOT/".storage-pin",pin_row,501)
 assert value["workspacePinSHA256"]==pin_row["sha256"]
 assert value["externalCachesCreated"]==[] and value["externalCachePinsCreated"]==[],"Generation has no external cache allocation"
 return value

# Minimal caller bindings only; every qualification_contract function above is byte-exact.
import signal,time
root=ROOT
controller=ROOT/"controller"
fixture=SOURCE
SOURCE_MANIFEST_SHA="a1ba4a041fe800acf4c52333139c652ad04d70529eaf78837b737890b38946b8"
CONTROL_MANIFEST_SHA="959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e"
CONFIG_SHA="6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c"
SOURCE_PACKET_SHA="f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff"
PROFILE_PACKET_SHA="9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5"
CONTROL_PACKET_SHA=None
CONTROL_PACKET_BYTES=None
QUALIFICATION_SHA="6617fc666500920327283438ae1f2c4c59bf5f905abf58403ac41d118ceab46e"
QUALIFICATION_BYTES=5523
RESULT_PATH=ROOT/"admission/MANUAL-CONTEXT.json"
CAP=64*1024**2
OS_MARGIN=4*1024**3
source_rows=[]
cfg={}
output_paths=("sdk/Examples/ActionsLab/Generated/Host", "sdk/Examples/ActionsLab/Generated/ComposeShare", "sdk/Examples/ActionsLab/Generated/ComposeAction", "sdk/Examples/ActionsLab/Generated/SpotlightPreview", "sdk/Examples/ActionsLab/iTorahActionsLab.xcodeproj")
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def probe():
 p=subprocess.run([sys.executable,str(controller/"resource_probe.py"),str(root)],text=True,capture_output=True,timeout=4)
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
def source_exact(outputs):
 expected={row["path"]:row for row in source_rows}
 allowed_dirs={Path(rel).parent.as_posix() for rel in expected}
 for rel in list(allowed_dirs):allowed_dirs.update(p.as_posix() for p in Path(rel).parents)
 observed=set()
 for input_root in (root/"sdk",root/"hanlin-fixture"):
  for base,dirs,names in os.walk(input_root,followlinks=False):
   for name in dirs+names:
    p=Path(base)/name;info=p.lstat();rel=p.relative_to(root).as_posix()
    if p.is_symlink() or info.st_uid!=501:return False
    if p.resolve(strict=True)!=p:return False
    in_output=any(rel==prefix or rel.startswith(prefix+"/") for prefix in output_paths)
    if stat.S_ISDIR(info.st_mode):
     if not in_output and rel not in allowed_dirs:return False
    elif stat.S_ISREG(info.st_mode):
     if info.st_nlink!=1:return False
     if rel in expected:
      row=expected[rel]
      if stat.S_IMODE(info.st_mode)!=row["mode"] or info.st_size!=row["bytes"] or sha(p)!=row["sha256"]:return False
      observed.add(rel)
     elif not in_output:return False
    else:return False
 return observed==set(expected) and sha(root/"SOURCE-MANIFEST.json")==cfg["sourceManifestSHA256"]

if __name__=="__main__":
 ap=argparse.ArgumentParser()
 ap.add_argument("--root-admission-sha256",required=True)
 ap.add_argument("--root-authority-base64",required=True)
 ap.add_argument("--peer-ledger-reference",required=True)
 ap.add_argument("--peer-reserve-bytes",type=int,required=True)
 ap.add_argument("--operation-source-sha256",required=True)
 args=ap.parse_args()
 assert re.fullmatch(r"[0-9a-f]{64}",args.root_admission_sha256)
 assert re.fullmatch(r"[0-9a-f]{64}",args.operation_source_sha256)
 assert args.peer_reserve_bytes>=0 and args.peer_ledger_reference
 start=time.monotonic();deadline=start+30.0
 code=1;managed=None;lock_created=False;lock_identity=None;receipt_created=False;receipt_written=False
 receipt={"status":"SDK_MANUAL_CONTEXT_FAILED_OR_BLOCKED","owner":"/root","sourceOwner":OWNER,"sourceCommit":SOURCE_COMMIT,
  "workspace":str(SOURCE),"rootAdmissionSHA256":args.root_admission_sha256,"operationSourceSHA256":args.operation_source_sha256,
  "observerPID":os.getpid(),"observerPGID":os.getpgrp(),"startedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
  "bodyDeadlineSeconds":30,"outerSeconds":45,"ownCapBytes":CAP,"osMarginBytes":OS_MARGIN,
  "peerReserveBytes":args.peer_reserve_bytes,"peerLedgerReference":args.peer_ledger_reference,
  "planExecuted":False,"managerImported":False,"workspaceLockAcquired":False,"workspaceLockReleased":False,
  "maintenanceExecuted":False,"leaseWritten":False,"externalCachesCreated":[],"externalCachePinsCreated":[],
  "generationAuthorized":False,"nativeBuildAuthorized":False,"nativeTestAuthorized":False,"rootAcceptance":None,"authorized":False,
  "independentProcessClosureRequired":True,"independentClosureSHA256":None,"resultPath":str(RESULT_PATH)}
 def expired(signum,frame):
  raise TimeoutError("Exact SDK original manual context exceeded30s")
 signal.signal(signal.SIGALRM,expired);signal.setitimer(signal.ITIMER_REAL,30.0)
 try:
  assert sys.flags.no_site and sys.dont_write_bytecode
  assert os.getpid()==os.getpgrp(),"Root must dispatch this observer in its own process group"
  authority_raw,authority=root_authority(args.root_authority_base64,args.root_admission_sha256,
   "SDK_ORIGINAL_MANUAL_CONTEXT_ONLY",args.peer_reserve_bytes,args.peer_ledger_reference)
  assert authority["operationSourceSHA256"]==args.operation_source_sha256
  assert re.fullmatch(r"[0-9a-f]{64}",QUALIFICATION_SHA or "") and type(QUALIFICATION_BYTES) is int and 0<QUALIFICATION_BYTES<=65536
  assert re.fullmatch(r"[0-9a-f]{64}",CONTROL_PACKET_SHA or "") and type(CONTROL_PACKET_BYTES) is int and 0<CONTROL_PACKET_BYTES<=4*1024**2
  assert authority["qualificationSHA256"]==QUALIFICATION_SHA
  assert authority["sourceManifestSHA256"]==SOURCE_MANIFEST_SHA and authority["sourcePacketSHA256"]==SOURCE_PACKET_SHA
  assert authority["controllerManifestSHA256"]==CONTROL_MANIFEST_SHA and authority["controllerPacketSHA256"]==CONTROL_PACKET_SHA
  assert authority["controllerConfigSHA256"]==CONFIG_SHA and authority["profilePacketSHA256"]==PROFILE_PACKET_SHA
  assert authority["bodyDeadlineSeconds"]==30 and authority["outerSeconds"]==45 and authority["ownCapBytes"]==CAP
  assert authority["resultPath"]==str(RESULT_PATH) and authority["resultMode"]==0o644
  assert all(authority[key] is False for key in ("generationAuthorized","nativeBuildAuthorized","nativeTestAuthorized",
   "globalMaintenanceAuthorized","handwrittenLeaseAuthorized","externalCachesAuthorized"))
  for key in ("qualificationRootAcceptanceSHA256","qualificationIndependentClosureSHA256",
   "stageMaterializationSHA256","stageAuthoritySHA256","stageIndependentClosureSHA256","stageRootAcceptanceSHA256"):
   assert re.fullmatch(r"[0-9a-f]{64}",authority[key] or ""),key
  receipt["currentPeerMinimumBytes"]=authority["minimumPeerReserveBytes"]
  receipt["currentPeerLedgerSHA256"]=authority["currentPeerLedgerSHA256"]
  receipt["hostname"]=authority["hostname"]
  for path in (ROOT,ROOT/"sdk",ROOT/"hanlin-fixture",controller,ROOT/"admission",LOCK.parent):
   _directory(path,501)
  assert not os.path.lexists(RESULT_PATH),"Existing manual-context receipt must not be overwritten"
  assert not os.path.lexists(ROOT/"execution-generate01") and not os.path.lexists(ROOT/"execution-overlay01")
  assert all(not os.path.lexists(ROOT/path) for path in output_paths)

  qualification_path=ROOT/"admission/INSTALLED-QUALIFICATION.json"
  qualification_raw=_raw_exact(qualification_path,{"bytes":QUALIFICATION_BYTES,"sha256":QUALIFICATION_SHA,"mode":0o644},501)
  qualification=verify_qualification(qualification_raw,QUALIFICATION_SHA,authority["hostname"],False)
  assert os.environ.get("DEVELOPER_DIR")==qualification["developerDir"],"Use the actual qualified developer directory"
  receipt["qualificationSHA256"]=QUALIFICATION_SHA
  receipt["qualificationRootAcceptanceSHA256"]=authority["qualificationRootAcceptanceSHA256"]
  receipt["qualificationIndependentClosureSHA256"]=authority["qualificationIndependentClosureSHA256"]

  source_manifest_raw=_raw_exact(ROOT/"SOURCE-MANIFEST.json",{"bytes":599897,"sha256":SOURCE_MANIFEST_SHA,"mode":0o644},501)
  source_document=json.loads(source_manifest_raw)
  assert source_document["baseCommit"]==SOURCE_COMMIT and source_document["sourceClosureSHA256"]==SOURCE_CLOSURE_SHA256
  assert source_document["counts"]=={"files":1257,"sourceBytes":38073635,"immutableFiles":1257}
  source_rows=source_document["files"]
  assert len(source_rows)==len({row["path"] for row in source_rows})==1257
  assert all(row["mutableByOriginalGenerator"] is False for row in source_rows)
  assert source_document["newOutputRootsOnly"]==list(output_paths)
  control_manifest_raw=_raw_exact(ROOT/"CONTROLLER-MANIFEST.json",{"bytes":2106,"sha256":CONTROL_MANIFEST_SHA,"mode":0o644},501)
  control_document=json.loads(control_manifest_raw)
  assert control_document["sourceCommit"]==SOURCE_COMMIT and control_document["destination"]==str(ROOT)
  assert control_document["sourceManifestSHA256"]==SOURCE_MANIFEST_SHA and control_document["sourcePacketSHA256"]==SOURCE_PACKET_SHA
  assert control_document["fileCount"]==len(control_document["files"])==7
  assert {row["path"] for row in control_document["files"]}=={
   "controller/run_native.py","controller/phase_guard.py","controller/resource_probe.py","controller/qualification_contract.py",
   "controller/RUN_CONFIG.json",".storage-pin","SOURCE-MANIFEST.json"}
  for row in control_document["files"]:_resume_regular(ROOT/row["path"],row,501)
  assert _raw_exact(ROOT/".storage-pin",{"bytes":len(PIN),"sha256":hashlib.sha256(PIN).hexdigest(),"mode":0o644},501)==PIN
  config_raw=_raw_exact(controller/"RUN_CONFIG.json",{"bytes":3913,"sha256":CONFIG_SHA,"mode":0o644},501)
  cfg=json.loads(config_raw)
  assert cfg["sourceManifestSHA256"]==SOURCE_MANIFEST_SHA
  assert cfg["owner"]==OWNER and cfg["sourceCommit"]==SOURCE_COMMIT
  assert cfg["phases"]=={phase:{"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,
   "minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None} for phase in ("generate","overlay")}
  assert all(cfg[key] is False for key in ("nativeBuildAuthorized","nativeTestAuthorized","runtimeAuthorized",
   "globalMaintenanceAuthorized","handwrittenLeaseAuthorized"))
  assert all(value is None for key in ("acceptedStage","acceptedQualification","acceptedManualContext","acceptedGeneration")
   for value in cfg[key].values())
  assert cfg["currentNativeAllocationBytes"]==0
  assert source_exact([])
  # All three retained archives and both staged actual proofs remain immutable.
  retained_archive_rows=[]
  for path,row in (
   (ROOT/"SHARE-HOST-SOURCES.tar.gz",{"bytes":85267,"sha256":SOURCE_PACKET_SHA}),
   (ROOT/"HANLIN-SELECTED-PROFILE.tar.gz",{"bytes":17536936,"sha256":PROFILE_PACKET_SHA}),
   (ROOT/"CONTROLLER-PACKET.tar.gz",{"bytes":CONTROL_PACKET_BYTES,"sha256":CONTROL_PACKET_SHA})):
   info=path.lstat()
   retained_archive_rows.append(_resume_regular(path,dict(row,mode=stat.S_IMODE(info.st_mode)),501))
  receipt["retainedArchiveCurrentIdentities"]=retained_archive_rows
  stage_path=ROOT/"MATERIALIZATION.json"
  stage_info=stage_path.lstat();assert 0<stage_info.st_size<=65536
  stage_raw=_raw_exact(stage_path,{"bytes":stage_info.st_size,"sha256":authority["stageMaterializationSHA256"],"mode":0o644},501)
  stage=json.loads(stage_raw)
  assert stage["status"]=="SDK_SOURCE_STAGED_GENERATION_NOT_STARTED"
  assert stage["sourceManifestSHA256"]==SOURCE_MANIFEST_SHA and stage["sourcePacketSHA256"]==SOURCE_PACKET_SHA
  assert stage["profilePacketSHA256"]==PROFILE_PACKET_SHA
  assert stage["controlManifestSHA256"]==CONTROL_MANIFEST_SHA and stage["controlPacketSHA256"]==CONTROL_PACKET_SHA
  assert stage["controllerConfigSHA256"]==CONFIG_SHA and stage["verifiedWrittenFiles"]==1267
  assert stage["installedQualificationSHA256"]==QUALIFICATION_SHA
  assert stage["rootAdmissionSHA256"]==authority["stageAuthoritySHA256"]
  assert stage["compileExecuted"] is False and stage["testsExecuted"]==0 and stage["managerImported"] is False
  stage_authority_path=ROOT/"admission/STAGE-AUTHORITY.json"
  stage_authority_info=stage_authority_path.lstat();assert 0<stage_authority_info.st_size<=65536
  stage_authority_raw=_raw_exact(stage_authority_path,{"bytes":stage_authority_info.st_size,
   "sha256":authority["stageAuthoritySHA256"],"mode":0o644},501)
  receipt["stageMaterializationSHA256"]=authority["stageMaterializationSHA256"]
  receipt["stageRootAcceptanceSHA256"]=authority["stageRootAcceptanceSHA256"]
  receipt["stageIndependentClosureSHA256"]=authority["stageIndependentClosureSHA256"]
  receipt["sourceManifestSHA256"]=SOURCE_MANIFEST_SHA
  receipt["sourcePacketSHA256"]=SOURCE_PACKET_SHA
  receipt["controllerConfigSHA256"]=CONFIG_SHA

  lock_policy=authority["lockDisposition"]
  assert lock_policy["path"]==str(LOCK)
  if lock_policy["kind"]=="CREATE_ABSENT_ONLY":
   assert lock_policy["existingIdentity"] is None and lock_policy["createEmptyLockAuthorized"] is True
   assert not os.path.lexists(LOCK),"Fixed lock became present; no adoption or overwrite"
  else:
   assert lock_policy["kind"]=="USE_EXACT_EXISTING_OWNED_EMPTY"
   assert lock_policy["createEmptyLockAuthorized"] is False
   lock_identity=lock_policy["existingIdentity"]
   assert lock_identity["path"]==str(LOCK) and lock_identity["bytes"]==0
   assert lock_identity["sha256"]==hashlib.sha256(b"").hexdigest()
   assert _resume_regular(LOCK,lock_identity,501)==lock_identity

  first=probe();receipt["preflightFirst"]=first
  time.sleep(1)
  second=probe();receipt["preflightSecond"]=second
  assert first["pressure"]==second["pressure"]==1
  assert min(first["availablePageEstimateBytes"],second["availablePageEstimateBytes"])>=4*1024**3
  assert first["swapouts"]==second["swapouts"]
  assert first["concurrentDisappearedEntries"]==second["concurrentDisappearedEntries"]==0
  assert max(first["ownAllocatedBytes"],second["ownAllocatedBytes"])+65536+4096<CAP
  assert min(first["freeBytes"],second["freeBytes"])>=args.peer_reserve_bytes+OS_MARGIN+CAP
  manager=load_original_manager(qualification);receipt["managerImported"]=True
  assert manager.pinned(ROOT) and manager.pinned(SOURCE),"Original manager must recognize the existing owned persistent pin"
  plan=manager.plan(argparse.Namespace(
   workspace=str(SOURCE),
   project="iTorahShortcutsKit",
   profile="share-e959-1f1-actions-iossim-source5",
   dependency_file=['/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Package.swift', '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab/Vendor/HanlinSDK/Package.swift', '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab/HanlinSDK.lock.json'],
  ))
  receipt["planExecuted"]=True;receipt["plan"]=plan
  assert plan["workspace"]==str(SOURCE) and plan["workspace_lock_key"]==LOCK.name
  assert plan["project"]=="iTorahShortcutsKit" and plan["profile"]=="share-e959-1f1-actions-iossim-source5"
  if lock_policy["kind"]=="CREATE_ABSENT_ONLY":
   assert not os.path.lexists(LOCK)
   # Same fixed empty append-lock convention as run_build, with atomic absent-only/no-follow fencing.
   fd=os.open(LOCK,os.O_WRONLY|os.O_APPEND|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,0o666)
   lock_created=True
   try:
    created_info=os.fstat(fd)
    assert stat.S_ISREG(created_info.st_mode) and created_info.st_uid==501 and created_info.st_nlink==1 and created_info.st_size==0
   finally:os.close(fd)
   lock_identity=_resume_regular(LOCK,{"bytes":0,"sha256":hashlib.sha256(b"").hexdigest(),
    "mode":stat.S_IMODE(created_info.st_mode)},501)
   assert (lock_identity["device"],lock_identity["inode"],lock_identity["mtimeNS"])==(created_info.st_dev,created_info.st_ino,created_info.st_mtime_ns)
  assert _resume_regular(LOCK,lock_identity,501)==lock_identity
  managed=manager.retire_v4.managed_lock(manager,SOURCE)
  receipt["workspaceLockAcquired"]=True
  try:
   assert _resume_regular(LOCK,lock_identity,501)==lock_identity
   assert source_exact([])
   for row in control_document["files"]:_resume_regular(ROOT/row["path"],row,501)
   assert _raw_exact(ROOT/"CONTROLLER-MANIFEST.json",{"bytes":2106,"sha256":CONTROL_MANIFEST_SHA,"mode":0o644},501)==control_manifest_raw
   assert _raw_exact(qualification_path,{"bytes":QUALIFICATION_BYTES,"sha256":QUALIFICATION_SHA,"mode":0o644},501)==qualification_raw
   for row in retained_archive_rows:assert _resume_regular(Path(row["path"]),row,501)==row
   assert manager.pinned(ROOT) and manager.pinned(SOURCE)
   assert verify_qualification(qualification_raw,QUALIFICATION_SHA,authority["hostname"],False)==qualification
   assert _raw_exact(stage_path,{"bytes":len(stage_raw),"sha256":authority["stageMaterializationSHA256"],"mode":0o644},501)==stage_raw
   assert _raw_exact(stage_authority_path,{"bytes":len(stage_authority_raw),
    "sha256":authority["stageAuthoritySHA256"],"mode":0o644},501)==stage_authority_raw
   assert not os.path.lexists(ROOT/"execution-generate01") and not os.path.lexists(ROOT/"execution-overlay01") and not os.path.lexists(RESULT_PATH)
   assert all(not os.path.lexists(ROOT/path) for path in output_paths)
   post=probe();receipt["postflight"]=post
   assert post["pressure"]==1 and post["availablePageEstimateBytes"]>=4*1024**3
   assert post["swapouts"]==second["swapouts"] and post["concurrentDisappearedEntries"]==0
   assert post["freeBytes"]>=args.peer_reserve_bytes+OS_MARGIN
   assert post["ownAllocatedBytes"]+65536+LOCK.lstat().st_blocks*512<CAP
  finally:
   managed.close();managed=None;receipt["workspaceLockReleased"]=True
  assert _resume_regular(LOCK,lock_identity,501)==lock_identity
  receipt["lockIdentity"]=lock_identity
  receipt["lockCreatedByThisOperation"]=lock_created
  receipt["managerSHA256"]=HELPERS[1]["sha256"]
  receipt["dependencyFiles"]=[{'path': '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Package.swift', 'sha256': '4ec9bd793dcf3fca0e1a79dff942cb578f5b6a81c19418cfb34cd8a42cd5375e'}, {'path': '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab/Vendor/HanlinSDK/Package.swift', 'sha256': 'ee6f3d280606a96678b2f3342b2e17920e4c05fa5eaada28160024c5a569be8b'}, {'path': '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3/sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab/HanlinSDK.lock.json', 'sha256': 'f49f8f259228bfe5e2c23dde518b8e06ae69b58409974e1713a72bb7d64f023a'}]
  receipt["planToolVersion"]=next(x["stdout"] for x in qualification["versions"] if x["argv"]==["/usr/bin/xcodebuild","-version"])
  receipt["planToolVersionProvenance"]="Accepted qualification; unchanged qualified entrypoint and developer directory. Original plan made its own bounded query; caller did not intercept its stdout."
  receipt["workspacePinSHA256"]=hashlib.sha256(PIN).hexdigest()
  receipt["all1257SelectedInputRowsExact"]=True
  receipt["allFiveControlsPinAndSourceManifestExact"]=True
  receipt["frozenGenerationFlagsRemainFalse"]=True
  assert time.monotonic()<deadline
  receipt["status"]="SDK_ORIGINAL_MANUAL_CONTEXT_ACCEPTED_FOR_GENERATION_ONLY"
  receipt["finishedAtUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
  receipt["elapsedSeconds"]=time.monotonic()-start
  raw=(json.dumps(receipt,indent=2)+"\n").encode()
  assert 0<len(raw)<=65536
  assert verify_manual_context(raw,hashlib.sha256(raw).hexdigest(),qualification,QUALIFICATION_SHA)==receipt
  assert not os.path.lexists(RESULT_PATH)
  # One new receipt only, same absent-only write convention as the reviewed materializer.
  fd=os.open(RESULT_PATH,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
  receipt_created=True
  with os.fdopen(fd,"wb") as stream:stream.write(raw)
  receipt_written=True
  assert stat.S_IMODE(RESULT_PATH.lstat().st_mode)==0o644
  assert _raw_exact(RESULT_PATH,{"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"mode":0o644},501)==raw
  code=0
 except BaseException as exc:
  receipt["status"]="SDK_MANUAL_CONTEXT_FAILED_OR_BLOCKED"
  receipt["error"]={"type":type(exc).__name__,"message":str(exc)[:512]}
 finally:
  signal.setitimer(signal.ITIMER_REAL,0)
  if managed is not None:
   try:managed.close();receipt["workspaceLockReleased"]=True
   except BaseException as exc:
    code=1;receipt["status"]="SDK_MANUAL_CONTEXT_FAILED_OR_BLOCKED"
    receipt["releaseError"]={"type":type(exc).__name__,"message":str(exc)[:512]}
  if code:
   receipt["lockCreatedByThisOperation"]=lock_created
   receipt["lockIdentity"]=lock_identity
   receipt["receiptFileCreatedBeforeFailure"]=receipt_created
   receipt["receiptFileWrittenBeforeFailure"]=receipt_written
   receipt["finishedAtUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
   receipt["elapsedSeconds"]=time.monotonic()-start
   raw=(json.dumps(receipt,indent=2)+"\n").encode()
  print(json.dumps({"status":receipt["status"],"returnCode":code,"receiptPath":str(RESULT_PATH) if receipt_created else None,
   "receiptBytes":len(raw),"receiptSHA256":hashlib.sha256(raw).hexdigest(),"receiptBase64":base64.b64encode(raw).decode()}),flush=True)
 raise SystemExit(code)
