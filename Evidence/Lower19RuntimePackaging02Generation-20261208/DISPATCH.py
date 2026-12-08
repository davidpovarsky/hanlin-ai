import pathlib,json,hashlib,os,sys,datetime
root=pathlib.Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
controller=root/'controller-runtime-packaging02'
assert hashlib.sha256((root/'STAGE-RUNTIME-PACKAGING02.json').read_bytes()).hexdigest()=='aaa64ef95b1f11ebba56bf115534d22b05fae229dfc75c228938de036ffe1146'
assert hashlib.sha256((controller/'RUN_CONFIG.json').read_bytes()).hexdigest()=='2658fdae9071cabc7edcfcecb3541fdcd6023f1a2dec5a8b9e6fd111852b848e'
assert hashlib.sha256((controller/'run_phase.py').read_bytes()).hexdigest()=='7d4179c83d4056b739ee2401d8431e23594e3266a6de627a816c887e8bb5d8b0'
assert not (root/'execution-runtime-packaging02-generate').exists()
assert not (root/'xcode-runtime-packaging02').exists()
for operation in (os.kill,os.killpg):
 try:operation(99486,0)
 except OSError as exc:assert exc.errno==3,repr(exc)
 else:raise AssertionError('Prior stage identity is not absent')
argv=[sys.executable,str(controller/'run_phase.py'),'--phase','generate','--peer-reserve-bytes','4294967296']
print(json.dumps({'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'event':'DISPATCHING_ONE_ORIGINAL_XCODEGEN_CONTROLLER','pid':os.getpid(),'pgid':os.getpgrp(),'argv':argv,'nativeHasStarted':False,'stagePIDAndGroupAbsent':True,'rootAdmissionSHA256':'8e4fa8fdd7b1279067596a62db6142cd09f546f7ce7b8dadc7d2ad1e591796e4','ownerReconciliationSHA256':'b9865909e4560dfb93a7db9a25cdc66806bcae2ee9764eb40d587320915c4aed'}),flush=True)
os.execv(sys.executable,argv)
