from pathlib import Path
import subprocess,json,hashlib,datetime,time,os,signal,sys
root=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
base=root/'Scripts/Runtime/linux-poc/simulator/candidate-0804'
out=Path('/Users/m1/builds/hanlin-linux-sim-0804-outer-ff770f81-r2')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(name,value):
 with (out/name).open('x') as f:f.write(json.dumps(value,indent=2,sort_keys=True)+'\n')
assert out.is_dir() and not (out/'dispatch-start.json').exists()
assert sha(out/'preflight.json')=='50027582e7bd24052379b1323e90f48620696e4de93d08533725be5c8aae5aa4'
pre=json.loads((out/'preflight.json').read_bytes());assert pre['capacityPass'] is True
assert sha(out/'independent-source-review.json')=='acf300d5bf5fec899b00b22f44058e8e5e348f68a79686de51ca4e888dd8092f'
assert sha(base/'dispatch.py')=='778138eefdf7757e66d68a408fb97e807f38f754bf2ee5f910a7795e5f802284'
assert sha(base/'dispatch-specification-r2.json')=='9506b96bf8c6ff3f15b06e5fb50cdc59a4b162eb6bd147096c85f09f7902fdf6'
head=subprocess.run(['git','-C',str(root),'rev-parse','HEAD'],check=True,capture_output=True,text=True).stdout.strip()
assert head=='d4b493a50dfced43b9ff8715520838453e51d37e'
status=subprocess.run(['git','-C',str(root),'status','--porcelain','--untracked-files=all'],check=True,capture_output=True,text=True).stdout.splitlines()
assert status in ([],['?? .storage-pin'])
assert not Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r2').exists()
(out/'tmp').mkdir()
(out/'outer-dispatch.py').write_bytes(Path(__file__).read_bytes())
argv=['/usr/bin/nice','-n','19',sys.executable,str(base/'dispatch.py'),'--spec',str(base/'dispatch-specification-r2.json'),'--controller-revision','c56ced0b0025004157fbd6394fa7912a56e8d3c2','--workspace','/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r2','--execute']
env={'HOME':os.environ['HOME'],'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'en_US.UTF-8','LC_ALL':'C','TMPDIR':str(out/'tmp'),'PYTHONDONTWRITEBYTECODE':'1'}
started=utc();clock=time.monotonic();timed_out=False;signals=[]
with (out/'controller.stdout').open('xb') as stdout,(out/'controller.stderr').open('xb') as stderr:
 child=subprocess.Popen(argv,cwd=root,env=env,stdout=stdout,stderr=stderr,start_new_session=True,close_fds=True)
 save('dispatch-start.json',{'schema':1,'startedUTC':started,'argv':argv,'environment':env,'sourceHead':head,'sourceController':'c56ced0b0025004157fbd6394fa7912a56e8d3c2','reviewSHA256':sha(out/'independent-source-review.json'),'preflightSHA256':sha(out/'preflight.json'),'ownedPID':child.pid,'ownedPGID':child.pid,'waitSeconds':650,'timeoutTerminationGraceSeconds':10,'timeoutKillGraceSeconds':5,'timeoutGraceIsCleanupOnly':True,'rootAuthorizedOneOperation':True,'automaticRetry':False,'productionOrDistributionAuthorized':False})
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
 result={'schema':1,'startedUTC':started,'finishedUTC':utc(),'elapsedSeconds':time.monotonic()-clock,'ownedPID':child.pid,'exitCode':child.returncode,'outerTimedOut':timed_out,'signalsSent':signals,'ownedLeaderReaped':child.poll() is not None,'stdoutSHA256':sha(out/'controller.stdout'),'stderrSHA256':sha(out/'controller.stderr'),'sourceSHA256After':sha(base/'dispatch.py'),'specSHA256After':sha(base/'dispatch-specification-r2.json'),'automaticRetry':False}
summary=Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r2/receipts/summary.json')
if summary.is_file():
 result['innerSummarySHA256']=sha(summary)
 j=json.loads(summary.read_bytes())
 result['innerOutcome']={k:j.get(k) for k in ['status','failed_phase','error','duration_seconds','owned_device','cleanup','executed_test']}
 if result['innerOutcome'].get('executed_test'):
  e=result['innerOutcome']['executed_test'];result['innerOutcome']['executed_test']={k:e.get(k) for k in ['binary_sha256','binary_bytes','attachment_sha256']};result['innerOutcome']['executed_test']['rows']=len(e.get('rows',[]))
save('dispatch-result.json',result)
print(json.dumps(result))
