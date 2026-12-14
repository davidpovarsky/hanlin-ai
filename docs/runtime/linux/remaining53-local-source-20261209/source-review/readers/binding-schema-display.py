from pathlib import Path
import json
r=Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81')
refs=json.loads((r/'observations/03-original-reference-bindings.json').read_bytes())['references']
ada={k.split('/')[-1]:json.loads(v['text']) for k,v in refs.items() if '/01-ada-main/' in k and k.endswith('.json')}
old=json.loads(Path('/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/03-canonical-and-ledger-reference-records.json').read_bytes())
ledger=[v['record'] for k,v in old['records'].items() if k.endswith('/source-coverage.json')][0]
actual=json.loads(Path('/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81/observations/01-frozen-payload-map.json').read_bytes())
last=json.loads([v['text'] for v in actual['files'] if v['path']=='ledger-delta.json'][0])
prev=json.loads(Path('/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/observations/01-frozen-source-payload-map.json').read_bytes())['records']['cumulative-custody-binding.json']
g=[g for g in ledger['originGroups'] if g['originPackage']=='gcc'][0]
print(json.dumps({'adaRequest':ada['request.json'],'adaAuthentication':ada['authenticated-source.json'],'originalLedgerCounts':ledger['counts'],'gccRow0':g['literalChecksumRows'][0],'gccPackages':g['packages'],'actualLedgerKeys':list(last),'actualLedgerListShapes':{k:{'count':len(v),'firstKeys':list(v[0]) if v and isinstance(v[0],dict) else None} for k,v in last.items() if isinstance(v,list)},'priorCumulativeContainerKeys':list(prev)},sort_keys=True))
