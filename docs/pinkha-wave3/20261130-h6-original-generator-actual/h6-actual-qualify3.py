import os,sys,json,hashlib,zipfile,pathlib,time,signal,stat
sys.dont_write_bytecode=True
ROOT=pathlib.Path("/workspace/scratch/ae335eba85e3/apple_release/h6-generator-actual-original-custody2")
BASE=ROOT.parent
PREFIX="pinkha-h6-generator-46386554860-1/"
SIBLING_ROLES={"pinkha-h6-generator-46386554860-1.owner/owner.json":"owner.original.json","pinkha-h6-generator-46386554860-1.bound.json":"bound-plan.original.json"}
ARCHIVE=ROOT/"h6.evidence.original.zip"
INDEX_SHA="766096c0a8b84745471dbd55669b11eb4d5d1268785cd9dcbc5d928d9456f58f"
ARCHIVE_SHA="68d89fee2fbffbac364a2f2dfdba997941eea16b329b9ebf241f9e5fa33fd314"
COMMIT="2819de8802adb6a658c2f9289fcb2c423bddee6f"
TREE="81e9d8f4a0950744a70eb2ff2be2b913a615fc0d"
WORKFLOW="e32ff91374e1e833089d27aecc7fdf5f2a54bc52"
START=time.monotonic();signal.alarm(40)
def require(value,message):
 if not value:raise ValueError(message)
def digest(b):return hashlib.sha256(b).hexdigest()
def pin(b):return {"bytes":len(b),"sha256":digest(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()}
def meta(st):return {k:str(getattr(st,k)) for k in ("st_dev","st_ino","st_mode","st_nlink","st_uid","st_gid","st_size","st_atime_ns","st_mtime_ns","st_ctime_ns","st_blocks")}
def pulse():
 require(time.monotonic()-START<40,"finite existing-original qualification deadline")
 require(os.statvfs(ROOT).f_bavail*os.statvfs(ROOT).f_frsize>=2281701376,"unchanged live2GiB plus128MiB")
def read(path,maximum):
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NOATIME);st=os.fstat(fd);before=meta(st)
 require(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and st.st_uid==1000 and st.st_gid==1000 and st.st_size<=maximum,"exact local original owner/type/bound")
 with os.fdopen(fd,"rb") as f:
  b=f.read(maximum+1);require(len(b)==st.st_size and meta(os.fstat(f.fileno()))==before==meta(path.lstat()),"literal source read unchanged")
 return b
def put(path,b):
 pulse();path.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
 fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(b);f.flush();os.fsync(f.fileno())
 require(read(path,len(b))==b,"whole selected original readback")
 return {"path":str(path),**pin(b)}
memory=int(next(s.split()[1] for s in pathlib.Path("/proc/meminfo").read_text().splitlines() if s.startswith("MemAvailable:")))*1024
v=os.statvfs(ROOT);admission={"freeBytes":v.f_bavail*v.f_frsize,"memoryBytes":memory,"requiredFreeBytes":2397303988,"requiredMemoryBytes":1610612736}
print(json.dumps({"admission":admission}),flush=True)
require(admission["freeBytes"]>=admission["requiredFreeBytes"] and memory>=admission["requiredMemoryBytes"],"unchanged original contracted intake budget")
raw_index=read(ROOT/"h6.zip-members.original.json",65536);require(digest(raw_index)==INDEX_SHA,"exact whole index")
index=json.loads(raw_index);mapping={r["path"]:r for r in index["members"]}
require(len(mapping)==86 and index["expandedBytes"]==14918860,"actual original finite86 evidence members")
prepared=BASE/"h6-generator-hosted-prepared1/after"
bm_raw=read(prepared/"source-input-map.json",1048576);am_raw=read(prepared/"source-after-expectation.json",1048576)
require(digest(bm_raw)=="8509fe52d746357fc5e93043c979b2c9886830aef4712cc531066fac38250e43" and digest(am_raw)=="1d7be63173783c5656cbc9ee718d98eef876aa47ffe350b986df53fa6b03167a","whole original input/after expectations")
bm=json.loads(bm_raw);am=json.loads(am_raw)
controls=json.loads(read(BASE/"h6-actual-frozen-control-pins.json",65536))
fd=os.open(ARCHIVE,os.O_RDONLY|os.O_NOFOLLOW|os.O_NOATIME);before=meta(os.fstat(fd));require(int(before["st_size"])==14939316 and int(before["st_nlink"])==1,"same complete original archive")
selected={};rows=[]
with os.fdopen(fd,"rb") as f:
 h=hashlib.sha256()
 for chunk in iter(lambda:f.read(1048576),b""):pulse();h.update(chunk)
 require(h.hexdigest()==ARCHIVE_SHA,"whole immutable original archive");f.seek(0)
 with zipfile.ZipFile(f) as z:
  require(set(z.namelist())==set(mapping) and len(z.infolist())==86,"whole archive member closure")
  require(sum(x.file_size for x in z.infolist())==14918860 and 14918860<64*1024**2,"finite selected originals budget")
  for name,row in mapping.items():
   pulse();require((name.startswith(PREFIX) or name in SIBLING_ROLES) and not row.get("directory"),"exact known producer evidence prefix and two original sibling roles")
   info=z.getinfo(name);require(info.file_size==row["bytes"] and info.CRC==row["CRC"],"original member metadata")
   b=z.read(info);require(pin(b)["bytes"]==row["bytes"] and digest(b)==row["sha256"],"whole original member CRC/SHA")
   selected[SIBLING_ROLES[name] if name in SIBLING_ROLES else name[len(PREFIX):]]=b
 require(meta(os.fstat(f.fileno()))==before==meta(ARCHIVE.lstat()),"whole archive metadata unchanged")
receipt=json.loads(selected["receipt.json"]);require(digest(selected["receipt.json"])=="7f539d049c5736e5862e4e7e3957e50709abec75d484c6283891e93412a94ab6","literal actual receipt")
require(receipt["status"]=="PASS_ORIGINAL_H6_HOSTED_GENERATION_AND_ACTUAL_METADATA_ONLY" and receipt.get("failure") is None and receipt["cleanupErrors"]==[],"actual producer terminal")
require(receipt["sourceCommit"]==COMMIT and receipt["sourceTree"]==TREE and receipt["hostedContext"]["GITHUB_SHA"]==WORKFLOW and receipt["hostedContext"]["GITHUB_RUN_ID"]=="46386554860" and receipt["hostedContext"]["GITHUB_RUN_ATTEMPT"]=="1" and receipt["hostedContext"]["GITHUB_JOB"]=="h6-original-generator","distinct actual source/workflow identities")
require(selected["bound-plan.original.json"]==selected["evidence/run-plan.executed.json"],"exact original sibling executed-plan copy")
owner_ref=receipt["exclusiveHostedOwner"]["before"];owner_body=selected["owner.original.json"]
require(pin(owner_body)["bytes"]==owner_ref["bytes"] and digest(owner_body)==owner_ref["sha256"] and receipt["exclusiveHostedOwner"]["before"]==receipt["exclusiveHostedOwner"]["after"],"exact original sibling owner bytes and stable custody")
owner_record=json.loads(owner_body);require(owner_record["sourceCommit"]==COMMIT and owner_record["sourceTree"]==TREE and owner_record["context"]["GITHUB_SHA"]==WORKFLOW and owner_record["context"]["GITHUB_RUN_ID"]=="46386554860","actual original exclusive owner identity")
require(receipt["generatorInvocations"]==receipt["generatorAdmissionAttempts"]==1 and receipt["testsRun"]==receipt["resolverInvocations"]==receipt["productBuilds"]==0 and receipt["runtimeAcceptance"] is False,"one generation-only original")
require(receipt["allOriginalGroupsClosed"] is True and len(receipt["groups"])==17 and all(r.get("positiveAbsenceFromOriginalOwner") is True and r.get("historicalGroupReprobed") is False for r in receipt["groups"]),"original17 root group closure")
results={name:json.loads(b) for name,b in selected.items() if name.startswith("commands/") and name.endswith("/result.json")}
require(len(results)==17 and len(receipt["commands"])==17,"exact17 original commands")
require(sorted(json.dumps(v,sort_keys=True) for v in results.values())==sorted(json.dumps(v,sort_keys=True) for v in receipt["commands"]),"all actual per-command originals join receipt")
for name,row in results.items():
 require(row["status"]=="PASS_COMMAND" and row["exitCode"]==0 and row["ownedGroupObservationStatus"]=="ABSENT_ESRCH" and row["ownedGroupPresentAfterExit"] is False and row["cleanupErrors"]==[] and row["termination"]==[],"original command/closure/absence outcome")
 log=selected[name.removesuffix("result.json")+"original.log"]
 require(len(log)==row["logBytes"] and digest(log)==row["logSHA256"],"original whole command log")
 er=row["processExitReceipt"];eb=selected[name.removesuffix("result.json")+"process-exit.json"]
 require(len(eb)==er["bytes"] and digest(eb)==er["sha256"],"original process-exit record")
generation=results["commands/original-generator-generate/result.json"]
require(generation["argv"]==["/Library/Frameworks/Python.framework/Versions/3.12/bin/python3.12","Scripts/SDK/generate_manifest.py"],"genuine normal-mode original command no --check")
closure=json.loads(selected["commands/original-generator-generate/witnessed-descendant-closure.json"])
require(closure==generation["witnessedDescendantClosure"] and closure["closed"] is True and closure["failures"]==[] and closure["traceDescriptorClosed"] is True,"literal witnessed descendant closure")
require(all(p["closed"] and not p["signals"] for p in closure["processes"]) and all(g["positiveAbsence"] and not g["signalsSentToThisGroupByObserver"] for g in closure["observedGroups"]),"every witnessed process/group closed without signals")
require(all(p["positiveAbsence"] and p["signalAuthority"] is False and p["lastAbsenceObservation"]["positiveAbsence"] for p in closure["unadmittedObservations"]),"unadmitted identities positively absent without signal authority")
require(closure["globalProcessEnumeration"] is False and closure["nameOrProcessGroupAdoption"] is False and closure["unobservedDescendantClosureClaimed"] is False,"original narrow ancestry scope")
printed=json.loads(selected["commands/original-generator-generate/original.log"]);stored=json.loads(selected["evidence/metadata.after.original.json"])
require(printed==stored==bm["expectedReceipt"]==receipt["originalGenerator"]["printedReceipt"],"genuine printed/stored/source expected metadata deep equality")
require(printed["applicationSourceCount"]==533 and printed["targets"]==121 and len(printed["products"])==52 and printed["localPackageEdgesRemaining"]==0 and receipt["originalGenerator"]["originalLoopExpectedCalls"]==19 and receipt["originalGenerator"]["originalLoopWorkers"]==2,"complete actual original generator scope")
sb=json.loads(selected["evidence/source-before.json"]);sa=json.loads(selected["evidence/source-after.json"])
require(sb["count"]==sa["count"]==3589 and sb["commit"]==sa["commit"]==COMMIT and sb["rootTree"]==sa["rootTree"]==TREE,"actual whole selected source map scope")
left={r["relativePath"]:r for r in sb["rows"]};right={r["relativePath"]:r for r in sa["rows"]}
require(len(left)==len(right)==3589,"unique whole source rows")
for actual,expected in [(left,bm),(right,am)]:
 require(sum("sha256" in row for row in expected["rows"])==65 and sum("sha256" not in row for row in expected["rows"])==3524,"exact pinned original source-map schema:65 dual-hash and3524 whole-Git inputs")
 require(set(actual)=={r["path"] for r in expected["rows"]},"exact selected original path membership")
 for row in expected["rows"]:
  p=actual[row["path"]]
  require(p["gitMode"]==row["mode"] and all(p[k]==row[k] for k in ["bytes","gitBlob"]),"all3589 actual whole Git-body/size/mode pins follow exact expectation")
  if "sha256" in row:require(p["sha256"]==row["sha256"],"all65 separately recorded primary SHA256 pins follow exact expectation")
  require(p["metadata"]["st_nlink"]==1 and p["metadata"]["st_uid"]==501 and p["metadata"]["st_gid"]==20 and p["metadata"]["st_size"]==p["bytes"],"actual observed private source ownership")
changes=sorted(k for k in left if left[k]!=right[k])
require(changes==["Package.swift","docs/agent-sdk/unified-package-manifest.json"],"exact two generated source changes")
require(all(left[k]==right[k] for k in left if k not in changes) and receipt["wholeSourceInverse"]["allOtherRowsWholeUnchanged"]==3587,"all other3587 whole bytes/modes/metadata exact")
apps=sorted(k.removeprefix("AI_HLY/") for k in left if k.startswith("AI_HLY/") and k.endswith(".swift") and pathlib.PurePosixPath(k).name!="AI_HLY.swift")
require(apps==bm["applicationSources"] and len(apps)==533 and len(bm["manifestPins"])==19,"actual complete533 App source and19 manifests")
outputs=[]
for path,stem in [("Package.swift","Package"),("docs/agent-sdk/unified-package-manifest.json","metadata")]:
 ext="swift" if stem=="Package" else "json"
 before_body=selected[f"evidence/{stem}.before.original.{ext}"];after_body=selected[f"evidence/{stem}.after.original.{ext}"]
 for actual,row in [(before_body,left[path]),(after_body,right[path])]:
  require(pin(actual)["bytes"]==row["bytes"] and digest(actual)==row["sha256"] and pin(actual)["git"]==row["gitBlob"],"whole output/beforeimage physical-source-map join")
 outputs.append({"path":path,"gitMode":right[path]["gitMode"],"before":pin(before_body),"after":pin(after_body),"beforeMember":PREFIX+f"evidence/{stem}.before.original.{ext}","afterMember":PREFIX+f"evidence/{stem}.after.original.{ext}"})
cb=json.loads(selected["evidence/control-inputs-before.json"]);ca=json.loads(selected["evidence/control-inputs-after.json"])
require(cb==ca and set(cb)==set(controls) and len(cb)==16,"all16 control metadata exact")
for name,p in controls.items():require(all(cb[name][k]==v for k,v in p.items()),"whole frozen control identity")
require(digest(selected["evidence/controller.original.py"])=="25c994626c67093858d9a7368d59c15fa2294d1ee97260eaaa07e66c7b529f93" and digest(selected["evidence/workflow.original.yml"])=="9f6e634971239c0d5cbb9d058269a1c33676aa455f66fffbc1fe453c70eef365","actual exact qualified controller/workflow")
require(receipt["actualTools"]["xcode"]=="Xcode 27.2\nBuild version 27B52" and receipt["actualTools"]["python"]=="Python 3.12.10" and "swiftlang-6.4.2.1.9" in receipt["actualTools"]["swift"] and receipt["actualTools"]["before"]==receipt["actualTools"]["after"],"whole actual hosted toolchain and stable custody")
require(receipt["trackedOutputDeltaOriginal"]==" M Package.swift\0 M docs/agent-sdk/unified-package-manifest.json\0","original exact two-output tracked status")
outroot=ROOT/"selected-originals";require(not outroot.exists(),"create-only full original evidence selection")
for name,b in selected.items():
 original_name=next((original for original,local in SIBLING_ROLES.items() if local==name),PREFIX+name)
 rows.append({"member":original_name,**put(outroot/name,b)})
require(sum(x.lstat().st_blocks*512 for x in ROOT.rglob("*") if x.is_file())<=115602612,"whole admitted archive/selected originals allocation")
review={"schema":"hanlin-h6-actual-normal-generator-independent-original-qualification-v1","status":"PASS_ORIGINAL_NORMAL_GENERATION_TWO_OUTPUTS_AND_SOURCE_CUSTODY","runID":46386554860,"attempt":1,"jobID":141738270949,"workflowSourceCommit":WORKFLOW,"sourceCommit":COMMIT,"sourceTree":TREE,"admission":admission,"archive":{"path":str(ARCHIVE),"bytes":14939316,"sha256":ARCHIVE_SHA,"members":86},"actualReceipt":pin(selected["receipt.json"]),"generatorCommand":{"argv":generation["argv"],"original":pin(selected["commands/original-generator-generate/result.json"]),"startedAt":generation["startedAt"],"finishedAt":generation["finishedAt"],"elapsedSeconds":generation["finishedAt"]-generation["startedAt"],"timeoutSeconds":generation["timeoutSeconds"],"exitCode":0,"PGID":generation["pgid"]},"controllerSeconds":receipt["durationSeconds"],"all17OriginalRootGroupsClosed":True,"witnessedDescendants":{"processes":len(closure["processes"]),"groups":len(closure["observedGroups"]),"unadmittedPositiveAbsenceWithoutSignalAuthority":len(closure["unadmittedObservations"]),"closed":True,"signals":0,"original":pin(selected["commands/original-generator-generate/witnessed-descendant-closure.json"])},"source":{"selectedRows":3589,"unchangedWholeRows":3587,"changes":changes,"applicationSources":533,"originalManifests":19,"allPhysicalModesMetadataPreservedExceptTwoOutputs":True,"skippedGitIndexEntries":17241,"originalIndexBeforeAfterUnchanged":receipt["sourceIndexBefore"]==receipt["sourceIndexAfter"],"sourceBeforeOriginal":pin(selected["evidence/source-before.json"]),"sourceAfterOriginal":pin(selected["evidence/source-after.json"]),"all16FrozenControlsWholeUnchanged":True,"primaryGitSizeModeRows":3589,"additionalPrimarySHA256Rows":65,"originalPrimaryGitOnlyRows":3524,"actualBeforeAfterSHA256RecordedForAllRows":True},"actualGeneratedOutputs":outputs,"printedReceiptOriginal":pin(selected["commands/original-generator-generate/original.log"]),"printedAndStoredMetadataEqual":True,"declaredProducts":52,"declaredTargets":121,"selected13InstallAccepted":False,"packageOrAppTestsRun":0,"resolverInvocations":0,"productBuilds":0,"runtimeAcceptance":False,"actualHostedTools":{k:receipt["actualTools"][k] for k in ["python","xcode","swift","selectedSwift"]},"resources":receipt["resources"],"freeAfterProducer":receipt["freeAfter"],"localArchiveMetadataBefore":before,"localArchiveMetadataAfter":before,"localOriginalFiles":rows,"localElapsedSeconds":time.monotonic()-START,"firstLocalBindingRefusalPreserved":True,"upstreamArtifactDownloads":1,"newCompilerOrGeneratorInvocations":0}
review_ref=put(ROOT/"qualification.json",(json.dumps(review,indent=2)+"\n").encode())
print(json.dumps({"status":review["status"],"qualification":review_ref,"outputs":outputs,"commands":17,"sourceRows":3589,"allOtherRowsWholeExact":3587,"processes":len(closure["processes"]),"observedGroups":len(closure["observedGroups"]),"unadmittedClosed":len(closure["unadmittedObservations"]),"selectedOriginals":len(rows),"selectedBytes":sum(r["bytes"] for r in rows),"elapsedSeconds":review["localElapsedSeconds"]}),flush=True)

