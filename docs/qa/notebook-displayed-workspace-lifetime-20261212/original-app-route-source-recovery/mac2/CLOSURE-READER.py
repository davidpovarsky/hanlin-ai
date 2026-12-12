import pathlib,json,hashlib,os,time,sys,importlib.util,base64
sys.dont_write_bytecode=True
helper=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6/retire-closed-native11-7d8-mac2-ui12ad-01-control/run_uikit4.py')
assert hashlib.sha256(helper.read_bytes()).hexdigest()=='6fd1f74ed5a78111368e8f1d8d15ebb58bf5f98a951faf5f4e1142b55c8a85ff'
spec=importlib.util.spec_from_file_location('original_source_read_closure',helper);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
root=pathlib.Path('/Users/m1/builds/notebook-editor-source-read-5d1c1ec6/original-full-application-route-read-mac2-01');ev=root/'evidence'
entry=json.loads((ev/'ENTRY.json').read_text());result=json.loads((ev/'RESULT.json').read_text());manifest=json.loads((ev/'SOURCE-MANIFEST.json').read_text())
assert result['helperUnchanged'] and len(manifest)==3
identities=[entry['identity']]
if result['closure'] is not None:
 closed=result['closure'];assert closed['childReaped'] and closed['ownedGroupClosed'] and not closed['timedOut'];identities.append(closed['identity'])
samples=[]
for _ in range(2):
 sample=[]
 for ident in identities:
  actual=m.process_identity(ident['pid'])
  try:os.killpg(ident['pgid'],0);group=True
  except ProcessLookupError:group=False
  sample.append({'identity':ident,'actualIdentity':actual,'groupExists':group});assert actual is None and not group
 samples.append(sample);time.sleep(.15)
packet_path=ev/(entry['phase']+'.log')
if result['returncode']==0:
 assert result['error'] is None and result['sourceUnchanged']
 source_packet=json.loads(packet_path.read_text())
 for row in source_packet['sourceFiles']:
  p=pathlib.Path(row['path'])
  if row['status']=='ABSENT':assert not p.exists() and not p.is_symlink()
  else:
   info=p.lstat();fields=[info.st_dev,info.st_ino,info.st_mode,info.st_uid,info.st_gid,info.st_size,info.st_mtime_ns]
   assert fields==row['identityBefore']==row['identityAfter']
   assert hashlib.sha256(p.read_bytes()).hexdigest()==row['actualSHA256']
disk=os.statvfs('/System/Volumes/Data')
receipt={'at':m.utc(),'status':'FULL_OWNED_SOURCE_READ' if result['returncode']==0 else 'FULL_REFUSED_SOURCE_READ','sourceCountExpected':3,'capturedExpectedSources':result['capturedExpectedSources'],'sourceBytesExpected':169839,'sourceIdentityAndBytesUnchanged':result['sourceUnchanged'],'originalHelperUnchanged':True,'samples':samples,'resultSHA256':hashlib.sha256((ev/'RESULT.json').read_bytes()).hexdigest(),'returnedRAMBytes':268435456,'returnedNEWReservationBytes':8388608,'freeDiskBytes':disk.f_bavail*disk.f_frsize,'noSignals':True,'foreignControllersExecuted':False,'readOnly':True,'wholeSeconds':time.time()-entry['startedEpoch'],'originalWholeBudgetSeconds':60}
assert receipt['wholeSeconds']<=60
(ev/'PHYSICAL-CLOSURE.json').write_text(json.dumps(receipt,sort_keys=True,indent=2)+'\n')
packet={}
for p in sorted(ev.iterdir()):
 assert p.is_file() and not p.is_symlink();data=p.read_bytes()
 packet[p.name]={'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'mode':p.stat().st_mode&0o777,'base64':base64.b64encode(data).decode()}
print(json.dumps({'receipt':receipt,'files':packet}))
