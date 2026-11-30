import os,sys,pathlib,json,hashlib,subprocess,time,datetime,signal,traceback,fcntl
stage=pathlib.Path('/Users/m1/builds/hanlin-two-wave-root-20261126');old=stage/'source';root=stage/'current-shortcut-migration-source'
source='6b5a334522e4229919667ad505edf2f537334fdf';prior='f45d6edcf20ab18f31fb7b25e33358754e3602d0'
proof=stage/'handoff/current-migration-6b5a-dependency-clone-r1';receipt=proof/'receipt.json'
assert proof.is_dir() and not receipt.exists()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
env=os.environ.copy();env['PATH']=str(stage/'tool-bin')+':/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin'
data={'status':'PREPARING','source':source,'oldSource':prior,'startedAt':now(),'phases':[],'nativeExecuted':False,'originalPhaseHelperSHA256':'04bb829d8c52d50136f2387df839fb31021d42260ef21f8c8f3a951cb2d18786','pinAuthoritySHA256':'6d246473c1eb752090afffea125ec78e5db86c1207bf103128eeeddb596990a5'}
pinRows=json.loads('[{"identity": "a2ui", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/a2ui", "revision": "3ed9601862ecc78027e20ac80ad8b1b98a5d9079"}, {"identity": "bitbytedata", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/BitByteData", "revision": "e1a5443be67daf0833cbb5f4fa3a06a265ca3105"}, {"identity": "corexlsx", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/CoreXLSX", "revision": "1391f3832ea2eeee5186ea8abb81ea49ed0609cc"}, {"identity": "equatable", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/equatable", "revision": "597c2bb34af0c51331eb3b5e705f942d8ee20daa"}, {"identity": "eventsource", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/eventsource", "revision": "e83f076811f32757305b8bf69ac92d05626ffdd7"}, {"identity": "hanlin-streaming-markdown", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/hanlin-streaming-markdown", "revision": "5cbb4b6c950051f98f02a0b0ae56756f5174a9b8"}, {"identity": "highlightswift", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/highlightswift", "revision": "99c431b38a1444a5fd6a4978307fbbefe3a7af53"}, {"identity": "ios-spm", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/ios-spm", "revision": "33605a91197dc86bd9f15fecaad6e897223caa8a"}, {"identity": "iosmath", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/iosMath", "revision": "ba9ab7729b151329c54fd895a7c1859981d9484c"}, {"identity": "latexswiftui", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/LaTeXSwiftUI", "revision": "c45e0fd45f64923c49c5904a9f9626bc8939f05f"}, {"identity": "llm.swift", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/LLM.swift", "revision": "4b2517839f24498bea0695bae8967b359b9a35c4"}, {"identity": "lrucache", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/LRUCache", "revision": "f0570e943ea4445d258113ba73f50cb2b7e564ac"}, {"identity": "markdownui", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/MarkdownUI", "revision": "5f613358148239d0292c0cef674a3c2314737f9e"}, {"identity": "mathjaxswift", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/MathJaxSwift", "revision": "e23d6eab941da699ac4a60fb0e60f3ba5c937459"}, {"identity": "networkimage", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/NetworkImage", "revision": "2849f5323265386e200484b0d0f896e73c3411b9"}, {"identity": "opentelemetry-swift-core", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/opentelemetry-swift-core", "revision": "c6fcee77cfc21ba400366f12475217c7b6e1d605"}, {"identity": "richtextkit", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/RichTextKit", "revision": "8aa44cfa645404ad84e52e3ab7723ecf4b82f92b"}, {"identity": "swcompression", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/SWCompression", "revision": "c729f0baa49e91bafef3921fea663db2b75acc46"}, {"identity": "swift-ai-sdk", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-ai-sdk", "revision": "abf0921c6e89e6521cc2b510ff11016b45a0ef08"}, {"identity": "swift-argument-parser", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-argument-parser", "revision": "6a52f3251125d74daf04fcbd5e6f08a75d074382"}, {"identity": "swift-atomics", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-atomics", "revision": "0442cb5a3f98ab802acb777929fdb446bda11a34"}, {"identity": "swift-cmark", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-cmark", "revision": "08ddb528923cc1a6527e02b7a1aee9e516ca749a"}, {"identity": "swift-collections", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-collections", "revision": "7b847a3b7008b2dc2f47ca3110d8c782fb2e5c7e"}, {"identity": "swift-html-entities", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-html-entities", "revision": "d8ca73197f59ce260c71bd6d7f6eb8bbdccf508b"}, {"identity": "swift-json-schema", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-json-schema", "revision": "c0a9375ea9cd3fd47d875c98ed7f027ea61c03cb"}, {"identity": "swift-log", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-log", "revision": "96a2f8a0fa41e9e09af4585e2724c4e825410b91"}, {"identity": "swift-markdown", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-markdown", "revision": "7d9a5ce307528578dfa777d505496bd5f544ad94"}, {"identity": "swift-nio", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-nio", "revision": "5e72fc102906ebe75a3487595a653e6f43725552"}, {"identity": "swift-sdk", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-sdk", "revision": "a0ae212ebf6eab5f754c3129608bc5557637e605"}, {"identity": "swift-syntax", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-syntax", "revision": "79e4b74a295b6eb74a8b585e3a39d29e70c1dbd1"}, {"identity": "swift-system", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-system", "revision": "c8a44d836fe7913603e246acab7c528c2e780168"}, {"identity": "swift-tree-sitter", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/swift-tree-sitter", "revision": "08ef81eb8620617b55b08868126707ad72bf754f"}, {"identity": "swiftdraw", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/SwiftDraw", "revision": "2a36e6ce369cbecdd031ee95f5b5b3faa69ef50f"}, {"identity": "swiftsoup", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/SwiftSoup", "revision": "bba848db50462894e7fc0891d018dfecad4ef11e"}, {"identity": "swiftui-shimmer", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/SwiftUI-Shimmer", "revision": "0226e21f9bf355d40e07e5f5e1c33679d50e167f"}, {"identity": "swiftyjson", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/SwiftyJSON", "revision": "b3dcd7dbd0d488e1a7077cb33b00f2083e382f07"}, {"identity": "tree-sitter", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/tree-sitter", "revision": "da6fe9beb4f7f67beb75914ca8e0d48ae48d6406"}, {"identity": "tree-sitter-bash", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/tree-sitter-bash", "revision": "a06c2e4415e9bc0346c6b86d401879ffb44058f7"}, {"identity": "xmlcoder", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/XMLCoder", "revision": "ca932442d7481700f5434a7b138c47dd42d9902b"}, {"identity": "yams", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/Yams", "revision": "a27b21e0c81c5bf42049b897a62aaf387e80f279"}, {"identity": "zipfoundation", "path": "/Users/m1/builds/hanlin-two-wave-root-20261126/source/build/SourcePackages/checkouts/ZIPFoundation", "revision": "02b6abe5f6eef7e3cbd5f247c5cc24e246efcfe0"}]')
def digest(p):
 with pathlib.Path(p).open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def free():
 s=os.statvfs('/System/Volumes/Data');return s.f_bavail*s.f_frsize
def save():
 t=receipt.with_suffix('.json.pending')
 try:t.write_text(json.dumps(data,indent=2)+'\n');os.replace(t,receipt);return True
 except OSError as e:data.setdefault('receiptWriteErrors',[]).append({'at':now(),'error':repr(e)});return False
def phase(name,args,cwd=root,timeout=600,phaseEnv=None):
 log=proof/(name+'.log')
 pdat={'name':name,'command':args,'cwd':str(cwd),'startedAt':now(),'log':str(log)}
 data['phases'].append(pdat);save()
 with log.open('w') as logf:
  proc=subprocess.Popen(args,cwd=cwd,env=phaseEnv or env,stdout=logf,stderr=subprocess.STDOUT,start_new_session=True)
  pdat['pid']=proc.pid;save();start=time.monotonic()
  try:
   while True:
    try:rc=proc.wait(timeout=10);break
    except subprocess.TimeoutExpired:
     current=free()
     pdat['lastObservation']={'at':now(),'freeBytes':current,'logBytes':log.stat().st_size}
     persisted=save()
     if current<750000000 or not persisted or time.monotonic()-start>timeout:
      pdat['outerStop']={'freeBytes':current,'receiptPersisted':persisted,'elapsedSeconds':time.monotonic()-start}
      os.killpg(proc.pid,signal.SIGTERM)
      try:rc=proc.wait(timeout=8)
      except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);rc=proc.wait()
      break
  except BaseException:
   if proc.poll() is None:
    os.killpg(proc.pid,signal.SIGTERM)
    try:proc.wait(timeout=8)
    except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);proc.wait()
   raise
 pdat.update({'exitCode':rc,'finishedAt':now(),'logSHA256':digest(log)})
 save()
 if rc or pdat.get('outerStop'):raise RuntimeError({'phase':name,'exitCode':rc,'stop':pdat.get('outerStop')})
 return log.read_text(errors='replace')
def git(path,*args):
 p=subprocess.run(['/usr/bin/git','-C',str(path),*args],capture_output=True,text=True,timeout=30)
 assert p.returncode==0,{'path':str(path),'args':args,'exitCode':p.returncode,'stderr':p.stderr}
 return p.stdout.strip()
def old_guard():
 return {'head':git(old,'rev-parse','HEAD'),'status':git(old,'status','--porcelain=v1','--untracked-files=no'),'indexSHA256':digest(old/'.git/index'),'rootInode':old.stat().st_ino,'productsInode':pathlib.Path('/Users/m1/caches/DerivedData/hanlin-two-wave-root-20261126/Build/Products').stat().st_ino}
def pins_at(base):
 resolved=json.loads((base/'AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved').read_text());pins={x['identity']:x['state']['revision'] for x in resolved['pins']}
 assert len(pins)==len(pinRows)==41 and set(pins)=={x['identity'] for x in pinRows}
 rows=[]
 for row in pinRows:
  rel=pathlib.Path(row['path']).relative_to(old);p=base/rel
  assert p.is_dir() and not p.is_symlink() and p.resolve()==p
  head=git(p,'rev-parse','HEAD');status=git(p,'status','--porcelain=v1','--untracked-files=no')
  assert head==pins[row['identity']]==row['revision'] and not status,{'path':str(p),'head':head,'status':status}
  rows.append({'identity':row['identity'],'path':str(p),'revision':head,'clean':True})
 return rows
locks=[]
try:
 assert os.getuid()==501 and git(root,'rev-parse','HEAD')==source
 assert not git(root,'status','--porcelain=v1','--untracked-files=no')
 for name in ['/Users/m1/caches/hanlin-two-wave-native-app.lock','/Users/m1/caches/.scaleway-cache-maintenance.lock']:
  f=open(name,'a+');fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
 data['freeBefore']=free();data['oldBefore']=old_guard();assert data['oldBefore']['head']==prior and not data['oldBefore']['status']
 authorities=['AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved','Scripts/Expo/package.json','Scripts/Expo/package-lock.json','Scripts/Expo/dependency-lock.json','Scripts/Expo/prepare-ios-dependencies.mjs','Scripts/Expo/build-original-expo-source.mjs','Scripts/Expo/build-original-widget-runtime.mjs','Scripts/NativeScript/package.json','Scripts/NativeScript/package-lock.json','Scripts/NativeScript/dependency-lock.json','Scripts/NativeScript/prepare-ios-dependencies.mjs','Scripts/NativeScript/build-metadata-tool.py','Scripts/MiniApps/install-tooling.mjs']
 data['unchangedCacheAuthorities']=[]
 for rel in authorities:
  a=digest(old/rel);b=digest(root/rel);assert a==b,{'path':rel,'old':a,'current':b}
  data['unchangedCacheAuthorities'].append({'path':rel,'sha256':b})
 data['oldPinsBefore']=pins_at(old);save()
 cloneRoots=['Scripts/Expo/node_modules','Scripts/NativeScript/node_modules','build/SourcePackages','build/nativescript-metadata-tool','Packages/HanlinNativeScriptRuntime/Artifacts','Packages/HanlinExpoRuntime/Artifacts']
 for n,rel in enumerate(cloneRoots,1):
  sourceRoot=old/rel;destination=root/rel
  assert sourceRoot.is_dir() and not sourceRoot.is_symlink() and sourceRoot.resolve()==sourceRoot
  assert not destination.exists() and not destination.is_symlink(),str(destination)
  destination.parent.mkdir(parents=True,exist_ok=True)
  assert not git(root,'ls-files','--',rel),'Cache destination unexpectedly contains tracked files'
  phase(str(n).zfill(2)+'-clone-'+rel.replace('/','-'),['/bin/cp','-cRp',str(sourceRoot),str(destination)],timeout=300)
  assert destination.is_dir() and destination.resolve()==destination and destination.stat().st_ino!=sourceRoot.stat().st_ino
 data['currentPins']=pins_at(root);data['oldPinsAfter']=pins_at(old);assert data['oldPinsAfter']==data['oldPinsBefore']
 data['toolingReceiptPairs']=[]
 for engine in ['Expo','NativeScript']:
  rel='Scripts/'+engine+'/node_modules/.hanlin-miniapp-install.json';assert digest(old/rel)==digest(root/rel)
  data['toolingReceiptPairs'].append({'path':rel,'sha256':digest(root/rel)})
 data['oldAfter']=old_guard();assert data['oldBefore']==data['oldAfter'],'Old source/products changed'
 assert not git(root,'status','--porcelain=v1','--untracked-files=no')
 data['status']='SIX_DEPENDENCY_CACHE_ROOTS_INDEPENDENTLY_CLONED_41_PINS_EXACT'
except BaseException as e:
 data['status']='FAILED';data['error']=repr(e);data['traceback']=traceback.format_exc()
finally:
 data['finishedAt']=now();data['freeAfter']=free();save()
 for f in reversed(locks):fcntl.flock(f,fcntl.LOCK_UN);f.close()
 print(json.dumps({'status':data['status'],'source':source,'receipt':str(receipt),'receiptSHA256':digest(receipt),'freeBefore':data.get('freeBefore'),'freeAfter':data['freeAfter'],'phases':len(data['phases']),'error':data.get('error')}),flush=True)
if data['status']!='SIX_DEPENDENCY_CACHE_ROOTS_INDEPENDENTLY_CLONED_41_PINS_EXACT':raise SystemExit(1)
