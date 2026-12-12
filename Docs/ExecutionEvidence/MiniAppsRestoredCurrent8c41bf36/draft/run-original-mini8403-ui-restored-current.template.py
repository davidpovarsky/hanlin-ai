import datetime,hashlib,json,os,pathlib,plistlib,re,signal,subprocess,sys,time,shutil
if sys.version_info < (3,12): os.execv('/opt/homebrew/opt/python@3.12/bin/python3.12',['python3.12',*sys.argv])
os.environ['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer'
os.environ['GIT_OPTIONAL_LOCKS']='0'
b=pathlib.Path('/Users/m1/builds/hanlin-miniapps-release-8c41bf36');root=b/'source';e=b/'evidence/mini8403-original-ui12-restored-current-runtime01'
sys.dont_write_bytecode=True;sys.path.insert(0,str(root/'Scripts/CI/SimulatorAcceptance'));from execution import finish_owned
assert hashlib.sha256((e/'plan.json').read_bytes()).hexdigest()=='__RUNTIME_PLAN_SHA256__'
plan=json.loads((e/'plan.json').read_text());storage=json.loads((b/'storage-plan-00d65457.json').read_text());derived=pathlib.Path(storage['derived'])
procedureRoot=b/'evidence/mini8403-original-bft-ui12-procedure-source13'
raw_sha=lambda p:hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
assert raw_sha(procedureRoot/'MANIFEST.json')==plan['sourceProcedureManifestSHA256']
procedure=json.loads((procedureRoot/'MANIFEST.json').read_text())
phaseBinding=b/'evidence/mini8403-restored-current-source01/ACTUAL-PHASE-BINDING.json'
assert raw_sha(phaseBinding)=='__RUNTIME_PHASE_BINDING_SHA256__'
phaseProof=json.loads(phaseBinding.read_text());assert phaseProof['runtimePlanSHA256']==raw_sha(e/'plan.json')
assert phaseProof['buildReceiptSHA256']=='__BUILD_RECEIPT_SHA256__' and phaseProof['productsCustodySHA256']=='__PRODUCTS_CUSTODY_SHA256__'
for row in procedure['procedureFiles']:
 assert raw_sha(procedureRoot/row['file'])==row['sha256']
 if not row['runtimeExpansionRequired']:assert raw_sha(b/row['installName'])==row['sha256']
SUCCESSOR_ROOT=b/'evidence/mini8403-restored-current-source01'
assert raw_sha(SUCCESSOR_ROOT/'successor_packet.py')=='e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52'
sys.path.insert(0,str(SUCCESSOR_ROOT))
from successor_packet import load_packet,require_phase_binding,fresh_entry
SUCCESSOR=load_packet(phaseProof['restoredCurrentConsumerBindingSHA256'],'consumer','runtime-template',time.monotonic()+30)
require_phase_binding(SUCCESSOR,phaseProof,plan)
consumerRoot=b/'evidence/mini8403-ui17-fresh-custody-source07'
assert raw_sha(consumerRoot/'MANIFEST.json')==phaseProof['uiConsumerManifestSHA256']==plan['uiConsumerManifestSHA256']
consumer=json.loads((consumerRoot/'MANIFEST.json').read_text())
assert consumer['schema']=='HANLIN_MINI_UI17_FRESH_CUSTODY_SOURCE_V1' and consumer['source']==plan['source'] and consumer['tree']==plan['tree']
assert consumer['originalBFTManifestSHA256']==raw_sha(procedureRoot/'MANIFEST.json')
for row in consumer['files']:
 path=consumerRoot/row['file'];assert path.is_file() and not path.is_symlink() and path.stat().st_size==row['bytes'] and raw_sha(path)==row['sha256']
assert raw_sha(consumerRoot/'REVIEW.json')==phaseProof['uiConsumerPeerSHA256']==plan['uiConsumerPeerSHA256']
consumerPeer=json.loads((consumerRoot/'REVIEW.json').read_text())
assert consumerPeer['status']=='SOURCE_PROCEDURE_PEER_PASS' and consumerPeer['source']==plan['source'] and consumerPeer['sourceManifestSHA256']==phaseProof['uiConsumerManifestSHA256']
for key in ['runtimeTemplateSHA256','runtimeAdmissionSHA256','runtimeRecipeSHA256','productsManifestSHA256','productsPeerSHA256','closedBuildGuardSHA256','runtimeFixtureSHA256','productsGateGuardSHA256','productsVerificationManifestSHA256','productsVerificationPeerSHA256','freshCustodyAuthoritySHA256']:
 assert consumerPeer[key]==consumer[key]
productsRoot=b/'evidence/mini8403-products13-fresh-custody-source01'
assert raw_sha(productsRoot/'MANIFEST.json')==consumer['productsManifestSHA256']==phaseProof['postBuildConsumerManifestSHA256']==plan['postBuildConsumerManifestSHA256']
assert raw_sha(productsRoot/'REVIEW.json')==consumer['productsPeerSHA256']==phaseProof['postBuildConsumerPeerSHA256']==plan['postBuildConsumerPeerSHA256']
productsConsumer=json.loads((productsRoot/'MANIFEST.json').read_text());productsPeer=json.loads((productsRoot/'REVIEW.json').read_text())
assert productsPeer['status']=='SOURCE_PROCEDURE_PEER_PASS' and productsPeer['source']==plan['source'] and productsPeer['sourceManifestSHA256']==consumer['productsManifestSHA256']
assert productsConsumer['schema']=='HANLIN_MINI_PRODUCTS13_FRESH_CUSTODY_SOURCE_V1' and productsConsumer['source']==plan['source'] and productsConsumer['originalBFTManifestSHA256']==raw_sha(procedureRoot/'MANIFEST.json')
for key in ['productsProducerSHA256','closedBuildGuardSHA256','productsAdmissionSHA256','darwinXattrsSHA256','currentCacheHelperSHA256','freshCustodyContractSHA256','planSHA256']:assert productsPeer[key]==productsConsumer[key]
assert productsConsumer['closedBuildGuardSHA256']==consumer['closedBuildGuardSHA256']
for row in productsConsumer['files']:
 path=productsRoot/row['file'];assert path.is_file() and not path.is_symlink() and path.stat().st_size==row['bytes'] and raw_sha(path)==row['sha256']
assert raw_sha(b/productsConsumer['productsInstallName'])==productsConsumer['productsProducerSHA256'] and raw_sha(b/consumer['runtimeAdmissionInstallName'])==consumer['runtimeAdmissionSHA256']
assert raw_sha(b/consumer['runtimeFixtureInstallName'])==consumer['runtimeFixtureSHA256']
assert raw_sha(consumerRoot/'products_gate_receipts.py')==consumer['productsGateGuardSHA256']
assert phaseProof['productsVerification']==consumer['productsVerification']
assert consumer['productsVerificationManifestSHA256']==consumer['productsVerification']['sourceManifest']['sha256']
assert consumer['productsVerificationPeerSHA256']==consumer['productsVerification']['sourcePeer']['sha256']
sys.path.insert(0,str(SUCCESSOR_ROOT));from restored_products_gate_receipts import products_gate_context,qualify_products_gate
assert consumerPeer['currentCacheAuthoritySHA256']==consumer['currentCacheAuthoritySHA256']==raw_sha(consumerRoot/'current_cache_authority.py')=='a514986ebe6196bc9ee1fd7ad3e5490cfc5ec0c88e5c9b04ec6f7a20c7073913'
assert plan['currentPackageCacheAuthority']==phaseProof['currentPackageCacheAuthority']==consumer['currentPackageCacheAuthority']
assert plan['freshCustodyAuthority']==phaseProof['freshCustodyAuthority']==consumer['freshCustodyAuthority']
assert consumerPeer['freshCustodyAuthoritySHA256']==consumer['freshCustodyAuthoritySHA256']==consumer['freshCustodyAuthority']['sha256']
sys.path.insert(0,str(consumerRoot));from current_cache_authority import authenticate_current_cache,require_current_cache
CURRENT_CACHE=None
assert pathlib.Path(__file__)==b/'run-original-mini8403-ui-restored-current.py'
sys.path.insert(0,str(productsRoot));from closed_build_receipts import verify_closed_build,read_bound
consumerBinding={'manifestSHA256':consumer['productsManifestSHA256'],'peerSHA256':consumer['productsPeerSHA256'],'productsProducerSHA256':productsConsumer['productsProducerSHA256'],'closedBuildGuardSHA256':productsConsumer['closedBuildGuardSHA256'],'productsAdmissionSHA256':productsConsumer['productsAdmissionSHA256'],'darwinXattrsSHA256':productsConsumer['darwinXattrsSHA256']}
templateRow=[row for row in procedure['procedureFiles']if row['runtimeExpansionRequired']];assert len(templateRow)==1
assert raw_sha(procedureRoot/templateRow[0]['file'])==consumer['originalRuntimeTemplateSHA256']
assert raw_sha(consumerRoot/consumer['runtimeTemplate']['file'])==consumer['runtimeTemplateSHA256']
expectedRuntime=(SUCCESSOR_ROOT/'run-original-mini8403-ui-restored-current.template.py').read_text()
replacements={**phaseProof,'selfSHA256':raw_sha(phaseBinding)}
for token,key in procedure['runtimeBindingFields'].items():expectedRuntime=expectedRuntime.replace(token,replacements[key])
assert pathlib.Path(__file__).read_text()==expectedRuntime
if (e/'state.json').exists():raise RuntimeError('Refusing to overwrite an existing original runtime receipt; bind the successor to a new frozen candidate directory')
entry=fresh_entry(SUCCESSOR)
with (e/'CONSUMER-ENTRY.json').open('x')as entry_file:entry_file.write(json.dumps(entry,indent=2,sort_keys=True)+'\n')
state={'python':sys.version,'producerSHA256':raw_sha(__file__),'procedureManifestSHA256':raw_sha(procedureRoot/'MANIFEST.json'),'status':'STARTING','owner':SUCCESSOR['grant']['executorOwner'],'source':plan['source'],'device':plan['device'],'selection':plan['selection'],'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'commands':[]}
state['restoredCurrentAuthority']=phaseProof['restoredCurrentAuthority'];state['successorGrant']=SUCCESSOR['grantRef'];state['successorSource']={key:SUCCESSOR['grant'][key]for key in ('sourceManifest','sourcePeer','sourcePlan')}
state['postBuildConsumer']=consumerBinding;state['uiConsumerManifestSHA256']=phaseProof['uiConsumerManifestSHA256'];state['uiConsumerPeerSHA256']=phaseProof['uiConsumerPeerSHA256']
def digest(p):
 h=hashlib.sha256()
 with pathlib.Path(p).open('rb') as stream:
  for block in iter(lambda:stream.read(1024*1024),b''):h.update(block)
 return h.hexdigest()
def save(): (e/'state.json').write_text(json.dumps(state,indent=2)+'\n')
def command(label,argv,timeout=60,required=True):
 record={'label':label,'command':list(map(str,argv)),'started':datetime.datetime.now(datetime.timezone.utc).isoformat()};state['commands'].append(record);save()
 with (e/(label+'.log')).open('wb') as log:
  p=subprocess.Popen(record['command'],cwd=root,stdout=log,stderr=subprocess.STDOUT,start_new_session=True);record['pid']=p.pid;save()
  try:code=p.wait(timeout=timeout)
  except subprocess.TimeoutExpired:
   os.killpg(p.pid,signal.SIGTERM)
   try:code=p.wait(timeout=20)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);code=p.wait()
   record['timedOut']=True
 record['termination']=finish_owned(p)
 if record['termination']['owned_process_group_empty'] is not True:raise RuntimeError('Owned native process group did not close')
 record.update(exit=code,ended=datetime.datetime.now(datetime.timezone.utc).isoformat(),logSHA256=digest(e/(label+'.log')));save()
 data=(e/(label+'.log')).read_text(errors='replace')
 if required and code:raise RuntimeError(label+' failed exit '+str(code))
 return code,data
def unchanged_source():
 actual=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()
 if actual!=plan['source']:raise RuntimeError('Source HEAD changed')
 if subprocess.check_output(['git','status','--short'],cwd=root,text=True):raise RuntimeError('Frozen source is no longer clean')
 for name,expected in plan['inputs'].items():
  if digest(root/name)!=expected:raise RuntimeError('Selected original XCTest source changed')
booted=False
ownedDeviceVerified=False
try:
 unchanged_source()
 historicalCacheResource=read_bound(read_bound(procedure['currentResources'])['creator']['qualification'])
 CURRENT_CACHE=authenticate_current_cache(plan['currentPackageCacheAuthority'],historicalCacheResource,time.monotonic()+170)
 state['currentPackageCacheAuthority']=plan['currentPackageCacheAuthority'];state['currentCacheWitnesses']={'before-products':CURRENT_CACHE['currentWitness']};save()
 buildReceipt=b/'evidence/mini8403-original-bft-runtime13/state.json'
 if digest(buildReceipt)!='__BUILD_RECEIPT_SHA256__':raise RuntimeError('The fixed original successful build receipt changed')
 build=json.loads(buildReceipt.read_text())
 if build['status']!='BUILD_SUCCEEDED' or build['source']!=plan['source'] or build['exit']!=0 or build.get('timedOut'):raise RuntimeError('The bound original build has not succeeded')
 if build['termination']['owned_process_group_empty'] is not True:raise RuntimeError('Original build did not close its native process group')
 state['closedBuildReceiptAuthentication']=verify_closed_build(build,digest(buildReceipt),time.monotonic()+170);save()
 custodyPath=b/'evidence/mini8403-products13-fresh-custody-runtime01/PRODUCTS-CUSTODY.json'
 if digest(custodyPath)!='__PRODUCTS_CUSTODY_SHA256__':raise RuntimeError('Fixed current compiled Products custody changed')
 custody=json.loads(custodyPath.read_text())
 if custody['source']!=plan['source'] or custody['status']!='ORIGINAL_PRODUCTS_APFS_CUSTODY_VERIFIED' or custody['nativeReceiptSHA256']!=digest(buildReceipt):raise RuntimeError('Compiled Products source/build identity changed')
 for relative,expected in custody['files'].items():
  if digest(derived/'Build/Products'/relative)!=expected or digest(pathlib.Path(custody['preserved'])/relative)!=expected:raise RuntimeError('Current original compiled product or preserved custody changed')
 if custody['actualUITestBundle']['executableRelativePath'] not in custody['files']:raise RuntimeError('Actual compiled test executable is not bound')
 assert custody['postBuildConsumer']==consumerBinding and custody['closedBuildReceiptAuthentication']==state['closedBuildReceiptAuthentication']
 assert phaseProof['productsClosure']==plan['productsClosure'] and phaseProof['productsClosure']['path']==str(b/'evidence/mini8403-products13-fresh-custody01-actual-closure01/CLOSURE.json')
 productsClosed=read_bound(phaseProof['productsClosure'])
 assert productsClosed['status']=='ACTUAL_FRESH_PRODUCTS13_CUSTODY_CLOSED' and productsClosed['ProductsCustodyAccepted']is True and productsClosed['allOriginalCapturedGroupsClosed']is True
 assert productsClosed['source']==plan['source'] and productsClosed['manifest']['sha256']==consumer['productsManifestSHA256'] and productsClosed['peer']['sha256']==consumer['productsPeerSHA256']
 assert productsClosed['custody']['path']==str(custodyPath) and productsClosed['custody']['sha256']==digest(custodyPath) and productsClosed['rootExitCode']==0
 assert productsClosed['ownReader']['raw']['exit_code']==0 and productsClosed['ownReader']['raw']['termination']['owned_process_group_empty']is True
 assert productsClosed['custody']['path']==str(b/'evidence/mini8403-products13-fresh-custody-runtime01/PRODUCTS-CUSTODY.json')
 assert plan['freshCustodyAuthority']['sha256']=='852eb174595594735ed6a6718d8e3dd8a38c4dcac0b110f79879e7cd2ae76863'
 state['productsClosure']=phaseProof['productsClosure'];state['freshCustodyAuthority']=plan['freshCustodyAuthority'];save()
 fullManifestPath=pathlib.Path(custody['fullProductsManifest']['path'])
 if digest(fullManifestPath)!=custody['fullProductsManifest']['sha256']:raise RuntimeError('Full current compiled Products manifest changed')
 productsGateDeadline=time.monotonic()+180
 productsGateContext=products_gate_context(consumer,phaseProof,plan,productsGateDeadline)
 _,productsGateOutput=command('full-current-products-verification',[sys.executable,*productsGateContext['argvAfterPython']],180)
 state['productsVerification']=qualify_products_gate(productsGateContext,plan,state['commands'][-1],productsGateOutput,productsGateDeadline);save()
 assert state['productsVerification']['currentPackageCacheAuthority']==state['currentPackageCacheAuthority']
 assert state['productsVerification']['freshCustodyAuthority']==state['freshCustodyAuthority']
 assert state['productsVerification']['restoredCurrentAuthority']==state['restoredCurrentAuthority']
 state['buildReceiptSHA256']=digest(buildReceipt)
 state['productsCustodySHA256']=digest(custodyPath)
 state['supervisorExitStatus']='OBSERVED_EXIT_0'
 app=derived/'Build/Products/Debug-iphonesimulator/HanlinMiniApps.app';info=plistlib.loads((app/'Info.plist').read_bytes())
 if info.get('CFBundleIdentifier')!='com.itorah.hanlinminiapps' or info.get('CFBundleDisplayName')!='Hanlin MiniApps':raise RuntimeError('Original product identity mismatch')
 exe=info['CFBundleExecutable']
 if pathlib.Path(exe).name!=exe:raise RuntimeError('Invalid executable name')
 icon=info.get('CFBundleIcons',{}).get('CFBundlePrimaryIcon',{});assets=app/'Assets.car'
 if icon.get('CFBundleIconName')!='AppIcon' or not assets.is_file() or not assets.stat().st_size:raise RuntimeError('Original compiled app icon missing')
 _,arch=command('architectures',['xcrun','lipo','-archs',app/exe]);assert arch.strip().split()==['arm64']
 command('signature',['codesign','--verify','--deep','--strict',app],120)
 sys.path.insert(0,str(root/'Scripts/ProductSplit'));from simulator_entitlements import read_simulator_entitlements
 from audit_release_resources import product_roles
 from prepare_signed_products import exported_bundle_targets
 targets=exported_bundle_targets(app,{x[1] for x in product_roles('miniapps')})
 entitlement_source=root/'HanlinMiniAppsApp/HanlinMiniApps.entitlements';required_groups=plistlib.loads(entitlement_source.read_bytes())['com.apple.security.application-groups']
 proof=read_simulator_entitlements(app/exe);assert set(proof['entitlements'].get('com.apple.security.application-groups',[]))==set(required_groups)
 proof['sourceEntitlementsSHA256']=digest(entitlement_source);(e/'embedded-entitlements.json').write_text(json.dumps(proof,indent=2))
 _,loads=command('load-commands',['xcrun','otool','-l',app/exe]);rpaths=set(re.findall(r'cmd LC_RPATH\s+cmdsize \d+\s+path (\S+) \(offset',loads));assert {'@executable_path/Frameworks','@loader_path/Frameworks'}.issubset(rpaths)
 resources={}
 for name in json.loads((root/'docs/product-split/target-membership.json').read_text()).get('shared_resources',[]):
  source=root/name
  if source.suffix in {'.xcstrings','.xcassets'}:continue
  destination=app/source.name
  if not destination.is_file() or digest(source)!=digest(destination):raise RuntimeError('Original runtime resource missing or changed '+name)
  resources[name]=digest(source)
 descriptors=list((derived/'Build/Products').glob('HanlinMiniApps_*.xctestrun'));assert len(descriptors)==1
 descriptor=descriptors[0];doc=plistlib.loads(descriptor.read_bytes())
 targets_in_descriptor=[t for c in doc.get('TestConfigurations',[]) for t in c.get('TestTargets',[])]
 if not targets_in_descriptor:targets_in_descriptor=[v for k,v in doc.items() if isinstance(v,dict) and 'TestBundlePath' in v]
 ui=[t for t in targets_in_descriptor if t.get('BlueprintName')=='HanlinMiniAppsUITests'];assert len(ui)==1
 expected_path=str(ui[0].get('UITargetAppPath','')).replace('__TESTROOT__',str(descriptor.parent));assert pathlib.Path(expected_path).resolve()==app.resolve()
 shutil.copy2(descriptor,e/'original.xctestrun')
 state['product']={'path':str(app),'executable':exe,'executableSHA256':digest(app/exe),'assetsSHA256':digest(assets),'bundleIDs':sorted(targets),'runtimeResources':resources,'descriptor':str(descriptor),'descriptorSHA256':digest(descriptor),'signing':'Original ad-hoc simulator entitlements; distribution signing not claimed'}
 state['status']='PRODUCT_VERIFIED';save()
 udid=plan['device']['udid']
 _,device_raw=command('initial-device-state',['xcrun','simctl','list','devices','-j'],90)
 device_matches=[(runtime,device) for runtime,devices in json.loads(device_raw)['devices'].items() for device in devices if device['udid']==udid]
 assert len(device_matches)==1 and device_matches[0][0]==plan['device']['runtime'] and device_matches[0][1]['name']==plan['device']['name']
 device_state=device_matches[0][1]['state'];assert device_state in {'Booted','Shutdown'}
 state['initialOwnedDeviceState']=device_state;ownedDeviceVerified=True;save()
 if device_state!='Shutdown':raise RuntimeError('The fresh original owned simulator must be Shutdown before this runtime begins')
 command('runtime-preboot-admission',[sys.executable,SUCCESSOR_ROOT/'admit-original-mini8403-ui-restored-current.py','--phase','runtime-preboot','--binding-sha','__RUNTIME_PHASE_BINDING_SHA256__'],180)
 if device_state=='Shutdown': command('boot',['xcrun','simctl','boot',udid])
 booted=True
 command('boot-status',['xcrun','simctl','bootstatus',udid,'-b'],300)
 command('runtime-postboot-admission',[sys.executable,SUCCESSOR_ROOT/'admit-original-mini8403-ui-restored-current.py','--phase','runtime-postboot','--binding-sha','__RUNTIME_PHASE_BINDING_SHA256__'],180)
 command('install',['xcrun','simctl','install',udid,app],300)
 _,installed=command('installed-app',['xcrun','simctl','get_app_container',udid,'com.itorah.hanlinminiapps','app'],180)
 if digest(pathlib.Path(installed.strip())/exe)!=state['product']['executableSHA256']:raise RuntimeError('Installed original executable changed')
 command('initial-launch',['xcrun','simctl','launch',udid,'com.itorah.hanlinminiapps','-AppleLanguages','(en)','-AppleLocale','en_US'],120)
 containers={}
 for group in required_groups:
  _,data=command('group-'+group,['xcrun','simctl','get_app_container',udid,'com.itorah.hanlinminiapps',group],180)
  p=pathlib.Path(data.strip()).resolve(strict=True);assert p.is_dir();containers[group]=str(p)
 state['osAppGroupContainers']=containers
 command('initial-terminate',['xcrun','simctl','terminate',udid,'com.itorah.hanlinminiapps'],60)
 fixturePath=b/'evidence/native-widget1-00d65457/components-fixture-input.json'
 assert digest(fixturePath)=='0179974e3a85294dae3be2d4a808547d98b5e5590ec3b53fe6653e7366ae67a0'
 fixture=json.loads(fixturePath.read_text());assert digest(b/'evidence/native-failed2-provider05-98e55d85/fixtures/Hanlin-Expo-Widget-Components.hanlinExpo')==fixture['archive']['sha256']
 command('retained-fixture-staging',[sys.executable,SUCCESSOR_ROOT/'manage-original-mini8403-fixtures-restored-current.py','--successor-binding-sha',SUCCESSOR['grantRef']['sha256'],'--runtime-phase-sha','__RUNTIME_PHASE_BINDING_SHA256__','--runtime-plan-sha','__RUNTIME_PLAN_SHA256__','--mode','stage'],180)
 fixtureStage=e/'fixture-provider-stage/RESULT.json';fixtureProof=json.loads(fixtureStage.read_text())
 assert fixtureProof['status']=='EXACT_RETAINED_FIXTURES_STAGED' and fixtureProof['physicalFixtureAuthorityCount']==23 and fixtureProof['allOwnGroupsClosed'] is True
 assert fixtureProof['currentPackageCacheAuthority']==state['currentPackageCacheAuthority']
 state['actualFixtureStageSHA256']=digest(fixtureStage);save()
 state['currentCacheWitnesses']['before-tests']=require_current_cache(CURRENT_CACHE,time.monotonic()+170);save()
 unchanged_source();assert digest(descriptor)==state['product']['descriptorSHA256'];assert digest(app/exe)==state['product']['executableSHA256']
 argv=['xcodebuild','test-without-building','-xctestrun',str(descriptor),'-destination','platform=iOS Simulator,id='+udid+',arch=arm64','-parallel-testing-enabled','NO','-resultBundlePath',str(e/'P0.xcresult')]+['-only-testing:'+v for v in plan['selection']['selectors']]
 state['status']='TESTS_RUNNING';save();code,_=command('ui-tests',argv,1800,required=False);result=e/'P0.xcresult'
 if not result.exists():raise RuntimeError('Xcode did not produce the original P0 xcresult')
 command('retained-fixture-final-verification',[sys.executable,SUCCESSOR_ROOT/'manage-original-mini8403-fixtures-restored-current.py','--successor-binding-sha',SUCCESSOR['grantRef']['sha256'],'--runtime-phase-sha','__RUNTIME_PHASE_BINDING_SHA256__','--runtime-plan-sha','__RUNTIME_PLAN_SHA256__','--mode','verify','--stage-receipt-sha',state['actualFixtureStageSHA256']],180)
 finalFixture=e/'fixture-provider-verify/RESULT.json';finalProof=json.loads(finalFixture.read_text())
 assert finalProof['status']=='EXACT_RETAINED_FIXTURES_VERIFIED' and finalProof['physicalFixtureAuthorityCount']==23 and finalProof['allOwnGroupsClosed'] is True
 assert finalProof['currentPackageCacheAuthority']==state['currentPackageCacheAuthority']
 state['actualFinalFixtureSHA256']=digest(finalFixture);save()
 _,raw=command('summary',['xcrun','xcresulttool','get','test-results','summary','--path',result]);summary=json.loads(raw);state['summary']=summary
 _,raw=command('test-nodes',['xcrun','xcresulttool','get','test-results','tests','--path',result]);(e/'test-nodes.json').write_text(raw)
 selection_code,_=command('selected-execution',[sys.executable,'Scripts/CI/verify_selected_tests.py','--results',e/'test-nodes.json','--selectors',','.join(plan['selection']['selectors'])],required=False)
 command('attachments',['xcrun','xcresulttool','export','attachments','--path',result,'--output-path',e/'attachments'],120,required=False)
 passed=summary.get('passedTests',0);failed=summary.get('failedTests',0);skipped=summary.get('skippedTests',0);expected=plan['selection']['expectedTests']
 state['status']='P0_EXECUTED_PASS' if code==0 and selection_code==0 and passed==expected and failed==0 and skipped==0 and summary.get('expectedFailures',0)==0 else ('TEST_FAILED' if failed else 'INCOMPLETE_OR_INFRA_ERROR')
 unchanged_source()
 state['currentCacheWitnesses']['after-final-source']=require_current_cache(CURRENT_CACHE,time.monotonic()+170);save()
except BaseException as exc:
 state['error']=str(exc)
 if state.get('status') not in {'TEST_FAILED','INCOMPLETE_OR_INFRA_ERROR'}:state['status']='INFRA_ERROR'
finally:
 if ownedDeviceVerified:
  try:
   from execution import observe_owned_group
   cleanup={'status':'VERIFYING_EXACT_OWNED_DEVICE','udid':udid,'dataRetained':True}
   state['simulatorCleanup']=cleanup;save()
   cleanup['originalGroups']=[observe_owned_group(c['pid']) for c in state['commands'] if 'pid' in c]
   if any(g['state']!='EMPTY' for g in cleanup['originalGroups']):raise RuntimeError('Owned native group remains live before simulator shutdown')
   _,raw=command('owned-device-before-shutdown',['xcrun','simctl','list','devices','-j'],60)
   matches=[(runtime,device) for runtime,devices in json.loads(raw)['devices'].items() for device in devices if device['udid']==udid]
   if len(matches)!=1 or matches[0][0]!=plan['device']['runtime'] or matches[0][1]['name']!=plan['device']['name']:raise RuntimeError('Owned simulator identity changed before shutdown')
   cleanup['stateBefore']=matches[0][1]['state']
   if cleanup['stateBefore']=='Booted':command('owned-device-shutdown',['xcrun','simctl','shutdown',udid],120)
   elif cleanup['stateBefore']!='Shutdown':raise RuntimeError('Owned simulator is not in a known terminal state')
   _,raw=command('terminal-device-state',['xcrun','simctl','list','devices','-j'],60)
   matches=[(runtime,device) for runtime,devices in json.loads(raw)['devices'].items() for device in devices if device['udid']==udid]
   if len(matches)!=1 or matches[0][0]!=plan['device']['runtime'] or matches[0][1]['name']!=plan['device']['name'] or matches[0][1]['state']!='Shutdown':raise RuntimeError('Exact owned simulator shutdown was not confirmed')
   cleanup.update(status='SHUTDOWN_CONFIRMED',stateAfter='Shutdown',observedAtUTC=datetime.datetime.now(datetime.timezone.utc).isoformat())
  except BaseException as cleanupError:
   state['statusBeforeCleanupFailure']=state['status']
   state['status']='INFRA_ERROR'
   state['simulatorCleanup']={**state.get('simulatorCleanup',{}),'status':'FAILED','error':str(cleanupError)}
 state['allOwnedGroupsClosed']=all(c.get('termination',{}).get('owned_process_group_empty') is True for c in state['commands'])
 state['anyOwnedCommandTimedOut']=any(c.get('timedOut',False) for c in state['commands'])
 if not state['allOwnedGroupsClosed'] or state['anyOwnedCommandTimedOut']:
  state['statusBeforeTerminalProcessFailure']=state['status'];state['status']='INFRA_ERROR'
  state['terminalProcessFailure']={'allOwnedGroupsClosed':state['allOwnedGroupsClosed'],'anyOwnedCommandTimedOut':state['anyOwnedCommandTimedOut']}
 state['ended']=datetime.datetime.now(datetime.timezone.utc).isoformat();save()
 print(json.dumps({'status':state['status'],'error':state.get('error'),'summary':state.get('summary'),'evidence':str(e)}))
sys.exit(0 if state['status']=='P0_EXECUTED_PASS' else 1)
