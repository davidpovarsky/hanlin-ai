exec /usr/bin/python3 -B - <<'__ORIGINAL_CONSUMER_ATTEMPT02_3BE487F3__'
import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,re
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01")
SRC=ROOT/"source";SDK=ROOT/"sdk";EVID=ROOT/"evidence";PHASE="original-consumer-first-insertion-01";RESULT=EVID/(PHASE+".json")
ROOT_DEVICE=2049;ROOT_INODE=1335346;MATERIALIZATION_GIT="eb173ed1769610f55cbafa1d6e8b40fe2399b3e7";RUNTIME_ADMISSION_TEXT=r'''{"phase":"original-consumer-first-insertion-01","root":"/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01","sourceCommit":"85d524c2ac297c19f0abe03bec764d4ec928e12a","inputsGit":"3d2fd1e79f27c40e711c735f91f2fdc007431502","observedAtUTC":"2026-12-14T08:16:28.119597+00:00","authority":"Root explicit second pre-entry attempt after original attempt01 returned1 at unchanged capacity assertion before lock/producer creation. Fresh read-only diagnostic d574d9883df306c31a070aa5cd7a47897658596b proves all capacity floors now fit, producer lock/receipt/baseline/generated destinations absent, generation empty. No first-attempt products/tests existed. Retain named review b7c65d4600e3199209ce5678e021327dcba3bcce and all conservative Fleet3GiB/extra2GiB assumptions; no floors reduced, allocations released or test bypass. Successful independent stage reader f4557d04ac0b094225a0390bd4a82d04e48d6cd8 and reader own-return e683fa462908f1c406cd1bd47bca50ff6511e569 retained.","namedPeerReviewComplete":true,"ownRAMBytes":268435456,"ownNEWBytes":16777216,"osRAMReserveBytes":2147483648,"osDiskReserveBytes":2147483648,"ordinaryRAMMarginBytes":536870912,"ordinaryDiskMarginBytes":134217728,"peers":[{"name":"Hanlin Main A, Root, B and C standing GCP allocations","ramBytes":0,"newBytes":0,"authority":"Authenticated original inbox msg-0ff01f1cabe6419f840a1f86a2161e41 from agent-2ce29d90badc4a2c8c90b62fdf24379f, created1797233463; explicit standing allocations0/0, not global idle. Transient metadata stays in ordinary margins."},{"name":"Fleet active task-9518 / Wave5B and unresolved migration planning allowance","ramBytes":3221225472,"newBytes":3221225472,"authority":"Root retained conservative planning assumption, NOT a Fleet-authenticated forecast or upper bound. Original Fleet task1221440469347633/story1221457892337412 reports active work. Old allowance remains; no release or zeroing. Current owner clarification requested in story1221457843931601."},{"name":"Additional shared GCP activity including historically observed SQC or unattributed workloads","ramBytes":2147483648,"newBytes":2147483648,"authority":"Additional Root conservative planning allowance beyond Fleet, OS and ordinary margins. No assertion these workloads are absent, no owner-declared upper bound, no prior reserve released."},{"name":"Current internal Source, Presentation and Share lanes","ramBytes":0,"newBytes":0,"authority":"Root coordinates real agents14daa35a/ba2fd4f1/9c293c1c on connector/source review only; no persistent GCP process or stage assigned. Root is sole host executor. Actual consumer stage and independent reader completed, own-return e683fa462908f1c406cd1bd47bca50ff6511e569 verified. No global idle claim."}]}'''
if type(ROOT_DEVICE) is not int or type(ROOT_INODE) is not int or not isinstance(MATERIALIZATION_GIT,str) or re.fullmatch(r"[0-9a-f]{40}",MATERIALIZATION_GIT) is None or not isinstance(RUNTIME_ADMISSION_TEXT,str):raise SystemExit("UNBOUND_CONSUMER_MATERIALIZATION_OR_FRESH_ADMISSION_NOT_READY")
INPUTS_GIT="3d2fd1e79f27c40e711c735f91f2fdc007431502";CONSUMER_INPUT_GIT="4a2a600a6d010bf4a961c0de7c16524f245f8f25"
WIRE_TEMPLATE_GIT="a757473fbf253c96fe8e6be87b3fa88285ca2ed1"
BASE_SOURCE_COMMIT="85d524c2ac297c19f0abe03bec764d4ec928e12a";BASE_SOURCE_TREE="3395dd9c409d37594d7eafeb2cb72075ca43d952"
RAM=201326592;CONTROLLER_RAM=67108864;RAM_FORECAST=RAM+CONTROLLER_RAM;NEW=16777216;OS_RESERVE=2147483648
LOG_LIMIT=4194304;CASE_ENTRY_CAP=256;RECEIPT_RESERVE=8388608
WHOLE_SECONDS=165
PBX_REL="source/AI_HLY.xcodeproj/project.pbxproj";OUTPUTS=(PBX_REL,)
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
def source_inventory(base=SRC):
 rows=[]
 for parent,dirs,files in os.walk(base,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<512,"selected source membership cap512"
   p=pathlib.Path(parent)/name;s=p.lstat()
   rows.append({"path":p.relative_to(base).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","uid":s.st_uid,"nlink":s.st_nlink,"symlink":stat.S_ISLNK(s.st_mode)})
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
craw,consumer_identity=read_owned_payload(EVID/"FIRST-INSERTION-INPUTS.json",1048576)
mraw,materialization_identity=read_owned_payload(EVID/"materialization.json",8388608)
assert digest(iraw)["git"]==INPUTS_GIT and digest(craw)["git"]==CONSUMER_INPUT_GIT and digest(mraw)["git"]==MATERIALIZATION_GIT
inputs=json.loads(iraw);consumer=json.loads(craw);m=json.loads(mraw)
assert inputs["schema"]=="hanlin-sdk-first-consumer-original-execution-inputs.v1"
assert consumer["schema"]=="hanlin-sdk-first-insertion-inputs.v1"
assert inputs["root"]==str(ROOT) and len(inputs["sourceFiles"])==21 and len(inputs["postInstallerFiles"])==27
assert sum(x["bytes"] for x in inputs["sourceFiles"])==559268 and sum(x["bytes"] for x in inputs["postInstallerFiles"])==609585
assert all(x["gitMode"]=="100644" for x in inputs["postInstallerFiles"])
assert inputs["sourceBasis"]["baseCommit"]==BASE_SOURCE_COMMIT and inputs["sourceBasis"]["baseTree"]==BASE_SOURCE_TREE
assert consumer["receiving"]["commit"]==BASE_SOURCE_COMMIT and consumer["receiving"]["tree"]==BASE_SOURCE_TREE
assert consumer["product"]["commit"]==inputs["sourceBasis"]["sdkCommit"]=="6f3f6cd0a4ce92a7694e714c9dc8045354a1880d"
assert consumer["sourceCount"]==20 and consumer["sourceBytes"]==557149 and len(consumer["sdkInputs"])==7
expected_all={x["path"]:x for x in inputs["postInstallerFiles"]}
expected_initial={x["path"]:x for x in inputs["sourceFiles"]}
assert len(expected_all)==27 and len(expected_initial)==21
assert set(expected_initial)==set(expected_all)-{x["path"] for x in inputs["installerOutputs"]}
assert len(inputs["installerOutputs"])==6 and all(x["role"]=="ORIGINAL_INSTALLER_OUTPUT" for x in inputs["installerOutputs"])
for row in consumer["sourceRows"]:
 item=expected_all["source/"+row["path"]]
 assert {k:item[k] for k in ("git","sha256","bytes")}=={k:row[k] for k in ("git","sha256","bytes")}
for row in consumer["sdkInputs"]:
 item=expected_all["sdk/"+row["path"]]
 assert {k:item[k] for k in ("git","sha256","bytes")}=={k:row[k] for k in ("git","sha256","bytes")}
assert m["status"]=="MATERIALIZED_EXACT21_CONSUMER_ORIGINAL_PRODUCERS_NOT_RUN" and m["sourceRoot"]==str(SRC) and m["sdkRoot"]==str(SDK)
assert m["baseSourceCommit"]==BASE_SOURCE_COMMIT and m["baseSourceTree"]==BASE_SOURCE_TREE
assert m["inputsGit"]==INPUTS_GIT and m["consumerInputGit"]==CONSUMER_INPUT_GIT
assert m["rootIdentity"]==root_identity and m["evidenceIdentity"]==evidence_identity
assert m["wholeFamilyCurrentlyAbsent"] and m["ownLockReleased"] and m["lockDescriptorClosed"]
assert len(m["files"])==21 and {x["path"] for x in m["files"]}==set(expected_initial)
praw,python_record_identity=read_owned_payload(EVID/"PYTHON-OBSERVATION.json",16384,expected=inputs["pythonTool"]["originalObservation"])
assert praw==inputs["pythonTool"]["rawObservation"].encode(),"original Python observation was rewritten"
python_expected=json.loads(praw)
assert python_expected["requested"]=="/usr/bin/python3" and python_expected["resolved"]=="/usr/bin/python3.12" and python_expected["uid"]==999 and python_expected["optimization"]==0 and python_expected["stableRead"] is True
assert {k:python_expected[k] for k in ("bytes","sha256","version")}=={k:inputs["pythonTool"][k] for k in ("bytes","sha256","version")}
assert len(m["dependencies"])==3 and {x["path"] for x in m["dependencies"]}=={"evidence/FIRST-INSERTION-INPUTS.json","controllers/APPLY-FIRST-INSERTION-TEMPLATE.py","controllers/run_original_consumer.py"}
dependency_before={x["path"]:read_owned_payload(ROOT/x["path"],x["actual"]["bytes"],physical=x["actual"])[1] for x in m["dependencies"]}
template_raw,template_actual=read_owned_payload(ROOT/"controllers/APPLY-FIRST-INSERTION-TEMPLATE.py",65536,expected=inputs["wireOperator"])
assert digest(template_raw)["git"]==WIRE_TEMPLATE_GIT
stage_known=[m["controller"],*[x["last"] for x in m["knownProcessIdentities"]]]
stage_births={(x["pid"],x["startTicks"]) for x in stage_known};stage_groups={x["pgid"] for x in stage_known};stage_sessions={x["sid"] for x in stage_known}
stage_rows=procrows()
assert all((x["pid"],x["startTicks"]) not in stage_births and x["pgid"] not in stage_groups and x["sid"] not in stage_sessions for x in stage_rows.values()),"known materializer/controller family still present"
stage_fetch_before={}
for item in m["fetches"]:
 for key in ("stdout","stderr"):
  recorded=item[key];path=pathlib.Path(recorded["path"])
  assert path.parent==EVID/"fetch" and recorded["capture"]=="COMPLETE_STABLE"
  old={k:v for k,v in recorded.items() if k not in ("path","capture")}
  stage_fetch_before[str(path)]=read_owned_payload(path,old["bytes"],physical=old)[1]
for row in m["files"]:
 path=ROOT/row["path"];assert path.lstat().st_nlink==1
 for parent in [path.parent,*path.parent.parents]:
  if parent==ROOT.parent:break
  directory_identity(parent)
before={x["path"]:bounded_identity(ROOT/x["path"],x["actual"]["bytes"]) for x in m["files"]}
assert all(before[x["path"]]==x["actual"] and before[x["path"]]["uid"]==999 and before[x["path"]]["mode"]=="0o600" for x in m["files"])
assert all({k:before[x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
source_members_before=source_inventory();sdk_members_before=source_inventory(SDK)
expected_source_initial={**{path:"directory" for path in inputs["sourceDirectories"] if path},**{x["originalPath"]:"file" for x in inputs["sourceFiles"] if x["group"]=="source"}}
expected_sdk={**{path:"directory" for path in inputs["sdkDirectories"] if path},**{x["originalPath"]:"file" for x in inputs["sourceFiles"] if x["group"]=="sdk"}}
assert {x["path"]:x["kind"] for x in source_members_before}==expected_source_initial
assert {x["path"]:x["kind"] for x in sdk_members_before}==expected_sdk
assert all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in source_members_before+sdk_members_before)
assert not os.path.lexists(SRC/"HanlinMiniAppsApp/ShortcutsSDK")
assert all(not os.path.lexists(ROOT/x["path"]) for x in inputs["installerOutputs"])
for parent in [SRC,SDK,*SRC.parents]:assert not os.path.lexists(parent/".git")
for key in [*inputs["environmentRefusals"],"PYTHONOPTIMIZE"]:
 assert not os.environ.get(key),"unqualified ambient override: "+key
env=os.environ.copy()
explicit={"TMPDIR":str(ROOT/"tmp"),"PYTHONDONTWRITEBYTECODE":"1","PYTHONNOUSERSITE":"1","PYTHONUTF8":"1"}
env.update(explicit)
python_before=selected_python_observation()
assert python_before==m["pythonAfter"],"selected Python differs from completed materialization"
expected_commands=[
 {"label":"installer01","argv":["/usr/bin/python3","-B",str(SDK/"HostIntegration/install.py"),str(SRC/"HanlinMiniAppsApp/ShortcutsSDK"),"--modules","bridge","pickers","data","devices","spotlight","diagnostics"],"outerSeconds":20},
 {"label":"generation01","argv":["/usr/bin/python3","-B",str(EVID/"generation01/APPLY-FIRST-INSERTION.py")],"outerSeconds":60},
 {"label":"tests01","argv":["/usr/bin/python3","-B","Scripts/SDK/tests/test_shortcuts_sdk_host.py","-v"],"outerSeconds":60}]
assert inputs["commands"]==expected_commands
assert inputs["originalMethodCount"]==8 and inputs["originalAssertionSites"]==26
assert inputs["originalMethodNames"]==consumer["execution"]["expectedSortedMethods"] and len(set(inputs["originalMethodNames"]))==8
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
auxiliary_before={rel:directory_identity(ROOT/rel) for rel in ("tmp","evidence/generation01")}
assert not any((ROOT/"tmp").iterdir()) and not any((EVID/"generation01").iterdir()),"fresh consumer temporary/evidence directories are not empty"
assert not os.path.lexists(EVID/"BASELINE.json")
assert env.get("HOME")==os.environ.get("HOME")
libc=ctypes.CDLL(None,use_errno=True)
assert libc.prctl(36,1,0,0,0)==0,"PR_SET_CHILD_SUBREAPER failed"
value=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1
lockfd=os.open(EVID/(PHASE+".lock"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600);fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB)
root_created=True
r={"schema":"hanlin-sdk-first-consumer-original-execution.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),
 "baseSourceCommit":BASE_SOURCE_COMMIT,"baseSourceTree":BASE_SOURCE_TREE,"sourceKind":"ISOLATED_SOURCE_COMPOSITION_ON_RECEIVING_COMMIT",
 "sourceRoot":str(SRC),"sdkRoot":str(SDK),"sdkCommit":consumer["product"]["commit"],"checkoutOrIndexClaim":False,
 "rootIdentity":root_identity,"evidenceIdentity":evidence_identity,"materialization":digest(mraw),"inputRecord":digest(iraw),"consumerInput":digest(craw),
 "pythonObservationRecord":digest(praw),"inertControllerAndDependenciesBefore":dependency_before,"stageFetchLogsBefore":stage_fetch_before,
 "explicitEnvironment":explicit,"HOMEUnmodified":True,"before":before,"expectedOriginalCommands":expected_commands,
 "testOutcome":"NOT_RUN","nativeExecution":False,"wholeUpdaterCLI":False,"providerWideValidateGraph":False,
 "providerWideValidateGraphOwner":"UNKNOWN","testAssertionsOrSelectorsModified":False,"automaticRetry":False,"automaticRollback":False,
 "foreignRootsAccessedByExecution":False,"pythonBefore":python_before,"stageKnownReturnCheckedAtEntry":{"births":len(stage_births),"groups":len(stage_groups),"sessions":len(stage_sessions),"oneReadOnlySample":True,"independentMaterializerReturnStillExternal":True},
 "controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},
 "admission":admission,"entry":{"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBytes":start_alloc},
 "forecast":{"descendantRAMBytes":RAM,"controllerAllowanceBytes":CONTROLLER_RAM,"totalRAMBytes":RAM_FORECAST,"wholeNamespaceBytes":NEW,"requiredRAMBytes":required_ram,"requiredDiskBytes":required_disk,"diskMarginBytes":DISK_MARGIN},
 "limits":{"prospectiveWholeSeconds":WHOLE_SECONDS,"providerSeconds":240,"hardWholeDeadline":False,"observedFamilyRSSAbortBytes":RAM,"observedControllerRSSAbortBytes":CONTROLLER_RAM,"observedWholeNamespaceAbortBytes":NEW,"mergedLogBytes":LOG_LIMIT,"receiptReserveBytes":RECEIPT_RESERVE,"kernelHardQuota":False,"sampledNotContinuousPeak":True,"sampledFamilyRSSExcludesController":True,"originalOuterPhaseSeconds":[20,60,60]},
 "commands":[],"errors":[],"aborted":False,"maxSampledFamilyRSSBytes":0,"maxSampledControllerRSSBytes":procrows()[OWN]["rssBytes"],"maximumObservedAllocatedBytes":start_alloc,
 "actualPostInstallerBaseline":None,"actualBoundWireOperator":None,"actualPBX":None,"actualEightTests":None,
 "knownReadBoundary":"Exact selected interpreter bytes/link plus existing normal Python3.12.3 stdlib. Original installer and fixture imports remain unchanged; no Swift/compiler/resolver/native host invocation or whole-stdlib sandbox claim."}
created_controls={};installed=None;produced=None;generation=None;post_members=None
proc=None;wall_start=time.monotonic()
def observe_source():
 return {p:bounded_identity(ROOT/p,x["bytes"]+262144 if p==PBX_REL else x["bytes"]) for p,x in expected_all.items()}
def source_preserved(after):
 return produced is not None and after==produced
def log_capture(p,closed):
 s=p.lstat()
 if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>LOG_LIMIT or not closed:
  return {"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":s.st_size}
 data=bounded_identity(p,LOG_LIMIT)
 return {"capture":"COMPLETE_STABLE" if "git" in data else "INCOMPLETE_RETAINED",**data}
def temporary_capture():
 assert directory_identity(ROOT/"tmp")==auxiliary_before["tmp"]
 temporary=[]
 for path in sorted((ROOT/"tmp").iterdir(),key=lambda item:item.name):
  assert len(temporary)<CASE_ENTRY_CAP,"bounded original temporary residue entry cap exceeded"
  value=path.lstat();assert value.st_uid==999
  temporary.append({"name":path.name,"kind":"symlink" if stat.S_ISLNK(value.st_mode) else "directory" if stat.S_ISDIR(value.st_mode) else "file" if stat.S_ISREG(value.st_mode) else "other","bytes":value.st_size,"target":os.readlink(path) if stat.S_ISLNK(value.st_mode) else None})
 return {"entries":temporary,"deletedByController":False,"linksFollowed":False}
Path=pathlib.Path
sha=lambda b:hashlib.sha256(b).hexdigest()
git=lambda b:hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def physical(s):
 return {'device':s.st_dev,'inode':s.st_ino,'uid':s.st_uid,'gid':s.st_gid,
         'mode':stat.S_IMODE(s.st_mode),'nlink':s.st_nlink,'size':s.st_size,
         'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns}

def read_owned(path):
 assert path.resolve(strict=True)==path
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC)
 with os.fdopen(fd,'rb') as stream:
  first=os.fstat(stream.fileno())
  assert stat.S_ISREG(first.st_mode) and first.st_nlink==1 and first.st_uid==os.getuid()
  data=stream.read()
  last=os.fstat(stream.fileno())
 assert physical(first)==physical(last)==physical(path.lstat()),str(path)
 assert len(data)==last.st_size
 return data,{'git':git(data),'sha256':sha(data),'bytes':len(data),
              'physical':physical(last),'allocatedBytes':last.st_blocks*512}

def stable(row):
 return {key:row[key] for key in ('git','sha256','bytes','physical')}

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
 command=run_command("installer01",expected_commands[0]["argv"],20)
 assert command["returncode"]==0,"unchanged original installer did not succeed"
 installed=observe_source()
 assert all("capture" not in row for row in installed.values())
 assert all({k:installed[path][k] for k in ("git","sha256","bytes")}=={k:expected_all[path][k] for k in ("git","sha256","bytes")} for path in expected_all)
 assert all(installed[path]==before[path] for path in before),"original installer changed an initial input"
 assert all((ROOT/path).lstat().st_nlink==1 for path in expected_all)
 expected_post_members={**{path:"directory" for path in inputs["postInstallerSourceDirectories"] if path},**{x["originalPath"]:"file" for x in inputs["postInstallerFiles"] if x["group"]=="source"}}
 post_members=source_inventory()
 assert {x["path"]:x["kind"] for x in post_members}==expected_post_members and source_inventory(SDK)==sdk_members_before
 assert all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in post_members)
 for target in inputs["installerOutputs"]:
  template=next(x for x in inputs["sourceFiles"] if x["group"]=="sdk" and x["git"]==target["git"])
  assert read_owned_payload(ROOT/target["path"],target["bytes"])[0]==read_owned_payload(ROOT/template["path"],template["bytes"])[0]
 command["after"]=installed;command["sixGenuineOutputsExact"]=True;command["all21InitialInputsExact"]=True
 command["pythonAfter"]=selected_python_observation();assert command["pythonAfter"]==python_before
 command["custodyClosedBeforeNextPhase"]=True
 baseline={"schema":"hanlin-sdk-first-insertion-baseline.v1","sourceCommit":BASE_SOURCE_COMMIT,"sourceTree":BASE_SOURCE_TREE,
           "sdkCommit":consumer["product"]["commit"],"rows":[]}
 for path,key in ((SRC,"rootTuple"),(EVID,"evidenceTuple")):
  value=path.lstat()
  baseline[key]={"path":str(path),"device":value.st_dev,"inode":value.st_ino,"uid":value.st_uid,"gid":value.st_gid,"mode":stat.S_IMODE(value.st_mode)}
 for row in consumer["sourceRows"]:
  data,actual=read_owned(SRC/row["path"])
  assert {key:actual[key] for key in ("git","sha256","bytes")}=={key:row[key] for key in ("git","sha256","bytes")}
  baseline["rows"].append({"path":row["path"],"actual":actual})
 baseline_raw=(json.dumps(baseline,ensure_ascii=False,indent=2)+"\n").encode()
 assert len(baseline_raw)<=1048576
 create(EVID/"BASELINE.json",baseline_raw)
 baseline_actual=read_owned_payload(EVID/"BASELINE.json",1048576)[1]
 assert digest(baseline_raw)=={key:baseline_actual[key] for key in ("git","sha256","bytes")}
 created_controls["BASELINE.json"]=baseline_actual;r["actualPostInstallerBaseline"]=baseline_actual
 template=template_raw.decode("utf-8");bound=template
 bindings=[
  ("W_PATH = None\n","W_PATH = "+repr(str(SRC))+"\n"),
  ("E_PATH = None\n","E_PATH = "+repr(str(EVID))+"\n"),
  ("BASELINE_GIT = None\n","BASELINE_GIT = "+repr(baseline_actual["git"])+"\n")]
 for old,new in bindings:
  assert bound.count(old)==1
  bound=bound.replace(old,new,1)
 reverse=bound
 for old,new in reversed(bindings):
  assert reverse.count(new)==1
  reverse=reverse.replace(new,old,1)
 assert reverse==template and digest(reverse.encode())["git"]==WIRE_TEMPLATE_GIT
 bound_raw=bound.encode();create(EVID/"generation01/APPLY-FIRST-INSERTION.py",bound_raw)
 bound_actual=read_owned_payload(EVID/"generation01/APPLY-FIRST-INSERTION.py",65536)[1]
 assert digest(bound_raw)=={key:bound_actual[key] for key in ("git","sha256","bytes")}
 created_controls["generation01/APPLY-FIRST-INSERTION.py"]=bound_actual;r["actualBoundWireOperator"]=bound_actual
 binding={"schema":"hanlin-sdk-first-insertion-three-actual-bindings.v1","before":digest(template_raw),"after":digest(bound_raw),
          "bindings":[{"before":old,"after":new} for old,new in bindings],"wholeInverseExact":True,"baseline":baseline_actual}
 binding_raw=(json.dumps(binding,ensure_ascii=False,indent=2)+"\n").encode()
 create(EVID/"generation01/OPERATOR-BINDING.json",binding_raw)
 created_controls["generation01/OPERATOR-BINDING.json"]=read_owned_payload(EVID/"generation01/OPERATOR-BINDING.json",1048576)[1]
 assert allocated(ROOT)+RECEIPT_RESERVE<=NEW and shutil.disk_usage(ROOT).free>=DISK_MARGIN+RECEIPT_RESERVE
 command=run_command("generation01",expected_commands[1]["argv"],60)
 assert command["returncode"]==0,"original wire operator did not succeed; no fixture entry"
 generation_raw,generation_actual=read_owned_payload(EVID/"generation01/RECEIPT.json",RECEIPT_RESERVE)
 generation=json.loads(generation_raw);created_controls["generation01/RECEIPT.json"]=generation_actual
 assert generation["schema"]=="HANLIN_ORIGINAL_SHORTCUTS_FIRST_INSERTION01" and generation["status"]=="PASS"
 assert generation["inputGit"]==CONSUMER_INPUT_GIT and generation["baselineGit"]==baseline_actual["git"]
 assert generation["sourceCommit"]==BASE_SOURCE_COMMIT and generation["sourceTree"]==BASE_SOURCE_TREE and generation["sdkCommit"]==consumer["product"]["commit"]
 assert generation["generatorInvocationAttempts"]==generation["generatorInvocationsWithRealOutput"]==generation["idempotencyInvocations"]==1
 assert generation["pbxWriteAttempted"] and generation["pbxWriteCompleted"] and generation["fullPBXFirstInsertionReverseExact"] and generation["idempotencyExact"]
 assert generation["allOther19SourceFilesExact"] and generation["allOtherExistingRawObjectSpansExact"] and generation["allTopLevelGraphFieldsExact"]
 assert not generation["wholeUpdaterCLI"] and not generation["providerWideValidateGraph"] and generation["nativeAcceptance"]=="NOT_RUN"
 produced=observe_source()
 assert all(produced[path]==installed[path] for path in expected_all if path!=PBX_REL)
 assert {key:produced[PBX_REL][key] for key in ("git","sha256","bytes")}==generation["producedPBX"]
 assert source_inventory()==post_members and source_inventory(SDK)==sdk_members_before
 r["actualPBX"]=produced[PBX_REL];r["actualGenerationReceipt"]=generation_actual
 command["after"]=produced;command["allOther26InputsExact"]=True;command["pythonAfter"]=selected_python_observation()
 assert command["pythonAfter"]==python_before
 command["custodyClosedBeforeNextPhase"]=True
 command=run_command("tests01",expected_commands[2]["argv"],60)
 r["testOutcome"]="ORIGINAL_EIGHT_COMMAND_RETURNED_RAW_LOG_REVIEW_PENDING"
 assert command["returncode"]==0,"original eight-method fixture returned nonzero"
 log_raw,log_actual=read_owned_payload(pathlib.Path(command["logPath"]),LOG_LIMIT)
 assert {key:log_actual[key] for key in ("git","sha256","bytes")}=={key:command["log"][key] for key in ("git","sha256","bytes")}
 text=log_raw.decode("utf-8")
 seen=re.findall(r"^(test_\w+) \([^\n]+\) \.\.\. ok$",text,re.M)
 assert sorted(seen)==inputs["originalMethodNames"] and len(seen)==len(set(seen))==8,"exact original eight outcomes required"
 assert len(re.findall(r"^Ran 8 tests in [0-9.]+s$",text,re.M))==1 and len(re.findall(r"^OK$",text,re.M))==1
 r["actualEightTests"]={"actualMethodNames":seen,"count":8,"allExactOkLines":True,"skips":0,"errors":0,"failures":0,"summary":"Ran8/OK","log":log_actual,"independentRawReview":"PENDING"}
 after_tests=observe_source();assert after_tests==produced,"original eight-method fixture modified an input or product"
 assert source_inventory()==post_members and source_inventory(SDK)==sdk_members_before
 command["after"]=after_tests;command["pythonAfter"]=selected_python_observation();assert command["pythonAfter"]==python_before
 command["temporaryEvidence"]=temporary_capture();assert command["temporaryEvidence"]["entries"]==[]
 command["custodyClosedBeforeNextPhase"]=True
 r["originalThreePhaseCustodyComplete"]=True
 r["status"]="ORIGINAL_INSTALLER_WIRE_AND_EIGHT_TESTS_RETURNED_FINAL_CUSTODY_PENDING"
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
   r["after"]=observe_source()
   r["all27PostGenerationFilesExact"]=source_preserved(r["after"]) and all((ROOT/path).lstat().st_nlink==1 for path in expected_all)
   r["allSevenSDKInputsPreserved"]=all(r["after"][path]==before[path] for path in before if path.startswith("sdk/"))
   r["sourceInventoryAfter"]=source_inventory();r["sdkInventoryAfter"]=source_inventory(SDK)
   r["sourceNamespacesExact"]=post_members is not None and r["sourceInventoryAfter"]==post_members and r["sdkInventoryAfter"]==sdk_members_before
   if not r["all27PostGenerationFilesExact"] or not r["sourceNamespacesExact"] or not r["allSevenSDKInputsPreserved"]:r["errors"].append("original consumer input/product namespace custody incomplete")
   control_before={"EXECUTION-INPUTS.json":input_identity,"FIRST-INSERTION-INPUTS.json":consumer_identity,"materialization.json":materialization_identity,"PYTHON-OBSERVATION.json":python_record_identity}
   r["controlFilesAfter"]={name:read_owned_payload(EVID/name,old["bytes"],physical=old)[1] for name,old in control_before.items()}
   r["controlFilesPreserved"]=r["controlFilesAfter"]==control_before
   r["inertControllerAndDependenciesAfter"]={name:read_owned_payload(ROOT/name,old["bytes"],physical=old)[1] for name,old in dependency_before.items()}
   r["inertControllerAndDependenciesPreserved"]=r["inertControllerAndDependenciesAfter"]==dependency_before
   r["stageFetchLogsAfter"]={name:read_owned_payload(pathlib.Path(name),old["bytes"],physical=old)[1] for name,old in stage_fetch_before.items()}
   r["stageFetchLogsPreserved"]=r["stageFetchLogsAfter"]==stage_fetch_before
   r["createdControlsAfter"]={name:read_owned_payload(EVID/name,old["bytes"],physical=old)[1] for name,old in created_controls.items()}
   r["createdControlsPreserved"]=r["createdControlsAfter"]==created_controls
   r["temporaryEvidenceAfter"]=temporary_capture();r["fixtureResidueDeletedByController"]=False
   if r["temporaryEvidenceAfter"]["entries"]:r["errors"].append("original fixture temporary residue retained")
   r["generationDirectoryIdentityPreserved"]=directory_identity(EVID/"generation01")==auxiliary_before["evidence/generation01"]
   r["finalOutputs"]={"installerBindings":{x["originalPath"]:r["after"].get(x["path"]) for x in inputs["installerOutputs"]},"PBX":r["after"].get(PBX_REL),"producerReceipt":bounded_identity(EVID/"generation01/RECEIPT.json",RECEIPT_RESERVE)}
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
   if r["controllerMaximumRSSKiB"]*1024>CONTROLLER_RAM:r["errors"].append("controller high-water RSS exceeds64MiB allowance")
   if r["allocatedBytesBeforeReceipt"]+RECEIPT_RESERVE>NEW:r["errors"].append("terminal whole namespace plus8MiB receipt reserve exceeds16MiB bound")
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
 custody_complete=not r["aborted"] and not r["errors"] and len(r["commands"])==3 and all(x.get("custodyClosedBeforeNextPhase") for x in r["commands"]) and r.get("originalThreePhaseCustodyComplete") and r["wholeFamilyCurrentlyAbsent"] and r.get("all27PostGenerationFilesExact") and r.get("allSevenSDKInputsPreserved") and r.get("sourceNamespacesExact") and r.get("controlFilesPreserved") and r.get("inertControllerAndDependenciesPreserved") and r.get("stageFetchLogsPreserved") and r.get("createdControlsPreserved") and r.get("generationDirectoryIdentityPreserved") and r.get("selectedPythonPreserved") and r["ownLockReleased"] and r["lockDescriptorClosed"] and receipt_parent_is_owned()
 passed=custody_complete and all(x["returncode"]==0 for x in r["commands"]) and r.get("actualEightTests",{}).get("count")==8
 r["allThreeOriginalResultsRetained"]=len(r["commands"])==3 and all(x.get("returncode") is not None and x.get("finalLog",{}).get("capture")=="COMPLETE_STABLE" for x in r["commands"])
 r["status"]="ORIGINAL_INSTALLER_WIRE_AND_EIGHT_TESTS_CUSTODY_COMPLETE_RAW_REVIEW_PENDING" if passed else "ORIGINAL_CONSUMER_EXECUTION_OR_CUSTODY_INCOMPLETE_FAILURE_RETAINED"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>8388608 or not receipt_parent_is_owned():
  print(json.dumps({"status":"FAILED_RECEIPT_SIZE_OR_NAMESPACE_CUSTODY_NOT_WRITTEN","receiptPath":str(RESULT),"fullRecordIdentity":digest(body),"completeReceiptSaved":False,"sourceRoot":str(SRC),"controller":r["controller"],"knownIdentityCount":len(r["knownProcessIdentities"]),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"originalSourcesOutputsAndLogsRetained":True,"noPASSOrCapacityReturn":True},ensure_ascii=False))
  raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"commands":[{"label":x["label"],"returncode":x["returncode"],"elapsedSeconds":x.get("elapsedSeconds"),"log":x.get("finalLog")} for x in r["commands"]],"outputs":r.get("finalOutputs"),"elapsedSeconds":r["elapsedSeconds"],"maxSampledFamilyRSSBytes":r["maxSampledFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"errors":r["errors"]},ensure_ascii=False))
if not passed:raise SystemExit(1)
__ORIGINAL_CONSUMER_ATTEMPT02_3BE487F3__
