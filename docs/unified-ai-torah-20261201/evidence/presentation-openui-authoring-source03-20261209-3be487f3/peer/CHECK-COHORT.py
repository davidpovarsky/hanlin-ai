from pathlib import Path
import json,hashlib,stat
E=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-openui-authoring-source01');D=E/'immutable03'
sha=lambda b:hashlib.sha256(b).hexdigest()
m=json.loads((D/'MANIFEST.json').read_bytes());rows=[]
for row in m['files']:
 p=D/row['path'];s=p.lstat();assert stat.S_ISREG(s.st_mode) and not p.is_symlink()
 b=p.read_bytes();assert len(b)==row['bytes'] and sha(b)==row['sha256'] and stat.S_IMODE(s.st_mode)==row['mode'],row['path']
 rows.append({'path':row['path'],'bytes':len(b),'sha256':sha(b),'mode':stat.S_IMODE(s.st_mode)})
assert len(rows)==139 and sum(r['bytes'] for r in rows)==2263302
actual={str(p.relative_to(D)) for p in D.rglob('*') if p.is_file()}
assert actual=={r['path'] for r in rows}|{'MANIFEST.json'}
old=[]
for name,want in [('immutable01','6ada80c3b8e2d5c45ebcb1f302be13603e6aebb762e8f409c43d037434616c48'),('immutable02','c62ea39ce0f15d007923e5178b33ea6d5bd8ff4644edcf9296aa6d109fa47cfc')]:
 root=E/name;raw=(root/'MANIFEST.json').read_bytes();assert sha(raw)==want;om=json.loads(raw)
 for row in om['files']:
  p=root/row['path'];b=p.read_bytes();s=p.lstat();assert stat.S_ISREG(s.st_mode)
  assert len(b)==row['bytes'] and sha(b)==row['sha256'] and stat.S_IMODE(s.st_mode)==row['mode'],(name,row['path'])
 old.append({'root':str(root),'manifestSHA256':sha(raw),'payloads':len(om['files']),'payloadBytes':sum(r['bytes'] for r in om['files']),'allExact':True})
out={'root':str(D),'manifestSHA256':sha((D/'MANIFEST.json').read_bytes()),'payloads':len(rows),'payloadBytes':sum(r['bytes'] for r in rows),'allHashesModesMembershipExact':True,'preservedPriorCohorts':old,'read':{}}
for name in ['README-FINAL03.md','SUCCESSOR03-TEST-LEDGER.json','SUCCESSOR03-PORTABLE-RELEASE.json']:
 b=(D/name).read_bytes();out['read'][name]={'bytes':len(b),'sha256':sha(b),'text':b.decode()}
for name in ['SUCCESSOR03-POST-PORTABLE-CUSTODY.json','TEST-INPUT-CLOSURE.json','SOURCE-COPY-MAP.json']:
 b=(D/name).read_bytes();d=json.loads(b);pr={}
 for k,v in d.items():
  if isinstance(v,list) and len(v)>5:pr[k]={'count':len(v),'first':v[:1],'last':v[-1:]}
  else:pr[k]=v
 out['read'][name]={'bytes':len(b),'sha256':sha(b),'keys':list(d),'projection':pr}
print(json.dumps(out,ensure_ascii=False))
