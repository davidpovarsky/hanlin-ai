from pathlib import Path
import json
p=Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81/observations/02-source-parity-and-deltas.json')
d=json.loads(p.read_bytes())
s=json.loads(Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81/observations/01-frozen-source-map.json').read_bytes())
f={x['path']:x for x in s['files']}
out={'profiles':{},'top':{}}
for name in ('ada','bash','gcc-01','gcc-02','git','openssl','zstd'):
 r=d['profiles'][name]
 out['profiles'][name]={'referenceKeys':list(r['references']),'scopeKeys':list(r['scope']),'planKeys':list(r['plan']),'specKeys':list(r['specification'])}
out['adaReferences']=d['profiles']['ada']['references']
out['gccScope']=d['profiles']['gcc-01']['scope']
for n in ('cumulative-custody-binding.json','previous-result-peer-reference.json','authoring-history-reference.json','preparation.json','outer-preparation.json'):
 q=json.loads(f[n]['text']);out['top'][n]={'keys':list(q)}
out['cumulativeFirstChainRow']=json.loads(f['cumulative-custody-binding.json']['text'])['savedAdditiveChainNewestFirst'][0]
print(json.dumps(out,sort_keys=True))