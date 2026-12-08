from pathlib import Path
import subprocess,hashlib,json,time,datetime,os,signal,sys
root=Path('/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01')
control=root/'controller'
wanted={'resource_probe.py':'cadd20f053592e4b1ab717e29e211e438cdc56deaa0aef1aa55bf9e02ee3a194','owned_workers.py':'4004d7845ef7843e49508d8286088bb6633852a55c35be1fa720df2f59574b73'}
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
before={name:digest(control/name) for name in wanted};assert before==wanted
argv=[sys.executable,str(control/'resource_probe.py'),str(root)]
started=datetime.datetime.now(datetime.timezone.utc).isoformat();t=time.monotonic()
p=subprocess.Popen(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
signals=[];timeout=False;partialout=b'';partialerr=b''
try:
 stdout,stderr=p.communicate(timeout=4)
except subprocess.TimeoutExpired as exc:
 timeout=True;partialout=exc.output or b'';partialerr=exc.stderr or b''
 try:
  os.killpg(p.pid,0)
 except ProcessLookupError:pass
 else:
  os.killpg(p.pid,signal.SIGTERM);signals.append('SIGTERM_OWN_DIAGNOSTIC_GROUP')
 try:stdout,stderr=p.communicate(timeout=2)
 except subprocess.TimeoutExpired:
  os.killpg(p.pid,signal.SIGKILL);signals.append('SIGKILL_OWN_DIAGNOSTIC_GROUP');stdout,stderr=p.communicate(timeout=2)
def state(fn):
 try:fn();return 'PRESENT'
 except ProcessLookupError:return 'ABSENT_ESRCH'
 except PermissionError:return 'UNKNOWN_EPERM'
elapsed=time.monotonic()-t;after={name:digest(control/name) for name in wanted}
def text(b):return b.decode('utf-8','replace') if isinstance(b,bytes) else b
record={'owner':'/root/miniapps_share','scope':'ONE_ORIGINAL_RESOURCE_PROBE_DIAGNOSTIC_NO_ADMISSION','startedAtUTC':started,'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'argv':argv,'pid':p.pid,'pgid':p.pid,'elapsedSeconds':elapsed,'monotonicClockImplementation':time.get_clock_info('monotonic').implementation,'timeoutSeconds':4,'timedOut':timeout,'returncode':p.returncode,'signals':signals,'stdout':text(stdout),'stderr':text(stderr),'partialStdoutOnTimeout':text(partialout),'partialStderrOnTimeout':text(partialerr),'sourceBefore':before,'sourceAfter':after,'sourceUnchanged':after==before,'processState':state(lambda:os.kill(p.pid,0)),'groupState':state(lambda:os.killpg(p.pid,0)),'prepare04Exists':(root/'execution-prepare04').exists(),'newControllerExists':(root/'controller-metadata04-generation01').exists(),'nativeStarted':False}
folder=root/'control02-resource-probe-diagnostic01';folder.mkdir(exist_ok=False)
dest=folder/'RESULT.json';b=(json.dumps(record,indent=2)+'\n').encode();dest.write_bytes(b)
print(json.dumps({'receiptPath':str(dest),'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b),'result':record}))
