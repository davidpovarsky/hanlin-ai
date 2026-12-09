import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil,sys,stat,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-miniapps-provider-products-3be487f3")
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/miniapps-provider-product-projection-source01")
assert len(sys.argv)==2 and sys.argv[1] in ("baseline01","candidate01")
phase=sys.argv[1];D=E/phase;D.mkdir(exist_ok=False)
(D/"RUN.py").write_bytes(pathlib.Path(__file__).read_bytes())
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(n,d):
 b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();p=D/n;assert not p.exists();p.write_bytes(b);return sha(b)
os.environ["GIT_OPTIONAL_LOCKS"]="0"
os.environ["GIT_CONFIG_NOSYSTEM"]="1"
os.environ["GIT_CONFIG_GLOBAL"]="/dev/null"
os.environ["GIT_NO_REPLACE_OBJECTS"]="1"
os.environ["PYTHONPATH"]="Scripts/CI/IntegrationValidation"
def git(*args):
 r=subprocess.run(["git","-C",str(W),"-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m","-c","core.preloadIndex=false","-c","index.threads=1",*args],capture_output=True,timeout=15);assert r.returncode==0,r.stderr.decode();return r.stdout
head=git("rev-parse","HEAD").decode().strip();assert head=="7c2454c971953e31fa08090cbcec19e534f13123"
owned="Scripts/CI/IntegrationValidation/miniapps_provider_sources.json"
expectedManifest={"baseline01":"fd4e1ce0cc84c6d575c9e44c803f0ed531a27180e9202577128698c647fdb3d4","candidate01":"eaeacb1d3c3f100da1c212a21a7e3214c81037f47f545d0d02f5465299baff57"}[phase]
expectedStatus=b"" if phase=="baseline01" else b" M "+owned.encode()+b"\0"
assert git("status","--porcelain=v1","-z")==expectedStatus
vectorBytes=(E/"TEST-INPUT-VECTOR-ACTUAL.json").read_bytes()
assert sha(vectorBytes)=="24fbfd5838b8567100f07a6b9e515a390fe20971ca4f08e77a0f23b26d6616c8"
vector=json.loads(vectorBytes);inputs={};physical=[]
for row in vector["files"]:
 p=W/row["path"];b=p.read_bytes();s=p.lstat()
 wanted=expectedManifest if row["path"]==owned else row["sha256"]
 assert sha(b)==wanted and stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode)==row["physicalMode"] and s.st_nlink==row["physicalNlink"] and s.st_uid==row["physicalUID"]
 inputs[row["path"]]=sha(b);physical.append({"path":row["path"],"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"nlink":s.st_nlink})
assert len(inputs)==15
python=pathlib.Path("/usr/bin/python3")
assert sha(python.read_bytes())=="6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410"
gd=pathlib.Path(git("rev-parse","--absolute-git-dir").decode().strip());indexBefore=sha((gd/"index").read_bytes())
def allocation():
 return sum(p.lstat().st_blocks*512 for base in [E,W,gd] for p in [base,*base.rglob("*")])
allocatedBefore=allocation();assert allocatedBefore<256*1024*1024
mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(W).free
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
commands=[("project-graph-selectors",["/usr/bin/python3","-B","-m","unittest","-v","test_project_graph.ProjectGraphTests.test_registered_graph","test_project_graph.ProjectGraphTests.test_reject_declared_but_unlinked_product"])]
pre={"atUTC":now(),"head":head,"phase":phase,"manifestSHA256":expectedManifest,"inputHashes":inputs,"physicalInputs":physical,"inputVectorSHA256":sha(vectorBytes),"indexSHA256":indexBefore,"freeBytes":free,"memAvailableBytes":mem,"minimumFreeBytes":5*1024**3,"minimumMemAvailableBytes":1024**3,"resourceCommit":"msg-3ea19f78ee534e66a91ccdb5c3d2e097","commands":commands,"PYTHONPATH":os.environ["PYTHONPATH"],"python":{"path":str(python),"realPath":str(python.resolve()),"sha256":sha(python.read_bytes()),"driverVersion":sys.version},"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"outerSeconds":180,"incrementalDiskCapBytes":256*1024*1024,"addressSpaceCapBytes":256*1024*1024,"perFileOutputCapBytes":8*1024*1024,"allocatedBeforeBytes":allocatedBefore,"noInstall":True,"noNative":True,"originalTestSourceUnchanged":True}
write("PRE.json",pre)
records=[]
for name,argv in commands:
 started=now();t=time.monotonic();signals=[];timed=False
 with (D/(name+".stdout")).open("xb") as out,(D/(name+".stderr")).open("xb") as err:
  child=subprocess.Popen(argv,cwd=W,stdout=out,stderr=err,start_new_session=True,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"})
  pgid=os.getpgid(child.pid)
  try:rc=child.wait(timeout=60)
  except subprocess.TimeoutExpired:
   timed=True;signals.append("TERM");os.killpg(pgid,signal.SIGTERM)
   try:rc=child.wait(timeout=5)
   except subprocess.TimeoutExpired:
    signals.append("KILL");os.killpg(pgid,signal.SIGKILL);rc=child.wait(timeout=2)
 closure={}
 for kind,ident in [("pid",child.pid),("pgid",pgid)]:
  try:
   if kind=="pid":os.kill(ident,0)
   else:os.killpg(ident,0)
   closure[kind]="PRESENT"
  except ProcessLookupError:closure[kind]="ESRCH"
 stdout=(D/(name+".stdout")).read_bytes();stderr=(D/(name+".stderr")).read_bytes()
 rec={"argv":argv,"cwd":str(W),"startedUTC":started,"endedUTC":now(),"elapsedSeconds":time.monotonic()-t,"pid":child.pid,"pgid":pgid,"knownClosure":closure,"returncode":rc,"timedOut":timed,"signals":signals,"stdoutSHA256":sha(stdout),"stderrSHA256":sha(stderr),"stdout":stdout.decode(),"stderr":stderr.decode()}
 h=write(name+".json",rec);records.append({"name":name,"resultSHA256":h,"returncode":rc,"knownClosure":closure})
 print(json.dumps({"name":name,"returncode":rc,"elapsedSeconds":rec["elapsedSeconds"],"resultSHA256":h,"stdout":rec["stdout"]}),flush=True)
 if rc or timed or closure!={"pid":"ESRCH","pgid":"ESRCH"}:
  write("FAILED.json",{"atUTC":now(),"records":records,"nativeAcceptance":False});raise SystemExit(1)
assert git("rev-parse","HEAD").decode().strip()==head
assert {p:sha((W/p).read_bytes()) for p in inputs}==inputs
assert git("status","--porcelain=v1","-z")==expectedStatus
assert sha((gd/"index").read_bytes())==indexBefore
afterAllocated=allocation();assert afterAllocated<256*1024*1024
summary={"atUTC":now(),"head":head,"phase":phase,"originalCommands":1,"selectedMethods":2,"records":records,"success":True,"all15InputsUnchangedDuringCommand":True,"indexUnchanged":True,"allocatedAfterBytes":afterAllocated,"maxChildRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,"driverPeakRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"nativeAcceptance":"NOT_INFERRED"}
h=write("SUMMARY.json",summary)
print(json.dumps({"summarySHA256":h,"phase":phase,"success":True}),flush=True)
