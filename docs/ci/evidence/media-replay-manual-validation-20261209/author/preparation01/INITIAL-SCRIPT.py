import os,sys,json,pathlib,hashlib,stat,subprocess,resource,shutil,datetime
resource.setrlimit(resource.RLIMIT_AS,(268435456,268435456))
H=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
E=H/'media-replay-manual-validation-source01'
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-media-replay-manual-validation-3be487f3')
G=pathlib.Path('/mnt/development/projects/git-mirrors/hanlin-ai.git')
head='f43a5753216da626774ee2b2d0b0b00b4d0852c0'
branch='fix/media-replay-manual-validation-20261209-3be487f3'
sha=lambda b:hashlib.sha256(b).hexdigest()
free=shutil.disk_usage('/mnt/development/projects').free
mem=int(next(x.split()[1] for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')))*1024
assert free>=5*1024**3 and mem>=1024**3,(free,mem)
assert not E.exists() and not W.exists()
env=os.environ.copy();env.update(GIT_OPTIONAL_LOCKS='0',GIT_CONFIG_NOSYSTEM='1',GIT_CONFIG_GLOBAL='/dev/null',GIT_NO_REPLACE_OBJECTS='1')
base=['git','--no-optional-locks','-c','core.preloadIndex=false','-c','index.threads=1','-c','grep.threads=1','-c','core.packedGitWindowSize=8m','-c','core.packedGitLimit=16m']
def git(args,inp=None,expect=0):
 r=subprocess.run(base+args,input=inp,capture_output=True,env=env,timeout=20)
 assert r.returncode==expect,(args,r.returncode,r.stderr.decode())
 return r.stdout
assert git(['--git-dir',str(G),'config','--bool','extensions.worktreeConfig']).strip()==b'true'
assert git(['--git-dir',str(G),'rev-parse',head+'^{commit}']).strip().decode()==head
git(['--git-dir',str(G),'show-ref','--verify','--quiet','refs/heads/'+branch],expect=1)
commonBefore=(G/'config').read_bytes()
E.mkdir();(E/'preparation01').mkdir();(E/'Original').mkdir()
def put(p,b):
 p.parent.mkdir(parents=True,exist_ok=True)
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
 with os.fdopen(fd,'wb') as f:f.write(b)
 assert p.read_bytes()==b
prior=json.loads(sys.argv[1])
put(E/'preparation01/INBOX-BEFORE.json',prior['inbox']['stdout'].encode())
put(E/'preparation01/READ-INTAKE.json',(json.dumps(prior,ensure_ascii=False,indent=2)+'\n').encode())
gate={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeBytes':free,'memAvailableBytes':mem,'minimumDiskBytes':5*1024**3,'minimumRAMBytes':1024**3,'ownedDiskCapBytes':64*1024**2,'addressSpaceCapBytes':256*1024**2,'sourceCommit':head,'owner':'/root/shortcuts_source','actualAgentID':'agent-14daa35ad629433db81cee0c1ee427f6'}
put(E/'preparation01/GATE.json',(json.dumps(gate,indent=2)+'\n').encode())
body='Root-authorized SOURCE OWNERSHIP /root/shortcuts_source: new isolated f43a5753216da626774ee2b2d0b0b00b4d0852c0 branch fix/media-replay-manual-validation-20261209-3be487f3. Only Scripts/CI/affected-validation-map.json, Scripts/CI/plan_affected_validation.py, Scripts/CI/Tests/test_affected_validation.py. Report exact four dedicated MediaReplay inputs as manual_validation_requirements for existing a2ui-media-replay-ui / a2ui_media_replay_ui, NOT_RUN. Original workflow, automatic execution groups/outputs, packages/locks/native controls untouched. Whole new worktree/git metadata/evidence capped64MiB; process AS256MiB; fresh host5GiB/1GiB gates passed. No test run until original bounded command and frozen source/test inputs are prepared for Root review. No Mac, workflow dispatch, commit or push.'
r=subprocess.run(['/usr/bin/python3','/opt/project-heartbeat/agent_inbox.py','send','--agent','agent-14daa35ad629433db81cee0c1ee427f6','--to','all','--project','iTorahShortcutsKit','--kind','update','--subject','SOURCE OWNERSHIP MediaReplay exact manual CI reporting; GCP64MiB/256MiB','--body',body,'--ref',str(E)],capture_output=True,text=True,timeout=10)
put(E/'preparation01/OWNERSHIP-SEND.json',(json.dumps({'argvScope':'original agent_inbox send','subject':'SOURCE OWNERSHIP MediaReplay exact manual CI reporting; GCP64MiB/256MiB','body':body,'returncode':r.returncode,'stdout':r.stdout,'stderr':r.stderr},ensure_ascii=False,indent=2)+'\n').encode())
assert r.returncode==0 and json.loads(r.stdout)['ok'],r.stderr
ops=[]
def op(args,inp=None):
 out=git(args,inp);ops.append({'args':args,'stdinSHA256':sha(inp) if inp is not None else None,'returncode':0,'stdout':out.decode()});return out
op(['--git-dir',str(G),'worktree','add','--no-checkout','-b',branch,str(W),head])
op(['-C',str(W),'read-tree','HEAD'])
paths=['AGENTS.md','PROJECT_AGENT_GUIDANCE.md','Scripts/CI/affected-validation-map.json','Scripts/CI/plan_affected_validation.py','Scripts/CI/Tests/test_affected_validation.py','.github/workflows/build-ios26-unsigned-ipa.yml']
patterns=(''.join('/'+p+'\n' for p in paths)).encode()
op(['-C',str(W),'sparse-checkout','set','--no-cone','--stdin'],patterns)
assert git(['-C',str(W),'rev-parse','HEAD']).strip().decode()==head
assert git(['-C',str(W),'status','--porcelain=v1','-z'])==b''
assert (G/'config').read_bytes()==commonBefore
vector=[]
for p in paths:
 original=git(['--git-dir',str(G),'show',head+':'+p])
 b=(W/p).read_bytes();s=(W/p).lstat();assert b==original and stat.S_ISREG(s.st_mode) and s.st_nlink==1,p
 if p.startswith('Scripts/CI/'):put(E/'Original'/p,original)
 vector.append({'path':p,'bytes':len(b),'sha256':sha(b),'mode':stat.S_IMODE(s.st_mode),'uid':s.st_uid,'nlink':s.st_nlink,'role':'product' if p.startswith('Scripts/CI/') else 'preserved-guidance-or-workflow'})
gd=pathlib.Path(git(['-C',str(W),'rev-parse','--absolute-git-dir']).decode().strip())
def allocation(root):
 return root.stat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in root.rglob('*') if not p.is_symlink())
alloc=allocation(W)+allocation(gd)+allocation(E)
assert alloc<64*1024**2,alloc
receipt={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'worktree':str(W),'gitdir':str(gd),'branch':branch,'head':head,'clean':True,'operations':ops,'inputs':vector,'indexSHA256':sha((gd/'index').read_bytes()),'sparseSHA256':sha((gd/'info/sparse-checkout').read_bytes()),'commonConfigBeforeSHA256':sha(commonBefore),'commonConfigUnchanged':True,'allocatedOwnedBytes':alloc,'maxSelfRSSKiB':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,'maxChildRSSKiB':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'testsExecuted':0,'nativeCalls':0,'scope':'new isolated source preparation only'}
put(E/'preparation01/RESULT.json',(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n').encode())
print(json.dumps({'evidence':str(E),'worktree':str(W),'head':head,'branch':branch,'ownership':json.loads(r.stdout),'gate':gate,'allocatedOwnedBytes':alloc,'resultSHA256':sha((E/'preparation01/RESULT.json').read_bytes()),'clean':True,'commonConfigUnchanged':True,'inputVector':vector},ensure_ascii=False))
