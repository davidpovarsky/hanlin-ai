import os,json,pathlib,hashlib,stat,subprocess,shutil,datetime,ast
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/scriptwidget-optional-native-result-schema-source01')
I=E/'immutable01';W=E/'Repository';T=E/'Tmp'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
gitblob=lambda b:hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def gate():
 mem=int(next(x for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')).split()[1])*1024
 free=shutil.disk_usage(str(E)).free
 allocated=sum(p.stat().st_blocks*512 for p in E.rglob('*') if p.is_file())
 assert free>=5*1024**3 and mem>=1024**3
 assert allocated<=256*1024**2
 return {'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeBytes':free,'memAvailableBytes':mem,'allocatedBytes':allocated}
def write_new(p,b):
 assert p.is_absolute() and E in p.parents
 p.parent.mkdir(parents=True,exist_ok=True)
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
 with os.fdopen(fd,'wb') as f:f.write(b)
 assert p.read_bytes()==b
def doc(p,x):write_new(p,(json.dumps(x,indent=2,ensure_ascii=False)+'\n').encode())
def snap(p,rel):
 s=p.lstat();assert stat.S_ISREG(s.st_mode)
 return {'path':rel,'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
assert sha(E/'root-review01/ROOT-SOURCE-CONTROL-REVIEW.json')=='41adb57650e22daf9a077aeb4663d0286a1e1be99110e0a39fdd83adc9d1f1cd'
assert sha(I/'MANIFEST.json')=='98e79ddb9a70aa6d4110484b9480f161c7031fd15e59c0c379866271e534a491'
assert sha(I/'FIXTURE-GIT-INPUTS.json')=='56f59b82837ce5ca4a488beed54d4c9da70cdd65b27c89309afe4083ed434f11'
assert sha(E/'STAGING-SOURCE-READBACK.json')=='dc9d4338f55ecdb9be11526cf3d75932ed5c7a3e433f6206fa3eb63cbbf6ba79'
assert sha(I/'DEPENDENCIES.json')=='d6c63886066ebe5ead77e2fe7f985c88e54b05e0aa3df63d12728adb0edd228e'
assert sha(I/'PLAN.json')=='224e73e914c89173935b07fac2ca154d9122b2dc6fd6d173feae4b0a716b2bec'
assert sha(I/'RUN.py')=='91bdad3560ba90d5ec5311654be8c056d05a389968852d6c4f0d34e52c1f621f'
assert sha(I/'CLOSE.py')=='e93773760466eabf90bf7dbb72e222129648637e1aea6eba16f9c88dee8fc03c'
for n in ['Repository','Tmp','stage-baseline01','runtime-admission01','actual-baseline01','actual-candidate01','PLAN.json','DEPENDENCIES.json','RUN.py','CLOSE.py','BASELINE-SOURCE-FREEZE.json','AUTHORITY-baseline.json']:
 p=E/n;assert not p.exists() and not p.is_symlink(),str(p)
pre=gate()
fixture=json.loads((I/'FIXTURE-GIT-INPUTS.json').read_bytes());rows=fixture['originalRows']
assert len(rows)==134 and len({r['path'] for r in rows})==134
deps=json.loads((I/'DEPENDENCIES.json').read_bytes());assert len(deps['rows'])==112
for r in deps['rows']:assert snap(pathlib.Path(r['path']),r['path'])==r,r['path']
staging=json.loads((E/'STAGING-SOURCE-READBACK.json').read_bytes())
physical=json.loads(staging['sourceLocatorRawOutput']);gitq=json.loads(staging['gitBlobQualificationRawOutput'])
data={};origins=[]
for r in physical['rows']:
 m=r['matches'][0];p=pathlib.Path(m['path']);s=p.lstat();assert stat.S_ISREG(s.st_mode)
 now={'path':str(p),'sha256':sha(p),'bytes':s.st_size,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns,'mode':oct(stat.S_IMODE(s.st_mode))}
 assert now==m,(r['path'],now,m)
 b=p.read_bytes();assert gitblob(b)==r['gitBlob']
 data[r['path']]=b;origins.append({'path':r['path'],'originPath':str(p),'gitBlob':r['gitBlob'],'sha256':hashlib.sha256(b).hexdigest()})
assert len(data)==64
tool=pathlib.Path(gitq['tool']['path']);s=tool.lstat()
now={'path':str(tool),'bytes':s.st_size,'sha256':sha(tool),'mode':oct(stat.S_IMODE(s.st_mode)),'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
assert now==gitq['tool']
missing=physical['missingRows'];unique={r['gitBlob']:r for r in missing}
assert len(missing)==70 and len(unique)==68
r=subprocess.run(gitq['argv'],input=(''.join(k+'\n' for k in unique)).encode(),capture_output=True,timeout=20,check=False)
assert r.returncode==0,(r.returncode,r.stderr.decode())
offset=0;blobs={}
for oid,row in unique.items():
 j=r.stdout.index(b'\n',offset);header=r.stdout[offset:j].decode().split();offset=j+1
 assert len(header)==3 and header[0]==oid and header[1]=='blob',header
 n=int(header[2]);b=r.stdout[offset:offset+n];offset+=n
 assert r.stdout[offset:offset+1]==b'\n';offset+=1
 assert n==row['bytes'] and gitblob(b)==oid
 blobs[oid]=b
assert offset==len(r.stdout)
for row in missing:
 b=blobs[row['gitBlob']];data[row['path']]=b
 origins.append({'path':row['path'],'originGitArgv':gitq['argv'],'gitBlob':row['gitBlob'],'sha256':hashlib.sha256(b).hexdigest()})
assert len(data)==134
for row in rows:
 rel=pathlib.PurePosixPath(row['path']);assert not rel.is_absolute() and '..' not in rel.parts and row['gitMode']=='100644'
 b=data[row['path']];assert len(b)==row['bytes'] and gitblob(b)==row['gitBlob']
test='Scripts/MiniApps/Tests/scriptwidget-services.test.mjs'
generator='Scripts/MiniApps/generate-scriptwidget-service-types.mjs'
candidate_test=(I/'Source'/test).read_bytes()
assert hashlib.sha256(candidate_test).hexdigest()=='dcf2f912b06df84ed2194d27b066f813551065c3173ad7f9bbae83dd87908caf'
assert candidate_test.startswith(data[test]);data[test]=candidate_test
assert hashlib.sha256(data[generator]).hexdigest()=='43a35a5015598ff7bce2fdd773f34c178bb341981c47fddfc5dad447f6a4856a'
for rel,expected in [('Scripts/MiniApps/scriptwidget/native-api.json','ddfb2187e1a4c4525855c02ecfa71b05517911162c9eb689a89e974ca336c34b'),('Scripts/MiniApps/scriptwidget/original-api.d.ts','5de58350873214f2e345bddff6689cba1aa24021063327b6747f789ff11a40b8')]:
 assert hashlib.sha256(data[rel]).hexdigest()==expected
notice_raw="{\"at\": \"2026-12-10T14:43:04.035162+00:00\", \"returncode\": 0, \"stdout\": \"{\\\"ok\\\": true, \\\"id\\\": \\\"msg-9f3c41bcd09f4c33aeb36ab639e05987\\\", \\\"created_at\\\": 1796913784, \\\"target\\\": \\\"all\\\"}\\n\", \"stderr\": \"\", \"body\": \"Root authorizes exactly ONE original optional-native-result BASELINE at fixed Hanlin ea02c10eac5ea3dbf374be573404c968febe2771, under E=/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/scriptwidget-optional-native-result-schema-source01. Root source/control review41adb576 and sourceMF98e79 are exact. This finite inclusive GCP256MiB disk/1GiB RAM envelope REPLACES my sole16MiB/128MiB metadata allowance once; it is not additive. It covers absent-only134-source staging, existing112 compiler/tool inputs, one original Node focused baseline command, retained raw provider/results, and original paired known-process/input closure. Original60s/TERM5/KILL2, outer180,8MiB per output, host5GiB/1GiB checks remain; no new AS cap. Original generator43a35a50 plus identical new testdcf2f912; inventory plus optional-return parent/five cases, no full15 replay. Candidate remains UNAUTHORIZED pending independent Root baseline classification. No installer/generator CLI/Mac/native/ref/index/config changes. Old source notice9747 stays historical; preserve every failure; exact finite handback will follow closure.\", \"rootReviewSHA256\": \"41adb57650e22daf9a077aeb4663d0286a1e1be99110e0a39fdd83adc9d1f1cd\", \"freeBytes\": 18097512448, \"memAvailableBytes\": 7024525312, \"coordinationNoRLIMITFSIZEApplied\": true}"
notice_envelope=json.loads(notice_raw);notice=json.loads(notice_envelope['stdout'])
assert notice_envelope['returncode']==0 and notice['ok'] and notice['id']=="msg-9f3c41bcd09f4c33aeb36ab639e05987"
template=(I/'RUN.py').read_text()
old='PENDING_CANONICAL_RUNTIME_NOTICE_NOT_AUTHORIZED';new=notice['id']
assert template.count(old)==1
run=template.replace(old,new);assert run.replace(new,old)==template
ast.parse(run)
prewrite=gate()
W.mkdir(exist_ok=False);T.mkdir(exist_ok=False)
for rel,b in sorted(data.items()):write_new(W/rel,b)
write_new(E/'PLAN.json',(I/'PLAN.json').read_bytes())
write_new(E/'DEPENDENCIES.json',(I/'DEPENDENCIES.json').read_bytes())
write_new(E/'RUN.py',run.encode())
write_new(E/'CLOSE.py',(I/'CLOSE.py').read_bytes())
freeze={'schemaVersion':1,'base':fixture['base'],'phase':'baseline','sourceManifestSHA256':sha(I/'MANIFEST.json'),'generatorSHA256':sha(W/generator),'testSHA256':sha(W/test),'rows':[snap(W/rel,rel) for rel in sorted(data)],'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
doc(E/'BASELINE-SOURCE-FREEZE.json',freeze)
A=E/'runtime-admission01';A.mkdir(exist_ok=False)
write_new(A/'NOTICE.original.json',notice_raw.encode())
doc(A/'RUN-NOTICE-BINDING.json',{'sourceTemplateSHA256':sha(I/'RUN.py'),'actualDriverSHA256':sha(E/'RUN.py'),'oldLiteral':old,'newLiteral':new,'wholeInverseExact':run.replace(new,old)==template,'groups':1})
authority={'execute':True,'phase':'baseline','executionsAuthorized':1,'candidateExecutionsAuthorized':0,'driverSHA256':sha(E/'RUN.py'),'planSHA256':sha(E/'PLAN.json'),'freezeSHA256':sha(E/'BASELINE-SOURCE-FREEZE.json'),'dependencySHA256':sha(E/'DEPENDENCIES.json'),'runtimeNotice':notice['id'],'rootReviewPath':str(E/'root-review01/ROOT-SOURCE-CONTROL-REVIEW.json'),'rootReviewSHA256':sha(E/'root-review01/ROOT-SOURCE-CONTROL-REVIEW.json'),'sourceManifestSHA256':sha(I/'MANIFEST.json'),'scope':'one original focused baseline; original generator plus new test; no candidate/native/ref authorization'}
doc(E/'AUTHORITY-baseline.json',authority)
S=E/'stage-baseline01';S.mkdir(exist_ok=False)
write_new(S/'STAGE.py',pathlib.Path(__file__).read_bytes())
doc(S/'SOURCE-ORIGINS.json',{'base':fixture['base'],'originalRows':origins,'testOverride':{'path':test,'origin':str(I/'Source'/test),'sha256':sha(W/test)},'originalReadOnlyGitReturncode':r.returncode,'originalReadOnlyGitStderr':r.stderr.decode()})
assert len([p for p in W.rglob('*') if p.is_file()])==134
assert not any(T.iterdir()) and not(E/'actual-baseline01').exists() and not(E/'actual-candidate01').exists()
post=gate()
result={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'STAGED_ONLY','runtimeNotice':notice['id'],'sourceRows':len(freeze['rows']),'dependencyRows':len(deps['rows']),'physicalSources':64,'gitObjectPaths':70,'uniqueGitObjects':68,'generatorSHA256':sha(W/generator),'testSHA256':sha(W/test),'freezeSHA256':sha(E/'BASELINE-SOURCE-FREEZE.json'),'planSHA256':sha(E/'PLAN.json'),'dependencySHA256':sha(E/'DEPENDENCIES.json'),'driverSHA256':sha(E/'RUN.py'),'closureSHA256':sha(E/'CLOSE.py'),'authoritySHA256':sha(E/'AUTHORITY-baseline.json'),'stageSourceSHA256':sha(S/'STAGE.py'),'pre':pre,'prewrite':prewrite,'post':post,'testsExecuted':False,'candidateAuthorized':False,'originalSourceAndGitUntouched':True}
doc(S/'RESULT.json',result)
print(json.dumps({'result':result,'resultPath':str(S/'RESULT.json'),'resultSHA256':sha(S/'RESULT.json')}))
