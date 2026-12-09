import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil,sys,stat,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/project-graph-remaining22-source01")
W=E/"source";D=E/"actual01";D.mkdir(exist_ok=False)
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(n,d):
 b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();p=D/n
 with p.open("xb") as f:f.write(b)
 return sha(b)
(D/"RUN.py").write_bytes(pathlib.Path(__file__).read_bytes())
vectorBytes=(E/"SOURCE-MANIFEST.json").read_bytes()
assert sha(vectorBytes)=="9e0de489cb9de1b556dcb51f6ca0eb1e4d0df7657a324bd85c18d24b5e4cab02"
vector=json.loads(vectorBytes);assert vector["sourceCommit"]=="0ea778e8f98f528e87e0bb901826d1c5b2a3a496" and len(vector["selectors"])==22
os.environ["GIT_OPTIONAL_LOCKS"]="0"
os.environ["PYTHONPATH"]="Scripts/CI/IntegrationValidation"
os.environ["TMPDIR"]=str(E/"temporary")
def inputs():
 result={}
 assert {p.relative_to(W).as_posix() for p in W.rglob("*") if p.is_file()}=={r["path"] for r in vector["files"]}
 for row in vector["files"]:
  p=W/row["path"];s=p.lstat();b=p.read_bytes()
  assert stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode)==row["physicalMode"] and len(b)==row["bytes"] and sha(b)==row["sha256"]
  result[row["path"]]={"sha256":sha(b),"bytes":len(b),"mode":stat.S_IMODE(s.st_mode),"inode":s.st_ino,"mtime_ns":s.st_mtime_ns}
 return result
before=inputs();assert len(before)==797
python=pathlib.Path("/usr/bin/python3")
assert sha(python.read_bytes())=="6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410"
mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(W).free
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
def allocation():
 return sum(p.lstat().st_blocks*512 for p in [E,*E.rglob("*")])
assert allocation()<64*1024**2
commands=[("project-graph-remaining22",["/usr/bin/python3","-B","-m","unittest","-v",*vector["selectors"]])]
write("PRE.json",{"atUTC":now(),"sourceCommit":vector["sourceCommit"],"manifestSHA256":sha(vectorBytes),"snapshotRoot":str(W),"inputCount":len(before),"inputs":before,"commands":commands,"freeBytes":free,"memAvailableBytes":mem,"originalLoopSHA256":"e8fa95d34ec6ac56ff2a95ae735cadd04d0e02f667b62f5e5b5838ee29a31603","priorTwoExcluded":vector["priorTwoExcluded"],"resourceCommit":json.loads((E/"RESOURCE-COMMIT.json").read_bytes()),"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"outerSeconds":180,"addressSpaceCapBytes":256*1024**2,"diskCapBytes":64*1024**2,"perFileOutputCapBytes":8*1024**2,"noInstall":True,"nativeAcceptance":"NOT_RUN","sourceSnapshotLimit":"Exact Git input closure; unchanged test code. This is not full CI or Apple execution."})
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

assert inputs()==before
assert allocation()<64*1024**2
summary={"atUTC":now(),"sourceCommit":vector["sourceCommit"],"success":True,"selectedMethods":22,"originalCommands":1,"priorTwoReplayed":False,"records":records,"all797InputsUnchangedDuringCommand":True,"snapshotManifestSHA256":sha(vectorBytes),"allocatedAfterBytes":allocation(),"maxChildRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,"driverPeakRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"nativeAcceptance":"NOT_RUN"}
h=write("SUMMARY.json",summary)
print(json.dumps({"summarySHA256":h,**summary}),flush=True)
