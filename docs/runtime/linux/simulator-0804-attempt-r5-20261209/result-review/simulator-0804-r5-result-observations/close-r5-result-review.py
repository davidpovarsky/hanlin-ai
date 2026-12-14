#!/usr/bin/env python3
"""Close the additive independent R5 saved-record result review."""
import datetime,hashlib,json,pathlib
base=pathlib.Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804")
obs=base/"simulator-0804-r5-result-observations";closed=base/"closed"
def sha(b):return hashlib.sha256(b).hexdigest()
d=json.loads((obs/"derived-r5-result-bindings.json").read_bytes())
def read_observation(name):return json.loads(json.loads((obs/name).read_bytes())["toolResult"]["output"])
inv=read_observation("frozen-inventory-and-outcome.json")
gen=read_observation("frozen-generated-state-spec-and-retention.json")
core=read_observation("frozen-core-command-and-cleanup-records.json")
outcome=json.loads(inv["selected"]["outcome.json"]["text"])
source=json.loads(next(x["text"] for x in core["files"] if x["path"]=="inner/receipts/source-identity.json"))
files={x["path"]:x for x in inv["inventory"]}
report={
"schema":1,
"createdUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
"conversation":"conv-ff770f81be75451e8b0afb40f1d7e7da",
"reviewer":"/root/quality_upstream",
"status":"CLOSED",
"disposition":"CONSISTENT_RETAINED_R5_READINESS_TIMEOUT; NO_TARGET_BUILD_OR_XCTEST_ACCEPTANCE",
"scope":"One independent review of actual frozen R5 text at9f034323. Exact previously accepted source review is reused. No live source/cache/device/process/job query, native/helper/test/import, API request, archive/binary payload read or rehash, or retry.",
"reviewedResult":{
 "commit":d["revision"],
 "worktree":"/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81",
 "prefix":"docs/runtime/linux/simulator-0804-attempt-r5-20261209",
 "manifest":files["manifest.json"],"outcome":files["outcome.json"],
 "summary":files["inner/receipts/summary.json"],"terminal":files["outer/sentinel-job.json"],
 "textFilesIncludingManifest":101,"totalTextBytes":1100294,
 "manifestPayloads":100,"manifestPayloadBytes":1082664,
 "allManifestEntriesMatchImmutableGitBlobBytes":True,
 "rawSnapshotFiles":93,"rawSnapshotBytes":1007084
},
"acceptedSourceReuse":{
 "sourceCommit":source["controller_revision"],
 "executedDocsRetentionHead":source["observed_head"],
 "sourceReviewSHA256":d["sourceReviewReusedSHA256"],
 "sourceReviewRetainedByOwnerCommit":"6f90ae7ffeea94661a6d019f4cfef69b34b6ff5e",
 "dispatcher":source["source_files"]["Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py"],
 "specificationSHA256":source["specification_sha256"],
 "allEightConsumedInputsMatchExactAcceptedSourceAndFrozenSpec":True,
 "sourceAndSpecAfterHashesMatch":True,
 "priorImplementationReviewRepeated":False,
 "rootAuthorizationAndPreflightBound":True,
 "recordedWorkspaceWasFreshBeforeDispatch":True
},
"actualResult":{
 "job":d["job"],"timing":d["timing"],
 "classification":outcome["classification"],
 "resolver":d["resolver"],"readiness":d["readiness"],
 "sequence":["One root-authorized original resolver and three prior private-cache Git admissions succeeded.","The generated lock/state and original Simulator slice identities were admitted.","One newly created owned Simulator entered the original bootstatus command.","The command reached its240-second deadline, exit-9 and timed_out=true.","The controller failed and closed owned cleanup; no test-target/library build or XCTest followed."],
 "wrapperSuccessIsNotAcceptance":True,
 "noAutomaticRetry":True,
 "readinessLog":d["readinessLog"],
 "causalLimit":"The final nonterminal Data Migration/AddressBookLegacy.migrator state is observed. The cause of stalled readiness is not established; no engine or guest fixture executed.",
 "manifestCompilation":"The retained resolver stderr records original consumer and SwiptermKit Package.swift compilation/linking. This is package-manifest evaluation on the Mac, not the iOS target/library or XCTest build.",
 "current0804SimulatorFixtureRowsExecuted":0,
 "targetBuild":"NOT_RUN",
 "XCTest":"NOT_RUN",
 "rootOwnedNoFurtherRunDecision":"This review authorizes no successor, timeout increase or replay."
},
"identityAndInputCustody":{
 "packageRevision":"12384d711b95fce50da5ec43acba78e3be45c0b6",
 "originalFixtureSHA256":"70f5faaa48e7258d749f66448f58475156a31411f283678c9fe7d86b7c88f21d",
 "stagedPackageSHA256":"b40051dbb11a868a24c3b998a69c1bfbff9af950f21304434241ce0449d35673",
 "upstreamManifestSHA256":"442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf",
 "generatedState":d["generatedState"],
 "originalInputRecords":30,"allRecordedBeforeAfterFailureInputRowsEqual":True,
 "beforeRecord":files["inner/receipts/inputs-before.json"],
 "afterFailureRecord":files["inner/receipts/inputs-after-failure.json"],
 "successPathAfterAbsent":True,
 "originLockAndArtifactReceiptBindingVerifiedFromText":True,
 "actualBinaryAndRootfsHashesAreInheritedFromExecutedReceipts":"No reviewer payload hash replay.",
 "copiedCacheOriginAndAlternates":"Both point into this fresh R5 SourcePackages repository after resolution; no prior failed workspace state or lock is transplanted.",
 "cacheAndNetworkLimits":"Original SwiftPM sandbox remains enabled in the submitted argv/policy. Resolver stderr reports repository and both binary artifacts fetched from cache. This is not an endpoint trace or proof that every original-tool transport action was offline. Original HOME remains, and system-service/incidental cache behavior is not claimed fully isolated."
},
"commandEvidence":{"pairsVerified":18,"commands":d["commands"],"onlyNonzeroReceipt":"simulator-readiness=-9/timed_out=true","rawStreamsUnchanged":True},
"resourceEvidence":{
 "phaseSamples":d["resources"],
 "deviceAllocation":d["deviceAllocation"],
 "fixedLimits":d["limits"],
 "R4CallbackFailureRecurrence":"No callback or measurement error is recorded in R5; both reason fields null,3+185 successful rows, observers closed.",
 "perProbeDuration":"NOT_RECORDED;39 device-size samples do not establish a5-second or future probe latency guarantee.",
 "RSSScope":"Sampled owned resolver/simctl descendants only, not all CoreSimulator system services or whole-host memory.",
 "measurementScope":"Resource samples and source setup durations are not engine benchmarks, energy measurements or product/device acceptance.",
 "sharedSummaryDefaultMetadata":{"runtime_deadline_seconds":180,"qualification":d["sharedGuardDefaultMetadataQualification"]},
 "observerJoinGuarantee":False
},
"cleanup":{
 "record":files["inner/receipts/cleanup.json"],
 "observedPIDStartIdentityUnionMatchesCleanup":True,
 "observedIdentityCount":6,
 "observedPIDs":[x["pid"] for x in d["cleanup"]["observed_owned_identities"]],
 "recordedRemainingMatchingIdentities":[],
 "controllerPID":62453,"controllerSeparatelyReaped":True,
 "ownedUDID":d["cleanup"]["owned_udid"],
 "savedDeviceStateBeforeCleanup":"Booted",
 "savedFinalDeviceState":"Shutdown",
 "savedFinalDeviceAllocatedBytes":478920704,
 "savedFinalDuExit":0,
 "savedFinalDuSeconds":0.2325099580000085,
 "errors":[],
 "noEraseDeleteRestartOrOtherDeviceTargetingRecorded":True,
 "scope":"Six observed PID/start identities plus the separately reaped controller. No assertion about arbitrary unobserved service descendants; no fresh process/device query."
},
"retainedAbsences":d["retainedSuccessPathAbsences"],
"evidenceIntegrityAndHistory":{
 "originalR1ThroughR4AndR5RawReceiptsUnchanged":True,
 "frozenOutcomePendingReviewFieldPreserved":True,
 "ownerClosureAuthoringErrors":json.loads(inv["selected"]["closure-reader-history.json"]["text"]),
 "reviewInterruptedInitialRead":"One first immutable-text tool call was interrupted without a returned/saved observation. Completion was not queried. Only missing saved text was read again; no native/request/archive operation was repeated.",
 "toolDisplayTruncation":"One model-facing display exceeded its token budget, but the raw tool output was saved before display and JSON parsed successfully. No raw transport loss or repeat read resulted.",
 "pureLocalDerivation":"The saved-record derivation completed once with all assertions; this is not a product test or runtime.",
 "sourceCustodyNotUniversalAuthenticity":"Git/text hashes establish consistency with the retained execution records. They do not independently authenticate physical/device/security/license assertions."
},
"findings":{
 "blockingRecordInconsistencies":[],
 "classification":"No material mismatch found between actual raw command/stream/state/resource/input/cleanup records and the frozen failed-outcome description.",
 "acceptanceLimit":"Current0804 Simulator remains unestablished because no test target or original11-row XCTest ran. All physical,product,G0/G1,security and distribution flags remain false."
},
"acceptance":outcome["acceptance"],
"reviewActions":d["readerActions"],
"retentionOwner":"/root",
"observationDirectory":"../simulator-0804-r5-result-observations/"
}
rp=closed/"simulator-0804-r5-result-review.json"
assert not rp.exists()
rp.write_text(json.dumps(report,indent=2,ensure_ascii=False)+"\n")
all_files=[rp]+sorted(p for p in obs.iterdir() if p.is_file())
manifest={"schema":1,"scope":"Additive independent retained-record Simulator0804 R5 actual-result review; original relative observation layout.","files":[]}
for p in all_files:
 raw=p.read_bytes(); rel=p.relative_to(closed) if p.parent==closed else pathlib.Path("..")/p.relative_to(base)
 manifest["files"].append({"path":str(rel),"bytes":len(raw),"sha256":sha(raw)})
mp=closed/"simulator-0804-r5-result-review-manifest.json"
assert not mp.exists()
mp.write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+"\n")
print(json.dumps({"report":{"path":str(rp),"bytes":rp.stat().st_size,"sha256":sha(rp.read_bytes())},"manifest":{"path":str(mp),"bytes":mp.stat().st_size,"sha256":sha(mp.read_bytes())},"filesIncludingManifest":len(all_files)+1,"totalBytesIncludingManifest":sum(p.stat().st_size for p in all_files)+mp.stat().st_size},indent=2))

