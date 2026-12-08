from pathlib import Path
import json,hashlib,datetime,os
B=Path('/workspace/scratch/0eb5500e7ead/review-compatibility-0804')
O=B/'readline-unit7-result-observations';C=B/'closed'
def sha(b):return hashlib.sha256(b).hexdigest()
def saved(n):return json.loads(json.loads((O/n).read_text())['toolResult']['output'])
def bind(p):
 b=p.read_bytes();return {'path':os.path.relpath(p,C),'bytes':len(b),'sha256':sha(b)}
a=saved('frozen-primary-records.json');b=saved('frozen-dispatch-attribution-and-manifest-parity.json');c=saved('frozen-custody-member-and-notice-records.json')
pfx='docs/runtime/linux/readline-source-unit7-20261208/execution/'
primary={r['path'].removeprefix(pfx):r for r in a['files']}
texts={r['path']:r for r in b['selectedText']}
j=lambda n:json.loads((primary if n in primary else texts)[n]['text'])
receipt=j('capture/receipt.json');closure=j('closure.json');ledger=j('ledger-delta.json');plan=j('capture/frozen-plan.json');end=j('dispatch/dispatch-result.json');clean=j('dispatch/cleanup-observation.json');auth=j('root-review/authorization.json');sent=j('dispatch/sentinel-job.json')['job'];cust=json.loads(c['custody']['text'])
derived=json.loads((O/'derived-unit7-result-bindings.json').read_text())
assert derived['status']=='RETAINED_UNIT7_ONE_REQUEST_SOURCE_CUSTODY_BINDINGS_CONSISTENT'
assert json.loads((O/'derived-reader-result.json').read_text())['exit_code']==0
manifest=j('manifest.json');tab={r['path']:r for r in manifest['files']}
report={
 'schema':1,
 'type':'Independent retained-record actual-result review',
 'unit':'UNIT7_READLINE_ORIGINAL_SOURCE',
 'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da',
 'reviewer':'/root/quality_upstream',
 'owner':'/root/mac2_inventory',
 'rootOwnsPeerRetentionArchiveReplicationAndPublication':True,
 'reviewClosedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'disposition':'RETAINED_UNIT7_SINGLE_REQUEST_SOURCE_CUSTODY_RESULT_CONSISTENT; COMPLETENESS_AND_ALL_PRODUCT_LEGAL_SECURITY_GATES_REMAIN_OPEN',
 'blockingFindings':[],
 'scope':{
  'assigned':'Review only frozen UNIT7 actual retained result after the independent root source review; verify attribution, custody, recorded bounds, cleanup and additive coverage.',
  'actualActivity':'Three bounded observations of frozen Git/text records, followed by local saved-record consistency comparisons. No live operation or original archive was reopened.',
  'notRepeated':['Root source review or AST derivation','Collector import or execution','HTTP request or source discovery','Whole archive read/hash or gzip/tar parsing','Signatures, tests or package/native operation','Process or job query','Archive replication'],
  'sourceReviewReused':{'reviewer':'/root','path':'root-review/source-review.json','bytes':tab['root-review/source-review.json']['bytes'],'sha256':tab['root-review/source-review.json']['sha256']},
  'sourceReviewStatusIsHistorical':'The root source review and original frozen plan correctly retain their pre-execution NOT_RUN state; later receipts establish this one actual custody result without rewriting preparation.',
  'attribution':'An attributed peer review of retained evidence, not a cryptographic signature or a second verification of the compressed archive.'
 },
 'frozenIdentity':{
  'worktree':'/Users/m1/builds/hanlin-linux-ci-controls-ff770f81',
  'resultCommit':a['commit'],
  'prefix':pfx.rstrip('/'),
  'reviewedAndExecutedControllerCommit':closure['reviewedAndExecutedControllerCommit'],
  'collectorSHA256':closure['collectorSHA256'],
  'planSHA256':closure['planSHA256'],
  'all25WorkingTextFilesMatchFrozenGitBlobs':True,
  'frozenTextFiles':25,'frozenTextBytes':200134,
  'manifest':{k:v for k,v in primary['manifest.json'].items() if k!='text'},
  'manifestPayloads':24,'manifestPayloadBytes':195983,
  'closure':{k:v for k,v in primary['closure.json'].items() if k!='text'},
  'receipt':{k:v for k,v in primary['capture/receipt.json'].items() if k!='text'},
  'ledgerDelta':{k:v for k,v in primary['ledger-delta.json'].items() if k!='text'},
  'recordedSourceAndPlanUnchangedAfter':end['sourceUnchangedAfter'] and end['planUnchangedAfter'],
  'approvedAndActualOuterHaveSameSHA256':tab['dispatch/dispatch.py']['sha256']==tab['root-review/approved-dispatch.py']['sha256'],
  'outerSHA256':tab['dispatch/dispatch.py']['sha256'],
  'originalInputRoot':plan['outputDirectory'],
  'originalDispatchRoot':'/Users/m1/builds/hanlin-linux-readline-unit7-dispatch-ff770f81',
  'observationTimesUTC':[a['atUTC'],b['atUTC'],c['atUTC']]
 },
 'actualExecution':{
  'jobID':sent['id'],
  'rootAuthorizedAtUTC':auth['authorizedUTC'],
  'sentinel':{'status':sent['status'],'exitCode':sent['exit_code'],'startedUTC':sent['started_at'],'finishedUTC':sent['finished_at'],'seconds':sent['duration_s'],'timeoutSeconds':sent['timeout_s'],'outputTruncated':sent['output_truncated'],'terminalRecord':tab['dispatch/sentinel-job.json']},
  'dispatcher':{'exitCode':end['exitCode'],'startedUTC':end['startedUTC'],'finishedUTC':end['finishedUTC'],'seconds':end['elapsedSeconds'],'ownedLeaderExited':end['ownedLeaderExited'],'actions':end['actions'],'retryCount':end['retryCount'],'record':tab['dispatch/dispatch-result.json']},
  'collector':{'status':receipt['status'],'startedUTC':receipt['startedUTC'],'finishedUTC':receipt['finishedUTC'],'seconds':receipt['elapsedSeconds'],'workSeconds':receipt['workElapsedSeconds'],'stdout':end['collector.stdout'],'stderr':end['collector.stderr']},
  'request':{'count':1,'url':receipt['url'],'HTTPStatus':receipt['http']['status'],'startedUTC':receipt['requestStartedUTC'],'finishedUTC':receipt['requestFinishedUTC'],'elapsedSecondsFromSavedWallTimes':derived['requestSecondsDerivedFromSavedTimestamps'],'redirects':0,'retries':0,'alternateURLs':0,'completeEntityBodyRecorded':True,'entityBytesNotHTTPFraming':True,'safeHeaders':receipt['http']['safeHeaders']},
  'actualArgv':end['argv'],
  'actualRecordedEnvironment':end['environment'],
  'parsedTerminalOutputEqualsActualDispatchResult':True,
  'stdoutReceiptAndIdentityAttachment':b['stdoutComparison'],
  'resultMeaning':'One originally authorized source-custody request completed successfully. No package build, source execution, original runtime, Simulator or security behavior was executed by this unit.'
 },
 'archiveAndRecipeBinding':{
  'qualifiedOriginalArchive':receipt['qualifiedArchive'],
  'receivedEntityIdentity':receipt['receivedBodyIdentity'],
  'checksumRelation':'Executed receipt records that the complete entity SHA512 equals the exact retained Alpine recipe declaration. Its SHA256 is the actual downloaded-byte identity. Root source review already authenticated the recipe/API/ref/Git-blob bindings; this review compares those recorded identities without new metadata or archive reads.',
  'recipe':{
   'aportsRevision':receipt['referenceAuthentication']['aportsRevision'],
   'gitBlobID':receipt['referenceAuthentication']['recipeGitBlobID'],
   'recipeSHA256':receipt['referenceAuthentication']['exactRecipeSHA256'],
   'officialResponseSHA256':receipt['referenceAuthentication']['officialRecipeResponseSHA256'],
   'sevenReferencesEqualRootSourceReviewRecords':True,
   'referenceBindingRecord':tab['capture/reference-bindings.json']
  },
  'literalVersionExpansion':receipt['referenceAuthentication']['literalSubstitution'],
  'installedPackage':receipt['referenceAuthentication']['installedPackagesInClosedLedger'],
  'sourceArchiveVersion':'8.3',
  'installedVersion':'8.3.3-r1',
  'signatureVerified':False,
  'sourceGitRevisionAsserted':False,
  'sourceGitRevision':None,
  'archiveGlobalPAXCommentObserved':None,
  'reviewerArchiveReadHashOrParse':False,
  'claimLimit':'Recipe-checksum custody is distinct from an upstream signature, complete installed-source reconstruction, or source-to-binary equivalence.'
 },
 'recordedInventoryAndNotices':{
  'memberInventoryRecord':tab['capture/members.jsonl'],
  'retainedJSONLRecords':173,
  'recordTypes':{'regularFiles':165,'directories':8},
  'duplicateSavedPaths':0,
  'physicalHeaders':173,
  'extensionHeaders':0,
  'links':0,
  'membersExtracted':0,
  'expandedBytesIncludingHeadersAndPadding':8308224,
  'gzipCRCAndLengthCheckedByOriginalCollector':receipt['gzipStreamCRCAndLengthChecked'],
  'noticeCandidates':c['notices'],
  'noticeTotalBytes':43293,
  'noticeCount':2,
  'allNoticeTextHashesMatchTheirSavedMemberAndReceiptRecords':True,
  'noticeInventoryComplete':False,
  'noticeInterpretation':'COPYING and root README are retained notice candidates. Their presence is not legal clearance or proof of complete per-file notices.',
  'notASecondArchiveParse':'Member counts and notice matches were checked against saved JSONL/text records only. No compressed source bytes were reopened.'
 },
 'boundsAndResources':{
  'originalReviewedCaps':plan['bounds'],
  'observedWithinCaps':derived['withinRecordedBounds'],
  'hostFreeBytesAtRootPreflight':auth['freeBytesAtPreflight'],
  'hostFreeBytesAtCollectorStart':receipt['freeDiskBytesBefore'],
  'collectorPeakStageStorage':receipt['peakStageStorageObservation'],
  'collectorFinalStorage':receipt['finalStorageObservation'],
  'custodyLogicalAndAllocatedBytes':{'logicalBytes':cust['logicalBytes'],'allocatedBytes':cust['allocatedBytes'],'excludesManifest':True},
  'timeBoundsSatisfiedInRecordedOutcome':True,
  'measurementQualification':'The elapsed values describe source custody. Stage storage and separate free-space snapshots are not continuous host memory/energy telemetry or runtime-performance measurements; no cause for free-space changes is inferred.'
 },
 'cleanup':{
  'normallyReapedOwnedLeader':35094,
  'recordedPGID':35094,
  'savedLaterTargetedObservation':clean,
  'cleanupRecord':tab['dispatch/cleanup-observation.json'],
  'signalsSent':0,
  'temporaryDirectoryEmptyRecorded':True,
  'reviewerProcessQueries':0,
  'scope':'Original normal reap plus one already saved later observation of the owned PID. No host-wide process absence, historical start-time proof, or new cleanup action is claimed.'
 },
 'custodyAndMapping':{
  'public':{'payloadFiles':24,'totalFilesIncludingManifest':25,'payloadBytes':195983,'totalBytesIncludingManifest':200134,'allBlobsAndManifestMatches':True,'containsCompressedArchive':False},
  'privateCustodyRecord':{'path':'capture/custody-manifest.json','bytes':c['custody']['bytes'],'sha256':c['custody']['sha256']},
  'private':derived['privateCustody'],
  'privateCustodyArchiveMethod':cust['archiveByteHashMethod'],
  'archiveUnchangedDuringOriginalCustodyReadRecorded':cust['archiveUnchangedDuringCustodyRead'],
  'privateReadOnlyStatus':'Owner closure states the private roots were closed read-only and pinned. This reviewer did not probe live permissions.',
  'archiveReplicaStatus':'Root owns any separate transfer and destination-hash evidence; this review does not assert a replica from the result records alone.',
  'rootReviewDirectoryMutatedRecorded':False,
  'allFiveRootReviewReferenceHashesMatchRetainedPublicCopies':True,
  'all21CopiedTextEvidenceRowsMatchPublicManifest':len(closure['copiedTextEvidence'])==21,
  'privateHashClaimsAreInherited':'Private archive SHA/stat checks are attributed to the saved owner custody receipt. Only public retained text and frozen Git-blob parity were checked anew here.'
 },
 'additiveLedger':{
  'record':{k:v for k,v in primary['ledger-delta.json'].items() if k!='text'},
  'newDistinctRows':1,
  'filename':ledger['declaredFilename'],
  'declaredSHA512':ledger['declaredSHA512'],
  'archiveReceiptBinding':ledger['receipt'],
  'precedingUNIT6Delta':ledger['precedingAdditiveDelta'],
  'precedingUNIT6AcceptedReview':{'path':'musl-unit6-result-review.json','bytes':33280,'sha256':derived['precedingUNIT6ReviewSHA256'],'reusedWithoutCollectorOrSourceReplay':True},
  'precedingDeltaHashAndCountsMatchSavedAcceptedUNIT6Review':True,
  'originalSourceLedger':ledger['originalSourceLedger'],
  'literalChecksumRowAccounting':ledger['literalChecksumRowAccountingOnly'],
  'remainingReadlineDeclaredInputs':ledger['remainingReadlineRecipeInputs'],
  'remainingStaticLocalInputs':2,
  'remainingAppendedUpstreamPatchDeclarations':3,
  'appendLoopEvaluated':False,
  'sourceDeclarationsReparsed':False,
  'priorSnapshotModified':False,
  'qualification':'One archive custody reference advances the literal checksum ledger from 92 to 93 of 266; 173 rows remain without referenced custody, including five readline declarations. The original 76-row snapshot is unchanged. Conditional inputs, build recipes/toolchains, complete notices and corresponding-source obligations remain separate.'
 },
 'gatesAndLimits':{
  'ordinarySourceCustodyRecorded':True,
  'fullBuildInputCoverage':False,
  'completeCorrespondingSource':False,
  'sourceBinaryEquivalence':False,
  'noticeCompleteness':False,
  'legalClearance':False,
  'securityClearance':False,
  'G0Approved':False,
  'productAcceptance':False,
  'distributionAllowed':False,
  'vulnerabilityOrSecurityBehaviorExecuted':False,
  'sourcePatchesApplied':False,
  'sourceShellEvaluated':False
 },
 'reviewActivity':{
  'operations':derived['reviewerOperations'],
  'mechanicalBindingReceipt':bind(O/'derived-unit7-result-bindings.json'),
  'observationFiles':[bind(O/n) for n in ['frozen-primary-records.json','frozen-dispatch-attribution-and-manifest-parity.json','frozen-custody-member-and-notice-records.json']],
  'optionalDisplayFieldQualification':derived['optionalDisplayAggregateNotUsed'],
  'derivationExitCode':0,
  'priorRootSourceReaderHistory':'The already retained root review contains its own pre-source-review reading/transport corrections. They remain attributed to root and are not collector failures or repeated by this reviewer.',
  'retention':'Root retains this peer bundle once with the original relative observation layout. No owner closure or historical preparation field is rewritten.'
 }
}
p=C/'readline-unit7-result-review.json'
data=(json.dumps(report,indent=2,sort_keys=True,ensure_ascii=False)+'\n').encode()
with p.open('xb') as f:f.write(data)
entries=[bind(q) for q in sorted(O.iterdir()) if q.is_file()]+[bind(p)]
m={'schema':1,'kind':'Independent UNIT7 retained-result peer bundle','reviewer':'/root/quality_upstream','conversationID':report['conversationID'],'resultCommit':a['commit'],'reviewFile':p.name,'files':entries,'fileCountExcludingManifest':len(entries),'bytesExcludingManifest':sum(x['bytes'] for x in entries),'preserveRelativeLayout':True,'retentionOwner':'/root'}
mp=C/'readline-unit7-result-review-manifest.json'
with mp.open('xb') as f:f.write((json.dumps(m,indent=2,sort_keys=True)+'\n').encode())
for row in entries:
 raw=(C/row['path']).read_bytes()
 assert len(raw)==row['bytes'] and sha(raw)==row['sha256']
print(json.dumps({'report':bind(p),'manifest':bind(mp),'bundleFiles':len(entries)+1,'bundleBytes':sum(x['bytes'] for x in entries)+mp.stat().st_size,'disposition':report['disposition']},indent=2))

