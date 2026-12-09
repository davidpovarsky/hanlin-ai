#!/usr/bin/env python3
"""Prepare exact original UNIT6 outers by string identities only; never invokes a collector."""
import ast
import datetime
import difflib
import hashlib
import json
from pathlib import Path
import subprocess

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='a69f2a2c34c51d64daaf2e19266d7e105434c39c'
PREFIX='docs/runtime/linux/npm-pip-local-source-20261209'
BASE_REF='e18bc0373c4f4316cf3165fa585e91613e584f52'
BASE_PATH='docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/dispatch/dispatch.py'
BASE_SHA='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
PREPARATION=Path('/Users/m1/builds/hanlin-linux-npm-pip-local-outer-preparation-ff770f81')
REVIEW_TARGET=Path('/Users/m1/builds/hanlin-linux-npm-pip-local-source-review-ff770f81/closed/npm-pip-local-source-review.json')
REVIEW_SHA='616b9402d8d5cdccd2c12d7a09cfb6f27de256092e5ef10f59b343042dbd87da'
REVIEW_BYTES=17015

def git(*args):
    return subprocess.check_output(['git',*args],cwd=WORK,timeout=10)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def enc(value):
    return (json.dumps(value,indent=2,sort_keys=True)+'\n').encode()

def once(text,old,new):
    assert text.count(old)==1,(old,text.count(old))
    return text.replace(old,new)

def normalized(text):
    tree=ast.parse(text)
    for node in ast.walk(tree):
        if isinstance(node,ast.Constant) and isinstance(node.value,str):
            node.value='<string literal>'
    return ast.dump(tree,include_attributes=False)

assert REVIEW_TARGET.is_absolute() and len(REVIEW_SHA)==64 and set(REVIEW_SHA)<=set('0123456789abcdef') and REVIEW_BYTES>0
assert git('rev-parse','HEAD').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
raw=git('show',BASE_REF+':'+BASE_PATH)
assert len(raw)==4117 and sha(raw)==BASE_SHA
baseline=raw.decode()
plan_raw=git('show',HEAD+':'+PREFIX+'/batch-plan.json')
assert sha(plan_raw)=='20045109fca21f5f5f15c6a7afc10307e0d4d697c5cb6abe48538e00cb9035a4'
plan=json.loads(plan_raw)
assert [r['profile'] for r in plan['profilesInRootDecisionOrder']]==['npm','py3-pip']
manifest_raw=git('show',HEAD+':'+PREFIX+'/manifest.json')
assert sha(manifest_raw)=='cfcc17793b632c1dfdeb509d2ad13b5f02fe12996824806f05a2b6b08ead2574'
source_manifest={row['path']:row for row in json.loads(manifest_raw)['files']}
assert not PREPARATION.exists()
files={};rows=[]
for row in plan['profilesInRootDecisionOrder']:
    origin=row['profile']
    assert source_manifest[origin+'/collect_support.py']['sha256']==row['collectorSHA256']
    assert source_manifest[origin+'/specification.json']['sha256']==row['specificationSHA256']
    assert source_manifest[origin+'/plan.json']['sha256']==row['planSHA256']
    for filename,digest in [('collect_support.py',row['collectorSHA256']),('specification.json',row['specificationSHA256']),('plan.json',row['planSHA256'])]:
        payload=git('show',HEAD+':'+PREFIX+'/'+origin+'/'+filename)
        assert len(payload)==source_manifest[origin+'/'+filename]['bytes'] and sha(payload)==digest
    plan_binding={'gitCommit':HEAD,'path':PREFIX+'/'+origin+'/plan.json','sha256':row['planSHA256'],
        'bytes':source_manifest[origin+'/plan.json']['bytes'],
        'bindingScope':'Immutable reviewed plan and preparation map; unchanged original outer directly guards HEAD/source/spec/review.'}
    text=baseline
    replacements=[
      ("source=work/'docs/runtime/linux/musl-local-inputs-unit6-20261208/collect_support.py'",
       "source=work/"+repr(PREFIX+'/'+origin+'/collect_support.py')),
      ("review=source.parent/'source-review/closed/musl-unit6-source-review.json'",
       "review=source.parent/"+repr(str(REVIEW_TARGET))),
      ("expectedHead='8d0ae363524dfd3f16233b7bad224a4143b963a6'","expectedHead="+repr(HEAD)),
      ("expectedSource='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'",
       "expectedSource="+repr(row['collectorSHA256'])),
      ("expectedSpec='44ef15c95cc84c0838e826d0b79d42b9833fc5e7bf24fe92d40a50acc3442da6'",
       "expectedSpec="+repr(row['specificationSHA256'])),
      ("expectedReview='9fea47dde542b3e277afba9cbd9bfcfe41de3712dd3e163f97feaa80a4188b5e'",
       "expectedReview="+repr(REVIEW_SHA)),
      ("out=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-ff770f81-r1')",
       "out=pathlib.Path("+repr(row['outputRoot'])+")"),
      ("outer=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-unit6-dispatch-ff770f81')",
       "outer=pathlib.Path("+repr(row['outerRoot'])+")"),
      ("UNIT6 original musl local-input source custody","Original "+origin+" local-input source custody"),
      ("'UNIT6_MUSL_ORIGINAL_LOCAL_INPUTS'",repr('ORIGINAL_'+origin.upper()+'_LOCAL_INPUTS_PROFILE'))]
    for old,new in replacements:
        text=once(text,old,new)
    assert normalized(text)==normalized(baseline)
    old_nodes=list(ast.walk(ast.parse(baseline)));new_nodes=list(ast.walk(ast.parse(text)))
    assert len(old_nodes)==len(new_nodes)
    differences=[]
    for old,new in zip(old_nodes,new_nodes):
        if isinstance(old,ast.Constant) and old.value!=new.value:
            assert isinstance(old.value,str) and isinstance(new.value,str)
            differences.append({'line':old.lineno,'before':old.value,'after':new.value})
    assert len(differences)==10
    # An absolute RHS retains the original pathlib division AST while resolving
    # directly to the external root-supplied review file, outside frozen Git.
    assert Path(str(WORK/PREFIX/origin))/str(REVIEW_TARGET)==REVIEW_TARGET
    payload=text.encode()
    filename=origin+'-dispatch.py'
    files[filename]=payload
    delta=''.join(difflib.unified_diff(baseline.splitlines(keepends=True),text.splitlines(keepends=True),
       fromfile=BASE_REF+':'+BASE_PATH,tofile=filename)).encode()
    files[origin+'-dispatch-delta.patch']=delta
    proof={'schema':1,'profile':origin,'controlASTUnchangedAfterStringLiteralNormalization':True,
      'baseline':{'gitCommit':BASE_REF,'path':BASE_PATH,'bytes':len(raw),'sha256':BASE_SHA},
      'originalOuterByteIdentityChangesOnly':True,'changedStringLiterals':differences,
      'sourceCommit':HEAD,'sourceSHA256':row['collectorSHA256'],'specSHA256':row['specificationSHA256'],
      'plan':plan_binding,
      'sourcePath':str(WORK/PREFIX/origin/'collect_support.py'),
      'specPath':str(WORK/PREFIX/origin/'specification.json'),
      'review':{'path':str(REVIEW_TARGET),'bytes':REVIEW_BYTES,'sha256':REVIEW_SHA,
       'placementOwner':'/root','placedByThisPreparation':False,
       'gate':'Root owns the supplied exact review file and verifies it before dispatch; the unchanged original hash assertion rejects a missing or mismatched file.'},
      'reviewPathExpression':'Original source.parent / absolute review string; pathlib absolute RHS selects the external private path.',
      'outputRoot':row['outputRoot'],'outerRoot':row['outerRoot'],
      'collectorOrOuterInvoked':False,'hostCapacityPreflightPerformed':False,
      'activeOutputOrOuterDirectoryCreated':False,'requests':0,'tests':0,'archivePayloadOperations':0}
    files[origin+'-identity-proof.json']=enc(proof)
    rows.append({'profile':origin,'path':str(PREPARATION/filename),'bytes':len(payload),'sha256':sha(payload),
      'deltaSHA256':sha(delta),'proofSHA256':sha(files[origin+'-identity-proof.json']),'plan':plan_binding,
      'sourceCommit':HEAD,'sourceSHA256':row['collectorSHA256'],'specSHA256':row['specificationSHA256'],
      'outputRoot':row['outputRoot'],'outerRoot':row['outerRoot']})
files['original-unit6-dispatch.py.txt']=raw
files['prepare_outers.py']=Path(__file__).read_bytes()
files['preparation.json']=enc({'schema':1,'status':'PREPARED_NOT_DISPATCHED',
 'preparedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'expectedCleanControllerCommit':HEAD,
 'expectedCleanControllerCommitMeaning':'Exact future expected clean source HEAD; actual operation remains NOT_RUN.',
 'sourceManifestSHA256':sha(manifest_raw),'batchPlanSHA256':sha(plan_raw),
 'originalOuterSHA256':BASE_SHA,'profiles':rows,
 'reviewTarget':str(REVIEW_TARGET),'reviewSHA256':REVIEW_SHA,'reviewBytes':REVIEW_BYTES,
 'reviewFileSuppliedByRoot':True,'reviewExistenceAndHashGateOwner':'/root','reviewCopyPerformed':False,
 'fixedOrder':['npm','py3-pip'],'serialStopOnFirstNonAcceptingOrUnknown':True,
 'maximumRequestsIfAllPredecessorsPass':3,'newBatchRunnerOrDispatcher':False,
 'originalChildDeadlineSeconds':600,'originalTerminationGraceSeconds':10,'originalKillGraceSeconds':5,
 'originalCredentialFreeEnvironmentAndNice19Unchanged':True,
 'profileWorkSeconds':570,'profileCloseoutSeconds':30,'profileRequestSeconds':20,
 'proposedSentinelSubmissionTimeoutSeconds':660,
 'ownedStoragePerProfileBytes':67108864,'batchOwnedPlusMarginBytes':201326592,
 'capacityObservedHere':False,'rootAloneDispatches':True,
 'sourceFilesWritten':False,'collectorImportsOrExecutions':0,'networkRequests':0,
 'testsExecuted':0,'archivePayloadOperations':0})
files['README.md']=('''# Exact original outers for three npm/pip local inputs

These two scripts preserve the original UNIT6 outer control AST, imports, credential-free child environment, nice19 launch, 600-second child wait and original 10/5-second termination grace. Exactly ten fixed string literals per copy bind the reviewed collector, specification, new attributed review, private paths and labels. The source worktree remains clean and frozen at a69f2a2c34c51d64daaf2e19266d7e105434c39c.

The new attributed review path, bytes and SHA256 are recorded exactly in preparation.json and each identity proof. Root supplies the private review location and owns its final existence/hash guard. No review is copied or fabricated by this preparation. The absolute right operand of the original pathlib division resolves to that external review without changing the control AST.

Both collector/specification/plan Git blobs are verified against the frozen source manifest. Plans are bound in the preparation maps and source review; the unchanged original outer directly checks HEAD, collector, specification and review. No separate runtime plan-checking mechanism is added or claimed.

Only private preparation files are written. No active output or outer directory is created, no collector/outer is imported or executed, and no process/job query, host-capacity, network, archive, test or native operation occurs. All previous source and result freezes remain unchanged.

Root decides each exact original outer in fixed npm then py3-pip order, with two and one original API requests respectively. The first nonaccepting or unknown outcome stops the sequence. Original per-profile limits remain 570 seconds work plus 30 closure, 20 seconds per request and 64 MiB owned storage. The proposed serial envelope is 128 MiB outputs plus the original 64 MiB margin. Sentinel submission may retain the separately declared 660-second margin; it does not change the original 600-second outer. No batch runner, retry or alternate source is introduced. Actual collection remains NOT_RUN; source preparation grants no product or distribution acceptance.
''').encode()
manifest={'schema':1,'purpose':'Two prepared exact original outers, identity-only changes, actual NOT_RUN',
 'files':[{'path':name,'bytes':len(b),'sha256':sha(b)} for name,b in sorted(files.items())],
 'expectedCleanSourceCommit':HEAD,'reviewFileIsAnExternalRootPrerequisite':str(REVIEW_TARGET)}
files['manifest.json']=enc(manifest)
PREPARATION.mkdir(mode=0o700,exist_ok=False)
for name,payload in files.items():
    with (PREPARATION/name).open('xb') as stream:stream.write(payload)
assert git('rev-parse','HEAD').decode().strip()==HEAD
assert not git('status','--porcelain=v1','--untracked-files=all').strip()
print(json.dumps({'status':'PREPARED_NOT_DISPATCHED','directory':str(PREPARATION),
 'fileCount':len(files),'sourceCommit':HEAD,'profiles':rows,
 'manifest':{'bytes':len(files['manifest.json']),'sha256':sha(files['manifest.json'])},
 'preparation':{'bytes':len(files['preparation.json']),'sha256':sha(files['preparation.json'])},
 'reviewTarget':str(REVIEW_TARGET),'reviewSHA256':REVIEW_SHA,'reviewBytes':REVIEW_BYTES,
 'remainingRootGates':'Fresh capacity and authorization plus the unchanged original HEAD/source/spec/review/output guards; no execution delegated.',
 'sourceHeadCleanBeforeAndAfter':True,
 'sourceWritten':False,'collectorExecuted':False,'hostPreflight':False,'networkRequests':0,'tests':0},sort_keys=True))
