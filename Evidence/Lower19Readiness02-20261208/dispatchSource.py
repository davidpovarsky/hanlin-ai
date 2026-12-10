from pathlib import Path
import hashlib,json,os,sys
root=Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
controller=root/'controller-existing-device-readiness02'
expected={'run_phase.py':'2e37b0b9128a4b1ee37e53ac997f855b2591d1e2bcd6bb367c3293123fc3b118','phase_guard.py':'53d30a5f5f9d205140383023cabcd5ff97225020f93251a90820ce9ef3fc0966','RUN_CONFIG.json':'021aa366776467487268931c7ef4def369f51b511824ca57342db0e0f71b05e7','resource_probe.py':'5e2c0d410c285ce18b481a9bbc5ec8d85421cd746d655ea192e6dc87c10d4cd7','owned_workers.py':'4004d7845ef7843e49508d8286088bb6633852a55c35be1fa720df2f59574b73'}
for name,digest in expected.items():
 p=controller/name;assert p.is_file() and not p.is_symlink() and p.stat().st_mode&0o777==0o644 and hashlib.sha256(p.read_bytes()).hexdigest()==digest
for name,digest in [('STAGE-EXISTING-DEVICE-READINESS-CONTROLLER02.json','f4a5a8a02a362b19a96365ac91ec6e11d16525a13fa626247648a529b1c476be'),('EXISTING-DEVICE-READINESS-STAGE02-INDEPENDENT-CLOSURE.json','2f136a7499065be5ea73839422557077b19d075a71a1a7daf445243c36efc1dd'),('dedicated-device-bootstrap01/CREATED-DEVICE.json','531536f1fe9e71a95dee162455becdbea23a3f905e7d92b2f3ae8db2c83e9804'),('dedicated-device-readiness01/RESULT.json','e455b831d50c9d6b2f04c85ef40129c25292b3d4c21350a60e16f48fdfcf0fef'),('EXISTING-DEVICE-READINESS01-INDEPENDENT-CLOSURE.json','f2ceca81507c299511560b0b051c01b9cd44370e47f0f66db8f3f462f63eaa9e')]:
 p=root/name;assert hashlib.sha256(p.read_bytes()).hexdigest()==digest
phase=root/'dedicated-device-readiness02';assert not phase.exists() and not phase.is_symlink()
# Separate root readiness02 admission authorizes the frozen CLI9c501 binding plus policy correction4d2d; config is not rewritten.
argv=[sys.executable,str(controller/'run_phase.py'),'--phase','device-readiness','--peer-reserve-bytes','5905580032','--root-admission-sha256','9c5010153a6be751e69132cbb83ac7ddcd507c6d42fb924aa9afc9be699ba31e']
print(json.dumps({'dispatchAuthorizationSHA256':'716a7161397c2425deeac227adc1a7642a7a2ff9199ddef38e5bc9a2f310abd3','argv':argv,'pid':os.getpid(),'pgid':os.getpgrp()}),flush=True)
os.execv(sys.executable,argv)
