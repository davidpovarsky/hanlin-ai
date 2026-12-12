import os,sys,pathlib,stat,subprocess,signal,time,datetime,json,hashlib,zipfile,shutil,resource
d=json.loads(sys.argv[1]);root=pathlib.Path(d["root"]);proc=None;created=False
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def expired(signum,frame):raise TimeoutError("bounded artifact custody exceeded80s")
signal.signal(signal.SIGALRM,expired);signal.alarm(80)
r={"schemaVersion":1,"kind":"CURRENT_HOST_PROVIDER_ARTIFACT_CUSTODY","sourceCommit":d["head"],"run":d["run"],"job":d["job"],"artifact":d["artifact"]["id"],"root":str(root),"pid":os.getpid(),"pgid":os.getpgrp(),"startedAtUTC":now(),"uid":os.getuid(),"index":[],"sourceExecution":False,"nativeExecution":False,"wrapper":"Alternative bounded tmpfs data-only custody; original gh GET and byte/path checks retained; explicit volatile storage, not durable archive or test replay"}
print(json.dumps({"kind":"artifact_custody_controller","pid":r["pid"],"pgid":r["pgid"],"root":str(root)}),flush=True)
try:
 assert os.getuid()==999 and d["artifact"]["workflow_run"]["head_sha"]==d["head"] and d["artifact"]["workflow_run"]["id"]==d["run"] and d["artifact"]["expired"] is False
 assert str(root)=="/dev/shm/shortcuts-host48878622324-custody-3be487f3-01"
 assert not os.path.lexists(root) and root.parent==pathlib.Path("/dev/shm") and root.parent.resolve()==root.parent
 parent=root.parent.lstat()
 assert stat.S_ISDIR(parent.st_mode) and parent.st_uid==0 and stat.S_IMODE(parent.st_mode)==0o1777
 mounts=[line.split() for line in pathlib.Path("/proc/mounts").read_text().splitlines()]
 assert any(row[0]=="tmpfs" and row[1]=="/dev/shm" and row[2]=="tmpfs" for row in mounts)
 before=shutil.disk_usage(root.parent).free;r["initialFreeBytes"]=before
 r["storage"]="VOLATILE_TMPFS_NOT_ENCRYPTED_ARCHIVE";r["primaryDiskFreeBytes"]=shutil.disk_usage("/mnt/development").free
 r["namespaceParent"]={"path":str(root.parent),"uid":parent.st_uid,"mode":stat.S_IMODE(parent.st_mode)}
 resource.setrlimit(resource.RLIMIT_FSIZE,(100*1024**2,100*1024**2))
 mem={}
 for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
  k,v=line.split(":",1);mem[k]=int(v.strip().split()[0])*1024
 r["initialAvailableRAM"]=mem["MemAvailable"]
 assert before>=640*1024**2 and mem["MemAvailable"]>=1024*1024**2
 assert 0<d["artifact"]["size_in_bytes"]<100*1024**2
 root.mkdir(mode=0o700);created=True
 assert root.lstat().st_uid==999 and stat.S_IMODE(root.lstat().st_mode)==0o700 and root.resolve()==root
 archive=root/(d["artifact"]["name"]+".zip")
 fd=os.open(archive,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 argv=["/usr/bin/gh","api","repos/"+d["repo"]+"/actions/artifacts/"+str(d["artifact"]["id"])+"/zip","--allow-escape-sequences"]
 r["command"]=argv
 with os.fdopen(fd,"wb") as target:
  proc=subprocess.Popen(argv,stdout=target,stderr=subprocess.PIPE,start_new_session=True)
  r["childPID"]=proc.pid;r["childPGID"]=os.getpgid(proc.pid);assert r["childPGID"]==proc.pid
  print(json.dumps({"kind":"artifact_get_child","pid":proc.pid,"pgid":r["childPGID"],"atUTC":now()}),flush=True)
  _,err=proc.communicate(timeout=60)
 r["downloadExit"]=proc.returncode;r["downloadStderr"]=err.decode()
 (root/"download.stderr.log").write_text(r["downloadStderr"])
 assert proc.returncode==0
 st=archive.lstat();assert stat.S_ISREG(st.st_mode) and st.st_uid==999 and st.st_nlink==1 and st.st_size==d["artifact"]["size_in_bytes"]
 with archive.open("rb") as f: digest=hashlib.file_digest(f,"sha256").hexdigest()
 assert "sha256:"+digest==d["artifact"]["digest"]
 r["archive"]={"path":str(archive),"bytes":st.st_size,"sha256":digest,"providerDigestExact":True,"uid":st.st_uid,"mode":stat.S_IMODE(st.st_mode),"device":st.st_dev,"inode":st.st_ino,"mtimeNS":str(st.st_mtime_ns)}
 proofBytes=0
 with zipfile.ZipFile(archive) as z:
  infos=z.infolist();names=[i.filename for i in infos]
  assert len(infos)==len(set(names))==len(set(x.casefold() for x in names))==len(d["expectedPaths"]) and set(names)==set(d["expectedPaths"])
  assert sum(i.file_size for i in infos)<128*1024**2
  for info in infos:
   name=pathlib.PurePosixPath(info.filename);assert not name.is_absolute() and ".." not in name.parts and str(name)==info.filename and not info.is_dir() and not(info.flag_bits&1)
   assert stat.S_IFMT(info.external_attr>>16)!=stat.S_IFLNK
   h=hashlib.sha256();size=0;chunks=[]
   retain=info.filename!="build/runtime-host/RuntimeHostResources.zip"
   if retain:assert info.file_size<8*1024**2
   with z.open(info) as f:
    while True:
     b=f.read(1024*1024)
     if not b:break
     size+=len(b);h.update(b)
     if retain:chunks.append(b)
   assert size==info.file_size
   row={"path":info.filename,"bytes":size,"sha256":h.hexdigest(),"crc32":info.CRC,"compressedBytes":info.compress_size}
   if retain:
    raw=b"".join(chunks);proofBytes+=len(raw);assert proofBytes<=16*1024**2
    target=root/"retained"/name;target.parent.mkdir(parents=True,exist_ok=True)
    fd=os.open(target,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    with os.fdopen(fd,"wb") as f:f.write(raw)
    assert target.read_bytes()==raw
    row["retainedPath"]=str(target)
   r["index"].append(row)
 try:os.killpg(proc.pid,0);r["childGroupAbsent"]=False
 except ProcessLookupError:r["childGroupAbsent"]=True
 assert r["childGroupAbsent"]
 r["retainedMetadataBytes"]=proofBytes
 r["ownedAllocatedBytes"]=sum(p.lstat().st_blocks*512 for p in [root,*root.rglob("*")])
 r["freeAfterBytes"]=shutil.disk_usage(root.parent).free
 finalmem={}
 for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
  k,v=line.split(":",1);finalmem[k]=int(v.strip().split()[0])*1024
 r["finalAvailableRAM"]=finalmem["MemAvailable"]
 assert r["ownedAllocatedBytes"]<=128*1024**2 and r["freeAfterBytes"]>=512*1024**2 and finalmem["MemAvailable"]>=1024*1024**2
 r["status"]="OUTER_ARCHIVE_DIGEST_EXACT_ALL17_MEMBERS_CRC_SHA_VERIFIED"
except BaseException as e:
 r["status"]="ARTIFACT_CUSTODY_FAILED_OR_BLOCKED";r["error"]=type(e).__name__+": "+str(e)
 if proc is not None and proc.poll() is None:
  try:
   assert os.getpgid(proc.pid)==proc.pid
   os.killpg(proc.pid,signal.SIGTERM)
   try:proc.communicate(timeout=2)
   except subprocess.TimeoutExpired:
    assert os.getpgid(proc.pid)==proc.pid
    os.killpg(proc.pid,signal.SIGKILL);proc.communicate(timeout=2)
  except BaseException as cleanup:r["cleanupError"]=type(cleanup).__name__+": "+str(cleanup)
finally:
 signal.alarm(0);r["finishedAtUTC"]=now();r["rootCreated"]=created
 if created:
  p=root/"RESULT.json";assert not os.path.lexists(p);p.write_text(json.dumps(r,indent=2)+"\n")
 print(json.dumps(r),flush=True)
raise SystemExit(0 if r["status"]=="OUTER_ARCHIVE_DIGEST_EXACT_ALL17_MEMBERS_CRC_SHA_VERIFIED" else 1)
