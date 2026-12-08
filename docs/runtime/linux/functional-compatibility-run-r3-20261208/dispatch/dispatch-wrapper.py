import pathlib,subprocess,json,hashlib,datetime,time,os,sys,re,shutil,signal
source=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
work=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r3')
dispatch=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-dispatch-ff770f81-r3')
assert not work.exists() and not dispatch.exists();dispatch.mkdir()
def save(name,value):
 p=dispatch/name;assert not p.exists();p.write_text(json.dumps(value,indent=2,sort_keys=True)+'\n')
launcher=pathlib.Path(__file__).read_bytes();(dispatch/'dispatch-wrapper.py').write_bytes(launcher)
code='038f28a63079389f24a5dd3be88e75bd04020863';docs='73dd5b5b813cbcd981e05e3f8ac320b6159028ca'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=str(source),timeout=10).decode().strip()==docs
spec=source/'docs/runtime/linux/functional-compatibility-source-20261208/compatibility-spec-r3.json'
assert hashlib.sha256(spec.read_bytes()).hexdigest()=='8f30f00d2da6d83d6295d803eac4b2b515d42fc648b1f66fb6ee6a5a5724bb8d'
peer=source/'docs/runtime/linux/functional-compatibility-source-20261208/snapshot-r3/source-review/closed/r3-snapshot-source-review.json'
assert hashlib.sha256(peer.read_bytes()).hexdigest()=='5d06c8a9c8bff4585dc9dec41b613c8dbb85a0ae0d7be938bd17a0e26bbff156'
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
save('launch.json',{'startedAtUTC':start,'command':command,'controllerRevision':code,'docsOnlyHead':docs,'specSHA256':hashlib.sha256(spec.read_bytes()).hexdigest(),'reviewSHA256':hashlib.sha256(peer.read_bytes()).hexdigest(),'dispatchWrapperSHA256':hashlib.sha256(launcher).hexdigest(),'freeDiskBytes':free,'memoryPressureFreePercent':percent,'environment':environment,'inputProofSHA256':hashlib.sha256(proofdata).hexdigest(),'operationBudgetSeconds':540,'sentinelTransportSeconds':600,'automaticRetries':0})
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
