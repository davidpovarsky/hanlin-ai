import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,re
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-validator-publication-one-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";PHASE="original-one-validator-01";RESULT=EVID/(PHASE+".json")
COMMAND_CWD=SRC/"Scripts/SDK/tests"
ROOT_DEVICE=2049;ROOT_INODE=5331971;MATERIALIZATION_GIT='526f0887b8cc04bef11e1328cb46743050fe417c'
if not isinstance(ROOT_DEVICE,int) or not isinstance(ROOT_INODE,int) or not isinstance(MATERIALIZATION_GIT,str) or re.fullmatch(r"[0-9a-f]{40}",MATERIALIZATION_GIT) is None:raise SystemExit("UNBOUND_ORIGINAL_ONE_MATERIALIZATION_NOT_READY")
INPUTS_GIT="4527b47002ff11fe080b2e4c148ca8ca8d5f14dd"
PYTHON=pathlib.Path("/usr/bin/python3")
RAM=268435456;NEW=16777216;ENTRY_RAM=1073741824;DISK_MARGIN=1073741824
WHOLE_SECONDS=50;LOG_LIMIT=1048576;RECEIPT_RESERVE=1048576
OUTPUTS=()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}
def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()
def identity(p):
 s=p.lstat();assert stat.S_ISREG(s.st_mode) and not p.is_symlink()
 return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(p.read_bytes())}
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
def create(p,b):
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(b);f.flush();os.fsync(f.fileno())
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
def procrows():
 out={}
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();right=text.rfind(")");a=text[right+2:].split()
   pid=int(p.name);out[pid]={"pid":pid,"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19]),"rssBytes":int(a[21])*os.sysconf("SC_PAGE_SIZE")}
  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue
 return out
OWN=os.getpid();known={}
def family():
 rows=procrows();ids={OWN}
 changed=True
 while changed:
  changed=False
  for pid,x in rows.items():
   if x["ppid"] in ids and pid not in ids:ids.add(pid);changed=True
 for pid,x in rows.items():
  if (pid,x["startTicks"]) in known:ids.add(pid)
 current=[rows[pid] for pid in ids if pid!=OWN and pid in rows]
 for x in current:known[(x["pid"],x["startTicks"])]=x.copy()
 return current
def reap_adopted(main_pid):
 for x in family():
  if x["ppid"]==OWN and x["pid"]!=main_pid and x["state"]=="Z":
   try:os.waitpid(x["pid"],os.WNOHANG)
   except (ChildProcessError,ProcessLookupError):pass
def signal_owned(sig):
 rows=procrows()
 for x in family():
  current=rows.get(x["pid"])
  if current and current["startTicks"]==x["startTicks"] and current["pid"]!=OWN:
   try:os.kill(current["pid"],sig)
   except ProcessLookupError:pass
def process_memory():
 return int(next(x.split()[1] for x in pathlib.Path("/proc/self/status").read_text().splitlines() if x.startswith("VmRSS:")))*1024
def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}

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
def source_inventory():
 rows=[]
 for parent,dirs,files in os.walk(SRC,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<512,"selected source membership cap512"
   p=pathlib.Path(parent)/name;s=p.lstat()
   rows.append({"path":p.relative_to(SRC).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","uid":s.st_uid,"nlink":s.st_nlink,"symlink":stat.S_ISLNK(s.st_mode)})
 return sorted(rows,key=lambda x:x["path"])
def receipt_parent_is_owned():
 try:
  if not root_created:return False
  for path,key in ((ROOT,"rootIdentity"),(EVID,"evidenceIdentity")):
   value=r.get(key)
   if value is None:return False
   observed=path.lstat()
   if not stat.S_ISDIR(observed.st_mode) or path.is_symlink() or path.resolve()!=path:return False
   if {"dev":observed.st_dev,"inode":observed.st_ino,"uid":observed.st_uid,"gid":observed.st_gid,"mode":oct(stat.S_IMODE(observed.st_mode))}!=value:return False
  return True
 except OSError:return False
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==os.geteuid()==999 and sys.version_info>=(3,10)
assert pathlib.Path(sys.executable).resolve()==PYTHON.resolve() and os.access(PYTHON,os.X_OK)
root_identity=directory_identity(ROOT);evidence_identity=directory_identity(EVID)
assert (root_identity["dev"],root_identity["inode"])==(ROOT_DEVICE,ROOT_INODE)
assert not os.path.lexists(RESULT) and not os.path.lexists(EVID/(PHASE+".lock"))
iraw,input_identity=read_owned_payload(EVID/"EXECUTION-INPUTS.json",1048576)
mraw,materialization_identity=read_owned_payload(EVID/"materialization.json",1048576)
assert digest(iraw)["git"]==INPUTS_GIT and digest(mraw)["git"]==MATERIALIZATION_GIT
inputs=json.loads(iraw);m=json.loads(mraw)
assert inputs["root"]==str(ROOT) and len(inputs["sourceFiles"])==11 and len({x["path"] for x in inputs["sourceFiles"]})==11
assert sum(x["bytes"] for x in inputs["sourceFiles"])==664665 and all(x["gitMode"]=="100644" for x in inputs["sourceFiles"])
assert inputs["totals"]=={"files":11,"logicalBytes":664665,"sourceEntries":21,"retainedCopies":9,"retainedCopyBytes":460703,"gitBodies":2,"gitBytes":203962}
assert inputs["sourceBasis"]["actualReceivingCommit"]=="60507b10d2c8205d8ec32a9753d908ebc37d618b" and inputs["sourceBasis"]["actualReceivingTree"]=="1656c2ead0c5fddac0d3c35ad671cb1edad2d46b"
assert m["status"]=="MATERIALIZED_EXACT11_ORIGINAL_ONE_NOT_RUN" and m["sourceRoot"]==str(SRC)
assert m["inputsGit"]==INPUTS_GIT and m["sourceBasis"]==inputs["sourceBasis"] and m["retainedCopiesExact"] and m["gitBodiesExact"]
assert m["rootIdentity"]==root_identity and m["evidenceIdentity"]==evidence_identity
assert len(m["files"])==11 and {x["path"] for x in m["files"]}=={x["path"] for x in inputs["sourceFiles"]}
for row in m["files"]:
 p=SRC/row["path"];assert p.lstat().st_nlink==1
 for parent in [p.parent,*p.parent.parents]:
  if parent==ROOT.parent:break
  directory_identity(parent)
before={x["path"]:bounded_identity(SRC/x["path"],x["actual"]["bytes"]) for x in m["files"]}
assert all(before[x["path"]]==x["actual"] and before[x["path"]]["uid"]==999 and before[x["path"]]["mode"]=="0o600" for x in m["files"])
assert all({k:before[x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
assert before["Scripts/SDK/tests/test_system_extension_targets.py"]["git"]=="c40ec3862b79c61d215af7c7f2c6a3435febc7f0"
assert before["AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift"]["git"]=="6a461028a26706e67961a235f4c4cc7678762e39"
expected_members={**{path:"directory" for path in inputs["sourceDirectories"] if path},**{x["path"]:"file" for x in inputs["sourceFiles"]}}
assert len(expected_members)==21
source_members_before=source_inventory()
assert {x["path"]:x["kind"] for x in source_members_before}==expected_members and all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in source_members_before)
for parent in [SRC,*SRC.parents]:assert not os.path.lexists(parent/".git")
for key in inputs["environmentRefusals"]:
 assert not os.environ.get(key),"unqualified ambient override: "+key
env=os.environ.copy()
explicit={"TMPDIR":str(ROOT/"tmp"),"PYTHONDONTWRITEBYTECODE":"1","PYTHONUTF8":"1"}
env.update(explicit)
assert env.get("HOME")==os.environ.get("HOME")
assert m["pythonBefore"]==m["pythonAfter"]
py=m["pythonBefore"];assert py["path"]==str(PYTHON)
python_before=executable_observation(PYTHON,py["resolved"],py["sha256"],py["bytes"])
assert python_before==py,"selected Python differs from actual materialization"
assert inputs["originalTest"]["argv"]==["/usr/bin/python3","-B","-m","unittest","-v","test_system_extension_targets.SystemExtensionTargetsTests.test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps"] and inputs["originalTest"]["cwdRelative"]=="Scripts/SDK/tests"
assert inputs["originalTest"]["expectedMethodNames"]==["test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps"] and inputs["originalTest"]["expectedTests"]==1
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)
assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN and start_alloc+RECEIPT_RESERVE<=NEW
directory_identity(ROOT/"tmp");assert not any((ROOT/"tmp").iterdir()),"private Python tmp is not empty"
assert not os.path.lexists(SRC/".build") and not os.path.lexists(SRC/".swiftpm")
assert process_memory()<=RAM,"controller RSS exceeds separately proposed budget"
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600);fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB)
root_created=True
r={"schema":"hanlin-original-one-validator-execution.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"sourceBasis":inputs["sourceBasis"],"actualProductReceivingCommit":inputs["sourceBasis"]["actualReceivingCommit"],"correctedFixtureCandidateOnly":True,"sourceRoot":str(SRC),"rootIdentity":root_identity,"evidenceIdentity":evidence_identity,"materialization":digest(mraw),"inputRecord":digest(iraw),"explicitEnvironment":explicit,"HOMEUnmodified":True,"before":before,"expectedOriginalMethodNames":inputs["originalTest"]["expectedMethodNames"],"testOutcome":"PENDING_FULL_RAW_UNITTEST_LOG_REVIEW","automaticBaselineExecution":False,"ninePriorCasesReplayed":False,"retainedSourceRootsAccessedByExecution":False,"pythonBefore":python_before,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},"forecast":{"RAMBytes":RAM,"aggregateOwnedBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN},"limits":{"prospectiveWholeSeconds":WHOLE_SECONDS,"hardWholeDeadline":False,"observedControllerAndFamilyRSSAbortBytes":RAM,"observedAggregateNamespaceAbortBytes":NEW,"kernelHardQuota":False,"sampledNotContinuousPeak":True,"sampledRSSIncludesController":True,"originalMethodInternalTimeoutSeconds":None,"newOuterCommandsSeconds":[30],"mergedLogCapBytes":LOG_LIMIT,"receiptReserveAndCapBytes":RECEIPT_RESERVE},"commands":[],"errors":[],"aborted":False,"maxSampledControllerAndFamilyRSSBytes":0,"maximumObservedAllocatedBytes":start_alloc,"knownReadBoundary":"Original Python source-contract method only. Genuine interpreter and standard library are used; normal startup is not an OS sandbox. No selected-method Swift/Git/network/AppGroup/source-write operation is reached. No other test method is selected."}
proc=None;wall_start=time.monotonic()
def observe_source():
 return {p:bounded_identity(SRC/p,before[p]["bytes"]+1048576 if p in OUTPUTS else before[p]["bytes"]) for p in before}
def source_preserved(after):
 return all(after[p]==before[p] for p in before if p not in OUTPUTS)
def log_capture(p,closed):
 s=p.lstat()
 if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>LOG_LIMIT or not closed:
  return {"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":s.st_size}
 data=bounded_identity(p,LOG_LIMIT)
 return {"capture":"COMPLETE_STABLE" if "git" in data else "INCOMPLETE_RETAINED",**data}
def run_command(label,argv,seconds):
 global proc
 proc=None
 logpath=EVID/(PHASE+"-"+label+".log")
 command={"label":label,"argv":argv,"cwd":str(COMMAND_CWD),"outerSeconds":seconds,"started":now(),"logPath":str(logpath),"returncode":None}
 r["commands"].append(command);t0=time.monotonic()
 fd=os.open(logpath,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb",buffering=0) as log:
  proc=subprocess.Popen(argv,cwd=COMMAND_CWD,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  command["directPID"]=proc.pid;last_disk=0
  while True:
   members=family();rss=process_memory()+sum(x["rssBytes"] for x in members)
   r["maxSampledControllerAndFamilyRSSBytes"]=max(r["maxSampledControllerAndFamilyRSSBytes"],rss);elapsed=time.monotonic()-t0
   if elapsed-last_disk>=2 or last_disk==0:
    used=allocated(ROOT);last_disk=elapsed;r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used)
    if used+RECEIPT_RESERVE>NEW:raise RuntimeError("owned aggregate namespace plus receipt reserve exceeded")
   if rss>RAM:raise RuntimeError("owned controller plus descendant RSS observation exceeded")
   if logpath.stat().st_size>LOG_LIMIT:raise RuntimeError("merged log exceeds1MiB")
   if elapsed>seconds:raise TimeoutError(label+" outer command limit exceeded")
   if time.monotonic()-wall_start>WHOLE_SECONDS-20:raise TimeoutError("prospective whole decision bound reached")
   rc=proc.poll();reap_adopted(proc.pid)
   if rc is not None:command["returncode"]=rc;break
   time.sleep(.2)
  drain_deadline=min(wall_start+WHOLE_SECONDS-15,time.monotonic()+5)
  while time.monotonic()<drain_deadline:
   reap_adopted(proc.pid)
   if not family():break
   time.sleep(.2)
  samples=[]
  for _ in range(2):
   reap_adopted(proc.pid);members=family();samples.append({"at":now(),"members":members});time.sleep(.2)
  command["returnSamples"]=samples
  if any(x["members"] for x in samples) or family():raise RuntimeError(label+" returned with remaining owned descendants")
  command["log"]=log_capture(logpath,True);command["finished"]=now();command["elapsedSeconds"]=time.monotonic()-t0
  if command["log"].get("capture")!="COMPLETE_STABLE":raise RuntimeError(label+" log custody incomplete")
  if command["returncode"]!=0:raise RuntimeError(label+" original command returned nonzero")
 return command
try:
 run_command("original-one",["/usr/bin/python3","-B","-m","unittest","-v","test_system_extension_targets.SystemExtensionTargetsTests.test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps"],30)
 checked=observe_source();r["afterCommand"]=checked
 assert checked==before,"original selected method modified a declared source identity"
 current_members=source_inventory()
 assert all((SRC/p).lstat().st_nlink==1 for p in before) and current_members==source_members_before,"original eleven-file namespace changed"
 r["originalCommandPreservedAll11Identities"]=True
 r["status"]="ORIGINAL_ONE_COMMAND_RETURNED_ZERO_FINAL_CUSTODY_AND_LOG_REVIEW_PENDING"
except BaseException as exc:
 r["aborted"]=True;r["errors"].append(type(exc).__name__+": "+str(exc))
 if proc is not None:
  signal_owned(signal.SIGTERM);stop=time.monotonic()+5
  while time.monotonic()<stop:
   proc.poll();reap_adopted(proc.pid)
   if not family():break
   time.sleep(.2)
  if family():
   signal_owned(signal.SIGKILL);stop=time.monotonic()+5
   while time.monotonic()<stop:
    proc.poll();reap_adopted(proc.pid)
    if not family():break
    time.sleep(.2)
  try:r["lastDirectReturncode"]=proc.wait(timeout=1)
  except subprocess.TimeoutExpired:r["errors"].append("direct child did not return")
finally:
 def error(stage,exc):r["errors"].append(stage+": "+type(exc).__name__+": "+str(exc))
 r["ownLockReleased"]=False;r["lockDescriptorClosed"]=False;r["wholeFamilyCurrentlyAbsent"]=False
 try:
  try:
   samples=[]
   for _ in range(2):
    if proc is not None:reap_adopted(proc.pid)
    samples.append({"at":now(),"members":family(),"phase":"POST_COMMAND_OR_ABORT_CLEANUP"});time.sleep(.2)
   r["finalDescendantReturnSamples"]=samples;r["remainingOwnedDescendants"]=family()
   r["wholeFamilyCurrentlyAbsent"]=not r["remainingOwnedDescendants"] and all(not x["members"] for x in samples)
   if not r["wholeFamilyCurrentlyAbsent"]:r["errors"].append("owned descendants not proven absent")
  except BaseException as exc:error("final process",exc)
  try:
   r["after"]=observe_source();r["all11OriginalInputsPreserved"]=source_preserved(r["after"]) and all((SRC/p).lstat().st_nlink==1 for p in before)
   r["sourceInventoryAfter"]=source_inventory();r["all21SourceEntriesPreserved"]=r["sourceInventoryAfter"]==source_members_before
   if not r["all11OriginalInputsPreserved"] or not r["all21SourceEntriesPreserved"]:r["errors"].append("original input or namespace custody incomplete")
   control_before={"EXECUTION-INPUTS.json":input_identity,"materialization.json":materialization_identity}
   r["controlFilesAfter"]={name:read_owned_payload(EVID/name,old["bytes"],physical=old)[1] for name,old in control_before.items()}
   r["controlFilesPreserved"]=r["controlFilesAfter"]==control_before
   tmp_entries=sorted(p.name for p in (ROOT/"tmp").iterdir());assert len(tmp_entries)<=32,"bounded private tmp observation exceeded"
   r["tmpEntriesAfter"]=tmp_entries;r["tmpEmptyAfter"]=not tmp_entries
   if tmp_entries:r["errors"].append("unexpected selected-method temporary output retained")
   r["residueDeletedByController"]=False;r["finalOutputs"]={}
  except BaseException as exc:error("final bounded source",exc)
  try:
   r["pythonAfter"]=executable_observation(PYTHON,python_before["resolved"],python_before["sha256"],python_before["bytes"])
   r["selectedPythonPreserved"]=r["pythonAfter"]==python_before
   if not r["selectedPythonPreserved"]:r["errors"].append("selected Python identity changed")
  except BaseException as exc:error("final tool",exc)
  try:
   for command in r["commands"]:
    command["finalLog"]=log_capture(pathlib.Path(command["logPath"]),r["wholeFamilyCurrentlyAbsent"])
    if command["finalLog"].get("capture")!="COMPLETE_STABLE":r["errors"].append("final log not fully captured:"+command["label"])
   r["allocatedBytesBeforeReceipt"]=allocated(ROOT);r["childrenMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
   r["receiptAllocationReserveBytes"]=RECEIPT_RESERVE
   if r["allocatedBytesBeforeReceipt"]+RECEIPT_RESERVE>NEW:r["errors"].append("terminal aggregate namespace plus1MiB receipt reserve exceeds16MiB bound")
   final_rss=process_memory()+sum(x["rssBytes"] for x in family());r["maxSampledControllerAndFamilyRSSBytes"]=max(r["maxSampledControllerAndFamilyRSSBytes"],final_rss)
   if final_rss>RAM:r["errors"].append("final controller plus family RSS exceeds256MiB")
  except BaseException as exc:error("final log/resources",exc)
 finally:
  try:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:error("unlock",exc)
  finally:
   try:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:error("close lock",exc)
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-wall_start;r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 passed=not r["aborted"] and not r["errors"] and len(r["commands"])==1 and all(x["returncode"]==0 for x in r["commands"]) and r.get("originalCommandPreservedAll11Identities") and r["wholeFamilyCurrentlyAbsent"] and r.get("all11OriginalInputsPreserved") and r.get("all21SourceEntriesPreserved") and r.get("controlFilesPreserved") and r.get("selectedPythonPreserved") and r.get("tmpEmptyAfter") and r["ownLockReleased"] and r["lockDescriptorClosed"] and receipt_parent_is_owned()
 r["status"]="ORIGINAL_ONE_COMMAND_AND_CUSTODY_COMPLETE_UNITTEST_LOG_REVIEW_PENDING" if passed else "ORIGINAL_ONE_COMMAND_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():
  print(json.dumps({"status":"FAILED_RECEIPT_SIZE_OR_NAMESPACE_CUSTODY_NOT_WRITTEN","receiptPath":str(RESULT),"fullRecordIdentity":digest(body),"completeReceiptSaved":False,"sourceRoot":str(SRC),"controller":r["controller"],"knownIdentityCount":len(r["knownProcessIdentities"]),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"originalSourcesOutputsAndLogsRetained":True,"noPASSOrCapacityReturn":True},ensure_ascii=False))
  raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"commands":[{"label":x["label"],"returncode":x["returncode"],"elapsedSeconds":x.get("elapsedSeconds"),"log":x.get("finalLog")} for x in r["commands"]],"outputs":r.get("finalOutputs"),"elapsedSeconds":r["elapsedSeconds"],"maxSampledControllerAndFamilyRSSBytes":r["maxSampledControllerAndFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"errors":r["errors"]},ensure_ascii=False))
if not passed:raise SystemExit(1)
