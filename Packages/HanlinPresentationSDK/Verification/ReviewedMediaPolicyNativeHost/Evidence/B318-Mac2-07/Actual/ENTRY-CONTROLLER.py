import pathlib,hashlib,json,time
ENTRY_START_BY_UNIX=time.time()+120
ROOT_REVIEW_SHA="ab814995418c96d43d825475e6400028f918101e830f97178072e3cb3466499e"
HOST_OPERATIONAL_COMMIT="87c4ce714b87d46425c65f13b0a32a2488ea0fc2"
zpath=pathlib.Path("/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/source/build/HanlinSDKOriginalUnitAcceptance/run-app28-9fb07984-20261211-f0c3921f-1/PHYSICAL-TEST-CLOSURE-A01.json")
assert hashlib.sha256(zpath.read_bytes()).hexdigest()=="37debfb945fcd788d5906e57c6b42e0e1b1ffe966a34c700d754adf0df744b89"
zdata=json.loads(zpath.read_text())
assert zdata["allocationReturned"]["genuinePhysicalClosure"] and zdata["allocationReturned"]["noSuccessorAdmission"]
assert zdata["canonicalWorkspaceLockAvailable"] and zdata["observerWorkspaceLockReleased"]
assert len(zdata["samples"])==2 and all(not x["remainingPIDs"] and not x["remainingGroups"] for x in zdata["samples"])
assert zdata["ownedSimulatorShutdownEvidence"]["state"]==1
CURRENT_PEER_COORDINATION={"at":"2026-12-11T17:45:00Z","sameHostActiveHeavyScopes":[],"Mac1Alternative":"NOT_DISPATCHED","authenticHanlinOwnerMessage":"msg-5fe00ac5d15549a182b5f0d2c17a02bb","currentZPhysicalPath":str(zpath),"currentZPhysicalSHA256":"37debfb945fcd788d5906e57c6b42e0e1b1ffe966a34c700d754adf0df744b89","ZReturn":"Actual17:42:07.751-08.144, controller1693 plus44leaders/44groups absent twice;8NEW6RAM returned. No next Hanlin root build/native admitted. Owner explicitly hands this one finite original59 interval.","remainingKnownPeer":"H exact two-file read remains inside ordinary .5 allowance; no current PRO02/UI/root Mac2 job. Future Otz growth is not assumed zero; this same-script full process census refuses any actual compiler/native conflict.","crossHost":"Mac1 alternative native59 stays undispatched. AppKit5 only source stage exited17:43:33; no native/compiler there."}
import pathlib,os,json,hashlib,fcntl,shutil,subprocess,time,datetime,re
R=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6');S=pathlib.Path('/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6');D=pathlib.Path('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3');E=R/'original59-native-mac2-07'
def sha(p):
 h=hashlib.sha256()
 with pathlib.Path(p).open('rb')as f:
  while True:
   b=f.read(1024*1024)
   if not b:break
   h.update(b)
 return h.hexdigest()
assert E.is_dir() and not (E/'RUN.json').exists() and not (E/'DISPATCH.json').exists()
expected={'runner.py':'e6b5aec18b4ffeef59eec9dde5517f7256149fe8f2bb3a414f8046cb1a0a9235','owned_rss_observer.py':'51d12782a6f59b235b29a3cd3038f61afd3f7d37ec0661d8f45d7ee20386beb7','warm_snapshot_worker.py':'09ef9608be3bac6a4be731896d089d424d6d6eee2802a6fd7c5d6a43edb3c475'}
for n,h in expected.items():assert sha(E/n)==h,n
assert sha(E/'STAGING.json')=='e052bddcee0d6fa040bd763f02cfa4bd379150750c3ee34447696e11654359a1'
assert sha(E/'MAC2-CURRENT-INPUTS.json')=='842dc238bf138521e908a6be8057eb9ac40125e4043223a0bc8c97fcb3ec7f77'
assert sha(E/'SOURCE-BINDING.json')=='3625fbd72aedb6e141a57b9ab377ac519c5a7753ef73a61e584969a081636364'
review=E/'ROOT-REVIEW.json'
assert sha(review)=='ab814995418c96d43d825475e6400028f918101e830f97178072e3cb3466499e'
peer=pathlib.Path('/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/source/build/HanlinSDKOriginalUnitAcceptance/run-app28-a5e32d7d-20261211-f0c3921f-1/PHYSICAL-TEST-CLOSURE-A01.json')
assert sha(peer)=='571c4fd588b92f25ccd19563004fb80aca3ced799fa2fb78bc70c8f832b671bf'
peerdata=json.loads(peer.read_text())
assert peerdata['allocationReturned']['genuinePhysicalClosure'] and peerdata['allocationReturned']['noSuccessorAdmission'] and peerdata['canonicalWorkspaceLockAvailable'] and peerdata['observerWorkspaceLockReleased']
assert len(peerdata['samples'])==2 and all(not x['remainingPIDs'] and not x['remainingGroups'] for x in peerdata['samples'])
assert peerdata['ownedSimulatorShutdownEvidence']['state']==1
oldown=R/'original59-native-mac2-01/PHYSICAL-INDEPENDENT-01.json'
assert sha(oldown)=='102463a51b3e0f3fc7b7378d6232f832cb321aab32f6c7ccfb116d3d9eb0dc05'
olddata=json.loads(oldown.read_text());assert olddata['state']=='PHYSICALLY_CLOSED' and olddata['source761Unchanged'] and olddata['signedApp267MembersUnchanged'] and olddata['bothDescriptorsUnchanged']
assert len(olddata['samples'])==2 and all(all(v=='ABSENT'for v in x['pids'].values()) and all(v=='ABSENT'for v in x['groups'].values()) for x in olddata['samples'])
assert CURRENT_PEER_COORDINATION['sameHostActiveHeavyScopes']==[] and CURRENT_PEER_COORDINATION['Mac1Alternative']=='NOT_DISPATCHED'
assert time.time()<ENTRY_START_BY_UNIX
locks=[]
for p,m in [(R/'operation.lock',fcntl.LOCK_EX),(S/'operation.lock',fcntl.LOCK_SH),*[(pathlib.Path('/Users/m1/.local/state/mac-storage/locks')/n,fcntl.LOCK_EX)for n in ['d31d589ce47bdf6e89138469.workspace.lock','35bc46f414164281a2585ee3.lock','384e31e70e439aa2cde56b91.packages.lock']]]:
 assert p.is_file()and not p.is_symlink(),str(p)
 f=p.open('r+');fcntl.flock(f,m|fcntl.LOCK_NB);locks.append(f)
original=D/'Build/Products/HanlinReviewedMediaPolicyNativeHost_iphonesimulator27.0-arm64.xctestrun'
assert sha(original)=='294eec253be1b2b15d1e1e03067a88b94e024f2e25e4300821e7361d51d162fb'
assert sha(R/'original59-build-01/RESULT.json')=='65728d77057e25a401727ad93ab38cbce40cd5b720a68abdd892178e2db454d6'
assert sha(R/'inputs/B318-NATIVE59-SOURCE.json')=='8ef220bc4ce8d0659a8eb2f3c44f44fb95728175b4a5df3e4ff42c096ab94865'
for f in reversed(locks):fcntl.flock(f,fcntl.LOCK_UN);f.close()
report=subprocess.check_output(['/usr/bin/memory_pressure'],text=True,timeout=10);pct=int(re.search(r'System-wide memory free percentage:\s*(\d+)%',report).group(1))
physical=int(subprocess.check_output(['/usr/sbin/sysctl','-n','hw.memsize'],text=True,timeout=5));pressure=int(subprocess.check_output(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level'],text=True,timeout=5));free=shutil.disk_usage('/System/Volumes/Data').free
closedpids=set(peerdata['exactPIDIdentifiers'])|set(olddata['knownPIDs'])|set(zdata['exactPIDIdentifiers'])
closedgroups=set(peerdata['exactRecordedProcessGroups'])|set(olddata['knownGroups'])|set(zdata['exactRecordedProcessGroups'])
census=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,comm='],text=True,timeout=8);heavy=[];old_peer_rows=[]
for line in census.splitlines():
 fields=line.split(None,3)
 if len(fields)!=4:continue
 if pathlib.Path(fields[3]).name in ['xcodebuild','swift-test','swift-frontend','swiftc','clang','xctest']:heavy.append(line)
 if int(fields[0])in closedpids or int(fields[2])in closedgroups:old_peer_rows.append(line)
execution=original.with_name('HanlinReviewedMediaPolicyNativeHost_Mac2_runtime24A434.xctestrun')
assert sha(execution)=='a0f10bcae1bc02c0c30f54b0401bfac339be5d840b281e04acebf0e03260554a'
intake=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-transfer-5d1c1ec6/INTAKE.json');assert sha(intake)=='b687316f63e9904b52a04b9b730709ccaa0ed0f1f2cfcd8bf977a0053bde8b91'
admission={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'createdAtUnix':time.time(),'startByUnix':time.time()+120,'agent':'agent-be124d18093f4c47ba0bcb1781de807a','phase':'original59-native-mac2-07','sourceSHA':'b3184a0beeb9af105ab4f574cb175165d9bf9e92','runnerSHA256':expected['runner.py'],'buildResultSHA256':'65728d77057e25a401727ad93ab38cbce40cd5b720a68abdd892178e2db454d6','originalDescriptorSHA256':sha(original),'executionDescriptorSHA256':sha(execution),'descriptorRelocation':'Exactly the original approved single MainThreadChecker path; original294 retained and a0f exact, fresh strict Apple signature checked by original runner','originalMac2IntakeSHA256':sha(intake),'HanlinY32PhysicalReturnSHA256':sha(peer),'OwnPriorMac2PhysicalReturnSHA256':sha(oldown),'currentPhysicalVerification':'All recorded Y32 and prior own Mac2 PID/PG independently absent in this same-script complete census; authentic current full closures and current peer coordination consumed','actualPeer':CURRENT_PEER_COORDINATION,'ordinaryMetadataGiB':{'RAM':0.5,'NEW':0.5},'currentPeerEnvelopeGiB':{'RAM':0.5,'NEW':0.875},'ownPhysicalFootprintGiB':3.5,'ownNEWGiB':3,'OSGiB':{'RAM':2.5,'disk':2},'joinedRAMEntryGiB':6.5,'currentOriginalBindingReviewSHA256':sha(review),'currentSourceBindingSHA256':sha(E/'SOURCE-BINDING.json'),'rootCurrentAuthorization':'Original current07 Mac2 identity/helper bindinge6b5/8ac32 independently acceptedab814; helper51d127 from published267d and unchangedwarm09ef. No build, resolver, new SDK or large transfer; one host only/no automatic retry. Complete public proof for precisely remembered non-anchor absent children; original native tests/3s8s/caps and all live/reused/authority/edge guards unchanged.','helperSourceCommit':'267d4964f09ff34b075f9fe1cff831485924845e','helperEvidenceHead':'267d4964f09ff34b075f9fe1cff831485924845e','rootReviewSHA256':ROOT_REVIEW_SHA,'hostOperationalCommit':HOST_OPERATIONAL_COMMIT,'testSeconds':900,'caseSeconds':300,'observerMaxSeconds':1800,'freeBytes':free,'availableRAMBytes':physical*pct/100,'pressure':pressure,'unjoinedHeavy':heavy,'recordedClosedPeerStillLive':old_peer_rows,'desktopInput':'NONE; original UIKit windows in one new owned iPhone18Pro simulator','native':'NOT_RUN','Mac1Alternative':'NOT_DISPATCHED'}
assert not (E/'NATIVE-ADMISSION-01.json').exists()
(E/'NATIVE-ADMISSION-01.json').write_text(json.dumps(admission,indent=2)+'\n')
assert not heavy and not old_peer_rows,{'heavy':heavy,'closedPeerStillLive':old_peer_rows}
assert pressure<4 and admission['availableRAMBytes']>=6.5*1024**3 and free>8*1024**3,admission
assert sha(R/'control/submit_gui_job.py')=='14a1b02176d8cfeaab8f7cad00691ac52f6c89ff1a9c0334a29745b8780c95ca'
name='notebook-b318-original59-mac2-07'
cmd=['/usr/bin/python3',str(R/'control/submit_gui_job.py'),name,'/usr/bin/python3',str(E/'runner.py'),'original59-build-01']
old=subprocess.run(['/bin/launchctl','print','gui/501/com.notebook.qa.1e6.'+name],capture_output=True,text=True,timeout=5);assert old.returncode!=0,'Existing GUI job; do not duplicate'
assert time.time()<admission['startByUnix']
(E/'ENTRY-CONTROLLER.py').write_bytes(pathlib.Path(__file__).read_bytes())
q=subprocess.run(cmd,capture_output=True,text=True,timeout=12);assert q.returncode==0,q.stderr
label=q.stdout.strip();detail=subprocess.check_output(['/bin/launchctl','print','gui/501/'+label],text=True,timeout=8);match=re.search(r'\bpid = (\d+)',detail)
pid=int(match.group(1))if match else None
try:pgid=os.getpgid(pid)if pid else None
except ProcessLookupError:pgid=None
v={'state':'DISPATCHED_ORIGINAL59','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'label':label,'runnerPID':pid,'actualProcessGroup':pgid,'originalCommand':cmd,'admissionSHA256':sha(E/'NATIVE-ADMISSION-01.json'),'sourceSHA':admission['sourceSHA'],'originalRunnerSHA256':expected['runner.py'],'originalDescriptorSHA256':sha(original),'observerMaxSeconds':1800,'testSeconds':900,'caseSeconds':300,'freeBytesAtEntry':free,'availableRAMAtEntry':admission['availableRAMBytes'],'pressure':pressure,'physicalCeilingGiB':3.5,'currentPeerRAMGiB':0.5,'OSRAMGiB':2.5}
(E/'DISPATCH.json').write_text(json.dumps(v,indent=2)+'\n');print(json.dumps(v))
