import os,sys
if sys.version_info < (3,10):
    os.execv("/opt/homebrew/bin/python3.12", ["/opt/homebrew/bin/python3.12", __file__])
from pathlib import Path
import datetime,fcntl,hashlib,importlib.util,json,re,shutil,stat,subprocess,tarfile,time,traceback
ROOT=Path("/Users/m1/builds/notebook-hanlin-app9ab-5d1c1ec6")
EV=ROOT/"union-profile-9ab-01"
EV.mkdir(exist_ok=False)
(EV/"CONTROLLER.py").write_bytes(Path(__file__).read_bytes())
started=time.monotonic();whole=180
control=ROOT/"original-control-f871/run_union10_native_host.py"
assert hashlib.sha256(control.read_bytes()).hexdigest()=="f8714617ac9e4a61a58756ec0be7191b254c72afbe2f6f1cac3a7ccce793eb68"
spec=importlib.util.spec_from_file_location("original_f871_installer_custody",control)
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
module.EV=EV;module.PHASE="original-union10-install";module.WHOLE_DEADLINE=started+whole
result=dict(state="FAIL",startedAt=module.utc(),controllerPID=os.getpid(),wholeSeconds=whole,sourceRevision="9ab2e541f0b1ceba0e49608c790949515b65a5d6",originalInstallerRevision="9ab2e541f0b1ceba0e49608c790949515b65a5d6",originalCustodySHA256=module.sha(control),nativeTestsInvoked=False,compilerBuildInvoked=False,sourceProfileOnly=True,commands=[])
lock=None;protected=[]
def save(name,value):
    module.save(name,value)
def invoke(command,phase,limit):
    remaining=whole-(time.monotonic()-started)-25
    assert remaining>0,"Original whole metadata budget exhausted"
    code,closure=module.run_owned(command,ROOT,module.ENV,timeout=min(limit,remaining),phase=phase)
    result["commands"].append(dict(phase=phase,command=command,exitCode=code,closure=closure))
    assert code==0,(phase,code)
    return (EV/(phase+".log")).read_text()
try:
    assert os.getuid()==501 and os.uname().nodename=="b9c3396a-d75c-4700-870e-9cb7387c97ae"
    owner=json.loads((ROOT/"STAGING-OWNER.json").read_text())
    assert owner["agentID"]=="agent-12ad56289a0a4cf98defcf62e1a38c4e" and owner["source"]==result["sourceRevision"]
    headers=json.loads((ROOT/"original-control-f871/EXPECTED-HEADERS.json").read_text())
    sdkheaders=Path("/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk").resolve(strict=True)
    actualheaders={name:module.sha(sdkheaders/name) for name in headers}
    assert actualheaders==headers,"Previously qualified public identity headers differ"
    save("CONTROLLER-IDENTITY.json",module.process_identity(os.getpid()))
    memory=module.memory_state();free=shutil.disk_usage("/System/Volumes/Data").free
    peers=json.loads((ROOT/"CURRENT-PEERS.json").read_text())
    assert peers["agentID"]=="agent-12ad56289a0a4cf98defcf62e1a38c4e" and peers["host"]=="Mac2"
    assert peers["scope"]=="original-sdk9ab-install" and time.time()<=peers["startByEpoch"]
    other_ram=peers["otherRAMBytes"];other_new=peers["otherNEWBytes"]
    assert type(other_ram) is int and type(other_new) is int and other_ram>=0 and other_new>=0
    required_ram=max(6*module.GIB,int((.75+2.5+.5)*module.GIB)+other_ram)
    required_disk=int((.25+.5+6)*module.GIB)+other_new
    admission=dict(at=module.utc(),memory=memory,freeBytes=free,ownRAMGiB=.75,ownNewDiskGiB=.25,
      joinedCurrentPeers=peers,ordinaryRAMGiB=.5,ordinaryNewDiskGiB=.5,
      osRAMGiB=2.5,originalOSDiskGiB=2,coordinatedOSDiskGiB=6,originalRAMFloorGiB=6,
      requiredRAMBytes=required_ram,requiredDiskBytes=required_disk,actualBuildOrNativeHold=False,headerBinding=actualheaders)
    assert memory["pressureLevel"]!=4 and memory["availableEstimateBytes"]>=required_ram,"Original six-GiB metadata RAM guard and actual joined peers"
    assert free>=required_disk,"Fresh complete disk join"
    save("RESOURCE-ADMISSION.json",admission);result["admission"]=admission
    lock=(ROOT/"operation.lock").open("a+");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    packet=ROOT/"ORIGINAL-SDK9AB-SOURCE.tar.gz"
    assert module.sha(packet)=="c4d6c80e6c6dfafdc8cd58c4bea56a990e15d0fdd8c694349cac49fe0155acd2"
    staging=json.loads((ROOT/"SOURCE-STAGING.json").read_text())
    assert staging["state"]=="PASS_ORIGINAL_SOURCE_STAGING" and staging["sourceRevision"]==result["sourceRevision"]
    assert staging["packetSHA256"]=="c4d6c80e6c6dfafdc8cd58c4bea56a990e15d0fdd8c694349cac49fe0155acd2"
    assert staging["freshOwnedRoot"]==str(ROOT) and staging["priorDestinationAbsent"] is True
    installer=ROOT/"installer-source-783e/Scripts/SDK/install.py"
    assert module.sha(installer)=="783e10837e4203056b0505104fae75d2debb77fc793ae4a538a419bb6a321076"
    sourcecache=ROOT/"canonical-9ab.git"
    assert not (sourcecache/"objects/info/alternates").exists()
    sdk=ROOT/"Vendor/HanlinSDK"
    assert not sdk.exists(),"Preserve any existing SDK source"
    invoke(["/usr/bin/git","--git-dir",str(sourcecache),"worktree","add","--detach","--no-checkout",str(sdk),result["sourceRevision"]],"create-owned-canonical-worktree",15)
    invoke(["/opt/homebrew/bin/python3.12","-c","from pathlib import Path\nimport importlib.util\noriginal_path=Path(\"/Users/m1/builds/notebook-hanlin-app9ab-5d1c1ec6/installer-source-783e/Scripts/SDK/install.py\")\nspec=importlib.util.spec_from_file_location(\"original6315_source_preparation\",original_path)\noriginal=importlib.util.module_from_spec(spec);spec.loader.exec_module(original)\nsdk=Path(\"/Users/m1/builds/notebook-hanlin-app9ab-5d1c1ec6/Vendor/HanlinSDK\")\noriginal.sparse_checkout(sdk,original.BOOTSTRAP_PATTERNS,materialize=False)\noriginal.git(sdk,\"checkout\",\"--detach\",\"9ab2e541f0b1ceba0e49608c790949515b65a5d6\")\nassert original.git(sdk,\"status\",\"--porcelain=v1\",\"--untracked-files=normal\")==\"\"\nassert original.git(sdk,\"rev-parse\",\"HEAD\")==\"9ab2e541f0b1ceba0e49608c790949515b65a5d6\"\nprint(\"Original6315 bootstrap sparse helper: clean canonical selected9ab checkout\")\n"],"original-bootstrap-sparse-checkout",20)
    command=["/opt/homebrew/bin/python3.12",str(installer),"--host-root",str(ROOT),"--lock",str(ROOT/"HanlinSDK.lock.json"),"--source-cache",str(sourcecache)]
    install=json.loads(invoke(command,"install-original",130))
    check=json.loads(invoke(["/opt/homebrew/bin/python3.12",str(installer),"--host-root",str(ROOT),"--lock",str(ROOT/"HanlinSDK.lock.json"),"--check"],"check-original",20))
    assert install==check and check["state"]=="installed" and check["revision"]==result["sourceRevision"]
    assert check["binaryTargets"]==[] and check["managedNativeTargets"]==[] and check["filesystemPackages"]==[]
    meta=json.loads((ROOT/"CANONICAL-SELECTED-OBJECTS.json").read_text())
    assert check["products"]==meta["products"] and check["sourcePaths"]==meta["sourcePaths"] and len(check["targetOwners"])==15
    assert module.sha(sdk/"Package.swift")=="8e7b2c94dd8d4a32baaba1148bc570f028fffe23a2c866d6eba7fa97b3d6bc52"
    assert module.sha(sdk/"docs/agent-sdk/unified-package-manifest.json")=="927bedfe188e7b74e41c5ac348dbde584f477c77b58f103d32fc7d33bf7bc64f"
    inventory=[]
    for item in meta["records"]:
        if not item["selectedSource"]:continue
        path=sdk/item["path"];s=path.lstat();assert stat.S_ISREG(s.st_mode) and not path.is_symlink()
        data=path.read_bytes()
        assert hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()==item["oid"],item["path"]
        assert stat.S_IMODE(s.st_mode)==int(item["mode"][-3:],8),item["path"]
        inventory.append(dict(path=item["path"],bytes=len(data),mode=stat.S_IMODE(s.st_mode),sha256=hashlib.sha256(data).hexdigest(),gitBlob=item["oid"]))
    assert len(inventory)==736
    save("SELECTED-SOURCE-736.json",dict(revision=result["sourceRevision"],sourcePaths=check["sourcePaths"],records=inventory))
    # The only guards added are on our newly-created static selected-resource directories.
    dirs=[sdk/"Packages/HanlinPresentationSDK/Sources/HanlinChatUI/CodeFences/Resources",
          sdk/"Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI"]
    remaining=whole-(time.monotonic()-started)-25;assert remaining>0
    code,closure=module.run_owned(["/usr/sbin/lsof","-nP","-F","pn","+d",str(dirs[0]),"+d",str(dirs[1])],ROOT,module.ENV,timeout=min(8,remaining),phase="owned-static-resource-handles")
    lsof_text=(EV/"owned-static-resource-handles.log").read_text()
    result["commands"].append(dict(phase="owned-static-resource-handles",exitCode=code,closure=closure))
    assert code==1 and lsof_text=="","Current static resource handles are not qualified absent"
    for path in dirs:
        s=path.lstat();assert s.st_uid==501 and stat.S_ISDIR(s.st_mode) and not path.is_symlink()
        assert s.st_flags==0,("Unexpected initial owned resource flags",str(path),s.st_flags)
        record=dict(path=str(path),inode=s.st_ino,uid=s.st_uid,mode=stat.S_IMODE(s.st_mode),initialFlags=s.st_flags,addedFlags=stat.UF_IMMUTABLE)
        os.chflags(path,s.st_flags|stat.UF_IMMUTABLE)
        after=path.lstat();assert after.st_ino==s.st_ino and after.st_flags==stat.UF_IMMUTABLE
        protected.append(record)
    protection=dict(at=module.utc(),agentID="agent-12ad56289a0a4cf98defcf62e1a38c4e",sourceRevision=result["sourceRevision"],directories=protected,
      reason="Owned frozen original selected resources; original source/read-only compiler compatibility80d2653e; no runtime/source bytes or mode changes",
      reviewByUTC="2026-12-12T08:00:00Z",restoreOnlyAddedFlags=True,scope="Original selected9ab host preparation and next separately admitted native build")
    save("SOURCE-PROTECTION.json",protection)
    pin=dict(agentID="agent-12ad56289a0a4cf98defcf62e1a38c4e",conversationID="conv-5d1c1ec613fe40c59493eafc1452cfdb",source=result["sourceRevision"],createdAt=module.utc(),reviewByUTC="2026-12-12T08:00:00Z",reason="Original selected9ab source/cache retained for actual host preparation and next separately admitted build",activeComputeClaim=False,protectionReceipt=str(EV/"SOURCE-PROTECTION.json"))
    (ROOT/".storage-pin").write_text(json.dumps(pin,indent=2)+"\n")
    assert time.monotonic()-started<whole
    assert free-shutil.disk_usage("/System/Volumes/Data").free<(.25+.5)*module.GIB+other_new,"Declared aggregate metadata disk growth exceeded"
    result.update(state="PASS_ORIGINAL_UNION10_INSTALL_CHECK",products=check["products"],selectedTargets=15,selectedSourceFiles=736,
      manifestSHA256=module.sha(sdk/"Package.swift"),generatedManifestSHA256=module.sha(sdk/"docs/agent-sdk/unified-package-manifest.json"),
      lockSHA256=module.sha(ROOT/"HanlinSDK.lock.json"),receiptSHA256=module.sha(sdk/".hanlin-sdk/installation.json"),
      selectedSourceSHA256=module.sha(EV/"SELECTED-SOURCE-736.json"),protectionSHA256=module.sha(EV/"SOURCE-PROTECTION.json"),
      freeAfterBytes=shutil.disk_usage("/System/Volumes/Data").free,protectionReviewByUTC=protection["reviewByUTC"])
except BaseException as error:
    result.update(error=repr(error),traceback=traceback.format_exc())
    # Only our exact newly-added resource flags are reversed on failed installation.
    for record in reversed(protected):
        path=Path(record["path"]);s=path.lstat()
        if s.st_ino==record["inode"] and s.st_uid==record["uid"] and s.st_flags==record["initialFlags"]|record["addedFlags"]:
            os.chflags(path,record["initialFlags"])
finally:
    if lock is not None:
        fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
    result.update(finishedAt=module.utc(),seconds=time.monotonic()-started,physicalClosure="INDEPENDENT_VERIFICATION_REQUIRED")
    save("RESULT.json",result)
    print(json.dumps(result,default=str),flush=True)
raise SystemExit(0 if result["state"]=="PASS_ORIGINAL_UNION10_INSTALL_CHECK" else 1)
