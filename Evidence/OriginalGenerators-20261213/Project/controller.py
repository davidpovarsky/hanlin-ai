import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,re
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-manifest-original65-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";PHASE="project-generation-check-01";RESULT=EVID/(PHASE+".json")
MATERIALIZATION_GIT="c4e7582dfa4427136eb2ba256080fad51ffa2bdc"
if not isinstance(MATERIALIZATION_GIT,str) or re.fullmatch(r"[0-9a-f]{40}",MATERIALIZATION_GIT) is None:raise SystemExit("UNBOUND_PROJECT_MATERIALIZATION_NOT_READY")
TOOLROOT=pathlib.Path("/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04")
BIN=TOOLROOT/"usr/bin"
RAM=2147483648;NEW=2147483648;ENTRY_RAM=10737418240;DISK_MARGIN=4294967296
WHOLE_SECONDS=400
OUTPUTS=("AI_HLY.xcodeproj/project.pbxproj",)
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
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==999 and ROOT.lstat().st_uid==999 and not ROOT.is_symlink()
assert not RESULT.exists() and not (EVID/(PHASE+".lock")).exists()
mraw=(EVID/"project-materialization-01.json").read_bytes()
assert digest(mraw)["git"]==MATERIALIZATION_GIT
m=json.loads(mraw);assert len(m["files"])==851 and len({x["path"] for x in m["files"]})==851
assert m["sourceCommit"]=="0c7e2eaef37f6e3e675a5fc0a8ae063812433885" and m["sourceTree"]=="1204ff24d1e8c0cb53932a64358f2c466e92b22b" and m["sourceRoot"]==str(SRC)
prior_raw=(EVID/"generation-check-01.json").read_bytes()
assert digest(prior_raw)=={"bytes":1588747,"git":"3bfce3fd097d701d269877569a75534a8681ef0d","sha256":"aae68f7638d411ee12c8c3e763370e6e29342e4cef08ffc516047151dd757254"}
prior=json.loads(prior_raw)
for row in m["files"]:
 p=SRC/row["path"]
 for parent in [p.parent,*p.parent.parents]:
  if parent==ROOT.parent:break
  assert not parent.is_symlink() and parent.lstat().st_uid==999
before={x["path"]:bounded_identity(SRC/x["path"],x["actual"]["bytes"]) for x in m["files"]}
assert all(before[x["path"]]==x["actual"] and before[x["path"]]["uid"]==999 for x in m["files"])
assert len([p for p in before if p not in OUTPUTS])==850
assert before["Scripts/SDK/update_project.py"]["git"]=="47db0d76467d53c62b8ba96d6d4decc3f5aeaf03"
assert before["Package.swift"]["git"]=="6db48c23d6799f833f97e76697d43a293d283052"
assert before["docs/agent-sdk/unified-package-manifest.json"]["git"]=="95e8ce9e64906b1ca021c792e4febdf0afe46cc3"
assert before["AI_HLY.xcodeproj/project.pbxproj"]["git"]=="72382449951b894235b33df3b2c301bdce6b76ee"
for parent in [SRC,*SRC.parents]:assert not os.path.lexists(parent/".git")
for key in ["SWIFT_EXEC","SWIFT_EXEC_MANIFEST","SWIFTPM_CUSTOM_LIBS_DIR","SWIFTPM_PD_LIBS","SWIFTPM_BUILD_DIR","SWIFTPM_TESTS_MODULECACHE","SWIFTPM_MIRROR_CONFIG","GIT_DIR","GIT_WORK_TREE","GIT_INDEX_FILE","GIT_CONFIG","GIT_CONFIG_COUNT","GIT_CONFIG_GLOBAL","GIT_CONFIG_SYSTEM","PYTHONPATH"]:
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
assert tool_before==prior["toolsAfter"],"selected Swift633 tools differ from actual accepted manifest phase"
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)
assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
for rel in ["cache","config","tmp","cache/xdg","config/xdg","cache/swift-modules","cache/clang-modules"]:
 p=ROOT/rel;s=p.lstat();assert stat.S_ISDIR(s.st_mode) and s.st_uid==999 and not p.is_symlink() and ROOT in p.resolve().parents
assert env.get("HOME")==os.environ.get("HOME")
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600);fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB)
r={"schema":"original-project-generation-check-execution.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"sourceCommit":m["sourceCommit"],"sourceTree":m["sourceTree"],"sourceRoot":str(SRC),"materialization":digest(mraw),"explicitEnvironment":explicit,"HOMEUnmodified":True,"environmentSource":"1d862e14adbbbb5fa45ead318feb82cd3341a813","projectSourceQualification":"449c711bbbc0107527a5e2b2553661e1a92cdf19","priorManifestReceipt":digest(prior_raw),"actualSwiftVersionFromAcceptedPrior":prior["actualSwiftVersion"],"before":before,"toolsBefore":tool_before,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},"forecast":{"RAMBytes":RAM,"NEWBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN},"limits":{"prospectiveWholeSeconds":WHOLE_SECONDS,"hardWholeDeadline":False,"observedFamilyRSSAbortBytes":RAM,"observedNamespaceNEWAbortBytes":NEW,"kernelHardQuota":False,"sampledNotContinuousPeak":True,"originalGeneratorChildrenTimeout":120,"newOuterCommandsSeconds":[180,180]},"commands":[],"errors":[],"aborted":False,"maxSampledFamilyRSSBytes":0,"maximumObservedAllocatedBytes":start_alloc,"knownReadBoundary":"SwiftPM may read unchanged HOME .netrc; Linux sandbox is pass-through; no OS-level network/write isolation claimed"}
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
 run_command("generate",["/usr/bin/python3","-B","Scripts/SDK/update_project.py"],180)
 generated=observe_source();r["afterGeneration"]=generated
 assert source_preserved(generated),"original inputs changed during generation"
 assert all("git" in generated[p] for p in OUTPUTS),"generated outputs unreadable"
 r["generationOutputs"]={p:generated[p] for p in OUTPUTS}
 run_command("check",["/usr/bin/python3","-B","Scripts/SDK/update_project.py","--check"],180)
 checked=observe_source();r["afterCheck"]=checked
 assert checked==generated,"original --check modified a source/output identity"
 r["originalCheckPreservedAll851Identities"]=True
 r["status"]="ORIGINAL_GENERATION_AND_CHECK_RETURNED_ZERO_FINAL_CUSTODY_PENDING"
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
   r["after"]=observe_source();r["all850OriginalInputsPreserved"]=source_preserved(r["after"])
   if not r["all850OriginalInputsPreserved"]:r["errors"].append("original input custody incomplete")
   r["finalOutputs"]={p:r["after"][p] for p in OUTPUTS}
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
 passed=not r["aborted"] and not r["errors"] and len(r["commands"])==2 and all(x["returncode"]==0 for x in r["commands"]) and r.get("originalCheckPreservedAll851Identities") and r["wholeFamilyCurrentlyAbsent"] and r.get("all850OriginalInputsPreserved") and r.get("selectedToolsPreserved") and r["ownLockReleased"] and r["lockDescriptorClosed"]
 r["status"]="ORIGINAL_PROJECT_GENERATION_CHECK_PASS_OUTPUT_SEMANTIC_REVIEW_PENDING" if passed else "ORIGINAL_PROJECT_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>8388608:
  print(json.dumps({"status":"FAILED_FULL_RECEIPT_EXCEEDS_RESERVED8MiB_NOT_WRITTEN","receiptPath":str(RESULT),"fullRecordIdentity":digest(body),"completeReceiptSaved":False,"sourceRoot":str(SRC),"controller":r["controller"],"knownIdentityCount":len(r["knownProcessIdentities"]),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"originalSourcesOutputsAndLogsRetained":True,"noPASSOrCapacityReturn":True},ensure_ascii=False))
  raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"commands":[{"label":x["label"],"returncode":x["returncode"],"elapsedSeconds":x.get("elapsedSeconds"),"log":x.get("finalLog")} for x in r["commands"]],"outputs":r.get("finalOutputs"),"elapsedSeconds":r["elapsedSeconds"],"maxSampledFamilyRSSBytes":r["maxSampledFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"errors":r["errors"]},ensure_ascii=False))
if not passed:raise SystemExit(1)
