import json,pathlib,hashlib,datetime
R=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-retained-review-ff770f81")
P=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-node-results-ff770f81/public")
load=lambda p:json.loads(pathlib.Path(p).read_bytes())
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
binding=load(R/"observations/09-mechanical-and-functional-binding.json")
disposition=load(R/"observations/11-terminal-projection-and-source-binding.json")
assert disposition["status"]=="SOURCE_BACKED_PROJECTION_RECONCILED" and not disposition["failedChecks"]
expected_five={s+":terminal output equals saved operation" for s in ["g4-npm-install","g4-npm-install-r2","g4-node-lifecycle","g4-node-mcp-ordering","g4-node-typescript"]}
assert {x["check"] for x in binding["failedChecks"]}==expected_five
closure=load(P/"closure.json")
manifest=load(P/"manifest.json")
assert sha(P/"manifest.json")=="b084893a0ea760dad51635a93e23aed16d58ea8a2b01d145e0b7bc19d39d5570"
assert sha(P/"closure.json")=="56f4bc155dcecc739e100913724810a6006526baf1ead39be4e380639610cf72"
report={
 "schema":1,
 "reviewer":"/root/upstream_gate",
 "conversationID":"conv-ff770f81be75451e8b0afb40f1d7e7da",
 "closedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "disposition":"RETAINED_G4_DESKTOP_HOST_EXECUTION_EVIDENCE_CONSISTENT_WITH_SCOPED_PASS",
 "blockingFindings":[],
 "scope":"Independent review of already-frozen text records and exact custody-listed private MCP text. The reviewer did not repeat the original Node/npm/test/runtime operations, job notifications, process/device probes, API requests, signatures or archives.",
 "originalClosureUnmodified":{"path":str(P/"closure.json"),"sha256":sha(P/"closure.json"),"historicalStatusPreserved":closure["status"]},
 "inputs":{
  "publicRoot":str(P),
  "publicManifest":{"path":str(P/"manifest.json"),"bytes":22609,"sha256":"b084893a0ea760dad51635a93e23aed16d58ea8a2b01d145e0b7bc19d39d5570","payloadCount":123,"payloadBytes":991319,"filesIncludingManifest":124,"allPayloadsIndependentlyRehashed":True,"unlistedFiles":0},
  "closure":{"path":str(P/"closure.json"),"bytes":10412,"sha256":"56f4bc155dcecc739e100913724810a6006526baf1ead39be4e380639610cf72"},
  "privateCustody":{"path":str(P.parent/"private-custody.json"),"bytes":80681,"sha256":"030ab3888c06acb0c933b897ab60e8d65094ca5e862e0b28c989afdd9914921f","entries":213,"publicCopyMetadataPairs":119,"all119PublicCopyPairsMatchManifest":True,"privatelyRehashedTextCount":92,"privatelyRehashedTextBytes":154566,"privateMcpHookFiles":90,"privateMcpHookBytes":147954,"additionalPrivateResourceFiles":2,"additionalPrivateResourceBytes":6612,"excludedRawGitBinaryRecords":2,"rawPrivateTextCopiedToReviewBundle":False},
  "sourceManifestSHA256":"237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0",
  "latestSourceReconciliationSHA256":"18423edf4f713f1e57703205646542881c0a0cea447f005d052b2704e512620e",
  "originalSourceQualificationSHA256":"f97a3c09ff3b1a3f0a20f51dc00bb343327b2913fa4e27aec262648ebfdd2447"
 },
 "sourceAndRuntime":{
  "materializedHostRevision":"7b71827eaf285d8550cf5459d013105256fe314c",
  "latestQualifiedRevision":"d691168fc02e2f658efde5b447ff6c8230d42bc0",
  "exactEntireHostTree":"68c3114d851d281ce67c57e16cb84a2c8d9f69fc",
  "reuseQualification":"The saved exact-ref reconciliation establishes identical complete Host trees, package/lock and selected tests, so the original staged tree is byte-reusable at d691 without restaging. This review made no new ref query/fetch.",
  "sourceFiles":162,"hostFiles":158,"originalHelperFiles":4,
  "sourceProof":"Each successful operation's original driver records a fresh before/after 162-file hash/size comparison to the closed materialization manifest; the review binds those immutable operation records and the unchanged invocation code. It does not perform a new live-workspace hash scan.",
  "selectedSourceProof":"All 18 source-qualification rows match the staged manifest. Five retained package/lock/test texts independently match original Git blob IDs as well as SHA-256/bytes.",
  "originalGuardSHA256":"69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4",
  "originalLauncherSHA256":"aa218760f02ca270c516123f373e2ec737c13bc6c00895db7574593c274b0578",
  "nodeActual":"24.22.1","nodeDeclaredByHost":"24.5.0","nodeVersionDeviation":True,
  "nodeRecordedSHA256":"6f32069480ec14d52b6d7b1f3c7124cfbbc46203abf5ddf5c65b127435f3f329",
  "nodeBinaryRehashedByReviewer":False,
  "npmActual":"11.19.1",
  "originalPackageLockSHA256":"4a1f2ecaae83c3f68cb02b605c03323260bc4bbb32923865d5c654be5736c7b4",
  "installedLockSHA256":"b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2",
  "installedLockRows":166,
  "installedLockComparison":"All 166 full installed package-row objects are exactly equal to the original lock's package objects after excluding its root row. No missing/extra package name or row-field difference.",
  "typeScript":"6.0.3","nodeTypeDeclarations":"24.5.2",
  "registryPayloadAuditClaim":False,
  "sourceQualificationTiming":"Eight source-qualification text records were retained later from existing original observations. Their report explicitly records later retention and absence of independently captured original observation timestamps. This peer does not backdate them."
 },
 "actualOperations":[{
   "stem":op["stem"],"jobID":op["jobID"],"commandExit":op["exit"],"commandSeconds":op["seconds"],"status":op["status"],
   "tap":op.get("tap"),"testNames":op.get("testNames"),"sourceFilesAfterUnchanged":op.get("sourceFilesAfterUnchanged"),
   "stdoutSHA256":op["rawStdoutSHA256"],"stderrSHA256":op["rawStderrSHA256"],
   "resourceRows":op["resourceRows"],"resourceMetrics":op["resourceMetrics"],
   "resourceReason":None,"observerThreadClosed":True,"commandTimeoutSeconds":180,"supervisorTimeoutSeconds":240,"timedOut":False
  } for op in binding["operations"]],
 "npmFirstOutcome":{
  "retainedFailure":"The first original npm command exited 1 before configuration finished: the same /dev/null file was selected for both user and global configuration. Its exact stderr and wrapper traceback remain retained.",
  "classification":"NPM_CONFIGURATION_FAILURE_BEFORE_LOCKED_INSTALL",
  "correctedOperation":"An explicit separate second attempt used two different owned zero-byte configuration files with the same original package lock and no source modification.",
  "correctedAttempt":2,"automaticRetry":False,"firstFailureOverwritten":False,
  "correctedInstall":"Original npm ci exited 0 and installed 166 locked package rows. Scripts/audit/fund were disabled and fetch retries were zero.",
  "nodeDeviationWarningPreserved":True,"testsDuringNpmStaging":0
 },
 "functionalEvidence":{
  "totalSelectedOriginalTests":10,"pass":10,"fail":0,"cancelled":0,"skipped":0,"todo":0,
  "workerLifecycle":{
   "cases":3,
   "evidence":"Exact original selected source plus actual successful TAP and guarded invocation records. Original fixtures delete their own temporary roots; independent retained Worker journal/output-file replay is not claimed.",
   "assertions":[
    "Actual Worker interruption preserves the reason and partial/full captured output through reopening the original job store; the test checks output-file bytes/hash and duplicate-ID rejection.",
    "Explicit timeout preserves partial output, reports didTimeOut=true and wasCancelled=false.",
    "Explicit user cancellation terminates the original Worker, preserves partial output, reports wasCancelled=true and didTimeOut=false."
   ]
  },
  "typescript":{
   "cases":2,
   "evidence":"Exact original selected source plus actual TAP and guarded invocation. The passing test sends 140 repeated argv elements, checks the original compiler reports 6.0.3 and an integrity identifier, and checks emitted dist/source.js. The failing-source test expects the compiler's actual exit 1, diagnostic2322 and no JavaScript; that expected compiler failure is a passing test, distinct from the overall Node test command exit0.",
   "unselectedTestsClaimed":False,
   "temporaryCompilerArtifactsIndependentlyRetained":False
  },
  "mcp":{
   "cases":5,
   "evidence":"The review independently hashes 90 original hook text files and reads their exact HTTP/IPC/frames/job/ownership records without copying authorization material. Their safe semantic projection is retained in observation09.",
   "headerIsNotSubmission":"Queued POST header alone demonstrably does not order entry into the held stdin operation: the fixture records cancellation notification before the affected tools/call. A passing counterexample test is not a claim that header-only ordering is safe.",
   "joinedCancel":"Positive exact-operation cancel ACK is followed by a nonterminal status with result absent; later exact job terminal and journal are cancelled with wasCancelled=true, no affected tools/call frame, one cancellation notification, and unaffected sibling/next calls.",
   "joinedInterrupt":"Positive exact-operation interrupt ACK is followed by a nonterminal status with result absent; later terminal and journal are interrupted, preserve the exact reason and wasCancelled=true, omit the affected tools/call, and preserve sibling/next calls.",
   "falseAckTerminal":"A false cancellation ACK is reconciled through exact completed terminal status, execution ID, finite completion time and result identity; the next call is preserved.",
   "missingAndFailedAck":"The original fixture observes missing status404 then failed cancellation400 and a memory-only failure record with result absent, neverStarted=false; its preexisting witness remains exact and the unaffected call completes.",
   "cleanup":"All five saved ownership receipts record original fixture child SIGTERM exit, empty cleanupErrors, original Nodev24.22.1, and successful exact server stop. This is retained fixture evidence, not a new live host-wide process clearance."
  }
 },
 "mechanicalBinding":{
  "intentOperationCommandAndEnvironment":"All five saved intent fields except evolving status match their final operation. Exact argv agrees across intent/operation/invocation/running records.",
  "terminalIdentity":"All five saved Sentinel job IDs/status/exit/timeout and nontruncated outputs match the completed operation records.",
  "terminalPrintProjection":"The original driver intentionally omits environment from printed JSON; npm also omits actualDesktopNode. The decoded printed projection equals the corresponding complete saved operation for every command. The first npm output additionally retains its exact RuntimeError traceback.",
  "streams":"Every retained stdout/stderr hash equals its raw invocation and operation reference.",
  "resourceMetrics":"Sample counts, file hashes, recorded process identity and all closure aggregate resource values are rederived from the saved samples, counting only actual periodic memory-pressure values.",
  "mcpSpecificIdentities":"The affected operation/request IDs, HTTP ACK/status sequence, original nested observed frames, final job journals and retained witness agree with the selected original assertions.",
  "noMaterialMismatch":True
 },
 "resourceAndCleanupLimits":[
  "One or two resource rows per operation, with exactly one actual memory-pressure observation per operation; omitted periodic fields are not zero or failed observations.",
  "Sampled RSS maxima and allocated bytes are observations, not measured peaks, attributable product storage or performance benchmarks. The fast initial npm failure's sampled RSS0 does not establish zero process memory.",
  "The original guard reported no reason and closed its observer thread for every operation. Command exit and recorded fixture cleanup do not independently prove arbitrary descendant or host-wide absence.",
  "No live process/device scan, CPU utilization, energy, thermal, percentile benchmark or physical-device measurement was performed by this reviewer.",
  "The original guard's filesystem accounting/thread join is not represented as a proven hard16-second bound."
 ],
 "networkAndCredentialScope":[
  "The selected Worker/TypeScript source requires no external network after staging; original MCP tests use owned loopback fixtures. No OS egress-denial claim.",
  "The retained original invocation environment is explicit and credential-minimized. Original Host overrides selected home/cache/npm variables inside its own fixture process; this is preserved behavior.",
  "Dependency staging was a separate original npm operation with fixed lock, disabled scripts and explicit fresh private cache/config controls.",
  "Private raw MCP HTTP/IPC/journal and process-command text remains private. This peer includes only hashes and allowlisted semantic fields, no bearer token or raw private command copy."
 ],
 "reviewerHistory":{
  "rootRetentionReaderFailure":"Root's original retention reader KeyError for periodically absent memory_pressure is retained at public analysis/first-reader-failure.json; no runtime replay occurred. This review independently recomputed using present numeric observations.",
  "reviewerCompilationFailure":"Reader06 had a bracket SyntaxError before executing any new audit reads; exact source/error are preserved.",
  "reviewerSchemaFailure":"Reader07 assumed a top-level terminal id; actual saved format is {ok,job}. The read failure is preserved, with source-backed correction and no job query.",
  "reviewerPreliminaryFlags":"Reader09's five exact full-operation versus printed-JSON comparisons were false under an overly broad projection expectation. Additive reader11 binds the original intentional omitted-field source and first-failure traceback; original observation09 remains unchanged.",
  "displayTruncation":"One model-facing projection display was truncated. The complete successfully saved response/observation was recovered in bounded slices without repeating private/runtime reads.",
  "allSuchFailuresAreReviewerOrRetentionOnly":True,
  "originalOperationsReplayed":0
 },
 "acceptance":{
  "selectedOriginalDesktopHostFunctionalTests":True,
  "entireG4Complete":False,"embeddedNodeMobile":False,"SwiftBroker":False,"SwiptermProductIntegration":False,"bothAppsEndToEnd":False,
  "physicalDevice":False,"performanceRouting":False,"G0LegalApproval":False,"G1SecurityClearance":False,"G6":False,"product":False,"distributionAllowed":False
 },
 "actionsNotPerformed":["Original helper import","Node or npm invocation","Test replay","Live job/notification query","Live process/device/cache scan","HTTP/API/fetch","Signature verification","Archive read","Binary rehash","Source/runtime mutation","Publication or external transfer"]
}
closed=R/"closed";closed.mkdir(exist_ok=True)
rp=closed/"g4-node-host-result-review.json"
with rp.open("x") as f:json.dump(report,f,ensure_ascii=False,indent=2,sort_keys=True);f.write("\n")
files=[]
for folder in ["observations","readers"]:
 for path in sorted((R/folder).rglob("*")):
  if path.is_file():
   files.append({"path":"../"+path.relative_to(R).as_posix(),"bytes":path.stat().st_size,"sha256":sha(path)})
files.append({"path":rp.name,"bytes":rp.stat().st_size,"sha256":sha(rp)})
m={"schema":1,"scope":"One independent retained-text result review; no raw private authorization-bearing evidence or duplicate public bundle","files":files,"fileCount":len(files),"totalBytes":sum(x["bytes"] for x in files),"acceptanceInheritedFromRuntimeBeyondScopedDesktopTests":False}
mp=closed/"g4-node-host-result-review-manifest.json"
with mp.open("x") as f:json.dump(m,f,indent=2,sort_keys=True);f.write("\n")
print(json.dumps({"report":{"path":str(rp),"bytes":rp.stat().st_size,"sha256":sha(rp)},"manifest":{"path":str(mp),"bytes":mp.stat().st_size,"sha256":sha(mp)},"payloadCount":len(files),"payloadBytes":m["totalBytes"],"filesIncludingManifest":len(files)+1,"totalBytesIncludingManifest":m["totalBytes"]+mp.stat().st_size,"disposition":report["disposition"]}))
