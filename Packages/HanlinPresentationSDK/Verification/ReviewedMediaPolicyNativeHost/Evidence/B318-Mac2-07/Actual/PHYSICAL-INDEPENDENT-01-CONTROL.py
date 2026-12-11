import pathlib,json,hashlib,os,stat,subprocess,time,datetime,fcntl
R=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6');S=pathlib.Path('/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6');E=R/'original59-native-mac2-07'
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
assert sha(E/'RESULT.json')=='7c07122db3735e026e61ef4dffd25c01c693280123beb64965bef91ea9526d96'
result=json.loads((E/'RESULT.json').read_text());assert result['postflightIntegrityAndClosure'] and result['nativeStatus']=='NOT_RUN' and result['state']=='RESOURCE_ABORT'
selfclose=json.loads((E/'PHYSICAL-CLOSURE.json').read_text());assert selfclose['executedTestCaseStarts']==0 and selfclose['closed'] and not selfclose['errors']
dispatch=json.loads((E/'DISPATCH.json').read_text());pids={dispatch['runnerPID']};groups=set();nonprivate=[]
assert dispatch['runnerPID']==3449
def retain_group(pid,pgid,origin):
 assert type(pid)is int and pid>1 and type(pgid)is int
 if pgid>1:groups.add(pgid)
 elif pgid==1:nonprivate.append({'pid':pid,'reportedPGID':pgid,'origin':origin,'claimedOwnedGroup':False})
 else:raise AssertionError(('invalid recorded group',pid,pgid,origin))
retain_group(dispatch['runnerPID'],dispatch['actualProcessGroup'],'initial GUI dispatch')
origins=[]
for p in sorted(E.glob('PROCESS-*.json'))+[E/'RESOURCE-OBSERVER-DISPATCH.json']:
 v=json.loads(p.read_text());pids.add(v['pid']);retain_group(v['pid'],v['processGroup'],str(p));origins.append({'path':str(p),'sha256':sha(p)})
samplep=E/'resource-observer/SAMPLES.jsonl';samples=[json.loads(line)for line in samplep.read_text().splitlines()if line.strip()]
for sample in samples:
 owned=sample['owned']
 pids.update(owned.get('coveredPIDs',[]))
 for pg in owned.get('activePhaseGroups',[]):assert type(pg)is int and pg>1;groups.add(pg)
 for row in owned.get('processes',[]):
  pids.add(row['pid']);retain_group(row['pid'],row['pgid'],'accepted original owned sample')
observer_report=json.loads((E/'resource-observer/RESULT.json').read_text())
diagnostic_records=observer_report.get('snapshotMetadataTransitions',[])
diagnostic_pids=set()
diagnostic_groups=set()
for record in diagnostic_records:
 for role in ['census','detail','second']:
  row=record.get('publicMetadataFailure',{}).get(role)
  if isinstance(row,dict):
   diagnostic_pids.add(row['pid'])
   if row.get('ppid',0)>1:diagnostic_pids.add(row['ppid'])
   if row.get('pgid',0)>1:diagnostic_groups.add(row['pgid'])
pids.update(diagnostic_pids);groups.update(diagnostic_groups)
assert None not in pids and None not in groups and all(type(x)is int and x>1 for x in pids|groups)
checks=[]
for index in range(2):
 out=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,comm='],text=True,timeout=10)
 current=[]
 for line in out.splitlines():
  fields=line.split(None,3)
  if len(fields)==4 and (int(fields[0])in pids or int(fields[2])in groups):
   current.append({'pid':int(fields[0]),'ppid':int(fields[1]),'pgid':int(fields[2]),'executable':fields[3]})
 checks.append({'at':utc(),'remainingRecordedPIDOrPG':current})
 if index==0:time.sleep(1)
assert not any(c['remainingRecordedPIDOrPG']for c in checks),checks
locks=[]
lockpaths=[R/'operation.lock',S/'operation.lock',*[pathlib.Path('/Users/m1/.local/state/mac-storage/locks')/n for n in ['d31d589ce47bdf6e89138469.workspace.lock','35bc46f414164281a2585ee3.lock','384e31e70e439aa2cde56b91.packages.lock']]]
try:
 for p in lockpaths:
  assert p.is_file()and not p.is_symlink()
  f=p.open('r+');fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
 manifestp=R/'inputs/B318-NATIVE59-SOURCE.json'
 assert sha(manifestp)=='8ef220bc4ce8d0659a8eb2f3c44f44fb95728175b4a5df3e4ff42c096ab94865'
 manifest=json.loads(manifestp.read_text());changed=[]
 for item in manifest['files']:
  q=R/'source'/item['path']
  if not q.is_file()or sha(q)!=item['sha256']or ('100755'if q.stat().st_mode&0o111 else '100644')!=item['mode']or stat.S_IMODE(q.stat().st_mode)!=item['permissionMode']:changed.append(item['path'])
 assert not changed,changed
 productp=E/'PRODUCTS-FULL-BEFORE.json';product=json.loads(productp.read_text())
 candidates=[product]if isinstance(product,list)else[v for v in product.values()if isinstance(v,list)and v and all(isinstance(x,dict)and 'path'in x and 'kind'in x for x in v)]
 assert len(candidates)==1
 records=candidates[0];assert len(records)==267
 product_changes=[]
 for item in records:
  q=pathlib.Path(item['path'])
  if item['kind']=='file':
   if not q.is_file()or sha(q)!=item['sha256']or stat.S_IMODE(q.stat().st_mode)!=item['mode']:product_changes.append(item['path'])
  elif item['kind']=='symlink':
   if not q.is_symlink()or os.readlink(q)!=item['target']:product_changes.append(item['path'])
  else:raise AssertionError(item['kind'])
 app=pathlib.Path(os.path.commonpath([item['path']for item in records]));assert app.name.endswith('.app')and app.is_dir()
 current_paths={str(q)for q in app.rglob('*')if q.is_file()or q.is_symlink()}
 product_changes.extend(sorted(current_paths.symmetric_difference({x['path']for x in records})))
 assert not product_changes,product_changes
 descriptor=pathlib.Path('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3/Build/Products/HanlinReviewedMediaPolicyNativeHost_iphonesimulator27.0-arm64.xctestrun')
 assert sha(descriptor)=='294eec253be1b2b15d1e1e03067a88b94e024f2e25e4300821e7361d51d162fb'
 execution=descriptor.with_name('HanlinReviewedMediaPolicyNativeHost_Mac2_runtime24A434.xctestrun')
 assert sha(execution)=='a0f10bcae1bc02c0c30f54b0401bfac339be5d840b281e04acebf0e03260554a'
 lock=R/'native-original59/HanlinReviewedMediaPolicyNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
 assert sha(lock)=='1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108'
 owned=json.loads((E/'OWNED-SIMULATOR.json').read_text())
 devices=json.loads(subprocess.check_output(['/usr/bin/xcrun','simctl','list','devices','-j'],text=True,timeout=20))
 matches=[v for values in devices['devices'].values()for v in values if v['udid']==owned['uuid']]
 assert len(matches)==1 and matches[0]['state']=='Shutdown'
 report={'at':utc(),'closed':True,'resultSHA256':sha(E/'RESULT.json'),'originalSelfClosureSHA256':sha(E/'PHYSICAL-CLOSURE.json'),'recordedPIDs':sorted(pids),'recordedPGIDs':sorted(groups),'recordedPIDCount':len(pids),'recordedPGCount':len(groups),'ownershipSources':origins,'actualOwnedSampleCount':len(samples),'samplesSHA256':sha(samplep),'closureSamples':checks,'normalLocksCheckedExclusive':[str(p)for p in lockpaths],'normalLocksAvailable':True,'sourceFiles':len(manifest['files']),'sourceUnchanged':True,'appMembers':len(records),'appMembersUnchanged':True,'originalDescriptorSHA256':sha(descriptor),'lockSHA256':sha(lock),'ownedSimulator':{'uuid':owned['uuid'],'state':matches[0]['state'],'name':matches[0]['name']},'nativeCasesExecuted':0,'nativeStatus':'NOT_RUN','diagnosticPIDsCheckedWithoutInferringPriorOwnership':sorted(diagnostic_pids),'diagnosticGroupsCheckedWithoutSignalAuthority':sorted(diagnostic_groups),'executionDescriptorSHA256':sha(execution),'observedMetadataTransitionPIDs':sorted({x['publicMetadataFailure']['pid'] for x in diagnostic_records if x.get('publicMetadataFailure',{}).get('pid')}),'lastDiagnosticRecordDoesNotProveExclusiveCausality':True,'unownedInitialOrSharedGroups':nonprivate,'sharedPG1NeverClaimedOrSignalled':True,'failurePIDWasNotReclassifiedOrSignalled':True,'verifierSignals':0,'returnedGiB':{'physical':3.5,'NEW':3},'cleanupAlreadyPerformedByOriginalRunner':True}
 p=E/'PHYSICAL-INDEPENDENT-01.json';assert not p.exists();p.write_text(json.dumps(report,indent=2)+'\n')
 (E/'PHYSICAL-INDEPENDENT-01-CONTROL.py').write_bytes(pathlib.Path(__file__).read_bytes())
 print(json.dumps({'receiptPath':str(p),'receiptSHA256':sha(p),'at':report['at'],'closed':report['closed'],'recordedPIDCount':report['recordedPIDCount'],'recordedPGCount':report['recordedPGCount'],'actualOwnedSampleCount':report['actualOwnedSampleCount'],'normalLocksAvailable':True,'sourceFiles':report['sourceFiles'],'appMembers':report['appMembers'],'ownedSimulator':report['ownedSimulator'],'nativeCasesExecuted':0,'returnedGiB':report['returnedGiB']}))
finally:
 for f in reversed(locks):fcntl.flock(f,fcntl.LOCK_UN);f.close()
