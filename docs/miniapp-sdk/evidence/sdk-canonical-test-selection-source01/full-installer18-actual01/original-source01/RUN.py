import pathlib,json,hashlib,subprocess,os,time,datetime,signal,shutil,stat,resource,sys
E=pathlib.Path("/dev/shm/hanlin-sdk-canonical-test-selection-installer-3be487f3")
assert len(sys.argv)==2 and sys.argv[1] in ("baseline01","candidate01")
phase=sys.argv[1];D=E/phase
H=D.parent; S=D/"source"; G=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git")
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
 return h.hexdigest()
def save(p,v):
 b=(json.dumps(v,ensure_ascii=False,indent=2)+"\n").encode()
 with p.open("xb") as f:f.write(b)
 return {"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()}
def snap(p):
 s=p.lstat()
 return {"path":str(p),"bytes":s.st_size,"sha256":digest(p),"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"nlink":s.st_nlink,"device":s.st_dev,"inode":s.st_ino,"mtimeNs":s.st_mtime_ns}
def allocated(root):
 total=0;files=0
 if not root.exists():return {"exists":False,"bytes":0,"files":0}
 for dp,dn,fn in os.walk(root,followlinks=False):
  total+=pathlib.Path(dp).lstat().st_blocks*512
  for n in fn:
   p=pathlib.Path(dp)/n
   try:s=p.lstat()
   except FileNotFoundError:continue
   total+=s.st_blocks*512;files+=1
   if files>100000:raise RuntimeError("scoped allocation census exceeded100000")
 return {"exists":True,"bytes":total,"files":files}
def memavail():return int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
def group_sample(pgid):
 rows=[];page=os.sysconf("SC_PAGE_SIZE")
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdecimal():continue
  try:
   data=(p/"stat").read_text();fields=data[data.rfind(")")+2:].split()
   if int(fields[2])!=pgid:continue
   rows.append({"pid":int(p.name),"ppid":int(fields[1]),"pgid":int(fields[2]),"startTicks":int(fields[19]),"rssBytes":int(fields[21])*page})
  except (FileNotFoundError,ProcessLookupError,PermissionError):continue
 return rows
assert E.resolve(strict=True)==E and D.resolve(strict=True)==D and S.resolve(strict=True)==S
assert stat.S_ISDIR(E.lstat().st_mode) and E.lstat().st_uid==os.getuid() and stat.S_IMODE(E.lstat().st_mode)==0o700
assert any(row.split()[1:3]==["/dev/shm","tmpfs"] for row in pathlib.Path("/proc/mounts").read_text().splitlines())
vectorPath=E/"INPUTS.json";vectorBytes=vectorPath.read_bytes()
assert vectorPath.resolve(strict=True)==vectorPath and stat.S_ISREG(vectorPath.lstat().st_mode) and vectorPath.lstat().st_nlink==1
assert hashlib.sha256(vectorBytes).hexdigest()=="e2cca984f3c875fe2a217c25d7fb13bc4072b2700943b7ca4bae024c1c6b9063"
vector=json.loads(vectorBytes);assert vector["namespace"]==str(E) and len(vector["files"])==9
assert vector["candidateCommit"]=="f271a27f702837f5e2f0f3ea831f8c7431495fd2"
authorityPath=D/"ROOT-AUTHORIZATION.json";authorityBytes=authorityPath.read_bytes();authority=json.loads(authorityBytes)
assert authorityPath.resolve(strict=True)==authorityPath and stat.S_ISREG(authorityPath.lstat().st_mode) and authorityPath.lstat().st_nlink==1 and authorityPath.lstat().st_uid==os.getuid()
assert authority["kind"]=="ROOT_CANONICAL_INSTALLER_TEST_AUTHORITY" and authority["approved"] is True and authority["phase"]==phase
assert authority["namespace"]==str(E) and authority["driverSHA256"]==digest(pathlib.Path(__file__))
assert authority["inputVectorSHA256"]==hashlib.sha256(vectorBytes).hexdigest() and authority["controls"]==vector["controls"]
assert isinstance(authority["resourceNotice"],str) and authority["resourceNotice"].startswith("msg-")
assert authority["rootArchivePhaseComplete"] is True
assert isinstance(authority["rootArchiveClosureSHA256"],str) and len(authority["rootArchiveClosureSHA256"])==64 and all(c in "0123456789abcdef" for c in authority["rootArchiveClosureSHA256"])
if phase=="candidate01":
 prior=authority["priorBaseline"];assert prior["classification"]=="EXPECTED_FEATURE_ABSENCE"
 for name,key in [("RESULT.json","resultSHA256"),("PROVIDER-TERMINAL.json","providerTerminalSHA256"),("ROOT-CLOSURE.json","rootClosureSHA256")]:
  p=E/"baseline01"/name;assert p.resolve(strict=True)==p and stat.S_ISREG(p.lstat().st_mode) and p.lstat().st_nlink==1 and digest(p)==prior[key]
for name in ["PREFLIGHT.json","LAUNCH.json","stdout.log","stderr.log","RESULT.json","POSTRUN.json"]:
 assert not os.path.lexists(D/name)
assert os.environ.get("HOME")==vector["HOME"]=="/root"
for key in ["GIT_CONFIG_COUNT","GIT_CONFIG_PARAMETERS","GIT_TEMPLATE_DIR","GIT_CONFIG_SYSTEM"]:
 assert not os.environ.get(key)
monitoredFilesystems=[E,pathlib.Path("/root")]
assert E.stat().st_dev==26 and pathlib.Path("/root").stat().st_dev==2049
assert min(shutil.disk_usage(p).free for p in monitoredFilesystems)>=3408*1024**2 and memavail()>=6656*1024**2
stagedBytes=(D/"STAGED-INPUTS.json").read_bytes();assert hashlib.sha256(stagedBytes).hexdigest()==authority["stagedInputsSHA256"]
staged=json.loads(stagedBytes);assert len(staged["rows"])==9
assert staged["phase"]==phase and staged["inputVectorSHA256"]==hashlib.sha256(vectorBytes).hexdigest()
assert {x["path"] for x in staged["rows"]}=={x["path"] for x in vector["files"]}
expectedRows={x["path"]:x for x in vector["files"]}
for x in staged["rows"]:
 p=pathlib.Path(x["physical"]);assert p==S/x["path"] and p.resolve(strict=True)==p
 wanted=expectedRows[x["path"]]
 assert x["sha256"]==wanted[phase]["sha256"] and x["bytes"]==wanted[phase]["bytes"] and x["gitMode"]==wanted["gitMode"]
 assert p.is_file() and p.stat().st_size==x["bytes"] and digest(p)==x["sha256"]
 assert stat.S_IMODE(p.stat().st_mode)==int(x["gitMode"],8)&0o777
 assert p.lstat().st_uid==os.getuid() and p.lstat().st_nlink==1 and snap(p)==x["physicalIdentity"]
assert not any(p.is_symlink() for p in S.rglob("*"))
assert {p.relative_to(S).as_posix() for p in S.rglob("*") if not p.is_dir()}==set(expectedRows)
assert all(p.is_dir() and not list(p.iterdir()) for p in [D/"fixture-tmp",D/"tmp"])
tools=[]
binroot=pathlib.Path("/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin")
hashes={"swift-driver":"af1677fded5375ea13562c192426a847958228870ba4a26648d7f79086da835e","swift-package":"8ba8f079660ba299975aa521478743d2b02d3a63759f9d8f3b2be78e891deda8","swift-frontend":"82380af09cbf87a15dcd72c7adef469ba37d455dd3f2939840b4f6ccf114c8bc","clang-21":"94e9998dcdb45d7caeb6afdabddc273e8720e97ffeffbdf3c9b01d386ac7089a"}
for name,h in hashes.items():
 p=binroot/name;v=snap(p);assert v["sha256"]==h;tools.append(v)
for name in ["/usr/bin/python3","/usr/bin/git"]:
 p=pathlib.Path(name).resolve(strict=True);tools.append(snap(p))
assert tools==vector["tools"]
for row in vector["toolLinks"]:
 p=pathlib.Path(row["path"]);s=p.lstat()
 assert p.is_symlink() and os.readlink(p)==row["linkTarget"] and str(p.resolve(strict=True))==row["resolvedPath"]
 assert {k:v for k,v in row.items() if k not in ["isSymlink","linkTarget","resolvedPath"]}=={"path":str(p),"bytes":s.st_size,"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"nlink":s.st_nlink,"device":s.st_dev,"inode":s.st_ino,"mtimeNs":s.st_mtime_ns}
protected=[snap(G/"config")]
assert protected[0]["sha256"]=="0304a9e39d9103589a6c2f77456e991092bc6c485dbd248d4ff366a2e2f49a35"
for wt in ["hanlin-finite-openui-integration-3be487f3","hanlin-shortcuts-sdk-ingress-3be487f3","hanlin-installer-bootstrap-manifest-3be487f3"]:
 for name in ["index","HEAD","info/sparse-checkout","logs/HEAD"]:
  protected.append(snap(G/"worktrees"/wt/name))
for ref in ["hanlin/miniapp-response-contract-20261208-3be487f3","hanlin/shortcuts-sdk-ingress-20261209-3be487f3","fix/installer-bootstrap-nativescript-manifest-20261209-3be487f3"]:
 protected.append(snap(G/"refs/heads"/ref))
assert protected==vector["protected"]
cacheRoots=[pathlib.Path(os.path.expanduser(x)) for x in ["~/.cache/org.swift.swiftpm","~/.cache/clang","~/.swiftpm"]]
assert [str(p) for p in cacheRoots]==vector["cacheRoots"]
assert all(p.resolve(strict=False)==p for p in cacheRoots)
assert all((p if p.exists() else p.parent).stat().st_dev==pathlib.Path("/root").stat().st_dev for p in cacheRoots)
beforeCaches={str(p):allocated(p) for p in cacheRoots}
beforeDisk=allocated(E);assert beforeDisk["bytes"]<64*1024**2
ownDriverBefore=snap(pathlib.Path(__file__)); env=os.environ.copy()
env.update({"PATH":str(binroot)+":"+env.get("PATH","/usr/bin:/bin"),"PYTHONPATH":str(S/"Scripts/SDK/tests"),"HANLIN_SDK_TEST_ROOT":str(D/"fixture-tmp"),"TMPDIR":str(D/"tmp"),"PYTHONDONTWRITEBYTECODE":"1","GIT_OPTIONAL_LOCKS":"0","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null","GIT_NO_REPLACE_OBJECTS":"1"})
assert env.get("HOME")==os.environ.get("HOME")
argv=vector["argv"][phase];selectedMethods=vector["selectedMethods"][phase]
assert argv[:5]==["/usr/bin/python3","-B","-m","unittest","-v"] and selectedMethods==({"baseline01":4,"candidate01":18}[phase])
assert min(shutil.disk_usage(root).free for root in monitoredFilesystems)>=3408*1024**2 and memavail()>=6656*1024**2
save(D/"PREFLIGHT.json",{"atUTC":utc(),"phase":phase,"selectedMethods":selectedMethods,"candidateCommit":vector["candidateCommit"],"sourceVectorSHA256":hashlib.sha256(vectorBytes).hexdigest(),"rootAuthoritySHA256":hashlib.sha256(authorityBytes).hexdigest(),"resourceNotice":authority["resourceNotice"],"rootArchiveClosureSHA256":authority["rootArchiveClosureSHA256"],"stagedInputsSHA256":hashlib.sha256(stagedBytes).hexdigest(),"aggregateMemoryForecastBytes":640*1024**2,"preflightMinimumFreeBytesPerFilesystem":3408*1024**2,"preflightMinimumMemAvailableBytes":6656*1024**2,"originalMntSourceWriteProhibitionBytes":5*1024**3,"cacheObservationIsFreshNotAssumedWarm":True,"argv":argv,"cwd":str(S),"taskEnvironment":{k:env[k] for k in ["PATH","PYTHONPATH","HANLIN_SDK_TEST_ROOT","TMPDIR","PYTHONDONTWRITEBYTECODE","GIT_OPTIONAL_LOCKS","GIT_CONFIG_NOSYSTEM","GIT_CONFIG_GLOBAL","GIT_NO_REPLACE_OBJECTS"]},"HOMEUnchanged":True,"tools":tools,"protected":protected,"knownCachesBefore":beforeCaches,"ownAllocationBefore":beforeDisk,"filesystemFreeBytes":{str(p):shutil.disk_usage(p).free for p in monitoredFilesystems},"memAvailableBytes":memavail(),"executionLimits":{"wallSeconds":600,"TERMSeconds":10,"KILLSeconds":5,"observedGroupRSSCeilingBytes":512*1024**2,"knownScopeIncrementalDiskCeilingBytes":64*1024**2,"eachLogBytes":16*1024**2,"duringMinimumMemAvailableBytes":1024**3,"duringMinimumFreeBytesPerFilesystem":3344*1024**2,"ASLimitImposed":False},"cacheScopeLimit":"Known cache paths and owned fixtures, not exhaustive global cache containment; no cache deletion/override or HOME change."})
start=utc();t=time.monotonic();signals=[];reason=None;samples=[];observed={};maxRSS=0;peakDisk=beforeDisk["bytes"];lastCheck=0
def priority():os.nice(10)
with (D/"stdout.log").open("xb") as out,(D/"stderr.log").open("xb") as err:
 p=subprocess.Popen(argv,cwd=S,env=env,stdout=out,stderr=err,start_new_session=True,preexec_fn=priority);pgid=os.getpgid(p.pid);assert pgid==p.pid
 save(D/"LAUNCH.json",{"atUTC":start,"argv":argv,"cwd":str(S),"pid":p.pid,"observedPGID":pgid})
 while p.poll() is None:
  now=time.monotonic();rows=group_sample(pgid);rss=sum(x["rssBytes"] for x in rows);maxRSS=max(maxRSS,rss)
  for x in rows:observed[str(x["pid"])]=x
  if now-t>=600:reason="WALL_TIME"
  elif rss>512*1024**2:reason="OBSERVED_GROUP_RSS"
  elif memavail()<1024**3:reason="HOST_AVAILABLE_MEMORY"
  elif min(shutil.disk_usage(root).free for root in monitoredFilesystems)<3344*1024**2:reason="HOST_FREE_DISK"
  elif (D/"stdout.log").stat().st_size>16*1024**2 or (D/"stderr.log").stat().st_size>16*1024**2:reason="LOG_SIZE"
  if now-lastCheck>=2:
   own=allocated(E)["bytes"];caches={str(x):allocated(x) for x in cacheRoots}
   delta=own+sum(max(0,caches[k]["bytes"]-beforeCaches[k]["bytes"]) for k in caches);peakDisk=max(peakDisk,delta)
   samples.append({"elapsedSeconds":now-t,"aggregateRSSBytes":rss,"ownAndKnownCacheGrowthBytes":delta,"memAvailableBytes":memavail(),"filesystemFreeBytes":{str(root):shutil.disk_usage(root).free for root in monitoredFilesystems}})
   lastCheck=now
   if delta>64*1024**2:reason="KNOWN_SCOPE_DISK"
  if reason:
   os.killpg(pgid,signal.SIGTERM);signals.append({"signal":"SIGTERM","atUTC":utc(),"reason":reason})
   try:p.wait(timeout=10)
   except subprocess.TimeoutExpired:
    os.killpg(pgid,signal.SIGKILL);signals.append({"signal":"SIGKILL","atUTC":utc(),"reason":reason});p.wait(timeout=5)
   break
  time.sleep(.25)
 code=p.wait(timeout=5)
terminal={"startedUTC":start,"finishedUTC":utc(),"pid":p.pid,"pgid":pgid,"returncode":code,"elapsedSeconds":time.monotonic()-t,"terminationReason":reason,"timedOut":reason=="WALL_TIME","signals":signals,"maxObservedAggregateRSSBytes":maxRSS,"peakObservedOwnAndKnownCacheGrowthBytes":peakDisk,"observedProcesses":list(observed.values()),"resourceSamples":samples,"stdout":snap(D/"stdout.log"),"stderr":snap(D/"stderr.log"),"installerSelection":"EXIT_ZERO_PENDING_CASE_RECONCILIATION" if code==0 and reason is None else "FAILED_OR_RESOURCE_REFUSED","phase":phase,"selectedMethods":selectedMethods,"nativeAcceptance":False,"testLogicUnchanged":True}
save(D/"RESULT.json",terminal)
preserved=[]
for x in staged["rows"]:
 p=pathlib.Path(x["physical"]);assert p.stat().st_size==x["bytes"] and digest(p)==x["sha256"];preserved.append(x["path"])
 assert snap(p)==x["physicalIdentity"]
assert not any(p.is_symlink() for p in S.rglob("*")) and {p.relative_to(S).as_posix() for p in S.rglob("*") if not p.is_dir()}==set(expectedRows)
assert digest(vectorPath)==hashlib.sha256(vectorBytes).hexdigest() and digest(authorityPath)==hashlib.sha256(authorityBytes).hexdigest()
assert digest(D/"STAGED-INPUTS.json")==hashlib.sha256(stagedBytes).hexdigest() and snap(pathlib.Path(__file__))==ownDriverBefore
assert [snap(pathlib.Path(x["path"])) for x in protected]==protected
assert [snap(pathlib.Path(x["path"])) for x in tools]==tools
for row in vector["toolLinks"]:
 p=pathlib.Path(row["path"]);s=p.lstat()
 assert p.is_symlink() and os.readlink(p)==row["linkTarget"] and str(p.resolve(strict=True))==row["resolvedPath"]
 assert {k:v for k,v in row.items() if k not in ["isSymlink","linkTarget","resolvedPath"]}=={"path":str(p),"bytes":s.st_size,"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"nlink":s.st_nlink,"device":s.st_dev,"inode":s.st_ino,"mtimeNs":s.st_mtime_ns}
save(D/"POSTRUN.json",{"atUTC":utc(),"all9SourceFilesExact":True,"allProtected16RowsExact":len(protected)==16,"protectedRows":len(protected),"all6ToolIdentitiesExact":True,"knownCachesAfter":{str(x):allocated(x) for x in cacheRoots},"ownAllocationAfter":allocated(E),"fixtureRootEmpty":not any((D/"fixture-tmp").iterdir()),"tmpRootEmpty":not any((D/"tmp").iterdir()),"phase":phase,"allSourcePhysicalIdentitiesExact":True,"sourceAndAuthorityControlsExact":True,"remainingObservedGroupMembers":group_sample(pgid),"globalCacheContainmentClaim":False,"fullHanlinGeneratorNativeAcceptance":False})
print(json.dumps({"returncode":code,"elapsedSeconds":terminal["elapsedSeconds"],"reason":reason,"signals":signals,"maxObservedAggregateRSSBytes":maxRSS,"peakKnownScopeBytes":peakDisk,"result":str(D/"RESULT.json"),"stderr":(D/"stderr.log").read_text()[-18000:]}),flush=True)
raise SystemExit(code if code>=0 else 128-code)
