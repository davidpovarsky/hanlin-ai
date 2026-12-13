from pathlib import Path
import os,json,hashlib,datetime,subprocess
assert os.getuid()==os.geteuid()==501
U=Path('/Users/m1/builds/hanlin-integration-unit-host-7d404929');S=U/'source'
E=U/'evidence/live-intervention-failed2-native-6eb62b84'
current='6eb62b84293d676f8cb4fb8a3840a73cd080ac1b';old='65554f1d3ab34439c406540efaa2c092af08c65e'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
bindings={
U/'evidence/live-intervention-failed2-qualified-6eb62b84/QUALIFIED-PASS2.json':'140685f7282416048513347d8d97f9c19af5d02328e533c694fe613dfa863bdd',
U/'closed-live-intervention-failed2-custody-6eb62b84/CUSTODY.json':'67594fb1fb519c7e373d6882b55f0485073544627ca6c5b29354a28c79dbfa36',
U/'evidence/diagnostics-intervention41-qualified-65554f1d/QUALIFIED-PASS41-FINAL.json':'28ec3e97c2a0a590ee10a6044f64ba591332634fdb0c95ca1bae2156e7cccc35',
U/'evidence/peer-native41-identity-20261207/REVIEW.json':'3b57e719b58643b07f5d6153d2167a1615b04f20f2cbc6dd6659dbdc5025d003',
U/'closed-diagnostics-intervention43-partial-custody-65554f1d/CUSTODY.json':'0d39ecd0d46a27c13f5be939d0931e5894b9cc0ddaf3af50e142854ce8298f79',
E/'PRIOR41-SOURCE-IMPACT.json':'1c9bb7bb20ab2d9a3d5c7cb9af3405dca99cb0f7ec78240459251c6624ea185c',
E/'ROOT-REVIEW.json':'98b3a0df0fdabac4747a6b8cd1ad2b5ac6b700ae0e3379938647a46a83263c91',
E/'NEXT-SOURCE-CLOSURE.json':'ca52a4520d466eae5558659d63da47faa033cf5253b7718e0bf12d8974fea6f8'}
for p,h in bindings.items():assert sha(p)==h,(str(p),sha(p))
paths=list(bindings);new=json.loads(paths[0].read_text());custody=json.loads(paths[1].read_text());prior=json.loads(paths[2].read_text());impact=json.loads(paths[5].read_text())
priorSourceReadbacks=[]
for q in [new,prior]:
 for b in q['bindings']:
  originalPath=Path(b['path']);readPath=originalPath
  if q is prior and originalPath.is_relative_to(S):
   readPath=U/'closed-diagnostics-intervention43-partial-custody-65554f1d/source-delta'/originalPath.relative_to(S)
   priorSourceReadbacks.append({'originalLivePath':str(originalPath),'frozenOriginalPath':str(readPath),'sha256':b['sha256']})
  assert sha(readPath)==b['sha256'],str(readPath)
assert new['status']=='ORIGINAL_NATIVE_FAILED2_QUALIFIED_PASS' and new['source']==current and new['actualInvocations']==2 and new['passedInvocations']==2
assert custody['status']=='CLOSED_NATIVE_FAILED2_CUSTODY_VERIFIED' and custody['source']==current and custody['allOriginalGroupsEmpty'] and custody['pinsUntouched'] and custody['sourceUnchanged']
assert custody['noPayloadDataCopyFallback'] and all(x['result']['data_bytes_copied']==0 and x['result']['events']['data_fallback_attempts']==0 for x in custody['cloneOperations'])
for p,h in custody['criticalProducts'].items():assert sha(p)==h,p
assert sha(custody['descriptor']['path'])==custody['descriptor']['sha256']
for p,h in custody['pins'].items():assert sha(p)==h
assert prior['source']==old and prior['overallNativeGate']=='FAILED' and prior['passedInvocations']==41 and prior['failedInvocations']==2
assert impact['source']==current and impact['priorSource']==old and impact['retainedCount']==41 and impact['replayCount']==0
assert impact['retainedInvocations']==prior['qualifiedPasses']
assert impact['allProductionAndOtherGitPathsByteIdentical'] and impact['onlyChangedMethods']==[x['method'] for x in prior['failedCases']]
def git(*a):return subprocess.check_output(['/usr/bin/git','-C',str(S),*a],text=True,timeout=30).strip()
assert git('rev-parse','HEAD')==current and not git('status','--porcelain')
changed=git('diff','--name-only',old,current).splitlines()
assert changed==['AI_HLYTests/HanlinConversationLiveInterventionTests.swift']
assert sha(S/changed[0])=='cc8749829b73dd3caa650c93ce9b880d41c19a9856c7699ec106132384040399'
assert sha(S/'AI_HLYTests/AgentDiagnosticsRefusalReviewTests.swift')==impact['diagnosticsWholeTestFileSHA256']
key=lambda x:(x['method'],json.dumps(x['arguments'],ensure_ascii=False,separators=(',',':')))
reused=prior['qualifiedPasses'];executed=new['observed']
assert len({key(x) for x in reused})==41 and len({key(x) for x in executed})==2
assert {key(x) for x in prior['failedCases']}=={key(x) for x in executed}
assert not ({key(x) for x in reused}&{key(x) for x in executed})
assert {key(x) for x in prior['observed']}=={key(x) for x in reused+executed}
rows=[dict(x,qualificationKind='REUSED_VERIFIED_PASS',executedSource=old,sourceImpactSHA256=bindings[paths[5]]) for x in reused]
rows += [dict(x,qualificationKind='EXECUTED_PASS',executedSource=current) for x in executed]
assert len(rows)==43 and len({x['method'] for x in rows})==17 and all(x['status']=='Passed' for x in rows)
counts={}
for suite in ['AgentDiagnosticsRefusalReviewTests','HanlinConversationLiveInterventionTests']:
 ss=[x for x in rows if x['method'].startswith(suite+'/')]
 counts[suite]={'methods':len({x['method'] for x in ss}),'qualifiedInvocations':len(ss),'executedCurrent':sum(x['qualificationKind']=='EXECUTED_PASS' for x in ss),'reusedVerified':sum(x['qualificationKind']=='REUSED_VERIFIED_PASS' for x in ss)}
assert counts['AgentDiagnosticsRefusalReviewTests']['qualifiedInvocations']==21 and counts['HanlinConversationLiveInterventionTests']['qualifiedInvocations']==22
out={'schemaVersion':'hanlin.diagnostics-intervention43.source-qualified.v1','status':'SOURCE_QUALIFIED_43_PASS','source':current,'tree':git('rev-parse','HEAD^{tree}'),'qualifiedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'methodCount':17,'qualifiedInvocationCount':43,'executedCurrentInvocations':2,'reusedVerifiedInvocations':41,'failedCurrentInvocations':0,'featureCounts':counts,'casewiseQualification':rows,'bindings':[{'path':str(p),'sha256':h} for p,h in bindings.items()],'currentRawQualification':new,'priorSourceBindingsVerifiedInOriginalCustody':priorSourceReadbacks,'priorStrictStatusRetained':'FAILED','historicalFailuresRetained':prior['failedCases'],'currentCustody':{'path':str(paths[1]),'sha256':bindings[paths[1]],'productEntries':custody['productEntries'],'productBytes':custody['productBytes'],'allOriginalGroupsEmpty':True},'priorCustody':prior['closedCustody'],'priorIndependentIdentityReview':prior['independentIdentityReview'],'allPrior41MethodsAndHelpersUnchanged':True,'nativeInvocationsPerformedByThisQualification':0,'replayedAcceptedInvocations':0,'aggregateUniqueCountIncrementClaim':None,'limits':'Exact original app-host component qualification only. Current native run executed only2 prior-failed selectors; prior41 are individually source-impact qualified at their original655 run. The original43 strict FAILED receipt and both raw failures are preserved. No claim that43 ran together successfully, no Main UI/provider/account/whole-Next acceptance, and no global aggregate count change asserted here.'}
Q=U/'evidence/diagnostics-intervention43-qualified-6eb62b84';assert not Q.exists();Q.mkdir(mode=0o700)
p=Q/'QUALIFICATION.json';p.write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({'path':str(p),'sha256':sha(p),'source':current,'methodCount':17,'qualified':43,'executed':2,'reused':41,'featureCounts':counts}))