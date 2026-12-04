import pathlib,subprocess,json,hashlib,datetime,shutil,os,signal,time,resource
root=pathlib.Path(__file__).resolve().parent
record={'sourceCommit':'28a28cf77016c967a767f2f04a5166bf647a3f3b','startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'uid':os.getuid(),'host':subprocess.check_output(['hostname'],text=True).strip(),'scope':'original extracted pure consumer, not App/UI/native engine acceptance','runs':[]}
record['toolchain']={'xcode':subprocess.check_output(['xcodebuild','-version'],text=True),'swift':subprocess.check_output(['xcrun','swift','--version'],text=True)}
finalCode=0
try:
 for kind in ['baseline','candidate']:
  folder=root/kind
  manifest=json.loads((folder/'INPUTS.json').read_text())
  observed={name:hashlib.sha256((folder/name).read_bytes()).hexdigest() for name in manifest['files']}
  assert observed==manifest['files']
  pressure=int(subprocess.check_output(['sysctl','-n','kern.memorystatus_vm_pressure_level'],text=True).strip())
  free=shutil.disk_usage(root).free
  if pressure!=1 or free<2*1024**3:
   record['runs'].append({'kind':kind,'status':'NOT_RUN_RESOURCE_GATE','pressure':pressure,'freeBytes':free})
   finalCode=75
   break
  command=['/usr/bin/xcrun','swift','test','--package-path',str(folder),'--scratch-path',str(folder/'.build'),'--cache-path',str(root/'cache'),'--jobs','1','--filter',manifest['testFilter']]
  environment=dict(os.environ)
  environment['CLANG_MODULE_CACHE_PATH']=str(root/'ModuleCache')
  environment['SWIFTPM_MODULECACHE_OVERRIDE']=str(root/'ModuleCache')
  log=folder/'swift-test.log'
  started=datetime.datetime.now(datetime.timezone.utc).isoformat()
  startedClock=time.monotonic()
  reason=None
  with log.open('wb') as output:
   child=subprocess.Popen(command,stdout=output,stderr=subprocess.STDOUT,env=environment,start_new_session=True,cwd=folder)
   try:
    while child.poll() is None:
     elapsed=time.monotonic()-startedClock
     if elapsed>240:
      reason='TIMEOUT_240S'
      os.killpg(child.pid,signal.SIGTERM)
      try:child.wait(timeout=8)
      except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=8)
      break
     time.sleep(1)
   finally:
    if child.poll() is None:
     os.killpg(child.pid,signal.SIGTERM)
     try:child.wait(timeout=8)
     except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=8)
  after={name:hashlib.sha256((folder/name).read_bytes()).hexdigest() for name in manifest['files']}
  assert after==observed
  result={'kind':kind,'sourceCommit':manifest['sourceCommit'],'testFilter':manifest['testFilter'],'expectedCases':manifest['expectedCases'],'startedAt':started,'finishedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'returncode':child.returncode,'reason':reason,'elapsedSeconds':time.monotonic()-startedClock,'command':command,'logSHA256':hashlib.sha256(log.read_bytes()).hexdigest(),'inputHashesUnchanged':True}
  record['runs'].append(result)
  (root/'RESULT.json').write_text(json.dumps(record,indent=2)+'\n')
  if reason or (kind=='candidate' and child.returncode!=0):
   finalCode=child.returncode or 1
   break
except BaseException as error:
 record['exception']=repr(error)
 finalCode=2
finally:
 record['finishedAt']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 record['returncode']=finalCode
 record['maximumChildRSS']=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
 (root/'RESULT.json').write_text(json.dumps(record,indent=2)+'\n')
 print(json.dumps(record))
raise SystemExit(finalCode)
