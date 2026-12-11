from pathlib import Path
import subprocess,json,hashlib,datetime,time,os,signal,sys
root=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
base=root/'Scripts/Runtime/linux-poc/simulator/candidate-0804'
out=Path('/Users/m1/builds/hanlin-linux-sim-0804-outer-ff770f81')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(name,value):
 with (out/name).open('x') as f:f.write(json.dumps(value,indent=2,sort_keys=True)+'\n')
assert out.is_dir() and not (out/'dispatch-start.json').exists()
assert sha(out/'preflight.json')=='40dde96cea4cd11afa95fc130495d643e38c8dc34910693c12db72413915d146'
pre=json.loads((out/'preflight.json').read_bytes());assert pre['capacityPass'] is True
assert sha(out/'independent-source-review.json')=='4f06e4bf853d45be27d6a8f019f9485c0b972fa609c355327f6ef1c0351f0d21'
assert sha(base/'dispatch.py')=='2ceeae831875cba217a9eff9559520ed1ea104d6cdc1bec738f8e551e1806f07'
assert sha(base/'dispatch-specification.json')=='6d8eeca65095d90092dde7413367dd1801f10ba1e12fbb5ea753bce42700a3cd'
head=subprocess.run(['git','-C',str(root),'rev-parse','HEAD'],check=True,capture_output=True,text=True).stdout.strip()
assert head=='4b01c077339bf528c58e54cda75847e4d8c79f97'
status=subprocess.run(['git','-C',str(root),'status','--porcelain','--untracked-files=all'],check=True,capture_output=True,text=True).stdout.splitlines()
assert status in ([],['?? .storage-pin'])
assert not Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81').exists()
(out/'tmp').mkdir()
(out/'outer-dispatch.py').write_bytes(Path(__file__).read_bytes())
argv=['/usr/bin/nice','-n','19',sys.executable,str(base/'dispatch.py'),'--spec',str(base/'dispatch-specification.json'),'--controller-revision','24d4708717a3a6f716d652be77e4e032f4b646ca','--workspace','/Users/m1/builds/hanlin-linux-sim-0804-ff770f81','--execute']
env={'HOME':os.environ['HOME'],'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'en_US.UTF-8','LC_ALL':'C','TMPDIR':str(out/'tmp'),'PYTHONDONTWRITEBYTECODE':'1'}
started=utc();clock=time.monotonic();timed_out=False;signals=[]
with (out/'controller.stdout').open('xb') as stdout,(out/'controller.stderr').open('xb') as stderr:
 child=subprocess.Popen(argv,cwd=root,env=env,stdout=stdout,stderr=stderr,start_new_session=True,close_fds=True)
 save('dispatch-start.json',{'schema':1,'startedUTC':started,'argv':argv,'environment':env,'sourceHead':head,'sourceController':'24d4708717a3a6f716d652be77e4e032f4b646ca','reviewSHA256':sha(out/'independent-source-review.json'),'preflightSHA256':sha(out/'preflight.json'),'ownedPID':child.pid,'ownedPGID':child.pid,'waitSeconds':650,'timeoutTerminationGraceSeconds':10,'timeoutKillGraceSeconds':5,'timeoutGraceIsCleanupOnly':True,'rootAuthorizedOneOperation':True,'automaticRetry':False,'productionOrDistributionAuthorized':False})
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
 result={'schema':1,'startedUTC':started,'finishedUTC':utc(),'elapsedSeconds':time.monotonic()-clock,'ownedPID':child.pid,'exitCode':child.returncode,'outerTimedOut':timed_out,'signalsSent':signals,'ownedLeaderReaped':child.poll() is not None,'stdoutSHA256':sha(out/'controller.stdout'),'stderrSHA256':sha(out/'controller.stderr'),'sourceSHA256After':sha(base/'dispatch.py'),'specSHA256After':sha(base/'dispatch-specification.json'),'automaticRetry':False}
summary=Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81/receipts/summary.json')
if summary.is_file():
 result['innerSummarySHA256']=sha(summary)
 j=json.loads(summary.read_bytes())
 result['innerOutcome']={k:j.get(k) for k in ['status','failed_phase','error','duration_seconds','owned_device','cleanup','executed_test']}
 if result['innerOutcome'].get('executed_test'):
  e=result['innerOutcome']['executed_test'];result['innerOutcome']['executed_test']={k:e.get(k) for k in ['binary_sha256','binary_bytes','attachment_sha256']};result['innerOutcome']['executed_test']['rows']=len(e.get('rows',[]))
save('dispatch-result.json',result)
print(json.dumps(result))
