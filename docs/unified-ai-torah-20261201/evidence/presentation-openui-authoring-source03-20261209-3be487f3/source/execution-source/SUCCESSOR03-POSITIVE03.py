
import os,subprocess,json,pathlib,hashlib,time,datetime,signal,errno
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-openui-authoring-contract-3be487f3')
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-openui-authoring-source01')
D=E/"successor03-positive03";D.mkdir()
T='AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-authoring.test.mjs'
P='AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs'
assert hashlib.sha256((W/P).read_bytes()).hexdigest()=='3df2eabc8a3dfca2e422b5bed491c21482af36ede02d3cf826d7a151b790c08e'
assert hashlib.sha256((W/T).read_bytes()).hexdigest()=='2bdcd4613f3b24926ed28106f5c33bcb0ca71d07de883b51909bee02b467fc1a'
tmp=D/'tmp';tmp.mkdir()
compiler='/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/nativescript-action-error-display-tooling01/typescript-5.9.3/lib/typescript.js'
cmd=['/opt/nodejs/bin/node','--test','--test-name-pattern=^(?:OpenUI native presentations preserve original source and exact profile through authoring|OpenUI copies preserve identical resources and ordinary sibling names)$',str(W/T)]
env={**os.environ,'HANLIN_AUTHORING_TYPESCRIPT':pathlib.Path(compiler).as_uri(),'HANLIN_AUTHORING_TMP':str(tmp),'HANLIN_MINIAPP_REPOSITORY_ROOT':str(W)}
(E/'execution-source/SUCCESSOR03-POSITIVE03.py').write_text(pathlib.Path(__file__).read_text())
start=time.monotonic(); begun=datetime.datetime.now(datetime.timezone.utc).isoformat()
signaled=[];timedout=False
with (D/'stdout.log').open('xb') as so,(D/'stderr.log').open('xb') as se:
 p=subprocess.Popen(cmd,cwd=W,env=env,stdin=subprocess.DEVNULL,stdout=so,stderr=se,start_new_session=True)
 pid=p.pid;pgid=os.getpgid(pid)
 try:rc=p.wait(timeout=120)
 except subprocess.TimeoutExpired:
  timedout=True;os.killpg(pgid,signal.SIGTERM);signaled.append('SIGTERM')
  try:rc=p.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(pgid,signal.SIGKILL);signaled.append('SIGKILL');rc=p.wait(timeout=5)
def observed():
 result={}
 for kind,identifier in [('pid',pid),('pgid',pgid)]:
  try:os.kill(identifier if kind=='pid' else -identifier,0);result[kind]='PRESENT'
  except ProcessLookupError:result[kind]='ESRCH'
  except PermissionError:result[kind]='EPERM'
 return result
closure=[observed()];time.sleep(.3);closure.append(observed())
logs=[]
for name in ['stdout.log','stderr.log']:
 b=(D/name).read_bytes();logs.append({'path':name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()})
record={'scope':'Revised comparison affected positive OpenUI build/revalidation and identical-resource/sibling cases. Prior-source PASS is not transferred; unchanged original120s per invocation.','argv':cmd,'cwd':str(W),'environmentBindings':{k:env[k] for k in ['HANLIN_AUTHORING_TYPESCRIPT','HANLIN_AUTHORING_TMP','HANLIN_MINIAPP_REPOSITORY_ROOT']},'beganAt':begun,'endedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'durationSeconds':time.monotonic()-start,'timeoutSeconds':120,'returncode':rc,'timedOut':timedout,'pid':pid,'pgid':pgid,'signals':signaled,'knownScopeObservations':closure,'fixtureResidue':[x.name for x in tmp.iterdir()],'productSHA256':hashlib.sha256((W/P).read_bytes()).hexdigest(),'testSHA256':hashlib.sha256((W/T).read_bytes()).hexdigest(),'logs':logs,'nativeTests':'NOT_RUN'}
b=(json.dumps(record,ensure_ascii=False,indent=2)+'\n').encode();(D/'RESULT.json').write_bytes(b)
print(json.dumps({'result':record,'resultSHA256':hashlib.sha256(b).hexdigest(),'stdout':(D/'stdout.log').read_text(),'stderr':(D/'stderr.log').read_text()},ensure_ascii=False))
