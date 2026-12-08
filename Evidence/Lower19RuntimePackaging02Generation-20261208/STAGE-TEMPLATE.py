import pathlib,json,base64,gzip,hashlib,subprocess,sys,time,datetime,os,ast,types
root=pathlib.Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
dest=root/'controller-runtime-packaging02'
fixture=root/'fixture-runtime-packaging02'
binding=root/'PREPARED_RUNTIME_PACKAGING02_BINDING.json'
receiptpath=root/'STAGE-RUNTIME-PACKAGING02.json'
peer_reserve_bytes=PEER_RESERVE_BYTES_PLACEHOLDER
packed=base64.b64decode('PACKET_BASE64_PLACEHOLDER',validate=True)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
assert len(packed)==61302 and hashlib.sha256(packed).hexdigest()=='1a1cebd6fd0f1abea7ce1e62c7505e24b546a43a6ea654737f345d744781c205'
packet=json.loads(gzip.decompress(packed))
assert packet['destinationRoot']==str(root) and packet['owner']=='/root/presentation_sdk'
assert packet['fixtureDestination']==fixture.name and packet['controllerDestination']==dest.name
assert packet['sourceCommit']=='7e906e280cf60ff4ddb4121aca8b480706fa3727'
for p in [dest,fixture,binding,receiptpath,root/'execution-runtime-packaging02-generate',root/'execution-runtime-packaging02',root/'xcode-runtime-packaging02']:
 assert not p.exists() and not p.is_symlink(),str(p)
decoded={}
for row in packet['files']:
 p=pathlib.Path(row['path']);assert not p.is_absolute() and '..' not in p.parts
 data=base64.b64decode(row['base64'],validate=True)
 assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
 assert row['path'] not in decoded;decoded[row['path']]=data
expected={'controller/RUN_CONFIG.json','controller/run_phase.py','controller/phase_guard.py','controller/owned_workers.py','controller/resource_probe.py','controller/prepare_native.py','controller/LOOKUP_EXPECTED.json','fixture/FIXTURE_COMPLETE_MANIFEST.json','fixture/host/copy_original_resources.py','PREPARED_RUNTIME_PACKAGING02_BINDING.json'}
assert set(decoded)==expected
cfg=json.loads(decoded['controller/RUN_CONFIG.json'])
assert hashlib.sha256(decoded['controller/RUN_CONFIG.json']).hexdigest()=='2658fdae9071cabc7edcfcecb3541fdcd6023f1a2dec5a8b9e6fd111852b848e'
assert cfg['nativeGenerationAuthorized'] is True and cfg['nativeBuildAuthorized'] is False
assert cfg['acceptedGeneration']=={'requiredResult':'execution-runtime-packaging02-generate/RESULT.json','resultSHA256':None,'runUUID':None,'generatedProjectFiles':[]}
assert peer_reserve_bytes>=cfg['minimumPeerReserveBytes']==4294967296
old=root/'controller-runtime-packaging01'
old_fixture=root/'fixture-lookup02'
assert sha(old/'RUN_CONFIG.json')=='8b3915914db5a152de8387047949d2d183f933860aa3fb6f8bdd1eaff5d9452f'
assert sha(old/'run_phase.py')=='613637f1e0e00f142e605739efdcef8c701fcfa4d7cbf0913de606fba3f1d93d'
assert sha(old/'resource_probe.py')=='c4314253428be03f177882ed233d1e88051ac4513407da9a39994c10bf8a092a'
assert sha(old/'owned_workers.py')=='ab28309f4fb8aefe6b7ad2fb87f45cca29bdb1300a9694ab05d4516e7871f422'
old_cfg=json.loads((old/'RUN_CONFIG.json').read_text())
assert sha(old_fixture/'FIXTURE_COMPLETE_MANIFEST.json')==packet['originalFixtureManifestSHA256']=='2c460e36b81d91533aef58d9b419e1fdaad3dabc2d021ed4dfeff66c215f54c7'
assert sha(old_fixture/'host/HanlinRichStateLab.xcodeproj/project.pbxproj')=='3d92c29c0f0843a90deeaaa327a1bc7f472beff44e5a0b995b219ecaf35a6791'
manifest=json.loads(decoded['fixture/FIXTURE_COMPLETE_MANIFEST.json'])
rows=packet['fixtureFiles'];assert len(rows)==len(manifest['files'])==175
assert len({row['path'] for row in rows})==175
assert {row['path']:row['sha256'] for row in rows}=={row['path']:row['sha256'] for row in manifest['files']}
for row in rows:
 rel=pathlib.Path(row['path']);assert not rel.is_absolute() and '..' not in rel.parts
 source=old_fixture/rel
 assert source.is_file() and not source.is_symlink()
 assert source.stat().st_size==row['producerBytes'] and sha(source)==row['producerSHA256'] and source.stat().st_mode&0o777==row['producerMode'],row['path']
assert [row['path'] for row in rows if row['sha256']!=row['producerSHA256']]==['host/copy_original_resources.py']
def validation_namespace(body,control,source_fixture,configuration):
 tree=ast.parse(body)
 names={'verify_lookup_inputs','verify_cached_inputs','verify_original_products'}
 selected=[node for node in tree.body if isinstance(node,ast.FunctionDef) and node.name in names]
 assert len(selected)==3
 ns={'root':root,'controller':control,'fixture':source_fixture,'cfg':configuration,'Path':pathlib.Path,'json':json,'hashlib':hashlib,'sha':sha,'args':types.SimpleNamespace(phase='generate')}
 exec(compile(ast.Module(body=selected,type_ignores=[]),'<reviewed-source-fences-only>','exec'),ns)
 return ns
prior_ns=validation_namespace((old/'run_phase.py').read_text(),old,old_fixture,old_cfg)
assert prior_ns['verify_cached_inputs']() and prior_ns['verify_original_products']()
assert sha(pathlib.Path('/usr/bin/codesign'))==cfg['codeSignExecutableSHA256']
samples=[]
report={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'owner':cfg['owner'],'sourceCommit':cfg['sourceCommit'],'pid':os.getpid(),'pgid':os.getpgrp(),'packetSHA256':hashlib.sha256(packed).hexdigest(),'rootAdmissionSHA256':packet['admissionSHA256'],'peerReserveBytes':peer_reserve_bytes,'status':'PENDING_STAGE','nativeActions':0,'changedFiles':0,'samples':samples,'sourceFixtureFiles':175,'originalSourceRows':159,'copiedReusedProducts':0}
try:
 for i in range(2):
  result=subprocess.run([sys.executable,str(old/'resource_probe.py'),str(root)],capture_output=True,text=True,timeout=4)
  assert result.returncode==0,result.stderr
  sample=json.loads(result.stdout);sample['boundedProbeProgress']=result.stderr;samples.append(sample)
  assert sample['ownAllocatedBytes']<cfg['ownAllocationCapBytes']
  assert sample['freeBytes']>=cfg['ownAllocationCapBytes']-sample['ownAllocatedBytes']+cfg['osPeerDiskMarginBytes']+peer_reserve_bytes,'FULL_ORIGINAL_STORAGE_ENVELOPE'
  assert sample['pressure']==1,'MEMORY_PRESSURE'
  assert sample['availablePagesEstimateBytes']>=cfg['minimumAvailablePagesEstimateBytes'],'AVAILABLE_RAM'
  assert not sample['observedOwnCompilerPIDs'],'Existing own producer still active'
  if i==0:time.sleep(1)
 assert (samples[1]['swapouts']-samples[0]['swapouts'])*samples[1]['pageSize']<=64*1024**2
 fixture.mkdir();dest.mkdir()
 for row in rows:
  target=fixture/row['path'];target.parent.mkdir(parents=True,exist_ok=True)
  data=decoded['fixture/host/copy_original_resources.py'] if row['path']=='host/copy_original_resources.py' else (old_fixture/row['path']).read_bytes()
  assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
  with target.open('xb') as stream:stream.write(data)
  target.chmod(row['mode']);report['changedFiles']+=1
 for row in packet['files']:
  if row['path']=='fixture/host/copy_original_resources.py':continue
  if row['path'].startswith('controller/'):target=dest/pathlib.Path(row['path']).name
  elif row['path']=='fixture/FIXTURE_COMPLETE_MANIFEST.json':target=fixture/'FIXTURE_COMPLETE_MANIFEST.json'
  else:assert row['path']=='PREPARED_RUNTIME_PACKAGING02_BINDING.json';target=binding
  with target.open('xb') as stream:stream.write(decoded[row['path']])
  target.chmod(row['mode']);report['changedFiles']+=1
 assert report['changedFiles']==184
 for row in rows:
  target=fixture/row['path'];assert target.is_file() and not target.is_symlink() and target.stat().st_size==row['bytes'] and sha(target)==row['sha256'] and target.stat().st_mode&0o777==row['mode']
  source=old_fixture/row['path'];assert source.stat().st_size==row['producerBytes'] and sha(source)==row['producerSHA256'] and source.stat().st_mode&0o777==row['producerMode']
 assert {x.relative_to(fixture).as_posix() for x in fixture.rglob('*') if x.is_file()}=={row['path'] for row in rows}|{'FIXTURE_COMPLETE_MANIFEST.json'}
 for row in cfg['controllerFiles']:
  target=dest/row['path'];assert target.is_file() and not target.is_symlink() and target.stat().st_size==row['bytes'] and sha(target)==row['sha256']
 assert sha(dest/'RUN_CONFIG.json')==packet['configSHA256']
 assert sha(fixture/'FIXTURE_COMPLETE_MANIFEST.json')==cfg['fixtureManifestSHA256'] and sha(binding)==cfg['runtimePackagingBindingSHA256']
 current_ns=validation_namespace(decoded['controller/run_phase.py'].decode(),dest,fixture,cfg)
 assert current_ns['verify_cached_inputs']() and current_ns['verify_original_products']()
 assert prior_ns['verify_cached_inputs']() and prior_ns['verify_original_products']()
 assert sha(old_fixture/'host/HanlinRichStateLab.xcodeproj/project.pbxproj')=='3d92c29c0f0843a90deeaaa327a1bc7f472beff44e5a0b995b219ecaf35a6791'
 assert not (fixture/'host/HanlinRichStateLab.xcodeproj').exists()
 report.update(status='STAGED_SOURCE_ONLY_GENERATION_NOT_STARTED',configSHA256=sha(dest/'RUN_CONFIG.json'),fixtureManifestSHA256=sha(fixture/'FIXTURE_COMPLETE_MANIFEST.json'),bindingSHA256=sha(binding),oldAndNewSourceCacheProductFencesPassed=True,fixturePayloads=rows,controllerFiles=[{k:v for k,v in row.items() if k!='base64'} for row in packet['files'] if row['path'].startswith('controller/')])
except BaseException as exc:
 report['status']='STAGE_REFUSED_OR_FAILED';report['error']=repr(exc);raise
finally:
 receiptpath.write_text(json.dumps(report,indent=2)+'\n')
 print(json.dumps({'receiptPath':str(receiptpath),'receiptSHA256':sha(receiptpath),'status':report['status'],'changedFiles':report['changedFiles'],'pid':os.getpid(),'pgid':os.getpgrp(),'samples':[{'utc':x['utc'],'freeBytes':x['freeBytes'],'availablePagesEstimateBytes':x['availablePagesEstimateBytes'],'pressure':x['pressure'],'ownAllocatedBytes':x['ownAllocatedBytes'],'swapouts':x['swapouts']} for x in samples]}),flush=True)
