import os,sys,json,pathlib,hashlib,stat,datetime,time,fcntl,re
# Read-only independent postflight of the existing real-Git acquisition.
# No subprocess, Git, gh, network, compiler, producer, repair or cleanup invocation.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";LOGS=EVID/"git-commands"
RAW=EVID/"git-materialization.json";OUT=EVID/"independent-git-materialization-return-02.json"
DIAGNOSTIC=EVID/"identity-drift-inventory-01.json"
INDEX_LIMIT=8388608;RECEIPT_LIMIT=8388608
P=json.loads(r'''{"schema":"hanlin-real-git-acquisition-postflight-bindings.v1","root":{"dev":2049,"gid":1003,"inode":5333146,"mode":"0o2700","uid":999},"evidence":{"dev":2049,"gid":1003,"inode":5333160,"mode":"0o2700","uid":999},"raw":{"dev":2049,"inode":5363932,"uid":999,"gid":1003,"mode":"0o600","bytes":4332084,"mtime_ns":"1797170096143439768","ctime_ns":"1797170096143439768","allocatedBytes":4337664,"git":"7bd9ab86ca03cba5388217a1c50807240c6be925","sha256":"93a091f2dba9a8207c9253fcaf4c7d469376d0d60f99eed02c99491dec39aad4"},"provider":{"job":"job_ef4403161508","started":"2026-12-13T13:54:18.217187+00:00","finished":"2026-12-13T13:54:56.228410+00:00","exitCode":1,"error":null,"outputTruncated":false,"commandPath":null,"requestedFilename":"shortcuts-audit-real-git-397472-3be487f3.py","launchEvidence":{"git":"57c25c5de1e9404fc140a87357bca073273f7570","bytes":751,"sha256":"0e3e07196b5b303eacedd12f84e54b605c03bad1424a7f4b891d125f830e1b43"},"resultEvidence":{"git":"d164c7165176780657d3e4023fe39e1a64c227f1","bytes":1721,"sha256":"777e4e4853cba5073154499a9ce231131477294f2bba8349c5d8ce15c3d57065"},"requestAttribution":{"git":"ab14028b601216a189ad255d5949b63db35ff9f4","bytes":1186,"sha256":"1421311894360679f918445bdf8812efd121477592a1a1fb09c3e6ad39f7c084"}},"controller":{"pgid":733898,"pid":733898,"ppid":512,"pythonOptimize":0,"pythonVersion":"3.12.3 (main, Nov 25 2026, 18:13:16) [GCC 13.3.0]","rssBytes":26185728,"sid":733898,"startTicks":5940384,"state":"R","subreaper":true},"ownedProcessIdentities":[{"pid":733898,"startTicks":5940384,"pgid":733898,"sid":733898},{"pid":733899,"startTicks":5940449,"pgid":733899,"sid":733899},{"pid":733902,"startTicks":5940508,"pgid":733902,"sid":733902},{"pid":733903,"startTicks":5940509,"pgid":733902,"sid":733902},{"pid":733904,"startTicks":5940509,"pgid":733902,"sid":733902},{"pid":733906,"startTicks":5940608,"pgid":733906,"sid":733906},{"pid":733907,"startTicks":5940609,"pgid":733906,"sid":733906},{"pid":733908,"startTicks":5940610,"pgid":733906,"sid":733906},{"pid":733917,"startTicks":5940728,"pgid":733917,"sid":733917},{"pid":733918,"startTicks":5940787,"pgid":733918,"sid":733918},{"pid":733954,"startTicks":5940846,"pgid":733954,"sid":733954},{"pid":733959,"startTicks":5940977,"pgid":733959,"sid":733959},{"pid":733998,"startTicks":5941056,"pgid":733998,"sid":733998},{"pid":733999,"startTicks":5941115,"pgid":733999,"sid":733999},{"pid":734000,"startTicks":5941173,"pgid":734000,"sid":734000},{"pid":734003,"startTicks":5941232,"pgid":734003,"sid":734003},{"pid":734050,"startTicks":5941422,"pgid":734003,"sid":734003},{"pid":734052,"startTicks":5941423,"pgid":734003,"sid":734003},{"pid":734053,"startTicks":5941423,"pgid":734003,"sid":734003},{"pid":734546,"startTicks":5941614,"pgid":734003,"sid":734003},{"pid":734592,"startTicks":5941875,"pgid":734592,"sid":734592},{"pid":734596,"startTicks":5941968,"pgid":734596,"sid":734596},{"pid":734747,"startTicks":5942958,"pgid":734747,"sid":734747},{"pid":734783,"startTicks":5943070,"pgid":734783,"sid":734783},{"pid":734807,"startTicks":5943162,"pgid":734807,"sid":734807},{"pid":734809,"startTicks":5943253,"pgid":734809,"sid":734809}],"originalController":{"git":"397472d543015ef790a397087e8533b47c6c6d7d","bytes":774237,"sha256":"97645d7537d51d0317d2f6ad18823551683c60f6df3aee10f5c4ba869a64c98f","sourcePeer":"92c7469cbbc91d2a4607d0b0be2e2699a43d71a5"},"originalInputs":{"git":"0bcebf2004532fc84261d52440bf772b753a2d9e","bytes":736957,"sha256":"0858b13992cf66da6d31c56570a1cb1273dc184a7ca241178c744e7fe9df1ccc"},"fullTreeCanonical":{"bytes":3802425,"git":"df8f7a9555a80c10fb16276df2973c479f25f108","sha256":"a47b490df712e41ad27d5db3c21b81014f08641a4aec7e72c113049679b18e17","rows":23272,"format":"compact ensure_ascii=False JSON array of [path,mode,git], sorted Unicode scalar path order, plus LF"},"sourceCommit":"be0944851401f384e55a40c723e222f8d82dd298","sourceTree":"8a053bd9007e3c18772fcf39a42633f0e0d8b1e1","sourceAttribution":"Root's exact full Sentinel request body/content pin plus original launch/result evidence; provider commandPath is unavailable. The unique requested filename is only a conservative namespace match. No independently hashed ephemeral upload is claimed.","prospectiveObserver":{"RAMBytes":268435456,"evidenceNEWBytes":16777216,"providerSeconds":120,"forecastOnly":true,"hardQuota":false},"originalOperationsNotRunByObserver":true,"originalFailure":{"status":"FAILED_OR_INCOMPLETE_REAL_GIT_MATERIALIZATION","errors":["final custody: AssertionError: closed Git log physical identity changed"],"recordedTerminalCaptureCount":11,"missingTerminalRechecks":23,"recordedDifference":{"label":"full-tree","stream":"stdout","differences":[{"key":"allocatedBytes","before":3735552,"after":3739648}]}},"diagnostic":{"dev":2049,"inode":5363933,"uid":999,"gid":1003,"mode":"0o600","mtime_ns":"1797171263723082671","ctime_ns":"1797171263723082671","allocatedBytes":3457024,"bytes":3454487,"git":"ac08b46be5872d094e108e9959564104ee1e8853","sha256":"c396bae223ed125eea817acf62d57740c98c5f390dc504923c3ee653e3972089"},"diagnosticProvider":{"git":"dc6a4fd3faa98d39bdaeea50d2a316aa69032231","bytes":1902,"sha256":"76b5b5fd89a6cc2efea544d0fd53baf12f0dd45d6d3f5445419db2dac098c880"},"expectedDiagnosticDifferences":[{"group":"gitMetadata","path":"/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/source/.git/index","differences":[{"after":4374528,"before":4370432,"key":"allocatedBytes"}]},{"group":"stream","path":"/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/evidence/git-commands/full-tree.stdout","differences":[{"after":3739648,"before":3735552,"key":"allocatedBytes"}]},{"group":"stream","path":"/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/evidence/git-commands/full-stage-zero-index.stdout","differences":[{"after":3670016,"before":3665920,"key":"allocatedBytes"}]}],"priorObserverFailure":{"controller":{"git":"6077b823cd98ee301f45a7eb7350d48625f7986b","bytes":36827,"sha256":"318a19a17c6b2bfe3181a9b7438dec5aa2970cb1535943b421f51c988ab90e8b"},"sourceReceipt":"21ec0d5573cfe565ffa2d3ec2672b33326a97103","sourcePeer":"737f20c49d3a072520d90263b4d39a5c78fbb139","provider":{"git":"b198841a7a97836167bd258d1395e9c1d3683dea","bytes":794,"sha256":"52c94f74a017bbb739cc8feb654c7613bf7431a69f893aede38051e741def8a9"},"returncode":1,"durationSeconds":0.93,"reportedFailureLine":211,"commandPath":"/var/lib/sentinelx/uploads/.sentinelx_uploads/script_job_a2814ec4d0374495990c3805c01f563c/shortcuts-git-failure-postflight-6077-3be487f3.py","qualificationProduced":false,"originalStatusPreserved":true}}''')
if sys.flags.optimize!=0:raise SystemExit("NORMAL_NONOPTIMIZED_PYTHON_REQUIRED")
if any(P.get(k) is None for k in ("root","evidence","raw","provider","controller","ownedProcessIdentities")):
 raise SystemExit("INERT_POSTFLIGHT_REQUIRES_ACTUAL_ROOT_RECEIPT_PROVIDER_AND_BIRTH_BINDINGS")
if P["provider"].get("commandPath") is not None or P["provider"].get("requestedFilename")!="shortcuts-audit-real-git-397472-3be487f3.py":
 raise SystemExit("EXACT_ORIGINAL_REQUESTED_FILENAME_AND_UNAVAILABLE_COMMAND_PATH_REQUIRED")
if not isinstance(P["ownedProcessIdentities"],list) or not P["ownedProcessIdentities"]:
 raise SystemExit("EXACT_OBSERVED_BIRTH_GROUP_SESSION_BINDINGS_REQUIRED")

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


assert os.getuid()==os.geteuid()==999 and not os.path.lexists(OUT)
assert directory_identity(ROOT)==P["root"] and directory_identity(EVID)==P["evidence"]
directory_identity(SRC);directory_identity(LOGS)
assert P["provider"]["exitCode"]==1 and P["provider"].get("error") is None
assert P["raw"]["bytes"]<=RECEIPT_LIMIT
raw,raw_identity=read_owned_payload(RAW,P["raw"]["bytes"],physical=P["raw"]);m=json.loads(raw)
assert m["schema"]=="hanlin-original-audit-real-git-materialization.v1"
assert m["status"]==P["originalFailure"]["status"]=="FAILED_OR_INCOMPLETE_REAL_GIT_MATERIALIZATION"
assert m["errors"]==P["originalFailure"]["errors"]==["final custody: AssertionError: closed Git log physical identity changed"]
assert "terminalBudgetWithReceiptReservePassed" not in m,"original aborted final budget check must remain unclaimed"
assert m["root"]==str(ROOT) and m["sourceRoot"]==str(SRC)
assert m["rootIdentity"]==P["root"] and m["evidenceIdentity"]==P["evidence"]
assert m["controller"]==P["controller"] and m["uid"]==m["euid"]==999
assert m["controllerReturn"]=="REQUIRES_INDEPENDENT_POSTFLIGHT"
for key in ("actualNewClone","actualCheckout","rootCreated","ownLockAcquired","ownLockReleased","lockDescriptorClosed","wholeFamilyCurrentlyAbsent","allSelectedPhysicalIdentitiesPreserved","fullIndexEqualsActualHeadTree","requiredLocalObjectsPresent","sourceNamespaceExact","originalOfflineStatusClean","realGitMetadataPreserved","selectedToolsPreserved"):
 assert m.get(key) is True,key
for key in ("auditsExecuted","fixturesExecuted","compilerExecuted","oldRootWrites","credentialOrGlobalConfigurationWrites","sourceOverlaysWritten"):
 assert m.get(key) is False,key
assert not m["remainingOwnedDescendants"] and len(m["finalDescendantReturnSamples"])==2 and all(not x["members"] for x in m["finalDescendantReturnSamples"])
assert P["diagnostic"]["bytes"]<=RECEIPT_LIMIT
diagnostic_raw,diagnostic_identity=read_owned_payload(DIAGNOSTIC,P["diagnostic"]["bytes"],physical=P["diagnostic"]);diagnostic=json.loads(diagnostic_raw)
assert diagnostic["schema"]=="root.complete-acquisition-file-identity-drift-diagnostic.v1"
assert diagnostic["root"]==P["root"] and diagnostic["originalReceipt"]==raw_identity
assert diagnostic["originalStatusPreserved"]==m["status"] and diagnostic["observer6077Failed"] is True
assert diagnostic["onlyAllocationDifferences"] is True and diagnostic["readErrors"]==[]
assert diagnostic["newObserverQualification"] is False and diagnostic["childrenStarted"] is False
assert diagnostic["productCommandsExecuted"] is False and diagnostic["sourceOrGitOrOriginalEvidenceWritten"] is False
assert diagnostic["counts"]=={"source":3103,"gitMetadata":6,"controls":3,"stream":34}
diagnostic_expected={}
for rel,value in m["filesAfter"].items():diagnostic_expected[("source",str(SRC/rel))]=value
for rel,value in m["gitMetadataAfterVerification"].items():diagnostic_expected[("gitMetadata",str(SRC/".git"/rel))]=value
for rel,value in m["controlFilesAfter"].items():diagnostic_expected[("controls",str(EVID/rel))]=value
for command in m["commands"]:
 for kind in ("stdout","stderr"):
  value=command[kind]
  diagnostic_expected[("stream",value["path"])]={k:v for k,v in value.items() if k not in ("path","capture")}
assert len(diagnostic_expected)==len(diagnostic["rows"])==3146
diagnostic_rows={};diagnostic_differences=[]
for row in diagnostic["rows"]:
 key=(row["group"],row["path"]);assert key in diagnostic_expected and key not in diagnostic_rows
 assert row["before"]==diagnostic_expected[key] and set(row["actual"])==set(row["before"])
 differences=[{"key":k,"before":row["before"][k],"after":row["actual"][k]} for k in sorted(row["before"]) if row["before"][k]!=row["actual"][k]]
 assert differences==row["differences"]
 if differences:diagnostic_differences.append({"group":row["group"],"path":row["path"],"differences":differences})
 diagnostic_rows[key]=row
assert set(diagnostic_rows)==set(diagnostic_expected)
assert [row for row in diagnostic["rows"] if row["differences"]]==diagnostic["differences"]
assert diagnostic_differences==P["expectedDiagnosticDifferences"]
iraw,ii=read_owned_payload(EVID/"ACQUISITION-INPUTS.json",P["originalInputs"]["bytes"],P["originalInputs"],m["inputAfter"])
inputs=json.loads(iraw)
assert inputs["sourceCommit"]==m["sourceCommit"]==P["sourceCommit"] and inputs["sourceTree"]==m["sourceTree"]==P["sourceTree"]
assert inputs["currentCompleteSourceJoin"]==m["sourceJoin"] and inputs["currentInstructionJoin"]==m["instructionJoin"]
assert m["inputGit"]==P["originalInputs"]["git"] and inputs["fullIndexCount"]==23272
selected=[dict(zip(inputs["columns"],row)) for row in inputs["rows"]]
assert inputs["columns"]==["path","mode","git","bytes","sha256","roles"] and all(len(row)==6 for row in inputs["rows"])
assert len(selected)==inputs["totals"]["files"]==3103 and sum(x["bytes"] for x in selected)==inputs["totals"]["logicalBytes"]==42234097
assert len({x["git"] for x in selected})==inputs["totals"]["uniqueBlobs"]==3035
assert len({x["path"] for x in selected})==3103 and [x["path"] for x in selected]==sorted(x["path"] for x in selected)
for row in selected:
 safe_relative(row["path"],pattern=True)
 assert row["mode"] in ("100644","100755") and re.fullmatch("[0-9a-f]{40}",row["git"]) and re.fullmatch("[0-9a-f]{64}",row["sha256"])
 assert type(row["bytes"]) is int and 0<=row["bytes"]<=8388608
swift_paths={x["path"] for x in selected if x["path"].endswith(".swift")}
assert len(swift_paths)==inputs["totals"]["swiftFiles"]==2971
expected_source_members={x["path"]:"file" for x in selected}
for row in selected:
 for parent in pathlib.PurePosixPath(row["path"]).parents:
  if parent.as_posix()!=".":expected_source_members[parent.as_posix()]="directory"
assert len(expected_source_members)==3824
r={"schema":"hanlin-real-git-acquisition-independent-postflight.v1","started":now(),"uid":os.getuid(),"status":"IN_PROGRESS","provider":P["provider"],"originalControllerExpected":P["originalController"],"sourceAttribution":P["sourceAttribution"],"originalReceipt":raw_identity,"originalReceiptStatus":m["status"],"root":P["root"],"evidence":P["evidence"],"sourceCommit":P["sourceCommit"],"sourceTree":P["sourceTree"],"sourceAfter":{},"controls":{},"streams":[],"tools":{},"prospectiveObserver":P["prospectiveObserver"]}
self_stat=pathlib.Path("/proc/self/stat").read_text();self_parts=self_stat[self_stat.rfind(")")+2:].split()
r["observer"]={"pid":os.getpid(),"startTicks":int(self_parts[19]),"pgid":int(self_parts[2]),"sid":int(self_parts[3]),"pythonVersion":sys.version,"pythonOptimize":sys.flags.optimize}
r["identityDriftDiagnostic"]={"receipt":diagnostic_identity,"provider":P["diagnosticProvider"],"counts":diagnostic["counts"],"differences":diagnostic_differences,"qualificationProduced":False,"all3146OriginalIdentitiesJoined":True}
r["priorObserverFailurePreserved"]=P["priorObserverFailure"]
assert m["controlFilesBefore"]==m["controlFilesAfter"] and set(m["controlFilesAfter"])=={"ACQUISITION-INPUTS.json","sparse-patterns.stdin","selected-paths.stdin"}
control_bytes={}
for name,old in m["controlFilesAfter"].items():
 body,value=read_owned_payload(EVID/name,old["bytes"],physical=old);control_bytes[name]=body;r["controls"][name]=value
assert control_bytes["ACQUISITION-INPUTS.json"]==iraw and r["controls"]["ACQUISITION-INPUTS.json"]==ii
assert control_bytes["sparse-patterns.stdin"]==("\n".join("/"+x["path"] for x in selected)+"\n").encode()
assert control_bytes["selected-paths.stdin"]==("\n".join(str(SRC/x["path"]) for x in selected)+"\n").encode()
assert m["toolsBefore"]==m["toolsAfter"] and set(m["toolsAfter"])=={"git","gh"}
for name in ("git","gh"):
 spec=inputs["tools"][name];old=m["toolsAfter"][name]
 assert all(old[k]==spec[k] for k in ("path","resolved","bytes","sha256"))
 value=executable_observation(spec["path"],spec["resolved"],spec["sha256"],spec["bytes"]);assert value==old;r["tools"][name]=value
assert m["gitMetadataBeforeVerification"]==m["gitMetadataAfterVerification"]
r["gitMetadataBefore"]=git_metadata_observation();assert set(r["gitMetadataBefore"])==set(m["gitMetadataAfterVerification"])
r["gitMetadataAllocationObservations"]=[]
for rel,old in m["gitMetadataAfterVerification"].items():
 fresh=r["gitMetadataBefore"][rel];observed=diagnostic_rows[("gitMetadata",str(SRC/".git"/rel))]["actual"]
 assert {k:v for k,v in fresh.items() if k!="allocatedBytes"}=={k:v for k,v in old.items() if k!="allocatedBytes"},"Git metadata immutable identity changed"
 r["gitMetadataAllocationObservations"].append({"path":rel,"originalAllocatedBytes":old["allocatedBytes"],"diagnosticAllocatedBytes":observed["allocatedBytes"],"freshAllocatedBytes":fresh["allocatedBytes"],"originalToFreshAllocatedDelta":fresh["allocatedBytes"]-old["allocatedBytes"],"diagnosticToFreshAllocatedDelta":fresh["allocatedBytes"]-observed["allocatedBytes"],"immutableIdentityPreserved":True})
r["sourceInventoryBefore"]=source_inventory()
assert r["sourceInventoryBefore"]==m["sourceInventory"]==m["sourceInventoryAfter"]
assert {x["path"]:x["kind"] for x in r["sourceInventoryBefore"]}==expected_source_members
assert m["files"]==m["filesAfter"] and set(m["filesAfter"])==set(x["path"] for x in selected)
for row in selected:
 path=SRC/row["path"]
 for parent in [path.parent,*path.parent.parents]:
  if parent==ROOT:break
  directory_identity(parent)
 _,value=read_owned_payload(path,row["bytes"],row,m["filesAfter"][row["path"]])
 assert ("100755" if stat.S_IMODE(path.lstat().st_mode)&0o111 else "100644")==row["mode"]
 r["sourceAfter"][row["path"]]=value
assert len(r["sourceAfter"])==3103 and sum(x["bytes"] for x in r["sourceAfter"].values())==42234097
local_options=["-c","core.hooksPath=/dev/null","-c","core.autocrlf=false","-c","core.attributesFile=/dev/null","-c","gc.auto=0","-c","maintenance.auto=false"]
online_options=[*local_options,"-c","credential.https://github.com.helper=","-c",'credential.https://github.com.helper=!"gh" auth git-credential',"-c","protocol.version=2"]
expected_commands=[
 ("git-version",["--version"],5,False,False,4194304,None),
 ("endpoint-v2",[*online_options,"ls-remote","--exit-code","--refs",inputs["url"],"refs/heads/"+inputs["branch"]],20,True,True,4194304,None),
 ("clone",[*online_options,"clone","--template=","--filter=blob:none","--no-checkout","--single-branch","--no-tags","--depth=1","--branch",inputs["branch"],inputs["url"],str(SRC)],120,True,False,4194304,None),
 ("head-after-clone",[*local_options,"-C",str(SRC),"rev-parse","HEAD"],5,False,False,4194304,None),
 ("tree-after-clone",[*local_options,"-C",str(SRC),"rev-parse","HEAD^{tree}"],5,False,False,4194304,None),
 ("full-tree",[*local_options,"-C",str(SRC),"ls-tree","-rz","--full-tree","HEAD"],20,False,False,8388608,None),
 ("sparse-set",[*local_options,"-C",str(SRC),"sparse-checkout","set","--no-cone","--no-sparse-index","--stdin"],60,False,False,4194304,"sparse-patterns.stdin"),
 ("sparse-enabled",[*local_options,"-C",str(SRC),"config","--get","core.sparseCheckout"],5,False,False,4194304,None),
 ("noncone",[*local_options,"-C",str(SRC),"config","--get","core.sparseCheckoutCone"],5,False,False,4194304,None),
 ("full-index-setting",[*local_options,"-C",str(SRC),"config","--get","index.sparse"],5,False,False,4194304,None),
 ("selected-checkout",[*online_options,"-C",str(SRC),"checkout","--detach",inputs["sourceCommit"]],180,True,False,4194304,None),
 ("local-object-inventory",[*local_options,"--no-pager","-C",str(SRC),"cat-file","--batch-all-objects","--batch-check=%(objectname)","--unordered"],20,False,False,8388608,None),
 ("full-stage-zero-index",[*local_options,"-C",str(SRC),"ls-files","--sparse","--stage","-z","--full-name","--abbrev=40"],20,False,False,8388608,None),
 ("physical-hash-object",[*local_options,"-C",str(SRC),"hash-object","--no-filters","--stdin-paths"],20,False,False,4194304,"selected-paths.stdin"),
 ("offline-status",[*local_options,"-C",str(SRC),"status","--porcelain","--untracked-files=all"],20,False,False,4194304,None),
 ("head-final",[*local_options,"-C",str(SRC),"rev-parse","HEAD"],5,False,False,4194304,None),
 ("tree-final",[*local_options,"-C",str(SRC),"rev-parse","HEAD^{tree}"],5,False,False,4194304,None)]
assert [x["label"] for x in m["commands"]]==[x[0] for x in expected_commands]
assert m["explicitNetworkCommandLabels"]==["endpoint-v2","clone","selected-checkout"]
assert set(x.name for x in LOGS.iterdir())=={label+"."+kind for label,*_ in expected_commands for kind in ("stdout","stderr")}
logs={};recorded_terminal=[];recorded_differences=[];r["streamAllocationObservations"]=[]
for command,(label,args,seconds,network,trace,limit,stdin_name) in zip(m["commands"],expected_commands):
 assert command["argv"]==[inputs["tools"]["git"]["path"],*args] and command["cwd"]==str(ROOT)
 assert command["secondsLimit"]==seconds and command["networkAllowed"]==network and command["tracePacket"]==trace
 assert command["stdoutLimitBytes"]==limit and command["stderrLimitBytes"]==4194304
 assert command["returncode"]==0 and command["status"]=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT"
 assert len(command["returnSamples"])==2 and all(not x["members"] for x in command["returnSamples"])
 assert isinstance(command["directIdentity"],dict) and command["directIdentity"]["pid"]==command["directPID"]
 if stdin_name is None:assert "stdin" not in command
 else:
  assert command["stdin"]["path"]==str(EVID/stdin_name)
  assert {k:v for k,v in command["stdin"].items() if k!="path"}==r["controls"][stdin_name]
 for kind,cap in (("stdout",limit),("stderr",4194304)):
  old=command[kind];terminal=command.get(kind+"After");assert old["capture"]=="COMPLETE_STABLE"
  path=LOGS/(label+"."+kind);assert old["path"]==str(path)
  physical={k:v for k,v in old.items() if k not in ("path","capture")}
  immutable={k:v for k,v in physical.items() if k!="allocatedBytes"}
  if terminal is not None:
   assert terminal["capture"]=="COMPLETE_STABLE" and terminal["path"]==str(path)
   assert {k:v for k,v in terminal.items() if k not in ("path","capture","allocatedBytes")}==immutable
   recorded_terminal.append((label,kind))
   differences=[{"key":key,"before":old.get(key),"after":terminal.get(key)} for key in sorted(set(old)|set(terminal)) if old.get(key)!=terminal.get(key)]
   if differences:recorded_differences.append({"label":label,"stream":kind,"differences":differences})
  body,value=read_owned_payload(path,cap,expected=physical)
  assert {k:v for k,v in value.items() if k!="allocatedBytes"}==immutable,"closed stream immutable identity changed"
  r["streamAllocationObservations"].append({"label":label,"kind":kind,"originalAllocatedBytes":old["allocatedBytes"],"originalTerminalAllocatedBytes":None if terminal is None else terminal["allocatedBytes"],"freshAllocatedBytes":value["allocatedBytes"],"originalToFreshAllocatedDelta":value["allocatedBytes"]-old["allocatedBytes"],"originalTerminalCapturePresent":terminal is not None,"immutableIdentityPreserved":True})
  logs[(label,kind)]=body;r["streams"].append({"label":label,"kind":kind,"path":str(path),"actual":value,"originalCapture":old,"originalTerminalCapture":terminal})
assert len(recorded_terminal)==P["originalFailure"]["recordedTerminalCaptureCount"]==11
assert len(r["streams"])-len(recorded_terminal)==P["originalFailure"]["missingTerminalRechecks"]==23
assert recorded_differences==[P["originalFailure"]["recordedDifference"]]
r["originalTerminalRecheckCoverage"]={"recordedCaptures":11,"notRecorded":23,"recordedDifferences":recorded_differences,"all34FreshlyCapturedByObserver":True}
assert logs[("git-version","stdout")].decode()==inputs["tools"]["git"]["expectedVersion"]
assert logs[("endpoint-v2","stdout")]==(inputs["sourceCommit"]+"\trefs/heads/"+inputs["branch"]+"\n").encode()
capabilities=[line for line in logs[("endpoint-v2","stderr")].decode("utf-8").splitlines() if "packet:" in line and any(x in line for x in ("< version 2","< fetch=","< object-format="))]
assert capabilities==m["endpointCapabilities"] and m["endpointExactFinalRef"] is True
assert any("< version 2" in x for x in capabilities) and any("< fetch=" in x and "filter" in x.split() for x in capabilities) and any("< object-format=sha1" in x for x in capabilities)
assert re.search(rb"filter(?:ing)?.*(?:not recognized|ignoring|ignored)",logs[("clone","stderr")],re.IGNORECASE) is None
for label in ("head-after-clone","head-final"):assert logs[(label,"stdout")]==(inputs["sourceCommit"]+"\n").encode()
for label in ("tree-after-clone","tree-final"):assert logs[(label,"stdout")]==(inputs["sourceTree"]+"\n").encode()
for label,value in (("sparse-enabled",b"true\n"),("noncone",b"false\n"),("full-index-setting",b"false\n")):assert logs[(label,"stdout")]==value
assert logs[("physical-hash-object","stdout")]==("".join(x["git"]+"\n" for x in selected)).encode()
assert logs[("offline-status","stdout")]==b""
tree=parse_tree(logs[("full-tree","stdout")]);index=parse_index(logs[("full-stage-zero-index","stdout")])
assert index==tree and len(tree)==inputs["fullIndexCount"]==m["fullTreeEntryCount"]==m["fullStageZeroIndexEntries"]==23272 and m["sparseDirectoryIndexEntries"]==0
canonical=(json.dumps([[name,tree[name]["mode"],tree[name]["git"]] for name in sorted(tree)],ensure_ascii=False,separators=(",",":"))+"\n").encode()
assert digest(canonical)=={k:P["fullTreeCanonical"][k] for k in ("bytes","git","sha256")}
assert {name for name in tree if name.endswith(".swift")}==swift_paths and m["allTrackedSwiftFiles"]==2971
for row in selected:assert tree[row["path"]]=={k:row[k] for k in ("mode","git")}
for row in inputs["requiredIntegratedPaths"]:assert tree[row["path"]]=={k:row[k] for k in ("mode","git")}
assert {name for name in tree if pathlib.PurePosixPath(name).name in (".gitattributes",".gitignore")}==set(inputs["metadataPaths"])
oid_raw=logs[("local-object-inventory","stdout")];assert oid_raw.endswith(b"\n")
oids=oid_raw.decode("ascii").splitlines();assert len(oids)==len(set(oids)) and all(re.fullmatch("[0-9a-f]{40}",x) for x in oids)
required={x["git"] for x in selected}|{inputs["sourceCommit"],inputs["sourceTree"]}
assert required<=set(oids) and len(oids)==m["localObjectCount"] and len(required)==m["requiredLocalObjectCount"]
r["closedCommandEvidence"]={"commands":len(expected_commands),"fullTreeEntries":len(tree),"stageZeroIndexEntries":len(index),"trackedSwiftFiles":len(swift_paths),"requiredLocalObjects":len(required),"reportedLocalObjects":len(oids),"fullTreeCanonical":digest(canonical),"allRawStreamsRehashed":True,"noGitCommandRepeated":True,"localObjectPresenceScope":"Original closed local-object-inventory stdout; observer does not invoke Git or re-interpret pack objects."}


assert m["limits"]["controllerAndFamilyRAMBytes"]==1073741824 and m["limits"]["ownedAggregateNEWBytes"]==536870912
assert m["limits"]["checkedWholeSeconds"]==480 and m["limits"]["providerSeconds"]==540
assert m["maxSampledControllerAndFamilyRSSBytes"]<=1073741824 and m["maximumObservedAllocatedBytes"]+8388608<=536870912
assert m["elapsedSeconds"]<=480
assert m["offlineEnvironmentOverrides"]=={"GIT_ALLOW_PROTOCOL":"","GIT_ATTR_NOSYSTEM":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0","TMPDIR":str(ROOT/"tmp")}
assert m["onlineEnvironmentOverrides"]=={"GH_PROMPT_DISABLED":"1","GIT_ALLOW_PROTOCOL":"https","GIT_ATTR_NOSYSTEM":"1","GIT_TERMINAL_PROMPT":"0","TMPDIR":str(ROOT/"tmp")}
ids={(m["controller"]["pid"],m["controller"]["startTicks"]):m["controller"]}
for x in m["knownProcessIdentities"]:ids[(x["pid"],x["startTicks"])]=x["last"]
for f in m["commands"]:
 x=f["directIdentity"];ids[(x["pid"],x["startTicks"])]=x
actual_ids=[{"pid":pid,"startTicks":ticks,"pgid":v["pgid"],"sid":v["sid"]} for (pid,ticks),v in sorted(ids.items())]
assert actual_ids==P["ownedProcessIdentities"],"original birth/group/session bindings differ"
pg=sorted({x["pgid"] for x in ids.values()});sid=sorted({x["sid"] for x in ids.values()})
r["observedOriginalIdentities"]=[{"pid":a,"startTicks":b,"last":v} for (a,b),v in sorted(ids.items())]
r["originalProcessGroups"]=pg;r["originalSessions"]=sid;r["samples"]=[]
for attempt in range(2):
 rows=[];unresolved=[];namespace=[]
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit() or int(p.name)==os.getpid():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();a=text[text.rfind(")")+2:].split()
   x={"pid":int(p.name),"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19])}
   cmd=(p/"cmdline").read_bytes();text2=(p/"stat").read_text();a2=text2[text2.rfind(")")+2:].split()
   if int(a2[19])!=x["startTicks"]:unresolved.append({"pid":x["pid"],"reason":"birth changed during observation"});continue
   rows.append(x)
   if str(ROOT).encode() in cmd or P["provider"]["requestedFilename"].encode() in cmd:namespace.append(x)
  except (FileNotFoundError,ProcessLookupError):continue
  except (PermissionError,ValueError,IndexError) as e:unresolved.append({"pid":int(p.name),"error":type(e).__name__})
 exact=[x for x in rows if (x["pid"],x["startTicks"]) in ids]
 groups=[x for x in rows if x["pgid"] in pg];sessions=[x for x in rows if x["sid"] in sid]
 sample={"UTC":now(),"exactBirthMatches":exact,"processGroupMatches":groups,"sessionMatches":sessions,"namespaceMatches":namespace,"unresolved":unresolved}
 r["samples"].append(sample)
 assert not exact and not groups and not sessions and not namespace and not unresolved,sample
 if attempt==0:time.sleep(.25)
lock=EVID/"materialization.lock";ls=lock.lstat();assert stat.S_ISREG(ls.st_mode) and not lock.is_symlink() and ls.st_uid==999 and ls.st_nlink==1 and ls.st_size==0
fd=os.open(lock,os.O_RDWR|os.O_NOFOLLOW)
try:
 opened=os.fstat(fd);assert (opened.st_dev,opened.st_ino)==(ls.st_dev,ls.st_ino)
 fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB);fcntl.flock(fd,fcntl.LOCK_UN)
finally:os.close(fd)
assert (lock.lstat().st_dev,lock.lstat().st_ino)==(ls.st_dev,ls.st_ino)
r["ownObservedLock"]={"path":str(lock),"dev":ls.st_dev,"inode":ls.st_ino,"uid":ls.st_uid,"gid":ls.st_gid,"mode":oct(stat.S_IMODE(ls.st_mode)),"bytes":ls.st_size,"availableWithoutCreation":True}

directory_identity(ROOT/"tmp")
r["privateTemporaryEntries"]=sorted(p.name for p in (ROOT/"tmp").iterdir());assert not r["privateTemporaryEntries"]
r["sourceInventoryAfter"]=source_inventory();assert r["sourceInventoryAfter"]==r["sourceInventoryBefore"]
r["gitMetadataAfter"]=git_metadata_observation();assert r["gitMetadataAfter"]==r["gitMetadataBefore"]
assert r["gitMetadataAfter"]["info/sparse-checkout"]["git"]==digest(control_bytes["sparse-patterns.stdin"])["git"]
for name,old in r["tools"].items():
 assert executable_observation(old["path"],old["resolved"],old["sha256"],old["bytes"])==old
for name,old in r["controls"].items():assert read_owned_payload(EVID/name,old["bytes"],physical=old)[1]==old
for row in r["streams"]:assert read_owned_payload(pathlib.Path(row["path"]),row["actual"]["bytes"],physical=row["actual"])[1]==row["actual"]
assert directory_identity(ROOT)==P["root"] and directory_identity(EVID)==P["evidence"]
assert read_owned_payload(RAW,P["raw"]["bytes"],physical=P["raw"])[1]==raw_identity
assert read_owned_payload(DIAGNOSTIC,P["diagnostic"]["bytes"],physical=P["diagnostic"])[1]==diagnostic_identity
r["retainedAllocatedBytesBeforeObserverReceipt"]=allocated(ROOT)
assert r["retainedAllocatedBytesBeforeObserverReceipt"]+P["prospectiveObserver"]["evidenceNEWBytes"]<=536870912,"fresh aggregate plus independent observer allowance exceeds original512MiB bound"
r["freshResourceAccounting"]={"currentAllocatedBytes":r["retainedAllocatedBytesBeforeObserverReceipt"],"observerEvidenceAllowanceBytes":P["prospectiveObserver"]["evidenceNEWBytes"],"observerReceiptCapBytes":RECEIPT_LIMIT,"originalAggregateBoundBytes":536870912,"originalMaximumSampledAllocatedBytes":m["maximumObservedAllocatedBytes"],"originalTerminalBudgetCheckWasNotReached":True,"newAccountingIsIndependent":True}
r["status"]="QUALIFIED_INDEPENDENT_EXACT3103_FULL_INDEX_ALL34_LOGS_AND_RETURN_ORIGINAL_ACQUISITION_REMAINS_FAILED"
r["originalFailurePreserved"]={"status":m["status"],"errors":m["errors"],"receipt":raw_identity,"originalTerminalBudgetFlagMissing":True,"noOriginalReceiptRewrite":True}
r["crossTimeIdentityContract"]={"allocationSeparatedOnlyFor":["Git metadata","closed Git streams"],"allOtherRecordedFieldsExact":True,"sourceAndControlsFullPhysicalIdentityExact":True,"freshBeforeAfterMetadataAndStreamsFullIdentityExact":True,"allocationIsIndependentlyAccountedWithinOriginalAggregateBound":True}
r["futureAuditOrFixtureAdmission"]=False
r["finished"]=now()
r["originalAcquisitionProcessReturn"]={"exactKnownBirthsAbsentTwice":True,"observedGroupsAndSessionsAbsentTwice":True,"namespaceMatchesAbsentTwice":True,"lockAvailableWithoutCreation":True,"retainedFilesNotFreed":True,"observerOwnReturn":"REQUIRES_ROOT_PROVIDER_TERMINAL_OBSERVATION"}
r["productOrTestExecutedByObserver"]=False;r["sourceOrGitFilesWrittenByObserver"]=False
r["originalProviderEphemeralUploadIndependentlyHashed"]=False
r["observationLimits"]=["Selected source files are independently rehashed once against the exact closed receipt; this is a point-in-time observation, not continuous monitoring.","Full tree/index semantics come from the rehashed original closed Git stdout plus fresh binary index/metadata identity continuity. No Git command or object-pack parser is run by this observer.","The original executable observations cover pinned Git and gh binaries, not every installed Git helper.","The provider did not supply an actual ephemeral commandPath; namespace matching uses the authorized unique requested filename plus root and exact recorded births/groups/sessions.","The observer does not qualify future producer execution or ownership/adoption in another workspace."]
body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
assert len(body)<=RECEIPT_LIMIT and len(body)+4096<=P["prospectiveObserver"]["evidenceNEWBytes"]
assert directory_identity(ROOT)==P["root"] and directory_identity(EVID)==P["evidence"]
create(OUT,body);again,physical=read_owned_payload(OUT,len(body),digest(body));assert again==body
print(json.dumps({"receiptPath":str(OUT),"receiptIdentity":physical,"status":r["status"],"sourceFiles":len(r["sourceAfter"]),"sourceBytes":sum(x["bytes"] for x in r["sourceAfter"].values()),"sourceEntries":len(r["sourceInventoryAfter"]),"fullIndexEntries":len(index),"trackedSwiftFiles":len(swift_paths),"closedCommands":len(expected_commands),"closedStreams":len(r["streams"]),"processBirths":len(ids),"processGroups":len(pg),"sessions":len(sid),"observer":r["observer"],"receiptRawPrinted":False},ensure_ascii=False))
