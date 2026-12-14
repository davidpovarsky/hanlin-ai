from pathlib import Path
import json
r=Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81')
s=json.loads((r/'observations/01-frozen-source-map.json').read_bytes())
f={x['path']:x for x in s['files']}
d=json.loads((r/'observations/02-source-parity-and-deltas.json').read_bytes())
refs=json.loads((r/'observations/03-original-reference-bindings.json').read_bytes())
b=json.loads(f['batch-plan.json']['text'])
p=json.loads(f['outer-preparation.json']['text'])
out={'readme':f['README.md']['text'],'outerSummary':{k:v for k,v in p.items() if k!='profiles'},'planDispatch':d['profiles']['ada']['plan']['dispatch'],'cleanupScope':d['profiles']['ada']['plan']['cleanupScope'],'failureDisposition':d['profiles']['ada']['plan']['failureDisposition'],'batchGlobalExclusions':[{k:v for k,v in x.items() if k in ('originPackage','filename','classification')} for x in b['excludedDeclaredInputs']],'formatting':refs['privateSourceFreeze']['freeze-formatting-disposition.json']['record'],'authorHistory':json.loads(f['authoring-history-reference.json']['text'])}
print(json.dumps(out))
