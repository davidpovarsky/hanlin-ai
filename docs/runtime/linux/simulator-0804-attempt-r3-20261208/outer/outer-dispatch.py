from pathlib import Path
import subprocess,json,hashlib,datetime,time,os,signal,sys
root=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
base=root/'Scripts/Runtime/linux-poc/simulator/candidate-0804'
out=Path('/Users/m1/builds/hanlin-linux-sim-0804-outer-ff770f81-r3')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(name,value):
 with (out/name).open('x') as f:f.write(json.dumps(value,indent=2,sort_keys=True)+'\n')
assert out.is_dir() and not (out/'dispatch-start.json').exists()
assert sha(out/'preflight.json')=='efefb9d276cab89b81e48f31dbba2b45823d7413e21df88512d7abac10fefdb7'
pre=json.loads((out/'preflight.json').read_bytes());assert pre['capacityPass'] is True
assert sha(out/'independent-source-review.json')=='416f1be42b50d79c169b9be7a83ff598f4d84e19508a06cdf3e67c0643d0db28'
assert sha(base/'dispatch.py')=='7ff3983fc51390488b47846e11f32d4ab5b3cae2ff992328067f8ff77b3d1128'
assert sha(base/'dispatch-specification-r3.json')=='7a7f15dd1222e459356914587c39a53e5a6ecb837d54bb9a30ebfd2d9f87f3a7'
head=subprocess.run(['git','-C',str(root),'rev-parse','HEAD'],check=True,capture_output=True,text=True).stdout.strip()
assert head=='aee75dca479b48f1f740c422e7271c1ea529002a'
status=subprocess.run(['git','-C',str(root),'status','--porcelain','--untracked-files=all'],check=True,capture_output=True,text=True).stdout.splitlines()
assert status in ([],['?? .storage-pin'])
assert not Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r3').exists()
(out/'tmp').mkdir()
(out/'outer-dispatch.py').write_bytes(Path(__file__).read_bytes())
argv=['/usr/bin/nice','-n','19',sys.executable,str(base/'dispatch.py'),'--spec',str(base/'dispatch-specification-r3.json'),'--controller-revision','ea6c895fca54ada0509859e9acfc695f1d0dde79','--workspace','/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r3','--execute']
env={'HOME':os.environ['HOME'],'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'en_US.UTF-8','LC_ALL':'C','TMPDIR':str(out/'tmp'),'PYTHONDONTWRITEBYTECODE':'1'}
started=utc();clock=time.monotonic();timed_out=False;signals=[]
with (out/'controller.stdout').open('xb') as stdout,(out/'controller.stderr').open('xb') as stderr:
 child=subprocess.Popen(argv,cwd=root,env=env,stdout=stdout,stderr=stderr,start_new_session=True,close_fds=True)
 save('dispatch-start.json',{'schema':1,'startedUTC':started,'argv':argv,'environment':env,'sourceHead':head,'sourceController':'ea6c895fca54ada0509859e9acfc695f1d0dde79','reviewSHA256':sha(out/'independent-source-review.json'),'preflightSHA256':sha(out/'preflight.json'),'ownedPID':child.pid,'ownedPGID':child.pid,'waitSeconds':650,'timeoutTerminationGraceSeconds':10,'timeoutKillGraceSeconds':5,'timeoutGraceIsCleanupOnly':True,'rootAuthorizedOneOperation':True,'automaticRetry':False,'productionOrDistributionAuthorized':False})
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
 result={'schema':1,'startedUTC':started,'finishedUTC':utc(),'elapsedSeconds':time.monotonic()-clock,'ownedPID':child.pid,'exitCode':child.returncode,'outerTimedOut':timed_out,'signalsSent':signals,'ownedLeaderReaped':child.poll() is not None,'stdoutSHA256':sha(out/'controller.stdout'),'stderrSHA256':sha(out/'controller.stderr'),'sourceSHA256After':sha(base/'dispatch.py'),'specSHA256After':sha(base/'dispatch-specification-r3.json'),'automaticRetry':False}
summary=Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r3/receipts/summary.json')
if summary.is_file():
 result['innerSummarySHA256']=sha(summary)
 j=json.loads(summary.read_bytes())
 result['innerOutcome']={k:j.get(k) for k in ['status','failed_phase','error','duration_seconds','owned_device','cleanup','executed_test']}
 if result['innerOutcome'].get('executed_test'):
  e=result['innerOutcome']['executed_test'];result['innerOutcome']['executed_test']={k:e.get(k) for k in ['binary_sha256','binary_bytes','attachment_sha256']};result['innerOutcome']['executed_test']['rows']=len(e.get('rows',[]))
save('dispatch-result.json',result)
print(json.dumps(result))
