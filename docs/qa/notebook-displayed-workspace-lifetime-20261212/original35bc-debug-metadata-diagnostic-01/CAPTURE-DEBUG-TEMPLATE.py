# One read-only Debug metadata capture, adapted from actual closed retirement01.
# Original9370 child custody and exactaa8f metadata collector remain unchanged.
# Source template only: current peer SHA must be bound by root before execution.
import pathlib,json,hashlib,os,time,signal,datetime,fcntl,subprocess,importlib.util,stat,sys,re
sys.dont_write_bytecode=True
R=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6')
S=pathlib.Path('/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6')
E=R/'original59-debug-metadata-diagnostic-01'
I=R/'original59-debug-metadata-diagnostic-01-inputs'
D=pathlib.Path('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3')
P=D/'Build/Products'
TARGETS=[P/'Debug']
HELPER=I/'original-9370-native-helper.py'
HELPER_SHA='9370af21f7bbac148251b9bc305e36c9846ea3e0ba1a201e56e4f061cf6167fa'
COLLECTOR=I/'original-metadata-contract-reader.py'
COLLECTOR_SHA='aa8fdf782bff43f51951d39bf5d23b57435e36639f21739e6c2e84109dcf0995'
PEER_EXPECTED_SHA='BIND_ACTUAL_CURRENT_PEER_SHA256'
INPUT_SHA='c715a11af6ae63c1a717e93948fe61457dffb110a820a36c99d2de1ec44e5aa1'
PLAN_SHA='7bf5701cbedd4c54e9583e114da54c871710f7270f5944c4826583b2cd75f49b'
PIN_SHA='1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108'
STATE=pathlib.Path('/Users/m1/caches/managed/sources/35bc46f414164281a2585ee3/workspace-state.json')
STATE_SHA='cbad29b7aae0b01e59d77b923a4c21c9d22c7645c76061dc622b2284a6a965df'
DESCRIPTOR=P/'HanlinReviewedMediaPolicyNativeHost_iphonesimulator27.0-arm64.xctestrun'
DESCRIPTOR_SHA='294eec253be1b2b15d1e1e03067a88b94e024f2e25e4300821e7361d51d162fb'
LEASE=pathlib.Path('/Users/m1/.local/state/mac-storage/leases/35bc46f414164281a2585ee3.json')
LOCKS=[R/'operation.lock',S/'operation.lock',
 pathlib.Path('/Users/m1/.local/state/mac-storage/locks/d31d589ce47bdf6e89138469.workspace.lock'),
 pathlib.Path('/Users/m1/.local/state/mac-storage/locks/35bc46f414164281a2585ee3.lock'),
 pathlib.Path('/Users/m1/.local/state/mac-storage/locks/384e31e70e439aa2cde56b91.packages.lock')]
assert sys.platform=='darwin' and os.getuid()==501 and os.uname().nodename=='109bcd84-6a7a-475f-9c53-0cf427912d04'
assert not E.exists()
if os.getsid(0)!=os.getpid():os.setsid()
assert os.getpgrp()==os.getpid()
E.mkdir();start=time.monotonic()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def save(name,value):(E/name).write_text(json.dumps(value,indent=2)+'\n')
def timeout(sig,frame):raise TimeoutError('Original Debug metadata read active90/whole120 upper bound')
signal.signal(signal.SIGALRM,timeout)
whole_deadline_epoch=float(os.environ['ORIGINAL_METADATA_WHOLE_DEADLINE'])
assert 0<whole_deadline_epoch-time.time()<=120
# The original90-active/120-whole values remain upper bounds. This small
# operation explicitly spends less active time to retain a usable independent
# closer interval. The actual interval is computed after control staging.
remaining_at_entry=whole_deadline_epoch-time.time()
assert remaining_at_entry>80,'Need actual60s closure reserve plus original20s owned-child cleanup reserve'
controller_deadline_epoch=min(time.time()+60,whole_deadline_epoch-60)
work_deadline_epoch=controller_deadline_epoch-20
assert work_deadline_epoch>time.time()
signal.alarm(max(1,int(work_deadline_epoch-time.time())))
result={'at':utc(),'status':'FAILED','controllerPID':os.getpid(),'privatePG':os.getpgrp(),
 'wholeDeadlineEpoch':whole_deadline_epoch,'ownRAMGiB':.25,'ownNEWBytes':32*1024**2,
 'activeSeconds':90,'wholeSeconds':120,'controllerUpperSeconds':60,'controllerDeadlineEpoch':controller_deadline_epoch,'workDeadlineEpoch':work_deadline_epoch,'originalOwnedChildCleanupReserveSeconds':20,'independentCloserReserveSeconds':60,'remainingAtControllerEntrySeconds':remaining_at_entry,'pathsChanged':[],'deletionInvoked':False,'retiredPaths':[],
 'normalLocks':[],'normalLockIdentities':[],'protectedInputReceipts':{},
 'rootAuthorization':'One read-only original collector snapshot of exact Debug tree; no retirement, product mutation, codesign or source-qualification rerun',
 'compilerInvoked':False,'GUIUsed':False,'current20CheckoutAcceptanceClaimed':False,'sourceQualificationInvoked':False,'codesignInvoked':False,'captureSucceeded':False}
locks=[];m=None;lease_before=None;raw_before=None;inputs={}
try:
 assert re.fullmatch(r'[0-9a-f]{64}',PEER_EXPECTED_SHA) and re.fullmatch(r'[0-9a-f]{64}',INPUT_SHA),'Unbound source template'
 assert sha(I/'INPUTS.json')==INPUT_SHA
 input_manifest=json.loads((I/'INPUTS.json').read_text())
 assert input_manifest['scope']=='Exact original59 Debug metadata diagnostic inputs'
 for name,row in input_manifest['files'].items():
  p=I/name;assert p.is_file() and not p.is_symlink() and p.parent==I
  assert p.stat().st_size==row['bytes'] and sha(p)==row['sha256'],p
  inputs[p]=row['sha256']
 inputs[I/'INPUTS.json']=INPUT_SHA
 inputs[I/'CURRENT-PEER-BINDING.json']=PEER_EXPECTED_SHA
 inputs.update({
  HELPER:HELPER_SHA,COLLECTOR:COLLECTOR_SHA,
  R/'original59-build-01/RESULT.json':'65728d77057e25a401727ad93ab38cbce40cd5b720a68abdd892178e2db454d6',
  R/'original59-build-01/PHYSICAL-CLOSURE.json':'91368bebd071548b9378e1d41d09f9e8222146b9af79e42c51005da37f33c8b8',
  R/'original59-build-01/MANAGED-PLAN.json':PLAN_SHA,
  R/'original59-checkout20-source-qualification-01/RESULT.json':'f9473ed28f7b9b7f7547c5638de902bab9d75cef40334383d5517af5b14aa251',
  R/'original59-checkout20-source-qualification-01/PHYSICAL-INDEPENDENT-01.json':'c3c715ed62246500f4899c9bf1ae1653dccaa6d4d807fbcf372b8d04161488fe',
  R/'original59-checkout20-source-qualification-01/SOURCE-qualification.json':'8305c6b2a98abf0d3eaf26f69c042769016e0d78f695076c47a8bd0ed264b76c',
  R/'original59-checkout20-source-qualification-01/KNOWN-CACHE-PRESENCE.json':'b75df08674cc4fd6561ee98591d2f796de1adcc2d4aec898252f082f85ad6ad7',
  STATE:STATE_SHA,DESCRIPTOR:DESCRIPTOR_SHA,
   R/'retire-original59-archived-products-01/RESULT.json':'84ae061afb24e485f9bf458459bc68b57819b1113ad1185edae800f0ac77101c',
   R/'retire-original59-archived-products-01/PHYSICAL-CLOSURE.json':'e063680ed0832e6ef68ed5c8edd4b39e25db7c6b2fbf2c25f28cc5a154eeb932'})
 for p,h in inputs.items():assert sha(p)==h,p
 result['protectedInputReceipts']={str(p):h for p,h in inputs.items()}
 peer=json.loads((I/'CURRENT-PEER-BINDING.json').read_text())
 assert peer['bound'] is True and peer['owner']=='agent-0e80c0871bea4a80bdf397acc3a9c03c'
 assert peer['createdAtUnix']<=time.time()<=peer['startByUnix']<=peer['createdAtUnix']+120
 assert peer['RAMGiB']>=0 and peer['NEWBytes']>=0 and peer['ownerDispositionReferences']
 spec=importlib.util.spec_from_file_location('original_native59_custody',HELPER)
 m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
 m.EV=E;m.PHASE='debug-metadata-diagnostic';m.ADMISSION={'swiftpmMirrorConfig':None}
 m.WHOLE_DEADLINE=time.monotonic()+max(0,controller_deadline_epoch-time.time())
 plan=json.loads((R/'original59-build-01/MANAGED-PLAN.json').read_text());m.PLAN=plan
 assert plan==json.loads((I/'ORIGINAL-MANAGED-PLAN.json').read_text())
 assert plan['workspace']==str(R) and plan['profile']==m.PROFILE and plan['project']=='HanlinPresentationSDK'
 assert plan['job_key']=='35bc46f414164281a2585ee3' and plan['package_key']=='384e31e70e439aa2cde56b91'
 assert pathlib.Path(plan['derived'])==D and plan['workspace_lock_key']=='d31d589ce47bdf6e89138469.workspace.lock'
 for p in LOCKS:
  assert p.is_file() and not p.is_symlink()
  fd=os.open(str(p),os.O_RDWR|os.O_NOFOLLOW);h=os.fdopen(fd,'r+')
  try:fcntl.flock(h,fcntl.LOCK_EX|fcntl.LOCK_NB)
  except BaseException:h.close();raise
  locks.append(h);st=os.fstat(h.fileno());assert p.stat().st_ino==st.st_ino and p.stat().st_dev==st.st_dev
  result['normalLocks'].append(str(p));result['normalLockIdentities'].append({'path':str(p),'device':st.st_dev,'inode':st.st_ino,'uid':st.st_uid,'gid':st.st_gid,'mode':stat.S_IMODE(st.st_mode)})
 roots=set()
 for owner in peer['joinedProcessRoots']:
  assert m.same_process(owner['identity'],m.process_identity(owner['identity']['pid'])),owner
  roots.add(owner['identity']['pid'])
 census=m.phase('admission-process-census',['/bin/ps','-axo','pid=,ppid=,pgid=,comm='],8)
 rows={}
 for line in census.splitlines():
  f=line.strip().split(None,3)
  if len(f)==4:
   pid,ppid,pgid=map(int,f[:3]);rows[pid]={'pid':pid,'ppid':ppid,'pgid':pgid,'executable':f[3]}
 unknown=[]
 for pid,row in rows.items():
  if pathlib.Path(row['executable']).name not in {'xcodebuild','swift-test','swift-frontend','clang','clang++','xctest','simctl'}:continue
  seen=set();current=pid
  while current in rows and current not in seen and current not in roots:seen.add(current);current=rows[current]['ppid']
  if current not in roots:unknown.append(row)
 assert not unknown,unknown
 pressure=m.phase('pressure',['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level'],3);assert pressure.strip()=='1'
 vm=m.phase('vm-stat',['/usr/bin/vm_stat'],3)
 page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
 values={x.group(1):int(x.group(2)) for x in re.finditer(r'^([^:]+):\s+(\d+)\.',vm,re.M)}
 ram=sum(values.get(k,0) for k in ['Pages free','Pages inactive','Pages speculative'])*page
 st=os.statvfs('/System/Volumes/Data');free=st.f_bavail*st.f_frsize
 disk_floor=max(5*1024**3,int((4+.5)*1024**3)+32*1024**2+peer['NEWBytes'])
 ram_floor=max(int(3.5*1024**3),int((2.5+.5+.25+peer['RAMGiB'])*1024**3))
 assert free>=disk_floor and ram>=ram_floor,(free,disk_floor,ram,ram_floor)
 result['freshReadAdmission']={'diskBytes':free,'availableRAMBytes':ram,'pressure':1,
  'diskFloorBytes':disk_floor,'RAMFloorBytes':ram_floor,'originalDiskFloorBytes':5*1024**3,
  'originalRAMFloorBytes':int(3.5*1024**3),'OSDiskGiB':4,'OSRAMGiB':2.5,'ordinaryDiskGiB':.5,
  'ordinaryRAMGiB':.5,'peer':peer,'unjoinedHeavyProcesses':unknown}
 result['entryQualified']=True;save('ENTRY.json',dict(result,at=utc(),phase='exact-original59-debug-metadata-read'))
 print(json.dumps({'event':'ENTRY','controllerPID':os.getpid(),'privatePG':os.getpgrp(),'at':utc(),'path':str(E)}),flush=True)
 assert LEASE.is_file() and not LEASE.is_symlink()
 lease_before=LEASE.read_bytes();lj=json.loads(lease_before)
 assert lj['state']=='finished' and pathlib.Path(lj['derived'])==D
 # No archived lease hash exists. Match any ownership fields actually present,
 # then retain this exact current finished lease; do not relabel the plan as a lease.
 for key in ('workspace','project','profile','job_key','package_key','sources','packages'):
  if key in lj:assert lj[key]==plan[key],(key,lj[key],plan[key])
 result['finishedLeaseSHA256']=hashlib.sha256(lease_before).hexdigest();result['finishedLease']=lj
 (E/'CURRENT-FINISHED-LEASE.json').write_bytes(lease_before)
 prior=json.loads((R/'retire-original59-archived-products-01/PHYSICAL-CLOSURE.json').read_text())
 assert prior['closed'] and not prior['retirementSucceeded'] and not prior['deletionInvoked']
 assert prior['resultSHA256']=='84ae061afb24e485f9bf458459bc68b57819b1113ad1185edae800f0ac77101c'
 assert len(m.pin_map(m.LOCK))==20 and sha(m.LOCK)==sha(m.INPUT/'APP20-Package.resolved')==PIN_SHA
 expected=json.loads((I/'NATIVE-EXPECTED-METADATA.json').read_text())
 assert expected['status']=='EXPECTED_NATIVE_COMPARISON_NOT_A_NATIVE_OBSERVATION' and expected['collectorSHA256']==COLLECTOR_SHA
 target=TARGETS[0]
 assert expected['trees'][0]['root']==str(target)
 assert D.resolve()==D and P.resolve()==P and not P.is_symlink()
 assert target.is_dir() and not target.is_symlink() and target.resolve()==target and target.parent==P
 before=target.lstat()
 identity_before=(before.st_dev,before.st_ino,before.st_mode,before.st_uid,before.st_gid,before.st_flags,before.st_size,before.st_mtime_ns,before.st_ctime_ns)
 result['targetIdentityBefore']=identity_before
 # The unchanged collector persists its complete native observation BEFORE any
 # comparison. A mismatch is diagnostic data; it never authorizes retirement.
 snapshot=E/'DEBUG-METADATA-SNAPSHOT.json'
 assert not snapshot.exists()
 m.phase('debug-full-metadata',['/opt/homebrew/bin/python3.12','-B',str(COLLECTOR),str(target),str(snapshot)],20)
 assert snapshot.is_file() and not snapshot.is_symlink()
 data=json.loads(snapshot.read_text())
 result['snapshotPath']=str(snapshot);result['snapshotSHA256']=sha(snapshot)
 assert data['root']==str(target) and isinstance(data['entries'],dict) and '.' in data['entries']
 assert isinstance(data['rootXattrs'],list) and data['xattrNamesSplitAtNUL'] is True
 result['capturedEntries']=len(data['entries'])
 wanted=expected['trees'][0];differences=[]
 for path in sorted(set(wanted['entries'])|set(data['entries'])):
  oldrow=wanted['entries'].get(path);newrow=data['entries'].get(path)
  if oldrow is None or newrow is None:
   differences.append({'path':path,'field':'entry','expected':oldrow,'actual':newrow})
  else:
   for key in sorted(set(oldrow)|set(newrow)):
    if key not in oldrow or key not in newrow or oldrow.get(key)!=newrow.get(key):
     differences.append({'path':path,'field':key,'expectedPresent':key in oldrow,'actualPresent':key in newrow,'expected':oldrow.get(key),'actual':newrow.get(key)})
 if data['rootXattrs']!=wanted['rootXattrs']:
  differences.append({'path':'.','field':'rootXattrs','expected':wanted['rootXattrs'],'actual':data['rootXattrs']})
 save('DEBUG-METADATA-DIFFERENCES.json',{'snapshotSHA256':sha(snapshot),'expectedSHA256':sha(I/'NATIVE-EXPECTED-METADATA.json'),'expectedEntries':3,'actualEntries':len(data['entries']),'differences':differences,'matchesExpectedConstraints':not differences,'nativeObservationOnly':True})
 result['differenceReceiptSHA256']=sha(E/'DEBUG-METADATA-DIFFERENCES.json')
 result['metadataMatchesExpectedConstraints']=not differences
 after=target.lstat()
 identity_after=(after.st_dev,after.st_ino,after.st_mode,after.st_uid,after.st_gid,after.st_flags,after.st_size,after.st_mtime_ns,after.st_ctime_ns)
 result['targetIdentityAfter']=identity_after
 assert identity_after==identity_before,'Debug root changed during read'
 assert LEASE.read_bytes()==lease_before and sha(STATE)==STATE_SHA and sha(DESCRIPTOR)==DESCRIPTOR_SHA
 assert sha(m.LOCK)==sha(m.INPUT/'APP20-Package.resolved')==PIN_SHA and len(m.pin_map(m.LOCK))==20
 for p,digest in inputs.items():assert sha(p)==digest,p
 result.update(status='DEBUG_METADATA_SNAPSHOT_CAPTURED',captureSucceeded=True,
  nativeMetadataSnapshotPersistedBeforeComparison=True,diagnosticOnly=True,
  sourceQualificationRepeated=False,codesignRepeated=False,
  priorPhysicalSHA256='e063680ed0832e6ef68ed5c8edd4b39e25db7c6b2fbf2c25f28cc5a154eeb932',
  sourceAcceptanceClaimed=False,productAcceptanceClaimed=False,
  pinsStateDescriptorLeaseAndBoundInputsUnchanged=True)
except BaseException as e:
 result['error']=repr(e)
finally:
 for h in reversed(locks):fcntl.flock(h,fcntl.LOCK_UN);h.close()
 signal.alarm(0)
 result['normalLocksReleased']=True
 result['originalPhases']=[] if m is None else m.PHASES
 result['endedAt']=utc();result['seconds']=time.monotonic()-start
 st=os.statvfs('/System/Volumes/Data');result['freeDiskBytes']=st.f_bavail*st.f_frsize
 result['targetsAfter']=[{'path':str(p),'exists':p.exists(),'symlink':p.is_symlink()} for p in TARGETS]
 save('RESULT.json',result)
print(json.dumps({'result':result,'resultSHA256':sha(E/'RESULT.json'),'path':str(E)}),flush=True)
raise SystemExit(0 if result['status']=='DEBUG_METADATA_SNAPSHOT_CAPTURED' else 1)
