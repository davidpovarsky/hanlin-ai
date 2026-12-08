import os,sys,pathlib,json,hashlib,tarfile,stat,subprocess,time,datetime,signal
ROOT=pathlib.Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
UPLOAD=pathlib.Path(sys.argv[1]);PACKET="4c360c5daa0256a1b42570ec75da58c9eef51630d9393742b3f7728ee6ff6e8a"
MANIFEST="19c14a755ee5f2ef429025fc4cd67fface10355f1d5b84d23a992e65377cfe4c"
BACKUP=ROOT/"source-update-prepare02-originals";CAP=16*1024**2;PEER=32*1024**3;OS=4*1024**3
started=time.monotonic();made=False;installed=[];backed=[];peak_growth=0;before={};base_alloc=None
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):
 h=hashlib.sha256()
 with pathlib.Path(p).open("rb") as f:
  for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
 return h.hexdigest()
def descriptor(p):return {"bytes":p.stat().st_size,"sha256":sha(p),"mode":stat.S_IMODE(p.stat().st_mode)}
def snapshot():
 out={}
 for p in ROOT.rglob("*"):
  assert not p.is_symlink(),("Unexpected symlink",str(p))
  if p.is_file():out[p.relative_to(ROOT).as_posix()]=descriptor(p)
 return out
def allocated():
 total=0
 for base,dirs,files in os.walk(ROOT,followlinks=False):
  for n in dirs+files:total+=(pathlib.Path(base)/n).lstat().st_blocks*512
 return total
def growth():
 global peak_growth
 n=allocated()-base_alloc;peak_growth=max(peak_growth,n)
 assert n<=CAP,"SOURCE_DELTA_16MiB_GROWTH_CAP"
 return n
def probe():
 p=subprocess.run([sys.executable,str(ROOT/"controller/resource_probe.py"),str(ROOT)],capture_output=True,text=True,timeout=8)
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
def source_gate(s):
 assert s["freeBytes"]>=PEER+OS+CAP,"SOURCE_EDIT_DISK_MARGIN"
 assert s["pressure"] in (1,2),"CRITICAL_MEMORY_PRESSURE"
 assert s["availablePagesEstimateBytes"]>=2684354560,"SOURCE_EDIT_AVAILABLE_PAGES"
 assert not s["observedOwnCompilerPIDs"],"Own compiler still active"
def write_new(p,b,mode):
 assert not p.exists() and not p.is_symlink()
 p.parent.mkdir(parents=True,exist_ok=True)
 assert p.parent.resolve().is_relative_to(ROOT)
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,mode)
 with os.fdopen(fd,"wb") as f:f.write(b)
 os.chmod(p,mode)
 assert p.read_bytes()==b and stat.S_IMODE(p.stat().st_mode)==mode
def deadline(signum,frame):raise TimeoutError("Closed source materialization45s deadline")
signal.signal(signal.SIGALRM,deadline);signal.alarm(45)
result={"scope":"CLOSED_SOURCE_DELTA_ONLY","sourceCommit":"af437518b474f38bacec7325d0fc888d1b79483c","owner":"/root/miniapps_share","conversationID":"conv-3be487f363704f81bcec61339386b15f","pid":os.getpid(),"startedAtUTC":utc(),"packetSHA256":PACKET,"successorManifestSHA256":MANIFEST,"stageGrowthCapBytes":CAP,"peerReserveBytes":PEER,"osMarginBytes":OS,"prepareExecuted":False,"compileExecuted":False,"testsExecuted":0,"deviceAction":False,"nativeBuildAuthorized":False,"pressureScope":"Root-authorized small source edit allows warning2 with original available-page floor. It is NOT prepare/native admission; prepare/generate still require pressure1."}
try:
 assert os.getuid()==501 and ROOT.is_dir() and ROOT.resolve()==ROOT and not ROOT.is_symlink()
 assert not BACKUP.exists() and not (ROOT/"SUCCESSOR-MANIFEST.json").exists()
 assert not (ROOT/"PREPARED_INPUTS.json").exists() and not (ROOT/"execution-prepare02").exists()
 assert UPLOAD.is_file() and not UPLOAD.is_symlink() and UPLOAD.stat().st_size==30385 and sha(UPLOAD)==PACKET
 assert sha(ROOT/"controller/RUN_CONFIG.json")=="75b812d0e465d9f0d69d7012c38d2871a41880dffcbdfa176ba485963993fcab"
 assert sha(ROOT/"fixture/FIXTURE_COMPLETE_MANIFEST.json")=="737a8de6ee29ff4e12b85af258029dfa629e22889730e13145be5b6a9645b966"
 assert sha(ROOT/"fixture/SOURCE_MANIFEST.json")=="943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727"
 assert sha(ROOT/"execution-prepare01/RESULT.json")=="9c4c3d80590b500f2c453c6350145014c86ad9c660fd45753981a2abb3b0286c"
 assert sha(ROOT/"SOURCE-PAYLOAD-MANIFEST.json")=="1bcbcc3e13cd2e8e81ba4c1991829f83aa293d23c2f2e1037747e534908b4a64"
 raw=subprocess.run(["/bin/ps","-axo","pid=,ppid=,uid=,lstart=,command="],capture_output=True,text=True,timeout=4)
 assert raw.returncode==0,raw.stderr
 own=[x for x in raw.stdout.splitlines() if str(ROOT) in x and int(x.split()[0])!=os.getpid()]
 result["ownScopeCommandLinesBefore"]=own
 assert not own,"Own source workspace has active process"
 first=probe();source_gate(first);result["preflight"]=first
 base_alloc=allocated()
 before=snapshot()
 payload=json.loads((ROOT/"SOURCE-PAYLOAD-MANIFEST.json").read_text())
 for row in payload["files"]:
  assert before[row["path"]]=={k:row[k] for k in ("bytes","sha256","mode")},row["path"]
 original_fixture=json.loads((ROOT/"fixture/FIXTURE_COMPLETE_MANIFEST.json").read_text())
 expected_fixture={"fixture/"+r["path"] for r in original_fixture["files"]}|{"fixture/FIXTURE_COMPLETE_MANIFEST.json"}
 assert {p for p in before if p.startswith("fixture/")}==expected_fixture
 reuse=json.loads((ROOT/"fixture/provenance/REUSED_ORIGINAL_TARGETS.json").read_text())
 assert len(reuse["files"])==32
 for row in reuse["files"]:
  p=ROOT/row["destination"]
  assert p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],str(p)
 with tarfile.open(UPLOAD,"r:gz") as t:
  members=t.getmembers();assert len(members)==9
  names=[m.name for m in members]
  assert len(set(names))==len(set(n.casefold() for n in names))==9
  assert sum(m.size for m in members)<200000
  blobs={}
  for m in members:
   pp=pathlib.PurePosixPath(m.name)
   assert m.isfile() and not m.issym() and not m.islnk() and m.mode==0o644
   assert not pp.is_absolute() and ".." not in pp.parts and pp.as_posix()==m.name
   b=t.extractfile(m).read();assert len(b)==m.size;blobs[m.name]=b
  assert hashlib.sha256(blobs["SUCCESSOR-MANIFEST.json"]).hexdigest()==MANIFEST
  manifest=json.loads(blobs["SUCCESSOR-MANIFEST.json"]);rows=manifest["files"]
  assert len(rows)==8 and set(names)=={r["path"] for r in rows}|{"SUCCESSOR-MANIFEST.json"}
  assert manifest["sourceCommit"]==result["sourceCommit"] and manifest["nativeBuildAuthorized"] is False
  for row in rows:
   b=blobs[row["path"]]
   assert len(b)==row["bytes"] and hashlib.sha256(b).hexdigest()==row["sha256"],row["path"]
  assert json.loads(blobs["controller/RUN_CONFIG.json"])["nativeBuildAuthorized"] is False
  replaced={r["path"] for r in rows if r["path"] in before}
  assert len(replaced)==7
  assert {r["path"] for r in rows if r["path"] not in before}=={"fixture/provenance/EXTERNAL_LOOKUP_IDENTITY.json"}
  BACKUP.mkdir(mode=0o755);made=True
  for name in sorted(replaced):
   p=ROOT/name;b=p.read_bytes();write_new(BACKUP/"originals"/name,b,before[name]["mode"]);backed.append(name);growth()
  for name in replaced:assert descriptor(BACKUP/"originals"/name)==before[name]
  write_new(BACKUP/"BEFORE-SNAPSHOT.json",(json.dumps(before,indent=2)+"\n").encode(),0o644)
  write_new(ROOT/"SUCCESSOR-MANIFEST.json",blobs["SUCCESSOR-MANIFEST.json"],0o644)
  for row in rows:
   name=row["path"];p=ROOT/name;b=blobs[name]
   if name in replaced:
    assert descriptor(p)==before[name] and descriptor(BACKUP/"originals"/name)==before[name]
    temporary=p.parent/(p.name+".prepare02-staging")
    write_new(temporary,b,before[name]["mode"]);os.replace(temporary,p)
   else:write_new(p,b,0o644)
   installed.append(name);assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"];growth()
  successor=json.loads((ROOT/"fixture/FIXTURE_COMPLETE_MANIFEST.json").read_text())
  assert sha(ROOT/"fixture/FIXTURE_COMPLETE_MANIFEST.json")==manifest["successorFixtureSHA256"]
  for row in successor["files"]:
   p=ROOT/"fixture"/row["path"]
   assert p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],row["path"]
  post=snapshot()
  assert all(post[n]==d for n,d in before.items() if n not in replaced),"Unrelated preexisting file changed"
  assert all(descriptor(BACKUP/"originals"/n)==before[n] for n in replaced)
  allowed_added={"SUCCESSOR-MANIFEST.json","fixture/provenance/EXTERNAL_LOOKUP_IDENTITY.json"}|{n for n in post if n.startswith(BACKUP.name+"/")}
  assert set(post)-set(before)==allowed_added
  assert not (ROOT/"PREPARED_INPUTS.json").exists() and not (ROOT/"execution-prepare02").exists()
 result["postflight"]=probe();source_gate(result["postflight"])
 assert (result["postflight"]["swapouts"]-first["swapouts"])*first["pageSize"]<=64*1024**2,"SOURCE_EDIT_SWAP_GROWTH"
 result["allUnrelatedExistingFilesBytesModesUnchanged"]=True
 result["all32PartialCopiesBytesModesUnchanged"]=True
 result["all7ReplacedOriginalsBackedUpVerified"]=True
 result["successorFixtureSHA256"]=manifest["successorFixtureSHA256"]
 result["sourceManifestSHA256"]=sha(ROOT/"fixture/SOURCE_MANIFEST.json")
 result["configSHA256"]=sha(ROOT/"controller/RUN_CONFIG.json")
 result["status"]="CLOSED_SOURCE_DELTA_MATERIALIZED_ONLY"
except BaseException as e:
 result["status"]="SOURCE_DELTA_FAILED_OR_BLOCKED";result["error"]=type(e).__name__+": "+str(e)
finally:
 signal.alarm(0)
 result["finishedAtUTC"]=utc();result["elapsedSeconds"]=time.monotonic()-started
 result["backedUpOriginalPaths"]=backed;result["installedPaths"]=installed;result["peakObservedGrowthBytes"]=peak_growth
 if made:
  out=BACKUP/"RESULT.json";assert not out.exists()
  out.write_text(json.dumps(result,indent=2)+"\n")
  print(json.dumps({"status":result["status"],"receipt":str(out),"sha256":sha(out),"result":result}))
 else:print(json.dumps(result))
sys.exit(0 if result["status"]=="CLOSED_SOURCE_DELTA_MATERIALIZED_ONLY" else 1)
