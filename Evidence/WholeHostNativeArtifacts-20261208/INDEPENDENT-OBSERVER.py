from pathlib import Path
import os,json,hashlib,stat,datetime,errno,base64,gzip
root=Path("/Users/m1/builds/hanlin-response-wholehost-47b3-3be487f3")
phase=root/"execution-artifacts01"; control=root/"controller-artifacts01"
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def file_meta(p):
 assert p.is_file() and not p.is_symlink(),str(p)
 b=p.read_bytes();s=p.stat()
 return {"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"mode":stat.S_IMODE(s.st_mode)},b
def exact(p,want):
 m,b=file_meta(p);assert m["sha256"]==want,str(p);return m,b
rm,rb=exact(phase/"RESULT.json","190dae5147d641d159e62a4809d7a50bf046b2d5708f4b3feb1c243ac9bb6208")
cm,cb=exact(phase/"ARTIFACT-CUSTODY.json","72ca4854148eaa0d9d747aed450de7527a36c9c8a6dcb1e2719409cdd637bfa7")
r=json.loads(rb);c=json.loads(cb);g=r["guardianResult"]
assert r["status"]=="ARTIFACT_INSTALL_COMPLETED_REQUIRES_SCOPE_REVIEW" and r["errors"]==[]
assert c["status"]=="ORIGINAL_NATIVE_ARTIFACTS_VERIFIED"
assert r["runUUID"]==c["runUUID"]==g["runUUID"]
assert g["parentPID"]==7960 and g["guardianPID"]==7971 and g["targetPID"]==7972
assert c["workerPID"]==7974 and c["workerPGID"]==7972
assert g["childReturnCode"]==0 and r["guardianExit"]==0 and not g["signals"] and g.get("terminationReason") is None
assert g["status"]=="CHILD_FINISHED_GROUP_ABSENT" and g["finalGroupState"]=="ABSENT_ESRCH"
pids=sorted({g["parentPID"],g["guardianPID"],g["targetPID"],c["workerPID"]}|{x["pid"] for x in c["commands"]})
pgids=sorted({7960,7971,7972})
states=[]
for kind,ids in [("PID",pids),("PGID",pgids)]:
 for ident in ids:
  try:
   (os.kill if kind=="PID" else os.killpg)(ident,0);state="PRESENT"
  except OSError as e:
   state="ABSENT_ESRCH" if e.errno==errno.ESRCH else "INDETERMINATE_EPERM" if e.errno==errno.EPERM else "ERROR_"+str(e.errno)
  states.append({"kind":kind,"id":ident,"state":state,"observedAtUTC":utc()})
checks={"allKnownPIDPGIDAbsent":all(x["state"]=="ABSENT_ESRCH" for x in states)}
checks["normalGuardianNoSignals"]=g["finalGroupState"]=="ABSENT_ESRCH" and not g["signals"] and g.get("terminationReason") is None and g.get("error") is None
checks["originalElevenCommandsExitZero"]=len(c["commands"])==11 and all(x["returncode"]==0 for x in c["commands"])
command_raw=[]
for row in c["commands"]:
 for stream in ["stdout","stderr"]:
  m,_=exact(Path(row[stream+"Path"]),row[stream+"SHA256"])
  assert m["bytes"]==row[stream+"Bytes"]
  command_raw.append(m)
checks["allOriginalCommandRawBytesExact"]=len(command_raw)==22
cfgm,cfgb=exact(control/"RUN_CONFIG.json","3cb9bc22c07b7a8a2d7d8085088a8132388753280a2de4a6f2c1c6b0b478911f")
cfg=json.loads(cfgb);fences=[]
for row in cfg["acceptedS1Proof"]:fences.append(exact(root/row["path"],row["sha256"])[0])
um,ub=exact(root/"controller-update85-tip-source02/RUN_CONFIG.json","2652b28c3df3623f315319f3daa0d07053d17f21ef669e666758d281e7577d62")
old=json.loads(ub)
for row in old["retainedAttempt01Proof"]:
 m,_=exact(root/row["path"],row["sha256"])
 if "mode" in row:assert m["mode"]==row["mode"]
 if "bytes" in row:assert m["bytes"]==row["bytes"]
 fences.append(m)
checks["all23HistoricalSourceFencesUnchanged"]=len(fences)==23
source_proofs=[]
for name,key in [("RESULT.json","resultSHA256"),("SOURCE-CUSTODY.json","custodySHA256"),("INDEPENDENT-CLOSURE.json","closureSHA256")]:
 source_proofs.append(exact(root/"execution-source-update02"/name,cfg["acceptedSourceUpdate"][key])[0])
source_proofs.append(exact(control/"SOURCE-UPDATE02-ACCEPTANCE.json",cfg["acceptedSourceUpdate"]["rootReviewSHA256"])[0])
checks["acceptedSource02AndRootProofExact"]=len(source_proofs)==4
checks["trackedSourceVerifiedByOriginalWorker"]=r["originalSourceUnchanged"] is True and c["verifiedFiles"]==23846 and c["verifiedBlobBytes"]==741727678 and all(c[k] is True for k in ["worktreeBlobOIDsAndModesExact","acceptedSourceProofUnchanged","gitIndexExact","trackedSourceBytesModesUnchanged"])
checks["currentHEAD85"]=(root/"source/.git/HEAD").read_text().strip()==cfg["sourceCommit"]
cache=root/"native-artifact-cache";cache_rows=[]
for row in c["cacheArchives"]:
 m,_=exact(cache/row["path"],row["sha256"]);assert m["bytes"]==row["bytes"]
 cache_rows.append(m)
checks["exact15CacheArchives"]=len(cache_rows)==15 and {p.name for p in cache.iterdir()}=={x["path"] for x in c["cacheArchives"]} and sum(x["bytes"] for x in cache_rows)==189196813
im,ib=exact(root/"source/.hanlin-sdk/native-artifacts-installed.json",c["installerReceiptSHA256"])
checks["actualOriginalInstallerReceiptExact"]=json.loads(ib)==c["installerReceipt"]
checks["original15Records16Inputs36Slices"]=len(c["selectedRecords"])==15 and c["declaredPreparationInputs"]==16 and c["catalogSliceIdentitiesValidatedByOriginalVerifier"]==36 and len(c["originalInventory"]["availableTargets"])==15 and c["originalInventory"]["missingTargets"]==[]
checks["noHostSupportOrResolveNativeDevice"]=c["hostSupportInstalled"] is False and c["support"] is False and c["resolve"] is False and c["nativeBuild"] is False and c["nativeTests"]==0 and c["deviceAction"] is False
checks["privateEnvironmentSpecAbsent"]=not os.path.lexists(phase/"private-phase-spec.json")
activation=[]
for path,want in [("MATERIALIZATION.json","02fc8382f0397637707a7c4975b2dbf2c7be761c9ab3e9c7b41dcb6364fc1883"),("MATERIALIZATION-INDEPENDENT-CLOSURE.json","d8ec70d12cbe455b0eb157eb24c321dcd22d960f3fa8cb7d21d9d1a12d4a5f54"),("activation-install01/RESULT.json","37011066ba011fb692be846af26dd623cfda8496f0ea31f3797c96048c71d994"),("activation-install01/RUN_CONFIG.previous.json","7586be82bea0ab0bdf8e27781c174a7c0e18e00d67e107dee48b936279367b03")]:
 activation.append(exact(control/path,want)[0])
checks["stageAndRootActivationUnchanged"]=len(activation)==4
samples=r["resourceSamples"]
first=json.loads((phase/"PREFLIGHT.json").read_bytes())
summary={"sourceFiles":23846,"sourceLogicalBlobBytes":741727678,"workerCommands":11,"originalCLICommands":[{k:x[k] for k in ["label","argv","pid","returncode","seconds"]} for x in c["commands"] if x["label"] in ["05-install","06-verify-source","07-inventory"]],"selectedRecords":c["selectedRecords"],"sourceInputs":16,"sliceIdentities":36,"cacheArchives":15,"cacheArchiveBytes":sum(x["bytes"] for x in cache_rows),"phaseBaselineBytes":r["allocationBaselineBytes"],"sampledPeakAllocatedBytes":max(x["ownAllocatedBytes"] for x in samples),"sampledPeakIncrementBytes":max(x["ownAllocatedBytes"] for x in samples)-r["allocationBaselineBytes"],"incrementCapBytes":r["ownIncrementCapBytes"],"minimumObservedAvailableRAMBytes":min(x["availablePageEstimateBytes"] for x in samples),"minimumObservedFreeBytes":min(x["freeBytes"] for x in samples),"pressureValues":sorted(set(x["pressure"] for x in samples)),"swapoutsValues":sorted(set(x["swapouts"] for x in samples)),"peerReserveBytes":first["peerReserveBytes"],"controllerSeconds":r["elapsedSeconds"],"guardedSeconds":g["elapsedSeconds"]}
report={"schema":1,"scope":"Independent read-only closure and exact retained raw/source/cache/receipt checks; no original CLI rerun","owner":cfg["owner"],"sourceCommit":cfg["sourceCommit"],"runUUID":c["runUUID"],"atUTC":utc(),"observerPID":os.getpid(),"observerPGID":os.getpgid(0),"uid":os.getuid(),"euid":os.geteuid(),"result":rm,"custody":cm,"states":states,"checks":checks,"summary":summary,"originalCommandRaw":command_raw,"historicalFences":fences,"acceptedSourceProofs":source_proofs,"cacheArchives":cache_rows,"installerReceipt":im,"config":cfgm,"stageActivation":activation,"limitations":["Allocation is sampled, not a live filesystem quota.","All23846tracked source bytes/modes were checked by the executed original worker; this observer verifies its immutable raw custody, not a repeated source rehash.","This proves installation and original artifact validation only, not package resolution, compilation, signing or runtime."]}
out=phase/"INDEPENDENT-CLOSURE.json"
with out.open("xb") as f:f.write((json.dumps(report,indent=2)+"\n").encode())
om,_=file_meta(out)
print(json.dumps({"receipt":om,"states":states,"checks":checks,"summary":summary,"observerPID":os.getpid(),"observerPGID":os.getpgid(0),"sourceStderr":(phase/"source.stderr.log").read_text()}))
raise SystemExit(0 if all(checks.values()) else 1)
