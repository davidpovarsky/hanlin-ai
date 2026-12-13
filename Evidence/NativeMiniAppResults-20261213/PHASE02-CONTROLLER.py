import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-ts-native-results-uid999-3be487f3-01")
SRC=ROOT/"source";CWD=SRC;EVID=ROOT/"evidence"
PHASE="generate-check-tests-02";RESULT=EVID/(PHASE+".json")
ROOT_DEVICE=2049;ROOT_INODE=5272394;MATERIALIZATION_GIT="5d0fef55d2274233a94814553170f805a4f2b7bd"
INPUTS_GIT="84aad90d15c76a9b918a2368a1a59157358e4824"
RECEIVING_GIT="711ef1226069e85d1ed346bdf38e79db0a8802f3"
COMPILER_RECEIPT_GIT="8ec4f8f2ba9cdf9e9cca4fbff9f2b945c84350da"
COMPILER_SUPPLEMENT_GIT="341abd2377ba24db04c6417a3677441cc7083595";COMPILER_SUPPLEMENT_BYTES=8713;COMPILER_SUPPLEMENT_SHA256="0c8b1155134a483a2828ae0d1936071086c43a589b6e4eecd2a5cf5645befcbe"
TOOL_ENVIRONMENT_GIT="7ce9a07c3ada415ffcae4bce5a973cb738b051a6"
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
def capture157():
 return {path:bounded_identity(SRC/path,before[path]["bytes"]+(LOG_LIMIT if path in allowed_changes else 1048576)) for path in before}
def source_inventory():
 rows=[]
 try:
  for parent,dirs,files in os.walk(SRC,followlinks=False):
   for name in sorted(dirs+files):
    if len(rows)>=512:return {"complete":False,"entries":rows,"error":"selected source membership exceeds512 entries"}
    p=pathlib.Path(parent)/name;s=p.lstat()
    rows.append({"path":p.relative_to(SRC).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","symlink":stat.S_ISLNK(s.st_mode),"uid":s.st_uid,"nlink":s.st_nlink,"mode":oct(stat.S_IMODE(s.st_mode))})
  return {"complete":True,"entries":sorted(rows,key=lambda x:x["path"])}
 except (OSError,ValueError) as exc:return {"complete":False,"entries":rows,"error":type(exc).__name__+": "+str(exc)}
def membership_matches(observation):
 expected={**{path:"directory" for path in inputs["sourceDirectories"] if path},**{path:"file" for path in before}}
 return observation["complete"] and {x["path"]:x["kind"] for x in observation["entries"]}==expected and all(not x["symlink"] and x["uid"]==999 and (x["kind"]!="file" or x["nlink"]==1) for x in observation["entries"])
def temporary_state():
 rows=[]
 try:
  for folder in ("tmp","xdg-cache","xdg-config"):
   with os.scandir(ROOT/folder) as entries:
    for entry in entries:
     if len(rows)>=64:return {"complete":False,"entries":rows,"error":"owned temporary/cache entry observation cap64"}
     s=entry.stat(follow_symlinks=False)
     rows.append({"path":folder+"/"+entry.name,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"uid":s.st_uid})
  return {"complete":True,"entries":sorted(rows,key=lambda x:x["path"])}
 except (OSError,ValueError) as exc:return {"complete":False,"entries":rows,"error":type(exc).__name__+": "+str(exc)}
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
 if used+RECEIPT_RESERVE>NEW:raise RuntimeError(stage+": complete owned namespace plus8MiB receipt reserve exceeds2GiB")
 if free<DISK_MARGIN+RECEIPT_RESERVE:raise RuntimeError(stage+": disk margin plus receipt reserve unavailable")
 return observation
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
preflight_entry={"schema":"hanlin-ts-original157-preflight-entry.v1","at":now(),"phase":PHASE,"status":"PREFLIGHT_ENTERED_NOT_QUALIFIED","root":str(ROOT),"phaseResultPath":str(RESULT),"uid":os.getuid(),"euid":os.geteuid(),"controller":procrows().get(OWN),"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version,"originalCommandCount":0,"phaseReceiptWritten":False,"subreaperQualification":"NOT_YET_REQUESTED_BY_THIS_PHASE"}
print(json.dumps(preflight_entry,ensure_ascii=False),flush=True)
assert preflight_entry["controller"] is not None,"controller birth identity unavailable before preflight"
assert ROOT_DEVICE is not None and ROOT_INODE is not None and MATERIALIZATION_GIT is not None,"actual materialization/root bindings are not qualified"
assert os.getuid()==os.geteuid()==999 and ROOT.lstat().st_uid==999 and not ROOT.is_symlink()
assert (ROOT.lstat().st_dev,ROOT.lstat().st_ino)==(ROOT_DEVICE,ROOT_INODE)
for p in (ROOT,SRC,EVID,ROOT/"tmp",ROOT/"xdg-cache",ROOT/"xdg-config"):
 assert p.is_dir() and not p.is_symlink() and p.resolve()==p and p.lstat().st_uid==999
assert not RESULT.exists() and not RESULT.is_symlink()
iraw=(EVID/"EXECUTION-INPUTS.json").read_bytes();assert digest(iraw)["git"]==INPUTS_GIT
inputs=json.loads(iraw);assert inputs["schema"]=="hanlin-ts-original157-execution-inputs.v1"
assert inputs["root"]==str(ROOT) and inputs["receivingCommit"]=="d78f6b9e4036246d8172d0d67f856f1cea530802" and inputs["receivingTree"]=="438e2a4961efccbeabed07d4ae5c79c30aace526"
assert len(inputs["sourceFiles"])==157 and sum(x["bytes"] for x in inputs["sourceFiles"])==7594984
receiving_raw=(EVID/"RECEIVING-BINDING.json").read_bytes();assert digest(receiving_raw)["git"]==RECEIVING_GIT
receiving=json.loads(receiving_raw);assert receiving["receiving"]["commit"]==inputs["receivingCommit"] and receiving["receiving"]["tree"]==inputs["receivingTree"]
assert receiving["literalSelectedIntersection"]==[] and receiving["wholeRootInverse"]["exact"]
compiler_raw=(EVID/"COMPILER-TUPLE-CLOSURE.json").read_bytes();assert digest(compiler_raw)["git"]==COMPILER_RECEIPT_GIT
compiler=json.loads(compiler_raw)
assert compiler["status"]=="PASS" and compiler["root"]==inputs["originalCompiler"]["root"] and compiler["complete151TuplesMatchPredecessor"] and compiler["wholeSetStableAtReturn"]
assert len(compiler["fileRows"])==151 and len(compiler["directories"])==20 and len(compiler["symlinks"])==3
supplement_path=EVID/"COMPILER-NAMESPACE-SUPPLEMENT-02.json"
supplement_expected={"bytes":COMPILER_SUPPLEMENT_BYTES,"git":COMPILER_SUPPLEMENT_GIT,"sha256":COMPILER_SUPPLEMENT_SHA256}
supplement_identity=bounded_identity(supplement_path,COMPILER_SUPPLEMENT_BYTES)
assert "capture" not in supplement_identity and {k:supplement_identity[k] for k in ("bytes","git","sha256")}==supplement_expected,"pinned compiler supplement stable identity mismatch"
with os.fdopen(os.open(supplement_path,os.O_RDONLY|os.O_NOFOLLOW),"rb") as stream:supplement_raw=stream.read(COMPILER_SUPPLEMENT_BYTES+1)
assert digest(supplement_raw)==supplement_expected and bounded_identity(supplement_path,COMPILER_SUPPLEMENT_BYTES)==supplement_identity,"pinned compiler supplement changed while read"
compiler_supplement=json.loads(supplement_raw)
assert compiler_supplement["schema"]=="hanlin-ts-compiler-namespace-supplement.v1" and compiler_supplement["root"]==compiler["root"]
assert compiler_supplement["originalClosure"]==digest(compiler_raw)
assert compiler_supplement["failedObservation"]=={"bytes":206161,"git":"2d68525c0b1ae6a1a66a495c982861f6d10e9abc","sha256":"0cd5fdc9f42bd238039b2fbecb223d3274136d34893bdc4258177b597bb01b56"}
assert (compiler_supplement["historicalMembers"],compiler_supplement["supplementMembers"],compiler_supplement["wholeMembers"])==(173,26,199)
assert len(compiler_supplement["fileRows"])==8 and len(compiler_supplement["directories"])==18 and compiler_supplement["symlinks"]==[]
assert compiler_supplement["fileBytes"]==4525496 and sum(x[7] for x in compiler_supplement["fileRows"])==4525496
assert all(len(x)==13 for x in compiler_supplement["fileRows"]) and all(len(x)==11 for x in compiler_supplement["directories"])
assert all(x[7]<=16777216 and x[6]==1 for x in compiler_supplement["fileRows"])
original_root_tuple=next(x for x in compiler["directories"] if x[0]=="")
assert compiler_supplement["rootTupleBefore"]==compiler_supplement["rootTupleAfter"]==original_root_tuple and compiler_supplement["rootTupleMatchesOriginalClosure"]
compiler_original_members={x[0] for x in compiler["fileRows"]}|{x[0] for x in compiler["directories"] if x[0]}|{x["path"] for x in compiler["symlinks"]}
supplement_paths=[x[0] for x in compiler_supplement["fileRows"]]+[x[0] for x in compiler_supplement["directories"]]
assert all(isinstance(rel,str) and rel not in ("",".") and not pathlib.PurePosixPath(rel).is_absolute() and ".." not in pathlib.PurePosixPath(rel).parts and pathlib.PurePosixPath(rel).as_posix()==rel for rel in supplement_paths)
compiler_supplement_members=set(supplement_paths)
assert len(compiler_original_members)==173 and len(compiler_supplement_members)==len(supplement_paths)==26
assert compiler_original_members.isdisjoint(compiler_supplement_members) and len(compiler_original_members|compiler_supplement_members)==199
traw=(EVID/"ORIGINAL-TOOL-ENVIRONMENT.json").read_bytes();assert digest(traw)["git"]==TOOL_ENVIRONMENT_GIT
tool_receipt=json.loads(traw);tools={"executables":[x for x in tool_receipt["executables"] if x["name"]=="node"]}
assert len(tools["executables"])==1 and tools["executables"][0]=={k:v for k,v in inputs["node"].items() if k not in ("gitBinaryIdentity","originalToolEnvironmentGit","versionAttributedToOriginalReceipt","currentPhysicalMatch")}
mraw=(EVID/"materialization.json").read_bytes();assert digest(mraw)["git"]==MATERIALIZATION_GIT
m=json.loads(mraw)
assert m["schema"]=="hanlin-ts-original157-materialization.v1" and m["status"]=="MATERIALIZED_EXACT157_ORIGINAL_PRODUCER_NOT_RUN" and not m["errors"]
assert m["sourceCommit"]==inputs["receivingCommit"] and m["sourceTree"]==inputs["receivingTree"]
assert m["inputsGit"]==INPUTS_GIT and m["sourceFiles"]==157 and m["sourceBytes"]==7594984
assert m["rootIdentity"]["dev"]==ROOT_DEVICE and m["rootIdentity"]["inode"]==ROOT_INODE and m["uid"]==999
assert m["wholeFamilyCurrentlyAbsent"] and m["ownLockReleased"] and m["lockDescriptorClosed"]
before=m["after"];expected={x["path"]:x for x in inputs["sourceFiles"]}
assert set(before)==set(expected)
for path,x in expected.items():
 assert {k:before[path][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")}
 assert before[path]["uid"]==999 and before[path]["mode"]=="0o600"
allowed_changes={x["path"] for x in inputs["allowedGenerationOutputs"]}
assert allowed_changes=={"Scripts/MiniApps/scriptwidget/original-api.d.ts","Scripts/MiniApps/scriptwidget/native-api.json"}
source_paths=sorted(set(before)-allowed_changes);assert len(source_paths)==155
commands=[
 {"name":"generate","argv":["/usr/local/bin/node","Scripts/MiniApps/generate-scriptwidget-service-types.mjs"]},
 {"name":"check","argv":["/usr/local/bin/node","Scripts/MiniApps/generate-scriptwidget-service-types.mjs","--check"]},
 {"name":"strict","argv":["/usr/local/bin/node","--test","Scripts/MiniApps/Tests/scriptwidget-services.test.mjs"]},
 {"name":"compiler-jsvm","argv":["/usr/local/bin/node","--test","Scripts/MiniApps/test-native-presentations.mjs"]},
]
assert [x["argv"] for x in commands]==[x["argv"] for x in inputs["commands"]]
for item in commands:
 item["logPath"]=str(EVID/(PHASE+"-"+item["name"]+".log"))
 p=pathlib.Path(item["logPath"]);assert not p.exists() and not p.is_symlink()
assert capture157()==before
inventory_before=source_inventory();assert membership_matches(inventory_before)
temp_before=temporary_state();assert temp_before["complete"] and not temp_before["entries"]
env=os.environ.copy()
for key in inputs["environmentRefusals"]:assert not env.get(key),"unexpected Node override: "+key
explicit_environment={key:(str(ROOT)+value[4:] if value.startswith("ROOT/") else value) for key,value in inputs["explicitEnvironment"].items()}
env.update(explicit_environment)
assert env["HANLIN_AUTHORING_TYPESCRIPT"]==str(pathlib.Path(compiler["root"])/inputs["originalCompiler"]["wrapper"])
tools_before=tool_observation();compiler_before=compiler_observation()
assert tools_before==m["nodeAfter"],"current Node identity differs from materialization"
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)
assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=None;lock_acquired=False
r={"schema":"hanlin-ts-original157-generate-check-tests.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"sourceCommit":m["sourceCommit"],"sourceTree":m["sourceTree"],"sourceRoot":str(SRC),"sourceOverlays":inputs["candidateMapGit"],"cwd":str(CWD),"commandPlan":commands,"explicitEnvironment":explicit_environment,"HOMEReassigned":False,"materialization":digest(mraw),"inputs":digest(iraw),"receivingBinding":digest(receiving_raw),"originalToolReceipt":digest(traw),"compilerTupleClosure":digest(compiler_raw),"compilerNamespaceSupplement":digest(supplement_raw),"preflightEntry":preflight_entry,"before":before,"sourceMembershipBefore":inventory_before,"temporaryStateBefore":temp_before,"toolsBefore":tools_before,"compilerBefore":compiler_before,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},"forecast":{"RAMBytes":RAM,"NEWBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN,"evidenceReceiptReserveBytes":RECEIPT_RESERVE,"namespaceAccounting":"Full owned namespace including staged157/fetch evidence, not only execution increment.","externalReservations":"Root must qualify current other-owner allocations; no old OpenUI reservation is carried."},"limits":{"originalPerCommandSeconds":WORK_SECONDS,"prospectiveWholeSeconds":WHOLE_SECONDS,"providerBudgetSeconds":720,"hardWholeDeadline":False,"observedFamilyRSSAbortBytes":RAM,"observedNamespaceNEWAbortBytes":NEW,"kernelHardQuota":False,"sampledNotContinuousPeak":True,"logCaptureLimitBytes":LOG_LIMIT,"receiptSerializationLimitBytes":RECEIPT_RESERVE,"sourceInventoryEntryCap":512},"prospectiveTestRegistrations":inputs["expectedSourceDeclarations"],"commands":[],"timedOut":False,"aborted":False,"errors":[],"maxSampledFamilyRSSBytes":0,"maximumObservedAllocatedBytes":start_alloc,"resourceCheckpoints":[]}
proc=None;current=None;t0=time.monotonic();postbuild=None
try:
 lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 for index,item in enumerate(commands):
  current=None;r["nextOriginalCommand"]=item["name"]
  if time.monotonic()-t0>=WHOLE_SECONDS:
   r["timedOut"]=True;raise TimeoutError("prospective whole budget reached before next original command")
  assert not family(),"owned descendant remains before next command"
  stage_before=capture157()
  assert stage_before==(before if index==0 else postbuild),"selected157 identities changed before original command"
  assert membership_matches(source_inventory())
  assert tool_observation()==tools_before and compiler_observation()==compiler_before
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
  current["after"]=capture157();current["sourceMembershipAfter"]=source_inventory();current["temporaryStateAfter"]=temporary_state()
  current["toolsAfter"]=tool_observation();current["compilerAfter"]=compiler_observation()
  require_budget("after-"+item["name"])
  assert current["returncode"]==0,"original "+item["name"]+" returned nonzero"
  assert membership_matches(current["sourceMembershipAfter"]),"selected157 membership/type changed"
  assert all(current["after"][path]==before[path] for path in source_paths),"one of155 immutable source identities changed"
  assert current["toolsAfter"]==tools_before and current["compilerAfter"]==compiler_before
  assert current["temporaryStateAfter"]["complete"] and not current["temporaryStateAfter"]["entries"],"original fixture temporary/cache entries retained"
  if index==0:
   assert all("capture" not in current["after"][path] for path in allowed_changes),"generated output capture incomplete"
   changes=sorted(path for path in allowed_changes if any(current["after"][path][k]!=before[path][k] for k in ("bytes","git","sha256")))
   current["changedGeneratedContents"]=changes
   assert set(changes)==allowed_changes,"original two stale output changes differ from the declared boundary"
   postbuild=current["after"];r["postGeneration157"]=postbuild
   current["other155SourceIdentitiesExact"]=True
  else:
   assert current["after"]==postbuild,"original check/test changed one of157 source/output identities"
   current["all157PostGenerationIdentitiesPreserved"]=True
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
   r["after"]=capture157();r["sourceMembershipAfter"]=source_inventory();r["temporaryStateAfter"]=temporary_state()
   r["all155ImmutableSourceIdentitiesPreserved"]=all(r["after"][path]==before[path] for path in source_paths)
   r["all157PostGenerationIdentitiesPreserved"]=postbuild is not None and r["after"]==postbuild
   r["sourceMembership157Exact"]=membership_matches(r["sourceMembershipAfter"])
   if not r["all155ImmutableSourceIdentitiesPreserved"] or not r["all157PostGenerationIdentitiesPreserved"] or not r["sourceMembership157Exact"]:r["errors"].append("final selected source/output custody incomplete or changed")
   if not r["temporaryStateAfter"]["complete"] or r["temporaryStateAfter"]["entries"]:r["errors"].append("original fixture temporary/cache entries retained or unknown")
  except BaseException as exc:capture_error("final source and partial-output observation",exc)
  try:
   r["toolsAfter"]=tool_observation();r["compilerAfter"]=compiler_observation()
   r["selectedToolsPreserved"]=r["toolsAfter"]==tools_before;r["originalCompiler151Preserved"]=r["compilerAfter"]==compiler_before
   if not r["selectedToolsPreserved"] or not r["originalCompiler151Preserved"]:r["errors"].append("original selected Node/compiler identity changed")
  except BaseException as exc:capture_error("final Node/compiler observation",exc)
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
 if len(r["commands"])==4 and all(x.get("returncode")==0 and x.get("status")=="RETURNED_ZERO_CUSTODY_VERIFIED" for x in r["commands"]) and not r["aborted"] and not r["errors"] and r["wholeFamilyCurrentlyAbsent"] and r.get("all155ImmutableSourceIdentitiesPreserved") and r.get("all157PostGenerationIdentitiesPreserved") and r.get("sourceMembership157Exact") and r.get("selectedToolsPreserved") and r.get("originalCompiler151Preserved") and r.get("terminalNEWBudgetWithReceiptReservePassed") and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and all(x.get("capture")=="COMPLETE_STABLE" for x in r.get("logs",[])):
  r["status"]="ORIGINAL_GENERATION_CHECK_AND_TEST_COMMANDS_RETURNED_ZERO_CUSTODY_PASS_TAP_REVIEW_PENDING"
 else:r["status"]="BUILD_TEST_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE:
  print(json.dumps({"status":"RECEIPT_SIZE_REFUSED_CUSTODY_INCOMPLETE","receiptBytes":len(body),"receiptLimitBytes":RECEIPT_RESERVE,"receiptWritten":False,"controller":r["controller"],"knownProcessIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"]},ensure_ascii=False));raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"commandReturnCodes":[x.get("returncode") for x in r["commands"]],"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledFamilyRSSBytes":r["maxSampledFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"receiptReserveBytes":RECEIPT_RESERVE,"actualTAPReview":r["actualTAPReview"],"logs":r.get("logs"),"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="ORIGINAL_GENERATION_CHECK_AND_TEST_COMMANDS_RETURNED_ZERO_CUSTODY_PASS_TAP_REVIEW_PENDING":raise SystemExit(1)
