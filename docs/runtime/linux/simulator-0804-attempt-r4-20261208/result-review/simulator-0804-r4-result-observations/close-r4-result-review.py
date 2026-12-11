from pathlib import Path
import json,hashlib,datetime,os
B=Path('/workspace/scratch/0eb5500e7ead/review-compatibility-0804');O=B/'simulator-0804-r4-result-observations';C=B/'closed'
def sha(b):return hashlib.sha256(b).hexdigest()
def saved(n):return json.loads(json.loads((O/n).read_text())['toolResult']['output'])
def bind(p):
 b=p.read_bytes();return {'path':os.path.relpath(p,C),'bytes':len(b),'sha256':sha(b)}
a=saved('frozen-manifest-and-outcome.json');b=saved('frozen-execution-guard-and-manifest-parity.json');c=saved('frozen-input-resource-and-device-records.json');d=saved('frozen-generated-admissions-and-custody.json');e=saved('frozen-original-text-custody-map.json')
pfx='docs/runtime/linux/simulator-0804-attempt-r4-20261208/'
rows={r['path'].removeprefix(pfx):r for r in a['files']}
for ob in [b,c,d]:
 for r in ob.get('selectedText',[]):rows[r['path']]=r
j=lambda n:json.loads(rows[n]['text'])
outcome=j('outcome.json');manifest=j('manifest.json');tab={r['path']:r for r in manifest['entries']}
summary=j('inner/receipts/summary.json');guard=j('inner/receipts/simulator-readiness-resource-summary.json');cleanup=j('inner/receipts/cleanup.json');outer=j('outer/dispatch-result.json');job=j('outer/sentinel-job.json')['job'];start=j('outer/dispatch-start.json');auth=j('outer/authorization.json')
derived=json.loads((O/'derived-r4-result-bindings.json').read_text())
assert derived['status']=='RETAINED_R4_CALLBACK_MEASUREMENT_FAILURE_BINDINGS_CONSISTENT'
assert json.loads((O/'derived-reader-result.json').read_text())['exit_code']==0
report={
 'schema':1,'type':'Independent frozen actual-result review','attempt':4,'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','reviewer':'/root/quality_upstream','owner':'/root/upstream_gate','rootDispatcher':'/root',
 'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'disposition':'RETAINED_R4_FIRST_CALLBACK_MEASUREMENT_FAILURE_EVIDENCE_CONSISTENT; CURRENT_0804_SIMULATOR_ACCEPTANCE_NOT_ESTABLISHED',
 'blockingEvidenceFindings':[],
 'scope':{
  'assigned':'Review the first actual R4 result from immutable retained records only, with precise failure classification, generated-input binding, sampled resources and owned cleanup.',
  'included':['Frozen Git/blob and public-manifest parity for all 99 retained text files','Actual root authorization, source-review binding, wrapper/controller/guard separation and recorded command-stream checks','Recorded original Git/cache and resolver admissions, genuine generated package/lock/state and two Simulator slice identities','Before/after-failure original-input equality, resource JSONL accounting, owned device transitions and cleanup','Selected original text-custody and explicit absent test/success outputs'],
  'excluded':['R4 source re-analysis or controls','Later diagnosis or R5 proposal','Live device/process/du/cache/host probes','Job or notification query','Resolver, compiler, native, XCTest or test rerun','Original binary/archive rehash or archive/replica operation','Provider request, help or signature operation'],
  'reviewerOperations':derived['reviewerOperations'],
  'attribution':'Attributed independent review of saved records, not a cryptographic signature or a replay of any actual operation.'
 },
 'frozenIdentity':{
  'worktree':'/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81',
  'resultCommit':a['commit'],'prefix':pfx.rstrip('/'),
  'fileCount':99,'textBytes':874433,'payloadCountExcludingManifest':98,
  'allFrozenWorkingTextAndGitBlobParity':True,
  'manifest':{k:v for k,v in rows['manifest.json'].items() if k!='text'},
  'outcome':{k:v for k,v in rows['outcome.json'].items() if k!='text'},
  'executedControllerRevision':summary['source']['controller_revision'],
  'observedExecutionHEAD':summary['source']['observed_head'],
  'allowedFullStatus':summary['source']['full_status_lines'],
  'controllerSHA256':outer['sourceSHA256After'],
  'specificationSHA256':outer['specSHA256After'],
  'originalSourceReview':{'path':'outer/independent-source-review.json','bytes':tab['outer/independent-source-review.json']['bytes'],'sha256':tab['outer/independent-source-review.json']['sha256'],'reusedWithoutReanalysis':True},
  'allEightActualSourceIdentitiesMatchAcceptedSourceFreeze':True,
  'sourceAndSpecificationAfterMatch':True,
  'currentWorktreeSourceNotUsedAsHistoricalExecutionIdentity':True,
  'originalInnerWorkspace':summary['workspace'],
  'originalOuterWorkspace':'/Users/m1/builds/hanlin-linux-sim-0804-outer-ff770f81-r4'
 },
 'actualOutcome':{
  'jobID':job['id'],
  'sentinelWrapper':{'status':job['status'],'exitCode':job['exit_code'],'seconds':job['duration_s'],'startedUTC':job['started_at'],'finishedUTC':job['finished_at'],'outputTruncated':job['output_truncated'],'record':tab['outer/sentinel-job.json']},
  'outerController':{'exitCode':outer['exitCode'],'seconds':outer['elapsedSeconds'],'startedUTC':outer['startedUTC'],'finishedUTC':outer['finishedUTC'],'outerTimedOut':outer['outerTimedOut'],'ownedPID':outer['ownedPID'],'ownedLeaderReaped':outer['ownedLeaderReaped'],'signalsSent':outer['signalsSent'],'record':tab['outer/dispatch-result.json']},
  'innerController':{'status':summary['status'],'failedPhase':summary['failed_phase'],'error':summary['error'],'seconds':summary['duration_seconds'],'startedUTC':summary['started_at'],'finishedUTC':summary['finished_at'],'record':tab['inner/receipts/summary.json']},
  'parsedWrapperOutputMatchesOuterResult':True,
  'outerRecordedSummaryHashMatchesExactRetainedInnerSummary':True,
  'controllerStdoutProjectionMatchesSummary':True,
  'automaticRetry':False,
  'originalResolver':outcome['actualLayers']['originalResolver'],
  'simulatorReadiness':outcome['actualLayers']['simulatorReadiness'],
  'stageDisposition':outcome['actualStageDisposition'],
  'meaning':'The wrapper completed its supervisory task, while the controller correctly records failure. Original resolver and dependency admission passed. The owned readiness process was stopped by the resource guard before any target-build or XCTest invocation.'
 },
 'failureClassification':{
  'classification':outcome['classification'],
  'guardReason':guard['reason'],
  'callbackException':guard['caller_cancellation_callback_error'],
  'readinessSeconds':derived['readinessSeconds'],
  'readinessExit':-9,'readinessTimedOut':False,'readinessCommandCeilingSeconds':240,
  'activeDeadlineSeconds':600,'outerWaitSeconds':650,
  'guardResourceSummaryRecord':tab['inner/receipts/simulator-readiness-resource-summary.json'],
  'actualGuardCleanup':guard['cleanup'],
  'outerSignalsRemainDistinct':[],
  'notTheReadinessDeadline':'The readiness command ran 22.017631125 seconds and recorded timed_out=false. The failure is the caller cancellation callback error, not expiration of its 240-second limit or the 600-second active deadline.',
  'earlierRecoveredTelemetryError':outcome['resources']['simulator-readiness']['telemetry_error_rows'],
  'whyEitherProbeExceededItsBudget':'NOT_ESTABLISHED_IN_REVIEWED_OUTCOME',
  'failedDuEvidenceLimit':'The original callback exception identifies /usr/bin/du -sk, the exact owned device path and the three-second timeout. No separate failed-du PID, measured duration, stdout or stderr receipt is retained. The later successful post-shutdown measurement is a distinct invocation.',
  'noEngineFaultInference':True,
  'historicalDistinction':'R3 stopped at its readiness deadline. R4 stopped on a measurement callback error. Earlier immutable failures and any later separate diagnosis are not rewritten or combined into a causal claim.'
 },
 'recordedBootStatus':{
  'lastStatus':derived['lastBootStatus'],
  'lastReason':derived['lastBootReason'],
  'stdoutRecord':tab['inner/receipts/simulator-readiness.stdout.log'],
  'stderrRecord':tab['inner/receipts/simulator-readiness.stderr.log'],
  'qualification':'This is nonterminal progress while the guard measurement failed. The reported LaunchServices migration status does not establish an underlying cause, an engine crash, migration failure or eventual readiness.',
  'bootedStateIsNotReadinessSuccess':True
 },
 'originalDependencyAndInputCustody':{
  'packageRevision':summary['package_revision'],
  'actualConsumerManifest':outcome['actualDependencyCustody']['actualConsumerManifest'],
  'generatedLock':outcome['actualDependencyCustody']['generatedLock'],
  'generatedWorkspaceState':outcome['actualDependencyCustody']['generatedWorkspaceState'],
  'actualConsumedBeforeTestRecord':outcome['actualDependencyCustody']['record'],
  'threeOriginalGitAdmissions':{'bare':j('inner/receipts/copied-cache-bare.json'),'commit':j('inner/receipts/copied-cache-commit.json'),'manifest':j('inner/receipts/copied-cache-manifest.json'),'admission':j('inner/receipts/copied-cache-admission.json')},
  'copiedCacheLayout':j('inner/receipts/copied-cache-layout.json'),
  'generatedLockBinding':{'originHashMatchesActualConsumerManifest':True,'singleExactPinnedOriginalDependency':True,'lockPreseeded':False,'lockAuthoredByDispatcher':False,'sameLockBytesAsEarlierAttemptDoesNotImplyReuse':'The R4 policy and original invocation record fresh generation; output identity equality alone is not evidence of transplantation.'},
  'generatedWorkspaceArtifacts':j('inner/SourcePackages/workspace-state.json')['object']['artifacts'],
  'recordedActualSimulatorSlices':summary['consumed_before_test']['actual_simulator_slices'],
  'sliceQualification':'These actual R4 recorded hashes match the pinned prior published input identities. This reviewer did not rehash the framework binaries, inherit any old runtime acceptance or claim that extracted slices were linked or executed.',
  'inputSnapshots':outcome['inputCustody'],
  'allThirtyBeforeAfterFailureInputRecordsEqual':True,
  'allThirtyRecordedActualSourceHashesEqualExpectedHashes':True,
  'afterFailureTimestamp':next(x['after'] for x in c['beforeAfterFieldComparison'] if x['key']=='at'),
  'historicalSuccessAfterAbsent':True,
  'recordedSourceAndDonorMutationRequested':False,
  'originalSandboxAndNetworkScope':j('inner/receipts/resolver-policy.json'),
  'privacyLimit':'The exact original sandbox and scoped resolver flags were recorded. This is not a general offline, endpoint-firewall or full Apple/XPC incidental-cache-isolation claim.'
 },
 'resourceObservations':{
  'perPhase':derived['resourceStats'],
  'readinessRowsVersusObservations':'Six JSONL rows contain five valid host-resource measurements and one earlier ps telemetry error. The final valid host measurement also carries the terminal device-storage callback error; it is not a successful device measurement or readiness success.',
  'successfulDeviceSizeSamples':derived['deviceSuccessfulSizeSamples'],
  'postShutdownDeviceBytes':269488128,
  'postShutdownMeasurement':outcome['resources']['owned_device']['post_shutdown_measurement'],
  'postShutdownMeasurementStdout':c['postShutdownStorageCommand']['stdout'],
  'scope':'Finite samples of owned command/workspace/device allocations and host free-memory/disk readings only. They are not total launchd CoreSimulator service RSS, continuous peaks, engine speed, energy measurements or a causal explanation of probe latency.',
  'noExhaustionFindingInRecordedSuccessfulSamples':True,
  'observationFailureStillTerminal':True
 },
 'ownedCleanup':{
  'record':tab['inner/receipts/cleanup.json'],
  'recordedCleanup':cleanup,
  'observedPIDStartIdentityCount':6,
  'observedPIDStartIdentities':derived['observedPIDStartIdentities'],
  'outerControllerSeparatelyReaped':42466,
  'guardThreadClosed':True,
  'resolverGuardThreadClosed':True,
  'recordedDeviceLifecycle':c['recordedDeviceLifecycle'],
  'finalState':'Shutdown','finalAllocatedBytes':269488128,
  'originalDeviceStorageMeasurementSeconds':0.29343604099999965,
  'otherDevicesTargeted':False,'deleteEraseOrRestartRequested':False,
  'reviewerSignalsAndCleanupActions':0,
  'scopeLimit':'Absence applies to the six sampled PID/start identities plus the separately reaped controller. No host-wide absence or unrecorded failed-probe PID disposition is asserted. Device state transitions are read from saved lists, not new observations.'
 },
 'custodyAndAbsences':{
  'all18RecordedCommandStreamPairsBoundToFrozenStdoutAndStderr':True,
  'commandSummary':b['commandStreams'],
  'authoritativePrivateTextSnapshot':j('private-custody.json')['authoritativeTextSnapshot'],
  'selectedOriginalTextFiles':92,'selectedOriginalTextBytes':777888,
  'allSelectedIdentitiesMatchFrozenPublicManifest':True,
  'additionalPublicPayloadPaths':e['remainingPublicPayloads'],
  'recordedAbsentOutputs':outcome['absences'],
  'absentOutputCount':21,
  'originalTargetBuild':'NOT_RUN','originalXCTestAnd11Rows':'NOT_RUN',
  'manifestProcessingDistinctFromTargetBuild':'Original resolver tooling and a manifest process are observed. They are not an original library/test-target build or execution of the 11-row XCTest fixture.',
  'binaryInputsCopiedOrHashedByReviewer':False,
  'rootOwnsPublicationReplicaAndArchive':True,
  'privatePayloadStatus':'Recorded framework/rootfs/cache/device payloads remain at their owned locations. This peer review only covers retained text custody; separate root replication records are not inferred.',
  'outcomeHistoricalPendingReviewFieldPreserved':True
 },
 'acceptance':{
  'current0804Simulator':False,'physicalDevice':False,'G0':False,'G1':False,'product':False,'security':False,'distribution':False,
  'scope':'The evidence supports the first guard-triggered failure and its cleanup, plus completed setup admissions. It does not grant Simulator or product acceptance.'
 },
 'reviewEvidence':{
  'derivedBindingReceipt':bind(O/'derived-r4-result-bindings.json'),
  'observations':[bind(O/n) for n in ['frozen-manifest-and-outcome.json','frozen-execution-guard-and-manifest-parity.json','frozen-input-resource-and-device-records.json','frozen-generated-admissions-and-custody.json','frozen-original-text-custody-map.json']],
  'derivationResult':bind(O/'derived-reader-result.json'),
  'readerSelfReview':bind(O/'derivation-self-review-disposition.json'),
  'selfReviewScope':'One unused always-true expression in the derivation receives no evidence credit; the following strict timeline assertion independently executed. Historical reader bytes and successful output are retained unchanged.',
  'sourceReviewOrOtherClosedUnitRepeated':False,
  'laterDiagnosisOrR5Examined':False,
  'retentionOwner':'/root',
  'relativeLayout':'Keep closed report and sibling simulator-0804-r4-result-observations paths as listed by the files manifest.'
 }
}
p=C/'simulator-0804-r4-result-review.json';data=(json.dumps(report,indent=2,sort_keys=True,ensure_ascii=False)+'\n').encode()
with p.open('xb') as f:f.write(data)
entries=[bind(q) for q in sorted(O.iterdir()) if q.is_file()]+[bind(p)]
mf={'schema':1,'kind':'Independent R4 retained-result peer bundle','reviewer':'/root/quality_upstream','conversationID':report['conversationID'],'resultCommit':a['commit'],'reviewFile':p.name,'files':entries,'fileCountExcludingManifest':len(entries),'bytesExcludingManifest':sum(x['bytes'] for x in entries),'preserveRelativeLayout':True,'retentionOwner':'/root'}
mp=C/'simulator-0804-r4-result-review-manifest.json'
with mp.open('xb') as f:f.write((json.dumps(mf,indent=2,sort_keys=True)+'\n').encode())
for row in entries:
 raw=(C/row['path']).read_bytes();assert len(raw)==row['bytes'] and sha(raw)==row['sha256']
print(json.dumps({'report':bind(p),'manifest':bind(mp),'bundleFiles':len(entries)+1,'bundleBytes':sum(x['bytes'] for x in entries)+mp.stat().st_size,'disposition':report['disposition']},indent=2))

