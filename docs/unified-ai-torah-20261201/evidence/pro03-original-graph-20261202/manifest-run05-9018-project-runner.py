from pathlib import Path
import json,hashlib,datetime,subprocess,os,time,signal,fcntl,traceback,sys,re,shutil,importlib.util
B=Path(__file__).resolve().parent;S=B/"source-9018d5dbee4b";E=B/"evidence/run05-9018d5dbee4b";E.mkdir()
M=json.loads((B/"source-inputs-9018d5dbee4b.json").read_text());G="9018d5dbee4b91debd4665e694b3baf971819a5e"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def free():
 s=os.statvfs("/System/Volumes/Data");return s.f_bavail*s.f_frsize
def atomic(p,d):
 t=p.with_name(p.name+".tmp");t.write_text(json.dumps(d,indent=2)+"\n");os.replace(t,p)
R={"state":"PREFLIGHT","sourceSHA":G,"sourceTree":M["sourceTree"],"sourcePath":str(S),"owner":"/root/native_readiness","startedAt":now(),"inputCount":len(M["files"]),"inputBytes":sum(x["bytes"] for x in M["files"]),"sourceMetadataSHA256":sha(B/"source-inputs-9018d5dbee4b.json"),"phases":[],"scope":"Original full DEFAULT generator/check and original update_project/check only. No selectedproducts, dependency resolution, native target compilation/tests, simulator or signing.","original10Locks":M["locks"],"generatorWorkers":2,"selectedProducts":None,"previousClosedSource":"source at9e659e; preserved unchanged"}
def save():atomic(E/"result.json",R)
def verify(exclusions=()):
 return [x["path"] for x in M["files"] if x["path"] not in exclusions and (not (S/x["path"]).is_file() or sha(S/x["path"])!=x["sha256"])]
env=dict(os.environ);env["PATH"]=str(B/"tooling")+os.pathsep+env.get("PATH","/usr/bin:/bin");env["CLANG_MODULE_CACHE_PATH"]=str(B/"cache/clang");env["PYTHONDONTWRITEBYTECODE"]="1";env.pop("TORAH_INSPECTOR_KIT_PATH",None)
key=hashlib.sha256(("pro03-project9018-05:"+str(B)).encode()).hexdigest()[:24];leasepath=Path("/Users/m1/.local/state/mac-storage/leases")/(key+".json");lockpath=B/".manifest-source-cache.lock"
lease=None;lock=None;active=None
def phase(name,argv,timeout):
 global active
 p=E/(name+".log");start=time.monotonic()
 with p.open("x") as f:
  f.write("ARGV "+json.dumps(argv)+"\n");f.flush();active=subprocess.Popen(argv,cwd=S,env=env,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
 entry={"name":name,"argv":argv,"pid":active.pid,"pgid":active.pid,"startedAt":now(),"deadlineSeconds":timeout,"log":str(p)};R["phases"].append(entry);R["activePhase"]=name;lease["child_pid"]=active.pid;atomic(leasepath,lease);save()
 expired=False
 while active.poll() is None:
  if time.monotonic()-start>=timeout or free()<10*1024**3:
   expired=True;entry["terminationReason"]="Finite phase deadline" if time.monotonic()-start>=timeout else "10GiB shared margin"
   os.killpg(active.pid,signal.SIGTERM)
   try:active.wait(timeout=5)
   except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);active.wait()
   break
  time.sleep(.25)
 code=124 if expired else active.returncode
 entry.update(exitCode=code,seconds=round(time.monotonic()-start,3),finishedAt=now(),logSHA256=sha(p),logBytes=p.stat().st_size)
 lease.pop("child_pid",None);atomic(leasepath,lease);R.pop("activePhase",None);save();print(json.dumps(entry),flush=True)
 assert code==0,name+" failed "+str(code)
 active=None
save()
try:
 assert sys.version_info>=(3,10) and M["sourceSHA"]==G
 assert not verify(["Package.swift","docs/agent-sdk/unified-package-manifest.json"]),"Frozen source mismatch"
 supplement=json.loads((B/"source-inputs-9018-project-closure.json").read_text())
 assert supplement["sourceSHA"]==G and supplement["totalInputFiles"]==763
 for x in supplement["additionalFiles"]:assert sha(S/x["path"])==x["sha256"]
 R["sourceClosureSupplementSHA256"]=sha(B/"source-inputs-9018-project-closure.json");R["inputCount"]=763
 R["inputBytes"]+=sum(x["bytes"] for x in supplement["additionalFiles"])
 prior=E.parent/"run04-9018d5dbee4b/result.json";record=json.loads(prior.read_text())
 gen=[x for x in record["phases"] if x["name"] in ["generate-default","check-default"]]
 assert len(gen)==2 and all(x["exitCode"]==0 for x in gen) and record["sourceSHA"]==G
 for x in gen:assert sha(Path(x["log"]))==x["logSHA256"]
 R["reusedOriginalGeneratorEvidence"]={"result":str(prior),"resultSHA256":sha(prior),"phases":gen,"sourceInputsUnchanged":True,"outputSHA256":{rel:sha(S/rel) for rel in ["Package.swift","docs/agent-sdk/unified-package-manifest.json"]}}
 lock=lockpath.open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 ps=subprocess.check_output(["ps","-axo","pid=,ppid=,uid=,pgid=,lstart=,command="],text=True);rows={int(x.split(None,1)[0]):x for x in ps.splitlines() if x.strip()}
 peers=[]
 for p in leasepath.parent.glob("*.json"):
  if p==leasepath:continue
  try:d=json.loads(p.read_text())
  except Exception:continue
  if d.get("state")=="running" and any(int(d.get(k) or 0) in rows for k in ["pid","child_pid"]):peers.append({k:d.get(k) for k in ["pid","child_pid","workspace","profile","estimate_incremental_bytes"]})
 peerbytes=sum(int(x.get("estimate_incremental_bytes") or 0) for x in peers)
 native=[v for v in rows.values() if re.search(r"/usr/bin/xcodebuild|/usr/bin/swift-frontend|swiftpm-testing-helper|runtime27-debug-consumer",v) and "python3 -" not in v]
 R["admission"]={"at":now(),"availableBytes":free(),"ownEstimateBytes":256*1024**2,"phaseMarginBytes":256*1024**2,"sharedMarginBytes":10*1024**3,"liveManagedPeers":peers,"managedPeerBytes":peerbytes,"observedNativeOrPrepProcesses":native,"scope":"Lightweight21 genuine manifest evaluations plus original project updater; reused own caches. No original App allocation."}
 assert not native or peers,"Observed new unbudgeted peer requires concrete resource join"
 assert free()>512*1024**2+10*1024**3+peerbytes,"Measured graph phase does not fit"
 lease={"state":"running","pid":os.getpid(),"started":now(),"job_key":key,"workspace":str(S),"workspace_lock_key":str(lockpath),"project":"hanlin-ai","profile":"original-default-manifest9018","estimate_incremental_bytes":256*1024**2,"scope":R["scope"]}
 atomic(leasepath,lease)
 R["python"]=sys.version;R["xcode"]=subprocess.check_output(["/usr/bin/xcodebuild","-version"],text=True).strip();R["swift"]=subprocess.check_output(["/usr/bin/swiftc","--version"],text=True).strip();R["swiftDumpOnlyLauncherSHA256"]=sha(B/"tooling/swift");R["beforeAllocatedKiB"]=int(subprocess.check_output(["du","-sk",str(B)],text=True).split()[0])
 assert "27A266a" in R["xcode"] and "6.4" in R["swift"]
 sys.path.insert(0,str(S/"Scripts/CI/IntegrationValidation"));from project_graph import parse_project
 beforeProject=parse_project((S/"AI_HLY.xcodeproj/project.pbxproj").read_text())
 def remoteProjection(project):return {k:v for k,v in project["objects"].items() if v.get("isa")=="XCRemoteSwiftPackageReference"}
 beforeRemote=remoteProjection(beforeProject)
 R["state"]="RUNNING";save()
 phase("update-original-project",[sys.executable,str(S/"Scripts/SDK/update_project.py")],180)
 phase("check-original-project",[sys.executable,str(S/"Scripts/SDK/update_project.py"),"--check"],180)
 outputs=M["expectedOutputs"]
 assert not verify(outputs),"Unexpected source/input change"
 for x in supplement["additionalFiles"]:assert sha(S/x["path"])==x["sha256"]
 for rel,h in R["reusedOriginalGeneratorEvidence"]["outputSHA256"].items():assert sha(S/rel)==h,rel
 R["locksAfter"]={p:sha(S/p) for p in M["locks"]};assert R["locksAfter"]==M["locks"]
 afterProject=parse_project((S/"AI_HLY.xcodeproj/project.pbxproj").read_text())
 assert remoteProjection(afterProject)==beforeRemote,"Project update changed generator's remote-package input projection; final generator recheck is required"
 R["generatorPackageInputsUnchangedAfterProjectUpdate"]=True
 changed={k for k in set(beforeProject["objects"])|set(afterProject["objects"]) if beforeProject["objects"].get(k)!=afterProject["objects"].get(k)}
 R["changedProjectObjects"]=[{"id":k,"before":beforeProject["objects"].get(k),"after":afterProject["objects"].get(k)} for k in sorted(changed)]
 receipt=json.loads((S/"docs/agent-sdk/unified-package-manifest.json").read_text());assert receipt.get("selectedProducts") is None and receipt.get("localPackageEdgesRemaining")==0 and not receipt.get("buildProfile")
 R["canonicalReceipt"]=receipt
 actualSwift=sorted(str(p.relative_to(S)) for p in (S/"AI_HLY").rglob("*.swift"));assert actualSwift==M["appSwiftPaths"]
 actualCode=sorted(str(p.relative_to(S)) for p in (S/"AI_HLY").rglob("*") if p.is_file() and p.suffix in {".swift",".mm",".m",".h",".hpp"});assert actualCode==M["appCodePaths"]
 wrapper=afterProject["objects"]["A10000000000000000000030"]
 missing=[p[len("AI_HLY/"):] for p in M["appCodePaths"] if not p.endswith("/AI_HLY.swift") and p[len("AI_HLY/"):] not in wrapper["membershipExceptions"]];assert not missing
 R["membershipProof"]={"sourceCodeFiles":len(actualCode),"sharedImplementationFilesExcludedFromThinWrapper":len(actualCode)-1,"missing":missing,"originalEntryRetained":"AI_HLY/AI_HLY.swift","exceptionObject":"A10000000000000000000030","actualTarget":wrapper.get("target")}
 export=B/"export-9018d5dbee4b";export.mkdir();R["generatedOutputs"]=[]
 for rel in outputs:
  p=S/rel;name="project.pbxproj" if rel.endswith("project.pbxproj") else ("unified-package-manifest.json" if rel.endswith("unified-package-manifest.json") else "Package.swift")
  shutil.copyfile(p,export/name);R["generatedOutputs"].append({"originalPath":rel,"exportName":name,"bytes":p.stat().st_size,"sha256":sha(p)})
 R["sourceVerifiedAfter"]=True;R["state"]="VERIFIED_ORIGINAL_DEFAULT_GRAPH_AND_PROJECT_PASS"
except Exception as ex:
 R["state"]="BLOCKED";R["error"]=type(ex).__name__+": "+str(ex);(E/"failure.log").write_text(traceback.format_exc())
finally:
 if active is not None and active.poll() is None:
  os.killpg(active.pid,signal.SIGTERM)
  try:active.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);active.wait()
 if lease:
  lease.update(state="finished",finished=now(),exit_code=0 if R["state"]=="VERIFIED_ORIGINAL_DEFAULT_GRAPH_AND_PROJECT_PASS" else 1);lease.pop("child_pid",None);atomic(leasepath,lease)
 if lock:lock.close()
 R.pop("activePhase",None);R["finishedAt"]=now();R["availableBytesAfter"]=free();R["afterAllocatedKiB"]=int(subprocess.check_output(["du","-sk",str(B)],text=True).split()[0]);save()
 print(json.dumps({"state":R["state"],"sourceSHA":G,"error":R.get("error"),"phases":[{"name":p["name"],"exitCode":p.get("exitCode"),"seconds":p.get("seconds")} for p in R["phases"]],"outputs":R.get("generatedOutputs"),"membership":R.get("membershipProof")}),flush=True)
sys.exit(0 if R["state"]=="VERIFIED_ORIGINAL_DEFAULT_GRAPH_AND_PROJECT_PASS" else 1)
