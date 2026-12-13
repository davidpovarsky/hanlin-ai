import os,sys,json,pathlib,hashlib,subprocess,base64,time,datetime,resource,io,contextlib,shutil
assert os.getuid()==999
if sys.flags.optimize: raise RuntimeError("Unoptimized qualification required")
def memory_available():
 fields=dict(line.split(":",1) for line in pathlib.Path("/proc/meminfo").read_text().splitlines())
 return int(fields["MemAvailable"].split()[0])*1024
before={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"availableRAMBytes":memory_available(),"developmentDiskFreeBytes":shutil.disk_usage("/mnt/development").free,"transportDiskFreeBytes":shutil.disk_usage("/var/lib/sentinelx/uploads").free}
assert before["availableRAMBytes"]>=6*1024**3 and min(before["developmentDiskFreeBytes"],before["transportDiskFreeBytes"])>=4*1024**3,"Original conservative read/parse resource floors"
gh=pathlib.Path("/usr/bin/gh")
hh=hashlib.sha256()
with gh.open("rb") as f:
 for block in iter(lambda:f.read(1048576),b""):hh.update(block)
assert gh.stat().st_size==41373856 and hh.hexdigest()=="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
spec=[("zip","086a976d39659eab3a3dd764204284382f09ce9e",571674,"f91b46eddcd05029e609406b1cc2aabf9084c367f20f1e2bdc951ea0a05377e7"),("witness","067b53c3bbda56268318a782cf090bdbfbe193cf",58540,"3c0d2560ce74df99c245e352f00ab1b49b1a3709f0f7ff22566659a1553544df")]
texts={};reads=[]
for role,git,size,sha in spec:
 t=time.monotonic()
 p=subprocess.run([str(gh),"api","--method","GET","repos/davidpovarsky/hanlin-ai/git/blobs/"+git],capture_output=True,timeout=12)
 assert p.returncode==0,p.stderr.decode()
 j=json.loads(p.stdout);assert j["sha"]==git and j["encoding"]=="base64"
 data=base64.b64decode(j["content"])
 assert len(data)==size and hashlib.sha256(data).hexdigest()==sha
 assert hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()==git
 texts[role]=data
 reads.append({"role":role,"git":git,"bytes":size,"sha256":sha,"readExit":0,"seconds":time.monotonic()-t})
import zipfile,stat
resource.setrlimit(resource.RLIMIT_AS,(256*1024**2,256*1024**2))
resource.setrlimit(resource.RLIMIT_CPU,(8,8))
started=time.monotonic()
def identity(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}
w=json.loads(texts["witness"])
assert w["fileCount"]==94 and w["directoryCount"]==31 and w["originalMethods"]==32
assert w["sourceCommit"]=="940c6d3116b6f6fb1a335d32f705a45976969d8d"
assert w["sourceTree"]=="92e26ea70d5d1b57e19f3b3488314f7cee82d351"
files={row["path"]:row["identity"] for row in w["files"]}
assert len(files)==94 and len(w["directories"])==31 and "." in w["directories"]
files["ROOT-CUSTODY.json"]={**identity(texts["witness"]),"mode":"0o600"}
dirs={k+"/":v for k,v in w["directories"].items() if k!="."}
expected=set(files)|set(dirs)
assert len(expected)==125
rows=[]
with zipfile.ZipFile(io.BytesIO(texts["zip"])) as z:
 infos=z.infolist()
 assert len(infos)==125 and len({x.filename for x in infos})==125 and {x.filename for x in infos}==expected
 for info in infos:
  assert time.monotonic()-started<10
  rel=pathlib.PurePosixPath(info.filename)
  assert not rel.is_absolute() and ".." not in rel.parts and not info.flag_bits&1
  assert info.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED)
  mode=info.external_attr>>16
  body=z.read(info)
  pin=identity(body)
  if info.filename in dirs:
   assert info.is_dir() and stat.S_ISDIR(mode) and pin["bytes"]==0 and body==b""
   assert stat.S_IMODE(mode)==int(dirs[info.filename]["mode"],8)
   kind="directory"
  else:
   record=files[info.filename]
   assert not info.is_dir() and stat.S_ISREG(mode) and not stat.S_ISLNK(mode)
   assert pin=={k:record[k] for k in ("bytes","git","sha256")}
   assert stat.S_IMODE(mode)==int(record["mode"],8)
   if info.filename=="ROOT-CUSTODY.json":assert body==texts["witness"]
   kind="file"
  rows.append({"path":info.filename,"type":kind,"mode":oct(stat.S_IMODE(mode)),**pin,"wholeCRCRead":True})
assert sum(r["type"]=="file" for r in rows)==95 and sum(r["type"]=="directory" for r in rows)==30
report={"schema":"ROOT_PORTABLE32_WHOLE_GIT_CAPSULE_READBACK_V1","status":"PASS_FULL_BINARY_GET_AND_ALL125_MEMBERS","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"uid":os.getuid(),"python":sys.version,"optimization":sys.flags.optimize,"source":identity(pathlib.Path(__file__).read_bytes()),"before":before,"inputReads":reads,"wholeZIP":identity(texts["zip"]),"wholeCustody":identity(texts["witness"]),"members":rows,"fileCount":95,"directoryCount":30,"actualPhysicalFilesInCapsule":94,"rootCustodyBytesExact":True,"everyMemberCRCAndFullHash":True,"sourceCommit":w["sourceCommit"],"sourceTree":w["sourceTree"],"elapsedReviewSeconds":time.monotonic()-started,"peakSelfKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"archiveExtracted":False,"hostSourceReadOrMutation":False,"testsRerun":False,"nativeAcceptance":False,"originalAcquisitionPattern":"3c2f60adaab09bdd1766b2dc61e3409265c19802 fixed two immutable Git reads"}
print(json.dumps(report,sort_keys=True,indent=2)+"\n")
