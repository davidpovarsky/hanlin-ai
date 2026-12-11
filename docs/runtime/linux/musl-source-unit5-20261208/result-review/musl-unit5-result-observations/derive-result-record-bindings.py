"""Compare frozen UNIT5 result records only; never open the original archive."""
from pathlib import Path
import json, hashlib, datetime
BASE=Path(__file__).resolve().parent
ROOT=BASE.parent
def sha(data):return hashlib.sha256(data).hexdigest()
def observed(path):
 e=json.loads(path.read_text());assert e["toolResult"]["returncode"]==0
 return json.loads(e["toolResult"]["output"])
v=observed(BASE/"frozen-result-records-and-text-custody.json")
f={x["relative"]:x for x in v["files"]}
def obj(name):return json.loads(f[name]["text"])
def ident(x):return {k:x[k] for k in ("bytes","sha256")}
assert len(f)==v["fileCount"]==21
assert sum(x["bytes"] for x in f.values())==v["totalBytes"]==677251
assert all(x["matchesFrozenBlob"] and x["gitBlob"]==x["worktreeGitBlob"] for x in f.values())
for x in f.values():
 if "text" in x:
  raw=x["text"].encode();assert len(raw)==x["bytes"] and sha(raw)==x["sha256"]
manifest=obj("manifest.json");receipt=obj("capture/receipt.json");closure=obj("closure.json")
ledger=obj("ledger-delta.json");custody=obj("capture/custody-manifest.json")
plan=obj("capture/frozen-plan.json");start=obj("dispatch/dispatch-start.json")
dispatch=obj("dispatch/dispatch-result.json");cleanup=obj("dispatch/cleanup.json")
terminal=obj("dispatch/sentinel-job.json");auth=obj("dispatch/root-authorization.json")
marker=obj("capture/one-request-marker.json");stdout=obj("dispatch/collector.stdout")
assert manifest["fileCount"]==len(manifest["files"])==20
assert {x["path"] for x in manifest["files"]}==set(f)-{"manifest.json"}
assert all(ident(x)==ident(f[x["path"]]) for x in manifest["files"])
assert manifest["totalBytes"]==sum(x["bytes"] for x in manifest["files"])
assert len(closure["copiedTextEvidence"])==17
assert all(ident(x)==ident(f[x["path"]]) for x in closure["copiedTextEvidence"])
assert stdout.pop("receiptIdentity")==ident(f["capture/receipt.json"])
assert stdout==receipt
assert dispatch["collector.stdout"]==ident(f["dispatch/collector.stdout"])
assert dispatch["collector.stderr"]==ident(f["dispatch/collector.stderr"])
assert dispatch["collector.stderr"]["bytes"]==0
assert terminal["ok"] is True and terminal["job"]["id"]==closure["jobID"]=="job_1c7429301600"
assert terminal["job"]["status"]=="succeeded" and terminal["job"]["exit_code"]==dispatch["exitCode"]==0
assert terminal["job"]["output_truncated"] is False
assert json.loads(terminal["job"]["output"])==dispatch
assert start["argv"]==dispatch["argv"]
assert start["expectedCommit"]==dispatch["expectedCommit"]==receipt["controllerCommit"]==closure["executedControllerCommit"]==auth["executionCommit"]=="9edf4c18acf78159debb52f1b7441cfd1e228cb1"
assert receipt["controllerSHA256"]==start["collectorSHA256"]==dispatch["collectorSHA256"]==auth["files"]["collect_musl_source.py"]=="9a35af65914d8663180d0d4169cb678ad69914d4831cb068ec37be35cd0ab7aa"
assert auth["dispatcherSHA256"]==f["dispatch/dispatch.py"]["sha256"]
assert receipt["planSHA256"]==start["planSHA256"]==dispatch["planSHA256"]==f["capture/frozen-plan.json"]["sha256"]=="195571473feb68b7c1eecb5526c88ff4f6f268c1390e1f1329ac3747a33169c7"
source_review_path=ROOT/"closed/musl-unit5-source-review.json"
assert sha(source_review_path.read_bytes())==auth["sourceReviewSHA256"]==start["rootReviewSHA256"]==dispatch["rootReviewSHA256"]==closure["sourceReview"]["sha256"]=="527fac20ba6ea1d3a937b5092a0610ec9af8e7443a35a82689cc5426b84f95e8"
source_review=json.loads(source_review_path.read_text())
assert auth["reviewedSourceCommit"]==closure["reviewedSourceCommit"]==source_review["frozenIdentity"]["sourceCommit"]=="a6f89e41e6eeb4f6cd836cc732110ef781977773"
assert dispatch["sourceUnchangedAfter"] is dispatch["planUnchangedAfter"] is True
assert f["capture/reference-bindings.json"]["sha256"]==source_review["frozenIdentity"]["referenceBindingsSHA256"]
assert receipt["requestCount"]==receipt["maximumRequests"]==closure["requestCount"]==auth["maximumRequests"]==marker["maximumRequests"]==1
assert receipt["http"]["status"]==closure["HTTPStatus"]==200
assert receipt["http"]["redirectsFollowed"]==closure["redirects"]==0
assert receipt["retries"]==receipt["substitutions"]==closure["retries"]==closure["alternateURLs"]==start["retryCount"]==0
assert receipt["url"]==plan["url"]==auth["url"]==marker["url"]=="https://musl.libc.org/releases/musl-1.2.6.tar.gz"
assert receipt["sourceCustodyQualified"] is receipt["recipeArchiveSHA512Verified"] is receipt["responseBodyComplete"] is True
assert receipt["status"]=="ORIGINAL_MUSL_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED"
archive=receipt["qualifiedArchive"]
assert closure["archive"]==ledger["archive"]==archive
assert {k:archive[k] for k in ("bytes","sha256","sha512")}==receipt["receivedBodyIdentity"]
assert archive["bytes"]==1082499
assert archive["sha256"]=="d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a"
assert archive["sha512"]==plan["expectedSHA512"]==ledger["declaredSHA512"]==source_review["originalIdentity"]["expectedArchiveSHA512"]
headers=receipt["http"]["safeHeaders"]
assert [value for key,value in headers if key.lower()=="content-length"]==[str(archive["bytes"])]
assert receipt["sourceGitRevision"] is None and receipt["archiveGitRevisionAsserted"] is False
assert closure["archiveGitRevisionAsserted"] is False
assert receipt["archiveGlobalPAXCommentObserved"]==closure["archiveGlobalPAXCommentObserved"]=="9fa28ece75d8a2191de7c5bb53bed224c5947417"
member=f["capture/members.jsonl"]["recordObservation"]
assert member["count"]==member["uniquePaths"]==receipt["logicalMemberCount"]==closure["logicalMembers"]==2897
assert member["typeCounts"]==closure["memberTypes"]=={"0":2660,"5":237}
assert receipt["physicalTar"]["physicalHeaderCountIncludingExtensions"]==closure["physicalHeaders"]==2898
assert receipt["physicalTar"]["extensionHeaderCount"]==closure["extensionHeaders"]==1
assert receipt["expandedBytesIncludingHeadersAndPadding"]==closure["expandedBytesIncludingHeaders"]==5754880
assert receipt["inventoryBytes"]==f["capture/members.jsonl"]["bytes"]==584117
assert receipt["linksRecordedWithoutFollowing"]==closure["links"]==0
assert receipt["archiveMembersExtracted"]==closure["archiveMembersExtracted"]==0
assert len(receipt["noticeFiles"])==2
assert receipt["noticeFiles"]==closure["noticeCandidates"]
assert sum(x["bytes"] for x in receipt["noticeFiles"])==receipt["noticeBytes"]==closure["noticeBytes"]==7224
for n in receipt["noticeFiles"]:
 assert ident(n)==ident(f["capture/"+n["retainedPath"]])
 row=next(x for x in member["noticeRecords"] if x["path"]==n["archivePath"])
 assert ident(row)==ident(n)
assert custody["fileCount"]==len(custody["files"])==21
assert custody["logicalBytes"]==sum(x["bytes"] for x in custody["files"])==1760568
assert custody["allocatedBytes"]==sum(x["allocatedBytes"] for x in custody["files"])==1810432
assert custody["manifestExcludesItself"] is True
assert custody["archiveUnchangedDuringCustodyRead"] is True
assert custody["archiveStat"]["bytes"]==archive["bytes"]
private={x["path"]:x for x in custody["files"]}
assert len(private)==21
archive_rows=[x for x in private.values() if x["rawArchive"]]
assert len(archive_rows)==1 and ident(archive_rows[0])==ident(archive)
common=sorted(set(private)&set(f))
assert len(common)==16
assert all(ident(private[p])==ident(f[p]) for p in common)
assert ident(private["dispatch/root-review.json"])=={"bytes":source_review_path.stat().st_size,"sha256":sha(source_review_path.read_bytes())}
assert private["dispatch/source-delta.patch"]["sha256"]==closure["sourceDeltaSHA256"]==auth["files"]["collector-delta.patch"]=="df2ab3bff5acacbfb51ea5c7f931f1c22054834a44fadbc1ac61bd8c35b487b3"
assert closure["privateCustodyManifest"]["sha256"]==f["capture/custody-manifest.json"]["sha256"]
assert receipt["referenceAuthentication"]["otherDeclaredInputCount"]==closure["remainingLocalRecipeInputs"]==len(ledger["remainingLocalMuslRecipeInputs"])==14
assert receipt["referenceAuthentication"]["otherDeclaredInputsNotCollected"]==ledger["remainingLocalMuslRecipeInputs"]
assert receipt["referenceAuthentication"]["exactRecipeSHA256"]==ledger["recipeSHA256"]==source_review["originalIdentity"]["recipe"]["sha256"]
assert receipt["referenceAuthentication"]["aportsRevision"]==ledger["aportsCommit"]==source_review["originalIdentity"]["aportsRevision"]
prior=observed(ROOT/"zlib-unit4-result-observations/frozen-plan-reference-notice-and-terminal-text.json")
def locate(data):
 if isinstance(data,dict):
  if data.get("relative")=="ledger-delta.json" and "text" in data:return data
  for value in data.values():
   out=locate(value)
   if out is not None:return out
 elif isinstance(data,list):
  for value in data:
   out=locate(value)
   if out is not None:return out
prior_entry=locate(prior);assert prior_entry is not None
assert sha(prior_entry["text"].encode())==prior_entry["sha256"]==ledger["precedingAdditiveDelta"]["sha256"]
old_counts=json.loads(prior_entry["text"])["literalChecksumRowAccountingOnly"]
counts=ledger["literalChecksumRowAccountingOnly"]
assert counts["withReferencedCustodyBefore"]==old_counts["withReferencedCustodyAfter"]==77
assert counts["withoutReferencedCustodyBefore"]==old_counts["withoutReferencedCustodyAfter"]==189
assert counts["archiveFilenameHintsWithoutCustodyBefore"]==old_counts["archiveFilenameHintsWithoutCustodyAfter"]==38
assert counts["withReferencedCustodyAfter"]==78 and counts["withoutReferencedCustodyAfter"]==188
assert counts["archiveFilenameHintsWithoutCustodyAfter"]==37
assert counts["total"]==266==counts["withReferencedCustodyAfter"]+counts["withoutReferencedCustodyAfter"]
assert counts["originalFrozenWithReferencedCustody"]==76 and ledger["priorSnapshotModified"] is False
assert ledger["sourceDeclarationsReparsed"] is False
bounds=plan["bounds"]
assert archive["bytes"]<=bounds["maximumCompressedBytes"]
assert receipt["expandedBytesIncludingHeadersAndPadding"]<=bounds["maximumExpandedBytesIncludingAllHeadersAndPadding"]
assert receipt["physicalTar"]["physicalHeaderCountIncludingExtensions"]<=bounds["maximumPhysicalHeadersAndLogicalMembersEach"]
assert receipt["logicalMemberCount"]<=bounds["maximumPhysicalHeadersAndLogicalMembersEach"]
assert receipt["inventoryBytes"]<=bounds["maximumInventoryBytes"]
assert receipt["noticeBytes"]<=bounds["maximumNoticeBytes"]
assert len(receipt["noticeFiles"])<=bounds["maximumNoticeFiles"]
assert all(x["bytes"]<=bounds["maximumNoticeFileBytes"] for x in receipt["noticeFiles"])
assert receipt["peakStageStorageObservation"]["allocatedBytes"]==closure["peakOwnedAllocatedBytes"]==7454720
assert receipt["peakStageStorageObservation"]["allocatedBytes"]<=bounds["maximumOwnedStorageBytes"]
request_seconds=(datetime.datetime.fromisoformat(receipt["requestFinishedUTC"])-datetime.datetime.fromisoformat(receipt["requestStartedUTC"])).total_seconds()
assert request_seconds<bounds["requestDeadlineSeconds"]
assert receipt["workElapsedSeconds"]<bounds["workDeadlineSeconds"]
assert receipt["elapsedSeconds"]<bounds["outerTotalDeadlineSeconds"]
assert receipt["elapsedSeconds"]==closure["collectorElapsedSeconds"]
assert dispatch["elapsedSeconds"]==closure["dispatcherElapsedSeconds"]
assert terminal["job"]["duration_s"]==closure["sentinelElapsedSeconds"]
assert start["outerProcessDeadlineSeconds"]==600
assert terminal["job"]["timeout_s"]==auth["sentinelTimeoutSeconds"]==640
assert cleanup["expectedOwnedPID"]==dispatch["pid"]==dispatch["pgid"]==77543
assert dispatch["ownedLeaderExited"] is True and dispatch["actions"]==[]
assert cleanup["pidPresentAtObservation"] is False and cleanup["identityDisposition"]=="ABSENT_AT_OBSERVATION"
assert cleanup["exitCode"]==1 and cleanup["stdout"]==cleanup["stderr"]==""
assert cleanup["signalsSent"]==0 and cleanup["dispatcherActions"]==[] and cleanup["temporaryDirectoryEntries"]==[]
for k in ("G0Approved","completeCorrespondingSource","distributionAllowed","legalClearance","noticeInventoryComplete","productAcceptance","securityClearance","vendorPatchesApplied","sourceShellEvaluated","rawArchivePublishedToGit"):
 assert closure[k] is False
assert closure["packageOrNativeExecutions"]==closure["testsExecuted"]==closure["signatureVerifications"]==0
result={
"schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
"status":"RETAINED_UNIT5_RESULT_BINDINGS_CONSISTENT",
"scope":"Only saved text and member JSONL metadata records were compared; no compressed archive or tar payload was opened, hashed, decompressed, parsed or extracted.",
"sourceResultCommit":v["commit"],"textFiles":21,"textBytes":677251,
"publicManifestPayloads":20,"actualCopiedTextMappings":17,"allFrozenGitBlobIdentitiesMatch":True,
"privateManifestEntries":21,"privateEntriesMatchingPublicText":16,
"inheritedPrivateReviewAndDeltaBindings":2,"originalArchiveRecordInheritedWithoutRehash":1,"privateOwnershipRecordsNotOpened":2,
"jobID":closure["jobID"],"controllerCommit":receipt["controllerCommit"],
"sourceReviewSHA256":auth["sourceReviewSHA256"],
"exitCode":0,"requestCount":1,"HTTPStatus":200,"retries":0,"redirects":0,
"archiveIdentityFromActualReceipt":archive,
"actualRequestSeconds":request_seconds,"collectorSeconds":receipt["elapsedSeconds"],
"dispatcherSeconds":dispatch["elapsedSeconds"],"sentinelSeconds":terminal["job"]["duration_s"],
"memberRecordObservations":member,
"expandedBytesRecorded":receipt["expandedBytesIncludingHeadersAndPadding"],
"remainingExpandedBytesAfterLastPaddedMember":receipt["expandedBytesIncludingHeadersAndPadding"]-member["maximumPaddedEnd"],
"physicalHeadersRecorded":2898,"extensionHeadersRecorded":1,"noticesRecorded":receipt["noticeFiles"],
"maximumOwnedAllocatedBytesRecorded":7454720,
"privateLogicalBytesRecorded":custody["logicalBytes"],"privateAllocatedBytesRecorded":custody["allocatedBytes"],
"cleanupObservation":cleanup,
"ledgerDelta":counts,"remainingLocalRecipeInputs":14,
"rawPAXObservedMetadataOnly":receipt["archiveGlobalPAXCommentObserved"],
"upstreamGitRevisionAsserted":False,
"licenseSecurityProductDistributionOrSourceCompletenessGranted":False,
"rootArchiveTransferVerification":"Separate root-owned custody; not repeated or substituted by this record review."
}
target=BASE/"derived-result-record-bindings.json"
if target.exists():raise FileExistsError("preserve result")
target.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
print(json.dumps({"path":str(target),"bytes":target.stat().st_size,"sha256":sha(target.read_bytes()),"status":result["status"]},sort_keys=True))

