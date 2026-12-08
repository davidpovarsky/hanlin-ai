from pathlib import Path
import json,hashlib,subprocess,sys,os,time,datetime,stat,gzip,base64,traceback
root=Path('/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01')
old=root/'controller-metadata04-generation01';new=root/'controller-build01';receipt=root/'BUILD01-CONTROLLER-STAGE03.json'
assert not receipt.exists()
start=time.monotonic();peer=4294967296;increment=1610612736
record={'owner':'/root/miniapps_share','scope':'SIX_SOURCE_FILES_ONLY_NO_NATIVE_CHILD','startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'controllerPID':os.getpid(),'controllerPGID':os.getpgrp(),'stage03RootAdmissionSHA256':'7ba9bbf3df1afe6452874486cfcfa8e5113e1c99a03c82b9ec22954bc2e12d7e','rootAdmissionSHA256':'4286176041c85977bb0627eca01f34b3c8b3ca098aaa8496d2800f17fc37ef6f','successorReviewSHA256':'50051ee11fe4e6113881b0094af44d19cf8ee3b389bc985646e8737d93315d4b','priorStageFailureSHA256':'72410baf823b851e60a40c2a2872fa2018ccfcc175154c13a854e38b0fb87b8d','priorStage02SHA256':'28bc724cc600935d4ff4422479498204200671935b21a5b5225e5fb3ae6cd0f1','priorStage02ClosureSHA256':'636627373dc7cdc979f991df72fe278fbb26f750f031ae8d5a6d17a956dbba18','currentPeerReconciliationSHA256':'b9865909e4560dfb93a7db9a25cdc66806bcae2ee9764eb40d587320915c4aed','peerReserveBytes':peer,'buildForecastIncrementBytes':increment,'currentPeerEvidence':['root b9865909:VReader2actual+Cherri1prospective+contingency1GiB;freshInboxStillRequired','msg-101ff779e67d4d82bea0295cfac09f52:VReaderMac2receiver2GiBactual','msg-af4f54faf83b4746a3a8d29cd758fdd0:GSD4GiBreleased','msg-75673ac201894de4ab7852e92584ead2:Lorvex2GiBreleased'],'sourceCopies':[],'nativeBuildStarted':False}
def sha(p):
 h=hashlib.sha256()
 with Path(p).open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def probe():
 p=subprocess.run([sys.executable,str(old/'resource_probe.py'),str(root)],capture_output=True,text=True,timeout=4)
 record.setdefault('rawProbeResults',[]).append({'code':p.returncode,'stdout':p.stdout,'stderr':p.stderr})
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
def gate(s):
 assert s['pressure']==1,'MEMORY_PRESSURE'
 assert s['availablePagesEstimateBytes']>=2684354560,'AVAILABLE_RAM'
 assert s['freeBytes']>=increment+4*1024**3+peer,'BUILD_INCREMENT_AND_OS_PEER_MARGIN'
 assert s['ownAllocatedBytes']<4*1024**3,'ABSOLUTE_OWN_CAP'
 assert s['observedOwnCompilerAndGroupRSSBytes']<=2*1024**3,'OWN_RSS'
 assert not s['observedOwnCompilerPIDs'],'Existing own compiler output would collide'
try:
 assert root.is_dir() and not root.is_symlink() and not new.exists() and not new.is_symlink()
 assert not (root/'execution-build01').exists()
 assert sha(root/'BUILD01-CONTROLLER-STAGE01.json')==record['priorStageFailureSHA256']
 assert sha(root/'BUILD01-CONTROLLER-STAGE02.json')==record['priorStage02SHA256']
 assert sha(root/'BUILD01-STAGE02-CLOSURE.json')==record['priorStage02ClosureSHA256']
 prior_closure=json.loads((root/'BUILD01-STAGE02-CLOSURE.json').read_text())
 assert prior_closure['states']=={'pid':'ESRCH','pgid':'ESRCH'} and prior_closure['newControllerAbsent'] is True and prior_closure['nativePhaseAbsent'] is True and prior_closure['nativeDispatched'] is False
 assert sha(root/'BUILD01-DERIVED-PATH-READ01.json')=='5d172e0a72f06ab1bd8dc4f16ea3ebf17800e283d465887f408d31f8b2309343'
 prepared_derived=root/'xcode-derived'
 assert prepared_derived.is_dir() and not prepared_derived.is_symlink()
 expected_derived_dirs={'Build','Build/Products','Build/Products/Debug-iphonesimulator'}
 derived_entries=list(prepared_derived.rglob('*'))
 assert {path.relative_to(prepared_derived).as_posix() for path in derived_entries}==expected_derived_dirs
 assert all(path.is_dir() and not path.is_symlink() for path in derived_entries)
 record['originalPreparedDerivedSkeletonVerified']=sorted(expected_derived_dirs)
 assert sha(old/'run_phase.py')=='1853108a406111b37e6d1489e151f4c8caabd2f4f11db28e034f132d825e98aa'
 assert sha(old/'RUN_CONFIG.json')=='1ddeac92095eee974b62bb3ce1aec9b195108bb99ab092a974fd1b64b15e8f0d'
 assert sha(root/'controller/run_phase.py')=='82587812cf08ec5464e4dd970a1dddd8bde7d6ae3d766ae1d4d4f230cb3648f6'
 assert sha(root/'controller/RUN_CONFIG.json')=='054a17b97636545293ead904231e161180df52e7bd2a4a4a0666f63cc3ae2e35'
 names=['RUN_CONFIG.json','owned_workers.py','phase_guard.py','prepare_native.py','resource_probe.py','run_phase.py']
 oldfiles=[{'path':str(directory/n),'sha256':sha(directory/n),'mode':stat.S_IMODE((directory/n).stat().st_mode)} for directory in [old,root/'controller'] for n in names]
 record['priorControllers']=oldfiles
 packet=Path('/Users/m1/sentinelx/uploads/shortcuts-request-file-3be487f3/controller-build01-b45ffa54.json.gz')
 assert sha(packet)=='2fd29c17390d457efedc76b0789dd56489e74315a6e0734545b36c85a423ec1a'
 data=json.loads(gzip.decompress(packet.read_bytes()))
 assert data['owner']==record['owner'] and data['sourceCommit']=='af437518b474f38bacec7325d0fc888d1b79483c'
 assert data['rootAdmissionSHA256']==record['rootAdmissionSHA256']
 assert data['sourceConfigSHA256']=='584e16a6c6192019e957bd1f4337d79d2492fa9cd9cbcce808c5fbee41a1b880'
 assert data['activatedConfigSHA256']=='b45ffa5489dab683cadb7b838489e82960276c5dd838595aff46535d7e8fa29c'
 assert sorted(x['name'] for x in data['files'])==names
 expected={'RUN_CONFIG.json':'b45ffa5489dab683cadb7b838489e82960276c5dd838595aff46535d7e8fa29c','owned_workers.py':'4004d7845ef7843e49508d8286088bb6633852a55c35be1fa720df2f59574b73','phase_guard.py':'bbc47f91352d98b8c007072806763dce07eca313b021afba015f4921657884ca','prepare_native.py':'5137b41ea33bc54e444afdf2c6970a23dff9e9f63514f78d3c7299311233b237','resource_probe.py':'cadd20f053592e4b1ab717e29e211e438cdc56deaa0aef1aa55bf9e02ee3a194','run_phase.py':'a59887f483caff73432d04d5f8578ca9b62f95521ce3480dffe2462ce4d1ae60'}
 decoded={}
 for row in data['files']:
  assert row['name']==Path(row['name']).name and row['mode']==0o644 and row['sha256']==expected[row['name']]
  b=base64.b64decode(row['contentBase64'],validate=True)
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256']
  decoded[row['name']]=b
 cfg=json.loads(decoded['RUN_CONFIG.json'])
 assert cfg['nativeBuildAuthorized'] is True and cfg['controllerScope']['nativeBuildAuthorized'] is True
 assert cfg['minimumPeerReserveBytes']==4294967296 and cfg['componentBuild']['maximumIncrementBytes']==increment
 reverse=json.loads(decoded['RUN_CONFIG.json']);reverse['nativeBuildAuthorized']=False;reverse['controllerScope']['nativeBuildAuthorized']=False;reverse['minimumPeerReserveBytes']=7516192768;del reverse['rootAdmissionReference']
 assert hashlib.sha256((json.dumps(reverse,indent=2)+'\n').encode()).hexdigest()==data['sourceConfigSHA256']
 fixture=root/'fixture'
 assert sha(fixture/'FIXTURE_COMPLETE_MANIFEST.json')=='9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8'
 assert sha(fixture/'SOURCE_MANIFEST.json')=='943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727'
 manifest=json.loads((fixture/'FIXTURE_COMPLETE_MANIFEST.json').read_text())
 for row in manifest['files']:
  p=fixture/row['path'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
 fresh_paths={r['path'] for r in manifest['files'] if '/Sources/HanlinScriptExtensions/' in r['path'] and r['path'].endswith('.swift')}
 assert len(fresh_paths)==87
 first=next(iter(fresh_paths));prefix=first.split('/Sources/HanlinScriptExtensions/')[0]+'/Sources/HanlinScriptExtensions'
 assert {p.relative_to(fixture).as_posix() for p in (fixture/prefix).rglob('*.swift')}==fresh_paths
 record['wholeOriginalSwiftFiles']=87;record['fixtureFilesVerified']=len(manifest['files'])
 inv=root/'PREPARE03-REMAINING-COPY-INVENTORY.json'
 assert sha(inv)=='d260de2331c4f5900346fb54bd125f3d076a66e6955f30c4280059ef65d98e63'
 rows=json.loads(inv.read_text())['records'];assert len(rows)==353
 for row in rows:
  for key in ('source','destination'):
   p=Path(row[key]);st=p.lstat();assert stat.S_ISREG(st.st_mode) and st.st_size==row['bytes'] and stat.S_IMODE(st.st_mode)==row['sourceMode'] and sha(p)==row['sha256'],row[key]
 record['reusedFilesVerified']=353;record['reusedBytesVerified']=sum(x['bytes'] for x in rows)
 for rel,h in [('execution-prepare04/RESULT.json','f307424877c7735dffa7ef9c6a8cc9e8236096c43177abcc152ce4611425d714'),('PREPARED_INPUTS.json','09eee21552b9a2dbf0cef0887fd9ea0de657ea2ed4854206cff1fa99290d96cb'),('execution-generate01/RESULT.json','eceac5fa1224966cbfbe89e2b88ef313fab66525d11f7ba831f7c2ac7b13a7ea')]:
  assert sha(root/rel)==h
 prepared=json.loads((root/'PREPARED_INPUTS.json').read_text());archive=prepared['retainedArchive']
 assert sha(Path(archive['path']))==archive['sha256']
 record['retainedArchiveSHA256']=archive['sha256']
 identity=fixture/'provenance/EXTERNAL_LOOKUP_IDENTITY.json'
 assert sha(identity)=='dc7461387e59534b5a7af5abc5296ca17b38dee669f70811cb1a43495b78f5bd'
 external=0
 for dep in json.loads(identity.read_text())['dependencies']:
  directory=Path(dep['root']);expected_paths={x['path'] for x in dep['files']}
  actual={p.relative_to(directory).as_posix() for scope in dep['scopes'] for p in (directory/scope).rglob('*') if p.is_file()}
  assert actual==expected_paths
  for row in dep['files']:
   p=directory/row['path'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256'];external+=1
 assert external==80;record['externalHeadersVerified']=external
 generated=json.loads((root/'execution-generate01/RESULT.json').read_text())['generatedProjectFiles']
 assert generated==cfg['componentBuild']['generatedProjectFiles']
 project=fixture/'host/HanlinRequestFileLab.xcodeproj'
 assert all(not p.is_symlink() for p in project.rglob('*'))
 assert {p.relative_to(fixture).as_posix() for p in project.rglob('*') if p.is_file()}=={x['path'] for x in generated}
 for row in generated:
  p=fixture/row['path'];assert p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
 record['generatedProjectFiles']=generated
 first=probe();record['first']=first;gate(first)
 time.sleep(1)
 second=probe();record['second']=second;gate(second)
 assert (second['swapouts']-first['swapouts'])*second['pageSize']<=64*1024**2
 assert time.monotonic()-start<40
 new.mkdir(exist_ok=False)
 for row in data['files']:
  p=new/row['name']
  with p.open('xb') as f:f.write(decoded[row['name']])
  p.chmod(row['mode']);assert sha(p)==row['sha256'] and p.stat().st_size==row['bytes'] and stat.S_IMODE(p.stat().st_mode)==row['mode']
  record['sourceCopies'].append({k:row[k] for k in ('name','sha256','bytes','mode')})
 assert sorted(p.name for p in new.iterdir())==names
 for row in oldfiles:
  p=Path(row['path']);assert sha(p)==row['sha256'] and stat.S_IMODE(p.stat().st_mode)==row['mode']
 post=probe();record['post']=post;gate(post)
 assert post['ownAllocatedBytes']-first['ownAllocatedBytes']<=16*1024**2
 assert (post['swapouts']-first['swapouts'])*post['pageSize']<=64*1024**2
 record['status']='SIX_CONTROLLER_SOURCES_STAGED_VERIFIED'
 record['priorControllerBytesModesUnchanged']=True
except BaseException:
 record['status']='STAGE_REFUSED_OR_PARTIAL_NOT_QUALIFIED';record['traceback']=traceback.format_exc()
finally:
 record['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();record['elapsedSeconds']=time.monotonic()-start
 record['newControllerExists']=new.exists();record['nativePhaseDirectoryExists']=(root/'execution-build01').exists()
 b=(json.dumps(record,indent=2)+'\n').encode();receipt.write_bytes(b)
 print(json.dumps({'receiptPath':str(receipt),'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b),'result':record}),flush=True)
if record['status']!='SIX_CONTROLLER_SOURCES_STAGED_VERIFIED':raise SystemExit(1)
