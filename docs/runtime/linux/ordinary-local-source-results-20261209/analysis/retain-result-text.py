"""Close three already completed original local-input custody results; saved text only."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import subprocess

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='1b41c57d91f5c14eaff36560eb115fe2b5c9c894'
SOURCE_PREFIX='docs/runtime/linux/ordinary-local-source-batch-20261209'
PREFIX='docs/runtime/linux/ordinary-local-source-results-20261209'
DEST=WORK/PREFIX
PRIVATE=Path('/Users/m1/builds/hanlin-linux-nine-local-results-ff770f81')
CANONICAL='52b491caccf461218c0aefc5b3bb68dd4367ff22'
PEER_SHA='b78b0180ca31b460d77cb30278de2d9478aeb16a8cc88307591af2c55be38291'
AUTH_SHA='a89a9c671a59c3137821b07e88895df134729500eb4416396120478cbebcd640'
PRIOR='edcd0866ce8e72822978a5ce52d34b57c796be1f'
PRIOR_PATH='docs/runtime/linux/ordinary-gzip-source-results-20261209/ledger-delta.json'
PRIOR_SHA='89a179220a1cd4ef41dedf421c89d57d557ac3e0727634df48e9c940530f1dca'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
CONFIG=json.loads(r'''[{"profile":"bzip2","count":6,"summarySHA":"cec84ff78cb52f2394c892c1e82916a3df25dc23f4ea1a5c789fbb417c03911d","captureManifestSHA":"4439fe765a52b071db0415871f2bfea8b354a6ab69360bca66c6364f4ccaa13f","captureFiles":34,"dispatchSHA":"1f575f66c9084f27e582864cd59f34f4c8773e4ad40676321fe51b742aa3adb6","terminalSHA":"35858dda07c1cca238d889e851f42d32e699dd7805302c903ebabae6958e8a7e","closeoutSHA":"24bc4fe842dc516d5f5ebc123056ad5c69241625a705c6372610fc3ba136eda0","job":"job_d257c5a6411b","outerSHA":"d4e2dce481a7d4aa8e98f9e401e2d56b13d32a4ca9188d3434b6d87a3bace46d"},{"profile":"ncurses","count":1,"summarySHA":"014bccb2342b884a4c8f981cfcfaecdeea7e8132027a508b17228bcdaea0e8fa","captureManifestSHA":"2226e77b6e976ad4920f166ffaf467bf94067dd4e59338d6d21319e76e7f1028","captureFiles":9,"dispatchSHA":"407777607562200a49accc026f45788b222febec6ace4809a57845fdd25f4870","terminalSHA":"0139d1c20736915c8542bbfee5059759320c3619afa14ca54e25fc93699c87e2","closeoutSHA":"9f7cc6fc88a943329da11eb947b8fe039490929080e6d06e82feb001af6462a4","job":"job_fae9b9f0b755","outerSHA":"7e63ab1955cd9cb98295e5075af2d81d504ceb4733fb9971fd53bb64c547acc6"},{"profile":"readline","count":2,"summarySHA":"6a7379c0bf6578b8d443d72e9c7c73adebaa42624936a598b773d76df65ffd79","captureManifestSHA":"dbb8305e0adfdd58e1eb0f13b3ad09b8b68be3482def98ff263722aed040abec","captureFiles":14,"dispatchSHA":"e31e4eefcabc582dd0a646219ee30c4591a89b7182556a8bf7d7b4ac523c509b","terminalSHA":"ad40bf239cc27a6981aec674c72a83e5c33c9ca05ca2a2ab04c7c97e4c12db6a","closeoutSHA":"fb15baae9105b87b738966a30eb9d35819e172b079782cabca8ad61dc7ba7d17","job":"job_ff66a517021e","outerSHA":"a7a50ce4f4ba7be596fa2dd45205993141c5e6694f6d0340cd6b76718843f76e"}]''')
SCHEMA_READ_FAILURE=json.loads(r'''{"ok":false,"interpreter":"python3","sudo":false,"cwd":null,"cleanup":true,"command":["python3","/Users/m1/sentinelx/uploads/.sentinelx_uploads/script_job_2e01e8a4b5fd4945a31785f37c00d74a/script.py"],"output":"Traceback (most recent call last):\n  File \"/Users/m1/sentinelx/uploads/.sentinelx_uploads/script_job_2e01e8a4b5fd4945a31785f37c00d74a/script.py\", line 8, in <module>\n    b=p.read_bytes();assert len(b)<16384\n  File \"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/pathlib.py\", line 1249, in read_bytes\n    with self.open(mode='rb') as f:\n  File \"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/pathlib.py\", line 1242, in open\n    return io.open(self, mode, buffering, encoding, errors, newline,\n  File \"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/pathlib.py\", line 1110, in _opener\n    return self._accessor.open(self, flags, mode)\nFileNotFoundError: [Errno 2] No such file or directory: '/Users/m1/builds/hanlin-linux-bzip2-local-inputs-ff770f81-r1/requests/01-bzip2-1.0.4-makefile-CFLAGS.patch/response.json'","duration":0.11,"returncode":1,"hub_request_id":"hreq_058ac68145a54881"}''')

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
batch_raw,batch_ref=immutable(HEAD,SOURCE_PREFIX+'/batch-plan.json','d50d960057395640057b77af1c8af9cb037d9c07dec6534a9076e1f941b98fd2')
batch=json.loads(batch_raw)
assert [p['profile'] for p in batch['profilesInRootDecisionOrder']]==['bzip2','ncurses','readline']
profiles={p['profile']:p for p in batch['profilesInRootDecisionOrder']}
prior_raw,prior_ref=immutable(PRIOR,PRIOR_PATH,PRIOR_SHA)
prior=json.loads(prior_raw);account=prior['literalChecksumRowAccountingOnly']
assert (account['total'],account['withReferencedCustodyAfter'],account['withoutReferencedCustodyAfter'],account['archiveFilenameHintsWithoutCustodyAfter'])==(266,97,169,32)
original_raw,original_ref=immutable(ORIGINAL,ORIGINAL_PATH,ORIGINAL_SHA)
original=json.loads(original_raw)
assert original['counts']['literalChecksumRows']==266 and original['counts']['literalChecksumRowsWithReferencedCustody']==76
groups={p['originPackage']:p for p in original['originGroups']}
assert len(groups)==40
prior_ids={(r['originPackage'],r['declaredFilename'],r['declaredSHA512']) for r in prior['rows']}
# These are existing canonical text bindings, not a repeated source audit.
auth_raw,auth_ref=immutable(CANONICAL,SOURCE_PREFIX+'/outer-preparation/root-authorization.json',AUTH_SHA)
peer_size=int(git('cat-file','-s',CANONICAL+':'+SOURCE_PREFIX+'/source-review/closed/nine-local-inputs-source-review.json'))
assert peer_size==25915
peer_ref={'gitCommit':CANONICAL,'path':SOURCE_PREFIX+'/source-review/closed/nine-local-inputs-source-review.json',
 'bytes':25915,'sha256':PEER_SHA,
 'gitBlobID':git('rev-parse',CANONICAL+':'+SOURCE_PREFIX+'/source-review/closed/nine-local-inputs-source-review.json').decode().strip(),
 'canonicalRootIdentityReusedWithoutBundleRecopy':True}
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
    review_raw,review_id=inspect_text(outer/'independent-source-review.json',{'bytes':25915,'sha256':PEER_SHA})
    references.append({'privateOriginalPath':str(outer/'independent-source-review.json'),'canonical':peer_ref,
      'kind':'actual copied attributed source review','byteIdentityVerifiedAtClosure':True,'payloadRecopiedToPublicResult':False})
    for fn,ident in [('dispatch-result.json',dispatch_id),('sentinel-job.json',terminal_id),
        ('root-closeout.json',cleanup_id),('dispatch-start.json',start_id),
        ('collector.stdout',stdout_id),('collector.stderr',stderr_id)]:
        pending.append((outer/fn,DEST/name/'dispatch'/fn,ident))
    assert terminal['ok'] is True
    job=terminal['job']
    assert job['id']==c['job'] and job['status']=='succeeded' and job['exit_code']==0
    assert job['output_truncated'] is False and job['timeout_s']==640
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
    assert cleanup['sourceHeadUnchanged']==HEAD and cleanup['actualResult']==expected_status
    assert cleanup['authenticatedInputs']==cleanup['httpRequests']==count and cleanup['outerExit']==0
    assert cleanup['normalLeaderReaped'] and cleanup['oneLaterNumericPIDProbeAbsent'] and cleanup['tmpEmpty']
    assert cleanup['arbitraryDescendantTreeClearanceClaimed'] is False and cleanup['distributionAllowed'] is False
    assert cleanup['decodedBytes']==summary['aggregateDecodedBytes'] and cleanup['responseBytes']==summary['aggregateResponseBytes']
    assert abs(cleanup['durationSeconds']-summary['durationSeconds'])<1e-6
    assert datetime.datetime.fromisoformat(dispatch['finishedUTC'])<=datetime.datetime.fromisoformat(cleanup['atUTC'])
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
        assert row_id not in all_ids and row_id not in prior_ids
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
    for row in scope['excludedAppendedUpstreamPatches']:
        assert name=='readline' and row['filename'] in original_rows
        assert original_rows[row['filename']]['declaredSHA512']==row['declaredSHA512']
        assert original_rows[row['filename']]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        excluded.append(row)
    attempts.append({'profile':name,'jobID':c['job'],'controllerCommit':HEAD,'summary':summary_id,
      'originalCaptureManifest':manifest_id,'originalCapturePayloadCount':len(manifest['files']),
      'terminal':terminal_id,'dispatch':dispatch_id,'savedRootCloseout':cleanup_id,
      'source':{'gitCommit':HEAD,'path':source_path+'/collect_support.py','sha256':profile['collectorSHA256']},
      'specification':spec_ref,'sourceScope':scope_ref,'collectorStatus':expected_status,
      'httpRequests':count,'authenticatedInputs':count,'decodedBytes':decoded_total,'rawResponseBytes':response_total,
      'collectorSeconds':summary['durationSeconds'],'outerSeconds':dispatch['elapsedSeconds'],
      'sentinelSeconds':job['duration_s'],'outerStartedUTC':dispatch['startedUTC'],'outerFinishedUTC':dispatch['finishedUTC'],
      'savedRootCloseoutUTC':cleanup['atUTC'],'pid':dispatch['pid'],
      'normalLeaderReaped':True,'signalsSentByOriginalOuter':0,
      'oneSavedLaterNumericPIDProbeAbsent':True,'savedTmpEmpty':True,
      'arbitraryDescendantOrHostClearanceClaimed':False,
      'requestRetries':0,'alternateRequests':0,'profileQualified':True})
assert capture_payload_count==57 and len(ledger_rows)==len(all_ids)==9 and len(excluded)==3
assert sum(a['decodedBytes'] for a in attempts)==11335
assert sum(a['rawResponseBytes'] for a in attempts)==19243
for previous,current in zip(attempts,attempts[1:]):
    assert datetime.datetime.fromisoformat(previous['outerFinishedUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
    assert datetime.datetime.fromisoformat(previous['savedRootCloseoutUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
assert len(pending)==72 and len(references)==12
assert len({str(dst.relative_to(DEST)) for _,dst,_ in pending})==72

# All saved-record bindings passed before the additive result paths are created.
PRIVATE.mkdir(mode=0o700,exist_ok=False)
DEST.mkdir(parents=True,exist_ok=False)
for src,dst,ident in pending:
    copy_text(src,dst,ident)
private_custody={'schema':1,'scope':'Only explicitly read original capture/outer text; no directory-wide, process or archive custody claim.',
 'files':sorted(private_files.values(),key=lambda r:r['path']),
 'manifestPayloadsVerified':57,'publicRawTextCopies':72,'canonicalPayloadReferences':12,
 'permissionsChanged':False,'originalSourceFilesChanged':False,'archivePayloadOperations':0,
 'liveProcessOrJobQueries':0,'requestOrCollectorReplays':0}
write_json(PRIVATE/'private-custody.json',private_custody)
custody_id=identity(PRIVATE/'private-custody.json')
ledger={'schema':1,'type':'nine_additive_original_local_source_custody_rows',
 'originalSourceLedger':original_ref,'precedingAdditiveDelta':prior_ref,'priorSnapshotModified':False,
 'literalChecksumRowAccountingOnly':{'originalFrozenWithReferencedCustody':76,'withReferencedCustodyBefore':97,
  'withReferencedCustodyAfter':106,'withoutReferencedCustodyBefore':169,'withoutReferencedCustodyAfter':160,
  'total':266,'archiveFilenameHintsWithoutCustodyBefore':32,'archiveFilenameHintsWithoutCustodyAfter':32},
 'newDistinctRows':9,'originalUnresolvedRowsMatchedExactly':True,'rows':ledger_rows,
 'excludedAppendedReadlinePatchRows':excluded,'excludedAppendedReadlinePatchCount':3,
 'declaredRecipeRowCoverageWithPreviouslyClosedArchives':{
  'bzip2':{'total':7,'withReferencedCustody':7},
  'ncurses':{'total':2,'withReferencedCustody':2},
  'readline':{'total':6,'withReferencedCustody':3,'missingAppendedUpstreamPatches':3}},
 'sourceDeclarationsReparsedOrEvaluated':False,'sourceCodeBehaviorAnalyzed':False,
 'buildInputCompletenessEstablished':False,'noticeInventoryComplete':False,
 'completeCorrespondingSource':False,'productAcceptance':False,'distributionAllowed':False}
write_json(DEST/'ledger-delta.json',ledger)
write_json(DEST/'canonical-input-references.json',{'schema':1,'references':references,
 'sourceBatch':batch_ref,'sourceReview':peer_ref,'rootAuthorization':auth_ref,
 'rootCanonicalSourcePeerOuterPayloadsRecopied':False})
analysis=DEST/'analysis';analysis.mkdir()
write_json(analysis/'root-terminal-handoff.json',{'schema':1,'rootFinalState':'ALL_DONE',
 'executedControllerCommit':HEAD,'attempts':CONFIG,'scope':'Root-provided terminal identities and existing saved text only.'})
write_json(analysis/'schema-reading-observation.json',{'schema':1,
 'initialSavedTextReaderResult':SCHEMA_READ_FAILURE,
 'disposition':'A read-only schema lookup assumed response.json. The retained capture manifest names response-receipt.json. The mistaken lookup failed before mutation; corrected saved-text reads did not repeat any request, collector, job or process query.',
 'collectorOrOperationFailure':False})
write_json(analysis/'retention-method.json',{'schema':1,
 'originalUnit6Closeout':{'gitCommit':'e18bc0373c4f4316cf3165fa585e91613e584f52',
  'path':'docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/dispatch/closeout-reader.py',
  'sha256':'26915ae8f4b6affdbce9caef615740bf095c5dd275111ffc482eb304049ffcbd'},
 'originalFourSourceClosureHelpers':{'sha256':'6782c045f2602c88efc3acca626a52769af9508e15329d7cd16fa381f078ff71',
  'unchangedDefinitions':['sha','git','text_bytes','identity','write_json','copy_text']},
 'adaptation':'Original saved manifest/JSONL/source/dispatch/terminal checks applied to three fixed completed API profiles; serial intervals and nine original unresolved ledger rows bound. Byte-identical frozen inputs and peer/outer copies are canonical references.',
 'originalCollectorImportedOrExecuted':False,'sourceBodyEvaluation':False,
 'archiveReadsOrParses':0,'liveProcessOrJobQueries':0,'requests':0,'tests':0,
 'capturedTextIdentityRecomputedForCustody':True,'rawAPIBase64DecodeReplayed':False})
copy_text(Path(__file__),analysis/'retain-result-text.py')
write_json(DEST/'copy-map.json',{'schema':1,'copies':sorted(copied,key=lambda r:r['path']),
 'scope':'Exact saved text copies only; the canonical source/spec/outer/peer references are separate.'})
closure={'schema':1,'status':'ALL_NINE_EXACT_ORIGINAL_LOCAL_INPUT_RECORDS_BOUND',
 'sourceCommit':HEAD,'sourceBatch':batch_ref,'canonicalRootCommit':CANONICAL,
 'rootAuthorization':auth_ref,'sourceReview':peer_ref,
 'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'attempts':attempts,'savedSerialOrderVerified':True,'allThreeSavedRootCloseoutsBound':True,
 'originalCaptureManifestPayloadsVerified':57,'newDistinctLiteralRows':9,
 'decodedOriginalSourceTextBytes':11335,'rawAPIResponseBytes':19243,
 'publicRawTextCopies':72,'canonicalPayloadReferences':12,
 'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'sourceHeadersNoticesAndAttribution':'All nine original decoded text files are retained byte-for-byte, together with original API bodies and authentication records; no semantic or security behavior analysis.',
 'cleanupScope':'Original normal leader reap and root saved later numeric PID absence/tmp-empty records only; no live query or arbitrary descendant/host clearance.',
 'rootOwnsReplicationAndPublication':True,'sourceShellEvaluated':False,'sourcePatchesApplied':False,
 'securityBehaviorOrReproducerExecuted':False,'archiveOperations':0,'packageOrNativeExecutions':0,
 'signatureVerifications':0,'testsExecuted':0,'collectorOrJobReplays':0,
 'G0Approved':False,'productAcceptance':False,'distributionAllowed':False,
 'legalClearance':False,'securityClearance':False,'completeCorrespondingSource':False}
write_json(DEST/'closure.json',closure)
(DEST/'README.md').write_text('''# Nine original local inputs — retained actual results

All three root-dispatched original collectors completed successfully on 2026-12-09 UTC: bzip2 six inputs, ncurses one, and readline two. There were nine actual HTTP 200 responses, no retries or alternate requests, and 11,335 decoded original-source bytes bound to 19,243 raw API-response bytes. This closure reads the already saved text and does not repeat the collectors, network, job retrieval, process observation, archive operation or source execution.

The exact executed controller was 1b41c57d91f5c14eaff36560eb115fe2b5c9c894. All 57 original capture-manifest payloads were matched. The public result retains 72 original raw text files. Twelve byte-identical captured source/specification/dispatcher/review files refer to their existing canonical Git identities instead of duplicating the 28 prepared source files, 14 prepared outer files or peer bundle.

Each stdout is JSONL: one progress row per input and one final row bound to its exact summary. Original collector times were 2.550741208, 0.528448542 and 0.903047625 seconds; these are source-custody durations, not engine benchmarks. Original child limits remained 600 seconds with 570 seconds work and 30 seconds closure. Sentinel separately used 640-second margins. The saved root records report normal leader reaps, no signal actions, one later numeric PID absence per operation and empty temporary directories. No descendant-sweep or whole-host cleanup claim is made.

All nine decoded source texts, including original headers/notices and attribution, are retained without transformation, patch application or semantic/security-behavior evaluation. A preliminary saved-record lookup assumed the wrong response receipt filename; that reader-only failure is preserved and was corrected from the original manifest without any operational replay.

The additive ledger matches nine distinct originally unresolved checksum rows. Referenced rows move from 97 to 106 of 266, leaving 160 missing; the historical original snapshot remains 76. The archive-hint gap stays 32. Bzip2 and ncurses declared rows now have custody with their separately closed archives. Readline has its archive and two local inputs, while all three appended upstream patches remain uncollected. Declared-row custody does not establish target-selected build completeness, complete notices, corresponding-source completeness, legal or security clearance, product acceptance or redistribution permission. All acceptance and distribution gates remain false.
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
git('commit','-m','docs(runtime): retain nine exact original local source inputs')
result_head=git('rev-parse','HEAD').decode().strip()
assert git('rev-parse','HEAD^').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
result={'head':result_head,'parent':HEAD,'clean':True,'prefix':PREFIX,'fileCount':len(paths),
 'manifest':identity(DEST/'manifest.json'),'closure':identity(DEST/'closure.json'),
 'ledgerDelta':identity(DEST/'ledger-delta.json'),'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'rawTextFiles':72,'canonicalReferences':12,'capturedManifestPayloadsVerified':57,'newDistinctRows':9,
 'literalCoverageBefore':97,'literalCoverageAfter':106,'totalLiteralRows':266,'missing':160,
 'decodedBytes':11335,'responseBytes':19243,'sourceUnchanged':True,
 'requestsOrCollectorOrJobOrProcessReplays':0,'archivePayloadOperations':0,'tests':0}
write_json(PRIVATE/'freeze.json',result)
print(json.dumps(result,sort_keys=True))

