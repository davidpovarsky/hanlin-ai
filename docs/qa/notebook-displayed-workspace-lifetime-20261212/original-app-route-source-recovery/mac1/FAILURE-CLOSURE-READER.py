import pathlib,sys,importlib.util,hashlib,json,os,time,base64
sys.dont_write_bytecode=True
helper=pathlib.Path('/Users/m1/builds/notebook-editor-uikit-5d1c1ec6/native-uikit-reload-ui01/run_uikit4.py')
assert hashlib.sha256(helper.read_bytes()).hexdigest()=='b06485698cf0274ebe5705e14379e099e972cc08f2a169b04c5785132746f5fa'
spec=importlib.util.spec_from_file_location('original_read_failure_closure',helper);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
ev=pathlib.Path('/Users/m1/builds/notebook-editor-uikit-5d1c1ec6/original-full-application-route-read-01/evidence')
entry=json.loads((ev/'ENTRY.json').read_text())
originals={}
closed=[]
for p in sorted(ev.iterdir()):
 if p.suffix=='.json':
  v=json.loads(p.read_text());originals[p.name]=v
  if isinstance(v,dict) and v.get('childReaped') is True and v.get('ownedGroupClosed') is True and 'identity' in v:closed.append((p.name,v))
assert len(closed)==1,[(k,list(v) if isinstance(v,dict) else str(type(v))) for k,v in originals.items()]
name,child=closed[0]
assert child['timedOut'] is False
identities=[entry['identity'],child['identity']]
samples=[]
for _ in range(2):
 rows=[]
 for ident in identities:
  actual=m.process_identity(ident['pid'])
  try:os.killpg(ident['pgid'],0);group=True
  except ProcessLookupError:group=False
  rows.append({'identity':ident,'actualIdentity':actual,'groupExists':group});assert actual is None and not group
 samples.append(rows);time.sleep(.15)
log=ev/(entry['phase']+'.log');logbytes=log.read_bytes()
assert b'FileNotFoundError' in logbytes and b'original_28_current_product.py' in logbytes
assert not (ev/'RESULT.json').exists()
disk=os.statvfs('/System/Volumes/Data')
receipt={'at':m.utc(),'status':'FULL_OWNED_SOURCE_READ_FAILED','readOutcome':'Exact supplied Mac1 first controller path was absent; no source bodies obtained. Original child read failed. Parent postcheck raised on same missing path before writing its planned RESULT.json.','sourceCountObtained':0,'sourceBytesObtained':0,'originalResultAbsent':True,'originalFailureLogSHA256':hashlib.sha256(logbytes).hexdigest(),'originalChildClosurePath':name,'originalChildClosureSHA256':hashlib.sha256((ev/name).read_bytes()).hexdigest(),'originalHelperSHA256':hashlib.sha256(helper.read_bytes()).hexdigest(),'samples':samples,'returnedRAMBytes':268435456,'returnedNEWReservationBytes':8388608,'freeDiskBytes':disk.f_bavail*disk.f_frsize,'foreignControllersExecuted':False,'noSourceCopyOrMutation':True,'noSignals':True,'elapsedToIndependentReturnSeconds':time.time()-entry['startedEpoch'],'originalWholeBudgetSeconds':60,'originalWholeCompletedWithinBudget':time.time()-entry['startedEpoch']<=60,'noAutomaticRetry':True}
(ev/'PHYSICAL-CLOSURE.json').write_text(json.dumps(receipt,indent=2)+'\n')
packet={}
for p in sorted(ev.iterdir()):
 assert p.is_file() and not p.is_symlink();data=p.read_bytes()
 packet[p.name]={'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'mode':p.stat().st_mode&0o777,'base64':base64.b64encode(data).decode()}
print(json.dumps({'entry':entry,'receipt':receipt,'files':packet}))
