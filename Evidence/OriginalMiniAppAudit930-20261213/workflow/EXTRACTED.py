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
RUN_ID=os.environ["GITHUB_RUN_ID"];ATTEMPT=os.environ["GITHUB_RUN_ATTEMPT"]
WORKFLOW_SHA=os.environ["AUDIT_WORKFLOW_SHA"];WORKFLOW_REF=os.environ["AUDIT_WORKFLOW_REF"]
if not re.fullmatch(r"[0-9a-f]{40}",WORKFLOW_SHA) or not WORKFLOW_REF:
 raise SystemExit("actual workflow source identity required")
if not re.fullmatch(r"[0-9]+",RUN_ID) or not re.fullmatch(r"[0-9]+",ATTEMPT):
 raise SystemExit("invalid hosted run identity")
SOURCE_COMMIT="9308600a2b55ea5a11a40263f65e6ae44e751155"
SOURCE_TREE="d3afcfebb27a7b8e8e25762f290f9af6c6116c40"
ROOT=pathlib.Path(os.environ["RUNNER_TEMP"]).resolve()/("hanlin-original-miniapp-audit-"+RUN_ID+"-"+ATTEMPT)
SRC=pathlib.Path(os.environ["GITHUB_WORKSPACE"]).resolve()/"audit-source"
EVID=ROOT/"evidence";PHASEDIR=EVID/"execution";LOGS=PHASEDIR/"logs";COMPILER=ROOT/"typescript"
MiB=1024*1024;GiB=1024*MiB
RAM=512*MiB;NEW=128*MiB;RECEIPT_RESERVE=8*MiB;OUTPUT_LIMIT=16*MiB;INDEX_LIMIT=8*MiB;DIAGNOSTIC_LIMIT=4*MiB;WHOLE_SECONDS=600
required_ram=2*GiB+512*MiB;required_disk=2*GiB+128*MiB
wall_start=time.monotonic();OWN=os.getpid();known={};proc=None;current=None
phase_created=False;lockfd=None;lock_acquired=False;start_alloc=0
before=None;latest=None;metadata_before=None;members_before=None;compiler_before=None;tools_before=None
selected=[];allowed_changes=set();source_output_allocations_before={};control_records={};tools={"executables":[]};inputs={"sourceCommit":SOURCE_COMMIT};audit={}
env=os.environ.copy();env.pop("GH_TOKEN",None);env.pop("GITHUB_TOKEN",None)
r={"schema":"hanlin-hosted-original-audit4-python5.v1","status":"IN_PROGRESS","sourceCommit":SOURCE_COMMIT,"sourceTree":SOURCE_TREE,"workflowCommit":WORKFLOW_SHA,"workflowRef":WORKFLOW_REF,"runID":RUN_ID,"attempt":ATTEMPT,"uid":UID,"euid":os.geteuid(),"root":str(ROOT),"source":str(SRC),"commands":[],"errors":[],"originalFiveCommandCount":0,"resourceCheckpoints":[],"sourceCheckpoints":[],"maximumObservedAllocatedBytes":0,"maxSampledControllerAndFamilyRSSBytes":0,"nativeAcceptance":"NOT_RUN","newNode17Execution":False,"sourceHygiene67Execution":False,"processScope":"this controller and its exact observed descendants only","hostedQualificationDoesNotInheritGCPPhysicalCustody":True,"managedCheckoutAndSetupAreOutsideExecutionPhaseBudget":True}
PINS=json.loads("{\"selected\":{\"git\":\"a6f2c6687985c1ce32f96d556b8c1b5c7e212f7a\",\"bytes\":942938,\"sha256\":\"e7159d900688f32733957fcb8a3c0386c2ffb8980dd039b3e28f97df0d317ac3\"},\"audit\":{\"git\":\"dd283c4f1a07ab13f5c5c998553c029cf628f6c1\",\"bytes\":61771,\"sha256\":\"2b7f04a86c14491a093240ba84080cf2cc7e6886d6cf2108889ea5c9d0da1e0c\"},\"installed\":{\"git\":\"e131940125fda192906334dc43bf54a060b65e19\",\"bytes\":43346,\"sha256\":\"dd4865919cd14e3a8eab3486578bdf912a41aebc80383758642fe3b9bfce3757\"},\"package\":{\"git\":\"f85262330b7e8c428f7699112c9f139f25e8192f\",\"bytes\":223,\"sha256\":\"019f995fcd40a5204188cded362813fc9219d683272858bd48e27586244bcb0a\",\"content\":\"{\\n  \\\"name\\\": \\\"shortcuts-original-typescript-toolchain\\\",\\n  \\\"version\\\": \\\"0.0.0\\\",\\n  \\\"private\\\": true,\\n  \\\"dependencies\\\": {\\n    \\\"typescript\\\": \\\"npm:@typescript/typescript6@6.0.2\\\",\\n    \\\"@typescript/old\\\": \\\"npm:typescript@6.0.3\\\"\\n  }\\n}\\n\"},\"lock\":{\"git\":\"34a47059db79e11d003098d1a06faa7e7c51485f\",\"bytes\":1387,\"sha256\":\"b91c1e90285f4919fff5e15079f4c191d4a71f11046bcabca79dc50fd55fa737\",\"content\":\"{\\n  \\\"name\\\": \\\"shortcuts-original-typescript-toolchain\\\",\\n  \\\"version\\\": \\\"0.0.0\\\",\\n  \\\"lockfileVersion\\\": 3,\\n  \\\"requires\\\": true,\\n  \\\"packages\\\": {\\n    \\\"\\\": {\\n      \\\"name\\\": \\\"shortcuts-original-typescript-toolchain\\\",\\n      \\\"version\\\": \\\"0.0.0\\\",\\n      \\\"dependencies\\\": {\\n        \\\"typescript\\\": \\\"npm:@typescript/typescript6@6.0.2\\\",\\n        \\\"@typescript/old\\\": \\\"npm:typescript@6.0.3\\\"\\n      }\\n    },\\n    \\\"node_modules/typescript\\\": {\\n      \\\"name\\\": \\\"@typescript/typescript6\\\",\\n      \\\"version\\\": \\\"6.0.2\\\",\\n      \\\"resolved\\\": \\\"https://registry.npmjs.org/@typescript/typescript6/-/typescript6-6.0.2.tgz\\\",\\n      \\\"integrity\\\": \\\"sha512-mbCddXd+jm7hfx7w2YU64/Av4/NqqeG3GoRZgxPcgoTxYjhrcfJRw9ULch71SS4G+Q3bOXFhRvPqjguN0Hyp5w==\\\",\\n      \\\"devOptional\\\": true,\\n      \\\"license\\\": \\\"Apache-2.0\\\",\\n      \\\"dependencies\\\": {\\n        \\\"@typescript/old\\\": \\\"npm:typescript@^6\\\"\\n      },\\n      \\\"bin\\\": {\\n        \\\"tsc6\\\": \\\"bin/tsc6\\\"\\n      }\\n    },\\n    \\\"node_modules/@typescript/old\\\": {\\n      \\\"name\\\": \\\"typescript\\\",\\n      \\\"version\\\": \\\"6.0.3\\\",\\n      \\\"resolved\\\": \\\"https://registry.npmjs.org/typescript/-/typescript-6.0.3.tgz\\\",\\n      \\\"integrity\\\": \\\"sha512-y2TvuxSZPDyQakkFRPZHKFm+KKVqIisdg9/CZwm9ftvKXLP8NRWj38/ODjNbr43SsoXqNuAisEf1GdCxqWcdBw==\\\",\\n      \\\"devOptional\\\": true,\\n      \\\"license\\\": \\\"Apache-2.0\\\",\\n      \\\"bin\\\": {\\n        \\\"tsc\\\": \\\"bin/tsc\\\",\\n        \\\"tsserver\\\": \\\"bin/tsserver\\\"\\n      },\\n      \\\"engines\\\": {\\n        \\\"node\\\": \\\">=14.17\\\"\\n      }\\n    }\\n  }\\n}\\n\"}}")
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

def generated_output_join(with_reachability):
 raw,identity=read_owned_payload(SRC/"docs/miniapp-sdk/source-inventory.json",OUTPUT_LIMIT,physical=latest["docs/miniapp-sdk/source-inventory.json"])
 inventory=json.loads(raw)
 assert inventory["sourceCommit"]==inputs["sourceCommit"] and inventory["uncommittedSourcePaths"]==[]
 expected_sources=[{"path":x["path"],"sha256":x["sha256"]} for x in selected if "source-inventory-105" in x["roles"]]
 assert len(expected_sources)==105 and inventory["sources"]==expected_sources,"original inventory did not read the exact current105 sources"
 assert inventory["auditParser"]["package"]=="@typescript/typescript6" and inventory["auditParser"]["version"]=="6.0.2" and inventory["auditParser"]["reportedCompilerVersion"]=="6.0.3" and inventory["auditParser"]["sha256"]==audit["compiler"]["entrySHA256"]
 value={"inventory":digest(raw),"sourceCommit":inventory["sourceCommit"],"all105CurrentSourceHashes":True,"uncommittedSourcePaths":[],"auditParser":inventory["auditParser"],"nativeAcceptance":"NOT_RUN"}
 if with_reachability:
  raw,identity=read_owned_payload(SRC/"docs/miniapp-sdk/extension-reachability.json",OUTPUT_LIMIT,physical=latest["docs/miniapp-sdk/extension-reachability.json"])
  reachability=json.loads(raw)
  assert reachability["sourceCommit"]==inputs["sourceCommit"] and reachability["uncommittedSourcePaths"]==[] and reachability["sdkSources"]==inventory["sources"]
  assert len(reachability["matrix"])==100 and len({(x["surface"],x["engine"],x["runtime"]) for x in reachability["matrix"]})==100
  assert all(x["realSurfaceE2E"] is False and x["onDeviceProof"] is None for x in reachability["matrix"])
  for x in reachability["sourceRefs"].values():
   assert x["file"] in latest and x["sha256"]==latest[x["file"]]["sha256"],"generated source-ref bytes differ from exact selected source"
  value.update({"reachability":digest(raw),"matrixCells":100,"sourceRefCount":len(reachability["sourceRefs"]),"allCurrentSourceRefs":True,"physicalAndE2EAcceptance":"NOT_RUN"})
 return value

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
 assert tool_observation()==tools_before,"qualified Node/Python/Git identities changed"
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
   current["directPID"]=proc.pid;last_checkpoint=0
   if role in ("original-producer","original-fixture"):r["originalFiveCommandCount"]+=1
   while True:
    members=family();elapsed=time.monotonic()-start
    if current.get("directIdentity") is None:
     current["directIdentity"]=next((x.copy() for x in members if x["pid"]==proc.pid),None)
     if current["directIdentity"] is None:raise RuntimeError("direct command birth identity unavailable")
    if outpath.stat().st_size>stdout_limit or errpath.stat().st_size>DIAGNOSTIC_LIMIT:raise RuntimeError(label+" complete capture cap exceeded")
    if elapsed>seconds:raise TimeoutError(label+" command deadline reached")
    if time.monotonic()-wall_start>WHOLE_SECONDS-15:raise TimeoutError("checked600s Audit closure reserve reached")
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
 free=shutil.disk_usage(ROOT).free;rss=process_memory()+sum(x["rssBytes"] for x in family())
 r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used)
 r["maxSampledControllerAndFamilyRSSBytes"]=max(r["maxSampledControllerAndFamilyRSSBytes"],rss)
 r["resourceCheckpoints"].append({"at":now(),"stage":stage,"elapsedSeconds":elapsed,"allocatedBytes":used,"allocationComponents":usage,"controllerAndFamilyRSSBytes":rss,"memoryAvailableBytes":mem,"freeBytes":free})
 if elapsed>WHOLE_SECONDS-15:raise TimeoutError("original 600-second phase closure reserve reached")
 if used-start_alloc+RECEIPT_RESERVE>NEW:raise RuntimeError("128 MiB incremental owned allocation including 8 MiB receipt reserve exceeded")
 if mem<required_ram or free<required_disk:raise RuntimeError("hosted OS residual and ordinary margin unavailable")
 if rss>RAM:raise RuntimeError("original sampled 512 MiB controller/family RSS bound exceeded")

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
 assert source_inventory()==members_before,label+": checkout membership changed"
 assert git_metadata_observation()==metadata_before,label+": actual Git HEAD/index/config changed"
 r["sourceCheckpoints"].append({"label":label,"at":now(),"selectedCount":len(observed),"immutableCount":len(before)-len(allowed_changes),"permittedWrites":sorted(permitted),"record":digest((json.dumps(observed,sort_keys=True,separators=(",",":"))+"\n").encode()),"outputs":{p:observed[p] for p in sorted(allowed_changes)}})
 checkpoint("boundary-"+label)
 return observed

def compiler_observation():
 found_files=set();found_links={}
 for parent,dirs,files in os.walk(COMPILER/"node_modules",followlinks=False):
  for name in dirs+files:
   p=pathlib.Path(parent)/name;rel=p.relative_to(COMPILER).as_posix()
   if p.is_symlink():found_links[rel]=os.readlink(p)
   elif p.is_file():found_files.add(rel)
   else:assert p.is_dir()
 expected={x["path"] for x in installed}
 assert found_files==expected|{"node_modules/.package-lock.json"},"installed compiler distribution membership mismatch"
 assert found_links=={"node_modules/.bin/tsc":"../@typescript/old/bin/tsc","node_modules/.bin/tsserver":"../@typescript/old/bin/tsserver","node_modules/.bin/tsc6":"../typescript/bin/tsc6"}
 result={}
 for row in installed:
  raw,value=read_owned_payload(COMPILER/row["path"],row["bytes"],expected=row)
  if row["archiveMode"]=="0o755":assert os.access(COMPILER/row["path"],os.X_OK)
  result[row["path"]]=value
 for name,key in (("package.json","package"),("package-lock.json","lock")):
  raw,value=read_owned_payload(COMPILER/name,PINS[key]["bytes"],expected=PINS[key]);result[name]=value
 raw,value=read_owned_payload(COMPILER/"node_modules/.package-lock.json",MiB);result["node_modules/.package-lock.json"]=value
 package=json.loads((COMPILER/"node_modules/typescript/package.json").read_bytes())
 real=json.loads((COMPILER/"node_modules/@typescript/old/package.json").read_bytes())
 assert (package["name"],package["version"],real["name"],real["version"])==("@typescript/typescript6","6.0.2","typescript","6.0.3")
 return {"files":result,"links":found_links,"originalPackageFiles":len(installed),"physicalIdentitiesAreFreshHostedObservations":True}

def python_oracle(stdout,stderr):
 names=audit["fixtureOracle"]["python"]["methods"]
 lines=stderr.decode("utf-8").splitlines();observed=[]
 for line in lines:
  match=re.fullmatch(r"(test_[A-Za-z0-9_]+) \(([^)]+)\) \.\.\. (.+)",line)
  if match:
   name,owner,outcome=match.groups()
   assert owner in ("__main__.NativePresentationReachabilityTests."+name,"__main__.NativePresentationReachabilityTests")
   assert outcome=="ok";observed.append(name)
 assert observed==names and len(names)==5 and len(set(names))==5
 assert len(re.findall(r"(?m)^Ran 5 tests in [0-9.]+s$",stderr.decode("utf-8")))==1
 assert stderr.rstrip().endswith(b"\nOK") and b"FAILED (" not in stderr and b"... skipped" not in stderr
 return {"reportedMethods":5,"names":observed,"allReportedOk":True,"sourceDefinedNegativeSubtestCases":13,"subtestsAreNotAdditionalReportedMethods":True,"stdout":digest(stdout),"stderr":digest(stderr),"nativeAcceptance":"NOT_RUN"}


try:
 r["started"]=now()
 assert not os.path.lexists(ROOT),"fresh run/attempt namespace already exists"
 assert SRC.is_dir() and SRC.resolve()==SRC and not SRC.is_symlink()
 mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
 free=shutil.disk_usage(SRC).free
 assert mem>=required_ram+RAM and free>=required_disk+NEW,"new hosted phase resource entry refused"
 os.umask(0o077)
 ROOT.mkdir(mode=0o700);EVID.mkdir(mode=0o700);PHASEDIR.mkdir(mode=0o700);LOGS.mkdir(mode=0o700);COMPILER.mkdir(mode=0o700)
 (ROOT/"tmp").mkdir(mode=0o700);(ROOT/"npm-cache").mkdir(mode=0o700)
 r.update({"rootIdentity":directory_identity(ROOT),"evidenceIdentity":directory_identity(EVID),"phaseDirectoryIdentity":directory_identity(PHASEDIR),"logDirectoryIdentity":directory_identity(LOGS)})
 phase_created=True;r["entry"]={"at":now(),"memoryAvailableBytes":mem,"freeBytes":free,"executionRAMBoundBytes":RAM,"executionOwnedNEWBoundBytes":NEW,"receiptReserveBytes":RECEIPT_RESERVE,"noInheritedMacOrGCPLease":True}
 lockfd=os.open(PHASEDIR/"run.lock",os.O_RDWR|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 r["ownLock"]=bounded_identity(PHASEDIR/"run.lock",0)
 libc=ctypes.CDLL(None,use_errno=True)
 assert libc.prctl(36,1,0,0,0)==0
 state=ctypes.c_int();assert libc.prctl(37,ctypes.byref(state),0,0,0)==0 and state.value==1
 r["subreaperVerified"]=True;r["controllerIdentity"]=procrows()[OWN]
 for name in ("selected","audit","installed"):
  raw=original_blob(PINS[name]);path=EVID/(name+".json");create(path,raw)
  control_records[name]={"path":str(path),"identity":bounded_identity(path,PINS[name]["bytes"])}
 vector=json.loads((EVID/"selected.json").read_bytes());audit=json.loads((EVID/"audit.json").read_bytes());installed=json.loads((EVID/"installed.json").read_bytes())
 assert vector["columns"]==["path","mode","git","bytes","sha256","roles"]
 selected=[dict(zip(vector["columns"],row)) for row in vector["rows"]]
 assert len(selected)==3103 and sum(x["bytes"] for x in selected)==42299849 and len({x["path"] for x in selected})==3103
 assert [x["path"] for x in selected]==sorted(x["path"] for x in selected)
 assert sum(x["path"].endswith(".swift") for x in selected)==2971
 for row in selected:safe_relative(row["path"])
 assert audit["sourceCommit"]==SOURCE_COMMIT and audit["sourceTree"]==SOURCE_TREE and audit["fullIndexCount"]==23342
 assert audit["sourceCohort"]["canonicalVector"]==PINS["selected"] and len(audit["commands"])==5
 assert len(installed)==149 and sum(x["bytes"] for x in installed)==24357375
 for key in audit["environmentRefusals"]:assert not env.get(key),"unqualified environment override: "+key
 assert not any(v for k,v in env.items() if k.startswith("GIT_TRACE") or k=="GIT_CURL_VERBOSE")
 env.update({"GIT_ALLOW_PROTOCOL":"","GIT_ATTR_NOSYSTEM":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0","TMPDIR":str(ROOT/"tmp"),"PYTHONDONTWRITEBYTECODE":"1","PYTHONUTF8":"1","npm_config_cache":str(ROOT/"npm-cache"),"npm_config_audit":"false","npm_config_fund":"false"})
 NODE=pathlib.Path(shutil.which("node"));GIT=pathlib.Path(shutil.which("git"));NPM=pathlib.Path(shutil.which("npm"));PYTHON=pathlib.Path(sys.executable)
 for p in (NODE,PYTHON,GIT,NPM):
  resolved=p.resolve();s=resolved.stat();assert stat.S_ISREG(s.st_mode) and 0<s.st_size<=256*MiB
  tools["executables"].append({"path":str(p),"resolved":str(resolved),"bytes":s.st_size,"sha256":filehash(resolved)})
 tools_before=tool_observation();r["toolsBefore"]=tools_before
 for label,argv in (("node-version",[str(NODE),"--version"]),("python-version",[str(PYTHON),"--version"]),("git-version",[str(GIT),"--version"]),("npm-version",[str(NPM),"--version"])):
  out,err=run_command(label,argv,5)
  if label=="node-version":assert out.strip()==b"v24.22.0"
  if label=="python-version":assert out.strip()==b"Python 3.12.3"
  if label=="git-version":
   m=re.fullmatch(rb"git version (\d+)\.(\d+)\.(\d+)(?:[^\n]*)\n?",out);assert m and tuple(map(int,m.groups()))>=(2,43,0)
 r["hostedToolsQualified"]=True
 head,_=run_command("actual-head",[str(GIT),"rev-parse","HEAD"],20)
 tree,_=run_command("actual-tree",[str(GIT),"rev-parse","HEAD^{tree}"],20)
 assert head.strip().decode()==SOURCE_COMMIT and tree.strip().decode()==SOURCE_TREE
 tree_raw,_=run_command("actual-full-tree",[str(GIT),"ls-tree","-r","-z","HEAD"],20,stdout_limit=INDEX_LIMIT)
 index_raw,_=run_command("actual-stage-zero-index",[str(GIT),"ls-files","--stage","-z"],20,stdout_limit=INDEX_LIMIT)
 index=parse_index(index_raw);expected={}
 assert tree_raw.endswith(b"\0")
 for line in tree_raw[:-1].split(b"\0"):
  header,path=line.split(b"\t",1);mode,kind,oid=header.split(b" ")
  name=path.decode("utf-8");safe_relative(name);assert name not in expected and kind in (b"blob",b"commit")
  expected[name]={"mode":mode.decode(),"git":oid.decode()}
 assert len(index)==len(expected)==23342 and index==expected
 assert len([p for p in index if p.endswith(".swift")])==2971
 for row in selected:assert index[row["path"]]=={k:row[k] for k in ("mode","git")}
 status,_=run_command("source-status-before",[str(GIT),"status","--porcelain=v1","-z","--untracked-files=all"],20,stdout_limit=INDEX_LIMIT)
 assert status==b"","actual checkout must be clean before original generation"
 r["fullStageZeroIndexEntries"]=23342;r["fullIndexEqualsActualHeadTree"]=True
 allowed_changes={x["path"] for x in audit["outputPreimages"]}
 assert allowed_changes=={"docs/miniapp-sdk/source-inventory.json","docs/miniapp-sdk/MANIFEST_REFERENCE.md","docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"}
 bypath={x["path"]:x for x in selected}
 for row in audit["outputPreimages"]:assert all(bypath[row["path"]][k]==row[k] for k in ("mode","git","bytes","sha256"))
 before=capture_source(True);latest=before;members_before=source_inventory();metadata_before=git_metadata_observation()
 source_output_allocations_before={p:before[p]["allocatedBytes"] for p in sorted(allowed_changes)}
 r["sourceOutputAllocationBaseline"]=source_output_allocations_before
 r["sourceBefore"]=before;r["gitMetadataBefore"]=metadata_before;r["checkoutNamespaceBefore"]=digest((json.dumps(members_before,sort_keys=True,separators=(",",":"))+"\n").encode())
 for name,key in (("package.json","package"),("package-lock.json","lock")):
  raw=PINS[key]["content"].encode();assert digest(raw)=={k:PINS[key][k] for k in ("bytes","git","sha256")}
  create(COMPILER/name,raw)
 current=None
 run_command("original-compiler-npm-ci",[str(NPM),"ci"],180,role="dependency-install",cwd=COMPILER)
 compiler_before=compiler_observation();r["compilerBefore"]=compiler_before
 latest=verify_boundary("after-hosted-install",set(),latest)
 expected_names=["inventory-write","inventory-check","reachability-generate","reachability-check","python-fixtures"]
 assert [x["name"] for x in audit["commands"]]==expected_names
 assert [x["seconds"] for x in audit["commands"]]==[60,60,60,60,120]
 original_root=audit["root"]+"/source"
 original_compiler=audit["compiler"]["entry"]
 for command in audit["commands"]:
  current=None
  argv=[]
  for i,value in enumerate(command["argv"]):
   if i==0:
    assert value in ("/usr/local/bin/node","/usr/bin/python3")
    argv.append(str(NODE if value.endswith("/node") else PYTHON))
   elif value==original_compiler:argv.append(str(COMPILER/"node_modules/typescript/lib/typescript.js"))
   elif value.startswith(original_root+"/"):argv.append(str(SRC/value[len(original_root)+1:]))
   else:argv.append(value)
  latest=verify_boundary("before-"+command["name"],set(),latest)
  assert compiler_observation()==compiler_before,"hosted compiler changed"
  out,err=run_command(command["name"],argv,command["seconds"],role=command["role"])
  latest=verify_boundary("after-"+command["name"],set(command["allowedWrites"]),latest)
  assert compiler_observation()==compiler_before
  if command["name"] in ("inventory-write","inventory-check"):r[command["name"]+"OutputJoin"]=generated_output_join(False)
  if command["name"] in ("reachability-generate","reachability-check","python-fixtures"):r[command["name"]+"OutputJoin"]=generated_output_join(True)
  if command["name"]=="python-fixtures":r["pythonFiveOracle"]=python_oracle(out,err)
 assert r["originalFiveCommandCount"]==5
 status,_=run_command("source-status-after",[str(GIT),"status","--porcelain=v1","-z","--untracked-files=all"],20,stdout_limit=INDEX_LIMIT)
 assert not status or status.endswith(b"\0")
 changes=[]
 for line in status.split(b"\0"):
  if not line:continue
  assert line[:3]==b" M " and line[3:].decode("utf-8") in allowed_changes,"unexpected repository modification"
  changes.append(line[3:].decode("utf-8"))
 r["actualModifiedPaths"]=changes;r["allFiveOriginalCommandsReturnedZero"]=True
 r["originalSourcePreservationComplete"]=True
 r["retainedNode17"]={"newNodeCommandExecuted":False,"authority":audit["retainedNode17"],"note":"historical source-equivalence only; no hosted Node17 or source-hygiene67 result"}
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
     value=closed_log(LOGS/(c["label"]+"."+kind),limit,r["ownedFamilyAbsent"])
     c[kind+"After"]=value
     if kind in c:assert stable_fields(value)==stable_fields(c[kind]),"closed log immutable identity changed"
   if before is not None:
    r["sourceAfter"]=capture_source()
    assert source_inventory()==members_before and git_metadata_observation()==metadata_before
    assert all(r["sourceAfter"][p]==before[p] for p in before if p not in allowed_changes)
    if r.get("allFiveOriginalCommandsReturnedZero"):assert r["sourceAfter"]==latest
    output_dir=EVID/"outputs";output_dir.mkdir(mode=0o700)
    r["capturedOutputs"]={}
    for path in sorted(allowed_changes):
     raw,value=read_owned_payload(SRC/path,OUTPUT_LIMIT,physical=r["sourceAfter"][path])
     destination=output_dir/pathlib.Path(path).name;create(destination,raw)
     r["capturedOutputs"][path]={"artifactFile":str(destination.relative_to(EVID)),**digest(raw)}
   if compiler_before is not None:
    r["compilerAfter"]=compiler_observation();assert r["compilerAfter"]==compiler_before
   if tools_before is not None:r["toolsAfter"]=tool_observation();assert r["toolsAfter"]==tools_before
   r["controlsAfter"]={}
   for name,c in control_records.items():
    raw,ident=read_owned_payload(pathlib.Path(c["path"]),c["identity"]["bytes"],physical=c["identity"]);r["controlsAfter"][name]=ident
   checkpoint("terminal-before-receipt")
   r["allocationComponentsBeforeReceipt"]=execution_allocation()
   r["allocatedBytesBeforeReceipt"]=r["allocationComponentsBeforeReceipt"]["combinedBytes"]
   r["terminalBudgetWithReceiptReservePassed"]=r["allocatedBytesBeforeReceipt"]-start_alloc+RECEIPT_RESERVE<=NEW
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
 if r["elapsedSeconds"]>WHOLE_SECONDS:r["errors"].append("original 600-second checked phase budget exceeded")
 good=not r["errors"] and r.get("allFiveOriginalCommandsReturnedZero") and r.get("pythonFiveOracle",{}).get("allReportedOk") and r.get("ownedFamilyAbsent") and r["ownLockReleased"] and r["lockDescriptorClosed"] and r.get("terminalBudgetWithReceiptReservePassed")
 r["status"]="HOSTED_ORIGINAL_AUDIT4_AND_PYTHON5_COMPLETE_INDEPENDENT_REVIEW_PENDING" if good else "FAILED_OR_INCOMPLETE_HOSTED_ORIGINAL_AUDIT"
 r["independentAcceptance"]="PENDING_ROOT_RAW_LOG_OUTPUT_AND_JOB_REVIEW"
 if phase_created and receipt_parent_is_owned():
  receipt=(json.dumps(r,sort_keys=True,indent=2)+"\n").encode()
  if len(receipt)>RECEIPT_RESERVE:raise RuntimeError("complete receipt exceeds 8 MiB reserve")
  create(EVID/"result.json",receipt)
 print(json.dumps({"status":r["status"],"errors":r["errors"],"originalCommands":r["originalFiveCommandCount"],"pythonReportedMethods":r.get("pythonFiveOracle",{}).get("reportedMethods"),"nativeAcceptance":"NOT_RUN","newNode17Execution":False,"sourceHygiene67Execution":False}))
sys.exit(0 if good else 1)
