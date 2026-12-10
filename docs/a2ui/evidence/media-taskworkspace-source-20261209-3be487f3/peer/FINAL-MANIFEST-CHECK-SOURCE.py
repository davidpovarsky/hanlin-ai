from pathlib import Path
import json,hashlib,stat,resource
E=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-media-taskworkspace-source01/immutable01');m=json.loads((E/'MANIFEST.json').read_text());verified=[]
for r in m['files']:
 p=E/r['path'];s=p.lstat();assert stat.S_ISREG(s.st_mode) and not p.is_symlink();b=p.read_bytes();assert len(b)==r['bytes'] and hashlib.sha256(b).hexdigest()==r['sha256'] and stat.S_IMODE(s.st_mode)==r['mode'],r;verified.append(r)
actual=sorted(p.relative_to(E).as_posix() for p in E.rglob('*') if p.is_file());expected=sorted([r['path'] for r in verified]+['MANIFEST.json']);assert actual==expected,(set(actual)-set(expected),set(expected)-set(actual));assert len(verified)==83 and sum(x['bytes'] for x in verified)==1462223
texts=[]
for n in ['PLAN.json','TEST-LEDGER.json','README.md','PUBLIC-SYMBOLS.json','STATIC-SOURCE-CHECKS.json','ROOT-SOURCE-AUTHORITY.json','Diagnostics/CORRECTION.json','Diagnostics/MANIFEST-ASSEMBLY-CORRECTION.json']:
 b=(E/n).read_bytes();texts.append({'path':n,'sha256':hashlib.sha256(b).hexdigest(),'text':b.decode()})
c=json.loads((E/'SOURCE-COPY-MAP.json').read_text());shape={k:({'count':len(v),'first':v[:2]} if isinstance(v,list) else v) for k,v in c.items()} if isinstance(c,dict) else {'count':len(c),'first':c[:2]}
print(json.dumps({'status':'ALL83_PAYLOAD_BYTES_MODES_AND_EXACT_MEMBERSHIP_VERIFIED','manifestSHA256':hashlib.sha256((E/'MANIFEST.json').read_bytes()).hexdigest(),'payloads':len(verified),'bytes':sum(x['bytes'] for x in verified),'texts':texts,'copyMapShape':shape,'maxRSSBytes':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024},ensure_ascii=False))
