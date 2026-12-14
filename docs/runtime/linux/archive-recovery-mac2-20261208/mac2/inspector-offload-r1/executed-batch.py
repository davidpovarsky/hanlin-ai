import pathlib,subprocess,json,hashlib,datetime,time,os,signal,shutil
base=pathlib.Path('/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/inspector-offload-r1')
base.mkdir(parents=True,exist_ok=False)
(base/'.storage-pin').write_text('Owned evidence archive coordination conv-ff770f81; retain all sources and receipts.\n')
objects=[{"name":"inspector0804","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/closed-original0804-inspector-20261208T142925Z.zip","bytes":15243289,"sha256":"be15df8a78dc6ca1e64d7c9536d67c17e91caf72d94c461cd1a269af8dcde526","subpath":"hanlin-linux/conv-ff770f81/inspector0804-20261208T142925Z"}]
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(p):
 h=hashlib.sha256()
 with open(p,'rb') as f:
  for b in iter(lambda:f.read(8*1024*1024),b''):h.update(b)
 return h.hexdigest()
for o in objects:
 p=pathlib.Path(o['source'])
 if not p.is_file() or p.is_symlink() or p.stat().st_size!=o['bytes'] or digest(p)!=o['sha256']:raise RuntimeError('Closed object identity mismatch '+o['name'])
if shutil.disk_usage(str(base)).free<512*1024**2+15243289:raise RuntimeError('Insufficient restore space')
summary={'schemaVersion':1,'startedAtUTC':stamp(),'owner':'/root','conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','objects':objects,'remote':'dev_archive_crypt:','helper':'/Users/m1/.local/bin/archive-object.py','helperSHA256':digest('/Users/m1/.local/bin/archive-object.py'),'policy':'sequential original-helper put and explicit get; stop on first error/403; no source deletion or credential/config changes','status':'RUNNING','operations':[],'sourceIdentityVerifiedBeforeRemote':True}
def save(): (base/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
save()
deadline=time.monotonic()+300
(base/'executed-batch.py').write_bytes(pathlib.Path(__file__).read_bytes())
assert summary['helperSHA256']=='349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
def command(name,args,expectedStatus):
 stdout=base/(name+'.stdout.txt');stderr=base/(name+'.stderr.txt')
 entry={'name':name,'command':args,'startedAtUTC':stamp()}
 summary['operations'].append(entry);save()
 with stdout.open('wb') as out,stderr.open('wb') as err:
  p=subprocess.Popen(args,stdout=out,stderr=err,start_new_session=True)
  started=time.monotonic();why=None
  while p.poll() is None:
   b=stderr.read_bytes()[-1000000:]
   if b'Error 403' in b or b'RATE_LIMIT_EXCEEDED' in b:why='OBSERVED_403_STOP'
   if time.monotonic()-started>120 or time.monotonic()>deadline:why=why or 'BOUNDED_TIMEOUT'
   if why:
    try:os.killpg(p.pid,signal.SIGTERM)
    except ProcessLookupError:pass
    try:p.wait(timeout=5)
    except subprocess.TimeoutExpired:
     try:os.killpg(p.pid,signal.SIGKILL)
     except ProcessLookupError:pass
     p.wait(timeout=5)
    break
   time.sleep(0.5)
  code=p.wait()
 rawerr=stderr.read_bytes()
 if b'Error 403' in rawerr or b'RATE_LIMIT_EXCEEDED' in rawerr:why='OBSERVED_403_STOP'
 entry.update({'finishedAtUTC':stamp(),'returncode':code,'stopReason':why,'stdoutSHA256':digest(stdout),'stderrSHA256':digest(stderr)})
 save()
 if code or why:raise RuntimeError(why or 'Original helper failed '+str(code))
 values=[]
 for line in stdout.read_text().splitlines():
  try:value=json.loads(line)
  except ValueError:continue
  if isinstance(value,dict):values.append(value)
 good=[v for v in values if v.get('status')==expectedStatus]
 if len(good)!=1:raise RuntimeError('Missing exact original-helper success receipt')
 entry['receipt']=good[0];save();return good[0]
try:
 for o in objects:
  got=command(o['name']+'-put',['python3',summary['helper'],'put','--category','evidence','--subpath',o['subpath'],'--source',o['source']],'VERIFIED_OFFLOAD_OK')
  if got['sha256']!=o['sha256'] or got['bytes']!=o['bytes']:raise RuntimeError('Put identity mismatch')
  dest=base/'restored'/pathlib.Path(o['source']).name
  restored=command(o['name']+'-restore',['python3',summary['helper'],'get','--remote',got['remote'],'--sha256',o['sha256'],'--dest',str(dest)],'VERIFIED_RESTORE_OK')
  if restored['sha256']!=o['sha256'] or restored['bytes']!=o['bytes']:raise RuntimeError('Restore identity mismatch')
  o.update({'remoteOffloadVerified':True,'explicitRestoreVerified':True,'restoredPath':str(dest)})
  save()
 summary['status']='ONE_OFFLOAD_AND_EXPLICIT_RESTORE_VERIFIED'
except Exception as e:
 summary['status']='STOPPED_ON_FIRST_ERROR'
 summary['error']=str(e)
finally:
 summary['finishedAtUTC']=stamp();summary['allSourcesRetained']=all(pathlib.Path(o['source']).is_file() for o in objects);save()
print(json.dumps(summary,indent=2))
