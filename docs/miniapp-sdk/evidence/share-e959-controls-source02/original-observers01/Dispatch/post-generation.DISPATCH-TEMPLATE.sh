set -eu
export PYTHONDONTWRITEBYTECODE=1
exec /opt/homebrew/opt/python@3.12/libexec/bin/python3 -S -B -u - --generation-result-sha256 '__UNBOUND_GENERATION_RESULT_SHA256__' --generation-stdout-sha256 '__UNBOUND_GENERATION_STDOUT_SHA256__' --generation-stdout-base64 '__UNBOUND_GENERATION_STDOUT_BASE64__' --generation-terminal-sha256 '__UNBOUND_GENERATION_TERMINAL_SHA256__' --generation-terminal-base64 '__UNBOUND_GENERATION_TERMINAL_BASE64__' --generation-dispatch-sha256 '__UNBOUND_GENERATION_DISPATCH_SHA256__' --generation-custody-sha256 '__UNBOUND_GENERATION_CUSTODY_SHA256__' --generation-custody-base64 '__UNBOUND_GENERATION_CUSTODY_BASE64__' --root-admission-sha256 '__UNBOUND_ROOT_ADMISSION_SHA256__' --root-authority-base64 '__UNBOUND_ROOT_AUTHORITY_BASE64__' --proofs-sha256 '__UNBOUND_PRIOR_OBSERVATION_SHA256__' --prior-acceptance-base64 '__UNBOUND_PRIOR_ACCEPTANCE_BASE64__' <<'ROOT_SDK_GENERATION_OBSERVE01'
# Data-only proof injection before the exact reviewed operational source.
# No file, process, manager, probe or native operation occurs in this prefix.
import sys as _bound_sys, base64 as _bound_base64, hashlib as _bound_hashlib
_bound_proof_base64 = None
_bound_proof_sha256 = None
_bound_proof_bytes = None
_bound_proof_limit = 1048576
assert isinstance(_bound_proof_base64, str) and isinstance(_bound_proof_sha256, str)
assert type(_bound_proof_bytes) is int and 0 < _bound_proof_bytes <= _bound_proof_limit
assert len(_bound_proof_base64) <= 4*((_bound_proof_limit+2)//3)
_bound_proof_raw = _bound_base64.b64decode(_bound_proof_base64, validate=True)
assert len(_bound_proof_raw) == _bound_proof_bytes
assert _bound_hashlib.sha256(_bound_proof_raw).hexdigest() == _bound_proof_sha256
assert _bound_sys.argv.count('--proofs-sha256') == 1
_bound_proof_index = _bound_sys.argv.index('--proofs-sha256')
assert _bound_proof_index + 1 < len(_bound_sys.argv)
assert _bound_sys.argv[_bound_proof_index + 1] == _bound_proof_sha256
del _bound_sys.argv[_bound_proof_index:_bound_proof_index + 2]
assert '--prior-observation-base64' not in _bound_sys.argv
_bound_sys.argv.extend(['--prior-observation-base64', _bound_proof_base64])
del _bound_proof_raw
"""Read-only SDK post-generation custody; original observers/verifiers only, no generator, manager, lock or native action."""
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

import signal, time, ast

CONFIG = ROOT / "controller/RUN_CONFIG.json"
ACTIVATION = ROOT / "controller/activation-generate01"
OLD_CONFIG_SHA = '6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c'
OLD_CONFIG_BYTES = 3913
STAGE_ROW = {"path":"MATERIALIZATION.json","bytes":None,"sha256":None,"mode":0o644}
SOURCE_MANIFEST_ROW = {"path":"SOURCE-MANIFEST.json","bytes":599897,"sha256":"a1ba4a041fe800acf4c52333139c652ad04d70529eaf78837b737890b38946b8","mode":0o644}
CONTROL_MANIFEST_ROW = {"path":"CONTROLLER-MANIFEST.json","bytes":2106,"sha256":"959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e","mode":0o644}
STAGE_AUTHORITY_ROW = {"path":"admission/STAGE-AUTHORITY.json","bytes":None,"sha256":None,"mode":0o644}
QUALIFICATION_ROW = {"path":"admission/INSTALLED-QUALIFICATION.json","bytes":5523,"sha256":'6617fc666500920327283438ae1f2c4c59bf5f905abf58403ac41d118ceab46e',"mode":0o644}
QUALIFICATION_ROOT_SHA = 'cf9e7c4f2cd5588ffb20726763079636b7faed2b96e82ed654bd7ca95e9b5371'
ARCHIVES = [
 {"path":"SHARE-HOST-SOURCES.tar.gz","bytes":85267,"sha256":"f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff","mode":0o644},
 {"path":"HANLIN-SELECTED-PROFILE.tar.gz","bytes":17536936,"sha256":"9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5","mode":0o644},
 {"path":"CONTROLLER-PACKET.tar.gz","bytes":None,"sha256":None,"mode":0o644},
]
ALLOWED_LEAVES = [
 "/acceptedStage/materializationSHA256",
 "/acceptedStage/independentClosureSHA256",
 "/acceptedStage/rootAcceptanceSHA256",
 "/acceptedQualification/receiptSHA256",
 "/acceptedQualification/rootAcceptanceSHA256",
 "/acceptedManualContext/receiptSHA256",
 "/acceptedManualContext/rootAcceptanceSHA256",
 "/phases/generate/authorized",
 "/phases/generate/rootAdmissionSHA256",
 "/phases/generate/peerLedgerReference",
 "/phases/generate/minimumPeerReserveBytes",
 "/phases/generate/currentPeerLedgerSHA256",
]
ACTIVATION_SCOPE = "SDK_ORIGINAL_GENERATE_CONFIG_ACTIVATION_ONLY"
STAGE_CLOSURE_SHA = None
STAGE_ROOT_SHA = None
MANUAL_RECEIPT_SHA = None
PROOF_ROLES = {"stageClosure","stageRootAcceptance","qualificationRootAcceptance","manualRootAcceptance","peerLedger"}

BODY_SECONDS = 30
PS_SECONDS = 3
OUTPUT_LIMIT = 1024 * 1024
HOSTNAME = 'b9c3396a-d75c-4700-870e-9cb7387c97ae'
CAS_SOURCE_SHA = None
RESULT_PATH = ACTIVATION / "RESULT.json"
BACKUP_PATH = ACTIVATION / "RUN_CONFIG.previous.json"


GENERATION_PHASE = ROOT / "execution-generate01"
GENERATION_RESULT = GENERATION_PHASE / "RESULT.json"
GENERATION_RESULT_STATUS = "ORIGINAL_SDK_PROJECT_GENERATED_REQUIRES_SCOPE_REVIEW"
ACTIVE_CONFIG_SHA = None
RUNNER_SHA = '5a043e94ae67ce85a3dbef2b1e8382871ecc1815c19a4f47b432663a3291060e'
LAUNCH_SOURCE_SHA = None
PRIOR_OBSERVATION_SHA = None
PRIOR_ACCEPTANCE_SHA = None
PHASE_LEAVES = ("PREFLIGHT-FIRST.json", "PREFLIGHT-SECOND.json", "PREFLIGHT.json",
                "TOOLCHAIN.json", "generator.stdout.log", "generator.stderr.log", "RESULT.json")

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
    for row in rows:
        relative=Path(row["path"])
        assert not relative.is_absolute() and ".." not in relative.parts and relative.as_posix()==row["path"]
    return rows

def stable_protected(rows,lock_row):
    own=[_resume_regular(ROOT/row["path"],row,501) for row in rows]
    locked=_resume_regular(LOCK,lock_row,501)
    assert locked==lock_row and locked["bytes"]==0
    return own+[locked]

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(b):
    return hashlib.sha256(b).hexdigest()

def expired(_signum, _frame):
    raise TimeoutError('read-only observation body deadline exceeded')

def read_receipt(path, expected_sha, limit=65536):
    assert re.fullmatch(r"[0-9a-f]{64}", expected_sha or "")
    info = Path(path).lstat()
    assert 0 < info.st_size <= limit, "bounded actual receipt"
    row = {"bytes": info.st_size, "sha256": expected_sha, "mode": 0o644}
    raw = _raw_exact(path, row, 501)
    value = json.loads(raw)
    assert isinstance(value, dict)
    return value, _resume_regular(path, row, 501)

def supplied_receipt(encoded, expected_sha, limit=65536):
    assert re.fullmatch(r"[0-9a-f]{64}", expected_sha or "")
    assert isinstance(encoded, str) and 0 < len(encoded) <= 4 * ((limit + 2) // 3)
    raw = base64.b64decode(encoded, validate=True)
    assert 0 < len(raw) <= limit and sha(raw) == expected_sha, "authentic supplied JSON receipt"
    value = json.loads(raw)
    assert isinstance(value, dict)
    return value, {"bytes": len(raw), "sha256": expected_sha, "origin": "Root-supplied exact JSON bytes"}

def observation(pids, pgids, generation_authority_sha):
    started = utc()
    process = subprocess.run(
        ['/bin/ps', '-axo', 'pid=,ppid=,pgid=,command='],
        stdin=subprocess.DEVNULL, capture_output=True, text=True,
        timeout=PS_SECONDS)
    assert process.returncode == 0, 'public ps observation failed'
    rows = []
    for line in process.stdout.splitlines():
        fields = line.strip().split(None, 3)
        if not fields:
            continue
        assert len(fields) == 4 and all(x.isdigit() for x in fields[:3]), 'unparsed ps row'
        rows.append({'pid': int(fields[0]), 'ppid': int(fields[1]),
                     'pgid': int(fields[2]), 'command': fields[3]})
    root_rows = [row for row in rows if row['pid'] in pids]
    group_rows = [row for row in rows if row['pgid'] in pgids]
    own_rows = [row for row in rows
                if row['pid'] != os.getpid() and
                (str(ROOT) in row['command'] or str(UPLOAD) in row['command'] or
                 "--root-admission-sha256 " + generation_authority_sha in row['command'])]
    return {'startedAtUTC': started, 'atUTC': utc(),
            'knownRoots': root_rows, 'knownGroups': group_rows,
            'exactOwnCommandScope': own_rows, 'psExitCode': process.returncode,
            'closed': not root_rows and not group_rows and not own_rows}

def original_output_custody(cfg):
    root = ROOT
    fixture = SOURCE
    source_document = json.loads(_raw_exact(ROOT / SOURCE_MANIFEST_ROW["path"], SOURCE_MANIFEST_ROW, 501))
    source_rows = source_document["files"]
    output_paths = ('sdk/Examples/ActionsLab/Generated/Host', 'sdk/Examples/ActionsLab/Generated/ComposeShare', 'sdk/Examples/ActionsLab/Generated/ComposeAction', 'sdk/Examples/ActionsLab/Generated/SpotlightPreview', 'sdk/Examples/ActionsLab/iTorahActionsLab.xcodeproj')
    def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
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

    def output_records():
     files=[];directories=[]
     for prefix in output_paths:
      target=root/prefix
      assert target.is_dir() and not target.is_symlink() and target.resolve()==target
      directories.append(prefix)
      for base,dirs,names in os.walk(target,followlinks=False):
       for name in dirs+names:
        p=Path(base)/name;info=p.lstat();rel=p.relative_to(root).as_posix()
        assert not p.is_symlink() and p.resolve(strict=True)==p and info.st_uid==501
        if stat.S_ISDIR(info.st_mode):directories.append(rel)
        else:
         assert stat.S_ISREG(info.st_mode) and info.st_nlink==1 and stat.S_IMODE(info.st_mode)==0o644 and info.st_size>0
         b=p.read_bytes()
         files.append({"path":rel,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"mode":0o644})
     assert files and len(files)<1024 and len(directories)<1024
     assert len({row["path"].casefold() for row in files})==len(files)
     generated_prefix="sdk/Examples/ActionsLab/Generated/"
     copied={}
     for name in ("HostBindings","Pickers","NativeData","Devices","Snippets","Compose","Spotlight","Diagnostics"):
      copied[generated_prefix+"Host/"+name+".swift"]="HostIntegration/"+name+".swift.template"
     for module,template,info in (("ComposeShare","AIComposeShareViewController.swift","ComposeShare-Info.plist"),("ComposeAction","AIComposeActionViewController.swift","ComposeAction-Info.plist"),("SpotlightPreview","SpotlightPreviewViewController.swift","SpotlightPreview-Info.plist")):
      copied[generated_prefix+module+"/"+template]="HostIntegration/Extensions/"+template+".template"
      copied[generated_prefix+module+"/Info.plist"]="HostIntegration/Extensions/"+info
     assert len(copied)==14
     for target,source in copied.items():assert (root/target).read_bytes()==(fixture/source).read_bytes(),target
     localization_path=generated_prefix+"Host/he.lproj/Localizable.strings"
     assert {row["path"] for row in files if any(row["path"].startswith(prefix+"/") for prefix in output_paths[:-1])}==set(copied)|{localization_path}
     generator=fixture/"Examples/ActionsLab/generate.py"
     assert sha(generator)=="d093200aafa579bde9ef909eec96bd13e1dc33a27de01b9e1d98487fe3bfb704"
     tree=ast.parse(generator.read_text());prefix_nodes=[]
     for node in tree.body:
      if isinstance(node,ast.Assign) and any(isinstance(t,ast.Name) and t.id=="g" for t in node.targets):break
      prefix_nodes.append(node)
     assert any(isinstance(node,ast.FunctionDef) and node.name=="read_catalog" for node in prefix_nodes)
     assert len(prefix_nodes)<20 and isinstance(prefix_nodes[-1],ast.Assign) and prefix_nodes[-1].targets[0].id=="localization"
     # Execute only the exact original generator's read-only localization prefix.
     # The installer/copy/xcodegen statements follow g= and are never repeated here.
     original_scope={"__file__":str(generator),"__name__":"sdk_original_catalog_readback"}
     exec(compile(ast.Module(body=prefix_nodes,type_ignores=[]),str(generator),"exec"),original_scope)
     assert (root/localization_path).read_bytes()==original_scope["localization"],"Original merged localization bytes"
     assert any(row["path"]==output_paths[-1]+"/project.pbxproj" for row in files)
     return {"files":sorted(files,key=lambda row:row["path"]),"directories":sorted(directories),"copiedOriginalTemplateAndPlistFiles":14,"mergedOriginalCatalogExact":True}

    outputs = output_records()
    assert source_exact(outputs), "original1257 source fence"
    return outputs


def bind_generation_terminal(args):
    raw = exact_b64(args.generation_stdout_base64, args.generation_stdout_sha256, 65536)
    lines = raw.decode().splitlines()
    assert len(lines) == 2, "one authentic launch row and one original controller result"
    launch, envelope = [json.loads(line) for line in lines]
    terminal, terminal_binding = supplied_receipt(args.generation_terminal_base64, args.generation_terminal_sha256)
    assert type(terminal["returncode"]) is int and terminal["returncode"] == 0 and terminal["transportTimeout"] is False
    assert terminal["dispatchSHA256"] == args.generation_dispatch_sha256
    stdout_rows = [row for row in terminal["files"] if row["sha256"] == args.generation_stdout_sha256 and row["bytes"] == len(raw)]
    assert len(stdout_rows) == 1, "natural terminal binds authentic launch and final stdout"
    assert launch["schema"] == "ROOT_ORIGINAL_SDK_GENERATOR_EXEC_IDENTITY_1" and launch["event"] == "BEFORE_SAME_PID_EXEC"
    assert launch["controllerPath"] == str(ROOT / "controller/run_native.py") and launch["controllerSHA256"] == RUNNER_SHA
    assert launch["activeConfigSHA256"] == ACTIVE_CONFIG_SHA and launch["rootAdmissionSHA256"] == args.root_admission_sha256
    assert launch["executionSuccessClaim"] is False and launch["signalsSent"] == 0 and launch["uid"] == 501
    assert all(type(launch[key]) is int and launch[key] > 1 for key in ("pid", "pgid"))
    assert launch["pid"] != os.getpid()
    assert envelope["phase"] == "generate" and envelope["status"] == GENERATION_RESULT_STATUS
    assert envelope["resultPath"] == str(GENERATION_RESULT) and envelope["resultSHA256"] == args.generation_result_sha256
    assert envelope["errors"] == []
    guardian = envelope["guardianResult"]
    assert guardian["owner"] == OWNER and guardian["sourceCommit"] == SOURCE_COMMIT and guardian["phase"] == "generate"
    assert guardian["parentPID"] == launch["pid"] and guardian["uid"] == guardian["euid"] == 501
    assert all(type(guardian[key]) is int and guardian[key] > 1 for key in ("guardianPID", "targetPID", "targetPGID"))
    assert len({launch["pid"], guardian["guardianPID"], guardian["targetPID"]}) == 3
    assert guardian["targetPGID"] == guardian["targetPID"]
    assert guardian["deadlineClock"] - guardian["startClock"] == 60
    assert guardian["status"] == "CHILD_FINISHED_GROUP_ABSENT" and guardian["childReturnCode"] == 0
    assert guardian["groupState"] == guardian["finalGroupState"] == "ABSENT_ESRCH"
    assert guardian["terminationReason"] is None and guardian["signals"] == [] and not guardian.get("error")
    authority_raw = exact_b64(args.root_authority_base64, args.root_admission_sha256, 65536)
    authority_document = json.loads(authority_raw)
    _, authority = root_authority(args.root_authority_base64, args.root_admission_sha256,
        "SDK_ORIGINAL_GENERATE_ONLY", launch["requestedPeerReserveBytes"], authority_document["peerLedgerReference"])
    assert launch["historicalBoundPeerMinimumBytes"] == authority["minimumPeerReserveBytes"]
    pids = {launch["pid"], guardian["guardianPID"], guardian["targetPID"]}
    pgids = {launch["pgid"], guardian["guardianPID"], guardian["targetPGID"]}
    assert os.getpid() not in pids and os.getpgrp() not in pgids, "independent observer scope"
    return {"launch": launch, "envelope": envelope, "generationAuthority": authority,
            "pids": sorted(pids), "pgids": sorted(pgids), "runUUID": guardian["runUUID"],
            "stdoutBinding": {"bytes": len(raw), "sha256": args.generation_stdout_sha256},
            "terminalBinding": terminal_binding, "dispatchSHA256": args.generation_dispatch_sha256,
            "controllerPGIDBasis": "Authentic BEFORE_SAME_PID_EXEC row; unchanged os.execv",
            "guardianPGIDBasis": "Original2401 Popen(start_new_session=True) and original guardianGroupObserved record",
            "knownProcessIdentityBound": True}


def private_spec_metadata():
    path = GENERATION_PHASE / "private-phase-spec.json"
    if not os.path.lexists(path):
        return {"path": str(path), "exists": False, "contentsRead": False}
    info = path.lstat()
    return {"path": str(path), "exists": True, "bytes": info.st_size,
            "mode": stat.S_IMODE(info.st_mode), "uid": info.st_uid, "nlink": info.st_nlink,
            "device": info.st_dev, "inode": info.st_ino, "contentsRead": False}


def verify_generation_custody(result, result_row, identity, custody, previous, accepted, args):
    assert previous["status"] == "SDK_CAS_KNOWN_SCOPE_CLOSED_AND_CONFIG_CUSTODY_VERIFIED"
    assert previous["knownScopeClosed"] is True and previous["casPostconditionsQualified"] is True and previous["errors"] == []
    assert accepted["owner"] == "/root" and accepted["status"] == "ACCEPTED_CONFIG_CAS_AND_KNOWN_PROCESS_CLOSURE_ONLY"
    assert accepted["independentObservationSHA256"] == PRIOR_OBSERVATION_SHA
    assert accepted["generationAuthoritySHA256"] == args.root_admission_sha256
    old = previous["casPostconditions"]
    assert old["protectedSDKRows"] == 1271 and old["externalEmptyLockRows"] == 1 and len(old["protectedRows"]) == 1272
    assert accepted["activeConfig"] == old["configIdentity"] and accepted["previousConfigBackup"] == old["backupIdentity"]
    assert accepted["physicalCASResult"] == old["resultIdentity"]
    for path, key in ((CONFIG, "configIdentity"), (BACKUP_PATH, "backupIdentity"), (RESULT_PATH, "resultIdentity")):
        row = old[key]
        assert row["path"] == str(path) and _resume_regular(path, row, 501) == row, "accepted CAS input identity"
    assert old["configIdentity"]["sha256"] == ACTIVE_CONFIG_SHA
    cfg = json.loads(_raw_exact(CONFIG, old["configIdentity"], 501))
    authority = identity["generationAuthority"]; phase_binding = cfg["phases"]["generate"]
    assert cfg["sourceCommit"] == SOURCE_COMMIT and cfg["owner"] == OWNER
    assert phase_binding["authorized"] is True and phase_binding["rootAdmissionSHA256"] == args.root_admission_sha256
    assert phase_binding["peerLedgerReference"] == authority["peerLedgerReference"]
    assert phase_binding["minimumPeerReserveBytes"] == authority["minimumPeerReserveBytes"]
    assert phase_binding["currentPeerLedgerSHA256"] == authority["currentPeerLedgerSHA256"]
    assert all(cfg[key] is False for key in ("nativeBuildAuthorized", "nativeTestAuthorized", "runtimeAuthorized", "globalMaintenanceAuthorized", "handwrittenLeaseAuthorized"))
    assert all(value is None for value in cfg["acceptedGeneration"].values())
    assert cfg["phases"]["overlay"] == {"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None}
    rows = protected_rows(cfg)
    qraw = _raw_exact(ROOT / QUALIFICATION_ROW["path"], QUALIFICATION_ROW, 501)
    qualification = verify_qualification(qraw, QUALIFICATION_ROW["sha256"], HOSTNAME, False)
    manual_row = next(row for row in rows if row["path"] == "admission/MANUAL-CONTEXT.json")
    manual = verify_manual_context(_raw_exact(ROOT / manual_row["path"], manual_row, 501),
        MANUAL_RECEIPT_SHA, qualification, QUALIFICATION_ROW["sha256"])
    protected = stable_protected(rows, manual["lockIdentity"])
    assert protected == old["protectedRows"], "declared1271 SDK rows and empty lock preserved from accepted CAS"
    _directory(GENERATION_PHASE, 501)
    assert custody["privateSpecAbsent"] is True and len(custody["files"]) == len(PHASE_LEAVES) == 7
    assert {row["name"] for row in custody["files"]} == set(PHASE_LEAVES)
    assert {p.name for p in GENERATION_PHASE.iterdir()} == set(PHASE_LEAVES), "exact original seven phase leaves"
    physical_phase = []
    for item in custody["files"]:
        row = item["physical"]; path = GENERATION_PHASE / item["name"]
        assert row["path"] == str(path) and item["sha256"] == row["sha256"] and item["bytes"] == row["bytes"]
        assert type(row["bytes"]) is int and 0 <= row["bytes"] <= (1024 * 1024 if item["name"] == "RESULT.json" else 65536) and row["mode"] == 0o644
        current = _resume_regular(path, row, 501)
        assert current == row, "Root-exported exact phase identity"
        physical_phase.append(current)
    result_expected = next(row for row in physical_phase if row["path"] == str(GENERATION_RESULT))
    assert result_row == result_expected
    assert result["status"] == GENERATION_RESULT_STATUS and result["phase"] == "generate"
    assert result["owner"] == OWNER and result["sourceCommit"] == SOURCE_COMMIT
    assert result["nativeSourceRoot"] == result["nativePackagePath"] == str(SOURCE)
    assert result["sourceManifestSHA256"] == SOURCE_MANIFEST_ROW["sha256"]
    document = json.loads(_raw_exact(ROOT / SOURCE_MANIFEST_ROW["path"], SOURCE_MANIFEST_ROW, 501))
    assert result["sourceFiles"] == document["files"] and len(result["sourceFiles"]) == 1257
    assert result["guardianResult"] == identity["envelope"]["guardianResult"] and result["runUUID"] == identity["runUUID"]
    assert result["guardianExit"] == 0 and result["ownGroupObserved"] == result["guardianGroupObserved"] == "ABSENT_ESRCH"
    assert result["errors"] == [] and result["originalSourceUnchanged"] is True
    assert result["rootAdmissionSHA256"] == args.root_admission_sha256
    assert result["peerLedgerReference"] == authority["peerLedgerReference"] and result["currentPeerLedgerSHA256"] == authority["currentPeerLedgerSHA256"]
    assert result["currentPeerMinimumBytes"] == authority["minimumPeerReserveBytes"]
    for key in ("acceptedStage", "acceptedQualification", "acceptedManualContext"):
        assert result[key] == cfg[key]
    assert result["acceptedGeneration"] is None and result["manualPlan"] == manual["plan"]
    assert result["managedLockKey"] == manual["plan"]["workspace_lock_key"]
    assert result["hostSwiftMode"] == "5.0" and result["nativeTestsExecuted"] == 0
    assert all(result[key] is False for key in ("historicalSwift6Acceptance", "nativeProductBuild", "resolve", "simulator", "maintenanceExecuted", "leaseWritten"))
    assert [event["event"] for event in result["events"]] == ["WATCHDOG_ARMED", "OWN_CHILD_STARTED", "GUARDIAN_RESULT"]
    assert all(event["runUUID"] == identity["runUUID"] for event in result["events"])
    armed, child, finished = result["events"]; guardian = result["guardianResult"]
    assert armed["guardianPID"] == guardian["guardianPID"] and armed["deadlineClock"] == guardian["deadlineClock"]
    assert child["pid"] == guardian["targetPID"] and child["pgid"] == guardian["targetPGID"] and finished["report"] == guardian
    preflight_row = next(row for row in physical_phase if row["path"] == str(GENERATION_PHASE / "PREFLIGHT.json"))
    preflight = json.loads(_raw_exact(GENERATION_PHASE / "PREFLIGHT.json", preflight_row, 501))
    assert preflight["peerReserveBytes"] == identity["launch"]["requestedPeerReserveBytes"] >= result["currentPeerMinimumBytes"]
    assert preflight["ownCapBytes"] == 128 * 1024 * 1024 and preflight["minimumMarginBytes"] == 4 * 1024**3
    stdout_row = next(row for row in physical_phase if row["path"] == str(GENERATION_PHASE / "generator.stdout.log"))
    assert result["dump"] == {"sha256": stdout_row["sha256"], "bytes": stdout_row["bytes"], "scope": "ORIGINAL_SDK_GENERATOR_STDOUT_ONLY"}
    assert not os.path.lexists(GENERATION_PHASE / "private-phase-spec.json"), "private spec must be absent; never read it"
    generated = original_output_custody(cfg)
    assert generated == result["generatedOutputs"] == result["generatorReceipt"]["outputInventory"]
    receipt = result["generatorReceipt"]
    assert receipt["scope"] == "ORIGINAL_SDK_GENERATOR_OUTPUTS_REQUIRE_ROOT_SCOPE_REVIEW"
    assert receipt["sourceCommit"] == SOURCE_COMMIT and receipt["sourceFiles"] == 1257 and receipt["originalTemplateAndPlistCopies"] == 14
    assert receipt["mergedOriginalCatalogExact"] is True and receipt["outputRoots"] == cfg["newGeneratedOutputRoots"]
    assert receipt["hostSwiftMode"] == "5.0" and receipt["packageSwiftMode"] == "v5" and receipt["historicalSwift6Acceptance"] is False
    generated_identities = [_resume_regular(ROOT / row["path"], row, 501) for row in generated["files"]]
    directory_identities = [_directory(ROOT / path, 501) for path in generated["directories"]]
    assert stable_protected(rows, manual["lockIdentity"]) == protected
    assert [_resume_regular(ROOT / row["path"], row, 501) for row in generated["files"]] == generated_identities
    assert [_directory(ROOT / path, 501) for path in generated["directories"]] == directory_identities
    assert [_resume_regular(Path(row["path"]), row, 501) for row in physical_phase] == physical_phase
    for path, key in ((CONFIG, "configIdentity"), (BACKUP_PATH, "backupIdentity"), (RESULT_PATH, "resultIdentity")):
        assert _resume_regular(path, old[key], 501) == old[key]
    assert not os.path.lexists(ACTIVATION / "RUN_CONFIG.next.json") and not os.path.lexists(GENERATION_PHASE / "private-phase-spec.json")
    return {"protectedSDKRows": 1271, "externalEmptyLockRows": 1, "protectedRows": protected,
            "acceptedCASIdentitiesPreserved": True, "configIdentity": old["configIdentity"],
            "backupIdentity": old["backupIdentity"], "casResultIdentity": old["resultIdentity"],
            "phaseRows": physical_phase, "phaseFileCount": len(physical_phase),
            "originalSource1257Exact": True, "generatedOutputs": generated,
            "currentGeneratedIdentities": generated_identities, "currentGeneratedDirectories": directory_identities,
            "originalOutputVerifierAndReadOnlyCatalogPrefixReused": True,
            "privateSpecAbsent": True, "requestedPeerReserveBytes": preflight["peerReserveBytes"],
            "boundPeerMinimumBytes": result["currentPeerMinimumBytes"],
            "projectSemanticScopeReviewStillRequired": True, "nativeAcceptance": False,
            "currentResourceOrLockStateClaim": False}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--generation-result-sha256", required=True)
    parser.add_argument("--generation-stdout-sha256", required=True)
    parser.add_argument("--generation-stdout-base64", required=True)
    parser.add_argument("--generation-terminal-sha256", required=True)
    parser.add_argument("--generation-terminal-base64", required=True)
    parser.add_argument("--generation-dispatch-sha256", required=True)
    parser.add_argument("--generation-custody-sha256", required=True)
    parser.add_argument("--generation-custody-base64", required=True)
    parser.add_argument("--root-admission-sha256", required=True)
    parser.add_argument("--root-authority-base64", required=True)
    parser.add_argument("--prior-observation-base64", required=True)
    parser.add_argument("--prior-acceptance-base64", required=True)
    args = parser.parse_args()
    began = time.monotonic()
    record = {"schema": "SDK_POST_GENERATION_ORIGINAL_PROTOCOL_READONLY_OBSERVER_1",
              "status": "NOT_QUALIFIED", "startedAtUTC": utc(),
              "observerPID": os.getpid(), "observerPGID": os.getpgrp(),
              "sourceCommit": SOURCE_COMMIT, "workspace": str(ROOT), "expectedRunnerSHA256": RUNNER_SHA,
              "expectedLaunchSourceSHA256": LAUNCH_SOURCE_SHA, "expectedActiveConfigSHA256": ACTIVE_CONFIG_SHA,
              "actualGenerationResultSHA256": args.generation_result_sha256,
              "actualGenerationStdoutSHA256": args.generation_stdout_sha256,
              "actualGenerationTerminalSHA256": args.generation_terminal_sha256,
              "actualGenerationDispatchSHA256": args.generation_dispatch_sha256,
              "actualPhysicalIntakeSHA256": args.generation_custody_sha256,
              "actualGenerationAuthoritySHA256": args.root_admission_sha256,
              "priorCASObservationSHA256": PRIOR_OBSERVATION_SHA, "priorCASAcceptanceSHA256": PRIOR_ACCEPTANCE_SHA,
              "knownProcessIdentityBound": False, "physicalObservationsAbsentTwice": False,
              "knownScopeClosed": False, "generationCustodyQualified": False,
              "observations": [], "errors": [], "bodySeconds": BODY_SECONDS, "psTimeoutSeconds": PS_SECONDS,
              "filesWritten": 0, "signalsSent": 0, "GitInvocations": 0, "managerImported": False,
              "lockAcquired": False, "leaseWritten": False, "maintenanceExecuted": False,
              "resourceProbeExecuted": False, "generatorExecuted": False, "nativeBuildExecuted": False, "testsExecuted": 0,
              "advisoryLockHeldStateClaim": False, "arbitraryDescendantsClaim": False,
              "perCommandChildIdentityClaim": False, "observerOwnClosureClaim": False,
              "projectSemanticScopeAcceptance": False, "nativeAcceptance": False}
    def step(name, function):
        if time.monotonic() - began >= BODY_SECONDS:
            raise TimeoutError("read-only SDK observation body deadline exceeded")
        try:
            value = function()
            record[name] = value
            return value
        except TimeoutError:
            raise
        except Exception as exc:
            record["errors"].append({"step": name, "type": type(exc).__name__, "message": str(exc)[:2000]})
            return None
    signal.signal(signal.SIGALRM, expired)
    signal.alarm(BODY_SECONDS)
    try:
        assert sys.platform == "darwin" and os.getuid() == os.geteuid() == 501 and os.uname().nodename == HOSTNAME
        assert sys.flags.no_site == 1 and sys.dont_write_bytecode and sys.flags.optimize == 0
        assert Path(sys.executable).resolve(strict=True) == PYTHON.resolve(strict=True)
        assert all(re.fullmatch(r"[0-9a-f]{64}", value or "") for value in (
            args.generation_result_sha256, args.generation_stdout_sha256, args.generation_terminal_sha256,
            args.generation_dispatch_sha256, args.generation_custody_sha256, args.root_admission_sha256))
        identity = step("generationIdentity", lambda: bind_generation_terminal(args))
        record["knownProcessIdentityBound"] = identity is not None and identity["knownProcessIdentityBound"] is True
        if identity is not None:
            for number in range(2):
                item = step("lastObservation", lambda: observation(set(identity["pids"]), set(identity["pgids"]), args.root_admission_sha256))
                if item is not None:
                    record["observations"].append(item)
                if number == 0:
                    time.sleep(0.3)
            record.pop("lastObservation", None)
        record["physicalObservationsAbsentTwice"] = len(record["observations"]) == 2 and all(x["closed"] for x in record["observations"])
        record["knownScopeClosed"] = record["knownProcessIdentityBound"] and record["physicalObservationsAbsentTwice"]
        result_pair = step("resultRead", lambda: read_receipt(GENERATION_RESULT, args.generation_result_sha256, 1024 * 1024))
        custody_pair = step("physicalIntakeRead", lambda: supplied_receipt(args.generation_custody_base64, args.generation_custody_sha256))
        previous_pair = step("previousObservationRead", lambda: supplied_receipt(args.prior_observation_base64, PRIOR_OBSERVATION_SHA, 1024 * 1024))
        accepted_pair = step("previousAcceptanceRead", lambda: supplied_receipt(args.prior_acceptance_base64, PRIOR_ACCEPTANCE_SHA))
        for name in ("resultRead", "physicalIntakeRead", "previousObservationRead", "previousAcceptanceRead"):
            pair = record.pop(name, None)
            if pair is not None:
                record[name.replace("Read", "Binding")] = pair[1]
        private = step("privateSpec", private_spec_metadata)
        if all(value is not None for value in (identity, result_pair, custody_pair, previous_pair, accepted_pair, private)):
            assert private["exists"] is False, "private spec remains present; metadata only"
            step("generationCustody", lambda: verify_generation_custody(result_pair[0], result_pair[1],
                identity, custody_pair[0], previous_pair[0], accepted_pair[0], args))
        record["generationCustodyQualified"] = "generationCustody" in record and not record["errors"]
        if record["knownScopeClosed"] and record["generationCustodyQualified"]:
            record["status"] = "SDK_GENERATOR_KNOWN_SCOPE_CLOSED_AND_OUTPUT_CUSTODY_VERIFIED"
        elif record["knownScopeClosed"]:
            record["status"] = "SDK_GENERATOR_KNOWN_SCOPE_CLOSED_INPUTS_NOT_ACCEPTED"
    except Exception as exc:
        record["errors"].append({"step": "observationBody", "type": type(exc).__name__, "message": str(exc)[:2000]})
    finally:
        signal.alarm(0)
        record["finishedAtUTC"] = utc()
        record["elapsedSeconds"] = time.monotonic() - began
        record["scope"] = "Authenticated original controller/guardian/child PID and process groups plus exact own SDK public command scope; accepted1271 non-config SDK rows and empty lock, current CAS config/backup/receipt, exact seven generation files and the four original generated module roots and project root only. One original output verifier/catalog prefix; no manager, lock-state/resource claim, private contents, arbitrary descendants, project semantic acceptance, native build or tests."
        raw = (json.dumps(record, indent=2) + "\n").encode()
        assert len(raw) <= OUTPUT_LIMIT, "bounded SDK observation output"
        sys.stdout.buffer.write(raw)
        sys.stdout.buffer.flush()
    return 0 if record["status"] == "SDK_GENERATOR_KNOWN_SCOPE_CLOSED_AND_OUTPUT_CUSTODY_VERIFIED" else 1

if __name__ == "__main__":
    raise SystemExit(main())
ROOT_SDK_GENERATION_OBSERVE01
