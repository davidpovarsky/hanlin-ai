from pathlib import Path
import json
r=Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81')
d=json.loads((r/'observations/02-source-parity-and-deltas.json').read_bytes())
old=json.loads(Path('/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/03-canonical-and-ledger-reference-records.json').read_bytes())
entry=[v for k,v in old['records'].items() if k.endswith(':docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json')][0]
ledger=entry['record']
prev=json.loads(Path('/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/observations/01-frozen-source-payload-map.json').read_bytes())
out={'ledgerKeys':list(ledger),'ledgerChildren':{k:{'type':type(v).__name__,'length':len(v) if hasattr(v,'__len__') else None,'firstKeys':list(v[0]) if isinstance(v,list) and v and isinstance(v[0],dict) else None} for k,v in ledger.items()},'previousSnapshotRecordKeys':[k for k in prev['records'] if 'cumulative' in k],'planInputSample':d['profiles']['ada']['plan']['inputs'][0],'scopeInputSample':d['profiles']['ada']['scope']['selectedLiteralLocalInputs'][0],'gccDeferred':d['profiles']['gcc-01']['scope']['deferredFixedInputsInOtherProfile'],'gccExcluded':d['profiles']['gcc-01']['scope']['excludedDeclaredInputs'],'specLimits':d['profiles']['ada']['specification']['limits']}
print(json.dumps(out,sort_keys=True))
