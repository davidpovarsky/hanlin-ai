import pathlib,json,hashlib,os,sys,stat,datetime
root=pathlib.Path('/Users/m1/builds/hanlin-schema-quota-e16e1618-3be487f3/native-attempt01');assert os.getuid()==501 and root.resolve()==root
files={'SOURCE-PAYLOAD-MANIFEST.json':'3a1ab5d1af65a2b3ae7a90e9c074638b4f9caaefcd4184931e184e488083af77','controller/RUN_CONFIG.json':'fbf32bf0bdb534aaf7bde327dd4192da7fd0b8360c7df6f0e372e4e84ca12f3e','controller/run_phase.py':'0e9fb6e0b1da7a1a41b762a1880edd594ec6e6b6909bf797df83afa5dda40bb7','SOURCE-PREPARE-ACTIVATION01.json':'fa30eead1537ad7a640fad55d758cae8b2a247f99c99892c30767d5e7b6acab1','prepare-activation-readback01/INDEPENDENT-CLOSURE-AND-READBACK.json':'b05acb82ffa11c3678f1a5b8ef3980e575287cdd6566399361ecfb6240d506b4','prepare-activation-readback01/OBSERVER-CLOSURE.json':'970b74c1f5cc97bf544bcecd43f5572a562a7b665e6e5b471fa42a8ab244d0b6','prepare-activation01/ORIGINAL-RUN_CONFIG.json':'67aeb7d431dbac0bf3bf308ee0b8d8a7c286db95678df24275e6ec9682f32d45'}
for rel,h in files.items():
 p=root/rel;assert p.is_file() and not p.is_symlink() and hashlib.sha256(p.read_bytes()).hexdigest()==h,rel
rows=json.loads((root/'SOURCE-PAYLOAD-MANIFEST.json').read_text())['files'];assert len(rows)==202
for row in rows:
 p=root/row['path'];m=p.lstat();assert p.resolve()==p and stat.S_ISREG(m.st_mode) and m.st_uid==501 and m.st_nlink==1 and stat.S_IMODE(m.st_mode)==row['mode']
 if row['path']=='controller/RUN_CONFIG.json':assert m.st_size==5453 and hashlib.sha256(p.read_bytes()).hexdigest()==files[row['path']]
 else:assert m.st_size==row['bytes'] and hashlib.sha256(p.read_bytes()).hexdigest()==row['sha256'],row['path']
cfg=json.loads((root/'controller/RUN_CONFIG.json').read_text());assert cfg['preparationAuthorized'] is True and cfg['projectGenerationAuthorized'] is False and cfg['nativeBuildAuthorized'] is False and cfg['nativeTestAuthorized'] is False and cfg['localSimulatorSigningAuthorized'] is False
assert {p.name for p in (root/'controller').iterdir()}=={r['path'] for r in cfg['controllerFiles']}|{'RUN_CONFIG.json'}
assert not (root/'execution-prepare01').exists() and not (root/'PREPARED_INPUTS.json').exists()
a=[sys.executable,'-B',str(root/'controller/run_phase.py'),'--phase','prepare','--attempt','01','--peer-reserve-bytes','7113539584']
e=dict(os.environ);e['PYTHONDONTWRITEBYTECODE']='1';e['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';e['SWIFTC_MAXIMUM_DETERMINISM']='1';e['NSUnbufferedIO']='YES'
print(json.dumps({'event':'EXEC_ONE_ORIGINAL_SOURCE59_PREPARE01','utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pid':os.getpid(),'pgid':os.getpgrp(),'argv':a,'outerSentinelSeconds':140,'outerScope':'Current root transport envelope; original guardian90 unchanged','rootAdmissionSHA256':'a4f4deaf91d98edbe59f4afe4ca7755a80e3da678f0bb495a21b4589cd2e5d93','sourceBoundaryFilesVerified':203,'configSHA256':files['controller/RUN_CONFIG.json'],'environmentExplicit':{k:e[k] for k in ['PYTHONDONTWRITEBYTECODE','DEVELOPER_DIR','SWIFTC_MAXIMUM_DETERMINISM','NSUnbufferedIO']}}),flush=True)
os.chdir(root);os.execve(sys.executable,a,e)
