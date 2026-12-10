import os,json,pathlib,hashlib,stat,subprocess,shutil,datetime,ast,base64
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-tests-actual01")
T=E/'Tmp'
assert len(__import__('sys').argv)==4
mode,authority_path,notice_path=__import__('sys').argv[1:]
assert mode=='stage'
BUNDLE_GIT="f9f27ec79e524807628c4d7d3f5535d46bd8a761"
BUNDLE_SHA256="438e419c7247e99838ef552785f2768da2c5108577143c6066b1c439f6fa9638"
BUNDLE_BYTES=235816
SOURCE_BUNDLE_GIT="3bee4e329e7927517072cc5724156fc3a24c353e"
SOURCE_BUNDLE_SHA256="8beea25547d52d2e6c7087375f827d4960d293b96610b1c99f82fd0731679527"
SOURCE_BUNDLE_BYTES=592397
ROOT_SOURCE_REVIEW_GIT="bf111e8d93d1792c1705cf512fb0f00541503f0d"
DEPENDENCY_PATH=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-qualification02/DEPENDENCIES.json")
DEPENDENCY_SHA256="fef1ee6cb3fa6f6c049c1bd4fe92420518e822636a1f58d352a7fb3de4290f9d"
DEPENDENCY_BYTES=149668
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
gitblob=lambda b:hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def gate():
 mem=int(next(x for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')).split()[1])*1024
 free=shutil.disk_usage(str(E.parent)).free
 allocated=sum(p.stat().st_blocks*512 for p in E.rglob('*') if p.is_file())
 assert free>=5*1024**3 and mem>=1024**3
 assert allocated<=64*1024**2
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
assert all(isinstance(v,str) and len(v)==40 for v in (BUNDLE_GIT,SOURCE_BUNDLE_GIT,ROOT_SOURCE_REVIEW_GIT))
assert all(isinstance(v,str) and len(v)==64 for v in (BUNDLE_SHA256,SOURCE_BUNDLE_SHA256))
assert all(isinstance(v,int) and 0<v<=8*1024**2 for v in (BUNDLE_BYTES,SOURCE_BUNDLE_BYTES))
root_raw=pathlib.Path(authority_path).read_bytes();root_authority=json.loads(root_raw)
notice_raw=pathlib.Path(notice_path).read_bytes();notice_envelope=json.loads(notice_raw);notice=json.loads(notice_envelope['stdout'])
assert root_authority['execute'] is True and root_authority['phases']=={'baseline':1,'candidate':0}
assert root_authority['root']==str(E) and root_authority['stageTemplateSHA256']==sha(pathlib.Path(__file__))
assert root_authority['controlBundleSHA256']==BUNDLE_SHA256 and root_authority['sourceBundleSHA256']==SOURCE_BUNDLE_SHA256
assert root_authority['sourceManifestGit']=='ea90a11fbc38d423b37fcc749fab019214419df8'
assert root_authority['rootSourceReviewGit']==ROOT_SOURCE_REVIEW_GIT and root_authority['sourcePeerGit']=='7b1311897545915eb2cade949659f1c4ecff6463'
assert root_authority['forecastDiskBytes']==64*1024**2 and root_authority['forecastRAMBytes']==256*1024**2
assert root_authority['minimumFreeBytes']==5*1024**3 and root_authority['minimumMemAvailableBytes']==1024**3
assert root_authority['dependencySHA256']==DEPENDENCY_SHA256
assert notice_envelope['returncode']==0 and notice['ok'] and notice['id']==root_authority['runtimeNotice']
dependency_raw=DEPENDENCY_PATH.read_bytes()
assert len(dependency_raw)==DEPENDENCY_BYTES and hashlib.sha256(dependency_raw).hexdigest()==DEPENDENCY_SHA256
qualified=json.loads(dependency_raw)
assert len(qualified['rows'])==336 and len(qualified['toolLinks'])==1
assert qualified['requestedPython']=='/usr/bin/python3' and qualified['resolvedPython']=='/usr/bin/python3.12'
assert qualified['proposedRoot']==str(E) and qualified['producerOrTestsImported'] is False and qualified['producerOrTestsExecuted'] is False
qualify(qualified['rows'],qualified['toolLinks'])
pre=gate()
assert not E.exists() and not E.is_symlink(),str(E)
bundle_bytes,bundle_origin=fetch_blob(BUNDLE_GIT)
source_bundle_bytes,source_bundle_origin=fetch_blob(SOURCE_BUNDLE_GIT)
assert len(bundle_bytes)==BUNDLE_BYTES and hashlib.sha256(bundle_bytes).hexdigest()==BUNDLE_SHA256
assert len(source_bundle_bytes)==SOURCE_BUNDLE_BYTES and hashlib.sha256(source_bundle_bytes).hexdigest()==SOURCE_BUNDLE_SHA256
bundle=json.loads(bundle_bytes);assert bundle['root']==str(E) and bundle['rootRuntimeAuthority'] is None
controls={}
for row in bundle['files']:
 b=row['content'].encode()
 assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'] and gitblob(b)==row['gitBlob']
 assert row['path'] not in controls
 controls[row['path']]=b
assert set(controls)=={'RUN.py','CLOSE.py','INPUTS.json','PLAN.json','DEPENDENCIES.json'}
assert hashlib.sha256(controls['RUN.py']).hexdigest()=='377fc84a367b69560cf43de32bbf53c6024e5e2dff48daa1ee5b82a2ac1e0382'
assert hashlib.sha256(controls['CLOSE.py']).hexdigest()=='0282e07838cdf648b26bc9e291edcb68f6b7d64b885db7f7e9221d67348162f3'
assert hashlib.sha256(controls['INPUTS.json']).hexdigest()=='1b2cf1dca7082283afe25ca7be3997b09f172e8b2dae5b0388d04ca968b3d4e3'
assert controls['DEPENDENCIES.json']==dependency_raw
inputs=json.loads(controls['INPUTS.json']);plan=json.loads(controls['PLAN.json']);deps=json.loads(controls['DEPENDENCIES.json'])
assert inputs['root']==str(E) and inputs['sourceCount']==8 and len(inputs['files'])==8
assert inputs['sourceManifestGit']==root_authority['sourceManifestGit'] and inputs['sourcePeerGit']==root_authority['sourcePeerGit']
assert inputs['base']=='5522d91ab5dc7e5027977e97e1bd115937861859'
assert plan['root']==str(E) and plan['sourceManifestGit']==inputs['sourceManifestGit'] and plan['sourcePeerGit']==inputs['sourcePeerGit']
assert plan['inputVectorSHA256']==hashlib.sha256(controls['INPUTS.json']).hexdigest()
assert plan['dependencySHA256']==hashlib.sha256(controls['DEPENDENCIES.json']).hexdigest()
assert plan['outerProviderSeconds']==180 and plan['childSeconds']==60 and plan['termDrainSeconds']==5 and plan['killWaitSeconds']==2
assert set(plan['phases'])=={'baseline','candidate'}
assert inputs['sharedTmp']==plan['sharedTmp']==str(T)
assert len(deps['rows'])==336 and len(deps['toolLinks'])==1
python_row=next(row for row in deps['rows'] if row['path']==qualified['resolvedPython'])
for phase in ('baseline','candidate'):
 p=plan['phases'][phase]
 assert inputs['sourceRoots'][phase]==plan['sourceRoots'][phase]==str(E/('Repository-'+phase))
 assert p['resourcePlan']['forecastDiskBytes']==64*1024**2 and p['resourcePlan']['forecastRAMBytes']==256*1024**2
 assert p['resourcePlan']['minimumFreeBytes']==5*1024**3 and p['resourcePlan']['minimumMemAvailableBytes']==1024**3
 assert p['resourcePlan']['addressSpaceCapBytes']==256*1024**2 and p['resourcePlan']['perFileOutputCapBytes']==8*1024**2
 assert p['pythonPath']==qualified['requestedPython'] and p['pythonRealPath']==qualified['resolvedPython'] and p['pythonSHA256']==python_row['sha256']
 assert p['expectedSourceRows']==8 and p['expectedDependencyRows']==336 and p['expectedToolLinks']==1
 assert p['sourcePaths']==sorted(row['path'] for row in inputs['files'])
 assert p['baselineCommand']==['/usr/bin/python3','Scripts/ProductSplit/test_run_paired_acceptance.py','PairedSwiftTestingSelectorTests','-v']
 assert p['freeze']==phase.upper()+'-SOURCE-FREEZE.json'
template=controls['RUN.py'].decode()
old='PENDING_CANONICAL_RUNTIME_NOTICE_NOT_AUTHORIZED';new=notice['id'];assert template.count(old)==1
run=template.replace(old,new);assert run.replace(new,old)==template
ast.parse(run);ast.parse(controls['CLOSE.py'].decode())
source_bundle=json.loads(source_bundle_bytes)
assert source_bundle['schemaVersion']==1 and source_bundle['root']==str(E)
assert source_bundle['sourceManifestGit']==inputs['sourceManifestGit']
bodies={}
for row in source_bundle['files']:
 b=row['content'].encode()
 assert row['path']==row['gitBlob'] and row['gitBlob'] not in bodies
 assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'] and gitblob(b)==row['gitBlob']
 bodies[row['gitBlob']]=b
assert len(bodies)==9 and sum(map(len,bodies.values()))==566345
data={};origins=[];used=set()
for phase in ('baseline','candidate'):
 phase_data={}
 for row in inputs['files']:
  rel=pathlib.PurePosixPath(row['path']);assert not rel.is_absolute() and '..' not in rel.parts and row['mode']=='100644'
  assert row['path'] not in phase_data and set(row['phases'])=={'baseline','candidate'}
  expected=row['phases'][phase];b=bodies[expected['gitBlob']]
  assert len(b)==expected['bytes'] and hashlib.sha256(b).hexdigest()==expected['sha256']
  phase_data[row['path']]=b;used.add(expected['gitBlob'])
  origins.append({'phase':phase,'path':row['path'],**expected})
 assert len(phase_data)==8 and sum(map(len,phase_data.values()))==inputs['logicalBytes'][phase]
 p=plan['phases'][phase]
 for name in ('runner','test','fixedInventory'):
  assert hashlib.sha256(phase_data[p[name+'Path']]).hexdigest()==p[name+'SHA256']
 data[phase]=phase_data
assert used==set(bodies) and sum(sum(map(len,rows.values())) for rows in data.values())==885946
assert inputs['uniqueBodyCount']==9 and inputs['uniqueBodyBytes']==566345
assert inputs['proposedPhysicalSourceFilesAcrossBothPhases']==16 and inputs['logicalBytes']['bothRepositories']==885946
qualify(deps['rows'],deps['toolLinks']);prewrite=gate()
assert not E.exists() and not E.is_symlink()
E.mkdir(mode=0o700,exist_ok=False);T.mkdir(exist_ok=False)
for phase in ('baseline','candidate'):
 W=E/('Repository-'+phase);W.mkdir(exist_ok=False)
 for rel,b in sorted(data[phase].items()):write_new(W/rel,b)
for name,b in controls.items():write_new(E/name,run.encode() if name=='RUN.py' else b)
write_new(E/'CONTROL-BUNDLE.json',bundle_bytes);write_new(E/'SOURCE-BUNDLE.json',source_bundle_bytes)
write_new(E/'ROOT-AUTHORITY.original.json',root_raw);write_new(E/'NOTICE.original.json',notice_raw)
for phase in ('baseline','candidate'):
 W=E/('Repository-'+phase)
 freeze={'schemaVersion':1,'base':inputs['base'],'phase':phase,'sourceManifestGit':inputs['sourceManifestGit'],'rows':[snap(W/rel,rel) for rel in sorted(data[phase])],'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
 doc(E/plan['phases'][phase]['freeze'],freeze)
def authority(phase,freeze_path):
 return {'execute':True,'phase':phase,'executionsAuthorized':1,'driverSHA256':sha(E/'RUN.py'),'planSHA256':sha(E/'PLAN.json'),'freezeSHA256':sha(E/freeze_path),'dependencySHA256':sha(E/'DEPENDENCIES.json'),'runtimeNotice':notice['id'],'rootAuthoritySHA256':sha(E/'ROOT-AUTHORITY.original.json'),'sourceManifestGit':inputs['sourceManifestGit'],'baselineClassificationSHA256':None,'scope':'One original selected-class baseline invocation only; no candidate/installer/Swift/native/ref authorization.'}
doc(E/'AUTHORITY-baseline.json',authority('baseline','BASELINE-SOURCE-FREEZE.json'))
doc(E/'RUN-NOTICE-BINDING.json',{'templateSHA256':hashlib.sha256(controls['RUN.py']).hexdigest(),'actualDriverSHA256':sha(E/'RUN.py'),'oldLiteral':old,'newLiteral':new,'wholeInverseExact':run.replace(new,old)==template,'groups':1})
S=E/'stage01';S.mkdir(exist_ok=False);write_new(S/'STAGE.py',pathlib.Path(__file__).read_bytes())
doc(S/'SOURCE-ORIGINS.json',{'sourceManifestGit':inputs['sourceManifestGit'],'controlBundle':bundle_origin,'sourceBundle':source_bundle_origin,'sources':origins})
assert all(len([p for p in (E/('Repository-'+phase)).rglob('*') if p.is_file()])==8 for phase in ('baseline','candidate'))
assert not any(T.iterdir())
assert not(E/'actual-baseline01').exists() and not(E/'actual-candidate01').exists() and not(E/'AUTHORITY-candidate.json').exists() and not(E/'ROOT-BASELINE-CLASSIFICATION.json').exists()
post=gate()
result={'status':'STAGED_BOTH_ARMS_BASELINE_AUTHORITY_ONLY','sourceRowsPerPhase':8,'physicalSourceFiles':16,'uniqueSourceBodies':9,'dependencyRows':336,'toolLinks':1,'inputVectorSHA256':sha(E/'INPUTS.json'),'baselineFreezeSHA256':sha(E/'BASELINE-SOURCE-FREEZE.json'),'candidateFreezeSHA256':sha(E/'CANDIDATE-SOURCE-FREEZE.json'),'driverSHA256':sha(E/'RUN.py'),'closureSHA256':sha(E/'CLOSE.py'),'authoritySHA256':sha(E/'AUTHORITY-baseline.json'),'runtimeNotice':notice['id'],'pre':pre,'prewrite':prewrite,'post':post,'testsExecuted':False,'candidateAuthorityCreated':False,'native':'NOT_RUN'}
doc(S/'RESULT.json',result)
print(json.dumps({'result':result,'resultSHA256':sha(S/'RESULT.json')}))
