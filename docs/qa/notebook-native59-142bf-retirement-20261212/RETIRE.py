import pathlib,subprocess,os,sys,json,time,hashlib,stat,fcntl,datetime,signal,importlib.util,re,traceback
assert sys.platform=='darwin' and os.getuid()==501
if os.getsid(0)!=os.getpid():os.setsid()
assert os.getpid()==os.getpgrp()==os.getsid(0)
started=time.monotonic()
def alarm(n,f):raise TimeoutError('Owned device retirement105s work bound')
signal.signal(signal.SIGALRM,alarm);signal.alarm(105)
R=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6');S=pathlib.Path('/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6');OLD=R/'original59-native-mac2-12';E=R/'retire-closed-native12-142bf-mac2-ui12ad-01';C=R/'retire-closed-native12-142bf-mac2-ui12ad-01-control'
U='142BF02B-1ADA-4414-A3DC-D6CC51BCDD49';UP='12C0AB56-D9C9-4EB8-9020-DFA0B95A60B3'
PEER = {'at': '2026-12-12T05:43:56.113255+00:00', 'startByEpoch': 1797054282.104, 'RAMGiB': 3, 'NEWGiB': 0.818359375, 'actualHeavyPIDs': [], 'actualAllocation': 'Authentic A31d finite exact cleanup interval. Conservative OTHER3GiB/878706688B includes old hreq,Mini metadata,prospective restore,Main195/physical and priorP2copy envelope; this is not an assertion that unentered workers are active. Main195 terminal0/physicalpending retained. Main149204 firstnextheavy; no native13/BFT/Archive.', 'receiptBindings': [{'path': '/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6/original59-native-mac2-12/PHYSICAL-INDEPENDENT-01.json', 'sha256': '2f33a016b8f25a6ded9a2dff69a110468ac7e7b520645844ab00b37e50fbc08b'}, {'path': '/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/evidence/native32-owned-simulator-retirement-20261211/20261211T233221712337Z/PHYSICAL-CLOSURE-A01.json', 'sha256': '33c3a416854f4c33b88b9f6d3f470851bb803980dd5d2bc57af6eab9551acac5'}, {'path': '/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/evidence/ui46-released-generated-subset-retirement-20261212/20261212T050601083672Z/PHYSICAL-CLOSURE-B01.json', 'sha256': '60de6809eedf2e70ca220b267d653fbade54d7bd3a4a3077f7e87c3d3b31b261'}], 'inboxEvidence': [{'id': 'msg-31d07854dc09458c886c764a32513e40', 'created_at': 1797054141, 'sender': 'agent-2ce29d90badc4a2c8c90b62fdf24379f', 'principal': 'sentinelx', 'target': 'agent:agent-12ad56289a0a4cf98defcf62e1a38c4e', 'project': 'Hanlin AI', 'kind': 'handoff', 'subject': 'Exact owned142BF retirement compatible; preserve original qualification and Main priority', 'body': 'Root explicitly confirms your one original exact142BF retirement after real appdata79 PASS/FULL97bf may proceed on its disjoint owned workspace when the already-authorized original source/custody/no-use/lease/holder gates pass. Coordination interval: entry by2026-12-12T05:44:42.104Z, original105work120whole,.25GiBRAM64MiBNEW/5EX unchanged; source/caller and actual fresh fit remain your original entry checks, never stale616599 preservation replay. Main latestsample05:39:42.104 free12872945664 available9792525434 pressure1; known OTHER upper3221225472RAM/878706688NEW conservatively covers oldhreq.25/4, Mini actualmetadata .125/1 untilFULL, P2possiblecopy .25/128 untilactualdisposition, prospectiveMini1/512(ungranted), Main195.25/6 and smallphysical reserve. Main195 actually finished0 at05:41:10, Bsolephysicalpending; canonical3821 is Mainexclusive, your original5EX must stay disjoint. Keep Main149204 next-heavy: this is exact closed-device cleanup only, no native13/BFT/Archive grant. Return actual source/config/job/terminal/FULL and measured free delta without forecastcredit. Original device/sensitive data/source/proofs preserved by your admitted lifecycle.', 'reference': 'msg-2022221beb90411db47f02218173b633', 'reply_to': None}], 'nextBoundary': 'PhysicalFULL of this exact142BF cleanup. No automatic successor.'}
assert datetime.datetime.now(datetime.timezone.utc).timestamp() <= PEER['startByEpoch']
assert not E.exists();E.mkdir()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def save(n,j):(E/n).write_text(json.dumps(j,indent=2)+'\n')
def meta(a,t=15):
 p=subprocess.run(a,capture_output=True,text=True,timeout=t)
 if p.returncode:raise RuntimeError({'command':a,'exit':p.returncode,'stderr':p.stderr[:1000]})
 return p.stdout.strip()
def free():s=os.statvfs('/System/Volumes/Data');return s.f_bavail*s.f_frsize
result={'at':utc(),'controllerPID':os.getpid(),'privatePG':os.getpgrp(),'status':'FAILED','ownRAMGiB':.25,'ownNEWBytes':64*1024**2,'wholeSeconds':120,'targetUUID':U,'deviceDeleted':False,'noProductBuildOrNative':True,'source':'b3184a0beeb9af105ab4f574cb175165d9bf9e92'}
handles=[]
try:
 mem=int(meta(['/usr/sbin/sysctl','-n','hw.memsize']));pressure=int(meta(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level']))
 pct=int(re.search(r'System-wide memory free percentage:\s*(\d+)%',meta(['/usr/bin/memory_pressure','-Q'])).group(1))
 heavy=[]
 for line in meta(['/bin/ps','-axo','pid=,ppid=,pgid=,comm=']).splitlines():
  x=line.strip().split(None,3)
  if len(x)==4 and pathlib.Path(x[3]).name in ['xcodebuild','swift-test','swift-frontend','swiftc','clang','xctest']:heavy.append(x)
 for binding in PEER['receiptBindings']:
  p=pathlib.Path(binding['path']);assert p.is_file() and sha(p)==binding['sha256'],binding
 assert sha(R/'original-api-profile-01/PHYSICAL-CLOSURE-01.json')=='fa7c85b3523c300a7a0a7e9e209072ee9ed57442cdd71d423c5857c20517861e'
 allowed=set(PEER.get('actualHeavyPIDs',[]));unjoined=[x for x in heavy if int(x[0]) not in allowed]
 admission={'at':utc(),'freeBytes':free(),'requiredDiskBytes':int((6+.5+.0625+PEER['NEWGiB'])*1024**3),'availableRAMBytes':mem*pct//100,'requiredRAMBytes':int((2.5+.5+.25+PEER['RAMGiB'])*1024**3),'pressure':pressure,'heavyProcesses':heavy,'unjoinedHeavy':unjoined,'own':{'RAMGiB':.25,'NEWGiB':.0625},'joinedPeer':PEER,'OS':{'RAMGiB':2.5,'diskGiB':6},'ordinary':{'RAMGiB':.5,'NEWGiB':.5},'noGUI':True}
 save('ADMISSION.json',admission);assert not unjoined and pressure<4 and admission['freeBytes']>=admission['requiredDiskBytes'] and admission['availableRAMBytes']>=admission['requiredRAMBytes'],admission
 result['enteredAt']=utc();save('ENTRY.json',result)
 locks=[R/'operation.lock',S/'operation.lock',*[pathlib.Path('/Users/m1/.local/state/mac-storage/locks')/n for n in ['d31d589ce47bdf6e89138469.workspace.lock','35bc46f414164281a2585ee3.lock','384e31e70e439aa2cde56b91.packages.lock']]]
 for p in locks:
  assert p.is_file() and not p.is_symlink();h=p.open('r+');fcntl.flock(h,fcntl.LOCK_EX|fcntl.LOCK_NB);handles.append(h)
 result['normalLocks']=[str(p)for p in locks]
 assert sha(OLD/'PHYSICAL-INDEPENDENT-01.json')=='2f33a016b8f25a6ded9a2dff69a110468ac7e7b520645844ab00b37e50fbc08b'
 closed=json.loads((OLD/'PHYSICAL-INDEPENDENT-01.json').read_text());assert closed['closed'] and closed['observedTestCaseStartLines']==74 and closed['nativeInvocationCount'] is None and closed['ownedSimulator']['uuid']==U
 assert sha(OLD/'OWNED-SIMULATOR.json')=='445716fe43cf0ba4273c21d8533e2e7320e472596a1e145b2c525ba36c6d26af'
 own=json.loads((OLD/'OWNED-SIMULATOR.json').read_text());assert own['uuid']==U and own['ownerAgent']=='agent-12ad56289a0a4cf98defcf62e1a38c4e' and own['conversation']=='conv-5d1c1ec613fe40c59493eafc1452cfdb' and own['createdByThisRun'] and own['sourceSHA']==result['source']
 assert sha(OLD/'RESULT-create-simulator.json')==own['creationReceiptSHA256']=='4d67e775dfaba9300096f5809bce37b9aa88c15f7359cc417df1ffdec51e34d8'
 assert sha(OLD/'RESULT.json')=='027f40ed906da10284c57efd444e7bdea8ddd02411f13c3d4b6381048a60e80c'
 manifestp=R/'inputs/B318-NATIVE59-SOURCE.json';assert sha(manifestp)=='8ef220bc4ce8d0659a8eb2f3c44f44fb95728175b4a5df3e4ff42c096ab94865';manifest=json.loads(manifestp.read_text())
 products=json.loads((OLD/'PRODUCTS-FULL-BEFORE.json').read_text())
 choices=[products]if isinstance(products,list)else[v for v in products.values()if isinstance(v,list)and v and all(isinstance(x,dict)and'path'in x and'kind'in x for x in v)]
 assert len(choices)==1;records=choices[0];assert len(records)==267
 descriptor=pathlib.Path('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3/Build/Products/HanlinReviewedMediaPolicyNativeHost_iphonesimulator27.0-arm64.xctestrun')
 lock=R/'native-original59/HanlinReviewedMediaPolicyNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
 def unchanged():
  bad=[]
  for row in manifest['files']:
   p=R/'source'/row['path']
   if not p.is_file()or sha(p)!=row['sha256']or stat.S_IMODE(p.stat().st_mode)!=row['permissionMode']:bad.append(row['path'])
  for row in records:
   p=pathlib.Path(row['path'])
   ok=(p.is_file()and sha(p)==row['sha256']and stat.S_IMODE(p.stat().st_mode)==row['mode'])if row['kind']=='file'else(p.is_symlink()and os.readlink(p)==row['target'])
   if not ok:bad.append(row['path'])
  assert not bad,bad
  assert sha(descriptor)=='294eec253be1b2b15d1e1e03067a88b94e024f2e25e4300821e7361d51d162fb'
  assert sha(lock)=='1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108'
  assert sha(descriptor.with_name('HanlinReviewedMediaPolicyNativeHost_Mac2_runtime24A434.xctestrun'))=='a0f10bcae1bc02c0c30f54b0401bfac339be5d840b281e04acebf0e03260554a'
 unchanged()
 def rawmap():
  return {str(p.relative_to(OLD)):{'sha256':sha(p),'bytes':p.stat().st_size,'mode':stat.S_IMODE(p.stat().st_mode)}for p in sorted(OLD.rglob('*'))if p.is_file()and not p.is_symlink()}
 rawbefore=rawmap()
 raw_manifest_path=C/'NATIVE12-RAW-MANIFEST.json';assert sha(raw_manifest_path)=='54091b339634a64296880a58bca0ec5d1557f8ec75668bf5d296792020ff4a43'
 raw_manifest=json.loads(raw_manifest_path.read_text());assert raw_manifest['root']==str(OLD) and raw_manifest['fileCount']==2302 and raw_manifest['sourceClosedFullSHA256']==sha(OLD/'PHYSICAL-INDEPENDENT-01.json')
 raw_expected={row['path']:{k:row[k]for k in ['sha256','bytes','mode']}for row in raw_manifest['files']}
 assert len(raw_expected)==2302 and all(rawbefore.get(k)==v for k,v in raw_expected.items()),'Original2302 archived raw inputs changed'
 recorded_pids=set(closed['recordedPIDs']);recorded_pgs=set(closed['recordedPGIDs'])
 assert len(recorded_pids)==514 and len(recorded_pgs)==509 and 1 not in recorded_pgs
 fresh_closed=[]
 for sample_number in range(2):
  rows=[x.split()for x in meta(['/bin/ps','-axo','pid=,pgid=']).splitlines()]
  matching=[{'pid':int(x[0]),'pgid':int(x[1])}for x in rows if len(x)==2 and(int(x[0])in recorded_pids or int(x[1])in recorded_pgs)]
  fresh_closed.append({'at':utc(),'remainingRecordedPIDOrPG':matching});assert not matching,matching
  if sample_number==0:time.sleep(.6)
 save('FRESH-NATIVE12-CLOSURE.json',{'at':utc(),'samples':fresh_closed,'recordedPIDCount':len(recorded_pids),'recordedPGCount':len(recorded_pgs),'signals':0})

 env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer')
 def devices():
  j=json.loads(subprocess.check_output(['/usr/bin/xcrun','simctl','list','devices','-j'],env=env,text=True,timeout=15))
  return [dict(row,runtime=rt)for rt,rows in j['devices'].items()for row in rows]
 inventory=devices();matching=[d for d in inventory if d['udid']==U];assert len(matching)==1;device=matching[0]
 assert device['state']=='Shutdown' and device['name']==own['name'] and device['runtime']==own['runtime'] and device['deviceTypeIdentifier']==own['deviceType']
 path=pathlib.Path('/Users/m1/Library/Developer/CoreSimulator/Devices')/U
 assert path.is_dir()and not path.is_symlink()and path.stat().st_uid==501 and path.resolve()==path
 foreign_full_path=pathlib.Path('/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/evidence/native32-owned-simulator-retirement-20261211/20261211T233221712337Z/PHYSICAL-CLOSURE-A01.json')
 foreign_full_sha='33c3a416854f4c33b88b9f6d3f470851bb803980dd5d2bc57af6eab9551acac5';assert sha(foreign_full_path)==foreign_full_sha
 foreign_full=json.loads(foreign_full_path.read_text())
 assert foreign_full['status']=='PASS_EXACT_OWNED_NATIVE32_SIMULATOR_RETIREMENT_PHYSICAL_CLOSURE' and foreign_full['allocationReturned']['genuinePhysicalClosure'] and foreign_full['canonicalWorkspaceLockAvailable'] and foreign_full['observerWorkspaceLockReleased']
 assert foreign_full['originalTerminal']['sha256']=='2928107bf91e1e6f5f79af17a4813907957b954f9467db9096a4d5c394e1f52b' and foreign_full['retiredOwnedSimulator']['UDID']==UP and foreign_full['retiredOwnedSimulator']['absent']
 assert len(foreign_full['samples'])==2 and all(not row['remainingPIDs']and not row['remainingGroups']for row in foreign_full['samples'])
 current=[d for d in inventory if d['udid']==UP];assert not current and not os.path.lexists(path.parent/UP)
 protected_foreign_state={'uuid':UP,'state':'RETIRED_BY_ORIGINAL_OWNER','physicalClosurePath':str(foreign_full_path),'physicalClosureSHA256':foreign_full_sha,'noForeignActionHere':True}
 spec=importlib.util.spec_from_file_location('original_uikit_custody',C/'run_uikit4.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);m.EV=E;m.PHASE='retire-owned-simulator'
 assert sha(m.__file__)=='6fd1f74ed5a78111368e8f1d8d15ebb58bf5f98a951faf5f4e1142b55c8a85ff'
 capture_manifest_path=C/'OWNED-CAPTURE-MANIFEST.json';capture_restore_path=C/'GCP-CAPTURE-RESTORE.json';capture_archive_path=C/'CAPTURES-PRESERVED.tar.gz'
 assert sha(capture_manifest_path)=='bc407e7d0064eec671a59226e5bb824b8547c692d7a21c9e225b0282f321aeff'
 assert sha(capture_restore_path)=='cd2a913a4fa5f5a6407bb352d8f72dc87a335247d2e9fa779365a92b240739ee'
 assert sha(capture_archive_path)=='137f0ec1881bd5d4511aeeb78bc6b4fd109c8b1d0ec5c2c814064da998c98562'
 capture_proof=json.loads(capture_manifest_path.read_text());restore_proof=json.loads(capture_restore_path.read_text())
 assert capture_proof['targetUUID']==U and capture_proof['bundleIdentifier']=='com.itorah.hanlin.reviewed-media-policy-native'
 assert capture_proof['originalAppInfoSHA256']=='4b63cf2a5816b0391490aeb957cb84a4b317759426022432faa2d780b7662252'
 app_info=pathlib.Path('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3/Build/Products/Debug-iphonesimulator/HanlinReviewedMediaPolicyNativeHost.app/Info.plist');assert sha(app_info)==capture_proof['originalAppInfoSHA256']
 import plistlib
 assert capture_proof['applicationContainerPresent']is True
 expected_container=path/'data/Containers/Data/Application/A973827F-35D1-4F52-824C-E412DC3D991C'
 assert capture_proof['container']==str(expected_container) and capture_proof['containerMetadataPath']==str(expected_container/'.com.apple.mobile_container_manager.metadata.plist')
 assert capture_proof['applicationDirectoryMetadataComplete'] and len(capture_proof['metadataRecords'])==capture_proof['applicationDirectoryCount']
 apps=path/'data/Containers/Data/Application';assert apps.is_dir()and not apps.is_symlink()and apps.resolve()==apps
 dirs=list(apps.iterdir());assert len(dirs)==capture_proof['applicationDirectoryCount'] and len(dirs)<=256
 current_metadata=[];matched=[]
 for container in dirs:
  assert container.is_dir()and not container.is_symlink()and container.resolve()==container
  mp=container/'.com.apple.mobile_container_manager.metadata.plist';assert mp.is_file()and not mp.is_symlink()and mp.stat().st_size<=65536
  before_metadata=mp.stat();data=mp.read_bytes();after_metadata=mp.stat()
  assert (before_metadata.st_dev,before_metadata.st_ino,before_metadata.st_size,before_metadata.st_mtime_ns)==(after_metadata.st_dev,after_metadata.st_ino,after_metadata.st_size,after_metadata.st_mtime_ns)
  parsed=plistlib.loads(data);assert isinstance(parsed.get('MCMMetadataIdentifier'),str)and parsed['MCMMetadataIdentifier']
  if parsed['MCMMetadataIdentifier']==capture_proof['bundleIdentifier']:matched.append(container)
  current_metadata.append({'containerName':container.name,'sha256':hashlib.sha256(data).hexdigest(),'bytes':len(data),'mode':stat.S_IMODE(before_metadata.st_mode),'uid':before_metadata.st_uid,'gid':before_metadata.st_gid,'device':before_metadata.st_dev,'inode':before_metadata.st_ino,'mtimeNs':before_metadata.st_mtime_ns})
 assert matched==[expected_container] and sorted(current_metadata,key=lambda row:row['containerName'])==capture_proof['metadataRecords']
 assert sha(expected_container/'.com.apple.mobile_container_manager.metadata.plist')==capture_proof['containerMetadataSHA256']
 assert capture_proof['captureDirectoryExisted']is True and len(capture_proof['captures'])==3
 expected_captures={'original-view-input.png':'874b74f222ec79b3da37f928b1c41ab03a30a76b13da5821a8e1c70f0dc95136','original-editor-input.png':'80ff98f86f60047be7e00a61c5df621e046ae23d64e1ba304a6be43200824399','original-react-bundled-image.png':'d051c4ee5fa67c7782e68bea521d7b37c23611c630f17e750616317049aaeb91'}
 assert {row['name']:row['sha256']for row in capture_proof['captures']}==expected_captures
 cap=expected_container/'tmp/HanlinMediaPolicyEvidence';assert cap.is_dir() and not cap.is_symlink()
 assert sorted(x.name for x in cap.iterdir())==sorted(expected_captures)
 for name,h in expected_captures.items():assert (cap/name).is_file() and not (cap/name).is_symlink() and sha(cap/name)==h
 def app_entry(p):
  st=p.lstat();row={'path':str(p.relative_to(expected_container)),'mode':stat.S_IMODE(st.st_mode),'uid':st.st_uid,'gid':st.st_gid,'device':st.st_dev,'inode':st.st_ino,'mtimeNs':st.st_mtime_ns}
  assert st.st_uid==501
  if stat.S_ISREG(st.st_mode):row.update(kind='file',bytes=st.st_size,sha256=sha(p))
  elif stat.S_ISDIR(st.st_mode):row.update(kind='directory')
  elif stat.S_ISLNK(st.st_mode):row.update(kind='symlink',target=os.readlink(p))
  else:raise AssertionError({'unsupportedOriginalAppDataKind':str(p)})
  after=p.lstat();assert (st.st_dev,st.st_ino,st.st_mode,st.st_uid,st.st_gid,st.st_size,st.st_mtime_ns)==(after.st_dev,after.st_ino,after.st_mode,after.st_uid,after.st_gid,after.st_size,after.st_mtime_ns)
  return row
 app_paths=[expected_container,*sorted(expected_container.rglob('*'))];assert len(app_paths)==79
 assert [app_entry(p)for p in app_paths]==capture_proof['allOriginalAppDataEntries']
 assert sum(row.get('bytes',0)for row in capture_proof['allOriginalAppDataEntries'])==capture_proof['appDataBytes']==2224020
 assert restore_proof['state']=='COMPLETE_ORIGINAL_APP_DATA_FRESH_RESTORED' and restore_proof['targetUUID']==U and restore_proof['container']==str(expected_container)
 assert restore_proof['captureCount']==3 and restore_proof['originalEntryCount']==79 and restore_proof['originalBytes']==2224020
 assert restore_proof['allOriginalNamesBytesHashesModesOwnersMtimeNsAndLinkTargetsFreshRestored'] and restore_proof['archiveSHA256']==sha(capture_archive_path) and restore_proof['manifestSHA256']==sha(capture_manifest_path)
 assert sha(path/'device.plist')=='2c7fabd7b078b270423977a416e34493fec52c2516b401a88cbcd084ee641690'
 save('ORIGINAL-TEST-CAPTURE-RETENTION.json',{'at':utc(),'originalAppContainerPresent':True,'completeOwnedDeviceApplicationMetadataCount':len(dirs),'originalCaptureDirectoryExisted':True,'captureCount':3,'completeOriginalAppEntries':79,'completeOriginalAppBytes':2224020,'originalAppInfoSHA256':sha(app_info),'preservationManifestSHA256':sha(capture_manifest_path),'GCPFreshRestoreSHA256':sha(capture_restore_path),'GCPArchiveSHA256':sha(capture_archive_path),'uniqueOriginalCapturesNotDiscarded':True,'allOriginalAppDataPreservedAndRechecked':True,'noBootAndNoForeignContainerContentsRead':True,'priorFailedMetadataReadRetained':True})
 holders=subprocess.run(['/usr/sbin/lsof','-nP','-F','pfn','+D',str(path)],capture_output=True,text=True,timeout=15)
 assert holders.returncode==1 and not holders.stdout.strip()and not holders.stderr.strip(),{'rc':holders.returncode,'out':holders.stdout[:3000],'err':holders.stderr[:2000]}
 size=int(meta(['/usr/bin/du','-sk',str(path)]).split()[0])
 before=free();save('BEFORE.json',{'at':utc(),'device':device,'deviceDirectory':str(path),'deviceInode':path.stat().st_ino,'deviceUID':path.stat().st_uid,'logicalDuKiB':size,'freeDiskBytes':before,'priorHanlin12C0RetirementPreserved':protected_foreign_state,'noOpenHandles':True,'ownerSHA256':sha(OLD/'OWNED-SIMULATOR.json'),'fullSHA256':sha(OLD/'PHYSICAL-INDEPENDENT-01.json'),'rawFiles':rawbefore,'sourceFiles':len(manifest['files']),'appMembers':len(records),'archive':{'rawArchivePathGCP': '/dev/shm/notebook-native12-closed-raw-5d1c1ec6/CLOSED-RAW.tar.gz', 'rawSHA256': '158d1d4c22c4ba6e931c1475db8321e21015fbb8127a96bff05d25725e84f85e', 'freshRestoreSHA256': '757d061b9d9fa5e81d5a84a2316aedfdde860f0081e155a2ada2a27120513b20', 'rawManifestSHA256': '54091b339634a64296880a58bca0ec5d1557f8ec75668bf5d296792020ff4a43', 'recheckedOnGCP': True, 'retainedOriginalFileCount': 2302, 'MacRawAlsoRetained': True, 'newEncryptedArchiveClaim': False},'onlyAuthorizedUUID':U})
 save('DELETE-INTENT.json',{'at':utc(),'command':['/usr/bin/xcrun','simctl','delete',U],'shutdownVerified':True,'noOpenHandles':True,'ownerReleased':True,'noFutureNative12DeviceClaim':True,'rootExplicitAuthorization':'Root0e80 explicitly authorizes ONLY own closed failed12 Shutdown142BF after FULL2f33/raw2302 archive158d/freshrestore757d, exact514PID509PG absence2x, source761/app267/descriptors294+a0f/20pins/currentfit. Positive completeA97379entries2,224,020B and3originalcaptures preserved in persistent GCParchive137f/freshrestorecd2a, exactallmetadata rechecked. Original state3 readerfailure651e remains; corrected dataread FULL97bf. Original exactsimctl run_owned/105work120whole/.25RAM64MiB retained. No native13 grant or automatic successor; no Products/compiler/source/cache/pin deletion; foreign12C0 original retirement preserved.'})
 assert time.monotonic()-started<40
 code,phase=m.run_owned(['/usr/bin/xcrun','simctl','delete',U],R,env,60,phase='simctl-delete-owned-142bf')
 result['deleteExitCode']=code;result['originalOwnedPhaseClosure']=phase;assert code==0
 result['deviceDeleted']=True;after=free()
 inventory_after=devices();assert not any(d['udid']==U for d in inventory_after)and not os.path.lexists(path)
 current_after=[d for d in inventory_after if d['udid']==UP];assert not current_after and not os.path.lexists(path.parent/UP)
 unchanged();assert rawmap()==rawbefore
 assert sha(foreign_full_path)==foreign_full_sha
 result.update(status='OWNED_SHUTDOWN_DEVICE_RETIRED',freeDiskBefore=before,freeDiskAfter=after,observedGlobalDeltaBytes=after-before,deltaIsExclusiveDeviceAttribution=False,logicalDuKiBBefore=size,exactUUIDAbsent=True,priorHanlin12C0RetirementPreserved=UP,sourceFilesUnchanged=len(manifest['files']),appMembersUnchanged=len(records),originalRawFilesUnchanged=len(rawbefore),noForeignDeviceOrProductDeletion=True,sourceAndDescriptorAndLockUnchanged=True)
except BaseException as ex:
 result['error']=repr(ex);(E/'EXCEPTION.txt').write_text(traceback.format_exc())
finally:
 for h in reversed(handles):fcntl.flock(h,fcntl.LOCK_UN);h.close()
 result['endedAt']=utc();result['seconds']=time.monotonic()-started;save('RESULT.json',result);signal.alarm(0);print(json.dumps({'result':result,'resultSHA256':sha(E/'RESULT.json')}),flush=True)
sys.exit(0 if result['status']=='OWNED_SHUTDOWN_DEVICE_RETIRED'else 1)
