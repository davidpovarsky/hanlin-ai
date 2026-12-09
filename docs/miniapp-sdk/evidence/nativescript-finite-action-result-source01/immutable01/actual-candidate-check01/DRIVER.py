import os,json,pathlib,subprocess,hashlib,datetime,time,shutil,signal
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-nativescript-finite-action-result-3be487f3')
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/nativescript-finite-action-result-source01')
D=E/'actual-candidate-check01';D.mkdir(exist_ok=False)
(D/'DRIVER.py').write_bytes(pathlib.Path(__file__).read_bytes())
plan=json.loads((E/'PLAN.json').read_text())
freeze=json.loads((E/'GENERATED-SOURCE-FREEZE.json').read_text())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for row in freeze['rows']:assert sha(W/row['path'])==row['sha256'],row['path']
assert sha(pathlib.Path(plan['nodePath']))==plan['nodeSHA256']
assert sha(pathlib.Path(plan['compilerPath']))==plan['compilerSHA256']
mem=int(next(x for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')).split()[1])*1024
free=shutil.disk_usage(str(W)).free
assert mem>=plan['resourcePlan']['minimumMemAvailableBytes'] and free>=plan['resourcePlan']['minimumFreeBytes']
pre={'command':plan['checkCommand'],'cwd':str(W),'generatedFreezeSHA256':sha(E/'GENERATED-SOURCE-FREEZE.json'),'sourceSHA256':sha(W/'Scripts/NativeScript/host-services.ts'),'testSHA256':plan['sameBaselineCandidateTestSHA256'],'generatorSHA256':plan['generatorSHA256'],'nodeSHA256':plan['nodeSHA256'],'compilerSHA256':plan['compilerSHA256'],'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeBytes':free,'memAvailableBytes':mem,'deadlineSeconds':60,'drainSeconds':5}
(D/'PRE-RUN.json').write_text(json.dumps(pre,indent=2)+'\n')
start=time.monotonic();signals=[];timedout=False
with (D/'stdout.log').open('wb') as out,(D/'stderr.log').open('wb') as err:
 p=subprocess.Popen(plan['checkCommand'],cwd=W,stdout=out,stderr=err,stdin=subprocess.DEVNULL,start_new_session=True,env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1'))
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
postRows=[{'path':row['path'],'sha256':sha(W/row['path']),'unchangedDuringCheck':sha(W/row['path'])==row['sha256']} for row in freeze['rows']]
result={**pre,'pid':pid,'pgid':pid,'exit':p.returncode,'elapsedSeconds':elapsed,'timedOut':timedout,'signals':signals,'closure':closure,'postTestSHA256':sha(W/'Scripts/NativeScript/host-service-actions.test.mjs'),'stdoutSHA256':sha(D/'stdout.log'),'stderrSHA256':sha(D/'stderr.log'),'atEnd':datetime.datetime.now(datetime.timezone.utc).isoformat(),'allSourceAndOutputBytesUnchangedDuringCheck':all(x['unchangedDuringCheck'] for x in postRows),'claim':'One unchanged original producer --check invocation owns original type fixtures, generated drift and both existing Node test files. Native execution is separate and NOT_RUN.'}
(D/'POST-INPUTS.json').write_text(json.dumps(postRows,indent=2)+'\n')
(D/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'result':result,'resultSHA256':sha(D/'RESULT.json'),'stdout':(D/'stdout.log').read_text(),'stderr':(D/'stderr.log').read_text()}))
