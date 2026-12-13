import os,json,pathlib,hashlib,stat,datetime,time,fcntl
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

P=json.loads("{\"root\":{\"dev\":2049,\"inode\":5331971,\"uid\":999,\"gid\":1003,\"mode\":\"0o2700\"},\"evidence\":{\"dev\":2049,\"inode\":5331984,\"uid\":999,\"gid\":1003,\"mode\":\"0o2700\"},\"raw\":{\"dev\":2049,\"inode\":5332811,\"uid\":999,\"gid\":1003,\"mode\":\"0o600\",\"mtime_ns\":\"1797165685179825419\",\"ctime_ns\":\"1797165685179825419\",\"allocatedBytes\":65536,\"bytes\":65388,\"git\":\"526f0887b8cc04bef11e1328cb46743050fe417c\",\"sha256\":\"97e8398f633c5ee6bc23d9cce8fcb2702f1508301a0e9a47de207d0beacce173\"},\"provider\":{\"job\":\"job_f0511155a344\",\"started\":\"2026-12-13T12:41:21.826378+00:00\",\"finished\":\"2026-12-13T12:41:25.196261+00:00\",\"exitCode\":0,\"error\":null,\"outputTruncated\":false},\"source\":\"b0830f520bebd58993e73361d16907ad522b9cb5\",\"peer\":\"ada633890cf002ea213cdb25fa1d90763cb439a2\"}")
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-validator-publication-one-uid999-3be487f3-01");SRC=ROOT/"source";EVID=ROOT/"evidence"
OUT=EVID/"independent-materialization-return-01.json"
assert os.getuid()==os.geteuid()==999 and not os.path.lexists(OUT)
assert directory_identity(ROOT)==P["root"] and directory_identity(EVID)==P["evidence"]
raw,raw_identity=read_owned_payload(EVID/"materialization.json",P["raw"]["bytes"],physical=P["raw"]);m=json.loads(raw)
assert m["status"]=="MATERIALIZED_EXACT11_ORIGINAL_ONE_NOT_RUN" and not m["errors"]
iraw,ii=read_owned_payload(EVID/"EXECUTION-INPUTS.json",16043,{"bytes":16043,"git":"4527b47002ff11fe080b2e4c148ca8ca8d5f14dd","sha256":"2cc909790de98a6e788fe53fddcad2ed5d1c8977b7f87c59fa689d07fd3d5c83"})
inputs=json.loads(iraw);assert inputs["sourceBasis"]==m["sourceBasis"]
r={"schema":"root.original-one-validator-materialization-independent-return.v1","started":now(),"uid":os.getuid(),"status":"IN_PROGRESS","provider":P["provider"],"originalStagerGit":P["source"],"sourcePeer":P["peer"],"receipt":raw_identity,"root":P["root"],"evidence":P["evidence"],"sourceAfter":{},"retainedAfter":{},"controls":{},"streams":[],"tools":{}}
for row in m["files"]:
 path=SRC/row["path"]
 for par in [path.parent,*path.parent.parents]:
  if par==ROOT.parent:break
  directory_identity(par)
 _,v=read_owned_payload(path,row["actual"]["bytes"],physical=row["actual"]);assert v==m["after"][row["path"]];r["sourceAfter"][row["path"]]=v
r["sourceInventory"]=source_inventory();assert r["sourceInventory"]==m["sourceInventory"] and len(r["sourceInventory"])==21
assert len(r["sourceAfter"])==11 and sum(v["bytes"] for v in r["sourceAfter"].values())==664665
oldroot=pathlib.Path(inputs["retainedRoot"]["path"]);assert directory_identity(oldroot)==inputs["retainedRoot"]["identity"]
for item in inputs["sourceFiles"]:
 if item["origin"]!="EXACT_RETAINED_ORIGINAL_COPY":continue
 old=m["retainedCopiesAfter"][item["path"]];assert old==m["retainedCopiesBefore"][item["path"]]
 for par,v in old["parents"].items():assert directory_identity(pathlib.Path(par))==v
 _,v=read_owned_payload(pathlib.Path(item["retained"]["path"]),item["bytes"],item,item["retained"]["physical"])
 assert v==old["actual"]
 for par,pv in old["parents"].items():assert directory_identity(pathlib.Path(par))==pv
 r["retainedAfter"][item["path"]]={"actual":v,"parents":old["parents"]}
assert len(r["retainedAfter"])==9
r["controls"]["EXECUTION-INPUTS.json"]=ii
for item in m["dependencies"]:
 _,v=read_owned_payload(ROOT/item["path"],item["actual"]["bytes"],physical=item["actual"]);assert v==m["dependenciesAfter"][item["path"]];r["controls"][item["path"]]=v
for fetch in m["fetches"]:
 assert fetch["returncode"]==0 and fetch["status"]=="EXACT_BLOB_READ_AND_FAMILY_RETURNED"
 for name in ("stdout","stderr"):
  row=fetch[name];physical={k:v for k,v in row.items() if k not in ("path","capture")}
  _,v=read_owned_payload(pathlib.Path(row["path"]),row["bytes"],physical=physical)
  r["streams"].append({"path":row["path"],"kind":name,"actual":v})
for name in ("gh","python"):
 old=m[name+"After"];assert old==m[name+"Before"]
 v=executable_observation(old["path"],old["resolved"],old["sha256"],old["bytes"]);assert v==old;r["tools"][name]=v
ids={(m["controller"]["pid"],m["controller"]["startTicks"]):m["controller"]}
for x in m["knownProcessIdentities"]:ids[(x["pid"],x["startTicks"])]=x["last"]
for f in m["fetches"]:
 x=f["directIdentity"];ids[(x["pid"],x["startTicks"])]=x
pg=sorted({x["pgid"] for x in ids.values()});sid=sorted({x["sid"] for x in ids.values()})
r["observedOriginalIdentities"]=[{"pid":a,"startTicks":b,"last":v} for (a,b),v in sorted(ids.items())]
r["originalProcessGroups"]=pg;r["originalSessions"]=sid;r["samples"]=[]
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
   if str(ROOT).encode() in cmd or b"one_validator_materialize_01.py" in cmd:namespace.append(x)
  except (FileNotFoundError,ProcessLookupError):continue
  except (PermissionError,ValueError,IndexError) as e:unresolved.append({"pid":int(p.name),"error":type(e).__name__})
 exact=[x for x in rows if (x["pid"],x["startTicks"]) in ids]
 groups=[x for x in rows if x["pgid"] in pg];sessions=[x for x in rows if x["sid"] in sid]
 sample={"UTC":now(),"exactBirthMatches":exact,"processGroupMatches":groups,"sessionMatches":sessions,"namespaceMatches":namespace,"unresolved":unresolved}
 r["samples"].append(sample)
 assert not exact and not groups and not sessions and not namespace and not unresolved,sample
 if attempt==0:time.sleep(.25)
lock=EVID/"materialization.lock";ls=lock.lstat();assert stat.S_ISREG(ls.st_mode) and not lock.is_symlink() and ls.st_uid==999 and ls.st_nlink==1 and ls.st_size==0
fd=os.open(lock,os.O_RDWR|os.O_NOFOLLOW)
try:
 opened=os.fstat(fd);assert (opened.st_dev,opened.st_ino)==(ls.st_dev,ls.st_ino)
 fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB);fcntl.flock(fd,fcntl.LOCK_UN)
finally:os.close(fd)
assert (lock.lstat().st_dev,lock.lstat().st_ino)==(ls.st_dev,ls.st_ino)
r["ownObservedLock"]={"path":str(lock),"dev":ls.st_dev,"inode":ls.st_ino,"uid":ls.st_uid,"gid":ls.st_gid,"mode":oct(stat.S_IMODE(ls.st_mode)),"bytes":ls.st_size,"availableWithoutCreation":True}
r["privateTemporaryEntries"]={n:sorted(p.name for p in (ROOT/n).iterdir()) for n in ("tmp","delivery-tmp","delivery-cache")}
assert not any(r["privateTemporaryEntries"].values())
assert directory_identity(ROOT)==P["root"] and directory_identity(EVID)==P["evidence"]
assert read_owned_payload(EVID/"materialization.json",P["raw"]["bytes"],physical=P["raw"])[1]==raw_identity
assert directory_identity(oldroot)==inputs["retainedRoot"]["identity"]
r["retainedAllocatedBytesBeforeReturn"]=allocated(ROOT);assert r["retainedAllocatedBytesBeforeReturn"]+1048576<=16777216
r["status"]="QUALIFIED_EXACT11_STAGE_RETURN_ORIGINAL_METHOD_NOT_RUN";r["finished"]=now()
r["ownFutureAllocation"]={"RAMBytes":0,"ownedRootGrowthBytes":0,"providerAllowanceBytes":0,"priorRAMBytes":268435456,"priorOwnedRootBytes":16777216,"priorProviderAllowanceBytes":16777216,"retainedBytesNotFreed":True}
r["productOrTestExecutedByObserver"]=False;r["sourceFilesWrittenByObserver"]=False
body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode();assert len(body)<=1048576
create(OUT,body);again,physical=read_owned_payload(OUT,len(body),digest(body));assert again==body
print(json.dumps({"receiptPath":str(OUT),"receiptIdentity":physical,"receiptRaw":body.decode(),"source11":True,"retained9":True,"sourceEntries21":True,"processBirths":len(ids),"processGroups":len(pg),"sessions":len(sid),"status":r["status"]},ensure_ascii=False))
