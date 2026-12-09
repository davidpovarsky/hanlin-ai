"""UNBOUND SOURCE TEMPLATE: close three completed original baselayout, ICU and guest Node local-input results only after root ALL_DONE."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import subprocess

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='d30e9ee98b56263bf6fdc29b8bd4020cae36b6d6'
SOURCE_PREFIX='docs/runtime/linux/baselayout-icu-node-local-source-20261209'
PREFIX='docs/runtime/linux/baselayout-icu-node-local-results-20261209'
DEST=WORK/PREFIX
PRIVATE=Path('/Users/m1/builds/hanlin-linux-baselayout-icu-node-local-results-ff770f81')
CANONICAL='f1b17fbda8cd0deace0afbb67cbe88f783ec4953'
PEER_SHA='97d6e09a84a8c083b3a4e8887afd09db6c882a9a30cf5fa65db16fa55a650408'
AUTH_SHA='8c849664de1ce80acff47d6dcfdecc6e73e1ae66e61b9a54e37f0daa1e2ff696'
PRIOR='872973f39cd81e480f87a6a770c5476479fd3a4f'
PRIOR_PATH='docs/runtime/linux/npm-pip-local-results-20261209/ledger-delta.json'
PRIOR_SHA='8dd33e54dd835e175d3e978d501b989288b47f0c0a1c485b7dc70962ed50874c'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
CONFIG=json.loads('[{"canonicalOuterPath": "docs/runtime/linux/baselayout-icu-node-local-source-20261209/outer-preparation/bound-review/alpine-baselayout-dispatch.py", "captureFiles": 64, "captureManifestSHA": "e1fe87c87c1761a90203fac1ef1e7bd6daa7b773de0e1db33b8e6cb895b71401", "closeoutSHA": "6fe340afa85e6c002606d8b9e6b24982bc2b0bd285f8565d789167905b79d710", "count": 12, "dispatchSHA": "4d8f513623ad2b2731e59005e8c5db7ff54b5b03fb10a0b4110908210b62df78", "job": "job_a3fb4872fa54", "outerSHA": "85712a448b096ad145b21d23a3085f70db4a8350c65a98c716cf2319e42907f4", "outerUnit": "ORIGINAL_ALPINE-BASELAYOUT_LOCAL_INPUTS_PROFILE", "profile": "alpine-baselayout", "summarySHA": "3a78a392fef7f8f81a65342fb8ef0abbb400ec0e7f55ded0a6771d77f3ac2de2", "terminalSHA": "04318d9cbd6afe1c09399b8deba6a59baf5625565a112e99de78e2e7c75297ad"}, {"canonicalOuterPath": "docs/runtime/linux/baselayout-icu-node-local-source-20261209/outer-preparation/bound-review/icu-dispatch.py", "captureFiles": 24, "captureManifestSHA": "11b0767ddce98dd7d70634bebe4eb1435c8836132dfaa7110ae3c7fa66c73afe", "closeoutSHA": "9675ab5d3fbbee1cb63ab28d9937b6bc565c0f3f14b73e481a3f9943768fc46d", "count": 4, "dispatchSHA": "772e13ab5ecc4fdb581f5d6e6ab1fd0b7ba9a2235844a51216761d1dfe71deb7", "job": "job_514dcb738dfe", "outerSHA": "e805ca25ae234ce1aabd90dcea7fbe5d9cb8e8c11f482e722f8a1acdc5c2ec25", "outerUnit": "ORIGINAL_ICU_LOCAL_INPUTS_PROFILE", "profile": "icu", "summarySHA": "3be6e12def3ef5c4e3940e094b5a18b96095b1eb34dd954c1ff619f7563ac980", "terminalSHA": "50ab8507155c973c0d6fea49c87f88b8e7a3725cda4b74fc21a122fe7d140d78"}, {"canonicalOuterPath": "docs/runtime/linux/baselayout-icu-node-local-source-20261209/outer-preparation/bound-review/nodejs-dispatch.py", "captureFiles": 79, "captureManifestSHA": "ae75d28043d5322c0480f34e02e5c218f595dc892d2101c07a29db89e9992a10", "closeoutSHA": "cb041cdebd7608e2649aea766376e7fee6ee969da38cd851a4d7b7cc4579d2f3", "count": 15, "dispatchSHA": "4197b54f6b1052528acd7c79d7c792d49de39f6998c0fef7d2a8bd6a0427558e", "job": "job_ff29b56999a2", "outerSHA": "241248bab1f1197d722e07c1c2ad547c6e7bd7275e13acce48dff1b22fb5e8b2", "outerUnit": "ORIGINAL_NODEJS_LOCAL_INPUTS_PROFILE", "profile": "nodejs", "summarySHA": "906ebfa447fb869a21bdeb855e3af712fd6d812e1033bab01cb765e778a3a13c", "terminalSHA": "d27920db37573a686317d78dcb4e869bd4296b6ca6c726569bc9605ca2c2b95f"}]')

ROOT_ALL_DONE_CONFIRMED=True
AUTH_PATH='docs/runtime/linux/baselayout-icu-node-local-source-20261209/outer-preparation/root-authorization.json'
PEER_PATH='docs/runtime/linux/baselayout-icu-node-local-source-20261209/source-review/closed/baselayout-icu-node-source-review.json'
EXPECTED_TOTAL_DECODED_BYTES=38639
EXPECTED_TOTAL_RESPONSE_BYTES=65699
RESULT_READER_ATTEMPT_NUMBER=1
RESULT_READER_HISTORY=[]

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

# Deliberately unbound: fail before Git/output reads or writes until root hands off all three saved terminals.
assert ROOT_ALL_DONE_CONFIRMED is True
assert isinstance(CANONICAL,str) and len(CANONICAL)==40 and all(x in '0123456789abcdef' for x in CANONICAL)
assert isinstance(AUTH_SHA,str) and len(AUTH_SHA)==64 and all(x in '0123456789abcdef' for x in AUTH_SHA)
assert isinstance(AUTH_PATH,str) and AUTH_PATH.startswith(SOURCE_PREFIX+'/') and '..' not in Path(AUTH_PATH).parts
assert isinstance(PEER_PATH,str) and PEER_PATH.startswith(SOURCE_PREFIX+'/') and '..' not in Path(PEER_PATH).parts
assert type(EXPECTED_TOTAL_DECODED_BYTES) is int and 0<EXPECTED_TOTAL_DECODED_BYTES<=3*8*1024*1024
assert type(EXPECTED_TOTAL_RESPONSE_BYTES) is int and 0<EXPECTED_TOTAL_RESPONSE_BYTES<=3*16*1024*1024
assert type(RESULT_READER_ATTEMPT_NUMBER) is int and RESULT_READER_ATTEMPT_NUMBER>=1
assert isinstance(RESULT_READER_HISTORY,list)
assert [c['profile'] for c in CONFIG]==['alpine-baselayout','icu','nodejs']
assert [c['count'] for c in CONFIG]==[12,4,15] and [c['captureFiles'] for c in CONFIG]==[64,24,79]
for c in CONFIG:
    for key in ('summarySHA','captureManifestSHA','dispatchSHA','terminalSHA','closeoutSHA','outerSHA'):
        assert isinstance(c[key],str) and len(c[key])==64 and all(x in '0123456789abcdef' for x in c[key]),key
    assert isinstance(c['job'],str) and c['job'].startswith('job_')
    assert isinstance(c['outerUnit'],str) and c['outerUnit'].startswith('ORIGINAL_')
    assert isinstance(c['canonicalOuterPath'],str) and c['canonicalOuterPath'].startswith(SOURCE_PREFIX+'/') and '..' not in Path(c['canonicalOuterPath']).parts
assert len({c['job'] for c in CONFIG})==3

os.umask(0o077)
assert git('rev-parse','HEAD').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
assert not DEST.exists() and not PRIVATE.exists()
batch_raw,batch_ref=immutable(HEAD,SOURCE_PREFIX+'/batch-plan.json','15656016dd101bbaaab2f060b5446c84225d97bdd2f05bf45d044a856eb482ac')
batch=json.loads(batch_raw)
assert [p['profile'] for p in batch['profilesInRootDecisionOrder']]==['alpine-baselayout','icu','nodejs']
profiles={p['profile']:p for p in batch['profilesInRootDecisionOrder']}
prior_raw,prior_ref=immutable(PRIOR,PRIOR_PATH,PRIOR_SHA)
prior=json.loads(prior_raw);account=prior['literalChecksumRowAccountingOnly']
assert (account['total'],account['withReferencedCustodyAfter'],account['withoutReferencedCustodyAfter'],account['archiveFilenameHintsWithoutCustodyAfter'])==(266,117,149,32)
original_raw,original_ref=immutable(ORIGINAL,ORIGINAL_PATH,ORIGINAL_SHA)
original=json.loads(original_raw)
assert original['counts']['literalChecksumRows']==266 and original['counts']['literalChecksumRowsWithReferencedCustody']==76
groups={p['originPackage']:p for p in original['originGroups']}
assert len(groups)==40
cumulative_raw,cumulative_ref=immutable(HEAD,SOURCE_PREFIX+'/cumulative-custody-binding.json','968a9e3fc8d590d1473cbb5341e390c7754c36c96c49d5401d019dc720f5aa14')
cumulative=json.loads(cumulative_raw)
assert cumulative['originalLedger']['sha256']==ORIGINAL_SHA
assert cumulative['custodiedRowsBefore']==117 and cumulative['missingRowsBefore']==149 and cumulative['total']==266
assert len(cumulative['savedAdditiveChainNewestFirst'])==8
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
assert len(prior_ids)==117
selected_prior={(r['origin'],r['filename'],r['declaredSHA512']) for r in cumulative['selectedRows']}
assert len(selected_prior)==31 and selected_prior.isdisjoint(prior_ids)
# These are existing canonical text bindings, not a repeated source audit.
auth_raw,auth_ref=immutable(CANONICAL,AUTH_PATH,AUTH_SHA)
peer_raw,peer_ref=immutable(CANONICAL,PEER_PATH,PEER_SHA)
assert len(peer_raw)==26477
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
    reference_payload(outer/'dispatch.py',outer_id,CANONICAL,c['canonicalOuterPath'],c['outerSHA'],'actual dispatcher equals canonical original outer identity adaptation')
    review_raw,review_id=inspect_text(outer/'independent-source-review.json',{'bytes':26477,'sha256':PEER_SHA})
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
    assert dispatch['unit']==c['outerUnit']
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
    for row in scope['excludedDeclaredInputs']:
        assert row['filename'] in original_rows and original_rows[row['filename']]['declaredSHA512']==row['declaredSHA512']
        assert original_rows[row['filename']]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        excluded_id=(name,row['filename'],row['declaredSHA512'])
        assert excluded_id not in prior_ids and excluded_id not in selected_prior and excluded_id not in all_ids
        assert row['referencedCustodyEstablished'] is False and row['archivePayloadOpened'] is False and row['requestPrepared'] is False
        assert row['sourceTokenExpansionPerformed'] is False
        assert row['classification'] in ('ARCHIVE_DECLARATION','EXTERNAL_NONARCHIVE_SUPPORT','SIMPLE_VARIABLE_DERIVATION_NOT_SELECTED')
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
assert capture_payload_count==167 and len(ledger_rows)==len(all_ids)==31 and len(excluded)==8
assert all_ids==selected_prior
assert excluded==batch['excludedDeclaredInputs']
assert len({(r['originPackage'],r['filename'],r['declaredSHA512']) for r in excluded})==8
assert {kind:sum(r['classification']==kind for r in excluded) for kind in ('ARCHIVE_DECLARATION','EXTERNAL_NONARCHIVE_SUPPORT','SIMPLE_VARIABLE_DERIVATION_NOT_SELECTED')}=={'ARCHIVE_DECLARATION':5,'EXTERNAL_NONARCHIVE_SUPPORT':2,'SIMPLE_VARIABLE_DERIVATION_NOT_SELECTED':1}
assert len(prior_ids|all_ids)==148 and len(original_ids.keys()-(prior_ids|all_ids))==118
assert sum(a['decodedBytes'] for a in attempts)==EXPECTED_TOTAL_DECODED_BYTES
assert sum(a['rawResponseBytes'] for a in attempts)==EXPECTED_TOTAL_RESPONSE_BYTES
for previous,current in zip(attempts,attempts[1:]):
    assert datetime.datetime.fromisoformat(previous['outerFinishedUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
    assert datetime.datetime.fromisoformat(previous['savedRootCloseoutUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
assert len(pending)==182 and len(references)==12
assert len({str(dst.relative_to(DEST)) for _,dst,_ in pending})==182

# All saved-record bindings passed before the additive result paths are created.
PRIVATE.mkdir(mode=0o700,exist_ok=False)
DEST.mkdir(parents=True,exist_ok=False)
for src,dst,ident in pending:
    copy_text(src,dst,ident)
private_custody={'schema':1,'scope':'Only explicitly read original capture/outer text; no directory-wide, process or archive custody claim.',
 'files':sorted(private_files.values(),key=lambda r:r['path']),
 'manifestPayloadsVerified':167,'publicRawTextCopies':182,'canonicalPayloadReferences':12,
 'permissionsChanged':False,'originalSourceFilesChanged':False,'archivePayloadOperations':0,
 'liveProcessOrJobQueries':0,'requestOrCollectorReplays':0}
write_json(PRIVATE/'private-custody.json',private_custody)
custody_id=identity(PRIVATE/'private-custody.json')
ledger={'schema':1,'type':'thirty_one_additive_original_baselayout_icu_node_local_source_custody_rows',
 'originalSourceLedger':original_ref,'precedingAdditiveDelta':prior_ref,'priorSnapshotModified':False,
 'literalChecksumRowAccountingOnly':{'originalFrozenWithReferencedCustody':76,'withReferencedCustodyBefore':117,
  'withReferencedCustodyAfter':148,'withoutReferencedCustodyBefore':149,'withoutReferencedCustodyAfter':118,
  'total':266,'archiveFilenameHintsWithoutCustodyBefore':32,'archiveFilenameHintsWithoutCustodyAfter':32},
 'newDistinctRows':31,'originalUnresolvedRowsMatchedExactly':True,'rows':ledger_rows,
 'previousFullCustodyBinding':cumulative_ref,
 'excludedDeclaredInputs':excluded,'excludedDeclaredInputCount':8,'excludedCounts':{'archives':5,'externalNonArchiveSupport':2,'variableDerivedLocal':1},
 'declaredRecipeRowCoverageAfterThisLocalInputCustody':{
  'alpine-baselayout':{'total':14,'withReferencedCustody':12,'uncollectedDeclaredInputs':2},
  'icu':{'total':8,'withReferencedCustody':4,'uncollectedDeclaredInputs':4},
  'nodejs':{'total':17,'withReferencedCustody':15,'uncollectedDeclaredInputs':2}},
 'sourceDeclarationsReparsedOrEvaluated':False,'sourceCodeBehaviorAnalyzed':False,
 'buildInputCompletenessEstablished':False,'noticeInventoryComplete':False,
 'completeCorrespondingSource':False,'productAcceptance':False,'distributionAllowed':False}
write_json(DEST/'ledger-delta.json',ledger)
write_json(DEST/'canonical-input-references.json',{'schema':1,'references':references,
 'sourceBatch':batch_ref,'sourceReview':peer_ref,'rootAuthorization':auth_ref,'previousFullCustodyBinding':cumulative_ref,
 'rootCanonicalSourcePeerOuterPayloadsRecopied':False})
analysis=DEST/'analysis';analysis.mkdir()
write_json(analysis/'root-terminal-handoff.json',{'schema':1,'rootFinalState':'ALL_DONE',
 'executedControllerCommit':HEAD,'attempts':CONFIG,'scope':'Root-provided actual terminal identities and saved text only.',
 'allThreeTerminalHandoffsRequiredBeforeReader':True})
history_raw,history_ref=immutable(PRIOR,'docs/runtime/linux/npm-pip-local-results-20261209/analysis/schema-reading-observation.json')
source_history_raw,source_history_ref=immutable(HEAD,SOURCE_PREFIX+'/preparation.json','7175b3df8d4bc18add0acd84726c90f73ce563652d5e6623c5281957fa56f465')
source_history=json.loads(source_history_raw)
source_history_refs=[]
for old_history in source_history['authoringHistory']:
    old_raw,old_ref=immutable(HEAD,SOURCE_PREFIX+'/authoring-history/'+old_history['name'],old_history['sha256'])
    assert len(old_raw)==old_history['bytes']
    source_history_refs.append(old_ref)
assert source_history['firstAuthoringAttemptStoppedBeforeSourceWrites'] is True
assert source_history['collectorReplayedDuringCorrection'] is False
write_json(analysis/'schema-reading-observation.json',{'schema':1,
 'boundSavedRootCloseoutFields':['acceptedForSerialNextDecision','arbitraryDescendantClearanceClaimed',
   'authenticatedInputs','captureManifestSHA256','capturePayloadsVerified','closedUTC','collectorSeconds',
   'decodedBytes','dispatchSHA256','jobID','laterNumericPIDProbe','normalLeaderReaped','profile',
   'responseBytes','savedPID','sourceAndSpecUnchanged','summarySHA256','terminalSHA256','tmpEmpty'],
 'laterNumericPIDProbeRequired':{'exit':1,'stdout':'','stderr':''},
 'legacyCloseoutBooleanFieldsAssumed':False,'serialAdmissionIsProductAcceptance':False,
 'currentResultReaderAttemptNumber':RESULT_READER_ATTEMPT_NUMBER,
 'currentResultReaderHistory':RESULT_READER_HISTORY,
 'currentSentinelMarginSeconds':660,
 'priorReaderMetadataHistoryPreservedByReference':history_ref,
 'initialSourceAuthoringProofHistory':{'preparation':source_history_ref,'rawHistory':source_history_refs,
   'firstAttemptStoppedBeforeSourceWrites':True,'predicateCorrection':source_history['authoringPredicateCorrection']},
 'historicalReaderOrAuthorFailureReattributedToActualCollection':False,
 'liveProcessQueryPerformed':False,'collectorOrOperationReplayed':False})
write_json(analysis/'retention-method.json',{'schema':1,
 'originalUnit6Closeout':{'gitCommit':'e18bc0373c4f4316cf3165fa585e91613e584f52',
  'path':'docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/dispatch/closeout-reader.py',
  'sha256':'26915ae8f4b6affdbce9caef615740bf095c5dd275111ffc482eb304049ffcbd'},
 'previousExecutedCloseout':{'gitCommit':PRIOR,'path':'docs/runtime/linux/npm-pip-local-results-20261209/analysis/retain-result-text.py',
  'bytes':36094,'sha256':'7d326859cadf961feeca1bea874236b54c63dc55dec9b0d523c36e4ab71d40e0'},
 'unchangedOriginalHelpers':['sha','git','text_bytes','identity','write_json','copy_text','immutable','inspect_text','saved_json','reference_payload'],
 'adaptation':'The same saved manifest/JSONL/source/dispatch/terminal/closeout reader applied to fixed12/4/15 profiles and exact31 unresolved rows against the complete prior117-row set. Exclusions use the frozen eight declared-input records and their exact original categories; no token expansion or source reclassification.',
 'originalCollectorImportedOrExecuted':False,'sourceBodyEvaluation':False,
 'archiveReadsOrParses':0,'liveProcessOrJobQueries':0,'requests':0,'tests':0,
 'capturedTextIdentityRecomputedForCustody':True,'rawAPIBase64DecodeReplayed':False})
copy_text(Path(__file__),analysis/'retain-result-text.py')
write_json(DEST/'copy-map.json',{'schema':1,'copies':sorted(copied,key=lambda r:r['path']),
 'scope':'Exact saved text copies only; canonical source/spec/outer/peer references remain separate.'})
closure={'schema':1,'status':'ALL_THIRTY_ONE_EXACT_ORIGINAL_LOCAL_INPUT_RECORDS_BOUND',
 'sourceCommit':HEAD,'sourceBatch':batch_ref,'canonicalRootCommit':CANONICAL,
 'rootAuthorization':auth_ref,'sourceReview':peer_ref,
 'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'attempts':attempts,'savedSerialOrderVerified':True,'allThreeSavedRootCloseoutsBound':True,
 'originalCaptureManifestPayloadsVerified':167,'newDistinctLiteralRows':31,
 'decodedOriginalSourceTextBytes':EXPECTED_TOTAL_DECODED_BYTES,'rawAPIResponseBytes':EXPECTED_TOTAL_RESPONSE_BYTES,
 'publicRawTextCopies':182,'canonicalPayloadReferences':12,
 'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'sourceHeadersNoticesAndAttribution':'All31 original decoded text files retained byte-for-byte with original API bodies/authentication records; no semantic or security-behavior analysis.',
 'cleanupScope':'Original normal leader reap and root saved later numeric PID absence/tmp-empty records only; no live query or arbitrary descendant/host clearance.',
 'rootOwnsReplicationAndPublication':True,'sourceShellEvaluated':False,'sourcePatchesApplied':False,
 'securityBehaviorOrReproducerExecuted':False,'archiveOperations':0,'packageOrNativeExecutions':0,
 'signatureVerifications':0,'testsExecuted':0,'collectorOrJobReplays':0,
 'G0Approved':False,'productAcceptance':False,'distributionAllowed':False,
 'legalClearance':False,'securityClearance':False,'completeCorrespondingSource':False,
 'sourceToBinaryCorrespondenceEstablished':False}
write_json(DEST/'closure.json',closure)
(DEST/'README.md').write_text(f"""# Baselayout, ICU and guest Node local inputs — retained actual records

The three saved root-dispatched original outcomes qualify12 baselayout,4 ICU and15 guest Node local text inputs, in that fixed serial order. All31 saved HTTP responses and their original API/ref/path/content/Git-blob/recipe-SHA512 records are bound. Totals are{EXPECTED_TOTAL_DECODED_BYTES} decoded-source bytes and{EXPECTED_TOTAL_RESPONSE_BYTES} raw API-response bytes. These are custody measurements, not runtime benchmarks.

This reader was bound and run only after root handed off all three terminal/closeout sets. It repeats no collector, request, signature, job retrieval, process observation, archive operation, source execution or test. The executed controller is{HEAD}. All167 original capture payloads match;182 original saved raw text files are retained and12 byte-identical collector/specification/outer/review files reference canonical root custody at{CANONICAL}. Source-only NOT_RUN documents remain immutable and are not relabelled as actual receipts.

Each original JSONL stream is checked against all progress records and the final summary. Original20-second request,570-second work plus30-second closure,600-second outer and660-second Sentinel bounds remain distinct. Saved cleanup is limited to normal leader reap, one later numeric PID absence and empty owned temporary directories; no descendant or host-clearance claim is made. Both predecessor closeouts must precede their successors' saved starts.

The31 exact original checksum rows are distinct from the complete117-row prior set. Only the verified all-success path derives148 of266 referenced custody rows, leaving118 unresolved. The original frozen ledger remains76. The separate32 archive filename hints remain unchanged. Eight declared exclusions stay explicit: two external baselayout support files, four ICU archives, the guest Node archive and variable-derived nodejs.pc.in. No excluded input is requested or credited, and no source declaration is expanded or evaluated.

The initial source-authoring predicate failure and correction remain at their exact original references; prior saved reader metadata failures remain attributed to their original events. The current reader attempt number/history is recorded separately, without attributing metadata-reader failures to collection. Headers, notices and attribution remain byte-exact. No patch application, shell evaluation, package/runtime execution, vulnerability reproducer or security-behavior analysis occurs. All legal, security, corresponding-source completeness, product and distribution gates remain false.
""",encoding='utf-8')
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
git('commit','-m','docs(runtime): retain31 exact baselayout ICU and Node local source inputs')
result_head=git('rev-parse','HEAD').decode().strip()
assert git('rev-parse','HEAD^').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
result={'head':result_head,'parent':HEAD,'clean':True,'prefix':PREFIX,'fileCount':len(paths),
 'manifest':identity(DEST/'manifest.json'),'closure':identity(DEST/'closure.json'),
 'ledgerDelta':identity(DEST/'ledger-delta.json'),'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'rawTextFiles':182,'canonicalReferences':12,'capturedManifestPayloadsVerified':167,'newDistinctRows':31,
 'literalCoverageBefore':117,'literalCoverageAfter':148,'totalLiteralRows':266,'missing':118,
 'decodedBytes':EXPECTED_TOTAL_DECODED_BYTES,'responseBytes':EXPECTED_TOTAL_RESPONSE_BYTES,'sourceUnchanged':True,
 'requestsOrCollectorOrJobOrProcessReplays':0,'archivePayloadOperations':0,'tests':0}
write_json(PRIVATE/'freeze.json',result)
print(json.dumps(result,sort_keys=True))
