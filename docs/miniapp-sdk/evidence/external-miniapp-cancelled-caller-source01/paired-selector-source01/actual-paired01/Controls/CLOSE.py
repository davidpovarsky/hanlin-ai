import os,json,pathlib,hashlib,datetime,time,stat,sys
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-tests-actual01")
phase=sys.argv[1]
assert phase in ('baseline','candidate')
W=E/('Repository-'+phase)
D=E/('actual-'+phase+'01')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
raw=json.loads((D/'RESULT.json').read_bytes())
provider=json.loads((D/'PROVIDER-TERMINAL.json').read_bytes())
assert provider['ok'] and provider['job']['status']=='succeeded' and provider['job']['exit_code']==0
assert json.loads(provider['job']['output'])['result']==raw
assert json.loads(provider['job']['output'])['resultSHA256']==sha(D/'RESULT.json')
assert sha(D/'stdout.log')==raw['stdoutSHA256'] and sha(D/'stderr.log')==raw['stderrSHA256']
setup=json.loads((E/'DEPENDENCIES.json').read_bytes())
plan=json.loads((E/'PLAN.json').read_bytes())['phases'][phase]
freeze=json.loads((E/plan['freeze']).read_bytes())
assert raw['phase']==phase and raw['cwd']==str(W)
assert raw['authoredFreezeSHA256']==sha(E/plan['freeze'])
assert len(freeze['rows'])==plan['expectedSourceRows']==8 and len(plan['sourcePaths'])==8
assert {row['path'] for row in freeze['rows']}==set(plan['sourcePaths'])
assert len(setup['rows'])==plan['expectedDependencyRows'] and len(setup['toolLinks'])==plan['expectedToolLinks']
observations=[]
for i in range(2):
 pid=raw['pid'];assert raw['pgid']==pid
 closure={}
 for k,f in [('pid',lambda:os.kill(pid,0)),('pgid',lambda:os.killpg(pid,0)),('controllerPID',lambda:os.kill(raw['controllerPID'],0)),('controllerPGID',lambda:os.killpg(raw['controllerPGID'],0))]:
  try:f();closure[k]='PRESENT'
  except ProcessLookupError:closure[k]='ESRCH'
  except PermissionError:closure[k]='EPERM'
 identities=[]
 for row in freeze['rows']:
  p=W/row['path'];s=p.lstat();assert stat.S_ISREG(s.st_mode)
  now={'path':row['path'],'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
  assert now==row,(row['path'],now,row);identities.append(now)
 for row in setup['rows']:
  p=pathlib.Path(row['path']);s=p.lstat();assert stat.S_ISREG(s.st_mode)
  now={'path':str(p),'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
  assert now==row,(str(p),now,row);identities.append(now)
 linkIdentities=[]
 for row in setup['toolLinks']:
  p=pathlib.Path(row['path']);s=p.lstat();assert stat.S_ISLNK(s.st_mode)
  now={'path':str(p),'target':os.readlink(p),'resolvedPath':str(p.resolve()),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
  assert now==row,(str(p),now,row);linkIdentities.append(now)
 observations.append({'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pid':pid,'pgid':raw['pgid'],'controllerPID':raw['controllerPID'],'controllerPGID':raw['controllerPGID'],'closure':closure,'allIdentitiesExact':True,'identityCount':len(identities),'toolLinkCount':len(linkIdentities),'toolLinksSHA256':hashlib.sha256(json.dumps(linkIdentities,sort_keys=True,separators=(',',':')).encode()).hexdigest(),'identitiesSHA256':hashlib.sha256(json.dumps(identities,sort_keys=True,separators=(',',':')).encode()).hexdigest()})
 assert all(v=='ESRCH' for v in closure.values()),closure
 if i==0:time.sleep(.25)
allocated=sum(p.stat().st_blocks*512 for p in E.rglob('*') if p.is_file())
assert allocated<=plan['resourcePlan']['forecastDiskBytes'],allocated
tmp=list((E/'Tmp').iterdir());assert not tmp,tmp
out={'phase':phase,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'providerJob':provider['job']['id'],'providerSHA256':sha(D/'PROVIDER-TERMINAL.json'),'resultSHA256':sha(D/'RESULT.json'),'commandExit':raw['exit'],'timedOut':raw['timedOut'],'signals':raw['signals'],'observations':observations,'sourceRows':len(freeze['rows']),'dependencyRows':len(setup['rows']),'toolLinks':len(setup['toolLinks']),'knownProcessClosureOnly':True,'ownedTemporaryRows':[],'allocatedBytes':allocated,'native':'NOT_RUN'}
b=(json.dumps(out,indent=2)+'\n').encode();fd=os.open(D/'PAIRED-CLOSURE.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
with os.fdopen(fd,'wb') as f:f.write(b)
print(json.dumps({'path':str(D/'PAIRED-CLOSURE.json'),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'result':out}))
