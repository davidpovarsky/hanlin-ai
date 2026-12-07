import pathlib,json,hashlib,subprocess,os,time,signal,sys,re
base=pathlib.Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-share-current-95dfb600-attempt01")
env=dict(os.environ,DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer")
a=json.loads(sys.argv[1]);assert a.get("coordinationEvidence")
lab=base/"itorah-source/Examples/ActionsLab";test=lab/"HanlinShareSystemTests/HanlinShareSystemTests.swift"
planned=base/"UI-HARNESS-SOURCE03.swift"
oldSHA="d5336055fe9f6f6959e6027b8f5cc358bfa8aca9211ed8ac2f0d9b6e7abbb94e"
newSHA="0cb68d313705c8d4adb2889553576abddd61a950537d02b3e478e1644438a633"
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def command(args,timeout=10):
 r=subprocess.run(args,capture_output=True,text=True,timeout=timeout)
 return {"code":r.returncode,"out":r.stdout,"err":r.stderr}
def memory():
 vm=command(["vm_stat"]);vmtext=vm["out"]
 page=int(re.search(r"page size of (\d+) bytes",vmtext).group(1))
 stats={}
 for name,value in re.findall(r'^"?([^":\n]+)"?:\s+(\d+)\.',vmtext,re.M):stats[name.strip()]=int(value)
 pressure=command(["sysctl","-n","kern.memorystatus_vm_pressure_level"])
 swap=command(["sysctl","vm.swapusage"])
 used=float(re.search(r"used = ([0-9.]+)M",swap["out"]).group(1))*1024**2
 disk=command(["df","-k","/System/Volumes/Data"]);free=int(disk["out"].splitlines()[-1].split()[3])*1024
 reclaim=(stats.get("Pages free",0)+stats.get("Pages speculative",0)+min(stats.get("Pages inactive",0),stats.get("File-backed pages",0)))*page
 return {"at":time.time(),"pageBytes":page,"vm":stats,"pressureLevel":int(pressure["out"].strip()),"swapUsedBytes":used,
 "reclaimableBytesConservative":reclaim,"freeBytes":free,"memoryPressure":command(["memory_pressure","-Q"])["out"]}
controller=base/"UI-ALLOW-CONTROLLER02-MEASURED.py";assert not controller.exists()
controller.write_text(pathlib.Path(__file__).read_text())
assert sha(test)==oldSHA and sha(planned)==newSHA
source=json.loads((base/"PREPARATION.json").read_text())["sourceHashes"]
assert len(source)==535 and all(sha(base/"hanlin-source"/rel)==h for rel,h in source.items())
proc=command(["pgrep","-x","xcodebuild"]);pids=proc["out"].split()
active=command(["ps","-p",",".join(pids),"-o","pid=,ppid=,pgid=,%cpu=,rss=,etime=,args="]) if pids else {"code":1,"out":"","err":""}
assert active["code"] in [0,1]
scopeCollision=any(str(base) in line for line in active["out"].splitlines())
before=memory();time.sleep(3);current=memory()
budgets={"incrementalRSSBytes":768*1024**2,"concurrentRSSGrowthBytes":384*1024**2,"OSMemoryMarginBytes":384*1024**2,
 "incrementalDiskBytes":1024**3,"concurrentDiskGrowthBytes":2*1024**3,"OSDiskMarginBytes":8*1024**3,
 "basis":"Estimate, not historical own-RSS measurement: one changed19,972-byte XCTest file against warm actual final UI cache. Previous whole UI build83.701s/296 compile entries; no product source changes. APFS preserves258,218,458 logical product bytes without full copy. Record actual RSS/compiles now."}
growth={"swapUsedBytes":current["swapUsedBytes"]-before["swapUsedBytes"],
 "swapoutPages":current["vm"].get("Swapouts",0)-before["vm"].get("Swapouts",0),
 "pageoutPages":current["vm"].get("Pageouts",0)-before["vm"].get("Pageouts",0)}
requiredMemory=sum(budgets[k] for k in ["incrementalRSSBytes","concurrentRSSGrowthBytes","OSMemoryMarginBytes"])
requiredDisk=sum(budgets[k] for k in ["incrementalDiskBytes","concurrentDiskGrowthBytes","OSDiskMarginBytes"])
admitted=not scopeCollision and current["pressureLevel"] in [1,2] and max(growth.values())<=0 and current["reclaimableBytesConservative"]>=requiredMemory and current["freeBytes"]>=requiredDisk
admission={"at":time.time(),"owner":"/root/miniapps_share","coordinationEvidence":a["coordinationEvidence"],"policy":"Measured incremental demand, stable swap, no critical pressure, independent scope; no job-count/CPU-idle gate",
 "processes":active,"scopeCollision":scopeCollision,"before":before,"current":current,"growth":growth,"budgets":budgets,
 "requiredMemoryBytes":requiredMemory,"requiredDiskBytes":requiredDisk,"admitted":admitted,"jobs":1,"capSeconds":180}
admissionPath=base/"UI-ALLOW-ADMISSION02-MEASURED.json";assert not admissionPath.exists();admissionPath.write_text(json.dumps(admission,indent=2))
assert admitted,{"receipt":str(admissionPath),"admitted":False,"scopeCollision":scopeCollision,"growth":growth,"reclaimable":current["reclaimableBytesConservative"],"requiredMemory":requiredMemory,"pressure":current["pressureLevel"],"freeBytes":current["freeBytes"]}
run=base/"diagnostic-ui-build02";run.mkdir();(run/"runner.py").write_text(pathlib.Path(__file__).read_text())
products=base/"xcode-derived/Build/Products/Debug-iphonesimulator"
frozen=base/"ui-harness-03-baseline-products";frozen.mkdir()
previous={str(p.relative_to(products)):sha(p) for name in ["ActionsLab.app","HanlinShareSystemTests-Runner.app"] for p in (products/name).rglob("*") if p.is_file()}
for name in ["ActionsLab.app","HanlinShareSystemTests-Runner.app"]:
 r=command(["/bin/cp","-cRp",str(products/name),str(frozen)],timeout=45);assert r["code"]==0,r
assert all(sha(frozen/rel)==h for rel,h in previous.items())
(frozen/"TEST-SOURCE.swift").write_bytes(test.read_bytes())
(frozen/"MANIFEST.json").write_text(json.dumps({"sourceCut":"95dfb60041f3e8ea913c2dfa39a5515104068cce","testSHA256":oldSHA,"files":previous},indent=2))
test.write_bytes(planned.read_bytes())
(base/"UI-HARNESS-AMENDMENT03.json").write_text(json.dumps({"sourceCut":"95dfb60041f3e8ea913c2dfa39a5515104068cce","oldSHA256":oldSHA,"newSHA256":newSHA,
 "scope":"Add SpringBoard to existing diagnostic driver's permittedApps for actual observed system Allow only","sourceInputsUnchanged":535,"oldProductsFrozen":str(frozen),"createdAt":time.time()},indent=2))
args=["xcodebuild","build-for-testing","-project",str(lab/"iTorahActionsLab.xcodeproj"),"-scheme","HanlinShareSystemLab","-destination","generic/platform=iOS Simulator",
 "-derivedDataPath",str(base/"xcode-derived"),"-resultBundlePath",str(run/"Build.xcresult"),"-parallelizeTargets","-jobs","1",
 "-only-testing:HanlinShareSystemTests/HanlinShareSystemTests/testOperateObservedSignedShortcutRoute",
 "CODE_SIGNING_ALLOWED=YES","CODE_SIGN_IDENTITY=-","CODE_SIGNING_REQUIRED=NO","DEVELOPMENT_TEAM=","ONLY_ACTIVE_ARCH=YES","ARCHS=arm64"]
started=time.time();samples=[];reason=None;timed=False
with (run/"build.log").open("w") as log:
 p=subprocess.Popen(args,cwd=lab,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
 (run/"RUNNING.json").write_text(json.dumps({"owner":"/root/miniapps_share","pid":p.pid,"pgid":p.pid,"args":args,"startedAt":started,"capSeconds":180}))
 while True:
  try:code=p.wait(timeout=5);break
  except subprocess.TimeoutExpired:
   now=memory()
   rows=command(["ps","-axo","pid=,ppid=,pgid=,rss="])
   groupRSS=sum(int(v.split()[3]) for v in rows["out"].splitlines() if len(v.split())==4 and int(v.split()[2])==p.pid)*1024
   now["ownedProcessGroupRSSBytesLowerBound"]=groupRSS;samples.append(now)
   (run/"RESOURCE-SAMPLES.json").write_text(json.dumps(samples,indent=2))
   if time.time()-started>=180:reason="original180s time budget";timed=True
   elif now["pressureLevel"]>=4:reason="critical memory pressure"
   elif now["swapUsedBytes"]>current["swapUsedBytes"] or now["vm"].get("Swapouts",0)>current["vm"].get("Swapouts",0):reason="observed swap growth during own phase"
   elif now["freeBytes"]<budgets["OSDiskMarginBytes"]:reason="OS disk margin exhausted"
   if reason:
    os.killpg(p.pid,signal.SIGTERM)
    try:code=p.wait(timeout=8)
    except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);code=p.wait(timeout=8)
    break
lines=(run/"build.log").read_text(errors="replace").splitlines()
record={"code":code,"timeout":timed,"stopReason":reason,"seconds":time.time()-started,"sourceCut":"95dfb60041f3e8ea913c2dfa39a5515104068cce",
 "testSHA256":sha(test),"sourceUnchanged":all(sha(base/"hanlin-source"/rel)==h for rel,h in source.items()),
 "priorProductsFrozen":all(sha(frozen/rel)==h for rel,h in previous.items()),
 "productionAppUnchanged":all(sha(products/rel)==h for rel,h in previous.items() if rel.startswith("ActionsLab.app/")),
 "sourceCompileLines":[line[:500] for line in lines if line.startswith("SwiftCompile ")],"errors":[line[:1000] for line in lines if "error:" in line][-20:],"tail":lines[-12:],
 "resourceSamples":len(samples),"maxObservedOwnedGroupRSSBytesLowerBound":max([s["ownedProcessGroupRSSBytesLowerBound"] for s in samples] or [0])}
(run/"RESULT.json").write_text(json.dumps(record,indent=2));print(json.dumps(record))
