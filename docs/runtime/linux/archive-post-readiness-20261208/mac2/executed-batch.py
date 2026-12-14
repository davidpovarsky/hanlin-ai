import pathlib,subprocess,json,hashlib,datetime,time,os,signal,shutil,sys
base=pathlib.Path('/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/post-readiness-offload-r1')
base.mkdir(parents=True,exist_ok=False)
(base/'.storage-pin').write_text('Owned evidence archive coordination conv-ff770f81; retain all sources and receipts.\n')
objects=[{"name":"sourceReachability0804","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/pending-closed-r1/closed-source-reachability-0804-20261208T144512Z.zip","bytes":15789315,"sha256":"dc0b97801df7ea6925dfe0b523f8ffcd4cf2f1e342ba29b2301adbaa62e99a31","subpath":"hanlin-linux/conv-ff770f81/source-reachability0804-20261208T144512Z","originalSource":"/Users/m1/builds/hanlin-linux-source-reachability-0804-ff770f81/closed-source-reachability-0804-20261208T144512Z.zip"},{"name":"pairing0804","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/hanlin-linux-pairing-0804-closed-ff770f81-r2.zip","originalSource":"/Users/m1/builds/hanlin-linux-pairing-0804-closed-ff770f81-r2.zip","bytes":18041779,"sha256":"154d0977d39855a8e9a67264a02a7ef24bc07852f71eff0b0f4c0b3f0c486e88","subpath":"hanlin-linux/conv-ff770f81/pairing0804-32d65fb4"},{"name":"vmm0804","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/vmm-0804-r1-closed.zip","originalSource":"/Users/m1/builds/hanlin-linux-vmm-0804-ff770f81/vmm-0804-r1-closed.zip","bytes":112801585,"sha256":"5f9d0c37ce93c9834abe6104ec456eb4679a0cc6d44a48613293fc0363338337","subpath":"hanlin-linux/conv-ff770f81/vmm0804-0cfdf2c"},{"name":"updateRollback0804","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/pending-closed-r1/closed-update-rollback-7d3fe2d80.zip","bytes":157302379,"sha256":"7b27794c30330318b7c6a35963712b467aaa73f85fa23f7d1a33552542559e2a","subpath":"hanlin-linux/conv-ff770f81/update-rollback-7d3fe2d80","originalSource":"/Users/m1/builds/hanlin-linux-rollback-ff770f81/closed-update-rollback-7d3fe2d80.zip"},{"name":"node0802","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/pending-closed-r1/closed-coexistence-dbcf9637d.zip","bytes":373965935,"sha256":"9983d49dff73481f23a80ef244ecde991c5757ba9c5513fa9eb8700739fb3195","subpath":"hanlin-linux/conv-ff770f81/coexistence-dbcf9637d","originalSource":"/Users/m1/builds/hanlin-linux-coexistence-ff770f81/closed-coexistence-dbcf9637d.zip"},{"name":"source0804local","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/pending-closed-r1/closed-source-0804-1b12fd54.zip","bytes":551542117,"sha256":"ff940845e70c281bc56040e8c3142ff0897c41e86d03bd3f2248cdc52b1ed869","subpath":"hanlin-linux/conv-ff770f81/source-native0804-1b12fd54","originalSource":"/Users/m1/builds/hanlin-linux-native-0804-ff770f81/closed-source-0804-1b12fd54.zip"},{"name":"source0801local","source":"/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/pending-closed-r1/closed-source-native-ci3-20261208T131525Z.zip","bytes":596110475,"sha256":"5625f025bce52aba3d58aaa29d8aab279a3bb22c58b48a4240998876add76d34","subpath":"hanlin-linux/conv-ff770f81/source-native-ci3-20261208T131525Z","originalSource":"/Users/m1/builds/hanlin-linux-native-ci3-ff770f81/closed/closed-source-native-ci3-20261208T131525Z.zip"}]
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(p):
 h=hashlib.sha256()
 with open(p,'rb') as f:
  for b in iter(lambda:f.read(8*1024*1024),b''):h.update(b)
 return h.hexdigest()
for o in objects:
 p=pathlib.Path(o['source'])
 if not p.is_file() or p.is_symlink() or p.stat().st_size!=o['bytes'] or digest(p)!=o['sha256']:raise RuntimeError('Closed object identity mismatch '+o['name'])
if shutil.disk_usage(str(base)).free<6*1024**3+sum(o['bytes'] for o in objects):raise RuntimeError('Insufficient restore space')
assert digest('/Users/m1/.local/bin/archive-object.py')=='349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
(base/'executed-batch.py').write_bytes(pathlib.Path(__file__).read_bytes())
summary={'schemaVersion':1,'startedAtUTC':stamp(),'owner':'/root','conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','objects':objects,'remote':'dev_archive_crypt:','helper':'/Users/m1/.local/bin/archive-object.py','helperSHA256':digest('/Users/m1/.local/bin/archive-object.py'),'policy':'sequential original-helper put and explicit get; stop on first error/403; no source deletion or credential/config changes','status':'RUNNING','operations':[],'sourceIdentityVerifiedBeforeRemote':True}
summary['freshReadiness']=json.loads(sys.argv[1])
(base/'readiness.json').write_text(json.dumps(summary['freshReadiness'],indent=2)+'\n')
def save(): (base/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
save()
deadline=time.monotonic()+900
summary['restoreAllocationBudgetBytes']=sum(o['bytes'] for o in objects)
summary['sourceBytes']=sum(o['bytes'] for o in objects)
assert summary['sourceBytes']<=summary['restoreAllocationBudgetBytes']
assert digest('/Users/m1/.local/bin/archive-object.py')==summary['helperSHA256']
save()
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
   if time.monotonic()-started>600 or time.monotonic()>deadline:why=why or 'BOUNDED_TIMEOUT'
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
  if shutil.disk_usage(str(base)).free<6*1024**3+o['bytes']:raise RuntimeError('Insufficient bounded restore headroom')
  got=command(o['name']+'-put',['python3',summary['helper'],'put','--category','evidence','--subpath',o['subpath'],'--source',o['source']],'VERIFIED_OFFLOAD_OK')
  if got['sha256']!=o['sha256'] or got['bytes']!=o['bytes'] or got['remote']!='dev_archive_crypt:evidence/'+o['subpath']+'/'+pathlib.Path(o['source']).name:raise RuntimeError('Put identity mismatch')
  dest=base/'restored'/pathlib.Path(o['source']).name
  restored=command(o['name']+'-restore',['python3',summary['helper'],'get','--remote',got['remote'],'--sha256',o['sha256'],'--dest',str(dest)],'VERIFIED_RESTORE_OK')
  if restored['sha256']!=o['sha256'] or restored['bytes']!=o['bytes'] or dest.stat().st_size!=o['bytes'] or digest(dest)!=o['sha256']:raise RuntimeError('Restore identity mismatch')
  if digest(o['source'])!=o['sha256']:raise RuntimeError('Source identity changed')
  o.update({'remoteOffloadVerified':True,'explicitRestoreVerified':True,'restoredPath':str(dest)})
  save()
 summary['status']='ALL_SEVEN_OFFLOAD_AND_RESTORE_VERIFIED'
except Exception as e:
 summary['status']='STOPPED_ON_FIRST_ERROR'
 summary['error']=str(e)
finally:
 summary['finishedAtUTC']=stamp();summary['allSourcesRetained']=all(pathlib.Path(o['source']).is_file() for o in objects);save()
print(json.dumps(summary,indent=2))
