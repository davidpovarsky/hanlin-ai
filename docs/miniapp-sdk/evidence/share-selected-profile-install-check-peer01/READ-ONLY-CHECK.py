import json, pathlib, hashlib, stat, re, resource, datetime, os
resource.setrlimit(resource.RLIMIT_AS,(128*1024*1024,128*1024*1024))
P=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-selected-profile-root-publication01/packet01")
def raw(p):
    s=p.lstat()
    assert stat.S_ISREG(s.st_mode) and not stat.S_ISLNK(s.st_mode), str(p)
    assert s.st_size<=1024*1024, str(p)
    b=p.read_bytes()
    z=p.lstat()
    assert (s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns,s.st_mode,s.st_nlink)==(z.st_dev,z.st_ino,z.st_size,z.st_mtime_ns,z.st_mode,z.st_nlink),str(p)
    return b
def sha(b):return hashlib.sha256(b).hexdigest()
def j(name):return json.loads(raw(P/name))
mfraw=raw(P/"MANIFEST.json")
assert sha(mfraw)=="d3e4809acaba9dd6580a85332a1835c69df937da3eeb8a848a59cfd8337c1e56"
mf=json.loads(mfraw); cm=j("COPY-MAP.json")
files={r["path"]:r for r in mf["files"]}
assert len(files)==mf["payloadCount"]==15
actual={str(p.relative_to(P)) for p in P.rglob("*") if p.is_file()}
assert actual==set(files)|{"MANIFEST.json"}
for path,row in files.items():
    b=raw(P/path)
    assert len(b)==row["bytes"] and sha(b)==row["sha256"] and stat.S_IMODE((P/path).lstat().st_mode)==0o644,path
for row in cm["copies"]:
    assert raw(pathlib.Path(row["origin"]))==raw(P/row["path"]),row["path"]
assert len(cm["copies"])==cm["copyCount"]==13
combined=j("ROOT-INSTALL-AND-CHECK-ACCEPTANCE.json")
accepted=j("install/ROOT-INSTALL-ACCEPTANCE.json")
installation=j("profile/installation.json")
profile=j("profile/unified-package-manifest.json")
package=raw(P/"profile/Package.swift").decode()
assert cm["sdkRevision"]==combined["sdkRevision"]==accepted["sdkRevision"]=="1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8"
assert cm["hanlinRevision"]==combined["hanlinRevision"]==accepted["sourceRevision"]==installation["revision"]=="e959c3d227f2e078b1d9618e76f80221d9eac81f"
def refmatch(ref,path):
    row=files[path]
    assert ref["sha256"]==row["sha256"] and ref["bytes"]==row["bytes"],path
refmatch(combined["acceptedInstall"],"install/ROOT-INSTALL-ACCEPTANCE.json")
for key,path in [("actualCheckResult","check/RESULT.json"),("actualCheckProvider","check/PROVIDER-RESULT.json"),("independentObservation","check/INDEPENDENT-OBSERVATION.json")]:refmatch(combined[key],path)
for key,path in [("runtimeResult","install/RESULT.json"),("providerResult","install/PROVIDER-RESULT.json"),("independentObservation","install/INDEPENDENT-OBSERVATION.json"),("installationReceipt","profile/installation.json")]:refmatch(accepted[key],path)
observations={}; outcomes=[]
extra=[]
for phase in ("install","check"):
    r=j(phase+"/RESULT.json"); post=j(phase+"/POSTRUN.json"); provider=j(phase+"/PROVIDER-RESULT.json"); o=j(phase+"/INDEPENDENT-OBSERVATION.json")
    observations[phase]=o
    assert r["returncode"]==0 and r["timedOut"] is False and r["signals"]==[] and r["terminationReason"] is None
    assert r["nativeAcceptance"] is False and r["originalInstallerLogicUnchanged"] is True
    job=provider["job"]
    assert provider["ok"] is True and job["status"]=="succeeded" and job["exit_code"]==0 and job["error"] is None and job["output_truncated"] is False
    po=json.loads(job["output"])
    assert po["returncode"]==r["returncode"] and po["elapsedSeconds"]==r["elapsedSeconds"] and po["signals"]==r["signals"] and po["reason"]==r["terminationReason"]
    assert o["providerJobID"]==job["id"] and o["originalRuntimeResult"]==r and o["originalPostrun"]==post and o["installationReceipt"]==installation
    assert o["identityBindingAuthenticated"] is True and o["runtimeSucceeded"] is True and o["knownScopeClosed"] is True and o["observationSucceeded"] is True
    assert o["sourceCustodyVerified"] is True and o["installedProfileCustodyVerified"] is True and o["nativeAcceptance"] is False
    assert o["signalsSent"]==[] and o["errors"]==[] and len(o["observations"])==2 and all(x["closed"] is True for x in o["observations"])
    assert all(x["currentRecordedGroupMembers"]==[] for x in o["observations"])
    assert len(o["sourceInventory"])==53 and len(o["protectedInventory"])==205 and len(o["toolInventory"])==6 and len(o["installedLeafInventory"])==3
    assert post["all53SourceFilesAndPhysicalIdentitiesExact"] is True and post["allProtectedRowsExact"] is True and post["all6ToolIdentitiesExact"] is True
    assert post["protectedRows"]==205 and post["remainingOwnedCloneTemporaryDirectories"]==[] and post["remainingObservedGroupMembers"]==[]
    assert post["nativeAcceptance"] is False and post["globalCacheContainmentClaim"] is False
    for role,path in [("result",phase+"/RESULT.json"),("postrun",phase+"/POSTRUN.json"),("provider",phase+"/PROVIDER-RESULT.json")]:refmatch(o["runtimeReferences"][role],path)
    for stream in ("stdout","stderr"):
        rr=r[stream]; b=raw(pathlib.Path(rr["path"]))
        assert sha(b)==rr["sha256"] and len(b)==rr["bytes"]
        assert b==(raw(P/"profile/installation.json") if stream=="stdout" else b"")
        extra.append({"role":phase+"/"+stream,"path":rr["path"],"bytes":len(b),"sha256":sha(b)})
    a=accepted if phase=="install" else combined
    ap=a["observerProvider"]; b=raw(pathlib.Path(ap["path"]))
    assert sha(b)==ap["sha256"] and len(b)==ap["bytes"]
    op=json.loads(b)
    assert op["ok"] is True and op["job"]["status"]=="succeeded" and op["job"]["exit_code"]==0 and op["job"]["id"]==a["observerJob"]
    extra.append({"role":phase+"/observerProvider","path":ap["path"],"bytes":len(b),"sha256":sha(b)})
    outcomes.append({"phase":phase,"pid":r["pid"],"pgid":r["pgid"],"job":job["id"],"startedUTC":r["startedUTC"],"finishedUTC":r["finishedUTC"],"elapsedSeconds":r["elapsedSeconds"],"returncode":r["returncode"],"observedProcesses":len(r["observedProcesses"]),"pairedObservationTimes":[x["atUTC"] for x in o["observations"]],"naturalTerminal":True,"embeddedResultAndPostrunExact":True,"stdoutByteExactInstallationReceipt":True,"stderrEmpty":True})
oi,oc=observations["install"],observations["check"]
for key in ("sourceInventory","protectedInventory","toolInventory","installedLeafInventory"):assert oi[key]==oc[key],key
assert oi["installedLeafInventory"]==accepted["installedLeafInventory"]
assert oc["acceptedInstallLeafIdentitiesPreserved"] is True and oc["originalCheckOutcome"]==0 and oi["originalCheckOutcome"] is None
for key,path in installation["generatedSHA256"].items():
    packetpath={"Package.swift":"profile/Package.swift","docs/agent-sdk/unified-package-manifest.json":"profile/unified-package-manifest.json"}[key]
    assert path==files[packetpath]["sha256"],key
assert "docs/agent-sdk/unified-package-manifest.json" in installation["generatedSHA256"]
assert len(installation["products"])==7 and set(installation["products"])==set(accepted["products"])==set(profile["selectedProducts"])==set(profile["products"])
targets=re.findall(r'^\s*\.target\(\s*\n\s*name:\s*"([^"]+)"',package,re.M)
products=re.findall(r'^\s*\.library\(name:\s*"([^"]+)"',package,re.M)
remotes=re.findall(r'^\s*\.package\(url:\s*"([^"]+)"',package,re.M)
assert len(targets)==len(set(targets))==profile["targets"]==accepted["localTargets"]==24
assert set(targets)==set(installation["targetOwners"])
assert len(products)==7 and set(products)==set(installation["products"])
assert len(remotes)==5 and remotes==accepted["directRemotePackages"]
assert len(profile["inputs"])==accepted["originalInputManifestHashesVerified"]==22
assert profile["applicationModule"] is None and profile["applicationSourceCount"]==0
assert profile["localPackageEdgesRemaining"]==profile["localPackageEdgesInClosure"]==0 and profile["retainedPackages"]==[]
assert installation["binaryTargets"]==installation["managedNativeTargets"]==[]
assert ".binaryTarget(" not in package and ".package(path:" not in package
for leaf in ("nativeGeneration","XcodeGen","nativeBuild","elevenNativeUIMethods","physicalDevice"):assert combined[leaf]=="NOT_RUN"
assert mf["newExecution"] is False and mf["nativeStatus"]=="NOT_RUN" and cm["newTestOrInstallRuns"]==0
readme=raw(P/"README.md").decode()
for text in ("docs/agent-sdk/unified-package-manifest.json","eleven native UI","remain NOT_RUN","initial evidence-copy attempt","later integration commit"):assert text in readme
out={"schema":"INDEPENDENT_SELECTED_PROFILE_PUBLICATION_CHECKS_1","atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"packetPath":str(P),"manifestSHA256":sha(mfraw),"packetFiles":16,"payloadCount":15,"payloadBytes":sum(x["bytes"] for x in files.values()),"totalPublicBytes":sum(x["bytes"] for x in files.values())+len(mfraw),"copyCount":13,"allPayloadHashesAndModesExact":True,"allOriginalCopiesByteExact":True,"membershipExact":True,"sourceRevisions":{"sdk":combined["sdkRevision"],"hanlin":combined["hanlinRevision"]},"outcomes":outcomes,"sameSource53Protected205Tool6AndInstalled3AcrossBothObservations":True,"profile":{"products":products,"localTargets":targets,"directRemotePackages":remotes,"inputManifests":22,"actualGeneratedManifestPath":"docs/agent-sdk/unified-package-manifest.json","applicationSources":0,"binaryTargets":[],"managedNativeTargets":[]},"additionalRawReferences":extra,"acceptedCombinedReceiptSHA256":files["ROOT-INSTALL-AND-CHECK-ACCEPTANCE.json"]["sha256"],"nativeStatus":"NOT_RUN","newOperationalExecutions":0,"status":"NO_BLOCKING_SCOPED_PUBLICATION_FINDING"}
print(json.dumps(out,sort_keys=True))
