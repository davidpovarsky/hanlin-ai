
import os,subprocess,json,pathlib,hashlib,time,datetime,signal,errno
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-openui-authoring-contract-3be487f3')
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-openui-authoring-source01')
D=E/'candidate01';D.mkdir()
T='AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-authoring.test.mjs'
P='AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs'
assert hashlib.sha256((W/P).read_bytes()).hexdigest()=='871475df8bc9850857ab2a8172c68cd5eb6496e5c4d79841719ca1a435bf52cd'
assert hashlib.sha256((W/T).read_bytes()).hexdigest()=='972d591437316ae1f032d086f6c85650cd479851799c8e3f0bad1e7924866efb'
tmp=D/'tmp';tmp.mkdir()
compiler='/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/nativescript-action-error-display-tooling01/typescript-5.9.3/lib/typescript.js'
cmd=['/opt/nodejs/bin/node','--test','--test-name-pattern=^(OpenUI native|native widget presentation discriminators|ScriptWidget keeps original source|the exported system-surface declaration|system native presentations require)',str(W/T)]
env={**os.environ,'HANLIN_AUTHORING_TYPESCRIPT':pathlib.Path(compiler).as_uri(),'HANLIN_AUTHORING_TMP':str(tmp),'HANLIN_MINIAPP_REPOSITORY_ROOT':str(W)}
watched=['AI_HLY/Downstream/RuntimeCore/Node/Host','Scripts/MiniApps']
tree=subprocess.check_output(['git','-C',str(W),'ls-tree','-r','-z','HEAD','--',*watched])
inputs=[]
for raw in tree.split(b'\0'):
 if not raw:continue
 head,rel=raw.split(b'\t',1);mode,kind,blob=head.decode().split();rel=rel.decode()
 if kind!='blob':continue
 b=(W/rel).read_bytes();oid=hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
 if rel not in [P,T]:assert oid==blob,rel
 inputs.append({'path':rel,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'originalGitBlob':blob,'currentGitBlob':oid,'gitMode':mode,'physicalMode':(W/rel).stat().st_mode&511})
(E/'TEST-INPUT-CLOSURE.json').write_bytes((json.dumps({'sourceCommit':'c45647429f16ad77da8a307c3bd3cd4af4678040','files':inputs,'changedPaths':[r['path'] for r in inputs if r['originalGitBlob']!=r['currentGitBlob']]},indent=2)+'\n').encode())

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
record={'scope':'Original Node authoring file: four appended OpenUI/discriminator methods plus three unchanged relevant compatibility methods. All other original methods are source-preserved, not re-executed.','argv':cmd,'cwd':str(W),'environmentBindings':{k:env[k] for k in ['HANLIN_AUTHORING_TYPESCRIPT','HANLIN_AUTHORING_TMP','HANLIN_MINIAPP_REPOSITORY_ROOT']},'beganAt':begun,'endedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'durationSeconds':time.monotonic()-start,'timeoutSeconds':120,'returncode':rc,'timedOut':timedout,'pid':pid,'pgid':pgid,'signals':signaled,'knownScopeObservations':closure,'fixtureResidue':[x.name for x in tmp.iterdir()],'productSHA256':hashlib.sha256((W/P).read_bytes()).hexdigest(),'testSHA256':hashlib.sha256((W/T).read_bytes()).hexdigest(),'logs':logs,'nativeTests':'NOT_RUN'}
b=(json.dumps(record,ensure_ascii=False,indent=2)+'\n').encode();(D/'RESULT.json').write_bytes(b)
print(json.dumps({'result':record,'resultSHA256':hashlib.sha256(b).hexdigest(),'stdout':(D/'stdout.log').read_text(),'stderr':(D/'stderr.log').read_text()},ensure_ascii=False))
