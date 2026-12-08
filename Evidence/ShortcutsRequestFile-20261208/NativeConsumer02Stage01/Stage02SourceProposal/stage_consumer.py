from pathlib import Path,PurePosixPath
import json,hashlib,subprocess,sys,os,time,datetime,stat,gzip,base64,traceback,argparse,re,signal
root=Path('/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01')
old=root/'controller-build01';new=root/'consumer-framework02';receipt=root/'CONSUMER-FRAMEWORK02-STAGE02.json'
packet=Path('/Users/m1/sentinelx/uploads/shortcuts-request-file-3be487f3/consumer-framework02-stage01/source-payload-9eb0cf17.json.gz')
ap=argparse.ArgumentParser()
ap.add_argument('--root-admission-sha256',required=True)
ap.add_argument('--peer-ledger-reference',required=True)
ap.add_argument('--peer-reserve-bytes',type=int,required=True)
args=ap.parse_args()
assert re.fullmatch(r'[0-9a-f]{64}',args.root_admission_sha256)
assert args.peer_ledger_reference and args.peer_reserve_bytes>=1342177280
assert not receipt.exists() and not receipt.is_symlink()
start=time.monotonic();peer=args.peer_reserve_bytes;increment=32*1024**2;stage_cap=16*1024**2;first=None;written=0
record={'owner':'/root/miniapps_share','scope':'185_SOURCE_FILES_ONLY_THEN_SEPARATE_GENERATION_NO_BUILD','startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'controllerPID':os.getpid(),'controllerPGID':os.getpgrp(),'rootAdmissionSHA256':args.root_admission_sha256,'peerLedgerReference':args.peer_ledger_reference,'peerReserveBytes':peer,'stageIncrementCapBytes':stage_cap,'combinedStageGenerationEnvelopeBytes':increment,'futureBuildIncrementAllocated':False,'sourceCopies':[],'nativeBuildStarted':False,'generatorStarted':False,'signingStarted':False,'testsExecuted':0,'deviceAction':False}
def sha(p):
 h=hashlib.sha256()
 with Path(p).open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def probe():
 try:p=subprocess.run([sys.executable,str(old/'resource_probe.py'),str(root)],capture_output=True,text=True,timeout=4)
 except subprocess.TimeoutExpired as exc:
  def txt(v):return v.decode(errors='replace') if isinstance(v,bytes) else v
  record.setdefault('rawProbeResults',[]).append({'timeoutSeconds':4,'stdout':txt(exc.stdout),'stderr':txt(exc.stderr)})
  raise
 record.setdefault('rawProbeResults',[]).append({'code':p.returncode,'stdout':p.stdout,'stderr':p.stderr})
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
def gate(s):
 assert s['pressure']==1,'MEMORY_PRESSURE'
 assert s['availablePagesEstimateBytes']>=2684354560,'AVAILABLE_RAM'
 growth=max(0,s['ownAllocatedBytes']-first['ownAllocatedBytes']) if first is not None else 0
 assert growth<=stage_cap,'STAGE_16_MIB_GROWTH_CAP'
 assert s['freeBytes']>=max(0,increment-growth)+4*1024**3+peer,'STAGE_GENERATION_32_MIB_AND_OS_PEER_MARGIN'
 assert s['ownAllocatedBytes']<4*1024**3,'ABSOLUTE_OWN_CAP'
 assert s['observedOwnCompilerAndGroupRSSBytes']<=2*1024**3,'OWN_RSS'
 assert not s['observedOwnCompilerPIDs'],'Existing own compiler output would collide'
def new_allocated():
 if not new.exists():return 0
 return new.lstat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in new.rglob('*'))
def verify_frozen_inputs():
 assert sha(old/'run_phase.py')=='a59887f483caff73432d04d5f8578ca9b62f95521ce3480dffe2462ce4d1ae60'
 assert sha(old/'RUN_CONFIG.json')=='b45ffa5489dab683cadb7b838489e82960276c5dd838595aff46535d7e8fa29c'
 assert sha(old/'resource_probe.py')=='cadd20f053592e4b1ab717e29e211e438cdc56deaa0aef1aa55bf9e02ee3a194'
 assert sha(old/'owned_workers.py')=='4004d7845ef7843e49508d8286088bb6633852a55c35be1fa720df2f59574b73'
 fixture=root/'fixture'
 assert sha(fixture/'FIXTURE_COMPLETE_MANIFEST.json')=='9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8'
 assert sha(fixture/'SOURCE_MANIFEST.json')=='943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727'
 manifest=json.loads((fixture/'FIXTURE_COMPLETE_MANIFEST.json').read_text())
 source_modes=[]
 for row in manifest['files']:
  p=fixture/row['path'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
  source_modes.append({'path':str(p),'mode':stat.S_IMODE(p.stat().st_mode)})
 fresh_paths={r['path'] for r in manifest['files'] if '/Sources/HanlinScriptExtensions/' in r['path'] and r['path'].endswith('.swift')}
 assert len(fresh_paths)==87
 first_path=next(iter(fresh_paths));prefix=first_path.split('/Sources/HanlinScriptExtensions/')[0]+'/Sources/HanlinScriptExtensions'
 assert {p.relative_to(fixture).as_posix() for p in (fixture/prefix).rglob('*.swift')}==fresh_paths
 inv=root/'PREPARE03-REMAINING-COPY-INVENTORY.json'
 assert sha(inv)=='d260de2331c4f5900346fb54bd125f3d076a66e6955f30c4280059ef65d98e63'
 rows=json.loads(inv.read_text())['records'];assert len(rows)==353
 for row in rows:
  for key in ('source','destination'):
   p=Path(row[key]);st=p.lstat();assert stat.S_ISREG(st.st_mode) and st.st_size==row['bytes'] and stat.S_IMODE(st.st_mode)==row['sourceMode'] and sha(p)==row['sha256'],row[key]
 for rel,h in [('execution-prepare04/RESULT.json','f307424877c7735dffa7ef9c6a8cc9e8236096c43177abcc152ce4611425d714'),('PREPARED_INPUTS.json','09eee21552b9a2dbf0cef0887fd9ea0de657ea2ed4854206cff1fa99290d96cb'),('execution-generate01/RESULT.json','eceac5fa1224966cbfbe89e2b88ef313fab66525d11f7ba831f7c2ac7b13a7ea')]:
  assert sha(root/rel)==h
 prepared=json.loads((root/'PREPARED_INPUTS.json').read_text());archive=prepared['retainedArchive']
 assert sha(Path(archive['path']))==archive['sha256']
 identity=fixture/'provenance/EXTERNAL_LOOKUP_IDENTITY.json'
 assert sha(identity)=='dc7461387e59534b5a7af5abc5296ca17b38dee669f70811cb1a43495b78f5bd'
 external=0
 for dep in json.loads(identity.read_text())['dependencies']:
  directory=Path(dep['root']);expected_paths={x['path'] for x in dep['files']}
  actual={p.relative_to(directory).as_posix() for scope in dep['scopes'] for p in (directory/scope).rglob('*') if p.is_file()}
  assert actual==expected_paths
  for row in dep['files']:
   p=directory/row['path'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256'];external+=1
 assert external==80
 generated=json.loads((root/'execution-generate01/RESULT.json').read_text())['generatedProjectFiles']
 project=fixture/'host/HanlinRequestFileLab.xcodeproj'
 assert all(not p.is_symlink() for p in project.rglob('*'))
 assert {p.relative_to(fixture).as_posix() for p in project.rglob('*') if p.is_file()}=={x['path'] for x in generated}
 for row in generated:
  p=fixture/row['path'];assert p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
 for row in cfg['producerEvidenceFiles']:
  p=root/row['path'];assert p.is_relative_to(root) and '..' not in p.parts
  assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
  source_modes.append({'path':str(p),'mode':stat.S_IMODE(p.stat().st_mode)})
 source_result=json.loads((root/'execution-build01/RESULT.json').read_text())
 assert source_result['owner']==record['owner'] and source_result['sourceCommit']==data['sourceCommit']
 assert source_result['status']=='PHASE_FAILED_OR_BLOCKED' and source_result['guardianResult']['childReturnCode']==65
 assert source_result['originalSourceUnchanged'] and source_result['cachedInputsUnchanged'] and source_result['nativeTestsExecuted']==0
 products=json.loads(decoded['fixture/provenance/CONSUMER_PRODUCT_INPUTS.json'])
 assert products['producerResultSHA256']=='3a79027c320e1f351f65dd70a87a41d9db1be939ecf85dfdc4835153b5808eca'
 assert products['producerOverallStatus']=='FAILED_TEST_LINK' and len(products['products'])==14
 product_root=root/'xcode-derived/Build/Products/Debug-iphonesimulator'
 for row in products['products']:
  p=Path(row['path']);assert p.is_relative_to(product_root) and '..' not in p.parts
  st=p.lstat();assert stat.S_ISREG(st.st_mode) and st.st_size==row['bytes'] and stat.S_IMODE(st.st_mode)==row['mode'] and sha(p)==row['sha256']
 for rel in cfg['producedFramework']['productRoots']:
  directory=product_root/rel;assert directory.is_dir() and not directory.is_symlink()
  entries=list(directory.rglob('*'));assert all(not p.is_symlink() for p in entries)
  assert {p.as_posix() for p in entries if p.is_file()}=={r['path'] for r in products['products'] if Path(r['path']).is_relative_to(directory)}
 for name in ['RUN_CONFIG.json','owned_workers.py','phase_guard.py','prepare_native.py','resource_probe.py','run_phase.py']:
  p=old/name;source_modes.append({'path':str(p),'mode':stat.S_IMODE(p.stat().st_mode),'sha256':sha(p)})
 return {'sourceAndControlModesFingerprint':hashlib.sha256(json.dumps(source_modes,sort_keys=True).encode()).hexdigest(),'producerSourceRows':len(manifest['files']),'wholeOriginalSwiftFiles':87,'reusedFiles':353,'reusedBytes':sum(x['bytes'] for x in rows),'externalHeaders':external,'frameworkProductFiles':14,'frameworkProductRoots':4,'producerOverallStatus':'FAILED_TEST_LINK_PRESERVED'}
def deadline(signum,frame):raise TimeoutError('Source materialization30s deadline')
signal.signal(signal.SIGALRM,deadline);signal.alarm(30)
try:
 assert os.getuid()==501
 assert root.is_dir() and not root.is_symlink() and root.resolve()==root and root.stat().st_uid==501
 assert not new.exists() and not new.is_symlink(),'Consumer root must be absent'
 assert packet.is_file() and not packet.is_symlink() and packet.stat().st_size==623994
 assert sha(packet)=='9eb0cf1758a42418735044210bec503b9fd61aed4b8b67cbdbab5c20eefc5f14'
 data=json.loads(gzip.decompress(packet.read_bytes()))
 assert data['owner']==record['owner'] and data['sourceCommit']=='af437518b474f38bacec7325d0fc888d1b79483c'
 assert data['producerRoot']==str(root) and data['consumerRoot']==str(new)
 assert data['sourceConfigSHA256']=='56e7cbfac4e77a63eec50f8e1567cc0689f37d4b96513a94bb62d91e4f75f05b'
 assert data['generationConfigSHA256']=='7e03ea8494f4a759f37c9641dc09b6fdf2189aa73df0edde9716f3dd8d627464'
 assert data['fileCount']==185 and len(data['files'])==185 and data['totalBytes']==1933014
 assert all(data[k] is False for k in ['nativeBuildAuthorized','localSimulatorSigningAuthorized','runtimeAuthorized','deviceAction','prepareExecuted','originalProducerInputsCopied'])
 decoded={};modes={}
 for row in data['files']:
  name=row['name'];relative=PurePosixPath(name)
  assert not relative.is_absolute() and '..' not in relative.parts and relative.as_posix()==name
  assert relative.parts[0] in {'fixture','controller-consumer02'} and row['mode']==0o644
  assert name not in decoded
  b=base64.b64decode(row['contentBase64'],validate=True)
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256']
  decoded[name]=b;modes[name]=row['mode']
 assert len({name.casefold() for name in decoded})==185 and sum(map(len,decoded.values()))==1933014
 cfg=json.loads(decoded['controller-consumer02/RUN_CONFIG.json'])
 assert hashlib.sha256(decoded['controller-consumer02/RUN_CONFIG.json']).hexdigest()==data['generationConfigSHA256']
 assert cfg['generateAuthorized'] is True and cfg['controllerScope']['generateAuthorized'] is True
 assert cfg['controllerScope']['allowedPhaseAttempts']==[['generate','01']]
 assert all(cfg[k] is False for k in ['nativeBuildAuthorized','localSimulatorSigningAuthorized','runtimeAuthorized'])
 assert cfg['controllerScope']['nativeBuildAuthorized'] is False and cfg['controllerScope']['localSimulatorSigningAuthorized'] is False
 assert cfg['minimumPeerReserveBytes']==1342177280 and cfg['projectOnlyGeneration']['maximumIncrementBytes']==stage_cap
 assert cfg['metadataStageAndGenerationEnvelope']['combinedMaximumIncrementBytes']==increment
 assert cfg['componentBuild']['generationResultSHA256'] is None and cfg['componentBuild']['generatedProjectFiles']==[]
 control_names={'RUN_CONFIG.json','owned_workers.py','phase_guard.py','prepare_native.py','resource_probe.py','run_phase.py'}
 assert {name[len('controller-consumer02/'):] for name in decoded if name.startswith('controller-consumer02/')}==control_names
 for row in cfg['controllerFiles']:
  b=decoded['controller-consumer02/'+row['path']]
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256']
 assert hashlib.sha256(decoded['controller-consumer02/run_phase.py']).hexdigest()=='d86ddce5c8ac09c1ee622deb4159bb5cfa48db12d5735a4cadca4ab34770345c'
 assert hashlib.sha256(decoded['fixture/CONSUMER_FIXTURE_MANIFEST.json']).hexdigest()=='db280b7704ccdbad360944a6eba610f69f8fb7a1052f83456efde3d2e67be455'
 fixture_manifest=json.loads(decoded['fixture/CONSUMER_FIXTURE_MANIFEST.json']);assert len(fixture_manifest['files'])==178
 expected_fixture={'fixture/'+row['path'] for row in fixture_manifest['files']}|{'fixture/CONSUMER_FIXTURE_MANIFEST.json'}
 assert {name for name in decoded if name.startswith('fixture/')}==expected_fixture
 for row in fixture_manifest['files']:
  b=decoded['fixture/'+row['path']]
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'] and modes['fixture/'+row['path']]==row['mode']
 assert hashlib.sha256(decoded['fixture/SOURCE_MANIFEST.json']).hexdigest()=='943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727'
 assert hashlib.sha256(decoded['fixture/provenance/CONSUMER_PRODUCT_INPUTS.json']).hexdigest()==cfg['consumerProductInputsManifestSHA256']
 record['inputPreflight']=verify_frozen_inputs()
 first=probe();record['first']=first;gate(first)
 time.sleep(1)
 second=probe();record['second']=second;gate(second)
 assert (second['swapouts']-first['swapouts'])*second['pageSize']<=64*1024**2
 assert time.monotonic()-start<25
 new.mkdir(exist_ok=False)
 for row in data['files']:
  p=new/row['name'];p.parent.mkdir(parents=True,exist_ok=True)
  assert p.parent.resolve().is_relative_to(new) and not p.exists() and not p.is_symlink()
  fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,row['mode'])
  with os.fdopen(fd,'wb') as f:f.write(decoded[row['name']])
  p.chmod(row['mode']);assert sha(p)==row['sha256'] and p.stat().st_size==row['bytes'] and stat.S_IMODE(p.stat().st_mode)==row['mode']
  written+=1;assert new_allocated()<=stage_cap,'NEW_SOURCE_ALLOCATION_CAP'
  record['sourceCopies'].append({k:row[k] for k in ('name','sha256','bytes','mode')})
 assert {p.relative_to(new).as_posix() for p in new.rglob('*') if p.is_file()}==set(decoded)
 assert all(not p.is_symlink() for p in new.rglob('*'))
 record['inputPostflight']=verify_frozen_inputs()
 assert record['inputPostflight']==record['inputPreflight']
 post=probe();record['post']=post;gate(post)
 assert (post['swapouts']-first['swapouts'])*post['pageSize']<=64*1024**2
 record['status']='CONSUMER_SOURCES_STAGED_VERIFIED_GENERATION_ONLY'
 record['verifiedProducerInputsBytesAndModesUnchanged']=True
 record['configSHA256']=sha(new/'controller-consumer02/RUN_CONFIG.json')
 record['packetSHA256']=sha(packet)
except BaseException:
 record['status']='STAGE_REFUSED_OR_PARTIAL_NOT_QUALIFIED';record['traceback']=traceback.format_exc()
finally:
 signal.alarm(0)
 record['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();record['elapsedSeconds']=time.monotonic()-start
 record['newConsumerExists']=new.exists();record['writtenFiles']=written
 record['newSourceAllocatedBytes']=new_allocated()
 record['consumerGeneratePhaseExists']=(new/'execution-generate01').exists()
 record['consumerBuildPhaseExists']=(new/'execution-build02').exists()
 b=(json.dumps(record,indent=2)+'\n').encode();receipt.write_bytes(b)
 print(json.dumps({'receiptPath':str(receipt),'sha256':hashlib.sha256(b).hexdigest(),'status':record['status'],'writtenFiles':written,'newSourceAllocatedBytes':record['newSourceAllocatedBytes'],'elapsedSeconds':record['elapsedSeconds'],'nativeBuildStarted':False,'generatorStarted':False,'traceback':record.get('traceback')}),flush=True)
if record['status']!='CONSUMER_SOURCES_STAGED_VERIFIED_GENERATION_ONLY':raise SystemExit(1)
