import os,json,hashlib,stat,subprocess
from pathlib import Path
b=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-radar-metadata-source01/immutable01')
w=Path('/mnt/development/projects/worktrees/hanlin-radar-metadata-3be487f3')
h=lambda x:hashlib.sha256(x).hexdigest()
mb=(b/'MANIFEST.json').read_bytes()
assert h(mb)=='3b405be20f319db6caea1e11f49e326d098096829724c3a61654d09cb1be883e'
m=json.loads(mb); rows=[]
for r in m['rows']:
 p=b/r['path']; s=p.lstat(); assert stat.S_ISREG(s.st_mode) and not p.is_symlink()
 d=p.read_bytes(); assert len(d)==r['bytes'] and h(d)==r['sha256'] and oct(stat.S_IMODE(s.st_mode))==r['mode'],r['path']
 rows.append({'path':r['path'],'bytes':len(d),'sha256':h(d),'mode':oct(stat.S_IMODE(s.st_mode))})
env=dict(os.environ,GIT_OPTIONAL_LOCKS='0',GIT_NO_LAZY_FETCH='1')
def git(args):
 p=subprocess.run(['git','--no-optional-locks','-C',str(w),*args],stdout=subprocess.PIPE,stderr=subprocess.PIPE,env=env,timeout=8)
 assert p.returncode==0,(args,p.returncode,p.stderr.decode()[:300])
 return p.stdout
paths=m['rows'][:2]
paths=[r['path'][len('Source/'):] for r in paths]
assert all(r['path'].startswith('Source/') for r in m['rows'][:2])
base='e7d5be93f07e7e0942ea6f071313d190d8651f91'
bindings=[]
for p in paths:
 old=git(['show',base+':'+p]); new=(w/p).read_bytes()
 assert old==(b/'Original'/p).read_bytes()
 assert new==(b/'Source'/p).read_bytes()
 bindings.append({'path':p,'baseBlob':git(['rev-parse',base+':'+p]).decode().strip(),'baseSHA256':h(old),'currentSHA256':h(new),'treeMode':git(['ls-tree',base,'--',p]).decode().split()[0],'liveMode':oct(stat.S_IMODE((w/p).lstat().st_mode))})
patch=git(['diff','--binary','--',*paths]); assert patch==(b/'PRODUCT.patch').read_bytes()
dc=git(['diff','--check','--',*paths]); assert dc==b''
out={'status':'SOURCE_ONLY_READBACK_MATCH','manifestSHA256':h(mb),'rows':len(rows),'bytes':sum(x['bytes'] for x in rows),'head':git(['rev-parse','HEAD']).decode().strip(),'branch':git(['branch','--show-current']).decode().strip(),'bindings':bindings,'liveProductPatchSHA256':h(patch),'productDiffCheck':0,'candidateTestsExecuted':False,'MacActions':0}
print(json.dumps(out,ensure_ascii=False))
