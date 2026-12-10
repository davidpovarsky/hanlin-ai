import os,pathlib,subprocess,json,time,datetime,signal,hashlib,stat,gzip,base64
start=time.monotonic()
roots=[
'/Users/m1/builds/hanlin-integration-unit-host-7d404929/closed-cache-custody-90b4-e4147889/derived',
'/Users/m1/builds/hanlin-integration-unit-host-7d404929/closed-cache-custody-90b4-3c31d686/sources',
'/Users/m1/caches/managed/sources/e3550f5715301b02eaed04de/artifacts',
'/Users/m1/caches/managed/sources/e3550f5715301b02eaed04de/repositories',
'/Users/m1/caches/managed/sources/e3550f5715301b02eaed04de/prebuilts',
'/Users/m1/caches/managed/packages/9bb1f462248d2a0ee27a34da']
report={'scope':'READ_ONLY exact known whole cache/retained source custody metadata; no source/cache writes or native SDK call','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'uid':os.getuid(),'euid':os.geteuid(),'paths':[],'commands':[]}
for value in roots:
 p=pathlib.Path(value);row={'path':value,'exists':p.exists(),'symlink':p.is_symlink()}
 if p.exists():
  s=p.stat();row.update(mode=oct(stat.S_IMODE(s.st_mode)),uid=s.st_uid,gid=s.st_gid,inode=s.st_ino,device=s.st_dev,mtimeNS=s.st_mtime_ns,directEntries=sorted(x.name for x in p.iterdir())[:80])
 report['paths'].append(row)
def cmd(argv,seconds=4):
 before=time.monotonic();env=dict(os.environ);env['GIT_OPTIONAL_LOCKS']='0'
 p=subprocess.Popen(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,env=env,start_new_session=True)
 record={'argv':argv,'pid':p.pid,'pgid':p.pid,'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'signals':[]}
 try:
  stdout,stderr=p.communicate(timeout=seconds)
 except subprocess.TimeoutExpired:
  record['timeoutSeconds']=seconds
  try:os.killpg(p.pid,signal.SIGTERM);record['signals'].append('TERM_OWN_HELPER')
  except ProcessLookupError:pass
  try:stdout,stderr=p.communicate(timeout=0.5)
  except subprocess.TimeoutExpired:
   os.killpg(p.pid,signal.SIGKILL);record['signals'].append('KILL_OWN_HELPER');stdout,stderr=p.communicate(timeout=1)
 finally:
  if p.poll() is None:
   os.killpg(p.pid,signal.SIGKILL);record['signals'].append('FINALLY_KILL_OWN_HELPER');p.wait(timeout=1)
 record.update(exit=p.returncode,elapsed=time.monotonic()-before,stdout=stdout.decode(errors='replace')[:20000],stderr=stderr.decode(errors='replace')[:4000])
 try:os.killpg(p.pid,0);record['groupState']='PRESENT'
 except ProcessLookupError:record['groupState']='ABSENT_ESRCH'
 except PermissionError:record['groupState']='INDETERMINATE_EPERM'
 report['commands'].append(record)
existing=[x for x in roots if pathlib.Path(x).exists()]
if existing:
 cmd(['/usr/bin/du','-sk',*existing],6)
 cmd(['/usr/bin/du','-skA',*existing],6)
report['files']=[]
for value in ['/Users/m1/builds/hanlin-integration-unit-host-7d404929/closed-cache-custody-90b4-3c31d686/proof/metadata-followup/QUALIFIED-CUSTODY.json']:
 p=pathlib.Path(value);row={'path':value,'exists':p.is_file()}
 if p.is_file() and p.stat().st_size<=250000:
  raw=p.read_bytes();row.update(bytes=len(raw),sha256=hashlib.sha256(raw).hexdigest(),gzipBase64=base64.b64encode(gzip.compress(raw,mtime=0)).decode());obj=json.loads(raw);row['topKeys']=list(obj)
 report['files'].append(row)
sv=os.statvfs('/Users/m1');report['filesystem']={'availableBytes':sv.f_bavail*sv.f_frsize,'blockSize':sv.f_frsize};report['elapsed']=time.monotonic()-start;report['status']='READ_COMPLETE' if all(x['exit']==0 and x['groupState']=='ABSENT_ESRCH' and not x['signals'] for x in report['commands']) else 'PARTIAL_READ_WITH_PRESERVED_ERRORS'
print(json.dumps(report))
