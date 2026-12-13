# REVIEW ONLY: exact control view. The self-contained runnable body is Git 93ca8ac0bf643cae0e54676bafc9f348a39f6189.
# The placeholder below is intentionally not valid manifest JSON; do not execute this review view.
import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,base64,ast
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-appintents-widget-parameter-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";RESULT=EVID/"generation-check-01.json";LOCK=ROOT/"generation-check-01.lock"
RAM=134217728;NEW=16777216;RECEIPT_RESERVE=2097152;ENTRY_RAM=1073741824;DISK_MARGIN=67108864
WORK_SECONDS=30;WHOLE_SECONDS=120;PROVIDER_SECONDS=150;LOG_LIMIT=262144;SOURCE_LIMIT=1048576;ENTRY_CAP=64
INPUT_JSON = "REVIEW_ONLY_NOT_AN_EXECUTABLE_INPUT"
MANIFEST=json.loads(INPUT_JSON)
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}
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

def require(ok,message):
 if not ok:raise RuntimeError(message)
def tuple_of(s):
 return (s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns,s.st_blocks,s.st_nlink)
def directory_identity(p):
 s=p.lstat()
 require(stat.S_ISDIR(s.st_mode) and not p.is_symlink() and p.resolve()==p,"directory is missing, linked or not real: "+str(p))
 return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode))}
def owned_directory(p):
 value=directory_identity(p)
 require(value["uid"]==999 and stat.S_IMODE(p.lstat().st_mode)&0o777==0o700,"owned directory is not private UID999: "+str(p))
 require(value["dev"]==root_anchor["dev"],"owned directory changed filesystem")
 return value
def source_path(relative,parents_required=True):
 path=pathlib.PurePosixPath(relative)
 require(not path.is_absolute() and path.parts and all(x not in ("",".","..") for x in path.parts),"invalid relative source path")
 out=SRC.joinpath(*path.parts)
 if parents_required:
  for p in [SRC,*[SRC.joinpath(*path.parts[:i]) for i in range(1,len(path.parts))]]:owned_directory(p)
 return out
def ensure_source_parent(relative):
 parts=pathlib.PurePosixPath(relative).parts
 for i in range(1,len(parts)):
  p=SRC.joinpath(*parts[:i])
  if not os.path.lexists(p):p.mkdir(mode=0o700)
  owned_directory(p)
def namespace_snapshot():
 require(directory_identity(ROOT)==root_anchor,"owned root physical anchor changed")
 queue=[ROOT];entries=[];allocated_bytes=0;seen=set()
 while queue:
  parent=queue.pop(0);owned_directory(parent)
  s=parent.lstat();key=(s.st_dev,s.st_ino)
  if key not in seen:allocated_bytes+=s.st_blocks*512;seen.add(key)
  with os.scandir(parent) as stream:
   for entry in stream:
    require(len(entries)<ENTRY_CAP,"owned namespace entry cap exceeded")
    p=parent/entry.name;s=entry.stat(follow_symlinks=False)
    require(not entry.is_symlink() and s.st_uid==999 and s.st_dev==root_anchor["dev"],"foreign or linked entry in owned namespace: "+str(p))
    kind="directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other"
    require(kind!="other","nonregular owned entry: "+str(p))
    if kind=="directory":
     require(stat.S_IMODE(s.st_mode)&0o777==0o700,"owned directory permission changed")
     queue.append(p)
    else:require(stat.S_IMODE(s.st_mode)==0o600 and s.st_nlink==1,"owned file mode/link count changed")
    key=(s.st_dev,s.st_ino)
    if key not in seen:allocated_bytes+=s.st_blocks*512;seen.add(key)
    entries.append({"path":str(p.relative_to(ROOT)),"type":kind,"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"nlink":s.st_nlink,"allocatedBytes":s.st_blocks*512})
 return {"entryCount":len(entries),"allocatedBytes":allocated_bytes,"entries":sorted(entries,key=lambda x:x["path"])}
def require_source_membership(observation):
 actual=sorted(x["path"][7:] for x in observation["entries"] if x["type"]=="file" and x["path"].startswith("source/"))
 require(actual==sorted(expected),"source membership differs from exactly five original paths")
def capture5():
 out={}
 for relative in expected:
  try:
   p=source_path(relative);s=p.lstat()
   require(s.st_uid==999 and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==0o600,"source owner/mode/link changed")
   out[relative]=bounded_identity(p,SOURCE_LIMIT)
  except (OSError,RuntimeError) as exc:out[relative]={"capture":"UNAVAILABLE","error":type(exc).__name__+": "+str(exc)}
 return out
def content(path,maximum,observed=None):
 first=bounded_identity(path,maximum)
 require("capture" not in first,"bounded complete stable content unavailable: "+str(path))
 if observed is not None:require(first==observed,"content identity changed before capture: "+str(path))
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW)
 with os.fdopen(fd,"rb") as stream:raw=stream.read(maximum+1)
 require(len(raw)<=maximum and digest(raw)=={k:first[k] for k in ("bytes","git","sha256")},"bounded content length/hash changed")
 require(bounded_identity(path,maximum)==first,"content physical identity changed during capture")
 return raw
def capture_log(path,closed):
 if not os.path.lexists(path):return {"path":str(path),"capture":"MISSING"}
 if not closed:
  s=path.lstat();return {"path":str(path),"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":s.st_size,"reason":"owned descendant closure incomplete"}
 value=bounded_identity(path,LOG_LIMIT)
 if "capture" in value:return {"path":str(path),**value}
 raw=content(path,LOG_LIMIT,value)
 return {"path":str(path),"capture":"COMPLETE_STABLE",**value,"text":raw.decode("utf-8")}
def python_observation():
 requested=pathlib.Path("/usr/bin/python3");resolved=requested.resolve(strict=True)
 require(pathlib.Path(sys.executable).resolve(strict=True)==resolved,"controller and original commands must use the same /usr/bin/python3")
 s=resolved.lstat()
 require(stat.S_ISREG(s.st_mode) and not resolved.is_symlink() and s.st_uid==0 and not s.st_mode&0o022 and 0<s.st_size<=33554432,"system Python executable is not a qualified bounded regular root-owned file")
 sha=hashlib.sha256();git=hashlib.sha1(b"blob "+str(s.st_size).encode()+bytes([0]));length=0
 fd=os.open(resolved,os.O_RDONLY|os.O_NOFOLLOW)
 with os.fdopen(fd,"rb") as stream:
  require(tuple_of(os.fstat(stream.fileno()))==tuple_of(s),"Python changed before open")
  while True:
   chunk=stream.read(min(1048576,33554433-length))
   if not chunk:break
   length+=len(chunk);require(length<=33554432,"Python binary exceeded bound");sha.update(chunk);git.update(chunk)
  require(tuple_of(os.fstat(stream.fileno()))==tuple_of(s),"Python changed during read")
 require(length==s.st_size and tuple_of(resolved.lstat())==tuple_of(s) and requested.resolve(strict=True)==resolved,"Python path/content identity changed")
 return {"path":str(requested),"resolved":str(resolved),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":length,"sha256":sha.hexdigest(),"git":git.hexdigest(),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns)}
def memory_available():
 with open("/proc/meminfo","rb") as stream:raw=stream.read(65537)
 require(len(raw)<=65536,"meminfo capture exceeds bound")
 return int(next(x.split()[1] for x in raw.decode().splitlines() if x.startswith("MemAvailable:")))*1024
def require_budget(stage):
 observation=namespace_snapshot();used=observation["allocatedBytes"];free=shutil.disk_usage(ROOT).free
 rows=procrows();members=family();own=rows.get(OWN)
 require(own is not None and own["startTicks"]==r["controller"]["startTicks"],"controller birth identity changed or unavailable")
 rss=own["rssBytes"]+sum(x["rssBytes"] for x in members)
 r["maxSampledControllerPlusFamilyRSSBytes"]=max(r["maxSampledControllerPlusFamilyRSSBytes"],rss)
 r["maximumObservedOwnedAllocatedBytes"]=max(r["maximumObservedOwnedAllocatedBytes"],used)
 require(len(r["resourceCheckpoints"])<64,"resource checkpoint count exceeded")
 value={"at":now(),"stage":stage,"ownedAllocatedBytes":used,"freeBytes":free,"sampledControllerPlusFamilyRSSBytes":rss,"receiptReserveBytes":RECEIPT_RESERVE}
 r["resourceCheckpoints"].append(value)
 require(rss<=RAM,"sampled controller and descendant RSS exceeds128MiB")
 require(used+RECEIPT_RESERVE<=NEW,"owned namespace plus2MiB receipt reserve exceeds16MiB")
 require(free>=DISK_MARGIN+RECEIPT_RESERVE,"64MiB residual disk plus receipt reserve unavailable")
 if stage=="terminal-before-receipt":r["ownedAllocatedBytesBeforeReceipt"]=used
 return value
def unique_object(pairs):
 result={}
 for key,value in pairs:
  require(key not in result,"duplicate JSON key: "+key);result[key]=value
 return result
def projection_observation(table_raw):
 canonical=json.loads(raw_inputs[canonical_path].decode("utf-8"),object_pairs_hook=unique_object)
 old=json.loads(raw_inputs[table_path].decode("utf-8"),object_pairs_hook=unique_object)
 actual=json.loads(table_raw.decode("utf-8"),object_pairs_hook=unique_object)
 require(len(canonical["strings"])==1536 and canonical["strings"]["Widget parameter"]==MANIFEST["exactNewEntry"],"canonical key count or reviewed entry mismatch")
 keys=None;initial_assignments=0
 for node in ast.parse(raw_inputs[producer_path].decode("utf-8")).body:
  if isinstance(node,ast.Assign) and any(isinstance(target,ast.Name) and target.id=="KEYS" for target in node.targets):
   require(initial_assignments==0 and len(node.targets)==1 and isinstance(node.targets[0],ast.Name),"original KEYS initial assignment is not singular")
   part=ast.literal_eval(node.value)
   require(isinstance(part,tuple) and all(isinstance(key,str) for key in part),"initial KEYS value is not a literal string tuple")
   keys=part;initial_assignments+=1
  elif isinstance(node,ast.AugAssign) and isinstance(node.target,ast.Name) and node.target.id=="KEYS":
   require(initial_assignments==1 and isinstance(node.op,ast.Add),"KEYS augmentation is not ordered literal addition")
   part=ast.literal_eval(node.value)
   require(isinstance(part,tuple) and all(isinstance(key,str) for key in part),"added KEYS value is not a literal string tuple")
   keys+=part
  elif isinstance(node,ast.AnnAssign) and isinstance(node.target,ast.Name) and node.target.id=="KEYS":
   raise RuntimeError("unexpected annotated KEYS assignment")
 require(initial_assignments==1,"original KEYS assignment unavailable")
 require(isinstance(keys,tuple) and len(keys)==160 and len(set(keys))==160,"original selection is not160 unique literal keys")
 require(list(old["strings"])==list(keys[:-1]) and len(old["strings"])==159 and keys[-1]=="Widget parameter","old159 prefix or new final key differs")
 require(list(actual["strings"])==list(keys),"generated160 selection or order differs")
 require({k:v for k,v in actual.items() if k!="strings"}=={k:v for k,v in old.items() if k!="strings"},"generated top-level metadata changed")
 require(actual["sourceLanguage"]==canonical["sourceLanguage"] and actual["version"]==canonical["version"],"canonical top-level projection differs")
 for key in keys:
  require(actual["strings"][key]==canonical["strings"][key],"generated whole canonical value differs: "+key)
  if key in old["strings"]:require(actual["strings"][key]==old["strings"][key],"retained original159 value changed: "+key)
  for language in ("en","he","zh-Hans"):
   unit=actual["strings"][key]["localizations"][language]["stringUnit"]
   require(unit["state"]=="translated" and isinstance(unit["value"],str) and bool(unit["value"]),"required original translation unavailable")
 return {"selectedCount":160,"retainedPriorCount":159,"canonicalCount":1536,"selectedKeyOrder":list(keys),"all159WholeValuesAndOrderRetained":True,"all160WholeValuesEqualCanonical":True,"newKey":"Widget parameter","newEntryMatchesReviewedCoreSpec":True,"languages":["en","he","zh-Hans"],"topLevelMetadataPreserved":True,"generatedBytesObserved":len(table_raw),"expectedGeneratedIdentityWasNotAuthored":True}
expected={x["path"]:x for x in MANIFEST["files"]}
producer_path=MANIFEST["files"][0]["path"];canonical_path=MANIFEST["files"][1]["path"];provider_path=MANIFEST["files"][2]["path"];host_path=MANIFEST["files"][3]["path"];table_path=MANIFEST["files"][4]["path"]
nonoutputs=[producer_path,canonical_path,provider_path]
command_plan=[{"name":"generation","argv":MANIFEST["commands"][0]},{"name":"check","argv":MANIFEST["commands"][1]}]
for item in command_plan:
 item["stdoutPath"]=str(EVID/(item["name"]+".stdout"));item["stderrPath"]=str(EVID/(item["name"]+".stderr"))
r={"schema":"widget-parameter-original-generation-check.v1","status":"NOT_ENTERED","started":now(),"root":str(ROOT),"sourceRoot":str(SRC),"sourceRepository":MANIFEST["sourceRepository"],"parentCommit":MANIFEST["parentCommit"],"parentTree":MANIFEST["parentTree"],"sourceCandidateReceipt":MANIFEST["sourceCandidateReceipt"],"inputManifestIdentity":digest(INPUT_JSON.encode("utf-8")),"inputs":[{k:v for k,v in x.items() if k!="contentBase64"} for x in MANIFEST["files"]],"inputFileCount":5,"inputLogicalBytes":912802,"checkoutOrIndexClaim":False,"actualCandidateCommit":None,"producerCommandsUnchanged":True,"commandPlan":command_plan,"explicitEnvironment":{"PYTHONUTF8":"1","PYTHONDONTWRITEBYTECODE":"1"},"HOMEReassigned":False,"old159NamespaceAccessed":False,"originalReadiness":MANIFEST["originalReadiness"],"priorActual159":MANIFEST["priorActual159"],"controlPatternDonor":"93ee6c9fc41ab26ffafe5a3dbac880c43362465a","forecast":{"RAMBytes":RAM,"NEWBytes":NEW,"entryAvailableFloorBytes":ENTRY_RAM,"residualDiskBytes":DISK_MARGIN,"receiptReserveBytes":RECEIPT_RESERVE,"separateRootOwnerAdmissionRequired":True},"limits":{"originalPerCommandSeconds":WORK_SECONDS,"prospectiveWholeSeconds":WHOLE_SECONDS,"providerSeconds":PROVIDER_SECONDS,"hardWholeDeadline":False,"kernelHardQuota":False,"sampledNotContinuous":True,"logCaptureLimitPerStreamBytes":LOG_LIMIT,"sourceReadLimitBytes":SOURCE_LIMIT,"namespaceEntryCap":ENTRY_CAP,"toolBinaryReadCapBytes":33554432},"createdRoot":False,"createdSourceFiles":[],"rootIdentity":None,"lockIdentity":None,"materialization":None,"commands":[],"outputs":None,"maxSampledControllerPlusFamilyRSSBytes":0,"maximumObservedOwnedAllocatedBytes":0,"resourceCheckpoints":[],"timedOut":False,"aborted":False,"errors":[],"ownLockAcquired":False,"ownLockReleased":False,"lockDescriptorClosed":False,"remainingOwnedDescendants":[],"wholeFamilyCurrentlyAbsent":False}
root_anchor=None;lockfd=None;lock_acquired=False;proc=None;current=None;before=None;postgeneration=None;tool_before=None
t0=time.monotonic();raw_inputs={};old_umask=None
try:
 require(sys.platform.startswith("linux") and os.getuid()==os.geteuid()==999,"original Linux UID999 authority required")
 require(MANIFEST["root"]==str(ROOT) and len(expected)==5 and MANIFEST["inputFileCount"]==5,"fixed namespace/input shape mismatch")
 require(not os.path.lexists(ROOT),"fresh owned root already exists; no resume, overwrite or cleanup")
 parent=ROOT.parent;parent_identity=directory_identity(parent)
 require(len(MANIFEST["files"])==5 and sum(x["bytes"] for x in MANIFEST["files"])==912802,"five-file logical size mismatch")
 for x in MANIFEST["files"]:
  source_path(x["path"],False)
  raw=base64.b64decode(x["contentBase64"],validate=True)
  require(digest(raw)=={k:x[k] for k in ("bytes","git","sha256")} and len(raw)<=SOURCE_LIMIT,"embedded original input hash mismatch: "+x["path"])
  raw_inputs[x["path"]]=raw
 tool_before=python_observation();r["pythonBefore"]=tool_before
 require(not os.environ.get("PYTHONHOME") and not os.environ.get("PYTHONPATH"),"unqualified Python home/path override")
 env=os.environ.copy();env.update(r["explicitEnvironment"])
 entry_mem=memory_available();entry_free=shutil.disk_usage(parent).free
 r["entry"]={"at":now(),"uid":os.getuid(),"gid":os.getgid(),"groups":os.getgroups(),"memoryAvailableBytes":entry_mem,"freeBytes":entry_free,"parent":parent_identity,"pythonVersion":sys.version,"pythonOptimize":sys.flags.optimize}
 require(entry_mem>=ENTRY_RAM and entry_free>=NEW+DISK_MARGIN,"fresh available-memory/disk entry floor refused")
 libc=ctypes.CDLL(None,use_errno=True)
 require(libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed")
 subreaper=ctypes.c_int(0);require(libc.prctl(37,ctypes.byref(subreaper),0,0,0)==0 and subreaper.value==1,"PR_GET_CHILD_SUBREAPER did not confirm")
 r["controller"]={**procrows()[OWN],"subreaper":True}
 require(r["controller"]["rssBytes"]<=RAM,"controller RSS exceeds128MiB before namespace creation")
 require(not family(),"controller already has a child family")
 old_umask=os.umask(0o077)
 ROOT.mkdir(mode=0o700);r["createdRoot"]=True;root_anchor=directory_identity(ROOT);r["rootIdentity"]=root_anchor
 owned_directory(ROOT);EVID.mkdir(mode=0o700);owned_directory(EVID)
 lockfd=os.open(LOCK,os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True;r["lockIdentity"]=bounded_identity(LOCK,0)
 SRC.mkdir(mode=0o700);owned_directory(SRC)
 for x in MANIFEST["files"]:
  require(time.monotonic()-t0<WHOLE_SECONDS,"prospective whole budget exceeded during materialization")
  ensure_source_parent(x["path"]);create(source_path(x["path"]),raw_inputs[x["path"]]);r["createdSourceFiles"].append(x["path"])
 before=capture5();inventory=namespace_snapshot();require_source_membership(inventory)
 require(all("capture" not in before[p] and {k:before[p][k] for k in ("bytes","git","sha256")}=={k:expected[p][k] for k in ("bytes","git","sha256")} for p in expected),"materialized five-file custody mismatch")
 r["materialization"]={"completed":now(),"fileCount":5,"logicalBytes":912802,"before":before,"namespace":inventory,"producerExecuted":False}
 require_budget("after-materialization")
 r["status"]="ORIGINAL_GENERATION_CHECK_IN_PROGRESS"
 for index,item in enumerate(command_plan):
  current=None;r["nextOriginalCommand"]=item["name"]
  require(time.monotonic()-t0<WHOLE_SECONDS,"prospective whole budget exceeded before original command")
  require(not family(),"owned descendant remains before original command")
  stage_before=capture5();require(stage_before==(before if index==0 else postgeneration),"five-file identities changed before original command")
  require_source_membership(namespace_snapshot());require(python_observation()==tool_before,"selected original Python changed")
  require_budget("before-"+item["name"])
  proc=None;current={**item,"started":now(),"before":stage_before,"returncode":None,"timedOut":False,"status":"IN_PROGRESS","directPID":None,"directIdentity":None}
  r["commands"].append(current)
  stdout_path=pathlib.Path(item["stdoutPath"]);stderr_path=pathlib.Path(item["stderrPath"])
  outfd=os.open(stdout_path,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
  try:errfd=os.open(stderr_path,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
  except BaseException:
   os.close(outfd);raise
  command_started=time.monotonic()
  with os.fdopen(outfd,"wb",buffering=0) as stdout,os.fdopen(errfd,"wb",buffering=0) as stderr:
   proc=subprocess.Popen(item["argv"],cwd=SRC,env=env,stdout=stdout,stderr=stderr,start_new_session=True)
   current["directPID"]=proc.pid;last_disk=-2.0
   while True:
    members=family()
    if current["directIdentity"] is None:
     current["directIdentity"]=next((x.copy() for x in members if x["pid"]==proc.pid),None)
     require(current["directIdentity"] is not None,"direct original child birth identity unavailable")
    rows=procrows();own=rows.get(OWN);require(own is not None,"controller row unavailable")
    rss=own["rssBytes"]+sum(x["rssBytes"] for x in members)
    r["maxSampledControllerPlusFamilyRSSBytes"]=max(r["maxSampledControllerPlusFamilyRSSBytes"],rss)
    require(rss<=RAM,"sampled controller and descendant RSS exceeds128MiB")
    elapsed=time.monotonic()-command_started
    if elapsed-last_disk>=2:require_budget("running-"+item["name"]);last_disk=elapsed
    require(stdout_path.stat().st_size<=LOG_LIMIT and stderr_path.stat().st_size<=LOG_LIMIT,"original command log exceeds256KiB stream limit")
    elapsed=time.monotonic()-command_started
    if elapsed>WORK_SECONDS or time.monotonic()-t0>WHOLE_SECONDS:
     r["timedOut"]=True;current["timedOut"]=True;raise TimeoutError("original30s command or prospective120s whole budget exceeded")
    rc=proc.poll();reap_adopted(proc.pid)
    if rc is not None:
     current["returncode"]=rc;current["processReturnObservedAt"]=now();current["processElapsedSeconds"]=time.monotonic()-command_started;break
    time.sleep(.05)
   drain_end=min(t0+WHOLE_SECONDS,time.monotonic()+10)
   while time.monotonic()<drain_end:
    reap_adopted(proc.pid)
    if not family():break
    time.sleep(.05)
   require(not family(),"original command returned with descendants remaining")
   current["descendantReturnSamples"]=[]
   for _ in range(2):
    reap_adopted(proc.pid);members=family();current["descendantReturnSamples"].append({"at":now(),"members":members})
    require(not members,"owned descendant return sample not empty");time.sleep(.05)
  current["familyClosureFinished"]=now()
  current["stdout"]=capture_log(stdout_path,True);current["stderr"]=capture_log(stderr_path,True)
  require(current["stdout"]["capture"]==current["stderr"]["capture"]=="COMPLETE_STABLE","original complete logs unavailable")
  current["after"]=capture5();require_source_membership(namespace_snapshot())
  require(current["returncode"]==0,"original "+item["name"]+" returned nonzero")
  require(all(current["after"][p]==before[p] for p in nonoutputs),"original nonoutput physical/content identity changed")
  require(python_observation()==tool_before,"selected original Python changed")
  if index==0:
   require(all("capture" not in current["after"][p] for p in expected),"generated file custody incomplete")
   require({k:current["after"][host_path][k] for k in ("bytes","git","sha256")}=={k:before[host_path][k] for k in ("bytes","git","sha256")},"original host bytes changed")
   actual_table=content(source_path(table_path),SOURCE_LIMIT,current["after"][table_path])
   actual_host=content(source_path(host_path),SOURCE_LIMIT,current["after"][host_path])
   current["projection"]=projection_observation(actual_table)
   current["hostBytesPreserved"]=True;current["hostPhysicalIdentityPreserved"]=current["after"][host_path]==before[host_path]
   postgeneration=current["after"];r["postGenerationFive"]=postgeneration
   r["outputs"]={"table":{"path":table_path,"identity":postgeneration[table_path],"utf8":actual_table.decode("utf-8")},"host":{"path":host_path,"identity":postgeneration[host_path],"utf8":actual_host.decode("utf-8")}}
  else:
   require(current["after"]==postgeneration,"original --check changed one of five physical/content identities")
   current["allFivePhysicalAndContentIdentitiesPreserved"]=True
  require_budget("after-"+item["name"])
  current["status"]="RETURNED_ZERO_CUSTODY_VERIFIED"
 r["status"]="ORIGINAL_GENERATION_AND_CHECK_RETURNED_ZERO_FINAL_CUSTODY_PENDING"
except BaseException as exc:
 r["aborted"]=True;r["errors"].append(type(exc).__name__+": "+str(exc));r["status"]="REFUSED_OR_FAILED_CUSTODY_INCOMPLETE"
 if isinstance(exc,TimeoutError):r["timedOut"]=True
 if current is not None:current["status"]="FAILED_OR_CUSTODY_INCOMPLETE"
 try:
  if proc is not None or family():
   signal_owned(signal.SIGTERM);end=time.monotonic()+5
   while time.monotonic()<end:
    if proc is not None:proc.poll()
    reap_adopted(proc.pid if proc is not None else None)
    if not family():break
    time.sleep(.05)
   if family():
    signal_owned(signal.SIGKILL);end=time.monotonic()+5
    while time.monotonic()<end:
     if proc is not None:proc.poll()
     reap_adopted(proc.pid if proc is not None else None)
     if not family():break
     time.sleep(.05)
   if proc is not None:
    try:
     final_rc=proc.wait(timeout=1)
     if current is not None:current["returncode"]=final_rc
    except subprocess.TimeoutExpired:r["errors"].append("direct original child did not return")
 except BaseException as cleanup_exc:r["errors"].append("owned cleanup: "+type(cleanup_exc).__name__+": "+str(cleanup_exc))
finally:
 def record_error(stage,exc):r["errors"].append(stage+": "+type(exc).__name__+": "+str(exc))
 try:
  try:
   samples=[]
   for _ in range(2):
    if proc is not None:proc.poll()
    reap_adopted(proc.pid if proc is not None else None);members=family()
    samples.append({"at":now(),"members":members,"phase":"POST_COMMAND_OR_ABORT_CLEANUP"});time.sleep(.05)
   r["finalDescendantReturnSamples"]=samples;r["remainingOwnedDescendants"]=family()
   r["wholeFamilyCurrentlyAbsent"]=all(not x["members"] for x in samples) and not r["remainingOwnedDescendants"]
   if not r["wholeFamilyCurrentlyAbsent"]:r["errors"].append("owned descendants not proven absent")
  except BaseException as exc:record_error("final owned process observation",exc)
  if r["createdRoot"]:
   try:
    r["after"]=capture5();r["namespaceAfter"]=namespace_snapshot()
    if before is not None:
     r["allThreeNonoutputPhysicalAndContentIdentitiesPreserved"]=all(r["after"][p]==before[p] for p in nonoutputs)
     r["hostBytesPreserved"]=all(r["after"][host_path].get(k)==before[host_path][k] for k in ("bytes","git","sha256"))
     r["allFivePostGenerationIdentitiesPreserved"]=postgeneration is not None and r["after"]==postgeneration
     require_source_membership(r["namespaceAfter"])
    r["logs"]=[capture_log(pathlib.Path(item[key]),r["wholeFamilyCurrentlyAbsent"]) for item in command_plan for key in ("stdoutPath","stderrPath")]
    if postgeneration is None and r["wholeFamilyCurrentlyAbsent"]:
     partial={}
     for p in (table_path,host_path):
      value=r["after"].get(p,{})
      if "capture" not in value and value:
       try:partial[p]={"identity":value,"utf8":content(source_path(p),SOURCE_LIMIT,value).decode("utf-8")}
       except BaseException as exc:partial[p]={"capture":"RETAINED_INCOMPLETE","error":type(exc).__name__+": "+str(exc)}
     r["partialOutputs"]=partial
   except BaseException as exc:record_error("final source/log/partial-output capture",exc)
   try:
    require_budget("terminal-before-receipt");r["terminalOwnedBudgetWithReservePassed"]=True
   except BaseException as exc:r["terminalOwnedBudgetWithReservePassed"]=False;record_error("terminal resource guard",exc)
  try:
   r["pythonAfter"]=python_observation();r["selectedPythonPreserved"]=tool_before is not None and r["pythonAfter"]==tool_before
  except BaseException as exc:record_error("final Python observation",exc)
  r["childrenMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss;r["controllerMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
 finally:
  r["ownLockAcquired"]=lock_acquired
  try:
   if lock_acquired:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:record_error("unlock",exc)
  finally:
   try:
    if lockfd is not None:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:record_error("close lock descriptor",exc)
   if old_umask is not None:os.umask(old_umask)
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-t0
 r["prospectiveWholeBudgetExceeded"]=r["elapsedSeconds"]>WHOLE_SECONDS
 if r["prospectiveWholeBudgetExceeded"]:r["errors"].append("prospective120s whole budget exceeded during capture")
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":value} for (pid,ticks),value in known.items()]
 r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 passed=len(r["commands"])==2 and all(x.get("returncode")==0 and x.get("status")=="RETURNED_ZERO_CUSTODY_VERIFIED" for x in r["commands"]) and not r["aborted"] and not r["errors"] and r["wholeFamilyCurrentlyAbsent"] and r.get("allThreeNonoutputPhysicalAndContentIdentitiesPreserved") and r.get("hostBytesPreserved") and r.get("allFivePostGenerationIdentitiesPreserved") and r.get("selectedPythonPreserved") and r.get("terminalOwnedBudgetWithReservePassed") and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and all(x.get("capture")=="COMPLETE_STABLE" for x in r.get("logs",[]))
 r["status"]="ORIGINAL_160_KEY_GENERATION_AND_CHECK_PASS_SOURCE_PROJECTION_ONLY" if passed else "REFUSED_OR_FAILED_CUSTODY_INCOMPLETE"
 receipt=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode("utf-8")
 written=False;write_error=None;post_receipt_allocated=None
 try:
  require(len(receipt)<=RECEIPT_RESERVE,"receipt exceeds2MiB reserve")
  require(r["createdRoot"],"no owned root created; receipt retained only in provider")
  owned_directory(EVID);require(directory_identity(ROOT)==root_anchor,"owned root changed before receipt")
  require(namespace_snapshot()["allocatedBytes"]+len(receipt)+4096<=NEW,"actual receipt would exceed16MiB namespace budget")
  create(RESULT,receipt);written=True
  post_receipt_allocated=namespace_snapshot()["allocatedBytes"]
  require(post_receipt_allocated<=NEW,"post-receipt owned allocation exceeds16MiB")
 except BaseException as exc:write_error=type(exc).__name__+": "+str(exc)
 summary={"status":r["status"] if written and write_error is None else "RECEIPT_UNAVAILABLE_OR_POST_RECEIPT_LIMIT_REFUSED","receiptWritten":written,"receiptPath":str(RESULT) if written else None,"receiptIdentity":digest(receipt) if written else None,"receiptWriteError":write_error,"createdRoot":r["createdRoot"],"createdSourceFileCount":len(r["createdSourceFiles"]),"commandReturnCodes":[x.get("returncode") for x in r["commands"]],"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockAcquired":r["ownLockAcquired"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"controller":r.get("controller"),"knownProcessIdentities":r["knownProcessIdentities"],"ownedAllocatedBytesBeforeReceipt":r.get("ownedAllocatedBytesBeforeReceipt"),"postReceiptOwnedAllocatedBytes":post_receipt_allocated,"maxSampledControllerPlusFamilyRSSBytes":r["maxSampledControllerPlusFamilyRSSBytes"],"elapsedSeconds":r["elapsedSeconds"],"outputs":{key:{"path":value["path"],"identity":value["identity"]} for key,value in (r.get("outputs") or {}).items()},"errors":r["errors"]}
 if not written:summary["failureReceipt"]=r
 print(json.dumps(summary,ensure_ascii=False))
 if not passed or not written or write_error is not None:raise SystemExit(1)
