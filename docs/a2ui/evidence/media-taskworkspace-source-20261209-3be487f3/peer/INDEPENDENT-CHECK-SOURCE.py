from pathlib import Path
import json,hashlib,stat,subprocess,re,resource
E=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-media-taskworkspace-source01'); BASE='9d0a2ba436fbe0bc39bb95ffee00b9746e70bef5'; W=Path('/mnt/development/projects/worktrees/hanlin-media-taskworkspace-fixture-3be487f3'); G=['git','--git-dir=/mnt/development/projects/git-mirrors/hanlin-ai.git']
def sha(b): return hashlib.sha256(b).hexdigest()
def git(args):
 r=subprocess.run(G+args,stdin=subprocess.DEVNULL,capture_output=True,timeout=10); assert r.returncode==0,(args,r.stderr.decode()); return r.stdout
def meta(p):
 b=p.read_bytes();s=p.lstat();assert stat.S_ISREG(s.st_mode) and not p.is_symlink();return {'path':str(p),'bytes':len(b),'sha256':sha(b),'mode':stat.S_IMODE(s.st_mode)}
R1=json.loads((E/'candidate-source01/REVERSE-OPERATIONS.json').read_text());R2=json.loads((E/'candidate-source02/REVERSE-OPERATIONS.json').read_text()); originals=[];out=[]
for row in R2['files']:
 path=row['path'];cur=(E/'candidate-source02'/path).read_bytes();assert cur.decode()==row['text'];s=cur.decode();steps=[]
 for op in reversed(row['operations']):
  assert s.count(op['after'])==1,(path,op['reason'],s.count(op['after']));s=s.replace(op['after'],op['before'],1);steps.append({'reason':op['reason'],'occurrences':1,'afterSHA256':sha(op['after'].encode()),'beforeSHA256':sha(op['before'].encode())})
 prior=(E/'candidate-source01'/path).read_bytes();assert s.encode()==prior
 first=next(v for v in R1['files'] if v['path']==path);assert prior.decode()==first['text'];firststeps=[]
 for op in reversed(first['operations']):
  assert s.count(op['new'])==1,(path,op['label'],s.count(op['new']));s=s.replace(op['new'],op['old'],1);firststeps.append({'reason':op['label'],'occurrences':1})
 original=(E/'original'/path).read_bytes();base=git(['show',BASE+':'+path]);assert s.encode()==original==base;assert sha(original)==first['originalSHA256'];assert (W/path).read_bytes()==cur
 out.append({'path':path,'candidate02':meta(E/'candidate-source02'/path),'candidate01':meta(E/'candidate-source01'/path),'original':meta(E/'original'/path),'reverse02Operations':steps,'reverse01Operations':firststeps,'wholeFileToBaseExact':True,'liveSourceBytesExact':True})
rf=E/'readset/READSET-MANIFEST.json';rf=rf if rf.exists() else E/'READSET-MANIFEST.json';rb=rf.read_bytes();rm=json.loads(rb);rows=[];gitjoins=[]
for row in rm['files']:
 p=E/'readset'/row['path'];m=meta(p);assert all(m[k]==row[k] for k in ('bytes','sha256','mode')),(row,m)
 b=p.read_bytes();gh=hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
 if 'gitBlob' in row: assert gh==row['gitBlob'],row
 origin=row.get('originPath')
 if origin:
  assert git(['show',BASE+':'+origin])==b,origin;gitjoins.append({'path':origin,'gitBlob':gh,'sha256':m['sha256']})
 rows.append(m)
vec=json.loads((E/'readset/CANONICAL-PACKAGE-INPUTS.json').read_text()); raw=git(['ls-tree','-r','-l','-z',BASE,'--',*vec['selectors']]); actual=[]
for r in raw.split(b'\0'):
 if not r:continue
 info,path=r.split(b'\t',1);mode,kind,blob,size=info.split();assert kind==b'blob' and mode in (b'100644',b'100755'),(info,path);actual.append({'path':path.decode(),'gitMode':mode.decode(),'gitBlob':blob.decode(),'bytes':int(size)})
assert sorted(actual,key=lambda x:x['path'])==vec['files'];assert len(actual)==1551 and sum(r['bytes'] for r in actual)==48640520
orig=(E/'original/docs/a2ui/MediaReplayUI/MediaReplayUITests.swift').read_text();cur=(E/'candidate-source02/docs/a2ui/MediaReplayUI/MediaReplayUITests.swift').read_text();oldnames=re.findall(r'^    func (test\w+)\(',orig,re.M);newnames=re.findall(r'^    func (test\w+)\(',cur,re.M);assert oldnames==R1['originalMediaCases'];assert newnames==oldnames+R1['newWorkspaceCases']
anchor='    private func checkNativeHistory(_ kind: String) {';oi=orig.index(anchor);ci=cur.index(anchor);assert cur[:oi]==orig[:oi] and cur[ci:]==orig[oi:]
pub={'oldTestPrefixBytes':len(orig[:oi].encode()),'oldTestSuffixBytes':len(orig[oi:].encode()),'wholeOriginalBytes':len(orig.encode()),'originalMethods':oldnames,'addedMethods':R1['newWorkspaceCases'],'originalPrefixAndSuffixExact':True,'all16NativeMethods':'NOT_RUN'}
r=subprocess.run(['git','-C',str(W),'diff','--binary','--',*[v['path'] for v in R2['files']]],stdin=subprocess.DEVNULL,capture_output=True,timeout=10);assert r.returncode==0,r.stderr.decode();patch=(E/'candidate-source02/PRODUCT.patch').read_bytes();assert r.stdout==patch
print(json.dumps({'status':'INDEPENDENT_SOURCE_READ_AND_LITERAL_REVERSAL_VERIFIED_NO_EXECUTION','sourceCommit':BASE,'candidateRows':out,'readsetManifest':meta(rf),'readsetRows':rows,'readsetBytes':sum(r['bytes'] for r in rows),'gitBodyJoins':gitjoins,'packageVector':{'metadataRows':len(actual),'totalBlobBytes':sum(r['bytes'] for r in actual),'exactFixedGitTree':True,'allBodySHA256Claim':False,'sourceBodiesCopied':False},'tests':pub,'livePatch':{'sha256':sha(patch),'bytes':len(patch),'wholeDiffExact':True},'resources':{'maxRSSBytes':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,'childMaxRSSBytes':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024},'producerExecutions':0,'testsExecuted':0,'compilerExecutions':0,'macCalls':0},ensure_ascii=False,indent=2))
