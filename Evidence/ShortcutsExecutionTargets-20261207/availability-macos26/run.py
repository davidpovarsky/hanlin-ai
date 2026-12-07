from pathlib import Path
import subprocess,json,os,signal,time,datetime,shutil,hashlib
root=Path('/Users/m1/builds/shortcuts-routing-availability-3be487f3')
phase=root/'execution01';phase.mkdir(exist_ok=False)
cache=Path('/Users/m1/caches/managed/derived/6f408b6f37466dd33e20854e/ModuleCache')
def sizes(path):
 files=[p for p in path.rglob('*') if p.is_file()]
 return {'allocated':sum(p.stat().st_blocks*512 for p in files),'logical':sum(p.stat().st_size for p in files),'files':len(files)}
def memory():
 t=subprocess.run(['memory_pressure'],capture_output=True,text=True,timeout=5).stdout.splitlines()[-1]
 return int(t.split(':')[-1].strip().rstrip('%'))
def swap():
 return subprocess.run(['sysctl','vm.swapusage'],capture_output=True,text=True,timeout=5).stdout.strip()
def process_rows():
 return subprocess.run(['ps','-axo','pid=,ppid=,pgid=,rss=,command='],capture_output=True,text=True,timeout=5).stdout.splitlines()
before={'root':sizes(root),'cache':sizes(cache),'freeBytes':shutil.disk_usage(root).free,'memoryFreePercent':memory(),'swap':swap()}
assert before['freeBytes']>=8*1024**3 and before['memoryFreePercent']>=25
manifest=json.loads((root/'SOURCE-MANIFEST.json').read_text())
assert hashlib.sha256((root/'source/Availability.swift').read_bytes()).hexdigest()==manifest['fixtureSHA256']
report={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'sourceSHA256':manifest['fixtureSHA256'],'before':before,'scope':'SDK27 availability of exact routing property block for four public protocol conformances on macOS26 target only; no original module, older SDK or runtime claim','phases':[]}
path=phase/'EXECUTION.json'
def save(): path.write_text(json.dumps(report,indent=2)+'\n')
def owned_rows(group):
 rows=[]
 for line in process_rows():
  a=line.strip().split(None,4)
  if len(a)==5 and int(a[2])==group: rows.append({'pid':int(a[0]),'ppid':int(a[1]),'pgid':int(a[2]),'rssBytes':int(a[3])*1024,'command':a[4]})
 return rows
def run(name,argv,limit):
 started=time.monotonic()
 out=phase/(name+'.stdout.log');err=phase/(name+'.stderr.log')
 item={'name':name,'argv':[str(a) for a in argv],'timeoutSeconds':limit,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'maxGroupRSSBytes':0,'samples':[]}
 report['phases'].append(item);save()
 with out.open('wb') as stdout,err.open('wb') as stderr:
  p=subprocess.Popen([str(a) for a in argv],stdout=stdout,stderr=stderr,start_new_session=True)
  item['pid']=p.pid;item['pgid']=os.getpgid(p.pid)
  assert item['pgid']==p.pid
  next_sample=0
  while p.poll() is None:
   elapsed=time.monotonic()-started
   rows=owned_rows(item['pgid'])
   rss=sum(r['rssBytes'] for r in rows)
   item['maxGroupRSSBytes']=max(item['maxGroupRSSBytes'],rss)
   if elapsed>=next_sample:
    own=sizes(root);c=sizes(cache);growth=own['allocated']-before['root']['allocated']+c['allocated']-before['cache']['allocated']
    sample={'elapsedSeconds':elapsed,'groupRSSBytes':rss,'allocatedGrowthBytes':growth,'freeBytes':shutil.disk_usage(root).free}
    item['samples'].append(sample);save();next_sample=elapsed+2
    if growth>128*1024**2 or sample['freeBytes']<8*1024**3: item['abort']='allocated disk/headroom limit'
   if elapsed>limit: item['abort']='wall-clock deadline'
   if item.get('abort'):
    assert os.getpgid(p.pid)==item['pgid']
    os.killpg(item['pgid'],signal.SIGTERM)
    try:p.wait(timeout=3)
    except subprocess.TimeoutExpired:os.killpg(item['pgid'],signal.SIGKILL);p.wait(timeout=3)
    break
   time.sleep(0.2)
  item['exitCode']=p.wait();item['durationSeconds']=time.monotonic()-started
  item['residualOwnedProcesses']=owned_rows(item['pgid'])
 for f in [out,err]: item[f.stem]={'path':str(f),'bytes':f.stat().st_size,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()}
 save()
 return item['exitCode']==0 and not item.get('abort') and not item['residualOwnedProcesses']

sdk=subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-path'],text=True).strip()
report['toolchain']=subprocess.check_output(['xcrun','swiftc','--version'],text=True).strip()
report['nativeProcessesBefore']=[line for line in process_rows() if any(s in line for s in ['/usr/bin/swiftc','/usr/bin/swift-frontend','/usr/bin/xcodebuild']) and 'python' not in line]
ok=run('typecheck',['/usr/bin/time','-l','xcrun','swiftc','-typecheck','-parse-as-library','-swift-version','6','-target','arm64-apple-macos26.0','-sdk',sdk,'-module-cache-path',str(cache),str(root/'source/Availability.swift')],60)
report['status']='PASS' if ok else 'FAIL'
report['after']={'root':sizes(root),'cache':sizes(cache),'freeBytes':shutil.disk_usage(root).free,'memoryFreePercent':memory(),'swap':swap()}
report['allocatedGrowthBytes']=report['after']['root']['allocated']-before['root']['allocated']+report['after']['cache']['allocated']-before['cache']['allocated']
report['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
save()
print(json.dumps({'status':report['status'],'path':str(path),'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'phases':report['phases'],'before':before,'after':report['after'],'allocatedGrowthBytes':report['allocatedGrowthBytes'],'stderr':(phase/'typecheck.stderr.log').read_text()}))
