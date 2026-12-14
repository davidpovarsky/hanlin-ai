import pathlib,json,hashlib,ast,difflib,datetime
root=pathlib.Path('/Users/m1/builds/hanlin-linux-remaining53-outer-preparation-ff770f81')
intake=json.loads((root/'source-intake.json').read_text());batch_intake=json.loads((root/'batch-intake.json').read_text())
base_record=intake['originalOuter'];baseline=base_record['text'];assert len(baseline.encode())==4117 and hashlib.sha256(baseline.encode()).hexdigest()=='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
batch_raw=batch_intake['batch-plan.json']['text'].encode();manifest_raw=batch_intake['manifest.json']['text'].encode()
assert hashlib.sha256(batch_raw).hexdigest()=='9223ff51fbf60bd3121f24fb5a420ef708413e19da4d678d746f6e8b8f3e6553'
assert hashlib.sha256(manifest_raw).hexdigest()=='31549db321b763bb7438ca85ba5f7d150fb0592a5ddd9ea9e8b65e040d3aee9c'
batch=json.loads(batch_raw);sm={r['path']:r for r in json.loads(manifest_raw)['files']}
head='5773ba9be29a93161c055f54b399319abdff7986';prefix='docs/runtime/linux/remaining53-local-source-20261209'
review_path='/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81/closed/remaining53-source-review.json'
review_hash='PENDING_NEW_ATTRIBUTED_SOURCE_REVIEW_SHA256'
assert [r['profile'] for r in batch['profilesInRootDecisionOrder']]==['ada','bash','gcc-01','gcc-02','git','openssl','zstd']
assert [r['inputCount'] for r in batch['profilesInRootDecisionOrder']]==[1,3,30,15,2,1,1]
assert batch['maximumTotalRequestsIfAllPredecessorsPass']==53
assert all(0 < r['inputCount'] <= 30 for r in batch['profilesInRootDecisionOrder'])
assert batch['gccSubsetProof']['unionCount']==45 and batch['gccSubsetProof']['intersection']==[]
assert batch['ancillaryRequestsPerProfile']==0
assert batch['proposedBatchFreeSpaceEnvelopeBytes']==536870912==7*67108864+67108864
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
 assert [ast.dump(n,include_attributes=False) for n in ast.parse(text).body if isinstance(n,(ast.Import,ast.ImportFrom))]==[ast.dump(n,include_attributes=False) for n in ast.parse(baseline).body if isinstance(n,(ast.Import,ast.ImportFrom))]
 assert not [n for n in ast.parse(text).body if isinstance(n,(ast.FunctionDef,ast.ClassDef))]
 execution_marker="with (outer/'collector.stdout').open('xb') as stdout"
 assert text[text.index(execution_marker):]==baseline[baseline.index(execution_marker):]
 assert next(x for x in text.splitlines() if x.startswith('env='))==next(x for x in baseline.splitlines() if x.startswith('env='))
 assert next(x for x in text.splitlines() if x.startswith('argv='))==next(x for x in baseline.splitlines() if x.startswith('argv='))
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
 proof={'schema':1,'profile':origin,'status':'SOURCE_PREPARED_NEW_REVIEW_HASH_UNBOUND','sourceCommit':head,'sourceSHA256':row['collectorSHA256'],'specSHA256':row['specificationSHA256'],'planSHA256':row['planSHA256'],'baselineSHA256':base_record['sha256'],'controlASTUnchangedAfterStringNormalization':True,'allNonStringLiteralsUnchanged':True,'importASTUnchanged':True,'outerFunctionOrClassCount':0,'minimalEnvironmentLineByteEqual':True,'collectorArgvLineByteEqual':True,'subprocessWaitSignalCleanupAndCloseoutSuffixByteEqual':True,'executionSuffixSHA256':sha(text[text.index(execution_marker):].encode()),'changedStringLiteralCount':10,'changedStringLiterals':differences,'reviewPath':review_path,'reviewSHA256':None,'reviewBytes':None,'reviewFileReadOrCopied':False,'outputRoot':row['outputRoot'],'outerRoot':row['outerRoot'],'collectorOrOuterExecuted':False,'capacityObserved':False,'actualDirectoriesCreatedOrInspected':False}
 write(origin+'-identity-proof.json',enc(proof))
 profiles.append({'profile':origin,'inputCount':row['inputCount'],'path':str(dest/name),**files[name],'literalDiffSHA256':sha(delta),'proofSHA256':files[origin+'-identity-proof.json']['sha256'],'outputRoot':row['outputRoot'],'outerRoot':row['outerRoot'],'reviewBindingPending':True})
write('original-unit6-dispatch.py.txt',baseline.encode())
write('prior-prepare-outers.py.txt',intake['priorPreparation']['text'].encode())
plan={'schema':1,'status':'SOURCE_PREPARED_NEW_REVIEW_HASH_UNBOUND_NOT_DISPATCHED','sourceCommit':head,'sourceManifestSHA256':sha(manifest_raw),'batchPlanSHA256':sha(batch_raw),'baselineSHA256':base_record['sha256'],'priorPreparationMethodSHA256':intake['priorPreparation']['sha256'],'profiles':profiles,'fixedOrder':['ada','bash','gcc-01','gcc-02','git','openssl','zstd'],'newSourceReview':{'path':review_path,'pathConfirmedByReviewer':True,'sha256':None,'bytes':None,'approvalClaimed':False,'readOrCopied':False},'serialStopAfterFirstNonAcceptingOrUnknown':True,'maximumOriginalRequestsPerProfile':30,'ancillaryRequestsPerProfile':0,'gccDisjointSubsetCounts':[30,15],'maximumRequestsIfAllPredecessorsPass':53,'requestSeconds':20,'collectorWorkSeconds':570,'collectorCloseoutSeconds':30,'outerChildWaitSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'proposedSentinelTimeoutSeconds':660,'maximumDecodedBytesPerFile':1048576,'maximumAggregateDecodedBytesPerProfile':8388608,'maximumAggregateResponseBytesPerProfile':16777216,'maximumResponseBytesPerFile':2097152,'maximumOwnedStorageBytesPerProfile':67108864,'sevenProfileOwnedCapBytes':469762048,'additionalMarginBytes':67108864,'totalPlannedEnvelopeBytes':536870912,'envelopeIsPlannedNotObserved':True,'rootPublicationAndFreshAuthorizationRequired':True,'sourceOrActualDirectoriesMutated':False,'networkRequests':0,'importsOrExecutionsOfCollectorOrOuter':0,'tests':0}
write('preparation.json',enc(plan))
write('README.md',"# Seven original outer templates: review binding pending\n\nThese are source-only templates in the fixed order ada (1), bash (3), GCC first30, GCC final15, git (2), openssl (1), and zstd (1). Each differs from the original UNIT6 outer bc548775 by exactly ten string literals. Imports, non-string literals, control AST, minimal child environment, nice19, 600-second child wait and 10/5-second cleanup grace remain unchanged. Source/spec/plan identities and the whole batch manifest bind clean source5773ba9.\n\nThe intended report path is confirmed by the reviewer, but the report is not yet closed or approved. Its hash remains the explicit non-digest PENDING_NEW_ATTRIBUTED_SOURCE_REVIEW_SHA256, which cannot satisfy the original SHA assertion. Do not invoke these templates. Root must use only the newly closed attributed source review. Its exact actual path/hash must be bound in separate successor files; this pending set stays immutable.\n\nThe fixed GCC subsets preserve the original30-request ceiling, with zero ancillary HTTP. These wrappers add no request, source parsing or selection. Each uses the collector’s already-frozen input allowlist and paths. All profile limits remain20 seconds/request,570 seconds work plus30 seconds closure,1 MiB decoded/file,2 MiB response/file,8 MiB decoded/profile,16 MiB responses/profile and64 MiB owned/profile. The Sentinel660-second timeout is separately proposed. Seven output allowances of64 MiB plus64 MiB margin total512 MiB. No current capacity is observed or authorized by this preparation.\n\nRoot alone dispatches each original outer after source-review acceptance, exact review/HEAD/hash binding, publication and live capacity authorization. Start only the next listed profile after its predecessor’s saved terminal and exact acceptance/cleanup closeout pass. Stop after the first failure or unknown outcome. There is no batch runner, new scheduler, retry or alternate source.\n\nFor a later authorized operation, root uses the exact bound wrapper source with the established Sentinel python3 route and proposed660-second bound. The original wrapper supplies the fixed /usr/bin/nice -n19, Xcode python3, --execute-authorized-once, --expected-commit and --expected-spec-sha256 arguments and the unchanged credential-free child environment. Do not add request flags, substitute a different collector, or invoke the current pending templates.\n\nPreparation reads immutable saved source and records only. No collector or outer import/execution, actual-output/outer directory probe or creation, capacity query, network request, test, archive operation, native action or source-worktree mutation occurred. Actual custody remains148/266; the source batch’s201 is hypothetical until future verified collection. Product, completeness, legal/security and distribution acceptance remain false.\n".encode('utf-8'))
write('prepare-pending-source.py',pathlib.Path(__file__).read_bytes())
manifest={'schema':1,'status':plan['status'],'files':[dict(path=name,**value) for name,value in sorted(files.items())],'payloadBytes':sum(x['bytes'] for x in files.values())}
m=enc(manifest)
with (dest/'manifest.json').open('xb') as f:f.write(m)
(dest/'manifest.json').chmod(0o444);dest.chmod(0o555)
print(json.dumps({'status':plan['status'],'preparationRoot':str(dest),'profiles':profiles,'manifest':{'bytes':len(m),'sha256':sha(m)},'fileCount':len(files)+1,'totalBytesIncludingManifest':manifest['payloadBytes']+len(m),'totalPlannedEnvelopeBytes':536870912,'reviewHash':None,'actualOperations':0},sort_keys=True))
