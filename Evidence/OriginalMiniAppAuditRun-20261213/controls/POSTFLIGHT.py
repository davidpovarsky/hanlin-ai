import os,sys,json,pathlib,hashlib,stat,datetime,time,fcntl,re,resource,shutil
# Inert independent read-only Audit postflight. No Git, child, producer, fixture,
# module execution, source repair, cleanup or network call is made by this observer.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";PHASE="original-audit-producer-fixtures-01"
PHASEDIR=EVID/PHASE;LOGS=PHASEDIR/"commands";RAW=PHASEDIR/"result.json"
OUT=PHASEDIR/"independent-return-01.json"
INDEX_LIMIT=8388608;RECEIPT_LIMIT=8388608;OUTPUT_LIMIT=16777216
COMPILER_RECEIPT_GIT="8ec4f8f2ba9cdf9e9cca4fbff9f2b945c84350da"
COMPILER_SUPPLEMENT_GIT="341abd2377ba24db04c6417a3677441cc7083595"
COMPILER_SUPPLEMENT_BYTES=8713
COMPILER_SUPPLEMENT_SHA256="0c8b1155134a483a2828ae0d1936071086c43a589b6e4eecd2a5cf5645befcbe"
BINDINGS_GIT="268ac117b731a46861ba33b9eec96409440ec1d4"
BINDINGS_TEXT=r'''{
  "schema": "hanlin-original-audit-independent-postflight-bindings.v1",
  "status": "SOURCE_BOUND_TO_ACTUAL_ORIGINAL_AUDIT_RESULT_POSTFLIGHT_NOT_RUN",
  "repository": "davidpovarsky/hanlin-ai",
  "rootPath": "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01",
  "phase": "original-audit-producer-fixtures-01",
  "sourceCommit": "be0944851401f384e55a40c723e222f8d82dd298",
  "sourceTree": "8a053bd9007e3c18772fcf39a42633f0e0d8b1e1",
  "originalController": {
    "git": "7287087a2e2af30e4fee78cf109f3468ab646b58",
    "bytes": 84991,
    "sha256": "9d1bfeb4f8e150fbc09e7c35575db1d85ceaf13873738ffed81d974cc71f2e86"
  },
  "originalControllerSource": {
    "git": "9628a2687bb831e87982fad0636df03c7c6c6a61",
    "bytes": 39998,
    "sha256": "72dd3581458b2f246fe0ef03ca9da4fb3bd308dbd6b91e6cd7fd286b725e8332"
  },
  "originalControllerPeer": {
    "git": "51a10d30c9530c80b51232462afe0456ebece6ad",
    "bytes": 44469,
    "sha256": "1065e33494f16690e71da9a002bf49a267b7b2e77a60450241d73119b6897551"
  },
  "originalAuditInputs": {
    "git": "363dc912bb98e35d4dc2a4ae3bf308fdb593f298",
    "bytes": 14908,
    "sha256": "7362186cf75dd545fc643d6c171465d56b8ac9b064d4b207e295b92c121063fe"
  },
  "activationBindings": {
    "git": "07431e9fd475e4297a160941e6f555f298adaa0d",
    "bytes": 9255,
    "sha256": "20d84536f95883e5eec76a52466a32d0358b0b972f23d98e2157e37516342209"
  },
  "originalAcquisitionInputs": {
    "git": "0bcebf2004532fc84261d52440bf772b753a2d9e",
    "bytes": 736957,
    "sha256": "0858b13992cf66da6d31c56570a1cb1273dc184a7ca241178c744e7fe9df1ccc"
  },
  "failedAcquisition": {
    "git": "7bd9ab86ca03cba5388217a1c50807240c6be925",
    "bytes": 4332084,
    "sha256": "93a091f2dba9a8207c9253fcaf4c7d469376d0d60f99eed02c99491dec39aad4"
  },
  "qualification": {
    "git": "130da12d02f96705207a490b13caf001994bca59",
    "bytes": 2840177,
    "sha256": "e60cf16adf8c653a2cbae68b0756b290a4e0729a0a893f447289a2671a592b0a"
  },
  "observerParent": {
    "git": "32d828b564c177323231fbd480a58e4741b4c2f0",
    "bytes": 42526,
    "sha256": "3b54213073ab40a469e04e67a35b1a033ac6b0e937174fe0a279dc7e26c83b86"
  },
  "actual": {
    "root": {
      "dev": 2049,
      "gid": 1003,
      "inode": 5333146,
      "mode": "0o2700",
      "uid": 999
    },
    "evidence": {
      "dev": 2049,
      "gid": 1003,
      "inode": 5333160,
      "mode": "0o2700",
      "uid": 999
    },
    "phaseDirectory": {
      "dev": 2049,
      "gid": 1003,
      "inode": 5244612,
      "mode": "0o2700",
      "uid": 999
    },
    "logDirectory": {
      "dev": 2049,
      "gid": 1003,
      "inode": 5244613,
      "mode": "0o2700",
      "uid": 999
    },
    "result": {
      "dev": 2049,
      "inode": 5302838,
      "uid": 999,
      "gid": 1003,
      "mode": "0o600",
      "mtime_ns": "1797174363629184151",
      "ctime_ns": "1797174363629184151",
      "allocatedBytes": 4612096,
      "bytes": 4611384,
      "git": "73c615e65ab77dae17224a5df69cd2dca31a5673",
      "sha256": "fe8628d2ae28f8a52d72dd482f500a4a14ecc384abdd0692e928205b541474dc"
    },
    "provider": {
      "job": "job_37b0b1930347",
      "terminal": true,
      "status": "succeeded",
      "started": "2026-12-13T15:03:41.567528+00:00",
      "finished": "2026-12-13T15:06:03.756818+00:00",
      "durationSeconds": 142.19,
      "exitCode": 0,
      "error": null,
      "outputTruncated": false,
      "timeoutSeconds": 660,
      "commandPath": null,
      "requestedFilename": "shortcuts-original-audit-728708-3be487f3.py",
      "evidence": {
        "git": "fb050dd72c4cbb9ee2125f8ecdeeed15148f3d7c",
        "bytes": 26159,
        "sha256": "b4f7ca20f0f5a6fd9e875e3161020eefb1c0f2cb30af2666b063bab16f86a1da"
      },
      "requestAttribution": {
        "git": "a0c98812974c2a3564e98caee3c9503e183e2050",
        "bytes": 4448,
        "sha256": "f40d4692160756adc3e10b9ce463a982ed968cd25e58534a4e692e3053d01821"
      },
      "physicalPublication": {
        "git": "7a80371625bc0fd0e541661ac4dbbb1ce9a5083d",
        "bytes": 12928,
        "sha256": "cf1f06d7bd24ca96aa25e0492cd997c979478ad26da8f828cded308aa0742c3f"
      },
      "ephemeralSourceIndependentlyHashed": false
    },
    "controller": {
      "pgid": 798539,
      "pid": 798539,
      "ppid": 512,
      "pythonOptimize": 0,
      "pythonVersion": "3.12.3 (main, Nov 25 2026, 18:13:16) [GCC 13.3.0]",
      "rssBytes": 22138880,
      "sid": 798539,
      "startTicks": 6356719,
      "state": "R",
      "subreaper": true
    },
    "ownedProcessIdentities": [
      {
        "pid": 798539,
        "startTicks": 6356719,
        "pgid": 798539,
        "sid": 798539
      },
      {
        "pid": 798594,
        "startTicks": 6358231,
        "pgid": 798594,
        "sid": 798594
      },
      {
        "pid": 798595,
        "startTicks": 6358381,
        "pgid": 798595,
        "sid": 798595
      },
      {
        "pid": 798598,
        "startTicks": 6358523,
        "pgid": 798598,
        "sid": 798598
      },
      {
        "pid": 798599,
        "startTicks": 6358718,
        "pgid": 798599,
        "sid": 798599
      },
      {
        "pid": 798600,
        "startTicks": 6358861,
        "pgid": 798600,
        "sid": 798600
      },
      {
        "pid": 798602,
        "startTicks": 6359009,
        "pgid": 798602,
        "sid": 798602
      },
      {
        "pid": 798607,
        "startTicks": 6359220,
        "pgid": 798607,
        "sid": 798607
      },
      {
        "pid": 798608,
        "startTicks": 6359373,
        "pgid": 798608,
        "sid": 798608
      },
      {
        "pid": 798639,
        "startTicks": 6360217,
        "pgid": 798639,
        "sid": 798639
      },
      {
        "pid": 798651,
        "startTicks": 6360309,
        "pgid": 798639,
        "sid": 798639
      },
      {
        "pid": 798757,
        "startTicks": 6361257,
        "pgid": 798757,
        "sid": 798757
      },
      {
        "pid": 799326,
        "startTicks": 6362262,
        "pgid": 799326,
        "sid": 799326
      },
      {
        "pid": 799327,
        "startTicks": 6362277,
        "pgid": 799326,
        "sid": 799326
      },
      {
        "pid": 799610,
        "startTicks": 6363577,
        "pgid": 799326,
        "sid": 799326
      },
      {
        "pid": 799634,
        "startTicks": 6364292,
        "pgid": 799634,
        "sid": 799634
      },
      {
        "pid": 799635,
        "startTicks": 6364302,
        "pgid": 799634,
        "sid": 799634
      },
      {
        "pid": 799846,
        "startTicks": 6366294,
        "pgid": 799846,
        "sid": 799846
      },
      {
        "pid": 799852,
        "startTicks": 6366306,
        "pgid": 799846,
        "sid": 799846
      },
      {
        "pid": 799853,
        "startTicks": 6366308,
        "pgid": 799846,
        "sid": 799846
      },
      {
        "pid": 799855,
        "startTicks": 6366309,
        "pgid": 799846,
        "sid": 799846
      },
      {
        "pid": 799895,
        "startTicks": 6367093,
        "pgid": 799895,
        "sid": 799895
      },
      {
        "pid": 800064,
        "startTicks": 6368239,
        "pgid": 799895,
        "sid": 799895
      },
      {
        "pid": 800066,
        "startTicks": 6368259,
        "pgid": 799895,
        "sid": 799895
      },
      {
        "pid": 800069,
        "startTicks": 6368283,
        "pgid": 799895,
        "sid": 799895
      },
      {
        "pid": 800073,
        "startTicks": 6368319,
        "pgid": 799895,
        "sid": 799895
      },
      {
        "pid": 800075,
        "startTicks": 6368344,
        "pgid": 799895,
        "sid": 799895
      },
      {
        "pid": 800082,
        "startTicks": 6369126,
        "pgid": 800082,
        "sid": 800082
      },
      {
        "pid": 800096,
        "startTicks": 6369258,
        "pgid": 800096,
        "sid": 800096
      },
      {
        "pid": 800099,
        "startTicks": 6369393,
        "pgid": 800099,
        "sid": 800099
      },
      {
        "pid": 800103,
        "startTicks": 6369570,
        "pgid": 800103,
        "sid": 800103
      }
    ],
    "phaseLock": {
      "dev": 2049,
      "gid": 1003,
      "inode": 5244614,
      "mode": "0o600",
      "uid": 999
    },
    "acquisitionLock": {
      "dev": 2049,
      "inode": 5333437,
      "uid": 999,
      "gid": 1003,
      "mode": "0o600"
    },
    "resultOutcome": {
      "status": "ORIGINAL_FOUR_PRODUCERS_AND_TWO_FIXTURE_COMMANDS_COMPLETE_CUSTODY_LOG_REVIEW_PENDING",
      "errors": [],
      "testOutcome": "COMPLETE_ORIGINAL_RAW_LOGS_REQUIRE_INDEPENDENT_17_NODE_3_PYTHON_REVIEW",
      "originalSixCommandCount": 6
    },
    "sourceAttribution": {
      "controller": {
        "git": "7287087a2e2af30e4fee78cf109f3468ab646b58",
        "bytes": 84991,
        "sha256": "9d1bfeb4f8e150fbc09e7c35575db1d85ceaf13873738ffed81d974cc71f2e86"
      },
      "dispatchEvidence": {
        "git": "a0c98812974c2a3564e98caee3c9503e183e2050",
        "bytes": 4448,
        "sha256": "f40d4692160756adc3e10b9ce463a982ed968cd25e58534a4e692e3053d01821"
      },
      "providerEvidence": {
        "git": "fb050dd72c4cbb9ee2125f8ecdeeed15148f3d7c",
        "bytes": 26159,
        "sha256": "b4f7ca20f0f5a6fd9e875e3161020eefb1c0f2cb30af2666b063bab16f86a1da"
      },
      "rootAgent": "agent-d14b8a6f85cc47e1a22c53d1d47477a3",
      "conversation": "conv-3be487f363704f81bcec61339386b15f",
      "requestedFilename": "shortcuts-original-audit-728708-3be487f3.py",
      "originalCommandPath": null,
      "ephemeralSourceDigestAttested": false,
      "basis": "Root's immutable exact original request/body attribution plus actual terminal provider; no kernel/server-side source attestation is inferred."
    }
  },
  "futureBindingContract": {
    "result": "Exact raw result.json identity plus complete physical tuple; lossless ns decimal strings.",
    "provider": "Actual terminal provider metadata and immutable evidence identity; commandPath or requestedFilename must be actual, never guessed.",
    "controller": "Complete actual controller record from result.json, including real PID/startTicks/PGID/SID.",
    "ownedProcessIdentities": "Exact sorted union of actual controller, recorded descendants and direct command birth identities; no generated IDs.",
    "phaseLock": "Actual original phase run.lock directory-independent identity, not a new lock.",
    "acquisitionLock": "Actual existing materialization.lock identity, no creating it.",
    "resultOutcome": "Exact original status/errors/testOutcome/originalSixCommandCount, preserving every actual failure.",
    "sourceAttribution": "Root-attributed dispatched source identity and evidence; separately state whether an ephemeral file was independently hashed.",
    "finalActivation": "Any binding successor requires whole inverse/readback and Root review; this inert source authorizes no execution."
  },
  "proposedObservation": {
    "sampledOwnRAMBytes": 268435456,
    "ownedEvidenceNEWBytes": 16777216,
    "checkedWholeSeconds": 100,
    "providerSeconds": 120,
    "receiptCapBytes": 8388608,
    "resourceEntryAvailableRAMFloorBytes": 268435456,
    "remainingDiskMarginBytes": 1073741824,
    "rootAggregateBoundFromOriginalObserverBytes": 536870912,
    "sourceFileCapBytes": 16777216,
    "ordinaryStreamCapBytes": 4194304,
    "indexStreamCapBytes": 8388608,
    "forecastOnlyUntilFreshRootAdmission": true,
    "sampledNotHardKernelQuota": true
  },
  "outcomeRules": [
    "A qualified source/output/control/log/process custody result does not rewrite the original controller outcome.",
    "Every recorded original command must be the exact prefix of the 18-command original sequence, including the six product/fixture argv.",
    "Actual Node and Python logs supply observed names and summaries. Expected declarations alone never establish PASS.",
    "Recognized successful Node TAP or spec summaries require all17 exact names and zero failure/cancel/skip/todo; unknown format remains UNQUALIFIED_REPORTER.",
    "The original three Python methods require complete actual unittest result lines and Ran3/OK with no skips; thirteen source-declared negative subtests are not invented as independently printed results.",
    "No Git/producer/test/compiler module is invoked; the observer uses only physical reads, /proc samples, noncreating lock availability checks and one exclusive receipt.",
    "An observer failure is retained as an incomplete postflight, with available original outcome preserved; no automatic correction or retry."
  ]
}
'''
P=json.loads(BINDINGS_TEXT)
if sys.flags.optimize!=0:raise SystemExit("NORMAL_NONOPTIMIZED_PYTHON_REQUIRED")
if any(value is None for value in P["actual"].values()):
 raise SystemExit("INERT_POSTFLIGHT_REQUIRES_COMPLETE_ACTUAL_RESULT_PROVIDER_PHYSICAL_AND_BIRTH_BINDINGS")
A=P["actual"]
if not isinstance(A["ownedProcessIdentities"],list) or not A["ownedProcessIdentities"]:
 raise SystemExit("EXACT_ACTUAL_BIRTH_GROUP_SESSION_BINDINGS_REQUIRED")
if not isinstance(A["provider"],dict) or not (A["provider"].get("commandPath") or A["provider"].get("requestedFilename")):
 raise SystemExit("ACTUAL_PROVIDER_PATH_OR_AUTHENTIC_REQUESTED_FILENAME_REQUIRED")

def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()

def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}

def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()

def read_owned_payload(path,maximum_bytes,expected=None,physical=None):
 s=path.lstat()
 assert stat.S_ISREG(s.st_mode) and not path.is_symlink() and s.st_uid==999 and s.st_nlink==1 and s.st_size<=maximum_bytes
 def same(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks,x.st_nlink)
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW)
 with os.fdopen(fd,"rb") as f:
  assert same(os.fstat(f.fileno()))==same(s),"retained payload changed before open"
  body=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())
 assert len(body)==s.st_size and len(body)<=maximum_bytes and same(after_fd)==same(s) and same(path.lstat())==same(s),"retained payload changed during read"
 actual={"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(body)}
 if expected is not None:assert {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")},"retained payload whole-body mismatch"
 if physical is not None:assert actual==physical,"retained payload physical identity changed"
 return body,actual

def directory_identity(path):
 s=path.lstat();assert stat.S_ISDIR(s.st_mode) and not path.is_symlink() and path.resolve()==path and s.st_uid==999
 return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode))}

def allocated(root):
 total=0;seen=set()
 for parent,dirs,files in os.walk(root,followlinks=False):
  for name in [".",*dirs,*files]:
   p=pathlib.Path(parent) if name=="." else pathlib.Path(parent)/name
   try:s=p.lstat()
   except FileNotFoundError:continue
   key=(s.st_dev,s.st_ino)
   if key not in seen:total+=s.st_blocks*512;seen.add(key)
 return total

def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}

def create(p,b):
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(b);f.flush();os.fsync(f.fileno())

def bounded_identity(p,maximum_bytes):
 try:
  s=p.lstat()
  if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>maximum_bytes:
   return {"capture":"NONREGULAR_SYMLINK_OR_OVERSIZED_RETAINED","bytes":s.st_size,"mode":oct(stat.S_IMODE(s.st_mode)),"uid":s.st_uid,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns)}
  def stable_tuple(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks)
  fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
  with os.fdopen(fd,"rb") as f:
   opened=os.fstat(f.fileno())
   if stable_tuple(opened)!=stable_tuple(s):return {"capture":"CHANGED_BEFORE_OPEN_RETAINED"}
   b=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())
  after_path=p.lstat()
  if len(b)>maximum_bytes or len(b)!=s.st_size or stable_tuple(s)!=stable_tuple(after_fd) or stable_tuple(s)!=stable_tuple(after_path):
   return {"capture":"CHANGED_DURING_BOUNDED_READ_OR_OVERSIZED_RETAINED","beforeBytes":s.st_size,"afterBytes":after_path.st_size,"capturedBytes":len(b)}
  return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(b)}
 except (OSError,AssertionError) as exc:return {"capture":"UNAVAILABLE","error":type(exc).__name__+": "+str(exc)}

def owned_directory(path):
 assert path.is_dir() and not path.is_symlink() and path.resolve()==path and path.lstat().st_uid==999

def safe_relative(value,pattern=False):
 p=pathlib.PurePosixPath(value)
 assert value and not p.is_absolute() and p.as_posix()==value and all(x not in ("",".","..",".git") for x in p.parts)
 assert "\x00" not in value
 if pattern:
  assert not any(ord(c)<32 or ord(c)==127 for c in value)
  assert not any(c in value for c in "\\*?[]") and not value.endswith(" "),"unreviewed sparse-pattern metacharacter"
 return value

def parse_tree(raw):
 assert raw and raw.endswith(b"\0"),"full tree requires natural complete NUL stream"
 result={}
 for line in raw[:-1].split(b"\0"):
  header,path=line.split(b"\t",1);mode,kind,oid=header.split(b" ")
  name=path.decode("utf-8");safe_relative(name)
  m=mode.decode("ascii");k=kind.decode("ascii");g=oid.decode("ascii")
  assert m in ("100644","100755","120000","160000") and k==("commit" if m=="160000" else "blob") and re.fullmatch("[0-9a-f]{40}",g)
  assert name not in result;result[name]={"mode":m,"git":g}
 return result

def parse_index(raw):
 assert raw and raw.endswith(b"\0"),"full index requires natural complete NUL stream"
 result={}
 for line in raw[:-1].split(b"\0"):
  header,path=line.split(b"\t",1);mode,oid,stage=header.split(b" ")
  name=path.decode("utf-8");safe_relative(name)
  m=mode.decode("ascii");g=oid.decode("ascii")
  assert stage==b"0" and m in ("100644","100755","120000","160000") and not name.endswith("/") and re.fullmatch("[0-9a-f]{40}",g)
  assert name not in result;result[name]={"mode":m,"git":g}
 return result

def source_inventory():
 rows=[]
 for parent,dirs,files in os.walk(SRC,followlinks=False):
  if pathlib.Path(parent)==SRC:
   assert ".git" in dirs and ".git" not in files
   dirs.remove(".git")
  for name in sorted(dirs+files):
   assert len(rows)<10000,"bounded selected-source inventory exceeded"
   p=pathlib.Path(parent)/name;s=p.lstat()
   assert not stat.S_ISLNK(s.st_mode) and s.st_uid==999
   kind="directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other"
   assert kind!="other" and (kind!="file" or s.st_nlink==1)
   rows.append({"path":p.relative_to(SRC).as_posix(),"kind":kind,"uid":s.st_uid,"mode":oct(stat.S_IMODE(s.st_mode))})
 return sorted(rows,key=lambda x:x["path"])

def own_git_directory():
 owned_directory(SRC);owned_directory(SRC/".git")
 assert (SRC/".git").resolve()==SRC/".git","external Git directory forbidden"
 for rel in ("objects/info/alternates","objects/info/http-alternates","info/attributes","refs/replace","index.lock"):
  assert not os.path.lexists(SRC/".git"/rel),"unexpected fresh Git alternate, attribute, replace or index-lock path: "+rel
 assert not os.path.lexists(SRC/".git"/"commondir"),"shared Git common directory forbidden"

def git_metadata_observation():
 own_git_directory();result={}
 for rel in ("HEAD","index","config","config.worktree","info/sparse-checkout","shallow"):
  file=SRC/".git"/rel
  if os.path.lexists(file):
   identity=bounded_identity(file,INDEX_LIMIT);assert "capture" not in identity and identity["uid"]==999
   result[rel]=identity
 assert "HEAD" in result and "index" in result and "config" in result and "info/sparse-checkout" in result and "shallow" in result
 assert (SRC/".git"/"HEAD").read_bytes()==(inputs["sourceCommit"]+"\n").encode(),"HEAD is not the actual detached bound commit"
 assert (SRC/".git"/"shallow").read_bytes()==(inputs["sourceCommit"]+"\n").encode(),"unexpected shallow boundary"
 return result

def compiler_observation():
 base=pathlib.Path(compiler["root"]);assert base.resolve()==base and base.is_dir() and not base.is_symlink()
 def row(p,rel):
  s=p.lstat()
  return [rel,oct(stat.S_IMODE(s.st_mode)),s.st_uid,s.st_gid,s.st_dev,s.st_ino,s.st_nlink,s.st_size,s.st_blocks,s.st_mtime_ns,s.st_ctime_ns]
 files=[];directories=[];links=[]
 expected_members=compiler_original_members|compiler_supplement_members
 found=set()
 for parent,dirs,names in os.walk(base,followlinks=False):
  for name in dirs+names:
   rel=(pathlib.Path(parent)/name).relative_to(base).as_posix();found.add(rel)
   assert len(found)<=512,"compiler membership exceeds bounded observation"
 assert found==expected_members,"original compiler namespace membership changed"
 for expected in compiler["directories"]:
  p=base/expected[0];assert p.is_dir() and not p.is_symlink()
  actual=row(p,expected[0]);assert actual==expected,"original compiler directory tuple changed: "+expected[0]
  directories.append(actual)
 for expected in compiler["symlinks"]:
  p=base/expected["path"];assert p.is_symlink()
  actual={"path":expected["path"],"target":os.readlink(p),"tuple":row(p,expected["path"])}
  assert actual==expected,"original compiler link changed: "+expected["path"];links.append(actual)
 for expected in compiler["fileRows"]:
  p=base/expected[0];first=row(p,expected[0]);assert first==expected[:11],"original compiler file tuple changed: "+expected[0]
  value=bounded_identity(p,expected[7]);assert "capture" not in value,"original compiler stable read refused: "+expected[0]
  actual=first+[value["git"],value["sha256"]]
  assert row(p,expected[0])==first and actual==expected,"original compiler file bytes/tuple changed: "+expected[0]
  files.append(actual)
 supplementary_files=[];supplementary_directories=[]
 for expected in compiler_supplement["directories"]:
  p=base/expected[0];assert p.is_dir() and not p.is_symlink()
  actual=row(p,expected[0]);assert actual==expected,"supplementary compiler directory tuple changed: "+expected[0]
  supplementary_directories.append(actual)
 for expected in compiler_supplement["fileRows"]:
  p=base/expected[0];first=row(p,expected[0]);assert first==expected[:11],"supplementary compiler file tuple changed: "+expected[0]
  value=bounded_identity(p,expected[7]);assert "capture" not in value,"supplementary compiler stable read refused: "+expected[0]
  actual=first+[value["git"],value["sha256"]]
  assert row(p,expected[0])==first and actual==expected,"supplementary compiler file bytes/tuple changed: "+expected[0]
  supplementary_files.append(actual)
 final_found=set()
 for parent,dirs,names in os.walk(base,followlinks=False):
  for name in dirs+names:
   rel=(pathlib.Path(parent)/name).relative_to(base).as_posix();final_found.add(rel)
   assert len(final_found)<=512,"compiler membership exceeds bounded observation"
 assert final_found==expected_members,"qualified compiler namespace membership changed during observation"
 assert bounded_identity(supplement_path,COMPILER_SUPPLEMENT_BYTES)==supplement_identity,"pinned compiler supplement changed"
 return {"fileRows":files,"directories":directories,"symlinks":links,"namespaceSupplement":{"authority":digest(supplement_raw),"physicalAuthority":supplement_identity,"fileRows":supplementary_files,"directories":supplementary_directories,"symlinks":[],"wholeMembers":len(expected_members),"wholeMembershipBeforeAfterExact":True},"atimeExcluded":True,"moduleExecutedByObserver":False}

def tool_observation():
 rows=[]
 for x in tools["executables"]:
  p=pathlib.Path(x["path"]);rp=p.resolve()
  assert str(rp)==x["resolved"]
  s=rp.stat();assert stat.S_ISREG(s.st_mode) and s.st_size==x["bytes"]
  sha=filehash(rp);e=rp.stat()
  a=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
  b=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
  assert a==b and str(p.resolve())==str(rp) and sha==x["sha256"]
  rows.append({"path":x["path"],"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha})
 return rows

def generated_output_join(with_reachability):
 raw,identity=read_owned_payload(SRC/"docs/miniapp-sdk/source-inventory.json",OUTPUT_LIMIT,physical=latest["docs/miniapp-sdk/source-inventory.json"])
 inventory=json.loads(raw)
 assert inventory["sourceCommit"]==inputs["sourceCommit"] and inventory["uncommittedSourcePaths"]==[]
 expected_sources=[{"path":x["path"],"sha256":x["sha256"]} for x in selected if "source-inventory-105" in x["roles"]]
 assert len(expected_sources)==105 and inventory["sources"]==expected_sources,"original inventory did not read the exact current105 sources"
 assert inventory["auditParser"]["package"]=="@typescript/typescript6" and inventory["auditParser"]["version"]=="6.0.2" and inventory["auditParser"]["reportedCompilerVersion"]=="6.0.3" and inventory["auditParser"]["sha256"]==audit["compiler"]["entrySHA256"]
 value={"inventory":digest(raw),"sourceCommit":inventory["sourceCommit"],"all105CurrentSourceHashes":True,"uncommittedSourcePaths":[],"auditParser":inventory["auditParser"],"nativeAcceptance":"NOT_RUN"}
 if with_reachability:
  raw,identity=read_owned_payload(SRC/"docs/miniapp-sdk/extension-reachability.json",OUTPUT_LIMIT,physical=latest["docs/miniapp-sdk/extension-reachability.json"])
  reachability=json.loads(raw)
  assert reachability["sourceCommit"]==inputs["sourceCommit"] and reachability["uncommittedSourcePaths"]==[] and reachability["sdkSources"]==inventory["sources"]
  assert len(reachability["matrix"])==100 and len({(x["surface"],x["engine"],x["runtime"]) for x in reachability["matrix"]})==100
  assert all(x["realSurfaceE2E"] is False and x["onDeviceProof"] is None for x in reachability["matrix"])
  for x in reachability["sourceRefs"].values():
   assert x["file"] in latest and x["sha256"]==latest[x["file"]]["sha256"],"generated source-ref bytes differ from exact selected source"
  value.update({"reachability":digest(raw),"matrixCells":100,"sourceRefCount":len(reachability["sourceRefs"]),"allCurrentSourceRefs":True,"physicalAndE2EAcceptance":"NOT_RUN"})
 return value

def observer_bookend(label):
 current=allocated(ROOT)
 text=pathlib.Path("/proc/self/stat").read_text();parts=text[text.rfind(")")+2:].split()
 rss=int(parts[21])*os.sysconf("SC_PAGE_SIZE")
 peak=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
 available=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
 free=shutil.disk_usage(ROOT).free
 elapsed=time.monotonic()-observer_start
 value={"UTC":now(),"label":label,"ownRSSBytes":rss,"ownMaximumRSSBytes":peak,"memoryAvailableBytes":available,"diskFreeBytes":free,"rootAllocatedBytes":current,"observerIncrementalAllocatedBytes":current-observer_start_alloc,"elapsedSeconds":elapsed}
 r["resourceBookends"].append(value)
 limits=P["proposedObservation"]
 assert peak<=limits["sampledOwnRAMBytes"],"observer own sampled RAM exceeded"
 assert elapsed<=limits["checkedWholeSeconds"],"observer checked whole budget exceeded"
 assert current-observer_start_alloc+RECEIPT_LIMIT<=limits["ownedEvidenceNEWBytes"],"observer evidence plus receipt reserve exceeded"
 assert current+RECEIPT_LIMIT<=limits["rootAggregateBoundFromOriginalObserverBytes"],"retained root plus observer receipt exceeds existing aggregate bound"
 assert free>=RECEIPT_LIMIT+limits["remainingDiskMarginBytes"],"observer remaining disk margin refused"
 return value

def review_fixture_logs(logs,commands,audit):
 by_name={x["label"]:x for x in commands}
 answer={"expectedSourceOracle":audit["fixtureOracle"],"countsDerivedFromActualLogsOnly":True,"originalReportersUnchanged":True}
 for label,kind in (("node-fixtures","node"),("python-fixtures","python")):
  if label not in by_name:
   answer[kind]={"outcome":"NOT_RUN","actualNames":[],"actualSummary":None};continue
  command=by_name[label]
  value={"outcome":"UNQUALIFIED_REPORTER","returncode":command.get("returncode"),"controllerCommandStatus":command.get("status"),"actualNames":[],"actualSummary":None,"normalization":"Only ANSI SGR color sequences are removed for parsing; complete raw bytes remain independently hashed.","logs":{stream:digest(logs[(label,stream)]) for stream in ("stdout","stderr")}}
  answer[kind]=value
  try:
   decoded={stream:re.sub(r"\x1b\[[0-9;]*m","",logs[(label,stream)].decode("utf-8")) for stream in ("stdout","stderr")}
   if kind=="node":
    expected=[name for row in audit["fixtureOracle"]["node"] for name in row["names"]]
    assert len(expected)==17 and len(set(expected))==17
    text=decoded["stdout"]+"\n"+decoded["stderr"];lines=text.splitlines()
    summaries={}
    for line in lines:
     match=re.fullmatch(r"(?:#|ℹ)\s+(tests|suites|pass|fail|cancelled|skipped|todo)\s+([0-9]+)",line)
     if match:
      assert match[1] not in summaries,"duplicate Node summary field";summaries[match[1]]=int(match[2])
    tap=[];spec=[]
    for line in lines:
     match=re.fullmatch(r"(ok|not ok) ([1-9][0-9]*) - (.*?)(?:\s+# (SKIP|TODO)\b.*)?",line)
     if match:tap.append({"number":int(match[2]),"name":match[3],"result":match[1],"directive":match[4]})
     match=re.fullmatch(r"([✔✖]) (.+) \(([0-9.eE+-]+)(ms|s|μs|us|ns)\)",line)
     if match:spec.append({"name":match[2],"result":match[1],"duration":match[3]+match[4]})
    assert not (tap and spec),"mixed Node reporter rows"
    if tap:
     rows=tap;reporter="TAP"
     plans=[int(x[1]) for line in lines if (x:=re.fullmatch(r"1\.\.([0-9]+)",line))]
     assert plans==[summaries.get("tests")],"missing or ambiguous TAP final plan"
     assert [x["number"] for x in rows]==list(range(1,len(rows)+1)),"TAP test numbering not complete"
     row_success=all(x["result"]=="ok" and x["directive"] is None for x in rows)
    else:
     assert spec,"unrecognized original Node reporter"
     rows=spec;reporter="spec";row_success=all(x["result"]=="✔" for x in rows)
    names=[x["name"] for x in rows]
    value.update({"reporter":reporter,"actualRows":rows,"actualNames":names,"actualSummary":summaries,"expectedNames":expected,"sameOriginalOrder":names==expected})
    summary_complete=set(summaries)=={"tests","suites","pass","fail","cancelled","skipped","todo"}
    exact_names=len(names)==len(set(names))==17 and sorted(names)==sorted(expected)
    zero_bad=summary_complete and summaries=={"tests":17,"suites":0,"pass":17,"fail":0,"cancelled":0,"skipped":0,"todo":0}
    value["exactNames"]=exact_names;value["completeSummary"]=summary_complete
    value["outcome"]="PASS_ACTUAL_ORIGINAL17" if command.get("returncode")==0 and command.get("status")=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT" and exact_names and zero_bad and row_success else "ACTUAL_ORIGINAL_LOGS_NOT_ALL_PASS"
   else:
    text=decoded["stderr"]+"\n"+decoded["stdout"];lines=text.splitlines()
    rows=[]
    for line in lines:
     match=re.fullmatch(r"(test_[A-Za-z0-9_]+) \(([^)]+)\) \.\.\. (ok|FAIL|ERROR|skipped(?:.*)|expected failure|unexpected success)",line)
     if match:rows.append({"name":match[1],"qualifiedName":match[2],"result":match[3]})
    summaries=[{"tests":int(x[1]),"seconds":x[2]} for line in lines if (x:=re.fullmatch(r"Ran ([0-9]+) tests? in ([0-9]+(?:\.[0-9]+)?)s",line))]
    terminals=[line for line in lines if re.fullmatch(r"(?:OK(?: \(.*\))?|FAILED \(.*\))",line)]
    expected=audit["fixtureOracle"]["python"]["methods"];klass=audit["fixtureOracle"]["python"]["class"]
    names=[x["name"] for x in rows]
    value.update({"reporter":"unittest-verbose","actualRows":rows,"actualNames":names,"actualSummary":summaries,"terminalLines":terminals,"expectedNames":expected,"negativeSubtests":{"sourceDeclared":13,"separatelyPrintedCount":None,"notInventedAsIndependentResults":True}})
    exact_names=names==expected and len(names)==len(set(names))==3 and all(x["qualifiedName"].split(".")[-2:]==[klass,x["name"]] or x["qualifiedName"].split(".")[-1:]==[klass] for x in rows)
    value["exactNames"]=exact_names
    value["outcome"]="PASS_ACTUAL_ORIGINAL3" if command.get("returncode")==0 and command.get("status")=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT" and exact_names and len(summaries)==1 and summaries[0]["tests"]==3 and terminals==["OK"] and all(x["result"]=="ok" for x in rows) else "ACTUAL_ORIGINAL_LOGS_NOT_ALL_PASS"
  except (AssertionError,UnicodeError,ValueError,KeyError) as exc:
   value["parseIssue"]=type(exc).__name__+": "+str(exc)
  if command.get("returncode") not in (None,0):value["outcome"]="ACTUAL_NONZERO_ORIGINAL_COMMAND"
 answer["allOriginalFixturesPass"]=answer["node"]["outcome"]=="PASS_ACTUAL_ORIGINAL17" and answer["python"]["outcome"]=="PASS_ACTUAL_ORIGINAL3"
 return answer

assert digest(BINDINGS_TEXT.encode())["git"]==BINDINGS_GIT
assert os.getuid()==os.geteuid()==999 and not os.path.lexists(OUT)
assert P["rootPath"]==str(ROOT) and P["phase"]==PHASE
assert directory_identity(ROOT)==A["root"] and directory_identity(EVID)==A["evidence"]
assert directory_identity(PHASEDIR)==A["phaseDirectory"] and directory_identity(LOGS)==A["logDirectory"]
directory_identity(SRC)
assert A["provider"].get("terminal") is True and A["provider"].get("outputTruncated") is False
assert type(A["provider"].get("exitCode")) is int
assert A["sourceAttribution"]["controller"]==P["originalController"]
assert A["result"]["bytes"]<=RECEIPT_LIMIT
observer_start=time.monotonic();observer_start_alloc=allocated(ROOT)
r={"schema":"hanlin-original-audit-independent-postflight.v1","status":"IN_PROGRESS","started":now(),"uid":os.getuid(),"bindingsGit":BINDINGS_GIT,"root":A["root"],"evidence":A["evidence"],"phaseDirectory":A["phaseDirectory"],"logDirectory":A["logDirectory"],"sourceCommit":P["sourceCommit"],"sourceTree":P["sourceTree"],"provider":A["provider"],"sourceAttribution":A["sourceAttribution"],"originalControllerExpected":P["originalController"],"actualResultExpected":A["result"],"resourceBookends":[],"errors":[],"sourceAfter":{},"controls":{},"streams":[],"metadataAllocationObservations":[],"streamAllocationObservations":[],"proposedObservation":P["proposedObservation"],"originalOutcomeRewritten":False,"sourceGitOrProductFilesWritten":False,"GitProducerFixtureOrModuleExecuted":False,"retainedFilesFreed":False,"observerOwnReturn":"REQUIRES_ROOT_PROVIDER_TERMINAL_AND_INDEPENDENT_RETURN"}
self_stat=pathlib.Path("/proc/self/stat").read_text();self_parts=self_stat[self_stat.rfind(")")+2:].split()
r["observer"]={"pid":os.getpid(),"startTicks":int(self_parts[19]),"pgid":int(self_parts[2]),"sid":int(self_parts[3]),"pythonVersion":sys.version,"pythonOptimize":sys.flags.optimize}
observer_good=False;m=None;controls={};logs={}
try:
 entry=observer_bookend("entry-before-reads")
 assert entry["memoryAvailableBytes"]>=P["proposedObservation"]["resourceEntryAvailableRAMFloorBytes"]
 raw,raw_identity=read_owned_payload(RAW,A["result"]["bytes"],physical=A["result"]);m=json.loads(raw)
 assert m["schema"]=="hanlin-original-audit-producer-fixtures-run.v1"
 assert m["root"]==str(ROOT) and m["sourceRoot"]==str(SRC) and m["phase"]==PHASE
 assert m["sourceCommit"]==P["sourceCommit"] and m["sourceTree"]==P["sourceTree"]
 assert m["rootIdentity"]==A["root"] and m["evidenceIdentity"]==A["evidence"]
 assert m["phaseDirectoryIdentity"]==A["phaseDirectory"] and m["logDirectoryIdentity"]==A["logDirectory"]
 assert m["controller"]==A["controller"] and m["uid"]==m["euid"]==999
 assert m["status"] in ("ORIGINAL_FOUR_PRODUCERS_AND_TWO_FIXTURE_COMMANDS_COMPLETE_CUSTODY_LOG_REVIEW_PENDING","FAILED_OR_INCOMPLETE_ORIGINAL_AUDIT_PHASE")
 outcome={k:m[k] for k in ("status","errors","testOutcome","originalSixCommandCount")}
 assert outcome==A["resultOutcome"],"actual result outcome binding differs"
 if m["status"].startswith("ORIGINAL_FOUR_"):assert A["provider"]["exitCode"]==0
 r["originalOutcomePreserved"]={"receipt":raw_identity,**outcome,"providerExitCode":A["provider"]["exitCode"],"notRewritten":True}
 assert m["inputGit"]==P["originalAuditInputs"]["git"] and m["activationGit"]==P["activationBindings"]["git"]
 assert m["acquisitionGit"]==P["failedAcquisition"]["git"] and m["qualificationGit"]==P["qualification"]["git"]
 assert m["qualificationAccepted"] is True and m["originalAcquisitionRemainsFailed"] is True
 assert m["controllerReturn"]=="REQUIRES_INDEPENDENT_POSTFLIGHT"
 for key in ("sourceOverlaysWritten","networkAcquisitionInvoked","oldRootWrites","npmOrSwiftOrNativeInvoked","HOMEReassigned"):assert m[key] is False,key
 ar,ai=read_owned_payload(PHASEDIR/"EXECUTION-INPUTS.json",1048576,expected=P["originalAuditInputs"]);audit=json.loads(ar)
 br,bi=read_owned_payload(PHASEDIR/"ACTIVATION-QUALIFICATION.json",1048576,expected=P["activationBindings"]);activation=json.loads(br)
 ir,ii=read_owned_payload(EVID/"ACQUISITION-INPUTS.json",2097152,expected=P["originalAcquisitionInputs"]);inputs=json.loads(ir)
 assert audit["sourceCommit"]==inputs["sourceCommit"]==activation["sourceCommit"]==P["sourceCommit"]
 assert audit["sourceTree"]==inputs["sourceTree"]==activation["sourceTree"]==P["sourceTree"]
 assert m["sourceJoin"]==audit["sourceJoin"]==inputs["currentCompleteSourceJoin"]
 assert m["instructionJoin"]==audit["instructionJoin"]==inputs["currentInstructionJoin"]
 assert m["limits"]==audit["bounds"] and inputs["totals"]==audit["sourceTotals"]
 assert inputs["columns"]==["path","mode","git","bytes","sha256","roles"] and all(len(row)==6 for row in inputs["rows"])
 selected=[dict(zip(inputs["columns"],row)) for row in inputs["rows"]]
 assert len(selected)==3103 and sum(x["bytes"] for x in selected)==42234097 and len({x["git"] for x in selected})==3035
 assert [x["path"] for x in selected]==sorted(x["path"] for x in selected) and len({x["path"] for x in selected})==3103
 selected_by_path={x["path"]:x for x in selected}
 for row in selected:safe_relative(row["path"],pattern=True)
 allowed_changes={x["path"] for x in audit["outputPreimages"]}
 assert allowed_changes=={"docs/miniapp-sdk/source-inventory.json","docs/miniapp-sdk/MANIFEST_REFERENCE.md","docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"}
 assert all({k:selected_by_path[x["path"]][k] for k in ("mode","git","bytes","sha256")}=={k:x[k] for k in ("mode","git","bytes","sha256")} for x in audit["outputPreimages"])
 known_paths={"phaseInputs":PHASEDIR/"EXECUTION-INPUTS.json","activationBindings":PHASEDIR/"ACTIVATION-QUALIFICATION.json","acquisitionInputs":EVID/"ACQUISITION-INPUTS.json","acquisitionResult":EVID/"git-materialization.json","qualificationResult":EVID/"independent-git-materialization-return-02.json","acquisitionLock":EVID/"materialization.lock","compilerOriginal":pathlib.Path(audit["compiler"]["original"]["path"]),"compilerSupplement":pathlib.Path(audit["compiler"]["supplement"]["path"]),"acquisitionFullIndexStream":EVID/"git-commands"/"full-stage-zero-index.stdout"}
 for name in ("ACQUISITION-INPUTS.json","sparse-patterns.stdin","selected-paths.stdin"):known_paths["acquisitionControl:"+name]=EVID/name
 assert set(m["controlsAfter"])==set(known_paths),"complete phase control evidence unavailable"
 for name,path in known_paths.items():
  record=m["controlsAfter"][name];assert record["path"]==str(path)
  old=record["identity"];assert old["bytes"]<=INDEX_LIMIT
  body,value=read_owned_payload(path,old["bytes"],expected=old)
  if name=="acquisitionFullIndexStream":
   assert {k:v for k,v in value.items() if k!="allocatedBytes"}=={k:v for k,v in old.items() if k!="allocatedBytes"}
   r["streamAllocationObservations"].append({"path":str(path),"role":name,"recordedAllocatedBytes":old["allocatedBytes"],"freshAllocatedBytes":value["allocatedBytes"],"immutableIdentityPreserved":True})
  else:assert value==old,"ordinary control full identity changed: "+name
  controls[name]=body;r["controls"][name]={"path":str(path),"identity":value}
 assert controls["phaseInputs"]==ar and controls["activationBindings"]==br and controls["acquisitionInputs"]==controls["acquisitionControl:ACQUISITION-INPUTS.json"]==ir
 assert digest(controls["acquisitionResult"])==P["failedAcquisition"] and digest(controls["qualificationResult"])==P["qualification"]
 acq=json.loads(controls["acquisitionResult"]);qualified=json.loads(controls["qualificationResult"])
 assert acq["status"]=="FAILED_OR_INCOMPLETE_REAL_GIT_MATERIALIZATION" and acq["errors"]==["final custody: AssertionError: closed Git log physical identity changed"]
 assert "terminalBudgetWithReceiptReservePassed" not in acq
 assert qualified["status"]=="QUALIFIED_INDEPENDENT_EXACT3103_FULL_INDEX_ALL34_LOGS_AND_RETURN_ORIGINAL_ACQUISITION_REMAINS_FAILED"
 assert qualified["sourceCommit"]==P["sourceCommit"] and qualified["sourceTree"]==P["sourceTree"]
 assert qualified["sourceAfter"]==acq["filesAfter"]==m["sourceBefore"]
 assert qualified["root"]==A["root"] and qualified["evidence"]==A["evidence"]
 assert m["gitMetadataBefore"]==qualified["gitMetadataAfter"]==qualified["gitMetadataBefore"]
 r["priorFailuresPreserved"]={"acquisitionStatus":acq["status"],"acquisitionErrors":acq["errors"],"firstObserverFailure":qualified["priorObserverFailurePreserved"],"noRetroactiveAcquisitionSuccess":True}
 assert controls["acquisitionControl:sparse-patterns.stdin"]==("\n".join("/"+x["path"] for x in selected)+"\n").encode()
 assert controls["acquisitionControl:selected-paths.stdin"]==("\n".join(str(SRC/x["path"]) for x in selected)+"\n").encode()
 expected_members={x["path"]:"file" for x in selected}
 for row in selected:
  for parent in pathlib.PurePosixPath(row["path"]).parents:
   if parent.as_posix()!=".":expected_members[parent.as_posix()]="directory"
 assert len(expected_members)==3824
 r["sourceInventoryBefore"]=source_inventory()
 assert r["sourceInventoryBefore"]==m["sourceInventoryBefore"]==m["sourceInventoryAfter"]
 assert {x["path"]:x["kind"] for x in r["sourceInventoryBefore"]}==expected_members
 assert set(m["sourceBefore"])==set(m["sourceAfter"])==set(selected_by_path)
 for number,row in enumerate(selected):
  path=SRC/row["path"]
  for parent in [path.parent,*path.parent.parents]:
   if parent==ROOT:break
   directory_identity(parent)
  before=m["sourceBefore"][row["path"]];after=m["sourceAfter"][row["path"]]
  assert {k:before[k] for k in ("bytes","git","sha256")}=={k:row[k] for k in ("bytes","git","sha256")}
  if row["path"] not in allowed_changes:assert after==before
  else:assert all(after[k]==before[k] for k in ("dev","uid","gid","mode"))
  maximum=OUTPUT_LIMIT if row["path"] in allowed_changes else row["bytes"]
  _,value=read_owned_payload(path,maximum,expected=after,physical=after)
  assert ("100755" if stat.S_IMODE(path.lstat().st_mode)&0o111 else "100644")==row["mode"]
  r["sourceAfter"][row["path"]]=value
  if number%256==0:observer_bookend("source-"+str(number))
 assert len(r["sourceAfter"])==3103
 assert m["finalOutputs"]=={x:m["sourceAfter"][x] for x in sorted(allowed_changes)}
 r["actualOutputs"]={x:r["sourceAfter"][x] for x in sorted(allowed_changes)}
 r["sourceIdentityCounts"]={"all":3103,"immutable":3099,"originalOutputPaths":4,"beforeLogicalBytes":42234097,"afterLogicalBytes":sum(x["bytes"] for x in r["sourceAfter"].values())}
 r["gitMetadataBefore"]=git_metadata_observation()
 assert m["gitMetadataBefore"]==m["gitMetadataAfter"]
 assert set(r["gitMetadataBefore"])==set(m["gitMetadataAfter"])
 for rel,old in m["gitMetadataAfter"].items():
  fresh=r["gitMetadataBefore"][rel]
  assert {k:v for k,v in fresh.items() if k!="allocatedBytes"}=={k:v for k,v in old.items() if k!="allocatedBytes"}
  r["metadataAllocationObservations"].append({"path":rel,"recordedAllocatedBytes":old["allocatedBytes"],"freshAllocatedBytes":fresh["allocatedBytes"],"immutableIdentityPreserved":True})
 tools={"executables":[audit["tools"][name] for name in ("node","python","git")]}
 r["tools"]=tool_observation();assert r["tools"]==m["toolsBefore"]==m["toolsAfter"]
 compiler_raw=controls["compilerOriginal"];compiler=json.loads(compiler_raw)
 compiler_supplement=json.loads(controls["compilerSupplement"]);supplement_raw=controls["compilerSupplement"]
 supplement_path=known_paths["compilerSupplement"];supplement_identity=r["controls"]["compilerSupplement"]["identity"]
 assert digest(compiler_raw)=={k:audit["compiler"]["original"][k] for k in ("bytes","git","sha256")}
 assert digest(supplement_raw)=={k:audit["compiler"]["supplement"][k] for k in ("bytes","git","sha256")}
 assert compiler["status"]=="PASS" and compiler["root"]==audit["compiler"]["root"] and compiler["complete151TuplesMatchPredecessor"] and compiler["wholeSetStableAtReturn"]
 assert len(compiler["fileRows"])==151 and len(compiler["directories"])==20 and len(compiler["symlinks"])==3
 assert compiler_supplement["schema"]=="hanlin-ts-compiler-namespace-supplement.v1" and compiler_supplement["root"]==compiler["root"] and compiler_supplement["originalClosure"]==digest(compiler_raw)
 assert (compiler_supplement["historicalMembers"],compiler_supplement["supplementMembers"],compiler_supplement["wholeMembers"])==(173,26,199)
 assert len(compiler_supplement["fileRows"])==8 and len(compiler_supplement["directories"])==18 and compiler_supplement["symlinks"]==[]
 assert compiler_supplement["fileBytes"]==4525496 and sum(x[7] for x in compiler_supplement["fileRows"])==4525496
 original_root_tuple=next(x for x in compiler["directories"] if x[0]=="")
 assert compiler_supplement["rootTupleBefore"]==compiler_supplement["rootTupleAfter"]==original_root_tuple and compiler_supplement["rootTupleMatchesOriginalClosure"]
 compiler_original_members={x[0] for x in compiler["fileRows"]}|{x[0] for x in compiler["directories"] if x[0]}|{x["path"] for x in compiler["symlinks"]}
 supplement_paths=[x[0] for x in compiler_supplement["fileRows"]]+[x[0] for x in compiler_supplement["directories"]]
 assert all(isinstance(rel,str) and rel not in ("",".") and not pathlib.PurePosixPath(rel).is_absolute() and ".." not in pathlib.PurePosixPath(rel).parts and pathlib.PurePosixPath(rel).as_posix()==rel for rel in supplement_paths)
 compiler_supplement_members=set(supplement_paths)
 assert len(compiler_original_members)==173 and len(compiler_supplement_members)==len(supplement_paths)==26 and compiler_original_members.isdisjoint(compiler_supplement_members)
 r["compilerBefore"]=compiler_observation();assert r["compilerBefore"]==m["compilerBefore"]==m["compilerAfter"]
 observer_bookend("after-source-controls-tools-compiler")
 local_options=["-c","core.hooksPath=/dev/null","-c","core.autocrlf=false","-c","core.attributesFile=/dev/null","-c","gc.auto=0","-c","maintenance.auto=false"]
 expected_commands=[]
 for name in ("node","python","git"):expected_commands.append({"label":"tool-version-"+name,"argv":[audit["tools"][name]["path"],"--version"],"seconds":5,"role":"read-only-qualification","stdoutLimit":4194304})
 for label,expression in (("entry-head","HEAD"),("entry-tree","HEAD^{tree}")):expected_commands.append({"label":label,"argv":[audit["tools"]["git"]["path"],*local_options,"-C",str(SRC),"rev-parse",expression],"seconds":5,"role":"read-only-qualification","stdoutLimit":4194304})
 expected_commands.extend([
  {"label":"entry-full-index","argv":[audit["tools"]["git"]["path"],*local_options,"-C",str(SRC),"ls-files","--sparse","--stage","-z","--full-name","--abbrev=40"],"seconds":20,"role":"read-only-qualification","stdoutLimit":8388608},
  {"label":"entry-local-objects","argv":[audit["tools"]["git"]["path"],*local_options,"--no-pager","-C",str(SRC),"cat-file","--batch-all-objects","--batch-check=%(objectname)","--unordered"],"seconds":20,"role":"read-only-qualification","stdoutLimit":8388608},
  {"label":"entry-clean-status","argv":[audit["tools"]["git"]["path"],*local_options,"-C",str(SRC),"status","--porcelain","--untracked-files=all"],"seconds":20,"role":"read-only-qualification","stdoutLimit":4194304}])
 for item in audit["commands"]:expected_commands.append({"label":item["name"],"argv":item["argv"],"seconds":item["seconds"],"role":item["role"],"stdoutLimit":4194304})
 for label,expression in (("final-head","HEAD"),("final-tree","HEAD^{tree}")):expected_commands.append({"label":label,"argv":[audit["tools"]["git"]["path"],*local_options,"-C",str(SRC),"rev-parse",expression],"seconds":5,"role":"read-only-qualification","stdoutLimit":4194304})
 expected_commands.extend([
  {"label":"final-full-index","argv":[audit["tools"]["git"]["path"],*local_options,"-C",str(SRC),"ls-files","--sparse","--stage","-z","--full-name","--abbrev=40"],"seconds":20,"role":"read-only-qualification","stdoutLimit":8388608},
  {"label":"final-source-status","argv":[audit["tools"]["git"]["path"],*local_options,"-C",str(SRC),"status","--porcelain","--untracked-files=all"],"seconds":20,"role":"read-only-qualification","stdoutLimit":4194304}])
 assert len(expected_commands)==18 and len(audit["commands"])==6
 assert 0<=len(m["commands"])<=18 and [x["label"] for x in m["commands"]]==[x["label"] for x in expected_commands[:len(m["commands"])]]
 assert set(x.name for x in LOGS.iterdir())=={x["label"]+"."+kind for x in m["commands"] for kind in ("stdout","stderr")}
 r["actualCommands"]=[]
 for command,expected in zip(m["commands"],expected_commands):
  assert command["argv"]==expected["argv"] and command["role"]==expected["role"] and command["cwd"]==str(SRC)
  assert command["secondsLimit"]==expected["seconds"] and command["stdoutLimitBytes"]==expected["stdoutLimit"] and command["stderrLimitBytes"]==4194304
  assert command["networkAllowed"] is False and command["tracePacket"] is False
  r["actualCommands"].append({k:command.get(k) for k in ("label","argv","cwd","secondsLimit","role","returncode","status","elapsedSeconds","started","finished","directPID","directIdentity")})
  for kind,cap in (("stdout",expected["stdoutLimit"]),("stderr",4194304)):
   record=command.get(kind+"After") or command.get(kind)
   assert record and record["capture"]=="COMPLETE_STABLE","complete closed actual stream authority unavailable"
   path=LOGS/(command["label"]+"."+kind);assert record["path"]==str(path)
   old={k:v for k,v in record.items() if k not in ("path","capture")}
   body,value=read_owned_payload(path,cap,expected=old)
   assert {k:v for k,v in value.items() if k!="allocatedBytes"}=={k:v for k,v in old.items() if k!="allocatedBytes"}
   if kind in command:
    first=command[kind]
    assert first["capture"]=="COMPLETE_STABLE" and {k:v for k,v in first.items() if k not in ("path","capture","allocatedBytes")}=={k:v for k,v in old.items() if k!="allocatedBytes"}
   logs[(command["label"],kind)]=body
   r["streams"].append({"label":command["label"],"kind":kind,"path":str(path),"actual":value,"recordedFinal":record,"recordedInitial":command.get(kind)})
   r["streamAllocationObservations"].append({"path":str(path),"role":"closed-audit-command","recordedAllocatedBytes":old["allocatedBytes"],"freshAllocatedBytes":value["allocatedBytes"],"immutableIdentityPreserved":True})
  observer_bookend("stream-"+command["label"])
 assert len(r["streams"])==len(m["commands"])*2
 full_index_raw=controls["acquisitionFullIndexStream"];index=parse_index(full_index_raw)
 assert len(index)==23272 and sum(x.endswith(".swift") for x in index)==2971
 assert {x for x in index if x.endswith(".swift")}=={x["path"] for x in selected if x["path"].endswith(".swift")}
 for row in selected:assert index[row["path"]]=={k:row[k] for k in ("mode","git")}
 command_by_label={x["label"]:x for x in m["commands"]}
 for label,value in (("entry-head",P["sourceCommit"]),("final-head",P["sourceCommit"]),("entry-tree",P["sourceTree"]),("final-tree",P["sourceTree"])):
  if label in command_by_label and command_by_label[label].get("returncode")==0:assert logs[(label,"stdout")]==(value+"\n").encode()
 for label in ("entry-full-index","final-full-index"):
  if label in command_by_label and command_by_label[label].get("returncode")==0:assert logs[(label,"stdout")]==full_index_raw and parse_index(logs[(label,"stdout")])==index
 for name in ("node","python","git"):
  label="tool-version-"+name
  if label in command_by_label and command_by_label[label].get("returncode")==0:assert logs[(label,"stdout")]==audit["tools"][name]["expectedVersion"].encode() and logs[(label,"stderr")]==b""
 if "entry-local-objects" in command_by_label and command_by_label["entry-local-objects"].get("returncode")==0:
  raw_oids=logs[("entry-local-objects","stdout")];assert raw_oids.endswith(b"\n")
  oids=raw_oids.decode("ascii").splitlines();assert len(oids)==len(set(oids)) and all(re.fullmatch("[0-9a-f]{40}",x) for x in oids)
  required={x["git"] for x in selected}|{P["sourceCommit"],P["sourceTree"]}
  assert required<=set(oids)
  r["closedLocalObjectEvidence"]={"actual":len(oids),"required":len(required),"authority":"Rehashed complete original entry-local-objects stdout; no Git or object-pack parser is executed by observer."}
 if "entry-clean-status" in command_by_label and command_by_label["entry-clean-status"].get("returncode")==0:assert logs[("entry-clean-status","stdout")]==b""
 if "final-source-status" in command_by_label and command_by_label["final-source-status"].get("returncode")==0:
  lines=logs[("final-source-status","stdout")].decode().splitlines()
  assert all(line.startswith(" M ") and line[3:] in allowed_changes for line in lines)
  assert len({x[3:] for x in lines})==len(lines);r["closedFinalSourceStatus"]=lines
 original_commands=[x for x in m["commands"] if x["role"] in ("original-producer","original-fixture")]
 assert [x["label"] for x in original_commands]==[x["name"] for x in audit["commands"][:len(original_commands)]]
 assert m["originalSixCommandCount"]==sum("directPID" in x for x in original_commands)
 r["actualOriginalCommandCount"]=m["originalSixCommandCount"]
 r["originalCommandCompletion"]=[{"name":x["name"],"actual":next((y for y in r["actualCommands"] if y["label"]==x["name"]),None)} for x in audit["commands"]]
 expected_boundary_labels=["after-offline-entry-qualification"]+[x["name"] for x in audit["commands"]]+["after-final-offline-Git"]
 checkpoints=m["sourceCheckpoints"]
 assert [x["label"] for x in checkpoints]==expected_boundary_labels[:len(checkpoints)]
 prior=dict(m["sourceBefore"])
 for cp in checkpoints:
  permitted=next((x["allowedWrites"] for x in audit["commands"] if x["name"]==cp["label"]),[])
  assert cp["permittedWrites"]==sorted(permitted) and cp["completeSourceCount"]==3103 and cp["immutableSourceCount"]==3099
  assert cp["sourceNamespacePreserved"] is True and cp["realGitMetadataPreserved"] is True and set(cp["outputs"])==allowed_changes
  observed=dict(m["sourceBefore"]);observed.update(cp["outputs"])
  assert digest((json.dumps(observed,sort_keys=True,separators=(",",":"))+"\n").encode())==cp["completeSourceRecord"]
  assert all(observed[path]==prior[path] for path in observed if path not in permitted)
  prior=observed
 r["sourceCheckpointRecordsReconstructed"]={"count":len(checkpoints),"allCompleteRecordHashesMatch":True,"labels":[x["label"] for x in checkpoints]}
 r["fixtureReview"]=review_fixture_logs(logs,m["commands"],audit)
 latest=r["sourceAfter"];r["generatedOutputReview"]={"nativeAcceptance":"NOT_RUN"}
 for name,with_reachability in (("inventory-check",False),("reachability-check",True)):
  if name in command_by_label and command_by_label[name].get("status")=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT":
   try:r["generatedOutputReview"][name]=generated_output_join(with_reachability)
   except (AssertionError,ValueError,KeyError,UnicodeError) as exc:r["generatedOutputReview"][name]={"qualification":"FAILED_OR_UNQUALIFIED_OUTPUT","error":type(exc).__name__+": "+str(exc)}
 ids={(m["controller"]["pid"],m["controller"]["startTicks"]):m["controller"]}
 for x in m["knownProcessIdentities"]:ids[(x["pid"],x["startTicks"])]=x["last"]
 for command in m["commands"]:
  x=command.get("directIdentity")
  if x is not None:
   assert x["pid"]==command["directPID"];ids[(x["pid"],x["startTicks"])]=x
 actual_ids=[{"pid":pid,"startTicks":ticks,"pgid":v["pgid"],"sid":v["sid"]} for (pid,ticks),v in sorted(ids.items())]
 assert actual_ids==A["ownedProcessIdentities"]
 pg=sorted({x["pgid"] for x in ids.values()});sid=sorted({x["sid"] for x in ids.values()})
 r["observedOriginalIdentities"]=[{"pid":a,"startTicks":b,"last":v} for (a,b),v in sorted(ids.items())]
 r["originalProcessGroups"]=pg;r["originalSessions"]=sid;r["samples"]=[]
 for attempt in range(2):
  rows=[];unresolved=[];namespace=[]
  for process in pathlib.Path("/proc").iterdir():
   if not process.name.isdigit() or int(process.name)==os.getpid():continue
   try:
    if process.stat().st_uid!=999:continue
    text=(process/"stat").read_text();parts=text[text.rfind(")")+2:].split()
    x={"pid":int(process.name),"state":parts[0],"ppid":int(parts[1]),"pgid":int(parts[2]),"sid":int(parts[3]),"startTicks":int(parts[19])}
    cmd=(process/"cmdline").read_bytes();text2=(process/"stat").read_text();parts2=text2[text2.rfind(")")+2:].split()
    if int(parts2[19])!=x["startTicks"]:unresolved.append({"pid":x["pid"],"reason":"birth changed during observation"});continue
    rows.append(x)
    markers=[str(ROOT),A["provider"].get("commandPath"),A["provider"].get("requestedFilename")]
    if any(marker and marker.encode() in cmd for marker in markers):namespace.append(x)
   except (FileNotFoundError,ProcessLookupError):continue
   except (PermissionError,ValueError,IndexError) as exc:unresolved.append({"pid":int(process.name),"error":type(exc).__name__})
  exact=[x for x in rows if (x["pid"],x["startTicks"]) in ids]
  groups=[x for x in rows if x["pgid"] in pg];sessions=[x for x in rows if x["sid"] in sid]
  sample={"UTC":now(),"exactBirthMatches":exact,"processGroupMatches":groups,"sessionMatches":sessions,"namespaceMatches":namespace,"unresolved":unresolved}
  r["samples"].append(sample)
  assert not exact and not groups and not sessions and not namespace and not unresolved,sample
  if attempt==0:time.sleep(.25)
 r["locks"]={}
 for name,path,expected in (("phase",PHASEDIR/"run.lock",A["phaseLock"]),("acquisition",EVID/"materialization.lock",A["acquisitionLock"])):
  ls=path.lstat();assert stat.S_ISREG(ls.st_mode) and not path.is_symlink() and ls.st_uid==999 and ls.st_nlink==1 and ls.st_size==0
  identity={"dev":ls.st_dev,"inode":ls.st_ino,"uid":ls.st_uid,"gid":ls.st_gid,"mode":oct(stat.S_IMODE(ls.st_mode))}
  assert identity==expected
  if name=="phase":assert identity==m["ownLockIdentity"]
  fd=os.open(path,os.O_RDWR|os.O_NOFOLLOW)
  try:
   opened=os.fstat(fd);assert (opened.st_dev,opened.st_ino)==(ls.st_dev,ls.st_ino)
   fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB);fcntl.flock(fd,fcntl.LOCK_UN)
  finally:os.close(fd)
  assert (path.lstat().st_dev,path.lstat().st_ino)==(ls.st_dev,ls.st_ino)
  r["locks"][name]={"path":str(path),**identity,"bytes":0,"availableWithoutCreation":True}
 assert m["ownLockReleased"] and m["lockDescriptorClosed"]
 directory_identity(ROOT/"tmp");r["privateTemporaryEntries"]=sorted(x.name for x in (ROOT/"tmp").iterdir());assert not r["privateTemporaryEntries"]
 r["sourceInventoryAfter"]=source_inventory();assert r["sourceInventoryAfter"]==r["sourceInventoryBefore"]
 r["gitMetadataAfter"]=git_metadata_observation();assert r["gitMetadataAfter"]==r["gitMetadataBefore"]
 r["toolsAfter"]=tool_observation();assert r["toolsAfter"]==r["tools"]
 r["compilerAfter"]=compiler_observation();assert r["compilerAfter"]==r["compilerBefore"]
 for name,record in r["controls"].items():assert read_owned_payload(pathlib.Path(record["path"]),record["identity"]["bytes"],physical=record["identity"])[1]==record["identity"]
 for row in r["streams"]:assert read_owned_payload(pathlib.Path(row["path"]),row["actual"]["bytes"],physical=row["actual"])[1]==row["actual"]
 assert read_owned_payload(RAW,A["result"]["bytes"],physical=A["result"])[1]==raw_identity
 assert directory_identity(ROOT)==A["root"] and directory_identity(EVID)==A["evidence"] and directory_identity(PHASEDIR)==A["phaseDirectory"] and directory_identity(LOGS)==A["logDirectory"]
 assert set(x.name for x in PHASEDIR.iterdir())=={"commands","run.lock","EXECUTION-INPUTS.json","ACTIVATION-QUALIFICATION.json","result.json"},"unexpected phase namespace member"
 r["originalResourceRecord"]={"limits":m["limits"],"entry":m["entry"],"maxSampledControllerAndFamilyRSSBytes":m["maxSampledControllerAndFamilyRSSBytes"],"maximumObservedAllocatedBytes":m["maximumObservedAllocatedBytes"],"allocatedBytesBeforeReceipt":m.get("allocatedBytesBeforeReceipt"),"incrementalBytesBeforeReceipt":m.get("incrementalBytesBeforeReceipt"),"terminalBudgetWithReceiptReservePassed":m.get("terminalBudgetWithReceiptReservePassed"),"elapsedSeconds":m["elapsedSeconds"],"notReplacedByObserverMeasurements":True}
 r["originalOwnedReturn"]={"exactBirthsAbsentTwice":True,"groupsAndSessionsAbsentTwice":True,"namespaceAbsentTwice":True,"phaseAndAcquisitionLocksAvailableWithoutCreation":True,"notWholeHostIdle":True}
 all_six= len(original_commands)==6 and all(x.get("returncode")==0 and x.get("status")=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT" for x in original_commands)
 r["allSixActualCommandsComplete"]=all_six
 original_flags=("qualificationAccepted","allSixOriginalCommandsReturnedZero","allPerCommandSourceAndOutputBoundariesPreserved","all3099ImmutableSourceIdentitiesPreserved","allPostCommandIdentitiesPreserved","fullRealIndexBeforeExact","fullRealIndexAfterExact","sourceNamespacePreserved","realGitMetadataPreserved","controlFilesPreserved","selectedToolsPreserved","compilerNamespace199Preserved","tmpEmptyAfter","terminalBudgetWithReceiptReservePassed","wholeFamilyCurrentlyAbsent","ownLockAcquired","ownLockReleased","lockDescriptorClosed")
 recorded_flags={key:m.get(key) for key in original_flags}
 recorded_budget=(m["maxSampledControllerAndFamilyRSSBytes"]<=536870912 and m["elapsedSeconds"]<=600 and m.get("incrementalBytesBeforeReceipt",134217729)+8388608<=134217728)
 full_original_command_custody=(len(m["commands"])==18 and all(x.get("returncode")==0 and x.get("status")=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT" for x in m["commands"]))
 r["originalCompletionRecordReview"]={"flags":recorded_flags,"allFlagsTrue":all(value is True for value in recorded_flags.values()),"recordedLimitsSatisfied":recorded_budget,"all18ActualCommandsComplete":full_original_command_custody,"noExpectedCountSubstitution":True}
 complete_raw=(m["status"]=="ORIGINAL_FOUR_PRODUCERS_AND_TWO_FIXTURE_COMMANDS_COMPLETE_CUSTODY_LOG_REVIEW_PENDING" and not m["errors"] and all(value is True for value in recorded_flags.values()) and recorded_budget and full_original_command_custody)
 outputs_qualified=all(name in r["generatedOutputReview"] and "qualification" not in r["generatedOutputReview"][name] for name in ("inventory-check","reachability-check"))
 r["actualOutcomeReview"]={"rawComplete":complete_raw,"sixActualCommandsComplete":all_six,"fixtureLogsAllPass":r["fixtureReview"]["allOriginalFixturesPass"],"generatedOutputsQualified":outputs_qualified,"nativeOrApplicationAcceptance":"NOT_RUN"}
 if m["status"]=="FAILED_OR_INCOMPLETE_ORIGINAL_AUDIT_PHASE":r["status"]="QUALIFIED_EXACT_CUSTODY_AND_OWNED_RETURN_ORIGINAL_AUDIT_FAILURE_PRESERVED"
 elif complete_raw and all_six and r["fixtureReview"]["allOriginalFixturesPass"] and outputs_qualified:r["status"]="QUALIFIED_EXACT_CUSTODY_OWNED_RETURN_ORIGINAL_SIX_COMMANDS_AND_ACTUAL17_PLUS3_FIXTURE_LOGS"
 else:r["status"]="QUALIFIED_EXACT_CUSTODY_AND_OWNED_RETURN_ACTUAL_OUTCOME_REVIEW_REQUIRED"
 observer_good=True
except BaseException as exc:
 r["errors"].append(type(exc).__name__+": "+str(exc))
 r["status"]="FAILED_OR_INCOMPLETE_INDEPENDENT_AUDIT_POSTFLIGHT"
 if m is not None:r["originalOutcomePreservedOnObserverFailure"]={k:m.get(k) for k in ("status","errors","testOutcome","originalSixCommandCount")}
finally:
 try:r["finalResourceBeforeReceipt"]=observer_bookend("final-pre-receipt")
 except BaseException as exc:
  r["errors"].append("final resource: "+type(exc).__name__+": "+str(exc));observer_good=False;r["status"]="FAILED_OR_INCOMPLETE_INDEPENDENT_AUDIT_POSTFLIGHT"
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-observer_start
 r["limitsOfObservation"]=["Source files are freshly rehashed once; final namespace, metadata, tools/compiler, controls and streams are separately rechecked. This is point-in-time custody, not continuous monitoring.","Historical log and Git metadata allocation changes are separated only across completed observations; every stable field and complete body is exact, and fresh within-observer comparisons remain full.","Actual raw source/result/tool evidence is not a native/application acceptance or Main/SQC adoption claim.","Original13 negative Python subtest cases are source-declared; a standalone printed13-result count is not invented.","Original execution provider/source attribution is recorded as supplied; no ephemeral kernel-attested source digest is inferred.","The observer's own process return still requires Root's later provider and independent return observation."]
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 can_write=(len(body)<=RECEIPT_LIMIT and directory_identity(ROOT)==A["root"] and directory_identity(EVID)==A["evidence"] and directory_identity(PHASEDIR)==A["phaseDirectory"] and not os.path.lexists(OUT) and allocated(ROOT)-observer_start_alloc+len(body)+4096<=P["proposedObservation"]["ownedEvidenceNEWBytes"])
 if not can_write:
  print(json.dumps({"status":"FAILED_POSTFLIGHT_RECEIPT_NOT_WRITTEN","computedRecordIdentity":digest(body),"completeReceiptSaved":False,"originalOutcome":r.get("originalOutcomePreserved") or r.get("originalOutcomePreservedOnObserverFailure"),"observer":r["observer"],"errors":r["errors"],"sourceOutputsLogsRetained":True,"noPASSOrCapacityReturn":True},ensure_ascii=False))
  raise SystemExit(1)
 create(OUT,body);again,physical=read_owned_payload(OUT,len(body),digest(body));assert again==body
 print(json.dumps({"receiptPath":str(OUT),"receiptIdentity":physical,"status":r["status"],"sourceCount":len(r["sourceAfter"]),"closedStreams":len(r["streams"]),"originalOutcome":r.get("originalOutcomePreserved") or r.get("originalOutcomePreservedOnObserverFailure"),"fixtureReview":r.get("fixtureReview"),"observedBirths":len(r.get("observedOriginalIdentities",[])),"processGroups":len(r.get("originalProcessGroups",[])),"sessions":len(r.get("originalSessions",[])),"observer":r["observer"],"errors":r["errors"],"receiptRawPrinted":False},ensure_ascii=False))
if not observer_good:raise SystemExit(1)
