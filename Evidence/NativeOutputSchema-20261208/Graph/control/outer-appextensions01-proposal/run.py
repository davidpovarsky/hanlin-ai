import pathlib,subprocess,json,datetime,hashlib,os,signal,time
root=pathlib.Path('/Users/m1/builds/shortcuts-schema-manifests-61d240f8-3be487f3')
controller=root/'controller/run_native.py'
assert os.getuid()==501 and os.geteuid()==501
assert hashlib.sha256(controller.read_bytes()).hexdigest()=='ded3af704779d5ade43db64270bc8c88aa04d9a85fc399a18235e23bd1cdff41'
launch=root/'APPEXTENSIONS01-LAUNCH.json';assert not launch.exists()
admission=root/'outer-appextensions01';admission.mkdir(exist_ok=False)
helpers=[]
def read_command(argv):
 record={'argv':argv,'startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'timeoutSeconds':3}
 helpers.append(record)
 try:
  result=subprocess.run(argv,capture_output=True,text=True,timeout=3)
  record.update({'exitCode':result.returncode,'stdoutSHA256':hashlib.sha256(result.stdout.encode()).hexdigest(),'stdoutBytes':len(result.stdout.encode()),'stderr':result.stderr})
  assert result.returncode in [0,1],result.stderr
  return result
 except BaseException as exc:
  record['error']=type(exc).__name__+': '+str(exc);raise
 finally:
  record['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
  (admission/'READ-HELPERS.json').write_text(json.dumps(helpers,indent=2)+'\n')
p=read_command(['/bin/ps','-axo','pid=,uid=,pgid=,comm='])
assert p.returncode==0
(admission/'process-inventory.txt').write_text(p.stdout)
raw_rows=[l.strip().split(None,3) for l in p.stdout.splitlines()]
assert all(len(r)==4 for r in raw_rows)
rows=[]
for r in raw_rows:
 pid,uid,pgid=map(int,r[:3])
 assert pid>0 and pgid>=0
 rows.append([pid,uid,pgid,r[3]])
# macOS reports signed UIDs (observed distnoted UID -2); identity is numeric.
limits={}
for k in ['kern.maxproc','kern.maxprocperuid']:
 q=read_command(['/usr/sbin/sysctl','-n',k])
 assert q.returncode==0;limits[k]=int(q.stdout)
count=len(rows);uidcount=sum(1 for r in rows if r[1]==501)
pre={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'processCount':count,'uid501ProcessCount':uidcount,'limits':limits,'globalFreeSlots':limits['kern.maxproc']-count,'uid501FreeSlots':limits['kern.maxprocperuid']-uidcount,'nativeOwners':[]}
assert pre['globalFreeSlots']>=330 and pre['uid501FreeSlots']>=330
# Read long argv only for native tools or same-UID controller interpreters.
native_names={'xcodebuild','swift','swift-package','swift-test','swift-frontend','swiftc','xctest','appintentsmetadataprocessor','time'}
selected=[r for r in rows if pathlib.Path(r[3]).name in native_names or (r[1]==501 and pathlib.Path(r[3]).name.lower().startswith('python'))]
assert len(selected)<=48,'Relevant process set exceeds this bounded inspection plan'
pre['selectedPIDCount']=len(selected)
if selected:
 detail=read_command(['/bin/ps','-p',','.join(str(r[0]) for r in selected),'-o','pid=,uid=,pgid=,lstart=,command='])
 (admission/'selected-process-detail.txt').write_text(detail.stdout)
 seen=set();identities={r[0]:r for r in selected}
 for line in detail.stdout.splitlines():
  f=line.strip().split(None,8);assert len(f)==9
  pid,uid,pgid=map(int,f[:3]);assert pid>0 and pgid>=0
  assert pid in identities and [uid,pgid]==identities[pid][1:3],'Process identity changed between samples'
  seen.add(pid)
  item={'pid':pid,'uid':uid,'pgid':pgid,'comm':identities[pid][3],'start': ' '.join(f[3:8]),'command':f[8]}
  if pathlib.Path(item['comm']).name in native_names or any(s in item['command'] for s in ['phase_guard.py','run_native.py','native-runner.py','/builds/']):
   pre['nativeOwners'].append(item)
 pre['notReturnedByTargetedRead']=[r[0] for r in selected if r[0] not in seen]
 # Missing selected rows do not prove peer closure; no foreign process is signalled.
pre['readHelpers']=helpers
(root/'APPEXTENSIONS01-PROCESS-ADMISSION.json').write_text(json.dumps(pre,indent=2)+'\n')
argv=['/usr/bin/python3',str(controller),'--phase','appextensions','--peer-reserve-bytes',str(14*1024**3)]
receipt={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'owner':'/root/shortcuts_source','phase':'appextensions01','sourceCommit':'61d240f80db8178e56202ef9827e338af687ec53','argv':argv,'controllerSHA256':hashlib.sha256(controller.read_bytes()).hexdigest(),'authorization':'Root accepted agent01 evidence and admitted one appextensions01 after exact source/control review; no further phase is admitted.','nativeProductBuild':False,'resolve':False,'simulator':False,'status':'LAUNCHING'}
launch.write_text(json.dumps(receipt,indent=2)+'\n')
child=None;start=time.clock_gettime(time.CLOCK_MONOTONIC)
try:
 with (root/'appextensions01-controller.stdout.log').open('xb') as out,(root/'appextensions01-controller.stderr.log').open('xb') as err:
  child=subprocess.Popen(argv,cwd=root,stdout=out,stderr=err,start_new_session=True)
  receipt['controllerPID']=child.pid;receipt['controllerPGID']=os.getpgid(child.pid);assert receipt['controllerPGID']==child.pid
  launch.write_text(json.dumps(receipt,indent=2)+'\n')
  child.wait(timeout=55);receipt['controllerExit']=child.returncode
except BaseException as exc:
 receipt['error']=type(exc).__name__+': '+str(exc)
finally:
 if child is not None and child.poll() is None:
  assert os.getpgid(child.pid)==receipt['controllerPGID']
  os.killpg(child.pid,signal.SIGTERM)
  try:child.wait(timeout=2)
  except subprocess.TimeoutExpired:
   os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=2)
  receipt['outerControllerTermination']=True
 if child is not None:
  receipt['controllerExit']=child.poll()
  try:os.killpg(child.pid,0);receipt['controllerGroupState']='PRESENT'
  except OSError as e:receipt['controllerGroupState']='ABSENT_ESRCH' if e.errno==3 else 'INDETERMINATE_EPERM' if e.errno==1 else 'ERROR_'+str(e.errno)
 receipt['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 receipt['elapsedSeconds']=time.clock_gettime(time.CLOCK_MONOTONIC)-start
 result=root/'execution-appextensions01/RESULT.json'
 if result.exists():
  receipt['resultPath']=str(result);receipt['resultSHA256']=hashlib.sha256(result.read_bytes()).hexdigest();receipt['resultStatus']=json.loads(result.read_text()).get('status')
 receipt['status']='TERMINAL_REQUIRES_RECEIPT_REVIEW'
 launch.write_text(json.dumps(receipt,indent=2)+'\n')
print(json.dumps(receipt))
