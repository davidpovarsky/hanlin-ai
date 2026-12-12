import os,sys,json,stat,hashlib,base64,signal
from pathlib import Path
signal.alarm(15)
p=Path("/mnt/development/projects/evidence/shortcuts-host48938887904-metadata-3be487f3-01/retained/build/runtime-host-validation/source-changes.patch")
expected=json.loads(sys.argv[1]);offset=int(sys.argv[2]);assert offset in (0,30000,60000,90000)
assert os.getuid()==999 and str(p.resolve())==str(p)
def ident(s):return dict(device=s.st_dev,inode=s.st_ino,uid=s.st_uid,gid=s.st_gid,mode=stat.S_IMODE(s.st_mode),nlink=s.st_nlink,bytes=s.st_size,mtimeNS=str(s.st_mtime_ns),ctimeNS=str(s.st_ctime_ns))
before=p.lstat();assert stat.S_ISREG(before.st_mode)
for k,v in ident(before).items():assert expected[k]==v,(k,v)
fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
try:
 assert ident(os.fstat(fd))==ident(before)
 with os.fdopen(fd,"rb",closefd=False) as f:raw=f.read(106494)
 assert ident(os.fstat(fd))==ident(before)
finally:os.close(fd)
assert ident(p.lstat())==ident(before)
assert len(raw)==106493 and hashlib.sha256(raw).hexdigest()=="2c8035c8b3183e684721677265103006baa16f2d8b232c96e70ad99ad9805b35"
chunk=raw[offset:offset+30000]
print(json.dumps({"offset":offset,"bytes":len(chunk),"sha256":hashlib.sha256(chunk).hexdigest(),"base64":base64.b64encode(chunk).decode("ascii"),"identity":ident(before)},separators=(",",":")))
