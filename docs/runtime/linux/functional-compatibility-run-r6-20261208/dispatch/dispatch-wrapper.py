import pathlib,subprocess,json,hashlib,datetime,time,os,sys,re,shutil,signal
source=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
work=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r6')
dispatch=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-dispatch-ff770f81-r6')
assert not work.exists() and not dispatch.exists();dispatch.mkdir()
def save(name,value):
 p=dispatch/name;assert not p.exists();p.write_text(json.dumps(value,indent=2,sort_keys=True)+'\n')
launcher=pathlib.Path(__file__).read_bytes();(dispatch/'dispatch-wrapper.py').write_bytes(launcher)
code='a57e71263429906c7dd95b1124313a82b0833cab';docs='6bc5618a2d97490d2f78b2fb8620fb5bf03eb772'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=str(source),timeout=10).decode().strip()==docs
spec=source/'docs/runtime/linux/functional-compatibility-source-20261208/fetch-binding-r6/compatibility-spec-r6.json'
assert hashlib.sha256(spec.read_bytes()).hexdigest()=='f194fbaaae10d8f428f4acc560001544b8a844a903729afdd8e11630b556efbc'
peer=source/'docs/runtime/linux/functional-compatibility-source-20261208/fetch-binding-r6/source-review/closed/r6-fetch-binding-source-review.json'
assert hashlib.sha256(peer.read_bytes()).hexdigest()=='9e2628f2d128b2cd79c1e13a7510f9c97d5882c894c1489c6510bd53373657ae'
preflight=source/'docs/runtime/linux/functional-compatibility-source-20261208/fetch-binding-r6/preflight/preflight.json'
assert hashlib.sha256(preflight.read_bytes()).hexdigest()=='14e2ce47b0cdf471c4cfa1c58e73ccf511fc321d2604d351d73ceb21033d1a14'
sys.dont_write_bytecode=True;sys.path.insert(0,str(source/'Scripts/Runtime/linux-poc'))
import compatibility_driver
frozen,fixture=compatibility_driver.read_spec(spec,source/'Scripts/Runtime/linux-poc')
proof=compatibility_driver.original.verify_original_inputs()
proofdata=(json.dumps(proof,indent=2,sort_keys=True)+'\n').encode()
assert hashlib.sha256(proofdata).hexdigest()=='14be98be3cd150752e5284af403e2c79fd8a663bf66a6d3e458c37fd06d81930'
(dispatch/'original-input-proof.json').write_bytes(proofdata)
catalog,metadata=compatibility_driver.verify_metadata(source/'Scripts/Runtime/linux-poc')
save('metadata-proof.json',metadata)
memory=subprocess.run(['/usr/bin/memory_pressure','-Q'],capture_output=True,timeout=12)
assert memory.returncode==0;(dispatch/'memory-pressure.stdout').write_bytes(memory.stdout);(dispatch/'memory-pressure.stderr').write_bytes(memory.stderr)
percent=int(re.search(rb'System-wide memory free percentage:\s*(\d+)%',memory.stdout).group(1));free=shutil.disk_usage(work.parent).free
assert percent>=20 and free>=8*1024**3 and not work.exists()
python='/Applications/Xcode.app/Contents/Developer/usr/bin/python3'
command=[python,str(source/'Scripts/Runtime/linux-poc/run_poc.py'),'--workspace',str(work),'--compatibility-spec',str(spec)]
environment={'HOME':'/Users/m1','PATH':'/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin','LANG':'en_US.UTF-8','LC_ALL':'en_US.UTF-8','PYTHONDONTWRITEBYTECODE':'1'}
start=datetime.datetime.now(datetime.timezone.utc).isoformat();mono=time.monotonic()
save('launch.json',{'startedAtUTC':start,'command':command,'controllerRevision':code,'docsOnlyHead':docs,'specSHA256':hashlib.sha256(spec.read_bytes()).hexdigest(),'reviewSHA256':hashlib.sha256(peer.read_bytes()).hexdigest(),'preflightSHA256':hashlib.sha256(preflight.read_bytes()).hexdigest(),'dispatchWrapperSHA256':hashlib.sha256(launcher).hexdigest(),'freeDiskBytes':free,'memoryPressureFreePercent':percent,'environment':environment,'inputProofSHA256':hashlib.sha256(proofdata).hexdigest(),'operationBudgetSeconds':540,'sentinelTransportSeconds':600,'automaticRetries':0,'rootAuthorization':'ONE internal original R6 compatibility operation after frozen source review and live guards; stop first failure; no product or distribution acceptance'})
with (dispatch/'controller.stdout').open('xb') as stdout,(dispatch/'controller.stderr').open('xb') as stderr:
 p=subprocess.Popen(command,cwd=str(source/'Scripts/Runtime/linux-poc'),env=environment,stdout=stdout,stderr=stderr,start_new_session=True)
 save('owned-controller.json',{'pid':p.pid,'parentPID':os.getpid(),'startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'command':command})
 supervisor_timeout=False
 try:rc=p.wait(timeout=560)
 except subprocess.TimeoutExpired:
  supervisor_timeout=True;p.send_signal(signal.SIGTERM)
  try:rc=p.wait(timeout=30)
  except subprocess.TimeoutExpired:
   save('supervisor-cleanup-incomplete.json',{'pid':p.pid,'SIGTERMSent':True,'ownedControllerStillRunning':p.poll() is None,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()})
   raise
end=datetime.datetime.now(datetime.timezone.utc).isoformat()
terminal={'startedAtUTC':start,'endedAtUTC':end,'seconds':time.monotonic()-mono,'returncode':rc,'supervisorTimeout':supervisor_timeout,'controllerRevision':code,'automaticRetries':0,'stdoutSHA256':hashlib.sha256((dispatch/'controller.stdout').read_bytes()).hexdigest(),'stderrSHA256':hashlib.sha256((dispatch/'controller.stderr').read_bytes()).hexdigest()}
save('terminal.json',terminal)
print(json.dumps(terminal));raise SystemExit(rc)
