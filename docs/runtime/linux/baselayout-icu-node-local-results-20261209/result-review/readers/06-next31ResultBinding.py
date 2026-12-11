import pathlib,json,hashlib,base64,datetime,urllib.parse
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81")
sourceRoot=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
snap=json.loads((root/"observations/01-frozen-payload-map.json").read_text());F={r["path"]:r for r in snap["files"]}
canonical=json.loads((root/"observations/03-canonical-and-source-binding.json").read_text())
C=canonical["canonicalReferences"];P=canonical["reusedSourceBinding"]["profiles"]
def j(path):return json.loads(F[path]["text"])
def ident(path):return {k:F[path][k] for k in ("path","bytes","sha256","gitBlobID")}
def data(path):return F[path]["text"].encode()
def ts(value):return datetime.datetime.fromisoformat(value)
def strict_pairs(pairs):
    result={}
    for key,value in pairs:
        assert key not in result,"Duplicate retained API JSON key"
        result[key]=value
    return result
def cref(ref):return C[ref["gitCommit"]+":"+ref["path"]]
refs=j("canonical-input-references.json");closure=j("closure.json");ledger=j("ledger-delta.json")
copy=j("copy-map.json")["copies"]
assert len(copy)==183 and len({x["path"] for x in copy})==183
for row in copy:assert row["bytes"]==F[row["path"]]["bytes"] and row["sha256"]==F[row["path"]]["sha256"]
rawCopies=[x for x in copy if x["path"].startswith(("alpine-baselayout/","icu/","nodejs/"))]
assert len(rawCopies)==182
assert [x["path"] for x in copy if x not in rawCopies]==["analysis/retain-result-text.py"]
byOrigin={x["origin"]:x for x in copy}
canonicalByOrigin={x["privateOriginalPath"]:x["canonical"] for x in refs["references"]}
assert len(canonicalByOrigin)==12
batch=cref(refs["sourceBatch"])["record"]
auth=cref(refs["rootAuthorization"])["record"]
assert auth["sourceCommit"]==snap["commit"] or auth["sourceCommit"]=="d30e9ee98b56263bf6fdc29b8bd4020cae36b6d6"
assert auth["sourceReviewSHA256"]=="97d6e09a84a8c083b3a4e8887afd09db6c882a9a30cf5fa65db16fa55a650408"
assert auth["status"]=="AUTHORIZED_ONCE_NOT_YET_EXECUTED" and not auth["automaticRetry"]
assert auth["maximumTotalRequests"]==31 and auth["publicationBoundary"]["readbackVerified"]
priorPath=sourceRoot/"observations/03-exact-recipe-and-ledger-reference-binding.json"
priorBytes=priorPath.read_bytes()
assert hashlib.sha256(priorBytes).hexdigest()=="487a1e50367136face41d7f0e593299791b39ef73667f8f544d2c951c3a568ec"
prior=json.loads(priorBytes)
cumulative=cref(refs["previousFullCustodyBinding"])["record"]
oldKeys={(x["origin"],x["filename"],x["declaredSHA512"]) for x in prior["reusedLedger"]["originalReferencedKeys"]}
assert len(oldKeys)==76
for step in reversed(cumulative["savedAdditiveChainNewestFirst"]):
    assert step["accounting"]["withReferencedCustodyBefore"]==len(oldKeys)
    more={(x["origin"],x["filename"],x["declaredSHA512"]) for x in step["rows"]}
    assert len(more)==len(step["rows"]) and not oldKeys&more
    oldKeys.update(more);assert len(oldKeys)==step["accounting"]["withReferencedCustodyAfter"]
assert len(oldKeys)==117
assert prior["reusedLatestAcceptedResult"]["ledgerRecord"]["literalChecksumRowAccountingOnly"]["archiveFilenameHintsWithoutCustodyAfter"]==32
expectedKeys={(x["origin"],x["filename"],x["declaredSHA512"]) for x in cumulative["selectedRows"]}
assert len(expectedKeys)==31 and not expectedKeys&oldKeys
rowsByKey={(r["originPackage"],r["declaredFilename"],r["declaredSHA512"]):r for r in ledger["rows"]}
assert len(rowsByKey)==len(ledger["rows"])==31 and set(rowsByKey)==expectedKeys
allRows=[];profileResults=[];capturePayloads=0;previousCloseout=None
for name,count in (("alpine-baselayout",12),("icu",4),("nodejs",15)):
    p=P[name];base=name+"/capture/";d=name+"/dispatch/"
    summary=j(base+"summary.json");marker=j(base+"one-campaign-marker.json");cm=j(base+"manifest.json")
    start=j(d+"dispatch-start.json");result=j(d+"dispatch-result.json");close=j(d+"root-closeout.json");job=j(d+"sentinel-job.json")["job"]
    specRef=next(x["canonical"] for x in refs["references"] if x["privateOriginalPath"]==p["outputRoot"]+"/specification.json")
    spec=cref(specRef)["record"];expected=spec["inputs"];limits=spec["limits"]
    assert expected==p["selectedInputs"] and len(expected)==count
    assert marker["limits"]==limits==p["limits"]
    assert marker["aportsCommit"]==p["aportsCommit"] and marker["recipeSHA256"]==p["recipeSHA256"] and marker["recipeGitBlob"]==p["recipeGitBlob"]
    assert marker["collectorSHA256"]==summary["collectorSHA256"]==result["collectorSHA256"]==start["collectorSHA256"]==p["sourceSHA256"]
    assert marker["specSHA256"]==summary["specSHA256"]==result["specSHA256"]==start["specSHA256"]==p["specSHA256"]
    assert marker["controllerCommit"]==summary["controllerCommit"]==result["expectedCommit"]=="d30e9ee98b56263bf6fdc29b8bd4020cae36b6d6"
    assert marker["externalCredentialsUsed"] is False and marker["proxyEnvironmentIgnored"] is True
    assert marker["sourceShellEvaluation"] is False and marker["runtimeOrTestOrArchiveOrSignatureOrIndexExecution"] is False
    assert marker["hostFreeBytesAtStart"]>=limits["minimum_host_free_bytes"]
    assert summary["failure"] is None and summary["inputsNotStarted"]==[] and summary["authenticatedInputs"]==summary["requestsStarted"]==count
    assert summary["automaticRetries"]==summary["alternateRequests"]==summary["sourceArchivesFetched"]==0
    assert summary["redirectsAllowed"] is False and summary["durationSeconds"]<limits["work_seconds"]
    for k in ("G0Approved","legalClearance","securityClearance","productAcceptance","distributionAllowed","sourceShellEvaluated","sourcePatchesApplied","securityBehaviorOrReproducerExecuted"):
        assert summary[k] is False
    assert len(cm["files"])==count*5+4 and len({x["path"] for x in cm["files"]})==len(cm["files"])
    for row in cm["files"]:
        pure=pathlib.PurePosixPath(row["path"])
        assert not pure.is_absolute() and ".." not in pure.parts
        origin=p["outputRoot"]+"/"+row["path"]
        if origin in byOrigin:
            bound=byOrigin[origin]
        else:
            assert origin in canonicalByOrigin
            bound=canonicalByOrigin[origin]
        assert row["bytes"]==bound["bytes"] and row["sha256"]==bound["sha256"]
    capturePayloads+=len(cm["files"])
    captureBytes=sum(x["bytes"] for x in cm["files"]);assert captureBytes<limits["maximum_owned_bytes"]
    requestDirs=sorted({path.rsplit("/",1)[0] for path in F if path.startswith(base+"requests/") and path.endswith("/request.json")})
    assert len(requestDirs)==count
    totalDecoded=0;totalResponse=0;previousRequestEnd=None;progress=[json.loads(line) for line in F[d+"collector.stdout"]["text"].splitlines()]
    assert len(progress)==count+1
    for number,expectedInput in enumerate(expected,1):
        filename=expectedInput["filename"];requestDir=base+"requests/"+f"{number:02d}-"+filename
        assert requestDir in requestDirs
        rq=j(requestDir+"/request.json");rp=j(requestDir+"/response-receipt.json");a=j(requestDir+"/authenticated-source.json")
        raw=data(requestDir+"/response.body");decoded=data(requestDir+"/decoded-source.txt")
        api=json.loads(raw,object_pairs_hook=strict_pairs)
        assert type(api["size"]) is int and 0<=api["size"]<=limits["maximum_decoded_bytes"]
        assert api["encoding"]=="base64" and len(api["content"])==4*((api["size"]+2)//3)
        assert base64.b64decode(api["content"],validate=True)==decoded and len(decoded)==api["size"]
        sha256=hashlib.sha256(decoded).hexdigest();sha512=hashlib.sha512(decoded).hexdigest()
        blob=hashlib.sha1(b"blob "+str(len(decoded)).encode()+b"\0"+decoded).hexdigest()
        assert api["file_name"]==a["file_name"]==filename
        assert api["file_path"]==a["file_path"]==rq["expectedPath"]==expectedInput["path"]
        assert api["ref"]==api["commit_id"]==a["ref"]==a["commit_id"]==rq["expectedAportsCommit"]==p["aportsCommit"]
        assert api["content_sha256"]==a["content_sha256"]==a["decodedSHA256"]==rp["decodedSourceSHA256"]==sha256
        assert api["blob_id"]==a["blob_id"]==a["computedGitBlob"]==rp["gitBlob"]==blob
        assert a["decodedSHA512"]==rp["decodedSourceSHA512"]==rq["expectedRecipeSHA512"]==expectedInput["expectedSHA512FromExactRecipe"]==sha512
        assert a["decodedBytes"]==a["size"]==rp["decodedSourceBytes"]==len(decoded)
        assert a["originalRecipeSHA512Verified"] is True and a["encoding"]=="base64"
        assert rq["number"]==number and rq["origin"]==name and rq["method"]=="GET"
        assert rq["url"]==rp["responseURL"]==expectedInput["url"]
        assert rq["url"].startswith("https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/")
        assert rq["authorizationOrCookiesSent"] is False and rq["redirectsAllowed"] is False and rq["retries"]==0 and rq["requestDeadlineSeconds"]==20
        assert set(rq["requestHeaders"])=={"Accept","Accept-Encoding","User-Agent"} and rq["requestHeaders"]["Accept-Encoding"]=="identity"
        assert rp["httpStatus"]==200 and rp["error"] is None and rp["responseBodyComplete"] is True
        assert rp["responseBodyBytes"]==rp["responseBytesObserved"]==len(raw)<=limits["maximum_response_bytes"]
        assert rp["responseBodySHA256"]==hashlib.sha256(raw).hexdigest() and rp["durationSeconds"]<=20
        assert rp["aggregateResponseBytesBefore"]==totalResponse
        totalResponse+=len(raw);totalDecoded+=len(decoded)
        assert rp["aggregateResponseBytesAfter"]==totalResponse
        assert totalResponse<=limits["maximum_aggregate_response_bytes"] and totalDecoded<=limits["maximum_aggregate_decoded_bytes"]
        headers=rp["safeHeaders"]
        fieldMap={"x-gitlab-file-name":"file_name","x-gitlab-file-path":"file_path","x-gitlab-blob-id":"blob_id","x-gitlab-commit-id":"commit_id","x-gitlab-last-commit-id":"last_commit_id","x-gitlab-ref":"ref","x-gitlab-content-sha256":"content_sha256","x-gitlab-encoding":"encoding","x-gitlab-size":"size"}
        for header,field in fieldMap.items():
            if header in headers:assert headers[header]==str(api[field])
        assert all(headers[k]==v for k,v in a["matchedSafeIdentityHeaders"].items())
        assert a["last_commit_id"]==api["last_commit_id"] and a["execute_filemode"]==api["execute_filemode"]
        assert ts(summary["startedAtUTC"])<=ts(rq["startedAtUTC"])<=ts(rp["finishedAtUTC"])<=ts(summary["finishedAtUTC"])
        if previousRequestEnd is not None:assert ts(rq["startedAtUTC"])>=previousRequestEnd
        previousRequestEnd=ts(rp["finishedAtUTC"])
        si=summary["inputs"][number-1]
        assert si["filename"]==filename and si["requestNumber"]==number and si["origin"]==name
        assert si["decodedSHA256"]==sha256 and si["decodedSHA512"]==sha512 and si["gitBlob"]==blob and si["decodedBytes"]==len(decoded)
        assert si["expectedAportsCommit"]==p["aportsCommit"] and si["expectedPath"]==expectedInput["path"] and si["expectedRecipeSHA512"]==sha512
        assert si["decodedSourcePath"]==f"requests/{number:02d}-{filename}/decoded-source.txt" and si["requestDirectory"]==f"requests/{number:02d}-{filename}"
        assert si["httpStatus"]==200 and si["status"]==rp["status"]=="AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT"
        assert progress[number-1]=={"aggregateDecodedBytes":totalDecoded,"aggregateResponseBytes":totalResponse,"event":"support_file_closed","filename":filename,"requestsCompleted":number,"status":"AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT"}
        key=(name,filename,sha512);lr=rowsByKey[key]
        assert key not in oldKeys and lr["aportsRevision"]==p["aportsCommit"] and lr["recipeSHA256"]==p["recipeSHA256"]
        assert lr["bytes"]==len(decoded) and lr["sha256"]==sha256 and lr["gitBlob"]==blob and lr["actualHTTPStatus"]==200
        assert lr["retainedAuthentication"]==requestDir+"/authenticated-source.json" and lr["retainedDecodedText"]==requestDir+"/decoded-source.txt"
        assert lr["previousCustody"]=="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE" and lr["currentCustody"]=="ORIGINAL_LOCAL_TEXT_API_AND_RECIPE_SHA512_VERIFIED"
        assert lr["summary"]["path"]==base+"summary.json" and lr["summary"]["bytes"]==F[base+"summary.json"]["bytes"] and lr["summary"]["sha256"]==F[base+"summary.json"]["sha256"]
        allRows.append({"profile":name,"filename":filename,"bytes":len(decoded),"responseBytes":len(raw),"sha256":sha256,"declaredSHA512":sha512,"gitBlob":blob,"aportsCommit":p["aportsCommit"],"httpStatus":200,"responseBodySHA256":hashlib.sha256(raw).hexdigest(),"requestDirectory":requestDir,"rowBindingVerified":True})
    assert summary["aggregateDecodedBytes"]==totalDecoded and summary["aggregateResponseBytes"]==totalResponse
    assert progress[-1]=={"aggregateDecodedBytes":totalDecoded,"aggregateResponseBytes":totalResponse,"authenticatedInputs":count,"event":"campaign_closed","failure":None,"requestsStarted":count,"status":summary["status"],"summarySHA256":F[base+"summary.json"]["sha256"]}
    assert job["status"]=="succeeded" and job["exit_code"]==result["exitCode"]==0 and job["error"] is None and job["output_truncated"] is False
    assert job["timeout_s"]==660 and json.loads(job["output"])==result
    assert result["actions"]==[] and result["retryCount"]==0 and result["ownedLeaderExited"] is True
    assert result["sourceUnchangedAfter"] is True and result["specUnchangedAfter"] is True
    assert result["outerProcessDeadlineSeconds"]==600 and result["terminationGraceSeconds"]==10 and result["killGraceSeconds"]==5
    assert result["elapsedSeconds"]<600 and result["independentSourceReviewSHA256"]==auth["sourceReviewSHA256"]
    for key,value in start.items():assert result[key]==value
    for stream in ("stdout","stderr"):
        entry=F[d+"collector."+stream];assert result["collector."+stream]["bytes"]==entry["bytes"] and result["collector."+stream]["sha256"]==entry["sha256"]
    assert F[d+"collector.stderr"]["bytes"]==0
    assert start["argv"][:4]==["/usr/bin/nice","-n","19","/Applications/Xcode.app/Contents/Developer/usr/bin/python3"]
    assert start["argv"][5:]==["--execute-authorized-once","--expected-commit",auth["sourceCommit"],"--expected-spec-sha256",p["specSHA256"]]
    assert start["argv"][4].endswith("/"+name+"/collect_support.py")
    assert not set(start["environment"])&{"GH_TOKEN","GH_ENTERPRISE_TOKEN","GITHUB_TOKEN","AWS_SECRET_ACCESS_KEY","SSH_AUTH_SOCK"}
    assert close["jobID"]==job["id"] and close["normalLeaderReaped"] and close["savedPID"]==result["pid"]==result["pgid"]
    assert close["laterNumericPIDProbe"]=={"exit":1,"stdout":"","stderr":""} and close["tmpEmpty"] is True
    assert close["arbitraryDescendantClearanceClaimed"] is False and close["acceptedForSerialNextDecision"] is True and close["sourceAndSpecUnchanged"] is True
    assert close["freeDiskBytesForNextDecision"]>=close["rootRequiredFreeBytes"]==auth["rootRequiredFreeBytesIncludingEnvelope"]
    assert close["summarySHA256"]==F[base+"summary.json"]["sha256"] and close["captureManifestSHA256"]==F[base+"manifest.json"]["sha256"]
    assert close["terminalSHA256"]==F[d+"sentinel-job.json"]["sha256"] and close["dispatchSHA256"]==F[d+"dispatch-result.json"]["sha256"]
    assert close["authenticatedInputs"]==count and close["capturePayloadsVerified"]==len(cm["files"]) and close["decodedBytes"]==totalDecoded and close["responseBytes"]==totalResponse
    assert ts(auth["authorizedUTC"])<ts(result["startedUTC"])<=ts(summary["startedAtUTC"])<=ts(summary["finishedAtUTC"])<=ts(result["finishedUTC"])<=ts(close["closedUTC"])
    if previousCloseout is not None:assert ts(result["startedUTC"])>previousCloseout
    previousCloseout=ts(close["closedUTC"])
    attempt=next(x for x in closure["attempts"] if x["profile"]==name)
    assert attempt["jobID"]==job["id"] and attempt["decodedBytes"]==totalDecoded and attempt["rawResponseBytes"]==totalResponse
    assert attempt["summary"]["sha256"]==F[base+"summary.json"]["sha256"] and attempt["terminal"]["sha256"]==F[d+"sentinel-job.json"]["sha256"]
    profileResults.append({"profile":name,"authenticatedInputs":count,"decodedBytes":totalDecoded,"responseBytes":totalResponse,"capturePayloads":len(cm["files"]),"capturePayloadBytes":captureBytes,"collectorSeconds":summary["durationSeconds"],"outerSeconds":result["elapsedSeconds"],"sentinelSeconds":job["duration_s"],"jobID":job["id"],"outerStartedUTC":result["startedUTC"],"outerFinishedUTC":result["finishedUTC"],"rootClosedUTC":close["closedUTC"],"sourceSHA256":p["sourceSHA256"],"specSHA256":p["specSHA256"],"summary":ident(base+"summary.json"),"dispatch":ident(d+"dispatch-result.json"),"terminal":ident(d+"sentinel-job.json"),"cleanup":ident(d+"root-closeout.json"),"signalActions":[],"normalLeaderReaped":True,"laterNumericPIDAbsentRecorded":True,"tmpEmptyRecorded":True,"arbitraryDescendantClearance":False})
assert len(allRows)==31 and capturePayloads==167
assert sum(x["decodedBytes"] for x in profileResults)==closure["decodedOriginalSourceTextBytes"]==38639
assert sum(x["responseBytes"] for x in profileResults)==closure["rawAPIResponseBytes"]==65699
assert ledger["excludedDeclaredInputs"]==batch["excludedDeclaredInputs"] and len(ledger["excludedDeclaredInputs"])==8
assert all((x["originPackage"],x["filename"],x["declaredSHA512"]) not in rowsByKey for x in ledger["excludedDeclaredInputs"])
account=ledger["literalChecksumRowAccountingOnly"]
assert account=={"archiveFilenameHintsWithoutCustodyAfter":32,"archiveFilenameHintsWithoutCustodyBefore":32,"originalFrozenWithReferencedCustody":76,"total":266,"withReferencedCustodyAfter":148,"withReferencedCustodyBefore":117,"withoutReferencedCustodyAfter":118,"withoutReferencedCustodyBefore":149}
assert len(oldKeys|expectedKeys)==148 and ledger["newDistinctRows"]==31 and ledger["priorSnapshotModified"] is False
for k in ("completeCorrespondingSource","buildInputCompletenessEstablished","noticeInventoryComplete","productAcceptance","distributionAllowed","sourceCodeBehaviorAnalyzed","sourceDeclarationsReparsedOrEvaluated"):assert ledger[k] is False
history=j("analysis/schema-reading-observation.json")
assert history["currentResultReaderAttemptNumber"]==1 and history["currentResultReaderHistory"]==[] and history["collectorOrOperationReplayed"] is False
out={"schema":1,"status":"ALL_31_RETAINED_REQUEST_PAYLOAD_LEDGER_BINDINGS_CONSISTENT","completedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"sourceCommit":auth["sourceCommit"],"resultCommit":snap["commit"],"profiles":profileResults,"rows":allRows,"originalCapturePayloads":167,"publicOriginalRawCopies":182,"savedReaderSourceCopySeparate":1,"canonicalReferenceRows":12,"totalDecodedBytes":38639,"totalResponseBytes":65699,"ledger":account,"eightExclusionsUnchanged":True,"serialPredecessorCloseoutBeforeSuccessorStart":True,"sourceReviewSHA256":auth["sourceReviewSHA256"],"rootAuthorizationSHA256":refs["rootAuthorization"]["sha256"],"reviewMethod":{"retainedAPIBase64AndDigestReconciliation":True,"collectorImportOrInvocation":False,"newHTTP":0,"newJobOrProcessQueries":0,"newSignatureOrIndexScan":0,"newArchiveReads":0,"newTestsOrNativeRuns":0},"cleanupLimit":"Saved normal leader reap, one later numeric PID absence and owned tmp-empty observations only; no start-time-qualified descendant or host-wide clearance.","historicalReaderFailuresNotReattributed":True,"currentOwnerClosureReaderFailure":False}
p=root/"observations/04-actual-record-bindings.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
with p.open("xb") as f:f.write(b)
print(json.dumps({"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"status":out["status"],"profiles":profileResults,"totalDecodedBytes":38639,"totalResponseBytes":65699,"ledger":account,"capturePayloads":167,"newRequests":0},sort_keys=True))
