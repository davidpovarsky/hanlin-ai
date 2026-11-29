import pathlib,subprocess,json,hashlib,os,fcntl,time,datetime,signal,traceback,zipfile,stat,shutil
stage=pathlib.Path('/Users/m1/builds/hanlin-two-wave-root-20261126');root=stage/'current-shortcut-migration-source';old=stage/'source'
source='6b5a334522e4229919667ad505edf2f537334fdf';prior='f45d6edcf20ab18f31fb7b25e33358754e3602d0'
proof=stage/'handoff/current-consumer-6b5a-original-r1';receipt=proof/'receipt.json';assert proof.is_dir() and not receipt.exists()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
archive=stage/'retained-runtime-bundles/full-icu-495347df/hanlin-runtime-c314b28a5a15c7c48fa9ad492e29e4fef3c8b4e235e6b7cd52703f458c86af95.zip'
env=os.environ.copy();env['PATH']=str(stage/'tool-bin')+':/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin'
env['RUNNER_TEMP']=str(stage/'current-consumer-6b5a-work-r1');env['RUNTIME_CORE_BUNDLE_ARCHIVE']=str(archive);env['HANLIN_RUN_LONG_JOBS']='1'
data={'status':'PREPARING','source':source,'oldSource':prior,'startedAt':now(),'phases':[],'route':'Original prepare-runtime-core.sh local exact-archive consumer; original nested Host/SDK preparation if its own equality guard requires it','outerPreparationEnvelopeSeconds':12600,'envelopeAuthority':'.github/workflows/validate-app-split.yml original paired210-minute outer job; no app build included or claimed in this preparation','continuousOriginalFloorBytes':750000000,'nativeAppBuilds':0,'simulatorTests':0}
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
def git(base,*args):
 p=subprocess.run(['/usr/bin/git','-C',str(base),*args],capture_output=True,text=True,timeout=30)
 assert p.returncode==0,{'args':args,'exitCode':p.returncode,'stderr':p.stderr}
 return p.stdout.strip()
def old_guard():
 app=pathlib.Path('/Users/m1/caches/DerivedData/hanlin-two-wave-root-20261126/Build/Products/Debug-iphonesimulator/HanlinMiniApps.app')
 return {'head':git(old,'rev-parse','HEAD'),'status':git(old,'status','--porcelain=v1','--untracked-files=no'),'indexSHA256':digest(old/'.git/index'),'rootInode':old.stat().st_ino,'productsInode':app.parent.parent.stat().st_ino,'appInode':app.stat().st_ino,'oldHostSHA256':digest(old/'AI_HLY/RuntimeHostResources.zip'),'oldAppHostSHA256':digest(app/'RuntimeHostResources.zip')}
locks=[];documents=['docs/miniapp-sdk/source-inventory.json','docs/miniapp-sdk/MANIFEST_REFERENCE.md','docs/miniapp-sdk/extension-reachability.json','docs/miniapp-sdk/extension-reachability.md']
try:
 assert os.getuid()==501
 for name,mode in [('/Users/m1/caches/hanlin-two-wave-native-app.lock',fcntl.LOCK_EX),('/Users/m1/caches/.scaleway-cache-maintenance.lock',fcntl.LOCK_SH)]:
  f=open(name,'a+');fcntl.flock(f,mode|fcntl.LOCK_NB);locks.append(f)
 assert git(root,'rev-parse','HEAD')==source and not git(root,'status','--porcelain=v1','--untracked-files=no')
 data['oldBefore']=old_guard();assert data['oldBefore']['head']==prior and not data['oldBefore']['status']
 data['dependencyCloneReceiptSHA256']=digest(stage/'handoff/current-migration-6b5a-dependency-clone-r1/receipt.json')
 assert json.loads((stage/'handoff/current-migration-6b5a-dependency-clone-r1/receipt.json').read_text())['status']=='SIX_DEPENDENCY_CACHE_ROOTS_INDEPENDENTLY_CLONED_41_PINS_EXACT'
 assert digest(archive)=='74140310a4d93cddadff96cc4798b5539479a1830c3efd6d85ac7b7ad720ac8c' and archive.stat().st_size==177484052
 data['archive']={'path':str(archive),'sha256':digest(archive),'bytes':archive.stat().st_size,'producerRun':46130310047,'producerSource':'d4d1b5e14e9f418e33878539b4e64642896dd3b2'}
 data['scriptAuthorities']={}
 for rel,expected in {'Scripts/Runtime/prepare-runtime-core.sh':'1ff99fabcbf8f40d515f3f1b944299286c1094a19520f9892a97f99cf8b64540','Scripts/Runtime/prepare-runtime-host.sh':'af0fda26d53a6b72b495a73e104835af176dccfc39cda2d5bcfffa3f7a04cbd6','Scripts/Runtime/runtime_host_archive.py':'c446a8bcd0bebb30193eab35e6588662d9c989c4e656be020259a94428c0c8c6','Scripts/MiniApps/stage-sdk.mjs':'60b6b9496330d4605f60f56587170b06c7eced31a6b3d79ef04aa8faa548022c','RuntimeDependencies.lock.json':'960182a31c900c8625863f131e57ed03b2725ae4798caf3e357fc776b5d83b9d'}.items():
  actual=digest(root/rel);assert actual==expected,rel;data['scriptAuthorities'][rel]=actual
 assert digest((stage/'tool-bin/node').resolve())=='336b5b3ebc5deb86df842102b20b6e4761605b7a667823e68dda7761b91a161b'
 data['documentsBefore']={rel:digest(root/rel) for rel in documents}
 with zipfile.ZipFile(archive) as z:
  runtimeExpanded=sum(i.file_size for i in z.infolist() if not i.is_dir())
  info=z.getinfo('RuntimeHostResources.zip')
  hostBytes=info.file_size
  # This is preparation footprint only. App/Simulator admission is separate.
  data['capacity']={'runtimeExpandedBytes':runtimeExpanded,'runtimeArchiveBytes':archive.stat().st_size,'hostArchiveBytes':hostBytes,'basis':'Two full native-payload expansions/copies plus original Host preparation historical2.5GB estimate and original750MB phase reserve; no native app admission implied','requiredAtAdmissionBytes':2*runtimeExpanded+archive.stat().st_size+2500000000+750000000,'freeAtAdmission':free()}
 assert data['capacity']['freeAtAdmission']>=data['capacity']['requiredAtAdmissionBytes'],data['capacity']
 pathlib.Path(env['RUNNER_TEMP']).mkdir()
 data['status']='RUNNING_ORIGINAL_CONSUMER';save()
 phase('original-current-runtime-core',['/bin/bash','Scripts/Runtime/prepare-runtime-core.sh'],timeout=12600)
 host=root/'AI_HLY/RuntimeHostResources.zip';canonical=root/'build/runtime-host/RuntimeHostResources.zip'
 assert host.is_file()
 nodeFingerprint=phase('actual-node-fingerprint',[str(stage/'tool-bin/node'),'-p','JSON.stringify({versions:process.versions,platform:process.platform,arch:process.arch})'],timeout=30).strip()
 if canonical.is_file():
  assert digest(canonical)==digest(host)
  phase('original-current-host-reuse-validation',[str(stage/'tool-bin/python3'),'Scripts/Runtime/runtime_host_archive.py','reuse',str(canonical.parent),'--source-root',str(root/'AI_HLY/Downstream/RuntimeCore/Node/Host'),'--node-fingerprint',nodeFingerprint],timeout=180)
  data['hostMetadata']=json.loads((canonical.parent/'host-metadata.json').read_text())
 fingerprint=json.loads(phase('original-current-sdk-fingerprint',[str(stage/'tool-bin/node'),'Scripts/MiniApps/stage-sdk.mjs','--fingerprint','--repository',str(root)],timeout=150))
 with zipfile.ZipFile(host) as z:
  info=next(i for i in z.infolist() if i.filename.lstrip('./')=='MiniAppSDK/miniapp-sdk.json');raw=z.read(info);manifest=json.loads(raw)
  assert manifest['inputSHA256']==fingerprint['sha256'] and manifest['sourceInputs']==fingerprint['files'] and len(fingerprint['files'])==396
  (proof/'actual-miniapp-sdk.json').write_bytes(raw)
 data['host']={'path':str(host),'canonicalPath':str(canonical),'bytes':host.stat().st_size,'sha256':digest(host)}
 data['sdk']={'manifestPath':str(proof/'actual-miniapp-sdk.json'),'manifestSHA256':digest(proof/'actual-miniapp-sdk.json'),'inputSHA256':fingerprint['sha256'],'sourceInputs':len(fingerprint['files']),'files':len(manifest['files'])}
 (proof/'actual-sdk-fingerprint.json').write_text(json.dumps(fingerprint,indent=2)+'\n')
 data['preparedNode']={}
 for rel in ['Vendor/NodeMobile/NodeMobile.xcframework/ios-arm64/NodeMobile.framework/NodeMobile','Vendor/NodeMobile/NodeMobile.xcframework/ios-arm64-simulator/NodeMobile.framework/NodeMobile']:
  p=root/rel;data['preparedNode'][rel]={'bytes':p.stat().st_size,'sha256':digest(p)}
 assert list(data['preparedNode'].values())[0]['sha256']=='ef6d5474b4cabeb359a1a3167a2eadc2218601ea0615e5f77856c28b784a0235'
 assert list(data['preparedNode'].values())[1]['sha256']=='353324c68fe2dc42053477277fdc4cc48147a381b8b507f041e64f1201b293f0'
 data['consumerRuntimeManifestSHA256']=digest(root/'AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json');assert data['consumerRuntimeManifestSHA256']=='4960195c2901c1d2acfb8d7604fdaa5382b88aae9cfe9e95e6fa990d30ca2b63'
 changed=git(root,'diff','--name-only').splitlines();assert set(changed)<=set(documents),changed
 data['generatedDocumentDelta']=[]
 for rel in changed:
  p=root/rel;dst=proof/'generated-documents'/rel;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(p,dst)
  data['generatedDocumentDelta'].append({'path':rel,'beforeSHA256':data['documentsBefore'][rel],'afterSHA256':digest(p),'bytes':p.stat().st_size})
 patch=subprocess.check_output(['/usr/bin/git','-C',str(root),'diff','--binary','--abbrev=8'],timeout=30);(proof/'generated-documents.patch').write_bytes(patch)
 assert git(root,'rev-parse','HEAD')==source and not git(root,'diff','--cached','--name-only')
 data['oldAfter']=old_guard();assert data['oldAfter']==data['oldBefore'],'Protected old source/app changed'
 data['status']='ORIGINAL_CURRENT_CONSUMER_SDK_AND_ICU_RESOURCES_PREPARED'
except BaseException as e:
 data['status']='FAILED';data['error']=repr(e);data['traceback']=traceback.format_exc()
finally:
 data['finishedAt']=now();data['freeAfter']=free();save()
 for f in reversed(locks):fcntl.flock(f,fcntl.LOCK_UN);f.close()
 print(json.dumps({'status':data['status'],'source':source,'receipt':str(receipt),'receiptSHA256':digest(receipt),'freeAfter':data['freeAfter'],'host':data.get('host'),'sdk':data.get('sdk'),'generatedDocumentDelta':data.get('generatedDocumentDelta'),'error':data.get('error')}),flush=True)
if data['status']!='ORIGINAL_CURRENT_CONSUMER_SDK_AND_ICU_RESOURCES_PREPARED':raise SystemExit(1)
