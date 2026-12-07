from pathlib import Path
import subprocess,json,hashlib,datetime,shutil,os,time,signal,resource,re,threading
root=Path("/Users/m1/builds/hanlin-action-schema-3be487f3")
execution=root/"execution01"
assert not execution.exists(),"Inspect the existing attempt; do not replay"
execution.mkdir()
harness=root/"harness/HanlinPlatform"
manifest=json.loads((root/"SOURCE_MANIFEST.json").read_text())
preparation=json.loads((root/"PREPARATION.json").read_text())
def sha(path): return hashlib.sha256(Path(path).read_bytes()).hexdigest()
def utc(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def clock(): return time.clock_gettime(time.CLOCK_MONOTONIC)
def verify_sources():
 for row in manifest["files"]:
  p=root/"source"/row["path"]
  assert p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],row["path"]
  relative=row["path"].removeprefix("Packages/HanlinPlatform/")
  if relative!="Package.swift":
   q=harness/relative
   assert q.stat().st_size==row["bytes"] and sha(q)==row["sha256"],str(q)
 assert sha(harness/"Package.swift")==preparation["focusedPackageSHA256"]
def command(args):
 p=subprocess.run(args,env=env,capture_output=True,text=True,timeout=5)
 return {"args":args,"exit":p.returncode,"stdout":p.stdout,"stderr":p.stderr}
def sample():
 vm=command(["vm_stat"])
 assert vm["exit"]==0,vm
 values={n.strip():int(v) for n,v in re.findall(r'^"?([^":\n]+)"?:\s+(\d+)\.',vm["stdout"],re.M)}
 pressure=command(["sysctl","-n","kern.memorystatus_vm_pressure_level"])
 memory=command(["memory_pressure"])
 swap=command(["sysctl","vm.swapusage"])
 disk=command(["df","-k","/System/Volumes/Data"])
 assert all(x["exit"]==0 for x in [pressure,memory,swap,disk])
 pct=int(re.search(r"memory free percentage: (\d+)%",memory["stdout"]).group(1))
 used=float(re.search(r"used = ([0-9.]+)M",swap["stdout"]).group(1))*1024**2
 free=int(disk["stdout"].splitlines()[-1].split()[3])*1024
 return {"utc":utc(),"pressure":int(pressure["stdout"]),"memoryFreePercentage":pct,
  "swapUsedBytes":used,"swapouts":values.get("Swapouts",0),"diskFreeBytes":free,
  "raw":{"memory":memory,"swap":swap,"disk":disk,"vm":vm}}
def allocated():
 total=0
 for base,dirs,files in os.walk(root):
  for f in files:
   try:total+=os.stat(os.path.join(base,f),follow_symlinks=False).st_blocks*512
   except FileNotFoundError:pass
 return total
def group_state(pid):
 try:os.killpg(pid,0);return {"state":"PRESENT","errno":0}
 except OSError as e:
  return {"state":"ABSENT_ESRCH" if e.errno==3 else "INDETERMINATE_EPERM" if e.errno==1 else "OTHER_ERROR","errno":e.errno,"message":str(e)}
selected=manifest["selection"]
cmd=["/usr/bin/time","-l","/usr/bin/xcrun","swift","test","--package-path",str(harness),
 "--scratch-path",str(root/"spm"),"--cache-path",str(root/"package-cache"),"--jobs","1",
 "-Xswiftc","-module-cache-path","-Xswiftc",str(root/"module-cache"),
 "--filter","|".join(selected),"--xunit-output",str(execution/"test-results.xml")]
env=dict(os.environ,DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer",
 CLANG_MODULE_CACHE_PATH=str(root/"module-cache"),SWIFTC_MAXIMUM_DETERMINISM="1")
record={"sourceCommit":manifest["sourceCommit"],"sourceTree":manifest["sourceTree"],
 "sourceManifestSHA256":sha(root/"SOURCE_MANIFEST.json"),"sourceFiles":63,"compiledSwiftFiles":59,
 "focusedPackageSHA256":sha(harness/"Package.swift"),"controllerSHA256":sha(__file__),
 "command":cmd,"expectedMethods":5,"expectedExpandedCases":17,"selectedMethods":selected,
 "secondsLimit":120,"allocatedGrowthLimitBytes":512*1024**2,"minimumOSPeerDiskMarginBytes":4*1024**3,
 "owner":"/root","agentID":"agent-d14b8a6f85cc47e1a22c53d1d47477a3","uid":os.getuid(),"euid":os.geteuid(),
 "simulatorJobs":0,"oldMetadata10TestsSelected":False,"startedUTC":utc(),
 "status":"PREPARING","testAcceptance":"Actual case reconciliation required; command success is not test acceptance."}
p=None;timer=None;signal_lock=threading.Lock();signals=[];reasons=[];start=clock();base_allocated=allocated();peak=base_allocated
def stop_owned(reason):
 with signal_lock:
  reasons.append(reason)
  if p is None or p.poll() is not None:return
  state=group_state(p.pid)
  if state["state"]!="PRESENT":
   signals.append({"at":utc(),"operation":"NO_SIGNAL_INDETERMINATE","group":state})
   return
  if os.getpgid(p.pid)!=p.pid:raise RuntimeError("Owned process group changed")
  try:
   os.killpg(p.pid,signal.SIGTERM);signals.append({"at":utc(),"signal":"SIGTERM","pgid":p.pid,"reason":reason})
  except ProcessLookupError:return
  try:p.wait(timeout=3)
  except subprocess.TimeoutExpired:
   if os.getpgid(p.pid)!=p.pid:raise RuntimeError("Owned process group changed")
   os.killpg(p.pid,signal.SIGKILL);signals.append({"at":utc(),"signal":"SIGKILL","pgid":p.pid,"reason":reason})
   p.wait(timeout=3)
try:
 verify_sources()
 first=sample();time.sleep(3);before=sample()
 (execution/"ENVIRONMENT_BEFORE.json").write_text(json.dumps({"first":first,"admission":before},indent=2)+"\n")
 assert before["pressure"]==1 and before["memoryFreePercentage"]*17179869184//100>5*1024**3
 assert before["diskFreeBytes"]>4*1024**3+512*1024**2
 assert before["swapUsedBytes"]<=first["swapUsedBytes"] and before["swapouts"]<=first["swapouts"]
 processes=command(["ps","-axo","pid=,ppid=,pgid=,rss=,etime=,args="])
 scoped=[line for line in processes["stdout"].splitlines() if str(root) in line and int(line.split()[0])!=os.getpid()]
 assert not scoped,scoped
 versions={"xcode":command(["/usr/bin/xcodebuild","-version"]),"swift":command(["/usr/bin/xcrun","swift","--version"])}
 record["toolchain"]=versions
 (execution/"BUILD_COMMANDS.json").write_text(json.dumps(record,indent=2)+"\n")
 base_allocated=allocated();peak=base_allocated;start=clock()
 with (execution/"build-test.log").open("wb") as log:
  p=subprocess.Popen(cmd,cwd=harness,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  record.update({"pid":p.pid,"pgid":p.pid,"nativeStartedUTC":utc(),"startCLOCK_MONOTONIC":start,"deadlineCLOCK_MONOTONIC":start+120})
  (execution/"RUNNING.json").write_text(json.dumps(record,indent=2)+"\n")
  timer=threading.Timer(120,stop_owned,args=("independent_timer_120s",));timer.daemon=True;timer.start()
  while p.poll() is None:
   peak=max(peak,allocated())
   if clock()-start>120:stop_owned("elapsed_guard_120s");break
   if peak-base_allocated>512*1024**2:stop_owned("allocated_growth_guard_512MiB");break
   if shutil.disk_usage(root).free<4*1024**3:stop_owned("OS_peer_disk_margin");break
   time.sleep(0.4)
  p.wait(timeout=3)
 record["status"]="COMMAND_EXIT_0" if p.returncode==0 and not reasons else "COMMAND_FAILED"
except BaseException as e:
 record["status"]="BLOCKED_OR_FAILED";record["error"]={"type":type(e).__name__,"message":str(e)}
finally:
 if timer is not None:timer.cancel()
 if p is not None and p.poll() is None:
  try:stop_owned("finally_owned_cleanup")
  except BaseException as e:record["cleanupError"]={"type":type(e).__name__,"message":str(e)}
 record.update({"finishedUTC":utc(),"seconds":clock()-start,"exitCode":p.returncode if p else None,
  "signals":signals,"guardReasons":reasons,"baseAllocatedBytes":base_allocated,
  "peakAllocatedBytes":max(peak,allocated()),"rusageChildrenMaxRSSNativeBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss})
 if p is not None:
  record["ownedGroup"]=group_state(p.pid)
  if record["ownedGroup"]["state"]!="ABSENT_ESRCH":record["status"]="BLOCKED_OR_FAILED"
 try:verify_sources();record["sourceAndHarnessUnchanged"]=True
 except BaseException as e:record["sourceAndHarnessUnchanged"]=False;record["integrityError"]=str(e);record["status"]="BLOCKED_OR_FAILED"
 try:(execution/"ENVIRONMENT_AFTER.json").write_text(json.dumps(sample(),indent=2)+"\n")
 except BaseException as e:record["environmentAfterError"]=str(e);record["status"]="BLOCKED_OR_FAILED"
 (execution/"RESULT.json").write_text(json.dumps(record,indent=2)+"\n")
 print(json.dumps(record))
