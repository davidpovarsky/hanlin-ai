import os,json,pathlib,hashlib,stat,datetime,time,fcntl,re
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()

def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}

def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()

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

def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}

def create(p,b):
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(b);f.flush();os.fsync(f.fileno())

P=json.loads("{\"root\":{\"dev\":2049,\"inode\":5331971,\"uid\":999,\"gid\":1003,\"mode\":\"0o2700\"},\"evidence\":{\"dev\":2049,\"inode\":5331984,\"uid\":999,\"gid\":1003,\"mode\":\"0o2700\"},\"actual\":{\"dev\":2049,\"inode\":5333108,\"uid\":999,\"gid\":1003,\"mode\":\"0o600\",\"mtime_ns\":\"1797166394870763893\",\"ctime_ns\":\"1797166394870763893\",\"allocatedBytes\":28672,\"bytes\":27856,\"git\":\"bd07c386e96a32bf42c3cc1dbec85113882f801c\",\"sha256\":\"79996731fde4e3b0f923a86a0f3ab3bc7e593541f90110fdfeddaff4905037ca\"},\"materialization\":{\"dev\":2049,\"inode\":5332811,\"uid\":999,\"gid\":1003,\"mode\":\"0o600\",\"mtime_ns\":\"1797165685179825419\",\"ctime_ns\":\"1797165685179825419\",\"allocatedBytes\":65536,\"bytes\":65388,\"git\":\"526f0887b8cc04bef11e1328cb46743050fe417c\",\"sha256\":\"97e8398f633c5ee6bc23d9cce8fcb2702f1508301a0e9a47de207d0beacce173\"},\"stageReturn\":{\"dev\":2049,\"inode\":5332895,\"uid\":999,\"gid\":1003,\"mode\":\"0o600\",\"mtime_ns\":\"1797165881217744525\",\"ctime_ns\":\"1797165881217744525\",\"allocatedBytes\":32768,\"bytes\":30019,\"git\":\"67fe9dad1aaff1053f62dccf189fd26c0300597c\",\"sha256\":\"bcf5c19e1fae2468ba428fd519a5b602585bec52f30f8b8cea9aee828873b860\"},\"bound\":{\"dev\":2049,\"inode\":5332928,\"uid\":999,\"gid\":1003,\"mode\":\"0o600\",\"mtime_ns\":\"1797166299070241105\",\"ctime_ns\":\"1797166299070241105\",\"allocatedBytes\":28672,\"bytes\":24967,\"git\":\"8caf7a8716d55e902b0d516cfea8b0c882a9e7d1\",\"sha256\":\"3cf44e9029629e37a0064da25efeef83197c8be61313ef642d56177fe560bfbf\"},\"inert\":{\"dev\":2049,\"inode\":5332074,\"uid\":999,\"gid\":1003,\"mode\":\"0o600\",\"mtime_ns\":\"1797165682263837300\",\"ctime_ns\":\"1797165682263837300\",\"allocatedBytes\":28672,\"bytes\":24926,\"git\":\"96299c853ce0fa7391c60c960a0f72fd4559832e\",\"sha256\":\"89cc29e6d562525f07012371d756fbf316565a0e8204e20c656c72490d6c82f1\"},\"provider\":{\"job\":\"job_be1afbc6b689\",\"started\":\"2026-12-13T12:53:13.447604+00:00\",\"finished\":\"2026-12-13T12:53:14.887940+00:00\",\"exitCode\":0,\"error\":null,\"outputTruncated\":false},\"boundGit\":\"8caf7a8716d55e902b0d516cfea8b0c882a9e7d1\",\"stagePeer\":\"183e0ba6d59ad6f66d41307c9651353e3b53f337\"}")
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-validator-publication-one-uid999-3be487f3-01");SRC=ROOT/"source";EVID=ROOT/"evidence"
OUT=EVID/"independent-original-one-return-01.json"
assert os.getuid()==os.geteuid()==999 and not os.path.lexists(OUT)
assert directory_identity(ROOT)==P["root"] and directory_identity(EVID)==P["evidence"]
eraw,ep=read_owned_payload(EVID/"original-one-validator-01.json",P["actual"]["bytes"],physical=P["actual"]);e=json.loads(eraw)
mraw,mp=read_owned_payload(EVID/"materialization.json",P["materialization"]["bytes"],physical=P["materialization"]);m=json.loads(mraw)
assert e["status"]=="ORIGINAL_ONE_COMMAND_AND_CUSTODY_COMPLETE_UNITTEST_LOG_REVIEW_PENDING" and not e["errors"] and not e["aborted"]
assert e["rootIdentity"]==m["rootIdentity"]==P["root"] and e["evidenceIdentity"]==m["evidenceIdentity"]==P["evidence"]
assert e["sourceBasis"]==m["sourceBasis"] and e["materialization"]==digest(mraw)
assert len(e["commands"])==1 and not e["ninePriorCasesReplayed"] and not e["retainedSourceRootsAccessedByExecution"]
c=e["commands"][0];assert c["returncode"]==0 and c["argv"]==["/usr/bin/python3","-B","-m","unittest","-v","test_system_extension_targets.SystemExtensionTargetsTests.test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps"]
assert c["cwd"]==str(SRC/"Scripts/SDK/tests")
lp={k:v for k,v in c["finalLog"].items() if k!="capture"};assert c["finalLog"]["capture"]=="COMPLETE_STABLE" and c["finalLog"]==c["log"]
log,logp=read_owned_payload(pathlib.Path(c["logPath"]),lp["bytes"],physical=lp)
method="test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps";qualified="test_system_extension_targets.SystemExtensionTargetsTests."+method
expected=re.escape(method+" ("+qualified+") ... ok")+"\n\n-{70}\nRan 1 test in ([0-9]+\\.[0-9]+)s\n\nOK\n"
match=re.fullmatch(expected,log.decode());assert match,log.decode()
r={"schema":"root.original-one-validator-independent-execution-return.v1","started":now(),"uid":os.getuid(),"status":"IN_PROGRESS","provider":P["provider"],"root":P["root"],"evidence":P["evidence"],"actualReceipt":ep,"stagePeer":P["stagePeer"],"rawLog":logp,"originalOutcome":{"tests":1,"passed":1,"failures":0,"errors":0,"skipped":0,"expectedFailures":0,"unexpectedSuccesses":0,"unittestSeconds":float(match.group(1)),"wholeLogExact":True},"sourceAfter":{},"controls":{}}
assert e["before"]==e["afterCommand"]==e["after"]==m["after"]
for name,old in e["before"].items():
 p=SRC/name
 for parent in [p.parent,*p.parent.parents]:
  if parent==ROOT.parent:break
  directory_identity(parent)
 _,v=read_owned_payload(p,old["bytes"],physical=old);r["sourceAfter"][name]=v
assert len(r["sourceAfter"])==11 and sum(v["bytes"] for v in r["sourceAfter"].values())==664665
r["sourceInventory"]=source_inventory();assert r["sourceInventory"]==e["sourceInventoryAfter"]==m["sourceInventory"] and len(r["sourceInventory"])==21
for name,old in e["controlFilesAfter"].items():
 _,v=read_owned_payload(EVID/name,old["bytes"],physical=old);r["controls"][name]=v
for name,old in [("evidence/independent-materialization-return-01.json",P["stageReturn"]),("controllers/run_original_validator_one.py",P["inert"]),("controllers/run_original_validator_one_bound01.py",P["bound"])]:
 _,v=read_owned_payload(ROOT/name,old["bytes"],physical=old);r["controls"][name]=v
assert len(r["controls"])==5
braw,bp=read_owned_payload(ROOT/"controllers/run_original_validator_one_bound01.py",P["bound"]["bytes"],physical=P["bound"])
iraw,ip=read_owned_payload(ROOT/"controllers/run_original_validator_one.py",P["inert"]["bytes"],physical=P["inert"])
new=b"ROOT_DEVICE=2049;ROOT_INODE=5331971;MATERIALIZATION_GIT='526f0887b8cc04bef11e1328cb46743050fe417c'";old=b"ROOT_DEVICE=None;ROOT_INODE=None;MATERIALIZATION_GIT=None"
assert braw.count(new)==1 and braw.replace(new,old)==iraw
r["boundWholeInverseExact"]=True
py=e["pythonBefore"];assert py==e["pythonAfter"]==m["pythonAfter"]
r["python"]=executable_observation(py["path"],py["resolved"],py["sha256"],py["bytes"]);assert r["python"]==py
ids={(e["controller"]["pid"],e["controller"]["startTicks"]):e["controller"]}
for x in e["knownProcessIdentities"]:ids[(x["pid"],x["startTicks"])]=x["last"]
assert c["directPID"] in [key[0] for key in ids]
pg=sorted({x["pgid"] for x in ids.values()});sid=sorted({x["sid"] for x in ids.values()})
r["observedOriginalIdentities"]=[{"pid":a,"startTicks":b,"last":v} for (a,b),v in sorted(ids.items())];r["originalProcessGroups"]=pg;r["originalSessions"]=sid;r["samples"]=[]
for attempt in range(2):
 rows=[];unresolved=[];namespace=[]
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit() or int(p.name)==os.getpid():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();a=text[text.rfind(")")+2:].split()
   x={"pid":int(p.name),"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19])}
   cmd=(p/"cmdline").read_bytes();text2=(p/"stat").read_text();a2=text2[text2.rfind(")")+2:].split()
   if int(a2[19])!=x["startTicks"]:unresolved.append({"pid":x["pid"],"reason":"birth changed during observation"});continue
   rows.append(x)
   if str(ROOT).encode() in cmd or b"one_validator_execution_01.py" in cmd:namespace.append(x)
  except (FileNotFoundError,ProcessLookupError):continue
  except (PermissionError,ValueError,IndexError) as ex:unresolved.append({"pid":int(p.name),"error":type(ex).__name__})
 sample={"UTC":now(),"exactBirthMatches":[x for x in rows if (x["pid"],x["startTicks"]) in ids],"processGroupMatches":[x for x in rows if x["pgid"] in pg],"sessionMatches":[x for x in rows if x["sid"] in sid],"namespaceMatches":namespace,"unresolved":unresolved};r["samples"].append(sample)
 assert not any(sample[k] for k in ("exactBirthMatches","processGroupMatches","sessionMatches","namespaceMatches","unresolved")),sample
 if attempt==0:time.sleep(.25)
lock=EVID/"original-one-validator-01.lock";ls=lock.lstat();assert stat.S_ISREG(ls.st_mode) and not lock.is_symlink() and ls.st_uid==999 and ls.st_nlink==1 and ls.st_size==0
fd=os.open(lock,os.O_RDWR|os.O_NOFOLLOW)
try:
 opened=os.fstat(fd);assert (opened.st_dev,opened.st_ino)==(ls.st_dev,ls.st_ino)
 fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB);fcntl.flock(fd,fcntl.LOCK_UN)
finally:os.close(fd)
assert (lock.lstat().st_dev,lock.lstat().st_ino)==(ls.st_dev,ls.st_ino)
r["ownObservedLock"]={"path":str(lock),"dev":ls.st_dev,"inode":ls.st_ino,"uid":ls.st_uid,"gid":ls.st_gid,"mode":oct(stat.S_IMODE(ls.st_mode)),"bytes":0,"availableWithoutCreation":True}
r["privateTemporaryEntries"]=sorted(p.name for p in (ROOT/"tmp").iterdir());assert not r["privateTemporaryEntries"]
assert not os.path.lexists(SRC/".build") and not os.path.lexists(SRC/".swiftpm")
assert directory_identity(ROOT)==P["root"] and directory_identity(EVID)==P["evidence"]
assert read_owned_payload(EVID/"original-one-validator-01.json",P["actual"]["bytes"],physical=P["actual"])[0]==eraw
assert read_owned_payload(pathlib.Path(c["logPath"]),lp["bytes"],physical=lp)[0]==log
r["retainedAllocatedBytesBeforeReturn"]=allocated(ROOT);assert r["retainedAllocatedBytesBeforeReturn"]+1048576<=16777216
r["status"]="QUALIFIED_ORIGINAL_ONE_PASS_AND_OWNED_EXECUTION_RETURN";r["finished"]=now()
r["ownFutureAllocation"]={"RAMBytes":0,"ownedRootGrowthBytes":0,"providerAllowanceBytes":0,"priorRAMBytes":268435456,"priorOwnedRootBytes":16777216,"priorProviderAllowanceBytes":16777216,"retainedBytesNotFreed":True}
r["originalTenOutcome"]="UNCHANGED_FAILED_9_PASS_1_ERROR";r["ninePriorMethodsReplayed"]=False;r["aggregateNewTenPASS"]=False;r["AppleOrConfiguredHostAcceptance"]=False;r["productOrTestExecutedByObserver"]=False;r["sourceFilesWrittenByObserver"]=False
body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode();assert len(body)<=1048576
create(OUT,body);back,physical=read_owned_payload(OUT,len(body),digest(body));assert back==body
print(json.dumps({"receiptPath":str(OUT),"receiptIdentity":physical,"receiptRaw":body.decode(),"status":r["status"],"processBirths":len(ids),"processGroups":len(pg),"sessions":len(sid)},ensure_ascii=False))
