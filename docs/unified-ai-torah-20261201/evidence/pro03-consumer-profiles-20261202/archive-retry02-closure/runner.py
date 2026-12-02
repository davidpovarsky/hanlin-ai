from pathlib import Path
import json,hashlib,datetime,subprocess,sys,tarfile,traceback,os
BASE=Path('/Users/m1/builds/hanlin-external-consumer-manifest-20261202/profile-descriptions-a0d8f3b4ce55')
OLD=BASE/'archive';R=BASE/'archive-retry02'
meta=json.loads((OLD/'archive-input.json').read_text());idx=json.loads((OLD/'archive-members.json').read_text())
bundle=OLD/meta['bundle'];helper=Path('/Users/m1/.local/bin/archive-object.py');rclone=Path('/Users/m1/.local/bin/rclone')
logical='evidence/'+meta['subpath']+'/'+bundle.name
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def dump(p,v):p.write_text(json.dumps(v,indent=2)+'\n')
state={'schema':'pro03.profile-descriptions-bounded-archive-retry/1','state':'RUNNING','sourceSHA':idx['sourceSHA'],'startedAt':now(),'phases':[],'authorization':'Root authorized exactly one retry of unchanged217952B evidence object after quota cooldown; no Products/native/compiler phase. Inspect status and exact remote state first. Stop on recurring403; no further retry.','priorFailurePath':str(OLD/'archive-status.json'),'priorFailureSHA256':sha(OLD/'archive-status.json'),'priorStderrSHA256':sha(OLD/'archive-put.stderr.log'),'helperSHA256':sha(helper),'bundleSHA256':meta['sha256'],'bundleBytes':meta['bytes'],'encryptedRemote':'dev_archive_crypt:'+logical}
def save():dump(R/'status.json',state)
def invoke(name,args,limit=240):
 state['activePhase']=name;row={'name':name,'argv':args,'startedAt':now(),'timeoutSeconds':limit};state['phases'].append(row);save()
 try:
  q=subprocess.run(args,text=True,capture_output=True,timeout=limit)
  (R/(name+'.stdout.log')).write_text(q.stdout);(R/(name+'.stderr.log')).write_text(q.stderr)
  row.update(exitCode=q.returncode,finishedAt=now(),stdoutSHA256=sha(R/(name+'.stdout.log')),stderrSHA256=sha(R/(name+'.stderr.log')));save()
  return q
 except subprocess.TimeoutExpired as e:
  (R/(name+'.stdout.log')).write_bytes(e.stdout or b'');(R/(name+'.stderr.log')).write_bytes(e.stderr or b'');row.update(timedOut=True,finishedAt=now());save();raise
save()
try:
 assert os.getuid()==501
 assert sha(bundle)==meta['sha256']=='4a81b292966ad0717086d335e19044cc49da7db282efecd599ec6c89a1a4eea7'
 assert bundle.stat().st_size==meta['bytes']==217952
 assert json.loads((OLD/'archive-status.json').read_text())['status']=='BLOCKED'
 q=invoke('helper-status',[sys.executable,str(helper),'status'],60)
 assert q.returncode==0 and json.loads(q.stdout)['status']=='READY','Existing archive status unavailable'
 q=invoke('remote-state-before',[str(rclone),'lsjson','dev_archive_crypt:'+logical,'--stat','--retries','1','--low-level-retries','1'],60)
 if q.returncode==0:
  remote=json.loads(q.stdout);assert isinstance(remote,dict) and not remote.get('IsDir') and remote.get('Size')==meta['bytes'],remote
  state['remoteStateBefore']='EXISTING_OBJECT_SAME_BYTES_HASH_NOT_YET_VERIFIED'
 elif any(s in (q.stderr+q.stdout).lower() for s in ['object not found','directory not found','path not found']):
  state['remoteStateBefore']='ABSENT'
 else:
  raise RuntimeError('Remote-state inspection failed; no PUT dispatched. Exact logs retained.')
 save()
 q=invoke('archive-put',[sys.executable,str(helper),'put','--category','evidence','--subpath',meta['subpath'],'--source',str(bundle)])
 assert q.returncode==0,'Single retry PUT failed; no further retry'
 put=json.loads(q.stdout);assert put.get('status')=='VERIFIED_OFFLOAD_OK' and put.get('sha256')==meta['sha256'] and put.get('bytes')==meta['bytes']
 restored=R/'fresh-restore'/bundle.name;restored.parent.mkdir();assert not restored.exists()
 q=invoke('archive-get',[sys.executable,str(helper),'get','--remote',logical,'--sha256',meta['sha256'],'--dest',str(restored)])
 assert q.returncode==0,'Fresh GET failed; no further retry'
 got=json.loads(q.stdout);assert got.get('status')=='VERIFIED_RESTORE_OK'
 assert sha(restored)==meta['sha256'] and restored.stat().st_size==meta['bytes']
 with tarfile.open(restored,'r:gz') as t:
  members={m.name:m for m in t.getmembers() if m.isfile()}
  assert set(members)=={f['path'] for f in idx['files']}|{'terminal-members.json'}
  for f in idx['files']:
   m=members[f['path']];b=t.extractfile(m).read()
   assert len(b)==f['bytes'] and hashlib.sha256(b).hexdigest()==f['sha256'],f['path']
   assert m.mode==f['mode'] and m.mtime==f['mtime'],f['path']
  assert json.loads(t.extractfile('terminal-members.json').read())==idx
 receipt={'state':'VERIFIED_OFFLOAD_AND_FRESH_RESTORE_OK','at':now(),'sourceSHA':idx['sourceSHA'],'bytes':meta['bytes'],'sha256':meta['sha256'],'encryptedRemote':'dev_archive_crypt:'+logical,'offload':put,'freshRestore':got,'verifiedPayloadMembers':len(idx['files']),'verifiedArchiveMembers':len(idx['files'])+1,'memberChecks':['exact complete path set','all regular bytes/SHA256','all modes','all mtimes','original index equality'],'original403Retained':state['priorStderrSHA256'],'noSourceGraphOrNativeRerun':True,'ProductsCustody':'NOT_STARTED','localFilesRetained':True}
 dump(R/'ARCHIVE-RECEIPT.json',receipt);state['state']='VERIFIED_OFFLOAD_AND_FRESH_RESTORE_OK';state['receiptSHA256']=sha(R/'ARCHIVE-RECEIPT.json')
except Exception as e:
 state['state']='BLOCKED_NO_FURTHER_RETRY';state['error']=type(e).__name__+': '+str(e);(R/'failure.log').write_text(traceback.format_exc())
finally:
 state.pop('activePhase',None);state['finishedAt']=now();save();print(json.dumps(state),flush=True)
sys.exit(0 if state['state']=='VERIFIED_OFFLOAD_AND_FRESH_RESTORE_OK' else 1)
