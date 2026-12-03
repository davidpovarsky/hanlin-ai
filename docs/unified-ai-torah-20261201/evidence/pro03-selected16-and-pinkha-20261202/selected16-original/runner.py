from pathlib import Path
import os,sys,json,time,hashlib,datetime,subprocess,fcntl,signal,traceback,shutil,re,uuid
B=Path('/Users/m1/builds/hanlin-external-consumer-manifest-20261202')
RBASE=B/'profile16-a0d8f3b4ce55';S=RBASE/'source';E=RBASE/'evidence'
G='a0d8f3b4ce558a4b27412710d48b38dde8812753';TREE='9d9b3bc1cde493b20d1c629c6896090c493a4325'
DONOR=B/'source-9018d5dbee4b'
PRODUCTS=['HanlinAgentActivityCore','HanlinAgentActivityUI','HanlinAgentCore','HanlinApplication','HanlinChatCore','HanlinChatUI','HanlinExternalBridge','HanlinExternalBridgeUI','HanlinHostContracts','HanlinMiniAppsBridge','HanlinMiniAppsPicker','HanlinPersistenceAdapters','HanlinPlatformContracts','HanlinPresentationKit','HanlinScriptUI','HanlinTorahTools']
CAP=64*1024**2;SHARED=10*1024**3;PEER=4000*1024**2
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def free():
 s=os.statvfs('/System/Volumes/Data');return s.f_bavail*s.f_frsize
def allocated(p):
 return int(subprocess.check_output(['/usr/bin/du','-sk',str(p)],text=True).split()[0])*1024 if p.exists() else 0
def atomic(p,d):
 tmp=p.with_name(p.name+'.tmp');tmp.write_text(json.dumps(d,indent=2)+'\n');os.replace(tmp,p)
def save():atomic(E/'result.json',R)
E.mkdir()
R={'schema':'hanlin-original-selected16-profile-v1','owner':'/root/native_readiness','state':'PREFLIGHT','sourceSHA':G,'sourceTree':TREE,'scope':'Original default-profile public --products generator/check only. No installer/native-artifact preparation, resolution, target build, tests, simulator or signing. Full DEFAULT outputs protected.','selectedProducts':PRODUCTS,'startedAt':now(),'phases':[],'nativeStatus':'NOT_RUN'}
lease=None;lock=None;active=None;cacheBefore=allocated(B/'cache');initialOwn=allocated(RBASE)
key=hashlib.sha256(('pro03-selected16:'+str(RBASE)).encode()).hexdigest()[:24]
leasepath=Path('/Users/m1/.local/state/mac-storage/leases')/(key+'.json')
def growth():return allocated(RBASE)+max(0,allocated(B/'cache')-cacheBefore)
def verify(root,files,exclude=()):
 return [x['path'] for x in files if x['path'] not in exclude and (not (root/x['path']).is_file() or sha(root/x['path'])!=x['sha256'])]
def clause(text,name):
 m=re.search(r'\.(?:target|executableTarget|testTarget)\s*\(\s*name:\s*"'+re.escape(name)+r'"',text)
 if not m:raise AssertionError('Missing target '+name)
 start=m.start();i=text.index('(',start);depth=0;quoted=False;escape=False
 for j in range(i,len(text)):
  ch=text[j]
  if quoted:
   if escape:escape=False
   elif ch=='\\':escape=True
   elif ch=='"':quoted=False
   continue
  if ch=='"':quoted=True
  elif ch=='(':depth+=1
  elif ch==')':
   depth-=1
   if depth==0:return text[start:j+1]
 raise AssertionError('Unbalanced canonical target')
def phase(name,argv):
 global active
 path=E/(name+'.log');start=time.monotonic()
 with path.open('x') as f:
  f.write('ARGV '+json.dumps(argv)+'\n');f.flush()
  active=subprocess.Popen(argv,cwd=S,env=env,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
 row={'name':name,'argv':argv,'pid':active.pid,'pgid':active.pid,'startedAt':now(),'deadlineSeconds':180,'log':str(path)}
 R['phases'].append(row);R['activePhase']=name;lease['child_pid']=active.pid;atomic(leasepath,lease);save();print(json.dumps({'started':row}),flush=True)
 stopped=False;lastsize=start
 while active.poll() is None:
  reason=None
  if time.monotonic()-start>=180:reason='180-second phase deadline'
  elif free()<SHARED:reason='Original 10GiB shared margin'
  if time.monotonic()-lastsize>2:
   lastsize=time.monotonic()
   if growth()>CAP:reason='64MiB owned graph growth cap'
  if reason:
   stopped=True;row['terminationReason']=reason;os.killpg(active.pid,signal.SIGTERM)
   try:active.wait(timeout=5)
   except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);active.wait()
   break
  time.sleep(.2)
 row.update(exitCode=124 if stopped else active.returncode,seconds=round(time.monotonic()-start,3),finishedAt=now(),logBytes=path.stat().st_size,logSHA256=sha(path))
 R.pop('activePhase',None);lease.pop('child_pid',None);atomic(leasepath,lease);save();print(json.dumps({'finished':row}),flush=True)
 assert row['exitCode']==0,name+' failed'
 assert growth()<=CAP,'Owned graph cap exceeded'
 active=None
save()
try:
 lock=(B/'.manifest-source-cache.lock').open('r');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peer=Path('/Users/m1/builds/lorvex-rich-native-20261129/supervise-native-rich-ui-serial-triplet-first-retained-events-c76522e8-v2.py')
 assert sha(peer)=='84da4d6975ffbf4ae992e4157549877198cee38798a26457493b6344fef05a1a'
 ps=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,command='],text=True)
 rows={int(x.split(None,1)[0]):x for x in ps.splitlines() if x.strip()}
 native=[x for x in rows.values() if '/RuntimeRoot/' not in x and any(v in x for v in ('/usr/bin/xcodebuild','/usr/bin/swift-frontend','swiftpm-testing-helper')) and 'ssh -o' not in x and 'python3 -' not in x]
 unbudgeted=[x for x in native if not ('lorvex-rich-native-20261129' in x and 'test-without-building' in x)]
 peers=[]
 for p in leasepath.parent.glob('*.json'):
  if p==leasepath:continue
  try:d=json.loads(p.read_text())
  except:continue
  if d.get('state')=='running' and any(int(d.get(k) or 0) in rows for k in ('pid','child_pid')):peers.append({k:d.get(k) for k in ('workspace','pid','child_pid','profile','estimate_incremental_bytes')})
 assert not peers,'New live managed peer needs exact resource join'
 assert not unbudgeted,'New native peer is outside observed finite Lorvex phase'
 R['admission']={'at':now(),'freeBytes':free(),'ownGrowthCapBytes':CAP,'sharedMarginBytes':SHARED,'observedPeerWorkAllowanceBytes':PEER,'requiredTotalBytes':CAP+SHARED+PEER,'peerAllowanceBasis':'Entire original Lorvex4768MiB fresh-simulator threshold less its768MiB free floor; the larger shared10GiB floor is counted once. No deduction for its already allocated simulator.','peerSupervisorPath':str(peer),'peerSupervisorSHA256':sha(peer),'nativeProcesses':native,'liveManagedPeers':peers,'priorManifestCacheAllocatedBytes':cacheBefore}
 assert free()>CAP+SHARED+PEER,'Fresh selected16 graph phase does not fit'
 lease={'state':'running','pid':os.getpid(),'started':now(),'job_key':key,'workspace':str(RBASE),'workspace_lock_key':str(B/'.manifest-source-cache.lock'),'project':'hanlin-ai','profile':'original-selected16-application-v1-graph','estimate_incremental_bytes':CAP,'scope':R['scope']};atomic(leasepath,lease)
 print(json.dumps({'admission':R['admission']}),flush=True);save()
 gpy="""from pathlib import Path
import json,subprocess,hashlib
B=Path('/mnt/development/projects/evidence/hanlin-unified-program-20261202/manifest-9018d5dbee4b')
W='/mnt/development/projects/agent-workspaces/hanlin-unified-program-integration-20261202';G='a0d8f3b4ce558a4b27412710d48b38dde8812753'
m=json.loads((B/'source-inputs.json').read_text());x=json.loads((B/'source-inputs-project-closure.json').read_text())
files={e['path']:e for e in m['files']}
for e in x['additionalFiles']:files[e['path']]=e
paths=sorted(files)
def git(*a,input=None):return subprocess.run(['sudo','-n','-u','sentinelx','git','-C',W,*a],input=input,capture_output=True,check=True).stdout
tree=git('ls-tree','-r',G,'--',*paths).decode().splitlines();modes={}
for line in tree:
 before,p=line.split('\\t',1);mode,kind,blob=before.split();modes[p]=(mode,blob)
data=git('cat-file','--batch',input=''.join(G+':'+p+'\\n' for p in paths).encode());pos=0;records=[]
for p in paths:
 end=data.index(b'\\n',pos);head=data[pos:end].decode().split();size=int(head[2]);body=data[end+1:end+1+size];pos=end+2+size
 records.append({'path':p,'bytes':size,'sha256':hashlib.sha256(body).hexdigest(),'gitBlob':head[0],'mode':modes[p][0]})
m['files']=records;m['sourceSHA']=G;m['sourceTree']=git('rev-parse',G+'^{tree}').decode().strip();m['previousSourceSHA']='9018d5dbee4b91debd4665e694b3baf971819a5e'
m['profileScope']='Exact763 original generator inputs at current full-root source, before selected16 output generation'
m['selectedProfileExpectedOutputs']=['Package.swift','docs/agent-sdk/unified-package-manifest.json']
m['locks']={p:next(e['sha256'] for e in records if e['path']==p) for p in m['locks']}
m['parentGraphMetadataSHA256']=hashlib.sha256((B/'source-inputs.json').read_bytes()).hexdigest()
m['parentProjectClosureSHA256']=hashlib.sha256((B/'source-inputs-project-closure.json').read_bytes()).hexdigest()
print(json.dumps(m))
"""
 q=subprocess.run(['ssh','-o','BatchMode=yes','-o','ConnectTimeout=8','development-server','sudo','-n','python3','-'],input=gpy,text=True,capture_output=True,timeout=45)
 (E/'google-source-metadata.stderr.log').write_text(q.stderr)
 assert q.returncode==0,'Original Git input join failed: '+q.stderr[-500:]
 M=json.loads(q.stdout);assert len(M['files'])==763 and M['sourceSHA']==G and M['sourceTree']==TREE
 atomic(RBASE/'source-inputs.json',M)
 assert not verify(DONOR,M['files']),'Closed original full graph staging differs from frozen current Git'
 S.mkdir()
 for row in M['files']:
  src=DONOR/row['path'];dst=S/row['path'];dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
 assert not verify(S,M['files'])
 assert len(M['locks'])==10
 R['sourceMetadataSHA256']=sha(RBASE/'source-inputs.json');R['inputCount']=763;R['inputBytes']=sum(x['bytes'] for x in M['files']);R['locksBefore']=M['locks'];R['nativeRecipeInputs']=M['nativeRecipeInputs'];R['sourceVerifiedBefore']=True
 atomic(RBASE/'OWNER.json',{'owner':'/root/native_readiness','sourceSHA':G,'scope':R['scope']})
 (RBASE/'.storage-pin').write_text('Owned selected16 original public installer graph evidence/source; no automatic cleanup.\n')
 env=dict(os.environ);env['PATH']=str(B/'tooling')+os.pathsep+env.get('PATH','/usr/bin:/bin');env['CLANG_MODULE_CACHE_PATH']=str(B/'cache/clang');env['PYTHONDONTWRITEBYTECODE']='1';env.pop('TORAH_INSPECTOR_KIT_PATH',None)
 R['python']=sys.version;R['swiftDumpOnlyLauncherSHA256']=sha(B/'tooling/swift');R['generatorSHA256']=sha(S/'Scripts/SDK/generate_manifest.py')
 default=(S/'Package.swift').read_text();defaultClause=clause(default,'AI_Hanlin')
 R['fullDefaultOutputsBefore']={p:sha(DONOR/p) for p in M['expectedOutputs']}
 assert growth()<=CAP
 R['state']='RUNNING';save()
 phase('generate-selected16',[sys.executable,str(S/'Scripts/SDK/generate_manifest.py'),'--products',*PRODUCTS])
 phase('check-selected16',[sys.executable,str(S/'Scripts/SDK/generate_manifest.py'),'--check','--products',*PRODUCTS])
 receipt=json.loads((S/'docs/agent-sdk/unified-package-manifest.json').read_text())
 assert receipt['selectedProducts']==PRODUCTS and set(receipt['products'])==set(PRODUCTS) and len(receipt['products'])==16
 assert receipt['applicationModule']=='AI_Hanlin' and receipt['applicationSourceCount']==643 and receipt['localPackageEdgesRemaining']==0
 assert len(receipt['inputs'])==22 and not receipt.get('buildProfile')
 selected=(S/'Package.swift').read_text();selectedClause=clause(selected,'AI_Hanlin');assert selectedClause==defaultClause,'Full AI_Hanlin target changed'
 for p,h in receipt['inputs'].items():assert sha(S/p)==h,p
 outs=M['selectedProfileExpectedOutputs'];assert not verify(S,M['files'],outs)
 assert not verify(DONOR,M['files']),'Protected original DEFAULT staging changed'
 after={p:sha(S/p) for p in M['locks']};assert after==M['locks']
 R['locksAfter']=after;R['canonicalReceipt']=receipt;R['fullAIHanlinTargetClause']={'bytes':len(selectedClause.encode()),'sha256':hashlib.sha256(selectedClause.encode()).hexdigest(),'byteEqualToFullDefault':True}
 R['rootBinaryTargets']=[{'name':n,'type':k} for n,k in re.findall(r'\.binaryTarget\(\s*name:\s*"([^"]+)",\s*(path|url):',selected)]
 R['fullDefaultOutputsAfter']={p:sha(DONOR/p) for p in M['expectedOutputs']};assert R['fullDefaultOutputsAfter']==R['fullDefaultOutputsBefore']
 export=RBASE/'export';export.mkdir()
 R['outputs']=[]
 for rel in outs:
  p=S/rel;d=export/p.name;shutil.copy2(p,d);R['outputs'].append({'originalPath':rel,'exportName':d.name,'bytes':p.stat().st_size,'sha256':sha(p)})
 R['sourceVerifiedAfter']=True;R['state']='SELECTED16_ORIGINAL_GENERATOR_AND_CHECK_PASS'
except Exception as ex:
 R['state']='BLOCKED';R['error']=type(ex).__name__+': '+str(ex);(E/'failure.log').write_text(traceback.format_exc())
finally:
 if active is not None and active.poll() is None:
  os.killpg(active.pid,signal.SIGTERM)
  try:active.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);active.wait()
 R.pop('activePhase',None);R['finishedAt']=now();R['freeBytesAfter']=free();R['ownedGraphAllocationAndCacheGrowthBytes']=growth();R['cacheAllocatedBytesAfter']=allocated(B/'cache')
 if lease:
  lease.update(state='finished',finished=now(),exit_code=0 if R['state']=='SELECTED16_ORIGINAL_GENERATOR_AND_CHECK_PASS' else 1);lease.pop('child_pid',None);atomic(leasepath,lease)
 if lock:lock.close()
 save();print(json.dumps({'state':R['state'],'error':R.get('error'),'sourceSHA':G,'sourceInputs':R.get('inputCount'),'phases':[{k:p.get(k) for k in ('name','exitCode','seconds')} for p in R['phases']],'receipt':R.get('canonicalReceipt'),'growthBytes':R['ownedGraphAllocationAndCacheGrowthBytes'],'outputs':R.get('outputs')}),flush=True)
sys.exit(0 if R['state']=='SELECTED16_ORIGINAL_GENERATOR_AND_CHECK_PASS' else 1)
