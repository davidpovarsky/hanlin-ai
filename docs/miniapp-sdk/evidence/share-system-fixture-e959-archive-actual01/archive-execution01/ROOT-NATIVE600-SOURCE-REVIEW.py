import json,sys,hashlib,pathlib,ast,os,datetime
mf=json.loads(sys.argv[1]);data={v['path']:v['content'].encode() for v in map(json.loads,sys.argv[3:])};diag=json.loads(sys.argv[2])
def h(b):return hashlib.sha256(b).hexdigest()
assert len(data)==mf['payloadCount']==11
for row in mf['files']:
 b=data[row['path']];assert len(b)==row['bytes'] and h(b)==row['sha256']
 assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==row['git']
 if row['path'].endswith('.py'):ast.parse(b,filename=row['path'])
B=pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3')
H=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
orig={'build-runner.py':B/'share-system-fixture-source-restoration-proposal01/immutable01/OriginalAudit/OriginalFixture/build-runner.py','phase_guard.py':B/'source59-owned80-successor-source01/controller/phase_guard.py','run_native.py':H/'sdk-1f1-native-phase-a-source01/immutable02/controller/run_native.py','resource_probe.py':H/'sdk-1f1-native-phase-a-source01/immutable02/controller/resource_probe.py','owned_workers.py':B/'source59-owned80-successor-source01/controller/owned_workers.py','qualification_contract.py':H/'share-system-fixture-e959-apple-controls-source01/qualification-source01/qualification_contract.py'}
inv=json.loads(data['WHOLE-INVERSES.json']);result=[]
for row in inv['rows']:
 cur=data[row['path']];assert h(cur)==row['candidateSHA256'];count=0
 for op in reversed(row['operations']):
  assert h(cur)==op['postSHA256'];old=op['before'].encode();new=op['after'].encode()
  for off in sorted(op['afterByteOffsets'],reverse=True):
   assert cur[off:off+len(new)]==new,(row['path'],off)
   cur=cur[:off]+old+cur[off+len(new):];count+=1
  assert h(cur)==op['preSHA256']
  for off in op['beforeByteOffsets']:assert cur[off:off+len(old)]==old
 original=orig[row['path']].read_bytes()
 assert cur==original and h(original)==row['originalSHA256'] and len(row['operations'])==row['groups']
 result.append({'path':row['path'],'groups':row['groups'],'spans':count,'originalPath':str(orig[row['path']]),'originalBytes':len(original),'originalSHA256':h(original),'wholeInverseExact':True})
for row in inv['unchanged']:assert data[row['path']]==orig[row['path']].read_bytes() and h(data[row['path']])==row['sha256']
guard=data['phase_guard.py'].decode();worker=data['build-runner.py'].decode()
assert 'cfg["budgetSeconds"]==600' in guard and 'soft=cfg["deadlineClock"]-3;hard=cfg["deadlineClock"]' in guard
oldworker=orig['build-runner.py'].read_text();start='with (base/"build.log").open("w") as log:';end='text=(base/"build.log").read_text()'
span=lambda s:s[s.index(start):s.index(end)]
assert span(worker)==span(oldworker)
review={'status':'ROOT_NATIVE600_COMPLETE_SOURCE_REVIEW_CLEAR_WITH_LATER_BINDINGS_PENDING','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'payloadCount':len(data),'payloadBytes':sum(map(len,data.values())),'rows':result,'unchanged':inv['unchanged'],'totalGroups':sum(x['groups'] for x in result),'totalSpans':sum(x['spans'] for x in result),'workerProcessSpanBytes':len(span(worker).encode()),'workerProcessSpanSHA256':h(span(worker).encode()),'guardianSeconds':600,'workerSeconds':360,'workerTERMSeconds':10,'workerKILLSeconds':10,'jobs':2,'nativeExecution':'NOT_RUN','sourceSemanticReview':'Root read complete worker, guardian, and40023B controller. Exact native identity and result-code gates, current tool/source pins, source and generated outputs equality, independent registered group and compiler closure retained. No source blocker for this frozen packet; actual stage/manual/generation/overlay/cache/materialization/outer transport/Root authority remain pending.','knownLaterMac1Join':'run_native.py historical CONTROLLER-MANIFEST2106/SHA959ee must bind actual Mac1 successor ee9bc via separate reviewed literal delta before native. This frozen parent is not current native admission.','priorDiagnostic':'Root initial static verifier used an absent qualification-file locator under immutable01/Source; no proof write or candidate execution. Existing original physical path independently recovered from peer8a9. Full failure metadata retained.','peerGit':'8a9ad1e68b1520959c511dd19ea248b6ef112ebc'}
assert review['totalGroups']==64 and review['totalSpans']==74
D=pathlib.Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-archive-execution01')
for name,b in [('ROOT-NATIVE600-SOURCE-REVIEW.json',(json.dumps(review,indent=2)+'\n').encode()),('ROOT-NATIVE600-SOURCE-REVIEW.py',pathlib.Path(__file__).read_bytes()),('ROOT-NATIVE600-LOCATOR-DIAGNOSTIC.json',(json.dumps(diag,indent=2)+'\n').encode())]:
 p=D/name;assert not p.exists()
 with os.fdopen(os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'wb') as f:f.write(b)
 print(json.dumps({'path':str(p),'bytes':len(b),'sha256':h(b)}))
print(json.dumps({'status':review['status'],'groups':64,'spans':74,'nativeExecution':'NOT_RUN'}))
