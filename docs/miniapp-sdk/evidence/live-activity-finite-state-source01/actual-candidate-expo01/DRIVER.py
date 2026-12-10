import os,json,pathlib,subprocess,hashlib,datetime,time,shutil,signal
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-live-activity-finite-state-3be487f3')
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/live-activity-finite-state-source01')
D=E/'actual-candidate-expo01';D.mkdir(exist_ok=False)
(D/'DRIVER.py').write_bytes(pathlib.Path(__file__).read_bytes())
plan=json.loads((E/'EXPO-PLAN.json').read_text())
freeze=json.loads((E/'EXPO-CANDIDATE-SOURCE-FREEZE.json').read_text())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for row in freeze['rows']:assert sha(W/row['path'])==row['sha256'],row['path']
assert sha(pathlib.Path(plan['nodePath']))==plan['nodeSHA256']
assert sha(pathlib.Path(plan['compilerPath']))==plan['compilerSHA256']
for row in plan['dependencyInputs']:assert sha(pathlib.Path(row['path']))==row['sha256'],row['path']
mem=int(next(x for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')).split()[1])*1024
free=shutil.disk_usage(str(W)).free
assert mem>=plan['resourcePlan']['minimumMemAvailableBytes'] and free>=plan['resourcePlan']['minimumFreeBytes']
pre={'command':plan['candidateCommand'],'cwd':str(W/'Scripts/Expo'),'authoredFreezeSHA256':sha(E/'EXPO-CANDIDATE-SOURCE-FREEZE.json'),'sourceSHA256':freeze['authoredSourceSHA256'],'testSHA256':plan['sameBaselineCandidateTestSHA256'],'originalHarnessSHA256':plan['originalHarnessSHA256'],'nodeSHA256':plan['nodeSHA256'],'compilerSHA256':plan['compilerSHA256'],'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeBytes':free,'memAvailableBytes':mem,'deadlineSeconds':60,'drainSeconds':5}
(D/'PRE-RUN.json').write_text(json.dumps(pre,indent=2)+'\n')
start=time.monotonic();signals=[];timedout=False
with (D/'stdout.log').open('wb') as out,(D/'stderr.log').open('wb') as err:
 p=subprocess.Popen(plan['candidateCommand'],cwd=W/'Scripts/Expo',stdout=out,stderr=err,stdin=subprocess.DEVNULL,start_new_session=True,env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1'))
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
result={**pre,'pid':pid,'pgid':pid,'exit':p.returncode,'elapsedSeconds':elapsed,'timedOut':timedout,'signals':signals,'closure':closure,'postTestSHA256':sha(W/'Scripts/Expo/Tests/host-services.test.mjs'),'stdoutSHA256':sha(D/'stdout.log'),'stderrSHA256':sha(D/'stderr.log'),'atEnd':datetime.datetime.now(datetime.timezone.utc).isoformat(),'claim':'One original complete Expo host-services test file: original30 outcomes plus three Live Activity state methods and18 invalid-state subcases, expected51. Original ACK/widget/legacy/provider tests retained. Native NOT_RUN.'}
(D/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'result':result,'resultSHA256':sha(D/'RESULT.json'),'stdout':(D/'stdout.log').read_text(),'stderr':(D/'stderr.log').read_text(),'diffPaths':subprocess.check_output(['/usr/bin/git','--no-optional-locks','-c','core.packedGitWindowSize=8m','-c','core.packedGitLimit=16m','-c','core.preloadIndex=false','-c','index.threads=1','-C',str(W),'diff','--name-only'],text=True)}))
