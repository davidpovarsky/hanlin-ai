import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,re
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";PHASE="original-ten-tests-01";RESULT=EVID/(PHASE+".json")
ROOT_DEVICE=2049;ROOT_INODE=5330216;MATERIALIZATION_GIT='2e389574ebf1f46745ae580398227ef6745ad49b'
if not isinstance(ROOT_DEVICE,int) or not isinstance(ROOT_INODE,int) or not isinstance(MATERIALIZATION_GIT,str) or re.fullmatch(r"[0-9a-f]{40}",MATERIALIZATION_GIT) is None:raise SystemExit("UNBOUND_ORIGINAL_TEN_MATERIALIZATION_NOT_READY")
INPUTS_GIT="f99e7354dc767a3104a0a93e7399fab856cf912d";RECEIVING_JOIN_GIT="4734fba8384d3084142c876fc75fc4755245c477"
ACTUAL_SOURCE_COMMIT="860264fc9331cd5cad4a6b785cb6c3d53f3d1dbc";ACTUAL_SOURCE_TREE="4cbd8683b8e8731693ca6e50e2a6e3f60f4f6ad0"
TOOLROOT=pathlib.Path("/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04")
BIN=TOOLROOT/"usr/bin"
RAM=2147483648;NEW=2147483648;ENTRY_RAM=10737418240;DISK_MARGIN=4294967296
WHOLE_SECONDS=400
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
def app_source_inventory():
 paths=[];seen=0
 for p in (SRC/"AI_HLY").rglob("*"):
  seen+=1;assert seen<=1024,"bounded AI_HLY path discovery exceeded"
  assert not p.is_symlink(),"AI_HLY symlink is not an original fixture input"
  if p.is_file() and p.suffix in {".swift",".mm",".m",".h",".hpp"} and p.name!="AI_HLY.swift":
   assert p.lstat().st_nlink==1 and p.lstat().st_uid==999
   paths.append(p.relative_to(SRC/"AI_HLY").as_posix());assert len(paths)<=775
 return sorted(paths)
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
assert os.getuid()==os.geteuid()==999
root_identity=directory_identity(ROOT);evidence_identity=directory_identity(EVID)
assert (root_identity["dev"],root_identity["inode"])==(ROOT_DEVICE,ROOT_INODE)
assert not os.path.lexists(RESULT) and not os.path.lexists(EVID/(PHASE+".lock"))
iraw,input_identity=read_owned_payload(EVID/"EXECUTION-INPUTS.json",1048576)
jraw,join_identity=read_owned_payload(EVID/"RECEIVING-860.json",1048576)
mraw,materialization_identity=read_owned_payload(EVID/"materialization.json",8388608)
assert digest(iraw)["git"]==INPUTS_GIT and digest(jraw)["git"]==RECEIVING_JOIN_GIT and digest(mraw)["git"]==MATERIALIZATION_GIT
inputs=json.loads(iraw);join=json.loads(jraw);m=json.loads(mraw)
assert inputs["root"]==str(ROOT) and len(inputs["sourceFiles"])==811 and len({x["path"] for x in inputs["sourceFiles"]})==811
assert sum(x["bytes"] for x in inputs["sourceFiles"])==10472340 and all(x["gitMode"]=="100644" for x in inputs["sourceFiles"])
assert join["actual"]["commit"]==ACTUAL_SOURCE_COMMIT and join["actual"]["tree"]==ACTUAL_SOURCE_TREE and join["frozenInputs"]==INPUTS_GIT and join["selectedFiles"]==811 and join["selectedLogicalBytes"]==10472340
assert m["status"]=="MATERIALIZED_EXACT811_ORIGINAL_TEN_NOT_RUN" and m["sourceRoot"]==str(SRC)
assert m["sourceCommit"]==ACTUAL_SOURCE_COMMIT and m["sourceTree"]==ACTUAL_SOURCE_TREE and m["inputsGit"]==INPUTS_GIT and m["receivingBindingGit"]==RECEIVING_JOIN_GIT
assert m["rootIdentity"]==root_identity and m["evidenceIdentity"]==evidence_identity
assert len(m["files"])==811 and {x["path"] for x in m["files"]}=={x["path"] for x in inputs["sourceFiles"]}
for row in m["files"]:
 p=SRC/row["path"];assert p.lstat().st_nlink==1
 for parent in [p.parent,*p.parent.parents]:
  if parent==ROOT.parent:break
  directory_identity(parent)
before={x["path"]:bounded_identity(SRC/x["path"],x["actual"]["bytes"]) for x in m["files"]}
assert all(before[x["path"]]==x["actual"] and before[x["path"]]["uid"]==999 and before[x["path"]]["mode"]=="0o600" for x in m["files"])
assert all({k:before[x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
assert before["Scripts/CI/IntegrationValidation/project_graph.py"]["git"]=="4c9f175b12098eb488ec23968073a28d89072d9c"
assert before["Scripts/SDK/tests/test_system_extension_targets.py"]["git"]=="a1b9359d07bc299bd1100ae6eff1eb7f7aa99bc2"
assert before["Package.swift"]["git"]=="6db48c23d6799f833f97e76697d43a293d283052"
assert before["AI_HLY.xcodeproj/project.pbxproj"]["git"]=="f8b85a27b995bd8aebd2560f95725a25cd4195bc"
expected_ai=sorted(pathlib.PurePosixPath(x["path"]).relative_to("AI_HLY").as_posix() for x in inputs["sourceFiles"] if x["path"].startswith("AI_HLY/") and pathlib.PurePosixPath(x["path"]).suffix in {".swift",".mm",".m",".h",".hpp"} and pathlib.PurePosixPath(x["path"]).name!="AI_HLY.swift")
assert len(expected_ai)==775 and hashlib.sha256((json.dumps(expected_ai,ensure_ascii=False,separators=(",",":"))+"\n").encode()).hexdigest()==inputs["expectedAIDiscovery"]["canonicalPathsSHA256"]
assert app_source_inventory()==expected_ai
for parent in [SRC,*SRC.parents]:assert not os.path.lexists(parent/".git")
for key in [*inputs["environmentRefusals"],"PYTHONOPTIMIZE"]:
 assert not os.environ.get(key),"unqualified ambient override: "+key
env=os.environ.copy()
explicit={"PATH":str(BIN)+os.pathsep+env["PATH"],"XDG_CACHE_HOME":str(ROOT/"cache/xdg"),"XDG_CONFIG_HOME":str(ROOT/"config/xdg"),"SWIFTPM_MODULECACHE_OVERRIDE":str(ROOT/"cache/swift-modules"),"CLANG_MODULE_CACHE_PATH":str(ROOT/"cache/clang-modules"),"TMPDIR":str(ROOT/"tmp"),"PYTHONDONTWRITEBYTECODE":"1","PYTHONUTF8":"1"}
env.update(explicit)
assert pathlib.Path(shutil.which("swift",path=env["PATH"]))==BIN/"swift"
tool_before=[]
for name in ["swift","swiftc","swift-driver","swift-package","swift-frontend"]:
 p=BIN/name;s=p.lstat();resolved=p.resolve(strict=True);z=resolved.stat()
 assert TOOLROOT in resolved.parents and s.st_uid==999 and z.st_uid==999 and stat.S_ISREG(z.st_mode) and os.access(p,os.X_OK)
 tool_before.append({"name":name,"path":str(p),"link":os.readlink(p) if p.is_symlink() else None,"resolved":str(resolved),"dev":s.st_dev,"inode":s.st_ino,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"mode":oct(stat.S_IMODE(s.st_mode)),"resolvedBytes":z.st_size,"resolvedSHA256":filehash(resolved)})
assert tool_before==inputs["swift"]["selectedTools"],"selected Swift633 tools differ from actual accepted project phase"
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)
assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
for rel in ["cache","config","tmp","cache/xdg","config/xdg","cache/swift-modules","cache/clang-modules"]:
 p=ROOT/rel;s=p.lstat();assert stat.S_ISDIR(s.st_mode) and s.st_uid==999 and not p.is_symlink() and ROOT in p.resolve().parents
for rel in ["cache/xdg","config/xdg","cache/swift-modules","cache/clang-modules","tmp"]:assert not any((ROOT/rel).iterdir()),"fresh execution cache or tmp is not empty"
assert not os.path.lexists(SRC/".build") and not os.path.lexists(SRC/".swiftpm")
assert env.get("HOME")==os.environ.get("HOME")
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600);fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB)
root_created=True
r={"schema":"hanlin-original-ten-validator-execution.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"sourceCommit":ACTUAL_SOURCE_COMMIT,"sourceTree":ACTUAL_SOURCE_TREE,"sourceRoot":str(SRC),"rootIdentity":root_identity,"evidenceIdentity":evidence_identity,"materialization":digest(mraw),"inputRecord":digest(iraw),"receivingJoin":digest(jraw),"explicitEnvironment":explicit,"HOMEUnmodified":True,"environmentSource":"1d862e14adbbbb5fa45ead318feb82cd3341a813","originalSourcePeer":"efead31775ac40c6e923383b7cc62cd7156a841a","actualSwiftVersionFromAcceptedPrior":inputs["swift"]["actualVersionFromAcceptedPrior"],"before":before,"expectedOriginalMethodNames":inputs["originalTest"]["expectedMethodNamesInUnittestDefaultOrder"],"testOutcome":"PENDING_FULL_RAW_UNITTEST_LOG_REVIEW","automaticBaselineExecution":False,"retainedSourceRootsAccessedByExecution":False,"toolsBefore":tool_before,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},"forecast":{"RAMBytes":RAM,"NEWBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN},"limits":{"prospectiveWholeSeconds":WHOLE_SECONDS,"hardWholeDeadline":False,"observedFamilyRSSAbortBytes":RAM,"observedNamespaceNEWAbortBytes":NEW,"kernelHardQuota":False,"sampledNotContinuousPeak":True,"sampledFamilyRSSExcludesController":True,"originalSwiftChildTimeoutSeconds":120,"newOuterCommandsSeconds":[180]},"commands":[],"errors":[],"aborted":False,"maxSampledFamilyRSSBytes":0,"maximumObservedAllocatedBytes":start_alloc,"knownReadBoundary":"SwiftPM may read unchanged HOME .netrc; Linux sandbox is pass-through; no OS-level network/write isolation claimed; original source/.build and .swiftpm scratch are accounted outputs"}
proc=None;wall_start=time.monotonic()
def observe_source():
 return {p:bounded_identity(SRC/p,before[p]["bytes"]+1048576 if p in OUTPUTS else before[p]["bytes"]) for p in before}
def source_preserved(after):
 return all(after[p]==before[p] for p in before if p not in OUTPUTS)
def log_capture(p,closed):
 s=p.lstat()
 if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>16777216 or not closed:
  return {"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":s.st_size}
 data=bounded_identity(p,16777216)
 return {"capture":"COMPLETE_STABLE" if "git" in data else "INCOMPLETE_RETAINED",**data}
def run_command(label,argv,seconds):
 global proc
 proc=None
 logpath=EVID/(PHASE+"-"+label+".log")
 command={"label":label,"argv":argv,"cwd":str(SRC),"outerSeconds":seconds,"started":now(),"logPath":str(logpath),"returncode":None}
 r["commands"].append(command);t0=time.monotonic()
 fd=os.open(logpath,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb",buffering=0) as log:
  proc=subprocess.Popen(argv,cwd=SRC,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  command["directPID"]=proc.pid;last_disk=0
  while True:
   members=family();rss=sum(x["rssBytes"] for x in members)
   r["maxSampledFamilyRSSBytes"]=max(r["maxSampledFamilyRSSBytes"],rss);elapsed=time.monotonic()-t0
   if elapsed-last_disk>=2 or last_disk==0:
    used=allocated(ROOT);last_disk=elapsed;r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used)
    if used-start_alloc>NEW:raise RuntimeError("owned namespace NEW observation exceeded")
   if rss>RAM:raise RuntimeError("owned descendant RSS observation exceeded")
   if logpath.stat().st_size>16777216:raise RuntimeError("merged log exceeds16MiB")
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
 run_command("original-ten",["/usr/bin/python3","-B","-m","unittest","discover","-s","Scripts/SDK/tests","-p","test_system_extension_targets.py","-v"],180)
 checked=observe_source();r["afterCommand"]=checked
 assert checked==before,"original ten-test command modified a declared source identity"
 assert all((SRC/p).lstat().st_nlink==1 for p in before) and app_source_inventory()==expected_ai,"original AI_HLY discovery or regular-file membership changed"
 r["originalCommandPreservedAll811Identities"]=True
 r["status"]="ORIGINAL_TEN_COMMAND_RETURNED_ZERO_FINAL_CUSTODY_AND_LOG_REVIEW_PENDING"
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
   r["after"]=observe_source();r["all811OriginalInputsPreserved"]=source_preserved(r["after"]) and all((SRC/p).lstat().st_nlink==1 for p in before)
   r["actualAIDiscoveryAfter"]=app_source_inventory();r["all775DiscoveryPathsPreserved"]=r["actualAIDiscoveryAfter"]==expected_ai
   if not r["all811OriginalInputsPreserved"] or not r["all775DiscoveryPathsPreserved"]:r["errors"].append("original input or discovery custody incomplete")
   control_before={"EXECUTION-INPUTS.json":input_identity,"RECEIVING-860.json":join_identity,"materialization.json":materialization_identity}
   r["controlFilesAfter"]={name:read_owned_payload(EVID/name,old["bytes"],physical=old)[1] for name,old in control_before.items()}
   r["controlFilesPreserved"]=r["controlFilesAfter"]==control_before
   r["finalOutputs"]={}
  except BaseException as exc:error("final bounded source",exc)
  try:
   tool_after=[]
   for old in tool_before:
    p=pathlib.Path(old["path"]);s=p.lstat();resolved=p.resolve(strict=True);z=resolved.stat()
    tool_after.append({"name":old["name"],"path":str(p),"link":os.readlink(p) if p.is_symlink() else None,"resolved":str(resolved),"dev":s.st_dev,"inode":s.st_ino,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"mode":oct(stat.S_IMODE(s.st_mode)),"resolvedBytes":z.st_size,"resolvedSHA256":filehash(resolved)})
   r["toolsAfter"]=tool_after;r["selectedToolsPreserved"]=tool_after==tool_before
   if not r["selectedToolsPreserved"]:r["errors"].append("selected tool identities changed")
  except BaseException as exc:error("final tool",exc)
  try:
   for command in r["commands"]:
    command["finalLog"]=log_capture(pathlib.Path(command["logPath"]),r["wholeFamilyCurrentlyAbsent"])
    if command["finalLog"].get("capture")!="COMPLETE_STABLE":r["errors"].append("final log not fully captured:"+command["label"])
   r["allocatedBytesBeforeReceipt"]=allocated(ROOT);r["childrenMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
   r["receiptAllocationReserveBytes"]=8388608
   if r["allocatedBytesBeforeReceipt"]-start_alloc+8388608>NEW:r["errors"].append("terminal namespace NEW plus8MiB receipt reserve exceeds unchanged2GiB bound")
  except BaseException as exc:error("final log/resources",exc)
 finally:
  try:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:error("unlock",exc)
  finally:
   try:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:error("close lock",exc)
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-wall_start;r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 passed=not r["aborted"] and not r["errors"] and len(r["commands"])==1 and all(x["returncode"]==0 for x in r["commands"]) and r.get("originalCommandPreservedAll811Identities") and r["wholeFamilyCurrentlyAbsent"] and r.get("all811OriginalInputsPreserved") and r.get("all775DiscoveryPathsPreserved") and r.get("controlFilesPreserved") and r.get("selectedToolsPreserved") and r["ownLockReleased"] and r["lockDescriptorClosed"] and receipt_parent_is_owned()
 r["status"]="ORIGINAL_TEN_COMMAND_AND_CUSTODY_COMPLETE_UNITTEST_LOG_REVIEW_PENDING" if passed else "ORIGINAL_TEN_COMMAND_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>8388608 or not receipt_parent_is_owned():
  print(json.dumps({"status":"FAILED_RECEIPT_SIZE_OR_NAMESPACE_CUSTODY_NOT_WRITTEN","receiptPath":str(RESULT),"fullRecordIdentity":digest(body),"completeReceiptSaved":False,"sourceRoot":str(SRC),"controller":r["controller"],"knownIdentityCount":len(r["knownProcessIdentities"]),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"originalSourcesOutputsAndLogsRetained":True,"noPASSOrCapacityReturn":True},ensure_ascii=False))
  raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"commands":[{"label":x["label"],"returncode":x["returncode"],"elapsedSeconds":x.get("elapsedSeconds"),"log":x.get("finalLog")} for x in r["commands"]],"outputs":r.get("finalOutputs"),"elapsedSeconds":r["elapsedSeconds"],"maxSampledFamilyRSSBytes":r["maxSampledFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"errors":r["errors"]},ensure_ascii=False))
if not passed:raise SystemExit(1)
