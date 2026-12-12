# Independent physical return for one read-only Debug metadata capture.
# A successful capture does not imply metadata equality or retirement.
import pathlib,json,hashlib,os,fcntl,subprocess,time,datetime,importlib.util,sys,signal,stat
sys.dont_write_bytecode=True
R=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6')
S=pathlib.Path('/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6')
E=R/'original59-debug-metadata-diagnostic-01'
I=R/'original59-debug-metadata-diagnostic-01-inputs'
D=pathlib.Path('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3')
P=D/'Build/Products';TARGETS=[P/'Debug']
HELPER=I/'original-9370-native-helper.py'
HELPER_SHA='9370af21f7bbac148251b9bc305e36c9846ea3e0ba1a201e56e4f061cf6167fa'
COLLECTOR=I/'original-metadata-contract-reader.py'
COLLECTOR_SHA='aa8fdf782bff43f51951d39bf5d23b57435e36639f21739e6c2e84109dcf0995'
INPUT_SHA='c715a11af6ae63c1a717e93948fe61457dffb110a820a36c99d2de1ec44e5aa1'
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
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def timeout(sig,frame):raise TimeoutError('Original independent closure within remaining120s whole bound')
assert sys.platform=='darwin' and os.getuid()==501 and os.uname().nodename=='109bcd84-6a7a-475f-9c53-0cf427912d04'
assert len(sys.argv)==2 and not (E/'PHYSICAL-CLOSURE.json').exists()
assert sha(E/'RESULT.json')==sys.argv[1]
j=json.loads((E/'RESULT.json').read_text())
assert j['controllerPID']==j['privatePG'] and j['controllerPID']!=os.getpid()
assert j['pathsChanged']==[] and j['retiredPaths']==[] and j['deletionInvoked'] is False
deadline=float(os.environ['ORIGINAL_METADATA_WHOLE_DEADLINE'])
assert deadline==j['wholeDeadlineEpoch'] and deadline>time.time()
signal.signal(signal.SIGALRM,timeout);signal.alarm(max(1,min(60,int(deadline-time.time()))))
handles=[];samples=[];target_state=[];lease_unchanged=None;all_inputs_exact=False;snapshot_state=None
try:
 assert sha(HELPER)==HELPER_SHA and sha(COLLECTOR)==COLLECTOR_SHA and sha(I/'INPUTS.json')==INPUT_SHA
 im=json.loads((I/'INPUTS.json').read_text())
 for name,row in im['files'].items():
  p=I/name;assert p.parent==I and p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
 for p,h in j['protectedInputReceipts'].items():assert sha(p)==h,p
 all_inputs_exact=True
 expected_lock_rows={x['path']:x for x in j['normalLockIdentities']}
 for p in LOCKS:
  assert p.is_file() and not p.is_symlink()
  fd=os.open(str(p),os.O_RDWR|os.O_NOFOLLOW);h=os.fdopen(fd,'r+')
  try:fcntl.flock(h,fcntl.LOCK_EX|fcntl.LOCK_NB)
  except BaseException:h.close();raise
  handles.append(h);st=os.fstat(h.fileno());assert (st.st_dev,st.st_ino)==(p.stat().st_dev,p.stat().st_ino)
  if str(p) in expected_lock_rows:
   old=expected_lock_rows[str(p)]
   assert (st.st_dev,st.st_ino,st.st_uid,st.st_gid,stat.S_IMODE(st.st_mode))==(old['device'],old['inode'],old['uid'],old['gid'],old['mode'])
 spec=importlib.util.spec_from_file_location('original_native59_closure',HELPER)
 m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
 ce=E/'physical-read-01';ce.mkdir()
 m.EV=ce;m.PHASE='physical-read';m.ADMISSION={'swiftpmMirrorConfig':None}
 m.WHOLE_DEADLINE=time.monotonic()+max(0,deadline-time.time())
 # The original helper is unchanged; source qualification is not rerun.
 assert sha(m.LOCK)==sha(m.INPUT/'APP20-Package.resolved')==PIN_SHA and len(m.pin_map(m.LOCK))==20
 assert sha(STATE)==STATE_SHA and sha(DESCRIPTOR)==DESCRIPTOR_SHA
 assert LEASE.is_file() and not LEASE.is_symlink()
 lease=json.loads(LEASE.read_text());assert lease['state']=='finished' and pathlib.Path(lease['derived'])==D
 if j.get('finishedLeaseSHA256'):
  assert sha(LEASE)==j['finishedLeaseSHA256']==sha(E/'CURRENT-FINISHED-LEASE.json');lease_unchanged=True
 # Verify the saved observation without collecting the Products a second time.
 snapshot=E/'DEBUG-METADATA-SNAPSHOT.json'
 snapshot_state={'path':str(snapshot),'exists':snapshot.is_file(),'captureSucceeded':False}
 if snapshot.exists():
  assert not snapshot.is_symlink()
  snapshot_state.update(bytes=snapshot.stat().st_size,sha256=sha(snapshot))
 for p in TARGETS:
  assert not p.is_symlink()
  row={'path':str(p),'exists':p.exists(),'symlink':False,'mutatedByOperation':False}
  if p.exists():
   assert p.is_dir() and p.resolve()==p
   st=p.lstat();identity=(st.st_dev,st.st_ino,st.st_mode,st.st_uid,st.st_gid,st.st_flags,st.st_size,st.st_mtime_ns,st.st_ctime_ns)
   row['rootIdentity']=identity
   if j.get('targetIdentityAfter'):
    assert list(identity)==j['targetIdentityAfter']
  target_state.append(row)
 assert P.is_dir() and P.resolve()==P
 process_rows=[];unstarted_rows=[];pids={j['controllerPID']};groups={j['privatePG']}
 for directory,owner_pid in [(E,j['controllerPID']),(ce,os.getpid())]:
  process_files={f.name[len('PROCESS-'):-len('.json')]:f for f in directory.glob('PROCESS-*.json')}
  exit_files={f.name[len('OWNED-PHASE-EXIT-'):-len('.json')]:f for f in directory.glob('OWNED-PHASE-EXIT-*.json')}
  for phase_name in sorted(set(process_files)|set(exit_files)):
   assert phase_name in exit_files,('Missing original child exit receipt',phase_name)
   exit_file=exit_files[phase_name];end=json.loads(exit_file.read_text())
   assert end['phase']==phase_name
   process_file=process_files.get(phase_name)
   row=None if process_file is None else json.loads(process_file.read_text())
   if end['pid'] is None:
    assert row is None and end['identity'] is None and end['returncode'] is None and not end['childReaped'] and not end['ownedGroupClosed']
    unstarted_rows.append({'phase':phase_name,'exitReceipt':str(exit_file),'exitSHA256':sha(exit_file),'spawnedChild':False})
    continue
   pid=end['pid']
   assert isinstance(pid,int) and not isinstance(pid,bool) and pid>0
   # A started child may fail before PROCESS is written. It is never omitted:
   # the unchanged helper's EXIT must still carry a qualified private identity.
   # No identity or an unqualified group fails closed; it is not called harmless.
   identity=end['identity']
   assert isinstance(identity,dict) and identity['pid']==identity['pgid']==pid and identity['ppid']==owner_pid,('Unqualified started child',phase_name,pid)
   assert end['childReaped'] and end['ownedGroupClosed'] and end['ownedGroupStillExists'] is False and end['leaderIdentityAfter'] is None
   if row is not None:
    assert row['phase']==phase_name and row['identity']==identity and row['runnerPID']==owner_pid
   pids.add(pid);groups.add(identity['pgid'])
   process_rows.append({'phase':phase_name,'processReceipt':None if process_file is None else str(process_file),'processSHA256':None if process_file is None else sha(process_file),'exitReceipt':str(exit_file),'exitSHA256':sha(exit_file),'identity':identity,'exitOnlyStartedChild':row is None})
 for n in range(2):
  lines=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,comm='],text=True,timeout=8).splitlines();matched=[]
  for line in lines:
   f=line.strip().split(None,3)
   if len(f)==4 and (int(f[0]) in pids or int(f[2]) in groups):matched.append(f)
  samples.append({'at':utc(),'matched':matched});assert not matched,matched
  if n==0:time.sleep(1)
 succeeded=j['status']=='DEBUG_METADATA_SNAPSHOT_CAPTURED'
 if succeeded:
  assert j['captureSucceeded'] and not j['deletionInvoked'] and j['pathsChanged']==j['retiredPaths']==[]
  assert j['nativeMetadataSnapshotPersistedBeforeComparison'] and j['pinsStateDescriptorLeaseAndBoundInputsUnchanged'] and lease_unchanged
  assert j['snapshotPath']==str(snapshot) and snapshot_state['sha256']==j['snapshotSHA256']
  data=json.loads(snapshot.read_text())
  assert data['root']==str(TARGETS[0]) and len(data['entries'])==j['capturedEntries']
  difference=E/'DEBUG-METADATA-DIFFERENCES.json'
  assert sha(difference)==j['differenceReceiptSHA256']
  d=json.loads(difference.read_text())
  assert d['snapshotSHA256']==j['snapshotSHA256'] and d['matchesExpectedConstraints']==j['metadataMatchesExpectedConstraints']
  snapshot_state.update(captureSucceeded=True,entries=len(data['entries']),metadataMatchesExpectedConstraints=j['metadataMatchesExpectedConstraints'])
  assert all(row['exists'] for row in target_state)
finally:
 for h in reversed(handles):fcntl.flock(h,fcntl.LOCK_UN);h.close()
 signal.alarm(0)
st=os.statvfs('/System/Volumes/Data')
v={'at':utc(),'state':'PHYSICAL_FULL_RETURN','closed':True,'resultSHA256':sha(E/'RESULT.json'),
 'operationStatus':j['status'],'captureSucceeded':succeeded,'retirementSucceeded':False,'deletionInvoked':False,'snapshot':snapshot_state,
 'actualTargetStates':target_state,'recordedPIDs':sorted(pids),'recordedPrivatePGIDs':sorted(groups),
 'absenceSamples':samples,'originalOwnedPhaseReceipts':process_rows,'originalNoChildSpawnRefusals':unstarted_rows,'normalLocksFree':list(map(str,LOCKS)),
 'normalLocksReleased':True,'allNormalLocksAvailable':True,'sourceQualificationRepeated':False,'codesignRepeated':False,'sourceAcceptanceClaimed':False,
 'twentyPinsUnchanged':True,'current20CheckoutsValidated':False,'workspaceStateUnchanged':True,
 'currentFinishedLease':True,'leaseComparedWithEntryUnchanged':lease_unchanged,
 'priorFailedPhysicalSHA256':'e063680ed0832e6ef68ed5c8edd4b39e25db7c6b2fbf2c25f28cc5a154eeb932','allBoundInputsExact':all_inputs_exact,
 'descriptorPreservedAt':str(DESCRIPTOR),'descriptorSHA256':DESCRIPTOR_SHA,
 'noMac2OrOtherTreeMutationClaimed':True,'productMutationInvoked':False,
 'noExclusiveReclaimOrDuGainClaim':True,'futureAllocation':0,'nextPhaseAllocation':0,
 'returned':{'RAMGiB':.25,'NEWBytes':32*1024**2},'freeDiskBytes':st.f_bavail*st.f_frsize,
 'wholeDeadlineEpoch':deadline,'withinWholeDeadline':time.time()<=deadline,
 'custodyScope':'Independent absent read-controller/private groups plus all recorded unchanged-original-helper child groups. Capture success does not imply metadata equality, retirement, or product acceptance.'}
assert v['withinWholeDeadline']
(E/'PHYSICAL-CLOSURE.json').write_text(json.dumps(v,indent=2)+'\n')
print(json.dumps({'physical':v,'sha256':sha(E/'PHYSICAL-CLOSURE.json')}),flush=True)
