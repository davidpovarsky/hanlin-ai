import os,sys,json,stat,hashlib,signal,time,datetime,resource
from pathlib import Path
def timeout(signum,frame):raise TimeoutError("bounded readonly metadata custody exceeded15s")
signal.signal(signal.SIGALRM,timeout);signal.alarm(15)
d=json.loads(sys.argv[1]);root=Path(d["root"])
assert os.getuid()==999 and root==Path("/mnt/development/projects/evidence/shortcuts-host48938887904-metadata-3be487f3-01") and root.resolve()==root
def ident(s):return dict(device=s.st_dev,inode=s.st_ino,uid=s.st_uid,gid=s.st_gid,mode=stat.S_IMODE(s.st_mode),nlink=s.st_nlink,bytes=s.st_size,mtimeNS=str(s.st_mtime_ns),ctimeNS=str(s.st_ctime_ns))
def absent(call,pid):
 try:call(pid,0)
 except ProcessLookupError:return True
 except PermissionError:return False
 return False
rs=root.lstat();assert stat.S_ISDIR(rs.st_mode) and rs.st_uid==999 and rs.st_gid==1003 and rs.st_dev==2049 and stat.S_IMODE(rs.st_mode) in (0o700,0o2700)
expected={x["path"]:x for x in d["expected"]};assert len(expected)==16 and len(d["smallBodyPaths"])==6
wanted_dirs={str(root)}
for name in expected:
 p=Path(name);assert p.is_relative_to(root)
 for parent in p.parents:
  if parent==root or parent.is_relative_to(root):wanted_dirs.add(str(parent))
seen_files=set();seen_dirs={str(root)};allocated=rs.st_blocks*512;walk=[root]
while walk:
 directory=walk.pop()
 with os.scandir(directory) as entries:
  for e in entries:
   p=Path(e.path);s=p.lstat();assert p.resolve()==p and s.st_uid==999 and s.st_dev==2049 and not p.is_symlink()
   allocated+=s.st_blocks*512
   if stat.S_ISDIR(s.st_mode):
    assert str(p) in wanted_dirs;seen_dirs.add(str(p));walk.append(p)
   else:
    assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and str(p) in expected
    seen_files.add(str(p))
   assert len(seen_files)+len(seen_dirs)<=64
assert seen_files==set(expected) and seen_dirs==wanted_dirs
rows=[];bodies={}
for name,x in expected.items():
 p=Path(name);before=p.lstat()
 assert stat.S_ISREG(before.st_mode) and before.st_nlink==1 and before.st_uid==999 and before.st_size==x["bytes"] and before.st_size<=524288
 fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
 try:
  assert ident(os.fstat(fd))==ident(before)
  with os.fdopen(fd,"rb",closefd=False) as stream:raw=stream.read(x["bytes"]+1)
  assert ident(os.fstat(fd))==ident(before)
 finally:os.close(fd)
 assert ident(p.lstat())==ident(before) and len(raw)==x["bytes"] and hashlib.sha256(raw).hexdigest()==x["sha256"]
 git=hashlib.sha1(("blob "+str(len(raw))+"\0").encode()+raw).hexdigest()
 rows.append({"path":name,**ident(before),"sha256":x["sha256"],"gitBlob":git,"allocated":before.st_blocks*512})
 if name in d["smallBodyPaths"] or name==str(root/"RESULT.json"):bodies[name]=raw.decode("utf-8")
observations=[]
for index in range(2):
 observations.append({"observedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"processes":[{"pid":pid,"pgid":pid,"pidAbsent":absent(os.kill,pid),"pgidAbsent":absent(os.killpg,pid)} for pid in d["pids"]]})
 if index==0:time.sleep(0.4)
assert all(p["pidAbsent"] and p["pgidAbsent"] for x in observations for p in x["processes"])
assert ident(root.lstat())==ident(rs)
r={"schemaVersion":1,"kind":"CURRENT_HOST_METADATA_ONLY_READONLY_PHYSICAL_CUSTODY","collectorJob":d["collectorJob"],"root":str(root),"rootIdentity":ident(rs),"uid":os.getuid(),"allocatedBytes":allocated,"fileCount":len(rows),"directoryCount":len(seen_dirs),"files":rows,"directories":sorted(seen_dirs),"observations":observations,"allKnownPIDPGAbsentTwice":True,"all16FilesExact":True,"smallRawUTF8Bodies":bodies,"observerPeakRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"artifactGET":False,"targetMutation":False,"ownObserverClosureClaim":False,"globalDescendantClosureClaim":False,"zipOrOmittedBodiesRetained":False}
out=json.dumps(r);assert len(out.encode())<65536
signal.alarm(0);print(out,flush=True)
