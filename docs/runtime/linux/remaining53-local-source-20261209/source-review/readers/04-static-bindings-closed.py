from pathlib import Path
import ast,copy,datetime,hashlib,json,re,urllib.parse
ROOT=Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81')
def jread(path,expected=None):
 b=Path(path).read_bytes()
 if expected is not None:assert hashlib.sha256(b).hexdigest()==expected
 return json.loads(b)
snap=jread(ROOT/'observations/01-frozen-source-map.json','c0b880835860a9b9fda877bcddc4c4344bb7ce86dd3a94c904ff8f9846d25e4e')
files={x['path']:x for x in snap['files']}
mechanical=jread(ROOT/'observations/02-source-parity-and-deltas.json','97483893d377b2cf9dced9fc15798d4d36cf332c561be64e17b97517ae2f2141')
refs=jread(ROOT/'observations/03-original-reference-bindings.json','3b6e17c185efde564a6a82209cae0a44ea795a79a6ba1b572f7b2927b0a574f1')
batch=json.loads(files['batch-plan.json']['text'])
cumulative=json.loads(files['cumulative-custody-binding.json']['text'])
previousSource=jread('/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/observations/01-frozen-source-payload-map.json','c8bc67c835d4774e52b2b882f0c50abf404a09106e0df47399932d162082882f')
baseline=ast.parse(previousSource['records']['BASELINE']['text'])
oldLedgerObservation=jread('/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/03-canonical-and-ledger-reference-records.json','7511d1c4dff13e87e8c5342b405c2fae91570aecfb9199d2a5e0a44b361db588')
ledgerEntry=[v for k,v in oldLedgerObservation['records'].items() if k.endswith('/source-coverage.json')][0]
ledger=ledgerEntry['record']
groups={g['originPackage']:g for g in ledger['originGroups']}
rowIndex={(g['originPackage'],r['filename'],r['declaredSHA512']):r for g in ledger['originGroups'] for r in g['literalChecksumRows']}
assert len(rowIndex)==266
priorSourceObs=jread('/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/observations/03-exact-recipe-and-ledger-reference-binding.json','487a1e50367136face41d7f0e593299791b39ef73667f8f544d2c951c3a568ec')
originalKeys={(r['origin'],r['filename'],r['declaredSHA512']) for r in priorSourceObs['reusedLedger']['originalReferencedKeys']}
assert len(originalKeys)==76 and originalKeys<=rowIndex.keys()
priorCumulative=previousSource['records']['cumulative-custody-binding.json']['record']
assert cumulative['savedAdditiveChainNewestFirst'][1:]==priorCumulative['savedAdditiveChainNewestFirst']
actualMap=jread('/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81/observations/01-frozen-payload-map.json','86874b559b74fc505f730dbb672315ab15c867f0af53bb1babba25284957c246')
actualLedgerEntry=[v for v in actualMap['files'] if v['path']=='ledger-delta.json'][0]
actualLedger=json.loads(actualLedgerEntry['text'])
latest=cumulative['savedAdditiveChainNewestFirst'][0]
assert latest['reference']['sha256']==actualLedgerEntry['sha256']=='4ee7e2d3422be298d5dd266e5d05714fa2237fb7b68db836e2473173893789ec'
actualRows=[{'origin':r['originPackage'],'filename':r['declaredFilename'],'declaredSHA512':r['declaredSHA512']} for r in actualLedger['rows']]
assert latest['rows']==actualRows
assert latest['accounting']=={'archiveFilenameHintsWithoutCustodyAfter':32,'archiveFilenameHintsWithoutCustodyBefore':32,'originalFrozenWithReferencedCustody':76,'total':266,'withReferencedCustodyAfter':148,'withReferencedCustodyBefore':117,'withoutReferencedCustodyAfter':118,'withoutReferencedCustodyBefore':149}
priorKeys=set(originalKeys)
chain=[]
for part in reversed(cumulative['savedAdditiveChainNewestFirst']):
 rows={(r['origin'],r['filename'],r['declaredSHA512']) for r in part['rows']}
 assert len(rows)==len(part['rows']) and not priorKeys.intersection(rows) and rows<=rowIndex.keys()
 before=len(priorKeys);priorKeys|=rows
 chain.append({'reference':part['reference'],'rows':len(rows),'before':before,'after':len(priorKeys)})
assert len(chain)==9 and len(priorKeys)==148
assert cumulative['custodiedRowsBefore']==148 and cumulative['missingRowsBefore']==118 and cumulative['total']==266
assert cumulative['originalLedger']['sha256']==ledgerEntry['sha256']
peer=json.loads(files['previous-result-peer-reference.json']['text'])
assert peer['report']['sha256']=='71b484789a314f28b67129b3a8414104d96e991712232e5cfdaa984eb415aa2f'
assert peer['manifest']['sha256']=='57141ebe4baa05e31d8246bf4803e217f027d78477ca891143f2a304ecbb7798'
ORDER=['ada','bash','gcc-01','gcc-02','git','openssl','zstd']
COUNTS=dict(zip(ORDER,[1,3,30,15,2,1,1]))
assert [p['profile'] for p in batch['profilesInRootDecisionOrder']]==ORDER
def dump(n):return ast.dump(n,include_attributes=False)
def assignments(nodes):
 result={}
 for n in nodes:
  if isinstance(n,ast.Assign):
   for t in n.targets:
    if isinstance(t,ast.Name):assert t.id not in result;result[t.id]=n.value
 return result
def literal_call(n,func):
 assert isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id==func and len(n.args)==1 and not n.keywords
 return ast.literal_eval(n.args[0])
def compare_eq_literal(fn,name):
 nodes=[n for n in ast.walk(fn) if isinstance(n,ast.Compare) and isinstance(n.left,ast.Name) and n.left.id==name and len(n.ops)==1 and isinstance(n.ops[0],ast.Eq)]
 assert len(nodes)==1,(name,len(nodes))
 return ast.literal_eval(nodes[0].comparators[0])
class LiteralShape(ast.NodeTransformer):
 def visit(self,node):
  if isinstance(node,(ast.Constant,ast.List,ast.Tuple,ast.Set,ast.Dict)):
   try:
    val=ast.literal_eval(node)
    return ast.Constant(value='LITERAL:'+type(val).__name__)
   except (ValueError,TypeError):pass
  return super().visit(node)
def shape(n):return dump(LiteralShape().visit(copy.deepcopy(n)))
baseAssign=assignments(baseline.body)
allowedModuleChanges={'LEXICAL_PATH','LEXICAL_SHA','AUTHENTICATION_PATH','AUTHENTICATION_SHA','RECIPE_PATH','RECIPE_SHA','RECIPE_BLOB','APORTS_COMMIT','PREFIX','OUTPUT','MAX_REQUESTS','ALLOWED_FILES'}
profiles={}
allSelected=[]
globalExcluded={}
for name in ORDER:
 p=mechanical['profiles'][name];source=files[name+'/collect_support.py']['text'];tree=ast.parse(source)
 assign=assignments(tree.body);functions={n.name:n for n in tree.body if isinstance(n,(ast.FunctionDef,ast.ClassDef))}
 validate=functions['validate_spec'];local=assignments(validate.body)
 origin=p['plan']['originPackage'];count=COUNTS[name]
 assert len(tree.body)==len(baseline.body)
 changed=[]
 for a,b in zip(baseline.body,tree.body):
  assert type(a)==type(b)
  if isinstance(a,(ast.FunctionDef,ast.ClassDef)):
   assert a.name==b.name
   if a.name not in ('validate_spec','run'):assert dump(a)==dump(b)
  elif isinstance(a,ast.Assign):
   assert [dump(t) for t in a.targets]==[dump(t) for t in b.targets]
   if dump(a)!=dump(b):
    assert len(a.targets)==1 and a.targets[0].id in allowedModuleChanges
    changed.append(a.targets[0].id)
  elif isinstance(a,ast.Expr) and isinstance(a.value,ast.Constant) and isinstance(a.value.value,str):
   assert tree.body.index(b)==0
  else:assert dump(a)==dump(b)
 assert ast.literal_eval(assign['REFERENCE'])=='24aa7058009ff57c1d0363cb8846a91b1dff87ae'
 assert ast.literal_eval(assign['MAX_REQUESTS'])==count<=30
 names=ast.literal_eval(local['source_names']);allowed=set(literal_call(assign['ALLOWED_FILES'],'frozenset'))
 assert len(names)==count and len(set(names))==count and set(names)==allowed
 assert all(re.fullmatch(r'[A-Za-z0-9_.+-]+',x) and x not in ('.','..') for x in names)
 docs={Path(r['path']).name:r for r in p['references']['documents']}
 texts={n:refs['references'][r['gitCommit']+':'+r['path']]['text'] for n,r in docs.items() if n!='source-coverage.json'}
 recipe=texts['APKBUILD'];lexical=json.loads(texts['lexical-declarations.json']);auth=json.loads(texts['authenticated-source.json']);request=json.loads(texts['request.json'])
 commit=ast.literal_eval(assign['APORTS_COMMIT'])
 assert p['plan']['aportsRevision']==p['scope']['aportsRevision']==commit
 assert auth['ref']==auth['commit_id']==commit and auth['file_path']=='main/'+origin+'/APKBUILD'
 assert auth['content_sha256']==auth['decodedSHA256']==docs['APKBUILD']['sha256']==ast.literal_eval(assign['RECIPE_SHA'])
 assert auth['blob_id']==auth['computedGitBlob']==docs['APKBUILD']['gitBlobID']==ast.literal_eval(assign['RECIPE_BLOB'])
 assert auth['size']==auth['decodedBytes']==len(recipe.encode())
 assert request['expectedAportsCommit']==commit and request['expectedPath']==auth['file_path']
 assert request['method']=='GET' and request['retries']==0 and request['redirectsAllowed'] is False
 assert request['url']=='https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'+urllib.parse.quote(auth['file_path'],safe='')+'?ref='+commit
 decls=lexical['declarations'];src=[x for x in decls if x['name']=='source']
 assert len(src)==1 and src[0]['simpleLexicalCaptureComplete'] is True
 rawSource=src[0]['rawAssignmentOrFirstLine']
 assert rawSource in recipe and compare_eq_literal(validate,'raw_source')==rawSource==p['scope']['rawInitialSourceDeclaration']
 completeLocal=[x.strip() for x in rawSource.splitlines()[1:-1] if x.strip()]
 assert all(re.fullmatch(r'[A-Za-z0-9_.+-]+',x) for x in completeLocal)
 assert names==(completeLocal[:30] if name=='gcc-01' else completeLocal[30:] if name=='gcc-02' else completeLocal)
 pkg=[x for x in decls if x['name']=='pkgname']
 assert (pkg==p['scope']['exactPkgnameDeclarations']) if origin=='gcc' else (p['scope']['exactPkgnameDeclarations'] is None)
 if origin=='gcc':
  assert compare_eq_literal(validate,'pkgname_declarations')==pkg
  assert [x['rawAssignmentOrFirstLine'] for x in pkg]==['pkgname=gcc','pkgname="$pkgname$_target"']
  assert all(x['rawAssignmentOrFirstLine'] in recipe for x in pkg)
  assert pkg[0]['literalValueIfUnambiguous']=='gcc' and pkg[1]['literalValueIfUnambiguous'] is None
 else:
  assert len(pkg)==1 and pkg[0]['literalValueIfUnambiguous']==origin
 loops=[n for n in validate.body if isinstance(n,ast.For) and isinstance(n.target,ast.Tuple) and [x.id for x in n.target.elts if isinstance(x,ast.Name)]==['name','expected']]
 assert len(loops)==1
 identityFields=ast.literal_eval(loops[0].iter)
 for field,value in identityFields:
  assert [x['literalValueIfUnambiguous'] for x in decls if x['name']==field]==[value]
 ident=dict(identityFields);installedVersion=ident['pkgver']+'-r'+ident['pkgrel']
 assert p['scope']['installedPackagesInClosedLedger']==groups[origin]['packages']
 assert all(x['version']==installedVersion for x in groups[origin]['packages'])
 pairs=re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',recipe)
 checksums={n:s for s,n in pairs};assert len(checksums)==len(pairs)
 sums=[x for x in decls if x['name']=='sha512sums']
 assert len(sums)==1 and sums[0]['interpretation']=='LITERAL_ONLY_NO_SHELL_EVALUATION'
 assert re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',sums[0]['literalValueIfUnambiguous'])==pairs
 assert p['scope']['allOriginalChecksumRows']==[{'filename':n,'declaredSHA512':s} for s,n in pairs]
 countCmp=[n for n in ast.walk(validate) if isinstance(n,ast.Compare) and isinstance(n.left,ast.Call) and isinstance(n.left.func,ast.Name) and n.left.func.id=='len' and len(n.left.args)==1 and isinstance(n.left.args[0],ast.Name) and n.left.args[0].id=='checksums']
 assert len(countCmp)==1 and ast.literal_eval(countCmp[0].comparators[0])==len(checksums)
 unions=[n for n in ast.walk(validate) if isinstance(n,ast.BinOp) and isinstance(n.left,ast.Name) and n.left.id=='ALLOWED_FILES' and isinstance(n.op,ast.BitOr)]
 assert len(unions)==1 and allowed|ast.literal_eval(unions[0].right)==set(checksums)
 excluded=set(literal_call(local['excluded_inputs'],'frozenset'))
 assert not allowed.intersection(excluded) and set(checksums)-allowed<=excluded
 spec=p['specification']
 expected=[{'filename':n,'path':'main/'+origin+'/'+n,'url':'https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'+urllib.parse.quote('main/'+origin+'/'+n,safe='')+'?ref='+commit,'expectedSHA512FromExactRecipe':checksums[n],'expectedBytes':None,'expectedSHA256':None,'status':'NOT_REQUESTED'} for n in names]
 assert spec['inputs']==expected==p['plan']['inputs']==p['scope']['selectedLiteralLocalInputs']
 assert spec['collector_sha256']==files[name+'/collect_support.py']['sha256']==p['plan']['collectorSHA256']
 assert files[name+'/specification.json']['sha256']==p['plan']['specificationSHA256']
 limits=dict(batch['limitsPerProfile'],maximum_requests=count)
 assert spec['limits']==limits
 assert spec['output_root']==literal_call(assign['OUTPUT'],'Path')==p['plan']['outputRoot']
 assert spec['purpose']=='exact-'+name+'-local-input-custody-profile'
 selected=[{'origin':origin,'filename':n,'declaredSHA512':checksums[n]} for n in names]
 for x in selected:
  key=(x['origin'],x['filename'],x['declaredSHA512'])
  assert key in rowIndex and key not in priorKeys
  assert rowIndex[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
 allSelected.extend(selected)
 for x in p['scope']['excludedDeclaredInputs']:
  key=(origin,x['filename'],x['declaredSHA512'])
  assert checksums[x['filename']]==x['declaredSHA512'] and x['filename'] not in allowed
  globalExcluded[key]=x
 expectedRunChanges={('musl',origin),('Exact14-file completion required','Exact '+str(count)+'-file completion required'),('ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED','ALL_'+str(count)+'_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED')}
 baseRun=[x for x in baseline.body if isinstance(x,ast.FunctionDef) and x.name=='run'][0]
 aConsts=[x.value for x in ast.walk(baseRun) if isinstance(x,ast.Constant)]
 bConsts=[x.value for x in ast.walk(functions['run']) if isinstance(x,ast.Constant)]
 assert len(aConsts)==len(bConsts)
 runChanges=[(a,b) for a,b in zip(aConsts,bConsts) if a!=b]
 assert set(runChanges)<=expectedRunChanges and len(runChanges)==4
 profiles[name]={'origin':origin,'count':count,'installedVersion':installedVersion,'installedPackages':groups[origin]['packages'],'sourceSHA256':files[name+'/collect_support.py']['sha256'],'specificationSHA256':files[name+'/specification.json']['sha256'],'planSHA256':files[name+'/plan.json']['sha256'],'deltaSHA256':files[name+'/collector-delta.patch']['sha256'],'aportsRevision':commit,'recipeReference':docs['APKBUILD'],'recipeIdentityVerified':True,'initialDeclarationSHA256':hashlib.sha256(rawSource.encode()).hexdigest(),'initialDeclaration':rawSource,'pkgnameDeclarations':pkg,'allChecksumCount':len(checksums),'fullInitialLocalCount':len(completeLocal),'selected':selected,'deferredToOtherProfile':p['scope']['deferredFixedInputsInOtherProfile'],'excluded':p['scope']['excludedDeclaredInputs'],'fixedAPIOrigin':'main/'+origin,'limits':limits,'outputRoot':spec['output_root'],'outerRoot':p['plan']['outerRoot'],'changedModuleConstants':changed,'runLiteralChanges':runChanges,'validatorShape':shape(validate),'collectorImportedOrExecuted':False}
assert all(profiles[n]['validatorShape']==profiles['ada']['validatorShape'] for n in ('bash','git','openssl','zstd'))
assert profiles['gcc-01']['validatorShape']==profiles['gcc-02']['validatorShape']
gcc1=profiles['gcc-01'];gcc2=profiles['gcc-02']
assert gcc1['initialDeclaration']==gcc2['initialDeclaration'] and gcc1['pkgnameDeclarations']==gcc2['pkgnameDeclarations']
gccNames1=[r['filename'] for r in gcc1['selected']];gccNames2=[r['filename'] for r in gcc2['selected']]
assert not set(gccNames1).intersection(gccNames2) and len(gccNames1+gccNames2)==45
assert [r['filename'] for r in gcc1['deferredToOtherProfile']]==gccNames2
assert [r['filename'] for r in gcc2['deferredToOtherProfile']]==gccNames1
assert all(len(profiles[n]['deferredToOtherProfile'])==0 for n in ('ada','bash','git','openssl','zstd'))
selectedKeys={(x['origin'],x['filename'],x['declaredSHA512']) for x in allSelected}
assert len(selectedKeys)==53 and not selectedKeys.intersection(priorKeys)
selectedCumulative={(x['origin'],x['filename'],x['declaredSHA512']) for x in cumulative['selectedRows']}
assert selectedKeys==selectedCumulative
assert len(globalExcluded)==15
assert batch['excludedDeclaredInputCounts']=={'appendedUpstreamPatches':9,'archives':6,'totalDistinct':15}
assert len({profiles[n]['outputRoot'] for n in ORDER})==7 and len({profiles[n]['outerRoot'] for n in ORDER})==7
assert sum(COUNTS.values())==batch['maximumTotalRequestsIfAllPredecessorsPass']==53
assert batch['maximumProfiles']==7 and batch['maximumOriginalRequestsPerProfile']==30
assert batch['maximumOwnRetainedStorageBytesAcrossProfiles']==7*64*1024**2
assert batch['proposedBatchFreeSpaceEnvelopeBytes']==8*64*1024**2
assert batch['maximumTotalCollectorTimeSecondsIfAllProfilesPass']==7*600
assert batch['serialOnly'] is True and batch['stopAfterFirstNonAcceptingOrUnknownOutcome'] is True and batch['rootAloneDispatchesEachOriginalOuter'] is True
assert batch['newBatchRunnerOrScheduler'] is False and batch['newRowsAfterPreparation']==0
for n in profiles:profiles[n].pop('validatorShape')
out={'schema':1,'observedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'Static AST/literal/data comparison of saved immutable text. No collector import, request, test, process query, preflight, native or archive operation.','sourceCommit':snap['commit'],'profiles':profiles,'reusedLedgerObservation':{'path':'/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/03-canonical-and-ledger-reference-records.json','sha256':'7511d1c4dff13e87e8c5342b405c2fae91570aecfb9199d2a5e0a44b361db588','canonicalReference':ledgerEntry['reference']},'priorCoverage':{'originalReferencedRows':76,'savedAdditiveChainOldestFirst':chain,'total':266,'referenced':148,'unresolved':118,'previousEightDeltasReusedExact':True,'latest31DeltaReusedExact':True},'selectedDistinctUnresolvedRows':53,'newActualRows':0,'hypotheticalOnlyIfAllFutureResultsQualify':{'referenced':201,'unresolved':65},'GCC':{'first':gccNames1,'second':gccNames2,'disjoint':True,'unionCount':45,'originalOrderPreserved':True,'twoPkgnameDeclarationsBoundWithoutEvaluation':True,'bothFullSourceAnd46ChecksumRowsBound':True,'fixedAPIOrigin':'main/gcc','originalCeiling':30,'ceilingRaised':False},'otherFiveOriginsCount':8,'globalExcluded': [{'origin':k[0],**v} for k,v in sorted(globalExcluded.items())],'envelope':{'perProfileOwnedCapBytes':64*1024**2,'maximumSevenOwnedOutputsBytes':7*64*1024**2,'proposedReserveBytes':64*1024**2,'proposedTotalBytes':8*64*1024**2,'capacityObserved':False},'allStaticBindingsConsistent':True}
dest=ROOT/'observations/04-static-scope-and-cumulative-bindings.json'
raw=(json.dumps(out,ensure_ascii=False,indent=2,sort_keys=True)+'\n').encode()
with dest.open('xb') as h:h.write(raw)
print(json.dumps({'observation':{'path':str(dest),'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest()},'allStaticBindingsConsistent':True,'profiles':[{k:p[k] for k in ('origin','count','installedVersion','allChecksumCount','fullInitialLocalCount','sourceSHA256','specificationSHA256')} for p in profiles.values()],'priorCoverage':{'referenced':148,'unresolved':118,'chain':len(chain)},'selected':53,'GCCDisjoint':True,'GCCUnion':45,'globalExclusions':len(globalExcluded),'newActualRows':0},sort_keys=True))
