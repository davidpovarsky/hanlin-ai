import os,json,pathlib,hashlib,stat,subprocess,shutil,datetime,ast,base64
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-exact-invocation-cancellation-resources-actual01")
W=E/'Repository';T=E/'Tmp'
assert len(__import__('sys').argv)==4
mode,authority_path,notice_path=__import__('sys').argv[1:]
assert mode in ('stage','capture-generated')
BUNDLE_GIT="e181455c96f57430a09f0f0c2eea11313147be72"
BUNDLE_SHA256="5d0193ea9db5baa5631afe9b999c27a9583b9016935e88544f6b9b39871633a1"
BUNDLE_BYTES=81661
QUALIFIED_TOOLS_JSON="{\n\"rows\": [\n{\n      \"path\": \"/usr/bin/python3.12\",\n      \"bytes\": 8025024,\n      \"sha256\": \"6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410\",\n      \"mode\": \"0o755\",\n      \"uid\": 0,\n      \"nlink\": 1,\n      \"inode\": 4291,\n      \"device\": 2049,\n      \"mtimeNs\": 1795630396000000000\n    },\n{\n      \"path\": \"/usr/bin/sudo\",\n      \"bytes\": 282032,\n      \"sha256\": \"6ae6665cc51295ea8aaba94a3377dafa563f950aafc6296c0704fb33401a31ff\",\n      \"mode\": \"0o4755\",\n      \"uid\": 0,\n      \"nlink\": 1,\n      \"inode\": 1577,\n      \"device\": 2049,\n      \"mtimeNs\": 1791294693000000000\n    },\n{\n      \"path\": \"/usr/bin/gh\",\n      \"bytes\": 41373856,\n      \"sha256\": \"8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb\",\n      \"mode\": \"0o755\",\n      \"uid\": 0,\n      \"nlink\": 1,\n      \"inode\": 60807,\n      \"device\": 2049,\n      \"mtimeNs\": 1795646527000000000\n    }\n],\n\"toolLinks\": [\n{\n      \"path\": \"/usr/bin/python3\",\n      \"target\": \"python3.12\",\n      \"resolvedPath\": \"/usr/bin/python3.12\",\n      \"mode\": \"0o777\",\n      \"uid\": 0,\n      \"nlink\": 1,\n      \"inode\": 1393,\n      \"device\": 2049,\n      \"mtimeNs\": 1762949744000000000\n    }\n]\n}\n"
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
gitblob=lambda b:hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def gate():
 mem=int(next(x for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')).split()[1])*1024
 free=shutil.disk_usage(str(E.parent)).free
 allocated=sum(p.stat().st_blocks*512 for p in E.rglob('*') if p.is_file())
 assert free>=5*1024**3 and mem>=1024**3
 assert allocated<=16*1024**2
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

def qualify(rows,links):
 for row in rows:assert snap(pathlib.Path(row['path']),row['path'])==row,row['path']
 for row in links:
  p=pathlib.Path(row['path']);s=p.lstat();assert stat.S_ISLNK(s.st_mode)
  now={'path':str(p),'target':os.readlink(p),'resolvedPath':str(p.resolve()),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
  assert now==row,(str(p),now,row)
def fetch_blob(oid):
 r=subprocess.run(['/usr/bin/sudo','-n','-u','ubuntu','/usr/bin/gh','api','repos/davidpovarsky/hanlin-ai/git/blobs/'+oid],capture_output=True,timeout=20,check=False)
 assert r.returncode==0,(r.returncode,r.stderr.decode())
 value=json.loads(r.stdout);assert value['sha']==oid and value['encoding']=='base64'
 b=base64.b64decode(value['content']);assert len(b)==value['size'] and gitblob(b)==oid
 return b,{'gitBlob':oid,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'returncode':r.returncode,'stderr':r.stderr.decode()}
assert E.parent.resolve()==E.parent and E.parent.is_dir()
assert not os.environ.get('PYTHONPATH') and not os.environ.get('PYTHONHOME')
root_raw=pathlib.Path(authority_path).read_bytes();root_authority=json.loads(root_raw)
notice_raw=pathlib.Path(notice_path).read_bytes();notice_envelope=json.loads(notice_raw);notice=json.loads(notice_envelope['stdout'])
assert root_authority['execute'] is True and root_authority['phases']=={'generator':1,'check':1}
assert root_authority['root']==str(E) and root_authority['stageTemplateSHA256']==sha(pathlib.Path(__file__))
assert root_authority['controlBundleSHA256']==BUNDLE_SHA256 and root_authority['sourceManifestGit']=='ee27ff85866309ff14d03c3019ff5ab91839e6c5'
assert root_authority['rootSourceReviewGit']=='3f604369d57b3ba1b373a7f43de92693787210bc' and root_authority['sourcePeerGit']=='2b5eb3846a26fcda94c88b9d66a86f5e4da998e1'
assert root_authority['forecastDiskBytes']==16*1024**2 and root_authority['forecastRAMBytes']==128*1024**2
assert root_authority['minimumFreeBytes']==5*1024**3 and root_authority['minimumMemAvailableBytes']==1024**3
assert notice_envelope['returncode']==0 and notice['ok'] and notice['id']==root_authority['runtimeNotice']
tools=json.loads(QUALIFIED_TOOLS_JSON);qualify(tools['rows'],tools['toolLinks'])
pre=gate()
if mode=='stage':
 assert not E.exists() and not E.is_symlink(),str(E)
 bundle_bytes,bundle_origin=fetch_blob(BUNDLE_GIT)
else:
 assert E.is_dir() and not E.is_symlink()
 bundle_bytes=(E/'CONTROL-BUNDLE.json').read_bytes();bundle_origin=None
 assert (E/'ROOT-AUTHORITY.original.json').read_bytes()==root_raw
 assert (E/'NOTICE.original.json').read_bytes()==notice_raw
assert len(bundle_bytes)==BUNDLE_BYTES and hashlib.sha256(bundle_bytes).hexdigest()==BUNDLE_SHA256
bundle=json.loads(bundle_bytes);assert bundle['root']==str(E) and bundle['rootRuntimeAuthority'] is None
controls={}
for row in bundle['files']:
 b=row['content'].encode()
 assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'] and gitblob(b)==row['gitBlob']
 controls[row['path']]=b
assert set(controls)=={'RUN.py','CLOSE.py','INPUTS.json','PLAN.json','DEPENDENCIES.json'}
inputs=json.loads(controls['INPUTS.json']);plan=json.loads(controls['PLAN.json']);deps=json.loads(controls['DEPENDENCIES.json'])
assert inputs['root']==str(E) and inputs['sourceCount']==3 and len(inputs['files'])==3
assert plan['inputVectorSHA256']==hashlib.sha256(controls['INPUTS.json']).hexdigest()
assert plan['dependencySHA256']==hashlib.sha256(controls['DEPENDENCIES.json']).hexdigest()
assert len(deps['rows'])==127 and len(deps['toolLinks'])==1
qualify(deps['rows'],deps['toolLinks'])
for phase in ('generator','check'):
 p=plan['phases'][phase]
 assert p['resourcePlan']['forecastDiskBytes']==16*1024**2 and p['resourcePlan']['forecastRAMBytes']==128*1024**2
 assert p['resourcePlan']['minimumFreeBytes']==5*1024**3 and p['resourcePlan']['minimumMemAvailableBytes']==1024**3
 assert p['baselineCommand']==['/usr/bin/python3',inputs['producerPath']]+(['--check'] if phase=='check' else [])
template=controls['RUN.py'].decode()
old='PENDING_CANONICAL_RUNTIME_NOTICE_NOT_AUTHORIZED';new=notice['id'];assert template.count(old)==1
run=template.replace(old,new);assert run.replace(new,old)==template
ast.parse(run);ast.parse(controls['CLOSE.py'].decode())
def authority(phase,freeze_path):
 return {'execute':True,'phase':phase,'executionsAuthorized':1,'driverSHA256':sha(E/'RUN.py'),'planSHA256':sha(E/'PLAN.json'),'freezeSHA256':sha(E/freeze_path),'dependencySHA256':sha(E/'DEPENDENCIES.json'),'runtimeNotice':notice['id'],'rootAuthoritySHA256':sha(E/'ROOT-AUTHORITY.original.json'),'sourceManifestGit':inputs['sourceManifestGit'],'scope':'One original '+phase+' invocation only; no installer/Swift/native/ref authorization.'}
if mode=='stage':
 data={};origins=[]
 for row in inputs['files']:
  rel=pathlib.PurePosixPath(row['path']);assert not rel.is_absolute() and '..' not in rel.parts and row['mode']=='100644'
  b,origin=fetch_blob(row['gitBlob'])
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256']
  data[row['path']]=b;origins.append({'path':row['path'],**origin})
 assert len(data)==3 and sum(map(len,data.values()))==830789
 qualify(deps['rows'],deps['toolLinks']);prewrite=gate()
 assert not E.exists() and not E.is_symlink()
 E.mkdir(mode=0o700,exist_ok=False);W.mkdir(exist_ok=False);T.mkdir(exist_ok=False)
 for rel,b in sorted(data.items()):write_new(W/rel,b)
 for name,b in controls.items():write_new(E/name,run.encode() if name=='RUN.py' else b)
 write_new(E/'CONTROL-BUNDLE.json',bundle_bytes)
 write_new(E/'ROOT-AUTHORITY.original.json',root_raw);write_new(E/'NOTICE.original.json',notice_raw)
 write_new(E/'Original/HanlinAppIntents.xcstrings',data[inputs['outputPath']])
 freeze={'schemaVersion':1,'base':inputs['base'],'phase':'initial','sourceManifestGit':inputs['sourceManifestGit'],'rows':[snap(W/rel,rel) for rel in sorted(data)],'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
 doc(E/'INITIAL-SOURCE-FREEZE.json',freeze)
 doc(E/'AUTHORITY-generator.json',authority('generator','INITIAL-SOURCE-FREEZE.json'))
 doc(E/'RUN-NOTICE-BINDING.json',{'templateSHA256':hashlib.sha256(controls['RUN.py']).hexdigest(),'actualDriverSHA256':sha(E/'RUN.py'),'oldLiteral':old,'newLiteral':new,'wholeInverseExact':run.replace(new,old)==template,'groups':1})
 S=E/'stage01';S.mkdir(exist_ok=False);write_new(S/'STAGE.py',pathlib.Path(__file__).read_bytes())
 doc(S/'SOURCE-ORIGINS.json',{'sourceManifestGit':inputs['sourceManifestGit'],'bundle':bundle_origin,'sources':origins})
 assert len([p for p in W.rglob('*') if p.is_file()])==3 and not any(T.iterdir())
 assert not(E/'actual-generator01').exists() and not(E/'actual-check01').exists() and not(E/'GENERATED-SOURCE-FREEZE.json').exists() and not(E/'AUTHORITY-check.json').exists()
 post=gate()
 result={'status':'STAGED_ONLY','sourceRows':3,'dependencyRows':127,'toolLinks':1,'inputVectorSHA256':sha(E/'INPUTS.json'),'freezeSHA256':sha(E/'INITIAL-SOURCE-FREEZE.json'),'driverSHA256':sha(E/'RUN.py'),'closureSHA256':sha(E/'CLOSE.py'),'authoritySHA256':sha(E/'AUTHORITY-generator.json'),'runtimeNotice':notice['id'],'pre':pre,'prewrite':prewrite,'post':post,'producerExecuted':False,'native':'NOT_RUN'}
 doc(S/'RESULT.json',result)
 print(json.dumps({'result':result,'resultSHA256':sha(S/'RESULT.json')}))
else:
 assert not(E/'GENERATED-SOURCE-FREEZE.json').exists() and not(E/'AUTHORITY-check.json').exists()
 assert not(E/'capture-generated01').exists() and not(E/'actual-check01').exists()
 assert (E/'RUN.py').read_bytes()==run.encode()
 for name in ('CLOSE.py','INPUTS.json','PLAN.json','DEPENDENCIES.json'):assert (E/name).read_bytes()==controls[name]
 D=E/'actual-generator01';raw=json.loads((D/'RESULT.json').read_bytes());provider=json.loads((D/'PROVIDER-TERMINAL.json').read_bytes())
 assert provider['ok'] and provider['job']['status']=='succeeded' and provider['job']['exit_code']==0
 assert json.loads(provider['job']['output'])['result']==raw and json.loads(provider['job']['output'])['resultSHA256']==sha(D/'RESULT.json')
 assert sha(D/'stdout.log')==raw['stdoutSHA256'] and sha(D/'stderr.log')==raw['stderrSHA256']
 assert raw['phase']=='generator'
 successful=raw['exit']==0 and not raw['timedOut'] and not raw['signals']
 before=json.loads((E/'INITIAL-SOURCE-FREEZE.json').read_bytes());after=[]
 for row in before['rows']:
  current=snap(W/row['path'],row['path'])
  if row['path']!=inputs['outputPath']:assert current==row,(row['path'],current,row)
  else:
   for key in ('path','mode','uid','nlink','inode','device'):assert current[key]==row[key],(key,current,row)
   assert current['bytes']<=1024**2
  after.append(current)
 assert len(after)==3 and len([p for p in W.rglob('*') if p.is_file()])==3
 old_row=next(r for r in inputs['files'] if r['path']==inputs['outputPath'])
 assert sha(E/'Original/HanlinAppIntents.xcstrings')==old_row['sha256']
 if successful:
  original=json.loads((E/'Original/HanlinAppIntents.xcstrings').read_bytes())
  catalog=json.loads((W/inputs['catalogPath']).read_bytes());generated=json.loads((W/inputs['outputPath']).read_bytes())
  assert set(generated)=={'sourceLanguage','strings','version'}
  assert generated['sourceLanguage']==catalog['sourceLanguage']==original['sourceLanguage']
  assert generated['version']==catalog['version']==original['version']
  assert len(original['strings'])==101 and len(generated['strings'])==103
  assert set(generated['strings'])==set(original['strings'])|set(inputs['newKeys'])
  assert all(generated['strings'][key]==value for key,value in original['strings'].items())
  assert all(value==catalog['strings'][key] for key,value in generated['strings'].items())
  for key in inputs['newKeys']:
   for language in ('en','he','zh-Hans'):
    unit=generated['strings'][key]['localizations'][language]['stringUnit']
    assert unit['state']=='translated' and unit['value']
 qualify(deps['rows'],deps['toolLinks']);prewrite=gate()
 freeze={'schemaVersion':1,'base':inputs['base'],'phase':'generated','sourceManifestGit':inputs['sourceManifestGit'],'originalFreezeSHA256':sha(E/'INITIAL-SOURCE-FREEZE.json'),'generatorResultSHA256':sha(D/'RESULT.json'),'generatorProviderSHA256':sha(D/'PROVIDER-TERMINAL.json'),'rows':after,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'ACTUAL_PRODUCER_OUTPUT_DATA_JOIN' if successful else 'FAILED_GENERATOR_OUTPUT_OBSERVED; no acceptance or check authorization'}
 doc(E/'GENERATED-SOURCE-FREEZE.json',freeze)
 if successful:doc(E/'AUTHORITY-check.json',authority('check','GENERATED-SOURCE-FREEZE.json'))
 C=E/'capture-generated01';C.mkdir(exist_ok=False);write_new(C/'CAPTURE.py',pathlib.Path(__file__).read_bytes())
 post=gate()
 result={'status':'CAPTURED_ACTUAL_OUTPUT_ONLY' if successful else 'FAILED_GENERATOR_OUTPUT_CAPTURED','newOutputSHA256':sha(W/inputs['outputPath']),'originalOutputSHA256':old_row['sha256'],'sourceRows':3,'unchangedInputs':2,'oldEntriesPreserved':101 if successful else None,'generatedEntries':103 if successful else None,'freezeSHA256':sha(E/'GENERATED-SOURCE-FREEZE.json'),'generatorResultSHA256':sha(D/'RESULT.json'),'generatorProviderSHA256':sha(D/'PROVIDER-TERMINAL.json'),'checkAuthoritySHA256':sha(E/'AUTHORITY-check.json') if successful else None,'generatorExit':raw['exit'],'generatorTimedOut':raw['timedOut'],'generatorSignals':raw['signals'],'pairedGeneratorClosureStillRequiredBeforeCheck':True,'pre':pre,'prewrite':prewrite,'post':post,'native':'NOT_RUN'}
 doc(C/'RESULT.json',result)
 print(json.dumps({'result':result,'resultSHA256':sha(C/'RESULT.json')}))
