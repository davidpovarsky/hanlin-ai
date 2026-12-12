import os,sys,json,base64,hashlib,subprocess,pathlib,signal,shutil,time,datetime,socket,stat
signal.alarm(95)
PREFLIGHT=json.loads("{\"kind\":\"cache-fresh-preflight\",\"at\":1796995206.700011,\"host\":\"development-server\",\"uid\":0,\"holders\":[],\"procReadErrors\":[],\"packageProcesses\":[],\"ancestors\":[{\"path\":\"/opt/sentinelx-cloud-core/.npm/_cacache\",\"mode\":16877,\"uid\":999,\"inode\":528530,\"device\":2049,\"symlink\":false},{\"path\":\"/opt/sentinelx-cloud-core/.npm\",\"mode\":16877,\"uid\":999,\"inode\":526592,\"device\":2049,\"symlink\":false},{\"path\":\"/opt/sentinelx-cloud-core\",\"mode\":16832,\"uid\":999,\"inode\":530398,\"device\":2049,\"symlink\":false},{\"path\":\"/opt\",\"mode\":16877,\"uid\":0,\"inode\":1102,\"device\":2049,\"symlink\":false},{\"path\":\"/\",\"mode\":16877,\"uid\":0,\"inode\":2,\"device\":2049,\"symlink\":false}]}")
if os.geteuid()!=999 or socket.gethostname()!=PREFLIGHT['host']:raise RuntimeError('Execution identity differs')
if PREFLIGHT['uid']!=0 or PREFLIGHT['holders'] or PREFLIGHT['procReadErrors'] or PREFLIGHT['packageProcesses']:raise RuntimeError('Fresh cache custody refused')
if not 0<=time.time()-PREFLIGHT['at']<=90:raise RuntimeError('Cache custody observation stale')
repo='davidpovarsky/hanlin-ai';root=pathlib.Path('/opt/sentinelx-cloud-core/.npm/_cacache')
evidence=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/npm-registry-cache-retirement-20261211-1319')
if evidence.exists() or evidence.is_symlink():raise RuntimeError('Owned evidence root exists')
def sha(p,algorithm='sha256'):
 h=hashlib.new(algorithm)
 with open(p,'rb') as f:
  for b in iter(lambda:f.read(1048576),b''):h.update(b)
 return h.hexdigest()
def get(blob,size,digest):
 p=subprocess.run(['gh','api','repos/'+repo+'/git/blobs/'+blob],capture_output=True,timeout=12)
 if p.returncode:raise RuntimeError('Input retrieval failed')
 b=base64.b64decode(json.loads(p.stdout)['content'])
 if len(b)!=size or hashlib.sha256(b).hexdigest()!=digest:raise RuntimeError('Input identity mismatch')
 return json.loads(b)
plan=get('f2eb5160bf300c06f0f0716957d6f5591595f4c4',750967,'e82e033711aec0ae4677ad625c56f6a2bb84347c206ee5ae6436ddec95f58e45')
public=get('4e4bf6631395ee0034fc8fca595da160fa9e08cb',565089,'6b5548964d866057c912a85c86fc41773cf7a49881c503ae5f5ea624973069ef')
if plan['root']!=str(root) or public['plan']!='f2eb5160bf300c06f0f0716957d6f5591595f4c4':raise RuntimeError('Plan scope mismatch')
selected={r['path']:r for r in plan['selected']}
if len(selected)!=809 or set(selected)!=set(public['eligiblePaths']):raise RuntimeError('Public selected set differs')
urls={r['url'] for r in public['requests'] if r.get('publicAccessible') and r.get('anonymous') and r.get('status')==200 and r.get('finalURL')==r['url'] and r.get('bodyBytesRead')==0}
if any(not set(r['sources'])<=urls for r in selected.values()):raise RuntimeError('Anonymous endpoint proof incomplete')
for a in PREFLIGHT['ancestors']:
 s=os.lstat(a['path'])
 if stat.S_ISLNK(s.st_mode) or not stat.S_ISDIR(s.st_mode) or any(getattr(s,k)!=a[n] for k,n in [('st_mode','mode'),('st_uid','uid'),('st_ino','inode'),('st_dev','device')]):raise RuntimeError('Cache ancestry changed')
helpers={
 '/opt/nodejs/lib/node_modules/npm/node_modules/cacache/package.json':'9065ec2ec01da8b31cb872e6c4ccb80cb8791313fc80d292620e9b217b5b2d11',
 '/opt/nodejs/lib/node_modules/npm/node_modules/cacache/lib/rm.js':'5155f5560ed63bea74732c87d6a10732d5c6e5639785dcfdcdcf93a01943abf6',
 '/opt/nodejs/lib/node_modules/npm/node_modules/cacache/lib/content/rm.js':'f3f706375bbc097bc0fd091f0eea8d07b98b8e1f7a1d203f3b87337312272672',
 '/opt/nodejs/lib/node_modules/npm/node_modules/cacache/lib/content/path.js':'7ec9682ee3472435d866bdd35d18e2d570ffe98621bc230f30d31443bd04d8f7',
 '/opt/nodejs/lib/node_modules/npm/node_modules/cacache/lib/content/read.js':'08b1980f18a8539c55190b005df788b916abc31f120afe9db4768f9cdcf7e495'}
for p,want in helpers.items():
 if sha(p)!=want:raise RuntimeError('Original remover source changed')
indices={r['path']:r for r in plan['allIndexInputs']}
actualIndices={str(p.relative_to(root)) for p in (root/'index-v5').rglob('*') if p.is_file()}
if actualIndices!=set(indices):raise RuntimeError('Cache index membership changed')
for rel,row in indices.items():
 p=root/rel;s=p.lstat()
 if not stat.S_ISREG(s.st_mode) or s.st_uid!=999 or s.st_size!=row['bytes'] or sha(p)!=row['sha256']:raise RuntimeError('Cache index changed')
allBefore={};protected={}
for d,dirs,names in os.walk(root,followlinks=False):
 for n in dirs+names:
  p=pathlib.Path(d)/n;s=p.lstat()
  if stat.S_ISLNK(s.st_mode) or s.st_uid!=999:raise RuntimeError('Unexpected cache shape or owner')
  if stat.S_ISREG(s.st_mode):
   rel=str(p.relative_to(root));record={'bytes':s.st_size,'allocated':s.st_blocks*512,'uid':s.st_uid,'inode':s.st_ino,'device':s.st_dev,'mode':s.st_mode,'nlink':s.st_nlink,'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns}
   allBefore[rel]=record
   if rel not in selected:protected[rel]=dict(record,sha256=sha(p))
nodeRows=[]
for rel,r in selected.items():
 p=root/rel;s=p.lstat()
 for key in ['bytes','allocated','uid','inode','device','mode','mtime_ns','ctime_ns']:
  if allBefore.get(rel,{}).get(key)!=r[key]:raise RuntimeError('Selected cache identity changed')
 if s.st_nlink!=1 or not stat.S_ISREG(s.st_mode) or sha(p,'sha512')!=r['sha512'] or sha(p)!=r['sha256']:raise RuntimeError('Selected SRI or ownership mismatch')
 nodeRows.append({'path':rel,'sha512':r['sha512'],'identity':{'uid':'999','nlink':'1','ino':str(s.st_ino),'dev':str(s.st_dev),'size':str(s.st_size),'mode':str(s.st_mode),'mtimeNs':str(s.st_mtime_ns),'ctimeNs':str(s.st_ctime_ns)}})
if time.time()-PREFLIGHT['at']>90:raise RuntimeError('Fresh cache custody expired before mutation')
for rel,r in indices.items():
 if sha(root/rel)!=r['sha256']:raise RuntimeError('Concurrent cache writer before mutation')
freeBefore=shutil.disk_usage(root).free
evidence.mkdir(mode=0o700)
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
node="\"use strict\";\n(async()=>{\nconst fs=require('node:fs/promises');const path=require('node:path');const crypto=require('node:crypto');\nlet input='';for await(const c of process.stdin)input+=c;\nconst spec=JSON.parse(input);const root='/opt/sentinelx-cloud-core/.npm/_cacache';\nif(spec.root!==root)throw new Error('Unexpected cache root');\nconst rm=require('/opt/nodejs/lib/node_modules/npm/node_modules/cacache/lib/rm.js').content;\nconst removed=[];let error=null;\ntry{for(const r of spec.rows){\n if(!/^content-v2\\/sha512\\/[0-9a-f]{2}\\/[0-9a-f]{2}\\/[0-9a-f]{124}$/.test(r.path))throw new Error('Unexpected content path');\n const p=path.join(root,r.path);const s=await fs.lstat(p,{bigint:true});\n if(!s.isFile()||s.isSymbolicLink())throw new Error('Content is no longer regular');\n for(const [name,want] of Object.entries(r.identity)){if(s[name].toString()!==want)throw new Error('Identity changed: '+name);}\n const b=await fs.readFile(p);if(crypto.createHash('sha512').update(b).digest('hex')!==r.sha512)throw new Error('Content SRI changed');\n const st=await fs.lstat(p,{bigint:true});for(const[name,want]of Object.entries(r.identity)){if(st[name].toString()!==want)throw new Error('Content changed during read');}\n const integrity='sha512-'+Buffer.from(r.sha512,'hex').toString('base64');\n if(!await rm(root,integrity))throw new Error('Original content remover did not remove selected body');\n removed.push(r.path);\n}}catch(e){error={name:e.name,message:e.message};process.exitCode=1;}\nprocess.stdout.write(JSON.stringify({removed,error,operation:'original cacache rm.content only; indexes untouched'}));\n\n})().catch(e=>{process.stderr.write(String(e.stack||e));process.exitCode=1;});\n"
p=subprocess.Popen(['/usr/local/bin/node','--input-type=commonjs','-e',node],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
timed=False
try:out,err=p.communicate(json.dumps({'root':str(root),'rows':nodeRows}).encode(),timeout=25)
except subprocess.TimeoutExpired:
 timed=True;os.killpg(p.pid,signal.SIGTERM)
 try:out,err=p.communicate(timeout=3)
 except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);out,err=p.communicate(timeout=2)
afterSet=set();protectedAfter={};problems=[]
for d,dirs,names in os.walk(root,followlinks=False):
 for n in dirs+names:
  q=pathlib.Path(d)/n;s=q.lstat()
  if stat.S_ISLNK(s.st_mode):problems.append('symlink:'+str(q));continue
  if stat.S_ISREG(s.st_mode):
   rel=str(q.relative_to(root));afterSet.add(rel)
   if rel in protected:
    protectedAfter[rel]={'bytes':s.st_size,'allocated':s.st_blocks*512,'uid':s.st_uid,'inode':s.st_ino,'device':s.st_dev,'mode':s.st_mode,'nlink':s.st_nlink,'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns,'sha256':sha(q)}
removed=set(allBefore)-afterSet;unexpected=afterSet-set(allBefore);unchangedProtected=protected==protectedAfter
freeAfter=shutil.disk_usage(root).free
report=json.loads(out) if out else None
accepted=(not timed and p.returncode==0 and report is not None and report['error'] is None and set(report['removed'])==set(selected)==removed and not unexpected and unchangedProtected and not problems)
receipt={'schema':1,'kind':'ACTUAL_BOUNDED_ORIGINAL_NPM_CONTENT_CACHE_RETIREMENT','plan':'f2eb5160bf300c06f0f0716957d6f5591595f4c4','anonymousQualification':'4e4bf6631395ee0034fc8fca595da160fa9e08cb','root':str(root),'scope':'Disposable anonymously accessible registry response cache bodies only; no source/install/evidence/credential/index retirement','uid':os.geteuid(),'preflight':PREFLIGHT,'startedUTC':started,'finishedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pid':p.pid,'pgid':p.pid,'exit':p.returncode,'timedOut':timed,'stderr':err.decode(errors='replace'),'remover':report,'removerSHA256':hashlib.sha256(node.encode()).hexdigest(),'helpers':helpers,'selectedCount':len(selected),'actualRemoved':sorted(removed),'actualAllocatedRetired':sum(allBefore[x]['allocated'] for x in removed),'unexpectedNewFiles':sorted(unexpected),'protectedBefore':protected,'protectedAfter':protectedAfter,'protectedExact':unchangedProtected,'freeBefore':freeBefore,'freeAfter':freeAfter,'measuredFreeDelta':freeAfter-freeBefore,'freeDeltaBoundary':'Other writers may affect measured free delta; only exact removed allocation is attributed to this action.','shapeProblems':problems,'accepted':accepted,'sdk45Admission':'Not granted by this receipt; original separate >1GiB producer guard must still pass.'}
raw=json.dumps(receipt,sort_keys=True,indent=2).encode();(evidence/'RESULT.json').write_bytes(raw)
p=subprocess.run(['gh','api','repos/'+repo+'/git/blobs','--method','POST','--input','-'],input=json.dumps({'content':base64.b64encode(raw).decode(),'encoding':'base64'}).encode(),capture_output=True,timeout=12)
if p.returncode:raise RuntimeError('Actual receipt publish failed; local result retained')
blob=json.loads(p.stdout)['sha']
q=subprocess.run(['gh','api','repos/'+repo+'/git/blobs/'+blob],capture_output=True,timeout=12)
if q.returncode or base64.b64decode(json.loads(q.stdout)['content'])!=raw:raise RuntimeError('Actual receipt full readback failed')
print(json.dumps({'blob':blob,'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest(),'fullReadbackExact':True,'accepted':accepted,'exit':receipt['exit'],'timedOut':timed,'selected':len(selected),'removed':len(removed),'allocatedRetired':receipt['actualAllocatedRetired'],'protectedFiles':len(protected),'protectedExact':unchangedProtected,'freeBefore':freeBefore,'freeAfter':freeAfter,'measuredFreeDelta':freeAfter-freeBefore,'pid':receipt['pid'],'pgid':receipt['pgid'],'localResult':str(evidence/'RESULT.json'),'stderr':receipt['stderr']}))
