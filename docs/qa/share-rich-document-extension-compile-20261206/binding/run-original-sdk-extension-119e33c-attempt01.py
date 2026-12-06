from pathlib import Path
import os,sys,json,hashlib,subprocess,time,fcntl,shutil,re,datetime,traceback
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parent
W=ROOT/'workspace';E=ROOT/'evidence';OUT=E/'compile-attempt01'
assert os.getuid()==501 and os.geteuid()==501
assert not OUT.exists(),'Attempt already exists; preserve it and create an explicit successor.'
OUT.mkdir()
sys.path.insert(0,str(W/'proof/native_helpers'))
import execution
SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
UTC=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
assert SHA(W/'proof/native_helpers/execution.py')=='5f3f616d9a468a97f3b1dcc74f124b4d33abe8ade23ab705b82ac6eebee7d146'
assert SHA(W/'INPUTS.json')=='237e1a6cb9a9e3b928a6e8ae1725980d9c1daf2797ea5375b4dc647afd92b2b5'
inputs=json.loads((W/'INPUTS.json').read_text())
for row in inputs['files']:assert SHA(W/row['path'])==row['sha256'],row['path']
bindings=json.loads((E/'COMPILER-BINDINGS.json').read_text())
for name in ['module','tests']:assert SHA(E/(name+'-argv.json'))==bindings[name+'ArgvSHA256']
plan=json.loads((E/'MANAGED-PLAN.json').read_text())
X=Path(bindings['developerDir'])
os.environ['DEVELOPER_DIR']=str(X)
os.chdir(W)
lock=(Path('/Users/m1/.local/state/mac-storage/locks')/plan['workspace_lock_key']).open('a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
pins=[];stages=[];native_started=0;safe_to_release=True
report={'source':inputs['source'],'startedUTC':UTC(),'status':'PREFLIGHT','runtimeTests':'NOT_RUN','fullApplicationBuild':False,'xcodebuildInvocations':0,'simulatorInvocations':0,'globalManagerModified':False,'stages':stages}
try:
 fresh=subprocess.run(['/Users/m1/.local/bin/mac-storage','plan','--workspace',str(W),'--project','Hanlin AI','--profile','share-richdocument-extension-119e33c','--dependency-file',str(W/'INPUTS.json')],capture_output=True,text=True,timeout=25,check=True)
 assert json.loads(fresh.stdout)==plan
 ps=subprocess.run(['/bin/ps','-axo','pid,ruid,comm,args'],capture_output=True,text=True,timeout=15,check=True).stdout.splitlines()
 control=[l for l in ps if l.split() and l.split()[0]==str(os.getpid())];assert control
 native_names={'xcodebuild','swiftc','swift-frontend','clang','clang++'}
 writers=[l for l in ps if len(l.split(None,3))>=3 and Path(l.split(None,3)[2]).name in native_names]
 assert not writers,{'nativeWriters':writers}
 memory=subprocess.run(['/usr/bin/memory_pressure','-Q'],capture_output=True,text=True,timeout=20,check=True)
 match=re.search(r'System-wide memory free percentage:\s*(\d+)%',memory.stdout);assert match,memory.stdout
 free=int(match.group(1));assert free>=30,free
 disk=shutil.disk_usage(ROOT).free;assert disk>=5*1024**3,disk
 admission={'atUTC':UTC(),'mode':'original-manager-plan-workspace-lock-private-active-pins-direct-swiftc','managedPlan':plan,'memoryFreePercent':free,'minimumMemoryPercent':30,'freeBytes':disk,'requiredBytes':5*1024**3,'estimateIncrementalBytes':1024**3,'marginBytes':4*1024**3,'nativeWriters':writers,'psPositiveControl':control,'developerDir':str(X),'source':inputs['source'],'bindingSHA256':SHA(E/'COMPILER-BINDINGS.json'),'inputManifestSHA256':SHA(W/'INPUTS.json'),'firstLaunchScope':'Direct swiftc only; copied Xcode firstLaunch component gate is not asserted resolved.'}
 (OUT/'ADMISSION.json').write_text(json.dumps(admission,indent=2,sort_keys=True)+'\n')
 for directory in [W,Path(plan['derived']),Path(plan['packages'])]:
  directory.mkdir(parents=True,exist_ok=True);pin=directory/'.storage-active';assert not pin.exists(),str(pin)
  owner={'owner':'/root/hanlin_release','conversation':'conv-8c41bf36fbf9486abf72060e38d617e3','run':'chat-234a052a2df94e00a52fdeaacef3ec42','pid':os.getpid(),'source':inputs['source'],'at':UTC()};pin.write_text(json.dumps(owner,indent=2)+'\n');pins.append((pin,owner))
 derived=Path(plan['derived'])/'richdocument-119e33c'
 for name in ['modules','module-cache','test-module-cache']:(derived/name).mkdir(parents=True,exist_ok=True)
 for label,limit in [('module',120),('tests',60)]:
  args=json.loads((E/(label+'-argv.json')).read_text())
  print(json.dumps({'stage':label,'atUTC':UTC(),'source':inputs['source'],'maximumSeconds':limit}),flush=True)
  native_started+=1;safe_to_release=False;t=time.monotonic()
  try:
   completed,process=execution.captured(args,timeout_seconds=limit)
  except BaseException as error:
   termination=getattr(error,'termination',None)
   stages.append({'label':label,'error':repr(error),'elapsedSeconds':round(time.monotonic()-t,3),'termination':termination})
   safe_to_release=bool(termination and termination.get('owned_process_group_empty'))
   raise
  safe_to_release=bool(process.get('termination',{}).get('owned_process_group_empty'))
  assert safe_to_release,process
  (OUT/(label+'.stdout')).write_text(completed.stdout);(OUT/(label+'.stderr')).write_text(completed.stderr)
  (OUT/(label+'.process.json')).write_text(json.dumps(process,indent=2,sort_keys=True)+'\n')
  row={'label':label,'returncode':completed.returncode,'elapsedSeconds':round(time.monotonic()-t,3),'processSHA256':SHA(OUT/(label+'.process.json')),'stdoutSHA256':SHA(OUT/(label+'.stdout')),'stderrSHA256':SHA(OUT/(label+'.stderr')),'ownedProcessGroup':process['owned_process_group'],'ownedGroupEmpty':safe_to_release,'timedOut':process['timed_out']};stages.append(row)
  print(json.dumps(row),flush=True)
  if completed.returncode:raise RuntimeError(label+' compiler failed; inspect retained stderr.')
 for row in inputs['files']:assert SHA(W/row['path'])==row['sha256'],row['path']
 outputs=[{'path':str(p),'sha256':SHA(p),'bytes':p.stat().st_size} for p in sorted((derived/'modules').rglob('*')) if p.is_file()]
 report.update(status='EXTENSION_MODULE_AND_FIVE_TEST_SOURCE_TYPECHECK_PASS',outputs=outputs)
except BaseException as error:
 report.update(status='FAILED' if native_started else 'PREFLIGHT_BLOCKED',error=repr(error),traceback=traceback.format_exc())
finally:
 report.update(finishedUTC=UTC(),nativeCommands=native_started,allOwnedGroupsEmpty=safe_to_release,sourceManifestSHA256=SHA(W/'INPUTS.json'))
 if safe_to_release:
  for pin,owner in pins:
   if pin.exists() and json.loads(pin.read_text())==owner:pin.unlink()
 else:report['retention']='Owned active pins retained because native closure was not proven.'
 (OUT/'RESULT.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
 print(json.dumps(report),flush=True)
 lock.close()
raise SystemExit(0 if report['status']=='EXTENSION_MODULE_AND_FIVE_TEST_SOURCE_TYPECHECK_PASS' else 1)
