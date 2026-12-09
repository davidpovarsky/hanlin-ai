"""Retain seven closed original next53 custody outcomes after root ALL_DONE; saved text only."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import subprocess

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='5773ba9be29a93161c055f54b399319abdff7986'
SOURCE_PREFIX='docs/runtime/linux/remaining53-local-source-20261209'
PREFIX='docs/runtime/linux/remaining53-local-results-20261209'
DEST=WORK/PREFIX
PRIVATE=Path('/Users/m1/builds/hanlin-linux-remaining53-local-results-ff770f81')
CANONICAL='012e21b59be69daa23fc511a4b4e25240f391623'
PEER_SHA='595326486bc9d23a8df738c17ba65f0a4e18a4012bf419e7c063bd34956042b0'
AUTH_SHA='fd7261c93380f4af083c59404d49066f1f94e9de2a5285423b41989f7e2aece0'
PRIOR='b8b14d4c57571406a65121ca63f596809ca3d45e'
PRIOR_PATH='docs/runtime/linux/baselayout-icu-node-local-results-20261209/ledger-delta.json'
PRIOR_SHA='4ee7e2d3422be298d5dd266e5d05714fa2237fb7b68db836e2473173893789ec'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
CONFIG=json.loads('[{"canonicalOuterPath": "docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/bound-review/ada-dispatch.py", "captureFiles": 9, "captureManifestSHA": "c936bc7ac1628a9d008b3bc8156b1ec5beb66230148e56b593ee8b4dab890481", "closeoutSHA": "392d870f9204447ef161858784a677feb39f17a96edfb8764e0e494e27db1f5c", "count": 1, "dispatchSHA": "aa37734f21ecb5fe81bf7a101765f0c4c4b4ea5df28a1e264b2b0497d9ef0aa3", "job": "job_b01401e18a1f", "originPackage": "ada", "outerSHA": "185e824b356126b6470a9bd4f9a62824d88611a31361a3e5e35157734bd16402", "outerUnit": "ORIGINAL_ADA_LOCAL_INPUTS_PROFILE", "profile": "ada", "summarySHA": "2ed78ea565569da4209353499b1501e34f3c5195a809d4a3c053407f09d1ad8b", "terminalSHA": "68c524aa8e44f6bb537ded6ab5e8d5c942ef11c09e6293b2501d42d8d5c4c05d"}, {"canonicalOuterPath": "docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/bound-review/bash-dispatch.py", "captureFiles": 19, "captureManifestSHA": "e2f83d33850a15c9ec7fa7346db7acfcea4e33a656a67974c2ff8459aebac448", "closeoutSHA": "296dbdbcce3b3dce5c1045e54a6ae52b33f7cca1aba87601121706f69b30d746", "count": 3, "dispatchSHA": "9e706fe1a2060b0b4cef4d8e5c5f20a57d93390333ac0178a055ff8d7f0c81dd", "job": "job_f58d42e7574b", "originPackage": "bash", "outerSHA": "45487d6f74c122c4c9eaae5537ef2889e540ee243cd7957942da13ce94bb5c35", "outerUnit": "ORIGINAL_BASH_LOCAL_INPUTS_PROFILE", "profile": "bash", "summarySHA": "334fc9517487c6ab13ff893551f2cf69cdfe0252db06707f5179e2770a3dd495", "terminalSHA": "60abbf558cfcff2cb591f23aee2a0a3cc832cfdfd58b74b66b91c7a03981c68e"}, {"canonicalOuterPath": "docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/bound-review/gcc-01-dispatch.py", "captureFiles": 154, "captureManifestSHA": "29f8a48061b157c1eefa8fd00502781fd89cddf89c7c7feb1523b3967aeb2f42", "closeoutSHA": "5dee3abe691d7f0df7ef18bffe46a0f05b3217c257f8fc28fee7a6f81ab254d2", "count": 30, "dispatchSHA": "4a8131f41b4eb0f9de1c7ca22d22b6c2edcc7369bc64ecdd95b39b126bbf2d41", "job": "job_4759f426feed", "originPackage": "gcc", "outerSHA": "e68723101333dc6459b8ba46e475a7745902b10b2e7ff168dae251ee7bb7de81", "outerUnit": "ORIGINAL_GCC-01_LOCAL_INPUTS_PROFILE", "profile": "gcc-01", "summarySHA": "b4545fe77b362fd4c4834c2477fcb543cbef9bb28d754e26625c25002731b1e3", "terminalSHA": "2f1ce8f3e2524f754b754b8eaf8fb7e6fb7ea0ae3777126f665c93e8b46c8ed7"}, {"canonicalOuterPath": "docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/bound-review/gcc-02-dispatch.py", "captureFiles": 79, "captureManifestSHA": "c67cd5e685f18afde76bcba9dfabdc52cdb8cb9941b37561894b35c089c6bbc3", "closeoutSHA": "9e00597a24f64d32f75719278cd8119fd653c7b6373c462a4f6388ffffdc4f63", "count": 15, "dispatchSHA": "c3b95e59b21b7bf5f9979a784b216efa146db0dd5f235a80125f18d143b079be", "job": "job_c2cab4be7664", "originPackage": "gcc", "outerSHA": "5aa1059fee7897d53de702f5a0aad079d820a10738777ab7e372912430090b84", "outerUnit": "ORIGINAL_GCC-02_LOCAL_INPUTS_PROFILE", "profile": "gcc-02", "summarySHA": "5bc4c476a421d5e6f7139b89e73d2a5c0bcb52511b422108970fe73743da4fb2", "terminalSHA": "8e26833bf0df88d157beaedbece8970a32ed50579ddf2a9bac25936d402e8687"}, {"canonicalOuterPath": "docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/bound-review/git-dispatch.py", "captureFiles": 14, "captureManifestSHA": "abd746323358b2b5b5ad0bce8d7211c0eee3da9db941a094e2a71e888f7073af", "closeoutSHA": "9dbbc746ef8c54d5c3746318e08187444f46d4e9ef241e41fd46241e293bcf6b", "count": 2, "dispatchSHA": "1515302b1256e34a0ee11a9edbd7a075c28535a75d9f7a7e313e0375e7c47180", "job": "job_fb406f75d390", "originPackage": "git", "outerSHA": "f08c0005ac20ae66f726b35118cafc8c6e24d66fb9559dd4b057b3a331df4fdf", "outerUnit": "ORIGINAL_GIT_LOCAL_INPUTS_PROFILE", "profile": "git", "summarySHA": "ec336a9926728202f001fa80d4c4bf51d145ff1e974a32e4edf236ae6a8362e6", "terminalSHA": "b215276fa73244e7cbc3088415650875f2d29c9e3ddb557b2b02cd4d86b7db23"}, {"canonicalOuterPath": "docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/bound-review/openssl-dispatch.py", "captureFiles": 9, "captureManifestSHA": "6b02c911052ec9ce4a3734e7d2cbf2bb9d915d4fe7096791c832ea84247514be", "closeoutSHA": "795881373dd6cbd138cf8591ec098fbb18539acb7fd0299dac3078279be4ff25", "count": 1, "dispatchSHA": "34bdc77e28225eef1f4017179cadf3df295fb7daa530a36e80aeaee385f7f1aa", "job": "job_3eebc1d1df96", "originPackage": "openssl", "outerSHA": "72dba772d3e0d7c737465fcd71d91464a37018db80902f237db0a06a728164d3", "outerUnit": "ORIGINAL_OPENSSL_LOCAL_INPUTS_PROFILE", "profile": "openssl", "summarySHA": "8a8dc609b14ba3c2fa1593070ffc13f48d198d1d41ab25097423975ab468eea9", "terminalSHA": "17624ae8265d451c15ab6e43554276a246225e948eeca478893e8af10ad9abd0"}, {"canonicalOuterPath": "docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/bound-review/zstd-dispatch.py", "captureFiles": 9, "captureManifestSHA": "7c56dcce9a9dd8b0d1cf4741f79b84eb49af4b86eeb8ad9c0b6523ec2ca7e70a", "closeoutSHA": "5c323011dd849c2c4994b0e6f1e3a2493d2a7a9a428913e1021d416c3a86a543", "count": 1, "dispatchSHA": "6d42c72a569b70570261774617048164634aa98098305860d94da36368e44d20", "job": "job_284bd5cfbc78", "originPackage": "zstd", "outerSHA": "1372677559479aaaa4c9cb17f8bdf951614b5e4a082f0a3f667c83a64b8a4095", "outerUnit": "ORIGINAL_ZSTD_LOCAL_INPUTS_PROFILE", "profile": "zstd", "summarySHA": "cb297ef03fb5f57bc26cf16ad98c1eeb1fc6c9e1185d9152b45ac7d882634696", "terminalSHA": "c88c6f7bef68227d3122bdef566e489fdf70d6fbe76d39742a1b8a60a753192a"}]')

ROOT_ALL_DONE_CONFIRMED=True
AUTH_PATH='docs/runtime/linux/remaining53-local-source-20261209/outer-preparation/root-authorization.json'
PEER_PATH='docs/runtime/linux/remaining53-local-source-20261209/source-review/closed/remaining53-source-review.json'
EXPECTED_TOTAL_DECODED_BYTES=119029
EXPECTED_TOTAL_RESPONSE_BYTES=185446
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

# Exact root ALL_DONE binding precedes all saved-record reads and result writes.
assert ROOT_ALL_DONE_CONFIRMED is True
assert isinstance(CANONICAL,str) and len(CANONICAL)==40 and all(x in '0123456789abcdef' for x in CANONICAL)
assert isinstance(AUTH_SHA,str) and len(AUTH_SHA)==64 and all(x in '0123456789abcdef' for x in AUTH_SHA)
assert isinstance(AUTH_PATH,str) and AUTH_PATH.startswith(SOURCE_PREFIX+'/') and '..' not in Path(AUTH_PATH).parts
assert isinstance(PEER_PATH,str) and PEER_PATH.startswith(SOURCE_PREFIX+'/') and '..' not in Path(PEER_PATH).parts
assert type(EXPECTED_TOTAL_DECODED_BYTES) is int and 0<EXPECTED_TOTAL_DECODED_BYTES<=7*8*1024*1024
assert type(EXPECTED_TOTAL_RESPONSE_BYTES) is int and 0<EXPECTED_TOTAL_RESPONSE_BYTES<=7*16*1024*1024
assert type(RESULT_READER_ATTEMPT_NUMBER) is int and RESULT_READER_ATTEMPT_NUMBER>=1
assert isinstance(RESULT_READER_HISTORY,list)
assert [c['profile'] for c in CONFIG]==['ada','bash','gcc-01','gcc-02','git','openssl','zstd']
assert [c['count'] for c in CONFIG]==[1,3,30,15,2,1,1] and [c['captureFiles'] for c in CONFIG]==[9,19,154,79,14,9,9]
for c in CONFIG:
    for key in ('summarySHA','captureManifestSHA','dispatchSHA','terminalSHA','closeoutSHA','outerSHA'):
        assert isinstance(c[key],str) and len(c[key])==64 and all(x in '0123456789abcdef' for x in c[key]),key
    assert isinstance(c['job'],str) and c['job'].startswith('job_')
    assert isinstance(c['outerUnit'],str) and c['outerUnit'].startswith('ORIGINAL_')
    assert isinstance(c['canonicalOuterPath'],str) and c['canonicalOuterPath'].startswith(SOURCE_PREFIX+'/') and '..' not in Path(c['canonicalOuterPath']).parts
assert len({c['job'] for c in CONFIG})==7

os.umask(0o077)
assert git('rev-parse','HEAD').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
assert not DEST.exists() and not PRIVATE.exists()
batch_raw,batch_ref=immutable(HEAD,SOURCE_PREFIX+'/batch-plan.json','9223ff51fbf60bd3121f24fb5a420ef708413e19da4d678d746f6e8b8f3e6553')
batch=json.loads(batch_raw)
assert [p['profile'] for p in batch['profilesInRootDecisionOrder']]==['ada','bash','gcc-01','gcc-02','git','openssl','zstd']
profiles={p['profile']:p for p in batch['profilesInRootDecisionOrder']}
prior_raw,prior_ref=immutable(PRIOR,PRIOR_PATH,PRIOR_SHA)
prior=json.loads(prior_raw);account=prior['literalChecksumRowAccountingOnly']
assert (account['total'],account['withReferencedCustodyAfter'],account['withoutReferencedCustodyAfter'],account['archiveFilenameHintsWithoutCustodyAfter'])==(266,148,118,32)
original_raw,original_ref=immutable(ORIGINAL,ORIGINAL_PATH,ORIGINAL_SHA)
original=json.loads(original_raw)
assert original['counts']['literalChecksumRows']==266 and original['counts']['literalChecksumRowsWithReferencedCustody']==76
groups={p['originPackage']:p for p in original['originGroups']}
assert len(groups)==40
cumulative_raw,cumulative_ref=immutable(HEAD,SOURCE_PREFIX+'/cumulative-custody-binding.json','de263138a61f3d704d4cbf2d810936a3967ca3b97121a3c3e3298b4b6508024a')
cumulative=json.loads(cumulative_raw)
assert cumulative['originalLedger']['sha256']==ORIGINAL_SHA
assert cumulative['custodiedRowsBefore']==148 and cumulative['missingRowsBefore']==118 and cumulative['total']==266
assert len(cumulative['savedAdditiveChainNewestFirst'])==9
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
assert len(prior_ids)==148
selected_prior={(r['origin'],r['filename'],r['declaredSHA512']) for r in cumulative['selectedRows']}
assert len(selected_prior)==53 and selected_prior.isdisjoint(prior_ids)
# These are existing canonical text bindings, not a repeated source audit.
auth_raw,auth_ref=immutable(CANONICAL,AUTH_PATH,AUTH_SHA)
peer_raw,peer_ref=immutable(CANONICAL,PEER_PATH,PEER_SHA)
assert len(peer_raw)==36702
peer_ref['canonicalRootIdentityReusedWithoutBundleRecopy']=True
pending=[];private_files={};references=[];attempts=[];ledger_rows=[];all_ids=set();excluded=[]
excluded_by_key={};gcc_duplicate_archive_rows=0;deferred_by_profile={}
capture_payload_count=0

for c in CONFIG:
    name=c['profile'];origin=c['originPackage'];count=c['count'];profile=profiles[name]
    assert profile['originPackage']==origin
    capture=Path(profile['outputRoot']);outer=Path(profile['outerRoot'])
    source_path=SOURCE_PREFIX+'/'+name
    spec_raw,spec_ref=immutable(HEAD,source_path+'/specification.json',profile['specificationSHA256'])
    spec=json.loads(spec_raw)
    scope_raw,scope_ref=immutable(HEAD,source_path+'/source-scope.json')
    scope=json.loads(scope_raw)
    expected_inputs=spec['inputs']
    assert scope['profile']==name and scope['originPackage']==origin
    assert len(expected_inputs)==count and scope['selectedLiteralLocalInputs']==expected_inputs
    assert groups[origin]['aportsCommitDeclared']==profile['aportsRevision']
    assert groups[origin]['exactRecipe']['sha256']==profile['recipeSHA256']
    original_rows={r['filename']:r for r in groups[origin]['literalChecksumRows']}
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
    review_raw,review_id=inspect_text(outer/'independent-source-review.json',{'bytes':36702,'sha256':PEER_SHA})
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
        assert actual['origin']==origin and actual['filename']==event['filename']==filename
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
        assert req['number']==number and req['origin']==origin and req['method']=='GET'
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
        row_id=(origin,filename,old['declaredSHA512'])
        assert row_id in selected_prior and row_id not in all_ids and row_id not in prior_ids
        all_ids.add(row_id)
        ledger_rows.append({'originPackage':origin,'profile':name,'aportsRevision':profile['aportsRevision'],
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
    assert sorted((r['filename'],r['sha512']) for r in scope['excludedAppendedUpstreamPatches'])==sorted(
        (r['filename'],r['declaredSHA512']) for r in scope['excludedDeclaredInputs']
        if r['classification']=='APPENDED_UPSTREAM_PATCH')
    this_profile_keys={(origin,r['filename'],r['expectedSHA512FromExactRecipe']) for r in expected_inputs}
    deferred=set()
    for row in scope['deferredFixedInputsInOtherProfile']:
        assert origin=='gcc' and row['originPackage']=='gcc'
        assert row['classification']=='DEFERRED_TO_OTHER_FIXED_PROFILE' and row['requestedByThisProfile'] is False
        key=(origin,row['filename'],row['declaredSHA512'])
        assert key in selected_prior and key not in this_profile_keys and key not in deferred
        assert original_rows[row['filename']]['declaredSHA512']==row['declaredSHA512']
        deferred.add(key)
    deferred_by_profile[name]=deferred
    for row in scope['excludedDeclaredInputs']:
        assert row['filename'] in original_rows and original_rows[row['filename']]['declaredSHA512']==row['declaredSHA512']
        assert original_rows[row['filename']]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        excluded_id=(origin,row['filename'],row['declaredSHA512'])
        assert excluded_id not in prior_ids and excluded_id not in selected_prior and excluded_id not in all_ids
        assert row['referencedCustodyEstablished'] is False and row['archivePayloadOpened'] is False and row['requestPrepared'] is False
        assert row['sourceTokenExpansionPerformed'] is False
        assert row['classification'] in ('ARCHIVE_DECLARATION','APPENDED_UPSTREAM_PATCH')
        combined={'originPackage':origin,**row}
        if excluded_id in excluded_by_key:
            assert origin=='gcc' and row['filename']=='gcc-15.2.0.tar.xz'
            assert excluded_by_key[excluded_id]==combined
            gcc_duplicate_archive_rows+=1
        else:
            excluded_by_key[excluded_id]=combined
            excluded.append(combined)
    attempts.append({'profile':name,'originPackage':origin,'jobID':c['job'],'controllerCommit':HEAD,'summary':summary_id,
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
assert capture_payload_count==293 and len(ledger_rows)==len(all_ids)==53 and len(excluded)==15
gcc_first={(r['originPackage'],r['declaredFilename'],r['declaredSHA512']) for r in ledger_rows if r['profile']=='gcc-01'}
gcc_second={(r['originPackage'],r['declaredFilename'],r['declaredSHA512']) for r in ledger_rows if r['profile']=='gcc-02'}
assert len(gcc_first)==30 and len(gcc_second)==15 and not gcc_first.intersection(gcc_second)
assert deferred_by_profile['gcc-01']==gcc_second and deferred_by_profile['gcc-02']==gcc_first
assert all(not v for k,v in deferred_by_profile.items() if k not in ('gcc-01','gcc-02'))
assert gcc_duplicate_archive_rows==1
assert all_ids==selected_prior
assert excluded==batch['excludedDeclaredInputs']
assert len({(r['originPackage'],r['filename'],r['declaredSHA512']) for r in excluded})==15
assert {kind:sum(r['classification']==kind for r in excluded) for kind in ('ARCHIVE_DECLARATION','APPENDED_UPSTREAM_PATCH')}=={'ARCHIVE_DECLARATION':6,'APPENDED_UPSTREAM_PATCH':9}
assert len(prior_ids|all_ids)==201 and len(original_ids.keys()-(prior_ids|all_ids))==65
assert sum(a['decodedBytes'] for a in attempts)==EXPECTED_TOTAL_DECODED_BYTES
assert sum(a['rawResponseBytes'] for a in attempts)==EXPECTED_TOTAL_RESPONSE_BYTES
for previous,current in zip(attempts,attempts[1:]):
    assert datetime.datetime.fromisoformat(previous['outerFinishedUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
    assert datetime.datetime.fromisoformat(previous['savedRootCloseoutUTC'])<=datetime.datetime.fromisoformat(current['outerStartedUTC'])
assert len(pending)==328 and len(references)==28
assert len({str(dst.relative_to(DEST)) for _,dst,_ in pending})==328

# All saved-record bindings passed before the additive result paths are created.
PRIVATE.mkdir(mode=0o700,exist_ok=False)
DEST.mkdir(parents=True,exist_ok=False)
for src,dst,ident in pending:
    copy_text(src,dst,ident)
private_custody={'schema':1,'scope':'Only explicitly read original capture/outer text; no directory-wide, process or archive custody claim.',
 'files':sorted(private_files.values(),key=lambda r:r['path']),
 'manifestPayloadsVerified':293,'publicRawTextCopies':328,'canonicalPayloadReferences':28,
 'permissionsChanged':False,'originalSourceFilesChanged':False,'archivePayloadOperations':0,
 'liveProcessOrJobQueries':0,'requestOrCollectorReplays':0}
write_json(PRIVATE/'private-custody.json',private_custody)
custody_id=identity(PRIVATE/'private-custody.json')
ledger={'schema':1,'type':'fifty_three_additive_original_local_source_custody_rows',
 'originalSourceLedger':original_ref,'precedingAdditiveDelta':prior_ref,'priorSnapshotModified':False,
 'literalChecksumRowAccountingOnly':{'originalFrozenWithReferencedCustody':76,'withReferencedCustodyBefore':148,
  'withReferencedCustodyAfter':201,'withoutReferencedCustodyBefore':118,'withoutReferencedCustodyAfter':65,
  'total':266,'archiveFilenameHintsWithoutCustodyBefore':32,'archiveFilenameHintsWithoutCustodyAfter':32},
 'newDistinctRows':53,'originalUnresolvedRowsMatchedExactly':True,'rows':ledger_rows,
 'previousFullCustodyBinding':cumulative_ref,
 'excludedDeclaredInputs':excluded,'excludedDeclaredInputCount':15,'excludedCounts':{'archives':6,'appendedUpstreamPatches':9},
 'declaredRecipeRowCoverageAfterThisLocalInputCustody':{
   origin:{'total':len(groups[origin]['literalChecksumRows']),
    'withReferencedCustody':sum(key[0]==origin for key in prior_ids|all_ids),
    'uncollectedDeclaredInputs':sum(key[0]==origin for key in original_ids.keys()-(prior_ids|all_ids))}
   for origin in ('ada','bash','gcc','git','openssl','zstd')},
 'gccProfileMapping':{'originalOrigin':'gcc','firstProfile':'gcc-01','secondProfile':'gcc-02',
  'actualCounts':[30,15],'distinctUnionCount':45,'overlapCount':0,
  'eachFrozenDeferredSetEqualsOtherActualProfile':True,'sharedExcludedArchiveCountedOnce':True},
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
 'allSevenTerminalHandoffsRequiredBeforeReader':True})
history_raw,history_ref=immutable(PRIOR,'docs/runtime/linux/baselayout-icu-node-local-results-20261209/analysis/schema-reading-observation.json')
source_history_raw,source_history_ref=immutable(HEAD,SOURCE_PREFIX+'/preparation.json','2affbcb9d85fde4e7ecb8ba3e65cf470778534d818af47f2c03ad1e2554cd826')
source_history=json.loads(source_history_raw)
source_history_refs=[]
for filename,expected in [
 ('authoring-history-reference.json','fd9c2c4c5867295b53aab4b9a7b3b1cce66e12f49a547472f14d82378837e3b4'),
 ('prior-authoring-history-reference.json','6d26f8ca1b177039ecc83679b80aeb5ed0860dfbd6a1acf7371a8f9ca3200574')]:
    raw,ref=immutable(HEAD,SOURCE_PREFIX+'/'+filename,expected)
    source_history_refs.append(ref)
assert source_history['currentAuthorAttempt']==1
assert source_history['previousFailureReattributedToCurrentAttempt'] is False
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
  'sourceAuthoringHistoryPreservedByReference':{'preparation':source_history_ref,'references':source_history_refs,
    'currentAuthorAttempt':1,'localGeneratorDelimiterFailureWasNotACollectorAttempt':True,
    'priorMetadataFailuresReattributedToCurrentCollection':False,
    'sourceFreezeFormattingDisposition':{'path':'/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81/freeze-formatting-disposition.json',
     'bytes':5679,'sha256':'e6efa9e85d518c5594f6b5c54155330699fcc278ab45a8b1977dd56a3d753de1',
     'meaning':'Preserved unified-diff blank-context formatting warning; no source or collector change'}},
  'sourceAdaptationHistory':{'phase':'Local authoring only, before any result-reader execution or result writes',
    'sourceAuthoringFailureCount':2,'initialExactStringAssertionFailed':True,'cause':'Two authoring anchors assumed two leading spaces in one-space-indented dictionary fields',
    'correction':'Use the exact retained keys and anchored block boundaries independent of leading whitespace',
    'collectorOrRequestReplay':False,'resultReaderReplayedForThisCorrection':False},
  'gccOriginalOriginSeparateFromProfile':True,'duplicateGCCArchiveExclusionCountedOnce':True,
'historicalReaderOrAuthorFailureReattributedToActualCollection':False,
 'liveProcessQueryPerformed':False,'collectorOrOperationReplayed':False})
write_json(analysis/'retention-method.json',{'schema':1,
 'originalUnit6Closeout':{'gitCommit':'e18bc0373c4f4316cf3165fa585e91613e584f52',
  'path':'docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/dispatch/closeout-reader.py',
  'sha256':'26915ae8f4b6affdbce9caef615740bf095c5dd275111ffc482eb304049ffcbd'},
 'previousExecutedCloseout':{'gitCommit':PRIOR,'path':'docs/runtime/linux/baselayout-icu-node-local-results-20261209/analysis/retain-result-text.py',
  'bytes':40973,'sha256':'83d7482340641818b6e91d9c835c44c427f2ec5adea8574fa139fca3448cf0ae'},
 'unchangedOriginalHelpers':['sha','git','text_bytes','identity','write_json','copy_text','immutable','inspect_text','saved_json','reference_payload'],
 'adaptation':'The same saved manifest/JSONL/source/dispatch/terminal/closeout reader applied to seven fixed profiles and53 rows against the complete prior148. GCC profiles remain distinct from original gcc origin; complementary30/15 sets reconcile and the shared archive exclusion is counted once. Six archives and nine Bash appended patches use frozen categories; no source expansion or reclassification.',
 'originalCollectorImportedOrExecuted':False,'sourceBodyEvaluation':False,
 'archiveReadsOrParses':0,'liveProcessOrJobQueries':0,'requests':0,'tests':0,
 'capturedTextIdentityRecomputedForCustody':True,'rawAPIBase64DecodeReplayed':False})
copy_text(Path(__file__),analysis/'retain-result-text.py')
write_json(DEST/'copy-map.json',{'schema':1,'copies':sorted(copied,key=lambda r:r['path']),
 'scope':'Exact saved text copies only; canonical source/spec/outer/peer references remain separate.'})
closure={'schema':1,'status':'ALL_FIFTY_THREE_EXACT_ORIGINAL_LOCAL_INPUT_RECORDS_BOUND',
 'sourceCommit':HEAD,'sourceBatch':batch_ref,'canonicalRootCommit':CANONICAL,
 'rootAuthorization':auth_ref,'sourceReview':peer_ref,
 'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'attempts':attempts,'savedSerialOrderVerified':True,'allSevenSavedRootCloseoutsBound':True,
 'originalCaptureManifestPayloadsVerified':293,'newDistinctLiteralRows':53,
 'decodedOriginalSourceTextBytes':EXPECTED_TOTAL_DECODED_BYTES,'rawAPIResponseBytes':EXPECTED_TOTAL_RESPONSE_BYTES,
 'publicRawTextCopies':328,'canonicalPayloadReferences':28,
 'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'sourceHeadersNoticesAndAttribution':'All53 original decoded text files retained byte-for-byte with original API bodies/authentication records; no semantic or security-behavior analysis.',
 'cleanupScope':'Original normal leader reap and root saved later numeric PID absence/tmp-empty records only; no live query or arbitrary descendant/host clearance.',
 'rootOwnsReplicationAndPublication':True,'sourceShellEvaluated':False,'sourcePatchesApplied':False,
 'securityBehaviorOrReproducerExecuted':False,'archiveOperations':0,'packageOrNativeExecutions':0,
 'signatureVerifications':0,'testsExecuted':0,'collectorOrJobReplays':0,
 'G0Approved':False,'productAcceptance':False,'distributionAllowed':False,
 'legalClearance':False,'securityClearance':False,'completeCorrespondingSource':False,
 'sourceToBinaryCorrespondenceEstablished':False}
write_json(DEST/'closure.json',closure)
(DEST/'README.md').write_text(f"""# Fifty-three original local inputs — retained actual records

The seven saved root-dispatched outcomes authenticated ada1, bash3, GCC30, GCC15, git2, openssl1 and zstd1, in that fixed serial order. All53 saved HTTP200 responses and their original API/ref/path/content/Git-blob/recipe-SHA512 records are bound. Totals are {EXPECTED_TOTAL_DECODED_BYTES} decoded-source bytes and {EXPECTED_TOTAL_RESPONSE_BYTES} raw API-response bytes. These are source-custody measurements, not runtime benchmarks.

The original saved-record reader was adapted after root ALL_DONE. It repeats no collector, request, signature, job retrieval, process observation, archive operation, source execution or test. Executed controller {HEAD} remains unchanged. All293 capture payloads match;328 original raw text files are retained byte-for-byte. Twenty-eight collector/specification/outer/review payloads reference canonical identities without recopying those payloads, including root intake {CANONICAL}. Source-only NOT_RUN records remain immutable.

Each JSONL stream is checked against all progress records and its final summary. Original20-second request,570-second work plus30-second closure,600-second outer and660-second Sentinel bounds remain distinct. Every predecessor saved root closeout precedes its successor start. Saved cleanup establishes normal leader reap, one later numeric PID absence and empty owned temporary directories only; it makes no arbitrary descendant or host-clearance claim. Raw JSON is copied as bytes, preserving numeric text exactly.

Both GCC profiles identify original origin gcc. Their30/15 sets are disjoint and each frozen complementary set equals the other actual profile. The shared excluded GCC archive is counted once. The53 original checksum identities are distinct from the complete148-row prior set. This local mapping derives201 of266 referenced rows, leaving65 unresolved; root acceptance remains pending independent result review and intake. The original frozen ledger stays76 and separate32 archive hints stay unchanged.

Fifteen exclusions within these six origins remain explicit: six source archives and nine Bash appended patches. None is requested or credited here. No recipe expression, append loop or source token is evaluated. Raw source headers, notices and attribution remain byte-exact; no patch is applied or inspected for security behavior. Authoring and reader metadata failures retain their original attribution, separate from successful collection records.

This is source custody only. It establishes no complete corresponding source, notice completeness, target-selected build obligation, source-to-binary correspondence, product/device acceptance, legal/security clearance or distribution permission. All such gates remain false.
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
git('commit','-m','docs(runtime): retain 53 exact original local source inputs')
result_head=git('rev-parse','HEAD').decode().strip()
assert git('rev-parse','HEAD^').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
result={'head':result_head,'parent':HEAD,'clean':True,'prefix':PREFIX,'fileCount':len(paths),
 'manifest':identity(DEST/'manifest.json'),'closure':identity(DEST/'closure.json'),
 'ledgerDelta':identity(DEST/'ledger-delta.json'),'privateCustody':{'path':str(PRIVATE/'private-custody.json'),**custody_id},
 'rawTextFiles':328,'canonicalReferences':28,'capturedManifestPayloadsVerified':293,'newDistinctRows':53,
 'literalCoverageBefore':148,'literalCoverageAfter':201,'totalLiteralRows':266,'missing':65,
 'decodedBytes':EXPECTED_TOTAL_DECODED_BYTES,'responseBytes':EXPECTED_TOTAL_RESPONSE_BYTES,'sourceUnchanged':True,
 'requestsOrCollectorOrJobOrProcessReplays':0,'archivePayloadOperations':0,'tests':0}
write_json(PRIVATE/'freeze.json',result)
print(json.dumps(result,sort_keys=True))
