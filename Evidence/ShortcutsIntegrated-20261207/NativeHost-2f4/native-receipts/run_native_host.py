import pathlib,json,subprocess,hashlib,datetime,time,shutil,re,fcntl,os
p=pathlib.Path('/Users/m1/builds/shortcuts-host-policy-2f4-3be487f3');e=p/'evidence';native=p/'native'
manifest=json.loads((p/'source-manifest.json').read_text())
for row in manifest['sourceFiles']:assert hashlib.sha256((p/row['path']).read_bytes()).hexdigest()==row['sha256']
assert manifest['sdk']=='2f4d762e0270e3b8766777cceb8ced527080e0d0'
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
cache=pathlib.Path('/Users/m1/builds/shortcuts-compose-e74078ec-3be487f3/native/ios-module-cache');assert cache.exists()
free=shutil.disk_usage(p).free;assert free>=8*1024**3
mem=subprocess.check_output(['memory_pressure'],text=True);percent=int(re.search(r'free percentage:\s*(\d+)%',mem).group(1));assert percent>=20
native.mkdir();lock=open(p/'native-build.lock','a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
processes=[s for s in subprocess.check_output(['ps','-axo','pid,ppid,etime,%cpu,%mem,command'],text=True).splitlines() if 'swift-frontend ' in s or 'xcodebuild ' in s]
budget=1024**3
def size(root):return sum(f.stat().st_size for f in root.rglob('*') if f.is_file())
cacheBefore=size(cache)
plan={'owner':'/root/shortcuts_source','run':'chat-68001d29027445fdabfb6d110a8641a0','sdkSHA':manifest['sdk'],'rootHEAD':manifest['rootHEAD'],'sourceManifestSHA256':hashlib.sha256((p/'source-manifest.json').read_bytes()).hexdigest(),'scope':'Original package 2 targets/18Swift source files. Actual6 generated host bindings and primitive-only adapter. Full Hanlin delegate/app NOT_RUN.','sdkLanguageMode':'Original Package.swift swiftLanguageVersions [.v5], unchanged','consumerSwiftVersion':'6','interop':'default C++ gnu++20','target':'arm64-apple-ios27.0','jobs':1,'maximumAdditionalBytes':budget,'nativeOutputDirectory':str(native),'sharedCacheReuse':{'path':str(cache),'owner':'same internal worker previous compose/host qualification','bytesBefore':cacheBefore},'freeBefore':free,'memoryFreePercentage':percent,'otherNativeProcesses':processes,'xcode':subprocess.check_output(['xcodebuild','-version'],text=True),'swift':subprocess.check_output(['xcrun','swift','--version'],text=True),'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
(e/'native-plan.json').write_text(json.dumps(plan,indent=2)+'\n')
cmd=['/usr/bin/nice','-n','10','xcrun','swift','build','--package-path',str(p/'source/SDK'),'--scratch-path',str(native/'spm'),'--cache-path',str(native/'package-cache'),'--triple','arm64-apple-ios27.0','--sdk',sdk,'--jobs','1','-Xswiftc','-module-cache-path','-Xswiftc',str(cache)]
start=time.time();log=e/'sdk-build.log'
with log.open('wb') as stream:r=subprocess.run(cmd,stdout=stream,stderr=subprocess.STDOUT,timeout=300)
sdkResult={'command':cmd,'exit':r.returncode,'status':'PASS' if r.returncode==0 else 'FAIL','seconds':time.time()-start,'logSHA256':hashlib.sha256(log.read_bytes()).hexdigest(),'sdkSHA':manifest['sdk'],'BridgeSHA256':hashlib.sha256((p/'source/SDK/Sources/iTorahShortcutsKit/Bridge.swift').read_bytes()).hexdigest(),'nativeBytes':size(native),'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
(e/'sdk-build.json').write_text(json.dumps(sdkResult,indent=2)+'\n');print(json.dumps({'phase':'sdk-build',**sdkResult}),flush=True)
assert r.returncode==0,'Original SDK native build failed; no substitute modules'
assert size(native)+max(0,size(cache)-cacheBefore)<=budget,'Incremental native/cache budget exceeded; stop'
products=native/'spm/out/Products/Debug-iphoneos'
assert (products/'iTorahShortcutsKit.swiftmodule').exists() and (products/'iTorahShortcutsActions.swiftmodule').exists()
sources=[p/'source/Host'/n for n in ['HostBindings.swift','Pickers.swift','NativeData.swift','Devices.swift','Spotlight.swift','Diagnostics.swift','MiniAppsShortcutsNotificationPolicy.swift']]
cmd=['/usr/bin/nice','-n','10','xcrun','swiftc','-typecheck','-parse-as-library','-module-name','HanlinMiniApps','-swift-version','6','-target','arm64-apple-ios27.0','-sdk',sdk,'-cxx-interoperability-mode=default','-Xcc','-std=gnu++20','-D','HANLIN_MINIAPPS_SHORTCUTS','-I',str(products),'-F',str(products),'-module-cache-path',str(cache)]+[str(x) for x in sources]
start=time.time();log=e/'actual-host-typecheck.log'
with log.open('wb') as stream:r=subprocess.run(cmd,stdout=stream,stderr=subprocess.STDOUT,timeout=120)
text=log.read_text()
result={'status':'PASS' if r.returncode==0 else 'FAIL','command':cmd,'exit':r.returncode,'seconds':time.time()-start,'sourceHashes':{x.name:hashlib.sha256(x.read_bytes()).hexdigest() for x in sources},'sdkSHA':manifest['sdk'],'SDKBridgeSHA256':sdkResult['BridgeSHA256'],'logSHA256':hashlib.sha256(log.read_bytes()).hexdigest(),'errorCount':len(re.findall(r'error:',text)),'diagnostics':text[-12000:],'fullSharedDelegate':'NOT_RUN_REAL_APPLICATION_CLOSURE_NOT_VERIFIED','fullHanlinApp':'NOT_RUN','simulatorUsed':False,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeAfter':shutil.disk_usage(p).free,'nativeBytes':size(native),'appleCacheGrowth':size(cache)-cacheBefore}
for row in manifest['sourceFiles']:assert hashlib.sha256((p/row['path']).read_bytes()).hexdigest()==row['sha256']
result['sourceInputsUnchanged']=True
result['budgetStatus']='WITHIN' if result['nativeBytes']+max(0,result['appleCacheGrowth'])<=budget else 'EXCEEDED_REVIEW_REQUIRED'
(e/'actual-host-typecheck.json').write_text(json.dumps(result,indent=2)+'\n')
moduleFiles=[]
for f in products.rglob('*'):
 if f.is_file():
  b=f.read_bytes();moduleFiles.append({'path':str(f.relative_to(products)),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()})
(e/'native-products.json').write_text(json.dumps({'products':moduleFiles,'totalProductBytes':sum(x['bytes'] for x in moduleFiles)},indent=2)+'\n')
print(json.dumps({'phase':'actual-host-typecheck',**result}),flush=True)
raise SystemExit(r.returncode)
