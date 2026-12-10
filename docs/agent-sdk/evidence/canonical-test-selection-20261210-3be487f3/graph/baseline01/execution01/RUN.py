import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil,sys,stat,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
E=pathlib.Path("/dev/shm/hanlin-sdk-canonical-test-selection-3be487f3")
assert len(sys.argv)==2 and sys.argv[1] in ("baseline01","candidate01")
phase=sys.argv[1];W=E/phase/"source";D=E/phase/"execution01"
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(n,d):
 b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();p=D/n;assert not p.exists();p.write_bytes(b);return sha(b)
os.environ["GIT_OPTIONAL_LOCKS"]="0"
os.environ["GIT_CONFIG_NOSYSTEM"]="1"
os.environ["GIT_CONFIG_GLOBAL"]="/dev/null"
os.environ["GIT_NO_REPLACE_OBJECTS"]="1"
os.environ["PYTHONPATH"]=str(W/"Scripts/SDK/tests")
os.environ["PYTHONDONTWRITEBYTECODE"]="1"
assert E.resolve(strict=True)==E and W.resolve(strict=True)==W
assert any(row.split()[1:3]==["/dev/shm","tmpfs"] for row in pathlib.Path("/proc/mounts").read_text().splitlines())
assert stat.S_ISDIR(E.lstat().st_mode) and E.lstat().st_uid==os.getuid() and stat.S_IMODE(E.lstat().st_mode)==0o700
vectorPath=E/"INPUTS.json";vs=vectorPath.lstat()
assert vectorPath.resolve(strict=True)==vectorPath and stat.S_ISREG(vs.st_mode) and vs.st_nlink==1 and vs.st_uid==os.getuid()
vectorBytes=vectorPath.read_bytes()
assert sha(vectorBytes)=="d07ca02e45ca853f91f9eae215b18717529188259c71eca05ff49da62c5b9cfc"
vector=json.loads(vectorBytes)
assert vector["namespace"]==str(E) and vector["candidateCommit"]=="f271a27f702837f5e2f0f3ea831f8c7431495fd2"
assert vector["baseCommit"]=="fd3a1b5c74f81c6425b6f4eeae989dcfef67c887" and len(vector["files"])==5
authorityPath=E/phase/"ROOT-AUTHORIZATION.json"
as_=authorityPath.lstat();assert authorityPath.resolve(strict=True)==authorityPath and stat.S_ISREG(as_.st_mode) and as_.st_nlink==1 and as_.st_uid==os.getuid()
authorityBytes=authorityPath.read_bytes();authority=json.loads(authorityBytes)
assert authority["kind"]=="ROOT_CANONICAL_GRAPH_TEST_AUTHORITY" and authority["approved"] is True
assert authority["phase"]==phase and authority["namespace"]==str(E)
assert authority["driverSHA256"]==sha(pathlib.Path(__file__).read_bytes())
assert authority["inputVectorSHA256"]==sha(vectorBytes)
assert isinstance(authority["resourceNotice"],str) and authority["resourceNotice"].startswith("msg-")
assert authority["resourceComparison"]==vector["admission"]
if phase=="candidate01":
 prior=authority["priorBaseline"];assert prior["classification"]=="EXPECTED_FEATURE_ABSENCE"
 for name,key in [("execution01/graph-tests.json","resultSHA256"),("PROVIDER-TERMINAL.json","providerTerminalSHA256"),("ROOT-CLOSURE.json","rootClosureSHA256")]:
  p=E/"baseline01"/name;assert stat.S_ISREG(p.lstat().st_mode) and p.lstat().st_nlink==1 and sha(p.read_bytes())==prior[key]
inputs={};physical=[]
for row in vector["files"]:
 p=W/row["path"];assert p.resolve(strict=True)==p
 b=p.read_bytes();s=p.lstat();wanted=row[phase]
 assert len(b)==wanted["bytes"] and sha(b)==wanted["sha256"]
 assert stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode)==row["physicalMode"] and s.st_nlink==1 and s.st_uid==os.getuid()
 inputs[row["path"]]=sha(b)
 physical.append({"path":row["path"],"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"nlink":s.st_nlink,"device":s.st_dev,"inode":s.st_ino,"mtimeNs":s.st_mtime_ns})
assert not any(p.is_symlink() for p in W.rglob("*"))
assert {p.relative_to(W).as_posix() for p in W.rglob("*") if not p.is_dir()}==set(inputs)
python=pathlib.Path("/usr/bin/python3");tool=vector["tool"];ps=python.resolve(strict=True).lstat()
assert str(python.resolve())==tool["resolvedPath"] and sha(python.read_bytes())==tool["sha256"]
assert ps.st_size==tool["bytes"] and stat.S_IMODE(ps.st_mode)==tool["mode"] and ps.st_uid==tool["uid"] and ps.st_nlink==tool["nlink"]
toolBefore={"realPath":str(python.resolve()),"bytes":ps.st_size,"sha256":sha(python.read_bytes()),"mode":stat.S_IMODE(ps.st_mode),"uid":ps.st_uid,"gid":ps.st_gid,"nlink":ps.st_nlink,"device":ps.st_dev,"inode":ps.st_ino,"mtimeNs":ps.st_mtime_ns}
def allocation():
 return sum(p.lstat().st_blocks*512 for base in [E] for p in [base,*base.rglob("*")])
allocatedBefore=allocation();assert allocatedBefore<64*1024*1024
mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(W).free
assert free>=3408*1024**2 and mem>=6528*1024**2,(free,mem)
assert not D.exists();D.mkdir(exist_ok=False)
(D/"RUN.py").write_bytes(pathlib.Path(__file__).read_bytes())
temporaryRoot=D/"tmp";temporaryRoot.mkdir(exist_ok=False)
os.environ["TMPDIR"]=str(temporaryRoot)
head=vector["candidateCommit"];selectedMethods=15
commands=[("graph-tests",["/usr/bin/python3","-B","-m","unittest","-v","test_dynamic_package_boundaries"])]
pre={"atUTC":now(),"head":head,"phase":phase,"baselineGeneratorCommit":vector["baseCommit"] if phase=="baseline01" else None,"inputHashes":inputs,"physicalInputs":physical,"inputVectorSHA256":sha(vectorBytes),"rootAuthoritySHA256":sha(authorityBytes),"resourceCommit":authority["resourceNotice"],"freeBytes":free,"memAvailableBytes":mem,"minimumFreeBytes":3408*1024**2,"minimumMemAvailableBytes":6528*1024**2,"storagePolicy":"REVIEWED_TMPFS_SPECIFIC_INCREMENTAL_ADMISSION","originalMntSourceWriteFloorUnchangedBytes":5*1024**3,"commands":commands,"selectedMethods":selectedMethods,"PYTHONPATH":os.environ["PYTHONPATH"],"TMPDIR":str(temporaryRoot),"python":toolBefore,"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"outerSeconds":180,"retainedScopeCapBytes":64*1024*1024,"addressSpacePerProcessCapBytes":256*1024*1024,"perFileOutputCapBytes":8*1024*1024,"allocatedBeforeBytes":allocatedBefore,"noInstall":True,"noNative":True,"expectedNoGitOrSwiftSubprocess":True,"originalProcessControlSHA256":"e8fa95d34ec6ac56ff2a95ae735cadd04d0e02f667b62f5e5b5838ee29a31603"}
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
assert {p:sha((W/p).read_bytes()) for p in inputs}==inputs
for row in physical:
 p=W/row["path"];s=p.lstat()
 assert {"path":row["path"],"bytes":s.st_size,"sha256":sha(p.read_bytes()),"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"nlink":s.st_nlink,"device":s.st_dev,"inode":s.st_ino,"mtimeNs":s.st_mtime_ns}==row
assert not any(p.is_symlink() for p in W.rglob("*"))
assert {p.relative_to(W).as_posix() for p in W.rglob("*") if not p.is_dir()}==set(inputs)
ps=python.resolve(strict=True).lstat()
assert {"realPath":str(python.resolve()),"bytes":ps.st_size,"sha256":sha(python.read_bytes()),"mode":stat.S_IMODE(ps.st_mode),"uid":ps.st_uid,"gid":ps.st_gid,"nlink":ps.st_nlink,"device":ps.st_dev,"inode":ps.st_ino,"mtimeNs":ps.st_mtime_ns}==toolBefore
assert sha((E/"INPUTS.json").read_bytes())==sha(vectorBytes) and sha(authorityPath.read_bytes())==sha(authorityBytes)
assert not list(temporaryRoot.iterdir())
afterAllocated=allocation();assert afterAllocated<64*1024*1024
summary={"atUTC":now(),"head":head,"phase":phase,"originalCommands":1,"selectedMethods":selectedMethods,"records":records,"success":True,"all5InputsUnchangedDuringCommand":True,"physicalInputsAndToolExact":True,"original13MethodBodiesPreserved":True,"temporaryRootEmpty":True,"allocatedAfterBytes":afterAllocated,"maxChildRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,"driverPeakRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"baselineFailureRequiresIndependentRootClassification":True,"nativeAcceptance":"NOT_INFERRED"}
h=write("SUMMARY.json",summary)
print(json.dumps({"summarySHA256":h,"phase":phase,"success":True}),flush=True)
