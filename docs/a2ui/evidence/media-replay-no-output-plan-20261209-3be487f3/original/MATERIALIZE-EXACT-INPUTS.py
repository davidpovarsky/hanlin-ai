import os,pathlib,json,hashlib,subprocess,resource,shutil,stat,datetime,time,signal
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,)*2)
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-media-workspace-pending-retirement-3be487f3")
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-media-taskworkspace-pending-source01")
D=E/"no-output-plan01"; HEAD="0b4a2242c7297273e3d81a4caf3677af0caa48a7"
CAP=64*1024**2
env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
env.update({"GIT_OPTIONAL_LOCKS":"0","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null","GIT_NO_REPLACE_OBJECTS":"1","PYTHONDONTWRITEBYTECODE":"1"})
g=["git","-C",str(W),"-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m","-c","core.preloadIndex=false"]
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(n,d):
 p=D/n;assert not p.exists();b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();p.write_bytes(b);os.chmod(p,0o644);return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def git(*a,input=None):
 p=subprocess.run(g+list(a),capture_output=True,input=input,env=env,timeout=15);assert p.returncode==0,p.stderr.decode();return p.stdout
def allocated(root):
 t=0
 for d,ds,fs in os.walk(root,followlinks=False):
  s=os.lstat(d);assert stat.S_ISDIR(s.st_mode);t+=s.st_blocks*512
  for f in fs:
   p=pathlib.Path(d)/f;s=os.lstat(p);assert stat.S_ISREG(s.st_mode),str(p);t+=s.st_blocks*512
 return t
def physical(p):
 b=p.read_bytes();s=os.lstat(p);assert stat.S_ISREG(s.st_mode) and s.st_nlink==1
 return {"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"inode":s.st_ino,"device":s.st_dev,"mtime_ns":s.st_mtime_ns}
assert not (D/"MATERIALIZATION.json").exists() and not (D/"MATERIALIZATION-START.json").exists()
pre=json.loads((D/"PREFLIGHT.json").read_bytes());assert sha((D/"PREFLIGHT.json").read_bytes())=="70f991172992732aab56c9a27f3e0d35a00c1bdecb2faa0f0c652d44dea6fdae"
assert git("rev-parse","HEAD").decode().strip()==HEAD
assert git("status","--porcelain=v1","-z")==b""
G=pathlib.Path(git("rev-parse","--absolute-git-dir").decode().strip())
F=E/"producer-addendum02/cli-static-footprint01/STATIC-FOOTPRINT.json"
f=json.loads(F.read_bytes());assert sha(F.read_bytes())=="a9f4f4d56b8f3b4db97363c484e9ee3282ff751f4077bde10f0918227bc7d7c5"
rows=f["exactGitMetadataVector"].copy()
for x in f["extras"][:2]:
 mode,kind,rest=x["gitEntry"].split(" ",2);blob,path=rest.split("\t")
 rows.append({"path":path,"gitMode":mode,"gitBlob":blob,"bytes":x["bytes"],"sha256":x["sha256"]})
rows.sort(key=lambda x:x["path"])
assert [r["path"] for r in rows]==json.loads((D/"EXTRA-PATHS.json").read_bytes())
assert len(rows)==1553 and all(r["gitMode"]=="100644" for r in rows)
for r in rows:
 assert not (W/r["path"]).exists() and not (W/r["path"]).is_symlink(),r["path"]
for p in pre["protectedCommittedPaths"]:
 assert physical(W/p["path"])=={k:v for k,v in p.items() if k!="path"},p["path"]
free=shutil.disk_usage(W).free
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
assert free>=5*1024**3 and mem>=1024**3
startAlloc={str(p):allocated(p) for p in (W,G,E)}
assert sum(startAlloc.values())+pre["expansion4KiBEstimate"]+1536*1024<CAP,(startAlloc,pre)
old_index=sha((G/"index").read_bytes());old_sparse=(G/"info/sparse-checkout").read_bytes()
assert old_index==pre["indexBeforeSHA256"] and sha(old_sparse)==pre["sparseBeforeSHA256"]
stage_before=git("ls-files","--stage","-z")
all_included=sorted({p["path"] for p in pre["protectedCommittedPaths"]}|{r["path"] for r in rows})
assert len(all_included)==1584
patterns=("".join("/"+p+"\n" for p in all_included)).encode()
assert all(not any(c in p for c in ("\n","\r","\0","*","?","[","]","\\")) for p in all_included)
write("MATERIALIZATION-START.json",{"atUTC":now(),"head":HEAD,"protectedPaths":31,"extraPaths":1553,"includedPaths":1584,"oldIndexSHA256":old_index,"oldSparseSHA256":sha(old_sparse),"trackedIndexVectorSHA256":sha(stage_before),"allocationsBefore":startAlloc,"resourceNotice":"msg-cef14f9b189d42c6a3f61b39d6cbea89","sourceMutation":False,"producerExecuted":False})
# Owned sparse metadata only. No sparse checkout operation may prune the handed-off files.
sparse=G/"info/sparse-checkout";sparse.write_bytes(patterns)
git("update-index","-z","--no-skip-worktree","--stdin",input=b"\0".join(p.encode() for p in all_included)+b"\0")
assert git("ls-files","--stage","-z")==stage_before
new_index=sha((G/"index").read_bytes())
created=[];batch=None;signals=[];started=now();t=time.monotonic();error=None
def timeout(sig,frame):raise TimeoutError("Exact tracked-file materialization 45s bound")
signal.signal(signal.SIGALRM,timeout);signal.alarm(45)
try:
 with (D/"cat-file.stderr.log").open("xb") as err:
  batch=subprocess.Popen(g+["cat-file","--batch"],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=err,env=env,start_new_session=True)
  pid=batch.pid;pgid=os.getpgid(pid)
  for r in rows:
   batch.stdin.write((r["gitBlob"]+"\n").encode());batch.stdin.flush()
   header=batch.stdout.readline().decode().strip().split()
   assert header==[r["gitBlob"],"blob",str(r["bytes"])],(r["path"],header)
   data=batch.stdout.read(r["bytes"]);assert len(data)==r["bytes"]
   assert batch.stdout.read(1)==b"\n"
   assert hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()==r["gitBlob"],r["path"]
   if "sha256" in r:assert sha(data)==r["sha256"],r["path"]
   dest=W/r["path"]
   ancestor=W
   for part in pathlib.PurePosixPath(r["path"]).parts[:-1]:
    ancestor=ancestor/part
    try:s=os.lstat(ancestor);assert stat.S_ISDIR(s.st_mode),str(ancestor)
    except FileNotFoundError:ancestor.mkdir(mode=0o755)
   fd=os.open(dest,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o664)
   try:
    os.fchmod(fd,0o664);view=memoryview(data)
    while view:
     n=os.write(fd,view);assert n>0;view=view[n:]
   finally:os.close(fd)
   s=os.lstat(dest);assert stat.S_ISREG(s.st_mode) and s.st_nlink==1
   created.append({"path":r["path"],"gitBlob":r["gitBlob"],"bytes":len(data),"sha256":sha(data),"mode":stat.S_IMODE(s.st_mode)})
   if len(created)%128==0:assert sum(allocated(p) for p in (W,G,E))<CAP-1024**2
  batch.stdin.close();rc=batch.wait(timeout=5);assert rc==0,rc
except BaseException as ex:
 error={"type":type(ex).__name__,"message":str(ex)}
 if batch is not None and batch.poll() is None:
  signals.append("TERM");os.killpg(os.getpgid(batch.pid),signal.SIGTERM)
  try:batch.wait(timeout=5)
  except subprocess.TimeoutExpired:
   signals.append("KILL");os.killpg(os.getpgid(batch.pid),signal.SIGKILL);batch.wait(timeout=2)
finally:signal.alarm(0)
closure=[]
if batch is not None:
 for _ in range(2):
  obs={"atUTC":now()}
  for k,v in (("pid",pid),("pgid",pgid)):
   try:
    (os.kill if k=="pid" else os.killpg)(v,0);obs[k]="PRESENT"
   except ProcessLookupError:obs[k]="ESRCH"
  closure.append(obs);time.sleep(.2)
if error:
 write("MATERIALIZATION-FAILED.json",{"atUTC":now(),"error":error,"created":created,"pid":pid if batch else None,"pgid":pgid if batch else None,"knownClosure":closure,"signals":signals,"partialFilesPreserved":True,"producerExecuted":False})
 raise RuntimeError(str(error))
assert len(created)==1553
for p in pre["protectedCommittedPaths"]:
 assert physical(W/p["path"])=={k:v for k,v in p.items() if k!="path"},p["path"]
assert git("rev-parse","HEAD").decode().strip()==HEAD
assert git("ls-files","--stage","-z")==stage_before
assert sha((G/"index").read_bytes())==new_index
assert git("status","--porcelain=v1","-z")==b""
assert sha((G.parent.parent/"config").read_bytes())==pre["sharedConfigSHA256"]
for r in created:assert physical(W/r["path"])["sha256"]==r["sha256"]
allocations={str(p):allocated(p) for p in (W,G,E)}
assert sum(allocations.values())<CAP
manifest=write("MATERIALIZED-INPUTS.json",{"schema":"EXACT_COMMITTED_MEDIA_PLAN_INPUT_MATERIALIZATION_1","head":HEAD,"files":created,"count":1553,"logicalBytes":sum(r["bytes"] for r in created)})
receipt=write("MATERIALIZATION.json",{"schema":"MEDIA_NO_OUTPUT_PLAN_INPUT_MATERIALIZATION_1","startedUTC":started,"endedUTC":now(),"elapsedSeconds":time.monotonic()-t,"head":HEAD,"status":"EXACT_TRACKED_INPUTS_MATERIALIZED_NO_PRODUCER_EXECUTED","files":1553,"logicalBytes":sum(r["bytes"] for r in created),"inputManifest":manifest,"preservedCommittedFiles":31,"allProtectedPhysicalIdentitiesUnchanged":True,"oldIndexSHA256":old_index,"newIndexSHA256":new_index,"trackedIndexVectorSHA256":sha(stage_before),"oldSparseSHA256":sha(old_sparse),"newSparseSHA256":sha(patterns),"sparsePaths":1584,"sharedConfigUnchanged":True,"allocations":allocations,"pid":pid,"pgid":pgid,"returncode":rc,"signals":signals,"knownClosure":closure,"sourceBytesChanged":False,"producerExecuted":False,"nativeMethods":"18 NOT_RUN"})
finalAllocation={str(p):allocated(p) for p in (W,G,E)}
assert sum(finalAllocation.values())<CAP
print(json.dumps({"receipt":receipt,"inputManifest":manifest,"actualAllocatedBytes":sum(finalAllocation.values()),"allocations":finalAllocation,"remainingWholeBudget":CAP-sum(finalAllocation.values()),"head":HEAD,"clean":True,"newIndexSHA256":new_index,"newSparseSHA256":sha(patterns),"knownClosure":closure,"producerExecuted":False}))
