import os,sys,json,base64,hashlib,subprocess,pathlib,signal,shutil,time,datetime,re
sys.dont_write_bytecode=True
signal.alarm(100)
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(b):return hashlib.sha256(b).hexdigest()
def git(b):return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def get(sha,size,expected):
 p=subprocess.run(['gh','api','repos/davidpovarsky/hanlin-ai/git/blobs/'+sha],capture_output=True,timeout=12)
 if p.returncode:raise RuntimeError('Git blob retrieval failed '+sha)
 b=base64.b64decode(json.loads(p.stdout)['content'])
 if len(b)!=size or digest(b)!=expected or git(b)!=sha:raise RuntimeError('Git identity mismatch '+sha)
 return json.loads(b)
assert os.geteuid()==999
base=pathlib.Path('/mnt/development/projects/shortcuts-host-ci-portable-20261211-1302-3be487f3')
if base.exists() or base.is_symlink():raise RuntimeError('Owned root already exists')
free=shutil.disk_usage(base.parent).free
if free<512*1024*1024:raise RuntimeError('Original small-test free512MiB admission not met')
mem=int(next(x.split()[1] for x in open('/proc/meminfo') if x.startswith('MemAvailable:')))*1024
if mem<2*1024**3:raise RuntimeError('Small-test RAM2GiB admission not met')
mf=get('5cd2dd909d2875e5bd3fd482b4f979ad91ec182a',79449,'028faf6b7d9b3180267a6c7c7c6b25d8c9df62356e1087c5c19b83c5843f0241')
hb=get('8e0367bff2d39b8e958e8599047620c9d9b05e9e',731692,'b8a72173a61829c4e393b7ffb47ea9052d1cb5f7520c8ea47447a6f83485471f')
wb=get('8eda2dffb8e12d07dc217c392ca5de686c5a2197',151077,'ffde23e63270d4526f06ce98cc6fbe684ad4e8878b86db2ff0c0295c8dc3f727')
bodies={k:v.encode() for k,v in hb['bodies'].items()}
for row in wb['files']:bodies[row['gitBlob']]=row['content'].encode()
for key,body in bodies.items():
 if git(body)!=key:raise RuntimeError('Body blob identity mismatch')
base.mkdir(mode=0o700)
records=[]
green=mf['green']['inputs']
red=[mf['red']['overlay'] if r['path']==mf['red']['overlay']['path'] else r for r in green]
recipes=[
 ('host350-baseline',red,mf['red']['command']),
 ('host350-candidate',green,mf['testRecipe']['command']),
 ('host-only-baseline',wb['variants']['baseline']['rows'],wb['command']),
 ('host-only-candidate',wb['variants']['candidate']['rows'],wb['command'])]
for label,rows,command in recipes:
 root=base/label;root.mkdir(mode=0o700);tmp=root/'tmp';tmp.mkdir(mode=0o700)
 before=[]
 for row in rows:
  rel=pathlib.PurePosixPath(row['path'])
  if rel.is_absolute() or '..' in rel.parts or str(rel)!=row['path']:raise RuntimeError('Unsafe input path')
  data=bodies[row['gitBlob']]
  if len(data)!=row['bytes'] or digest(data)!=row['sha256']:raise RuntimeError('Input bytes differ')
  dest=root/row['path'];dest.parent.mkdir(parents=True,exist_ok=True)
  with dest.open('xb') as f:f.write(data)
  before.append({'path':row['path'],'gitBlob':git(data),'bytes':len(data),'sha256':digest(data)})
 env=os.environ.copy();env['PYTHONDONTWRITEBYTECODE']='1';env['TMPDIR']=str(tmp)
 started=now()
 p=subprocess.Popen(command,cwd=root,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,start_new_session=True)
 timed=False
 try:out,err=p.communicate(timeout=22)
 except subprocess.TimeoutExpired:
  timed=True;os.killpg(p.pid,signal.SIGTERM)
  try:out,err=p.communicate(timeout=3)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);out,err=p.communicate(timeout=2)
 ended=now()
 if len(out)+len(err)>200000:raise RuntimeError('Unexpected output size')
 after=[]
 for row in before:
  dest=root/row['path']
  if not dest.is_file() or dest.is_symlink():raise RuntimeError('Input shape changed')
  data=dest.read_bytes();after.append({'path':row['path'],'gitBlob':git(data),'bytes':len(data),'sha256':digest(data)})
 unchanged=before==after
 remaining=[str(p.relative_to(tmp)) for p in tmp.rglob('*')]
 match=re.search(r'Ran (\d+) tests? in',err)
 records.append({'label':label,'command':command,'cwd':str(root),'startedUTC':started,'finishedUTC':ended,'pid':p.pid,'pgid':p.pid,'exit':p.returncode,'timedOut':timed,'stdout':out,'stderr':err,'reportedTests':int(match.group(1)) if match else None,'inputsBefore':before,'inputsAfter':after,'inputsUnchanged':unchanged,'tmpRemaining':remaining})
 if not unchanged or remaining or timed:raise RuntimeError('Fixture custody/timeout gate failed')
observations=[]
for index in range(2):
 states=[]
 for r in records:
  pid=r['pid'];group=[]
  for n in os.listdir('/proc'):
   if not n.isdigit():continue
   try:
    raw=open('/proc/'+n+'/stat').read();tail=raw.rsplit(')',1)[1].split()
    if int(tail[2])==pid:group.append(int(n))
   except (FileNotFoundError,ProcessLookupError):pass
  states.append({'pid':pid,'pidExists':os.path.exists('/proc/'+str(pid)),'pgMembers':group})
 observations.append({'atUTC':now(),'states':states})
 if index==0:time.sleep(1)
if any(s['pidExists'] or s['pgMembers'] for o in observations for s in o['states']):raise RuntimeError('Owned child still present')
try:
 import yaml
 yamlInfo={'version':getattr(yaml,'__version__',None),'path':yaml.__file__,'sha256':digest(pathlib.Path(yaml.__file__).read_bytes())}
except ImportError:yamlInfo={'available':False}
checks={
 'host350Red':records[0]['exit']==1 and records[0]['reportedTests']==1 and 'FAIL: test_current_complete350_requires_original_test_source_fingerprint' in records[0]['stderr'] and 'Original exact Host case counts changed or were incomplete' in records[0]['stderr'] and 'ERROR:' not in records[0]['stderr'],
 'host350Green':records[1]['exit']==0 and records[1]['reportedTests']==16 and '\nOK\n' in records[1]['stderr'],
 'hostOnlyRed':records[2]['exit']==1 and records[2]['reportedTests']==2 and "KeyError: 'host_only_validation'" in records[2]['stderr'] and 'errors=1' in records[2]['stderr'] and 'FAIL:' not in records[2]['stderr'],
 'hostOnlyGreen':records[3]['exit']==0 and records[3]['reportedTests']==2 and '\nOK\n' in records[3]['stderr']}
result={'schema':1,'kind':'ACTUAL_ORIGINAL_HOST_CI_SELECTED_CLASS_BASELINE_CANDIDATE_RESULTS','scope':'Original portable unittest classes; constructed proof transport only, no genuine Host reuse/native/workflow acceptance','root':str(base),'uid':os.geteuid(),'observedUTC':now(),'python':sys.version,'yaml':yamlInfo,'freeBefore':free,'memoryAvailableBefore':mem,'freeAfter':shutil.disk_usage(base).free,'records':records,'physicalObservations':observations,'resultChecks':checks,'acceptedAll':all(checks.values()),'sourceBundles':['8e0367bff2d39b8e958e8599047620c9d9b05e9e','8eda2dffb8e12d07dc217c392ca5de686c5a2197']}
raw=json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2).encode()
(base/'RESULT.json').write_bytes(raw)
p=subprocess.run(['gh','api','repos/davidpovarsky/hanlin-ai/git/blobs','--method','POST','--input','-'],input=json.dumps({'content':base64.b64encode(raw).decode(),'encoding':'base64'}).encode(),capture_output=True,timeout=12)
if p.returncode:raise RuntimeError('Result publication failed')
blob=json.loads(p.stdout)['sha']
q=subprocess.run(['gh','api','repos/davidpovarsky/hanlin-ai/git/blobs/'+blob],capture_output=True,timeout=12)
if q.returncode or base64.b64decode(json.loads(q.stdout)['content'])!=raw:raise RuntimeError('Result full readback mismatch')
print(json.dumps({'resultBlob':blob,'bytes':len(raw),'sha256':digest(raw),'fullReadbackExact':True,'resultChecks':checks,'root':str(base),'records':[dict((k,v) for k,v in r.items() if k in ['label','reportedTests','exit','timedOut','pid','pgid','inputsUnchanged','tmpRemaining','startedUTC','finishedUTC']) for r in records],'physicalAllAbsent':True,'freeAfter':result['freeAfter']}))
