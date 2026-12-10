set -eu
export PYTHONDONTWRITEBYTECODE=1
exec /opt/homebrew/opt/python@3.12/libexec/bin/python3 -S -B -u - --materialization-sha256 '<ACTUAL_MATERIALIZATION_SHA256>' --stage-pid '<ACTUAL_STAGE_PID>' --stage-pgid '<ACTUAL_STAGE_PGID>' --upload-result-sha256 '<ACTUAL_UPLOAD_STDOUT_SHA256>' --upload-result-base64 '<ACTUAL_UPLOAD_STDOUT_BASE64>' --upload-pid '<ACTUAL_UPLOAD_PID>' --upload-pgid '<ACTUAL_UPLOAD_PGID>' <<'SDK_POSTSTAGE_OBSERVER_SOURCE01'
"""New read-only SDK poststage observation adapter; no materialization, manager or native action."""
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

# New bounded poststage observation glue. The selected SDK readers below remain
# byte-exact to the original qualification contract; no manager module is loaded.
import signal, time
from pathlib import PurePosixPath

BODY_SECONDS = 30
PS_SECONDS = 3
OUTPUT_LIMIT = 1024 * 1024
HOSTNAME = 'b9c3396a-d75c-4700-870e-9cb7387c97ae'
STAGE_SOURCE_SHA = None
UPLOAD_SOURCE_SHA = None
AUTHORITY_SHA = None
AUTHORITY_BYTES = None
LEDGER_SHA = None
LEDGER_REFERENCE = None
QUALIFICATION_SHA = '6617fc666500920327283438ae1f2c4c59bf5f905abf58403ac41d118ceab46e'
QUALIFICATION_ROOT_SHA = 'cf9e7c4f2cd5588ffb20726763079636b7faed2b96e82ed654bd7ca95e9b5371'
QUALIFIER_KNOWN_CLOSURE_SHA = 'a81e48b7d48d4da7212c70228ff265014e3f2ce7733bed258f43ebd596768b0d'
SOURCE_MANIFEST_ROW = {"path":"SOURCE-MANIFEST.json","bytes":599897,"sha256":"a1ba4a041fe800acf4c52333139c652ad04d70529eaf78837b737890b38946b8","mode":0o644}
CONTROL_MANIFEST_ROW = {"path":"CONTROLLER-MANIFEST.json","bytes":2106,"sha256":"959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e","mode":0o644}
QUALIFICATION_ROW = {"path":"admission/INSTALLED-QUALIFICATION.json","bytes":5523,"sha256":'6617fc666500920327283438ae1f2c4c59bf5f905abf58403ac41d118ceab46e',"mode":0o644}
AUTHORITY_ROW = {"path":"admission/STAGE-AUTHORITY.json","bytes":AUTHORITY_BYTES,"sha256":AUTHORITY_SHA,"mode":0o644}
CONFIG_SHA = '6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c'
PIN_SHA = 'df2c409a16c6ed7eb623203aaed55b170ff9bb7111e137681c874928b367975e'
ARCHIVE_ROWS = tuple([
 {"path":"SHARE-HOST-SOURCES.tar.gz","bytes":85267,"sha256":"f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff","mode":0o644},
 {"path":"HANLIN-SELECTED-PROFILE.tar.gz","bytes":17536936,"sha256":"9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5","mode":0o644},
 {"path":"CONTROLLER-PACKET.tar.gz","bytes":None,"sha256":None,"mode":0o644},
])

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


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def sha(b):
    return hashlib.sha256(b).hexdigest()


def expired(_signum, _frame):
    raise TimeoutError('read-only observation body deadline exceeded')



def relative_path(value):
    assert isinstance(value, str) and value
    path = PurePosixPath(value)
    assert not path.is_absolute() and ".." not in path.parts
    assert path.as_posix() == value and all(part not in ("", ".") for part in path.parts)
    return path

def read_receipt(path, expected_sha):
    assert re.fullmatch(r"[0-9a-f]{64}", expected_sha or "")
    info = Path(path).lstat()
    assert 0 < info.st_size <= 65536, "bounded actual receipt"
    row = {"bytes": info.st_size, "sha256": expected_sha, "mode": 0o644}
    raw = _raw_exact(path, row, 501)
    value = json.loads(raw)
    assert isinstance(value, dict)
    return value, _resume_regular(path, row, 501)

def upload_receipt(encoded, expected_sha):
    assert re.fullmatch(r"[0-9a-f]{64}", expected_sha or "")
    assert isinstance(encoded, str) and 0 < len(encoded) <= 4 * ((65536 + 2) // 3)
    raw = base64.b64decode(encoded, validate=True)
    assert 0 < len(raw) <= 65536 and sha(raw) == expected_sha, "authentic upload stdout receipt"
    value = json.loads(raw)
    assert isinstance(value, dict)
    return value, {"bytes": len(raw), "sha256": expected_sha, "origin": "Root-supplied exact upload stdout JSON"}

def bind_identities(materialization, uploaded, args):
    assert materialization["scope"] == "SDK_SELECTED_SHARE_SOURCE_AND_INERT_GENERATION_CONTROL_MATERIALIZATION_ONLY"
    assert materialization["sourceCommit"] == SOURCE_COMMIT and materialization["owner"] == OWNER
    assert materialization["agentID"] == "agent-9c293c1cf55e4140a146da3aff2a16c1"
    assert materialization["conversationID"] == "conv-3be487f363704f81bcec61339386b15f"
    assert materialization["root"] == str(ROOT) and materialization["upload"] == str(UPLOAD / ARCHIVE_ROWS[0]["path"])
    assert materialization["uid"] == 501 and materialization["rootAdmissionSHA256"] == AUTHORITY_SHA
    assert materialization["peerLedgerReference"] == LEDGER_REFERENCE
    assert materialization["archiveSHA256"] == ARCHIVE_ROWS[0]["sha256"]
    assert materialization["controllerConfigSHA256"] == CONFIG_SHA
    assert uploaded["scope"] == "SDK_FIXED_THREE_ARCHIVE_UPLOAD_ONLY"
    assert uploaded["rootStageAuthoritySHA256"] == AUTHORITY_SHA
    assert uploaded["stageExecuted"] is False and uploaded["generatorExecuted"] is False and uploaded["tests"] == 0
    expected = ((materialization, args.stage_pid, args.stage_pgid),
                (uploaded, args.upload_pid, args.upload_pgid))
    for receipt, pid, pgid in expected:
        assert type(receipt["pid"]) is int and type(receipt["pgid"]) is int
        assert receipt["pid"] == pid > 1 and receipt["pgid"] == pgid > 1
        assert pid != os.getpid(), "observer is not a recorded producer"
        assert isinstance(receipt["startedAtUTC"], str) and isinstance(receipt["finishedAtUTC"], str)
    return {"authenticatedMaterializationIdentity": {"pid": args.stage_pid, "pgid": args.stage_pgid},
            "authenticatedUploadIdentity": {"pid": args.upload_pid, "pgid": args.upload_pgid},
            "bothReceiptIdentitiesBound": True, "authoritySHA256": AUTHORITY_SHA,
            "materializationStatus": materialization.get("status"), "uploadStatus": uploaded.get("status")}

def observation(pids, pgids):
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
                 "--root-admission-sha256 " + AUTHORITY_SHA in row['command'])]
    return {'startedAtUTC': started, 'atUTC': utc(),
            'knownRoots': root_rows, 'knownGroups': group_rows,
            'exactOwnCommandScope': own_rows, 'psExitCode': process.returncode,
            'closed': not root_rows and not group_rows and not own_rows}

def payload_contract():
    source_raw = _raw_exact(ROOT / SOURCE_MANIFEST_ROW["path"], SOURCE_MANIFEST_ROW, 501)
    control_raw = _raw_exact(ROOT / CONTROL_MANIFEST_ROW["path"], CONTROL_MANIFEST_ROW, 501)
    source = json.loads(source_raw)
    control = json.loads(control_raw)
    assert source["baseCommit"] == SOURCE_COMMIT and source["owner"] == OWNER
    assert source["sourceClosureSHA256"] == SOURCE_CLOSURE_SHA256 and source["actualGeneration"] is False
    assert source["counts"] == {"files":1257, "sourceBytes":38073635, "immutableFiles":1257}
    assert source["newOutputRootsOnly"] == ['sdk/Examples/ActionsLab/Generated/Host', 'sdk/Examples/ActionsLab/Generated/ComposeShare', 'sdk/Examples/ActionsLab/Generated/ComposeAction', 'sdk/Examples/ActionsLab/Generated/SpotlightPreview', 'sdk/Examples/ActionsLab/iTorahActionsLab.xcodeproj']
    assert len(source["files"]) == 1257 and all(x["mutableByOriginalGenerator"] is False for x in source["files"])
    assert control["sourceCommit"] == SOURCE_COMMIT and control["owner"] == OWNER and control["destination"] == str(ROOT)
    assert control["sourceClosureSHA256"] == SOURCE_CLOSURE_SHA256
    assert control["sourceManifestSHA256"] == SOURCE_MANIFEST_ROW["sha256"] and control["sourcePacketSHA256"] == ARCHIVE_ROWS[0]["sha256"]
    assert control["fileCount"] == len(control["files"]) == 7 and control["totalBytes"] == 650752
    assert all(control[key] is False for key in ("nativeBuildAuthorized", "nativeTestAuthorized", "generationAuthorized", "checkAuthorized", "globalMaintenanceAuthorized"))
    rows = [dict(row) for row in source["files"]] + control["files"]
    rows += [CONTROL_MANIFEST_ROW, QUALIFICATION_ROW, AUTHORITY_ROW]
    assert len(rows) == 1267 and len({x["path"] for x in rows}) == 1267
    assert len({x["path"].casefold() for x in rows}) == 1267
    assert sum(x["bytes"] for x in source["files"]) == 38073635 and sum(x["bytes"] for x in control["files"]) == 650752
    for row in rows:
        relative_path(row["path"])
        assert type(row["bytes"]) is int and 0 <= row["bytes"] < 8 * 1024**2
        assert type(row["mode"]) is int and row["mode"] in (0o644, 0o755)
        assert re.fullmatch(r"[0-9a-f]{64}", row["sha256"])
    return rows, source, control

def inert_config(rows, source):
    row = next(x for x in rows if x["path"] == "controller/RUN_CONFIG.json")
    assert row["bytes"] == 3913 and row["sha256"] == CONFIG_SHA and row["mode"] == 0o644
    cfg = json.loads(_raw_exact(ROOT / row["path"], row, 501))
    assert cfg["sourceCommit"] == SOURCE_COMMIT and cfg["owner"] == OWNER and cfg["nativeDispatcher"] == "/root"
    assert cfg["sourceManifestSHA256"] == SOURCE_MANIFEST_ROW["sha256"] and cfg["sourcePacketSHA256"] == ARCHIVE_ROWS[0]["sha256"]
    assert cfg["sourceClosureSHA256"] == SOURCE_CLOSURE_SHA256
    assert cfg["actualHost"] is None and cfg["currentNativeAllocationBytes"] == 0
    assert all(cfg[key] is False for key in ("nativeBuildAuthorized", "nativeTestAuthorized", "runtimeAuthorized", "globalMaintenanceAuthorized", "handwrittenLeaseAuthorized"))
    assert cfg["phases"] == {"generate":{"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None},"overlay":{"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None}}
    assert all(all(value is None for value in cfg[key].values()) for key in ("acceptedStage", "acceptedGeneration", "acceptedQualification", "acceptedManualContext"))
    assert cfg["newGeneratedOutputRoots"] == source["newOutputRootsOnly"]
    assert cfg["hostSwiftMode"] == "5.0" and cfg["packageSwiftMode"] == "v5" and cfg["historicalSwift6Acceptance"] is False
    assert len(cfg["controllerFiles"]) == 4
    for item in cfg["controllerFiles"]:
        expected = next(x for x in rows if x["path"] == "controller/" + item["path"])
        assert all(item[key] == expected[key] for key in ("bytes", "sha256", "mode"))
    assert sha(PIN) == PIN_SHA and len(PIN) == 291
    pin = next(x for x in rows if x["path"] == ".storage-pin")
    assert pin["sha256"] == PIN_SHA and _raw_exact(ROOT / ".storage-pin", pin, 501) == PIN
    absent = [ROOT / "execution-generate01", ROOT / "execution-overlay01", ROOT / "admission/MANUAL-CONTEXT.json"]
    absent += [ROOT / name for name in cfg["newGeneratedOutputRoots"]]
    assert all(not os.path.lexists(path) for path in absent), "generation/manual-context paths must remain absent"
    return {"configSHA256": CONFIG_SHA, "ownPinSHA256": PIN_SHA, "allGrantsFalseAndAcceptedNull": True,
            "absentPaths": [str(x) for x in absent], "currentHostProfileOnly": "5.0/v5"}

def archive_custody(uploaded):
    assert uploaded["status"] == "THREE_EXACT_SHARE_ARCHIVES_UPLOADED_STAGE_NOT_STARTED"
    written = uploaded["written"]
    assert len(written) == 3 and {x["path"] for x in written} == {str(UPLOAD / x["path"]) for x in ARCHIVE_ROWS}
    out = []
    fields = ("bytes", "sha256", "mode", "uid", "nlink", "device", "inode", "mtimeNS")
    for row in ARCHIVE_ROWS:
        old = next(x for x in written if x["path"] == str(UPLOAD / row["path"]))
        assert all(old[key] == row[key] for key in ("bytes", "sha256", "mode"))
        assert old["uid"] == 501 and old["nlink"] == 1
        now = _resume_regular(ROOT / row["path"], row, 501)
        assert all(now[key] == old[key] for key in fields), "original rename identity changed"
        assert not os.path.lexists(UPLOAD / row["path"])
        out.append(now)
    _directory(UPLOAD, 501)
    assert list(UPLOAD.iterdir()) == [], "original upload namespace must contain no retained archive or extra leaf"
    return {"archives": out, "allThreeOriginalUploadIdentitiesPreservedAfterRename": True, "uploadDirectoryEmpty": True}

def namespace_inventory(rows, materialization_row):
    expected = {row["path"] for row in rows} | {row["path"] for row in ARCHIVE_ROWS} | {"MATERIALIZATION.json"}
    assert len(expected) == 1271
    children = {"": set()}
    for name in expected:
        parts = relative_path(name).parts
        for index, part in enumerate(parts):
            parent = "/".join(parts[:index])
            children.setdefault(parent, set()).add(part)
            if index + 1 < len(parts):
                children.setdefault("/".join(parts[:index + 1]), set())
    directory_rows = []
    for name in sorted(children):
        directory = ROOT / name
        directory_rows.append(_directory(directory, 501))
        assert {child.name for child in directory.iterdir()} == children[name], "unexpected own namespace entry: " + str(directory)
    allocated = sum((ROOT / name).lstat().st_blocks * 512 for name in expected)
    allocated += sum((ROOT / name).lstat().st_blocks * 512 for name in children)
    allocated += UPLOAD.lstat().st_blocks * 512
    assert allocated <= 64 * 1024**2, "original stage own cap"
    assert _resume_regular(ROOT / "MATERIALIZATION.json", materialization_row, 501) == materialization_row
    return {"fileCount": 1271, "payloadCount": 1267, "retainedArchiveCount": 3, "materializationCount": 1,
            "directoryCount": len(directory_rows), "directories": directory_rows,
            "currentAllocatedStageScopeBytes": allocated, "ownStageCapBytes": 64 * 1024**2,
            "noAdditionalEntries": True}

def original_stage_outcome(materialization, uploaded, authority):
    assert materialization["status"] == "SDK_SOURCE_STAGED_GENERATION_NOT_STARTED"
    assert materialization["sourcePacketSHA256"] == ARCHIVE_ROWS[0]["sha256"] and materialization["sourceManifestSHA256"] == SOURCE_MANIFEST_ROW["sha256"]
    assert materialization["controlPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"] and materialization["controlManifestSHA256"] == CONTROL_MANIFEST_ROW["sha256"]
    assert materialization["profilePacketSHA256"] == ARCHIVE_ROWS[1]["sha256"]
    assert materialization["payloadInventoryBinding"] == {"sourceManifestSHA256":SOURCE_MANIFEST_ROW["sha256"],"controllerManifestSHA256":CONTROL_MANIFEST_ROW["sha256"]}
    assert materialization["installedQualificationSHA256"] == QUALIFICATION_SHA and materialization["qualificationRootAcceptanceSHA256"] == QUALIFICATION_ROOT_SHA
    assert materialization["currentPeerMinimumBytes"] == authority["minimumPeerReserveBytes"]
    assert materialization["currentPeerLedgerSHA256"] == authority["currentPeerLedgerSHA256"] == LEDGER_SHA
    assert materialization["hostname"] == authority["hostname"] == HOSTNAME
    assert materialization["stageCapBytes"] == 64 * 1024**2 and materialization["osMarginBytes"] == 4 * 1024**3
    assert type(materialization["peerReserveBytes"]) is int and materialization["peerReserveBytes"] >= authority["minimumPeerReserveBytes"]
    assert materialization["payloadRowsExactCount"] == materialization["verifiedWrittenFiles"] == 1267
    assert all(materialization[key] is True for key in ("all1257SelectedInputRowsExact", "allFiveControlsPinAndSourceManifestRowsExact", "frozenPhaseFlagsRemainFalse", "generatedOutputRootsRemainAbsent", "targetCreated", "archiveMovedIntoOwnedRoot", "profileArchiveMovedIntoOwnedRoot", "sourceDirectoryMaterialized"))
    assert all(materialization[key] is False for key in ("install", "resolve", "compileExecuted", "deviceAction", "installAuthorized", "managerImported", "maintenanceExecuted", "leaseWritten"))
    assert materialization["gitInvocations"] == materialization["testsExecuted"] == 0
    assert materialization["newGeneratedOutputRoots"] == ['sdk/Examples/ActionsLab/Generated/Host', 'sdk/Examples/ActionsLab/Generated/ComposeShare', 'sdk/Examples/ActionsLab/Generated/ComposeAction', 'sdk/Examples/ActionsLab/Generated/SpotlightPreview', 'sdk/Examples/ActionsLab/iTorahActionsLab.xcodeproj']
    assert 0 <= materialization["observedPeakAllocatedBytes"] <= 64 * 1024**2
    assert 0 <= materialization["allocatedBytesBeforeReceipt"] <= 64 * 1024**2
    for receipt, first_name, second_name, post_name, own_cap in ((materialization, "first", "second", "postflight", 64 * 1024**2), (uploaded["preflight"], "first", "second", None, 32 * 1024**2)):
        first, second = receipt[first_name], receipt[second_name]
        assert first["pressure"] == second["pressure"] == 1
        assert min(first["availableBytes"], second["availableBytes"]) >= 4 * 1024**3
        assert first["swapouts"] == second["swapouts"]
        assert min(first["freeBytes"], second["freeBytes"]) >= materialization["peerReserveBytes"] + 4 * 1024**3 + own_cap
        post = receipt[post_name] if post_name is not None else uploaded["postflight"]
        assert post["pressure"] == 1 and post["availableBytes"] >= 4 * 1024**3
        assert post["swapouts"] == second["swapouts"]
        assert post["freeBytes"] >= materialization["peerReserveBytes"] + 4 * 1024**3
    assert 0 <= uploaded["ownAllocatedBytes"] <= 32 * 1024**2
    return {"originalSuccessStatus": True, "originalResourcePredicatesRecorded": True,
            "currentResourceProbeClaim": False, "verifiedWrittenFiles": 1267,
            "generationStarted": False, "nativeAcceptance": False}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--materialization-sha256", required=True)
    parser.add_argument("--stage-pid", type=int, required=True)
    parser.add_argument("--stage-pgid", type=int, required=True)
    parser.add_argument("--upload-result-sha256", required=True)
    parser.add_argument("--upload-result-base64", required=True)
    parser.add_argument("--upload-pid", type=int, required=True)
    parser.add_argument("--upload-pgid", type=int, required=True)
    args = parser.parse_args()
    began = time.monotonic()
    record = {"schema":"SDK_POSTSTAGE_NEW_READONLY_OBSERVER_ORIGINAL_PROTOCOL_1", "status":"NOT_QUALIFIED",
              "startedAtUTC":utc(), "observerPID":os.getpid(), "observerPGID":os.getpgrp(),
              "sourceCommit":SOURCE_COMMIT, "workspace":str(ROOT),
              "actualMaterializationSHA256":args.materialization_sha256, "actualUploadReceiptSHA256":args.upload_result_sha256,
              "stageSourceSHA256":STAGE_SOURCE_SHA, "uploadSourceSHA256":UPLOAD_SOURCE_SHA,
              "historicalQualifierKnownClosureSHA256":QUALIFIER_KNOWN_CLOSURE_SHA,
              "knownScopeClosed":False, "bothReceiptIdentitiesBound":False, "physicalObservationsAbsentTwice":False,
              "stagePostconditionsQualified":False, "observations":[], "errors":[],
              "filesWritten":0, "signalsSent":0, "GitInvocations":0, "managerImported":False,
              "lockAcquired":False, "leaseWritten":False, "maintenanceExecuted":False,
              "generatorExecuted":False, "nativeBuildExecuted":False, "testsExecuted":0,
              "arbitraryDescendantsClaim":False, "perCommandChildIdentityClaim":False,
              "observerOwnClosureClaim":False, "bodySeconds":BODY_SECONDS, "psTimeoutSeconds":PS_SECONDS}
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
            record["errors"].append({"step":name, "type":type(exc).__name__, "message":str(exc)[:2000]})
            return None
    signal.signal(signal.SIGALRM, expired)
    signal.alarm(BODY_SECONDS)
    try:
        assert sys.platform == "darwin" and os.getuid() == os.geteuid() == 501 and os.uname().nodename == HOSTNAME
        assert sys.flags.no_site == 1 and sys.dont_write_bytecode and sys.flags.optimize == 0
        assert Path(sys.executable).resolve(strict=True) == PYTHON.resolve(strict=True)
        assert all(type(x) is int and x > 1 for x in (args.stage_pid, args.stage_pgid, args.upload_pid, args.upload_pgid))
        assert re.fullmatch(r"[0-9a-f]{64}", args.materialization_sha256) and re.fullmatch(r"[0-9a-f]{64}", args.upload_result_sha256)
        materialized = step("materializationRead", lambda: read_receipt(ROOT / "MATERIALIZATION.json", args.materialization_sha256))
        uploaded_pair = step("uploadReceiptRead", lambda: upload_receipt(args.upload_result_base64, args.upload_result_sha256))
        for name in ("materializationRead", "uploadReceiptRead"):
            pair = record.pop(name, None)
            if pair is not None:
                record[name.replace("Read", "Binding")] = pair[1]
        materialization = materialized[0] if materialized is not None else None
        uploaded = uploaded_pair[0] if uploaded_pair is not None else None
        if materialization is not None and uploaded is not None:
            identity = step("receiptIdentities", lambda: bind_identities(materialization, uploaded, args))
            record["bothReceiptIdentitiesBound"] = identity is not None and identity["bothReceiptIdentitiesBound"] is True
        for number in range(2):
            item = step("lastObservation", lambda: observation({args.stage_pid,args.upload_pid}, {args.stage_pgid,args.upload_pgid}))
            if item is not None:
                record["observations"].append(item)
            if number == 0:
                time.sleep(0.3)
        record.pop("lastObservation", None)
        record["physicalObservationsAbsentTwice"] = len(record["observations"]) == 2 and all(x["closed"] for x in record["observations"])
        record["knownScopeClosed"] = record["bothReceiptIdentitiesBound"] and record["physicalObservationsAbsentTwice"]
        payload = step("payloadContract", payload_contract)
        record.pop("payloadContract", None)
        if payload is not None:
            rows, source, control = payload
            first = step("payloadRows", lambda: [_resume_regular(ROOT / row["path"], row, 501) for row in rows])
            step("inertConfig", lambda: inert_config(rows, source))
            authority_raw = _raw_exact(ROOT / AUTHORITY_ROW["path"], AUTHORITY_ROW, 501)
            if materialization is not None:
                _, authority = root_authority(base64.b64encode(authority_raw).decode(), AUTHORITY_SHA,
                    "SDK_SELECTED_SHARE_STAGE_ONLY", materialization["peerReserveBytes"], LEDGER_REFERENCE)
                assert authority["currentPeerLedgerSHA256"] == LEDGER_SHA
                assert authority["sourceManifestSHA256"] == SOURCE_MANIFEST_ROW["sha256"] and authority["sourcePacketSHA256"] == ARCHIVE_ROWS[0]["sha256"]
                assert authority["controllerPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"] and authority["controllerConfigSHA256"] == CONFIG_SHA
                assert authority["profilePacketSHA256"] == ARCHIVE_ROWS[1]["sha256"]
                assert authority["qualificationSHA256"] == QUALIFICATION_SHA and authority["qualificationRootAcceptanceSHA256"] == QUALIFICATION_ROOT_SHA
                qraw = _raw_exact(ROOT / QUALIFICATION_ROW["path"], QUALIFICATION_ROW, 501)
                qualification = step("qualificationRead", lambda: verify_qualification(qraw, QUALIFICATION_SHA, HOSTNAME, False))
                record.pop("qualificationRead", None)
                if qualification is not None:
                    record["currentQualification"] = {"receiptSHA256":QUALIFICATION_SHA, "rootAcceptanceSHA256":QUALIFICATION_ROOT_SHA,
                        "allFourHelpersAndFourToolsStillExact":True, "newVersionCommands":0, "historicalPrestageAbsenceNotReasserted":True}
                if uploaded is not None:
                    step("archiveCustody", lambda: archive_custody(uploaded))
                    step("originalStageOutcome", lambda: original_stage_outcome(materialization, uploaded, authority))
                if materialized is not None:
                    step("namespaceInventory", lambda: namespace_inventory(rows, materialized[1]))
            if first is not None:
                second = step("payloadRowsAfter", lambda: [_resume_regular(ROOT / row["path"], row, 501) for row in rows])
                record.pop("payloadRowsAfter", None)
                assert second == first, "1267 source/controller/admission identities changed during observation"
                record["all1267RowsStableBeforeAfter"] = True
        required = ("inertConfig", "currentQualification", "archiveCustody", "originalStageOutcome", "namespaceInventory")
        record["stagePostconditionsQualified"] = (record.get("all1267RowsStableBeforeAfter") is True
            and len(record.get("payloadRows", [])) == 1267 and all(key in record for key in required) and not record["errors"])
        if record["knownScopeClosed"] and record["stagePostconditionsQualified"]:
            record["status"] = "SDK_STAGE_KNOWN_SCOPE_CLOSED_AND_1267_INPUTS_VERIFIED"
        elif record["knownScopeClosed"]:
            record["status"] = "SDK_STAGE_KNOWN_SCOPE_CLOSED_INPUTS_NOT_ACCEPTED"
    except Exception as exc:
        record["errors"].append({"step":"observationBody", "type":type(exc).__name__, "message":str(exc)[:2000]})
    finally:
        signal.alarm(0)
        record["finishedAtUTC"] = utc()
        record["elapsedSeconds"] = time.monotonic() - began
        record["scope"] = "Authenticated recorded upload/stage PID and PGID pairs plus exact SDK command scope. All 1267 immutable payloads, three retained archives and materialization receipt only. No arbitrary descendants, generation, manager or native acceptance."
        raw = (json.dumps(record, indent=2) + "\n").encode()
        assert len(raw) <= OUTPUT_LIMIT, "bounded SDK observation output"
        sys.stdout.buffer.write(raw)
        sys.stdout.buffer.flush()
    return 0 if record["status"] == "SDK_STAGE_KNOWN_SCOPE_CLOSED_AND_1267_INPUTS_VERIFIED" else 1

if __name__ == "__main__":
    raise SystemExit(main())
SDK_POSTSTAGE_OBSERVER_SOURCE01
