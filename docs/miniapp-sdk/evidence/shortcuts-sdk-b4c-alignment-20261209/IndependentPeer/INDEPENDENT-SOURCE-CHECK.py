from pathlib import Path
import ast,datetime,difflib,hashlib,json,os,re,stat,subprocess,time
H=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
E=H/'hanlin-shortcuts-sdk-b4c-alignment-source01'
O=H/'peer-hanlin-shortcuts-sdk-b4c-alignment-source01'
W=Path('/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-b4c-alignment-3be487f3')
SDK=Path('/mnt/development/projects/worktrees/shortcuts-host-installer-3be487f3')
BASE='b4f82c2e981882056aa0c1df8a41323673d33480'
PARENT='41f0a8c45c9256f29550197670ad12e991b9827d'
OLD='5361c3a2bf1dab155d70bd04e1ca30a3d58d98ed'
NEW='b4c9891f9f941096a31b653615ef2a66c69a4a8d'
PATHS=['AI_HLY.xcodeproj/project.pbxproj','Scripts/SDK/miniapps_shortcuts.json']
sha=lambda b:hashlib.sha256(b).hexdigest()
def read(p):
 s=p.lstat()
 assert stat.S_ISREG(s.st_mode) and not p.is_symlink(),str(p)
 return p.read_bytes(),s
def meta(p):
 b,s=read(p);return {'path':str(p),'bytes':len(b),'sha256':sha(b),'mode':stat.S_IMODE(s.st_mode),'uid':s.st_uid,'nlink':s.st_nlink}
commands=[]
def git(w,args,inp=None):
 t=time.monotonic()
 p=subprocess.run(['git','-C',str(w),*args],input=inp,capture_output=True,timeout=8,env=dict(os.environ,GIT_OPTIONAL_LOCKS='0'))
 commands.append({'cwd':str(w),'argv':['git',*args],'returncode':p.returncode,'stdoutBytes':len(p.stdout),'stdoutSHA256':sha(p.stdout),'stderrBytes':len(p.stderr),'durationSeconds':time.monotonic()-t})
 assert p.returncode==0,(args,p.stderr.decode(errors='replace'))
 return p.stdout
def tree(w,rev,paths=None):
 out=git(w,['ls-tree','-r','-z',rev,*(['--',*paths] if paths else [])])
 d={}
 for x in out.split(b'\0'):
  if not x:continue
  head,path=x.split(b'\t',1);mode,kind,oid=head.decode().split()
  d[path.decode()]={'mode':mode,'kind':kind,'oid':oid}
 return d
def blobs(w,refs):
 data=git(w,['cat-file','--batch'],('\n'.join(refs)+'\n').encode());pos=0;result={}
 for ref in refs:
  end=data.index(b'\n',pos);head=data[pos:end].decode().split();assert len(head)==3 and head[1]=='blob',head
  n=int(head[2]);b=data[end+1:end+1+n];assert data[end+1+n:end+2+n]==b'\n';pos=end+2+n
  assert hashlib.sha1(b'blob '+str(n).encode()+b'\0'+b).hexdigest()==head[0]
  result[ref]=(head[0],b)
 assert pos==len(data)
 return result
def write_json(name,obj):
 b=(json.dumps(obj,indent=2,ensure_ascii=False)+'\n').encode()
 p=O/name
 with p.open('xb') as f:f.write(b)
 p.chmod(0o644)
 return meta(p)
mf_b,mf_s=read(E/'MANIFEST.json')
assert sha(mf_b)=='081bb2611c633025e722348a35b27e142d0ae17279b59c67970fa5383a0c62fa'
mf=json.loads(mf_b);rows=mf['files'];assert len(rows)==59 and len({r['path'] for r in rows})==59
total=0
for row in rows:
 p=E/row['path'];b,s=read(p)
 assert len(b)==row['bytes'] and sha(b)==row['sha256'],row['path']
 assert stat.S_IMODE(s.st_mode)==row['mode'] and s.st_uid==row['uid'] and s.st_nlink==row['nlink'],row['path']
 total+=len(b)
assert total==1668450
actual={str(p.relative_to(E)) for p in E.rglob('*') if p.is_file()}
assert actual=={r['path'] for r in rows}|{'MANIFEST.json'},sorted(actual-{r['path'] for r in rows})
baseline=json.loads((E/'BASELINE.json').read_bytes());br=baseline['rows'];assert len(br)==25
src=json.loads((E/'SOURCE-MANIFEST.json').read_bytes());assert {r['path'] for r in src['files']}==set(PATHS)
oldfiles={p:(E/'Original'/p).read_bytes() for p in PATHS};newfiles={p:(E/'Source'/p).read_bytes() for p in PATHS}
reverses=[]
for p in PATHS:
 a,b=oldfiles[p],newfiles[p]
 assert a.count(OLD.encode())==1 and b.count(NEW.encode())==1
 assert b.replace(NEW.encode(),OLD.encode(),1)==a and a.replace(OLD.encode(),NEW.encode(),1)==b
 reverses.append({'path':p,'occurrences':1,'beforeSHA256':sha(a),'afterSHA256':sha(b),'wholeFileReverseExact':True})
a=json.loads(oldfiles[PATHS[1]]);b=json.loads(newfiles[PATHS[1]])
assert set(a)==set(b) and [k for k in a if a[k]!=b[k]]==['revision']
assert b['modules']==['bridge','pickers','data','devices','spotlight','diagnostics']
oid='AC1E55973218BB779E3F09F3'
pattern=r'(?ms)^\t\t'+oid+r' = \{.*?^\t\t\};'
oldobj=re.findall(pattern,oldfiles[PATHS[0]].decode());newobj=re.findall(pattern,newfiles[PATHS[0]].decode())
assert len(oldobj)==len(newobj)==1
assert newobj[0].replace(NEW,OLD,1)==oldobj[0]
assert 'isa = XCRemoteSwiftPackageReference;' in newobj[0]
assert 'repositoryURL = "https://github.com/davidpovarsky/iTorahShortcutsKit";' in newobj[0]
assert 'requirement = { kind = revision; revision = '+NEW+'; };' in newobj[0]
assert oldfiles[PATHS[0]].decode().replace(oldobj[0],'OBJECT')==newfiles[PATHS[0]].decode().replace(newobj[0],'OBJECT')
head=git(W,['rev-parse','HEAD']).decode().strip();assert head==BASE
parent=git(W,['show','-s','--format=%P',BASE]).decode().strip();assert parent==PARENT
tm=tree(W,BASE)
selected=[r['path'] for r in br]
baseblobs=blobs(W,[BASE+':'+p for p in selected])
baseproof=[]
for row in br:
 p=row['path'];old=(E/'Original'/p).read_bytes();gid,gbytes=baseblobs[BASE+':'+p]
 assert gbytes==old and gid==row['gitBlob']==tm[p]['oid']
 assert tm[p]['mode']==row['gitMode']=='100644'
 assert len(old)==row['bytes'] and sha(old)==row['sha256']
 current,st=read(W/p)
 expected=newfiles.get(p,old);assert current==expected,p
 assert stat.S_IMODE(st.st_mode)==row['physicalMode']==0o664 and st.st_uid==row['physicalUID'] and st.st_nlink==row['physicalNlink']==1
 baseproof.append({'path':p,'gitBlob':gid,'gitMode':tm[p]['mode'],'baseSHA256':sha(old),'currentSHA256':sha(current),'physicalMode':stat.S_IMODE(st.st_mode),'nlink':st.st_nlink})
assert git(W,['diff','--cached','--no-ext-diff','--no-textconv','--name-only'])==b''
diff=git(W,['diff','--no-ext-diff','--no-textconv','--',*PATHS])
assert diff==(E/'PRODUCT.patch').read_bytes()
names=git(W,['diff','--no-ext-diff','--no-textconv','--name-only']).decode().splitlines();assert sorted(names)==sorted(PATHS)
assert git(W,['ls-files','--others','--exclude-standard','-z'])==b''
assert git(W,['diff','--no-ext-diff','--no-textconv','--check','--',*PATHS])==b''
idxraw=git(W,['ls-files','--stage','-z'])
idx={}
for entry in idxraw.split(b'\0'):
 if not entry:continue
 h,p=entry.split(b'\t',1);mode,gid,stage=h.decode().split();assert stage=='0'
 idx[p.decode()]=(mode,gid)
pres=json.loads((E/'PRESERVATION.json').read_bytes())
locktree={p:t['mode']+' '+t['kind']+' '+t['oid'] for p,t in tm.items() if p.endswith('Package.resolved')}
lockidx={p:m+' blob '+g for p,(m,g) in idx.items() if p.endswith('Package.resolved')}
assert len(locktree)==len(lockidx)==1803 and locktree==lockidx==pres['allTrackedLockIndexEntries']
for category,n in [('allOther23PhysicalInputs',23),('sameSixBindings',6),('sameTenPhysicalLocks',10)]:
 assert len(pres[category])==n
 for row in pres[category]:
  actualmeta=meta(Path(row['path']))
  for k in ['bytes','sha256','mode','uid','nlink']:assert actualmeta[k]==row[k],(category,row['path'],k)
locks=json.loads((E/'provenance/consumer-audit/LOCK-AUTHORITY.json').read_bytes())
for row in locks['currentLocks']:
 j=json.loads((W/row['path']).read_bytes());pins=j.get('pins',j.get('object',{}).get('pins',[]))
 assert not [p for p in pins if 'itorahshortcuts' in json.dumps(p).lower()],row['path']
testp='Scripts/SDK/tests/test_shortcuts_sdk_host.py'
test=(E/'Original'/testp).read_bytes();t=ast.parse(test)
cls=next(n for n in t.body if isinstance(n,ast.ClassDef) and n.name=='ShortcutsSDKHostTests')
methods=[n.name for n in cls.body if isinstance(n,ast.FunctionDef) and n.name.startswith('test_')]
raw=(E/'test01/stderr.log').read_text()
matches=re.findall(r'^(test_\w+) \(([^)]+)\) \.\.\. ok$',raw,re.M)
assert len(methods)==len(matches)==8 and set(methods)=={m[0] for m in matches}
assert 'Ran 8 tests in 0.296s' in raw and raw.rstrip().endswith('OK')
ledger=json.loads((E/'CASE-LEDGER.json').read_bytes());assert ledger['cases']==[{'method':m,'id':i,'outcome':'ok'} for m,i in matches]
result=json.loads((E/'test01/RESULT.json').read_bytes());pre=json.loads((E/'test01/PRE-RUN.json').read_bytes())
assert result['argv']==pre['argv']==['/usr/bin/python3','-B',testp,'-v']
assert result['returncode']==0 and result['invocations']==1 and result['timeoutSeconds']==60 and result['timedOut'] is False
assert result['preRun']['sha256']==sha((E/'test01/PRE-RUN.json').read_bytes())
for row in result['raw']:
 b=(E/'test01'/row['path']).read_bytes();assert sha(b)==row['sha256'] and len(b)==row['bytes']
for row in pre['inputFiles']:
 b,s=read(W/row['path']);assert len(b)==row['bytes'] and sha(b)==row['sha256'] and stat.S_IMODE(s.st_mode)==row['mode']
assert set(pre['originalTestMethods'])==set(methods)
gen=json.loads((E/'generation01/EXECUTION.json').read_bytes());receipt=json.loads((E/'generation01/RECEIPT.json').read_bytes())
assert gen['invocations']==1 and gen['returncode']==0 and gen['timeoutSeconds']==20
assert gen['scriptSHA256']==sha((E/'generation01/APPLY-ORIGINAL-PIN.py').read_bytes())
assert receipt['generatorInvocationsWithRealOutput']==1 and receipt['changedGraphObjects']==[oid]
for row in gen['files']:
 b=(E/'generation01'/row['path']).read_bytes();assert sha(b)==row['sha256'] and len(b)==row['bytes']
vec=H/'presentation-a2ui-original-generator-source04/SOURCE-MANIFEST.json'
overlay=H/'presentation-a2ui-original-extraction-source03/SOURCE-FILES.json'
assert sha(vec.read_bytes())=='5b4bdfb01f49ed6dda618ecc18a60e0b7a749497505e6b53c68b430da55f56a2'
assert sha(overlay.read_bytes())=='818268e6f1db7757d9e0bfb5329bf89894be8245f910901c145951d3cca237a4'
v={r['path']:r for r in json.loads(vec.read_bytes())['files']};ov={r['path']:r for r in json.loads(overlay.read_bytes())['files']}
assert len(v)==837 and len(ov)==14
assert set(PATHS)&set(v)=={PATHS[0]} and set(PATHS)&set(ov)==set()
assert v[PATHS[0]]['sha256']==sha(oldfiles[PATHS[0]])
lockpath='AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
assert v[lockpath]['sha256']==sha((W/lockpath).read_bytes())
impact=json.loads((E/'IMMUTABLE-VECTOR-IMPACT.json').read_bytes())
for row in impact['frozenInputReadback']['files']:
 b,s=read(Path(row['path']));assert len(b)==row['bytes'] and sha(b)==row['sha256'] and stat.S_IMODE(s.st_mode)==row['mode']
matrix=json.loads((E/'provenance/consumer-audit/CONSUMER-MATRIX.json').read_bytes())
sdkpaths=sorted({r['template'] for r in matrix['sixBindings']}|{r['path'] for r in matrix['packageClosure']})
sb=blobs(SDK,[rev+':'+p for rev in [OLD,NEW] for p in sdkpaths])
six=[]
for row in matrix['sixBindings']:
 old=sb[OLD+':'+row['template']][1];new=sb[NEW+':'+row['template']][1];live=(W/row['installed']).read_bytes()
 assert old==new==live and sha(live)==row['sha256']
 six.append({'module':row['module'],'template':row['template'],'installed':row['installed'],'sha256':sha(live),'oldNewInstalledEqual':True})
changed=[]
for row in matrix['packageClosure']:
 p=row['path'];old=sb[OLD+':'+p][1];new=sb[NEW+':'+p][1]
 assert sha(old)==row['original']['sha256'] and sha(new)==row['current']['sha256']
 assert (old==new)==row['byteEqual']
 if old!=new:changed.append(p)
assert len(matrix['packageClosure'])==21 and changed==['Sources/iTorahShortcutsActions/AIComposeInputController.swift']
package=sb[NEW+':Package.swift'][1].decode()
runtimepath=changed[0]
runtimediff=''.join(difflib.unified_diff(sb[OLD+':'+runtimepath][1].decode().splitlines(True),sb[NEW+':'+runtimepath][1].decode().splitlines(True),fromfile=OLD+':'+runtimepath,tofile=NEW+':'+runtimepath))
report={
 'schema':'INDEPENDENT_HANLIN_SDK_B4C_ALIGNMENT_SOURCE_CHECKS01','status':'PASS_SOURCE_AND_RETAINED_EVIDENCE_ONLY',
 'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'reviewer':'/root/shortcuts_source',
 'scope':'Static bytes/AST/raw evidence and read-only fixed Git object/index comparison. No original generator/test function imported or executed.',
 'sourceRoot':str(E),'sourceManifestSHA256':sha(mf_b),'verifiedPayloadCount':59,'verifiedPayloadBytes':total,'exactMembership':True,
 'base':BASE,'parent':PARENT,'baseOriginalCount':25,'baseOriginalProofs':baseproof,
 'wholeFileReversals':reverses,'canonicalManifestChangedKeys':['revision'],'sixOptIns':b['modules'] if isinstance(b,dict) else json.loads(newfiles[PATHS[1]])['modules'],
 'pbxObject':oid,'oldPBXObject':oldobj[0],'newPBXObject':newobj[0],'outsideObjectBytesExact':True,
 'liveDiffSHA256':sha(diff),'liveDiffExactlyFrozen':True,'onlyTwoWorkingChanges':names,'indexClean':True,'untrackedAbsent':True,
 'allOther23SelectedPhysicalInputsExact':True,'sixBindings':six,'tenPhysicalLocksExact':True,'trackedLockIndexRows':1803,'trackedLockRowsExactBaseAndIndex':True,
 'all25PhysicalModes':0o664,'GitMode':'100644','evidenceMode':0o644,'noChmod':True,
 'actualOriginalTestMethods':methods,'actualTestCounts':{'pass':8,'fail':0,'error':0,'skip':0},'testFileSHA256':sha(test),'testRawSHA256':sha(raw.encode()),'testInvocations':1,'testTimeoutSeconds':60,'reportedUnittestSeconds':0.296,'recordedOuterSeconds':result['durationSeconds'],
 'generationInvocations':1,'generationTimeoutSeconds':20,'generatorUnchanged':True,
 'vector837Intersection':[PATHS[0]],'authored14Intersection':[],'frozenPBXMatchesOld':True,'frozenAppLockUnchanged':True,'sixProtectedFrozenProofsExact':True,
 'sdkPackageInputCount':21,'sdkPackageIdenticalInputCount':20,'sdkChangedRuntimeInput':changed,'packageSwift':package,'runtimeDiff':runtimediff,
 'nativeLimits':['Selected six installed templates are exact; Compose is excluded from generated hosts but its changed source remains part of the linked Actions target.','No Swift, ABI, Xcode resolution or new lock/native acceptance is claimed.','Frozen A2UI04 carries the old PBX revision and is not automatically rebound to this tuple.','Original S3 d3/Q05/Q06 and Mac controls remain untouched.'],
 'readOnlyGitCommands':commands,
 'testsExecutedByReviewer':0,'generatorExecutedByReviewer':0,'MacCalls':0,'productWrites':0
}
assert not O.exists(),'Peer output namespace already exists; inspect rather than overwrite'
O.mkdir()
checker=Path(__file__).read_bytes()
with (O/'INDEPENDENT-SOURCE-CHECK.py').open('xb') as f:f.write(checker)
(O/'INDEPENDENT-SOURCE-CHECK.py').chmod(0o644)
rr=write_json('INDEPENDENT-SOURCE-CHECKS.json',report)
print(json.dumps({'result':rr,'payloads':59,'originals':25,'reversals':2,'locks':1803,'sixBindings':6,'testMethods':8,'vector837Intersection':[PATHS[0]],'runtimeChanged':changed,'GitCommands':len(commands),'packageSwift':package,'runtimeDiff':runtimediff},ensure_ascii=False))
