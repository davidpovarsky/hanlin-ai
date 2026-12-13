import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,re
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";PHASE="original-portable32-01";RESULT=EVID/(PHASE+".json");CASE_ROOT=EVID/"paired-command-cases"
ROOT_DEVICE=2049;ROOT_INODE=1332391;MATERIALIZATION_GIT="d3f272bbedd4c69835dfe7d402e50459d374fd77";RUNTIME_ADMISSION_TEXT="{\"phase\":\"original-portable32-01\",\"root\":\"/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01\",\"sourceCommit\":\"940c6d3116b6f6fb1a335d32f705a45976969d8d\",\"inputsGit\":\"2cc937e8c67bcda3f609d8289a6d16d81d125dbc\",\"observedAtUTC\":\"2026-12-13T21:14:00.651553+00:00\",\"authority\":\"Root fresh observation 0b888550cee78fbe3cc3a54f8bd6f83180187e87; exact stage d3f272 and independent return dadfa8; Root source review8caf; observer own PID/PG/SID absent twice\",\"namedPeerReviewComplete\":true,\"ownRAMBytes\":671088640,\"ownNEWBytes\":67108864,\"osRAMReserveBytes\":2147483648,\"osDiskReserveBytes\":2147483648,\"ordinaryRAMMarginBytes\":536870912,\"ordinaryDiskMarginBytes\":134217728,\"peers\":[{\"name\":\"Other GCP development activity, including recent vitest and current gh1297738\",\"authority\":\"Fresh21:14 observation and prior finite ps; Root conservative incremental reserve; no zero-use or owner-granted allocation claim\",\"ramBytes\":2147483648,\"newBytes\":536870912},{\"name\":\"Observed archive python1270118 and rclone1297077\",\"authority\":\"Fresh21:14 read-only observation; Root conservative growth reserve; no archive/process change\",\"ramBytes\":536870912,\"newBytes\":2147483648},{\"name\":\"Other observed services and unclaimed development growth\",\"authority\":\"Root additional conservative forecast, no global-idle assertion\",\"ramBytes\":536870912,\"newBytes\":536870912}],\"precision\":\"One serial original pure-Python two-module invocation. Not a host reservation or native resource-policy change. Current residuals rechecked by reviewed controller.\"}"
if type(ROOT_DEVICE) is not int or type(ROOT_INODE) is not int or not isinstance(MATERIALIZATION_GIT,str) or re.fullmatch(r"[0-9a-f]{40}",MATERIALIZATION_GIT) is None or not isinstance(RUNTIME_ADMISSION_TEXT,str):raise SystemExit("UNBOUND_PORTABLE32_MATERIALIZATION_OR_FRESH_ADMISSION_NOT_READY")
INPUTS_GIT="2cc937e8c67bcda3f609d8289a6d16d81d125dbc";SOURCE_CLOSURE_GIT="181d02dad1b2b5171816ddae7209b4e330a7ab99"
BASE_SOURCE_COMMIT="940c6d3116b6f6fb1a335d32f705a45976969d8d";BASE_SOURCE_TREE="92e26ea70d5d1b57e19f3b3488314f7cee82d351"
RAM=536870912;CONTROLLER_RAM=134217728;RAM_FORECAST=RAM+CONTROLLER_RAM;NEW=67108864;OS_RESERVE=2147483648
LOG_LIMIT=4194304;CASE_FILE_LIMIT=4194304;CASE_TOTAL_LIMIT=16777216;CASE_ENTRY_CAP=256;RECEIPT_RESERVE=8388608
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
def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}

def selected_python_observation():
 expected=python_expected;p=pathlib.Path(expected["requested"])
 assert sys.version==expected["version"] and tuple(sys.version_info[:3])==(3,12,3) and sys.flags.optimize==0
 assert pathlib.Path(sys.executable).resolve(strict=True)==pathlib.Path(expected["resolved"]) and os.access(p,os.X_OK)
 link=p.lstat();physical=p.resolve(strict=True).stat()
 for name,value in expected["link"].items():assert getattr(link,name)==value,"selected Python link tuple changed:"+name
 for name,value in expected["physical"].items():assert getattr(physical,name)==value,"selected Python binary tuple changed:"+name
 observation=executable_observation(expected["requested"],expected["resolved"],expected["sha256"],expected["bytes"])
 for name,value in expected["link"].items():assert getattr(p.lstat(),name)==value,"selected Python link changed during observation:"+name
 return {"binary":observation,"link":{k:str(getattr(link,k)) if k.endswith("_ns") else getattr(link,k) for k in expected["link"]},"version":sys.version}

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
assert os.getuid()==os.geteuid()==999
root_identity=directory_identity(ROOT);evidence_identity=directory_identity(EVID)
assert (root_identity["dev"],root_identity["inode"])==(ROOT_DEVICE,ROOT_INODE)
assert not os.path.lexists(RESULT) and not os.path.lexists(EVID/(PHASE+".lock"))
iraw,input_identity=read_owned_payload(EVID/"EXECUTION-INPUTS.json",1048576)
craw,closure_identity=read_owned_payload(EVID/"SOURCE-CLOSURE.json",1048576)
mraw,materialization_identity=read_owned_payload(EVID/"materialization.json",8388608)
assert digest(iraw)["git"]==INPUTS_GIT and digest(craw)["git"]==SOURCE_CLOSURE_GIT and digest(mraw)["git"]==MATERIALIZATION_GIT
inputs=json.loads(iraw);closure=json.loads(craw);m=json.loads(mraw)
assert inputs["root"]==str(ROOT) and len(inputs["sourceFiles"])==12 and len({x["path"] for x in inputs["sourceFiles"]})==12
assert sum(x["bytes"] for x in inputs["sourceFiles"])==652696 and all(x["gitMode"]=="100644" for x in inputs["sourceFiles"])
assert inputs["sourceBasis"]["baseCommit"]==BASE_SOURCE_COMMIT and inputs["sourceBasis"]["baseTree"]==BASE_SOURCE_TREE
assert closure["currentInputs"]["count"]==12 and closure["currentInputs"]["logicalBytes"]==652696
assert {x["path"]:{k:x[k] for k in ("git","bytes","sha256")} for x in closure["currentInputs"]["rows"]}=={x["path"]:{k:x[k] for k in ("git","bytes","sha256")} for x in inputs["sourceFiles"]}
assert m["status"]=="MATERIALIZED_EXACT12_PORTABLE32_NOT_RUN" and m["sourceRoot"]==str(SRC)
assert m["baseSourceCommit"]==BASE_SOURCE_COMMIT and m["baseSourceTree"]==BASE_SOURCE_TREE and m["sourceOverlays"]==inputs["sourceBasis"]["overlays"] and m["inputsGit"]==INPUTS_GIT and m["sourceClosureGit"]==SOURCE_CLOSURE_GIT
assert m["rootIdentity"]==root_identity and m["evidenceIdentity"]==evidence_identity
assert m["wholeFamilyCurrentlyAbsent"] and m["ownLockReleased"] and m["lockDescriptorClosed"]
assert len(m["files"])==12 and {x["path"] for x in m["files"]}=={x["path"] for x in inputs["sourceFiles"]}
praw,python_record_identity=read_owned_payload(EVID/"PYTHON-OBSERVATION.json",16384,expected=inputs["pythonTool"]["originalObservation"])
assert praw==inputs["pythonTool"]["rawObservation"].encode(),"original Python observation was rewritten"
python_expected=json.loads(praw)
assert python_expected["requested"]=="/usr/bin/python3" and python_expected["resolved"]=="/usr/bin/python3.12" and python_expected["uid"]==999 and python_expected["optimization"]==0 and python_expected["stableRead"] is True
assert {k:python_expected[k] for k in ("bytes","sha256","version")}=={k:inputs["pythonTool"][k] for k in ("bytes","sha256","version")}
assert len(m["dependencies"])==2 and {x["path"] for x in m["dependencies"]}=={"evidence/SOURCE-CLOSURE.json","controllers/run_original_portable32.py"}
dependency_before={x["path"]:read_owned_payload(ROOT/x["path"],x["actual"]["bytes"],physical=x["actual"])[1] for x in m["dependencies"]}
stage_known=[m["controller"],*[x["last"] for x in m["knownProcessIdentities"]]]
stage_births={(x["pid"],x["startTicks"]) for x in stage_known};stage_groups={x["pgid"] for x in stage_known};stage_sessions={x["sid"] for x in stage_known}
stage_rows=procrows()
assert all((x["pid"],x["startTicks"]) not in stage_births and x["pgid"] not in stage_groups and x["sid"] not in stage_sessions for x in stage_rows.values()),"known materializer/controller family still present"
for row in m["files"]:
 p=SRC/row["path"];assert p.lstat().st_nlink==1
 for parent in [p.parent,*p.parent.parents]:
  if parent==ROOT.parent:break
  directory_identity(parent)
before={x["path"]:bounded_identity(SRC/x["path"],x["actual"]["bytes"]) for x in m["files"]}
assert all(before[x["path"]]==x["actual"] and before[x["path"]]["uid"]==999 and before[x["path"]]["mode"]=="0o600" for x in m["files"])
assert all({k:before[x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
assert before["Scripts/ProductSplit/test_run_paired_acceptance.py"]["git"]=="be3115876ab2278d7cbeba60b50c4e1a6ae59b12"
assert before["Scripts/ProductSplit/Tests/test_shortcut_surface_observer.py"]["git"]=="445843f47f26cb5b6fc2b088dbdb75edf3b1e5c7"
expected_members={**{path:"directory" for path in inputs["sourceDirectories"] if path},**{x["path"]:"file" for x in inputs["sourceFiles"]}}
assert len(expected_members)==24
source_members_before=source_inventory()
assert {x["path"]:x["kind"] for x in source_members_before}==expected_members and all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in source_members_before)
for parent in [SRC,*SRC.parents]:assert not os.path.lexists(parent/".git")
for key in [*inputs["environmentRefusals"],"PYTHONOPTIMIZE"]:
 assert not os.environ.get(key),"unqualified ambient override: "+key
env=os.environ.copy()
explicit={"TMPDIR":str(ROOT/"tmp"),"PYTHONDONTWRITEBYTECODE":"1","PYTHONNOUSERSITE":"1","PYTHONUTF8":"1","PAIRED_TEST_SCOPE":"cross_product","PAIRED_COMMAND_TEST_EVIDENCE":str(CASE_ROOT),"SPLIT_EVIDENCE":str(CASE_ROOT)}
env.update(explicit)
python_before=selected_python_observation()
assert python_before==m["pythonAfter"],"selected Python differs from completed materialization"
assert inputs["modules"][0]["argv"]==["/usr/bin/python3","-B","Scripts/ProductSplit/test_run_paired_acceptance.py","-v"]
assert inputs["modules"][1]["argv"]==["/usr/bin/python3","-B","Scripts/ProductSplit/Tests/test_shortcut_surface_observer.py","-v"]
assert [x["declaredMethods"] for x in inputs["modules"]]==[10,22] and [x["label"] for x in inputs["modules"]]==["paired-command-tests","observer-control-tests"]
admission=json.loads(RUNTIME_ADMISSION_TEXT)
assert admission["phase"]==PHASE and admission["root"]==str(ROOT) and admission["sourceCommit"]==inputs["sourceBasis"]["baseCommit"] and admission["inputsGit"]==INPUTS_GIT
observed=datetime.datetime.fromisoformat(admission["observedAtUTC"].replace("Z","+00:00"))
age=(datetime.datetime.now(datetime.timezone.utc)-observed).total_seconds()
assert -5<=age<=120 and admission["authority"] and admission["namedPeerReviewComplete"] is True
assert admission["ownRAMBytes"]==RAM_FORECAST and admission["ownNEWBytes"]==NEW
assert admission["osRAMReserveBytes"]>=OS_RESERVE and admission["osDiskReserveBytes"]>=OS_RESERVE
assert admission["ordinaryRAMMarginBytes"]>=536870912 and admission["ordinaryDiskMarginBytes"]>=134217728
for peer in admission["peers"]:
 assert peer["name"] and peer["authority"] and type(peer["ramBytes"]) is int and type(peer["newBytes"]) is int and peer["ramBytes"]>=0 and peer["newBytes"]>=0
required_ram=RAM_FORECAST+admission["osRAMReserveBytes"]+admission["ordinaryRAMMarginBytes"]+sum(x["ramBytes"] for x in admission["peers"])
required_disk=NEW+admission["osDiskReserveBytes"]+admission["ordinaryDiskMarginBytes"]+sum(x["newBytes"] for x in admission["peers"])
DISK_MARGIN=required_disk-NEW
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)
assert mem>=required_ram and free>=required_disk and start_alloc+RECEIPT_RESERVE<=NEW
assert procrows()[OWN]["rssBytes"]<=CONTROLLER_RAM
auxiliary_before={rel:directory_identity(ROOT/rel) for rel in ("tmp","evidence/paired-command-cases")}
assert not any((ROOT/"tmp").iterdir()) and not any(CASE_ROOT.iterdir()),"fresh portable fixture tmp/evidence is not empty"
assert env.get("HOME")==os.environ.get("HOME")
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600);fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB)
root_created=True
r={"schema":"hanlin-portable32-original-modules-execution.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"baseSourceCommit":BASE_SOURCE_COMMIT,"baseSourceTree":BASE_SOURCE_TREE,"sourceOverlays":inputs["sourceBasis"]["overlays"],"sourceRoot":str(SRC),"checkoutOrIndexClaim":False,"rootIdentity":root_identity,"evidenceIdentity":evidence_identity,"materialization":digest(mraw),"inputRecord":digest(iraw),"sourceClosure":digest(craw),"pythonObservationRecord":digest(praw),"inertControllerAndDependenciesBefore":dependency_before,"explicitEnvironment":explicit,"HOMEUnmodified":True,"originalSourcePeer":inputs["sourceBasis"]["correctedSourcePeer"],"before":before,"expectedOriginalModules":inputs["modules"],"testOutcome":"PENDING_FULL_RAW_UNITTEST_LOG_REVIEW","nativeExecution":False,"testAssertionsOrSelectorsModified":False,"automaticRetry":False,"retainedSourceRootsAccessedByExecution":False,"pythonBefore":python_before,"stageKnownReturnCheckedAtEntry":{"births":len(stage_births),"groups":len(stage_groups),"sessions":len(stage_sessions),"oneReadOnlySample":True,"independentMaterializerReturnStillExternal":True},"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"admission":admission,"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},"forecast":{"descendantRAMBytes":RAM,"controllerAllowanceBytes":CONTROLLER_RAM,"totalRAMBytes":RAM_FORECAST,"wholeNamespaceBytes":NEW,"requiredRAMBytes":required_ram,"requiredDiskBytes":required_disk,"diskMarginBytes":DISK_MARGIN},"limits":{"prospectiveWholeSeconds":WHOLE_SECONDS,"providerSeconds":450,"hardWholeDeadline":False,"observedFamilyRSSAbortBytes":RAM,"observedControllerRSSAbortBytes":CONTROLLER_RAM,"observedWholeNamespaceAbortBytes":NEW,"mergedLogBytes":LOG_LIMIT,"caseFileBytes":CASE_FILE_LIMIT,"caseTotalBytes":CASE_TOTAL_LIMIT,"caseEntryCap":CASE_ENTRY_CAP,"receiptReserveBytes":RECEIPT_RESERVE,"kernelHardQuota":False,"sampledNotContinuousPeak":True,"sampledFamilyRSSExcludesController":True,"originalChildTimeoutsUnchanged":True,"newOuterModulesSeconds":[180,180]},"commands":[],"errors":[],"aborted":False,"maxSampledFamilyRSSBytes":0,"maxSampledControllerRSSBytes":procrows()[OWN]["rssBytes"],"maximumObservedAllocatedBytes":start_alloc,"knownReadBoundary":"Exact selected interpreter bytes/link plus existing normal Python3.12.3 stdlib environment; no whole-stdlib hash claim or OS sandbox. Existing direct unittest modules retain their original subprocesses/mocks/timeouts. Retained evidence and tmp are owned; no original source/test/harness rewriting."}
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
def case_evidence_capture():
 assert directory_identity(CASE_ROOT)==auxiliary_before["evidence/paired-command-cases"]
 rows=[];total=0
 for parent,dirs,files in os.walk(CASE_ROOT,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<CASE_ENTRY_CAP,"retained original case entry cap exceeded"
   p=pathlib.Path(parent)/name;rel=p.relative_to(CASE_ROOT).as_posix();s=p.lstat()
   assert rel.split("/")[0] in inputs["caseDirectories"],"unexpected original case evidence namespace"
   assert s.st_uid==999 and not stat.S_ISLNK(s.st_mode),"unsafe retained original case evidence"
   if stat.S_ISDIR(s.st_mode):
    rows.append({"path":rel,"kind":"directory","identity":directory_identity(p)})
   else:
    assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and s.st_size<=CASE_FILE_LIMIT,"nonregular or oversized original case evidence"
    total+=s.st_size;assert total<=CASE_TOTAL_LIMIT,"retained original case bytes exceed16MiB"
    actual=bounded_identity(p,CASE_FILE_LIMIT);assert "capture" not in actual,"original case bounded read incomplete"
    rows.append({"path":rel,"kind":"file","identity":actual})
 assert directory_identity(ROOT/"tmp")==auxiliary_before["tmp"]
 temporary=[]
 for p in sorted((ROOT/"tmp").iterdir(),key=lambda x:x.name):
  assert len(temporary)<CASE_ENTRY_CAP,"bounded original temporary residue entry cap exceeded"
  s=p.lstat();assert s.st_uid==999
  temporary.append({"name":p.name,"kind":"symlink" if stat.S_ISLNK(s.st_mode) else "directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","bytes":s.st_size,"target":os.readlink(p) if stat.S_ISLNK(s.st_mode) else None})
 return {"entries":sorted(rows,key=lambda x:x["path"]),"logicalBytes":total,"originalCaseDirectories":sorted(p.name for p in CASE_ROOT.iterdir()),"temporaryResidue":temporary,"temporaryResidueDeleted":False,"temporaryLinksFollowed":False}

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
    if used+RECEIPT_RESERVE>NEW:raise RuntimeError("owned whole namespace plus receipt reserve exceeded")
    if shutil.disk_usage(ROOT).free<DISK_MARGIN+RECEIPT_RESERVE:raise RuntimeError("named disk residual/margin exhausted")
   own_rss=procrows()[OWN]["rssBytes"];r["maxSampledControllerRSSBytes"]=max(r["maxSampledControllerRSSBytes"],own_rss)
   if own_rss>CONTROLLER_RAM:raise RuntimeError("owned controller RSS observation exceeded")
   if rss>RAM:raise RuntimeError("owned descendant RSS observation exceeded")
   if logpath.stat().st_size>LOG_LIMIT:raise RuntimeError("merged log exceeds4MiB")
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
  command["ordinaryModuleNonzero"]=command["returncode"]!=0
 return command
try:
 for module in inputs["modules"]:
  command=run_command(module["label"],module["argv"],180)
  checked=observe_source();command["sourceAfter"]=checked
  assert checked==before,"original portable module modified a declared source identity"
  current_members=source_inventory()
  assert all((SRC/p).lstat().st_nlink==1 for p in before) and current_members==source_members_before,"original twelve-file namespace changed"
  command["pythonAfter"]=selected_python_observation();assert command["pythonAfter"]==python_before,"selected Python changed after module"
  command["caseEvidenceAfter"]=case_evidence_capture()
  assert allocated(ROOT)+RECEIPT_RESERVE<=NEW and shutil.disk_usage(ROOT).free>=DISK_MARGIN+RECEIPT_RESERVE
  command["custodyClosedBeforeNextModule"]=True
 r["originalCommandsPreservedAll12Identities"]=True
 r["status"]="ORIGINAL_TWO_MODULES_RETURNED_FINAL_CUSTODY_AND_LOG_REVIEW_PENDING"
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
   r["after"]=observe_source();r["all12OriginalInputsPreserved"]=source_preserved(r["after"]) and all((SRC/p).lstat().st_nlink==1 for p in before)
   r["sourceInventoryAfter"]=source_inventory();r["all24SourceEntriesPreserved"]=r["sourceInventoryAfter"]==source_members_before
   if not r["all12OriginalInputsPreserved"] or not r["all24SourceEntriesPreserved"]:r["errors"].append("original input or namespace custody incomplete")
   control_before={"EXECUTION-INPUTS.json":input_identity,"SOURCE-CLOSURE.json":closure_identity,"materialization.json":materialization_identity,"PYTHON-OBSERVATION.json":python_record_identity}
   r["controlFilesAfter"]={name:read_owned_payload(EVID/name,old["bytes"],physical=old)[1] for name,old in control_before.items()}
   r["controlFilesPreserved"]=r["controlFilesAfter"]==control_before
   r["inertControllerAndDependenciesAfter"]={name:read_owned_payload(ROOT/name,old["bytes"],physical=old)[1] for name,old in dependency_before.items()}
   r["inertControllerAndDependenciesPreserved"]=r["inertControllerAndDependenciesAfter"]==dependency_before
   r["caseEvidenceAfter"]=case_evidence_capture();r["fixtureResidueDeletedByController"]=False;r["finalOutputs"]={}
  except BaseException as exc:error("final bounded source",exc)
  try:
   r["pythonAfter"]=selected_python_observation();r["selectedPythonPreserved"]=r["pythonAfter"]==python_before
   if not r["selectedPythonPreserved"]:r["errors"].append("selected Python identity changed")
  except BaseException as exc:error("final tool",exc)
  try:
   for command in r["commands"]:
    command["finalLog"]=log_capture(pathlib.Path(command["logPath"]),r["wholeFamilyCurrentlyAbsent"])
    if command["finalLog"].get("capture")!="COMPLETE_STABLE":r["errors"].append("final log not fully captured:"+command["label"])
   r["allocatedBytesBeforeReceipt"]=allocated(ROOT);r["childrenMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
   r["receiptAllocationReserveBytes"]=RECEIPT_RESERVE
   r["controllerMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
   if r["controllerMaximumRSSKiB"]*1024>CONTROLLER_RAM:r["errors"].append("controller high-water RSS exceeds128MiB allowance")
   if r["allocatedBytesBeforeReceipt"]+RECEIPT_RESERVE>NEW:r["errors"].append("terminal whole namespace plus8MiB receipt reserve exceeds64MiB bound")
   if shutil.disk_usage(ROOT).free<DISK_MARGIN+RECEIPT_RESERVE:r["errors"].append("terminal named disk residual/margin exhausted")
  except BaseException as exc:error("final log/resources",exc)
 finally:
  try:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:error("unlock",exc)
  finally:
   try:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:error("close lock",exc)
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-wall_start;r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 custody_complete=not r["aborted"] and not r["errors"] and len(r["commands"])==2 and all(x.get("custodyClosedBeforeNextModule") for x in r["commands"]) and r.get("originalCommandsPreservedAll12Identities") and r["wholeFamilyCurrentlyAbsent"] and r.get("all12OriginalInputsPreserved") and r.get("all24SourceEntriesPreserved") and r.get("controlFilesPreserved") and r.get("inertControllerAndDependenciesPreserved") and r.get("selectedPythonPreserved") and r["ownLockReleased"] and r["lockDescriptorClosed"] and receipt_parent_is_owned()
 passed=custody_complete and all(x["returncode"]==0 for x in r["commands"])
 r["bothModuleResultsRetained"]=len(r["commands"])==2 and all(x.get("returncode") is not None and x.get("finalLog",{}).get("capture")=="COMPLETE_STABLE" for x in r["commands"])
 r["status"]="ORIGINAL_MODULE_COMMANDS_AND_CUSTODY_COMPLETE_UNITTEST_LOG_REVIEW_PENDING" if passed else "ORIGINAL_MODULE_NONZERO_CUSTODY_COMPLETE_RAW_OUTCOMES_RETAINED" if custody_complete else "ORIGINAL_MODULE_EXECUTION_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>8388608 or not receipt_parent_is_owned():
  print(json.dumps({"status":"FAILED_RECEIPT_SIZE_OR_NAMESPACE_CUSTODY_NOT_WRITTEN","receiptPath":str(RESULT),"fullRecordIdentity":digest(body),"completeReceiptSaved":False,"sourceRoot":str(SRC),"controller":r["controller"],"knownIdentityCount":len(r["knownProcessIdentities"]),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"originalSourcesOutputsAndLogsRetained":True,"noPASSOrCapacityReturn":True},ensure_ascii=False))
  raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"commands":[{"label":x["label"],"returncode":x["returncode"],"elapsedSeconds":x.get("elapsedSeconds"),"log":x.get("finalLog")} for x in r["commands"]],"outputs":r.get("finalOutputs"),"elapsedSeconds":r["elapsedSeconds"],"maxSampledFamilyRSSBytes":r["maxSampledFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"errors":r["errors"]},ensure_ascii=False))
if not passed:raise SystemExit(1)
