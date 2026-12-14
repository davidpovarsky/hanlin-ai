import os,sys,json,hashlib,stat,subprocess,time,signal,datetime
ROOT='/Users/m1/builds/itorah-openui-archive-49371506310-3be487f3-01'
HELPER='/Users/m1/.local/bin/archive-object.py'
SRC=ROOT+'/original-openui-services-49371506310-1.zip'
DEST=ROOT+'/restored/original-openui-services-49371506310-1.zip'
SHA='d62f4c235b9c064c4dd20f55f4b7a5531fa682e1555a6196bac23f7b0b7d2875'
REMOTE='evidence/iTorahShortcutsKit/49371506310-1/original-openui-services-49371506310-1.zip'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def identity(p):
 s=os.lstat(p);assert stat.S_ISREG(s.st_mode) and not stat.S_ISLNK(s.st_mode)
 return [s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns,s.st_ctime_ns,s.st_uid,stat.S_IMODE(s.st_mode)]
def digest(p):
 h=hashlib.sha256()
 with open(p,'rb') as f:
  for b in iter(lambda:f.read(1048576),b''):h.update(b)
 return h.hexdigest()
assert os.getuid()==501
assert identity(HELPER)[2]==5010 and digest(HELPER)=='349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
before=identity(SRC);assert before[2]==7904096 and before[5]==501 and digest(SRC)==SHA
assert not os.path.lexists(DEST)
vm=subprocess.run(['/usr/bin/vm_stat'],capture_output=True,text=True,check=True,timeout=5).stdout
page=int(vm.split('page size of ')[1].split(' ')[0]);values={}
for line in vm.splitlines()[1:]:
 if ':' in line:
  k,v=line.split(':',1);values[k.strip()]=int(v.strip().rstrip('.'))
available=sum(values.get(k,0) for k in ['Pages free','Pages inactive','Pages speculative'])*page
pressure=subprocess.run(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level'],capture_output=True,text=True,check=True,timeout=5).stdout.strip()
v=os.statvfs(ROOT);free=v.f_bavail*v.f_frsize
assert available>=18*1024**3 and free>=64*1024**2 and pressure=='1'
receipt={'schema':'ORIGINAL_ENCRYPTED_OPENUI_ARCHIVE_PUT_RESTORE_V1','enteredUTC':now(),'host':'1f624907-58ac-4503-b147-02480113b67a','uid':os.getuid(),'source':SRC,'sourceIdentityBefore':before,'bytes':7904096,'sha256':SHA,'helperSHA256':digest(HELPER),'remote':'dev_archive_crypt:'+REMOTE,'admission':{'availableRAMBytes':available,'floorRAMBytes':18*1024**3,'freeDiskBytes':free,'ownRSSCapBytes':256*1024**2,'ownNewDiskCapBytes':64*1024**2,'pressure':pressure},'operations':[]}
def rows(group):
 q=subprocess.run(['/bin/ps','-axo','pid=,pgid=,rss=,comm='],capture_output=True,text=True,check=True,timeout=5)
 out=[]
 for line in q.stdout.splitlines():
  a=line.strip().split(None,3)
  if len(a)>=3 and int(a[1])==group:out.append({'pid':int(a[0]),'pgid':int(a[1]),'rssBytes':int(a[2])*1024})
 return out
def run(mode,args):
 started=time.monotonic();op={'mode':mode,'startedUTC':now(),'command':['/usr/bin/python3',HELPER]+args,'maxSampledRSSBytes':0,'samples':[]}
 out=open(ROOT+'/'+mode+'.stdout','xb');err=open(ROOT+'/'+mode+'.stderr','xb')
 p=subprocess.Popen(op['command'],stdout=out,stderr=err,start_new_session=True)
 op['pid']=p.pid;op['pgid']=p.pid;reason=None
 try:
  while p.poll() is None:
   rs=rows(p.pid);rss=sum(x['rssBytes'] for x in rs);op['maxSampledRSSBytes']=max(op['maxSampledRSSBytes'],rss)
   op['samples'].append({'atUTC':now(),'rssBytes':rss,'pids':[x['pid'] for x in rs]})
   if rss>256*1024**2:raise RuntimeError('own RSS cap exceeded')
   if time.monotonic()-started>120:raise TimeoutError(mode+' original helper deadline')
   time.sleep(.5)
  code=p.wait()
 except BaseException as e:
  reason=type(e).__name__+':'+str(e)
  try:os.killpg(p.pid,signal.SIGTERM)
  except ProcessLookupError:pass
  try:p.wait(timeout=2)
  except subprocess.TimeoutExpired:
   try:os.killpg(p.pid,signal.SIGKILL)
   except ProcessLookupError:pass
   p.wait(timeout=2)
  code=p.returncode
 finally:out.close();err.close()
 op.update({'returncode':code,'reason':reason,'finishedUTC':now(),'stdout':open(ROOT+'/'+mode+'.stdout').read(),'stderr':open(ROOT+'/'+mode+'.stderr').read(),'ownedGroupAfter':rows(p.pid)})
 receipt['operations'].append(op)
 with open(ROOT+'/archive-progress.json','w') as f:json.dump(receipt,f,indent=2)
 assert code==0 and reason is None and not op['ownedGroupAfter'],op
 parsed=json.loads(op['stdout']);assert parsed['sha256']==SHA and parsed['bytes']==7904096
 return parsed
receipt['put']=run('put',['put','--category','evidence','--subpath','iTorahShortcutsKit/49371506310-1','--source',SRC])
assert receipt['put']['status']=='VERIFIED_OFFLOAD_OK'
receipt['restore']=run('get',['get','--remote',REMOTE,'--sha256',SHA,'--dest',DEST])
assert receipt['restore']['status']=='VERIFIED_RESTORE_OK'
receipt['sourceIdentityAfter']=identity(SRC);assert receipt['sourceIdentityAfter']==before and digest(SRC)==SHA
receipt['restoredIdentity']=identity(DEST);assert digest(DEST)==SHA
receipt.update({'status':'VERIFIED_OFFLOAD_AND_RESTORE_OK','finishedUTC':now(),'localDeleted':False,'sourcePreserved':True})
raw=json.dumps(receipt,indent=2)+'\n'
with open(ROOT+'/archive-receipt.json','x') as f:f.write(raw)
print(raw)
