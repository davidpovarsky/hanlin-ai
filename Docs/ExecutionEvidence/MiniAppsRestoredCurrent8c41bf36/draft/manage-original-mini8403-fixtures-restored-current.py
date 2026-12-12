#!/opt/homebrew/opt/python@3.12/bin/python3.12
"""Stage only the retained 23 original fixtures on the fresh, exact owned device."""
import os,sys
sys.dont_write_bytecode=True
from pathlib import Path
import json,hashlib,plistlib,datetime,urllib.parse,argparse,time,stat
B=Path('/Users/m1/builds/hanlin-miniapps-release-8c41bf36');S=B/'source'
E=B/'evidence/mini8403-original-bft-ui12-plan-source03';SOURCE_PLAN=E/'PLAN.json'
R=B/'evidence/mini8403-original-ui12-restored-current-runtime01';PLAN=R/'plan.json'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
utc=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
parser=argparse.ArgumentParser();parser.add_argument('--runtime-plan-sha',required=True);parser.add_argument('--mode',choices=['stage','verify'],required=True);parser.add_argument('--stage-receipt-sha');parser.add_argument('--successor-binding-sha',required=True);parser.add_argument('--runtime-phase-sha',required=True);args=parser.parse_args()
assert os.getuid()==os.geteuid()==501 and sys.version_info>=(3,12)
assert sha(SOURCE_PLAN)=='798a5020203346d90f3bba88b66d49f2b45338d5a08af54674fb4ab2567e77fc' and sha(PLAN)==args.runtime_plan_sha
P=json.loads(SOURCE_PLAN.read_text());plan=json.loads(PLAN.read_text());MODE=args.mode
assert plan['sourcePlanSHA256']==sha(SOURCE_PLAN) and plan['selection']['selectors']==P['selection']['selectors'] and plan['selection']['expectedTests']==12
procedureRoot=B/'evidence/mini8403-original-bft-ui12-procedure-source13'
assert sha(procedureRoot/'MANIFEST.json')==plan['sourceProcedureManifestSHA256']
procedure=json.loads((procedureRoot/'MANIFEST.json').read_text())
own=[row for row in procedure['procedureFiles']if row['installName']=='stage-original-mini8403-fresh-fixtures13.py'];assert len(own)==1
assert sha(B/own[0]['installName'])==sha(procedureRoot/own[0]['file'])==own[0]['sha256']=='6e56f4cdb90e0230b66ffe4bbc96e0b8542cc879a4a969078add6cf88fdcf1bf'
SUCCESSOR_ROOT=B/'evidence/mini8403-restored-current-source01'
assert sha(SUCCESSOR_ROOT/'successor_packet.py')=='e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52'
sys.path.insert(0,str(SUCCESSOR_ROOT))
from successor_packet import load_packet,require_phase_binding,read_pinned
SUCCESSOR=load_packet(args.successor_binding_sha,'consumer','fixtures',time.monotonic()+30)
phase_proof,_=read_pinned(SUCCESSOR_ROOT/'ACTUAL-PHASE-BINDING.json',args.runtime_phase_sha,time.monotonic()+30)
require_phase_binding(SUCCESSOR,phase_proof,plan)
assert Path(__file__)==SUCCESSOR_ROOT/'manage-original-mini8403-fixtures-restored-current.py'
assert sha(__file__)==SUCCESSOR['files']['manage-original-mini8403-fixtures-restored-current.py']['sha256']
consumerRoot=B/'evidence/mini8403-ui17-fresh-custody-source07'
assert sha(consumerRoot/'MANIFEST.json')==plan['uiConsumerManifestSHA256']
consumer=json.loads((consumerRoot/'MANIFEST.json').read_text())
assert consumer['schema']=='HANLIN_MINI_UI17_FRESH_CUSTODY_SOURCE_V1' and consumer['source']==plan['source'] and consumer['tree']==plan['tree']
assert consumer['originalBFTManifestSHA256']==sha(procedureRoot/'MANIFEST.json')
assert sha(consumerRoot/'REVIEW.json')==plan['uiConsumerPeerSHA256'];peer=json.loads((consumerRoot/'REVIEW.json').read_text())
assert peer['status']=='SOURCE_PROCEDURE_PEER_PASS' and peer['source']==plan['source'] and peer['sourceManifestSHA256']==plan['uiConsumerManifestSHA256']
assert peer['runtimeFixtureSHA256']==consumer['runtimeFixtureSHA256']==sha(consumerRoot/consumer['runtimeFixtureInstallName'])
assert peer['currentCacheAuthoritySHA256']==consumer['currentCacheAuthoritySHA256']==sha(consumerRoot/'current_cache_authority.py')=='a514986ebe6196bc9ee1fd7ad3e5490cfc5ec0c88e5c9b04ec6f7a20c7073913'
assert plan['currentPackageCacheAuthority']==consumer['currentPackageCacheAuthority']
assert plan['freshCustodyAuthority']==consumer['freshCustodyAuthority']
assert peer['freshCustodyAuthoritySHA256']==consumer['freshCustodyAuthoritySHA256']==plan['freshCustodyAuthority']['sha256']
sys.path.insert(0,str(consumerRoot));from current_cache_authority import authenticate_current_cache,require_current_cache
CURRENT_CACHE=None
assert consumer['runtimeFixtureInstallName']=='manage-original-mini8403-fixtures17.py'
rows=[row for row in consumer['files']if row['file']==consumer['runtimeFixtureInstallName']]
assert len(rows)==1 and rows[0]['sha256']==sha(consumerRoot/consumer['runtimeFixtureInstallName']) and rows[0]['bytes']==(consumerRoot/consumer['runtimeFixtureInstallName']).stat().st_size
currentAuthorityRow=procedure['currentResources']
assert Path(currentAuthorityRow['path'])==procedureRoot/'CURRENT-RESOURCES-BINDING.json'
assert sha(currentAuthorityRow['path'])==currentAuthorityRow['sha256']
currentAuthority=json.loads(Path(currentAuthorityRow['path']).read_text())
assert currentAuthority['status']=='ACTUAL_CLOSED_CREATOR06_RESOURCE_AUTHORITY'
assert currentAuthority['source']==plan['source'] and currentAuthority['sourcePlanSHA256']==sha(SOURCE_PLAN)
assert sha(procedureRoot/'resources_authority.py')==procedure['resourcesAuthoritySHA256']=='78535a08cdfa9b30afe3c2e11d761c16a23eddeebb5c5a8aa8ffc201c8dd1707'
sys.path.insert(0,str(procedureRoot));from resources_authority import authenticate_resources,read_bound,historical_resource_for_dependencies
RESOURCE=authenticate_resources(currentAuthority['creator'],currentAuthority['creator']['qualification']['sha256'],verify_current_physical=False)
read_bound(currentAuthority['creatorClosure'])
CURRENT_DEVICE=RESOURCE['device']
dependencyAuthorityRow=procedure['currentDependencies']
assert Path(dependencyAuthorityRow['path'])==procedureRoot/'ACTUAL-DEPENDENCY-AUTHORITY.json'
DEPENDENCY_AUTHORITY=read_bound(dependencyAuthorityRow)
assert sha(procedureRoot/'dependencies_authority.py')==procedure['dependenciesAuthoritySHA256']
from dependencies_authority import qualifications,authenticate_dependencies
HISTORICAL_RESOURCE=historical_resource_for_dependencies(currentAuthority['creator'],RESOURCE,DEPENDENCY_AUTHORITY)
DEPENDENCIES=qualifications(DEPENDENCY_AUTHORITY,HISTORICAL_RESOURCE)
assert plan['resolveQualificationSHA256']==DEPENDENCY_AUTHORITY['resolve']['qualification']['sha256']
assert plan['dependencyQualificationSHA256']==DEPENDENCY_AUTHORITY['a2ui']['qualification']['sha256']
assert all(plan['device'][key]==CURRENT_DEVICE[key]for key in ['udid','name','type','runtime'])
assert plan['device']['runtime']==P['device']['runtime'] and plan['device']['type']==P['device']['type'] and plan['device']['name']==CURRENT_DEVICE['name']
assert plan['device']['creationOccurredInAttempt']=='fresh-owned-resources-source06' and plan['device']['creationOccurredInThisAttempt'] is False
assert plan['device']['resourcesQualificationSHA256']==currentAuthority['creator']['qualification']['sha256']
udid=plan['device']['udid'];assert udid not in {P['device']['forbiddenReuseOfHistoricalDevice'],P['device']['alsoRetiredDevice']}
assert plan['device']['createdByThisProcedure'] is True
ownershipPath=B/'evidence/mini8403-original-bft-runtime13/device/DEVICE.json'
assert sha(ownershipPath)==plan['device']['ownershipReceiptSHA256']==currentAuthority['creator']['device']['sha256']
ownership=json.loads(ownershipPath.read_text());assert ownership['status']=='EXACT_FRESH_OWNED_SHUTDOWN_DEVICE_CREATED' and ownership['newIdentifierAbsentBefore'] is True and ownership['allOwnGroupsClosed'] is True
assert all(ownership['device'][k]==plan['device'][k]for k in ['udid','name','type','runtime'])
buildPath=B/'evidence/mini8403-original-bft-runtime13/state.json';assert sha(buildPath)==plan['buildReceiptSHA256']
build=json.loads(buildPath.read_text())
assert build['status']=='BUILD_SUCCEEDED' and build['source']==plan['source'] and build['exit']==0 and not build['timedOut'] and build['allCommandGroupsClosed']
assert build['deviceOwnershipSHA256']==sha(ownershipPath) and build['device']==ownership['device']
assert build['deviceCreationAttempt']=='fresh-owned-resources-source06' and build['deviceCreationOccurredInThisAttempt'] is False
assert build['currentResourcesQualification']==currentAuthority['creator']['qualification']
assert build['actualDependencyAuthority']['resolveQualification']==DEPENDENCY_AUTHORITY['resolve']['qualification']
assert build['actualDependencyAuthority']['dependencyQualification']==DEPENDENCY_AUTHORITY['a2ui']['qualification']
assert build['actualDependencyAuthority']['sha256']==dependencyAuthorityRow['sha256']
sys.path.insert(0,str(S/'Scripts/CI/SimulatorAcceptance'));from scaleway_release import capture_process
os.environ['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer'
os.environ['GIT_OPTIONAL_LOCKS']='0'
O=R/('fixture-provider-'+MODE);assert not O.exists();O.mkdir(mode=0o700)
deadline=time.monotonic()+165
result={'status':'VERIFYING_FRESH_OWNED_DEVICE_AND_ORIGINAL_INPUTS','mode':MODE,'source':plan['source'],'device':plan['device'],'sourcePlanSHA256':sha(SOURCE_PLAN),'producerSHA256':sha(__file__),'runtimePlanSHA256':sha(PLAN),'commands':[],'records':[],'newArchiveGenerations':0,'deletionInvocations':0,'testAcceptance':'NOT_CLAIMED_BY_STAGING','startedAtUTC':utc()}
def save():(O/'RESULT.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
def capture(argv,label,timeout=60):
 assert all(not (O/(label+s)).exists() for s in ['.process.json','.stdout.log','.stderr.log'])
 remaining=int(deadline-time.monotonic());assert remaining>1,'Bounded fixture staging budget exhausted'
 try:
  r=capture_process(list(map(str,argv)),O,label,env=os.environ.copy(),timeout=min(timeout,remaining))
  assert r['exit_code']==0 and not r['timed_out'] and r['termination']['owned_process_group_empty'] is True
  return (O/r['stdout']).read_text().strip()
 finally:
  receipt=O/(label+'.process.json')
  if receipt.is_file():
   r=json.loads(receipt.read_text());result['commands'].append({'label':label,'path':str(receipt),'sha256':sha(receipt),**r});save()
def decode_archive(raw):
 archive=plistlib.loads(raw);objects=archive['$objects']
 def value(x,stack=()):
  if isinstance(x,plistlib.UID):
   assert x.data not in stack and len(stack)<64,'Unexpected cyclic native provider archive'
   return value(objects[x.data],stack+(x.data,))
  if isinstance(x,list):return [value(v,stack) for v in x]
  if isinstance(x,dict):
   if 'NS.keys' in x:return dict(zip(value(x['NS.keys'],stack),value(x['NS.objects'],stack)))
   if set(x)-{'$class'}=={'NS.objects'}:return value(x['NS.objects'],stack)
   return {k:value(v,stack) for k,v in x.items() if k!='$class'}
  return x
 return value(archive['$top']['root'])
def metadata_id(path):return plistlib.loads((path/'.com.apple.mobile_container_manager.metadata.plist').read_bytes())['MCMMetadataIdentifier']
def identity(path):
 st=path.lstat()
 return {'device':st.st_dev,'inode':st.st_ino,'mode':st.st_mode,'bytes':st.st_size,'mtimeNs':st.st_mtime_ns}
def real_directory(path,parent=None):
 assert path.is_dir() and not path.is_symlink() and path.resolve(strict=True)==path,str(path)
 if parent is not None:assert path.parent==parent,str(path)
 return identity(path)
def authenticated_container(path,parent,identifier):
 before=real_directory(path,parent);metadata=path/'.com.apple.mobile_container_manager.metadata.plist'
 assert metadata.is_file() and not metadata.is_symlink()
 mid_before=identity(metadata);h=sha(metadata);assert metadata_id(path)==identifier
 assert identity(path)==before and identity(metadata)==mid_before and sha(metadata)==h
 return {'path':str(path),'identifier':identifier,'identity':before,'metadataIdentity':mid_before,'metadataSHA256':h}
def check_source(label):
 assert capture(['/usr/bin/git','-C',S,'rev-parse','HEAD'],label+'-head',30)==plan['source']
 assert capture(['/usr/bin/git','-C',S,'rev-parse','HEAD^{tree}'],label+'-tree',30)==plan['tree']
 assert capture(['/usr/bin/git','-C',S,'rev-parse','HEAD^'],label+'-parent',30)==P['baseSource']
 assert capture(['/usr/bin/git','-C',S,'diff','--name-only',P['baseSource'],'HEAD'],label+'-catalog-only',30)=='docs/native-artifacts.json'
 assert capture(['/usr/bin/git','-C',S,'status','--porcelain=v1','--untracked-files=all'],label+'-clean',30)==''
 for name,row in P['sourceInputs'].items():assert sha(S/name)==row['sha256']
 for row in P['fixtures']['files']:assert Path(row['path']).is_file() and not Path(row['path']).is_symlink() and sha(row['path'])==row['sha256']
def read_provider(label):
 devices=json.loads(capture(['xcrun','simctl','list','devices','-j'],label+'-device'))
 matches=[(rt,d) for rt,ds in devices['devices'].items() for d in ds if d['udid']==udid]
 assert len(matches)==1 and matches[0][0]==plan['device']['runtime'] and matches[0][1]['name']==plan['device']['name'] and matches[0][1]['state']=='Booted'
 device=Path('/Users/m1/Library/Developer/CoreSimulator/Devices')/udid;real_directory(device)
 data_parent=device/'data/Containers/Data/Application';group_parent=device/'data/Containers/Shared/AppGroup'
 real_directory(data_parent);real_directory(group_parent)
 app=Path(capture(['xcrun','simctl','get_app_container',udid,'com.itorah.hanlinminiapps','data'],label+'-app-data'))
 app_proof=authenticated_container(app,data_parent,'com.itorah.hanlinminiapps')
 groups=capture(['xcrun','simctl','get_app_container',udid,'com.apple.DocumentsApp','groups'],label+'-files-groups')
 rows=[line.split('\t',1) for line in groups.splitlines()];identifier='group.com.apple.FileProvider.LocalStorage'
 matches=[row[1]for row in rows if len(row)==2 and row[0]==identifier]
 assert len(matches)==1,'One exact public native Files LocalStorage group is required'
 group=Path(matches[0]);group_proof=authenticated_container(group,group_parent,identifier)
 cache_candidates=[];inspected=0
 for path in sorted(group_parent.iterdir()):
  assert time.monotonic()<deadline
  if not path.is_dir() or path.is_symlink():continue
  meta=path/'.com.apple.mobile_container_manager.metadata.plist'
  if not meta.is_file() or meta.is_symlink():continue
  inspected+=1;assert inspected<=2048,'Unexpectedly unbounded fresh device AppGroup inventory'
  before=identity(meta);raw=meta.read_bytes();assert identity(meta)==before
  if plistlib.loads(raw).get('MCMMetadataIdentifier')=='group.com.apple.FileProvider.DomainCaching':cache_candidates.append(path)
 assert len(cache_candidates)==1,'Unique authentic fresh DomainCaching identity is required; no bootstrap is assumed'
 cache_group=cache_candidates[0];cache_proof=authenticated_container(cache_group,group_parent,'group.com.apple.FileProvider.DomainCaching')
 cache=cache_group/'.domainscache.plist';assert cache.is_file() and not cache.is_symlink();before=identity(cache);raw=cache.read_bytes();assert identity(cache)==before
 domain=decode_archive(raw)['com.apple.FileProvider.LocalStorage']
 assert domain['_identifier']=='com.apple.FileProvider.LocalStorage' and domain['_enabled'] and domain['_supportsEnumeration'] and not domain['_readOnly'] and not domain['_needsAuthentication'] and not domain['_storageURLsAreInTransientState']
 urls=domain['_storageURLs'];assert len(urls)==1
 url=urllib.parse.urlsplit(urls[0]['NS.relative']);assert url.scheme=='file' and url.netloc in {'','localhost'} and not url.query and not url.fragment
 storage=Path(urllib.parse.unquote(url.path));assert storage==group/'File Provider Storage';storage_identity=real_directory(storage,group)
 files_app=Path(capture(['xcrun','simctl','get_app_container',udid,'com.apple.DocumentsApp','data'],label+'-files-app-data'))
 files_proof=authenticated_container(files_app,data_parent,'com.apple.DocumentsApp')
 app_docs=app/'Documents';files_docs=files_app/'Documents'
 for docs in [app_docs,files_docs]:
  assert docs.resolve()==docs and not docs.is_symlink()
  if docs.exists():real_directory(docs)
 result_binding={'device':plan['device'],'miniApps':app_proof,'filesApp':files_proof,'localStorage':group_proof,'domainCaching':cache_proof,'nativeDomainCache':str(cache),'nativeDomainCacheSHA256':hashlib.sha256(raw).hexdigest(),'nativeDomainCacheIdentity':before,'nativeStorageURL':urls[0]['NS.relative'],'nativeStoragePath':str(storage),'storageIdentity':storage_identity,'appDocuments':str(app_docs),'filesDocuments':str(files_docs),'publicGroupLookup':True,'MCMIdentityVerified':True,'boundedDomainCacheCandidates':inspected}
 return device,storage,app_docs,files_docs,cache,urls,result_binding
def physical_inventory(device,expected):
 found=[]
 for directory,dirs,names in os.walk(device/'data/Containers',followlinks=False):
  assert time.monotonic()<deadline,'Bounded original physical fixture inventory timed out'
  for name in sorted(set(expected).intersection(set(names)|set(dirs))):
   path=Path(directory)/name;st=path.lstat()
   assert stat.S_ISREG(st.st_mode) and not path.is_symlink() and sha(path)==expected[name],'Unexpected occupied fixture path '+str(path)
   found.append({'path':str(path),'name':name,'sha256':expected[name],'identity':identity(path)})
 return found
try:
 save();check_source('initial')
 CURRENT_CACHE=authenticate_current_cache(plan['currentPackageCacheAuthority'],RESOURCE,deadline)
 result['currentPackageCacheAuthority']=plan['currentPackageCacheAuthority'];result['currentCacheWitnesses']={'before':CURRENT_CACHE['currentWitness']};result['freshCustodyAuthority']=plan['freshCustodyAuthority'];save()
 proof=Path(P['fixtures']['proof']['path']);assert sha(proof)==P['fixtures']['proof']['sha256'];original=json.loads(proof.read_text())
 expected={row['name']:row['sha256']for row in P['fixtures']['files']};assert expected==original['files'] and len(expected)==23
 device,storage,app_docs,files_docs,cache,urls,binding=read_provider('initial')
 result['binding']=binding
 for name in expected:
  assert not os.path.lexists(app_docs/name) and not os.path.lexists(files_docs/name),'Original fixture must have one indexed authority'
 before=physical_inventory(device,expected);result['physicalInventoryBefore']=before;save()
 intended={str(storage/name)for name in expected}
 if MODE=='stage':
  assert before==[] and all(not os.path.lexists(storage/name) for name in expected),'Refuse any preexisting original fixture before fresh staging'
  result['status']='STAGING_EXCLUSIVE_ORIGINAL_FIXTURES';save()
  directory_fd=os.open(storage,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC)
  try:
   st=os.fstat(directory_fd);assert (st.st_dev,st.st_ino)==(binding['storageIdentity']['device'],binding['storageIdentity']['inode'])
   for row in P['fixtures']['files']:
    assert time.monotonic()<deadline
    name=row['name'];assert Path(name).name==name
    assert (storage.stat().st_dev,storage.stat().st_ino)==(st.st_dev,st.st_ino) and not storage.is_symlink()
    source=Path(row['path']);assert sha(source)==row['sha256']
    fd=os.open(name,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,0o600,dir_fd=directory_fd)
    record={'source':str(source),'target':str(storage/name),'sha256':row['sha256'],'destination':'native-local-provider','operation':'exclusive-original-copy','state':'CREATED_COPY_PENDING'}
    result['records'].append(record);save()
    with os.fdopen(fd,'wb') as target,source.open('rb') as original_stream:
     while True:
      block=original_stream.read(1024*1024)
      if not block:break
      target.write(block)
     target.flush();os.fsync(target.fileno());os.fchmod(target.fileno(),0o644)
    assert sha(storage/name)==row['sha256'] and (storage/name).stat().st_size==row['bytes']
    record.update(state='BYTE_VERIFIED',identity=identity(storage/name));save()
  finally:os.close(directory_fd)
 else:
  staged=R/'fixture-provider-stage/RESULT.json';assert args.stage_receipt_sha and sha(staged)==args.stage_receipt_sha
  prior=json.loads(staged.read_text());assert prior['status']=='EXACT_RETAINED_FIXTURES_STAGED' and prior['device']==plan['device'] and prior['runtimePlanSHA256']==sha(PLAN) and prior['source']==plan['source']
  assert prior['currentPackageCacheAuthority']==result['currentPackageCacheAuthority']
  assert prior['binding']['nativeStoragePath']==binding['nativeStoragePath'] and prior['binding']['nativeStorageURL']==binding['nativeStorageURL'],'Provider destination changed after XCTest; retain diagnostic and refuse acceptance'
  for key in ['device','inode']:assert prior['binding']['storageIdentity'][key]==binding['storageIdentity'][key]
  for row in P['fixtures']['files']:
   target=storage/row['name'];assert target.is_file() and not target.is_symlink() and sha(target)==row['sha256']
   result['records'].append({'source':row['path'],'target':str(target),'sha256':row['sha256'],'destination':'native-local-provider','operation':'read-only-current-provider-verification','identity':identity(target)})
  assert {r['path']for r in before}==intended
 after=physical_inventory(device,expected);assert len(after)==23 and {r['path']for r in after}==intended
 assert all(not os.path.lexists(d/name)for d in [app_docs,files_docs]for name in expected)
 assert decode_archive(cache.read_bytes())['com.apple.FileProvider.LocalStorage']['_storageURLs']==urls
 assert (storage.stat().st_dev,storage.stat().st_ino)==(binding['storageIdentity']['device'],binding['storageIdentity']['inode']) and not storage.is_symlink()
 check_source('final')
 result['currentCacheWitnesses']['after']=require_current_cache(CURRENT_CACHE,deadline);save()
 result.update(status='EXACT_RETAINED_FIXTURES_STAGED'if MODE=='stage'else'EXACT_RETAINED_FIXTURES_VERIFIED',physicalInventoryAfter=after,physicalFixtureAuthorityCount=23,miniAppsDocumentsDuplicateCount=0,filesDocumentsDuplicateCount=0,nativeDomainCacheAfterSHA256=sha(cache),sourceProofSHA256=sha(proof),testAcceptance='NOT_CLAIMED_BY_STAGING')
except BaseException as error:
 result.update(status='FAILED_PRESERVED',error=repr(error))
finally:
 result['allOwnGroupsClosed']=all(x.get('termination',{}).get('owned_process_group_empty')is True for x in result['commands'])
 if not result['allOwnGroupsClosed']:result['statusBeforeClosureFailure']=result['status'];result['status']='FAILED_PRESERVED'
 result['finishedAtUTC']=utc();save()
 print(json.dumps({'status':result['status'],'mode':MODE,'path':str(O/'RESULT.json'),'sha256':sha(O/'RESULT.json'),'count':len(result['records']),'allOwnGroupsClosed':result['allOwnGroupsClosed'],'error':result.get('error')}))
sys.exit(0 if result['status']in {'EXACT_RETAINED_FIXTURES_STAGED','EXACT_RETAINED_FIXTURES_VERIFIED'} else 1)
