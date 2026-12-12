import pathlib,json,hashlib,os,stat,time,fcntl,subprocess,datetime
R=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6');E=R/'retire-closed-native12-142bf-mac2-ui12ad-01';OLD=R/'original59-native-mac2-12';U='142BF02B-1ADA-4414-A3DC-D6CC51BCDD49'
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
assert sha(E/'RESULT.json')=='dca03b104a996be9cc7ff281d1615deabe0557ac43aef9f6dec816a35a35d4a2'
j=json.loads((E/'RESULT.json').read_text());assert j['status']=='OWNED_SHUTDOWN_DEVICE_RETIRED' and j['deviceDeleted']
pids={j['controllerPID']};groups={j['privatePG']}
for p in E.glob('PROCESS-*.json'):
 row=json.loads(p.read_text());pids.add(row['identity']['pid']);groups.add(row['identity']['pgid'])
assert pids==groups=={31219, 31244}
samples=[]
for n in range(2):
 rows=[]
 for line in subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,comm='],text=True,timeout=10).splitlines():
  f=line.strip().split(None,3)
  if len(f)==4 and (int(f[0])in pids or int(f[2])in groups):rows.append(f)
 samples.append({'at':utc(),'remaining':rows});assert not rows,rows
 if n==0:time.sleep(1)
handles=[]
try:
 for p in j['normalLocks']:
  h=open(p,'r+');fcntl.flock(h,fcntl.LOCK_EX|fcntl.LOCK_NB);handles.append(h)
 before=json.loads((E/'BEFORE.json').read_text());assert {str(p.relative_to(OLD)):{'sha256':sha(p),'bytes':p.stat().st_size,'mode':stat.S_IMODE(p.stat().st_mode)}for p in sorted(OLD.rglob('*'))if p.is_file()and not p.is_symlink()}==before['rawFiles']
 mp=R/'inputs/B318-NATIVE59-SOURCE.json';assert sha(mp)=='8ef220bc4ce8d0659a8eb2f3c44f44fb95728175b4a5df3e4ff42c096ab94865'
 m=json.loads(mp.read_text())
 for row in m['files']:
  p=R/'source'/row['path'];assert p.is_file()and sha(p)==row['sha256']and stat.S_IMODE(p.stat().st_mode)==row['permissionMode']
 product=json.loads((OLD/'PRODUCTS-FULL-BEFORE.json').read_text())
 records=product if isinstance(product,list)else next(v for v in product.values()if isinstance(v,list)and v and all(isinstance(x,dict)and'path'in x and'kind'in x for x in v))
 assert len(records)==267
 for row in records:
  p=pathlib.Path(row['path'])
  assert (p.is_file()and sha(p)==row['sha256']and stat.S_IMODE(p.stat().st_mode)==row['mode'])if row['kind']=='file'else(p.is_symlink()and os.readlink(p)==row['target'])
 assert sha('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3/Build/Products/HanlinReviewedMediaPolicyNativeHost_iphonesimulator27.0-arm64.xctestrun')=='294eec253be1b2b15d1e1e03067a88b94e024f2e25e4300821e7361d51d162fb'
 assert sha(R/'native-original59/HanlinReviewedMediaPolicyNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved')=='1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108'
 env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer')
 inventory=json.loads(subprocess.check_output(['/usr/bin/xcrun','simctl','list','devices','-j'],env=env,text=True,timeout=15));rows=[d for values in inventory['devices'].values()for d in values]
 assert not any(d['udid']==U for d in rows)and not os.path.lexists(pathlib.Path('/Users/m1/Library/Developer/CoreSimulator/Devices')/U)
 foreign=pathlib.Path('/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/evidence/native32-owned-simulator-retirement-20261211/20261211T233221712337Z/PHYSICAL-CLOSURE-A01.json');assert sha(foreign)=='33c3a416854f4c33b88b9f6d3f470851bb803980dd5d2bc57af6eab9551acac5'
 assert not any(d['udid']=='12C0AB56-D9C9-4EB8-9020-DFA0B95A60B3'for d in rows)and not os.path.lexists('/Users/m1/Library/Developer/CoreSimulator/Devices/12C0AB56-D9C9-4EB8-9020-DFA0B95A60B3')
 assert sha('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3/Build/Products/HanlinReviewedMediaPolicyNativeHost_Mac2_runtime24A434.xctestrun')=='a0f10bcae1bc02c0c30f54b0401bfac339be5d840b281e04acebf0e03260554a'
 C=R/'retire-closed-native12-142bf-mac2-ui12ad-01-control'
 assert sha(C/'OWNED-CAPTURE-MANIFEST.json')=='bc407e7d0064eec671a59226e5bb824b8547c692d7a21c9e225b0282f321aeff'
 assert sha(C/'CAPTURES-PRESERVED.tar.gz')=='137f0ec1881bd5d4511aeeb78bc6b4fd109c8b1d0ec5c2c814064da998c98562'
 assert sha(C/'GCP-CAPTURE-RESTORE.json')=='cd2a913a4fa5f5a6407bb352d8f72dc87a335247d2e9fa779365a92b240739ee'
 assert sha(E/'ORIGINAL-TEST-CAPTURE-RETENTION.json')=='dc293be5472c7e6f81d898bcbe593679cd5bfee7b2666695066ff76dde6479d9'
 capture=json.loads((E/'ORIGINAL-TEST-CAPTURE-RETENTION.json').read_text());assert capture['captureCount']==3 and capture['originalCaptureDirectoryExisted']is True and capture['uniqueOriginalCapturesNotDiscarded'] and capture['originalAppContainerPresent']is True and capture['allOriginalAppDataPreservedAndRechecked'] and capture['completeOriginalAppEntries']==79 and capture['completeOriginalAppBytes']==2224020
finally:
 for h in reversed(handles):fcntl.flock(h,fcntl.LOCK_UN);h.close()
full={'at':utc(),'closed':True,'recordedPIDs':sorted(pids),'recordedPGs':sorted(groups),'samples':samples,'normalLocksFree':j['normalLocks'],'resultSHA256':sha(E/'RESULT.json'),'retiredUUID':U,'exactUUIDAndPathAbsent':True,'originalOwner12C0RetirementPreserved':True,'captureCount':3,'completeAppDataArchivedAndFreshRestoredBeforeDelete':True,'appDataOriginalEntries':79,'appDataOriginalBytes':2224020,'captureArchiveSHA256':'137f0ec1881bd5d4511aeeb78bc6b4fd109c8b1d0ec5c2c814064da998c98562','sourceFilesUnchanged':len(m['files']),'appMembersUnchanged':len(records),'originalRawFilesUnchanged':len(before['rawFiles']),'descriptorAnd20PinsUnchanged':True,'returned':{'RAMGiB':.25,'NEWBytes':64*1024**2},'noAutomaticSuccessor':True,'nativeCasesExecuted':0,'freeDiskBytes':os.statvfs('/System/Volumes/Data').f_bavail*os.statvfs('/System/Volumes/Data').f_frsize,'observedDeletionIntervalDeltaBytes':j['observedGlobalDeltaBytes'],'exclusiveDeltaAttribution':False}
p=E/'PHYSICAL-CLOSURE-01.json';assert not p.exists();p.write_text(json.dumps(full,indent=2)+'\n')
print(json.dumps({'physical':full,'physicalSHA256':sha(p)}))
