from pathlib import Path
import json
r=Path('/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81')
d=json.loads((r/'observations/02-source-parity-and-deltas.json').read_bytes())
a=d['profiles']['ada']['validateSpec']
print(json.dumps({'bashDelta':d['profiles']['bash']['delta'],'adaValidatorTail':a[a.index("    limits ="):],'otherRunDeltas':{n:'\n'.join(x for x in d['profiles'][n]['delta'].splitlines() if x.startswith(('+','-')) and not x.startswith(('+++','---')))[-2000:] for n in ('git','openssl','zstd')}}))
