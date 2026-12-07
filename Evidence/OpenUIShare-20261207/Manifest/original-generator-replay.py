import pathlib,subprocess,json,hashlib,stat,sys,importlib.util,copy,datetime,tarfile,io
root=pathlib.Path('/mnt/development/projects/worktrees/hanlin-shortcuts-integrated-3be487f3')
proof=root/'Evidence/OpenUIShare-20261207/Manifest'
proof.mkdir(parents=True,exist_ok=True)
oldpath='Evidence/ShortcutsShare-20261207/native-manifests-final.json'
oldraw=subprocess.run(['git','-C',str(root),'show','HEAD:'+oldpath],check=True,capture_output=True).stdout
old=json.loads(oldraw)
native=pathlib.Path('/mnt/development/projects/shortcuts-lab-native-3be487f3/appextensions-manifest-5b96')
new=json.loads((native/'dump-package.json').read_bytes())
receipt=json.loads((native/'EXECUTION.json').read_bytes())
allman={};verified=[];relocations=[0]
def relocate(v,prefix):
 if isinstance(v,str):
  if prefix+'/' in v or v==prefix:
   relocations[0]+=v.count(prefix)
   return v.replace(prefix,str(root))
  return v
 if isinstance(v,list):return [relocate(x,prefix) for x in v]
 if isinstance(v,dict):return {k:relocate(x,prefix) for k,x in v.items()}
 return v
for item in old['results']:
 path=item['path']
 if path in {'Packages/HanlinAppExtensionsSDK/Package.swift','Packages/HanlinPresentationSDK/Package.swift'}:continue
 assert item['exit']==0,path
 actual=hashlib.sha256((root/path).read_bytes()).hexdigest()
 assert actual==item['sourceSHA256'],(path,actual,item['sourceSHA256'])
 allman[str(pathlib.PurePosixPath(path).parent)]=relocate(item['manifest'],old['sourceRoot'])
 verified.append({'path':path,'sourceSHA256':actual,'evaluation':'existing-native-final'})
bundlepath='Evidence/TaskWorkspaceA2UI-20261207/Graph/native-graph-proof.tar.gz'
bundle=subprocess.run(['git','-C',str(root),'show','047aef7e6b2679ecf9ad089f4469479653b5481e:'+bundlepath],check=True,capture_output=True).stdout
assert hashlib.sha256(bundle).hexdigest()=='5f1090fd879c1d9ec57a97f375ca9d6d2684c820af252a9d31a2b73138ba4416'
archive=tarfile.open(fileobj=io.BytesIO(bundle))
graphinputs=json.loads(archive.extractfile('source/GRAPH-INPUTS.json').read())
entry=next(f for f in graphinputs['files'] if f['path']=='Packages/HanlinPresentationSDK/Package.swift')
actual=hashlib.sha256((root/entry['path']).read_bytes()).hexdigest()
assert actual==entry['sha256']=='ca35031cbb4e956f2580637bd049d1d7ebb0db914d6b4cf87008c43e836565f4'
found=False
for member in archive.getnames():
 if '/native-manifests/' in member and member.endswith('.stdout.json'):
  raw=archive.extractfile(member).read();manifest=json.loads(raw)
  if manifest.get('name')=='HanlinPresentationSDK':
   rn=member.replace('.stdout.json','.receipt.json');rr=json.loads(archive.extractfile(rn).read())
   assert rr['exit']==0 and hashlib.sha256(raw).hexdigest()==rr['stdoutSHA256']
   prefix=rr['args'][rr['args'].index('--package-path')+1].removesuffix('/Packages/HanlinPresentationSDK')
   allman['Packages/HanlinPresentationSDK']=relocate(manifest,prefix)
   verified.append({'path':entry['path'],'sourceSHA256':actual,'evaluation':'existing-native-taskworkspace','archivePath':bundlepath,'archiveSHA256':hashlib.sha256(bundle).hexdigest(),'nativeReceiptMember':rn,'stdoutSHA256':rr['stdoutSHA256']})
   found=True
assert found
(proof/'PREVIOUS-INPUT-REJECTION.json').write_text(json.dumps({'status':'REJECTED_BEFORE_GENERATION','reason':'Older Share native receipt matched 25 unchanged manifests but retained a pre-TaskWorkspace PresentationSDK manifest. Its hash check rejected that stale input before graph output mutation. Corrected replay reuses the separately source-verified original TaskWorkspace native evaluation; no repeated native execution.','staleSourceSHA256':'630f2c7598429480ea3a598900d71a038345cde718b513d3c99e7704e6a2b6b5','currentSourceSHA256':actual},indent=2)+'\n')

assert hashlib.sha256((root/receipt['sourcePath']).read_bytes()).hexdigest()==receipt['sourceSHA256']
assert receipt['exitCode']==0 and receipt['ownGroupClosed'] and receipt['sourceStillExact']
assert hashlib.sha256((native/'dump-package.json').read_bytes()).hexdigest()==receipt['dumpSHA256']
allman['Packages/HanlinAppExtensionsSDK']=relocate(new,receipt['nativeSourceRoot'])
verified.append({'path':receipt['sourcePath'],'sourceSHA256':receipt['sourceSHA256'],'evaluation':'new-native-exact','receiptSHA256':hashlib.sha256((native/'EXECUTION.json').read_bytes()).hexdigest()})
sys.path.insert(0,str(root/'Scripts/SDK'))
import generate_manifest as g
original_generator=hashlib.sha256((root/'Scripts/SDK/generate_manifest.py').read_bytes()).hexdigest()
top=[p.parent.relative_to(root).as_posix() for p in sorted((root/'Packages').glob('*/Package.swift')) if p.parent.name not in {'HanlinSwiftUIBridgeGenerator','HanlinCoreAI'}]
assert set(top).issubset(allman)
def get_manifests(profile=g.DEFAULT_PROFILE):
 g.validate_profile(profile)
 assert profile==g.DEFAULT_PROFILE
 return [(folder,copy.deepcopy(allman[folder])) for folder in top]
def read_manifest(path):
 folder=path.relative_to(root).as_posix()
 assert folder in allman,folder
 return copy.deepcopy(allman[folder])
g.get_manifests=get_manifests
g.read_manifest=read_manifest
before_package=subprocess.run(['git','-C',str(root),'show','HEAD:Package.swift'],check=True,capture_output=True).stdout
before_receipt=subprocess.run(['git','-C',str(root),'show','HEAD:docs/agent-sdk/unified-package-manifest.json'],check=True,capture_output=True).stdout
text,new_receipt=g.generate()
assert '/Users/m1/builds/' not in text
prior=proof/'GENERATION.json'
if prior.exists() and not (proof/'GENERATION-PREFIX-INCOMPLETE.json').exists():
 data=json.loads(prior.read_text());data['status']='REJECTED_BY_INDEPENDENT_DIFF_REVIEW';data['reason']='Replay initially relocated standalone paths but missed -I and -F joined compiler flags. Original producer was unchanged; corrected replay replaces only each exact verified native root prefix including joined flags.';(proof/'GENERATION-PREFIX-INCOMPLETE.json').write_text(json.dumps(data,indent=2)+'\n')
assert set(new_receipt['inputs'])==set(json.loads(before_receipt)['inputs'])
(root/'Package.swift').write_text(text)
(root/'docs/agent-sdk/unified-package-manifest.json').write_text(json.dumps(new_receipt,ensure_ascii=False,indent=2)+'\n')
again,again_receipt=g.generate()
assert text==again and new_receipt==again_receipt
g.check_generated_outputs(text,new_receipt)
assert hashlib.sha256((root/'Scripts/SDK/generate_manifest.py').read_bytes()).hexdigest()==original_generator
for n in ['dump-package.json','dump-package.stderr.log','EXECUTION.json','MANIFEST.json','TRANSFER.json']:
 (proof/n).write_bytes((native/n).read_bytes())
(proof/'original-generator-replay.py').write_bytes(pathlib.Path(__file__).read_bytes())
result={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'sourceHeadBeforeCommit':subprocess.run(['git','-C',str(root),'rev-parse','HEAD'],capture_output=True,text=True,check=True).stdout.strip(),'nativeManifestInputs':len(verified),'newNativeEvaluations':1,'reusedNativeEvaluations':len(verified)-1,'allInputHashesMatch':True,'originalPriorNativeReceipt':oldpath,'originalPriorNativeReceiptSHA256':hashlib.sha256(oldraw).hexdigest(),'prefixOnlyRelocations':relocations[0],'sourceInputs':verified,'originalGeneratorSHA256':original_generator,'generatorUnmodified':True,'freshnessAndIdempotence':True,'rootManifestBeforeSHA256':hashlib.sha256(before_package).hexdigest(),'rootManifestSHA256':hashlib.sha256(text.encode()).hexdigest(),'receiptBeforeSHA256':hashlib.sha256(before_receipt).hexdigest(),'receiptSHA256':hashlib.sha256((root/'docs/agent-sdk/unified-package-manifest.json').read_bytes()).hexdigest(),'products':len(new_receipt['products']),'targets':new_receipt['targets'],'applicationSourceCount':new_receipt['applicationSourceCount'],'nativeRootEvaluation':'NOT_RUN','nativeCompilation':'NOT_RUN'}
(proof/'GENERATION.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({k:v for k,v in result.items() if k!='sourceInputs'}))
print(subprocess.run(['git','-C',str(root),'diff','--stat','--','Package.swift','docs/agent-sdk/unified-package-manifest.json'],capture_output=True,text=True,check=True).stdout)
