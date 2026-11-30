import hashlib,json,os,pathlib,resource,stat,time,zipfile
ROOT=pathlib.Path("/workspace/scratch/ae335eba85e3/apple_release/selected13-original-custody-3")
ARCHIVE=ROOT/"resolution.evidence.original.zip"
INDEX=ROOT/"resolution.zip-members.original.json"
OUT=ROOT/"selected-originals"
START=time.monotonic()
LIVE=2281701376
CAP=67108864
OWNED=544487395
def require(v,m):
 if not v: raise ValueError(m)
def live():
 require(time.monotonic()-START<60,"Finite selected-original custody deadline")
 v=os.statvfs(ROOT);require(v.f_bavail*v.f_frsize>=LIVE,"Original intake live floor")
def identity(p):
 s=p.lstat();return (s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_gid,s.st_nlink,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
before=identity(ARCHIVE)
require(stat.S_ISREG(before[2]) and before[3:6]==(1000,1000,1) and before[6]==443824099,"Exact original archive identity")
index_raw=INDEX.read_bytes()
require(hashlib.sha256(index_raw).hexdigest()=="fddb1fcd7fa61f80f6fe02d146db39b2c63bffa53e151e440987233433b914b5","Exact whole original member index")
index=json.loads(index_raw)
rows=[r for r in index["members"] if not r.get("directory") and not r["path"].startswith("input-artifacts/")]
require(0<len(rows)<=160 and sum(r["bytes"] for r in rows)<=CAP,"Original finite selected-body budget")
mem={}
for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
 k,_,v=line.partition(":")
 if k=="MemAvailable":mem[k]=int(v.split()[0])*1024
v=os.statvfs(ROOT)
admission={"freeBytes":v.f_bavail*v.f_frsize,"requiredFreeBytes":LIVE+sum(r["bytes"] for r in rows),"MemAvailableBytes":mem["MemAvailable"],"requiredMemoryBytes":1610612736}
require(admission["freeBytes"]>=admission["requiredFreeBytes"] and admission["MemAvailableBytes"]>=admission["requiredMemoryBytes"],"Fresh original custody resources")
require(not OUT.exists() and not OUT.is_symlink(),"Create-only selected-original namespace")
OUT.mkdir(mode=0o700)
selected=[]
with zipfile.ZipFile(ARCHIVE) as z:
 for row in rows:
  live();name=row["path"];path=pathlib.PurePosixPath(name)
  require(not path.is_absolute() and all(x not in ("",".","..") for x in path.parts) and "\\" not in name,"Exact safe indexed original")
  raw=z.read(name)
  require(len(raw)==row["bytes"] and hashlib.sha256(raw).hexdigest()==row["sha256"],"Whole indexed original body")
  target=OUT/path;target.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
  fd=os.open(target,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
  with os.fdopen(fd,"wb") as stream:
   require(stream.write(raw)==len(raw),"Whole original write")
   stream.flush();os.fsync(stream.fileno())
  require(target.read_bytes()==raw,"Whole retained original readback")
  selected.append(dict(row,localPath=str(target),gitBlob=hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest()))
require(identity(ARCHIVE)==before,"Original archive metadata/content identity stable")
logical=sum(p.stat().st_size for p in ROOT.rglob("*") if p.is_file())
allocated=sum(p.lstat().st_blocks*512 for p in ROOT.rglob("*"))
require(logical<=OWNED and allocated<=OWNED,"Original aggregate custody cap")
receipt={"schema":"pinkha-selected13-whole-original-members-retention-v1","status":"PASS_WHOLE_SELECTED_ORIGINALS","archive":{"path":str(ARCHIVE),"bytes":443824099,"sha256":"810027a2742a07eab0d7ad459b3a2acb279565f4a9aff2ce38bc569684cb6c66"},"memberIndexSHA256":hashlib.sha256(index_raw).hexdigest(),"admission":admission,"selectedFiles":len(selected),"selectedBytes":sum(r["bytes"] for r in selected),"files":selected,"archiveIdentityBefore":before,"archiveIdentityAfter":identity(ARCHIVE),"elapsedSeconds":time.monotonic()-START,"peakResidentBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"childrenStarted":0,"networkRequests":0,"originalsRewritten":False,"ownedLogicalBytes":logical,"ownedAllocatedBytes":allocated}
raw=(json.dumps(receipt,indent=2,sort_keys=True)+"\n").encode()
p=ROOT/"selected-originals-custody.json"
fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,"wb") as stream:stream.write(raw);stream.flush();os.fsync(stream.fileno())
require(p.read_bytes()==raw,"Selected receipt whole readback")
print(json.dumps({"status":receipt["status"],"selectedFiles":len(selected),"selectedBytes":receipt["selectedBytes"],"elapsedSeconds":receipt["elapsedSeconds"],"receipt":{"path":str(p),"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()},"ownedLogicalBytes":logical,"ownedAllocatedBytes":allocated,"childrenStarted":0,"networkRequests":0},sort_keys=True))
