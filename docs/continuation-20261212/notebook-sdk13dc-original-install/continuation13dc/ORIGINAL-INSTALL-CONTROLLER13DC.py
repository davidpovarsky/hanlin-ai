import os,sys
if sys.version_info < (3,10):
    os.execv("/opt/homebrew/bin/python3.12", ["/opt/homebrew/bin/python3.12", __file__])
from pathlib import Path
import datetime,fcntl,hashlib,importlib.util,json,re,shutil,stat,subprocess,tarfile,time,traceback
ROOT=Path("/Users/m1/builds/notebook-hanlin-app9ab-5d1c1ec6")
EV=ROOT/"union-profile-13dc-02"
EV.mkdir(exist_ok=False)
(EV/"CONTROLLER.py").write_bytes(Path(__file__).read_bytes())
started=time.monotonic();whole=180
control=ROOT/"original-control-f871/run_union10_native_host.py"
assert hashlib.sha256(control.read_bytes()).hexdigest()=="f8714617ac9e4a61a58756ec0be7191b254c72afbe2f6f1cac3a7ccce793eb68"
spec=importlib.util.spec_from_file_location("original_f871_installer_custody",control)
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
module.EV=EV;module.PHASE="original-union10-install";module.WHOLE_DEADLINE=started+whole
result=dict(state="FAIL",startedAt=module.utc(),controllerPID=os.getpid(),wholeSeconds=whole,sourceRevision="13dcbbf42c4d30126716c17632b8866a6dc2ccee",originalInstallerRevision="13dcbbf42c4d30126716c17632b8866a6dc2ccee",originalCustodySHA256=module.sha(control),nativeTestsInvoked=False,compilerBuildInvoked=False,sourceProfileOnly=True,commands=[])
lock=None;protected=[]

BASE_SOURCE='9ab2e541f0b1ceba0e49608c790949515b65a5d6'
PREVIOUS=ROOT/"union-profile-9ab-01"
INPUT_ARCHIVE=Path("/Users/m1/sentinelx/uploads/SDK13DC-CONTINUATION02-5d1c1ec6.tar.gz")
INPUT_SHA256='6bd42e840e2c7e13239611725715f28c3906e2db7a8275a466c2046426481885'
INPUT_BYTES=49412
INPUT_SPEC={'pack-d42ab9bbc6e3204930bca3c39af25b9dea300789.pack': {'bytes': 11239, 'mode': 292, 'sha256': 'da4323586cd59763250b64453449914bb73c3b28dc14b0a365ee52876c6e1684'}, 'pack-d42ab9bbc6e3204930bca3c39af25b9dea300789.idx': {'bytes': 1212, 'mode': 292, 'sha256': '8f1e00c05e4f046e11becef65db93f48f02c5beea802174e6b8bd91cfd7c9efc'}, 'CANONICAL-SELECTED-OBJECTS13DC.json': {'bytes': 211018, 'mode': 420, 'sha256': '982295a48b4e7f471607424a9c225b743fadd60e07be69fcb740ed9dc5a5bf2d'}, 'HanlinSDK13DC.lock.json': {'bytes': 345, 'mode': 420, 'sha256': 'a8d121e6433b11f220aa82d55b3702c72eea4f836cb0041590ce4ad14e74e4be'}, 'install-source13dc.py': {'bytes': 28012, 'mode': 493, 'sha256': '5af797117070e63f31e8e7bca8b451d2f7e0f902e0775b31d160060cd5125301'}}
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
    assert owner["agentID"]=="agent-12ad56289a0a4cf98defcf62e1a38c4e" and owner["source"]==BASE_SOURCE
    headers=json.loads((ROOT/"original-control-f871/EXPECTED-HEADERS.json").read_text())
    sdkheaders=Path("/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk").resolve(strict=True)
    actualheaders={name:module.sha(sdkheaders/name) for name in headers}
    assert actualheaders==headers,"Previously qualified public identity headers differ"
    save("CONTROLLER-IDENTITY.json",module.process_identity(os.getpid()))
    memory=module.memory_state();free=shutil.disk_usage("/System/Volumes/Data").free
    peers=json.loads((ROOT/"CURRENT-PEERS.json").read_text())
    assert peers["agentID"]=="agent-12ad56289a0a4cf98defcf62e1a38c4e" and peers["host"]=="Mac2"
    assert peers["scope"]=="original-sdk13dc-install" and time.time()<=peers["startByEpoch"]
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
    assert staging["state"]=="PASS_ORIGINAL_SOURCE_STAGING" and staging["sourceRevision"]==BASE_SOURCE
    assert staging["packetSHA256"]=="c4d6c80e6c6dfafdc8cd58c4bea56a990e15d0fdd8c694349cac49fe0155acd2"
    assert staging["freshOwnedRoot"]==str(ROOT) and staging["priorDestinationAbsent"] is True
    # Continue only the authentic, physically closed source-ready failure.
    assert module.sha(PREVIOUS/"RESULT.json")=="e160846666ada03ffae1a4889fd289e175856664d261a09b55e8fdf26d87c9bd"
    assert module.sha(PREVIOUS/"PHYSICAL-CLOSURE.json")=="39bac090d7498f3ecceeb47a4bbd376a594f99479c51f162c8dfa581cc2c0c0c"
    prior=json.loads((PREVIOUS/"RESULT.json").read_text())
    prior_full=json.loads((PREVIOUS/"PHYSICAL-CLOSURE.json").read_text())
    assert prior["state"]=="FAIL" and prior["sourceRevision"]==BASE_SOURCE
    assert prior_full["status"]=="PHYSICALLY_CLOSED_INSTALLATION_FAILED" and prior_full["resultSHA256"]==module.sha(PREVIOUS/"RESULT.json")
    assert prior_full["normalOwnLockFree"] is True and prior_full["allOriginalRecordedChildrenClosed"] is True
    # Retain the original staged installer and all its canonical sibling helpers.
    intake=ROOT/"INTAKE-MEMBERS.json"
    assert module.sha(intake)=="4b91d7a18e2964581a0a4e4b670db7f12364926a964be48c3e7e34442d16bb10"
    original_inputs=json.loads(intake.read_text())
    for name,expected in original_inputs["files"].items():
        if not name.startswith("installer-source-783e/"):continue
        path=ROOT/name;s=path.lstat()
        assert stat.S_ISREG(s.st_mode) and path.resolve(strict=True)==path and s.st_uid==501
        assert stat.S_IMODE(s.st_mode)==expected["mode"] and s.st_size==expected["bytes"] and module.sha(path)==expected["sha256"]
    sourcecache=ROOT/"canonical-9ab.git"
    assert sourcecache.resolve(strict=True)==sourcecache and not (sourcecache/"objects/info/alternates").exists()
    sdk=ROOT/"Vendor/HanlinSDK"
    assert stat.S_ISDIR(sdk.lstat().st_mode) and sdk.resolve(strict=True)==sdk,"Preserve the actual retained SDK worktree"
    assert invoke(["/usr/bin/git","-C",str(sdk),"rev-parse","HEAD"],"verify-failed-sdk-head",8).strip()==BASE_SOURCE
    old_receipt=sdk/".hanlin-sdk/installation.json";old_receipt_bytes=old_receipt.read_bytes()
    recorded=json.loads(old_receipt_bytes)
    assert recorded["revision"]==BASE_SOURCE and recorded["state"]=="source-ready"
    assert recorded["products"]==json.loads((ROOT/"HanlinSDK.lock.json").read_text())["products"]
    (EV/"PRESERVED-FAILED-SDK-INSTALLATION.json").write_bytes(old_receipt_bytes)
    # Exact five-file source delta; no full runtime, checkout, or old receipt replacement.
    archive_stat=INPUT_ARCHIVE.lstat()
    assert stat.S_ISREG(archive_stat.st_mode) and INPUT_ARCHIVE.resolve(strict=True)==INPUT_ARCHIVE
    assert archive_stat.st_uid==501 and archive_stat.st_nlink==1 and archive_stat.st_size==INPUT_BYTES
    assert module.sha(INPUT_ARCHIVE)==INPUT_SHA256
    incoming=EV/"source-inputs";incoming.mkdir(exist_ok=False)
    with tarfile.open(INPUT_ARCHIVE,"r:gz") as archive:
        members=archive.getmembers()
        assert len(members)==len(INPUT_SPEC) and {m.name for m in members}==set(INPUT_SPEC)
        for member in members:
            expected=INPUT_SPEC[member.name]
            assert member.isfile() and not member.issym() and not member.islnk()
            assert "/" not in member.name and member.size==expected["bytes"] and member.mode==expected["mode"]
            data=archive.extractfile(member).read(expected["bytes"]+1)
            assert len(data)==expected["bytes"] and hashlib.sha256(data).hexdigest()==expected["sha256"]
            destination=incoming/member.name
            with destination.open("xb") as stream:stream.write(data)
            destination.chmod(expected["mode"])
    new_meta=incoming/"CANONICAL-SELECTED-OBJECTS13DC.json"
    selected_lock=incoming/"HanlinSDK13DC.lock.json"
    assert json.loads(new_meta.read_text())["revision"]==result["sourceRevision"]
    assert json.loads(selected_lock.read_text())["revision"]==result["sourceRevision"]
    packdir=sourcecache/"objects/pack"
    assert stat.S_ISDIR(packdir.lstat().st_mode) and packdir.resolve(strict=True)==packdir and packdir.stat().st_uid==501
    installed_packs=[]
    for name in sorted(INPUT_SPEC):
        if not name.startswith("pack-"):continue
        destination=packdir/name
        assert not destination.exists() and not destination.is_symlink(),"Preserve any existing canonical pack"
        with destination.open("xb") as stream:stream.write((incoming/name).read_bytes())
        destination.chmod(INPUT_SPEC[name]["mode"])
        assert module.sha(destination)==INPUT_SPEC[name]["sha256"]
        installed_packs.append(str(destination))
    ancestry=invoke(["/usr/bin/git","--git-dir",str(sourcecache),"rev-parse",result["sourceRevision"]+"^{commit}",result["sourceRevision"]+"^"],"verify-canonical-successor",8).splitlines()
    assert ancestry==[result["sourceRevision"],BASE_SOURCE]
    installer=ROOT/"installer-source-783e/Scripts/SDK/install-source13dc.py"
    assert installer.parent.resolve(strict=True)==installer.parent and not installer.exists() and not installer.is_symlink()
    with installer.open("xb") as stream:stream.write((incoming/"install-source13dc.py").read_bytes())
    installer.chmod(0o755)
    assert module.sha(installer)=="5af797117070e63f31e8e7bca8b451d2f7e0f902e0775b31d160060cd5125301"
    continuation=dict(sourceRevision=result["sourceRevision"],baseSourceRevision=BASE_SOURCE,priorResultSHA256=module.sha(PREVIOUS/"RESULT.json"),priorFullSHA256=module.sha(PREVIOUS/"PHYSICAL-CLOSURE.json"),
      archive=str(INPUT_ARCHIVE),archiveSHA256=INPUT_SHA256,archiveBytes=INPUT_BYTES,members=INPUT_SPEC,
      canonicalPacksAdded=installed_packs,canonicalAncestry=ancestry,installer=str(installer),installerSHA256=module.sha(installer),
      selectedMetadata=str(new_meta),selectedLock=str(selected_lock),preservedFailedSDKReceiptSHA256=module.sha(EV/"PRESERVED-FAILED-SDK-INSTALLATION.json"),
      originalUpdateAndDirtySourceChecksUnchanged=True,oldPacketAndFailedPhasePreserved=True)
    save("SOURCE-CONTINUATION13DC.json",continuation)
    result["sourceContinuationSHA256"]=module.sha(EV/"SOURCE-CONTINUATION13DC.json")
    command=["/opt/homebrew/bin/python3.12",str(installer),"--host-root",str(ROOT),"--lock",str(selected_lock),"--source-cache",str(sourcecache)]
    install=json.loads(invoke(command,"install-original",130))
    check=json.loads(invoke(["/opt/homebrew/bin/python3.12",str(installer),"--host-root",str(ROOT),"--lock",str(selected_lock),"--check"],"check-original",20))
    assert install==check and check["state"]=="installed" and check["revision"]==result["sourceRevision"]
    assert check["binaryTargets"]==[] and check["managedNativeTargets"]==[] and check["filesystemPackages"]==[]
    meta=json.loads(new_meta.read_text())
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
      reviewByUTC="2026-12-13T08:00:00Z",restoreOnlyAddedFlags=True,scope="Original selected9ab host preparation and next separately admitted native build")
    save("SOURCE-PROTECTION.json",protection)
    pin=dict(agentID="agent-12ad56289a0a4cf98defcf62e1a38c4e",conversationID="conv-5d1c1ec613fe40c59493eafc1452cfdb",source=result["sourceRevision"],createdAt=module.utc(),reviewByUTC="2026-12-13T08:00:00Z",reason="Original selected9ab source/cache retained for actual host preparation and next separately admitted build",activeComputeClaim=False,protectionReceipt=str(EV/"SOURCE-PROTECTION.json"))
    (ROOT/".storage-pin").write_text(json.dumps(pin,indent=2)+"\n")
    assert time.monotonic()-started<whole
    assert free-shutil.disk_usage("/System/Volumes/Data").free<(.25+.5)*module.GIB+other_new,"Declared aggregate metadata disk growth exceeded"
    result.update(state="PASS_ORIGINAL_UNION10_INSTALL_CHECK",products=check["products"],selectedTargets=15,selectedSourceFiles=736,
      manifestSHA256=module.sha(sdk/"Package.swift"),generatedManifestSHA256=module.sha(sdk/"docs/agent-sdk/unified-package-manifest.json"),
      lockSHA256=module.sha(selected_lock),receiptSHA256=module.sha(sdk/".hanlin-sdk/installation.json"),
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
