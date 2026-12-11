#!/usr/bin/env python3
"""Static saved-source/spec comparisons; no reviewed-source import or execution."""
from pathlib import Path
import ast
import copy
import datetime
import difflib
import hashlib
import json

HERE=Path(__file__).resolve().parent
ROOT=HERE.parent


def sha(b):return hashlib.sha256(b).hexdigest()


def saved(p):
    r=json.loads(p.read_text())['toolResult']
    assert r['returncode']==0
    return json.loads(r['output'])


inventory=saved(HERE/'frozen-source-inventory-spec-and-docs.json')
current=saved(HERE/'frozen-controller-and-unchanged-identities.json')
scope=saved(HERE/'full-commit-scope-and-preparation-identity.json')
old_record=saved(ROOT/'simulator-0804-r3-source-observations/frozen-source-slice-1.json')['files'][0]
old_spec_record=saved(ROOT/'simulator-0804-r3-source-observations/frozen-source-slice-2.json')['files'][0]
old=old_record['text'];new=current['controller']['text']
assert sha(old.encode())=='7ff3983fc51390488b47846e11f32d4ab5b3cae2ff992328067f8ff77b3d1128'
assert sha(new.encode())=='caef5811bfe5e53701f5f2f246b80d6e038d5d0ebff16446d48e52d7634a9db8'
assert inventory['head']==inventory['commit']==current['commit']==scope['commit']=='a47de6b69c79f71b592ea8a8fe9b34d2ad4aa14a'
assert inventory['status']=='?? .storage-pin\n'
assert len(scope['changed'])==7 and scope['totalChangedBytes']==74483
assert len(inventory['files'])==6 and all(x['matchesFrozenBlob'] for x in inventory['files'])
file_index={x['path']:x for x in scope['changed']}
texts={x['path']:x['text'] for x in inventory['textsExceptController']}
texts.update({x['path']:x['text'] for x in scope['additionalChangedText']})
texts[current['controller']['path']]=new
assert set(texts)==set(file_index)
for p,text in texts.items():
    assert len(text.encode())==file_index[p]['bytes'] and sha(text.encode())==file_index[p]['sha256']
prefix='docs/runtime/linux/simulator-0804-r4-source-20261208/'
spec_path='Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch-specification-r4.json'
spec=json.loads(texts[spec_path]);old_spec=json.loads(old_spec_record['text'])
assert sha(texts[spec_path].encode())=='9db808f2270e692b4548545a8ce78fd0eb10203f10756075c85e47d25190e3f9'
qual=json.loads(texts[prefix+'source-qualification.json'])
manifest=json.loads(texts[prefix+'manifest.json'])
assert len(manifest['entries'])==3
for row in manifest['entries']:
    assert all(row[k]==file_index[prefix+row['path']][k] for k in ['bytes','sha256'])
actual_diff=''.join(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile='R3/dispatch.py',tofile='R4/dispatch.py'))
assert actual_diff==texts[prefix+'dispatcher-r3-to-r4.diff']

replacements=[
 ('WORKSPACE = "/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r3"','WORKSPACE = "/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r4"'),
 ('spec.get("schema") == 3','spec.get("schema") == 4'),
 ('"root-owned-original-simulator-0804-r3-dispatch"','"root-owned-original-simulator-0804-r4-dispatch"'),
 ('spec.get("attempt") == 3','spec.get("attempt") == 4'),
 ('"readiness_seconds": 120','"readiness_seconds": 240'),
 ('Both R3 argv','Both R4 argv'),
 ('"exact R3 resolver/test argv differs"','"exact R4 resolver/test argv differs"'),
 ('"package_revision": REVISION, "attempt": 3','"package_revision": REVISION, "attempt": 4'),
 ('"simulator-readiness", 120)','"simulator-readiness", 240)')]
expected=old
for before,after in replacements:
    assert expected.count(before)==1
    expected=expected.replace(before,after)
assert expected==new


def defs(text):
    tree=ast.parse(text)
    found={}
    for node in tree.body:
        if isinstance(node,(ast.FunctionDef,ast.AsyncFunctionDef)):found[node.name]=node
        elif isinstance(node,ast.ClassDef):
            for child in node.body:
                if isinstance(child,(ast.FunctionDef,ast.AsyncFunctionDef)):found[node.name+'.'+child.name]=child
    return tree,found


ot,od=defs(old);nt,nd=defs(new)
dump=lambda x:ast.dump(x,include_attributes=False)
assert set(od)==set(nd) and len(od)==29
changed=sorted(k for k in od if dump(od[k])!=dump(nd[k]))
unchanged=sorted(set(od)-set(changed))
assert changed==['Operation.__init__','Operation.create_and_boot','validate_source']
assert len(unchanged)==qual['unchangedFunctionCount']==26
assert [k.split('.')[-1] for k in sorted(changed,key=lambda k:k.split('.')[-1])]==sorted(qual['changedFunctionASTs'])
assert sorted(k.split('.')[-1] for k in unchanged)==qual['unchangedFunctionASTs']
for old_tree,new_tree in [(ot,nt)]:
    assert [dump(n) for n in old_tree.body if isinstance(n,(ast.Import,ast.ImportFrom))]==[dump(n) for n in new_tree.body if isinstance(n,(ast.Import,ast.ImportFrom))]
new_boot=copy.deepcopy(nd['Operation.create_and_boot'])
calls=[n for n in ast.walk(new_boot) if isinstance(n,ast.Call) and isinstance(n.func,ast.Attribute) and n.func.attr=='guarded']
assert len(calls)==1 and len(calls[0].args)==3
assert isinstance(calls[0].args[1],ast.Constant) and calls[0].args[1].value=='simulator-readiness'
assert isinstance(calls[0].args[2],ast.Constant) and calls[0].args[2].value==240
calls[0].args[2].value=120
assert dump(new_boot)==dump(od['Operation.create_and_boot'])
guard_source=ast.get_source_segment(new,nd['Operation.guarded'])
assert 'min(seconds, max(0.1, self.deadline - time.monotonic()))' in guard_source
assert 'self.check_time()' in guard_source
assert dump(od['Operation.guarded'])==dump(nd['Operation.guarded'])
assert dump(od['Operation.run'])==dump(nd['Operation.run'])
assert dump(od['Operation.cleanup'])==dump(nd['Operation.cleanup'])
assert dump(od['Operation.stage'])==dump(nd['Operation.stage'])
assert spec['schema']==spec['attempt']==4
assert spec['purpose']=='root-owned-original-simulator-0804-r4-dispatch'
assert spec['workspace']=='/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r4'
assert spec['nativeExecutionStatus']=='NOT_RUN' and spec['sourcePreparationAloneAuthorizesExecution'] is False
assert spec['nativeDispatcher']=='root'
assert qual['actualR4Execution']==qual['actualR4Preflight']=='NOT_RUN'
delta={k:[old_spec['limits'][k],spec['limits'][k]] for k in spec['limits'] if spec['limits'][k]!=old_spec['limits'][k]}
assert delta==qual['limitsDelta']=={'readiness_seconds':[120,240]}
assert spec['limits']['active_seconds']==600 and spec['limits']['campaign_seconds']==650 and spec['limits']['cleanup_seconds']==45
assert spec['limits']['resolver_seconds']+spec['limits']['readiness_seconds']+spec['limits']['test_seconds']==660
for k in ['networkScope','packageRevision','preparationSpecificationSHA256','donorBareConfigurationSHA256','resourceReadmeSHA256','r2FailureAndDiagnosis','reviewCorrections']:
    assert spec[k]==old_spec[k]
for command in ['resolve','test']:
    assert spec['commands'][command]==[x.replace(old_spec['workspace'],spec['workspace']) for x in old_spec['commands'][command]]
assert '--disable-sandbox' not in spec['commands']['resolve'] and '/usr/bin/sandbox-exec' not in spec['commands']['resolve']
assert spec['networkScope']['originalSwiftPMManifestSandboxDisabled'] is False
assert spec['networkScope']['osEnforcedEndpointAllowlist'] is False
assert spec['networkScope']['skipUpdateIsOfflineEnforcement'] is False
source_path=current['controller']['path']
assert spec['sourceFiles'][source_path]==sha(new.encode())
for p,v in spec['sourceFiles'].items():
    if p!=source_path:assert v==old_spec['sourceFiles'][p]
assert len(current['unchangedIdentities'])==12 and all(x['unchangedOldNewWorking'] for x in current['unchangedIdentities'])
for row in current['unchangedIdentities']:
    if row['path'] in spec['sourceFiles']:assert row['sha256']==spec['sourceFiles'][row['path']]
assert scope['originalPreparationSpecification']['unchangedOldNewWorking']
assert scope['originalPreparationSpecification']['sha256']==spec['preparationSpecificationSHA256']
prior_review_bytes=(ROOT/'closed/simulator-0804-r3-source-review.json').read_bytes()
assert sha(prior_review_bytes)=='416f1be42b50d79c169b9be7a83ff598f4d84e19508a06cdf3e67c0643d0db28'
prior_result_bytes=(ROOT/'closed/simulator-0804-r3-result-review.json').read_bytes()
assert sha(prior_result_bytes)=='140108a5cce1a83fcce2b427821bdc5728f2bb8b6f0ad3f652423242d86a45f9'
prior_result=json.loads(prior_result_bytes)
assert spec['r3OutcomeAndReadiness']['outcomeCommit']==prior_result['frozenIdentity']['resultCommit']
assert spec['r3OutcomeAndReadiness']['outcomeSHA256']==prior_result['frozenIdentity']['outcome']['sha256']
assert spec['r3OutcomeAndReadiness']['underlyingMigrationCause']=='NOT_ESTABLISHED'
assert spec['r3OutcomeAndReadiness']['newR4Execution']=='NOT_RUN'

result={
 'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'FROZEN_R4_READINESS_ONLY_SOURCE_BINDINGS_CONSISTENT',
 'scope':'Saved source AST/text/spec comparisons only; no source imports, test controls, help, runtime, preflight or new cache/device observations.',
 'commit':inventory['commit'],'sourceSHA256':sha(new.encode()),'specSHA256':sha(texts[spec_path].encode()),
 'sourceFilesInCommit':7,'sourceBytesInCommit':74483,'workingSourceStatus':inventory['status'].splitlines(),
 'exactDeclaredNineTextSubstitutionsOnly':True,'rawDiffMatchesExactly':True,
 'changedFunctionASTs':changed,'unchangedFunctionASTs':unchanged,'unchangedFunctionCount':26,
 'unchangedASTSHA256':{k:sha(dump(nd[k]).encode()) for k in unchanged},
 'onlyBootOperationalASTDifference':{'guardedStem':'simulator-readiness','fromSeconds':120,'toSeconds':240,'normalizationEqualsOldAST':True},
 'limitsDelta':delta,'originalRemainingActiveDeadlineCapUnchanged':True,
 'stageCeilingSumSeconds':660,'governingActiveSeconds':600,'cleanupSeconds':45,'campaignSeconds':650,
 'stageCeilingsNotGuaranteedReservations':True,'resolverAndTestOnlyFreshWorkspaceRebound':True,
 'networkScopeAndAllPinsUnchanged':True,'sevenOtherConsumedSourcesUnchanged':True,
 'threeHistoricalDispatchSpecsAndBaselinePackageLockUnchanged':True,'originalPreparationSpecUnchanged':True,
 'unchangedIdentities':current['unchangedIdentities'],
 'priorR3OutcomeBindingMatchesAcceptedResultReview':True,
 'separateDiagnosisReferenceNotIndependentlyReexecutedOrExpanded':True,
 'underlyingCauseOrFutureSuccessClaimed':False,'actualR4':'NOT_RUN','actualR4Preflight':'NOT_RUN',
 'rootOnlyDispatcher':True,
 'reviewerOperations':{'sourceImport':0,'behavioralControl':0,'resolver':0,'native':0,'Simulator':0,'processProbe':0,'cacheProbe':0,'help':0,'request':0,'archive':0,'jobQuery':0,'preflight':0}
}
target=HERE/'derived-r4-source-bindings.json'
with target.open('xb') as f:f.write((json.dumps(result,sort_keys=True,indent=2)+'\n').encode())
print(json.dumps({'path':str(target),'bytes':target.stat().st_size,'sha256':sha(target.read_bytes()),'status':result['status']}))
