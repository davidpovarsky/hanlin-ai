import pathlib,sys,importlib.util,hashlib,json,os,time,base64
sys.dont_write_bytecode=True
H=pathlib.Path('/Users/m1/builds/notebook-editor-uikit-5d1c1ec6/native-uikit-reload-ui01/run_uikit4.py')
assert hashlib.sha256(H.read_bytes()).hexdigest()=='b06485698cf0274ebe5705e14379e099e972cc08f2a169b04c5785132746f5fa'
spec=importlib.util.spec_from_file_location('original_uikit_read_return',H);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
E=H.parent.parent/'native-uikit-reload-ui01-current-capacity-read-20261212-01'
entry=json.loads((E/'ENTRY.json').read_text());result=json.loads((E/'RESULT.json').read_text())
process=json.loads((E/('PROCESS-'+entry['phase']+'.json')).read_text())
exitrow=json.loads((E/('OWNED-PHASE-EXIT-'+entry['phase']+'.json')).read_text())
assert exitrow['childReaped'] is True and exitrow['ownedGroupClosed'] is True and process['identity']==exitrow['identity']
identities=[entry['identity'],process['identity']]
samples=[]
for i in range(2):
 rows=[]
 for identity in identities:
  actual=m.process_identity(identity['pid'])
  group=m.group_exists(identity['pgid'])
  rows.append({'expectedIdentity':identity,'actualIdentity':actual,'groupExists':group})
  assert actual is None and group is False
 samples.append({'at':m.utc(),'rows':rows})
 if i==0:time.sleep(.15)
receipt={'at':m.utc(),'status':'FULL','readOutcome':result['status'],'nativeResultSHA256':hashlib.sha256((E/'RESULT.json').read_bytes()).hexdigest(),'samples':samples,'helperSHA256':hashlib.sha256(H.read_bytes()).hexdigest(),'returnedRAMBytes':268435456,'returnedNEWReservationBytes':33554432,'currentAllocationRAMBytes':0,'currentAllocationNEWBytes':0,'noSignalsByCloser':True,'locksOrLeasesAcquired':False,'guiJobSubmitted':False,'buildOrNativeEntered':False,'wholeElapsedSeconds':time.time()-entry['startedEpoch'],'originalWholeCeilingSeconds':60,'withinWholeCeiling':time.time()-entry['startedEpoch']<=60}
with (E/'PHYSICAL-CLOSURE.json').open('x') as f:f.write(json.dumps(receipt,indent=2)+'\n')
files={}
for p in sorted(E.iterdir()):
 assert p.is_file() and not p.is_symlink()
 b=p.read_bytes();files[p.name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'base64':base64.b64encode(b).decode()}
print(json.dumps({'closure':receipt,'files':files}),flush=True)
