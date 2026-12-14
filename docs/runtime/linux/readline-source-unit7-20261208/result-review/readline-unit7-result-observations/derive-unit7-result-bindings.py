from pathlib import Path
import json,hashlib,datetime
B=Path('/workspace/scratch/0eb5500e7ead/review-compatibility-0804')
O=B/'readline-unit7-result-observations'
def saved(name):return json.loads(json.loads((O/name).read_text())['toolResult']['output'])
def digest(b):return hashlib.sha256(b).hexdigest()
def dt(s):return datetime.datetime.fromisoformat(s)
a=saved('frozen-primary-records.json');b=saved('frozen-dispatch-attribution-and-manifest-parity.json');c=saved('frozen-custody-member-and-notice-records.json')
prefix='docs/runtime/linux/readline-source-unit7-20261208/execution/'
primary={r['path'].removeprefix(prefix):r for r in a['files']}
texts={r['path']:r for r in b['selectedText']}
j=lambda p:json.loads((primary if p in primary else texts)[p]['text'])
manifest=j('manifest.json');closure=j('closure.json');receipt=j('capture/receipt.json');ledger=j('ledger-delta.json')
plan=j('capture/frozen-plan.json');refs=j('capture/reference-bindings.json');mark=j('capture/one-request-marker.json')
start=j('dispatch/dispatch-start.json');end=j('dispatch/dispatch-result.json');sent=j('dispatch/sentinel-job.json')['job'];clean=j('dispatch/cleanup-observation.json');auth=j('root-review/authorization.json');review=b['rootReviewAttribution'];cust=json.loads(c['custody']['text'])
table={r['path']:r for r in manifest['files']}
assert a['commit']==b['commit']==c['commit']=='2e8158935368738ae91c80e6e504ed0c61aa917c'
assert manifest['fileCount']==len(table)==b['manifestCount']==24
assert manifest['totalBytes']==sum(r['bytes'] for r in table.values())==b['totalPayloadBytes']==195983
assert b['fullFrozenBytes']==200134 and b['fullFrozenFileCount']==25
assert {r['path']:(r['bytes'],r['sha256']) for r in b['manifestFiles']}=={n:(r['bytes'],r['sha256']) for n,r in table.items()}
assert all(r['matchesFrozenGitBlob'] and r['matchesWorkingText'] for r in b['manifestFiles'])
for name,rec in primary.items():
 assert len(rec['text'].encode())==rec['bytes'] and digest(rec['text'].encode())==rec['sha256']
 if name!='manifest.json':assert (rec['bytes'],rec['sha256'])==(table[name]['bytes'],table[name]['sha256'])
source='579a452ef1b8d75661f8226527f3373d410ff212'
collector='b7a4fcc314dcccd6f15a73fbb82a9fd874bc796cdbf5c2bcbde8823bc8517a70'
plansha='82ebb7eae4d9bbaab78eea6d8097371c630bce5a2be4d5fdf7e046b8f2077236'
rootsource='59229d7bcf63f7c2d19420e5ae3a524e3868d19081947355ae5361179598672a'
assert receipt['controllerCommit']==closure['reviewedAndExecutedControllerCommit']==start['expectedCommit']==end['expectedCommit']==auth['sourceCommit']==review['sourceCommit']==mark['controllerCommit']==cust['executedControllerCommit']==source
assert receipt['controllerSHA256']==closure['collectorSHA256']==start['collectorSHA256']==end['collectorSHA256']==auth['collectorSHA256']==review['collector']['sha256']==plan['collectorSHA256']==collector
assert receipt['planSHA256']==closure['planSHA256']==start['planSHA256']==end['planSHA256']==auth['planSHA256']==review['plan']['sha256']==table['capture/frozen-plan.json']['sha256']==plansha
assert start['rootReviewSHA256']==end['rootReviewSHA256']==auth['independentReviewSHA256']==table['root-review/source-review.json']['sha256']==rootsource
assert table['dispatch/dispatch.py']['sha256']==table['root-review/approved-dispatch.py']['sha256']==auth['approvedOuterSHA256']
assert table['root-review/source-delta.patch']['sha256']=='3f1ac338da4090b2a9501768ede4adacfec3b8c2b914a61a977552f26e550634'
assert refs['documents']==review['referenceDocumentsVerified'] and len(refs['documents'])==7
assert plan['referenceBindingsSHA256']==table['capture/reference-bindings.json']['sha256']
assert receipt['referenceAuthentication']['exactRecipeSHA256']==plan['aportsRecipeSHA256']==ledger['recipeSHA256']==refs['documents'][0]['sha256']
assert receipt['referenceAuthentication']['aportsRevision']==plan['aportsRevision']==ledger['aportsCommit']
assert receipt['referenceAuthentication']['officialRecipeResponseSHA256']==refs['documents'][1]['sha256']
assert plan['bounds']==review['bounds']
assert receipt['qualifiedArchive']==closure['archive']==ledger['archive']
body=receipt['receivedBodyIdentity'];arc=receipt['qualifiedArchive']
assert all(arc[k]==body[k] for k in ['bytes','sha256','sha512'])
assert arc['bytes']==3419642 and arc['sha256']=='fe5383204467828cd495ee8d1d3c037a7eba1389c22bc6a041f627976f9061cc'
assert arc['sha512']==plan['expectedSHA512']==ledger['declaredSHA512']
assert receipt['recipeArchiveSHA512Verified'] is True
assert receipt['signatureVerified'] is False and receipt['sourceGitRevision'] is None
assert receipt['sourceVersion']==plan['originalSourceVersion']==ledger['sourceVersion']=='8.3'
assert closure['installedPackageVersion']==ledger['installedPackageVersion']=='8.3.3-r1'
url='https://ftp.gnu.org/gnu/readline/readline-8.3.tar.gz'
assert receipt['url']==plan['url']==mark['url']==plan['literalVersionExpansion']['resultURL']==url
assert receipt['http']['status']==closure['HTTPStatus']==200
assert receipt['requestCount']==closure['requestCount']==mark['maximumRequests']==1
assert receipt['retries']==closure['retries']==start['retryCount']==end['retryCount']==0
assert receipt['http']['redirectsFollowed']==closure['redirects']==closure['alternateURLs']==0
headers=dict(receipt['http']['safeHeaders']);assert int(headers['Content-Length'])==arc['bytes']
assert receipt['responseBodyComplete'] is True and receipt['gzipStreamCRCAndLengthChecked'] is True
assert sent['status']=='succeeded' and sent['exit_code']==end['exitCode']==0
assert json.loads(sent['output'])==end and sent['output_truncated'] is False
assert sent['id']==closure['jobID']=='job_67ef132f6b60'
assert start['argv']==end['argv']
assert end['sourceUnchangedAfter'] and end['planUnchangedAfter'] and end['ownedLeaderExited']
assert end['actions']==start['actions']==[]
assert b['stdoutComparison']['parsedReceiptEqualsExactRetainedReceiptAfterRemovingOnlyReceiptIdentity']
for name in ['collector.stdout','collector.stderr']:
 assert end[name]['bytes']==table['dispatch/'+name]['bytes'] and end[name]['sha256']==table['dispatch/'+name]['sha256']
assert end['collector.stderr']['bytes']==0
assert b['stdoutComparison']['receiptIdentity']=={'bytes':primary['capture/receipt.json']['bytes'],'sha256':primary['capture/receipt.json']['sha256']}
timeline=[auth['authorizedUTC'],sent['started_at'],start['startedUTC'],receipt['startedUTC'],receipt['requestStartedUTC'],receipt['requestFinishedUTC'],receipt['finishedUTC'],end['finishedUTC'],sent['finished_at'],clean['capturedUTC'],cust['closedUTC']]
assert all(dt(x)<=dt(y) for x,y in zip(timeline,timeline[1:]))
request_seconds=(dt(receipt['requestFinishedUTC'])-dt(receipt['requestStartedUTC'])).total_seconds()
assert request_seconds<plan['bounds']['requestDeadlineSeconds']
assert receipt['workElapsedSeconds']<570 and receipt['elapsedSeconds']<600 and end['elapsedSeconds']<600 and sent['duration_s']<640
limits=plan['bounds']
measurements={'compressedBytes':(arc['bytes'],limits['maximumCompressedBytes']),'expandedBytesIncludingHeadersAndPadding':(receipt['expandedBytesIncludingHeadersAndPadding'],limits['maximumExpandedBytesIncludingAllHeadersAndPadding']),'inventoryBytes':(receipt['inventoryBytes'],limits['maximumInventoryBytes']),'noticeBytes':(receipt['noticeBytes'],limits['maximumNoticeBytes']),'noticeFiles':(len(receipt['noticeFiles']),limits['maximumNoticeFiles']),'logicalMembers':(receipt['logicalMemberCount'],limits['maximumPhysicalHeadersAndLogicalMembersEach']),'physicalHeaders':(receipt['physicalTar']['physicalHeaderCountIncludingExtensions'],limits['maximumPhysicalHeadersAndLogicalMembersEach']),'peakOwnedAllocatedBytes':(receipt['peakStageStorageObservation']['allocatedBytes'],limits['maximumOwnedStorageBytes'])}
assert all(type(v) is int and 0<=v<=cap for v,cap in measurements.values())
mem=c['memberRecordSummary']
assert mem['recordCount']==receipt['logicalMemberCount']==closure['logicalMembers']==173
assert mem['types']==closure['memberTypes']=={'0':165,'5':8}
assert mem['duplicateSavedNames']==0
assert receipt['physicalTar']['physicalHeaderCountIncludingExtensions']==closure['physicalHeaders']==173
assert receipt['physicalTar']['extensionHeaderCount']==closure['extensionHeaders']==0
assert receipt['linksRecordedWithoutFollowing']==closure['links']==0
assert receipt['archiveMembersExtracted']==closure['archiveMembersExtracted']==0
assert receipt['expandedBytesIncludingHeadersAndPadding']==closure['expandedBytesIncludingHeaders']==8308224
assert receipt['noticeFiles']==closure['noticeCandidates']
assert sum(n['bytes'] for n in receipt['noticeFiles'])==receipt['noticeBytes']==closure['noticeBytes']==43293
for row in c['notices']:
 assert len(row['matchingSavedMemberRecords'])==1
 r=row['matchingSavedMemberRecords'][0];n=row['receipt']
 assert r['type']=='0' and r['path']==n['archivePath'] and r['bytes']==n['bytes'] and r['sha256']==n['sha256']
 assert table[row['retainedText']['path']]['bytes']==n['bytes'] and table[row['retainedText']['path']]['sha256']==n['sha256']
 assert n['bytes']<=limits['maximumNoticeFileBytes']
assert clean['pid']==end['pid']==end['pgid']==closure['cleanup']['ownedPID']==35094
assert clean['psExit']==1 and clean['psOutput']==clean['psStderr']==''
assert clean['signalsByObserver']==0 and clean['tmpEntries']==[]
assert cust['fileCount']==len(cust['files'])==20
assert sum(r['bytes'] for r in cust['files'])==cust['logicalBytes']==3574012
assert sum(r['allocatedBytes'] for r in cust['files'])==cust['allocatedBytes']==3616768
assert cust['archiveUnchangedDuringCustodyRead'] is True
mapped=[];private=[]
mapping={'dispatch/root-review.json':'root-review/source-review.json','dispatch/source-delta.patch':'root-review/source-delta.patch'}
for row in cust['files']:
 path=mapping.get(row['path'],row['path'])
 if path in table:
  assert row['bytes']==table[path]['bytes'] and row['sha256']==table[path]['sha256']
  mapped.append({'privatePath':row['path'],'publicPath':path,'bytes':row['bytes'],'sha256':row['sha256']})
 else:private.append(row)
assert len(mapped)==17 and len(private)==3
archive_rows=[r for r in private if r['rawArchive']]
assert len(archive_rows)==1 and archive_rows[0]['bytes']==arc['bytes'] and archive_rows[0]['sha256']==arc['sha256']
assert sorted(r['path'] for r in private if not r['rawArchive'])==['capture/.storage-pin','dispatch/.storage-pin']
for row in cust['rootOwnedReviewReferencesReadOnly']:
 q=table['root-review/'+row['path']];assert row['bytes']==q['bytes'] and row['sha256']==q['sha256']
assert len(cust['rootOwnedReviewReferencesReadOnly'])==5
for row in closure['copiedTextEvidence']:
 q=table[row['path']];assert (row['bytes'],row['sha256'])==(q['bytes'],q['sha256'])
prior_path=B/'closed/musl-unit6-result-review.json';prior_bytes=prior_path.read_bytes()
assert digest(prior_bytes)=='4be2cfa82863ad22c0ad39274c153a9d7785dc46a25eb2822fe701ecf14689dd'
prior=json.loads(prior_bytes)
assert ledger['precedingAdditiveDelta']['sha256']==prior['additiveLedger']['identity']['sha256']=='90f7434b7e15b75411fda39577e8b12ed4e91223957966c605cd67ccc6ec647b'
assert ledger['precedingAdditiveDelta']['bytes']==prior['additiveLedger']['identity']['bytes']==9468
assert ledger['precedingAdditiveDelta']['gitCommit']==prior['frozenIdentity']['resultCommit']
cnt=ledger['literalChecksumRowAccountingOnly'];prev=prior['additiveLedger']['checksumRowAccounting']
assert cnt['withReferencedCustodyBefore']==prev['withReferencedCustodyAfter']==92
assert cnt['withoutReferencedCustodyBefore']==prev['withoutReferencedCustodyAfter']==174
assert cnt['withReferencedCustodyAfter']==93 and cnt['withoutReferencedCustodyAfter']==173
assert cnt['withReferencedCustodyAfter']+cnt['withoutReferencedCustodyAfter']==cnt['total']==prev['total']==266
assert cnt['originalFrozenWithReferencedCustody']==prev['originalFrozenWithReferencedCustody']==76
assert cnt['archiveFilenameHintsWithoutCustodyBefore']==prev['archiveFilenameHintsWithoutCustodyAfter']==37
assert cnt['archiveFilenameHintsWithoutCustodyAfter']==36
assert ledger['remainingReadlineRecipeInputs']==receipt['referenceAuthentication']['otherDeclaredInputsNotCollected']
assert len(ledger['remainingReadlineRecipeInputs'])==5 and ledger['staticLocalInputsUncollected']==2 and ledger['appendedUpstreamPatchRowsUncollected']==3
for obj in [receipt,closure,ledger]:
 assert obj['distributionAllowed'] is False and obj['productAcceptance'] is False
assert closure['completeCorrespondingSource'] is False and closure['noticeInventoryComplete'] is False and closure['securityClearance'] is False and closure['G0Approved'] is False
out={
 'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'RETAINED_UNIT7_ONE_REQUEST_SOURCE_CUSTODY_BINDINGS_CONSISTENT','resultCommit':a['commit'],'reviewedExecutedSource':source,'sourceReviewReusedWithoutReanalysis':rootsource,
 'fullFrozenFileCount':25,'fullFrozenBytes':200134,'publicManifestPayloads':24,'publicManifestPayloadBytes':195983,
 'allFrozenTextAndGitBlobParity':True,'sourcePlanApprovalAndActualDispatchIdentitiesMatch':True,'allSevenReferencesBoundToRootReviewWithoutRereadingOriginalSource':True,
 'actualJob':sent['id'],'allRecordedExitCodesZero':True,'recordedRequestCount':1,'HTTPStatus':200,'retriesRedirectsAlternates':0,
 'archiveIdentityInheritedFromExecutedReceiptAndCustodyOnly':arc,'archiveReopenedByReviewer':False,'signatureRepeatedByReviewer':False,
 'requestSecondsDerivedFromSavedTimestamps':request_seconds,'collectorSeconds':receipt['elapsedSeconds'],'outerSeconds':end['elapsedSeconds'],'sentinelSeconds':sent['duration_s'],
 'timeline':timeline,'withinRecordedBounds':{k:{'observed':v,'cap':cap} for k,(v,cap) in measurements.items()},
 'stdoutParsedReceiptAndSeparateIdentityMatch':True,'memberRecordCount':173,'memberTypes':mem['types'],'physicalHeaders':173,'extensionHeaders':0,'notices':receipt['noticeFiles'],'noticeBytes':43293,
 'optionalDisplayAggregateNotUsed':{'field':'savedDeclaredSizeTotal','returned':mem['savedDeclaredSizeTotal'],'reason':'The optional display aggregation used absent size instead of actual bytes. It is not a payload-size or expanded-size measurement and is excluded. The authoritative expansion value is the unchanged executed receipt; no archive or member parser is replayed.'},
 'cleanup':{'pid':35094,'normallyReaped':True,'savedTargetedObservationAbsent':True,'observationUTC':clean['capturedUTC'],'signals':0,'temporaryDirectoryEmptyRecorded':True,'scope':'Owned leader only; no new process observation or all-host claim.'},
 'privateCustody':{'filesExcludingManifest':20,'logicalBytes':3574012,'allocatedBytes':3616768,'publicMappedTextCount':17,'publicMappings':mapped,'privateOnlyCount':3,'privateOnlyClassification':['one original archive','two owned storage markers'],'rootReviewReferences':5,'archiveOriginalCustodyStat':cust['archiveStat'],'privateCustodyReadOrTransferRepeatedByReviewer':False},
 'precedingUNIT6ReviewSHA256':digest(prior_bytes),'precedingDeltaBound':ledger['precedingAdditiveDelta'],'additiveLedger':cnt,'remainingReadlineInputs':ledger['remainingReadlineRecipeInputs'],
 'acceptance':{'correspondingSourceComplete':False,'noticesComplete':False,'sourceBinaryEquivalence':False,'security':False,'legal':False,'G0':False,'product':False,'distribution':False},
 'reviewerOperations':{'request':0,'archiveReadOrHash':0,'gzipTarParse':0,'collectorImportOrExecution':0,'sourceStaticReanalysis':0,'test':0,'native':0,'processProbe':0,'jobQuery':0,'signature':0}
}
p=O/'derived-unit7-result-bindings.json'
data=(json.dumps(out,indent=2,sort_keys=True)+'\n').encode()
with p.open('xb') as f:f.write(data)
print(json.dumps({'path':str(p),'bytes':len(data),'sha256':digest(data),'status':out['status']},indent=2))

