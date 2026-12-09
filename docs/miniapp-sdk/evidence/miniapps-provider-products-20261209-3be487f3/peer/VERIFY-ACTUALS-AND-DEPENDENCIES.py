import ast,datetime,hashlib,json,os,re,resource,stat,sys
from pathlib import Path
resource.setrlimit(resource.RLIMIT_AS,(128*1024*1024,128*1024*1024))
H=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
A=H/'miniapps-provider-product-projection-source01/immutable01'
E=H/'peer-miniapps-provider-product-projection-source01'
sha=lambda b:hashlib.sha256(b).hexdigest()
def save(rel,obj):
 p=E/rel;p.parent.mkdir(parents=True,exist_ok=True);b=(json.dumps(obj,ensure_ascii=False,indent=2)+'\n').encode()
 with p.open('xb') as f:f.write(b)
 return {'path':str(p),'bytes':len(b),'sha256':sha(b)}
def info(rel):
 b=(E/rel).read_bytes();return {'path':str(E/rel),'bytes':len(b),'sha256':sha(b)}
save('VERIFY-ACTUALS-AND-DEPENDENCIES.py.json',{'scope':'This source is retained separately as a Python file below.'})
with (E/'VERIFY-ACTUALS-AND-DEPENDENCIES.py').open('xb') as f:f.write(Path(__file__).read_bytes())
save('Diagnostics/STATIC-CHECKS-PRINT-DIAGNOSTIC.json',{'scope':'Reviewer only final JSON summary print failed after all source/graph/driver/copy checks and writes completed. No original module/test/producer invoked.','cause':'originRows name in final print; originals list is named origins in resumed checker. No candidate or proof rewriting needed.','raw':json.loads(sys.argv[1])})
proofs=[info(n) for n in ['AUTHOR-MANIFEST-CHECKS.json','CURRENT-INPUT-CHECKS.json','PRODUCT-GRAPH-CHECKS.json','DRIVER-AND-TEST-SOURCE-CHECKS.json','COPIED-ORIGINS.json']]
graph=json.loads((E/'PRODUCT-GRAPH-CHECKS.json').read_bytes());driver=json.loads((E/'DRIVER-AND-TEST-SOURCE-CHECKS.json').read_bytes())
assert graph['declaredAndLinkedProductIDSetExact'] and len(graph['declaredRows'])==40 and len(graph['linkedRows'])==40
assert driver['wholeInverseExact'] and driver['processControlLoopExact'] and len(driver['all24OriginalMethodNames'])==24
vector=json.loads((A/'TEST-INPUT-VECTOR-ACTUAL.json').read_bytes());vm={r['path']:r for r in vector['files']}
owned='Scripts/CI/IntegrationValidation/miniapps_provider_sources.json'
results=[]
expectedSelectors=['test_project_graph.ProjectGraphTests.test_registered_graph','test_project_graph.ProjectGraphTests.test_reject_declared_but_unlinked_product']
for phase,expectedRC in [('baseline01',1),('candidate01',0)]:
 D=A/phase
 pre=json.loads((D/'PRE.json').read_bytes());result=json.loads((D/'project-graph-selectors.json').read_bytes());post=json.loads((D/'POSTRUN-CUSTODY.json').read_bytes());term=json.loads((D/'GCP-TERMINAL.json').read_bytes())
 out=(D/'project-graph-selectors.stdout').read_bytes();err=(D/'project-graph-selectors.stderr').read_bytes()
 resultHash=sha((D/'project-graph-selectors.json').read_bytes())
 wanted='fd4e1ce0cc84c6d575c9e44c803f0ed531a27180e9202577128698c647fdb3d4' if phase=='baseline01' else 'eaeacb1d3c3f100da1c212a21a7e3214c81037f47f545d0d02f5465299baff57'
 expectedInputs={p:(wanted if p==owned else row['sha256']) for p,row in vm.items()}
 assert pre['inputHashes']==expectedInputs and len(pre['physicalInputs'])==15
 assert pre['manifestSHA256']==wanted and pre['head']=='7c2454c971953e31fa08090cbcec19e534f13123'
 assert pre['inputVectorSHA256']==sha((A/'TEST-INPUT-VECTOR-ACTUAL.json').read_bytes())
 assert pre['PYTHONPATH']=='Scripts/CI/IntegrationValidation' and pre['python']['sha256']==vector['python']['sha256']
 assert pre['freeBytes']>=pre['minimumFreeBytes']==5*1024**3 and pre['memAvailableBytes']>=pre['minimumMemAvailableBytes']==1024**3
 assert (pre['childSeconds'],pre['termDrainSeconds'],pre['killWaitSeconds'],pre['outerSeconds'])==(60,5,2,180)
 assert pre['incrementalDiskCapBytes']==pre['addressSpaceCapBytes']==256*1024**2 and pre['perFileOutputCapBytes']==8*1024**2
 assert result['argv']==['/usr/bin/python3','-B','-m','unittest','-v',*expectedSelectors]
 assert result['returncode']==term['returncode']==expectedRC and not result['timedOut'] and result['signals']==[]
 assert result['knownClosure']=={'pid':'ESRCH','pgid':'ESRCH'}
 assert sha(out)==result['stdoutSHA256'] and sha(err)==result['stderrSHA256']
 assert out.decode()==result['stdout'] and err.decode()==result['stderr']
 assert post['resultSHA256']==resultHash and post['pid']==result['pid'] and post['pgid']==result['pgid']
 assert len(post['observations'])==2 and all(o['pid']==o['pgid']=='ESRCH' for o in post['observations'])
 assert post['observations'][1]['atUnixNS']>post['observations'][0]['atUnixNS']
 assert {r['path']:r['sha256'] for r in post['sourceRows']}==expectedInputs
 assert all(r['exact'] and r['mode']==436 and r['uid']==0 and r['nlink']==1 for r in post['sourceRows'])
 assert post['indexUnchanged']
 for r in pre['physicalInputs']:
  assert r['sha256']==expectedInputs[r['path']] and r['mode']==436 and r['uid']==0 and r['nlink']==1
 terminalLines=[json.loads(x) for x in term['output'].splitlines() if x.strip()]
 assert terminalLines[0]['resultSHA256']==resultHash and terminalLines[0]['returncode']==expectedRC
 text=err.decode()
 if phase=='baseline01':
  assert text.count(' ... FAIL\n')==2 and 'Ran 2 tests in 0.087s' in text and 'FAILED (failures=2)' in text
  assert 'project_graph.py", line 296' in text and 'does not match ""' in text
 else:
  assert text.count(' ... ok\n')==2 and 'Ran 2 tests in 0.123s' in text and text.endswith('\nOK\n')
  summary=json.loads((D/'SUMMARY.json').read_bytes())
  assert terminalLines[1]['summarySHA256']==sha((D/'SUMMARY.json').read_bytes()) and summary['success']
 results.append({'phase':phase,'resultSHA256':resultHash,'stderrSHA256':sha(err),'returncode':expectedRC,'methods':expectedSelectors,'outcomes':'2 FAIL' if expectedRC else '2 PASS','unittestSeconds':0.087 if expectedRC else 0.123,'commandWallSeconds':result['elapsedSeconds'],'pid':result['pid'],'pgid':result['pgid'],'originalSinglePostWaitObservation':result['knownClosure'],'separateAuthorPairedObservations':post['observations'],'all15PrePostSourceRowsExact':True,'indexUnchanged':True,'originalDriverSameBytes':sha((D/'RUN.py').read_bytes())==driver['driverSHA256'],'freeBytes':pre['freeBytes'],'memAvailableBytes':pre['memAvailableBytes'],'python':pre['python'],'terminalSHA256':sha((D/'GCP-TERMINAL.json').read_bytes()),'postCustodySHA256':sha((D/'POSTRUN-CUSTODY.json').read_bytes()),'signals':[],'timedOut':False})
actualProof=save('ACTUAL-RUN-CHECKS.json',{'runs':results,'baselineToCandidateOnlyInputDelta':owned,'testSourceSHA256':vm['Scripts/CI/IntegrationValidation/test_project_graph.py']['sha256'],'driverSHA256':driver['driverSHA256'],'sourceMethodCount':24,'selectedMethodsPerVector':2,'otherMethodsThisCut':'22 NOT_RUN','native':'NOT_RUN','reviewerExecutionCount':0,'scopeLimits':['Actual original driver has one post-wait ESRCH observation. The additional paired observations are separate author custody receipts.','No arbitrary descendant/global idle or independent current machine observation is claimed.','Baseline intentionally failed and exited before the driver success postamble; its separate postrun custody provides its later 15-file/index/known-scope verification.']})
inventory=json.loads((E/'INVENTORY-104-VECTOR.json').read_bytes());reach=json.loads((E/'REACHABILITY-REFS-VECTOR.json').read_bytes())
assert not inventory['candidateMember'] and not reach['candidateMember']
it=(E/'Readset/Scripts/Audit/audit-miniapp-sdk.mjs').read_text()
rt=(E/'Readset/Scripts/Audit/audit_miniapp_reachability.py').read_text()
pt=(E/'Readset/Scripts/CI/IntegrationValidation/project_graph.py').read_text()
et=(E/'Readset/Scripts/ProductSplit/extension_inventory.py').read_text()
def hits(text,needles):
 return [{'line':i+1,'text':l} for i,l in enumerate(text.splitlines()) if any(n in l for n in needles)]
rtree=ast.parse(rt);ptree=ast.parse(pt);etree=ast.parse(et)
parseCalls=[{'line':n.lineno,'call':ast.get_source_segment(rt,n)} for n in ast.walk(rtree) if isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id=='parse_project']
validateCalls=[n.lineno for n in ast.walk(rtree) if isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id=='validate_graph']
assert len(parseCalls)==1 and not validateCalls
assert owned not in it and owned not in rt
parseNode=next(n for n in ptree.body if isinstance(n,ast.FunctionDef) and n.name=='parse_project')
parseBody=ast.get_source_segment(pt,parseNode)
assert not any(k in parseBody for k in ['open(','read_text(','read_bytes(','json.load','provider_manifest'])
topIo=[]
def outsideDefinitions(node):
 if isinstance(node,(ast.FunctionDef,ast.AsyncFunctionDef,ast.ClassDef)):return
 if isinstance(node,ast.Call):
  seg=ast.get_source_segment(et,node)
  if any(k in seg for k in ['read_text','read_bytes','open(','glob(','json.load']):topIo.append({'line':node.lineno,'source':seg})
 for child in ast.iter_child_nodes(node):outsideDefinitions(child)
for node in etree.body:outsideDefinitions(node)
assert not topIo
audit=save('AUDIT-DEPENDENCY-REVIEW.json',{
 'scope':'Fixed 7c2454 original producers and this one JSON delta only. No producer/import/validator execution.',
 'candidatePath':owned,'inventory104Membership':False,'reachabilitySourceRefsMembership':False,
 'inventoryEvidence':{'vectorSHA256':sha((E/'INVENTORY-104-VECTOR.json').read_bytes()),'producerSHA256':sha(it.encode()),'route':'The source()/json() functions record their explicit source bytes in the inventory. Relative TS export traversal is confined to .ts/.tsx/index.ts routes; the reviewed runtime/Expo/manifest helpers use the supplied source functions and fixed maps. The CI provider JSON is outside these paths.','sourceLines':hits(it,["from './","async function source","async function json","inspectTS(","readFile(","uncommittedSourcePaths","sourceCommit"]),'helpers':[{'path':r['path'],'sha256':r['sha256']} for r in json.loads((E/'IMPORT-CLOSURE-READSET.json').read_bytes())['files'] if r['path'].endswith('.mjs')]},
 'reachabilityEvidence':{'vectorSHA256':sha((E/'REACHABILITY-REFS-VECTOR.json').read_bytes()),'producerSHA256':sha(rt.encode()),'parseCalls':parseCalls,'validateGraphCalls':validateCalls,'parserHasNoIOOrProviderConsumption':True,'projectGraphSHA256':sha(pt.encode()),'projectGraphImportBoundary':hits(pt,['import','sys.path.insert','def parse_project','def validate_graph','provider_manifest["products"]']),'extensionInventorySHA256':sha(et.encode()),'extensionInventoryImportTopLevelFileReads':topIo,'sourceLines':hits(rt,['from Scripts.CI.IntegrationValidation.project_graph','ls-files','endswith(".swift")','suffix == ".swift"','parse_project(','uncommittedSourcePaths','rev-parse','sourceCommit'])},
 'directConsumers':'Existing graph-validation tests and integration validator routes do consume this JSON. The shared module import does not make reachability invoke those routes.',
 'provenanceCaveat':'Both audits enumerate tracked/status paths and record Git HEAD. This metadata change can appear in generic Git status, but it does not enter their filtered source-drift lists. A later commit has a different HEAD; old receipts retain their actual sourceCommit and are not relabeled as a run on the new commit.',
 'conclusion':'No content-dependent inventory or reachability change is required by this sole provider JSON correction. Root can retain the original source-specific audit evidence without replay; this does not qualify a changed producer or additional source delta.',
 'originalProducerExecutions':0,'macCalls':0})
print(json.dumps({'proofs':proofs+[actualProof,audit],'summary':{'declared':len(graph['declaredRows']),'linked':len(graph['linkedRows']),'otherFrameworks':len(graph['nonProductFrameworkRows']),'orderedIDsEqual':graph['orderedProductIDVectorsEqual'],'copiedOrigins':len(json.loads((E/'COPIED-ORIGINS.json').read_bytes())['rows']),'rawRuns':[{k:r[k] for k in ['phase','resultSHA256','outcomes','pid','pgid','freeBytes','memAvailableBytes']} for r in results]},'resourceMaxRSSBytes':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024},ensure_ascii=False))
