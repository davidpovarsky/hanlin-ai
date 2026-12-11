from pathlib import Path
import json,os,time,subprocess,hashlib,fcntl,datetime
ROOT=Path("/Users/m1/builds/notebook-hanlin-application473-5d1c1ec6")
EV=ROOT/"original-application747-install-02"
result=json.loads((EV/"RESULT.json").read_text())
assert hashlib.sha256((EV/"CONTROLLER.py").read_bytes()).hexdigest()=="d0a0de80a98a23f76673c89836a671e74577791c08dc96097cdbddcdf3ca56c0"
assert not (EV/"PHYSICAL-INDEPENDENT-01.json").exists()
known={result["controllerPID"]}
controller_identity=json.loads((EV/'CONTROLLER-IDENTITY.json').read_text())
groups={controller_identity['pgid']} if controller_identity['pid']==controller_identity['pgid'] and controller_identity['pgid']>1 else set()
for c in result["commands"]:
    close=c["closure"]
    if close.get("pid"):known.add(close["pid"])
    ident=close.get("identity")
    if ident and ident["pid"]==ident["pgid"] and ident["pgid"]>1:groups.add(ident["pgid"])
    assert close["childReaped"] and close["ownedGroupClosed"],c["phase"]
samples=[]
for _ in range(2):
    rows=[]
    for line in subprocess.check_output(["/bin/ps","-axo","pid=,pgid="],text=True,timeout=10).splitlines():
        x=line.split()
        if len(x)==2 and (int(x[0]) in known or int(x[1]) in groups):rows.append([int(x[0]),int(x[1])])
    samples.append({"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"matches":rows,"allKnownPIDsAndPrivateGroupsAbsent":not rows})
    assert not rows,rows
    time.sleep(.5)
with (ROOT/"operation.lock").open("a+") as lock:
    fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    fcntl.flock(lock,fcntl.LOCK_UN)
sdk=ROOT/"Vendor/HanlinSDK"
head=subprocess.check_output(["/usr/bin/git","-C",str(sdk),"rev-parse","HEAD"],text=True,timeout=10).strip()
assert head in (result["baseRevision"],result["sourceRevision"])
receipt=sdk/".hanlin-sdk/installation.json"
installation=json.loads(receipt.read_text())
hashes={n:hashlib.sha256((sdk/n).read_bytes()).hexdigest() for n in ("Package.swift","docs/agent-sdk/unified-package-manifest.json",".hanlin-sdk/installation.json") if (sdk/n).exists()}
native=sdk/".hanlin-sdk/native-artifacts-installed.json"
native_paths={}
if native.exists():
    hashes[".hanlin-sdk/native-artifacts-installed.json"]=hashlib.sha256(native.read_bytes()).hexdigest()
    nr=json.loads(native.read_text());native_paths={n:(sdk/n).exists() for n in nr.get("paths",{})}
if result["state"]=="PASS_ORIGINAL_APPLICATION_INSTALL_CHECK":
    assert head==result["sourceRevision"]
    assert installation["state"]=="installed"
    assert hashes[".hanlin-sdk/installation.json"]==result["installationSHA256"]
    assert hashes[".hanlin-sdk/native-artifacts-installed.json"]==result["nativeInstallationSHA256"]
    assert hashes["Package.swift"]==result["manifestSHA256"]
    assert hashes["docs/agent-sdk/unified-package-manifest.json"]==result["generatedManifestSHA256"]
    assert native_paths and all(native_paths.values())
assert hashlib.sha256((ROOT/"STAGING-OWNER.json").read_bytes()).hexdigest()=="9a88f4ff420b9e25f8b1bd8b0da66d4ae8c9c56c391a480dddd0ae06fe3aec16"
assert hashlib.sha256((ROOT/"STAGING-VERIFIED.json").read_bytes()).hexdigest()=="9b325fc425066de10afa5223a44fba5f93a0266cd5947c50fca92f4a385e1b6f"
import shutil
full={"status":"PHYSICALLY_CLOSED","at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
"resultState":result["state"],"resultSHA256":hashlib.sha256((EV/"RESULT.json").read_bytes()).hexdigest(),
"controllerSHA256":"d0a0de80a98a23f76673c89836a671e74577791c08dc96097cdbddcdf3ca56c0",
"knownPIDs":sorted(known),"knownPrivateGroups":sorted(groups),"samples":samples,
"ownRootOperationLockAcquiredAndReleasedNormally":True,"allOriginalSubprocessGroupsClosed":True,
"sourceCacheAndSDKPreserved":True,"sourceRevision":head,"installationState":installation["state"],
"retainedHashes":hashes,"nativePathsExist":native_paths,"signals":[],
"returnedRAMGiB":1,"returnedNEWPlanningGiB":2.125,"futureAllocation":None,
"freeBytes":shutil.disk_usage("/System/Volumes/Data").free,
"productBuildInvoked":False,"nativeTestsInvoked":False}
path=EV/"PHYSICAL-INDEPENDENT-01.json"
path.write_text(json.dumps(full,indent=2)+"\n")
print(json.dumps({"result":full,"fullSHA256":hashlib.sha256(path.read_bytes()).hexdigest()}))
