set -eu
export PYTHONDONTWRITEBYTECODE=1
exec /opt/homebrew/opt/python@3.12/libexec/bin/python3 -S -B -u - --cas-result-sha256 '<ACTUAL_CAS_RESULT_SHA256>' --cas-stdout-sha256 '<ACTUAL_CAS_STDOUT_SHA256>' --cas-stdout-base64 '<ACTUAL_CAS_STDOUT_BASE64>' --cas-terminal-sha256 '<ACTUAL_CAS_TERMINAL_SHA256>' --cas-terminal-base64 '<ACTUAL_CAS_TERMINAL_BASE64>' --cas-dispatch-sha256 '<ACTUAL_CAS_DISPATCH_SHA256>' --cas-pid '<ACTUAL_CAS_PID>' --cas-pgid '<ACTUAL_CAS_PGID>' --new-config-sha256 '<ACTUAL_NEW_CONFIG_SHA256>' --activation-authority-sha256 '<ACTUAL_ACTIVATION_AUTHORITY_SHA256>' --activation-authority-base64 '<ACTUAL_ACTIVATION_AUTHORITY_BASE64>' --root-admission-sha256 '<ACTUAL_ROOT_ADMISSION_SHA256>' --root-authority-base64 '<ACTUAL_ROOT_AUTHORITY_BASE64>' <<'SDK_POSTSTAGE_OBSERVER_SOURCE01'
"""Read-only SDK post-CAS observer; original stable readers and protected rows, no activation, manager or generator action."""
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

import signal, time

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


def read_receipt(path, expected_sha):
    assert re.fullmatch(r"[0-9a-f]{64}", expected_sha or "")
    info = Path(path).lstat()
    assert 0 < info.st_size <= 65536, "bounded actual receipt"
    row = {"bytes": info.st_size, "sha256": expected_sha, "mode": 0o644}
    raw = _raw_exact(path, row, 501)
    value = json.loads(raw)
    assert isinstance(value, dict)
    return value, _resume_regular(path, row, 501)


def supplied_receipt(encoded, expected_sha):
    assert re.fullmatch(r"[0-9a-f]{64}", expected_sha or "")
    assert isinstance(encoded, str) and 0 < len(encoded) <= 4 * ((65536 + 2) // 3)
    raw = base64.b64decode(encoded, validate=True)
    assert 0 < len(raw) <= 65536 and sha(raw) == expected_sha, "authentic supplied JSON receipt"
    value = json.loads(raw)
    assert isinstance(value, dict)
    return value, {"bytes": len(raw), "sha256": expected_sha, "origin": "Root-supplied exact JSON bytes"}


def observation(pids, pgids, activation_authority_sha):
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
                 "--activation-authority-sha256 " + activation_authority_sha in row['command'])]
    return {'startedAtUTC': started, 'atUTC': utc(),
            'knownRoots': root_rows, 'knownGroups': group_rows,
            'exactOwnCommandScope': own_rows, 'psExitCode': process.returncode,
            'closed': not root_rows and not group_rows and not own_rows}


def bind_cas_result(result, result_row, envelope, terminal, stdout_row, args):
    assert set(envelope) == {"path", "bytes", "sha256", "data"}
    assert envelope["path"] == str(RESULT_PATH) and envelope["bytes"] == result_row["bytes"]
    assert envelope["sha256"] == args.cas_result_sha256 and envelope["data"] == result
    assert (json.dumps(envelope["data"], indent=2) + "\n").encode() == _raw_exact(RESULT_PATH, result_row, 501)
    assert type(terminal["returncode"]) is int and terminal["returncode"] == 0 and terminal["transportTimeout"] is False
    assert terminal["dispatchSHA256"] == args.cas_dispatch_sha256
    matching = [row for row in terminal["files"] if row["sha256"] == args.cas_stdout_sha256 and row["bytes"] == stdout_row["bytes"]]
    assert len(matching) == 1, "natural terminal must bind exact CAS stdout bytes"
    assert result["status"] == "SDK_GENERATION_CONFIG_ACTIVATED_GENERATOR_NOT_STARTED"
    assert result["owner"] == OWNER and result["executor"] == "/root" and result["sourceAuthor"] == "/root/presentation_sdk"
    assert result["sourceCommit"] == SOURCE_COMMIT and result["workspace"] == str(ROOT)
    assert type(result["pid"]) is int and result["pid"] == args.cas_pid > 1
    assert type(result["pgid"]) is int and result["pgid"] == args.cas_pgid > 1
    assert args.cas_pid != os.getpid(), "observer is not the recorded CAS process"
    assert result["oldConfigSHA256"] == result["originalConfigBackupSHA256"] == OLD_CONFIG_SHA
    assert result["newConfigSHA256"] == args.new_config_sha256
    assert result["generationAuthoritySHA256"] == args.root_admission_sha256
    assert result["activationRootAdmissionSHA256"] == args.activation_authority_sha256
    assert result["bodyDeadlineSeconds"] == 15 and result["protectedNonConfigRowsVerifiedPrePost"] == 1272
    assert all(result[key] == 0 for key in ("generatorInvocations", "managerImports", "nativeBuildInvocations", "testsExecuted", "deviceActions"))
    assert all(result[key] is False for key in ("workspaceLockAcquired", "leaseWritten", "freshResourceOrProcessClosureClaim", "phaseExecutionGrantedByThisScript"))
    _, activation = root_authority(args.activation_authority_base64, args.activation_authority_sha256,
        ACTIVATION_SCOPE, result["phasePeerMinimumBytes"], result["phasePeerLedgerReference"])
    _, generation = root_authority(args.root_authority_base64, args.root_admission_sha256,
        "SDK_ORIGINAL_GENERATE_ONLY", result["phasePeerMinimumBytes"], result["phasePeerLedgerReference"])
    assert all(activation[key] is True for key in ("approved", "allPrerequisitesRootAccepted", "freshPairedResourceAdmissionAccepted"))
    assert activation["oldConfigSHA256"] == OLD_CONFIG_SHA and activation["newConfigSHA256"] == args.new_config_sha256
    assert activation["generationAuthoritySHA256"] == args.root_admission_sha256
    assert activation["proofBundleSHA256"] == result["proofBundleSHA256"]
    assert all(activation[key] is False for key in ("generationStartedByActivation", "nativeBuildAuthorized", "nativeTestAuthorized"))
    assert result["phasePeerMinimumBytes"] == activation["minimumPeerReserveBytes"] == generation["minimumPeerReserveBytes"]
    assert result["phasePeerLedgerSHA256"] == activation["currentPeerLedgerSHA256"] == generation["currentPeerLedgerSHA256"]
    return {"casReceiptIdentityBound": True, "pid": args.cas_pid, "pgid": args.cas_pgid,
            "resultSHA256": args.cas_result_sha256, "stdoutSHA256": args.cas_stdout_sha256,
            "terminalSHA256": args.cas_terminal_sha256, "dispatchSHA256": args.cas_dispatch_sha256,
            "activationAuthority": activation, "generationAuthority": generation}

def verify_cas_postconditions(result, result_row, authority, activationAuthority, args):
    _directory(ROOT, 501); _directory(SOURCE, 501); _directory(ROOT / "controller", 501); _directory(ACTIVATION, 501)
    info = CONFIG.lstat()
    assert 0 < info.st_size <= 16384
    new_row = {"bytes": info.st_size, "sha256": args.new_config_sha256, "mode": 0o644}
    old_row = {"bytes": OLD_CONFIG_BYTES, "sha256": OLD_CONFIG_SHA, "mode": 0o644}
    new = _raw_exact(CONFIG, new_row, 501)
    old = _raw_exact(BACKUP_PATH, old_row, 501)
    new_identity = _resume_regular(CONFIG, new_row, 501)
    backup_identity = _resume_regular(BACKUP_PATH, old_row, 501)
    assert new_identity == result["newConfigIdentity"] and backup_identity == result["backupIdentity"]
    assert result["backup"] == str(BACKUP_PATH)
    assert result["immutableStageConfigRecordStillDescribes"] == OLD_CONFIG_SHA
    assert not os.path.lexists(ACTIVATION / "RUN_CONFIG.next.json")
    n = json.loads(new); cfg = n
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
    assert changedFields == result["changedFields"]
    assert n["sourceCommit"] == SOURCE_COMMIT and n["owner"] == OWNER
    assert n["actualHost"] is None and n["currentNativeAllocationBytes"] == 0
    assert all(n[key] is False for key in ("nativeBuildAuthorized", "nativeTestAuthorized", "runtimeAuthorized",
        "globalMaintenanceAuthorized", "handwrittenLeaseAuthorized"))
    assert all(value is None for value in n["acceptedGeneration"].values())
    assert n["phases"]["overlay"] == {"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None}
    phase = n["phases"]["generate"]
    assert phase["authorized"] is True and phase["rootAdmissionSHA256"] == args.root_admission_sha256
    assert phase["peerLedgerReference"] == result["phasePeerLedgerReference"]
    assert phase["minimumPeerReserveBytes"] == result["phasePeerMinimumBytes"]
    assert phase["currentPeerLedgerSHA256"] == result["phasePeerLedgerSHA256"]
    assert n["acceptedStage"] == {"materializationSHA256": STAGE_ROW["sha256"], "independentClosureSHA256": STAGE_CLOSURE_SHA, "rootAcceptanceSHA256": STAGE_ROOT_SHA}
    assert n["acceptedQualification"] == {"receiptSHA256": QUALIFICATION_ROW["sha256"], "rootAcceptanceSHA256": QUALIFICATION_ROOT_SHA}
    assert n["acceptedManualContext"]["receiptSHA256"] == MANUAL_RECEIPT_SHA
    for section in ("acceptedStage", "acceptedQualification", "acceptedManualContext"):
        assert all(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value) for value in n[section].values())
        assert result[section] == activationAuthority["acceptedPrerequisites"][section] == n[section]
    assert authority["sourceManifestSHA256"] == n["sourceManifestSHA256"] == SOURCE_MANIFEST_ROW["sha256"]
    assert n["sourcePacketSHA256"] == ARCHIVES[0]["sha256"] and n["sourceClosureSHA256"] == SOURCE_CLOSURE_SHA256
    assert authority["qualificationSHA256"] == n["acceptedQualification"]["receiptSHA256"]
    assert authority["manualContextSHA256"] == n["acceptedManualContext"]["receiptSHA256"]
    active_config_bytes=new
    authority_token=b'"rootAdmissionSHA256": "'+args.root_admission_sha256.encode()+b'"'
    assert active_config_bytes.count(authority_token)==1,"One exact generation authority token"
    normalized_config_bytes=active_config_bytes.replace(authority_token,b'"rootAdmissionSHA256": null',1)
    normalized_config=json.loads(json.dumps(cfg))
    normalized_config["phases"]["generate"]["rootAdmissionSHA256"]=None
    assert json.loads(normalized_config_bytes)==normalized_config,"Only the generation authority field may normalize"
    assert authority["controllerConfigNormalizedSHA256"]==hashlib.sha256(normalized_config_bytes).hexdigest()
    assert result["controllerConfigNormalizedSHA256"] == activationAuthority["controllerConfigNormalizedSHA256"] == authority["controllerConfigNormalizedSHA256"]
    proof_bindings = {
        "stageClosure": n["acceptedStage"]["independentClosureSHA256"],
        "stageRootAcceptance": n["acceptedStage"]["rootAcceptanceSHA256"],
        "qualificationRootAcceptance": n["acceptedQualification"]["rootAcceptanceSHA256"],
        "manualRootAcceptance": n["acceptedManualContext"]["rootAcceptanceSHA256"],
        "peerLedger": phase["currentPeerLedgerSHA256"]}
    assert result["proofSHA256s"] == activationAuthority["proofSHA256s"] == proof_bindings
    rows = protected_rows(n)
    assert len(rows) == 1271 and all(row["path"] != "controller/RUN_CONFIG.json" for row in rows)
    qraw = _raw_exact(ROOT / QUALIFICATION_ROW["path"], QUALIFICATION_ROW, 501)
    q = verify_qualification(qraw, QUALIFICATION_ROW["sha256"], HOSTNAME, False)
    manual_row = next(row for row in rows if row["path"] == "admission/MANUAL-CONTEXT.json")
    manual_raw = _raw_exact(ROOT / manual_row["path"], manual_row, 501)
    manual = verify_manual_context(manual_raw, MANUAL_RECEIPT_SHA, q, QUALIFICATION_ROW["sha256"])
    assert manual["authorized"] is False and manual["generationAuthorized"] is False and manual["rootAcceptance"] is None
    lock_row = manual["lockIdentity"]
    first = stable_protected(rows, lock_row)
    assert len(first) == 1272
    absent = [ROOT / "execution-generate01", ROOT / "execution-overlay01", ROOT / "tmp", ROOT / "clang-module-cache", ROOT / "swiftpm-module-cache"]
    assert n["newGeneratedOutputRoots"] == ["sdk/Examples/ActionsLab/Generated/Host", "sdk/Examples/ActionsLab/Generated/ComposeShare", "sdk/Examples/ActionsLab/Generated/ComposeAction", "sdk/Examples/ActionsLab/Generated/SpotlightPreview", "sdk/Examples/ActionsLab/iTorahActionsLab.xcodeproj"]
    absent += [ROOT / name for name in n["newGeneratedOutputRoots"]]
    assert all(not os.path.lexists(path) for path in absent), "original generator paths must remain absent"
    second = stable_protected(rows, lock_row)
    assert second == first, "declared non-config SDK rows/empty lock changed during observation"
    assert _resume_regular(CONFIG, new_row, 501) == new_identity
    assert _resume_regular(BACKUP_PATH, old_row, 501) == backup_identity
    assert _resume_regular(RESULT_PATH, result_row, 501) == result_row
    assert not os.path.lexists(ACTIVATION / "RUN_CONFIG.next.json")
    return {"protectedSDKRows": 1271, "externalEmptyLockRows": 1, "protectedRows": first,
            "all1272CurrentIdentitiesStableBeforeAfter": True, "recordedCASPrePostCount": 1272,
            "configIdentity": new_identity, "backupIdentity": backup_identity, "resultIdentity": result_row,
            "only12DeclaredActivationLeaves": True, "changedFields": changedFields,
            "normalizedConfigSHA256": sha(normalized_config_bytes),
            "originalManualConsumerVerified": True, "currentHelpersAndToolsExact": True,
            "absentGeneratorPaths": [str(path) for path in absent], "currentResourceProbeClaim": False,
            "advisoryLockHeldStateClaim": False, "generationStarted": False}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cas-result-sha256", required=True)
    parser.add_argument("--cas-stdout-sha256", required=True)
    parser.add_argument("--cas-stdout-base64", required=True)
    parser.add_argument("--cas-terminal-sha256", required=True)
    parser.add_argument("--cas-terminal-base64", required=True)
    parser.add_argument("--cas-dispatch-sha256", required=True)
    parser.add_argument("--cas-pid", type=int, required=True)
    parser.add_argument("--cas-pgid", type=int, required=True)
    parser.add_argument("--new-config-sha256", required=True)
    parser.add_argument("--activation-authority-sha256", required=True)
    parser.add_argument("--activation-authority-base64", required=True)
    parser.add_argument("--root-admission-sha256", required=True)
    parser.add_argument("--root-authority-base64", required=True)
    args = parser.parse_args()
    began = time.monotonic()
    record = {"schema": "SDK_POST_CAS_ORIGINAL_PROTOCOL_READONLY_OBSERVER_1", "status": "NOT_QUALIFIED",
              "startedAtUTC": utc(), "observerPID": os.getpid(), "observerPGID": os.getpgrp(),
              "sourceCommit": SOURCE_COMMIT, "workspace": str(ROOT), "expectedCASSourceSHA256": CAS_SOURCE_SHA,
              "actualCASResultSHA256": args.cas_result_sha256, "actualCASStdoutSHA256": args.cas_stdout_sha256,
              "actualCASTerminalSHA256": args.cas_terminal_sha256, "actualCASDispatchSHA256": args.cas_dispatch_sha256,
              "actualActivationAuthoritySHA256": args.activation_authority_sha256, "actualGenerationAuthoritySHA256": args.root_admission_sha256,
              "expectedNewConfigSHA256": args.new_config_sha256, "casReceiptIdentityBound": False,
              "knownScopeClosed": False, "physicalObservationsAbsentTwice": False, "casPostconditionsQualified": False,
              "observations": [], "errors": [], "bodySeconds": BODY_SECONDS, "psTimeoutSeconds": PS_SECONDS,
              "filesWritten": 0, "signalsSent": 0, "GitInvocations": 0, "managerImported": False,
              "lockAcquired": False, "leaseWritten": False, "maintenanceExecuted": False,
              "resourceProbeExecuted": False, "generatorExecuted": False, "nativeBuildExecuted": False, "testsExecuted": 0,
              "advisoryLockHeldStateClaim": False, "arbitraryDescendantsClaim": False,
              "perCommandChildIdentityClaim": False, "observerOwnClosureClaim": False}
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
        assert type(args.cas_pid) is int and args.cas_pid > 1 and type(args.cas_pgid) is int and args.cas_pgid > 1
        assert all(re.fullmatch(r"[0-9a-f]{64}", value or "") for value in (
            args.cas_result_sha256, args.cas_stdout_sha256, args.cas_terminal_sha256, args.cas_dispatch_sha256,
            args.new_config_sha256, args.activation_authority_sha256, args.root_admission_sha256))
        result_pair = step("resultRead", lambda: read_receipt(RESULT_PATH, args.cas_result_sha256))
        stdout_pair = step("stdoutRead", lambda: supplied_receipt(args.cas_stdout_base64, args.cas_stdout_sha256))
        terminal_pair = step("terminalRead", lambda: supplied_receipt(args.cas_terminal_base64, args.cas_terminal_sha256))
        for name in ("resultRead", "stdoutRead", "terminalRead"):
            pair = record.pop(name, None)
            if pair is not None:
                record[name.replace("Read", "Binding")] = pair[1]
        identity = None
        if result_pair is not None and stdout_pair is not None and terminal_pair is not None:
            identity = step("casIdentity", lambda: bind_cas_result(result_pair[0], result_pair[1],
                stdout_pair[0], terminal_pair[0], stdout_pair[1], args))
            record["casReceiptIdentityBound"] = identity is not None and identity["casReceiptIdentityBound"] is True
        for number in range(2):
            item = step("lastObservation", lambda: observation({args.cas_pid}, {args.cas_pgid}, args.activation_authority_sha256))
            if item is not None:
                record["observations"].append(item)
            if number == 0:
                time.sleep(0.3)
        record.pop("lastObservation", None)
        record["physicalObservationsAbsentTwice"] = len(record["observations"]) == 2 and all(x["closed"] for x in record["observations"])
        record["knownScopeClosed"] = record["casReceiptIdentityBound"] and record["physicalObservationsAbsentTwice"]
        if identity is not None:
            step("casPostconditions", lambda: verify_cas_postconditions(result_pair[0], result_pair[1],
                identity["generationAuthority"], identity["activationAuthority"], args))
        record["casPostconditionsQualified"] = "casPostconditions" in record and not record["errors"]
        if record["knownScopeClosed"] and record["casPostconditionsQualified"]:
            record["status"] = "SDK_CAS_KNOWN_SCOPE_CLOSED_AND_CONFIG_CUSTODY_VERIFIED"
        elif record["knownScopeClosed"]:
            record["status"] = "SDK_CAS_KNOWN_SCOPE_CLOSED_INPUTS_NOT_ACCEPTED"
    except Exception as exc:
        record["errors"].append({"step": "observationBody", "type": type(exc).__name__, "message": str(exc)[:2000]})
    finally:
        signal.alarm(0)
        record["finishedAtUTC"] = utc()
        record["elapsedSeconds"] = time.monotonic() - began
        record["scope"] = "Authenticated recorded CAS PID/PGID and exact own SDK command scope; declared 1271 non-config SDK rows plus existing empty lock, active config, original backup and RESULT only. No new inventory, current lock-state/resource claim, arbitrary descendants, manager, generation or native acceptance."
        raw = (json.dumps(record, indent=2) + "\n").encode()
        assert len(raw) <= OUTPUT_LIMIT, "bounded SDK observation output"
        sys.stdout.buffer.write(raw)
        sys.stdout.buffer.flush()
    return 0 if record["status"] == "SDK_CAS_KNOWN_SCOPE_CLOSED_AND_CONFIG_CUSTODY_VERIFIED" else 1

if __name__ == "__main__":
    raise SystemExit(main())
SDK_POSTSTAGE_OBSERVER_SOURCE01
