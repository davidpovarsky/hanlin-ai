import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil,resource,stat,ast,sys
resource.setrlimit(resource.RLIMIT_AS,(256*1024**2,)*2)
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-media-workspace-pending-retirement-3be487f3")
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-media-taskworkspace-pending-source01")
D=E/"no-output-plan01";X=D/"execution01";HEAD="0b4a2242c7297273e3d81a4caf3677af0caa48a7";CAP=64*1024**2
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
env.update({"GIT_OPTIONAL_LOCKS":"0","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null","GIT_NO_REPLACE_OBJECTS":"1","PYTHONDONTWRITEBYTECODE":"1"})
g=["git","-C",str(W),"-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m","-c","core.preloadIndex=false"]
def write(n,d):
 p=X/n;assert not p.exists();b=(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode();p.write_bytes(b);os.chmod(p,0o644);return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def git(*args):
 r=subprocess.run(g+list(args),capture_output=True,env=env,timeout=15);assert r.returncode==0,r.stderr.decode();return r.stdout
def allocated(root):
 total=0
 for d,ds,fs in os.walk(root,followlinks=False):
  s=os.lstat(d);assert stat.S_ISDIR(s.st_mode);total+=s.st_blocks*512
  for f in fs:
   p=pathlib.Path(d)/f;s=os.lstat(p);assert stat.S_ISREG(s.st_mode),str(p);total+=s.st_blocks*512
 return total
def physical(p):
 b=p.read_bytes();s=os.lstat(p);assert stat.S_ISREG(s.st_mode) and s.st_nlink==1
 return {"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode),"inode":s.st_ino,"device":s.st_dev,"mtime_ns":s.st_mtime_ns}
assert not X.exists(),"One-shot output namespace already exists"
assert git("rev-parse","HEAD").decode().strip()==HEAD
assert git("status","--porcelain=v1","-z")==b""
G=pathlib.Path(git("rev-parse","--absolute-git-dir").decode().strip())
pre=json.loads((D/"PREFLIGHT.json").read_bytes())
mat=json.loads((D/"MATERIALIZATION.json").read_bytes())
assert sha((D/"MATERIALIZATION.json").read_bytes())=="72cd4fa07350cbc44930fe6742ec1bbfa893ebdb755ac430275488635b9be09a"
manifest=(D/"MATERIALIZED-INPUTS.json").read_bytes()
assert sha(manifest)=="7f74e1b4d6403c7cf59b6bb31460326e15334499872117b25e31c0154b1a9808"
inputs=json.loads(manifest)["files"];assert len(inputs)==1553
protected=pre["protectedCommittedPaths"];assert len(protected)==31
for r in inputs:
 p=W/r["path"];s=os.lstat(p);b=p.read_bytes()
 assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==r["mode"]
 assert len(b)==r["bytes"] and sha(b)==r["sha256"],r["path"]
 assert hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()==r["gitBlob"],r["path"]
for r in protected:
 assert physical(W/r["path"])=={k:v for k,v in r.items() if k!="path"},r["path"]
index=sha((G/"index").read_bytes());sparse=sha((G/"info/sparse-checkout").read_bytes());config=sha((G.parent.parent/"config").read_bytes())
assert index==mat["newIndexSHA256"] and sparse==mat["newSparseSHA256"] and config==pre["sharedConfigSHA256"]
index_vector=sha(git("ls-files","--stage","-z"));assert index_vector==mat["trackedIndexVectorSHA256"]
producer=W/"docs/a2ui/prepare_media_replay_ui.py"
assert sha(producer.read_bytes())=="06f10b57992d58d196cf89386dcab6b871e29bb61abfc16ceb6d0a4dc95c7a40"
tree=ast.parse(producer.read_bytes())
consts={n.targets[0].id:ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) and n.targets[0].id in ("MEDIA_CASES","WORKSPACE_CASES")}
assert len(consts["MEDIA_CASES"])==12 and len(consts["WORKSPACE_CASES"])==6
expectedFiles={r["path"]:r["sha256"] for r in inputs if r["path"]!="docs/a2ui/prepare_exact_pin_proof.py"}
expectedFiles.update({r["path"]:r["sha256"] for r in protected if r["path"] in ("docs/a2ui/MediaReplayUI/App.swift","docs/a2ui/MediaReplayUI/MediaReplayUITests.swift")})
assert len(expectedFiles)==1554
free=shutil.disk_usage(W).free
mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
allocations={str(p):allocated(p) for p in (W,G,E)};whole=sum(allocations.values())
# The original 8MiB output ceiling also remains subject to the stricter whole-owned 64MiB cap.
# Reserve 1MiB for terminal/custody/evidence, then bound each of the two raw files equally.
perFile=((min(8*1024**2,CAP-whole-1024**2)//2)//4096)*4096
assert perFile>=pre["outputSizeUpperEstimate"] and whole+2*perFile+1024**2<=CAP,(whole,perFile)
assert not any(p.name=="__pycache__" for p in W.rglob("__pycache__"))
X.mkdir()
argv=["/usr/bin/python3","-B","docs/a2ui/prepare_media_replay_ui.py"]
before=write("BEFORE.json",{"schema":"MEDIA_ORIGINAL_NO_OUTPUT_CLI_BEFORE_1","atUTC":now(),"head":HEAD,"argv":argv,"cwd":str(W),"producerSHA256":sha(producer.read_bytes()),"driverSHA256":sha(pathlib.Path(__file__).read_bytes()),"materializedInputManifestSHA256":sha(manifest),"materializedFiles":1553,"protectedCommittedFiles":31,"indexSHA256":index,"sparseSHA256":sparse,"trackedIndexVectorSHA256":index_vector,"sharedConfigSHA256":config,"freeBytes":free,"memAvailableBytes":mem,"allocations":allocations,"wholeAllocatedBytes":whole,"wholeCapBytes":CAP,"addressSpaceBytes":256*1024**2,"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"outerSeconds":180,"rawOutputCeilingBytes":8*1024**2,"perRawFileWholeBudgetLimit":perFile,"combinedRawFileWholeBudgetLimit":2*perFile,"outputShapeUpperEstimate":pre["outputSizeUpperEstimate"],"postEvidenceReserveBytes":1024**2,"pythonExecutable":os.path.realpath("/usr/bin/python3"),"pythonSHA256":sha(pathlib.Path("/usr/bin/python3").read_bytes()),"resourceNotice":"msg-cef14f9b189d42c6a3f61b39d6cbea89","noOutputArgument":True,"nativeAcceptance":False})
resource.setrlimit(resource.RLIMIT_FSIZE,(perFile,perFile))
commands=[("original-no-output-plan",argv)]
records=[]
for name,argv in commands:
 started=now();t=time.monotonic();signals=[];timed=False
 with (X/"stdout.json").open("xb") as out,(X/"stderr.log").open("xb") as err:
  child=subprocess.Popen(argv,cwd=W,stdout=out,stderr=err,start_new_session=True,env=env)
  pgid=os.getpgid(child.pid)
  write("CHILD.json",{"startedUTC":started,"pid":child.pid,"pgid":pgid,"argv":argv,"head":HEAD})
  try:rc=child.wait(timeout=60)
  except subprocess.TimeoutExpired:
   timed=True;signals.append("TERM");os.killpg(pgid,signal.SIGTERM)
   try:rc=child.wait(timeout=5)
   except subprocess.TimeoutExpired:
    signals.append("KILL");os.killpg(pgid,signal.SIGKILL);rc=child.wait(timeout=2)
 closure=[]
 for _ in range(2):
  sample={"atUTC":now()}
  for kind,ident in [("pid",child.pid),("pgid",pgid)]:
   try:
    if kind=="pid":os.kill(ident,0)
    else:os.killpg(ident,0)
    sample[kind]="PRESENT"
   except ProcessLookupError:sample[kind]="ESRCH"
  closure.append(sample);time.sleep(.2)
 stdout=(X/"stdout.json").read_bytes();stderr=(X/"stderr.log").read_bytes()
 raw={"stdout":{"path":str(X/"stdout.json"),"bytes":len(stdout),"sha256":sha(stdout)},"stderr":{"path":str(X/"stderr.log"),"bytes":len(stderr),"sha256":sha(stderr)}}
 rec={"schema":"MEDIA_ORIGINAL_NO_OUTPUT_CLI_RESULT_1","argv":argv,"cwd":str(W),"head":HEAD,"startedUTC":started,"endedUTC":now(),"elapsedSeconds":time.monotonic()-t,"pid":child.pid,"pgid":pgid,"knownClosure":closure,"returncode":rc,"timedOut":timed,"signals":signals,"raw":raw,"all18NativeMethods":"NOT_RUN","originalProducerInvocations":1,"nativeAcceptance":False}
 errors=[]
 try:
  assert rc==0 and not timed and not signals,(rc,timed,signals)
  assert all(s["pid"]=="ESRCH" and s["pgid"]=="ESRCH" for s in closure),closure
  assert len(stdout)+len(stderr)<=8*1024**2
  output=json.loads(stdout)
  assert output["media_cases"]==list(consts["MEDIA_CASES"])
  assert output["workspace_cases"]==list(consts["WORKSPACE_CASES"])
  assert output["cases"]==list(consts["MEDIA_CASES"]+consts["WORKSPACE_CASES"])
  assert len(output["files"])==1554 and {r["path"]:r["sha256"] for r in output["files"]}==expectedFiles
  assert output["source_bytes"]==48705123
  assert output["taskviz_revision"]=="c26ea9b07345e0950d2849830bb6e8883016d626"
  assert output["revision"]=="3ed9601862ecc78027e20ac80ad8b1b98a5d9079"
  rec["portablePlan"]={k:output[k] for k in ("scope","upstream","revision","taskviz_revision","package_roots","source_bytes","media_cases","workspace_cases","cases","project_spec_sha256")}
  rec["portablePlan"]["sourceFiles"]=len(output["files"])
 except BaseException as ex:errors.append({"boundary":"actualPortablePlan","type":type(ex).__name__,"message":str(ex)})
 try:
  assert git("rev-parse","HEAD").decode().strip()==HEAD
  assert sha((G/"index").read_bytes())==index
  assert sha((G/"info/sparse-checkout").read_bytes())==sparse
  assert sha(git("ls-files","--stage","-z"))==index_vector
  assert sha((G.parent.parent/"config").read_bytes())==config
  assert git("status","--porcelain=v1","-z")==b""
  for r in inputs:
   s=os.lstat(W/r["path"]);b=(W/r["path"]).read_bytes()
   assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==r["mode"]
   assert len(b)==r["bytes"] and sha(b)==r["sha256"],r["path"]
  for r in protected:assert physical(W/r["path"])=={k:v for k,v in r.items() if k!="path"},r["path"]
  assert not any(p.name=="__pycache__" for p in W.rglob("__pycache__"))
  after_alloc={str(p):allocated(p) for p in (W,G,E)}
  assert sum(after_alloc.values())<CAP,after_alloc
  rec["custody"]={"all1553MaterializedBytesModesUnchanged":True,"all31CommittedPhysicalIdentitiesUnchanged":True,"headIndexSparseTrackedVectorSharedConfigUnchanged":True,"clean":True,"allocations":after_alloc,"wholeAllocatedBytes":sum(after_alloc.values()),"bytecodeCreated":False}
 except BaseException as ex:errors.append({"boundary":"postRunCustody","type":type(ex).__name__,"message":str(ex)})
 rec["errors"]=errors;rec["status"]="PASS_ORIGINAL_NO_OUTPUT_PLAN_ONLY" if not errors else "FAILED"
 result=write("RESULT.json",rec)
 print(json.dumps({"result":result,"status":rec["status"],"returncode":rc,"timedOut":timed,"signals":signals,"raw":raw,"pid":child.pid,"pgid":pgid,"knownClosure":closure,"custody":rec.get("custody"),"portablePlan":rec.get("portablePlan"),"errors":errors}),flush=True)
 if errors:raise SystemExit(1)
