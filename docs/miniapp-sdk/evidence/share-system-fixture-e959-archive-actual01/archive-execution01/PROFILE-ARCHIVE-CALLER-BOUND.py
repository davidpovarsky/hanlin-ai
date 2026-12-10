from pathlib import Path,PurePosixPath
import os,sys,json,hashlib,subprocess,time,datetime,errno,signal,tarfile,stat,traceback
root=Path('/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3-archive-retention01')
phase=root/"profile-archive01"
archive_authorized=True # Proposed source only; exact root admission must activate this one literal.
resource_notice='msg-9e2884566dfb4938a16566708423c63a' # Root must bind the authentic current resource notice before dispatch.
assert archive_authorized is True,'ARCHIVE_EXECUTION_NOT_ADMITTED'
input_root=root/"profile-inputs01"
source=input_root/"HANLIN-SELECTED-PROFILE.tar.gz"
manifest_path=input_root/'INPUT-IDENTITIES.json'
helper=Path('/Users/m1/.local/bin/archive-object.py')
probe_path=root/'controller/resource_probe.py'
expected='9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5'
manifest_hash='1e8d79dd330f96d3134a33a700dbe68547e66cb486f9feb6b03d411aafa7ef2c'
remote='evidence/iTorahShortcutsKit/conv-3be487f3/share-e959-1f1-archive-retention01/'+source.name
cap=36*1024**2;input_cap=20*1024**2;peer=10741612544;margin=4*1024**3
role='profile';whole_root_forecast=64*1024**2
assert isinstance(resource_notice,str) and resource_notice.startswith('msg-'),'CURRENT_RESOURCE_NOTICE_REQUIRED'
assert type(peer) is int and peer>=0,'CURRENT_REVIEWED_PEER_RESERVE_REQUIRED'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
assert os.getuid()==501 and root.resolve()==root and not root.is_symlink()
assert not phase.exists() and not phase.is_symlink()
assert input_root.is_dir() and not input_root.is_symlink() and input_root.resolve()==input_root
assert {p.name for p in input_root.iterdir()}=={source.name,manifest_path.name}
assert source.is_file() and not source.is_symlink() and source.stat().st_size==17536936 and sha(source)==expected
assert manifest_path.is_file() and not manifest_path.is_symlink() and manifest_path.stat().st_size==929827
assert source.stat().st_mode&0o777==manifest_path.stat().st_mode&0o777==0o644
assert input_root.lstat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in input_root.iterdir())<=input_cap
assert sha(manifest_path)==manifest_hash
assert helper.is_file() and not helper.is_symlink()
assert sha(helper)=='349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
assert sha(probe_path)=='1ee2ddf1898010e5d01a581d77b4c9eb0c993b9471cf1cb6c2e43fd0380e0b55'
assert sha(probe_path.parent/'owned_workers.py')=='4004d7845ef7843e49508d8286088bb6633852a55c35be1fa720df2f59574b73'
manifest=json.loads(manifest_path.read_text())
assert manifest['status']=='EXACT_SELECTED_ARCHIVE_INPUTS_READ_STABLY' and manifest['orderedCount']==1257
assert manifest['memberMapSHA256']=='abbe75e75ac41747b1092d6e1123f9508de6c8439847b4e59ab7c007e92da47c'
assert manifest['sourceInventorySHA256']=='340bd7f900c4c0d51e771b3d421c13463c02f46caed0cf299ed3ab2701052a54'
assert len(manifest['files'])==1257 and len({row['archiveMember'] for row in manifest['files']})==1257
assert len({row['archiveMember'].casefold() for row in manifest['files']})==1257
assert sum(row['bytes'] for row in manifest['files'])==38073635
assert {row['role'] for row in manifest['files']}=={'host','profile'}
assert sum(row['role']=='host' for row in manifest['files'])==53 and sum(row['role']=='profile' for row in manifest['files'])==1204
selected_rows=[row for row in manifest['files'] if row['role']==role]
assert len(selected_rows)==1204 and sum(row['bytes'] for row in selected_rows)==37727278
phase.mkdir();(phase/'controller.py').write_bytes(Path(__file__).read_bytes())
report={'schema':1,'owner':'/root','sourceOwner':'/root/presentation_sdk','originalCallerOwner':'/root/miniapps_share','originalCallerAgentID':'agent-9c293c1cf55e4140a146da3aff2a16c1','conversationID':'conv-3be487f363704f81bcec61339386b15f','sourceCommit':'e959c3d227f2e078b1d9618e76f80221d9eac81f','sdkSourceCommit':'1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8','originalCallerSourceCommit':'85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005','originalCallerPublicationCommit':'b5b0d4a754c5fd633e9fd640382f403cb41e226e','originalCallerSHA256':'b78e1650bbb032a7ceaac5603552ca457ef8d1bb126a72d3df3666f044956fe9','sourcePath':str(source),'sourceSHA256':expected,'sourceBytes':17536936,'manifestSHA256':manifest_hash,'remote':'dev_archive_crypt:'+remote,'phaseCapBytes':cap,'sourceInputCapBytes':input_cap,'combinedNewForecastBytes':cap+input_cap,'wholeOwnedRootForecastBytes':whole_root_forecast,'currentResourceNotice':resource_notice,'selectedArchiveRole':role,'inputIdentitiesCount':1257,'manifestEmbeddedInArchive':False,'finalReceiptBoundIsSeparateAcceptancePredicate':True,'peerReserveBytes':peer,'startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pid':os.getpid(),'pgid':os.getpgrp(),'helperSHA256':sha(helper),'controllerSHA256':sha(phase/'controller.py'),'commands':[],'samples':[],'status':'PREPARING','productBinariesArchived':False,'nativeTestsExecuted':0,'localDeleted':False}
def allocated():return phase.stat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in phase.rglob('*'))
first=None;final_receipt_budget_ok=False
def probe():
 p=subprocess.run([sys.executable,str(probe_path),str(root)],capture_output=True,text=True,timeout=4)
 assert p.returncode==0,p.stderr
 s=json.loads(p.stdout);report['samples'].append({k:s[k] for k in ['utc','freeBytes','ownAllocatedBytes','pressure','availablePagesEstimateBytes','swapouts','pageSize']})
 assert s['pressure']==1 and s['availablePagesEstimateBytes']>=2684354560
 assert {p.name for p in input_root.iterdir()}=={source.name,manifest_path.name}
 assert input_root.lstat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in input_root.iterdir())<=input_cap,'SOURCE_INPUT2MIB_CAP'
 used=allocated();assert used<=cap,'ARCHIVE2MIB_PHASE_CAP'
 assert s['freeBytes']>=max(0,cap-used)+margin+peer,'REMAINING_ARCHIVE_OS_PEERS'
 if first is not None:assert (s['swapouts']-first['swapouts'])*s['pageSize']<=64*1024**2
 return s
def group_state(pid):
 try:os.killpg(pid,0);return 'PRESENT'
 except OSError as e:
  if e.errno==errno.ESRCH:return 'ABSENT_ESRCH'
  return 'INDETERMINATE_EPERM' if e.errno==errno.EPERM else 'ERROR_'+str(e.errno)
def command(name,args,budget):
 probe()
 rawlog=phase/(name+'.log');start=time.monotonic();entry={'name':name,'argv':args,'budgetSeconds':budget,'startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'signals':[]};report['commands'].append(entry)
 child=None
 try:
  with rawlog.open('xb',buffering=0) as log:
   child=subprocess.Popen(args,stdin=subprocess.DEVNULL,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   entry['pid']=child.pid;entry['pgid']=child.pid
   next_probe=time.monotonic()+2
   while True:
    rc=child.poll();state=group_state(child.pid)
    if state not in ('PRESENT','ABSENT_ESRCH'):raise RuntimeError('Own child group state unknown: '+state)
    if rc is not None and state=='ABSENT_ESRCH':break
    if time.monotonic()-start>=budget:raise TimeoutError(name+' original archive helper deadline')
    if time.monotonic()>=next_probe:probe();next_probe=time.monotonic()+2
    time.sleep(.1)
   entry['returncode']=child.returncode;entry['finalGroupState']=state
 finally:
  entry['cleanupErrors']=[]
  if child is not None:
   for sig,label in ((signal.SIGTERM,'SIGTERM_OWN_CHILD_GROUP'),(signal.SIGKILL,'SIGKILL_OWN_CHILD_GROUP')):
    state=group_state(child.pid)
    if state=='ABSENT_ESRCH':break
    if state!='PRESENT':
     entry['cleanupErrors'].append('Own child group not proven present or absent: '+state);break
    try:os.killpg(child.pid,sig);entry['signals'].append(label)
    except ProcessLookupError:pass
    except OSError as exc:entry['cleanupErrors'].append('Owned group signal error: '+repr(exc))
    try:child.wait(timeout=2)
    except subprocess.TimeoutExpired:pass
    except OSError as exc:entry['cleanupErrors'].append('Owned child reap error: '+repr(exc))
   try:child.poll()
   except OSError as exc:entry['cleanupErrors'].append('Final child poll error: '+repr(exc))
   entry['returncode']=child.returncode;entry['finalGroupState']=group_state(child.pid)
  entry['elapsedSeconds']=time.monotonic()-start;entry['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
  if rawlog.exists():entry['logSHA256']=sha(rawlog);entry['logBytes']=rawlog.stat().st_size
 assert entry['returncode']==0 and entry['finalGroupState']=='ABSENT_ESRCH' and not entry['signals'] and not entry['cleanupErrors'],entry
 raw=rawlog.read_text();assert len(raw)<65536
 messages=[json.loads(line) for line in raw.splitlines() if line.startswith('{')]
 assert len(messages)==1;entry['helperReceipt']=messages[0]
 probe()
 return messages[0]
try:
 first=probe();time.sleep(1);probe()
 status=command('status',[sys.executable,str(helper),'status'],45);assert status['status']=='READY'
 put=command('put',[sys.executable,str(helper),'put','--category','evidence','--subpath','iTorahShortcutsKit/conv-3be487f3/share-e959-1f1-archive-retention01','--source',str(source)],60)
 assert put['status']=='VERIFIED_OFFLOAD_OK' and put['sha256']==expected and put['bytes']==17536936 and put['local_deleted'] is False
 assert sha(source)==expected and sha(manifest_path)==manifest_hash
 dest=phase/"restored-HANLIN-SELECTED-PROFILE.tar.gz"
 restored=command('get',[sys.executable,str(helper),'get','--remote',remote,'--sha256',expected,'--dest',str(dest)],60)
 assert restored['status']=='VERIFIED_RESTORE_OK' and restored['sha256']==expected and sha(dest)==expected
 with tarfile.open(dest,mode='r:gz') as archive:
  members=archive.getmembers();assert [member.name for member in members]==[row['archiveMember'] for row in selected_rows]
  assert len(members)==1204 and len({member.name for member in members})==1204
  by_name={row['archiveMember']:row for row in selected_rows};checked=[]
  for member in members:
   path=PurePosixPath(member.name);assert not path.is_absolute() and '..' not in path.parts and path.as_posix()==member.name
   assert all(part not in ('','.','..') for part in member.name.split('/'))
   assert member.isfile() and member.mode==0o644 and member.uid==member.gid==member.mtime==0 and member.uname==member.gname=='' and not member.pax_headers
   row=by_name[member.name];assert member.size==row['bytes']
   data=archive.extractfile(member).read()
   assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
   checked.append({'path':member.name,'bytes':row['bytes'],'sha256':row['sha256'],'mode':member.mode})
  report['verifiedPayloads']=checked;report['verifiedPayloadCount']=len(checked);report['verifiedPayloadBytes']=sum(x['bytes'] for x in checked)
  report['verifiedTarMembers']=len(checked);report['verifiedTarPayloadBytes']=sum(x['bytes'] for x in checked)
  report['archiveMemberModes']=0o644;report['historicalInputModesAreNotArchiveModes']=True
 assert sha(source)==expected and sha(manifest_path)==manifest_hash and sha(helper)==report['helperSHA256']
 probe();report['status']='ENCRYPTED_PUT_GET_AND_1204_TAR_MEMBERS_VERIFIED'
except BaseException:
 report['status']='ARCHIVE_FAILED_OR_REFUSED_OR_PARTIAL';report['traceback']=traceback.format_exc()
finally:
 report['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();report['allocatedBytesBeforeReceipt']=allocated()
 raw=(json.dumps(report,indent=2)+'\n').encode();receipt=phase/'RESULT.json'
 with receipt.open('xb') as f:f.write(raw)
 phase_allocated_after_receipt=allocated()
 input_allocated_after_receipt=input_root.lstat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in input_root.iterdir())
 final_receipt_budget_ok=phase_allocated_after_receipt<=cap and input_allocated_after_receipt<=input_cap
 print(json.dumps({'status':report['status'],'receipt':str(receipt),'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'verifiedPayloadCount':report.get('verifiedPayloadCount',0),'finalReceiptBudgetPassed':final_receipt_budget_ok,'phaseAllocatedBytesIncludingReceipt':phase_allocated_after_receipt,'sourceInputAllocatedBytes':input_allocated_after_receipt,'overallQualified':report['status']=='ENCRYPTED_PUT_GET_AND_1204_TAR_MEMBERS_VERIFIED' and final_receipt_budget_ok,'commands':[{'name':x['name'],'pid':x.get('pid'),'returncode':x.get('returncode'),'elapsedSeconds':x.get('elapsedSeconds'),'finalGroupState':x.get('finalGroupState'),'signals':x['signals']} for x in report['commands']],'traceback':report.get('traceback')}),flush=True)
if report['status']!='ENCRYPTED_PUT_GET_AND_1204_TAR_MEMBERS_VERIFIED' or not final_receipt_budget_ok:raise SystemExit(1)
