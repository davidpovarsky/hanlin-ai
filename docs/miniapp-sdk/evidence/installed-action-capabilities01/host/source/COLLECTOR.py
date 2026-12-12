import os,sys,pathlib,stat,subprocess,signal,time,datetime,json,hashlib,zipfile,shutil,resource,selectors,io
d=json.loads(sys.argv[1]);root=pathlib.Path(d["root"]);proc=None;created=False;diagnostic=bytearray();archive=None
DIAGNOSTIC_LIMIT=64*1024;RECEIPT_LIMIT=512*1024;RETAINED_LIMIT=3*1024**2;OWNED_LIMIT=4*1024**2
CONTROL_LIMIT=256*1024;MEMORY_LIMIT=512*1024**2;BASELINE_RAM=1024*1024**2;RESIDUAL_FREE=128*1024**2;TMPFS_RESIDUAL_FREE=512*1024**2;ARCHIVE_LIMIT=100*1024**2;STDOUT_LIMIT=64*1024
OMITTED_BODIES=("build/runtime-host/RuntimeHostResources.zip","Scripts/Expo/node_modules/.hanlin-miniapp-install.json","Scripts/NativeScript/node_modules/.hanlin-miniapp-install.json")
whole_deadline=time.monotonic()+80;last_sample=0.0;stdout_bytes=0;diagnostic_written=False;receipt_written=False;control_source=None;control_source_identity=None;control_directory_identity=None
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def expired(signum,frame):raise TimeoutError("bounded artifact custody exceeded80s")
signal.signal(signal.SIGALRM,expired);signal.alarm(80)
r={"schemaVersion":1,"kind":"CURRENT_HOST_PROVIDER_METADATA_ONLY_CUSTODY","sourceCommit":d["head"],"run":d["run"],"job":d["job"],"artifact":d["artifact"]["id"],"root":str(root),"pid":os.getpid(),"pgid":os.getpgrp(),"startedAtUTC":now(),"uid":os.getuid(),"index":[],"sourceExecution":False,"nativeExecution":False,"wrapper":"Original bounded gh GET and full provider/17-member validation with a seekable volatile memory ZIP; only14 raw metadata bodies persist on the primary filesystem; no tmpfs writes, retained ZIP, installed-graph body custody or encrypted archive","omittedBodyPaths":list(OMITTED_BODIES),"memory":{"sampleCount":0,"maximumSampledInclusiveRSS":0},"controlAllocationPeak":0,"ownedAllocationPeak":0}

def emit(value):
 global stdout_bytes
 raw=json.dumps(value);size=len(raw.encode("utf-8"))+1
 assert stdout_bytes+size<=STDOUT_LIMIT,"bounded controller stdout exceeded64KiB"
 stdout_bytes+=size
 print(raw,flush=True)

def proc_row(pid):
 p=pathlib.Path("/proc")/str(pid);text=(p/"stat").read_text()
 tail=text[text.rfind(")")+2:].split()
 return {"pid":pid,"pgid":int(tail[2]),"session":int(tail[3]),"startTicks":tail[19],"rss":int(tail[21])*os.sysconf("SC_PAGE_SIZE"),"uid":p.stat().st_uid}

def group_rows():
 if proc is None or "childPGID" not in r:return []
 result=[];seen=0
 with os.scandir("/proc") as entries:
  for entry in entries:
   if not entry.name.isdecimal():continue
   seen+=1
   assert seen<=16384,"bounded process metadata inventory exceeded"
   try:row=proc_row(int(entry.name))
   except (FileNotFoundError,ProcessLookupError):continue
   except PermissionError:
    if int(entry.name)==proc.pid:raise
    continue
   if row["pgid"]==r["childPGID"]:
    assert row["uid"]==999 and row["session"]==r["childPGID"],"owned group identity changed"
    if row["pid"]==proc.pid and "childStartTicks" in r:assert row["startTicks"]==r["childStartTicks"],"owned leader identity changed"
    result.append(row)
 return result

def memory_check(force=False):
 global last_sample
 tick=time.monotonic()
 assert tick<whole_deadline,"original80s controller work deadline"
 self_peak=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
 assert self_peak<=MEMORY_LIMIT,"controller peak RSS exceeds512MiB"
 if not force and tick-last_sample<0.25:return
 mem={}
 for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
  k,v=line.split(":",1);mem[k]=int(v.strip().split()[0])*1024
 me=proc_row(os.getpid());members=group_rows()
 inclusive=me["rss"]+sum(x["rss"] for x in members)
 child_peak=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024
 sample={"atUTC":now(),"controllerRSS":me["rss"],"controllerPeakRSS":self_peak,"visibleOwnedGroup":members,"inclusiveRSS":inclusive,"reapedChildrenPeakRSS":child_peak,"selfAndReapedPeakSum":self_peak+child_peak,"availableRAM":mem["MemAvailable"]}
 r["memory"]["sampleCount"]+=1;r["memory"]["last"]=sample
 r["memory"]["maximumSampledInclusiveRSS"]=max(r["memory"]["maximumSampledInclusiveRSS"],inclusive)
 assert inclusive<=MEMORY_LIMIT and self_peak+child_peak<=MEMORY_LIMIT,"inclusive sampled/recorded RSS exceeds512MiB"
 assert mem["MemAvailable"]>=BASELINE_RAM,"availableRAM below1GiB baseline"
 last_sample=time.monotonic()

def control_usage():
 global control_source_identity,control_directory_identity
 assert control_source is not None
 p=control_source;directory=p.parent
 assert p.is_absolute() and p.resolve()==p and directory.resolve()==directory
 ds=directory.lstat()
 assert stat.S_ISDIR(ds.st_mode) and ds.st_uid==999 and not(stat.S_IMODE(ds.st_mode)&0o022),"control directory identity/ownership"
 di=(ds.st_dev,ds.st_ino,ds.st_uid,stat.S_IMODE(ds.st_mode))
 if control_directory_identity is None:control_directory_identity=di
 assert di==control_directory_identity,"control directory changed"
 # Reserve the entire bounded stdout even if emitted bytes are still in flight,
 # plus output-file rounding and one directory block; no provider-global claim.
 unit=os.statvfs(directory).f_frsize
 output_reserve=((STDOUT_LIMIT+unit-1)//unit)*unit+2*unit
 rows=[];allocated=ds.st_blocks*512;logical=0
 assert allocated+output_reserve<=CONTROL_LIMIT,"owned controls plus full pending stdout exceed256KiB"
 with os.scandir(directory) as entries:
  for entry in entries:
   assert len(rows)<16,"only original owned script-job metadata may be observed"
   path=pathlib.Path(entry.path);st=path.lstat()
   assert stat.S_ISREG(st.st_mode) and st.st_nlink==1 and path.resolve()==path,"unexpected control entry"
   allocated+=st.st_blocks*512;logical+=st.st_size
   assert allocated+output_reserve<=CONTROL_LIMIT and logical+STDOUT_LIMIT<=CONTROL_LIMIT,"owned controls plus bounded output exceed256KiB"
   rows.append({"path":str(path),"bytes":st.st_size,"allocated":st.st_blocks*512,"uid":st.st_uid,"mode":stat.S_IMODE(st.st_mode),"device":st.st_dev,"inode":st.st_ino,"mtimeNS":str(st.st_mtime_ns)})
 st=p.lstat()
 assert st.st_uid==999 and st.st_nlink==1 and st.st_size==d["collector"]["bytes"],"exact collector control identity"
 with p.open("rb") as f:sha=hashlib.file_digest(f,"sha256").hexdigest()
 assert sha==d["collector"]["sha256"],"collector source bytes changed"
 si=(st.st_dev,st.st_ino,st.st_size,str(st.st_mtime_ns),sha)
 if control_source_identity is None:control_source_identity=si
 assert si==control_source_identity,"collector control source changed"
 r["controlFiles"]=rows;r["controlDirectory"]={"path":str(directory),"device":ds.st_dev,"inode":ds.st_ino,"uid":ds.st_uid,"mode":stat.S_IMODE(ds.st_mode),"allocated":ds.st_blocks*512}
 r["controlSourceSHA256"]=sha;r["controlAllocatedBytes"]=allocated;r["controlOutputReserveBytes"]=output_reserve;r["controlAllocationPeak"]=max(r["controlAllocationPeak"],allocated)
 return allocated

def owned_allocation():
 if not created:return 0
 total=0;paths=[root,*root.rglob("*")]
 assert len(paths)<=64,"owned metadata namespace exceeded64entries"
 for p in paths:
  st=p.lstat()
  assert st.st_uid==999 and (stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode)) and not p.is_symlink(),"owned metadata path identity"
  total+=st.st_blocks*512
 return total

def disk_check(planned=0,reserve_receipt=True,reserve_diagnostic=True):
 controls=control_usage();owned=owned_allocation()
 reserve=(RECEIPT_LIMIT if reserve_receipt and not receipt_written else 0)+(DIAGNOSTIC_LIMIT if reserve_diagnostic and not diagnostic_written else 0)
 free=shutil.disk_usage(root.parent).free;tmpfs_free=shutil.disk_usage("/dev/shm").free
 r["ownedAllocationPeak"]=max(r["ownedAllocationPeak"],owned+controls)
 assert owned+CONTROL_LIMIT+reserve+planned<=OWNED_LIMIT,"4MiB inclusive owned/control reservation"
 assert free-reserve-planned>=RESIDUAL_FREE,"128MiB primary filesystem residual"
 r["tmpfsPlannedAllocationBytes"]=0;r["tmpfsFreeObservationOnly"]=True
 return {"metadataAllocated":owned,"controlsAllocated":controls,"controlReservation":CONTROL_LIMIT,"receiptAndDiagnosticReserve":reserve,"free":free,"tmpfsFree":tmpfs_free,"planned":planned}

def write_owned(path,raw,role):
 assert path.is_relative_to(root) and path!=root and not os.path.lexists(path)
 assert len(raw)<= (RECEIPT_LIMIT if role=="receipt" else DIAGNOSTIC_LIMIT if role=="diagnostic" else RETAINED_LIMIT)
 reserve_receipt=role!="receipt";reserve_diagnostic=role!="diagnostic"
 parents=[];p=path.parent
 while p!=root and not p.exists():parents.append(p);p=p.parent
 unit=os.statvfs(root.parent).f_frsize
 rounded=((len(raw)+unit-1)//unit)*unit
 disk_check(rounded+len(parents)*unit,reserve_receipt,reserve_diagnostic)
 for p in reversed(parents):
  disk_check(unit,reserve_receipt,reserve_diagnostic);p.mkdir(mode=0o700)
  disk_check(0,reserve_receipt,reserve_diagnostic)
 fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:
  for start in range(0,len(raw),65536):
   chunk=raw[start:start+65536]
   disk_check(((len(chunk)+unit-1)//unit)*unit,reserve_receipt,reserve_diagnostic)
   f.write(chunk);f.flush()
   disk_check(0,reserve_receipt,reserve_diagnostic)
 assert path.read_bytes()==raw,"retained raw metadata readback"
 return {"path":str(path),"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()}

def child_group_exists():
 if proc is None or "childPGID" not in r:return False
 try:os.killpg(r["childPGID"],0);return True
 except ProcessLookupError:return False

def stop_owned_child():
 if proc is None:return
 assert r["childPGID"]==proc.pid
 if child_group_exists():
  if proc.poll() is None:assert os.getpgid(proc.pid)==proc.pid
  else:assert group_rows(),"no visible bound member; cannot signal a reused or unobserved group"
  os.killpg(r["childPGID"],signal.SIGTERM)
  until=time.monotonic()+2
  while child_group_exists() and time.monotonic()<until:
   proc.poll();time.sleep(0.02)
  if child_group_exists():
   assert group_rows(),"owned group identity unavailable before KILL"
   os.killpg(r["childPGID"],signal.SIGKILL)
   until=time.monotonic()+2
   while child_group_exists() and time.monotonic()<until:
    proc.poll();time.sleep(0.02)
 assert proc.poll() is not None,"download leader remains outside bound group observation"
 assert not child_group_exists(),"owned download group remains"

emit({"kind":"artifact_custody_controller","pid":r["pid"],"pgid":r["pgid"],"root":str(root)})
try:
 assert os.getuid()==999 and d["artifact"]["workflow_run"]["head_sha"]==d["head"] and d["artifact"]["workflow_run"]["id"]==d["run"] and d["artifact"]["expired"] is False
 assert str(root)=="/mnt/development/projects/evidence/shortcuts-host48938887904-metadata-3be487f3-01"
 assert not os.path.lexists(root) and root.parent==pathlib.Path("/mnt/development/projects/evidence") and root.parent.resolve()==root.parent
 assert [x["path"] for x in d["metadataParentChain"]]==["/mnt","/mnt/development","/mnt/development/projects","/mnt/development/projects/evidence"]
 for expected in d["metadataParentChain"]:
  p=pathlib.Path(expected["path"]);st=p.lstat()
  assert p.resolve()==p and stat.S_ISDIR(st.st_mode) and not p.is_symlink()
  assert (st.st_dev,st.st_ino,st.st_uid,st.st_gid,stat.S_IMODE(st.st_mode))==(expected["device"],expected["inode"],expected["uid"],expected["gid"],expected["mode"]),"authorized primary parent changed"
 parent=root.parent.lstat()
 tmpfs=pathlib.Path("/dev/shm");ts=tmpfs.lstat()
 assert tmpfs.resolve()==tmpfs and stat.S_ISDIR(ts.st_mode) and ts.st_uid==0 and stat.S_IMODE(ts.st_mode)==0o1777
 mounts=[line.split() for line in pathlib.Path("/proc/mounts").read_text().splitlines()]
 assert any(row[0]=="tmpfs" and row[1]=="/dev/shm" and row[2]=="tmpfs" for row in mounts)
 before=shutil.disk_usage(root.parent).free;r["initialFreeBytes"]=before
 r["storage"]="VOLATILE_MEMORY_ZIP_AND_PRIMARY_RAW_METADATA_ONLY";r["primaryDiskFreeBytes"]=before;r["initialTmpfsFreeBytes"]=shutil.disk_usage("/dev/shm").free
 r["namespaceParent"]={"path":str(root.parent),"device":parent.st_dev,"inode":parent.st_ino,"uid":parent.st_uid,"gid":parent.st_gid,"mode":stat.S_IMODE(parent.st_mode)}
 assert d["controlReservationBytes"]==CONTROL_LIMIT
 control_source=pathlib.Path(__file__).absolute()
 assert not control_source.is_relative_to(root) and control_source.lstat().st_dev==parent.st_dev,"actual control must use the same primary filesystem"
 control_usage()
 inherited=resource.getrlimit(resource.RLIMIT_FSIZE)
 effective=min([ARCHIVE_LIMIT]+[x for x in inherited if x!=resource.RLIM_INFINITY])
 resource.setrlimit(resource.RLIMIT_FSIZE,(effective,effective))
 r["fileSizeLimits"]={"inherited":list(inherited),"effective":[effective,effective],"pipeBoundedSeparately":True}
 mem={}
 for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
  k,v=line.split(":",1);mem[k]=int(v.strip().split()[0])*1024
 r["initialAvailableRAM"]=mem["MemAvailable"]
 assert before>=RESIDUAL_FREE+OWNED_LIMIT and mem["MemAvailable"]>=BASELINE_RAM+MEMORY_LIMIT
 assert 0<d["artifact"]["size_in_bytes"]<ARCHIVE_LIMIT
 assert len(d["expectedPaths"])==17 and set(OMITTED_BODIES).issubset(d["expectedPaths"])
 memory_check(True);disk_check(os.statvfs(root.parent).f_frsize)
 root.mkdir(mode=0o700);created=True
 assert root.lstat().st_uid==999 and root.lstat().st_gid==parent.st_gid and stat.S_IMODE(root.lstat().st_mode) in (0o700,0o2700) and root.resolve()==root
 archive=io.BytesIO();received=0
 argv=["/usr/bin/gh","api","repos/"+d["repo"]+"/actions/artifacts/"+str(d["artifact"]["id"])+"/zip","--allow-escape-sequences"]
 r["command"]=argv
 proc=subprocess.Popen(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
 r["childPID"]=proc.pid;r["childPGID"]=os.getpgid(proc.pid);r["childSession"]=os.getsid(proc.pid)
 assert r["childPGID"]==proc.pid==r["childSession"]
 r["childStartTicks"]=proc_row(proc.pid)["startTicks"]
 emit({"kind":"artifact_get_child","pid":proc.pid,"pgid":r["childPGID"],"atUTC":now()})
 os.set_blocking(proc.stdout.fileno(),False);os.set_blocking(proc.stderr.fileno(),False)
 deadline=min(whole_deadline,time.monotonic()+60)
 with selectors.DefaultSelector() as selector:
  selector.register(proc.stdout,selectors.EVENT_READ,"body");selector.register(proc.stderr,selectors.EVENT_READ,"diagnostic")
  while proc.poll() is None or selector.get_map():
   remaining=deadline-time.monotonic()
   if remaining<=0:raise TimeoutError("artifact GET exceeded60s")
   memory_check();disk_check()
   for key,_ in selector.select(min(0.25,remaining)):
    chunk=os.read(key.fileobj.fileno(),1024*1024 if key.data=="body" else 8192)
    if not chunk:selector.unregister(key.fileobj);continue
    if key.data=="body":
     assert received+len(chunk)<=d["artifact"]["size_in_bytes"] and received+len(chunk)<ARCHIVE_LIMIT,"bounded binary pipe exceeded expected provider bytes"
     archive.write(chunk);received+=len(chunk);r["downloadedBytes"]=received
     memory_check()
    else:
     room=DIAGNOSTIC_LIMIT-len(diagnostic);diagnostic.extend(chunk[:room])
     if len(chunk)>room:
      r["downloadDiagnosticLimitExceeded"]=True
      raise RuntimeError("artifact GET stderr exceeded64KiB")
 proc.wait(timeout=max(0.01,deadline-time.monotonic()))
 proc.stdout.close();proc.stderr.close()
 r["downloadExit"]=proc.returncode
 assert proc.returncode==0 and received==d["artifact"]["size_in_bytes"]
 with archive.getbuffer() as view:digest=hashlib.sha256(view).hexdigest()
 assert "sha256:"+digest==d["artifact"]["digest"]
 r["transport"]={"bytes":received,"sha256":digest,"providerDigestExact":True,"storage":"SEEKABLE_VOLATILE_MEMORY","persistentZIP":False}
 memory_check(True);archive.seek(0)
 proofBytes=0
 with zipfile.ZipFile(archive) as z:
  infos=z.infolist();names=[i.filename for i in infos]
  assert len(infos)==len(set(names))==len(set(x.casefold() for x in names))==len(d["expectedPaths"]) and set(names)==set(d["expectedPaths"])
  assert sum(i.file_size for i in infos)<128*1024**2
  for info in infos:
   name=pathlib.PurePosixPath(info.filename);assert not name.is_absolute() and ".." not in name.parts and str(name)==info.filename and not info.is_dir() and not(info.flag_bits&1)
   assert stat.S_IFMT(info.external_attr>>16)!=stat.S_IFLNK
   h=hashlib.sha256();size=0;chunks=[]
   retain=info.filename not in OMITTED_BODIES
   if retain:assert info.file_size<8*1024**2
   with z.open(info) as f:
    while True:
     b=f.read(1024*1024)
     if not b:break
     size+=len(b);h.update(b)
     assert size<=info.file_size
     if retain:
      assert proofBytes+size<=RETAINED_LIMIT,"14 retained raw metadata exceeds3MiB"
      chunks.append(b)
     memory_check()
   assert size==info.file_size
   row={"path":info.filename,"bytes":size,"sha256":h.hexdigest(),"crc32":info.CRC,"compressedBytes":info.compress_size}
   if retain:
    raw=b"".join(chunks);proofBytes+=len(raw);assert proofBytes<=RETAINED_LIMIT
    target=root/"retained"/name
    write_owned(target,raw,"metadata")
    row["retainedPath"]=str(target);row["bodyRetained"]=True
   else:row["bodyRetained"]=False
   r["index"].append(row)
 try:os.killpg(proc.pid,0);r["childGroupAbsent"]=False
 except ProcessLookupError:r["childGroupAbsent"]=True
 assert r["childGroupAbsent"]
 assert len(r["index"])==17 and sum(x["bodyRetained"] for x in r["index"])==14
 r["retainedMetadataBytes"]=proofBytes
 archive.close();archive=None;r["volatileZIPBufferReleased"]=True
 memory_check(True);r["preFinalDisk"]=disk_check()
 r["status"]="OUTER_TRANSPORT_DIGEST_EXACT_ALL17_MEMBERS_CRC_SHA_VERIFIED_METADATA_ONLY"
except BaseException as e:
 r["status"]="ARTIFACT_CUSTODY_FAILED_OR_BLOCKED";r["error"]=type(e).__name__+": "+str(e)
 if proc is not None:
  try:
   if proc.stdout is not None:proc.stdout.close()
   if proc.stderr is not None:proc.stderr.close()
   stop_owned_child()
  except BaseException as cleanup:r["cleanupError"]=type(cleanup).__name__+": "+str(cleanup)
finally:
 signal.alarm(0)
 if archive is not None:archive.close();r["volatileZIPBufferReleased"]=True
 r["finishedAtUTC"]=now();r["rootCreated"]=created
 r["downloadDiagnosticBytes"]=len(diagnostic);r["downloadStderr"]=diagnostic.decode("utf-8","replace")
 r["enforcedBounds"]={"binaryPipeBytes":ARCHIVE_LIMIT,"diagnosticBytes":DIAGNOSTIC_LIMIT,"retained14RawMetadataBytes":RETAINED_LIMIT,"receiptBytes":RECEIPT_LIMIT,"ownedAllocatedIncludingControls":OWNED_LIMIT,"controlReservationBytes":CONTROL_LIMIT,"inclusiveSampledRSS":MEMORY_LIMIT,"primaryFilesystemResidual":RESIDUAL_FREE,"tmpfsPlannedAllocationBytes":0,"tmpfsFreeObservationOnly":True,"availableRAMBaseline":BASELINE_RAM,"stdoutBytes":STDOUT_LIMIT}
 r["timingScope"]="Original80s work alarm is disarmed before finalization; GET60s and ownTERM2/KILL2 retained. No all-path kernel hard-exit or global descendant claim."
 try:
  if created:
   write_owned(root/"download.stderr.log",bytes(diagnostic),"diagnostic");diagnostic_written=True
   r["preReceiptDisk"]=disk_check()
   fm={}
   for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
    k,v=line.split(":",1);fm[k]=int(v.strip().split()[0])*1024
   r["finalAvailableRAM"]=fm["MemAvailable"]
   r["finalControllerPeakRSS"]=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
   r["finalReapedChildrenPeakRSS"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024
   assert fm["MemAvailable"]>=BASELINE_RAM
   assert r["finalControllerPeakRSS"]+r["finalReapedChildrenPeakRSS"]<=MEMORY_LIMIT
   r["childGroupAbsent"]=not child_group_exists()
   assert r["childGroupAbsent"]
   raw=(json.dumps(r,indent=2)+"\n").encode()
   if len(raw)>RECEIPT_LIMIT:
    r["downloadStderr"]=r["downloadStderr"][:8192];r["receiptDiagnosticExcerpt"]=True
    raw=(json.dumps(r,indent=2)+"\n").encode()
   assert len(raw)<=RECEIPT_LIMIT
   record=write_owned(root/"RESULT.json",raw,"receipt");receipt_written=True
   post=disk_check(0,False,False)
   postmem={}
   for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
    k,v=line.split(":",1);postmem[k]=int(v.strip().split()[0])*1024
   assert postmem["MemAvailable"]>=BASELINE_RAM
   assert resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024+resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024<=MEMORY_LIMIT
   r["postReceiptResourceChecksPassed"]=True;r["postReceiptDisk"]=post
   emit({"kind":"final_receipt",**record,"status":r["status"],"postReceiptResourceChecksPassed":True,"metadataAllocatedAfterReceipt":post["metadataAllocated"],"actualControlsAllocated":post["controlsAllocated"],"controlReservation":CONTROL_LIMIT,"finalPrimaryFree":post["free"],"finalTmpfsFree":post["tmpfsFree"]})
 except BaseException as final_error:
  r["status"]="ARTIFACT_CUSTODY_FAILED_OR_BLOCKED";r["postReceiptResourceChecksPassed"]=False
  r["finalizationError"]=type(final_error).__name__+": "+str(final_error)
 terminal=dict(r)
 if len(json.dumps(terminal).encode("utf-8"))+stdout_bytes+1>STDOUT_LIMIT:
  terminal["downloadStderr"]=terminal.get("downloadStderr","")[:1024];terminal["stdoutDiagnosticExcerpt"]=True
 emit(terminal)
raise SystemExit(0 if r["status"]=="OUTER_TRANSPORT_DIGEST_EXACT_ALL17_MEMBERS_CRC_SHA_VERIFIED_METADATA_ONLY" and r.get("postReceiptResourceChecksPassed") is True else 1)
