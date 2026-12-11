from pathlib import Path
import subprocess,json,hashlib,datetime,time,os,signal,sys
root=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
base=root/'Scripts/Runtime/linux-poc/simulator/candidate-0804'
out=Path('/Users/m1/builds/hanlin-linux-sim-0804-outer-ff770f81-r4')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(name,value):
 with (out/name).open('x') as f:f.write(json.dumps(value,indent=2,sort_keys=True)+'\n')
assert out.is_dir() and not (out/'dispatch-start.json').exists()
assert sha(out/'preflight.json')=='57a2ec8de340277b0d59c32a4c14bfb1399d2b5a2e6620af5db5631c0fcbfb59'
pre=json.loads((out/'preflight.json').read_bytes());assert pre['capacityPass'] is True
assert sha(out/'independent-source-review.json')=='72d5f67d84290939762835f8dfc0c6ed7b58cb4939d2b3350ba36e17721d2991'
assert sha(base/'dispatch.py')=='caef5811bfe5e53701f5f2f246b80d6e038d5d0ebff16446d48e52d7634a9db8'
assert sha(base/'dispatch-specification-r4.json')=='9db808f2270e692b4548545a8ce78fd0eb10203f10756075c85e47d25190e3f9'
head=subprocess.run(['git','-C',str(root),'rev-parse','HEAD'],check=True,capture_output=True,text=True).stdout.strip()
assert head=='85366b34786cee4fb113a2591061fbfa842662d6'
status=subprocess.run(['git','-C',str(root),'status','--porcelain','--untracked-files=all'],check=True,capture_output=True,text=True).stdout.splitlines()
assert status in ([],['?? .storage-pin'])
assert not Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r4').exists()
(out/'tmp').mkdir()
(out/'outer-dispatch.py').write_bytes(Path(__file__).read_bytes())
argv=['/usr/bin/nice','-n','19',sys.executable,str(base/'dispatch.py'),'--spec',str(base/'dispatch-specification-r4.json'),'--controller-revision','a47de6b69c79f71b592ea8a8fe9b34d2ad4aa14a','--workspace','/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r4','--execute']
env={'HOME':os.environ['HOME'],'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'en_US.UTF-8','LC_ALL':'C','TMPDIR':str(out/'tmp'),'PYTHONDONTWRITEBYTECODE':'1'}
started=utc();clock=time.monotonic();timed_out=False;signals=[]
with (out/'controller.stdout').open('xb') as stdout,(out/'controller.stderr').open('xb') as stderr:
 child=subprocess.Popen(argv,cwd=root,env=env,stdout=stdout,stderr=stderr,start_new_session=True,close_fds=True)
 save('dispatch-start.json',{'schema':1,'startedUTC':started,'argv':argv,'environment':env,'sourceHead':head,'sourceController':'a47de6b69c79f71b592ea8a8fe9b34d2ad4aa14a','reviewSHA256':sha(out/'independent-source-review.json'),'preflightSHA256':sha(out/'preflight.json'),'ownedPID':child.pid,'ownedPGID':child.pid,'waitSeconds':650,'timeoutTerminationGraceSeconds':10,'timeoutKillGraceSeconds':5,'timeoutGraceIsCleanupOnly':True,'rootAuthorizedOneOperation':True,'automaticRetry':False,'productionOrDistributionAuthorized':False})
 try:child.wait(timeout=650)
 except subprocess.TimeoutExpired:
  timed_out=True
  try:os.killpg(child.pid,signal.SIGTERM);signals.append('SIGTERM')
  except ProcessLookupError:pass
  try:child.wait(timeout=10)
  except subprocess.TimeoutExpired:
   try:os.killpg(child.pid,signal.SIGKILL);signals.append('SIGKILL')
   except ProcessLookupError:pass
   child.wait(timeout=5)
 result={'schema':1,'startedUTC':started,'finishedUTC':utc(),'elapsedSeconds':time.monotonic()-clock,'ownedPID':child.pid,'exitCode':child.returncode,'outerTimedOut':timed_out,'signalsSent':signals,'ownedLeaderReaped':child.poll() is not None,'stdoutSHA256':sha(out/'controller.stdout'),'stderrSHA256':sha(out/'controller.stderr'),'sourceSHA256After':sha(base/'dispatch.py'),'specSHA256After':sha(base/'dispatch-specification-r4.json'),'automaticRetry':False}
summary=Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r4/receipts/summary.json')
if summary.is_file():
 result['innerSummarySHA256']=sha(summary)
 j=json.loads(summary.read_bytes())
 result['innerOutcome']={k:j.get(k) for k in ['status','failed_phase','error','duration_seconds','owned_device','cleanup','executed_test']}
 if result['innerOutcome'].get('executed_test'):
  e=result['innerOutcome']['executed_test'];result['innerOutcome']['executed_test']={k:e.get(k) for k in ['binary_sha256','binary_bytes','attachment_sha256']};result['innerOutcome']['executed_test']['rows']=len(e.get('rows',[]))
save('dispatch-result.json',result)
print(json.dumps(result))
