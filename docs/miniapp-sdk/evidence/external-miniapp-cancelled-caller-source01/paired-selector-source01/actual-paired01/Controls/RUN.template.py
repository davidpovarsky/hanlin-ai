import os,json,pathlib,subprocess,hashlib,datetime,time,shutil,signal,stat,sys,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-tests-actual01")
phase=sys.argv[1]
assert phase in ('baseline','candidate'),phase
W=E/('Repository-'+phase)
plan=json.loads((E/'PLAN.json').read_bytes())['phases'][phase]
freeze=json.loads((E/plan['freeze']).read_bytes())
deps=json.loads((E/'DEPENDENCIES.json').read_bytes())
authority=json.loads((E/('AUTHORITY-'+phase+'.json')).read_bytes())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert authority['execute'] is True and authority['phase']==phase
assert authority['driverSHA256']==sha(pathlib.Path(__file__))
assert authority['planSHA256']==sha(E/'PLAN.json')
assert authority['freezeSHA256']==sha(E/plan['freeze'])
assert authority['dependencySHA256']==sha(E/'DEPENDENCIES.json')
assert authority['runtimeNotice']=='PENDING_CANONICAL_RUNTIME_NOTICE_NOT_AUTHORIZED'
for row in freeze['rows']:
 p=W/row['path'];s=p.lstat();assert stat.S_ISREG(s.st_mode)
 now={'path':row['path'],'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
 assert now==row,(row['path'],now,row)
for row in deps['rows']:
 p=pathlib.Path(row['path']);s=p.lstat();assert stat.S_ISREG(s.st_mode)
 now={'path':str(p),'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
 assert now==row,(str(p),now,row)
for row in deps['toolLinks']:
 p=pathlib.Path(row['path']);s=p.lstat();assert stat.S_ISLNK(s.st_mode)
 now={'path':str(p),'target':os.readlink(p),'resolvedPath':str(p.resolve()),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
 assert now==row,(str(p),now,row)
assert len(freeze['rows'])==plan['expectedSourceRows']==8 and len(deps['rows'])==plan['expectedDependencyRows'] and len(deps['toolLinks'])==plan['expectedToolLinks']
assert len(plan['sourcePaths'])==8 and {row['path'] for row in freeze['rows']}==set(plan['sourcePaths'])
assert sha(pathlib.Path(plan['pythonPath']))==plan['pythonSHA256']
assert str(pathlib.Path(plan['pythonPath']).resolve())==plan['pythonRealPath']
assert sha(W/plan['runnerPath'])==plan['runnerSHA256']
assert sha(W/plan['testPath'])==plan['testSHA256']
assert sha(W/plan['fixedInventoryPath'])==plan['fixedInventorySHA256']
if phase=='candidate':
 prior=json.loads((E/'actual-baseline01/RESULT.json').read_bytes())
 closed=json.loads((E/'actual-baseline01/PAIRED-CLOSURE.json').read_bytes())
 classified=json.loads((E/'ROOT-BASELINE-CLASSIFICATION.json').read_bytes())
 assert prior['phase']=='baseline' and prior['cwd']==str(E/'Repository-baseline')
 assert prior['exit']==1 and not prior['timedOut'] and not prior['signals']
 assert prior['command']==plan['baselineCommand'] and prior['pythonSHA256']==plan['pythonSHA256']
 assert sha(E/'actual-baseline01/stdout.log')==prior['stdoutSHA256'] and sha(E/'actual-baseline01/stderr.log')==prior['stderrSHA256']
 assert prior['authoredFreezeSHA256']==sha(E/'BASELINE-SOURCE-FREEZE.json')
 assert prior['runnerSHA256']==prior['postRunnerSHA256']==plan['baselineRunnerSHA256']
 assert prior['testSHA256']==prior['postTestSHA256']==plan['testSHA256']
 assert prior['fixedInventorySHA256']==prior['postFixedInventorySHA256']==plan['fixedInventorySHA256']
 assert closed['phase']=='baseline' and closed['resultSHA256']==sha(E/'actual-baseline01/RESULT.json')
 assert closed['providerSHA256']==sha(E/'actual-baseline01/PROVIDER-TERMINAL.json')
 assert closed['commandExit']==1 and not closed['timedOut'] and not closed['signals']
 assert closed['sourceRows']==8 and closed['dependencyRows']==plan['expectedDependencyRows'] and closed['toolLinks']==plan['expectedToolLinks']
 assert len(closed['observations'])==2
 assert all(set(observation['closure'])=={'pid','pgid','controllerPID','controllerPGID'} and all(v=='ESRCH' for v in observation['closure'].values()) for observation in closed['observations'])
 assert authority['baselineClassificationSHA256']==sha(E/'ROOT-BASELINE-CLASSIFICATION.json')
 assert classified['owner']=='/root' and classified['status']=='EXPECTED_BASELINE_FAILURE_CLASSIFIED'
 assert classified['expectedFailureDetected'] is True
 assert classified['childExit']==1 and classified['selectedClass']=='PairedSwiftTestingSelectorTests'
 assert classified['resultSHA256']==sha(E/'actual-baseline01/RESULT.json') and classified['pairedClosureSHA256']==sha(E/'actual-baseline01/PAIRED-CLOSURE.json')
 assert classified['providerSHA256']==sha(E/'actual-baseline01/PROVIDER-TERMINAL.json')
 assert classified['stdoutSHA256']==prior['stdoutSHA256'] and classified['stderrSHA256']==prior['stderrSHA256']
 assert classified['testSHA256']==plan['testSHA256'] and classified['baselineRunnerSHA256']==plan['baselineRunnerSHA256']
mem=int(next(x for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')).split()[1])*1024
free=shutil.disk_usage(str(W)).free
assert mem>=plan['resourcePlan']['minimumMemAvailableBytes'] and free>=plan['resourcePlan']['minimumFreeBytes']
allocated=sum(p.stat().st_blocks*512 for p in E.rglob('*') if p.is_file())
assert allocated<=plan['resourcePlan']['forecastDiskBytes']
assert not os.environ.get('PYTHONPATH') and not os.environ.get('PYTHONHOME')
assert not any((E/'Tmp').iterdir()),'Owned TMPDIR is not empty before phase'
os.environ['TMPDIR']=str(E/'Tmp')
D=E/('actual-'+phase+'01');D.mkdir(exist_ok=False)
(D/'DRIVER.py').write_bytes(pathlib.Path(__file__).read_bytes())
pre={'phase':phase,'command':plan['baselineCommand'],'cwd':str(W),'authoredFreezeSHA256':sha(E/plan['freeze']),'runnerSHA256':sha(W/plan['runnerPath']),'testSHA256':sha(W/plan['testPath']),'fixedInventorySHA256':sha(W/plan['fixedInventoryPath']),'pythonSHA256':plan['pythonSHA256'],'authoritySHA256':sha(E/('AUTHORITY-'+phase+'.json')),'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeBytes':free,'memAvailableBytes':mem,'allocatedBytesBefore':allocated,'deadlineSeconds':60,'drainSeconds':5,'controllerPID':os.getpid(),'controllerPGID':os.getpgrp(),'tmpdir':str(E/'Tmp'),'sourceRows':len(freeze['rows']),'dependencyRows':len(deps['rows']),'toolLinks':len(deps['toolLinks'])}
(D/'PRE-RUN.json').write_text(json.dumps(pre,indent=2)+'\n')
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
start=time.monotonic();signals=[];timedout=False
with (D/'stdout.log').open('wb') as out,(D/'stderr.log').open('wb') as err:
 p=subprocess.Popen(plan['baselineCommand'],cwd=W,stdout=out,stderr=err,stdin=subprocess.DEVNULL,start_new_session=True,env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1'))
 pid=p.pid
 try:p.wait(timeout=60)
 except subprocess.TimeoutExpired:
  timedout=True
  os.killpg(pid,signal.SIGTERM);signals.append('SIGTERM')
  try:p.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(pid,signal.SIGKILL);signals.append('SIGKILL');p.wait(timeout=2)
elapsed=time.monotonic()-start
closure={}
for k,f in [('pid',lambda:os.kill(pid,0)),('pgid',lambda:os.killpg(pid,0))]:
 try:f();closure[k]='PRESENT'
 except ProcessLookupError:closure[k]='ESRCH'
 except PermissionError:closure[k]='EPERM'
result={**pre,'pid':pid,'pgid':pid,'exit':p.returncode,'elapsedSeconds':elapsed,'timedOut':timedout,'signals':signals,'closure':closure,'postRunnerSHA256':sha(W/plan['runnerPath']),'postTestSHA256':sha(W/plan['testPath']),'postFixedInventorySHA256':sha(W/plan['fixedInventoryPath']),'stdoutSHA256':sha(D/'stdout.log'),'stderrSHA256':sha(D/'stderr.log'),'atEnd':datetime.datetime.now(datetime.timezone.utc).isoformat(),'childMaxRSSKiB':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'claim':plan['claim']}
(D/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'result':result,'resultSHA256':sha(D/'RESULT.json'),'stdout':(D/'stdout.log').read_text(),'stderr':(D/'stderr.log').read_text()}))
