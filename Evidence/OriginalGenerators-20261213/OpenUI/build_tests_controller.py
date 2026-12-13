import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-openui-original65-uid999-3be487f3-01")
SRC=ROOT/"source";CWD=SRC/"Scripts/OpenUI";EVID=ROOT/"evidence"
PHASE="build-tests-01";RESULT=EVID/(PHASE+".json")
RESOURCE_PREFIX="Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/";RESOURCE=SRC/RESOURCE_PREFIX
LOG_LIMIT=16777216;RECEIPT_RESERVE=8388608
RAM=2147483648;NEW=2147483648;ENTRY_RAM=10737418240;DISK_MARGIN=4294967296
WORK_SECONDS=180;WHOLE_SECONDS=650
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
def capture32():
 return {path:bounded_identity(SRC/path,before[path]["bytes"]+(LOG_LIMIT if path in allowed_changes else 1048576)) for path in before}
def resource_inventory():
 rows=[]
 try:
  with os.scandir(RESOURCE) as entries:
   for entry in entries:
    if len(rows)>=64:return {"complete":False,"entries":sorted(rows,key=lambda x:x["name"]),"error":"resource membership exceeds64 entries"}
    s=entry.stat(follow_symlinks=False)
    rows.append({"name":entry.name,"regular":stat.S_ISREG(s.st_mode),"symlink":entry.is_symlink(),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"nlink":s.st_nlink,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns)})
  return {"complete":True,"entries":sorted(rows,key=lambda x:x["name"])}
 except (OSError,ValueError) as exc:return {"complete":False,"entries":sorted(rows,key=lambda x:x["name"]),"error":type(exc).__name__+": "+str(exc)}
def membership_matches(observation):
 return observation["complete"] and [x["name"] for x in observation["entries"]]==resource_names and all(x["regular"] and not x["symlink"] and x["uid"]==999 for x in observation["entries"])
def temporary_state():
 rows=[]
 with os.scandir(CWD) as entries:
  for entry in entries:
   if entry.name.startswith(".invocation-tests-") or (entry.name.startswith(".native-preview-") and entry.name.endswith(".generated.mjs")):
    if len(rows)>=64:return {"complete":False,"entries":rows,"error":"original temporary-entry observation cap64"}
    s=entry.stat(follow_symlinks=False);rows.append({"name":entry.name,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"uid":s.st_uid})
 return {"complete":True,"entries":sorted(rows,key=lambda x:x["name"])}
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
def catalog_value(expected):
 p=SRC/(RESOURCE_PREFIX+"catalog-manifest.json");maximum=1048576
 assert bounded_identity(p,maximum)==expected
 fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
 with os.fdopen(fd,"rb") as f:b=f.read(maximum+1)
 assert len(b)<=maximum and digest(b)=={k:expected[k] for k in ("bytes","git","sha256")} and bounded_identity(p,maximum)==expected
 return json.loads(b)
def capture_log(path,closed):
 if not path.exists():return {"path":str(path),"capture":"MISSING"}
 if not closed:
  s=path.lstat();return {"path":str(path),"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":s.st_size,"reason":"descendant closure incomplete"}
 value=bounded_identity(path,LOG_LIMIT)
 if "capture" in value:return {"path":str(path),**value}
 return {"path":str(path),"capture":"COMPLETE_STABLE",**value}
def require_budget(stage):
 used=allocated(ROOT);free=shutil.disk_usage(ROOT).free
 r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used)
 observation={"at":now(),"stage":stage,"allocatedBytes":used,"incrementalBytes":used-start_alloc,"freeBytes":free,"evidenceReserveBytes":RECEIPT_RESERVE}
 r["resourceCheckpoints"].append(observation)
 if stage=="terminal-before-receipt":r["allocatedBytesBeforeReceipt"]=used
 if used-start_alloc+RECEIPT_RESERVE>NEW:raise RuntimeError(stage+": namespace NEW plus8MiB receipt reserve exceeds2GiB")
 if free<DISK_MARGIN+RECEIPT_RESERVE:raise RuntimeError(stage+": disk margin plus receipt reserve unavailable")
 return observation
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==999 and ROOT.lstat().st_uid==999 and not ROOT.is_symlink()
assert (ROOT.lstat().st_dev,ROOT.lstat().st_ino)==(2049,4514194)
for p in (ROOT,SRC,CWD,EVID,RESOURCE):
 assert p.is_dir() and not p.is_symlink() and p.resolve()==p and p.lstat().st_uid==999
assert not RESULT.exists() and not RESULT.is_symlink()
commands=[
 {"name":"build","argv":["/usr/local/bin/node","build.mjs"]},
 {"name":"npm-test","argv":["/usr/local/bin/npm","test"]},
 {"name":"bridge-native-preview","argv":["/usr/local/bin/node","--test","bridge.test.mjs","native-preview.test.mjs"]},
]
for item in commands:
 item["logPath"]=str(EVID/(PHASE+"-"+item["name"]+".log"))
 p=pathlib.Path(item["logPath"]);assert not p.exists() and not p.is_symlink()
assert (CWD/"node_modules").is_dir() and not (CWD/"node_modules").is_symlink()
assert not (CWD/".catalogs.generated.mjs").exists() and not (CWD/".catalogs.generated.mjs").is_symlink()
mraw=(EVID/"materialization.json").read_bytes();traw=(EVID/"tool-environment.json").read_bytes();iraw=(EVID/"install-01.json").read_bytes()
assert digest(mraw)["git"]=="83588baba1076aab9ab3f64e8ef488a38fd78fcc"
assert digest(traw)["git"]=="7ce9a07c3ada415ffcae4bce5a973cb738b051a6"
assert digest(iraw)["git"]=="aaa5b36e3d3d554e4c7ffb81be4593b3c1c11e8f"
m=json.loads(mraw);tools=json.loads(traw);installed=json.loads(iraw)
assert installed["status"]=="ORIGINAL_NPM_CI_PASS_DISTRIBUTION_AND_BUILD_QUALIFICATION_PENDING" and installed["returncode"]==0 and not installed["errors"]
assert installed["wholeFamilyCurrentlyAbsent"] and installed["ownLockReleased"] and installed["lockDescriptorClosed"]
assert m["sourceCommit"]==installed["sourceCommit"]=="0c7e2eaef37f6e3e675a5fc0a8ae063812433885"
assert m["sourceTree"]==installed["sourceTree"]=="1204ff24d1e8c0cb53932a64358f2c466e92b22b"
before=installed["after"]
assert len(before)==32 and set(before)=={x["path"] for x in m["files"]} and all(before[x["path"]]==x["actual"] for x in m["files"])
source_paths=sorted(path for path in before if path.startswith("Scripts/OpenUI/"))
resource_paths=sorted(path for path in before if path.startswith(RESOURCE_PREFIX))
assert len(source_paths)==16 and len(resource_paths)==16
assert all("/" not in path[len(RESOURCE_PREFIX):] for path in resource_paths)
resource_names=sorted(path[len(RESOURCE_PREFIX):] for path in resource_paths)
allowed_changes={RESOURCE_PREFIX+"bridge.js",RESOURCE_PREFIX+"catalog-manifest.json"}
assert capture32()==before
inventory_before=resource_inventory();assert membership_matches(inventory_before)
temp_before=temporary_state();assert temp_before["complete"] and not temp_before["entries"]
catalog_before=catalog_value(before[RESOURCE_PREFIX+"catalog-manifest.json"])
env=os.environ.copy();env.update(tools["explicitEnvironment"])
assert not env.get("NODE_OPTIONS") and not env.get("ESBUILD_BINARY_PATH")
assert env.get("NODE_ENV") not in ("production",)
tools_before=tool_observation()
config_paths=["/opt/sentinelx-cloud-core/.npmrc","/opt/nodejs/etc/npmrc"]
config_before=[safe_config_fingerprint(p) for p in config_paths];assert config_before==installed["configAfter"]
assert not any((p/".npmrc").exists() or (p/".npmrc").is_symlink() for p in (CWD,*CWD.parents))
cfg=tools["toolProbes"][-1];probe=subprocess.run(cfg["argv"],cwd=CWD,env=env,capture_output=True,text=True,timeout=8)
assert probe.returncode==0 and probe.stdout==cfg["stdout"] and probe.stderr==cfg["stderr"],"effective npm config changed"
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)
assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=None;lock_acquired=False
r={"schema":"openui-original-build-tests-execution.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"sourceCommit":m["sourceCommit"],"sourceTree":m["sourceTree"],"sourceRoot":str(SRC),"cwd":str(CWD),"commandPlan":commands,"explicitEnvironment":tools["explicitEnvironment"],"HOMEReassigned":False,"materialization":digest(mraw),"tools":digest(traw),"actualInstall":digest(iraw),"independentInstallReturnGit":"1da06871d297f2632f69766ed84c80d07d4610e5","installedDistributionQualificationGit":"8c2dd8d8e7dabfdf83c29e2ac5cc8582e785cff5","before":before,"resourceMembershipBefore":inventory_before,"temporaryStateBefore":temp_before,"toolsBefore":tools_before,"configBefore":config_before,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},"forecast":{"RAMBytes":RAM,"NEWBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN,"evidenceReceiptReserveBytes":RECEIPT_RESERVE,"knownNotebookProspectiveRAMBytes":2147483648,"knownNotebookProspectiveNEWBytes":1073741824,"knownNotebookReconciliationRAMBytes":268435456,"knownOldP2RAMBytes":268435456,"conservativeArielPendingReturnRAMBytes":1073741824,"conservativeArielPendingReturnNEWBytes":134217728,"conservativeTamarRAMBytes":1073741824,"conservativeTamarNEWBytes":134217728,"unknownWorkAllowanceRAMBytes":536870912},"limits":{"originalPerCommandSeconds":WORK_SECONDS,"prospectiveWholeSeconds":WHOLE_SECONDS,"providerBudgetSeconds":720,"hardWholeDeadline":False,"observedFamilyRSSAbortBytes":RAM,"observedNamespaceNEWAbortBytes":NEW,"kernelHardQuota":False,"sampledNotContinuousPeak":True,"logCaptureLimitBytes":LOG_LIMIT,"receiptSerializationLimitBytes":RECEIPT_RESERVE,"resourceInventoryEntryCap":64},"prospectiveTestRegistrations":{"npmTest":25,"standalone":26,"overlap":8,"uniqueNames":43,"actualTAPReview":"PENDING_ROOT_ORIGINAL_LOG_REVIEW"},"commands":[],"timedOut":False,"aborted":False,"errors":[],"maxSampledFamilyRSSBytes":0,"maximumObservedAllocatedBytes":start_alloc,"resourceCheckpoints":[]}
proc=None;current=None;t0=time.monotonic();postbuild=None
try:
 lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 for index,item in enumerate(commands):
  current=None;r["nextOriginalCommand"]=item["name"]
  if time.monotonic()-t0>=WHOLE_SECONDS:
   r["timedOut"]=True;raise TimeoutError("prospective whole budget reached before next original command")
  assert not family(),"owned descendant remains before next command"
  stage_before=capture32()
  assert stage_before==(before if index==0 else postbuild),"current32 identities changed before original command"
  assert membership_matches(resource_inventory())
  assert tool_observation()==tools_before
  assert [safe_config_fingerprint(p) for p in config_paths]==config_before
  assert not any((p/".npmrc").exists() or (p/".npmrc").is_symlink() for p in (CWD,*CWD.parents))
  temps=temporary_state();assert temps["complete"] and not temps["entries"]
  require_budget("before-"+item["name"])
  proc=None;current={**item,"started":now(),"before":stage_before,"returncode":None,"timedOut":False,"status":"IN_PROGRESS"}
  r["commands"].append(current);LOG=pathlib.Path(item["logPath"])
  logfd=os.open(LOG,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
  command_started=time.monotonic()
  with os.fdopen(logfd,"wb",buffering=0) as log:
   proc=subprocess.Popen(item["argv"],cwd=CWD,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   current["directPID"]=proc.pid;last_disk=0
   while True:
    elapsed=time.monotonic()-command_started;members=family();rss=sum(x["rssBytes"] for x in members)
    r["maxSampledFamilyRSSBytes"]=max(r["maxSampledFamilyRSSBytes"],rss)
    if "directIdentity" not in current:
     current["directIdentity"]=next((x.copy() for x in members if x["pid"]==proc.pid),None)
     if current["directIdentity"] is None:raise RuntimeError("direct child birth identity unavailable")
    if elapsed-last_disk>=2 or last_disk==0:
     require_budget("running-"+item["name"]);last_disk=elapsed
    if rss>RAM:raise RuntimeError("owned descendant RSS observation exceeded")
    if LOG.stat().st_size>LOG_LIMIT:raise RuntimeError("original merged log exceeds16MiB")
    elapsed=time.monotonic()-command_started
    if elapsed>WORK_SECONDS:
     r["timedOut"]=True;current["timedOut"]=True;raise TimeoutError("original "+item["name"]+"180s limit")
    if time.monotonic()-t0>WHOLE_SECONDS:
     r["timedOut"]=True;raise TimeoutError("prospective whole budget reached during original command")
    rc=proc.poll();reap_adopted(proc.pid)
    if rc is not None:
     current["returncode"]=rc;current["processReturnObservedAt"]=now();current["processReturnObservedElapsedSeconds"]=time.monotonic()-command_started;break
    time.sleep(.2)
   drain_deadline=min(t0+WHOLE_SECONDS,time.monotonic()+10)
   while time.monotonic()<drain_deadline:
    reap_adopted(proc.pid)
    if not family():break
    time.sleep(.2)
   if family():raise RuntimeError("original command returned but descendants remain")
   current["descendantReturnSamples"]=[]
   for _ in range(2):
    reap_adopted(proc.pid);members=family();current["descendantReturnSamples"].append({"at":now(),"members":members})
    if members:raise RuntimeError("descendant return sample not empty")
    time.sleep(.2)
  current["familyClosureFinished"]=now();current["entryThroughFamilyClosureSeconds"]=time.monotonic()-command_started
  current["log"]=capture_log(LOG,True)
  assert current["log"]["capture"]=="COMPLETE_STABLE","original merged log not fully captured"
  current["after"]=capture32();current["resourceMembershipAfter"]=resource_inventory();current["temporaryStateAfter"]=temporary_state()
  current["toolsAfter"]=tool_observation();current["configAfter"]=[safe_config_fingerprint(p) for p in config_paths]
  require_budget("after-"+item["name"])
  assert current["returncode"]==0,"original "+item["name"]+" returned nonzero"
  assert membership_matches(current["resourceMembershipAfter"]),"resource16 membership/type changed"
  assert all(current["after"][path]==before[path] for path in source_paths),"original16 source identities changed"
  assert current["toolsAfter"]==tools_before and current["configAfter"]==config_before
  assert current["temporaryStateAfter"]["complete"] and not current["temporaryStateAfter"]["entries"],"original fixture temporary entries retained"
  if index==0:
   assert all("capture" not in current["after"][path] for path in resource_paths),"generated resource capture incomplete"
   changes=sorted(path for path in resource_paths if any(current["after"][path][k]!=before[path][k] for k in ("bytes","git","sha256")))
   current["changedResourceContents"]=changes
   assert set(changes)==allowed_changes,"resource changes differ from bridge.js/catalog-manifest.json"
   catalog_after=catalog_value(current["after"][RESOURCE_PREFIX+"catalog-manifest.json"])
   assert catalog_after["invocationMetadata"]["bridgeSHA256"]==current["after"][RESOURCE_PREFIX+"bridge.js"]["sha256"]
   old_semantic=json.loads(json.dumps(catalog_before));new_semantic=json.loads(json.dumps(catalog_after))
   del old_semantic["invocationMetadata"]["bridgeSHA256"];del new_semantic["invocationMetadata"]["bridgeSHA256"]
   assert old_semantic==new_semantic,"catalog changed beyond current bridgeSHA256"
   current["manifestOnlyBridgeSHA256Changed"]=True;current["other14ResourceBytesExact"]=True
   postbuild=current["after"];r["postBuild32"]=postbuild
   current["catalogsGeneratedModule"]=bounded_identity(CWD/".catalogs.generated.mjs",8388608)
   assert "capture" not in current["catalogsGeneratedModule"],"original generated catalog module unavailable"
  else:
   assert current["after"]==postbuild,"original test changed one of32 source/resource identities"
   current["all32IdentitiesPreservedDuringTest"]=True
  current["status"]="RETURNED_ZERO_CUSTODY_VERIFIED"
 r["status"]="ORIGINAL_COMMANDS_RETURNED_ZERO_FINAL_CUSTODY_PENDING"
except BaseException as exc:
 r["aborted"]=True;r["errors"].append(type(exc).__name__+": "+str(exc));r["status"]="BUILD_TEST_FAILED_OR_CUSTODY_INCOMPLETE"
 if current is not None:current["status"]="FAILED_OR_CUSTODY_INCOMPLETE"
 if proc is not None:
  try:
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
   try:
    final_rc=proc.wait(timeout=1)
    if current is not None:current["returncode"]=final_rc
   except subprocess.TimeoutExpired:r["errors"].append("direct child did not return")
  except BaseException as cleanup_exc:r["errors"].append("owned cleanup: "+type(cleanup_exc).__name__+": "+str(cleanup_exc))
finally:
 def capture_error(stage,exc):
  r["errors"].append(stage+": "+type(exc).__name__+": "+str(exc));r["status"]="BUILD_TEST_FAILED_OR_CUSTODY_INCOMPLETE"
 r["ownLockAcquired"]=lock_acquired;r["ownLockReleased"]=False;r["lockDescriptorClosed"]=False;r["wholeFamilyCurrentlyAbsent"]=False
 try:
  try:
   final_samples=[]
   for _ in range(2):
    if proc is not None:proc.poll();reap_adopted(proc.pid)
    members=family();final_samples.append({"at":now(),"members":members,"phase":"POST_COMMAND_OR_ABORT_CLEANUP"})
    time.sleep(.2)
   r["finalDescendantReturnSamples"]=final_samples;r["remainingOwnedDescendants"]=family()
   r["wholeFamilyCurrentlyAbsent"]=all(not x["members"] for x in final_samples) and not r["remainingOwnedDescendants"]
   if not r["wholeFamilyCurrentlyAbsent"]:r["errors"].append("owned descendants not proven absent")
  except BaseException as exc:capture_error("final process observation",exc)
  try:
   r["after"]=capture32();r["resourceMembershipAfter"]=resource_inventory();r["temporaryStateAfter"]=temporary_state()
   r["all16SourceIdentitiesPreserved"]=all(r["after"][path]==before[path] for path in source_paths)
   r["all32PostBuildIdentitiesPreserved"]=postbuild is not None and r["after"]==postbuild
   r["resourceMembership16Exact"]=membership_matches(r["resourceMembershipAfter"])
   if not r["all16SourceIdentitiesPreserved"] or not r["all32PostBuildIdentitiesPreserved"] or not r["resourceMembership16Exact"]:r["errors"].append("final source/resource custody incomplete or changed")
   if not r["temporaryStateAfter"]["complete"] or r["temporaryStateAfter"]["entries"]:r["errors"].append("original fixture temporary entries retained or unknown")
   r["catalogsGeneratedModule"]=bounded_identity(CWD/".catalogs.generated.mjs",8388608)
  except BaseException as exc:capture_error("final source and partial-output observation",exc)
  try:
   r["configAfter"]=[safe_config_fingerprint(p) for p in config_paths];r["toolsAfter"]=tool_observation()
   r["userAndGlobalConfigPreserved"]=r["configAfter"]==config_before;r["selectedToolsPreserved"]=r["toolsAfter"]==tools_before
   r["ancestorProjectNpmrcAbsent"]=not any((p/".npmrc").exists() or (p/".npmrc").is_symlink() for p in (CWD,*CWD.parents))
   if not r["userAndGlobalConfigPreserved"] or not r["selectedToolsPreserved"] or not r["ancestorProjectNpmrcAbsent"]:r["errors"].append("original selected tools/config changed")
  except BaseException as exc:capture_error("final tool/config observation",exc)
  try:
   r["logs"]=[capture_log(pathlib.Path(item["logPath"]),r["wholeFamilyCurrentlyAbsent"]) for item in commands]
   for index,item in enumerate(r["logs"]):
    if index<len(r["commands"]) and item.get("capture")!="COMPLETE_STABLE":r["errors"].append("entered original command log not fully captured; physical bytes retained")
   r["childrenMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss;r["controllerMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
  except BaseException as exc:capture_error("final bounded log/resource observation",exc)
  try:
   terminal=require_budget("terminal-before-receipt")
   r["allocatedBytesBeforeReceipt"]=terminal["allocatedBytes"];r["terminalNEWBudgetWithReceiptReservePassed"]=True
  except BaseException as exc:
   r["terminalNEWBudgetWithReceiptReservePassed"]=False;capture_error("terminal budget",exc)
 finally:
  try:
   if lock_acquired:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:capture_error("unlock",exc)
  finally:
   try:
    if lockfd is not None:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:capture_error("close lock descriptor",exc)
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-t0
 r["prospectiveWholeBudgetExceeded"]=r["elapsedSeconds"]>WHOLE_SECONDS
 if r["prospectiveWholeBudgetExceeded"]:r["errors"].append("prospective650s whole budget exceeded during required capture")
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT";r["actualTAPReview"]="PENDING_ROOT_ORIGINAL_LOG_REVIEW"
 if len(r["commands"])==3 and all(x.get("returncode")==0 and x.get("status")=="RETURNED_ZERO_CUSTODY_VERIFIED" for x in r["commands"]) and not r["aborted"] and not r["errors"] and r["wholeFamilyCurrentlyAbsent"] and r.get("all16SourceIdentitiesPreserved") and r.get("all32PostBuildIdentitiesPreserved") and r.get("resourceMembership16Exact") and r.get("userAndGlobalConfigPreserved") and r.get("selectedToolsPreserved") and r.get("ancestorProjectNpmrcAbsent") and r.get("terminalNEWBudgetWithReceiptReservePassed") and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and all(x.get("capture")=="COMPLETE_STABLE" for x in r.get("logs",[])):
  r["status"]="ORIGINAL_BUILD_AND_TEST_COMMANDS_RETURNED_ZERO_CUSTODY_PASS_TAP_REVIEW_PENDING"
 else:r["status"]="BUILD_TEST_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE:
  print(json.dumps({"status":"RECEIPT_SIZE_REFUSED_CUSTODY_INCOMPLETE","receiptBytes":len(body),"receiptLimitBytes":RECEIPT_RESERVE,"receiptWritten":False,"controller":r["controller"],"knownProcessIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"]},ensure_ascii=False));raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"commandReturnCodes":[x.get("returncode") for x in r["commands"]],"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledFamilyRSSBytes":r["maxSampledFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"receiptReserveBytes":RECEIPT_RESERVE,"actualTAPReview":r["actualTAPReview"],"logs":r.get("logs"),"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="ORIGINAL_BUILD_AND_TEST_COMMANDS_RETURNED_ZERO_CUSTODY_PASS_TAP_REVIEW_PENDING":raise SystemExit(1)
