import os,sys,json,pathlib,subprocess,shlex,hashlib,datetime,time,signal
run=pathlib.Path('/mnt/development/projects/hanlin-linux-archive-ff770f81/apk-tools-source-transfer-20261208')
run.mkdir(mode=0o700,parents=False,exist_ok=False)
(run/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da owned original apk-tools source private replica\n')
(run/'transfer.py').write_text(sys.argv[1] if len(sys.argv)>1 else '')
src='/Users/m1/builds/hanlin-linux-apk-tools-source-ff770f81-r1/apk-tools-v3.0.11.tar.gz'
dst='/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/apk-tools-v3.0.11-source.tar.gz'
expected={'bytes':406958,'sha256':'6098fed5888a392bf5337a728a78ce1707a28cf9ec2650f078e29f21e9bc926f'}
opts=['-o','BatchMode=yes','-o','ConnectTimeout=5','-o','StrictHostKeyChecking=yes']
stamp=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
hash_code="""import pathlib,sys,hashlib,json,stat
p=pathlib.Path(sys.argv[1]);s=p.lstat();assert stat.S_ISREG(s.st_mode)
h=hashlib.sha256()
with p.open('rb') as f:
 for b in iter(lambda:f.read(1048576),b''):h.update(b)
t=p.lstat();assert (s.st_ino,s.st_size,s.st_mtime_ns)==(t.st_ino,t.st_size,t.st_mtime_ns)
print(json.dumps({'bytes':s.st_size,'sha256':h.hexdigest(),'inode':s.st_ino,'mtime_ns':s.st_mtime_ns}))
"""
def remote(host,code,*args):
 p=subprocess.run(['ssh',*opts,host,shlex.join(['python3','-c',code,*args])],capture_output=True,timeout=45)
 if p.returncode:raise RuntimeError('remote failed '+host+': '+p.stderr.decode()[:2000])
 return json.loads(p.stdout)
r={'schema':1,'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','startedAtUTC':stamp(),'source':src,'destination':dst,'expected':expected,'cloudUploadAttempted':False,'status':'RUNNING'}
try:
 r['sourceBefore']=remote('scaleway-mac',hash_code,src)
 assert all(r['sourceBefore'][k]==v for k,v in expected.items())
 pre="""import pathlib,shutil,sys,json
p=pathlib.Path(sys.argv[1]);assert p.parent.is_dir() and not p.parent.is_symlink()
free=shutil.disk_usage(p.parent).free;assert free>=int(sys.argv[2])+6442450944
with p.open('xb'):pass
print(json.dumps({'freeBefore':free,'reservedNewExclusivePath':str(p)}))
"""
 r['destinationPreflight']=remote('scaleway-mac-2',pre,dst,str(expected['bytes']))
 cmd=['scp','-3','-B',*opts,'scaleway-mac:'+src,'scaleway-mac-2:'+dst]
 with (run/'stdout.txt').open('wb') as out,(run/'stderr.txt').open('wb') as err:
  p=subprocess.Popen(cmd,stdout=out,stderr=err,start_new_session=True)
  r['transferPID']=p.pid
  try:r['transferExit']=p.wait(timeout=45)
  except subprocess.TimeoutExpired:
   os.killpg(p.pid,signal.SIGTERM)
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait(timeout=5)
   raise RuntimeError('owned SCP transfer exceeded 45 second bound')
 assert r['transferExit']==0
 r['destinationAfter']=remote('scaleway-mac-2',hash_code,dst)
 r['sourceAfter']=remote('scaleway-mac',hash_code,src)
 assert all(r[x][k]==v for x in ['destinationAfter','sourceAfter'] for k,v in expected.items())
 assert r['sourceBefore']==r['sourceAfter']
 r['status']='PASS_PRIVATE_REPLICA_HASH_VERIFIED'
except Exception as e:
 r['status']='FAILED';r['error']=type(e).__name__+': '+str(e);raise
finally:
 r['finishedAtUTC']=stamp();b=(json.dumps(r,indent=2,sort_keys=True)+'\n').encode();(run/'receipt.json').write_bytes(b)
 print(json.dumps({'receipt':str(run/'receipt.json'),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'result':r}),flush=True)
