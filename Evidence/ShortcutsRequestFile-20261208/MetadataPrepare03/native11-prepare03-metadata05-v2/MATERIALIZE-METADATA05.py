import pathlib,json,hashlib,base64,stat,os,time,datetime,subprocess,sys
root=pathlib.Path('/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01')
packet=pathlib.Path('/Users/m1/sentinelx/uploads/shortcuts-request-file-3be487f3/native11-metadata05-v2.json')
start=time.monotonic();deadline=start+45
def check_deadline():assert time.monotonic()<deadline,'SOURCE_STAGE_45S_BOUND'
def sha(path,expected=None):
 check_deadline();p=pathlib.Path(path);assert p.is_file() and not p.is_symlink();size=p.stat().st_size
 if expected is not None:assert size==expected,(str(p),size,expected)
 digest=hashlib.sha256();remaining=size
 with p.open('rb') as f:
  while remaining:
   check_deadline();chunk=f.read(min(1024*1024,remaining));assert chunk;digest.update(chunk);remaining-=len(chunk)
  assert f.read(1)==b''
 return digest.hexdigest()
assert root.is_dir() and root.resolve()==root
assert sha(packet,31207)=='0f7f58cb24adedf5b39cf6bbdd12b0c50e86a43c224537f1d9d36635ef4dca39'
data=json.loads(packet.read_text());assert data['owner']=='/root/miniapps_share' and data['root']==str(root)
assert data['sourceCommit']=='af437518b474f38bacec7325d0fc888d1b79483c' and data['nativeBuildAuthorized'] is False
assert [r['path'] for r in data['files']]==['run_phase.py','RUN_CONFIG.json']
assert not (root/'execution-prepare03').exists() and not (root/'PREPARED_INPUTS.json').exists()
controller=root/'controller'
assert sha(controller/'RUN_CONFIG.json')=='a0e0296eed377351400caffd1f0d43693e29157dbcf7567bc683e5b7ce99a84e'
oldcfg=json.loads((controller/'RUN_CONFIG.json').read_text())
for row in oldcfg['controllerFiles']:assert sha(controller/row['path'],row['bytes'])==row['sha256']
backup=root/'control-backups/metadata05-v2';assert not backup.exists()
receipt=root/'MATERIALIZED-METADATA05.json';assert not receipt.exists()
decoded={}
for row in data['files']:
 p=controller/row['path'];assert sha(p,row['previousBytes'])==row['previousSHA256'];assert stat.S_IMODE(p.stat().st_mode)==row['mode']==420
 b=base64.b64decode(row['contentBase64'],validate=True);assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'];decoded[row['path']]=b
 assert not (controller/(row['path']+'.metadata05.tmp')).exists()
def verify_inputs():
 fixture=root/'fixture'
 assert sha(fixture/'FIXTURE_COMPLETE_MANIFEST.json')=='9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8'
 assert sha(fixture/'SOURCE_MANIFEST.json')=='943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727'
 rows=json.loads((fixture/'FIXTURE_COMPLETE_MANIFEST.json').read_text())['files']
 for row in rows:assert sha(fixture/row['path'],row['bytes'])==row['sha256']
 reuse=json.loads((fixture/'provenance/REUSED_ORIGINAL_TARGETS.json').read_text())
 assert len(reuse['files'])==32
 for row in reuse['files']:assert sha(root/row['destination'],row['bytes'])==row['sha256']
 external=json.loads((fixture/'provenance/EXTERNAL_LOOKUP_IDENTITY.json').read_text())
 count=0
 for dependency in external['dependencies']:
  directory=pathlib.Path(dependency['root'])
  expected={r['path'] for r in dependency['files']}
  actual={p.relative_to(directory).as_posix() for scope in dependency['scopes'] for p in (directory/scope).rglob('*') if p.is_file()}
  assert actual==expected
  for row in dependency['files']:assert sha(directory/row['path'],row['bytes'])==row['sha256'];count+=1
 assert count==80
 inventory_path=root/'PREPARE03-REMAINING-COPY-INVENTORY.json'
 assert sha(inventory_path,218271)=='d260de2331c4f5900346fb54bd125f3d076a66e6955f30c4280059ef65d98e63'
 inventory=json.loads(inventory_path.read_text());assert len(inventory['records'])==353
 for row in inventory['records']:
  for path in [pathlib.Path(row['source']),pathlib.Path(row['destination'])]:
   assert sha(path,row['bytes'])==row['sha256']
   assert stat.S_IMODE(path.stat().st_mode)==row['sourceMode']
 return {'fixtureFiles':len(rows),'copiedOriginalTargets':32,'externalHeaders':80,'existingPrepareCopyFiles':353,'unchanged':True}
before=verify_inputs()
probe=subprocess.run([sys.executable,str(controller/'resource_probe.py'),str(root)],capture_output=True,text=True,timeout=4)
assert probe.returncode==0,probe.stderr
sample=json.loads(probe.stdout)
assert not sample['observedOwnCompilerPIDs'] and not sample['ownGroupPIDs'],'Unexpected own producer; no mutation'
assert sample['freeBytes']>=13*1024**3+4*1024**3+2*1024**2,'Small source stage disk margin'
backup.mkdir(parents=True,exist_ok=False);(backup/'previous').mkdir();(backup/'successor').mkdir()
record={'owner':'/root/miniapps_share','sourceCommit':data['sourceCommit'],'stage':'SOURCE_ONLY_METADATA_PREPARE05','startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'packetSHA256':sha(packet),'beforeInputs':before,'resourceSample':sample,'peerReserveBytes':13*1024**3,'peerForecast':{'minimumPeerFloorGiB':13,'LorvexPrior6Released':True,'GSDMac2Deferred':True,'TodayActiveGiB':2,'VReaderPendingGiB':1,'CherriForecastGiB':2,'LorvexNextPendingGiB':2,'Otz10Status':'PLANNED_NOT_OBSERVED_ADMITTED'},'oldFiles':[],'newFiles':[],'changes':[],'nativePrepareStarted':False,'nativeBuildAuthorized':False}
try:
 for row in data['files']:
  original=controller/row['path'];old=backup/'previous'/row['path'];old.write_bytes(original.read_bytes());old.chmod(row['mode'])
  new=backup/'successor'/row['path'];new.write_bytes(decoded[row['path']]);new.chmod(row['mode'])
  assert sha(old,row['previousBytes'])==row['previousSHA256'] and stat.S_IMODE(old.stat().st_mode)==row['mode']
  assert sha(new,row['bytes'])==row['sha256'] and stat.S_IMODE(new.stat().st_mode)==row['mode']
  record['oldFiles'].append({'path':str(old),'sha256':sha(old),'bytes':old.stat().st_size,'mode':stat.S_IMODE(old.stat().st_mode)})
 for name in ['run_phase.py','RUN_CONFIG.json']:
  row=next(r for r in data['files'] if r['path']==name);target=controller/name
  assert sha(target,row['previousBytes'])==row['previousSHA256']
  temp=controller/(name+'.metadata05.tmp')
  with temp.open('xb') as f:f.write(decoded[name])
  temp.chmod(row['mode']);assert sha(temp,row['bytes'])==row['sha256'];os.replace(temp,target);record['changes'].append(name)
 for row in data['files']:
  p=controller/row['path'];assert sha(p,row['bytes'])==row['sha256'] and stat.S_IMODE(p.stat().st_mode)==row['mode']
  record['newFiles'].append({'path':str(p),'sha256':sha(p),'bytes':p.stat().st_size,'mode':stat.S_IMODE(p.stat().st_mode)})
 record['afterInputs']=verify_inputs()
 assert not (root/'execution-prepare03').exists() and not (root/'PREPARED_INPUTS.json').exists()
 record['backupAllocatedBytes']=sum(p.lstat().st_blocks*512 for p in backup.rglob('*'))
 assert record['backupAllocatedBytes']<2*1024**2
 record['status']='SOURCE_METADATA05_MATERIALIZED_NO_NATIVE_PHASE'
except BaseException as exc:
 record['status']='SOURCE_MATERIALIZATION_FAILED_PRESERVE_PARTIAL';record['error']=type(exc).__name__+': '+str(exc);raise
finally:
 record['elapsedSeconds']=time.monotonic()-start;record['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();receipt.write_text(json.dumps(record,indent=2)+'\n')
 print(json.dumps({'receiptPath':str(receipt),'receiptSHA256':hashlib.sha256(receipt.read_bytes()).hexdigest(),'status':record['status'],'elapsedSeconds':record['elapsedSeconds'],'changes':record['changes'],'beforeInputs':before,'afterInputs':record.get('afterInputs'),'nativePrepareStarted':False}),flush=True)
