import os,json,pathlib,hashlib,stat,shutil,datetime,ast
notice_raw="{\"atUTC\": \"2026-12-10T14:52:50.225050+00:00\", \"returncode\": 0, \"stdout\": \"{\\\"ok\\\": true, \\\"id\\\": \\\"msg-ab3d4d38909547bb8df2d257b3a845f0\\\", \\\"created_at\\\": 1796914370, \\\"target\\\": \\\"all\\\"}\\n\", \"stderr\": \"\", \"body\": \"Root authorizes exactly ONE original optional-native-result CANDIDATE after independently classifying the preserved baseline Node1/2PASS5FAIL. E=/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/scriptwidget-optional-native-result-schema-source01; ROOT-BASELINE-CLASSIFICATION149d1af5, source/control41adb576, sourceMF98e79. This finite inclusive GCP256MiB disk/1GiB RAM REPLACES my sole16MiB/128MiB metadata allowance once and is not additive; prior baseline9f3c was released by d997. Replace only owned staged generator43a35a50 with reviewed799cdec2; same testdcf2 and132 other sources remain exact,112 dependencies freshly checked, candidate freeze records actual identities. One original focused Node command expected7 reported outcomes (2 top-level+5 children), original60/5/2/180,8MiB/file,host5GiB/1GiB,no new AS. Preserve all baseline/raw/recorder diagnostics. No full15/readJSON replay, generator CLI/install/Mac/Swift/native/ref/index/config action. Exact original provider and separate paired known-process/input closure required before handback.\", \"rootClassificationSHA256\": \"149d1af5c40a54e3354c8fbd3c44b56ad3f9ae423ff889cc174343c1604b9bb0\", \"freeBytes\": 21043351552, \"memAvailableBytes\": 6724730880, \"coordinationNoRLIMITFSIZEApplied\": true}"
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/scriptwidget-optional-native-result-schema-source01');I=E/'immutable01';W=E/'Repository'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def gate():
 mem=int(next(x for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')).split()[1])*1024
 free=shutil.disk_usage(str(E)).free
 allocated=sum(p.stat().st_blocks*512 for p in E.rglob('*') if p.is_file())
 assert free>=5*1024**3 and mem>=1024**3 and allocated<=256*1024**2
 return {'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeBytes':free,'memAvailableBytes':mem,'allocatedBytes':allocated}
def snap(p,rel):
 s=p.lstat();assert stat.S_ISREG(s.st_mode)
 return {'path':rel,'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
def write_new(p,b):
 p.parent.mkdir(parents=True,exist_ok=True)
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
 with os.fdopen(fd,'wb') as f:f.write(b)
 assert p.read_bytes()==b
def doc(p,x):write_new(p,(json.dumps(x,indent=2)+'\n').encode())
for p,d in [(I/'MANIFEST.json','98e79ddb9a70aa6d4110484b9480f161c7031fd15e59c0c379866271e534a491'),(E/'root-review01/ROOT-BASELINE-CLASSIFICATION.json','149d1af5c40a54e3354c8fbd3c44b56ad3f9ae423ff889cc174343c1604b9bb0'),(E/'BASELINE-SOURCE-FREEZE.json','003e5e7d339d4bbc98e9cfa0704eb4edac65683989ae3b878b3caccf25c93b1d'),(E/'DEPENDENCIES.json','d6c63886066ebe5ead77e2fe7f985c88e54b05e0aa3df63d12728adb0edd228e'),(E/'PLAN.json','224e73e914c89173935b07fac2ca154d9122b2dc6fd6d173feae4b0a716b2bec'),(E/'actual-baseline01/RESULT.json','e477576c1c27c1f8ddaa763cf5993c72c3b599a949a061eaeb07690e943009d3'),(E/'actual-baseline01/PAIRED-CLOSURE.json','4cdb839862797e02853e04bd90410e3de3bd7b39d6b84d83cff43d6853cdbe59'),(E/'RUN.py','557205e1e75613a06d8624b9c0de20c17556d72f886414a2ccb5a8d30df9b033'),(E/'CLOSE.py','e93773760466eabf90bf7dbb72e222129648637e1aea6eba16f9c88dee8fc03c')]:assert sha(p)==d,str(p)
for rel in ['actual-candidate01','AUTHORITY-candidate.json','CANDIDATE-SOURCE-FREEZE.json','candidate-binding01','runtime-admission02','stage-candidate01']:
 p=E/rel;assert not p.exists() and not p.is_symlink()
assert not any((E/'Tmp').iterdir())
pre=gate()
baseline=json.loads((E/'BASELINE-SOURCE-FREEZE.json').read_bytes());deps=json.loads((E/'DEPENDENCIES.json').read_bytes())
assert len(baseline['rows'])==134 and len(deps['rows'])==112
for r in baseline['rows']:assert snap(W/r['path'],r['path'])==r,r['path']
for r in deps['rows']:assert snap(pathlib.Path(r['path']),r['path'])==r,r['path']
generator='Scripts/MiniApps/generate-scriptwidget-service-types.mjs';test='Scripts/MiniApps/Tests/scriptwidget-services.test.mjs'
old=(W/generator).read_bytes();candidate=(I/'Source'/generator).read_bytes()
assert hashlib.sha256(old).hexdigest()=='43a35a5015598ff7bce2fdd773f34c178bb341981c47fddfc5dad447f6a4856a'
assert hashlib.sha256(candidate).hexdigest()=='799cdec2b936be3084478484e0096499646f32563bd61d370b85b06598434ab2'
insert=b"      else if (/[?!]\\s*$/.test(swiftReturn)) throw new Error('Missing original native optional result schema: ' + id);\n"
assert len(insert)==119 and candidate.count(insert)==1 and candidate.replace(insert,b'',1)==old
assert sha(W/test)=='dcf2f912b06df84ed2194d27b066f813551065c3173ad7f9bbae83dd87908caf'
n=json.loads(notice_raw);notice=json.loads(n['stdout'])
assert n['returncode']==0 and notice['ok'] and notice['id']=='msg-ab3d4d38909547bb8df2d257b3a845f0'
template=(I/'RUN.py').read_text();oldliteral='PENDING_CANONICAL_RUNTIME_NOTICE_NOT_AUTHORIZED'
assert template.count(oldliteral)==1
run=template.replace(oldliteral,notice['id']);assert run.replace(notice['id'],oldliteral)==template
ast.parse(run)
prewrite=gate()
p=W/generator
fd=os.open(p,os.O_WRONLY|os.O_TRUNC|os.O_NOFOLLOW)
with os.fdopen(fd,'wb') as f:f.write(candidate)
assert p.read_bytes()==candidate
rows=[snap(W/r['path'],r['path']) for r in baseline['rows']]
changed=[{'path':a['path'],'old':a,'new':b} for a,b in zip(baseline['rows'],rows) if a!=b]
assert len(changed)==1 and changed[0]['path']==generator
for k in ['path','mode','uid','nlink','inode','device']:assert changed[0]['old'][k]==changed[0]['new'][k],k
freeze={'schemaVersion':1,'base':baseline['base'],'phase':'candidate','sourceManifestSHA256':sha(I/'MANIFEST.json'),'generatorSHA256':sha(W/generator),'testSHA256':sha(W/test),'priorBaselineFreezeSHA256':sha(E/'BASELINE-SOURCE-FREEZE.json'),'rows':rows,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
doc(E/'CANDIDATE-SOURCE-FREEZE.json',freeze)
B=E/'candidate-binding01';B.mkdir(exist_ok=False)
write_new(B/'RUN.py',run.encode())
doc(B/'RUN-NOTICE-BINDING.json',{'templateSHA256':sha(I/'RUN.py'),'actualDriverSHA256':sha(B/'RUN.py'),'oldLiteral':oldliteral,'newLiteral':notice['id'],'wholeInverseExact':True,'groups':1,'baselineDriverPreservedSHA256':sha(E/'RUN.py')})
A=E/'runtime-admission02';A.mkdir(exist_ok=False)
write_new(A/'NOTICE.original.json',notice_raw.encode())
authority={'execute':True,'phase':'candidate','executionsAuthorized':1,'driverSHA256':sha(B/'RUN.py'),'planSHA256':sha(E/'PLAN.json'),'freezeSHA256':sha(E/'CANDIDATE-SOURCE-FREEZE.json'),'dependencySHA256':sha(E/'DEPENDENCIES.json'),'runtimeNotice':notice['id'],'rootClassificationPath':str(E/'root-review01/ROOT-BASELINE-CLASSIFICATION.json'),'rootClassificationSHA256':sha(E/'root-review01/ROOT-BASELINE-CLASSIFICATION.json'),'baselineResultSHA256':sha(E/'actual-baseline01/RESULT.json'),'baselineClosureSHA256':sha(E/'actual-baseline01/PAIRED-CLOSURE.json'),'sourceManifestSHA256':sha(I/'MANIFEST.json'),'scope':'one original focused candidate only; no native/ref authorization'}
doc(E/'AUTHORITY-candidate.json',authority)
S=E/'stage-candidate01';S.mkdir(exist_ok=False)
write_new(S/'STAGE.py',pathlib.Path(__file__).read_bytes())
doc(S/'EXACT-ONE-SOURCE-CHANGE.json',{'changed':changed,'originalBaselineInputsRetained':True,'unchangedSourceCount':133,'sourceCount':134,'dependencyRows':112,'generatorInsertionBytes':119,'wholeInverseExact':True})
post=gate()
out={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'CANDIDATE_STAGED_ONLY','runtimeNotice':notice['id'],'sourceRows':134,'dependencyRows':112,'onlyChangedSource':generator,'unchangedSourceRows':133,'generatorSHA256':sha(W/generator),'testSHA256':sha(W/test),'freezeSHA256':sha(E/'CANDIDATE-SOURCE-FREEZE.json'),'driverPath':str(B/'RUN.py'),'driverSHA256':sha(B/'RUN.py'),'closureSHA256':sha(E/'CLOSE.py'),'authoritySHA256':sha(E/'AUTHORITY-candidate.json'),'stageSourceSHA256':sha(S/'STAGE.py'),'pre':pre,'prewrite':prewrite,'post':post,'candidateExecuted':False,'baselineReplayed':False}
doc(S/'RESULT.json',out)
print(json.dumps({'result':out,'path':str(S/'RESULT.json'),'sha256':sha(S/'RESULT.json')}))
