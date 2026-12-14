import base64, ctypes, datetime, fcntl, hashlib, json, os, pathlib, platform, re, resource, shutil, signal, stat, subprocess, sys, time, urllib.request
if sys.flags.optimize != 0:
 raise SystemExit("optimized Python is not an admitted execution mode")
UID=os.getuid()
if UID != os.geteuid() or UID == 0 or platform.system() != "Linux":
 raise SystemExit("ordinary Linux hosted identity required")
if os.environ.get("AUDIT_RUNNER_ENVIRONMENT") != "github-hosted" or os.environ.get("GITHUB_ACTIONS") != "true":
 raise SystemExit("this route is restricted to an actual GitHub-hosted job")
if sys.version_info[:3] != (3,12,3):
 raise SystemExit("original Python 3.12.3 required")
if os.environ.get("ORIGINAL_HOSTED_SELECTOR") != "HanlinMiniAppSharePortable17":
 raise SystemExit("fixed original Share17 selection required")
RUN_ID=os.environ["GITHUB_RUN_ID"];ATTEMPT=os.environ["GITHUB_RUN_ATTEMPT"]
WORKFLOW_SHA=os.environ["AUDIT_WORKFLOW_SHA"];WORKFLOW_REF=os.environ["AUDIT_WORKFLOW_REF"]
if not re.fullmatch(r"[0-9a-f]{40}",WORKFLOW_SHA) or not WORKFLOW_REF:
 raise SystemExit("actual workflow source identity required")
if not re.fullmatch(r"[0-9]+",RUN_ID) or not re.fullmatch(r"[0-9]+",ATTEMPT):
 raise SystemExit("invalid hosted run identity")
SOURCE_COMMIT="f87cc63cf37aa206e78cefdfa48214bf4c850f9c"
SOURCE_TREE="b98f80ade2cac6ebbe1830c5bb5d18470d51b35c"
ROOT=pathlib.Path(os.environ["RUNNER_TEMP"]).resolve()/("hanlin-original-share-system17-"+RUN_ID+"-"+ATTEMPT)
SRC=pathlib.Path(os.environ["GITHUB_WORKSPACE"]).resolve()/"audit-source"
EVID=ROOT/"evidence";PHASEDIR=EVID/"execution";LOGS=PHASEDIR/"logs"
MiB=1024*1024;GiB=1024*MiB
RAM=256*MiB;CONTROLLER_RAM=64*MiB;DESCENDANT_RAM=192*MiB
NEW=128*MiB;RECEIPT_RESERVE=8*MiB;OUTPUT_LIMIT=4*MiB;LOG_LIMIT=4*MiB;INDEX_LIMIT=8*MiB;DIAGNOSTIC_LIMIT=4*MiB;WHOLE_SECONDS=210;CASE_ENTRY_CAP=256
required_ram=2*GiB+512*MiB;required_disk=2*GiB+128*MiB
wall_start=time.monotonic();OWN=os.getpid();known={};proc=None;current=None
phase_created=False;lockfd=None;lock_acquired=False;start_alloc=0
before=None;latest=None;metadata_before=None;members_before=None;tools_before=None;auxiliary_before={}
selected=[];allowed_changes=set();source_output_allocations_before={};control_records={};tools={"executables":[]};inputs={}
env=os.environ.copy();env.pop("GH_TOKEN",None);env.pop("GITHUB_TOKEN",None)
r={"schema":"hanlin-hosted-original-share17.v1","status":"IN_PROGRESS","sourceCommit":SOURCE_COMMIT,"sourceTree":SOURCE_TREE,"workflowCommit":WORKFLOW_SHA,"workflowRef":WORKFLOW_REF,"runID":RUN_ID,"attempt":ATTEMPT,"uid":UID,"euid":os.geteuid(),"root":str(ROOT),"source":str(SRC),"commands":[],"errors":[],"originalCommandCount":0,"resourceCheckpoints":[],"sourceCheckpoints":[],"maximumObservedAllocatedBytes":0,"maxSampledControllerAndFamilyRSSBytes":0,"nativeAcceptance":"NOT_RUN","originalSeventeenOutcome":"NOT_RUN","originalAuditCommandsExecuted":False,"processScope":"this controller and its exact observed descendants only","hostedQualificationDoesNotInheritGCPPhysicalCustody":True,"managedCheckoutAndSetupAreOutsideExecutionPhaseBudget":True,"inlineWorkflowPythonHasNoSeparateKernelBodyHashAttestation":True}
PINS={"share":{"git":"203a3a5a0d32021439a8b629b911586fb7ef9f17","bytes":27785,"sha256":"a475380b1e5ea5079bdf9580b27e093474051b66ae2589a7dc0c30122162e0d1"}}
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()

def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}

def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()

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

def closed_log(path,limit,closed):
 if not path.exists():return {"path":str(path),"capture":"MISSING"}
 if not closed:return {"path":str(path),"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":path.lstat().st_size}
 value=bounded_identity(path,limit)
 return {"path":str(path),"capture":"COMPLETE_STABLE" if "capture" not in value else value["capture"],**value}

def safe_relative(value,pattern=False):
 p=pathlib.PurePosixPath(value)
 assert value and not p.is_absolute() and p.as_posix()==value and all(x not in ("",".","..",".git") for x in p.parts)
 assert "\x00" not in value
 if pattern:
  assert not any(ord(c)<32 or ord(c)==127 for c in value)
  assert not any(c in value for c in "\\*?[]") and not value.endswith(" "),"unreviewed sparse-pattern metacharacter"
 return value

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

def stable_fields(value):
 return {k:v for k,v in value.items() if k!="allocatedBytes"}

def procrows():
 out={}
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   if p.stat().st_uid!=UID:continue
   text=(p/"stat").read_text();right=text.rfind(")");a=text[right+2:].split()
   pid=int(p.name);out[pid]={"pid":pid,"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19]),"rssBytes":int(a[21])*os.sysconf("SC_PAGE_SIZE")}
  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue
 return out

def read_owned_payload(path,maximum_bytes,expected=None,physical=None):
 s=path.lstat()
 assert stat.S_ISREG(s.st_mode) and not path.is_symlink() and s.st_uid==UID and s.st_nlink==1 and s.st_size<=maximum_bytes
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

def run_command(label,argv,seconds,role="read-only-qualification",stdout_limit=DIAGNOSTIC_LIMIT,cwd=None):
 global proc,current
 if cwd is None:cwd=SRC
 proc=None
 checkpoint("before-"+label);assert not family(),"owned descendant remains before command"
 assert tool_observation()==tools_before,"qualified hosted Python/Git identities changed"
 assert shutil.which("git",path=env["PATH"])==str(GIT),"original Git PATH resolution changed"
 outpath=LOGS/(label+".stdout");errpath=LOGS/(label+".stderr")
 command_env=env.copy()
 current={"label":label,"argv":argv,"cwd":str(cwd),"secondsLimit":seconds,"role":role,"networkAllowed":role=="dependency-install","tracePacket":False,"stdoutLimitBytes":stdout_limit,"stderrLimitBytes":DIAGNOSTIC_LIMIT,"started":now(),"returncode":None,"status":"IN_PROGRESS"}
 r["commands"].append(current)
 try:
  outfd=os.open(outpath,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
  errfd=os.open(errpath,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
  start=time.monotonic()
  with os.fdopen(outfd,"wb",buffering=0) as out,os.fdopen(errfd,"wb",buffering=0) as err:
   proc=subprocess.Popen(current["argv"],cwd=cwd,env=command_env,stdin=subprocess.DEVNULL,stdout=out,stderr=err,start_new_session=True)
   if role=="original-fixture":r["originalSeventeenOutcome"]="ATTEMPTED_RESULT_PENDING"
   current["directPID"]=proc.pid;last_checkpoint=0
   if role in ("original-producer","original-fixture"):r["originalCommandCount"]+=1
   while True:
    members=family();elapsed=time.monotonic()-start
    if current.get("directIdentity") is None:
     current["directIdentity"]=next((x.copy() for x in members if x["pid"]==proc.pid),None)
     if current["directIdentity"] is None:raise RuntimeError("direct command birth identity unavailable")
    if outpath.stat().st_size>stdout_limit or errpath.stat().st_size>DIAGNOSTIC_LIMIT:raise RuntimeError(label+" complete capture cap exceeded")
    if role=="original-fixture" and outpath.stat().st_size+errpath.stat().st_size>LOG_LIMIT:raise RuntimeError("original17 combined log exceeds4MiB")
    if elapsed>seconds:raise TimeoutError(label+" command deadline reached")
    if time.monotonic()-wall_start>WHOLE_SECONDS-15:raise TimeoutError("checked210s Share17 closure reserve reached")
    if elapsed-last_checkpoint>=2 or last_checkpoint==0:checkpoint(label);last_checkpoint=elapsed
    rc=proc.poll();reap_adopted(proc.pid)
    if rc is not None:current["returncode"]=rc;break
    time.sleep(.2)
   drain_end=min(wall_start+WHOLE_SECONDS-12,time.monotonic()+5)
   while time.monotonic()<drain_end:
    reap_adopted(proc.pid)
    if not family():break
    time.sleep(.2)
   samples=[]
   for _ in range(2):
    reap_adopted(proc.pid);members=family();samples.append({"at":now(),"members":members});time.sleep(.2)
   current["returnSamples"]=samples
   if any(x["members"] for x in samples) or family():raise RuntimeError(label+" returned with remaining owned descendants")
  current["stdout"]=closed_log(outpath,stdout_limit,True);current["stderr"]=closed_log(errpath,DIAGNOSTIC_LIMIT,True)
  assert current["stdout"]["capture"]==current["stderr"]["capture"]=="COMPLETE_STABLE","original command capture incomplete"
  assert current["returncode"]==0,label+" returned nonzero"
  stdout=outpath.read_bytes();stderr=errpath.read_bytes()
  assert digest(stdout)=={k:current["stdout"][k] for k in ("bytes","git","sha256")}
  assert digest(stderr)=={k:current["stderr"][k] for k in ("bytes","git","sha256")}
  assert bounded_identity(outpath,stdout_limit)=={k:v for k,v in current["stdout"].items() if k not in ("path","capture")},"stdout identity changed during full read"
  assert bounded_identity(errpath,DIAGNOSTIC_LIMIT)=={k:v for k,v in current["stderr"].items() if k not in ("path","capture")},"stderr identity changed during full read"
  current["status"]="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT";current["finished"]=now();current["elapsedSeconds"]=time.monotonic()-start
  checkpoint("after-"+label)
  return stdout,stderr
 finally:
  if current is not None:current["captureAttemptEnded"]=now()


def directory_identity(p):
 s=p.lstat()
 assert stat.S_ISDIR(s.st_mode) and not p.is_symlink() and p.resolve()==p and s.st_uid==UID
 return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode))}

def receipt_parent_is_owned():
 if not phase_created:return False
 return all(directory_identity(p)==r[k] for p,k in ((ROOT,"rootIdentity"),(EVID,"evidenceIdentity"),(PHASEDIR,"phaseDirectoryIdentity"),(LOGS,"logDirectoryIdentity")))

def execution_allocation():
 root_bytes=allocated(ROOT);growth={}
 for path,baseline in source_output_allocations_before.items():
  p=SRC/path
  try:s=p.lstat()
  except FileNotFoundError:
   growth[path]=0
   continue
  assert stat.S_ISREG(s.st_mode) and not p.is_symlink() and s.st_uid==UID and s.st_nlink==1,"generated output allocation target changed"
  growth[path]=max(0,s.st_blocks*512-baseline)
 return {"ownedRootBytes":root_bytes,"sourceOutputGrowthBytes":sum(growth.values()),"sourceOutputGrowthByPath":growth,"combinedBytes":root_bytes+sum(growth.values())}

def checkpoint(stage):
 assert receipt_parent_is_owned(),"owned evidence namespace changed"
 usage=execution_allocation();used=usage["combinedBytes"];elapsed=time.monotonic()-wall_start
 mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
 free=shutil.disk_usage(ROOT).free;own_rss=process_memory();child_rss=sum(x["rssBytes"] for x in family());rss=own_rss+child_rss
 r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used)
 r["maxSampledControllerAndFamilyRSSBytes"]=max(r["maxSampledControllerAndFamilyRSSBytes"],rss)
 r["resourceCheckpoints"].append({"at":now(),"stage":stage,"elapsedSeconds":elapsed,"allocatedBytes":used,"allocationComponents":usage,"controllerAndFamilyRSSBytes":rss,"memoryAvailableBytes":mem,"freeBytes":free})
 if elapsed>WHOLE_SECONDS-15:raise TimeoutError("prospective 210-second phase closure reserve reached")
 if used+RECEIPT_RESERVE>NEW:raise RuntimeError("128 MiB whole owned namespace including 8 MiB receipt reserve exceeded")
 if mem<required_ram or free<required_disk:raise RuntimeError("hosted OS residual and ordinary margin unavailable")
 if own_rss>CONTROLLER_RAM or child_rss>DESCENDANT_RAM or rss>RAM:raise RuntimeError("sampled64MiB controller/192MiB descendants/256MiB combined bound exceeded")

def original_blob(pin):
 url="https://api.github.com/repos/davidpovarsky/hanlin-ai/git/blobs/"+pin["git"]
 request=urllib.request.Request(url,headers={"Accept":"application/vnd.github+json","Authorization":"Bearer "+os.environ["GH_TOKEN"],"X-GitHub-Api-Version":"2022-11-28","User-Agent":"hanlin-original-audit-custody"})
 cap=2*pin["bytes"]+65536
 with urllib.request.urlopen(request,timeout=30) as response:
  assert response.status==200 and response.geturl()==url
  wire=response.read(cap+1)
 assert len(wire)<=cap,"immutable metadata response cap exceeded"
 value=json.loads(wire);assert value["sha"]==pin["git"] and value["size"]==pin["bytes"] and value["encoding"]=="base64"
 raw=base64.b64decode("".join(value["content"].splitlines()),validate=True)
 assert digest(raw)=={k:pin[k] for k in ("bytes","git","sha256")},"immutable metadata identity mismatch"
 return raw

def git_metadata_observation():
 assert (SRC/".git").is_dir() and not (SRC/".git").is_symlink()
 for rel in ("commondir","objects/info/alternates","objects/info/http-alternates","refs/replace","index.lock"):
  assert not os.path.lexists(SRC/".git"/rel),"unexpected Git common/alternate/replace/lock path"
 result={}
 for rel in ("HEAD","index","config","config.worktree","info/sparse-checkout","shallow"):
  path=SRC/".git"/rel
  if os.path.lexists(path):
   value=bounded_identity(path,INDEX_LIMIT);assert "capture" not in value
   result[rel]=value
 assert {"HEAD","index","config"}<=set(result)
 assert (SRC/".git"/"HEAD").read_bytes()==(SOURCE_COMMIT+"\n").encode()
 return result

def source_inventory():
 result=[]
 for parent,dirs,files in os.walk(SRC,followlinks=False):
  if pathlib.Path(parent)==SRC:
   assert ".git" in dirs and ".git" not in files;dirs.remove(".git")
  for name in sorted(dirs+files):
   p=pathlib.Path(parent)/name;s=p.lstat()
   kind="symlink" if stat.S_ISLNK(s.st_mode) else "directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other"
   assert kind!="other" and s.st_uid==UID
   result.append({"path":p.relative_to(SRC).as_posix(),"kind":kind,"mode":oct(stat.S_IMODE(s.st_mode)),"link":os.readlink(p) if kind=="symlink" else None})
 assert len(json.dumps(result,separators=(",",":")).encode())<=INDEX_LIMIT,"complete checkout membership byte bound exceeded"
 return sorted(result,key=lambda x:x["path"])

def source_inventory_record():
 members=source_inventory()
 return (len(members),digest((json.dumps(members,sort_keys=True,separators=(",",":"))+"\n").encode()))

def capture_source(initial=False):
 result={}
 for number,row in enumerate(selected):
  p=SRC/row["path"]
  for parent in [p.parent,*p.parent.parents]:
   if parent==SRC.parent:break
   directory_identity(parent)
  value=bounded_identity(p,OUTPUT_LIMIT if row["path"] in allowed_changes else row["bytes"])
  r["lastSelectedSourceObservation"]={"path":row["path"],"value":value}
  assert "capture" not in value and value["uid"]==UID and p.lstat().st_nlink==1
  mode="100755" if stat.S_IMODE(p.lstat().st_mode)&0o111 else "100644"
  assert mode==row["mode"]
  if initial:assert {k:value[k] for k in ("bytes","git","sha256")}=={k:row[k] for k in ("bytes","git","sha256")},row["path"]+": actual checkout differs from original selection"
  elif row["path"] not in allowed_changes:assert value==before[row["path"]],row["path"]+": immutable selected source changed"
  else:assert all(value[k]==before[row["path"]][k] for k in ("dev","uid","gid","mode"))
  result[row["path"]]=value
  if number%128==0:checkpoint("source-"+str(number))
 return result

def verify_boundary(label,permitted,reference):
 observed=capture_source()
 assert set(observed)==set(reference)==set(before)
 for path in observed:
  if path not in permitted:assert observed[path]==reference[path],label+": source/output outside original write scope changed: "+path
 assert source_inventory_record()==members_before,label+": checkout membership changed"
 assert git_metadata_observation()==metadata_before,label+": actual Git HEAD/index/config changed"
 r["sourceCheckpoints"].append({"label":label,"at":now(),"selectedCount":len(observed),"immutableCount":len(before)-len(allowed_changes),"permittedWrites":sorted(permitted),"record":digest((json.dumps(observed,sort_keys=True,separators=(",",":"))+"\n").encode()),"outputs":{p:observed[p] for p in sorted(allowed_changes)}})
 checkpoint("boundary-"+label)
 return observed

def temporary_capture():
 assert directory_identity(ROOT/"tmp")==auxiliary_before["tmp"]
 temporary=[]
 for path in sorted((ROOT/"tmp").iterdir(),key=lambda item:item.name):
  assert len(temporary)<CASE_ENTRY_CAP,"bounded original temporary residue entry cap exceeded"
  value=path.lstat();assert value.st_uid==UID
  temporary.append({"name":path.name,"kind":"symlink" if stat.S_ISLNK(value.st_mode) else "directory" if stat.S_ISDIR(value.st_mode) else "file" if stat.S_ISREG(value.st_mode) else "other","bytes":value.st_size,"target":os.readlink(path) if stat.S_ISLNK(value.st_mode) else None})
 return {"entries":temporary,"deletedByController":False,"linksFollowed":False}

def share17_oracle(stdout,stderr):
 assert len(stdout)+len(stderr)<=LOG_LIMIT,"original17 combined log exceeds4MiB"
 text=stdout.decode("utf-8")+"\n"+stderr.decode("utf-8")
 outcomes=re.findall(r"^(test_\w+) \(([^()\n]+)\) \.\.\. ok$",text,re.M)
 seen=[name for name,_ in outcomes];qualified=[name for _,name in outcomes]
 assert sorted(seen)==inputs["originalMethodNames"] and len(seen)==len(set(seen))==17,"exact original seventeen outcomes required"
 assert qualified==inputs["expectedQualifiedMethodNames"],"original class-qualified method order differs"
 assert len(re.findall(r"^test_\w+ \([^\n]+\) \.\.\. .+$",text,re.M))==17
 assert len(re.findall(r"^Ran 17 tests in [0-9.]+s$",text,re.M))==1 and len(re.findall(r"^OK$",text,re.M))==1
 assert "FAILED (" not in text and not re.search(r"^OK \(",text,re.M)
 return {"actualMethodNames":seen,"actualQualifiedMethodNames":qualified,"count":17,"allExactOkLines":True,"skips":0,"errors":0,"failures":0,"expectedFailures":0,"unexpectedSuccesses":0,"summary":"Ran17/OK","stdout":digest(stdout),"stderr":digest(stderr),"oldMethodCount":15,"addedMethodCount":2,"sourceDefinedAssertionSites":171,"subtestsAreNotAdditionalReportedMethods":True,"independentRawReview":"PENDING"}

try:
 r["started"]=now()
 assert not os.path.lexists(ROOT),"fresh run/attempt namespace already exists"
 assert SRC.is_dir() and SRC.resolve()==SRC and not SRC.is_symlink()
 mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
 free=shutil.disk_usage(SRC).free
 assert mem>=required_ram+RAM and free>=required_disk+NEW,"new hosted phase resource entry refused"
 os.umask(0o077)
 ROOT.mkdir(mode=0o700);EVID.mkdir(mode=0o700);PHASEDIR.mkdir(mode=0o700);LOGS.mkdir(mode=0o700);(ROOT/"tmp").mkdir(mode=0o700)
 r.update({"rootIdentity":directory_identity(ROOT),"evidenceIdentity":directory_identity(EVID),"phaseDirectoryIdentity":directory_identity(PHASEDIR),"logDirectoryIdentity":directory_identity(LOGS)})
 auxiliary_before={"tmp":directory_identity(ROOT/"tmp")}
 phase_created=True;r["entry"]={"at":now(),"memoryAvailableBytes":mem,"freeBytes":free,"executionRAMBoundBytes":RAM,"controllerRAMBoundBytes":CONTROLLER_RAM,"descendantRAMBoundBytes":DESCENDANT_RAM,"executionWholeOwnedBoundBytes":NEW,"receiptReserveBytes":RECEIPT_RESERVE,"noInheritedMacOrGCPLease":True}
 lockfd=os.open(PHASEDIR/"run.lock",os.O_RDWR|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 r["ownLock"]=bounded_identity(PHASEDIR/"run.lock",0)
 libc=ctypes.CDLL(None,use_errno=True)
 assert libc.prctl(36,1,0,0,0)==0
 state=ctypes.c_int();assert libc.prctl(37,ctypes.byref(state),0,0,0)==0 and state.value==1
 r["subreaperVerified"]=True;r["controllerIdentity"]=procrows()[OWN]
 raw=original_blob(PINS["share"]);path=EVID/"share17-inputs.json";create(path,raw)
 control_records["share"]={"path":str(path),"identity":bounded_identity(path,PINS["share"]["bytes"])}
 inputs=json.loads(raw)
 assert inputs["sourceBasis"]["baseCommit"]==SOURCE_COMMIT and inputs["sourceBasis"]["baseTree"]==SOURCE_TREE
 assert inputs["sourceBasis"]["sdkEmbeddedDataCommit"]=="4cf4a56d3967c422bf33d8108b0344dc471a817b"
 assert len(inputs["sourceFiles"])==14 and inputs["originalMethodCount"]==17 and inputs["oldMethodCount"]==15 and inputs["addedMethodCount"]==2
 assert inputs["oldAssertionSites"]==143 and inputs["addedAssertionSites"]==28 and inputs["totalAssertionSites"]==171
 selected=[{"path":row["originalPath"],"mode":row["gitMode"],"git":row["git"],"bytes":row["bytes"],"sha256":row["sha256"]} for row in inputs["sourceFiles"]]
 assert sum(row["bytes"] for row in selected)==637146 and len({row["path"] for row in selected})==14
 assert [row["path"] for row in selected]==sorted(row["path"] for row in selected)
 for row in selected:assert row["mode"]=="100644";safe_relative(row["path"])
 assert inputs["originalMethodNames"]==sorted(inputs["originalMethodNames"]) and len(set(inputs["originalMethodNames"]))==17
 assert len(inputs["expectedQualifiedMethodNames"])==17 and len(set(inputs["expectedQualifiedMethodNames"]))==17
 expected_argv=["/usr/bin/python3","-B","Scripts/SDK/tests/test_miniapp_share_adapter.py","-v"]
 assert inputs["commands"]==[{"label":"original-seventeen","argv":expected_argv,"outerSeconds":180}]
 for key in inputs["environmentRefusals"]:assert not env.get(key),"unqualified environment override: "+key
 assert not any(v for k,v in env.items() if k.startswith("GIT_TRACE") or k=="GIT_CURL_VERBOSE")
 env.update({"GIT_ALLOW_PROTOCOL":"","GIT_ATTR_NOSYSTEM":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0","TMPDIR":str(ROOT/"tmp"),"PYTHONDONTWRITEBYTECODE":"1","PYTHONNOUSERSITE":"1","PYTHONUTF8":"1"})
 git_path=shutil.which("git",path=env["PATH"]);assert git_path
 GIT=pathlib.Path(git_path);PYTHON=pathlib.Path(sys.executable)
 for p in (PYTHON,GIT):
  resolved=p.resolve();s=resolved.stat();assert stat.S_ISREG(s.st_mode) and 0<s.st_size<=256*MiB
  tools["executables"].append({"path":str(p),"resolved":str(resolved),"bytes":s.st_size,"sha256":filehash(resolved)})
 tools_before=tool_observation();r["toolsBefore"]=tools_before
 for label,argv in (("python-version",[str(PYTHON),"--version"]),("git-version",[str(GIT),"--version"])):
  out,err=run_command(label,argv,5)
  if label=="python-version":assert out.strip()==b"Python 3.12.3"
  if label=="git-version":
   m=re.fullmatch(rb"git version (\d+)\.(\d+)\.(\d+)(?:[^\n]*)\n?",out);assert m and tuple(map(int,m.groups()))>=(2,43,0)
 r["hostedToolsQualified"]=True
 head,_=run_command("actual-head",[str(GIT),"rev-parse","HEAD"],20)
 tree,_=run_command("actual-tree",[str(GIT),"rev-parse","HEAD^{tree}"],20)
 assert head.strip().decode()==SOURCE_COMMIT and tree.strip().decode()==SOURCE_TREE
 tree_raw,_=run_command("actual-full-tree",[str(GIT),"ls-tree","-r","-z","HEAD"],20,stdout_limit=INDEX_LIMIT)
 index_raw,_=run_command("actual-stage-zero-index",[str(GIT),"ls-files","--stage","-z"],20,stdout_limit=INDEX_LIMIT)
 index=parse_index(index_raw);seen_tree=set();index_count=len(index)
 assert tree_raw.endswith(b"\0")
 for line in tree_raw[:-1].split(b"\0"):
  header,path=line.split(b"\t",1);mode,kind,oid=header.split(b" ")
  name=path.decode("utf-8");safe_relative(name);assert name not in seen_tree and kind in (b"blob",b"commit")
  assert index.get(name)=={"mode":mode.decode(),"git":oid.decode()},"genuine index row differs from pinned HEAD tree"
  seen_tree.add(name)
 assert index_count>0 and len(seen_tree)==index_count,"genuine full stage-zero index differs from actual pinned HEAD tree"
 for row in selected:assert index[row["path"]]=={k:row[k] for k in ("mode","git")}
 del index,index_raw,tree_raw,seen_tree
 status,_=run_command("source-status-before",[str(GIT),"status","--porcelain=v1","-z","--untracked-files=all"],20,stdout_limit=INDEX_LIMIT)
 assert status==b"","actual checkout must be clean before original fixture"
 r["fullStageZeroIndexEntries"]=index_count;r["fullIndexEqualsActualHeadTree"]=True
 before=capture_source(True);latest=before;members_before=source_inventory();metadata_before=git_metadata_observation()
 r["sourceBefore"]=before;r["gitMetadataBefore"]=metadata_before
 namespace_raw=(json.dumps(members_before,sort_keys=True,separators=(",",":"))+"\n").encode();create(EVID/"checkout-namespace-before.json",namespace_raw)
 control_records["checkoutNamespace"]={"path":str(EVID/"checkout-namespace-before.json"),"identity":bounded_identity(EVID/"checkout-namespace-before.json",INDEX_LIMIT)}
 r["checkoutNamespaceBefore"]=digest(namespace_raw);r["checkoutNamespaceCount"]=len(members_before)
 members_before=(r["checkoutNamespaceCount"],r["checkoutNamespaceBefore"])
 del namespace_raw
 latest=verify_boundary("before-original-seventeen",set(),latest)
 out,err=run_command("original-seventeen",[str(PYTHON),*expected_argv[1:]],180,role="original-fixture")
 r["originalSeventeenOutcome"]="RETURNED_ZERO_FULL_LOG_REVIEW_PENDING"
 r["actualSeventeenTests"]=share17_oracle(out,err)
 r["temporaryEvidenceAfterOriginal"]=temporary_capture();assert r["temporaryEvidenceAfterOriginal"]["entries"]==[],"original fixture cleanup left owned temporary entries"
 latest=verify_boundary("after-original-seventeen",set(),latest)
 assert r["originalCommandCount"]==1
 status,_=run_command("source-status-after",[str(GIT),"status","--porcelain=v1","-z","--untracked-files=all"],20,stdout_limit=INDEX_LIMIT)
 assert status==b"","original fixture changed the actual checkout"
 r["actualModifiedPaths"]=[];r["allOriginalCommandsReturnedZero"]=True;r["originalSourcePreservationComplete"]=True
except BaseException as exc:
 r["errors"].append(type(exc).__name__+": "+str(exc))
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
   rc=proc.wait(timeout=1)
   if current is not None:current["returncode"]=rc
  except BaseException as e:r["errors"].append("owned cleanup: "+type(e).__name__+": "+str(e))
finally:
 r["ownLockAcquired"]=lock_acquired;r["ownLockReleased"]=False;r["lockDescriptorClosed"]=False
 try:
  samples=[]
  for _ in range(2):
   if proc is not None:proc.poll();reap_adopted(proc.pid)
   samples.append({"at":now(),"members":family()});time.sleep(.2)
  r["finalOwnedFamilySamples"]=samples;r["ownedFamilyAbsent"]=all(not x["members"] for x in samples) and not family()
  if not r["ownedFamilyAbsent"]:r["errors"].append("owned descendants remain")
  if phase_created:
   assert receipt_parent_is_owned()
   for c in r["commands"]:
    for kind,limit in (("stdout",c["stdoutLimitBytes"]),("stderr",DIAGNOSTIC_LIMIT)):
     value=closed_log(LOGS/(c["label"]+"."+kind),limit,r["ownedFamilyAbsent"]);c[kind+"After"]=value
     if kind in c:assert stable_fields(value)==stable_fields(c[kind]),"closed log immutable identity changed"
   if before is not None:
    r["sourceAfter"]=capture_source()
    r["gitMetadataAfter"]=git_metadata_observation()
    assert source_inventory_record()==members_before and r["gitMetadataAfter"]==metadata_before
    assert r["sourceAfter"]==before
    r["checkoutNamespaceAfter"]=source_inventory_record()[1]
   if tools_before is not None:r["toolsAfter"]=tool_observation();assert r["toolsAfter"]==tools_before
   r["controlsAfter"]={}
   for name,c in control_records.items():
    raw,ident=read_owned_payload(pathlib.Path(c["path"]),c["identity"]["bytes"],physical=c["identity"]);r["controlsAfter"][name]=ident
    del raw
   r["temporaryEvidenceAfter"]=temporary_capture();r["fixtureResidueDeletedByController"]=False
   checkpoint("terminal-before-receipt")
   r["allocationComponentsBeforeReceipt"]=execution_allocation();r["allocatedBytesBeforeReceipt"]=r["allocationComponentsBeforeReceipt"]["combinedBytes"]
   r["terminalBudgetWithReceiptReservePassed"]=r["allocatedBytesBeforeReceipt"]+RECEIPT_RESERVE<=NEW
 except BaseException as exc:r["errors"].append("final custody: "+type(exc).__name__+": "+str(exc))
 finally:
  try:
   if lock_acquired:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as e:r["errors"].append("unlock: "+str(e))
  finally:
   try:
    if lockfd is not None:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as e:r["errors"].append("lock close: "+str(e))
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":value} for (pid,ticks),value in known.items()]
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-wall_start
 if r["elapsedSeconds"]>WHOLE_SECONDS:r["errors"].append("prospective210-second checked phase budget exceeded")
 good=not r["errors"] and r.get("allOriginalCommandsReturnedZero") and r.get("actualSeventeenTests",{}).get("allExactOkLines") and r.get("ownedFamilyAbsent") and r["ownLockReleased"] and r["lockDescriptorClosed"] and r.get("terminalBudgetWithReceiptReservePassed")
 if r["originalSeventeenOutcome"]=="ATTEMPTED_RESULT_PENDING":r["originalSeventeenOutcome"]="ATTEMPTED_FAILED_OR_INCOMPLETE"
 r["status"]="HOSTED_ORIGINAL_SHARE17_COMPLETE_INDEPENDENT_REVIEW_PENDING" if good else "FAILED_OR_INCOMPLETE_HOSTED_ORIGINAL_SHARE17"
 r["independentAcceptance"]="PENDING_ROOT_RAW_LOG_ARTIFACT_AND_JOB_REVIEW"
 if phase_created and receipt_parent_is_owned():
  receipt=(json.dumps(r,sort_keys=True,indent=2)+"\n").encode()
  if len(receipt)>RECEIPT_RESERVE:raise RuntimeError("complete receipt exceeds8MiB reserve")
  create(EVID/"result.json",receipt)
 print(json.dumps({"status":r["status"],"errors":r["errors"],"originalCommands":r["originalCommandCount"],"reportedMethods":r.get("actualSeventeenTests",{}).get("count"),"nativeAcceptance":"NOT_RUN","originalAuditCommandsExecuted":False}))
sys.exit(0 if good else 1)
