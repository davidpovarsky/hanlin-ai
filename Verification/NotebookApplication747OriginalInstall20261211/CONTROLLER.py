#!/usr/bin/env python3
"""Continue the owned original Application473 installation at published747.
Same original f871 custody and install240/check60/whole360; no new clone/build.
"""
from pathlib import Path
import datetime,fcntl,hashlib,importlib.util,json,os,shutil,sys,time,traceback,subprocess
ROOT=Path("/Users/m1/builds/notebook-hanlin-application473-5d1c1ec6")
OLD=ROOT/"original-install-inputs"
INPUT=ROOT/"original-application747-continuation-01"
EV=ROOT/"original-application747-install-02"
EV.mkdir(exist_ok=False)
(EV/"CONTROLLER.py").write_bytes(Path(__file__).read_bytes())
control=OLD/"original-control-f871/run_union10_native_host.py"
assert hashlib.sha256(control.read_bytes()).hexdigest()=="f8714617ac9e4a61a58756ec0be7191b254c72afbe2f6f1cac3a7ccce793eb68"
spec=importlib.util.spec_from_file_location("original_f871_application_install",control)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
started=time.monotonic();whole=360
m.EV=EV;m.PHASE="original-application747-install";m.WHOLE_DEADLINE=started+whole
BASE="473cefe69f2561db3cbec8585e8bb23cda7dc61d"
REV="7473538ac5e008fd27733f6f429af2d1cc3582c3"
result=dict(state="FAIL",startedAt=m.utc(),sourceRevision=REV,baseRevision=BASE,
 controllerPID=os.getpid(),wholeSeconds=whole,originalInstallerRevision="9a50fd6ccb2f676e07d56e51a50d6d7b18a241e7",
 originalCustodySHA256=m.sha(control),productBuildInvoked=False,nativeTestsInvoked=False,
 swiftManifestEvaluation=True,commands=[])
lock=None
def invoke(command,phase,limit):
    remaining=whole-(time.monotonic()-started)-25
    assert remaining>0,"Whole original installation custody budget exhausted"
    code,closure=m.run_owned(command,ROOT,m.ENV,timeout=min(limit,remaining),phase=phase)
    result["commands"].append(dict(phase=phase,command=command,exitCode=code,closure=closure))
    assert code==0,(phase,code)
    return (EV/(phase+".log")).read_text()
try:
    assert os.getuid()==501 and os.uname().nodename=="109bcd84-6a7a-475f-9c53-0cf427912d04"
    owner=json.loads((ROOT/"STAGING-OWNER.json").read_text())
    assert owner["agentID"]=="agent-0e80c0871bea4a80bdf397acc3a9c03c" and owner["source"]==BASE
    assert m.sha(ROOT/"STAGING-OWNER.json")=="9a88f4ff420b9e25f8b1bd8b0da66d4ae8c9c56c391a480dddd0ae06fe3aec16"
    assert m.sha(ROOT/"STAGING-VERIFIED.json")=="9b325fc425066de10afa5223a44fba5f93a0266cd5947c50fca92f4a385e1b6f"
    previous=ROOT/"original-application-install-01"
    assert m.sha(previous/"RESULT.json")=="5d690f73506ca2b056cd71e278c2f6d6732722c73bf69fa2ac2b413b6930b1bc"
    assert m.sha(previous/"PHYSICAL-INDEPENDENT-01.json")=="eea43d02edc776f93b79cf2b0ed3957528be090c3fadc0ae4496e172e5493b12"
    previous_full=json.loads((previous/"PHYSICAL-INDEPENDENT-01.json").read_text())
    assert previous_full["status"]=="PHYSICALLY_CLOSED" and previous_full["futureAllocation"] is None
    assert previous_full["allOriginalSubprocessGroupsClosed"] and previous_full["ownRootOperationLockAcquiredAndReleasedNormally"]
    headers=json.loads((OLD/"original-control-f871/EXPECTED-HEADERS.json").read_text())
    sdkheaders=Path("/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk").resolve(strict=True)
    assert {name:m.sha(sdkheaders/name) for name in headers}==headers
    m.save("CONTROLLER-IDENTITY.json",m.process_identity(os.getpid()))
    assert m.sha(INPUT/"ORIGINAL-INSTALL-DISK-LIFETIMES.json")=="743dc1a397eec41e0d63a751e320b9d7b3e30ddcf4d2d794e3465812b8783579"
    ledger=json.loads((INPUT/"ORIGINAL-INSTALL-DISK-LIFETIMES.json").read_text())
    staged=json.loads((INPUT/"STAGING-VERIFIED.json").read_text())
    assert staged["state"]=="STAGED_EXACT_APPLICATION747_INPUTS"
    join=json.loads((INPUT/"CURRENT-PEER-JOIN.json").read_text())
    assert join["host"]==os.uname().nodename and 0<=time.time()-join["observedEpoch"]<=300
    assert join["heavyOperations"]==[],"Current heavy peer requires explicit new join"
    peer_ram=float(join["actualRAMGiB"]);peer_disk=float(join["actualNEWGiB"])
    assert peer_ram>=0 and peer_disk>=0
    memory=m.memory_state();free=shutil.disk_usage("/System/Volumes/Data").free
    effective_ram=max(6,1+2.5+.5+peer_ram)
    effective_disk=max(0,ledger["allocationNewDiskBytes"]-staged["newAllocatedBytes"])/m.GIB+4+.5+peer_disk
    admission=dict(at=m.utc(),memory=memory,freeBytes=free,ownRAMGiB=1,
      ownTotalNewDiskGiB=2.125,alreadyStagedAllocatedBytes=staged["newAllocatedBytes"],
      ownRemainingNewDiskBytes=max(0,ledger["allocationNewDiskBytes"]-staged["newAllocatedBytes"]),
      actualPeerJoin=join,ordinaryRAMGiB=.5,ordinaryNewDiskGiB=.5,osRAMGiB=2.5,osDiskGiB=4,
      originalMetadataRAMFloorGiB=6,effectiveRAMFloorGiB=effective_ram,effectiveDiskFloorGiB=effective_disk,
      originalDiskLifetimeLedgerSHA256=m.sha(INPUT/"ORIGINAL-INSTALL-DISK-LIFETIMES.json"),
      originalDeadlinesUnchanged=True,productAssertionsUnchanged=True)
    m.save("RESOURCE-ADMISSION.json",admission);result["admission"]=admission
    assert memory["pressureLevel"]!=4 and memory["availableEstimateBytes"]>=effective_ram*m.GIB,"Original metadata RAM floor plus actual peers"
    assert free>=effective_disk*m.GIB,"Complete original source-derived NEW with original four-GiB OS margin"
    process_rows=invoke(["/bin/ps","-axo","pid,ppid,pgid,comm"],"current-process-census",10)
    heavy=[]
    for row in process_rows.splitlines()[1:]:
        fields=row.strip().split(None,3)
        if len(fields)==4 and Path(fields[3]).name in ("xcodebuild","swift-frontend","clang","clang++","simctl","rsync","scp"):
            heavy.append(row)
    assert not heavy,("Unjoined active heavy operation",heavy)
    lock=(ROOT/"operation.lock").open("a+");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    inputs=json.loads((INPUT/"INPUTS.json").read_text())
    for name,item in inputs["files"].items():
        p=INPUT/name;assert p.stat().st_size==item["bytes"] and m.sha(p)==item["sha256"],name
    assert m.sha(OLD/"INPUTS.json")=="cf60b8787b71b59c83448b81b3449ef2a23b2d8ffdf0a9ec63f594cbca3bd342"
    cache=ROOT/"canonical473.git";sdk=ROOT/"Vendor/HanlinSDK"
    assert cache.is_dir() and sdk.is_dir() and not (cache/"objects/info/alternates").exists()
    assert invoke(["/usr/bin/git","-C",str(sdk),"rev-parse","HEAD"],"existing-owned-head",10).strip()==BASE
    assert m.sha(sdk/".hanlin-sdk/installation.json")=="057a662146a5bfcd82a482479581a46f1fec7031c0c718199b8c03d5e0df3279"
    assert not (sdk/".hanlin-sdk/native-artifacts-installed.json").exists()
    for name in ("native-proof-objects.pack","CURRENT747-DELTA.pack"):
        pack=INPUT/name
        script="import subprocess\nfrom pathlib import Path\nwith Path("+repr(str(pack))+").open('rb') as stream:\n subprocess.run(['/usr/bin/git','--git-dir',"+repr(str(cache))+",'index-pack','--stdin'],stdin=stream,check=True)\n"
        imported_output=invoke(["/opt/homebrew/bin/python3.12","-c",script],"import-"+name.replace(".pack",""),30)
        if name=="native-proof-objects.pack":
            object_id=imported_output.strip().split()[-1]
            assert len(object_id)==40 and all(c in "0123456789abcdef" for c in object_id)
            imported_pack=cache/"objects/pack"/("pack-"+object_id+".pack")
            expected="d4400a5cc931e7e58e7f92e0c2469d977d6dbbd9873051459dc73a4f9cc387b0"
            assert imported_pack.stat().st_size==pack.stat().st_size==123166559
            assert m.sha(imported_pack)==m.sha(pack)==expected
            pack.unlink()
            assert not pack.exists() and m.sha(imported_pack)==expected
            m.save("ORIGINAL-PROOF-TRANSFER-RETIREMENT.json",dict(at=m.utc(),state="EXACT_OWN_REDUNDANT_INPUT_RETIRED_AFTER_VERIFIED_IMPORT",retiredPath=str(pack),retiredBytes=123166559,retainedCanonicalPack=str(imported_pack),sha256=expected,sourceStillRetainedOnGCP=True,nativeInstallationStarted=False))
    assert invoke(["/usr/bin/git","--git-dir",str(cache),"cat-file","-t",REV],"current-published-commit",10).strip()=="commit"
    installer=INPUT/"installer-source-747/Scripts/SDK/install.py"
    command=["/opt/homebrew/bin/python3.12",str(installer),"--host-root",str(ROOT),
      "--lock",str(INPUT/"HanlinSDK.lock.json"),"--destination","Vendor/HanlinSDK",
      "--cache",str(ROOT/"native-cache"),"--source-cache",str(cache)]
    installed=json.loads(invoke(command,"install-original",240))
    check=json.loads(invoke(["/opt/homebrew/bin/python3.12",str(installer),"--host-root",str(ROOT),
      "--lock",str(INPUT/"HanlinSDK.lock.json"),"--destination","Vendor/HanlinSDK","--check"],"check-original",60))
    assert installed==check and check["state"]=="installed" and check["revision"]==REV
    selected=json.loads((INPUT/"HanlinSDK.lock.json").read_text())["products"]
    assert check["products"]==selected and len(selected)==11 and "HanlinApplication" in selected
    assert "AI_Hanlin" in check["targetOwners"] and check["binaryTargets"] and check["managedNativeTargets"]
    manifest=json.loads((sdk/"docs/agent-sdk/unified-package-manifest.json").read_text())
    assert manifest["applicationModule"]=="AI_Hanlin" and manifest["applicationSourceCount"]>0
    assert manifest["selectedProducts"]==selected
    original_sources=json.loads((OLD/"SOURCE-VERIFIED.json").read_text())
    checked=[]
    for row in original_sources["records"]:
        if row["path"].startswith("AI_HLY/") and row["path"].endswith(".swift"):
            p=sdk/row["path"];assert p.is_file(),row["path"]
            assert m.sha(p)==row["sha256"],row["path"]
            checked.append(row["path"])
    expected_application=[p for p in checked if Path(p).name!="AI_HLY.swift" and p!="AI_HLY/Downstream/RuntimeCore/Node/Package.swift"]
    assert len(expected_application)==manifest["applicationSourceCount"]
    m.save("APPLICATION-SOURCE-IDENTITY.json",dict(source=REV,base=BASE,paths=checked,canonicalExact=True))
    assert staged["freeBeforeBytes"]-shutil.disk_usage("/System/Volumes/Data").free<(2.125+.5+peer_disk)*m.GIB,"Declared complete disk growth exceeded"
    assert time.monotonic()-started<whole,"Original whole installation budget exceeded"
    result.update(state="PASS_ORIGINAL_APPLICATION_INSTALL_CHECK",products=selected,
      selectedTargets=len(check["targetOwners"]),applicationSourceCount=manifest["applicationSourceCount"],
      binaryTargets=check["binaryTargets"],managedNativeTargets=check["managedNativeTargets"],
      filesystemPackages=check["filesystemPackages"],sourcePaths=check["sourcePaths"],
      manifestSHA256=m.sha(sdk/"Package.swift"),generatedManifestSHA256=m.sha(sdk/"docs/agent-sdk/unified-package-manifest.json"),
      installationSHA256=m.sha(sdk/".hanlin-sdk/installation.json"),
      nativeInstallationSHA256=m.sha(sdk/".hanlin-sdk/native-artifacts-installed.json"),
      applicationSourcesSHA256=m.sha(EV/"APPLICATION-SOURCE-IDENTITY.json"),
      freeAfterBytes=shutil.disk_usage("/System/Volumes/Data").free,
      originalCurrentRuntimeSourceValidation="PASSED_BY_ORIGINAL_INSTALL_AND_CHECK",
      factory10="NOT_RUN",crossApp20="NOT_RUN",consumerRepinned=False)
except BaseException as error:
    result.update(error=repr(error),traceback=traceback.format_exc())
finally:
    if lock is not None:
        fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
    result.update(finishedAt=m.utc(),seconds=time.monotonic()-started,physicalClosure="INDEPENDENT_VERIFICATION_REQUIRED")
    m.save("RESULT.json",result);print(json.dumps(result,default=str),flush=True)
raise SystemExit(0 if result["state"]=="PASS_ORIGINAL_APPLICATION_INSTALL_CHECK" else 1)
