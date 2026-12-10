from pathlib import Path,PurePosixPath
import os,sys,json,hashlib,subprocess,time,datetime,errno,signal,zipfile,stat,traceback
root=Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
phase=root/'root-compact-proof-archive01'
source=root/'packaging02-build-compact-proof.zip'
manifest_path=root/'packaging02-build-compact-manifest.json'
helper=Path('/Users/m1/.local/bin/archive-object.py')
probe_path=root/'controller-runtime-packaging01/resource_probe.py'
expected='f10299a8d7ed24604cf3d2090f781e7fd048653ea58d8ff210dcdff9ef94f568'
manifest_hash='f710a0ada075d0c98a916742124ed36304fea168061a6f810a238fd48bd2d05e'
remote='evidence/iTorahShortcutsKit/conv-3be487f3/lower19-packaging02-e33f90f4/'+source.name
cap=2*1024**2;peer=1342177280;margin=4*1024**3
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
assert os.getuid()==501 and root.resolve()==root and not root.is_symlink()
assert not phase.exists() and not phase.is_symlink()
assert source.is_file() and not source.is_symlink() and source.stat().st_size==275830 and sha(source)==expected
assert sha(manifest_path)==manifest_hash
assert sha(helper)=='349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
manifest=json.loads(manifest_path.read_text())
assert manifest['payloadCount']==52 and manifest['payloadBytes']==2071996
phase.mkdir();(phase/'controller.py').write_bytes(Path(__file__).read_bytes())
report={'schema':1,'owner':'/root','agentID':'agent-d14b8a6f85cc47e1a22c53d1d47477a3','conversationID':'conv-3be487f363704f81bcec61339386b15f','sourceCommit':'7e906e280cf60ff4ddb4121aca8b480706fa3727','sourcePath':str(source),'sourceSHA256':expected,'sourceBytes':275830,'manifestSHA256':manifest_hash,'remote':'dev_archive_crypt:'+remote,'phaseCapBytes':cap,'peerReserveBytes':peer,'startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pid':os.getpid(),'pgid':os.getpgrp(),'helperSHA256':sha(helper),'controllerSHA256':sha(phase/'controller.py'),'commands':[],'samples':[],'status':'PREPARING','productBinariesArchived':False,'nativeTestsExecuted':0,'localDeleted':False}
def allocated():return phase.stat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in phase.rglob('*'))
first=None
def probe():
 p=subprocess.run([sys.executable,str(probe_path),str(root)],capture_output=True,text=True,timeout=4)
 assert p.returncode==0,p.stderr
 s=json.loads(p.stdout);report['samples'].append({k:s[k] for k in ['utc','freeBytes','ownAllocatedBytes','pressure','availablePagesEstimateBytes','swapouts','pageSize']})
 assert s['pressure']==1 and s['availablePagesEstimateBytes']>=2684354560
 used=allocated();assert used<=cap,'ARCHIVE2MIB_PHASE_CAP'
 assert s['freeBytes']>=max(0,cap-used)+margin+peer,'REMAINING_ARCHIVE_OS_PEERS'
 if first is not None:assert (s['swapouts']-first['swapouts'])*s['pageSize']<=64*1024**2
 return s
def group_state(pid):
 try:os.killpg(pid,0);return 'PRESENT'
 except OSError as e:
  if e.errno==errno.ESRCH:return 'ABSENT_ESRCH'
  raise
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
    if rc is not None and state=='ABSENT_ESRCH':break
    if time.monotonic()-start>=budget:raise TimeoutError(name+' original archive helper deadline')
    if time.monotonic()>=next_probe:probe();next_probe=time.monotonic()+2
    time.sleep(.1)
   entry['returncode']=child.returncode;entry['finalGroupState']=state
 finally:
  if child is not None and group_state(child.pid)!='ABSENT_ESRCH':
   os.killpg(child.pid,signal.SIGTERM);entry['signals'].append('SIGTERM_OWN_CHILD_GROUP')
   try:child.wait(timeout=2)
   except subprocess.TimeoutExpired:pass
   if group_state(child.pid)!='ABSENT_ESRCH':
    os.killpg(child.pid,signal.SIGKILL);entry['signals'].append('SIGKILL_OWN_CHILD_GROUP')
   try:child.wait(timeout=2)
   except subprocess.TimeoutExpired:pass
  if child is not None:
   child.poll();entry['returncode']=child.returncode;entry['finalGroupState']=group_state(child.pid)
  entry['elapsedSeconds']=time.monotonic()-start;entry['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
  if rawlog.exists():entry['logSHA256']=sha(rawlog);entry['logBytes']=rawlog.stat().st_size
 assert entry['returncode']==0 and entry['finalGroupState']=='ABSENT_ESRCH' and not entry['signals'],entry
 raw=rawlog.read_text();assert len(raw)<65536
 messages=[json.loads(line) for line in raw.splitlines() if line.startswith('{')]
 assert len(messages)==1;entry['helperReceipt']=messages[0]
 probe()
 return messages[0]
try:
 first=probe();time.sleep(1);probe()
 status=command('status',[sys.executable,str(helper),'status'],45);assert status['status']=='READY'
 put=command('put',[sys.executable,str(helper),'put','--category','evidence','--subpath','iTorahShortcutsKit/conv-3be487f3/lower19-packaging02-e33f90f4','--source',str(source)],60)
 assert put['status']=='VERIFIED_OFFLOAD_OK' and put['sha256']==expected and put['bytes']==275830 and put['local_deleted'] is False
 assert sha(source)==expected and sha(manifest_path)==manifest_hash
 dest=phase/'restored-packaging02-build-compact-proof.zip'
 restored=command('get',[sys.executable,str(helper),'get','--remote',remote,'--sha256',expected,'--dest',str(dest)],60)
 assert restored['status']=='VERIFIED_RESTORE_OK' and restored['sha256']==expected and sha(dest)==expected
 with zipfile.ZipFile(dest) as z:
  names=z.namelist();expect={row['path'] for row in manifest['files']}
  assert len(names)==53 and len(set(names))==53 and len(expect)==52
  extra=set(names)-expect;assert len(extra)==1 and hashlib.sha256(z.read(next(iter(extra)))).hexdigest()==manifest_hash
  checked=[]
  for row in manifest['files']:
   path=PurePosixPath(row['path']);assert not path.is_absolute() and '..' not in path.parts
   info=z.getinfo(row['path']);data=z.read(info);mode=(info.external_attr>>16)&0o777
   assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256'] and mode==row['mode']
   checked.append({k:row[k] for k in ['path','bytes','sha256','mode']})
  report['verifiedPayloads']=checked;report['verifiedPayloadCount']=len(checked);report['verifiedPayloadBytes']=sum(x['bytes'] for x in checked)
 assert sha(source)==expected and sha(manifest_path)==manifest_hash and sha(helper)==report['helperSHA256']
 probe();report['status']='ENCRYPTED_PUT_GET_AND_52_PAYLOADS_VERIFIED'
except BaseException:
 report['status']='ARCHIVE_FAILED_OR_REFUSED_OR_PARTIAL';report['traceback']=traceback.format_exc()
finally:
 report['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();report['allocatedBytesBeforeReceipt']=allocated()
 raw=(json.dumps(report,indent=2)+'\n').encode();receipt=phase/'RESULT.json'
 with receipt.open('xb') as f:f.write(raw)
 print(json.dumps({'status':report['status'],'receipt':str(receipt),'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'verifiedPayloadCount':report.get('verifiedPayloadCount',0),'commands':[{'name':x['name'],'pid':x.get('pid'),'returncode':x.get('returncode'),'elapsedSeconds':x.get('elapsedSeconds'),'finalGroupState':x.get('finalGroupState'),'signals':x['signals']} for x in report['commands']],'traceback':report.get('traceback')}),flush=True)
if report['status']!='ENCRYPTED_PUT_GET_AND_52_PAYLOADS_VERIFIED':raise SystemExit(1)
