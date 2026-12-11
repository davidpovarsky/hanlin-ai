import pathlib,json,hashlib,ast,difflib,datetime
root=pathlib.Path('/Users/m1/builds/hanlin-linux-remaining53-outer-preparation-ff770f81');pending=root/'pending-review';dest=root/'bound-review'
def sha(b):return hashlib.sha256(b).hexdigest()
def enc(v):return (json.dumps(v,indent=2,sort_keys=True)+'\n').encode()
review=pathlib.Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81/closed/remaining53-source-review.json')
review_raw=review.read_bytes();digest='595326486bc9d23a8df738c17ba65f0a4e18a4012bf419e7c063bd34956042b0'
assert len(review_raw)==36702 and sha(review_raw)==digest
json.loads(review_raw)
pm_raw=(pending/'manifest.json').read_bytes()
assert sha(pm_raw)=='4cc503684cc849779773ca76f8f859ebce0e40df09916fb1ed2d24c89e546322'
pm=json.loads(pm_raw);pm_files={x['path']:x for x in pm['files']}
def frozen(name):
 raw=(pending/name).read_bytes();r=pm_files[name];assert len(raw)==r['bytes'] and sha(raw)==r['sha256'];return raw
baseline=frozen('original-unit6-dispatch.py.txt').decode()
plan=json.loads(frozen('preparation.json'));assert plan['status']=='SOURCE_PREPARED_NEW_REVIEW_HASH_UNBOUND_NOT_DISPATCHED'
assert plan['newSourceReview']['path']==str(review) and plan['newSourceReview']['sha256'] is None
assert plan['sourceCommit']=='5773ba9be29a93161c055f54b399319abdff7986'
assert not dest.exists();dest.mkdir(mode=0o700)
files={};profiles=[]
def save(name,b):
 with (dest/name).open('xb') as f:f.write(b)
 (dest/name).chmod(0o444);files[name]={'bytes':len(b),'sha256':sha(b)}
def norm(s):
 t=ast.parse(s)
 for n in ast.walk(t):
  if isinstance(n,ast.Constant) and isinstance(n.value,str):n.value='<string literal>'
 return ast.dump(t,include_attributes=False)
for row in plan['profiles']:
 origin=row['profile'];name=origin+'-dispatch.template.py';old=frozen(name).decode()
 placeholder='PENDING_NEW_ATTRIBUTED_SOURCE_REVIEW_SHA256'
 assert old.count(placeholder)==1
 new=old.replace(placeholder,digest)
 assert new.replace(digest,placeholder)==old
 assert norm(new)==norm(old)==norm(baseline)
 a=list(ast.walk(ast.parse(old)));b=list(ast.walk(ast.parse(new)));changes=[]
 for left,right in zip(a,b):
  if isinstance(left,ast.Constant) and left.value!=right.value:
   assert isinstance(left.value,str) and isinstance(right.value,str)
   changes.append({'line':left.lineno,'before':left.value,'after':right.value})
 assert len(changes)==1 and changes[0]['before']==placeholder and changes[0]['after']==digest
 oldproof=json.loads(frozen(origin+'-identity-proof.json'));proof=dict(oldproof)
 proof.update({'status':'SOURCE_PREPARED_NEW_REVIEW_BOUND_NOT_DISPATCHED','reviewSHA256':digest,'reviewBytes':len(review_raw),'reviewFileReadOrCopied':{'readForExactHashOnly':True,'copied':False},'pendingTemplateSHA256':sha(old.encode()),'pendingToBoundChangedStringLiterals':changes})
 for item in proof['changedStringLiterals']:
  if item['after']==placeholder:item['after']=digest
 assert len(proof['changedStringLiterals'])==10
 outname=origin+'-dispatch.py';save(outname,new.encode())
 delta=''.join(difflib.unified_diff(baseline.splitlines(True),new.splitlines(True),fromfile='original-unit6-dispatch.py.txt',tofile=outname)).encode()
 save(origin+'-literal-delta.patch',delta)
 bindingdelta=''.join(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile='pending-review/'+name,tofile='bound-review/'+outname)).encode()
 save(origin+'-review-binding.patch',bindingdelta)
 save(origin+'-identity-proof.json',enc(proof))
 unit=next(n.value.value for n in ast.walk(ast.parse(new)) if isinstance(n,ast.Dict) for k,n in [] ) if False else 'ORIGINAL_'+origin.upper()+'_LOCAL_INPUTS_PROFILE'
 assert repr(unit) in new
 profiles.append(dict(row,path=str(dest/outname),bytes=len(new.encode()),sha256=sha(new.encode()),literalDiffSHA256=sha(delta),proofSHA256=files[origin+'-identity-proof.json']['sha256'],reviewBindingPending=False,unit=unit,plannedActualDispatchFile=row['outerRoot']+'/dispatch.py'))
bound=dict(plan)
bound.update({'status':'SOURCE_PREPARED_NEW_REVIEW_BOUND_NOT_DISPATCHED','profiles':profiles,'newSourceReview':{'path':str(review),'pathConfirmedByReviewer':True,'sha256':digest,'bytes':len(review_raw),'sourceReviewDispositionAsHandedOff':'NO_BLOCKING_SOURCE_FINDINGS_FOR_SEVEN_FIXED_PROFILES','approvalForCollectionClaimed':False,'hashVerifiedWithoutRepeatingReview':True,'copied':False},'pendingFreezeSHA256':sha(pm_raw),'pendingFreezeUnchanged':True,'bindingOnlyDelta':'One expectedReview string literal per template; no other source byte changes.','rootReportAcceptanceCapacityAuthorizationPending':True,'boundAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()})
save('preparation.json',enc(bound));save('original-unit6-dispatch.py.txt',baseline.encode())
save('bind-review-source.py',pathlib.Path(__file__).read_bytes())
readme="# Seven original outers with the new source review bound\n\nThe new attributed source review at the confirmed canonical private path is hash-bound as 595326486bc9d23a8df738c17ba65f0a4e18a4012bf419e7c063bd34956042b0 (36702 bytes). It was read only to verify those bytes; its analysis was not rerun and its bundle was not copied. Root still owns report acceptance, publication, fresh capacity and execution authorization.\n\nEach bound outer changes exactly one expectedReview string from its immutable pending template. There remain exactly ten string changes from original UNIT6 outer bc548775. Imports, non-string constants and normalized control AST are unchanged; the original minimal environment, argv line and entire Popen/wait/signals/cleanup/closeout suffix remain byte-equal. Pending-review remains immutable.\n\nThe exact order is ada1, bash3, gcc-01 first30, gcc-02 final15, git2, openssl1, zstd1. Stop after the first nonaccepting or unknown result. GCC profile labels retain their hyphens, and the subsets are fixed/disjoint with no ancillary requests. The actual outer copies itself to dispatch.py within each declared private outer directory.\n\nLimits remain20-second requests;570+30 collector seconds;600-second outer wait plus original10/5 cleanup;660-second proposed Sentinel bound;1 MiB decoded/file,2 MiB response/file,8 MiB decoded/profile,16 MiB responses/profile and64 MiB owned/profile. Total planned envelope is512 MiB (7x64 MiB plus64 MiB margin), with no current capacity observation or new monitor.\n\nFor each later separately authorized operation, root passes the exact bound wrapper source to the existing Sentinel python3 route with proposed660-second timeout and verifies its retained hash. The unchanged wrapper itself supplies nice19, Xcode python3 and the exact source/spec/commit arguments. No retry, alternate source or standalone batch runner is introduced.\n\nNo collector or outer was imported/executed. No actual output/dispatch directory was inspected or created. No network/API, runtime/test, capacity or source-worktree mutation occurred. These files are source preparation, not execution approval. Actual custody remains148/266; all product/distribution/completeness/security/legal gates remain false.\n"
save('README.md',readme.encode())
m={'schema':1,'status':bound['status'],'files':[dict(path=name,**row) for name,row in sorted(files.items())],'payloadBytes':sum(x['bytes'] for x in files.values()),'pendingManifestSHA256':sha(pm_raw),'reviewSHA256':digest}
mb=enc(m)
with (dest/'manifest.json').open('xb') as f:f.write(mb)
(dest/'manifest.json').chmod(0o444);dest.chmod(0o555)
print(json.dumps({'status':bound['status'],'directory':str(dest),'profiles':profiles,'review':bound['newSourceReview'],'manifest':{'bytes':len(mb),'sha256':sha(mb)},'fileCount':len(files)+1,'totalBytesIncludingManifest':m['payloadBytes']+len(mb),'sourceCommit':bound['sourceCommit'],'totalPlannedEnvelopeBytes':536870912,'pendingUnchanged':True,'actualOperations':0},sort_keys=True))
