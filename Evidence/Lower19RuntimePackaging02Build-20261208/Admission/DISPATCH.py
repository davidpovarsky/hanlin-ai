import pathlib,json,hashlib,os,sys,datetime
root=pathlib.Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
controller=root/'controller-runtime-packaging02-build'
assert hashlib.sha256((root/'STAGE-RUNTIME-PACKAGING02-BUILD.json').read_bytes()).hexdigest()=='ba4a9f18022978c7cf4123d9272ad251631b3734d1204969eee05aeeba2d47fe'
assert hashlib.sha256((controller/'RUN_CONFIG.json').read_bytes()).hexdigest()=='ef2ca625c06878b0aa1afb1a339b56c9e2e6266d7488220eb33072ab8a4fbf80'
assert hashlib.sha256((controller/'run_phase.py').read_bytes()).hexdigest()=='fac9c0360de86273fa1f1e3fc27dfad389fbe20b29d8db3f7dc22ee76f69656b'
assert not (root/'execution-runtime-packaging02').exists()
assert not (root/'xcode-runtime-packaging02').exists()
for operation in (os.kill,os.killpg):
 try:operation(7718,0)
 except OSError as exc:assert exc.errno==3,repr(exc)
 else:raise AssertionError('Prior stage identity is not absent')
argv=[sys.executable,str(controller/'run_phase.py'),'--phase','build','--peer-reserve-bytes','2684354560','--generation-result-sha256','46c1590c45b75ad57dc8451c900253f8ec161f49ebd9672c56dde279a334505d']
print(json.dumps({'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'event':'DISPATCHING_SINGLE_ORIGINAL_XCODE_PACKAGING02_CONTROLLER','pid':os.getpid(),'pgid':os.getpgrp(),'argv':argv,'nativeHasStarted':False,'stagePIDAndGroupAbsent':True,'rootAdmissionSHA256':'762bb1728466dd68852e35ebd80c2fb56a0da938a90a8c0574f48e268dcda281','peerLedgerSHA256':'c51bec1acec30e92bed60060577050f8ff7b56075ebd89ac99240c1b074b17af'}),flush=True)
os.execv(sys.executable,argv)
