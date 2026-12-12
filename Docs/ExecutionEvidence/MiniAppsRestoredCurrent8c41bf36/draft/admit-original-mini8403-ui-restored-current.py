#!/opt/homebrew/opt/python@3.12/bin/python3.12
"""Fresh original MiniApps phase floors plus measured shared-resource admission."""
import os,sys
sys.dont_write_bytecode=True
from pathlib import Path
import json,hashlib,datetime,time,math,re,shutil,subprocess,runpy,argparse,stat
B=Path('/Users/m1/builds/hanlin-miniapps-release-8c41bf36');S=B/'source';CACHE=Path('/Users/m1/caches/managed/derived/2161a5230c399ca602d47aa6')
E=B/'evidence/mini8403-original-bft-ui12-procedure-source13'
SOURCE_PLAN=B/'evidence/mini8403-original-bft-ui12-plan-source03/PLAN.json'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
utc=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
parser=argparse.ArgumentParser();parser.add_argument('--phase',choices=['build-preflight','build-dispatch','runtime-preboot','runtime-postboot','products-custody'],required=True);parser.add_argument('--binding-sha',required=True);parser.add_argument('--coordination-sha');parser.add_argument('--products-manifest-sha');args=parser.parse_args()
assert os.getuid()==os.geteuid()==501 and sys.version_info>=(3,12)
assert sha(SOURCE_PLAN)=='798a5020203346d90f3bba88b66d49f2b45338d5a08af54674fb4ab2567e77fc';P=json.loads(SOURCE_PLAN.read_text());phase=args.phase
family='build'if phase.startswith('build-')else('products'if phase=='products-custody'else'runtime')
bindingPath=E/'ACTUAL-CATALOG-SOURCE.json'if family in {'build','products'}else B/'evidence/mini8403-restored-current-source01/ACTUAL-PHASE-BINDING.json'
assert sha(bindingPath)==args.binding_sha;binding=json.loads(bindingPath.read_text())
assert binding['sourcePlanSHA256']==sha(SOURCE_PLAN)
assert sha(E/'MANIFEST.json')==binding['procedureManifestSHA256']
procedure=json.loads((E/'MANIFEST.json').read_text())
for row in procedure['procedureFiles']:
 assert sha(E/row['file'])==row['sha256']
 if not row['runtimeExpansionRequired']:assert sha(B/row['installName'])==row['sha256']
SUCCESSOR_ROOT=B/'evidence/mini8403-restored-current-source01'
assert sha(SUCCESSOR_ROOT/'successor_packet.py')=='e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52'
sys.path.insert(0,str(SUCCESSOR_ROOT))
from successor_packet import load_packet,require_phase_binding
SUCCESSOR=load_packet(binding['restoredCurrentConsumerBindingSHA256'],'consumer','admission',time.monotonic()+30)
successorPlan=json.loads((B/'evidence/mini8403-original-ui12-restored-current-runtime01/plan.json').read_text())
require_phase_binding(SUCCESSOR,binding,successorPlan)
assert Path(__file__)==SUCCESSOR_ROOT/'admit-original-mini8403-ui-restored-current.py'
assert sha(__file__)==SUCCESSOR['files']['admit-original-mini8403-ui-restored-current.py']['sha256']
consumerRoot=B/'evidence/mini8403-ui17-fresh-custody-source07'
assert family=='runtime','This separate successor is restricted to original UI pre/postboot admission'
assert sha(consumerRoot/'MANIFEST.json')==binding['uiConsumerManifestSHA256']
consumer=json.loads((consumerRoot/'MANIFEST.json').read_text())
assert consumer['schema']=='HANLIN_MINI_UI17_FRESH_CUSTODY_SOURCE_V1' and consumer['source']==binding['source'] and consumer['tree']==binding['tree']
assert consumer['originalBFTManifestSHA256']==sha(E/'MANIFEST.json')
for row in consumer['files']:
 path=consumerRoot/row['file'];assert path.is_file() and not path.is_symlink() and path.stat().st_size==row['bytes'] and sha(path)==row['sha256']
assert sha(consumerRoot/'REVIEW.json')==binding['uiConsumerPeerSHA256']
consumerPeer=json.loads((consumerRoot/'REVIEW.json').read_text())
assert consumerPeer['status']=='SOURCE_PROCEDURE_PEER_PASS' and consumerPeer['source']==binding['source'] and consumerPeer['sourceManifestSHA256']==binding['uiConsumerManifestSHA256']
for key in ['runtimeTemplateSHA256','runtimeAdmissionSHA256','runtimeRecipeSHA256','productsManifestSHA256','productsPeerSHA256','closedBuildGuardSHA256','runtimeFixtureSHA256','productsGateGuardSHA256','productsVerificationManifestSHA256','productsVerificationPeerSHA256','freshCustodyAuthoritySHA256']:assert consumerPeer[key]==consumer[key]
assert binding['productsVerification']==consumer['productsVerification']
assert consumer['productsVerificationManifestSHA256']==consumer['productsVerification']['sourceManifest']['sha256']
assert consumer['productsVerificationPeerSHA256']==consumer['productsVerification']['sourcePeer']['sha256']
assert sha(consumerRoot/consumer['runtimeAdmissionInstallName'])==consumer['runtimeAdmissionSHA256']
assert consumerPeer['currentCacheAuthoritySHA256']==consumer['currentCacheAuthoritySHA256']==sha(consumerRoot/'current_cache_authority.py')=='a514986ebe6196bc9ee1fd7ad3e5490cfc5ec0c88e5c9b04ec6f7a20c7073913'
assert binding['currentPackageCacheAuthority']==consumer['currentPackageCacheAuthority']
assert binding['freshCustodyAuthority']==consumer['freshCustodyAuthority']
assert consumerPeer['freshCustodyAuthoritySHA256']==consumer['freshCustodyAuthoritySHA256']==binding['freshCustodyAuthority']['sha256']
sys.path.insert(0,str(consumerRoot));from current_cache_authority import authenticate_current_cache,require_current_cache
CURRENT_CACHE=None
productsRoot=B/'evidence/mini8403-products13-fresh-custody-source01'
assert sha(productsRoot/'MANIFEST.json')==consumer['productsManifestSHA256']==binding['postBuildConsumerManifestSHA256']
assert sha(productsRoot/'REVIEW.json')==consumer['productsPeerSHA256']==binding['postBuildConsumerPeerSHA256']
currentAuthorityRow=procedure['currentResources']
assert Path(currentAuthorityRow['path'])==E/'CURRENT-RESOURCES-BINDING.json'
assert sha(currentAuthorityRow['path'])==currentAuthorityRow['sha256']
currentAuthority=json.loads(Path(currentAuthorityRow['path']).read_text())
assert currentAuthority['status']=='ACTUAL_CLOSED_CREATOR06_RESOURCE_AUTHORITY'
assert currentAuthority['source']==binding['source'] and currentAuthority['sourcePlanSHA256']==sha(SOURCE_PLAN)
assert sha(E/'resources_authority.py')==procedure['resourcesAuthoritySHA256']=='78535a08cdfa9b30afe3c2e11d761c16a23eddeebb5c5a8aa8ffc201c8dd1707'
sys.path.insert(0,str(E));from resources_authority import authenticate_resources,read_bound,historical_resource_for_dependencies
RESOURCE=authenticate_resources(currentAuthority['creator'],currentAuthority['creator']['qualification']['sha256'],verify_current_physical=False)
read_bound(currentAuthority['creatorClosure'])
assert binding['resourcesQualificationSHA256']==currentAuthority['creator']['qualification']['sha256']
N=read_bound(currentAuthority['creator']['plan'])
R=read_bound(N['originalRecoveryPlan'])
K={'creator':currentAuthority['creator']}
assert R['source']==binding['source'] and R['sourcePlan']['sha256']==sha(SOURCE_PLAN)
PHASE=family
dependencyAuthorityRow=procedure['currentDependencies']
assert Path(dependencyAuthorityRow['path'])==E/'ACTUAL-DEPENDENCY-AUTHORITY.json'
DEPENDENCY_AUTHORITY=read_bound(dependencyAuthorityRow)
assert sha(E/'dependencies_authority.py')==procedure['dependenciesAuthoritySHA256']
from dependencies_authority import qualifications,authenticate_dependencies
HISTORICAL_RESOURCE=historical_resource_for_dependencies(currentAuthority['creator'],RESOURCE,DEPENDENCY_AUTHORITY)
DEPENDENCIES=qualifications(DEPENDENCY_AUTHORITY,HISTORICAL_RESOURCE)
assert binding['resolveQualificationSHA256']==DEPENDENCY_AUTHORITY['resolve']['qualification']['sha256']
assert binding['dependencyQualificationSHA256']==DEPENDENCY_AUTHORITY['a2ui']['qualification']['sha256']
if family=='runtime':
 templateRow=[x for x in procedure['procedureFiles']if x['runtimeExpansionRequired']];assert len(templateRow)==1
 assert sha(E/templateRow[0]['file'])==consumer['originalRuntimeTemplateSHA256']
 assert sha(consumerRoot/consumer['runtimeTemplate']['file'])==consumer['runtimeTemplateSHA256']
 expected=(SUCCESSOR_ROOT/'run-original-mini8403-ui-restored-current.template.py').read_text()
 replacements={**binding,'selfSHA256':sha(bindingPath)}
 for token,key in procedure['runtimeBindingFields'].items():expected=expected.replace(token,replacements[key])
 assert (B/'run-original-mini8403-ui-restored-current.py').read_text()==expected
coordinationPath=SUCCESSOR_ROOT/'RUNTIME-COORDINATION.json'
coordinationSHA=args.coordination_sha if family in {'build','products'}else binding['coordinationSHA256']
assert coordinationSHA and sha(coordinationPath)==coordinationSHA
coord=json.loads(coordinationPath.read_text())
assert coord['scope']=='EXACT_CURRENT_PHASE_RESOURCE_HANDOFF' and coord['gateDispatchAuthorized'] is True and coord['phase']==family and coord['source']==binding['source'] and coord['sourcePlanSHA256']==sha(SOURCE_PLAN)
assert coord['remainingFutureDiskBytes']>=0 and coord['remainingFutureRSSBytes']>=0 and coord['authorityReceiptBindings']
at=datetime.datetime.fromisoformat(coord['atUTC']);assert at.tzinfo is not None and 0<=(datetime.datetime.now(datetime.timezone.utc)-at).total_seconds()<=600
for row in coord['authorityReceiptBindings']:assert sha(row['path'])==row['sha256']
for required in [{'path':str(consumerRoot/'MANIFEST.json'),'sha256':binding['uiConsumerManifestSHA256']},{'path':str(consumerRoot/'REVIEW.json'),'sha256':binding['uiConsumerPeerSHA256']},{'path':str(productsRoot/'MANIFEST.json'),'sha256':binding['postBuildConsumerManifestSHA256']},{'path':str(productsRoot/'REVIEW.json'),'sha256':binding['postBuildConsumerPeerSHA256']},consumer['closedBuildAuthority'],consumer['closedBuildClosure'],binding['productsClosure'],consumer['productsVerification']['sourceManifest'],consumer['productsVerification']['sourcePeer'],binding['productsVerificationCoordination']]:
 assert any(row['path']==required['path'] and row['sha256']==required['sha256']for row in coord['authorityReceiptBindings'])
assert coord['restoredCurrentAuthority']==binding['restoredCurrentAuthority']==SUCCESSOR['grant']['restoredCurrentAuthority']
for required in [SUCCESSOR['grant'][key]for key in ('sourceManifest','sourcePeer','sourcePlan','restoredCurrentAuthority')]:
 assert sum(row['path']==required['path']and row['sha256']==required['sha256']for row in coord['authorityReceiptBindings'])==1
for required in procedure['mandatoryCoordinationBindings']+[binding['currentPackageCacheAuthority'],binding['freshCustodyAuthority']]:
 assert any(row['path']==required['path']and row['sha256']==required['sha256']for row in coord['authorityReceiptBindings'])
root=B/'evidence/mini8403-original-bft-runtime13'if family in {'build','products'}else B/'evidence/mini8403-original-ui12-restored-current-runtime01'
assert root.is_dir();ROOT_OUT=root/('admission-'+phase);OUT=ROOT_OUT;O=OUT;assert not ROOT_OUT.exists();ROOT_OUT.mkdir(mode=0o700)
observer=Path('/Users/m1/builds/hanlin-integration-release-7d404929/tools/launch-original-ui-e4147889-attempt03.py')
assert sha(observer)=='d29c6aa93e14cf8d523aa9caada77cc175639174367ab6ce830a61b4bfa7fba3'
reader=runpy.run_path(observer)
sys.path.insert(0,str(S/'Scripts/CI/SimulatorAcceptance'));from scaleway_release import capture_process
childEnv=os.environ.copy();childEnv['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';childEnv['GIT_OPTIONAL_LOCKS']='0'
safe=True;deadlineAll=time.monotonic()+165
state={'status':'MEASURING_ORIGINAL_NATIVE_PHASE','phase':phase,'source':binding['source'],'sourcePlanSHA256':sha(SOURCE_PLAN),'bindingSHA256':sha(bindingPath),'producerSHA256':sha(__file__),'procedureManifestSHA256':sha(E/'MANIFEST.json'),'coordinationSHA256':coordinationSHA,'startedAtUTC':utc(),'stages':[],'newBuildInvocations':0,'newTestInvocations':0,'fixedJobCountCeiling':None}
state['postBuildConsumerManifestSHA256']=binding['postBuildConsumerManifestSHA256'];state['postBuildConsumerPeerSHA256']=binding['postBuildConsumerPeerSHA256'];state['uiConsumerManifestSHA256']=binding['uiConsumerManifestSHA256'];state['uiConsumerPeerSHA256']=binding['uiConsumerPeerSHA256']
state['recreatedRoots']=RESOURCE['recreatedRoots'];state['historicalPackageCacheOwnership']=RESOURCE['packageCacheOwnership'];state['packageCacheOwnership']={'status':'CURRENT_CACHE_AUTHORITY_NOT_YET_AUTHENTICATED'};state['newResolveInvocations']=0
state['currentPackageCacheAuthority']=binding['currentPackageCacheAuthority'];state['currentCacheWitnesses']={}
state['freshCustodyAuthority']=binding['freshCustodyAuthority']
assert set(state['recreatedRoots'])=={'derived','sources'}
def save():(ROOT_OUT/'STATE.json').write_text(json.dumps(state,indent=2,sort_keys=True)+'\n')


def capture(args,label,limit):
 global safe
 assert all(not os.path.lexists(OUT/(label+suffix))for suffix in ['.process.json','.stdout.log','.stderr.log']),'Refuse duplicate capture label before any receipt overwrite'
 remaining=math.floor(deadlineAll-time.monotonic()-5);assert remaining>0,'Original finite producer budget exhausted'
 limit=min(limit,remaining)
 state['activeCommand']={'argv':args,'label':label,'startedAtUTC':utc(),'limitSeconds':limit};safe=False;save()
 try:
  r=capture_process(args,OUT,label,env=childEnv,timeout=limit)
  assert r['exit_code']==0 and not r['timed_out'] and r['termination']['owned_process_group_empty']
  return r
 finally:
  p=OUT/(label+'.process.json')
  if p.is_file():
   r=json.loads(p.read_text());safe=r.get('termination',{}).get('owned_process_group_empty') is True
   state['stages'].append({'label':label,'receipt':str(p),'sha256':sha(p),'exitCode':r['exit_code'],'group':r.get('owned_process_group'),'groupEmpty':safe,'timedOut':r['timed_out'],'stdoutSHA256':r['stdout_sha256'],'stderrSHA256':r['stderr_sha256']})
  else:
   safe=False
   state.setdefault('unsettledCaptures',[]).append({'label':label,'expectedReceipt':str(p),'reason':'Original capture returned or raised without a saved process receipt','closure':'UNKNOWN'})
  state.pop('activeCommand',None);save()


def cap(args,label,limit=30):
 r=capture(args,label,limit);return (OUT/r['stdout']).read_text().strip()


def pressure_observation():
 level=int(subprocess.check_output(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level'],text=True,timeout=10))
 swap=subprocess.check_output(['/usr/sbin/sysctl','vm.swapusage'],text=True,timeout=10)
 vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=10)
 used=re.search(r'used\s*=\s*([0-9.]+)([KMGT]?)',swap);page=re.search(r'page size of\s+(\d+)\s+bytes',vm)
 incoming=re.search(r'^Swapins:\s*(\d+)\.',vm,re.M);outgoing=re.search(r'^Swapouts:\s*(\d+)\.',vm,re.M)
 assert used and page and incoming and outgoing,{'swap':swap,'vmStat':vm}
 assert level in {1,2,4},'Unclassified native dispatch pressure level'
 return {'atUTC':utc(),'monotonic':time.monotonic(),'dispatchPressureLevel':level,'pressureName':{1:'normal',2:'warning',4:'critical'}[level],'swapUsageRaw':swap,'swapUsedBytes':round(float(used.group(1))*1024**({'':0,'K':1,'M':2,'G':3,'T':4}[used.group(2)])),'pageSize':int(page.group(1)),'swapinsPages':int(incoming.group(1)),'swapoutsPages':int(outgoing.group(1)),'vmStatRaw':vm}


def relative_executable(row,argv,deadline):
 import errno,stat
 assert argv and not Path(argv[0]).is_absolute() and Path(argv[0]).name==row.get('comm')
 identityKeys=('pid','uid','ruid','pgid','start_tvsec','start_tvusec','comm')
 def stable_identity():
  current=reader['process_table']().get(row['pid'])
  assert current is not None and all(row.get(k)==current.get(k) for k in identityKeys),{'processIdentityDrift':row,'current':current}
  assert reader['native_processes']().arguments(current,deadline)==argv,'Actual arguments changed during executable observation'
  return {k:current.get(k) for k in identityKeys}
 def observe(index):
  seconds=min(15,int(deadline-time.monotonic()));assert seconds>=1,'No bounded observation budget remains'
  label='relative-executable-'+str(row['pid'])+'-'+str(index)
  raw=cap(['/usr/sbin/lsof','-nP','-a','-p',str(row['pid']),'-d','cwd,txt','-F0pcftnDi'],label,seconds)
  pids=[];commands=[];records=[];record=None
  for value in raw.split('\0'):
   value=value.lstrip('\n')
   if not value:continue
   key,text=value[0],value[1:]
   if key=='p':pids.append(text)
   elif key=='c':commands.append(text)
   elif key=='f':
    record={'descriptor':text};records.append(record)
   elif key in {'t','D','i','n'}:
    assert record is not None and key not in record,'Ambiguous lsof object field'
    record[key]=text
  assert pids==[str(row['pid'])] and commands==[row['comm']],{'lsofIdentity':pids,'commands':commands}
  cwd=[x for x in records if x['descriptor']=='cwd']
  matches=[x for x in records if x['descriptor']=='txt' and Path(x.get('n','')).name==row['comm']]
  assert len(cwd)==len(matches)==1,{'ambiguousCWD':cwd,'ambiguousExecutable':matches}
  objects=[]
  for item,kind in [(cwd[0],'DIR'),(matches[0],'REG')]:
   assert item.get('t')==kind and Path(item.get('n','')).is_absolute() and set(item)=={'descriptor','t','D','i','n'},item
   device=int(item['D'],0);inode=int(item['i']);assert device>0 and inode>0
   proof={'path':item['n'],'kind':kind,'device':device,'inode':inode}
   try:
    info=os.stat(item['n'])
   except OSError as error:
    assert error.errno==errno.ENOENT,{'unresolvedPathError':repr(error),'path':item['n']}
    proof['pathStatus']='ENOENT_KERNEL_OBJECT_RETAINED'
   else:
    assert info.st_dev==device and info.st_ino==inode and (stat.S_ISDIR(info.st_mode) if kind=='DIR' else stat.S_ISREG(info.st_mode)),{'pathDoesNotMatchKernelObject':proof,'stat':list(info)}
    proof['pathStatus']='EXISTING_PATH_MATCHES_KERNEL_OBJECT'
   objects.append(proof)
  cwdPath,executable=objects[0]['path'],objects[1]['path']
  assert '/' in argv[0] and os.path.normpath(os.path.join(cwdPath,argv[0]))==executable,{'relativeArgv':argv[0],'cwd':cwdPath,'executable':executable}
  assert not any(str(S) in x or '/2161a5230c399ca602d47aa6' in x or str(Path(P['roots']['packages'])) in x for x in [cwdPath,executable]),'Resolved source/cache overlap'
  return {'objects':objects,'identity':stable_identity(),'lsofReceipt':str(O/(label+'.process.json'))}
 first=observe(1);second=observe(2)
 assert first['objects']==second['objects'] and first['identity']==second['identity'],'Kernel mapping or path state changed during observation'
 return {'executable':second['objects'][1]['path'],'cwd':second['objects'][0]['path'],'beforeIdentity':{k:row.get(k) for k in identityKeys},'afterIdentity':second['identity'],'argvRepeatedUnchanged':True,'kernelObjectObservations':[first,second],'unlinkedPathDoesNotMeanProcessExited':True}


def writer_observation():
 table=reader['process_table']();control=table.get(os.getpid());assert control and control['uid']==control['ruid']==501
 nativeNames={'xcodebuild','swift','swiftc','swift-driver','swift-frontend','clang','clang++','ld','ld-classic','lldb'}
 scriptNames={'node','npm','ruby','pod','git','python','python3','python3.12','Python','bash','sh','tar'}
 observed=[];closed=[];deadline=time.monotonic()+reader['NATIVE_PROCESS_BUDGET']
 for row in table.values():
  if row['pid']==os.getpid() or row.get('native_status')==5:continue
  missing=row.get('executable_status')!='NATIVE_PATH';related=row.get('uid')==501 or row.get('ruid')==501
  name=Path(row.get('executable','')).name
  native=name in nativeNames or row.get('comm') in nativeNames
  script=related and (name in scriptNames or row.get('comm') in scriptNames)
  if not native and not script and not(missing and related):continue
  argv=reader['native_processes']().arguments(row,deadline)
  if argv is None:closed.append(row);continue
  item={**row,'argv':argv}
  if missing:
   assert argv and Path(argv[0]).name==row.get('comm'),{'unclassifiedLiveProcess':item}
   if not Path(argv[0]).is_absolute():item['relativeExecutableObservation']=relative_executable(row,argv,deadline)
  assert not any(path in a for a in argv for path in [str(S),str(CACHE),'/2161a5230c399ca602d47aa6',str(Path(P['roots']['packages']))]),{'overlappingWriter':item}
  observed.append(item)
 count=sum(row.get('ruid')==501 for row in table.values())
 maximum=int(subprocess.check_output(['/usr/sbin/sysctl','-n','kern.maxprocperuid'],text=True,timeout=10));reserve=max(128,maximum//10)
 # Actual owner directive: process counts and spare margins are diagnostic observations only.
 return {'positiveControl':control,'observed':observed,'closedDuringRead':closed,'uid501Count':count,'maxProcesses':maximum,'processReserve':reserve,'jobCountCeiling':None}


def resource_sample():
 result=pressure_observation()
 text=subprocess.check_output(['/usr/bin/memory_pressure','-Q'],text=True,timeout=20)
 m=re.search(r'System-wide memory free percentage:\s*(\d+)%',text);assert m,text
 physical=int(subprocess.check_output(['/usr/sbin/sysctl','-n','hw.memsize'],text=True,timeout=10))
 result.update(freeBytes=shutil.disk_usage(B).free,memoryFreePercent=int(m.group(1)),memoryAvailableEstimateBytes=physical*int(m.group(1))//100,memoryPressureRaw=text)
 return result


def verified_record(row):
 p=Path(row['path']);assert sha(p)==row['sha256'];return json.loads(p.read_text())

def physical_identity(path):
 info=Path(path).lstat()
 return {'device':info.st_dev,'inode':info.st_ino,'mode':info.st_mode,'uid':info.st_uid,'gid':info.st_gid}

def original_missing_roots_guard():
 for key in ['derived','sources']:
  path=Path(P['roots'][key]);parent=path.parent
  assert not parent.is_symlink() and parent.resolve(strict=True)==parent
  assert physical_identity(parent)==R['parents'][key]['identity']
  own=state['recreatedRoots'].get(key)
  if own is None:
   assert not os.path.lexists(path),{'refuseExistingUnownedRecoveryRoot':str(path)}
  else:
   assert own['status']=='EXCLUSIVELY_CREATED_AND_VERIFIED'
   assert not path.is_symlink() and path.resolve(strict=True)==path and physical_identity(path)==own['identity']
   for name,row in own['markers'].items():
    marker=path/name;info=marker.lstat()
    assert stat.S_ISREG(info.st_mode) and not marker.is_symlink() and info.st_nlink==1 and info.st_uid==501
    assert physical_identity(marker)==row['identity'] and info.st_size==row['bytes'] and sha(marker)==row['sha256']
    value=json.loads(marker.read_text())
    assert value['owner']=='/root/miniapps_release' and value['source']==binding['source'] and value['root']==str(path)
    assert value['recoveryPlanSHA256']==R['retainedFailure']['recoveryPlanSHA256'] and value['historicalQualificationReusedAsCurrent'] is False

def package_cache_guard(allow_absent=False):
 correction=P['managedPackageCacheCorrection']
 for item in [correction['manager'],correction['managerLauncher']]:assert sha(item['path'])==item['sha256']
 diagnosis=verified_record(correction['diagnosis']);assert diagnosis['currentPackageKey']==correction['actualPackageKey']=='d6eba091ae585431d74813f1'
 assert len(diagnosis['currentInputs'])==42
 for row in diagnosis['currentInputs']:
  path=S/row['path'];assert path.is_file() and not path.is_symlink() and path.stat().st_size==row['bytes'] and sha(path)==row['sha256']
 old=diagnosis['cacheState'][0];legacy=Path(old['path'])
 assert str(legacy)==R['legacyAbsentPath'] and not os.path.lexists(legacy),'Legacy12141 was actually absent and must not be recreated or adopted'
 path=Path(P['roots']['packages']);assert path==legacy.parent/correction['actualPackageKey']
 assert path.parent.is_dir() and not path.parent.is_symlink() and path.parent.resolve()==path.parent
 assert physical_identity(path.parent)==N['packageParent']['identity']and str(path.parent)==N['packageParent']['path']
 if not os.path.lexists(path):
  assert allow_absent and state['packageCacheOwnership']['status']=='ABSENT_NOT_CREATED'
  return {'status':'EXACT_NEW_PACKAGE_CACHE_ABSENT','path':str(path),'oldCacheKeepSHA256':old['keepSHA256']}
 own=state['packageCacheOwnership'];assert own['status']=='EXCLUSIVELY_CREATED_AND_VERIFIED'
 st=path.lstat();assert stat.S_ISDIR(st.st_mode) and not path.is_symlink()
 assert {'device':st.st_dev,'inode':st.st_ino,'mode':st.st_mode,'uid':st.st_uid,'gid':st.st_gid}==own['identity']
 keep=path/'.storage-keep';assert keep.is_file() and not keep.is_symlink() and sha(keep)==own['keepSHA256']
 value=json.loads(keep.read_text());assert value['owner']=='/root/miniapps_release' and value['source']==binding['source'] and value['packageKey']==correction['actualPackageKey']
 assert value['resourcesPlanSHA256']==CURRENT_CACHE['markerProvenance']['resourcesPlanSHA256']and value['sourceManifestSHA256']==CURRENT_CACHE['markerProvenance']['sourceManifestSHA256']and value['runtimeRoot']==CURRENT_CACHE['markerProvenance']['runtimeRoot']
 assert physical_identity(keep)==own['keepIdentity']and keep.lstat().st_nlink==1 and keep.stat().st_size==own['keepBytes']
 if PHASE=='resolve'and state['newResolveInvocations']==0:
  assert sorted(x.name for x in path.iterdir())==['.storage-keep'],'Only the actual new marker is permitted before the first resolver'
 return {'status':'EXACT_CREATED_PACKAGE_CACHE_VERIFIED','path':str(path),'keepSHA256':sha(keep),'oldCacheKeepSHA256':old['keepSHA256']}

try:
 save()
 CURRENT_CACHE=authenticate_current_cache(binding['currentPackageCacheAuthority'],RESOURCE,deadlineAll-5)
 state['packageCacheOwnership']=CURRENT_CACHE['packageCacheOwnership'];state['currentCacheWitnesses']['before']=CURRENT_CACHE['currentWitness'];save()
 assert cap(['/bin/launchctl','manageruid'],'bootstrap-user',15)=='501'
 assert cap(['/usr/bin/git','-C',str(S),'rev-parse','HEAD'],'source-head')==binding['source']
 assert cap(['/usr/bin/git','-C',str(S),'rev-parse','HEAD^{tree}'],'source-tree')==binding['tree']
 assert cap(['/usr/bin/git','-C',str(S),'rev-parse','HEAD^'],'source-parent')==P['baseSource']
 assert cap(['/usr/bin/git','-C',str(S),'diff','--name-only',P['baseSource'],'HEAD'],'source-catalog-only')=='docs/native-artifacts.json'
 assert cap(['/usr/bin/git','-C',str(S),'status','--porcelain=v1','--untracked-files=all'],'source-clean')==''
 original_missing_roots_guard();package_cache_guard()
 samples=[]
 for index in range(4):
  if index:time.sleep(10)
  samples.append(resource_sample());state['resourceSamples']=samples;save()
 rates=[];swap=[]
 for before,after in zip(samples,samples[1:]):
  dt=after['monotonic']-before['monotonic'];assert dt>=10 and before['pageSize']==after['pageSize']
  assert before['swapinsPages']<=after['swapinsPages'] and before['swapoutsPages']<=after['swapoutsPages']
  assert before['dispatchPressureLevel']!=4 and after['dispatchPressureLevel']!=4
  assert before['memoryFreePercent']>=30 and after['memoryFreePercent']>=30,'Original 30 percent memory floor'
  rates.append(max(0,before['freeBytes']-after['freeBytes'])/dt)
  swap.append(max(0,after['swapUsedBytes']-before['swapUsedBytes'],(after['swapoutsPages']-before['swapoutsPages'])*after['pageSize'])/dt)
 planning=600 if family=='products'else 1800;observedDisk=math.ceil(max(rates)*planning);observedSwap=math.ceil(max(swap)*planning)
 GiB=1024**3
 if family=='products':
  mpath=B/'evidence/mini8403-original-bft-runtime13/products-custody/full-products-before.json';assert args.products_manifest_sha and sha(mpath)==args.products_manifest_sha
  m=json.loads(mpath.read_text());assert m['entries']==len(m['records']) and m['entries']>0
  ownIncremental=m['entries']*16384+64*1024**2;originalMargin=512*1024**2;floor=ownIncremental+originalMargin
 elif family=='build':floor=8*GiB;ownIncremental=4*GiB;originalMargin=1*GiB
 elif phase=='runtime-preboot':floor=9*GiB;ownIncremental=5*GiB;originalMargin=4*GiB
 else:floor=7*GiB;ownIncremental=3*GiB;originalMargin=4*GiB
 requiredDisk=max(floor,ownIncremental+originalMargin+coord['remainingFutureDiskBytes']+observedDisk)
 physical=int(subprocess.check_output(['/usr/sbin/sysctl','-n','hw.memsize'],text=True,timeout=10))
 originalMemoryHeadroom=math.ceil(physical*30/100)
 assert coord['remainingAllocationsScope']=='OTHER_OWNERS_ONLY'
 requiredMemory=originalMemoryHeadroom+SUCCESSOR['grant']['limits']['rssBytes']+coord['remainingFutureRSSBytes']+observedSwap
 current=samples[-1]
 assert current['freeBytes']>=requiredDisk,{'actualFreeBytes':current['freeBytes'],'requiredDiskBytes':requiredDisk,'phase':phase}
 assert current['memoryAvailableEstimateBytes']>=requiredMemory,{'actualAvailableMemoryEstimateBytes':current['memoryAvailableEstimateBytes'],'requiredMemoryHeadroomBytes':requiredMemory}
 writers=writer_observation()
 # The historical 266-process margin is recorded only; actual OS spawn failures remain enforced.
 actualFree=shutil.disk_usage(B).free;assert actualFree>=requiredDisk
 if family=='runtime':
  planPath=B/'evidence/mini8403-original-ui12-restored-current-runtime01/plan.json';assert sha(planPath)==binding['runtimePlanSHA256'];plan=json.loads(planPath.read_text())
  assert all(plan['device'][key]==RESOURCE['device'][key]for key in ['udid','name','type','runtime'])
  devices=json.loads(cap(['xcrun','simctl','list','devices','-j'],'owned-device',60));udid=plan['device']['udid']
  matches=[(rt,d)for rt,rows in devices['devices'].items()for d in rows if d['udid']==udid]
  assert len(matches)==1 and matches[0][0]==plan['device']['runtime'] and matches[0][1]['name']==plan['device']['name']
  assert matches[0][1]['state']==('Shutdown'if phase=='runtime-preboot'else'Booted')
 state['currentCacheWitnesses']['after']=require_current_cache(CURRENT_CACHE,deadlineAll-5);save()
 state.update(status='MEASURED_ORIGINAL_NATIVE_PHASE_ADMITTED',originalDiskFloorBytes=floor,ownPhaseIncrementalEstimateBytes=ownIncremental,originalMarginBytes=originalMargin,actualFreeBytes=actualFree,requiredDiskBytes=requiredDisk,originalMemoryMinimumFreePercent=30,originalMemoryHeadroomBytes=originalMemoryHeadroom,requiredMemoryHeadroomBytes=requiredMemory,observedDiskGrowthReserveBytes=observedDisk,observedSwapGrowthReserveBytes=observedSwap,knownConcurrentRemainingDiskBytes=coord['remainingFutureDiskBytes'],knownConcurrentRemainingRSSBytes=coord['remainingFutureRSSBytes'],planningSeconds=planning,writerObservation=writers,processReserve=max(266,writers['processReserve']),memoryBudgetScope='Original 30 percent headroom plus this consumer RSS allocation once plus other-owner remaining allocations and swap reserve; no per-process RSS measurement is claimed')
except BaseException as error:state.update(status='FAILED_PRESERVED',error=repr(error))
finally:
 state['allCommandGroupsClosed']=safe and not state.get('unsettledCaptures') and 'activeCommand'not in state and all(x['groupEmpty']and not x['timedOut']for x in state['stages'])
 if not state['allCommandGroupsClosed']:state['statusBeforeClosureFailure']=state['status'];state['status']='FAILED_PRESERVED'
 state['endedAtUTC']=utc();save();print(json.dumps({k:v for k,v in state.items()if k not in {'resourceSamples','stages','writerObservation'}}))
sys.exit(0 if state['status']=='MEASURED_ORIGINAL_NATIVE_PHASE_ADMITTED'else 1)
