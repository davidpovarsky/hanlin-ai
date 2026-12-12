#!/opt/homebrew/opt/python@3.12/bin/python3.12
"""Preserve or verify only the current original MiniApps compiled Products."""
import os,sys,traceback
sys.dont_write_bytecode=True
from pathlib import Path
import json,hashlib,datetime,time,math,subprocess,argparse,stat,base64,ast,fcntl,plistlib,shutil,ctypes,re,runpy
B=Path('/Users/m1/builds/hanlin-miniapps-release-8c41bf36');S=B/'source';D=Path('/Users/m1/caches/managed/derived/2161a5230c399ca602d47aa6')
E=B/'evidence/mini8403-original-bft-ui12-procedure-source13';BR=B/'evidence/mini8403-original-bft-runtime13'
SOURCE_PLAN=B/'evidence/mini8403-original-bft-ui12-plan-source03/PLAN.json'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
utc=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
parser=argparse.ArgumentParser();parser.add_argument('--phase',choices=['restore'],required=True);parser.add_argument('--build-state-sha');parser.add_argument('--custody-sha');parser.add_argument('--binding-sha');parser.add_argument('--peer-sha');parser.add_argument('--coordination-sha');parser.add_argument('--consumer-manifest-sha',required=True);parser.add_argument('--consumer-peer-sha',required=True);parser.add_argument('--diagnostic-manifest-sha',required=True);parser.add_argument('--diagnostic-peer-sha',required=True);parser.add_argument('--successor-binding-sha',required=True);args=parser.parse_args()
assert os.getuid()==os.geteuid()==501 and sys.version_info>=(3,12)
assert sha(SOURCE_PLAN)=='798a5020203346d90f3bba88b66d49f2b45338d5a08af54674fb4ab2567e77fc';P=json.loads(SOURCE_PLAN.read_text());source=D/'Build/Products';FRESH_ROOT=B/'evidence/mini8403-products13-fresh-custody-runtime01';preserved=FRESH_ROOT/'Products';custodyPath=FRESH_ROOT/'PRODUCTS-CUSTODY.json'
if args.phase=='custody':
 assert args.peer_sha and sha(E/'REVIEW.json')==args.peer_sha and args.binding_sha and sha(E/'ACTUAL-CATALOG-SOURCE.json')==args.binding_sha
 assert args.build_state_sha and sha(BR/'state.json')==args.build_state_sha and not custodyPath.exists() and not preserved.exists()
 binding=json.loads((E/'ACTUAL-CATALOG-SOURCE.json').read_text());buildSHA=args.build_state_sha
 ROOT_OUT=BR/'products-custody02';assert not ROOT_OUT.exists()
else:
 assert args.custody_sha and sha(custodyPath)==args.custody_sha
 prior=json.loads(custodyPath.read_text());buildSHA=prior['nativeReceiptSHA256']
 assert sha(E/'ACTUAL-CATALOG-SOURCE.json')==prior['sourceBindingSHA256'];binding=json.loads((E/'ACTUAL-CATALOG-SOURCE.json').read_text())
 ROOT_OUT=B/'evidence/mini8403-products13-restored-current-runtime01';assert not ROOT_OUT.exists()
assert sha(E/'MANIFEST.json')==binding['procedureManifestSHA256']
procedure=json.loads((E/'MANIFEST.json').read_text())
for row in procedure['procedureFiles']:
 assert sha(E/row['file'])==row['sha256']
 if not row['runtimeExpansionRequired']:assert sha(B/row['installName'])==row['sha256']
consumerRoot=B/'evidence/mini8403-products13-fresh-custody-source01'
assert sha(consumerRoot/'MANIFEST.json')==args.consumer_manifest_sha
consumer=json.loads((consumerRoot/'MANIFEST.json').read_text())
assert consumer['schema']=='HANLIN_MINI_PRODUCTS13_FRESH_CUSTODY_SOURCE_V1' and consumer['source']==binding['source'] and consumer['tree']==binding['tree']
assert consumer['originalBFTManifestSHA256']==sha(E/'MANIFEST.json')
for row in consumer['files']:
 path=consumerRoot/row['file'];assert path.is_file() and not path.is_symlink() and path.stat().st_size==row['bytes'] and sha(path)==row['sha256']
assert sha(consumerRoot/'REVIEW.json')==args.consumer_peer_sha
consumerPeer=json.loads((consumerRoot/'REVIEW.json').read_text())
assert consumerPeer['status']=='SOURCE_PROCEDURE_PEER_PASS' and consumerPeer['source']==binding['source'] and consumerPeer['sourceManifestSHA256']==args.consumer_manifest_sha
for key in ['productsProducerSHA256','closedBuildGuardSHA256','productsAdmissionSHA256','darwinXattrsSHA256','currentCacheHelperSHA256','freshCustodyContractSHA256','planSHA256']:
 assert consumerPeer[key]==consumer[key]
assert sha(B/consumer['productsInstallName'])==consumer['productsProducerSHA256']=='77d15535419952d40048ca83c73881a9a24a5693120bf8b6309943e6d17f2e75'
diagnosticRoot=B/'evidence/mini8403-products13-fresh-custody-verifier-source08'
SUCCESSOR_ROOT=B/'evidence/mini8403-restored-current-source01'
assert sha(SUCCESSOR_ROOT/'successor_packet.py')=='e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52'
sys.path.insert(0,str(SUCCESSOR_ROOT))
from successor_packet import load_packet,fresh_entry
SUCCESSOR=load_packet(args.successor_binding_sha,'restore','restore',time.monotonic()+30)
assert sha(__file__)==SUCCESSOR['files']['restore-products-current.py']['sha256']
assert Path(__file__)==SUCCESSOR_ROOT/'restore-products-current.py' and args.phase=='restore'
assert sha(diagnosticRoot/'MANIFEST.json')==args.diagnostic_manifest_sha
diagnosticManifest=json.loads((diagnosticRoot/'MANIFEST.json').read_text())
assert diagnosticManifest['schema']=='HANLIN_MINI_PRODUCTS13_FRESH_CUSTODY_VERIFY_SOURCE_V1'
assert diagnosticManifest['source']==binding['source'] and diagnosticManifest['tree']==binding['tree']
assert diagnosticManifest['originalProductsManifestSHA256']==args.consumer_manifest_sha
assert diagnosticManifest['originalProductsPeerSHA256']==args.consumer_peer_sha
assert sha(diagnosticRoot/'verify-products-fresh-custody.py')==diagnosticManifest['producerSHA256']=='29f1493d9eb4e432628ca6acd95513d8c91f509f9cb0d17c85aa59b176844a86'
for row in diagnosticManifest['files']:
 relative=Path(row['file']);assert not relative.is_absolute() and '..' not in relative.parts
 path=diagnosticRoot/relative;assert path.is_file() and not path.is_symlink() and path.stat().st_size==row['bytes'] and sha(path)==row['sha256']
assert sha(diagnosticRoot/'REVIEW.json')==args.diagnostic_peer_sha
diagnosticPeer=json.loads((diagnosticRoot/'REVIEW.json').read_text())
assert diagnosticPeer['status']=='SOURCE_PROCEDURE_PEER_PASS' and diagnosticPeer['source']==binding['source']
assert diagnosticPeer['sourceManifestSHA256']==args.diagnostic_manifest_sha and diagnosticPeer['producerSHA256']==diagnosticManifest['producerSHA256']
diagnosticPlan=json.loads((diagnosticRoot/'PLAN.json').read_text())
assert diagnosticPlan['freshCustodyAuthority']['sha256']==diagnosticManifest['freshCustodyAuthoritySHA256']==diagnosticPeer['freshCustodyAuthoritySHA256']
assert sha(diagnosticRoot/'fresh_custody_authority.py')==diagnosticPlan['freshCustodyAuthorityHelper']['sha256']==diagnosticManifest['freshCustodyAuthorityHelperSHA256']==diagnosticPeer['freshCustodyAuthorityHelperSHA256']
assert sha(diagnosticRoot/'fresh_custody_contract.py')==consumer['freshCustodyContractSHA256']=='fce99a84ea7ffb596148a78f7133fb417af60564db6ef5588766e81c118870eb'
sys.path.insert(0,str(diagnosticRoot))
from fresh_custody_authority import authenticate_fresh_custody,require_fresh_runtime_ownership,saved_object,FreshPreservedDirectoryGuard
from fresh_custody_contract import SourceDirectoryGuard
assert diagnosticPeer['planSHA256']==sha(diagnosticRoot/'PLAN.json')==diagnosticManifest['planSHA256']
assert diagnosticPeer['currentCacheAuthoritySHA256']==diagnosticManifest['currentCacheAuthoritySHA256']==sha(diagnosticRoot/'current_cache_authority.py')=='a514986ebe6196bc9ee1fd7ad3e5490cfc5ec0c88e5c9b04ec6f7a20c7073913'
from current_cache_authority import authenticate_current_cache,require_current_cache
CURRENT_CACHE=None
failedUI=json.loads((diagnosticRoot/'actual-ui03/CLOSURE.json').read_text())
assert failedUI['status']=='ACTUAL_UI03_ORIGINAL_RUNTIME_FAILED_CLOSED_NO_TESTS' and failedUI['source']==binding['source']
assert failedUI['allOriginalCapturedGroupsClosed'] is True and failedUI['allReaderGroupsClosed'] is True
assert failedUI['actualUITestsExecuted']==failedUI['qualifiedCases']==0 and failedUI['pendingOriginalSelectedCases']==12
assert failedUI['state']['sha256']==sha(diagnosticRoot/'actual-ui03/STATE.json')
failedState=json.loads((diagnosticRoot/'actual-ui03/STATE.json').read_text())
assert failedState['status']=='INFRA_ERROR' and failedState['error']=='full-current-products-verification failed exit 1'
assert failedState['allOwnedGroupsClosed'] is True and len(failedState['commands'])==1
assert args.coordination_sha and sha(SUCCESSOR_ROOT/'RESTORE-COORDINATION.json')==args.coordination_sha
diagnosticCoord=json.loads((SUCCESSOR_ROOT/'RESTORE-COORDINATION.json').read_text())
assert diagnosticCoord['phase']=='products-restoration-current' and diagnosticCoord['owner']=='/root'
assert diagnosticCoord['source']==binding['source'] and diagnosticCoord['gateDispatchAuthorized'] is True
assert diagnosticCoord['runtimeRoot']==str(ROOT_OUT) and diagnosticCoord['sourcePlanSHA256']==sha(SOURCE_PLAN)
at=datetime.datetime.fromisoformat(diagnosticCoord['atUTC']);assert at.tzinfo and 0<=(datetime.datetime.now(datetime.timezone.utc)-at).total_seconds()<=600
assert diagnosticCoord['remainingFutureDiskBytes']>=0 and diagnosticCoord['remainingFutureRSSBytes']>=0
assert diagnosticCoord['runtimeEvidenceBudgetBytes']==SUCCESSOR['grant']['limits']['evidenceBytes']
for row in diagnosticCoord['authorityReceiptBindings']:assert sha(row['path'])==row['sha256']
for required in diagnosticPlan['requiredCoordinationBindings']+[diagnosticPlan['currentPackageCacheAuthority'],diagnosticPlan['freshCustodyAuthority'],
 {'path':str(diagnosticRoot/'MANIFEST.json'),'sha256':args.diagnostic_manifest_sha},
 {'path':str(diagnosticRoot/'REVIEW.json'),'sha256':args.diagnostic_peer_sha},
 {'path':str(diagnosticRoot/'PLAN.json'),'sha256':diagnosticManifest['planSHA256']}
]:
 assert any(row['path']==required['path'] and row['sha256']==required['sha256'] for row in diagnosticCoord['authorityReceiptBindings'])
assert diagnosticCoord['custodyPhaseAllowed'] is False and diagnosticCoord['nativeBuildOrTestAllowed'] is False
assert diagnosticCoord['restorationAllowed']is True
for required in [SUCCESSOR['grant'][key]for key in ('sourceManifest','sourcePeer','sourcePlan')]:
 assert sum(row['path']==required['path']and row['sha256']==required['sha256']for row in diagnosticCoord['authorityReceiptBindings'])==1
sys.path.insert(0,str(consumerRoot));from closed_build_receipts import verify_closed_build,CLOSURE as CLOSED_BFT13,AUTHORITY as CLOSED_BFT13_AUTHORITY
predecessorClosure={'path':'/Users/m1/builds/hanlin-miniapps-release-8c41bf36/evidence/mini8403-products13-actual-closure01/CLOSURE.json','sha256':'1a02cac77f69b794c4c86421dc81ff28496e902fd819c200ae78ba671579cc14','bytes':18773}
assert sha(predecessorClosure['path'])==predecessorClosure['sha256']
failedProducts=json.loads(Path(predecessorClosure['path']).read_text())
assert failedProducts['status']=='ACTUAL_PRODUCTS13_REFUSAL_CLOSED' and failedProducts['allOriginalCapturedGroupsClosed'] is True and failedProducts['ProductsCustodyAccepted'] is False
assert failedProducts['error']=='''AttributeError("module 'os' has no attribute 'listxattr'")'''
from darwin_xattrs import DarwinXattrs
darwinXattrs=DarwinXattrs()
consumerBinding={'manifestSHA256':args.consumer_manifest_sha,'peerSHA256':args.consumer_peer_sha,'productsProducerSHA256':consumer['productsProducerSHA256'],'closedBuildGuardSHA256':consumer['closedBuildGuardSHA256'],'productsAdmissionSHA256':consumer['productsAdmissionSHA256'],'darwinXattrsSHA256':consumer['darwinXattrsSHA256']}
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
PHASE='products'
dependencyAuthorityRow=procedure['currentDependencies']
assert Path(dependencyAuthorityRow['path'])==E/'ACTUAL-DEPENDENCY-AUTHORITY.json'
DEPENDENCY_AUTHORITY=read_bound(dependencyAuthorityRow)
assert sha(E/'dependencies_authority.py')==procedure['dependenciesAuthoritySHA256']
from dependencies_authority import qualifications,authenticate_dependencies
HISTORICAL_RESOURCE=historical_resource_for_dependencies(currentAuthority['creator'],RESOURCE,DEPENDENCY_AUTHORITY)
DEPENDENCIES=qualifications(DEPENDENCY_AUTHORITY,HISTORICAL_RESOURCE)
assert binding['resolveQualificationSHA256']==DEPENDENCY_AUTHORITY['resolve']['qualification']['sha256']
assert binding['dependencyQualificationSHA256']==DEPENDENCY_AUTHORITY['a2ui']['qualification']['sha256']
assert sha(BR/'state.json')==buildSHA;build=json.loads((BR/'state.json').read_text())
assert build['status']=='BUILD_SUCCEEDED' and build['source']==binding['source'] and build['tree']==binding['tree'] and build['exit']==0 and not build['timedOut'] and build['termination']['owned_process_group_empty'] and build['allCommandGroupsClosed']
assert build['simulatorCleanup']['status']=='SHUTDOWN_CONFIRMED'
assert build['currentResourcesQualification']==currentAuthority['creator']['qualification'] and build['device']==RESOURCE['device']
assert build['deviceCreationAttempt']=='fresh-owned-resources-source06' and build['deviceCreationOccurredInThisAttempt'] is False
assert build['actualDependencyAuthority']['resolveQualification']==DEPENDENCY_AUTHORITY['resolve']['qualification']
assert build['actualDependencyAuthority']['dependencyQualification']==DEPENDENCY_AUTHORITY['a2ui']['qualification']
assert build['actualDependencyAuthority']['sha256']==dependencyAuthorityRow['sha256']
assert not os.path.lexists(source.parent) and not os.path.lexists(source)
ROOT_OUT.mkdir(mode=0o700);OUT=ROOT_OUT;safe=True;deadlineAll=time.monotonic()+600;CACHE=D;O=OUT
sys.path.insert(0,str(S/'Scripts/CI/SimulatorAcceptance'));from scaleway_release import capture_process
# Historical build groups are authenticated from closed receipts below.
childEnv=os.environ.copy();childEnv['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';childEnv['GIT_OPTIONAL_LOCKS']='0'
state={'status':'PREPARING_SEPARATE_RESTORED_CURRENT_PRODUCTS','phase':args.phase,'source':binding['source'],'buildReceiptSHA256':buildSHA,'sourcePlanSHA256':sha(SOURCE_PLAN),'producerSHA256':sha(__file__),'procedureManifestSHA256':sha(E/'MANIFEST.json'),'startedAtUTC':utc(),'stages':[],'newNativeBuildInvocations':0,'newTestInvocations':0}
state['postBuildConsumer']=consumerBinding
state['recreatedRoots']=RESOURCE['recreatedRoots'];state['historicalPackageCacheOwnership']=RESOURCE['packageCacheOwnership'];state['packageCacheOwnership']={'status':'CURRENT_CACHE_AUTHORITY_NOT_YET_AUTHENTICATED'};state['newResolveInvocations']=0
state['currentPackageCacheAuthority']=diagnosticPlan['currentPackageCacheAuthority'];state['currentCacheWitnesses']={}
state['freshCustodyAuthority']=diagnosticPlan['freshCustodyAuthority'];state['freshRuntimeOwnershipWitnesses']={}
assert set(state['recreatedRoots'])=={'derived','sources'}
def save():(ROOT_OUT/'STATE.json').write_text(json.dumps(state,indent=2,sort_keys=True)+'\n')

# Only observability is new: original equality assertions remain decisive.
diagnosticContext={};diagnosticEvidenceBytes=0
state['diagnosticSource']={'manifestSHA256':args.diagnostic_manifest_sha,'peerSHA256':args.diagnostic_peer_sha,'coordinationSHA256':args.coordination_sha}
state['diagnosticOnly']=False;state['UIAcceptanceGranted']=False;state['operationKind']='DISTINCT_RESTORATION_NOT_A_DIAGNOSTIC_READ'
state['originalFailedUIClosureSHA256']=sha(diagnosticRoot/'actual-ui03/CLOSURE.json')
state['savedManifestReferences']={}
def diagnostic_stage(stage,**fields):
 diagnosticContext.clear();diagnosticContext.update(stage=stage,**fields)
 state['diagnosticStage']=dict(diagnosticContext);save()
def diagnostic_path(path,relative,operation):
 diagnosticContext.update(path=str(path),relativePath=relative,operation=operation)
def save_diagnostic_manifest(label,value):
 global diagnosticEvidenceBytes
 assert label in {'preserved-before','restored-current','preserved-after'}
 path=ROOT_OUT/(label+'.json');h=hashlib.sha256();size=0
 try:
  with path.open('xb')as stream:
   for chunk in json.JSONEncoder(indent=2,sort_keys=True).iterencode(value):
    assert time.monotonic()<deadlineAll-5,'Original verification deadline while recording manifest'
    raw=chunk.encode();assert diagnosticEvidenceBytes+len(raw)<=SUCCESSOR['grant']['limits']['evidenceBytes'],'Coordinated diagnostic evidence capacity exceeded'
    stream.write(raw);h.update(raw);size+=len(raw);diagnosticEvidenceBytes+=len(raw)
   assert diagnosticEvidenceBytes+1<=SUCCESSOR['grant']['limits']['evidenceBytes']
   stream.write(b'\n');h.update(b'\n');size+=1;diagnosticEvidenceBytes+=1;stream.flush();os.fsync(stream.fileno())
 except BaseException:
  state['partialManifestRetained']={'path':str(path),'recordedBytes':size,'recordedSHA256':h.hexdigest(),'complete':False};raise
 row={'path':str(path),'sha256':h.hexdigest(),'bytes':size}
 state['savedManifestReferences'][label]=row;save();return row
def first_manifest_difference(expected,observed):
 # Values stay complete in the saved manifests; the state names the first unequal path/fields.
 before=expected['records'];after=observed['records']
 for relative in sorted(set(before)|set(after)):
  if relative not in before:return {'relativePath':relative,'kind':'unexpected-path'}
  if relative not in after:return {'relativePath':relative,'kind':'missing-path'}
  if before[relative]!=after[relative]:
   a=before[relative];b=after[relative]
   return {'relativePath':relative,'kind':'unequal-record','fields':[key for key in sorted(set(a)|set(b)) if (key in a)!=(key in b) or a.get(key)!=b.get(key)]}
 for key in sorted((set(expected)|set(observed))-{'records'}):
  if (key in expected)!=(key in observed) or expected.get(key)!=observed.get(key):return {'relativePath':None,'kind':'unequal-summary','field':key}
 assert expected==observed
 return None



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


def file_hash(path):
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC)
 try:
  before=os.fstat(fd);assert stat.S_ISREG(before.st_mode);h=hashlib.sha256()
  while True:
   block=os.read(fd,1024*1024)
   if not block:break
   h.update(block)
  after=os.fstat(fd)
  assert (before.st_dev,before.st_ino,before.st_size,before.st_mtime_ns,before.st_ctime_ns)==(after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns)
  return h.hexdigest()
 finally:os.close(fd)
def manifest(root):
 records={}
 def visit(path,relative):
  assert time.monotonic()<deadlineAll-5,'Bounded complete Products readback deadline'
  diagnostic_path(path,relative,'lstat-before')
  before=path.lstat();mode=before.st_mode
  diagnostic_path(path,relative,'xattrs-before')
  attrs={name:base64.b64encode(value).decode()for name,value in darwinXattrs.read(path,deadlineAll-5).items()}
  row={'mode':stat.S_IMODE(mode),'uid':before.st_uid,'gid':before.st_gid,'mtimeNs':before.st_mtime_ns,'flags':getattr(before,'st_flags',0),'xattrs':attrs}
  if stat.S_ISLNK(mode):
   diagnostic_path(path,relative,'symlink-target');row.update(kind='symlink',target=os.readlink(path))
  elif stat.S_ISREG(mode):
   diagnostic_path(path,relative,'file-bytes');row.update(kind='file',bytes=before.st_size,sha256=file_hash(path))
  else:
   diagnostic_path(path,relative,'directory-kind');assert stat.S_ISDIR(mode),str(path);row['kind']='directory'
   for child in sorted(path.iterdir(),key=lambda x:x.name):visit(child,child.relative_to(root).as_posix())
  diagnostic_path(path,relative,'lstat-after-and-identity')
  after=path.lstat()
  assert (before.st_dev,before.st_ino,before.st_mode,before.st_size,before.st_mtime_ns,before.st_ctime_ns)==(after.st_dev,after.st_ino,after.st_mode,after.st_size,after.st_mtime_ns,after.st_ctime_ns)
  diagnostic_path(path,relative,'xattrs-after-and-equality')
  assert attrs=={name:base64.b64encode(value).decode()for name,value in darwinXattrs.read(path,deadlineAll-5).items()}
  diagnostic_path(path,relative,'record-complete')
  records[relative]=row
 visit(root,'.')
 return {'records':records,'entries':len(records),'files':sum(r['kind']=='file'for r in records.values()),'logicalBytes':sum(r.get('bytes',0)for r in records.values())}
def source_guard(label):
 assert cap(['/usr/bin/git','-C',str(S),'rev-parse','HEAD'],label+'-head')==binding['source']
 assert cap(['/usr/bin/git','-C',str(S),'rev-parse','HEAD^{tree}'],label+'-tree')==binding['tree']
 assert cap(['/usr/bin/git','-C',str(S),'status','--porcelain=v1','--untracked-files=all'],label+'-clean')==''
 original_missing_roots_guard();package_cache_guard()
 state['closedBuildReceiptAuthentication']=verify_closed_build(build,buildSHA,deadlineAll);save()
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



lock=None;sourceBoundary=None;preservedBoundary=None;derivedFD=None;buildFD=None
try:
 state.update(tree=binding['tree'],sourceManifest=SUCCESSOR['grant']['sourceManifest'],sourcePeer=SUCCESSOR['grant']['sourcePeer'],
              sourcePlan=SUCCESSOR['grant']['sourcePlan'],executorOwner=SUCCESSOR['grant']['executorOwner'],
              originalFreshCustodyAuthority=diagnosticPlan['freshCustodyAuthority'],
              workspaceLock=P['roots']['workspaceLock'],workspaceLockHeldDuringMutation=False,
              newBuilds=0,newResolves=0,newUIInvocations=0,timestampNormalizations=0,
              preservedPayloadWrites=0,historicalEvidenceWrites=0,deletions=0,
              cloneSourceSHA256='621d93b167f7b5c7c41096a5ee345e6bb26a4859d31f3e4836ce935e5395e5e5',
              cloneFunctionSHA256='b90fbb9e3d55163961657691a89c6d0d4b644c3b4a39d0a7ec7093b02ebaf10b',
              restoreSource=str(preserved),restoreDestination=str(source),
              entry=fresh_entry(SUCCESSOR))
 save();diagnostic_stage('current-package-cache-authority')
 CURRENT_CACHE=authenticate_current_cache(diagnosticPlan['currentPackageCacheAuthority'],RESOURCE,deadlineAll-5)
 state['packageCacheOwnership']=CURRENT_CACHE['packageCacheOwnership'];state['currentCacheWitnesses']['before']=CURRENT_CACHE['currentWitness'];save()
 diagnostic_stage('source-before');source_guard('before')
 # Preserve the original four measured samples, 30 percent floor, growth/swap
 # reservation and complete original writer-observation logic.
 observer=Path('/Users/m1/builds/hanlin-integration-release-7d404929/tools/launch-original-ui-e4147889-attempt03.py')
 assert sha(observer)=='d29c6aa93e14cf8d523aa9caada77cc175639174367ab6ce830a61b4bfa7fba3'
 reader=runpy.run_path(observer)
 samples=[]
 for index in range(4):
  if index:time.sleep(10)
  assert time.monotonic()<deadlineAll-5
  samples.append(resource_sample());state['resourceSamples']=samples;save()
 rates=[];swap=[]
 for before,after in zip(samples,samples[1:]):
  dt=after['monotonic']-before['monotonic'];assert dt>=10 and before['pageSize']==after['pageSize']
  assert before['swapinsPages']<=after['swapinsPages'] and before['swapoutsPages']<=after['swapoutsPages']
  assert before['dispatchPressureLevel']!=4 and after['dispatchPressureLevel']!=4
  assert before['memoryFreePercent']>=30 and after['memoryFreePercent']>=30
  rates.append(max(0,before['freeBytes']-after['freeBytes'])/dt)
  swap.append(max(0,after['swapUsedBytes']-before['swapUsedBytes'],(after['swapoutsPages']-before['swapoutsPages'])*after['pageSize'])/dt)
 limits=SUCCESSOR['grant']['limits']
 assert limits['workSeconds']==600 and limits['outerSeconds']==660
 assert limits['newBytes']==512*1024**2 and limits['rssBytes']==1024**3
 assert limits['evidenceBytes']==32*1024**2 and limits['cloneSeconds']==110
 boundBytes=18978*16384+64*1024**2;assert boundBytes<=limits['newBytes']
 observedDisk=math.ceil(max(rates)*600);observedSwap=math.ceil(max(swap)*600)
 margin=512*1024**2
 requiredDisk=max(boundBytes+margin,limits['newBytes']+margin+diagnosticCoord['remainingFutureDiskBytes']+observedDisk)
 physical=int(subprocess.check_output(['/usr/sbin/sysctl','-n','hw.memsize'],text=True,timeout=10))
 assert diagnosticCoord['remainingAllocationsScope']=='OTHER_OWNERS_ONLY'
 requiredMemory=math.ceil(physical*30/100)+limits['rssBytes']+diagnosticCoord['remainingFutureRSSBytes']+observedSwap
 assert samples[-1]['freeBytes']>=requiredDisk and samples[-1]['memoryAvailableEstimateBytes']>=requiredMemory
 writers=writer_observation()
 assert shutil.disk_usage(B).free>=requiredDisk
 state['restorationAdmission']={'source':'Original measured predicates plus new finite Root allocation',
  'cloneMetadataBoundBytes':boundBytes,'requestedNewBytes':limits['newBytes'],'requestedRSSBytes':limits['rssBytes'],
  'actualFreeBytes':shutil.disk_usage(B).free,'requiredDiskBytes':requiredDisk,
  'requiredMemoryHeadroomBytes':requiredMemory,'ownRSSReservationBytes':limits['rssBytes'],
  'otherOwnersRSSReservationBytes':diagnosticCoord['remainingFutureRSSBytes'],'observedDiskGrowthReserveBytes':observedDisk,
  'observedSwapGrowthReserveBytes':observedSwap,'writerObservation':writers,
  'allocationIsMeasuredUse':False,'perProcessRSSMeasuredHere':False};save()
 diagnostic_stage('workspace-lock-acquisition')
 lockPath=Path(P['roots']['workspaceLock'])
 assert str(lockPath)=='/Users/m1/.local/state/mac-storage/locks/4ea2051dd05c608a53531aca.workspace.lock'
 assert lockPath.resolve(strict=True)==lockPath and not lockPath.is_symlink()
 lockFD=os.open(lockPath,os.O_RDWR|os.O_NOFOLLOW|os.O_CLOEXEC)
 lock=os.fdopen(lockFD,'r+')
 lockInfo=os.fstat(lock.fileno())
 assert stat.S_ISREG(lockInfo.st_mode) and lockInfo.st_uid==501 and lockInfo.st_nlink==1
 assert (lockInfo.st_dev,lockInfo.st_ino)==(lockPath.lstat().st_dev,lockPath.lstat().st_ino)
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 state['workspaceLockHeldDuringMutation']=True;save()
 assert not os.path.lexists(source.parent) and not os.path.lexists(source)
 state['currentBuildAbsentBeforeCreate']=True;state['productsDestinationExclusivelyAbsent']=True
 FRESH_CONTEXT=authenticate_fresh_custody(diagnosticPlan['freshCustodyAuthority'],args.consumer_manifest_sha,args.consumer_peer_sha,prior,deadlineAll-5)
 assert FRESH_CONTEXT['liveProductsEqualityGranted']is False
 historical=FRESH_CONTEXT['recordedSourcePhysicalBoundary']
 state['historicalSourcePhysicalBoundary']=historical
 expected=saved_object(FRESH_CONTEXT['fixedManifest'],deadlineAll-5)
 assert FRESH_CONTEXT['fixedManifest']['sha256']=='ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450'
 assert expected['entries']==len(expected['records'])==18978 and expected['files']==16112 and expected['logicalBytes']==3278085369
 state['readCost']={'entriesPerManifest':18978,'filesPerManifest':16112,'logicalBytesPerManifest':3278085369,
  'completeManifestReads':3,'completeManifestLogicalBytes':9834256107,'additionalCriticalFileReads':2*len(prior['files']),
  'cloneCopiedDataBytesMustBeZero':True}
 state['freshRuntimeOwnershipWitnesses']['before-products']=require_fresh_runtime_ownership(FRESH_CONTEXT,deadlineAll-5)
 preservedBoundary=FreshPreservedDirectoryGuard(preserved,deadlineAll-5)
 state['preservedPhysicalBefore']=preservedBoundary.observe();save()
 diagnostic_stage('preserved-before-clone')
 preservedBefore=manifest(preserved);save_diagnostic_manifest('preserved-before',preservedBefore)
 if preservedBefore!=expected:state['manifestMismatch']=first_manifest_difference(expected,preservedBefore);save()
 assert preservedBefore==expected;del preservedBefore
 # This is the original native clone function, extracted without executing its
 # observer's top-level code. No data-copy fallback or alternate primitive exists.
 cloneObserver=Path('/Users/m1/builds/hanlin-integration-release-7d404929/tools/observe-original-ui-d02febb3-attempt09.py')
 assert sha(cloneObserver)==state['cloneSourceSHA256']
 cloneText=cloneObserver.read_text();cloneAST=ast.parse(cloneText)
 nodes=[node for node in cloneAST.body if isinstance(node,ast.FunctionDef)and node.name=='native_clone']
 assert len(nodes)==1
 node=nodes[0];function=''.join(cloneText.splitlines(keepends=True)[node.lineno-1:node.end_lineno])
 assert hashlib.sha256(function.encode()).hexdigest()==state['cloneFunctionSHA256']
 def require(value,message):
  if not value:raise RuntimeError(message)
 cloneNamespace={'Path':Path,'ctypes':ctypes,'os':os,'time':time,'json':json,'datetime':datetime,'require':require,'utc':utc}
 exec(compile(function,str(cloneObserver),'exec'),cloneNamespace)
 assert source.parent.parent==D and D.resolve(strict=True)==D and not D.is_symlink()
 derivedFD=os.open(D,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC)
 derivedBefore=os.fstat(derivedFD)
 assert physical_identity(D)==RESOURCE['recreatedRoots']['derived']['identity']
 assert (derivedBefore.st_dev,derivedBefore.st_ino,derivedBefore.st_mode,derivedBefore.st_uid,derivedBefore.st_gid)==tuple(RESOURCE['recreatedRoots']['derived']['identity'][k]for k in ('device','inode','mode','uid','gid'))
 assert not os.path.lexists(source.parent) and not os.path.lexists(source)
 oldParent=historical['nativeRows']['parent'];oldSource=historical['nativeRows']['source']
 assert derivedBefore.st_dev==oldParent[0]==oldSource[0] and os.getuid()==oldParent[3]==oldSource[3]==501
 assert os.getegid()==oldParent[4]==oldSource[4]
 os.mkdir('Build',mode=stat.S_IMODE(oldParent[2]),dir_fd=derivedFD)
 state['buildDirectoryCreated']=True;save()
 buildFD=os.open('Build',os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC,dir_fd=derivedFD)
 buildBefore=os.fstat(buildFD)
 assert (buildBefore.st_dev,buildBefore.st_mode,buildBefore.st_uid,buildBefore.st_gid)==tuple(oldParent[i]for i in (0,2,3,4))
 assert (buildBefore.st_dev,buildBefore.st_ino)==(source.parent.lstat().st_dev,source.parent.lstat().st_ino)
 assert not os.path.lexists(source)
 preservedBoundary.observe()
 assert shutil.disk_usage(B).free>=requiredDisk
 diagnostic_stage('original-native-clone-preserved-to-current')
 state['cloneInvocationStarted']=True;save()
 state['cloneResult']=cloneNamespace['native_clone'](preserved,source,min(deadlineAll-30,time.monotonic()+110));save()
 assert (os.fstat(derivedFD).st_dev,os.fstat(derivedFD).st_ino)==(D.lstat().st_dev,D.lstat().st_ino)==(derivedBefore.st_dev,derivedBefore.st_ino)
 assert (os.fstat(buildFD).st_dev,os.fstat(buildFD).st_ino)==(source.parent.lstat().st_dev,source.parent.lstat().st_ino)==(buildBefore.st_dev,buildBefore.st_ino)
 sourceBoundary=SourceDirectoryGuard(source,deadlineAll-5)
 state['currentPhysicalBeforeVerification']=sourceBoundary.observe()
 for label in ('parent','source'):
  assert all(state['currentPhysicalBeforeVerification']['nativeRows'][label][i]==historical['nativeRows'][label][i]for i in (0,2,3,4))
 diagnostic_stage('restored-current-complete-manifest')
 current=manifest(source);save_diagnostic_manifest('restored-current',current)
 if current!=expected:state['manifestMismatch']=first_manifest_difference(expected,current);save()
 assert current==expected;del current
 diagnostic_stage('preserved-after-complete-manifest')
 preservedAfter=manifest(preserved);save_diagnostic_manifest('preserved-after',preservedAfter)
 if preservedAfter!=expected:state['manifestMismatch']=first_manifest_difference(expected,preservedAfter);save()
 assert preservedAfter==expected;del preservedAfter
 diagnostic_stage('original-critical-products')
 for name,digest in prior['files'].items():
  assert sha(source/name)==sha(preserved/name)==digest
 diagnostic_stage('source-after-verification');source_guard('after-verification')
 state['currentCacheWitnesses']['after-verification']=require_current_cache(CURRENT_CACHE,deadlineAll-5)
 state['freshRuntimeOwnershipWitnesses']['after-verification']=require_fresh_runtime_ownership(FRESH_CONTEXT,deadlineAll-5)
 state['currentPhysicalAfterVerification']=sourceBoundary.observe()
 state['preservedPhysicalAfter']=preservedBoundary.observe()
 assert state['currentPhysicalBeforeVerification']==state['currentPhysicalAfterVerification']
 assert state['preservedPhysicalBefore']==state['preservedPhysicalAfter']
 state['savedManifests']=state['savedManifestReferences']
 assert set(state['savedManifests'])=={'preserved-before','restored-current','preserved-after'}
 assert all(row['sha256']=='ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450'and row['bytes']==6977823 for row in state['savedManifests'].values())
 assert shutil.disk_usage(B).free>=margin+diagnosticCoord['remainingFutureDiskBytes']+observedDisk
 state.update(status='RESTORED_CURRENT_PRODUCTS_FIXED_AD0F',custodySHA256=sha(custodyPath),
  allInternalCommandsClosed=safe and not state.get('unsettledCaptures') and 'activeCommand'not in state and all(row['groupEmpty']and not row['timedOut']for row in state['stages']),
  historicalPhysicalBoundaryRetained=True,liveUIAcceptanceGranted=False)
except BaseException as error:
 # The unchanged clone may raise before returning its result. Retain only actual
 # result locals from that failed frame; never retry or infer success.
 if state.get('cloneInvocationStarted')and 'cloneResult'not in state:
  cursor=error.__traceback__
  while cursor is not None:
   if cursor.tb_frame.f_code.co_name=='native_clone':
    observed=cursor.tb_frame.f_locals.get('result')
    if isinstance(observed,dict):state['failedCloneObservedResult']=observed
   cursor=cursor.tb_next
 state.update(status='FAILED_PRESERVED',error=repr(error),diagnosticFailureContext=dict(diagnosticContext),diagnosticTraceback=traceback.format_exc(),
              partialDestinationRetained=os.path.lexists(source.parent))
finally:
 if preservedBoundary is not None:preservedBoundary.close()
 if sourceBoundary is not None:sourceBoundary.close()
 if buildFD is not None:os.close(buildFD)
 if derivedFD is not None:os.close(derivedFD)
 if lock is not None:fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
 state['allCommandGroupsClosed']=safe and not state.get('unsettledCaptures') and 'activeCommand'not in state and all(x['groupEmpty']and not x['timedOut']for x in state['stages'])
 if not state['allCommandGroupsClosed']:state['statusBeforeClosureFailure']=state['status'];state['status']='FAILED_PRESERVED'
 state['endedAtUTC']=utc();save();print(json.dumps(state))
sys.exit(0 if state['status']=='RESTORED_CURRENT_PRODUCTS_FIXED_AD0F'else 1)
