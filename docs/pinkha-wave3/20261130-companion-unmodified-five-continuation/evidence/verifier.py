"""Whole source/inverse qualification only; no imports of candidate controls."""
import ast
import copy
import difflib
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
OUT = ROOT / 'evidence'
OUT.mkdir(exist_ok=True)
PARENT = '4f1be30b4ee52e1d7836eea87464cf082382a4bf'
TREE = 'f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf'
REPOSITORY = 'davidpovarsky/hanlin-ai'
PATHS = {
    'controller.py':'Scripts/ProductSplit/sdk_mini_composition.py',
    'helper.py':'Scripts/Runtime/current_preparation_reuse.py',
    'spec.json':'Scripts/ProductSplit/sdk_mini_composition_inputs.json',
    'workflow.yml':'.github/workflows/validate-app-split.yml',
    'lifetime_reuse.py':'Scripts/Runtime/lifetime_unmodified_reuse.py',
    'observed_owner.py':'Scripts/ProductSplit/query_isolation_route_observed.py',
    'monitor.py':'Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py',
}
BEFORE_PINS = {
    'controller.py':'345c88dbbe52d5655d9f165c34b5ab458b956b4d',
    'helper.py':'b2dae74212c8e0e6d5970afee166dcf1b920edcb',
    'spec.json':'c12d720103449bb5335e746a6f1a2f8029bd8c03',
    'workflow.yml':'0d6e029505e4ae046e330ecb40512cc9f1719555',
}

def ident(raw):
    return {'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest(),
            'gitBlob':hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()}

def dump(value):
    return (json.dumps(value,ensure_ascii=False,indent=2)+'\n').encode()

def save(name,value):
    raw=value if isinstance(value,bytes) else dump(value)
    (OUT/name).write_bytes(raw)
    return {'file':name,**ident(raw)}

before={name:(ROOT/'before'/name).read_bytes() for name in BEFORE_PINS}
after={name:(ROOT/'after'/name).read_bytes() for name in PATHS}
for name,pin in BEFORE_PINS.items():
    assert ident(before[name])['gitBlob']==pin
published=json.loads((ROOT/'primary-source-readbacks.json').read_text())
assert len(published['rows'])==7
for row in published['rows']:
    assert {k:row[k] for k in ('bytes','sha256','gitBlob')}==ident(after[row['name']])
    assert row['wholePrimaryReadback'] is True
assert ident(after['observed_owner.py'])['gitBlob']=='6916e1acc279338482a2366bc2d180cdd5f8d8c1'
assert ident(after['monitor.py'])['gitBlob']=='28abb17f585261d6f3a46c894ed588755e4d0d8f'
assert ident((ROOT/'before/owner.py').read_bytes())['gitBlob']=='1708c7e3116310ce46b2d2f20e66484f51bd19fa'

operations=json.loads((ROOT/'source-operations.json').read_text())
inverse=[]
for name,ops in operations.items():
    current=before[name]
    for op in ops:
        offset=op['byteOffset'];old=op['before'].encode();new=op['after'].encode()
        assert current[offset:offset+len(old)]==old
        current=current[:offset]+new+current[offset+len(old):]
    assert current==after[name]
    for op in reversed(ops):
        offset=op['byteOffset'];old=op['before'].encode();new=op['after'].encode()
        assert current[offset:offset+len(new)]==new
        current=current[:offset]+old+current[offset+len(new):]
    assert current==before[name]
    inverse.append({'path':PATHS[name],'mode':'100644','kind':'sequential-utf8-byte-splices',
                    'before':ident(before[name]),'after':ident(after[name]),'operations':ops,
                    'wholeForward':'PASS','wholeReverse':'PASS'})
assert sum(len(x) for x in operations.values())==41

old=json.loads(before['spec.json']);new=json.loads(after['spec.json'])
assert dump(old)==before['spec.json'] and dump(new)==after['spec.json']
json_ops=[]
def equal(a,b):
    return type(a) is type(b) and a==b
def changes(a,b,path=()):
    if equal(a,b):return
    if isinstance(a,dict) and isinstance(b,dict):
        assert [k for k in a if k in b]==[k for k in b if k in a]
        for key in a:
            if key not in b:json_ops.append({'op':'remove','path':list(path)+( [key]),'before':a[key],'index':list(a).index(key)})
            else:changes(a[key],b[key],path+(key,))
        for index,key in enumerate(b):
            if key not in a:json_ops.append({'op':'add','path':list(path)+[key],'after':b[key],'index':index})
    else:json_ops.append({'op':'replace','path':list(path),'before':a,'after':b})
changes(old,new)
def apply(value,ops,reverse=False):
    value=copy.deepcopy(value)
    for op in reversed(ops) if reverse else ops:
        parent=value
        for part in op['path'][:-1]:parent=parent[part]
        key=op['path'][-1];kind=op['op']
        if reverse:kind={'add':'remove','remove':'add','replace':'replace'}[kind]
        prev='after' if reverse else 'before';following='before' if reverse else 'after'
        if kind=='replace':
            assert equal(parent[key],op[prev]);parent[key]=copy.deepcopy(op[following])
        elif kind=='remove':
            assert equal(parent[key],op[prev]);del parent[key]
        else:
            assert key not in parent
            rows=list(parent.items());rows.insert(op['index'],(key,copy.deepcopy(op[following])))
            parent.clear();parent.update(rows)
    return value
assert dump(apply(old,json_ops))==after['spec.json']
assert dump(apply(new,json_ops,True))==before['spec.json']
inverse.append({'path':PATHS['spec.json'],'mode':'100644','kind':'typed-json-operations-preserving-parent-order',
                'before':ident(before['spec.json']),'after':ident(after['spec.json']),
                'serialization':'json.dumps(ensure_ascii=False,indent=2) + one LF',
                'operations':json_ops,'wholeForward':'PASS','wholeReverse':'PASS'})
for name in ('lifetime_reuse.py','observed_owner.py','monitor.py'):
    inverse.append({'path':PATHS[name],'mode':'100644','kind':'create-only-whole-file',
                    'beforeAbsent':True,'after':ident(after[name]),
                    'inverse':'Remove only this exact whole afterimage; never overwrite another body.'})
full_inverse=save('whole-source-inverse.json',{'schema':'hanlin-companion-whole-inverse-v1',
    'repository':REPOSITORY,'directParent':PARENT,'directParentTree':TREE,
    'modified':4,'added':3,'deleted':0,'sourceSplices':41,'typedJSONOperations':len(json_ops),'entries':inverse})

def functions(raw):
    text=raw.decode();lines=text.splitlines(keepends=True);result={}
    for node in ast.parse(raw).body:
        if isinstance(node,(ast.FunctionDef,ast.AsyncFunctionDef,ast.ClassDef)):
            first=min([node.lineno]+[n.lineno for n in getattr(node,'decorator_list',[])])
            result[node.name]=''.join(lines[first-1:node.end_lineno]).encode()
    return result
definitions={}
for name in ('controller.py','helper.py'):
    a=functions(before[name]);b=functions(after[name])
    retained=sorted(k for k in a if k in b and a[k]==b[k]);changed=sorted(k for k in a if k in b and a[k]!=b[k])
    added=sorted(set(b)-set(a));assert not set(a)-set(b)
    definitions[name]={'retainedWhole':retained,'changed':changed,'added':added,
        'retainedDefinitionSHA256':{k:hashlib.sha256(a[k]).hexdigest() for k in retained}}
assert definitions['controller.py']['changed']==['head_scope','load_inputs','main','paired','resolve_dependencies','restore_preparation']
assert definitions['controller.py']['added']==['observed_owner','reuse_lifetime','run_observed']
assert definitions['helper.py']['changed']==['compare_census','paired_export_origin','verify']
assert definitions['helper.py']['added']==['join_companion_preparation_source']
assert {'lifetime','lifetime_results','fixed_sources'}.issubset(definitions['controller.py']['retainedWhole'])
assert {'fixture_source_selection','join_family_preparation_source','four_regression_admission',
        'lineage_regression_admission','system_compiler_identity','exact_merged_swift_version'}.issubset(definitions['helper.py']['retainedWhole'])

workflow_before=before['workflow.yml'].decode();workflow_after=after['workflow.yml'].decode()
def job_blocks(text):
    marks=list(re.finditer(r'^  ([A-Za-z0-9_-]+):\n',text,re.M));return {
        m.group(1):text[m.start():marks[i+1].start() if i+1<len(marks) else len(text)] for i,m in enumerate(marks)}
wa=job_blocks(workflow_before);wb=job_blocks(workflow_after)
assert set(wa)==set(wb)
assert all(wa[k]==wb[k] for k in wa if k!='sdk-mini-composition')
assert 'fetch-depth: 15' in wb['sdk-mini-composition']
head=next(n for n in ast.parse(after['controller.py']).body if isinstance(n,ast.FunctionDef) and n.name=='head_scope')
argv=next(n.value for n in ast.walk(head) if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='identities' for t in n.targets))
operands=[n.value for n in ast.walk(argv) if isinstance(n,ast.Constant) and isinstance(n.value,str) and n.value.startswith('HEAD')]
assert len(operands)==32 and max(x.count('^1')+x.count('^2') for x in operands)==14
assert new['ready'] is False
assert new['sharedSourceRows']==old['sharedSourceRows'] and new['outsideSourceRows']==old['outsideSourceRows']
assert len(new['sharedSourceRows'])==1025 and len(new['outsideSourceRows'])==842
assert new['companionExport']['exporter']==old['companionExport']['exporter']
assert new['companionExport']['originalPairedRunner']==old['companionExport']['originalPairedRunner']
assert new['lifetimePackage']==old['lifetimePackage']
assert len(new['unmodifiedFiveReuse']['members'])==57
assert all(new['limits'][k]==old['limits'][k] for k in ('originalJobMinutes','originalActiveSeconds',
    'originalLiveFloorBytes','originalAdmissionBytes','currentAdmissionBytes','originalLogCapBytes',
    'pairedOriginalMaximumSeconds','resolverOriginalMaximumSeconds','originalMaximumPerPhaseOwnedCommands'))

raw_log=(ROOT/'pure-validation1/original.log').read_text()
assert 'Ran 5 tests in 0.419s' in raw_log and raw_log.endswith('\nOK\n')
new_validation=json.loads((ROOT/'pure-validation2/receipt.json').read_text())
assert new_validation['status']=='PASS' and new_validation['exitCode']==0 and new_validation['testsSelected']==1
assert json.loads((ROOT/'pure-validation2/source-before.json').read_text())==json.loads((ROOT/'pure-validation2/source-after.json').read_text())
for row in json.loads((ROOT/'pure-validation2/source-after.json').read_text()):
    raw=Path(row['path']).read_bytes();assert len(raw)==row['bytes'] and hashlib.sha256(raw).hexdigest()==row['sha256']
old_test=ast.parse((ROOT/'draft1-diagnostic/test_reuse_boundaries.py').read_bytes())
new_test=ast.parse((ROOT/'test_reuse_boundaries.py').read_bytes())
def test_nodes(tree):
    return {n.name:ast.dump(n,include_attributes=False) for n in ast.walk(tree) if isinstance(n,ast.FunctionDef)}
ta=test_nodes(old_test);tb=test_nodes(new_test)
reused_cases=sorted(n for n in ta if n.startswith('test_') and n in tb and ta[n]==tb[n])
assert len(reused_cases)==4
syntax={name:sum(1 for _ in ast.walk(ast.parse(raw,filename=PATHS[name])))
        for name,raw in after.items() if name.endswith('.py')}
assert len(syntax)==5

proof=save('source-qualification.json',{'schema':'hanlin-companion-source-qualification-v1',
    'status':'PASS_SOURCE_AND_PURE_PREDICATES_ONLY','sourceInverse':full_inverse,
    'primarySourceReadbacks':published,'sourceModes':{'value':'100644','modifiedFourAuthority':
       'Root primary4f commit/tree and exact-four-row object-only identical-tree reconstruction; no ref change.',
       'addedOwnerMonitorAuthority':'Exact003c published sources, whole primary readbacks; new helper intentionally100644.'},
    'wholeDefinitions':definitions,'workflow':{'unmodifiedBlocks':sorted(k for k in wa if k!='sdk-mini-composition'),
       'onlyChangedJob':'sdk-mini-composition','exactAncestryOperands':32,'maximumParentDepth':14,'checkoutDepth':15},
    'unchanged':{'sharedRows':1025,'outsideRows':842,'platformExercisedRows':384,
       'fixture':new['lifetimePackage']['testSource'],'lifetimeDeclarations':True,'originalPairedRunner':new['companionExport']['originalPairedRunner'],
       'originalExporter':new['companionExport']['exporter'],'originalOwner':ident((ROOT/'before/owner.py').read_bytes()),
       'resourceFloorsDeadlinesAndPerOwnerCap':True},
    'actualPureValidation':{'originalFive':{'log':ident((ROOT/'pure-validation1/original.log').read_bytes()),
        'tests':5,'elapsedFromOriginalLogSeconds':0.419,'separateExitOrPGIDReceiptRetained':False,
        'currentUnchangedCases':reused_cases},
       'oneChangedAncestryCase':new_validation,'AST':syntax,
       'scope':'Linux pure admission functions against already-retained genuine originals; no Swift, native, Darwin process or product execution.',
       'draftCorrection':'Original six-path historical comparison accidentally included three new controls; exact new-control exclusion and actual head_scope refusal case corrected before source publication.'},
    'runtime':'NOT_RUN','companionProduct':'NOT_BUILT','paired3':'NOT_RUN','workflowDispatch':False})

plan=save('execution-plan.json',{'schema':'hanlin-companion-continuation-plan-v1','ready':False,
    'publication':{'repository':REPOSITORY,'directParent':PARENT,'tree':TREE,'modified':4,'added':3,'deleted':0,
        'executionEvidenceSeparateFromSourceCommit':True,'rootOwnsRefActivationAndDispatch':True},
    'selector':{'workflowID':419196373,'workflowPath':PATHS['workflow.yml'],'job':'sdk-mini-composition',
        'inputScope':'sdk_mini_composition_cross_product','invokeOnlyOnceAfterRootReview':True},
    'phaseCalls':{'restoreMaximum':60,'lifetimeReuse':7,'pairedMaximum':5,'totalMaximum':72,
        'originalPerOwnerCap':80,'scope':'Only the three composition controller Owner.run command sets; original workflow preflight/cache/Host-producer steps remain whole.'},
    'resourceLimits':{k:new['limits'][k] for k in ('originalJobMinutes','originalActiveSeconds','originalLiveFloorBytes',
        'originalAdmissionBytes','currentAdmissionBytes','originalLogCapBytes','pairedOriginalMaximumSeconds',
        'resolverOriginalMaximumSeconds','companionExportMaximumSeconds','companionArchiveAdmission')},
    'freshPhysicalPrerequisites':'Reauthenticate genuine5fa publication, whole20 native archives, real installation/signatures/current source/runtime and retained Host. No installed file or compiler product is inherited from a receipt.',
    'acceptedBehavioralReuse':{'Host191AndForeground53':'Original existing strict source/runtime/archive admission unchanged.',
        'unmodifiedFive':new['unmodifiedFiveReuse']['origin'],'completePlatformRows':384,'exactActualFocusedPins':6,
        'currentSwiftMacOSXcode':'Whole original outputs must equal actual current outputs; fixed compiler byte identity and stable current metadata.',
        'fourFutureReadCalls':'Three same-repository original metadata reads and one exact293610-byte originalZIP read under existing GH identity; no current-authoring intake repeated.',
        'automaticBehavioralFallback':False,'lifetimeTestsOrFocusedResolversHere':0},
    'genuinePendingWork':['Full original Xcode dependency resolution with exact approved graph and six-pin join.',
        'Original paired runner builds both standalone products and executes its actual three selected methods.',
        'Original exporter packages the real successfully-built MiniApps app once, preserving raw paired aggregate/UI result.'],
    'output':{'actionsArtifact':'app-split-${github.run_id}','artifactRoots':['build/app-split-evidence',
        'build/runtime-host/RuntimeHostResources.zip','build/runtime-host/host-metadata.json','build/runtime-host/runtime-host.sha256'],
        'companionArchive':'app-split-evidence/paired-product/HanlinMiniApps-simulator.zip',
        'producerManifest':'app-split-evidence/paired-product/producer-manifest.json',
        'rawBuildReceipt':'app-split-evidence/paired-product/producer-build-receipt.json'},
    'SDKBoundary':'packages-v1 imported2ae:1024 unchanged whole rows plus exact7f0/systemLarge fixture; actual focused lock remains separately proven. H6/Application/LocalLLM adapter sources and products are excluded.',
    'history':'Literal original4fFAIL/orphan ancestry UNKNOWN, aa9921PASS4FAIL,63bc5FAIL, original5fa aggregateFAIL, and separate instrumented diagnosticPASS remain unchanged.',
    'noNewCredit':'No current companion, paired UI, App/device, Application-v1, LocalLLM/model or release acceptance exists before actual execution.'})

diff=''.join(''.join(difflib.unified_diff(before[n].decode().splitlines(True),after[n].decode().splitlines(True),
              fromfile='before/'+PATHS[n],tofile='after/'+PATHS[n])) for n in ('controller.py','helper.py','workflow.yml'))
diff_ref=save('source.diff',diff.encode())
support={
    'wholeInverse':full_inverse,'sourceQualification':proof,'executionPlan':plan,'focusedSourceDiff':diff_ref,
    'derivation':{'file':'../derive.py',**ident((ROOT/'derive.py').read_bytes())},
    'verifier':{'file':'../seal.py',**ident(Path(__file__).read_bytes())},
    'pureRegressionSource':{'file':'../test_reuse_boundaries.py',**ident((ROOT/'test_reuse_boundaries.py').read_bytes())},
    'priorFivePureRegressionSource':{'file':'../draft1-diagnostic/test_reuse_boundaries.py',**ident((ROOT/'draft1-diagnostic/test_reuse_boundaries.py').read_bytes())},
    'priorDraftController':{'file':'../draft1-diagnostic/controller.py',**ident((ROOT/'draft1-diagnostic/controller.py').read_bytes())},
    'sequentialSourceOperations':{'file':'../source-operations.json',**ident((ROOT/'source-operations.json').read_bytes())},
    'primarySourceReadbacks':{'file':'../primary-source-readbacks.json',**ident((ROOT/'primary-source-readbacks.json').read_bytes())},
    'originalFivePureLog':{'file':'../pure-validation1/original.log',**ident((ROOT/'pure-validation1/original.log').read_bytes())},
    'currentAncestryPureLog':{'file':'../pure-validation2/original.log',**ident((ROOT/'pure-validation2/original.log').read_bytes())},
    'currentAncestryReceipt':{'file':'../pure-validation2/receipt.json',**ident((ROOT/'pure-validation2/receipt.json').read_bytes())},
    'currentAncestrySourceBefore':{'file':'../pure-validation2/source-before.json',**ident((ROOT/'pure-validation2/source-before.json').read_bytes())},
    'currentAncestrySourceAfter':{'file':'../pure-validation2/source-after.json',**ident((ROOT/'pure-validation2/source-after.json').read_bytes())},
}
index=save('source-index.json',{'schema':'hanlin-companion-continuation-source-index-v1','repository':REPOSITORY,
    'publicationBase':PARENT,'publicationBaseTree':TREE,'ready':False,
    'entries':[{'path':PATHS[name],'mode':'100644','status':'M' if name in BEFORE_PINS else 'A',
         'after':ident(after[name]),'before':ident(before[name]) if name in before else None,
         'sourceFile':'after/'+name} for name in PATHS],
    'evidence':support,'runtime':'NOT_RUN','currentProductReferences':None})
handoff=save('handoff.json',{'schema':'hanlin-companion-continuation-handoff-v1','status':'FROZEN_SOURCE_REVIEW_READY',
    'repository':REPOSITORY,'baseCommit':PARENT,'baseTree':TREE,'changedSourcePaths':7,'modified':4,'added':3,
    'sourceIndex':index,'wholeInverse':full_inverse,'qualification':proof,'executionPlan':plan,
    'newSourceAcceptance':'Five pure boundary methods passed once; four unchanged definitions retained, one expanded ancestry case passed separately after the draft-only historical-census correction. No Swift/runtime acceptance rerun.',
    'genuineUnmodifiedFive':new['unmodifiedFiveReuse']['origin'],
    'sourceEvidenceBranch':'cfbcd86b17968078541d5902ab8f717f3b60f9db',
    'sourceEligibility':'Exact direct4f child and whole384 exercised Platform inputs/sixpins/runtime; no H6 source or application-v1 relabeling.',
    'consumerSchemaChange':{'focusedStatus':'REUSED_VERIFIED_UNMODIFIED_FIVE_PASS',
        'completeSDKAdditionalFields':['focusedAcceptanceOrigin','originalFocusedResolvedLock','focusedTestsExecutedHere','focusedResolverExecutedHere'],
        'focusedTestsExecutedHere':0,'focusedResolverExecutedHere':False,
        'original1024PlusFixtureAndPhysicalLockChecksPreserved':True},
    'rootOnly':['Final source commit/ref and ready activation','One workflow dispatch and original result custody'],
    'notRun':['Current physical restoration','Current full Xcode resolver','Original paired3','Genuine companion build/export'],
    'sourceAndEvidenceFilesDoNotAssertCurrentProducts':True})
print(json.dumps({'handoff':handoff,'index':index,'inverse':full_inverse,'qualification':proof,
    'sourceSplices':41,'typedJSONOperations':len(json_ops),'sourceFiles':7,'sourceBytes':sum(map(len,after.values()))},indent=2))
