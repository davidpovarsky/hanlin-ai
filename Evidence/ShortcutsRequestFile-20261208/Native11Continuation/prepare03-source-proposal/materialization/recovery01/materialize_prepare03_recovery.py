import pathlib,os,sys,json,hashlib,stat,gzip,time,datetime,subprocess,signal,re
R=pathlib.Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
U=pathlib.Path(sys.argv[1]);EXPECTED=sys.argv[2];B=R/"source-update-prepare03-originals";CAP=16*1024**2;PEER=13*1024**3;OS=4*1024**3
start=time.monotonic();made=False;changed=[];peak=0;base=None
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):
 h=hashlib.sha256()
 with pathlib.Path(p).open("rb") as f:
  for x in iter(lambda:f.read(1048576),b""):h.update(x)
 return h.hexdigest()
def desc(p):return {"sha256":sha(p),"bytes":p.stat().st_size,"mode":stat.S_IMODE(p.stat().st_mode)}
def snap():
 out={}
 for p in R.rglob("*"):
  assert not p.is_symlink(),str(p)
  if p.is_file():out[p.relative_to(R).as_posix()]=desc(p)
 return out
def allocated():return sum(p.lstat().st_blocks*512 for p in R.rglob("*"))
def growth():
 global peak
 value=allocated()-base;peak=max(peak,value);assert value<=CAP;return value
def probe():
 def get(argv):
  p=subprocess.run(argv,capture_output=True,text=True,timeout=3)
  assert p.returncode==0,p.stderr
  return p.stdout
 vm=get(["/usr/bin/vm_stat"]);page=int(re.search(r"page size of (\d+)",vm).group(1))
 def pages(n):return int(re.search(re.escape(n)+r":\s+(\d+)",vm).group(1))
 st=os.statvfs(R)
 return {"utc":now(),"freeBytes":st.f_bavail*st.f_frsize,"ownAllocatedBytes":allocated(),
  "pressure":int(get(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"])),
  "availablePagesEstimateBytes":(pages("Pages free")+pages("Pages inactive"))*page,
  "pageSize":page,"swapouts":pages("Swapouts"),"vmStat":vm,
  "swap":get(["/usr/sbin/sysctl","-n","vm.swapusage"]).strip(),
  "scope":"Small source edit resource observation only; no global process count/host-idle or exhaustive compiler claim."}
def gate(p):
 assert p["pressure"] in (1,2) and p["availablePagesEstimateBytes"]>=2684354560
 assert p["freeBytes"]>=PEER+OS+CAP
def write(p,b,mode=0o644):
 assert not p.exists() and not p.is_symlink()
 p.parent.mkdir(parents=True,exist_ok=True);assert p.parent.resolve().is_relative_to(R)
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,mode)
 with os.fdopen(fd,"wb") as f:f.write(b)
 os.chmod(p,mode);assert p.read_bytes()==b and stat.S_IMODE(p.stat().st_mode)==mode
def external():
 p=R/"fixture/provenance/EXTERNAL_LOOKUP_IDENTITY.json"
 assert sha(p)=="dc7461387e59534b5a7af5abc5296ca17b38dee669f70811cb1a43495b78f5bd"
 count=0
 for dep in json.loads(p.read_text())["dependencies"]:
  root=pathlib.Path(dep["root"])
  actual={q.relative_to(root).as_posix() for scope in dep["scopes"] for q in (root/scope).rglob("*") if q.is_file()}
  assert actual=={x["path"] for x in dep["files"]}
  for x in dep["files"]:
   q=root/x["path"];assert q.is_file() and not q.is_symlink() and q.stat().st_size==x["bytes"] and sha(q)==x["sha256"];count+=1
 assert count==80;return count
def deadline(a,b):raise TimeoutError("Control-source materialization45s deadline")
signal.signal(signal.SIGALRM,deadline);signal.alarm(45)
result={"scope":"PREPARE03_TWO_CONTROL_FILES_ONLY","sourceCommit":"af437518b474f38bacec7325d0fc888d1b79483c","owner":"/root/miniapps_share","startedAtUTC":now(),"pid":os.getpid(),"packetSHA256":EXPECTED,"peerReserveBytes":PEER,"peerScope":"Prospective13GiB conservative floor; actual HQ18 old23GiB reservation released, unadmitted24 excluded.","stageGrowthCapBytes":CAP,"prepareChildStarted":False,"nativeBuildAuthorized":False,"testsExecuted":0,"deviceAction":False}
try:
 assert os.getuid()==501 and R.resolve()==R and not R.is_symlink() and not B.exists()
 assert U.is_file() and not U.is_symlink() and U.stat().st_size<20000 and sha(U)==EXPECTED
 packet=json.loads(gzip.decompress(U.read_bytes()));assert len(packet["files"])==2 and packet["sourceCommit"]==result["sourceCommit"]
 assert packet["sourceProposalManifestSHA256"]=="2fd88b413744ab01de829e00e5f17a8094ab3abaf53137b727ff90afaa0176c2"
 assert {x["path"] for x in packet["files"]}=={"controller/run_phase.py","controller/RUN_CONFIG.json"}
 expected={"controller/run_phase.py":"7d7345065bd42d02bb75180a6124ce64dfc3710e4cc6ec4fb6cdfe940fdbc8b8","controller/RUN_CONFIG.json":"6ed78e62270224b34f86d139dbfac8090bc6c58b72db5c6b0377966b6d7566c8","fixture/FIXTURE_COMPLETE_MANIFEST.json":"9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8","fixture/SOURCE_MANIFEST.json":"943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727","PREPARE02-ADMISSION-CLOSURE.json":"c48591fcc44dac96fc573cb5e065915724f9e126b1e95c2e220cb04ca4844aa1","source-update-prepare02-originals/RESULT.json":"cf4adb2b9b78e43577b909515909ffd6d42f781f17556f4dd88a729a463d580b"}
 for n,h in expected.items():assert sha(R/n)==h,n
 phase=R/"execution-prepare02";assert phase.is_dir() and not list(phase.iterdir())
 assert not (R/"execution-prepare03").exists() and not (R/"PREPARED_INPUTS.json").exists()
 p=subprocess.run(["/bin/ps","-p","10846,11150,32891","-o","pid=,ppid=,uid=,lstart=,command="],capture_output=True,text=True,timeout=4)
 result["exactPriorOwnPIDs"]={"pids":[10846,11150,32891],"code":p.returncode,"stdout":p.stdout,"stderr":p.stderr}
 assert p.returncode==1 and not p.stdout and not p.stderr,"Known own PID present or closure indeterminate"
 try:os.killpg(86704,0);group_state="PRESENT"
 except OSError as e:group_state="ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_"+str(e.errno)
 result["priorOwnedGroupReadOnlyProbe"]={"pgid":86704,"state":group_state,"signal":0}
 assert group_state=="ABSENT_ESRCH","Prior original prepare01 group closure not established"
 pre=probe();gate(pre);result["preflight"]=pre;base=allocated()
 before=snap();result["externalInputsBefore"]=external()
 reuse=json.loads((R/"fixture/provenance/REUSED_ORIGINAL_TARGETS.json").read_text())
 assert len(reuse["files"])==32
 for x in reuse["files"]:
  for p in [R/x["destination"],pathlib.Path(x["producerPath"])]:
   assert p.stat().st_size==x["bytes"] and sha(p)==x["sha256"]
 for x in packet["files"]:
  b=x["text"].encode();assert len(b)==x["bytes"] and hashlib.sha256(b).hexdigest()==x["sha256"]
  assert x["oldSHA256"]==expected[x["path"]] and before[x["path"]]["mode"]==x["mode"]==0o644
 newconfig=json.loads(next(x["text"] for x in packet["files"] if x["path"].endswith("RUN_CONFIG.json")))
 assert newconfig["nativeBuildAuthorized"] is False and newconfig["minimumPeerReserveBytes"]==13958643712
 B.mkdir();made=True
 for x in packet["files"]:
  n=x["path"];write(B/"originals"/n,(R/n).read_bytes(),before[n]["mode"])
  assert desc(B/"originals"/n)==before[n]
 write(B/"BEFORE-SNAPSHOT.json",(json.dumps(before,indent=2)+"\n").encode())
 write(B/"CONTROL-PACKET.json",(json.dumps(packet,indent=2)+"\n").encode())
 growth()
 for x in packet["files"]:
  p=R/x["path"];assert desc(p)==before[x["path"]]
  temp=p.parent/(p.name+".prepare03-staging");write(temp,x["text"].encode(),x["mode"]);os.replace(temp,p);changed.append(x["path"])
  assert desc(p)=={k:x[k] for k in ("sha256","bytes","mode")};growth()
 after=snap();changedset=set(changed)
 assert all(after[n]==row for n,row in before.items() if n not in changedset)
 assert all(desc(B/"originals"/n)==before[n] for n in changedset)
 assert set(after)-set(before)=={n for n in after if n.startswith(B.name+"/")}
 result["externalInputsAfter"]=external()
 post=probe();gate(post);result["postflight"]=post
 assert (post["swapouts"]-pre["swapouts"])*post["pageSize"]<=64*1024**2
 result["allOtherFilesAnd32PartialCopiesUnchanged"]=True
 result["sourceManifestSHA256"]=sha(R/"fixture/SOURCE_MANIFEST.json")
 result["fixtureManifestSHA256"]=sha(R/"fixture/FIXTURE_COMPLETE_MANIFEST.json")
 result["configSHA256"]=sha(R/"controller/RUN_CONFIG.json")
 result["status"]="CONTROL_SOURCE_MATERIALIZED_ONLY"
except BaseException as e:result["status"]="SOURCE_UPDATE_FAILED_OR_BLOCKED";result["error"]=type(e).__name__+": "+str(e)
finally:
 signal.alarm(0);result["finishedAtUTC"]=now();result["elapsedSeconds"]=time.monotonic()-start;result["changedFiles"]=changed;result["peakObservedGrowthBytes"]=peak
 if made:
  out=B/"RESULT.json";assert not out.exists();out.write_text(json.dumps(result,indent=2)+"\n")
  print(json.dumps({"receipt":str(out),"sha256":sha(out),"result":result}))
 else:print(json.dumps(result))
sys.exit(0 if result["status"]=="CONTROL_SOURCE_MATERIALIZED_ONLY" else 1)
