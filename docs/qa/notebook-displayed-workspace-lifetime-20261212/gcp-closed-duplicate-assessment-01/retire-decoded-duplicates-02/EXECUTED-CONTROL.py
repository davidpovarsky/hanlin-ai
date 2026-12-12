from pathlib import Path
import os,json,hashlib,stat,shutil,fcntl,time,datetime,signal,traceback
Q=Path('/mnt/development/projects/evidence/notebook-editor-uikit-reload-5d1c1ec6/gcp-closed-duplicate-assessment-01')
def sha(p):
 h=hashlib.sha256()
 with Path(p).open('rb') as f:
  for b in iter(lambda:f.read(1048576),b''):h.update(b)
 return h.hexdigest()
def identity(p):
 s=p.lstat()
 return (s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_gid,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
assert sha(Q/'QUALIFICATION.json')=='629af5346dde0369a8dd6ad09a0900c43e5649ced1d2adb5e956d4edc729510d'
q=json.loads((Q/'QUALIFICATION.json').read_text());E=Q/'retire-decoded-duplicates-02';E.mkdir(exist_ok=False)
def save(n,v):(E/n).write_text(json.dumps(v,indent=2)+'\n')
result={'status':'FAILED','startedAt':utc(),'deleted':[],'MacActions':0,'signalsToOtherProcesses':0,'correctedGate':'Original qualified directoryCount=2 INCLUDING root; initial01 incorrectly expected3, its failed evidence retained.'}
phase='initial';started=time.monotonic()
def timeout(s,f):raise TimeoutError('Bounded40s GCP decoded duplicate retirement')
signal.signal(signal.SIGALRM,timeout);signal.alarm(40)
with (Q/'root-retirement.lock').open('a+') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 try:
  assert q['futureConsumerInOwnerLane'] is False
  paths=[Path(x['candidate']) for x in q['candidates']]
  assert paths==[Path('/mnt/development/projects/evidence/notebook-editor-uikit-reload-5d1c1ec6/actual-bft-native01/fresh-restore/native-uikit4-test-01/Tests.xcresult'),Path('/mnt/development/projects/evidence/notebook-editor-host-identity-5d1c1ec6/uikit-host01-complete-product/libNotebookKit.dylib')]
  phase='retained archives and proofs';protect={str(Q/'QUALIFICATION.json'):sha(Q/'QUALIFICATION.json')}
  for r in q['retainedProofs']:assert sha(r['path'])==r['sha256'];protect[r['path']]=r['sha256']
  for r in q['candidates']:assert sha(r['archive'])==r['archiveSHA256'];protect[r['archive']]=r['archiveSHA256']
  prefix='native-uikit4-test-01/Tests.xcresult/'
  raw=json.loads(Path(q['retainedProofs'][1]['path']).read_text())
  rows={x['path'][len(prefix):]:x for x in raw['files'] if x['path'].startswith(prefix)}
  assert len(rows)==1792
  snapshots={};observed=[]
  phase='exact current decoded files and qualified directory count'
  for i,p in enumerate(paths):
   c=q['candidates'][i];assert p.resolve()==p and not p.is_symlink()
   st=p.lstat();x=c['rootIdentity']
   assert (st.st_dev,st.st_ino,stat.S_IMODE(st.st_mode),st.st_size)==(x['device'],x['inode'],x['mode'],x['size'])
   members=[p,*p.rglob('*')] if p.is_dir() else [p];fs=set();dirs=0;allocated=0;total=0
   for m in members:
    ident=identity(m);s=m.lstat();assert not m.is_symlink() and (stat.S_ISDIR(s.st_mode) or stat.S_ISREG(s.st_mode))
    assert not os.listxattr(m,follow_symlinks=False),str(m)
    if m.is_dir():dirs+=1
    else:
     assert s.st_nlink==1
     if i==0:
      rel=m.relative_to(p).as_posix();r=rows[rel]
      assert s.st_size==r['bytes'] and stat.S_IMODE(s.st_mode)==int(r['mode'],8) and sha(m)==r['sha256'],rel
      fs.add(rel)
     else:
      assert s.st_size==56525680 and sha(m)=='0a7acd6de2b2ec36f6e8499ff05c20d9c8037317b4916d922f8a498dfc317108'
      fs.add(m.name)
     total+=s.st_size
    assert identity(m)==ident;snapshots[str(m)]=ident;allocated+=s.st_blocks*512
   assert len(fs)==c['fileCount'] and dirs==c['directoryCount'] and total==c['logicalBytes'] and allocated==c['allocatedBytes']
   if i==0:assert fs==set(rows)
   observed.append({'path':str(p),'files':len(fs),'directoriesIncludingRoot':dirs,'logicalBytes':total,'allocatedBytes':allocated})
  phase='actual proc fd cwd root and mapped-file holders'
  def selected(v):return any(v==str(p) or v.startswith(str(p)+'/') for p in paths)
  holders=[];errors=[];seen=0
  for proc in Path('/proc').iterdir():
   if not proc.name.isdigit():continue
   seen+=1
   try:
    for rel in ['cwd','root']:
     try:
      v=os.readlink(proc/rel)
      if selected(v):holders.append({'pid':int(proc.name),'kind':rel,'path':v})
     except FileNotFoundError:pass
    try:files=list((proc/'fd').iterdir())
    except FileNotFoundError:files=[]
    for fd in files:
     try:
      v=os.readlink(fd)
      if selected(v):holders.append({'pid':int(proc.name),'kind':'fd','path':v})
     except FileNotFoundError:pass
    try:
     with (proc/'maps').open() as stream:
      for line in stream:
       parts=line.split(None,5)
       if len(parts)==6 and selected(parts[5].strip()):holders.append({'pid':int(proc.name),'kind':'mapped-file','path':parts[5].strip()})
    except FileNotFoundError:pass
   except PermissionError:
    if proc.exists():errors.append({'pid':int(proc.name),'error':'PermissionError'})
  assert not holders,holders;assert not errors,errors
  phase='final stable metadata and delete intent'
  for name,ident in snapshots.items():assert identity(Path(name))==ident,name
  before=shutil.disk_usage('/mnt/development').free
  intent={'at':utc(),'qualifiedAssessmentSHA256':sha(Q/'QUALIFICATION.json'),'selected':observed,'protectedHashes':protect,'currentHolderCheck':{'processes':seen,'method':'proc fd cwd root maps exact path only','holders':holders,'permissionErrors':errors},'freeBeforeBytes':before,'otherPathsAuthorized':False}
  save('DELETE-INTENT.json',intent)
  phase='exact released decoded copies only'
  for p in paths:
   assert not p.is_symlink()
   if p.is_dir():shutil.rmtree(p)
   else:p.unlink()
   result['deleted'].append(str(p));assert not p.exists()
  phase='retained archive and evidence postcheck'
  for name,h in protect.items():assert sha(name)==h,name
  after=shutil.disk_usage('/mnt/development').free
  result.update(status='TWO_RELEASED_DECODED_DUPLICATES_RETIRED',freeBeforeBytes=before,freeImmediatelyAfterBytes=after,observedGlobalFreeDelta=after-before,qualifiedAllocatedBytes=sum(x['allocatedBytes'] for x in observed),noExclusiveReclaimClaim=True,allProtectedArchivesProofsUnchanged=True,currentHolderCheck=intent['currentHolderCheck'],otherPathsDeleted=False)
 except BaseException as e:
  result.update(error=repr(e),failedPhase=phase,traceback=traceback.format_exc())
 finally:
  signal.alarm(0);result.update(endedAt=utc(),seconds=time.monotonic()-started,freeBytes=shutil.disk_usage('/mnt/development').free)
  save('RESULT.json',result);fcntl.flock(lock,fcntl.LOCK_UN)
print(json.dumps({'result':result,'path':str(E/'RESULT.json'),'sha256':sha(E/'RESULT.json')}))
