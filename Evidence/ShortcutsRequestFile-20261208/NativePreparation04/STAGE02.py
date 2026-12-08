from pathlib import Path
import json,hashlib,subprocess,sys,os,time,datetime,stat,gzip,base64,traceback
root=Path('/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01')
old=root/'controller';new=root/'controller-metadata04-generation01';receipt=root/'CONTROL02-STAGE02.json'
assert not receipt.exists()
start=time.monotonic();record={'owner':'/root/miniapps_share','scope':'SIX_SOURCE_FILES_ONLY_NO_PREPARE_OR_NATIVE','startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'controllerPID':os.getpid(),'rootReviewSHA256':'2baaa949817e366dcf87234212a9c24c2034b830c47a00881803a2dc7c4ea261','priorRefusalSHA256':'843ca9f939b6c1a89141690c016f45c095bc4062a8f4789c86490df711a17b68','diagnosticSHA256':'f4d8815c1cb0371b4c4c13faaaa6a884c7f50aaa85779a7da394995e5b9d4d1f','peerReserveBytes':7*1024**3,'currentPeerEvidence':['msg-6ca06bce827c4044aee5b74924fe64fd:Today2 plus proposedCherri1.5','msg-8a5a93f89c7b4db8912312f4aa688c32:VReader1','msg-0952315751d1491da27dcd070572f358:Lower2closed'], 'sourceCopies':[],'prepare04Started':False}
def sha(p):
 h=hashlib.sha256()
 with Path(p).open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def state(pid,group=False):
 try:(os.killpg if group else os.kill)(pid,0);return 'PRESENT'
 except ProcessLookupError:return 'ABSENT_ESRCH'
 except PermissionError:return 'UNKNOWN_EPERM'
def probe():
 p=subprocess.run([sys.executable,str(old/'resource_probe.py'),str(root)],capture_output=True,text=True,timeout=4)
 record.setdefault('rawProbeResults',[]).append({'code':p.returncode,'stdout':p.stdout,'stderr':p.stderr})
 assert p.returncode==0,p.stderr
 return json.loads(p.stdout)
def gate(s):
 assert s['pressure']==1
 assert s['availablePagesEstimateBytes']>=2684354560
 assert s['freeBytes']>=7*1024**3+4*1024**3+16*1024**2
 assert s['ownAllocatedBytes']<4*1024**3
 assert not s['observedOwnCompilerPIDs']
try:
 assert root.is_dir() and not root.is_symlink() and not new.exists() and not new.is_symlink()
 assert not (root/'execution-prepare04').exists() and not (root/'PREPARED_INPUTS.json').exists()
 assert sha(old/'run_phase.py')=='82587812cf08ec5464e4dd970a1dddd8bde7d6ae3d766ae1d4d4f230cb3648f6'
 assert sha(old/'RUN_CONFIG.json')=='054a17b97636545293ead904231e161180df52e7bd2a4a4a0666f63cc3ae2e35'
 names=['RUN_CONFIG.json','owned_workers.py','phase_guard.py','prepare_native.py','resource_probe.py','run_phase.py']
 oldfiles=[{'name':n,'sha256':sha(old/n),'mode':stat.S_IMODE((old/n).stat().st_mode)} for n in names]
 record['originalInstalledController']=oldfiles
 record['priorKnown17334']={'pid':state(17334),'pgid':state(17334,True)}
 assert set(record['priorKnown17334'].values())=={'ABSENT_ESRCH'}
 packet=Path('/Users/m1/sentinelx/uploads/shortcuts-request-file-3be487f3/controller-metadata04-generation01-e2b682d8.json.gz')
 assert sha(packet)=='e2b682d8f2ec2ef73ca1993d1552fa1366ad9c4c8837ffa1f7fd75d6fd6f074e'
 data=json.loads(gzip.decompress(packet.read_bytes()));assert data['owner']=='/root/miniapps_share'
 assert data['sourceCommit']=='af437518b474f38bacec7325d0fc888d1b79483c'
 assert data['reviewedManifestSHA256']=='ec4eb01ce3159b3bf7ed34d40ea557881c7551e4886be1c7966121283226941a'
 assert data['rootReviewSHA256']==record['rootReviewSHA256']
 assert sorted(x['name'] for x in data['files'])==sorted(names)
 for row in data['files']:
  assert row['name']==Path(row['name']).name and row['mode']==0o644
  b=base64.b64decode(row['contentBase64'],validate=True)
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256']
 inv=root/'PREPARE03-REMAINING-COPY-INVENTORY.json'
 assert sha(inv)=='d260de2331c4f5900346fb54bd125f3d076a66e6955f30c4280059ef65d98e63'
 rows=json.loads(inv.read_text())['records'];assert len(rows)==353
 for row in rows:
  for key in ('source','destination'):
   p=Path(row[key]);st=p.lstat();assert stat.S_ISREG(st.st_mode) and st.st_size==row['bytes'] and stat.S_IMODE(st.st_mode)==row['sourceMode'] and sha(p)==row['sha256'],row[key]
 record['reusedFilesVerified']=353;record['reusedBytesVerified']=sum(x['bytes'] for x in rows)
 identity=root/'fixture/provenance/EXTERNAL_LOOKUP_IDENTITY.json'
 assert sha(identity)=='dc7461387e59534b5a7af5abc5296ca17b38dee669f70811cb1a43495b78f5bd'
 external=0
 for dep in json.loads(identity.read_text())['dependencies']:
  directory=Path(dep['root']);expected={x['path'] for x in dep['files']}
  actual={p.relative_to(directory).as_posix() for scope in dep['scopes'] for p in (directory/scope).rglob('*') if p.is_file()}
  assert actual==expected
  for row in dep['files']:
   p=directory/row['path'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256'];external+=1
 assert external==80;record['externalHeadersVerified']=external
 first=probe();record['first']=first;gate(first)
 time.sleep(1)
 second=probe();record['second']=second;gate(second)
 assert (second['swapouts']-first['swapouts'])*second['pageSize']<=64*1024**2
 assert time.monotonic()-start<40
 new.mkdir(exist_ok=False)
 for row in data['files']:
  p=new/row['name'];b=base64.b64decode(row['contentBase64'],validate=True)
  with p.open('xb') as f:f.write(b)
  p.chmod(row['mode']);assert sha(p)==row['sha256'] and p.stat().st_size==row['bytes'] and stat.S_IMODE(p.stat().st_mode)==row['mode']
  record['sourceCopies'].append({k:row[k] for k in ('name','sha256','bytes','mode')})
 assert sorted(p.name for p in new.iterdir())==sorted(names)
 for row in oldfiles:assert sha(old/row['name'])==row['sha256'] and stat.S_IMODE((old/row['name']).stat().st_mode)==row['mode']
 post=probe();record['post']=post;gate(post)
 assert post['ownAllocatedBytes']-first['ownAllocatedBytes']<=16*1024**2
 assert (post['swapouts']-first['swapouts'])*post['pageSize']<=64*1024**2
 record['status']='SIX_CONTROLLER_SOURCES_STAGED_VERIFIED'
 record['oldControllerByteModeUnchanged']=True
except BaseException:
 record['status']='STAGE_REFUSED_OR_PARTIAL_NOT_QUALIFIED';record['traceback']=traceback.format_exc()
finally:
 record['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();record['elapsedSeconds']=time.monotonic()-start
 record['newControllerExists']=new.exists();record['prepare04Exists']=(root/'execution-prepare04').exists()
 b=(json.dumps(record,indent=2)+'\n').encode();receipt.write_bytes(b)
 print(json.dumps({'receiptPath':str(receipt),'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b),'result':record}),flush=True)
if record['status']!='SIX_CONTROLLER_SOURCES_STAGED_VERIFIED':raise SystemExit(1)
