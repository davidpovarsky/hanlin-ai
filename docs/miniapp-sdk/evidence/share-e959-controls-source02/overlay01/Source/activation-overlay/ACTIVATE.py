"""Original SDK generation-config activation proposal; compare/backup/replace only, no generator or manager invocation."""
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



# Original task-local compare/backup/exclusive-next/replace mechanism, adapted
# only to the SDK's declared activation leaves and accepted SDK receipts.
import signal, argparse
import pathlib

CONFIG = ROOT / "controller/RUN_CONFIG.json"
ACTIVATION = ROOT / "controller/activation-overlay01"
OLD_CONFIG_SHA = None
OLD_CONFIG_BYTES = None
STAGE_ROW = {'path': 'MATERIALIZATION.json', 'bytes': None, 'sha256': None, 'mode': 420}
SOURCE_MANIFEST_ROW = {'path': 'SOURCE-MANIFEST.json', 'bytes': 599897, 'sha256': 'a1ba4a041fe800acf4c52333139c652ad04d70529eaf78837b737890b38946b8', 'mode': 420}
CONTROL_MANIFEST_ROW = {'path': 'CONTROLLER-MANIFEST.json', 'bytes': 2106, 'sha256': '959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e', 'mode': 420}
STAGE_AUTHORITY_ROW = {'path': 'admission/STAGE-AUTHORITY.json', 'bytes': None, 'sha256': None, 'mode': 420}
QUALIFICATION_ROW = {'path': 'admission/INSTALLED-QUALIFICATION.json', 'bytes': 5523, 'sha256': '6617fc666500920327283438ae1f2c4c59bf5f905abf58403ac41d118ceab46e', 'mode': 420}
QUALIFICATION_ROOT_SHA = 'cf9e7c4f2cd5588ffb20726763079636b7faed2b96e82ed654bd7ca95e9b5371'
ARCHIVES = [{'path': 'SHARE-HOST-SOURCES.tar.gz', 'bytes': 85267, 'sha256': 'f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff', 'mode': 420}, {'path': 'HANLIN-SELECTED-PROFILE.tar.gz', 'bytes': 17536936, 'sha256': '9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5', 'mode': 420}, {'path': 'CONTROLLER-PACKET.tar.gz', 'bytes': None, 'sha256': None, 'mode': 420}]
ALLOWED_LEAVES = ['/acceptedGeneration/resultSHA256', '/acceptedGeneration/independentClosureSHA256', '/acceptedGeneration/rootAcceptanceSHA256', '/acceptedGeneration/runUUID', '/phases/overlay/authorized', '/phases/overlay/rootAdmissionSHA256', '/phases/overlay/peerLedgerReference', '/phases/overlay/minimumPeerReserveBytes', '/phases/overlay/currentPeerLedgerSHA256']
ACTIVATION_SCOPE = "SDK_ORIGINAL_SHARE_OVERLAY_CONFIG_ACTIVATION_ONLY"
STAGE_CLOSURE_SHA = None
STAGE_ROOT_SHA = None
MANUAL_RECEIPT_SHA = None
PROOF_ROLES = {'stageClosure','stageRootAcceptance','qualificationRootAcceptance','manualRootAcceptance','generationClosure','generationRootAcceptance','peerLedger'}

def exact_b64(encoded, expected_sha, limit):
    assert re.fullmatch(r"[0-9a-f]{64}", expected_sha or "")
    assert isinstance(encoded,str) and 0 < len(encoded) <= 4*((limit+2)//3)
    raw=base64.b64decode(encoded,validate=True)
    assert 0 < len(raw) <= limit and hashlib.sha256(raw).hexdigest()==expected_sha
    return raw

def path_leaf(document,pointer):
    keys=pointer.removeprefix("/").split("/")
    value=document
    for key in keys[:-1]:
        assert isinstance(value,dict) and key in value
        value=value[key]
    assert isinstance(value,dict) and keys[-1] in value
    return value,keys[-1]

def proofs_exact(encoded,expected_sha,bindings):
    raw=exact_b64(encoded,expected_sha,4*1024*1024)
    proofs=json.loads(raw)
    assert isinstance(proofs,dict) and set(proofs)==PROOF_ROLES
    result={}
    for role in sorted(PROOF_ROLES):
        value=proofs[role]
        assert set(value)=={"sha256","base64"} and value["sha256"]==bindings[role]
        data=exact_b64(value["base64"],value["sha256"],1024*1024 if role in ("stageClosure","generationClosure") else 65536)
        parsed=json.loads(data)
        assert isinstance(parsed,dict)
        result[role]=(data,parsed)
    return result

def protected_rows(cfg):
    source=json.loads(_raw_exact(ROOT/SOURCE_MANIFEST_ROW["path"],SOURCE_MANIFEST_ROW,501))
    control=json.loads(_raw_exact(ROOT/CONTROL_MANIFEST_ROW["path"],CONTROL_MANIFEST_ROW,501))
    assert source["baseCommit"]==control["sourceCommit"]==SOURCE_COMMIT
    assert source["owner"]==control["owner"]==OWNER
    assert source["sourceClosureSHA256"]==control["sourceClosureSHA256"]==SOURCE_CLOSURE_SHA256
    assert source["counts"]=={"files":1257,"sourceBytes":38073635,"immutableFiles":1257}
    assert len(source["files"])==1257 and len(control["files"])==7
    assert control["destination"]==str(ROOT) and control["sourceManifestSHA256"]==SOURCE_MANIFEST_ROW["sha256"]
    assert all(row["mutableByOriginalGenerator"] is False for row in source["files"])
    rows=[dict(row) for row in source["files"]]
    rows += [row for row in control["files"] if row["path"] not in ("controller/RUN_CONFIG.json","SOURCE-MANIFEST.json")]
    rows += [SOURCE_MANIFEST_ROW,CONTROL_MANIFEST_ROW,STAGE_AUTHORITY_ROW,QUALIFICATION_ROW,*ARCHIVES,STAGE_ROW]
    assert len(rows)==1270 and len({row["path"] for row in rows})==1270
    manual_path=ROOT/"admission/MANUAL-CONTEXT.json"
    info=manual_path.lstat()
    assert 0<info.st_size<=65536
    rows.append({"path":"admission/MANUAL-CONTEXT.json","bytes":info.st_size,"sha256":cfg["acceptedManualContext"]["receiptSHA256"],"mode":0o644})
    assert len(rows)==1271
    generated=generation_custody["currentGeneratedIdentities"]
    additions=[generation_custody["backupIdentity"],generation_custody["casResultIdentity"],*generation_custody["phaseRows"],*generated]
    for row in additions:
        path=Path(row["path"]);assert path.is_relative_to(ROOT) and path.resolve(strict=True)==path
        rows.append({**row,"path":path.relative_to(ROOT).as_posix()})
    assert len(rows)==1280+len(generated) and len({row["path"] for row in rows})==len(rows)
    for row in rows:
        relative=Path(row["path"])
        assert not relative.is_absolute() and ".." not in relative.parts and relative.as_posix()==row["path"]
    return rows

def stable_protected(rows,lock_row):
    own=[_resume_regular(ROOT/row["path"],row,501) for row in rows]
    locked=_resume_regular(LOCK,lock_row,501)
    assert locked==lock_row and locked["bytes"]==0
    return own+[locked]

ap=argparse.ArgumentParser()
ap.add_argument("--new-config-base64",required=True)
ap.add_argument("--new-config-sha256",required=True)
ap.add_argument("--root-admission-sha256",required=True)
ap.add_argument("--root-authority-base64",required=True)
ap.add_argument("--activation-authority-sha256",required=True)
ap.add_argument("--activation-authority-base64",required=True)
ap.add_argument("--proofs-base64",required=True)
ap.add_argument("--proofs-sha256",required=True)
ap.add_argument("--peer-reserve-bytes",required=True,type=int)
ap.add_argument("--peer-ledger-reference",required=True)
args=ap.parse_args()
signal.signal(signal.SIGALRM,lambda s,f: (_ for _ in ()).throw(TimeoutError("control activation15s")))
signal.alarm(15)
assert sys.platform=="darwin" and os.getuid()==os.geteuid()==501
assert sys.flags.no_site==1 and sys.dont_write_bytecode and sys.flags.optimize==0
assert Path(sys.executable).resolve(strict=True)==PYTHON.resolve(strict=True)
activation_raw,activationAuthority=root_authority(
 args.activation_authority_base64,args.activation_authority_sha256,ACTIVATION_SCOPE,
 args.peer_reserve_bytes,args.peer_ledger_reference)
assert activationAuthority["approved"] is True and activationAuthority["allPrerequisitesRootAccepted"] is True
assert activationAuthority["freshPairedResourceAdmissionAccepted"] is True
assert activationAuthority["oldConfigSHA256"]==OLD_CONFIG_SHA
assert activationAuthority["newConfigSHA256"]==args.new_config_sha256
assert activationAuthority["generationAuthoritySHA256"]==args.root_admission_sha256
assert activationAuthority["proofBundleSHA256"]==args.proofs_sha256
assert activationAuthority["generationStartedByActivation"] is False
assert activationAuthority["nativeBuildAuthorized"] is False and activationAuthority["nativeTestAuthorized"] is False
authority_raw,authority=root_authority(args.root_authority_base64,args.root_admission_sha256,
 "SDK_ORIGINAL_SHARE_OVERLAY_ONLY",args.peer_reserve_bytes,args.peer_ledger_reference)
new=exact_b64(args.new_config_base64,args.new_config_sha256,16384)
n=json.loads(new);cfg=n
assert isinstance(n,dict)
c=ROOT/"controller";p=c/"RUN_CONFIG.json";x=c/"activation-overlay01"
assert p==CONFIG and x==ACTIVATION
for directory in (ROOT,SOURCE,ROOT/"hanlin-fixture",c):_directory(directory,501)
old_row={"bytes":OLD_CONFIG_BYTES,"sha256":OLD_CONFIG_SHA,"mode":0o644}
old=_raw_exact(p,old_row,501);old_identity=_resume_regular(p,old_row,501)
oldsha=hashlib.sha256(old).hexdigest();s=p.lstat()
assert oldsha==OLD_CONFIG_SHA and stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode)==0o644 and s.st_uid==501 and s.st_nlink==1
assert not os.path.lexists(x),"Original activation namespace must be absent"
a=json.loads(old)
normalized=json.loads(new)
changedFields={}
expected_candidate=json.loads(old)
assert old==(json.dumps(a,indent=2)+"\n").encode(),"Original canonical config serialization"
for pointer in ALLOWED_LEAVES:
 old_parent,old_key=path_leaf(a,pointer)
 new_parent,new_key=path_leaf(n,pointer)
 assert old_parent[old_key]!=new_parent[new_key],"Every declared activation leaf must be bound"
 changedFields[pointer]=[old_parent[old_key],new_parent[new_key]]
 target,key=path_leaf(normalized,pointer);target[key]=old_parent[old_key]
 target,key=path_leaf(expected_candidate,pointer);target[key]=new_parent[new_key]
assert normalized==a and set(changedFields)==set(ALLOWED_LEAVES)
assert new==(json.dumps(expected_candidate,indent=2)+"\n").encode(),"No unrelated byte/order/format changes"
assert n["sourceCommit"]==SOURCE_COMMIT and n["owner"]==OWNER
assert all(n[key] is False for key in ("nativeBuildAuthorized","nativeTestAuthorized","runtimeAuthorized","globalMaintenanceAuthorized","handwrittenLeaseAuthorized"))
assert n["actualHost"] is None and n["currentNativeAllocationBytes"]==0
assert all(value is None for value in a["acceptedGeneration"].values())
assert all(re.fullmatch(r"[0-9a-f]{64}",n["acceptedGeneration"][key] or "") for key in ("resultSHA256","independentClosureSHA256","rootAcceptanceSHA256"))
assert isinstance(n["acceptedGeneration"]["runUUID"],str) and n["acceptedGeneration"]["runUUID"]
assert n["phases"]["generate"]==a["phases"]["generate"] and a["phases"]["generate"]["authorized"] is True
assert authority["acceptedGeneration"]==n["acceptedGeneration"]
phase_binding=n["phases"]["overlay"]
assert phase_binding["authorized"] is True and phase_binding["rootAdmissionSHA256"]==args.root_admission_sha256
assert phase_binding["peerLedgerReference"]==args.peer_ledger_reference
assert type(phase_binding["minimumPeerReserveBytes"]) is int
assert phase_binding["minimumPeerReserveBytes"]==authority["minimumPeerReserveBytes"]==activationAuthority["minimumPeerReserveBytes"]
assert phase_binding["currentPeerLedgerSHA256"]==authority["currentPeerLedgerSHA256"]==activationAuthority["currentPeerLedgerSHA256"]
assert authority["sourceManifestSHA256"]==n["sourceManifestSHA256"]==SOURCE_MANIFEST_ROW["sha256"]
assert n["sourcePacketSHA256"]==ARCHIVES[0]["sha256"] and n["profilePacketSHA256"]==ARCHIVES[1]["sha256"] and n["sourceClosureSHA256"]==SOURCE_CLOSURE_SHA256
for section in ("acceptedStage","acceptedQualification","acceptedManualContext"):
 assert all(isinstance(value,str) and re.fullmatch(r"[0-9a-f]{64}",value) for value in n[section].values())
assert n["acceptedStage"]=={"materializationSHA256":STAGE_ROW["sha256"],"independentClosureSHA256":STAGE_CLOSURE_SHA,"rootAcceptanceSHA256":STAGE_ROOT_SHA}
assert n["acceptedManualContext"]["receiptSHA256"]==MANUAL_RECEIPT_SHA
assert n["acceptedQualification"]=={"receiptSHA256":QUALIFICATION_ROW["sha256"],"rootAcceptanceSHA256":QUALIFICATION_ROOT_SHA}
assert authority["qualificationSHA256"]==n["acceptedQualification"]["receiptSHA256"]
assert authority["manualContextSHA256"]==n["acceptedManualContext"]["receiptSHA256"]
assert activationAuthority["acceptedPrerequisites"]=={
 "acceptedStage":n["acceptedStage"],"acceptedQualification":n["acceptedQualification"],
 "acceptedManualContext":n["acceptedManualContext"],"acceptedGeneration":n["acceptedGeneration"]}
active_config_bytes=new
authority_token=b'"rootAdmissionSHA256": "'+args.root_admission_sha256.encode()+b'"'
assert active_config_bytes.count(authority_token)==1,"One exact generation authority token"
normalized_config_bytes=active_config_bytes.replace(authority_token,b'"rootAdmissionSHA256": null',1)
normalized_config=json.loads(json.dumps(cfg))
normalized_config["phases"]["overlay"]["rootAdmissionSHA256"]=None
assert json.loads(normalized_config_bytes)==normalized_config,"Only the generation authority field may normalize"
assert authority["controllerConfigNormalizedSHA256"]==hashlib.sha256(normalized_config_bytes).hexdigest()

assert activationAuthority["controllerConfigNormalizedSHA256"]==authority["controllerConfigNormalizedSHA256"]
proof_bindings={
 "stageClosure":n["acceptedStage"]["independentClosureSHA256"],
 "stageRootAcceptance":n["acceptedStage"]["rootAcceptanceSHA256"],
 "qualificationRootAcceptance":n["acceptedQualification"]["rootAcceptanceSHA256"],
 "manualRootAcceptance":n["acceptedManualContext"]["rootAcceptanceSHA256"],
 "generationClosure":n["acceptedGeneration"]["independentClosureSHA256"],
 "generationRootAcceptance":n["acceptedGeneration"]["rootAcceptanceSHA256"],
 "peerLedger":phase_binding["currentPeerLedgerSHA256"],
}
assert activationAuthority["proofSHA256s"]==proof_bindings
proofs=proofs_exact(args.proofs_base64,args.proofs_sha256,proof_bindings)
stage_closure=proofs["stageClosure"][1]
assert stage_closure["status"]=="SDK_STAGE_KNOWN_SCOPE_CLOSED_AND_1267_INPUTS_VERIFIED"
assert stage_closure["actualMaterializationSHA256"]==STAGE_ROW["sha256"]
assert stage_closure["knownScopeClosed"] is True and stage_closure["bothReceiptIdentitiesBound"] is True
assert stage_closure["stagePostconditionsQualified"] is True and stage_closure["all1267RowsStableBeforeAfter"] is True
assert not stage_closure["errors"] and len(stage_closure["payloadRows"])==1267
assert len(stage_closure["observations"])==2 and all(row["closed"] is True for row in stage_closure["observations"])
assert stage_closure["sourceCommit"]==SOURCE_COMMIT and stage_closure["workspace"]==str(ROOT)
stage_root=proofs["stageRootAcceptance"][1]
assert stage_root["status"]=="SDK_SELECTED_SHARE_STAGE_ACCEPTED_FOR_GENERATION_PREREQUISITES_ONLY"
assert stage_root["owner"]=="/root" and stage_root["sourceCommit"]==SOURCE_COMMIT and stage_root["workspace"]==str(ROOT)
assert stage_root["materializationSHA256"]==STAGE_ROW["sha256"] and stage_root["independentClosureSHA256"]==STAGE_CLOSURE_SHA
assert stage_root["knownScopeClosed"] is True and stage_root["qualifiedExactPayloads"]==1267
assert stage_root["generatorExecuted"] is False
qroot=proofs["qualificationRootAcceptance"][1]
assert qroot["status"]=="SDK_INSTALLED_QUALIFICATION_ACCEPTED_READ_ONLY" and qroot["owner"]=="/root"
assert qroot["sourceCommit"]==SOURCE_COMMIT and qroot["qualificationSHA256"]==QUALIFICATION_ROW["sha256"]
assert qroot["knownQualifierScopeClosed"] is True
ledger=proofs["peerLedger"][1]
assert type(ledger["peerReserveBytes"]) is int and ledger["peerReserveBytes"]==phase_binding["minimumPeerReserveBytes"]
# The pending manual Root acceptance is authenticated exactly by the separate
# approved activation authority's proofSHA256s/acceptedPrerequisites mapping.
# Its future schema or actual hash is not fabricated by this source proposal.
generation_closure=proofs["generationClosure"][1]
assert generation_closure["status"]=="SDK_GENERATOR_KNOWN_SCOPE_CLOSED_AND_OUTPUT_CUSTODY_VERIFIED"
assert generation_closure["sourceCommit"]==SOURCE_COMMIT and generation_closure["workspace"]==str(ROOT)
assert generation_closure["actualGenerationResultSHA256"]==n["acceptedGeneration"]["resultSHA256"]
assert generation_closure["knownScopeClosed"] is True and generation_closure["knownProcessIdentityBound"] is True
assert generation_closure["physicalObservationsAbsentTwice"] is True and generation_closure["generationCustodyQualified"] is True
assert generation_closure["errors"]==[] and len(generation_closure["observations"])==2 and all(row["closed"] is True for row in generation_closure["observations"])
assert generation_closure["generationIdentity"]["runUUID"]==n["acceptedGeneration"]["runUUID"]
generation_custody=generation_closure["generationCustody"]
assert generation_custody["protectedSDKRows"]==1271 and generation_custody["externalEmptyLockRows"]==1
assert len(generation_custody["protectedRows"])==1272
assert generation_custody["acceptedCASIdentitiesPreserved"] is True and generation_custody["originalSource1257Exact"] is True
assert generation_custody["privateSpecAbsent"] is True and not os.path.lexists(ROOT/"execution-generate01/private-phase-spec.json")
assert generation_custody["originalOutputVerifierAndReadOnlyCatalogPrefixReused"] is True
assert generation_custody["nativeAcceptance"] is False
assert generation_custody["configIdentity"]==old_identity
assert generation_custody["phaseFileCount"]==len(generation_custody["phaseRows"])==7
assert {row["path"] for row in generation_custody["phaseRows"]}=={str(ROOT/"execution-generate01"/name) for name in ("PREFLIGHT-FIRST.json","PREFLIGHT-SECOND.json","PREFLIGHT.json","TOOLCHAIN.json","generator.stdout.log","generator.stderr.log","RESULT.json")}
assert generation_custody["backupIdentity"]["path"]==str(ROOT/"controller/activation-generate01/RUN_CONFIG.previous.json")
assert generation_custody["casResultIdentity"]["path"]==str(ROOT/"controller/activation-generate01/RESULT.json")
assert generation_custody["generatedOutputs"]["copiedOriginalTemplateAndPlistFiles"]==14 and generation_custody["generatedOutputs"]["mergedOriginalCatalogExact"] is True
assert 0<len(generation_custody["currentGeneratedIdentities"])<1024
assert 0<len(generation_custody["currentGeneratedDirectories"])<1024
generated_paths={str(ROOT/row["path"]) for row in generation_custody["generatedOutputs"]["files"]}
assert generated_paths=={row["path"] for row in generation_custody["currentGeneratedIdentities"]}
assert {str(ROOT/path) for path in generation_custody["generatedOutputs"]["directories"]}=={row["path"] for row in generation_custody["currentGeneratedDirectories"]}
for row in generation_custody["currentGeneratedIdentities"]:
 assert any(row["path"].startswith(str(ROOT/prefix)+"/") for prefix in n["newGeneratedOutputRoots"])
 assert row["mode"]==0o644 and row["uid"]==501 and row["nlink"]==1
for row in generation_custody["currentGeneratedDirectories"]:
 assert _directory(Path(row["path"]),501)==row
generation_root=proofs["generationRootAcceptance"][1]
assert generation_root["status"]=="ACCEPTED_ORIGINAL_GENERATION_AND_PROJECT_SCOPE_ONLY"
assert generation_root["owner"]=="/root" and generation_root["baselineSourceCommit"]==SOURCE_COMMIT and generation_root["workspace"]==str(ROOT)
assert generation_root["sourceManifestSHA256"]==SOURCE_MANIFEST_ROW["sha256"]
assert generation_root["acceptedGenerationSHA256"]==n["acceptedGeneration"]["resultSHA256"]
assert generation_root["generationIndependentClosureAccepted"] is True and generation_root["knownScopeClosed"] is True
assert generation_root["generationIndependentClosureSHA256"]==generation_root["independentObservationSHA256"]==n["acceptedGeneration"]["independentClosureSHA256"]
assert generation_root["originalSource1257Unchanged"] is True and generation_root["privateSpecAbsent"] is True
assert generation_root["nativeAcceptance"] is False and generation_root["nativeBuildExecuted"] is False
assert generation_root["runtimeTestsExecuted"]==generation_root["systemTestsExecuted"]==0
assert generation_root["generatedProjectScopeAccepted"] is True and re.fullmatch(r"[0-9a-f]{64}",generation_root["generatedProjectScopeReviewSHA256"] or "")
assert generation_root["generatedOutputFiles"]==len(generation_custody["currentGeneratedIdentities"])
assert generation_root["generatedOutputDirectories"]==len(generation_custody["currentGeneratedDirectories"])
assert generation_root["physicalReceipt"]==next(row for row in generation_custody["phaseRows"] if row["path"]==str(ROOT/"execution-generate01/RESULT.json"))
assert generation_root["physicalReceipt"]["sha256"]==n["acceptedGeneration"]["resultSHA256"]
rows=protected_rows(n)
assert all(row["path"]!="controller/RUN_CONFIG.json" for row in rows)
qualification_raw=_raw_exact(ROOT/QUALIFICATION_ROW["path"],QUALIFICATION_ROW,501)
qualification=verify_qualification(qualification_raw,QUALIFICATION_ROW["sha256"],authority["hostname"],False)
manual_row=next(row for row in rows if row["path"]=="admission/MANUAL-CONTEXT.json")
manual_raw=_raw_exact(ROOT/manual_row["path"],manual_row,501)
manual=verify_manual_context(manual_raw,n["acceptedManualContext"]["receiptSHA256"],qualification,QUALIFICATION_ROW["sha256"])
assert manual["authorized"] is False and manual["generationAuthorized"] is False and manual["rootAcceptance"] is None
lock_row=manual["lockIdentity"]
before=stable_protected(rows,lock_row)
assert len(before)==1281+len(generation_custody["currentGeneratedIdentities"])
assert before[:1271]+[before[-1]]==generation_custody["protectedRows"]
assert before[1271:-1]==[generation_custody["backupIdentity"],generation_custody["casResultIdentity"],*generation_custody["phaseRows"],*generation_custody["currentGeneratedIdentities"]]
materialization=json.loads(_raw_exact(ROOT/STAGE_ROW["path"],STAGE_ROW,501))
assert materialization["status"]=="SDK_SOURCE_STAGED_GENERATION_NOT_STARTED"
assert materialization["sourceCommit"]==SOURCE_COMMIT and materialization["controllerConfigSHA256"]=='6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c'
assert materialization["verifiedWrittenFiles"]==materialization["payloadRowsExactCount"]==1267
assert materialization["compileExecuted"] is False and materialization["testsExecuted"]==0
assert materialization["installedQualificationSHA256"]==QUALIFICATION_ROW["sha256"]
assert materialization["sourceManifestSHA256"]==SOURCE_MANIFEST_ROW["sha256"] and materialization["controlManifestSHA256"]==CONTROL_MANIFEST_ROW["sha256"]
assert materialization["sourcePacketSHA256"]==ARCHIVES[0]["sha256"] and materialization["profilePacketSHA256"]==ARCHIVES[1]["sha256"] and materialization["controlPacketSHA256"]==ARCHIVES[2]["sha256"]
stage_config=next(row for row in stage_closure["payloadRows"] if row["path"]==str(p))
assert stage_config["sha256"]=='6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c' and stage_config["bytes"]==3913 and stage_config["mode"]==0o644
assert stage_config["uid"]==501 and stage_config["nlink"]==1
absent=[ROOT/"execution-overlay01",ROOT/"execution-generate01/private-phase-spec.json"]
for directory in (ROOT/"execution-generate01",ROOT/"tmp"):_directory(directory,501)
assert all(not os.path.lexists(path) for path in absent),"Generator phase/output paths must remain absent"
assert n["newGeneratedOutputRoots"]==['sdk/Examples/ActionsLab/Generated/Host', 'sdk/Examples/ActionsLab/Generated/ComposeShare', 'sdk/Examples/ActionsLab/Generated/ComposeAction', 'sdk/Examples/ActionsLab/Generated/SpotlightPreview', 'sdk/Examples/ActionsLab/iTorahActionsLab.xcodeproj']
assert _resume_regular(p,old_row,501)==old_identity,"Original config identity changed before compare/replace"
x.mkdir(mode=0o755)
backup=x/"RUN_CONFIG.previous.json"
with backup.open("xb") as f:f.write(old)
backup.chmod(0o644)
nextp=x/"RUN_CONFIG.next.json"
with nextp.open("xb") as f:f.write(new)
nextp.chmod(0o644)
assert hashlib.sha256(p.read_bytes()).hexdigest()==oldsha and p.stat().st_ino==s.st_ino
os.replace(nextp,p)
assert p.read_bytes()==new and backup.read_bytes()==old and stat.S_IMODE(p.stat().st_mode)==0o644

new_row={"bytes":len(new),"sha256":hashlib.sha256(new).hexdigest(),"mode":0o644}
new_identity=_resume_regular(p,new_row,501)
backup_identity=_resume_regular(backup,old_row,501)
assert backup_identity["sha256"]==oldsha and not os.path.lexists(nextp)
after=stable_protected(rows,lock_row)
assert after==before,"Protected SDK source/control/receipts/lock changed during activation"
assert all(not os.path.lexists(path) for path in absent)
for row in generation_custody["currentGeneratedDirectories"]:assert _directory(Path(row["path"]),501)==row
receipt={
 "status":"SDK_GENERATION_CONFIG_ACTIVATED_GENERATOR_NOT_STARTED",
 "owner":OWNER,"executor":"/root","sourceAuthor":"/root/presentation_sdk",
 "observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "pid":os.getpid(),"pgid":os.getpgrp(),"sourceCommit":SOURCE_COMMIT,"workspace":str(ROOT),
 "oldConfigSHA256":oldsha,"newConfigSHA256":hashlib.sha256(new).hexdigest(),
 "controllerConfigNormalizedSHA256":hashlib.sha256(normalized_config_bytes).hexdigest(),
 "generationAuthoritySHA256":args.root_admission_sha256,
 "activationRootAdmissionSHA256":args.activation_authority_sha256,
 "backup":str(backup),"backupIdentity":backup_identity,"newConfigIdentity":new_identity,
 "changedFields":changedFields,"acceptedStage":n["acceptedStage"],
 "acceptedQualification":n["acceptedQualification"],"acceptedManualContext":n["acceptedManualContext"],"acceptedGeneration":n["acceptedGeneration"],
 "proofBundleSHA256":args.proofs_sha256,"proofSHA256s":proof_bindings,
 "phasePeerLedgerReference":args.peer_ledger_reference,"phasePeerMinimumBytes":phase_binding["minimumPeerReserveBytes"],
 "phasePeerLedgerSHA256":phase_binding["currentPeerLedgerSHA256"],
 "protectedNonConfigRowsVerifiedPrePost":len(before),"originalConfigBackupSHA256":hashlib.sha256(backup.read_bytes()).hexdigest(),
 "immutableStageConfigRecordStillDescribes":'6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c',
 "generatorInvocations":0,"managerImports":0,"workspaceLockAcquired":False,"leaseWritten":False,
 "nativeBuildInvocations":0,"testsExecuted":0,"deviceActions":0,
 "freshResourceOrProcessClosureClaim":False,"phaseExecutionGrantedByThisScript":False,
 "bodyDeadlineSeconds":15,
}
f=x/"RESULT.json";data=(json.dumps(receipt,indent=2)+"\n").encode()
assert len(data)<=65536
with f.open("xb") as out:out.write(data)
f.chmod(0o644);signal.alarm(0)
print(json.dumps({"path":str(f),"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest(),"data":receipt}))
