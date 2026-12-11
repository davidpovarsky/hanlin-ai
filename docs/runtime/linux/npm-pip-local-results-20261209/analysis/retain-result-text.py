"""Close two already completed original npm/pip local-input custody results; saved text only."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import subprocess

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='a69f2a2c34c51d64daaf2e19266d7e105434c39c'
SOURCE_PREFIX='docs/runtime/linux/npm-pip-local-source-20261209'
PREFIX='docs/runtime/linux/npm-pip-local-results-20261209'
DEST=WORK/PREFIX
PRIVATE=Path('/Users/m1/builds/hanlin-linux-npm-pip-local-results-ff770f81')
CANONICAL='2805c5277d8e67909792d12e0dda357e745e6e9f'
PEER_SHA='616b9402d8d5cdccd2c12d7a09cfb6f27de256092e5ef10f59b343042dbd87da'
AUTH_SHA='18354a9aa4bd9502006acbe16aee55084418213f5374945d581c69c0f27397bb'
PRIOR='964d79ac701676fb11605236c7fb8b24806e3b09'
PRIOR_PATH='docs/runtime/linux/libffi-python-brotli-results-20261209/ledger-delta.json'
PRIOR_SHA='fc738e1bc54a16c51f1e5ca199e21c80a6e93b0346793e822120978beaf1137b'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
CONFIG=json.loads('[{"captureFiles": 14, "captureManifestSHA": "8f202b7c2db42b622cb5aaa3bfc3b6a5f0d626b862aede7b1067554ecf9cccfa", "closeoutSHA": "910ed67c609a41b76dc6196a224b24f0bd7daffc0287e6bd7003dbc957f5c7be", "count": 2, "dispatchSHA": "17f78189a8aeae9a7e2e684e0469f511e8fdedcf354c00e1aa031efb25d269f4", "job": "job_55e209c59a23", "outerSHA": "b77c68a97b044bbe6ff7d47b088ac553b7b3197aa03fa68ff083451e391f1f5a", "profile": "npm", "summarySHA": "1b8378f4c96a9539ba2731dd100c43f5eb2b6db627255f6da4025946783a2e18", "terminalSHA": "ed9b1f756711b6eb504b52d7b22a8c204bf34508d4bc0d9266f6241ac67fe4ac"}, {"captureFiles": 9, "captureManifestSHA": "307238021ae6c0653793c70ec15546e4a45e95cd4e421128e3a68204e70f6ec0", "closeoutSHA": "5a4b109d7584ecda638c4ffee03b2aae1ce797877f735bab3fef9d09d2a2cdbb", "count": 1, "dispatchSHA": "d09307f3fc3d9f35d2686854ad433896c4878d61ed9d87438c65cbac14fb0d51", "job": "job_1b3b7d99797f", "outerSHA": "f16d215816cc36a2c467249d5e7a3319c83a0242642698d3c83b097ed14fabfa", "profile": "py3-pip", "summarySHA": "a70eb5767c25c929377d6f5ad2dfde84b237481e6c01b94644477a0cb864633c", "terminalSHA": "c86388b71125826f38cf0fd7ac1720537cc6a8cc4e338527684e522d4983c7d2"}]')

def sha(data):
    return hashlib.sha256(data).hexdigest()


def git(*args, data=None):
    return subprocess.run(['git', '--no-optional-locks', '-C', str(WORK), *args],
                          input=data, check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, timeout=15).stdout


def text_bytes(path):
    path = Path(path)
    assert not path.name.endswith(('.tar.gz', '.tgz', '.gz', '.zip', '.bin')), str(path)
    assert path.is_file() and not path.is_symlink()
    before = path.stat()
    assert before.st_size <= 8 * 1024 * 1024
    data = path.read_bytes()
    after = path.stat()
    assert (before.st_ino, before.st_size, before.st_mtime_ns) == (after.st_ino, after.st_size, after.st_mtime_ns)
    assert len(data) == before.st_size and b'\0' not in data
    data.decode('utf-8')
    return data


def identity(path):
    data = text_bytes(path)
    return {'bytes': len(data), 'sha256': sha(data)}


def write_json(path, value):
    with path.open('x') as stream:
        json.dump(value, stream, indent=2, sort_keys=True, allow_nan=False)
        stream.write('\n')


copied=[]
def copy_text(source, target, expected=None):
    data = text_bytes(source)
    ident = {'bytes': len(data), 'sha256': sha(data)}
    if expected is not None:
        assert ident == expected
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open('xb') as stream:
        stream.write(data)
    assert identity(target) == ident
    row = {'origin': str(source), 'path': str(target.relative_to(DEST)), **ident}
    copied.append(row)
    return row


def immutable(commit,path,expected=None,maximum=2*1024*1024):
    size=int(git('cat-file','-s',commit+':'+path))
    assert 0<=size<=maximum
    data=git('show',commit+':'+path)
    assert len(data)==size
    if expected is not None:assert sha(data)==expected
    oid=git('rev-parse',commit+':'+path).decode().strip()
    assert hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()==oid
    return data,{'gitCommit':commit,'path':path,'bytes':len(data),'sha256':sha(data),'gitBlobID':oid}

def inspect_text(path,expected=None):
    path=Path(path);data=text_bytes(path)
    ident={'bytes':len(data),'sha256':sha(data)}
    if expected is not None:
        assert (ident==expected if isinstance(expected,dict) else ident['sha256']==expected),str(path)
    stat=path.stat()
    private_files[str(path)]={'path':str(path),**ident,'inode':str(stat.st_ino),'mtime_ns':str(stat.st_mtime_ns)}
    return data,ident

def saved_json(path,expected=None):
    raw,ident=inspect_text(path,expected)
    value=json.loads(raw)
    assert isinstance(value,dict)
    return value,ident

def reference_payload(private_path,actual_identity,commit,path,expected_sha,kind):
    raw,canonical=immutable(commit,path,expected_sha)
    assert actual_identity=={'bytes':len(raw),'sha256':sha(raw)}
    row={'privateOriginalPath':str(private_path),'canonical':canonical,'kind':kind,
         'byteIdentityVerifiedAtClosure':True,'payloadRecopiedToPublicResult':False}
    references.append(row)
    return row

os.umask(0o077)
assert git('rev-parse','HEAD').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
assert not DEST.exists() and not PRIVATE.exists()
batch_raw,batch_ref=immutable(HEAD,SOURCE_PREFIX+'/batch-plan.json','20045109fca21f5f5f15c6a7afc10307e0d4d697c5cb6abe48538e00cb9035a4')
batch=json.loads(batch_raw)
assert [p['profile'] for p in batch['profilesInRootDecisionOrder']]==['npm','py3-pip']
profiles={p['profile']:p for p in batch['profilesInRootDecisionOrder']}
prior_raw,prior_ref=immutable(PRIOR,PRIOR_PATH,PRIOR_SHA)
prior=json.loads(prior_raw);account=prior['literalChecksumRowAccountingOnly']
assert (account['total'],account['withReferencedCustodyAfter'],account['withoutReferencedCustodyAfter'],account['archiveFilenameHintsWithoutCustodyAfter'])==(266,114,152,32)
original_raw,original_ref=immutable(ORIGINAL,ORIGINAL_PATH,ORIGINAL_SHA)
original=json.loads(original_raw)
assert original['counts']['literalChecksumRows']==266 and original['counts']['literalChecksumRowsWithReferencedCustody']==76
groups={p['originPackage']:p for p in original['originGroups']}
assert len(groups)==40
cumulative_raw,cumulative_ref=immutable(HEAD,SOURCE_PREFIX+'/cumulative-custody-binding.json','7cb3f76b320be72ccfa10f5f50149216215e1af99006d5796117f976f4290e1c')
cumulative=json.loads(cumulative_raw)
assert cumulative['originalLedger']['sha256']==ORIGINAL_SHA
assert cumulative['custodiedRowsBefore']==114 and cumulative['missingRowsBefore']==152 and cumulative['total']==266
assert len(cumulative['savedAdditiveChainNewestFirst'])==7
newest=cumulative['savedAdditiveChainNewestFirst'][0]['reference']
assert (newest['gitCommit'],newest['path'],newest['sha256'])==(PRIOR,PRIOR_PATH,PRIOR_SHA)
original_ids={(g['originPackage'],r['filename'],r['declaredSHA512']):r for g in original['originGroups'] for r in g['literalChecksumRows']}
assert len(original_ids)==266
prior_ids={key for key,row in original_ids.items() if row['custody']!='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'}
assert len(prior_ids)==76
for entry in reversed(cumulative['savedAdditiveChainNewestFirst']):
    accounting=entry['accounting'];assert accounting['withReferencedCustodyBefore']==len(prior_ids)
    for row in entry['rows']:
        key=(row['origin'],row['filename'],row['declaredSHA512'])
        assert key in original_ids and key not in prior_ids
        assert original_ids[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        prior_ids.add(key)
    assert accounting['withReferencedCustodyAfter']==len(prior_ids)
assert len(prior_ids)==114
selected_prior={(r['origin'],r['filename'],r['declaredSHA512']) for r in cumulative['selectedRows']}
assert len(selected_prior)==3 and selected_prior.isdisjoint(prior_ids)
# These are existing canonical text bindings, not a repeated source audit.
auth_raw,auth_ref=immutable(CANONICAL,SOURCE_PREFIX+'/outer-preparation/root-authorization.json',AUTH_SHA)
peer_raw,peer_ref=immutable(CANONICAL,SOURCE_PREFIX+'/source-review/closed/npm-pip-local-source-review.json',PEER_SHA)
assert len(peer_raw)==17015
peer_ref['canonicalRootIdentityReusedWithoutBundleRecopy']=True
pending=[];private_files={};references=[];attempts=[];ledger_rows=[];all_ids=set();excluded=[]
capture_payload_count=0

for c in CONFIG:
    name=c['profile'];count=c['count'];profile=profiles[name]
    capture=Path(profile['outputRoot']);outer=Path(profile['outerRoot'])
    source_path=SOURCE_PREFIX+'/'+name
    spec_raw,spec_ref=immutable(HEAD,source_path+'/specification.json',profile['specificationSHA256'])
    spec=json.loads(spec_raw)
    scope_raw,scope_ref=immutable(HEAD,source_path+'/source-scope.json')
    scope=json.loads(scope_raw)
    expected_inputs=spec['inputs']
    assert len(expected_inputs)==count and scope['selectedLiteralLocalInputs']==expected_inputs
    assert groups[name]['aportsCommitDeclared']==profile['aportsRevision']
    assert groups[name]['exactRecipe']['sha256']==profile['recipeSHA256']
    original_rows={r['filename']:r for r in groups[name]['literalChecksumRows']}
    manifest,manifest_id=saved_json(capture/'manifest.json',c['captureManifestSHA'])
    assert len(manifest['files'])==c['captureFiles']
    capture_payload_count+=len(manifest['files'])
    cache={}
    seen=set()
    for row in manifest['files']:
        relative=Path(row['path'])
        assert not relative.is_absolute() and '..' not in relative.parts
        assert row['path'] not in seen;seen.add(row['path'])
        raw,ident=inspect_text(capture/relative,{k:row[k] for k in ('bytes','sha256')})
        cache[row['path']]=raw
        if row['path']=='collector.py':
            reference_payload(capture/relative,ident,HEAD,source_path+'/collect_support.py',profile['collectorSHA256'],'actual captured collector equals reviewed source')
        elif row['path']=='specification.json':
            reference_payload(capture/relative,ident,HEAD,source_path+'/specification.json',profile['specificationSHA256'],'actual captured specification equals reviewed source')
        else:
            pending.append((capture/relative,DEST/name/'capture'/relative,ident))
    assert seen==({'collector.py','specification.json','summary.json','one-campaign-marker.json'}|
      {r['requestDirectory']+'/'+n for r in json.loads(cache['summary.json'])['inputs']
       for n in ('request.json','response-receipt.json','response.body','authenticated-source.json','decoded-source.txt')})
    pending.append((capture/'manifest.json',DEST/name/'capture'/'manifest.json',manifest_id))
    summary=json.loads(cache['summary.json'])
    assert sha(cache['summary.json'])==c['summarySHA']
    summary_id={'bytes':len(cache['summary.json']),'sha256':c['summarySHA']}
    header=json.loads(cache['one-campaign-marker.json'])
    assert header['controllerCommit']==HEAD and header['collectorSHA256']==profile['collectorSHA256']
    assert header['specSHA256']==profile['specificationSHA256'] and header['limits']==spec['limits']
    assert header['recipeSHA256']==profile['recipeSHA256'] and header['aportsCommit']==profile['aportsRevision']
    assert cache['specification.json']==spec_raw
    dispatch,dispatch_id=saved_json(outer/'dispatch-result.json',c['dispatchSHA'])
    terminal,terminal_id=saved_json(outer/'sentinel-job.json',c['terminalSHA'])
    cleanup,cleanup_id=saved_json(outer/'root-closeout.json',c['closeoutSHA'])
    start,start_id=saved_json(outer/'dispatch-start.json')
    stdout_raw,stdout_id=inspect_text(outer/'collector.stdout',dispatch['collector.stdout'])
    stderr_raw,stderr_id=inspect_text(outer/'collector.stderr',dispatch['collector.stderr'])
    assert not stderr_raw
    outer_raw,outer_id=inspect_text(outer/'dispatch.py',c['outerSHA'])
    reference_payload(outer/'dispatch.py',outer_id,CANONICAL,SOURCE_PREFIX+'/outer-preparation/'+name+'-dispatch.py',c['outerSHA'],'actual dispatcher equals canonical original outer identity adaptation')
    review_raw,review_id=inspect_text(outer/'independent-source-review.json',{'bytes':17015,'sha256':PEER_SHA})
    references.append({'privateOriginalPath':str(outer/'independent-source-review.json'),'canonical':peer_ref,
      'kind':'actual copied attributed source review','byteIdentityVerifiedAtClosure':True,'payloadRecopiedToPublicResult':False})
    for fn,ident in [('dispatch-result.json',dispatch_id),('sentinel-job.json',terminal_id),
        ('root-closeout.json',cleanup_id),('dispatch-start.json',start_id),
        ('collector.stdout',stdout_id),('collector.stderr',stderr_id)]:
        pending.append((outer/fn,DEST/name/'dispatch'/fn,ident))
    assert terminal['ok'] is True
    job=terminal['job']
    assert job['id']==c['job'] and job['status']=='succeeded' and job['exit_code']==0
    assert job['output_truncated'] is False and job['timeout_s']==660
    assert json.loads(job['output'])==dispatch
    assert dispatch['unit']=='ORIGINAL_'+name.upper()+'_LOCAL_INPUTS_PROFILE'
    assert dispatch['expectedCommit']==summary['controllerCommit']==HEAD
    assert dispatch['collectorSHA256']==summary['collectorSHA256']==profile['collectorSHA256']
    assert dispatch['specSHA256']==summary['specSHA256']==profile['specificationSHA256']
    assert dispatch['independentSourceReviewSHA256']==PEER_SHA
    assert dispatch['sourceUnchangedAfter'] and dispatch['specUnchangedAfter']
    assert dispatch['exitCode']==0 and dispatch['ownedLeaderExited'] and not dispatch.get('outerTimedOut')
    assert dispatch['actions']==[] and dispatch['retryCount']==0 and dispatch['pid']==dispatch['pgid']
    assert dispatch['outerProcessDeadlineSeconds']==600
    assert dispatch['terminationGraceSeconds']==10 and dispatch['killGraceSeconds']==5
    assert dispatch['elapsedSeconds']<600 and 0<=summary['durationSeconds']<570
    assert start['expectedCommit']==HEAD and start['argv']==dispatch['argv']
    assert start['collectorSHA256']==profile['collectorSHA256'] and start['specSHA256']==profile['specificationSHA256']
    assert start['independentSourceReviewSHA256']==PEER_SHA
    expected_status='ALL_'+str(count)+'_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED'
    assert summary['status']==expected_status and summary['requestsStarted']==summary['authenticatedInputs']==len(summary['inputs'])==count
    assert summary['failure'] is None and summary['inputsNotStarted']==[]
    assert summary['automaticRetries']==summary['alternateRequests']==summary['sourceArchivesFetched']==0
    for flag in ('redirectsAllowed','sourcePatchesApplied','sourceShellEvaluated','securityBehaviorOrReproducerExecuted',
                 'G0Approved','productAcceptance','distributionAllowed','legalClearance','securityClearance'):
        assert summary[flag] is False
    events=[json.loads(line) for line in stdout_raw.decode().splitlines()]
    assert len(events)==count+1 and events[-1]['event']=='campaign_closed'
    assert events[-1]['summarySHA256']==c['summarySHA']
    for field in ('status','failure','authenticatedInputs','requestsStarted','aggregateResponseBytes','aggregateDecodedBytes'):
        assert events[-1][field]==summary[field]
    assert cleanup['summarySHA256']==c['summarySHA'] and cleanup['terminalSHA256']==c['terminalSHA']
    assert cleanup['dispatchSHA256']==c['dispatchSHA'] and cleanup['captureManifestSHA256']==c['captureManifestSHA']
    assert cleanup['capturePayloadsVerified']==len(manifest['files'])
    assert cleanup['profile']==name and cleanup['jobID']==c['job']
    assert cleanup['sourceAndSpecUnchanged'] is True and cleanup['authenticatedInputs']==count
    assert cleanup['acceptedForSerialNextDecision'] is True
    assert cleanup['normalLeaderReaped'] is True and cleanup['tmpEmpty'] is True
    assert cleanup['savedPID']==dispatch['pid']
    assert cleanup['laterNumericPIDProbe']=={'exit':1,'stdout':'','stderr':''}
    assert cleanup['arbitraryDescendantClearanceClaimed'] is False
    assert cleanup['decodedBytes']==summary['aggregateDecodedBytes'] and cleanup['responseBytes']==summary['aggregateResponseBytes']
    assert abs(cleanup['collectorSeconds']-summary['durationSeconds'])<1e-6
    assert datetime.datetime.fromisoformat(dispatch['finishedUTC'])<=datetime.datetime.fromisoformat(cleanup['closedUTC'])
    decoded_total=0;response_total=0
    for number,(expected,actual,event) in enumerate(zip(expected_inputs,summary['inputs'],events),1):
        filename=expected['filename'];directory=actual['requestDirectory']
        assert actual['origin']==name and actual['filename']==event['filename']==filename
        assert actual['requestNumber']==event['requestsCompleted']==number
        assert actual['expectedPath']==expected['path'] and actual['expectedAportsCommit']==profile['aportsRevision']
        assert actual['expectedRecipeSHA512']==actual['decodedSHA512']==expected['expectedSHA512FromExactRecipe']
        assert actual['httpStatus']==200 and actual['status']==event['status']=='AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT'
        assert event['event']=='support_file_closed'
        req=json.loads(cache[directory+'/request.json'])
        response=json.loads(cache[directory+'/response-receipt.json'])
        auth=json.loads(cache[directory+'/authenticated-source.json'])
        body=cache[directory+'/response.body'];decoded=cache[actual['decodedSourcePath']]
        assert actual['decodedSourcePath']==directory+'/decoded-source.txt'
        assert req['number']==number and req['origin']==name and req['method']=='GET'
        assert req['url']==expected['url']==response['responseURL']
        assert req['expectedPath']==expected['path'] and req['expectedAportsCommit']==profile['aportsRevision']
        assert req['expectedRecipeSHA512']==expected['expectedSHA512FromExactRecipe']
        assert req['requestDeadlineSeconds']==20 and req['retries']==0 and req['redirectsAllowed'] is False
        assert req['authorizationOrCookiesSent'] is False
        assert response['status']==actual['status'] and response['httpStatus']==200 and response['error'] is None
        assert response['responseBodyComplete'] is True and response['responseBodyPath']=='response.body'
        assert response['responseBodyBytes']==response['responseBytesObserved']==len(body)
        assert response['responseBodySHA256']==sha(body)
        assert response['decodedSourceBytes']==actual['decodedBytes']==len(decoded)
        assert response['decodedSourceSHA256']==auth['decodedSHA256']==actual['decodedSHA256']==sha(decoded)
        assert response['decodedSourceSHA512']==auth['decodedSHA512']==actual['decodedSHA512']==hashlib.sha512(decoded).hexdigest()
        oid=hashlib.sha1(b'blob '+str(len(decoded)).encode()+b'\0'+decoded).hexdigest()
        assert auth['computedGitBlob']==auth['blob_id']==response['gitBlob']==actual['gitBlob']==oid
        assert auth['ref']==auth['commit_id']==profile['aportsRevision']
        assert auth['file_path']==expected['path'] and auth['file_name']==filename and auth['encoding']=='base64'
        assert auth['content_sha256']==sha(decoded) and auth['size']==auth['decodedBytes']==len(decoded)
        assert auth['originalRecipeSHA512Verified'] is True
        assert response['aggregateResponseBytesBefore']==response_total
        response_total+=len(body);decoded_total+=len(decoded)
        assert response['aggregateResponseBytesAfter']==event['aggregateResponseBytes']==response_total
        assert event['aggregateDecodedBytes']==decoded_total
        assert len(body)<=spec['limits']['maximum_response_bytes'] and len(decoded)<=spec['limits']['maximum_decoded_bytes']
        old=original_rows[filename]
        assert old['declaredSHA512']==expected['expectedSHA512FromExactRecipe']
        assert old['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        row_id=(name,filename,old['declaredSHA512'])
        assert row_id in selected_prior and row_id not in all_ids and row_id not in prior_ids
        all_ids.add(row_id)
        ledger_rows.append({'originPackage':name,'aportsRevision':profile['aportsRevision'],
          'recipeSHA256':profile['recipeSHA256'],'declaredFilename':filename,
          'declaredSHA512':old['declaredSHA512'],'previousCustody':old['custody'],
          'currentCustody':'ORIGINAL_LOCAL_TEXT_API_AND_RECIPE_SHA512_VERIFIED',
          'actualHTTPStatus':200,'bytes':len(decoded),'sha256':sha(decoded),'gitBlob':oid,
          'retainedDecodedText':name+'/capture/'+actual['decodedSourcePath'],
          'retainedAuthentication':name+'/capture/'+directory+'/authenticated-source.json',
          'summary':{'path':name+'/capture/summary.json',**summary_id}})
    assert decoded_total==summary['aggregateDecodedBytes'] and response_total==summary['aggregateResponseBytes']
    assert decoded_total<=spec['limits']['maximum_aggregate_decoded_bytes']
    assert response_total<=spec['limits']['maximum_aggregate_response_bytes']
    assert sum(row['bytes'] for row in manifest['files'])<=spec['limits']['maximum_owned_bytes']
    assert scope['excludedAppendedUpstreamPatches']==[]
    row=scope['excludedUncollectedArchive']
    assert row['filename'] in original_rows and original_rows[row['filename']]['declaredSHA512']==row['declaredSHA512']
    assert original_rows[row['filename']]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
    assert (name,row['filename'],row['declaredSHA512']) not in prior_ids
    assert row['referencedCustodyEstablished'] is False and row['archivePayloadOpened'] is False and row['archiveRequestPrepared'] is False
    excluded.append({'originPackage':name,**row})
    attempts.append({'profile':name,'jobID':c['job'],'controllerCommit':HEAD,'summary':summary_id,
      'originalCaptureManifest':manifest_id,'originalCapturePayloadCount':len(manifest['files']),
      'terminal':terminal_id,'dispatch':dispatch_id,'savedRootCloseout':cleanup_id,
      'source':{'gitCommit':HEAD,'path':source_path+'/collect_support.py','sha256':profile['collectorSHA256']},
      'specification':spec_ref,'sourceScope':scope_ref,'collectorStatus':expected_status,
      'httpRequests':count,'authenticatedInputs':count,'decodedBytes':decoded_total,'rawResponseBytes':response_total,
      'collectorSeconds':summary['durationSeconds'],'outerSeconds':dispatch['elapsedSeconds'],
      'sentinelSeconds':job['duration_s'],'sentinelTimeoutSeconds':job['timeout_s'],
      'outerStartedUTC':dispatch['startedUTC'],'outerFinishedUTC':dispatch['finishedUTC'],
      'savedRootCloseoutUTC':cleanup['closedUTC'],'pid':dispatch['pid'],
      'normalLeaderReaped':True,'signalsSentByOriginalOuter':0,
      'savedLaterNumericPIDProbe':cleanup['laterNumericPIDProbe'],
      'rootAcceptedOnlyForSerialNextDecision':True,
      'oneSavedLaterNumericPIDProbeAbsent':True,'savedTmpEmpty':True,
      'arbitraryDescendantOrHostClearanceClaimed':False,
      'requestRetries':0,'alternateRequests':0,'profileQualified':True})
assert capture_payload_count==23 and len(ledger_rows)==len(all_ids)==3 and len(excluded)==2
assert all_ids==selected_prior
assert sum(a['decodedBytes'] for a in attempts)==15262
assert sum(a['rawResponseBytes'] for a in attempts)==21735
for previous,current in zip(attempts,attempts[1:]):
    assert datetime.datetime.fromisoformat(previous['outerFinishedUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
    assert datetime.datetime.fromisoformat(previous['savedRootCloseoutUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
assert len(pending)==33 and len(references)==8
assert len({str(dst.relative_to(DEST)) for _,dst,_ in pending})==33

# All saved-record bindings passed before the additive result paths are created.
PRIVATE.mkdir(mode=0o700,exist_ok=False)
DEST.mkdir(parents=True,exist_ok=False)
for src,dst,ident in pending:
    copy_text(src,dst,ident)
private_custody={'schema':1,'scope':'Only explicitly read original capture/outer text; no directory-wide, process or archive custody claim.',
 'files':sorted(private_files.values(),key=lambda r:r['path']),
 'manifestPayloadsVerified':23,'publicRawTextCopies':33,'canonicalPayloadReferences':8,
 'permissionsChanged':False,'originalSourceFilesChanged':False,'archivePayloadOperations':0,
 'liveProcessOrJobQueries':0,'requestOrCollectorReplays':0}
write_json(PRIVATE/'private-custody.json',private_custody)
custody_id=identity(PRIVATE/'private-custody.json')
ledger={'schema':1,'type':'three_additive_original_npm_pip_local_source_custody_rows',
 'originalSourceLedger':original_ref,'precedingAdditiveDelta':prior_ref,'priorSnapshotModified':False,
 'literalChecksumRowAccountingOnly':{'originalFrozenWithReferencedCustody':76,'withReferencedCustodyBefore':114,
  'withReferencedCustodyAfter':117,'withoutReferencedCustodyBefore':152,'withoutReferencedCustodyAfter':149,
  'total':266,'archiveFilenameHintsWithoutCustodyBefore':32,'archiveFilenameHintsWithoutCustodyAfter':32},
 'newDistinctRows':3,'originalUnresolvedRowsMatchedExactly':True,'rows':ledger_rows,
 'previousFullCustodyBinding':cumulative_ref,
 'excludedUncollectedArchives':excluded,'excludedUncollectedArchiveCount':2,
 'declaredRecipeRowCoverageAfterThisLocalInputCustody':{
  'npm':{'total':3,'withReferencedCustody':2,'missingArchiveRows':1},
  'py3-pip':{'total':2,'withReferencedCustody':1,'missingArchiveRows':1}},
 'sourceDeclarationsReparsedOrEvaluated':False,'sourceCodeBehaviorAnalyzed':False,
 'buildInputCompletenessEstablished':False,'noticeInventoryComplete':False,
 'completeCorrespondingSource':False,'productAcceptance':False,'distributionAllowed':False}
write_json(DEST/'ledger-delta.json',ledger)
write_json(DEST/'canonical-input-references.json',{'schema':1,'references':references,
 'sourceBatch':batch_ref,'sourceReview':peer_ref,'rootAuthorization':auth_ref,'previousFullCustodyBinding':cumulative_ref,
 'rootCanonicalSourcePeerOuterPayloadsRecopied':False})
analysis=DEST/'analysis';analysis.mkdir()
write_json(analysis/'root-terminal-handoff.json',{'schema':1,'rootFinalState':'ALL_DONE',
 'executedControllerCommit':HEAD,'attempts':CONFIG,'scope':'Root-provided terminal identities and existing saved text only.'})
history_raw,history_ref=immutable(PRIOR,'docs/runtime/linux/libffi-python-brotli-results-20261209/analysis/schema-reading-observation.json')
write_json(analysis/'schema-reading-observation.json',{'schema':1,
 'newRootCloseoutFieldsBound':['acceptedForSerialNextDecision','arbitraryDescendantClearanceClaimed',
   'authenticatedInputs','captureManifestSHA256','capturePayloadsVerified','closedUTC','collectorSeconds',
   'decodedBytes','dispatchSHA256','jobID','laterNumericPIDProbe','normalLeaderReaped','profile',
   'responseBytes','savedPID','sourceAndSpecUnchanged','summarySHA256','terminalSHA256','tmpEmpty'],
 'laterNumericPIDProbeRequired':{'exit':1,'stdout':'','stderr':''},
 'legacyCloseoutBooleanFieldsAssumed':False,'serialAdmissionIsProductAcceptance':False,
 'initialSavedRecordSchemaReadPassed':True,'firstClosureReaderAttemptPassed':True,
 'currentSentinelMarginSeconds':660,'currentReaderOnlyFailure':None,
 'priorEightReaderHistoryPreservedByReference':history_ref,
 'historicalReaderFailureReattributedToCurrentOperation':False,
 'liveProcessQueryPerformed':False,'collectorOrOperationReplayed':False})
write_json(analysis/'retention-method.json',{'schema':1,
 'originalUnit6Closeout':{'gitCommit':'e18bc0373c4f4316cf3165fa585e91613e584f52',
  'path':'docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/dispatch/closeout-reader.py',
  'sha256':'26915ae8f4b6affdbce9caef615740bf095c5dd275111ffc482eb304049ffcbd'},
 'originalFourSourceClosureHelpers':{'sha256':'6782c045f2602c88efc3acca626a52769af9508e15329d7cd16fa381f078ff71',
  'unchangedDefinitions':['sha','git','text_bytes','identity','write_json','copy_text']},
 'previousExecutedCloseout':{'gitCommit':PRIOR,'path':'docs/runtime/linux/libffi-python-brotli-results-20261209/analysis/retain-result-text.py','bytes':37635,'sha256':'d16f3fc5a29d6be1344f20d3ccc8ffb141d6b7780fe4d059ae63193c5dbe0b43'},
 'adaptation':'Existing saved manifest/JSONL/source/dispatch/terminal/closeout checks applied to two fixed completed API profiles and three original unresolved ledger rows against the full prior 114-row set. Current source, specification, copied peer and dispatcher payloads remain canonical references. Prior reader history remains at its original immutable location.',
 'originalCollectorImportedOrExecuted':False,'sourceBodyEvaluation':False,
 'archiveReadsOrParses':0,'liveProcessOrJobQueries':0,'requests':0,'tests':0,
 'capturedTextIdentityRecomputedForCustody':True,'rawAPIBase64DecodeReplayed':False})
copy_text(Path(__file__),analysis/'retain-result-text.py')
write_json(DEST/'copy-map.json',{'schema':1,'copies':sorted(copied,key=lambda r:r['path']),
 'scope':'Exact saved text copies only; the canonical source/spec/outer/peer references are separate.'})
closure={'schema':1,'status':'ALL_THREE_EXACT_ORIGINAL_LOCAL_INPUT_RECORDS_BOUND',
 'sourceCommit':HEAD,'sourceBatch':batch_ref,'canonicalRootCommit':CANONICAL,
 'rootAuthorization':auth_ref,'sourceReview':peer_ref,
 'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'attempts':attempts,'savedSerialOrderVerified':True,'bothSavedRootCloseoutsBound':True,
 'originalCaptureManifestPayloadsVerified':23,'newDistinctLiteralRows':3,
 'decodedOriginalSourceTextBytes':15262,'rawAPIResponseBytes':21735,
 'publicRawTextCopies':33,'canonicalPayloadReferences':8,
 'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'sourceHeadersNoticesAndAttribution':'All three original decoded text files are retained byte-for-byte, together with original API bodies and authentication records; no semantic or security behavior analysis.',
 'cleanupScope':'Original normal leader reap and root saved later numeric PID absence/tmp-empty records only; no live query or arbitrary descendant/host clearance.',
 'rootOwnsReplicationAndPublication':True,'sourceShellEvaluated':False,'sourcePatchesApplied':False,
 'securityBehaviorOrReproducerExecuted':False,'archiveOperations':0,'packageOrNativeExecutions':0,
 'signatureVerifications':0,'testsExecuted':0,'collectorOrJobReplays':0,
 'G0Approved':False,'productAcceptance':False,'distributionAllowed':False,
 'legalClearance':False,'securityClearance':False,'completeCorrespondingSource':False,
 'sourceToBinaryCorrespondenceEstablished':False}
write_json(DEST/'closure.json',closure)
(DEST/'README.md').write_text('''# Three original npm and pip local inputs — retained actual results

The two root-dispatched original collectors completed successfully on 2026-12-09 UTC: npm two inputs and py3-pip one. There were three HTTP 200 responses, no retries or alternate requests, and 15,262 decoded original-source bytes bound to 21,735 raw API-response bytes. This closure uses already saved text only. It repeats no request, collector, job retrieval, process observation, archive operation, source execution or test.

The executed clean controller was a69f2a2c34c51d64daaf2e19266d7e105434c39c. All 23 original capture-manifest payloads are matched. The result retains 33 exact original raw text files; eight byte-identical captured collector/specification/dispatcher/review files reference existing canonical Git identities. The 21 prepared source files, 29-file source-review bundle, 11 outer-preparation files and root authorization remain in canonical root commit 2805c5277d8e67909792d12e0dda357e745e6e9f and are not duplicated.

Each original stdout is JSONL with one progress row per input and a final row bound to its summary. npm collector duration was 1.08469175 seconds and py3-pip was 0.28876012500000003 seconds. These measure source custody, not runtime performance. The original 600-second outer and 570-plus-30-second collector bounds are unchanged; the saved Sentinel timeout is 660 seconds. The historical eight-input reader's first 640-second assumption failure remains at its original immutable location; it is not reattributed to either current operation.

Each saved root-closeout is checked explicitly: saved PID matches the original dispatcher, normal leader reap and empty temporary directory are true, and the later numeric PID probe records exit 1 with empty stdout/stderr. Cleanup evidence remains limited to those saved observations; no arbitrary descendant or host-clearance claim is made. acceptedForSerialNextDecision controls only the root's serial decision and grants no product acceptance. The saved npm closeout precedes the pip dispatch.

The three exact original checksum rows reconcile against the complete 114-row prior custody set. The additive ledger advances to 117 of 266, leaving 149 unresolved. Its historical original ledger remains unchanged at 76. The archive-hint gap remains 32. npm-12.2.3.tgz and pip-26.2.1.tar.gz remain uncollected. Neither a checksum-row count nor source custody proves complete corresponding source, target-selected build inputs, full notices, source-to-binary correspondence, legal or security clearance, product acceptance or redistribution permission.

All three decoded source texts retain their original headers/notices and attribution byte-for-byte. No patch, shell, package, certificate trust, security behavior or vulnerability reproducer is applied, changed or executed. All product, legal, security, corresponding-source and distribution gates remain false.
''',encoding='utf-8')
entries=[]
for path in sorted(DEST.rglob('*')):
    if path.is_file():
        entries.append({'path':path.relative_to(DEST).as_posix(),**identity(path)})
write_json(DEST/'manifest.json',{'schema':1,'files':entries,'fileCount':len(entries),
 'totalBytes':sum(r['bytes'] for r in entries),'scope':'Every additive result text file except this manifest; original canonical references remain separate.',
 'sourceTextBytesPreserved':True,'productAcceptance':False,'distributionAllowed':False})
# Only new result paths are staged. Original profiles and all earlier closures stay unchanged.
paths=sorted(p for p in DEST.rglob('*') if p.is_file())
oids=git('hash-object','-w','--stdin-paths',data=('\n'.join(str(p) for p in paths)+'\n').encode()).decode().splitlines()
assert len(oids)==len(paths)
git('update-index','--index-info',data=''.join('100644 '+oid+'\t'+str(p.relative_to(WORK))+'\n' for p,oid in zip(paths,oids)).encode())
assert git('diff','--cached','--name-only').decode().splitlines()==sorted(str(p.relative_to(WORK)) for p in paths)
git('diff','--cached','--check','--',*[PREFIX+'/'+name for name in ('README.md','closure.json','ledger-delta.json','manifest.json','canonical-input-references.json','copy-map.json')])
assert not git('diff',HEAD,'--',SOURCE_PREFIX).strip()
git('commit','-m','docs(runtime): retain three exact npm and pip local source inputs')
result_head=git('rev-parse','HEAD').decode().strip()
assert git('rev-parse','HEAD^').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
result={'head':result_head,'parent':HEAD,'clean':True,'prefix':PREFIX,'fileCount':len(paths),
 'manifest':identity(DEST/'manifest.json'),'closure':identity(DEST/'closure.json'),
 'ledgerDelta':identity(DEST/'ledger-delta.json'),'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'rawTextFiles':33,'canonicalReferences':8,'capturedManifestPayloadsVerified':23,'newDistinctRows':3,
 'literalCoverageBefore':114,'literalCoverageAfter':117,'totalLiteralRows':266,'missing':149,
 'decodedBytes':15262,'responseBytes':21735,'sourceUnchanged':True,
 'requestsOrCollectorOrJobOrProcessReplays':0,'archivePayloadOperations':0,'tests':0}
write_json(PRIVATE/'freeze.json',result)
print(json.dumps(result,sort_keys=True))
