from pathlib import Path
import json,hashlib,stat,resource
P=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-media-taskworkspace-source01');E=P/'immutable01';c=json.loads((E/'SOURCE-COPY-MAP.json').read_text());copied=[];authored=[]
for r in c['files']:
 p=E/r['path'];b=p.read_bytes();assert len(b)==r['bytes'] and hashlib.sha256(b).hexdigest()==r['sha256'] and stat.S_IMODE(p.stat().st_mode)==r['mode'];o=r.get('origin')
 if o:
  q=Path(o);assert q.read_bytes()==b and stat.S_IMODE(q.stat().st_mode)==r['mode'],r;copied.append({'path':r['path'],'origin':o,'bytes':len(b),'sha256':r['sha256'],'mode':r['mode']})
 else: authored.append(r['path'])
assert len(copied)==67 and len(authored)==15
texts=[]
for n in ['final-readback01/READBACK.json','final-readback01/HANDOFF.json']:
 p=P/n
 if not p.exists() and n.endswith('HANDOFF.json'): p=P/'HANDOFF.json'
 b=p.read_bytes();texts.append({'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'mode':stat.S_IMODE(p.stat().st_mode),'text':b.decode()})
W=Path('/mnt/development/projects/worktrees/hanlin-media-taskworkspace-fixture-3be487f3');live=[]
for n in ['docs/a2ui/prepare_media_replay_ui.py','docs/a2ui/MediaReplayUI/App.swift','docs/a2ui/MediaReplayUI/MediaReplayUITests.swift']:
 p=W/n;b=p.read_bytes();assert b==(E/'source'/n).read_bytes();s=p.lstat();live.append({'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'mode':stat.S_IMODE(s.st_mode),'nlink':s.st_nlink})
print(json.dumps({'status':'ALL67_COPY_ORIGINS_AND_FINAL_SOURCE_IDENTITIES_VERIFIED','copies':copied,'authoredRows':authored,'liveRows':live,'texts':texts,'maxRSSBytes':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024},ensure_ascii=False))
