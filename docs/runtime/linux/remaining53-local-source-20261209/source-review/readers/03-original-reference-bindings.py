from pathlib import Path
import ast,datetime,hashlib,json,subprocess
ROOT=Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81')
REPO=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
d=json.loads((ROOT/'observations/02-source-parity-and-deltas.json').read_bytes())
snap=json.loads((ROOT/'observations/01-frozen-source-map.json').read_bytes())
f={x['path']:x for x in snap['files']}
refs={}
for profile in d['profiles'].values():
 for ref in profile['references']['documents']:
  if ref['path'].endswith('source-coverage.json'):continue
  key=ref['gitCommit']+':'+ref['path']
  if key in refs:
   assert refs[key]['reference']==ref
   continue
  raw=subprocess.check_output(['git','show',key],cwd=REPO,timeout=10)
  digest=hashlib.sha256(raw).hexdigest()
  blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
  assert len(raw)==ref['bytes'] and digest==ref['sha256'] and blob==ref['gitBlobID'],key
  text=raw.decode('utf-8')
  refs[key]={'reference':ref,'text':text,'gitBlobIDVerified':True,'contentHashVerified':True}
ceiling=json.loads(f['original-request-ceiling-reference.json']['text'])['reference']
raw=subprocess.check_output(['git','show',ceiling['gitCommit']+':'+ceiling['path']],cwd=REPO,timeout=10)
assert len(raw)==ceiling['bytes'] and hashlib.sha256(raw).hexdigest()==ceiling['sha256']
assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()==ceiling['gitBlobID']
tree=ast.parse(raw.decode())
n=[n.value for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='MAX_REQUESTS' for t in n.targets)]
assert len(n)==1 and ast.literal_eval(n[0])==30
private={}
for name,sha in [('source-freeze.json','def01675ce54b69dee0a031d7fa7d09e4c1e7dac468c46c08207f4375ee3d218'),('freeze-formatting-disposition.json','e6efa9e85d518c5594f6b5c54155330699fcc278ab45a8b1977dd56a3d753de1')]:
 p=Path('/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81')/name
 b=p.read_bytes();assert hashlib.sha256(b).hexdigest()==sha
 private[name]={'path':str(p),'bytes':len(b),'sha256':sha,'record':json.loads(b)}
out={'schema':1,'readAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'sourceCommit':snap['commit'],'references':refs,'originalRequestCeiling':{'reference':ceiling,'text':raw.decode(),'MAX_REQUESTS':30},'privateSourceFreeze':private}
dest=ROOT/'observations/03-original-reference-bindings.json'
data=(json.dumps(out,ensure_ascii=False,indent=2,sort_keys=True)+'\n').encode()
with dest.open('xb') as h:h.write(data)
old=Path('/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/03-canonical-and-ledger-reference-records.json')
olddata=old.read_bytes();assert hashlib.sha256(olddata).hexdigest()=='7511d1c4dff13e87e8c5342b405c2fae91570aecfb9199d2a5e0a44b361db588'
oldobj=json.loads(olddata)
def shape(v,depth=0):
 if isinstance(v,dict):
  return {k:shape(x,depth+1) if depth<1 else (list(x)[:12] if isinstance(x,dict) else {'type':type(x).__name__,'length':len(x) if hasattr(x,'__len__') else None}) for k,x in list(v.items())[:15]}
 return {'type':type(v).__name__,'length':len(v) if hasattr(v,'__len__') else None}
print(json.dumps({'observation':{'path':str(dest),'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()},'uniqueRecipeReferences':len(refs),'ceiling':30,'oldLedgerObservationShape':shape(oldobj),'privateKeys':{k:list(v['record']) for k,v in private.items()}},sort_keys=True))
