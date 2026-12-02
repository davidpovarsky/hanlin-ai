from pathlib import Path
import os,sys,json,hashlib,subprocess,shutil,datetime,time,signal,fcntl,base64,importlib.util,traceback,stat
B=Path('/Users/m1/builds/hanlin-external-consumer-manifest-20261202')
RBASE=B/'profile-descriptions-a0d8f3b4ce55';P16=B/'profile16-a0d8f3b4ce55';S16=P16/'source'
P14=B/'profile14-a0d8f3b4ce55';S14=P14/'source';FULL=B/'source-9018d5dbee4b'
CAP=128*1024**2;SHARED=10*1024**3;G='a0d8f3b4ce558a4b27412710d48b38dde8812753'
PRODUCTS14=sorted(['HanlinAgentCore','HanlinApplication','HanlinChatCore','HanlinChatUI','HanlinExternalBridge','HanlinExternalBridgeUI','HanlinHostContracts','HanlinMiniAppsBridge','HanlinMiniAppsPicker','HanlinPlatformContracts','HanlinPresentationKit','HanlinRichUI','HanlinScriptUI','HanlinTorahTools'])
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def canonical(v):return json.dumps(v,sort_keys=True,separators=(',',':')).encode()
def free():
 s=os.statvfs('/System/Volumes/Data');return s.f_bavail*s.f_frsize
def allocated(p):
 return int(subprocess.check_output(['/usr/bin/du','-sk',str(p)],text=True).split()[0])*1024 if p.exists() else 0
def atom(p,v):
 t=p.with_name(p.name+'.tmp');t.write_text(json.dumps(v,indent=2)+'\n');os.replace(t,p)
R={'schema':'pro03.original-profile-description/1','state':'PREFLIGHT','startedAt':now(),'sourceSHA':G,'sourceTree':'9d9b3bc1cde493b20d1c629c6896090c493a4325','publicEquivalentRevision':'99cee455f07354153d12e5213e0be68b5bfc37ca','publicEquivalentTree':'72d1e61ebb884a468171e88eae4ccd8f37fb8e02','scope':'Original selected16 root dump only; original selected14 generator/check/root dump and pure installer/native-catalog projections. No install/resolver/artifact preparation/build/tests/simulator/signing.','phases':[]}
E=RBASE/'evidence-run03';E.mkdir(exist_ok=True)
def save():atom(E/'result.json',R)
cache0=allocated(B/'cache');s160=allocated(S16);lock=None;active=None;lease=None
key=hashlib.sha256((str(RBASE)+':attempt03').encode()).hexdigest()[:24];leasepath=Path('/Users/m1/.local/state/mac-storage/leases')/(key+'.json')
def growth():return allocated(RBASE)+allocated(P14)+max(0,allocated(B/'cache')-cache0)+max(0,allocated(S16)-s160)
ownedIdentities={}
def processes():
 raw=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,lstart=,command='],text=True)
 rows=[]
 for l in raw.splitlines():
  x=l.strip().split(None,8)
  if len(x)==9:rows.append({'pid':int(x[0]),'ppid':int(x[1]),'pgid':int(x[2]),'started':' '.join(x[3:8]),'command':x[8]})
 return rows
def owned_live(rows):
 bypid={x['pid']:x for x in rows};owned=set()
 if active and active.pid in bypid:owned.add(active.pid)
 for pid,v in ownedIdentities.items():
  if pid in bypid and bypid[pid]['started']==v['started']:owned.add(pid)
 changed=True
 while changed:
  changed=False
  for row in rows:
   if row['ppid'] in owned and row['pid'] not in owned:owned.add(row['pid']);changed=True
 for pid in owned:
  row=bypid[pid]
  if pid not in ownedIdentities:ownedIdentities[pid]=row;R.setdefault('observedOwnedProcessIdentities',[]).append(row)
 return owned
def stop_own():
 rows=processes();owned=owned_live(rows)
 for row in reversed(rows):
  if row['pid'] in owned:
   try:os.kill(row['pid'],signal.SIGTERM)
   except ProcessLookupError:pass
 until=time.monotonic()+5
 while time.monotonic()<until:
  if active:active.poll()
  rows=processes();live=owned_live(rows)
  if not live:break
  time.sleep(.2)
 rows=processes();live=owned_live(rows)
 for row in rows:
  if row['pid'] in live:
   try:os.kill(row['pid'],signal.SIGKILL)
   except ProcessLookupError:pass
 if active:
  try:active.wait(timeout=5)
  except subprocess.TimeoutExpired:raise RuntimeError('Owned root did not terminate after exact-identity signal')
def peer_growth(rows):
 bypid={x['pid']:x for x in rows};peers=[];total=0
 for p in leasepath.parent.glob('*.json'):
  if p==leasepath:continue
  try:v=json.loads(p.read_text())
  except:continue
  if v.get('state')=='finished':continue
  if v.get('pid') in bypid or v.get('state') in ['reserved','admitted']:
   n=int(v.get('remaining_growth_bytes',v.get('estimate_incremental_bytes',0)));total+=max(0,n);peers.append({'path':str(p),'data':v,'countedBytes':max(0,n)})
 return total,peers
def guard():
 rows=processes();owned=owned_live(rows)
 unknown=[x for x in rows if x['pid'] not in owned and '/RuntimeRoot/' not in x['command'] and any(k in x['command'] for k in ('/usr/bin/xcodebuild','/usr/bin/swift-frontend','swiftpm-testing-helper')) and 'ssh -o' not in x['command'] and 'python3 -' not in x['command']]
 peer,details=peer_growth(rows);g=growth();f=free()
 R['peakOwnedGrowthBytes']=max(R.get('peakOwnedGrowthBytes',0),g);R['minimumObservedFreeBytes']=min(R.get('minimumObservedFreeBytes',f),f)
 if unknown:raise RuntimeError('New unjoined native peer observed: '+json.dumps(unknown))
 if g>CAP:raise RuntimeError('Owned128MiB graph growth cap exceeded')
 if f<SHARED+peer:raise RuntimeError('Actual free below shared10GiB plus joined peer remaining')
 return {'at':now(),'freeBytes':f,'ownedGrowthBytes':g,'peerGrowthBytes':peer,'peers':details}
def phase(name,argv,cwd,env):
 global active
 guard();out=E/(name+'.stdout');err=E/(name+'.stderr');row={'name':name,'argv':argv,'cwd':str(cwd),'startedAt':now(),'deadlineSeconds':180,'stdout':str(out),'stderr':str(err)}
 start=time.monotonic()
 with out.open('xb') as fo,err.open('xb') as fe:
  active=subprocess.Popen(argv,cwd=cwd,env=env,stdout=fo,stderr=fe,start_new_session=True)
  row['pid']=active.pid;row['pgid']=active.pid;R['phases'].append(row);R['activePhase']=name;lease['child_pid']=active.pid;atom(leasepath,lease);save();print(json.dumps({'started':name,'pid':active.pid}),flush=True)
  try:
   while active.poll() is None:
    if time.monotonic()-start>180:raise RuntimeError('Owned phase180-second deadline exceeded')
    guard();time.sleep(.5)
  except Exception:
   stop_own()
   raise
  finally:
   row.update(exitCode=active.returncode,finishedAt=now(),seconds=round(time.monotonic()-start,3))
   lease.pop('child_pid',None);atom(leasepath,lease);R.pop('activePhase',None);active=None
 row.update(stdoutBytes=out.stat().st_size,stdoutSHA256=sha(out),stderrBytes=err.stat().st_size,stderrSHA256=sha(err));save()
 print(json.dumps({'finished':name,'exit':row['exitCode'],'seconds':row['seconds']}),flush=True)
 if row['exitCode']!=0:raise RuntimeError(name+' failed; exact raw stdout/stderr retained')
 return out
def load_module(name,p):
 spec=importlib.util.spec_from_file_location(name,p);m=importlib.util.module_from_spec(spec);sys.modules[name]=m;spec.loader.exec_module(m);return m
save()
try:
 assert os.getuid()==501 and sys.version_info>=(3,12)
 assert not P14.exists()
 lock=(B/'.manifest-source-cache.lock').open('r');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 assert sha(P16/'AUDIT.json')=='5993b0b24ce898c1914bffe4e31a7c663a12e02709038e1a8b4bf8cf9455bd33'
 assert sha(P16/'source-inputs-qualified.json')=='a9fbfe31c25332f9b5e6206f906b9167512134d443b9b57285d89137c52d3d45'
 M=json.loads((P16/'source-inputs-qualified.json').read_text());assert len(M['files'])==763 and len(M['locks'])==10
 old16=json.loads((S16/'docs/agent-sdk/unified-package-manifest.json').read_text())
 R['sourceProof']={'path':str(P16/'source-inputs-qualified.json'),'sha256':sha(P16/'source-inputs-qualified.json'),'count':763,'qualification':'Existing unchanged source proof reused; no repeated763-body Git join.'}
 targets=['Package.swift','docs/agent-sdk/unified-package-manifest.json']
 R['selected16OutputsBefore']={p:sha(S16/p) for p in targets}
 assert R['selected16OutputsBefore']=={'Package.swift':'c9c7e587d40e72059eef9d0ffd759b47186cd1f4a1ce4b516bd44e580bb38cf2','docs/agent-sdk/unified-package-manifest.json':'594d3444b9c624f359853a2096efe24e61e417875cb01e5ca44459f95681d891'}
 R['fullOutputsBefore']={p:sha(FULL/p) for p in targets+['AI_HLY.xcodeproj/project.pbxproj']}
 R['locks16Before']={p:sha(S16/p) for p in M['locks']};assert R['locks16Before']==M['locks']
 pre=guard();assert pre['freeBytes']>=CAP+SHARED+pre['peerGrowthBytes']
 R['admission']={**pre,'ownGrowthCapBytes':CAP,'sharedMarginBytes':SHARED,'requiredBeforeStartBytes':CAP+SHARED+pre['peerGrowthBytes'],'existingWorkspaceLock':str(B/'.manifest-source-cache.lock')}
 lease={'state':'running','pid':os.getpid(),'started':now(),'job_key':key,'workspace':str(RBASE),'workspace_lock_key':str(B/'.manifest-source-cache.lock'),'project':'hanlin-ai','profile':'original-root-descriptions16-14','estimate_incremental_bytes':CAP,'scope':R['scope']};atom(leasepath,lease)
 atom(RBASE/'OWNER.json',{'owner':'/root/native_readiness','sourceSHA':G,'scope':R['scope']});(RBASE/'.storage-pin').write_text('Owned original profile descriptions and source evidence; no automatic cleanup.\n')
 gpy="""import subprocess,base64,json,hashlib
from pathlib import Path
repo='/mnt/development/projects/agent-workspaces/hanlin-unified-program-integration-20261202';ref='a0d8f3b4ce558a4b27412710d48b38dde8812753'
out=[]
for name in ['Scripts/SDK/install.py','Scripts/SDK/native_artifacts.py','docs/native-artifacts.json']:
 q=subprocess.run(['sudo','-n','-u','sentinelx','git','-C',repo,'show',ref+':'+name],capture_output=True);assert q.returncode==0,q.stderr.decode()
 out.append({'path':name,'bytes':len(q.stdout),'sha256':hashlib.sha256(q.stdout).hexdigest(),'data':base64.b64encode(q.stdout).decode(),'sourceSHA':ref})
p=Path('/mnt/development/projects/evidence/hanlin-pro03-selected16-independent-20261202/source-a0d8f3b4ce55/INDEPENDENT-ACCEPTANCE.json')
b=p.read_bytes();assert hashlib.sha256(b).hexdigest()=='e104f66918198c5e7b864f979645d06a0f40be5dd511e9012b61c9aa5f53e687'
out.append({'path':'INDEPENDENT-ACCEPTANCE.json','bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'data':base64.b64encode(b).decode()})
print(json.dumps(out))
"""
 q=subprocess.run(['ssh','-o','BatchMode=yes','-o','ConnectTimeout=8','development-server','sudo','-n','python3','-'],input=gpy,text=True,capture_output=True,timeout=30);assert q.returncode==0,q.stderr
 helper=RBASE/'helper-source-run03';R['helperInputs']=[]
 expected={'Scripts/SDK/install.py':'a3d48015fe40ac67c3e375fbfdf0404cd77c83ae17fdb6e01f975d5c868b4463','Scripts/SDK/native_artifacts.py':'7aff0e079a3aa88bf68ff25323adae910fb15e43494754b4cf66caf412774334','docs/native-artifacts.json':'da5eaca19ca815eea02a232593d5ab2201864577fbf36dd1ae1617a37c3ad4cb'}
 for x in json.loads(q.stdout):
  data=base64.b64decode(x['data']);assert len(data)==x['bytes'] and hashlib.sha256(data).hexdigest()==x['sha256']
  if x['path'] in expected:assert x['sha256']==expected[x['path']]
  p=helper/x['path'];p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data);R['helperInputs'].append({k:v for k,v in x.items() if k!='data'})
 env=dict(os.environ);env['PATH']=str(B/'tooling')+os.pathsep+env.get('PATH','/usr/bin:/bin');env['CLANG_MODULE_CACHE_PATH']=str(B/'cache/clang');env['PYTHONDONTWRITEBYTECODE']='1';env.pop('TORAH_INSPECTOR_KIT_PATH',None)
 sys.dont_write_bytecode=True
 assert sha(B/'tooling/swift')=='ad14b57036e0e18087428e1fac3a525535d50a607dc9387191c2a3b8d5e274c6'
 R['environment']={'PATHPrefix':str(B/'tooling'),'CLANG_MODULE_CACHE_PATH':str(B/'cache/clang'),'PYTHONDONTWRITEBYTECODE':'1','TORAH_INSPECTOR_KIT_PATH':'absent','swiftDumpOnlyLauncherSHA256':sha(B/'tooling/swift'),'actualSwiftExecutable':'/usr/bin/swift','originalLauncherFlags':['package','--cache-path',str(B/'cache/swiftpm'),'--manifest-cache','local'],'python':sys.version}
 out16=phase('selected16-root-dump',['swift','package','--package-path',str(S16),'dump-package'],S16,env)
 description16=json.loads(out16.read_bytes())
 install=load_module('hanlin_original_install',helper/'Scripts/SDK/install.py');native=load_module('hanlin_original_native',helper/'Scripts/SDK/native_artifacts.py')
 catalog=native.load_catalog(helper/'docs/native-artifacts.json')
 def projection(label,root,description,raw,products):
  meta=json.loads((root/'docs/agent-sdk/unified-package-manifest.json').read_text())
  assert {p['name'] for p in description['products']}==set(products)
  assert len(description['targets'])==meta['targets'] and meta['applicationSourceCount']==643 and len(meta['inputs'])==22
  assert meta['inputs']==old16['inputs'] and meta['localPackageEdgesRemaining']==0
  sources=install.selected_source_paths(root,description);patterns=install.source_patterns(sources)
  binaries=[x for x in description['targets'] if x['type']=='binary'];managed=sorted(x['name'] for x in binaries if x['name'] in set(catalog['requiredTargets']))
  records=native.selected_records(catalog,managed,True)
  data={'profile':label,'actualStagingSourceSHA':G,'actualStagingSourceTree':R['sourceTree'],'qualifiedPublicRevision':R['publicEquivalentRevision'],'qualifiedPublicTree':R['publicEquivalentTree'],'publicEquivalenceReceiptSHA256':'e104f66918198c5e7b864f979645d06a0f40be5dd511e9012b61c9aa5f53e687','root':str(root),'rawDescription':{'path':str(raw),'bytes':raw.stat().st_size,'sha256':sha(raw)},'description':description,'descriptionCanonicalJSONSHA256':hashlib.sha256(canonical(description)).hexdigest(),'generatedOutputs':{p:{'bytes':(root/p).stat().st_size,'sha256':sha(root/p)} for p in targets},'metadata':meta,'targetCount':len(description['targets']),'sourcePaths':sources,'sparsePatterns':patterns,'binaryTargets':binaries,'binaryTargetNames':[x['name'] for x in binaries],'managedNativeTargets':managed,'nativeCatalogSHA256':sha(helper/'docs/native-artifacts.json'),'selectedNativeAndSupportRecords':records,'originalPureFunctions':['install.selected_source_paths(root,description)','install.source_patterns(paths)','native.load_catalog(catalogPath)','native.selected_records(catalog,managedTargets,True)'],'nativeInstallOrAcceptance':'NOT_RUN'}
  atom(E/(label+'-binding.json'),data)
  return {'bindingPath':str(E/(label+'-binding.json')),'bindingSHA256':sha(E/(label+'-binding.json')),'targetCount':len(description['targets']),'sourcePaths':len(sources),'patterns':len(patterns),'binaryTargets':len(binaries),'managedTargets':len(managed),'nativeRecords':len(records),'descriptionCanonicalJSONSHA256':data['descriptionCanonicalJSONSHA256']}
 R['selected16']=projection('selected16',S16,description16,out16,old16['selectedProducts']);save()
 P14.mkdir();(P14/'.storage-pin').write_text('Owned original selected14 profile source/outputs, exacta0d8 inputs; no automatic cleanup.\n');S14.mkdir()
 copied=[]
 for x in M['files']:
  rel=Path(x['path']);assert not rel.is_absolute() and '..' not in rel.parts
  src=FULL/rel;assert src.is_file() and not src.is_symlink() and src.stat().st_size==x['bytes'],str(src)
  dest=S14/rel;dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dest)
  copied.append({'path':x['path'],'bytes':src.stat().st_size,'sourceQualifiedSHA256':x['sha256'],'operation':'copy2 from previously qualified unchanged full staging; no repeated body/Git join'})
 atom(RBASE/'source-copy-qualified.json',{'sourceProof':R['sourceProof'],'sourceRoot':str(FULL),'destinationRoot':str(S14),'files':copied})
 R['locks14Before']={p:sha(S14/p) for p in M['locks']};assert R['locks14Before']==M['locks']
 assert sha(S14/'Scripts/SDK/generate_manifest.py')=='95dfa6dfad00e006649f2db6e966d785ae5f89377d5fc12ffd397df9ac68ba23'
 phase('generate-selected14',[sys.executable,str(S14/'Scripts/SDK/generate_manifest.py'),'--products',*PRODUCTS14],S14,env)
 phase('check-selected14',[sys.executable,str(S14/'Scripts/SDK/generate_manifest.py'),'--check','--products',*PRODUCTS14],S14,env)
 out14=phase('selected14-root-dump',['swift','package','--package-path',str(S14),'dump-package'],S14,env)
 description14=json.loads(out14.read_bytes());R['selected14']=projection('selected14',S14,description14,out14,PRODUCTS14)
 a16=next(t for t in description16['targets'] if t['name']=='AI_Hanlin');a14=next(t for t in description14['targets'] if t['name']=='AI_Hanlin')
 assert canonical(a16)==canonical(a14);R['AIHanlinTargetCanonicalSHA256']=hashlib.sha256(canonical(a16)).hexdigest();R['AIHanlinTargetEqualBetweenProfiles']=True
 R['selected16OutputsAfter']={p:sha(S16/p) for p in targets};assert R['selected16OutputsAfter']==R['selected16OutputsBefore']
 R['fullOutputsAfter']={p:sha(FULL/p) for p in targets+['AI_HLY.xcodeproj/project.pbxproj']};assert R['fullOutputsAfter']==R['fullOutputsBefore']
 R['locks16After']={p:sha(S16/p) for p in M['locks']};R['locks14After']={p:sha(S14/p) for p in M['locks']};assert R['locks16After']==R['locks14After']==M['locks']
 R['finalResourceCheck']=guard();R['state']='ORIGINAL_SELECTED16_DESCRIPTION_AND_SELECTED14_GRAPH_DESCRIPTION_PASS'
except Exception as e:
 R['state']='FAILED_OR_BLOCKED';R['error']=type(e).__name__+': '+str(e);(E/'failure.log').write_text(traceback.format_exc())
finally:
 R.pop('activePhase',None);R['finishedAt']=now();R['freeBytesAfter']=free();R['ownedGrowthBytesAfter']=growth()
 if lease:lease.update(state='finished',finished=now(),exit_code=0 if R['state']=='ORIGINAL_SELECTED16_DESCRIPTION_AND_SELECTED14_GRAPH_DESCRIPTION_PASS' else 1);lease.pop('child_pid',None);atom(leasepath,lease)
 if lock:lock.close()
 save();print(json.dumps({'state':R['state'],'error':R.get('error'),'selected16':R.get('selected16'),'selected14':R.get('selected14'),'ownedGrowthBytes':R['ownedGrowthBytesAfter'],'freeBytes':R['freeBytesAfter']}),flush=True)
sys.exit(0 if R['state']=='ORIGINAL_SELECTED16_DESCRIPTION_AND_SELECTED14_GRAPH_DESCRIPTION_PASS' else 1)
