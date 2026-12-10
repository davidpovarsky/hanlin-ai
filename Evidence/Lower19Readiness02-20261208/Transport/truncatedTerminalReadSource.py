from pathlib import Path
import json,hashlib,base64
root=Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01');phase=root/'dedicated-device-readiness02'
p=phase/'RESULT.json';b=p.read_bytes();assert hashlib.sha256(b).hexdigest()=='5c1786eb3ac7e8516801d6d2ff5aa772d183ee554a9bf22b28fbc07fee4f74f9';d=json.loads(b)
g=d.get('guardianResult') or {}
print(json.dumps({'resultPath':str(p),'resultBytes':len(b),'resultSHA256':hashlib.sha256(b).hexdigest(),'resultKeys':list(d),'status':d.get('status'),'runUUID':d.get('runUUID'),'errors':d.get('errors'),'guardianTerminalObserved':d.get('guardianTerminalObserved'),'privateSpecRetained':d.get('privateSpecRetained'),'guardianKeys':list(g),'guardian':{k:v for k,v in g.items() if k not in ['stdout','stderr']},'phaseFiles':[{'name':x.name,'bytes':x.stat().st_size,'sha256':hashlib.sha256(x.read_bytes()).hexdigest()} for x in sorted(phase.iterdir()) if x.is_file() and x.name!='private-phase-spec.json']},ensure_ascii=False))
for f in sorted(phase.glob('PROBE-DIAGNOSTIC-*.json')):
 q=json.loads(f.read_bytes()); outputs={}
 for key in ['stdout','stderr']:
  val=q.get(key)
  if isinstance(val,dict) and 'base64' in val: outputs[key]=base64.b64decode(val['base64']).decode('utf-8','replace')
  elif isinstance(val,dict):outputs[key]=val.get('value')
  else:outputs[key]=val
 print(json.dumps({'file':f.name,'keys':list(q),'receipt':{k:v for k,v in q.items() if k not in ['stdout','stderr']},'decodedStdout':outputs['stdout'][:1000] if outputs['stdout'] else outputs['stdout'],'decodedStderr':outputs['stderr'][:14000] if outputs['stderr'] else outputs['stderr']},ensure_ascii=False))