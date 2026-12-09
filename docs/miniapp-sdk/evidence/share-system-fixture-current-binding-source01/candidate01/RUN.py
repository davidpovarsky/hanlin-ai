import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil,sys,stat,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-share-system-fixture-binding-3be487f3")
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/share-system-fixture-current-binding-source01")
assert len(sys.argv)==2 and sys.argv[1]=="candidate01"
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
os.environ["PYTHONPATH"]="Scripts/SDK/tests"
def git(*args):
 r=subprocess.run(["git","-C",str(W),"-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m","-c","core.preloadIndex=false","-c","index.threads=1",*args],capture_output=True,timeout=15);assert r.returncode==0,r.stderr.decode();return r.stdout
head=git("rev-parse","HEAD").decode().strip();assert head=="005c2e44bf64054362c5fbcfa89a1d24dfaa101d"
owned=['Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/prepare_actions_lab.py', 'Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/HanlinMiniAppsQA/HanlinSystemShareViewController.swift', 'Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/HanlinMiniAppsQA/Info.plist', 'Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/HanlinShareSystemTests/HanlinShareSystemTests.swift', 'Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/README.md', 'Scripts/SDK/tests/test_miniapp_share_adapter.py']
expectedStatus=b'A  Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/HanlinMiniAppsQA/HanlinSystemShareViewController.swift\x00A  Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/HanlinMiniAppsQA/Info.plist\x00A  Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/HanlinShareSystemTests/HanlinShareSystemTests.swift\x00M  Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/README.md\x00A  Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/prepare_actions_lab.py\x00M  Scripts/SDK/tests/test_miniapp_share_adapter.py\x00'
assert git("status","--porcelain=v1","-z")==expectedStatus
vectorBytes=(E/"portable-driver-source01/INPUTS.json").read_bytes()
assert sha(vectorBytes)=='38b914e54626ca00bcdad579587dc18c12fdfbb800a17f77b405ad71f968b4f5'
vector=json.loads(vectorBytes);inputs={};physical=[]
assert vector["base"]==head and vector["worktree"]==str(W)
for row in vector["files"]:
 p=W/row["path"];b=p.read_bytes();s=p.lstat();wanted=row["phase"][phase]
 assert len(b)==wanted["bytes"] and sha(b)==wanted["sha256"] and stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode)==row["physicalMode"] and s.st_nlink==row["physicalNlink"] and s.st_uid==row["physicalUID"]
 inputs[row["path"]]=sha(b);physical.append({"path":row["path"],"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"nlink":s.st_nlink})
assert len(inputs)==16
for row in vector["tools"]:
 p=pathlib.Path(row["requestedPath"]);s=p.resolve().lstat();b=p.read_bytes()
 assert str(p.resolve())==row["resolvedPath"] and len(b)==row["bytes"] and sha(b)==row["sha256"] and stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode)==row["mode"] and s.st_uid==row["uid"] and s.st_nlink==row["nlink"]
assert pathlib.Path(shutil.which("git")).resolve()==pathlib.Path("/usr/bin/git")
python=pathlib.Path("/usr/bin/python3")
assert sha(python.read_bytes())=="6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410"
gd=pathlib.Path(git("rev-parse","--absolute-git-dir").decode().strip());indexBefore=sha((gd/"index").read_bytes())
protectedBefore={}
for row in vector["protected"]:
 p=pathlib.Path(row["path"]);b=p.read_bytes();s=p.lstat()
 assert len(b)==row["bytes"] and sha(b)==row["sha256"] and stat.S_IMODE(s.st_mode)==row["mode"] and s.st_uid==row["uid"] and s.st_nlink==row["nlink"]
 protectedBefore[str(p)]=sha(b)
temporaryRoot=D/"tmp";temporaryRoot.mkdir(exist_ok=False)
os.environ["TMPDIR"]=str(temporaryRoot)
def allocation():
 return sum(p.lstat().st_blocks*512 for base in [E,W,gd] for p in [base,*base.rglob("*")])
allocatedBefore=allocation();assert allocatedBefore<64*1024*1024
mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(W).free
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
selectedMethods=9
commands=[("miniapp-share-adapter",['/usr/bin/python3', '-B', '-m', 'unittest', 'discover', '-s', 'Scripts/SDK/tests', '-p', 'test_miniapp_share_adapter.py', '-v'])]
pre={"atUTC":now(),"head":head,"phase":phase,"productHashes":{p:inputs[p] for p in owned},"inputHashes":inputs,"physicalInputs":physical,"inputVectorSHA256":sha(vectorBytes),"indexSHA256":indexBefore,"protectedBefore":protectedBefore,"freeBytes":free,"memAvailableBytes":mem,"minimumFreeBytes":5*1024**3,"minimumMemAvailableBytes":1024**3,"resourceCommit":vector["resourceCommit"],"commands":commands,"selectedMethods":selectedMethods,"PYTHONPATH":os.environ["PYTHONPATH"],"TMPDIR":str(temporaryRoot),"python":{"path":str(python),"realPath":str(python.resolve()),"sha256":sha(python.read_bytes()),"driverVersion":sys.version},"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"outerSeconds":180,"incrementalDiskCapBytes":64*1024*1024,"addressSpaceCapBytes":256*1024*1024,"perFileOutputCapBytes":8*1024*1024,"allocatedBeforeBytes":allocatedBefore,"noInstall":True,"noNative":True,"original5TestMethodBodiesPreserved":True,"frozenTestSHA256":vector["testSHA256"],"originalProcessControlSHA256":"e8fa95d34ec6ac56ff2a95ae735cadd04d0e02f667b62f5e5b5838ee29a31603"}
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
assert {p:sha(pathlib.Path(p).read_bytes()) for p in protectedBefore}==protectedBefore
assert not list(temporaryRoot.iterdir())
afterAllocated=allocation();assert afterAllocated<64*1024*1024
summary={"atUTC":now(),"head":head,"phase":phase,"originalCommands":1,"selectedMethods":selectedMethods,"records":records,"success":True,"all16InputsUnchangedDuringCommand":True,"indexAndProtectedMetadataUnchanged":True,"original5MethodBodiesPreserved":True,"temporaryRootEmpty":True,"allocatedAfterBytes":afterAllocated,"maxChildRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,"driverPeakRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"nativeAcceptance":"NOT_INFERRED"}
h=write("SUMMARY.json",summary)
print(json.dumps({"summarySHA256":h,"phase":phase,"success":True}),flush=True)
