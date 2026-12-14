"""Close three already completed original local-input custody results; saved text only."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import subprocess

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='a70850fdfa4d77ee3cad01a12575507ffcd1d0f8'
SOURCE_PREFIX='docs/runtime/linux/libffi-python-brotli-source-20261209'
PREFIX='docs/runtime/linux/libffi-python-brotli-results-20261209'
DEST=WORK/PREFIX
PRIVATE=Path('/Users/m1/builds/hanlin-linux-runtime-local-results-ff770f81')
CANONICAL='26b552728b57c20c2612d7a0a3eb04ab76731169'
PEER_SHA='f7dca57a54047ab49594f95e741b125e1ac68ac4c8a82a73eba092420c7c913e'
AUTH_SHA='04e9dd3a6726af6625159872b324276d6b833eb833315eba732f51d83ac7a941'
PRIOR='f398587cb0a065e1fd2ad9c0f2e50216b7dfcf92'
PRIOR_PATH='docs/runtime/linux/ordinary-local-source-results-20261209/ledger-delta.json'
PRIOR_SHA='f03bded1aac06391af2bad4307bf8cb9f6dd67b84f059601e76cd793e6c3950c'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
CONFIG=json.loads('[{"captureFiles": 19, "captureManifestSHA": "2fc23c9b261d529ec9808514a284c0ea5df2578c7308c3522a7335704686f1e6", "closeoutSHA": "f5b85fbd7de6751f3de4fd1230ca569becbbc3c877243e1ad0218859869553f4", "count": 3, "dispatchSHA": "b168d7acf41fcd2421f0c842dc4e15dbe9bffe02e45e6f04a4a9c68894d1513b", "job": "job_6d54c53c2735", "outerSHA": "2eed7bb934ce5ee34eec10720d2d28dce0c8b014bc4cd0e54f6c729219a103b4", "profile": "libffi", "summarySHA": "157749622e779ebe29cdf89b45e6d756ede1188ebff2fdb0766939294ae28f78", "terminalSHA": "36e9b85107ab68697e0170ba9d6919c29db5eae68ea5dd0478f1ff2a98ce9e44"}, {"captureFiles": 19, "captureManifestSHA": "850d83ed42a96ee13646f0dd1332baecf7266afd0449057fc68392f03301f319", "closeoutSHA": "cb0c72a3c16f91c21cc83d5559c15681bf8d1b08f9cdad2ac734bf3c7ef5a82d", "count": 3, "dispatchSHA": "226fc914cde01ff3478be10fd03ebfeff2e756dafeb43a3e6412fc22e5766030", "job": "job_02f877da366d", "outerSHA": "8cfcafe0ed02d310893bcd30d65a2d822ba1765d2d12d294230a71a94345cc02", "profile": "python3", "summarySHA": "d431a06d7e5c49fe1a516c3541d8a57d741c7feb1d5fd1749b741c820a85051a", "terminalSHA": "6020c4151ddc9f54947350b63b818a06a450e8da2bf1396947aeb5fe060b1d56"}, {"captureFiles": 14, "captureManifestSHA": "a09d2ada7ab8625c3177254bd502e2264ff168bfb434ba60820954b1fb1e7664", "closeoutSHA": "e91529c21326ed5d3a58b13728c09ce8b75a11eeea462dc20b2bf04bb0db43be", "count": 2, "dispatchSHA": "14bdb9860c592542ef65ff77458f5ec544243e9c5119617a782cb5d3e102a863", "job": "job_47d863a029da", "outerSHA": "e27983ffa4b85962ecd055a95c878b321e987b64835de171bd76c441760f7e28", "profile": "brotli", "summarySHA": "b9db0c7693dfbef13d29bd55a2449c6ec240cc20fe53a919e5d3786ab78edf59", "terminalSHA": "d5276cdd3688b4edcdbcb3d8425cf39e6f885d3d2de992032ee3ec9c06c67975"}]')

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
batch_raw,batch_ref=immutable(HEAD,SOURCE_PREFIX+'/batch-plan.json','6333a58e17bfd39939f5d5b8fb39ab9cb5b66d0bc1c825c11621b53e177bd9fd')
batch=json.loads(batch_raw)
assert [p['profile'] for p in batch['profilesInRootDecisionOrder']]==['libffi','python3','brotli']
profiles={p['profile']:p for p in batch['profilesInRootDecisionOrder']}
prior_raw,prior_ref=immutable(PRIOR,PRIOR_PATH,PRIOR_SHA)
prior=json.loads(prior_raw);account=prior['literalChecksumRowAccountingOnly']
assert (account['total'],account['withReferencedCustodyAfter'],account['withoutReferencedCustodyAfter'],account['archiveFilenameHintsWithoutCustodyAfter'])==(266,106,160,32)
original_raw,original_ref=immutable(ORIGINAL,ORIGINAL_PATH,ORIGINAL_SHA)
original=json.loads(original_raw)
assert original['counts']['literalChecksumRows']==266 and original['counts']['literalChecksumRowsWithReferencedCustody']==76
groups={p['originPackage']:p for p in original['originGroups']}
assert len(groups)==40
cumulative_raw,cumulative_ref=immutable(HEAD,SOURCE_PREFIX+'/cumulative-custody-binding.json','1949d355374c629cb73a164599e5a245a591cba19eb1df8b3dc98958e6fe7406')
cumulative=json.loads(cumulative_raw)
assert cumulative['originalLedger']['sha256']==ORIGINAL_SHA
assert cumulative['custodiedRowsBefore']==106 and cumulative['missingRowsBefore']==160 and cumulative['total']==266
assert len(cumulative['savedAdditiveChainNewestFirst'])==6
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
assert len(prior_ids)==106
selected_prior={(r['origin'],r['filename'],r['declaredSHA512']) for r in cumulative['selectedRows']}
assert len(selected_prior)==8 and selected_prior.isdisjoint(prior_ids)
# These are existing canonical text bindings, not a repeated source audit.
auth_raw,auth_ref=immutable(CANONICAL,SOURCE_PREFIX+'/outer-preparation/root-authorization.json',AUTH_SHA)
peer_raw,peer_ref=immutable(CANONICAL,SOURCE_PREFIX+'/source-review/source-review.json',PEER_SHA)
assert len(peer_raw)==45629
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
    review_raw,review_id=inspect_text(outer/'independent-source-review.json',{'bytes':45629,'sha256':PEER_SHA})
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
assert capture_payload_count==52 and len(ledger_rows)==len(all_ids)==8 and len(excluded)==3
assert all_ids==selected_prior
assert sum(a['decodedBytes'] for a in attempts)==11609
assert sum(a['rawResponseBytes'] for a in attempts)==19204
for previous,current in zip(attempts,attempts[1:]):
    assert datetime.datetime.fromisoformat(previous['outerFinishedUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
    assert datetime.datetime.fromisoformat(previous['savedRootCloseoutUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
assert len(pending)==67 and len(references)==12
assert len({str(dst.relative_to(DEST)) for _,dst,_ in pending})==67

# All saved-record bindings passed before the additive result paths are created.
PRIVATE.mkdir(mode=0o700,exist_ok=False)
DEST.mkdir(parents=True,exist_ok=False)
for src,dst,ident in pending:
    copy_text(src,dst,ident)
private_custody={'schema':1,'scope':'Only explicitly read original capture/outer text; no directory-wide, process or archive custody claim.',
 'files':sorted(private_files.values(),key=lambda r:r['path']),
 'manifestPayloadsVerified':52,'publicRawTextCopies':67,'canonicalPayloadReferences':12,
 'permissionsChanged':False,'originalSourceFilesChanged':False,'archivePayloadOperations':0,
 'liveProcessOrJobQueries':0,'requestOrCollectorReplays':0}
write_json(PRIVATE/'private-custody.json',private_custody)
custody_id=identity(PRIVATE/'private-custody.json')
ledger={'schema':1,'type':'eight_additive_original_local_source_custody_rows',
 'originalSourceLedger':original_ref,'precedingAdditiveDelta':prior_ref,'priorSnapshotModified':False,
 'literalChecksumRowAccountingOnly':{'originalFrozenWithReferencedCustody':76,'withReferencedCustodyBefore':106,
  'withReferencedCustodyAfter':114,'withoutReferencedCustodyBefore':160,'withoutReferencedCustodyAfter':152,
  'total':266,'archiveFilenameHintsWithoutCustodyBefore':32,'archiveFilenameHintsWithoutCustodyAfter':32},
 'newDistinctRows':8,'originalUnresolvedRowsMatchedExactly':True,'rows':ledger_rows,
 'previousFullCustodyBinding':cumulative_ref,
 'excludedUncollectedArchives':excluded,'excludedUncollectedArchiveCount':3,
 'declaredRecipeRowCoverageAfterThisLocalInputCustody':{
  'libffi':{'total':4,'withReferencedCustody':3,'missingArchiveRows':1},
  'python3':{'total':4,'withReferencedCustody':3,'missingArchiveRows':1},
  'brotli':{'total':3,'withReferencedCustody':2,'missingArchiveRows':1}},
 'sourceDeclarationsReparsedOrEvaluated':False,'sourceCodeBehaviorAnalyzed':False,
 'buildInputCompletenessEstablished':False,'noticeInventoryComplete':False,
 'completeCorrespondingSource':False,'productAcceptance':False,'distributionAllowed':False}
write_json(DEST/'ledger-delta.json',ledger)
write_json(DEST/'canonical-input-references.json',{'schema':1,'references':references,
 'sourceBatch':batch_ref,'sourceReview':peer_ref,'rootAuthorization':auth_ref,'previousFullCustodyBinding':cumulative_ref,
 'rootCanonicalSourcePeerOuterPayloadsRecopied':False})
analysis=DEST/'analysis';analysis.mkdir()
reader_history=json.loads('[{"bytes": 36256, "name": "reader-attempt-r1.py", "path": "/Users/m1/builds/hanlin-linux-runtime-local-closure-history-ff770f81/reader-attempt-r1.py", "sha256": "50e55ea2e4b1272c77908b007097620ca497e4f8732219494737ef2eaea02a37"}, {"bytes": 596, "name": "reader-attempt-r1-result.json", "path": "/Users/m1/builds/hanlin-linux-runtime-local-closure-history-ff770f81/reader-attempt-r1-result.json", "sha256": "f5d50f8e028ec4c35c175bbbfe28bd04e6b9ccd9a9453da1cd5ad94dfb4d1d57"}, {"bytes": 1451, "name": "reader-correction.json", "path": "/Users/m1/builds/hanlin-linux-runtime-local-closure-history-ff770f81/reader-correction.json", "sha256": "201d838470db7e743bfa2594d3d689ebf1fee3cec834acb6a9217d7acc9e2a7e"}]')
for record in reader_history:
    copy_text(Path(record['path']),analysis/record['name'],{k:record[k] for k in ('bytes','sha256')})
write_json(analysis/'root-terminal-handoff.json',{'schema':1,'rootFinalState':'ALL_DONE',
 'executedControllerCommit':HEAD,'attempts':CONFIG,'scope':'Root-provided terminal identities and existing saved text only.'})
write_json(analysis/'schema-reading-observation.json',{'schema':1,
 'newRootCloseoutFieldsBound':['acceptedForSerialNextDecision','arbitraryDescendantClearanceClaimed',
   'authenticatedInputs','captureManifestSHA256','capturePayloadsVerified','closedUTC','collectorSeconds',
   'decodedBytes','dispatchSHA256','jobID','laterNumericPIDProbe','normalLeaderReaped','profile',
   'responseBytes','savedPID','sourceAndSpecUnchanged','summarySHA256','terminalSHA256','tmpEmpty'],
 'laterNumericPIDProbeRequired':{'exit':1,'stdout':'','stderr':''},
 'legacyNineResultCloseoutBooleanFieldsAssumed':False,
 'serialAdmissionIsProductAcceptance':False,
 'initialSavedRecordSchemaReadPassed':True,'firstClosureReaderAttemptPassed':False,
 'readerOnlyFailure':'Historical Sentinel timeout assertion 640; saved current terminal values are 660. Original outer and collector bounds were unchanged.',
 'currentSentinelMarginSeconds':660,'currentReaderHistoryRetained':reader_history,
 'priorNineReaderHistoryPreservedByReference':{'gitCommit':PRIOR,
   'path':'docs/runtime/linux/ordinary-local-source-results-20261209/analysis/schema-reading-observation.json'},
 'liveProcessQueryPerformed':False,'collectorOrOperationReplayed':False})
write_json(analysis/'retention-method.json',{'schema':1,
 'originalUnit6Closeout':{'gitCommit':'e18bc0373c4f4316cf3165fa585e91613e584f52',
  'path':'docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/dispatch/closeout-reader.py',
  'sha256':'26915ae8f4b6affdbce9caef615740bf095c5dd275111ffc482eb304049ffcbd'},
 'originalFourSourceClosureHelpers':{'sha256':'6782c045f2602c88efc3acca626a52769af9508e15329d7cd16fa381f078ff71',
  'unchangedDefinitions':['sha','git','text_bytes','identity','write_json','copy_text']},
 'previousExecutedCloseout':{'gitCommit':PRIOR,'path':'docs/runtime/linux/ordinary-local-source-results-20261209/analysis/retain-result-text.py','sha256':'63ac76144c20cb2033aec3d2bb2f753b2065bdf99d91ab9b7853eb16160a185e'},
 'adaptation':'Original saved manifest/JSONL/source/dispatch/terminal checks applied to three fixed completed API profiles; new saved root-closeout schema and eight original unresolved ledger rows bound against the full prior 106-row set. Byte-identical frozen inputs and peer/outer copies remain canonical references.',
 'originalCollectorImportedOrExecuted':False,'sourceBodyEvaluation':False,
 'archiveReadsOrParses':0,'liveProcessOrJobQueries':0,'requests':0,'tests':0,
 'capturedTextIdentityRecomputedForCustody':True,'rawAPIBase64DecodeReplayed':False})
copy_text(Path(__file__),analysis/'retain-result-text.py')
write_json(DEST/'copy-map.json',{'schema':1,'copies':sorted(copied,key=lambda r:r['path']),
 'scope':'Exact saved text copies only; the canonical source/spec/outer/peer references are separate.'})
closure={'schema':1,'status':'ALL_EIGHT_EXACT_ORIGINAL_LOCAL_INPUT_RECORDS_BOUND',
 'sourceCommit':HEAD,'sourceBatch':batch_ref,'canonicalRootCommit':CANONICAL,
 'rootAuthorization':auth_ref,'sourceReview':peer_ref,
 'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'attempts':attempts,'savedSerialOrderVerified':True,'allThreeSavedRootCloseoutsBound':True,
 'originalCaptureManifestPayloadsVerified':52,'newDistinctLiteralRows':8,
 'decodedOriginalSourceTextBytes':11609,'rawAPIResponseBytes':19204,
 'publicRawTextCopies':67,'canonicalPayloadReferences':12,
 'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'sourceHeadersNoticesAndAttribution':'All eight original decoded text files are retained byte-for-byte, together with original API bodies and authentication records; no semantic or security behavior analysis.',
 'cleanupScope':'Original normal leader reap and root saved later numeric PID absence/tmp-empty records only; no live query or arbitrary descendant/host clearance.',
 'rootOwnsReplicationAndPublication':True,'sourceShellEvaluated':False,'sourcePatchesApplied':False,
 'securityBehaviorOrReproducerExecuted':False,'archiveOperations':0,'packageOrNativeExecutions':0,
 'signatureVerifications':0,'testsExecuted':0,'collectorOrJobReplays':0,
 'G0Approved':False,'productAcceptance':False,'distributionAllowed':False,
 'legalClearance':False,'securityClearance':False,'completeCorrespondingSource':False}
write_json(DEST/'closure.json',closure)
(DEST/'README.md').write_text('''# Eight original local inputs — retained actual results

All three root-dispatched original collectors completed successfully on 2026-12-09 UTC: libffi three inputs, Python three, and Brotli two. There were eight HTTP 200 responses, no retries or alternate requests, and 11,609 decoded original-source bytes bound to 19,204 raw API-response bytes. This closure uses already saved text only. It repeats no request, collector, job retrieval, process observation, archive operation, source execution or test.

The executed clean controller was a70850fdfa4d77ee3cad01a12575507ffcd1d0f8. All 52 original capture-manifest payloads are matched. The result retains 67 exact original raw text files, while 12 byte-identical captured collector/specification/dispatcher/review files refer to existing canonical Git identities. The 29 prepared source files, root source-review bundle, 14 outer-preparation files and authorization are not duplicated.

Each original stdout is JSONL with one progress row per input and a final row bound to its summary. Collector durations were 0.66692775, 1.192650916 and 0.564467417 seconds. These measure source custody, not runtime performance. The original 600-second outer and 570-plus-30-second collector bounds are unchanged; the saved Sentinel timeout is 660 seconds. The first closure reader expected the historical 640-second Sentinel margin and stopped before result writes. Its exact source/result and the correction are retained; no original operation was repeated.

The new saved root-closeout schema is checked explicitly: saved PID matches the original dispatcher, normal leader reap and empty temporary directory are true, and the later numeric PID probe records exit 1 with empty stdout/stderr. Cleanup evidence remains limited to those saved observations; no arbitrary descendant or host-clearance claim is made. acceptedForSerialNextDecision controls only the root's serial decision and grants no product acceptance. Historical reader observations remain at their original immutable paths; no legacy boolean closeout fields were assumed.

The eight exact original checksum rows reconcile against the complete 106-row prior custody set. The additive ledger advances to 114 of 266, leaving 152 unresolved. Its historical original ledger remains unchanged at 76. The archive-hint gap remains 32. The three libffi/Python/Brotli source archives remain uncollected; neither a checksum-row count nor source custody proves complete corresponding source, target-selected build inputs, full notices, source-to-binary correspondence, legal or security clearance, product acceptance or redistribution permission.

All eight decoded source texts retain their original headers/notices and attribution byte-for-byte. No source, patch, shell, security behavior or vulnerability reproducer is applied, evaluated or executed. All product, legal, security, corresponding-source and distribution gates remain false.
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
git('commit','-m','docs(runtime): retain eight exact libffi Python and Brotli source inputs')
result_head=git('rev-parse','HEAD').decode().strip()
assert git('rev-parse','HEAD^').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
result={'head':result_head,'parent':HEAD,'clean':True,'prefix':PREFIX,'fileCount':len(paths),
 'manifest':identity(DEST/'manifest.json'),'closure':identity(DEST/'closure.json'),
 'ledgerDelta':identity(DEST/'ledger-delta.json'),'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'rawTextFiles':67,'canonicalReferences':12,'capturedManifestPayloadsVerified':52,'newDistinctRows':8,
 'literalCoverageBefore':106,'literalCoverageAfter':114,'totalLiteralRows':266,'missing':152,
 'decodedBytes':11609,'responseBytes':19204,'sourceUnchanged':True,
 'requestsOrCollectorOrJobOrProcessReplays':0,'archivePayloadOperations':0,'tests':0}
write_json(PRIVATE/'freeze.json',result)
print(json.dumps(result,sort_keys=True))
