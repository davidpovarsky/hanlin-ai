import pathlib,json,hashlib,ast,difflib,datetime
root=pathlib.Path('/Users/m1/builds/hanlin-linux-baselayout-icu-node-outer-preparation-ff770f81')
intake=json.loads((root/'source-intake.json').read_text());batch_intake=json.loads((root/'batch-intake.json').read_text())
base_record=intake['originalOuter'];baseline=base_record['text'];assert len(baseline.encode())==4117 and hashlib.sha256(baseline.encode()).hexdigest()=='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
batch_raw=batch_intake['batch-plan.json']['text'].encode();manifest_raw=batch_intake['manifest.json']['text'].encode()
assert hashlib.sha256(batch_raw).hexdigest()=='15656016dd101bbaaab2f060b5446c84225d97bdd2f05bf45d044a856eb482ac'
assert hashlib.sha256(manifest_raw).hexdigest()=='a623dda4ca2e37e554f13e8a5bb5a3a4fa3cee6335b06fb875aa72782ab9055c'
batch=json.loads(batch_raw);sm={r['path']:r for r in json.loads(manifest_raw)['files']}
head='d30e9ee98b56263bf6fdc29b8bd4020cae36b6d6';prefix='docs/runtime/linux/baselayout-icu-node-local-source-20261209'
review_path='/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/closed/baselayout-icu-node-source-review.json'
review_hash='PENDING_NEW_ATTRIBUTED_SOURCE_REVIEW_SHA256'
assert [r['profile'] for r in batch['profilesInRootDecisionOrder']]==['alpine-baselayout','icu','nodejs']
assert [r['inputCount'] for r in batch['profilesInRootDecisionOrder']]==[12,4,15]
assert batch['maximumTotalRequestsIfAllPredecessorsPass']==31
assert batch['proposedBatchFreeSpaceEnvelopeBytes']==268435456==3*67108864+67108864
assert batch['serialOnly'] is True and batch['stopAfterFirstNonAcceptingOrUnknownOutcome'] is True
def sha(raw):return hashlib.sha256(raw).hexdigest()
def enc(value):return (json.dumps(value,sort_keys=True,indent=2)+'\n').encode()
def norm(s):
 t=ast.parse(s)
 for n in ast.walk(t):
  if isinstance(n,ast.Constant) and isinstance(n.value,str):n.value='<string literal>'
 return ast.dump(t,include_attributes=False)
def once(s,a,b):
 assert s.count(a)==1,(a,s.count(a))
 return s.replace(a,b)
dest=root/'pending-review';assert not dest.exists();dest.mkdir(mode=0o700)
files={};profiles=[]
def write(name,raw):
 with (dest/name).open('xb') as f:f.write(raw)
 (dest/name).chmod(0o444)
 files[name]={'bytes':len(raw),'sha256':sha(raw)}
for row in batch['profilesInRootDecisionOrder']:
 origin=row['profile']
 for name,key in [('collect_support.py','collectorSHA256'),('specification.json','specificationSHA256'),('plan.json','planSHA256')]:
  own=intake[origin+'/'+name];bound=sm[origin+'/'+name]
  assert own['commit']==head and own['path']==prefix+'/'+origin+'/'+name
  assert own['bytes']==bound['bytes'] and own['sha256']==bound['sha256']==row[key]
  if 'text' in own:assert len(own['text'].encode())==own['bytes'] and sha(own['text'].encode())==own['sha256']
 spec=json.loads(intake[origin+'/specification.json']['text']);plan=json.loads(intake[origin+'/plan.json']['text'])
 assert spec['collector_sha256']==row['collectorSHA256'] and spec['output_root']==row['outputRoot']
 assert plan['outputRoot']==row['outputRoot'] and plan['outerRoot']==row['outerRoot'] and plan['inputCount']==row['inputCount']
 assert len(spec['inputs'])==row['inputCount']==spec['limits']['maximum_requests']
 limits=dict(spec['limits']);limits.pop('maximum_requests')
 assert limits==batch['limitsPerProfile']
 constants=intake[origin+'/collect_support.py']['topLevelLiteralConstants']
 assert constants['REQUEST_SECONDS']==20 and constants['WORK_SECONDS']==570 and constants['CAMPAIGN_SECONDS']==600 and constants['MAX_REQUESTS']==row['inputCount']
 text=baseline
 substitutions=[
 ("source=work/'docs/runtime/linux/musl-local-inputs-unit6-20261208/collect_support.py'","source=work/"+repr(prefix+'/'+origin+'/collect_support.py')),
 ("review=source.parent/'source-review/closed/musl-unit6-source-review.json'","review=source.parent/"+repr(review_path)),
 ("expectedHead='8d0ae363524dfd3f16233b7bad224a4143b963a6'","expectedHead="+repr(head)),
 ("expectedSource='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'","expectedSource="+repr(row['collectorSHA256'])),
 ("expectedSpec='44ef15c95cc84c0838e826d0b79d42b9833fc5e7bf24fe92d40a50acc3442da6'","expectedSpec="+repr(row['specificationSHA256'])),
 ("expectedReview='9fea47dde542b3e277afba9cbd9bfcfe41de3712dd3e163f97feaa80a4188b5e'","expectedReview="+repr(review_hash)),
 ("out=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-ff770f81-r1')","out=pathlib.Path("+repr(row['outputRoot'])+")"),
 ("outer=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-unit6-dispatch-ff770f81')","outer=pathlib.Path("+repr(row['outerRoot'])+")"),
 ("UNIT6 original musl local-input source custody","Original "+origin+" local-input source custody"),
 ("'UNIT6_MUSL_ORIGINAL_LOCAL_INPUTS'",repr('ORIGINAL_'+origin.upper()+'_LOCAL_INPUTS_PROFILE'))]
 for a,b in substitutions:text=once(text,a,b)
 assert norm(text)==norm(baseline)
 left=list(ast.walk(ast.parse(baseline)));right=list(ast.walk(ast.parse(text)));assert len(left)==len(right)
 differences=[]
 for a,b in zip(left,right):
  if isinstance(a,ast.Constant) and a.value!=b.value:
   assert isinstance(a.value,str) and isinstance(b.value,str)
   differences.append({'line':a.lineno,'before':a.value,'after':b.value})
 assert len(differences)==10
 assert pathlib.Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')/prefix/origin/pathlib.Path(review_path)==pathlib.Path(review_path)
 name=origin+'-dispatch.template.py';raw=text.encode();write(name,raw)
 delta=''.join(difflib.unified_diff(baseline.splitlines(True),text.splitlines(True),fromfile='original-unit6-dispatch.py.txt',tofile=name)).encode();write(origin+'-literal-delta.patch',delta)
 proof={'schema':1,'profile':origin,'status':'SOURCE_PREPARED_NEW_REVIEW_HASH_UNBOUND','sourceCommit':head,'sourceSHA256':row['collectorSHA256'],'specSHA256':row['specificationSHA256'],'planSHA256':row['planSHA256'],'baselineSHA256':base_record['sha256'],'controlASTUnchangedAfterStringNormalization':True,'allNonStringLiteralsUnchanged':True,'changedStringLiteralCount':10,'changedStringLiterals':differences,'reviewPath':review_path,'reviewSHA256':None,'reviewBytes':None,'reviewFileReadOrCopied':False,'outputRoot':row['outputRoot'],'outerRoot':row['outerRoot'],'collectorOrOuterExecuted':False,'capacityObserved':False,'actualDirectoriesCreatedOrInspected':False}
 write(origin+'-identity-proof.json',enc(proof))
 profiles.append({'profile':origin,'inputCount':row['inputCount'],'path':str(dest/name),**files[name],'literalDiffSHA256':sha(delta),'proofSHA256':files[origin+'-identity-proof.json']['sha256'],'outputRoot':row['outputRoot'],'outerRoot':row['outerRoot'],'reviewBindingPending':True})
write('original-unit6-dispatch.py.txt',baseline.encode())
write('prior-prepare-outers.py.txt',intake['priorPreparation']['text'].encode())
plan={'schema':1,'status':'SOURCE_PREPARED_NEW_REVIEW_HASH_UNBOUND_NOT_DISPATCHED','sourceCommit':head,'sourceManifestSHA256':sha(manifest_raw),'batchPlanSHA256':sha(batch_raw),'baselineSHA256':base_record['sha256'],'priorPreparationMethodSHA256':intake['priorPreparation']['sha256'],'profiles':profiles,'fixedOrder':['alpine-baselayout','icu','nodejs'],'newSourceReview':{'path':review_path,'pathConfirmedByReviewer':True,'sha256':None,'bytes':None,'approvalClaimed':False,'readOrCopied':False},'serialStopAfterFirstNonAcceptingOrUnknown':True,'maximumRequestsIfAllPredecessorsPass':31,'requestSeconds':20,'collectorWorkSeconds':570,'collectorCloseoutSeconds':30,'outerChildWaitSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'proposedSentinelTimeoutSeconds':660,'maximumDecodedBytesPerFile':1048576,'maximumAggregateDecodedBytesPerProfile':8388608,'maximumAggregateResponseBytesPerProfile':16777216,'maximumResponseBytesPerFile':2097152,'maximumOwnedStorageBytesPerProfile':67108864,'threeProfileOwnedCapBytes':201326592,'additionalMarginBytes':67108864,'totalPlannedEnvelopeBytes':268435456,'envelopeIsPlannedNotObserved':True,'rootPublicationAndFreshAuthorizationRequired':True,'sourceOrActualDirectoriesMutated':False,'networkRequests':0,'importsOrExecutionsOfCollectorOrOuter':0,'tests':0}
write('preparation.json',enc(plan))
write('README.md',b"""# Three original outer templates: review binding pending

These are source-only templates for alpine-baselayout (12), ICU (4), and guest nodejs (15), in that fixed serial order. Each differs from original UNIT6 outer bc548775 by exactly ten string literals. Imports, all non-string literals, control AST, minimal child environment, nice19, 600-second child wait and 10/5-second cleanup grace are unchanged. The source/spec/plan identities and whole batch/manifest match frozen d30e9ee9.

The new review path is confirmed by its reviewer, but no report hash or approval is claimed. The explicit non-digest placeholder cannot satisfy the original review SHA assertion. Do not invoke these templates. Only the new closed attributed review may be bound; earlier approvals must not be substituted.

Preserved profile limits: 20 seconds/request, 570 seconds of work plus 30 seconds closure, 1 MiB decoded/file, 8 MiB decoded/profile, 16 MiB responses/profile, and 64 MiB owned/profile. The separately proposed Sentinel timeout is 660 seconds. The total planned disk envelope is 192 MiB for three profiles plus 64 MiB margin, exactly 256 MiB. This is a declared bound, not a current capacity observation or a new aggregate monitor.

Root alone decides each operation after publication, new independent source acceptance, final hash binding and current capacity/authorization. First nonaccepting or unknown outcome stops the sequence. No new batch runner, retry, alternate source, collector import, request, native/test operation, active-directory probe or root/source mutation occurred.
""")
write('prepare-pending-source.py',pathlib.Path(__file__).read_bytes())
manifest={'schema':1,'status':plan['status'],'files':[dict(path=name,**value) for name,value in sorted(files.items())],'payloadBytes':sum(x['bytes'] for x in files.values())}
m=enc(manifest)
with (dest/'manifest.json').open('xb') as f:f.write(m)
(dest/'manifest.json').chmod(0o444);dest.chmod(0o555)
print(json.dumps({'status':plan['status'],'preparationRoot':str(dest),'profiles':profiles,'manifest':{'bytes':len(m),'sha256':sha(m)},'fileCount':len(files)+1,'totalBytesIncludingManifest':manifest['payloadBytes']+len(m),'totalPlannedEnvelopeBytes':268435456,'reviewHash':None,'actualOperations':0},sort_keys=True))
