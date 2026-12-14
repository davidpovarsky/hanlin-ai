import datetime,hashlib,json,pathlib
BASE=pathlib.Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804")
B=BASE/"four-gzip-result-observations"
def obs(n):
    z=json.loads((B/n).read_text());return json.loads(z["toolResult"]["output"])
def dt(s):return datetime.datetime.fromisoformat(s)
def ident(row):return {k:row[k] for k in ("bytes","sha256")}
manifestobs=obs("frozen-manifest-and-ledger.json");by={x["path"]:x for x in manifestobs["files"]};m=manifestobs["manifest"]["data"]
assert len(by)==manifestobs["gitFileCount"]==89 and sum(x["bytes"] for x in by.values())==1225208
assert len(m["files"])==m["fileCount"]==88 and set(x["path"] for x in m["files"])==set(by)-{"manifest.json"}
for x in m["files"]:assert ident(x)==ident(by[x["path"]])
assert sum(x["bytes"] for x in m["files"])==m["totalBytes"]==1210342
closure=json.loads(manifestobs["selectedTexts"]["closure.json"]["text"]);ledger=json.loads(manifestobs["selectedTexts"]["ledger-delta.json"]["text"])
records={}
for fn in ["libidn2-mpdecimal-raw-records.json","bzip2-ncurses-raw-records.json"]:
    for x in obs(fn)["profiles"]:records[x["name"]]=x["records"]
member={x["name"]:x for x in obs("member-and-notice-text-binding.json")["profiles"]}
attribution=obs("custody-and-source-attribution.json");docs=attribution["documents"]
custody=docs["private-custody.json"]["data"]
assert len(set(attribution["profileTreeIdentities"].values()))==1
assert next(iter(attribution["profileTreeIdentities"].values()))=="52ff87b9de571d43bff811fc6d6267c43baee9e8"
public_rows=[x for x in custody["retainedTextFiles"] if "path" in x]
canonical_rows=[x for x in custody["retainedTextFiles"] if "path" not in x]
assert len(custody["retainedTextFiles"])==73 and len(public_rows)==69 and len(canonical_rows)==4
assert len({x["path"] for x in public_rows})==69
for x in public_rows:assert ident(x)==ident(by[x["path"]])
for x in canonical_rows:
    assert x["publicCopyOmittedToPreserveSingleCanonicalReview"] is True
    assert ident(x)==ident(x["canonicalReference"])=={"bytes":20034,"sha256":"11e674c3ff5567f02ec3390a228b3107f05b556f29806a54d9a26259eede6fd8"}
    assert x["canonicalReference"]["gitCommit"]=="8cbc3965f77b04e43330cbd4781d49cc621987e7"
    assert x["canonicalReference"]["path"]=="docs/runtime/linux/ordinary-gzip-source-batch-20261208/source-review/closed/four-gzip-profile-source-review.json"
source=json.loads((BASE/"closed/four-gzip-profile-source-review.json").read_text())
assert hashlib.sha256((BASE/"closed/four-gzip-profile-source-review.json").read_bytes()).hexdigest()=="11e674c3ff5567f02ec3390a228b3107f05b556f29806a54d9a26259eede6fd8"
sourceprofiles={x["profile"]:x for x in source["profiles"]}
originalprofiles={x["name"]:x for x in json.loads((BASE/"four-gzip-source-observations/derived-complete-profiles.json").read_text())["profiles"]}
priorraw=json.loads(json.loads((BASE/"readline-unit7-result-observations/frozen-primary-records.json").read_text())["toolResult"]["output"])
priorrow=next(x for x in priorraw["files"] if x["path"].endswith("ledger-delta.json"));prior=json.loads(priorrow["text"])
assert ledger["precedingAdditiveDelta"]["sha256"]==priorrow["sha256"]=="da57744376c892e9cd98a45eaccd503a8209b020f4c7507a6b607bf62853b37d"
assert ledger["precedingAdditiveDelta"]["bytes"]==priorrow["bytes"]==3598
assert prior["literalChecksumRowAccountingOnly"]["withReferencedCustodyAfter"]==93
names=["libidn2","mpdecimal","bzip2","ncurses"];execution="18d1247b321f3ac3c159250cff1b94dea9b760bc";review="11e674c3ff5567f02ec3390a228b3107f05b556f29806a54d9a26259eede6fd8"
out={"schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":"Independent saved-record derivation only; no archive open/hash/stat/parse, source evaluation, collector, request, tests, live process or job query","resultCommit":manifestobs["commit"],"manifestParity":{"files":89,"bytes":1225208,"payloads":88,"payloadBytes":1210342,"allRetainedGitTextHashesMatch":True},"sourceProfileTree":attribution["profileTreeIdentities"],"profiles":[]}
terminalspec={x["profile"]:x for x in docs["analysis/root-terminal-spec.json"]["data"]["attempts"]}
outerprep=docs["dispatch-preparation-manifest.json"]["data"]["files"]
last_outer_end=None
for i,name in enumerate(names,1):
    x=records[name];r=x["capture/receipt.json"]["data"];c=x["closure.json"]["data"];d=x["dispatch/dispatch-result.json"]["data"];start=x["dispatch/dispatch-start.json"]["data"];terminal=x["dispatch/sentinel-job.json"]["data"]["job"];clean=x["dispatch/root-closeout.json"]["data"];mark=x["capture/one-request-marker.json"]["data"];s=sourceprofiles[name];sp=originalprofiles[name]["texts"]["plan.json"]["data"]
    assert r["controllerCommit"]==d["expectedCommit"]==start["expectedCommit"]==mark["controllerCommit"]==execution
    assert r["controllerSHA256"]==d["collectorSHA256"]==s["collector"]["sha256"]
    assert r["planSHA256"]==d["planSHA256"]==s["plan"]["sha256"]==x["capturedFrozenInputs"]["planSHA256"]
    assert x["capturedFrozenInputs"]["referenceSHA256"]==sp["referenceBindingsSHA256"]
    assert d["rootReviewSHA256"]==start["rootReviewSHA256"]==review
    assert start["argv"]==d["argv"] and start["environment"]==d["environment"]
    assert "--execute-authorized-once" in d["argv"] and d["retryCount"]==0 and d["outerProcessDeadlineSeconds"]==600
    assert d["actions"]==[] and d["exitCode"]==0 and d["ownedLeaderExited"] is True and d["sourceUnchangedAfter"] is True and d["planUnchangedAfter"] is True
    assert terminal["status"]=="succeeded" and terminal["exit_code"]==0 and terminal["error"] is None and terminal["output_truncated"] is False
    assert json.loads(terminal["output"])==d
    assert x["collectorStdout"]["withoutReceiptIdentityEqualsReceipt"] and x["collectorStdout"]["receiptIdentity"]==ident(x["capture/receipt.json"])
    assert d["collector.stdout"]==ident(x["collectorStdout"]) and d["collector.stderr"]==ident(x["collectorStderr"]) and x["collectorStderr"]["bytes"]==0
    assert dt(terminal["started_at"])<=dt(d["startedUTC"])<=dt(r["startedUTC"])<=dt(r["requestStartedUTC"])<=dt(r["requestFinishedUTC"])<=dt(r["workFinishedUTC"])<=dt(r["finishedUTC"])<=dt(d["finishedUTC"])<=dt(terminal["finished_at"])
    if last_outer_end is not None:assert last_outer_end<dt(d["startedUTC"])
    last_outer_end=dt(d["finishedUTC"])
    assert r["elapsedSeconds"]<600 and r["workElapsedSeconds"]<570 and d["elapsedSeconds"]<600
    assert (dt(r["requestFinishedUTC"])-dt(r["requestStartedUTC"])).total_seconds()<120
    assert r["requestCount"]==r["maximumRequests"]==mark["maximumRequests"]==1 and r["http"]["status"]==200 and r["http"]["redirectsFollowed"]==r["retries"]==r["substitutions"]==0
    assert r["sourceCustodyQualified"] is True and r["recipeArchiveSHA512Verified"] is True and r["responseBodyComplete"] is True and r["gzipStreamCRCAndLengthChecked"] is True
    assert r["qualifiedArchive"]["sha512"]==s["SHA512"]==sp["expectedSHA512"]
    assert r["url"]==mark["url"]==s["url"] and r["sourceVersion"]==s["archiveVersion"] and r["unit"]==d["unit"]==sp["unit"]
    assert all(r["qualifiedArchive"][k]==r["receivedBodyIdentity"][k] for k in ["bytes","sha256","sha512"])
    assert dict(r["http"]["safeHeaders"])["Content-Length"]==str(r["qualifiedArchive"]["bytes"])
    a=r["referenceAuthentication"]
    assert a["aportsRevision"]==s["aportsRevision"] and a["exactRecipeSHA256"]==s["recipe"]["sha256"] and a["recipeGitBlobID"]==s["recipe"]["gitBlob"]
    assert a["installedPackagesInClosedLedger"]==s["installedPackages"] and a["referenceDocuments"]==7
    assert a["otherDeclaredInputCount"]==s["excludedOtherInputs"]==len(a["otherDeclaredInputsNotCollected"])
    assert r["archiveMembersExtracted"]==r["nativeExecutions"]==r["packageInstallations"]==r["preexistingMemberComparisons"]==0
    assert r["sourceGitRevision"] is None and r["archiveGitRevisionAsserted"] is False and r["signatureVerified"] is False and r["productAcceptance"] is False and r["distributionAllowed"] is False
    limits=sp["bounds"]
    assert r["qualifiedArchive"]["bytes"]<=limits["maximumCompressedBytes"] and r["expandedBytesIncludingHeadersAndPadding"]<=limits["maximumExpandedBytesIncludingAllHeadersAndPadding"]
    assert r["peakStageStorageObservation"]["allocatedBytes"]<=limits["maximumOwnedStorageBytes"] and r["finalStorageObservation"]["allocatedBytes"]<=limits["maximumOwnedStorageBytes"]
    assert r["freeDiskBytesBefore"]>160*1024*1024
    if i==1:assert r["freeDiskBytesBefore"]>469762048
    assert r["logicalMemberCount"]<=10000 and r["physicalTar"]["physicalHeaderCountIncludingExtensions"]<=10000
    assert r["inventoryBytes"]<=8388608 and r["noticeBytes"]<=4194304 and len(r["noticeFiles"])<=32 and all(t["bytes"]<=262144 for t in r["noticeFiles"])
    assert r["physicalTar"]["physicalHeaderCountIncludingExtensions"]==r["logicalMemberCount"]+r["physicalTar"]["extensionHeaderCount"]
    mem=member[name];assert mem["inventory"]["records"]==r["logicalMemberCount"] and mem["inventory"]["bytes"]==r["inventoryBytes"] and mem["allNoticeContentHashesMatchReceiptAndMember"]
    assert mem["inventory"]["typeCounts"].get("1",0)==mem["inventory"]["typeCounts"].get("2",0)==r["linksRecordedWithoutFollowing"]==0
    assert sum(v["bytes"] for v in mem["notices"])==r["noticeBytes"]
    assert clean["ownedPID"]==d["pid"]==d["pgid"] and clean["originalLeaderNormallyReaped"] is True and clean["postTerminalPSExit"]==1 and clean["postTerminalPSStdout"]==clean["postTerminalPSStderr"]=="" and clean["signals"]==[] and clean["temporaryDirectoryEmpty"] is True
    assert dt(clean["atUTC"])>dt(terminal["finished_at"])
    t=terminalspec[name];assert t["jobID"]==terminal["id"]
    for key,record in [("dispatchIdentity","dispatch/dispatch-result.json"),("receiptIdentity","capture/receipt.json"),("rootCloseoutIdentity","dispatch/root-closeout.json"),("terminalIdentity","dispatch/sentinel-job.json")]:assert t[key]==ident(x[record])
    assert c["archive"]==r["qualifiedArchive"] and c["sourceAndPlanUnchanged"] is True and c["status"]=="ORIGINAL_SOURCE_CUSTODY_CLOSED" and c["jobID"]==terminal["id"] and c["position"]==i
    assert c["savedRootCloseout"]["record"]==clean and c["savedRootCloseout"]["sha256"]==x["dispatch/root-closeout.json"]["sha256"]
    assert c["noticeCandidates"]==r["noticeFiles"] and c["logicalMembers"]==r["logicalMemberCount"] and c["physicalTar"]==r["physicalTar"] and c["expandedBytesIncludingHeadersAndPadding"]==r["expandedBytesIncludingHeadersAndPadding"]
    entry=next(y for y in ledger["rows"] if y["originPackage"]==name)
    assert entry["archiveIdentityFromOriginalReceipt"]==r["qualifiedArchive"] and entry["declaredSHA512"]==s["SHA512"] and entry["receipt"]["sha256"]==x["capture/receipt.json"]["sha256"]
    ci=next(y for y in custody["archiveIdentities"] if y["profile"]==name)
    assert all(ci[k]==r["qualifiedArchive"][k] for k in ["bytes","filename","privatePath","sha256","sha512"])
    assert ci["payloadOpenedHashedParsedOrStatQueriedAtClosure"] is False and ci["bytesHashedByOriginalCollectorOnly"] is True
    candidates=[z for z in outerprep if pathlib.PurePosixPath(z["path"]).name==name+"-dispatch.py"];assert len(candidates)==1
    assert ident(candidates[0])==ident(by[name+"/dispatch/dispatch.py"])
    out["profiles"].append({"profile":name,"jobID":terminal["id"],"receipt":ident(x["capture/receipt.json"]),"terminal":ident(x["dispatch/sentinel-job.json"]),"dispatch":ident(x["dispatch/dispatch-result.json"]),"archiveDeclaredByOriginalReceipt":r["qualifiedArchive"],"reviewedSourceCommit":"8ed5f6372fe27d7bb2a133411232e8a371f5e5a0","executedControllerCommit":execution,"sourceReviewSHA256":review,"sourceAndPlanIdentityMatch":True,"outerInterval":{"start":d["startedUTC"],"finish":d["finishedUTC"],"seconds":d["elapsedSeconds"]},"collectorSeconds":r["elapsedSeconds"],"HTTPInterval":{"start":r["requestStartedUTC"],"finish":r["requestFinishedUTC"],"status":200},"memberTextInventory":mem["inventory"],"physicalTar":r["physicalTar"],"expandedBytes":r["expandedBytesIncludingHeadersAndPadding"],"notices":r["noticeFiles"],"noticeBytes":r["noticeBytes"],"peakRecordedOwnedAllocatedBytes":r["peakStageStorageObservation"]["allocatedBytes"],"recordedFreeDiskBytesBefore":r["freeDiskBytesBefore"],"allRecordedBoundsWithinFrozenCaps":True,"savedCleanup":clean,"remainingExcludedInputs":a["otherDeclaredInputsNotCollected"],"receiptOnlyArchiveIdentityReused":True})
assert len(ledger["rows"])==4 and len({(x["originPackage"],x["declaredFilename"],x["declaredSHA512"]) for x in ledger["rows"]})==4
account=ledger["literalChecksumRowAccountingOnly"]
assert account["withReferencedCustodyBefore"]==prior["literalChecksumRowAccountingOnly"]["withReferencedCustodyAfter"]==93
assert account["withReferencedCustodyAfter"]==93+len(ledger["rows"])==97 and account["total"]==266 and account["withoutReferencedCustodyAfter"]==169
assert account["archiveFilenameHintsWithoutCustodyBefore"]==36 and account["archiveFilenameHintsWithoutCustodyAfter"]==32
assert len(ledger["otherDeclaredInputsExcludedFromTheseFourProfiles"])==ledger["excludedInputCountForThisBatch"]==7
sourcebatch=json.loads(next(x["text"] for x in json.loads(json.loads((BASE/"four-gzip-source-observations/frozen-inventory-and-batch-plan.json").read_text())["toolResult"]["output"])["topLevelTexts"] if x["path"]=="batch-plan.json"))
assert ledger["otherDeclaredInputsExcludedFromTheseFourProfiles"]==sourcebatch["excludedDeclaredInputs"]
assert closure["qualifiedArchiveCount"]==closure["requestCount"]==4 and closure["rootFinalState"]=="ALL_DONE" and closure["savedOuterIntervalsSerialAndOrdered"] is True
assert sum(x["archiveDeclaredByOriginalReceipt"]["bytes"] for x in out["profiles"])==closure["archiveBytesDeclaredByOriginalReceipts"]==7190247
assert sum(x["memberTextInventory"]["records"] for x in out["profiles"])==closure["totalLogicalMemberRecords"]==3189
assert sum(len(x["notices"]) for x in out["profiles"])==closure["noticeCandidateCount"]==17
assert sum(x["noticeBytes"] for x in out["profiles"])==closure["noticeBytes"]==110374
out["summary"]={"qualifiedSingleAttempts":4,"requestCount":4,"HTTP200":4,"retries":0,"redirects":0,"archiveBytesFromOriginalReceipts":7190247,"logicalMembers":3189,"physicalHeadersIncludingExtensions":sum(x["physicalTar"]["physicalHeaderCountIncludingExtensions"] for x in out["profiles"]),"regularFileRecords":sum(x["memberTextInventory"]["typeCounts"].get("0",0) for x in out["profiles"]),"directoryRecords":sum(x["memberTextInventory"]["typeCounts"].get("5",0) for x in out["profiles"]),"noticeCandidates":17,"noticeBytes":110374,"savedCleanupLeaders":4,"savedCleanupAbsentPIDs":[x["savedCleanup"]["ownedPID"] for x in out["profiles"]],"cleanupScope":"Normal leader reap plus one saved later numeric-PID absence and empty tmp per attempt; not a new process sweep or proof of every arbitrary descendant","savedOuterIntervalsSerialAndOrdered":True,"coverageBefore":93,"coverageAfter":97,"coverageDenominator":266,"unrepresentedAfter":169,"batchExcludedInputs":7,"rawArchivesReopenedByReviewer":False,"completeCorrespondingSource":False,"legalClearance":False,"securityClearance":False,"productAcceptance":False,"distributionAllowed":False}
out["privateCustodyPublicTextPayloadsVerified"]=69
out["privateCustodyExistingCanonicalReviewReferencesVerified"]=4
out["result"]="FOUR_SINGLE_ATTEMPT_SOURCE_CUSTODY_RESULTS_AND_ADDITIVE_LEDGER_CONSISTENT"
(B/"derived-four-result-bindings.json").write_text(json.dumps(out,indent=2)+"\n")
print(json.dumps({"result":out["result"],"summary":out["summary"]}))

