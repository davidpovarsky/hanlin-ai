import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-openui-original65-uid999-3be487f3-01")
SRC=ROOT/"source";CWD=SRC/"Scripts/OpenUI";EVID=ROOT/"evidence"
PHASE="install-01";RESULT=EVID/(PHASE+".json");LOG=EVID/(PHASE+".log")
RAM=2147483648;NEW=2147483648;ENTRY_RAM=10737418240;DISK_MARGIN=4294967296
WORK_SECONDS=300;WHOLE_SECONDS=335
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
def safe_config_fingerprint(path):
 p=pathlib.Path(path)
 if not p.exists():return {"path":path,"exists":False}
 rp=p.resolve();s=rp.stat();assert stat.S_ISREG(s.st_mode) and s.st_size<=1048576
 return {"path":path,"resolved":str(rp),"exists":True,"bytes":s.st_size,"sha256":filehash(rp),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns)}
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==999 and ROOT.lstat().st_uid==999 and not ROOT.is_symlink()
assert not RESULT.exists() and not LOG.exists() and not (CWD/"node_modules").exists()
mraw=(EVID/"materialization.json").read_bytes();traw=(EVID/"tool-environment.json").read_bytes()
assert digest(mraw)["git"]=="83588baba1076aab9ab3f64e8ef488a38fd78fcc"
assert digest(traw)["git"]=="7ce9a07c3ada415ffcae4bce5a973cb738b051a6"
m=json.loads(mraw);tools=json.loads(traw)
before={x["path"]:identity(SRC/x["path"]) for x in m["files"]}
assert all(before[x["path"]]==x["actual"] for x in m["files"])
env=os.environ.copy();env.update(tools["explicitEnvironment"])
assert not env.get("NODE_OPTIONS") and not env.get("ESBUILD_BINARY_PATH")
assert env.get("NODE_ENV") not in ("production",)
for x in tools["executables"]:
 p=pathlib.Path(x["path"]);assert str(p.resolve())==x["resolved"] and filehash(p.resolve())==x["sha256"]
config_paths=["/opt/sentinelx-cloud-core/.npmrc","/opt/nodejs/etc/npmrc"]
config_before=[safe_config_fingerprint(p) for p in config_paths]
cfg=tools["toolProbes"][-1];probe=subprocess.run(cfg["argv"],cwd=CWD,env=env,capture_output=True,text=True,timeout=8)
assert probe.returncode==0 and probe.stdout==cfg["stdout"] and probe.stderr==cfg["stderr"],"effective npm config changed"
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)
assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600);fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB)
argv=["/usr/local/bin/npm","ci","--no-audit","--no-fund"]
r={"schema":"openui-original-install-execution.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"sourceCommit":m["sourceCommit"],"sourceTree":m["sourceTree"],"sourceRoot":str(SRC),"cwd":str(CWD),"argv":argv,"explicitEnvironment":tools["explicitEnvironment"],"materialization":digest(mraw),"tools":digest(traw),"before":before,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},"forecast":{"RAMBytes":RAM,"NEWBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN,"knownNotebookProspectiveRAMBytes":2147483648,"knownNotebookProspectiveNEWBytes":1073741824,"knownNotebookReconciliationRAMBytes":268435456,"knownOldP2RAMBytes":268435456,"conservativeArielPendingReturnRAMBytes":1073741824,"conservativeArielPendingReturnNEWBytes":134217728,"conservativeTamarRAMBytes":1073741824,"conservativeTamarNEWBytes":134217728,"unknownWorkAllowanceRAMBytes":536870912},"limits":{"originalCommandSeconds":WORK_SECONDS,"prospectiveWholeSeconds":WHOLE_SECONDS,"hardWholeDeadline":False,"observedFamilyRSSAbortBytes":RAM,"observedNamespaceNEWAbortBytes":NEW,"kernelHardQuota":False,"sampledNotContinuousPeak":True},"configBefore":config_before,"timedOut":False,"aborted":False,"errors":[],"maxSampledFamilyRSSBytes":0,"maximumObservedAllocatedBytes":start_alloc}
proc=None;t0=time.monotonic();samples=[]
try:
 logfd=os.open(LOG,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(logfd,"wb",buffering=0) as log:
  proc=subprocess.Popen(argv,cwd=CWD,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  r["directPID"]=proc.pid;last_disk=0
  while True:
   elapsed=time.monotonic()-t0;members=family();rss=sum(x["rssBytes"] for x in members)
   r["maxSampledFamilyRSSBytes"]=max(r["maxSampledFamilyRSSBytes"],rss)
   if elapsed-last_disk>=2 or last_disk==0:
    used=allocated(ROOT);last_disk=elapsed;r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used)
    if used-start_alloc>NEW:raise RuntimeError("owned namespace NEW observation exceeded")
   if rss>RAM:raise RuntimeError("owned descendant RSS observation exceeded")
   if LOG.stat().st_size>16777216:raise RuntimeError("original merged log exceeds16MiB")
   elapsed=time.monotonic()-t0
   if elapsed>WORK_SECONDS:r["timedOut"]=True;raise TimeoutError("original npm ci300s limit")
   rc=proc.poll()
   reap_adopted(proc.pid)
   if rc is not None:r["returncode"]=rc;break
   time.sleep(.2)
  drain_deadline=min(t0+WHOLE_SECONDS,time.monotonic()+10)
  while time.monotonic()<drain_deadline:
   reap_adopted(proc.pid)
   if not family():break
   time.sleep(.2)
  if family():raise RuntimeError("original install returned but descendants remain")
  for _ in range(2):
   reap_adopted(proc.pid);members=family();samples.append({"at":now(),"members":members})
   if members:raise RuntimeError("descendant return sample not empty")
   time.sleep(.2)
  if r["returncode"]!=0:raise RuntimeError("original npm ci returned nonzero")
  r["status"]="ORIGINAL_NPM_CI_RETURNED_ZERO_FINAL_CUSTODY_PENDING"
except BaseException as exc:
 r["aborted"]=True;r["errors"].append(type(exc).__name__+": "+str(exc));r["status"]="INSTALL_FAILED_OR_CUSTODY_INCOMPLETE"
 if proc is not None:
  signal_owned(signal.SIGTERM)
  stop=time.monotonic()+5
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
  try:r["returncode"]=proc.wait(timeout=1)
  except subprocess.TimeoutExpired:r["errors"].append("direct child did not return")
finally:
 def capture_error(stage,exc):
  r["errors"].append(stage+": "+type(exc).__name__+": "+str(exc));r["status"]="INSTALL_FAILED_OR_CUSTODY_INCOMPLETE"
 r["ownLockReleased"]=False;r["lockDescriptorClosed"]=False;r["wholeFamilyCurrentlyAbsent"]=False
 try:
  try:
   if proc is not None:reap_adopted(proc.pid)
   final_samples=[]
   for _ in range(2):
    if proc is not None:reap_adopted(proc.pid)
    members=family();final_samples.append({"at":now(),"members":members,"phase":"POST_COMMAND_OR_ABORT_CLEANUP"})
    time.sleep(.2)
   r["finalDescendantReturnSamples"]=final_samples
   r["remainingOwnedDescendants"]=family()
   r["wholeFamilyCurrentlyAbsent"]=all(not x["members"] for x in final_samples) and not r["remainingOwnedDescendants"]
   if not r["wholeFamilyCurrentlyAbsent"]:r["errors"].append("owned descendants not proven absent")
  except BaseException as exc:capture_error("final process observation",exc)
  try:
   r["after"]={path:bounded_identity(SRC/path,before[path]["bytes"]+1048576) for path in before}
   r["all32SourceAndResourceIdentitiesPreserved"]=r["after"]==before
   if not r["all32SourceAndResourceIdentitiesPreserved"]:r["errors"].append("original32 source/resource identities changed or unavailable")
  except BaseException as exc:capture_error("final source observation",exc)
  try:
   r["configAfter"]=[safe_config_fingerprint(p) for p in config_paths]
   r["userAndGlobalConfigPreserved"]=r["configAfter"]==config_before
   if not r["userAndGlobalConfigPreserved"]:r["errors"].append("npm user/global configuration changed")
  except BaseException as exc:capture_error("final configuration observation",exc)
  try:
   r["allocatedBytesBeforeReceipt"]=allocated(ROOT)
   r["childrenMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
  except BaseException as exc:capture_error("final resource observation",exc)
  try:
   if not LOG.exists():r["log"]={"capture":"MISSING"}
   else:
    ls=LOG.lstat()
    if not stat.S_ISREG(ls.st_mode) or LOG.is_symlink() or ls.st_size>16777216 or not r["wholeFamilyCurrentlyAbsent"]:
     r["log"]={"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":ls.st_size,"reason":"nonregular/oversized/or descendant closure incomplete"}
     r["errors"].append("original merged log not fully captured; physical bytes retained")
    else:
     with LOG.open("rb") as f:log_bytes=f.read(16777217)
     le=LOG.lstat()
     if len(log_bytes)>16777216 or len(log_bytes)!=ls.st_size or (ls.st_dev,ls.st_ino,ls.st_size,ls.st_mtime_ns,ls.st_ctime_ns)!=(le.st_dev,le.st_ino,le.st_size,le.st_mtime_ns,le.st_ctime_ns):
      r["log"]={"capture":"UNSTABLE_OR_OVERSIZED_RETAINED","beforeBytes":ls.st_size,"afterBytes":le.st_size}
      r["errors"].append("original merged log changed during bounded capture")
     else:r["log"]={"capture":"COMPLETE_STABLE",**digest(log_bytes)}
  except BaseException as exc:capture_error("final bounded log observation",exc)
 finally:
  try:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:capture_error("unlock",exc)
  finally:
   try:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:capture_error("close lock descriptor",exc)
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-t0
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["initialDescendantReturnSamples"]=samples;r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 if r.get("returncode")==0 and not r["aborted"] and not r["errors"] and r["wholeFamilyCurrentlyAbsent"] and r.get("all32SourceAndResourceIdentitiesPreserved") and r.get("userAndGlobalConfigPreserved") and r["ownLockReleased"] and r["lockDescriptorClosed"] and r.get("log",{}).get("capture")=="COMPLETE_STABLE":
  r["status"]="ORIGINAL_NPM_CI_PASS_DISTRIBUTION_AND_BUILD_QUALIFICATION_PENDING"
 else:r["status"]="INSTALL_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode();create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"returncode":r.get("returncode"),"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledFamilyRSSBytes":r["maxSampledFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"log":r.get("log"),"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="ORIGINAL_NPM_CI_PASS_DISTRIBUTION_AND_BUILD_QUALIFICATION_PENDING":raise SystemExit(1)
