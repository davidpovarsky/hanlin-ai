import json,pathlib,hashlib,datetime,collections
root=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81")
cap=json.loads((root/"observations/02-frozen-payload-record-map.json").read_text())
R=cap["records"]
C=json.loads((root/"observations/03-canonical-and-ledger-reference-records.json").read_text())["records"]
def doc(p):return R[p]["record"]
def role(n):return next(v["record"] for v in C.values() if n in v["roles"])
def canonical(p):return next(v for v in C.values() if v["reference"]["path"]==p)
def identity(v):return {"bytes":v["bytes"],"sha256":v["sha256"]}
def dt(s):return datetime.datetime.fromisoformat(s)
closure=doc("closure.json");ledger=doc("ledger-delta.json");refs=doc("canonical-input-references.json")
original=role("originalSourceLedger");cumulative=role("previousFullCustodyBinding")
sourceReview=role("sourceReview");authorization=role("rootAuthorization")
assert sourceReview["disposition"]=="NO_BLOCKING_SOURCE_FINDINGS_FOR_FROZEN_NPM_PIP_LOCAL_INPUT_PROFILES"
assert not sourceReview["blockingFindings"]
assert authorization["sourceReviewSHA256"]==closure["sourceReview"]["sha256"]==refs["sourceReview"]["sha256"]
assert authorization["sourceCommit"]==closure["sourceCommit"]=="a69f2a2c34c51d64daaf2e19266d7e105434c39c"
assert authorization["maximumTotalRequests"]==3 and authorization["order"]==["npm","py3-pip"]
assert not authorization["automaticRetry"] and authorization["stopAfterFirstNonAcceptingOrUnknown"]
assert len(refs["references"])==8 and refs["rootCanonicalSourcePeerOuterPayloadsRecopied"] is False
for ref in refs["references"]:
    assert ref["byteIdentityVerifiedAtClosure"] is True and ref["payloadRecopiedToPublicResult"] is False
    row=canonical(ref["canonical"]["path"]);assert identity(row)==identity(ref["canonical"])
assert cap["fileCount"]==43 and cap["totalBytes"]==162129 and cap["gitBlobParity"]
copyMap=doc("copy-map.json")["copies"]
assert len(copyMap)==34
for row in copyMap:assert identity(row)==identity(R[row["path"]])
assert sum(x["path"]!="analysis/retain-result-text.py" for x in copyMap)==33
all_original={}
groups={}
custody_counts=collections.Counter()
for group in original["originGroups"]:
    groups[group["originPackage"]]=group
    for row in group["literalChecksumRows"]:
        key=(group["originPackage"],row["filename"],row["declaredSHA512"])
        assert key not in all_original
        all_original[key]=row
        custody_counts[row["custody"]]+=1
assert len(all_original)==original["counts"]["literalChecksumRows"]==266
missing_status="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE"
prior={key for key,row in all_original.items() if row["custody"]!=missing_status}
assert len(prior)==76
chain=[]
for step in reversed(cumulative["savedAdditiveChainNewestFirst"]):
    a=step["accounting"];before=len(prior)
    assert a["total"]==266 and a["withReferencedCustodyBefore"]==before
    keys=[(x["origin"],x["filename"],x["declaredSHA512"]) for x in step["rows"]]
    assert len(keys)==len(set(keys)) and not set(keys)&prior and set(keys)<=set(all_original)
    prior.update(keys)
    assert a["withReferencedCustodyAfter"]==len(prior) and a["withoutReferencedCustodyAfter"]==266-len(prior)
    chain.append({"before":before,"after":len(prior),"added":len(keys),"referenceSHA256":step["reference"]["sha256"]})
assert len(prior)==cumulative["custodiedRowsBefore"]==114 and cumulative["missingRowsBefore"]==152
latest=cumulative["savedAdditiveChainNewestFirst"][0]
assert latest["reference"]==ledger["precedingAdditiveDelta"] and latest["accounting"]==role("precedingAdditiveDelta")["literalChecksumRowAccountingOnly"]
expectedSelected={(x["origin"],x["filename"],x["declaredSHA512"]) for x in cumulative["selectedRows"]}
assert len(expectedSelected)==3 and all(x["alreadyReferenced"] is False for x in cumulative["selectedRows"])
assert expectedSelected<=set(all_original) and not expectedSelected&prior
actualRows=[];attemptRows=[];capturePayloadCount=0;allRaw=0;allDecoded=0;serial=[]
for profile,expected_count in [("npm",2),("py3-pip",1)]:
    summary=doc(profile+"/capture/summary.json")
    manifest=doc(profile+"/capture/manifest.json")
    marker=doc(profile+"/capture/one-campaign-marker.json")
    dispatch=doc(profile+"/dispatch/dispatch-result.json")
    start=doc(profile+"/dispatch/dispatch-start.json")
    terminal=doc(profile+"/dispatch/sentinel-job.json")
    job=terminal["job"];cleanup=doc(profile+"/dispatch/root-closeout.json")
    scoped=role(profile+"-sourceScope")
    specRow=next(v for v in C.values() if v["reference"]["path"].endswith("/"+profile+"/specification.json"))
    spec=specRow["record"];limits=spec["limits"]
    collector=next(v for v in C.values() if v["reference"]["path"].endswith("/"+profile+"/collect_support.py"))
    attempt=next(x for x in closure["attempts"] if x["profile"]==profile)
    assert len(summary["inputs"])==summary["authenticatedInputs"]==summary["requestsStarted"]==len(spec["inputs"])==expected_count
    assert summary["failure"] is None and summary["inputsNotStarted"]==[]
    assert summary["automaticRetries"]==summary["alternateRequests"]==summary["sourceArchivesFetched"]==0
    for key in ["G0Approved","distributionAllowed","legalClearance","productAcceptance","redirectsAllowed","securityBehaviorOrReproducerExecuted","securityClearance","sourcePatchesApplied","sourceShellEvaluated"]:
        assert summary[key] is False,key
    assert summary["collectorSHA256"]==dispatch["collectorSHA256"]==marker["collectorSHA256"]==spec["collector_sha256"]==collector["sha256"]
    assert summary["specSHA256"]==dispatch["specSHA256"]==marker["specSHA256"]==specRow["sha256"]
    assert summary["controllerCommit"]==dispatch["expectedCommit"]==marker["controllerCommit"]==closure["sourceCommit"]
    assert marker["limits"]==limits and marker["aportsCommit"]==scoped["aportsRevision"]
    assert marker["recipeSHA256"]==scoped["exactRecipe"]["sha256"]==groups[profile]["exactRecipe"]["sha256"]
    assert marker["recipeGitBlob"]==groups[profile]["exactRecipe"]["gitBlob"]
    assert marker["externalCredentialsUsed"] is False and marker["sourceShellEvaluation"] is False and marker["runtimeOrTestOrArchiveOrSignatureOrIndexExecution"] is False
    assert marker["hostFreeBytesAtStart"]>=limits["minimum_host_free_bytes"]
    assert limits["maximum_requests"]==expected_count and limits["request_seconds"]==20
    assert limits["work_seconds"]==570 and limits["closeout_reserve_seconds"]==30 and limits["campaign_seconds"]==600
    assert limits["maximum_decoded_bytes"]==1048576 and limits["maximum_aggregate_decoded_bytes"]==8388608
    assert limits["maximum_response_bytes"]==2097152 and limits["maximum_aggregate_response_bytes"]==16777216 and limits["maximum_owned_bytes"]==67108864
    privateByPath={x["privateOriginalPath"]:x["canonical"] for x in refs["references"]}
    for item in manifest["files"]:
        publicKey=profile+"/capture/"+item["path"]
        if publicKey in R: assert identity(R[publicKey])==identity(item),publicKey
        else:
            assert item["path"] in ["collector.py","specification.json"]
            assert identity(privateByPath[spec["output_root"]+"/"+item["path"]])==identity(item)
        capturePayloadCount+=1
    for k,v in start.items():assert dispatch[k]==v,k
    assert dispatch["exitCode"]==0 and dispatch["ownedLeaderExited"] is True and dispatch["retryCount"]==0 and dispatch["actions"]==[]
    assert dispatch["sourceUnchangedAfter"] is True and dispatch["specUnchangedAfter"] is True
    assert dispatch["outerProcessDeadlineSeconds"]==600 and dispatch["terminationGraceSeconds"]==10 and dispatch["killGraceSeconds"]==5
    assert dispatch["independentSourceReviewSHA256"]==closure["sourceReview"]["sha256"]
    assert dispatch["argv"][:3]==["/usr/bin/nice","-n","19"] and "--execute-authorized-once" in dispatch["argv"]
    assert dispatch["argv"][dispatch["argv"].index("--expected-commit")+1]==closure["sourceCommit"]
    assert dispatch["argv"][dispatch["argv"].index("--expected-spec-sha256")+1]==specRow["sha256"]
    assert terminal["ok"] and job["status"]=="succeeded" and job["exit_code"]==0 and job["error"] is None and job["output_truncated"] is False and job["timeout_s"]==660
    assert json.loads(job["output"])==dispatch
    assert job["id"]==cleanup["jobID"]==attempt["jobID"]
    assert identity(R[profile+"/dispatch/collector.stdout"])==dispatch["collector.stdout"]
    assert identity(R[profile+"/dispatch/collector.stderr"])==dispatch["collector.stderr"] and R[profile+"/dispatch/collector.stderr"]["bytes"]==0
    assert cleanup["normalLeaderReaped"] is True and cleanup["tmpEmpty"] is True and cleanup["sourceAndSpecUnchanged"] is True
    assert cleanup["savedPID"]==dispatch["pid"]==dispatch["pgid"]==attempt["pid"]
    assert cleanup["laterNumericPIDProbe"]=={"exit":1,"stdout":"","stderr":""}
    assert cleanup["acceptedForSerialNextDecision"] is True and cleanup["arbitraryDescendantClearanceClaimed"] is False
    assert cleanup["freeDiskBytesForNextDecision"]>=cleanup["rootRequiredFreeBytes"]==authorization["rootRequiredFreeBytesIncludingEnvelope"]
    assert cleanup["dispatchSHA256"]==R[profile+"/dispatch/dispatch-result.json"]["sha256"]==attempt["dispatch"]["sha256"]
    assert cleanup["terminalSHA256"]==R[profile+"/dispatch/sentinel-job.json"]["sha256"]==attempt["terminal"]["sha256"]
    assert cleanup["summarySHA256"]==R[profile+"/capture/summary.json"]["sha256"]==attempt["summary"]["sha256"]
    assert cleanup["captureManifestSHA256"]==R[profile+"/capture/manifest.json"]["sha256"]==attempt["originalCaptureManifest"]["sha256"]
    assert cleanup["capturePayloadsVerified"]==len(manifest["files"])==attempt["originalCapturePayloadCount"]
    assert dt(authorization["authorizedUTC"])<dt(job["started_at"])<=dt(dispatch["startedUTC"])<=dt(summary["startedAtUTC"])<=dt(summary["finishedAtUTC"])<=dt(dispatch["finishedUTC"])<=dt(job["finished_at"])<dt(cleanup["closedUTC"])
    lines=[json.loads(x) for x in R[profile+"/dispatch/collector.stdout"]["text"].splitlines()]
    assert len(lines)==expected_count+1
    raw=decoded=0;previousEnd=summary["startedAtUTC"]
    for n,(item,declared) in enumerate(zip(summary["inputs"],spec["inputs"]),1):
        directory=profile+"/capture/"+item["requestDirectory"]
        request=doc(directory+"/request.json");response=doc(directory+"/response-receipt.json");auth=doc(directory+"/authenticated-source.json");api=doc(directory+"/response.body");source=R[directory+"/decoded-source.txt"];body=R[directory+"/response.body"]
        key=(profile,declared["filename"],declared["expectedSHA512FromExactRecipe"])
        assert key in expectedSelected and all_original[key]["custody"]==missing_status
        assert request["number"]==item["requestNumber"]==n and request["origin"]==item["origin"]==profile
        assert declared["filename"]==item["filename"]==api["file_name"]==auth["file_name"]
        assert declared["path"]==request["expectedPath"]==item["expectedPath"]==api["file_path"]==auth["file_path"]
        assert request["expectedAportsCommit"]==item["expectedAportsCommit"]==api["ref"]==api["commit_id"]==auth["ref"]==auth["commit_id"]==scoped["aportsRevision"]
        assert request["url"]==declared["url"]==response["responseURL"]
        assert request["url"].startswith("https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/") and request["url"].endswith("?ref="+scoped["aportsRevision"])
        assert request["method"]=="GET" and request["authorizationOrCookiesSent"] is False and request["redirectsAllowed"] is False and request["retries"]==0 and request["requestDeadlineSeconds"]==20
        assert response["httpStatus"]==item["httpStatus"]==200 and response["error"] is None and response["responseBodyComplete"] is True
        assert response["responseBodyBytes"]==response["responseBytesObserved"]==body["bytes"] and response["responseBodySHA256"]==body["sha256"]
        assert source["bytes"]==response["decodedSourceBytes"]==item["decodedBytes"]==auth["decodedBytes"]==api["size"]==auth["size"]
        assert source["sha256"]==response["decodedSourceSHA256"]==item["decodedSHA256"]==auth["decodedSHA256"]==api["content_sha256"]==auth["content_sha256"]
        assert source["sha512"]==response["decodedSourceSHA512"]==item["decodedSHA512"]==auth["decodedSHA512"]==request["expectedRecipeSHA512"]==item["expectedRecipeSHA512"]==declared["expectedSHA512FromExactRecipe"]
        assert source["gitBlobID"]==response["gitBlob"]==item["gitBlob"]==auth["blob_id"]==auth["computedGitBlob"]==api["blob_id"]
        assert auth["originalRecipeSHA512Verified"] is True and auth["encoding"]==api["encoding"]=="base64"
        assert api["execute_filemode"] is False and auth["execute_filemode"] is False
        for k,v in auth["matchedSafeIdentityHeaders"].items():assert response["safeHeaders"][k]==v
        assert source["bytes"]<=limits["maximum_decoded_bytes"] and body["bytes"]<=limits["maximum_response_bytes"] and response["durationSeconds"]<=20
        assert dt(previousEnd)<=dt(request["startedAtUTC"])<=dt(response["finishedAtUTC"])<=dt(summary["finishedAtUTC"])
        previousEnd=response["finishedAtUTC"]
        assert response["aggregateResponseBytesBefore"]==raw
        raw+=body["bytes"];decoded+=source["bytes"]
        assert response["aggregateResponseBytesAfter"]==raw
        progress=lines[n-1]
        assert progress=={"event":"support_file_closed","filename":item["filename"],"status":"AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT","requestsCompleted":n,"aggregateResponseBytes":raw,"aggregateDecodedBytes":decoded}
        ledgerRow=next(x for x in ledger["rows"] if (x["originPackage"],x["declaredFilename"],x["declaredSHA512"])==key)
        assert ledgerRow["sha256"]==source["sha256"] and ledgerRow["bytes"]==source["bytes"] and ledgerRow["gitBlob"]==source["gitBlobID"]
        assert ledgerRow["actualHTTPStatus"]==200 and ledgerRow["aportsRevision"]==scoped["aportsRevision"] and ledgerRow["recipeSHA256"]==marker["recipeSHA256"]
        assert ledgerRow["retainedAuthentication"]==directory+"/authenticated-source.json" and ledgerRow["retainedDecodedText"]==directory+"/decoded-source.txt"
        actualRows.append({"origin":profile,"filename":item["filename"],"aportsCommit":scoped["aportsRevision"],"recipeSHA256":marker["recipeSHA256"],"bytes":source["bytes"],"sha256":source["sha256"],"sha512":source["sha512"],"gitBlob":source["gitBlobID"],"httpStatus":200,"requestNumber":n,"requestURL":request["url"],"responseBodyBytes":body["bytes"],"responseBodySHA256":body["sha256"],"requestDurationSeconds":response["durationSeconds"],"authenticationSHA256":R[directory+"/authenticated-source.json"]["sha256"],"rawAPIBase64DecodeReplayed":False})
    assert raw==summary["aggregateResponseBytes"]==cleanup["responseBytes"]==attempt["rawResponseBytes"]
    assert decoded==summary["aggregateDecodedBytes"]==cleanup["decodedBytes"]==attempt["decodedBytes"]
    assert raw<=limits["maximum_aggregate_response_bytes"] and decoded<=limits["maximum_aggregate_decoded_bytes"]
    assert lines[-1]=={"event":"campaign_closed","aggregateDecodedBytes":decoded,"aggregateResponseBytes":raw,"authenticatedInputs":expected_count,"failure":None,"requestsStarted":expected_count,"status":summary["status"],"summarySHA256":R[profile+"/capture/summary.json"]["sha256"]}
    assert summary["durationSeconds"]==cleanup["collectorSeconds"]==attempt["collectorSeconds"] and summary["durationSeconds"]<570
    assert dispatch["elapsedSeconds"]==attempt["outerSeconds"] and dispatch["elapsedSeconds"]<600
    serial.append({"profile":profile,"start":dispatch["startedUTC"],"finish":dispatch["finishedUTC"],"closeout":cleanup["closedUTC"]})
    attemptRows.append({"profile":profile,"jobID":job["id"],"status":summary["status"],"requests":expected_count,"decodedBytes":decoded,"responseBytes":raw,"collectorSeconds":summary["durationSeconds"],"outerSeconds":dispatch["elapsedSeconds"],"supervisorSeconds":job["duration_s"],"sourceSHA256":collector["sha256"],"specSHA256":specRow["sha256"],"summarySHA256":R[profile+"/capture/summary.json"]["sha256"],"terminalSHA256":R[profile+"/dispatch/sentinel-job.json"]["sha256"],"stdoutJSONLRows":len(lines),"stderrBytes":0,"sourceAndSpecUnchangedAsRecorded":True,"normalLeaderReaped":True,"savedNumericPID":dispatch["pid"],"laterNumericPIDProbe":cleanup["laterNumericPIDProbe"],"temporaryDirectoryEmptyAsRecorded":True,"cleanupScope":"Normal leader reap plus the saved later numeric PID absence and empty tmp directory only. No PID/start-time descendant sweep or host-wide clearance is inferred.","signals":dispatch["actions"],"terminalEqualsDispatchIncludingEnvironment":True,"actualLimits":limits})
    allRaw+=raw;allDecoded+=decoded
assert dt(serial[0]["finish"])<dt(serial[0]["closeout"])<dt(serial[1]["start"])
assert capturePayloadCount==23 and allRaw==21735 and allDecoded==15262
new={(x["origin"],x["filename"],x["sha512"]) for x in actualRows}
assert new==expectedSelected and len(new)==3 and not new&prior
after=prior|new
account=ledger["literalChecksumRowAccountingOnly"]
assert account["withReferencedCustodyBefore"]==len(prior)==114 and account["withReferencedCustodyAfter"]==len(after)==117
assert account["withoutReferencedCustodyAfter"]==266-len(after)==149 and account["withoutReferencedCustodyBefore"]==152
archiveBefore=sum(row["filenameHintOnly"]=="archive_filename_hint" for key,row in all_original.items() if key not in prior)
archiveAfter=sum(row["filenameHintOnly"]=="archive_filename_hint" for key,row in all_original.items() if key not in after)
assert archiveBefore==archiveAfter==account["archiveFilenameHintsWithoutCustodyAfter"]==32
assert ledger["newDistinctRows"]==3 and ledger["excludedUncollectedArchiveCount"]==2
for x in ledger["excludedUncollectedArchives"]:
    key=(x["originPackage"],x["filename"],x["declaredSHA512"])
    assert key in all_original and key not in after and x["referencedCustodyEstablished"] is False
    assert not x["archivePayloadOpened"] and not x["archiveRequestPrepared"]
for key in ["buildInputCompletenessEstablished","completeCorrespondingSource","distributionAllowed","noticeInventoryComplete","priorSnapshotModified","productAcceptance","sourceCodeBehaviorAnalyzed","sourceDeclarationsReparsedOrEvaluated"]:assert ledger[key] is False
assert closure["newDistinctLiteralRows"]==3 and closure["originalCaptureManifestPayloadsVerified"]==23 and closure["canonicalPayloadReferences"]==8
assert closure["decodedOriginalSourceTextBytes"]==allDecoded and closure["rawAPIResponseBytes"]==allRaw and closure["publicRawTextCopies"]==33
for k in ["archiveOperations","collectorOrJobReplays","packageOrNativeExecutions","signatureVerifications","testsExecuted"]:assert closure[k]==0
for k in ["G0Approved","completeCorrespondingSource","distributionAllowed","legalClearance","productAcceptance","securityBehaviorOrReproducerExecuted","securityClearance","sourcePatchesApplied","sourceShellEvaluated","sourceToBinaryCorrespondenceEstablished"]:assert closure[k] is False
history=doc("analysis/schema-reading-observation.json")
assert history["currentReaderOnlyFailure"] is None and history["firstClosureReaderAttemptPassed"] is True
assert history["currentSentinelMarginSeconds"]==660 and history["historicalReaderFailureReattributedToCurrentOperation"] is False
out={"schema":1,"completedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"ALL_THREE_RETAINED_LOCAL_SOURCE_RESULTS_CONSISTENT","attempts":attemptRows,"actualRows":actualRows,"serialOrder":serial,"resultFileCount":43,"resultTextBytes":162129,"originalCapturePayloadsBound":23,"rawCopiesBound":33,"canonicalReferencesBound":8,"canonicalUniquePayloadBlobs":7,"totals":{"http200Responses":3,"requests":3,"decodedBytes":allDecoded,"responseBytes":allRaw,"retries":0,"alternates":0},"ledger":{"originalCustodyStatusCounts":dict(custody_counts),"originalLiteralRows":266,"originalReferenced":76,"savedPriorChain":chain,"before":114,"added":3,"after":117,"missingAfter":149,"archiveFilenameHintsWithoutCustody":32,"excludedArchives":ledger["excludedUncollectedArchives"],"allNewRowsUniqueAndPreviouslyUnreferenced":True,"correspondingSourceCompleteness":False},"readerHistory":history,"reusedIndependentSourceReviewSHA256":closure["sourceReview"]["sha256"],"reviewLimits":{"priorSourceAuditRepeated":False,"rawAPIBase64DecodeReplayed":False,"archiveOpenedOrParsed":False,"liveRequestOrProcessOrJobQuery":False,"collectorOrTestExecuted":False,"signedAttestationClaim":False,"sourceOrSecurityBehaviorAnalyzed":False}}
p=root/"observations/05-independent-result-reconciliation.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode();p.write_bytes(b)
print(json.dumps({"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"status":out["status"],"totals":out["totals"],"ledger":{k:v for k,v in out["ledger"].items() if k not in ["savedPriorChain","excludedArchives"]},"attempts":attemptRows},sort_keys=True))
