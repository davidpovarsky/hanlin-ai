import os,sys,json,pathlib,hashlib,stat,subprocess,resource,ast,re,datetime
resource.setrlimit(resource.RLIMIT_AS,(134217728,134217728))
H=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
B=pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3')
E=H/'project-graph-remaining22-source01'
P=H/'peer-project-graph-remaining22-source01'
G=pathlib.Path('/mnt/development/projects/git-mirrors/hanlin-ai.git')
HEAD='0ea778e8f98f528e87e0bb901826d1c5b2a3a496'
sha=lambda b:hashlib.sha256(b).hexdigest()
def read(p,expected=None):
 b=p.read_bytes()
 if expected:assert sha(b)==expected,(str(p),sha(b),expected)
 return b
def js(p,expected=None):return json.loads(read(p,expected))
def stable(p):
 a=p.lstat();assert stat.S_ISREG(a.st_mode) and a.st_nlink==1,str(p)
 b=p.read_bytes();z=p.lstat()
 assert (a.st_dev,a.st_ino,a.st_mode,a.st_size,a.st_mtime_ns)==(z.st_dev,z.st_ino,z.st_mode,z.st_size,z.st_mtime_ns),str(p)
 return b,{'sha256':sha(b),'bytes':len(b),'mode':stat.S_IMODE(a.st_mode),'inode':a.st_ino,'mtime_ns':a.st_mtime_ns}
env=os.environ.copy();env.update(GIT_OPTIONAL_LOCKS='0',GIT_CONFIG_NOSYSTEM='1',GIT_CONFIG_GLOBAL='/dev/null',GIT_NO_REPLACE_OBJECTS='1')
def git(*a,inp=None):
 c=['git','--no-optional-locks','--git-dir',str(G),'-c','core.packedGitWindowSize=8m','-c','core.packedGitLimit=16m','-c','core.preloadIndex=false','-c','index.threads=1',*a]
 r=subprocess.run(c,input=inp,stdout=subprocess.PIPE,stderr=subprocess.PIPE,env=env,timeout=20)
 assert r.returncode==0,(a,r.returncode,r.stderr.decode())
 return r.stdout
mf=js(E/'SOURCE-MANIFEST.json','9e0de489cb9de1b556dcb51f6ca0eb1e4d0df7657a324bd85c18d24b5e4cab02')
pre=js(E/'actual01/PRE.json','dab7af5d1ef30cc29f321d25b0c7f7c78fce30ebe631154204880397ab7f47c3')
old=js(H/'miniapps-provider-product-projection-source01/immutable01/TEST-INPUT-VECTOR-ACTUAL.json','24fbfd5838b8567100f07a6b9e515a390fe20971ca4f08e77a0f23b26d6616c8')
assert mf['sourceCommit']==HEAD and mf['payloadCount']==797 and mf['payloadBytes']==9442155
rows={x['path']:x for x in mf['files']};assert len(rows)==797 and set(rows)==set(pre['inputs'])
oldpaths={x['path'] for x in old['files']}
siblings={f'Packages/{p}/{n}' for p in ('HanlinAgentSDK','HanlinPlatform') for n in ('Package.swift','Package.resolved')}
exact=oldpaths|siblings|{'HanlinMiniAppsApp/Info.plist'}
rawtree=git('ls-tree','-r','-z',HEAD,'--','AI_HLY','HanlinMiniAppsExtensions',*sorted(exact))
tree={}
for line in rawtree.split(b'\0'):
 if not line:continue
 meta,path=line.split(b'\t',1);mode,typ,obj=meta.decode().split();p=path.decode()
 if p in exact or (p.startswith('AI_HLY/') and p.endswith('.swift')) or (p.startswith('HanlinMiniAppsExtensions/') and (p.endswith('/Info.plist') or p.endswith('.entitlements'))):
  assert typ=='blob';tree[p]={'gitMode':mode,'gitObject':obj}
assert set(tree)==set(rows),(len(tree),sorted(set(tree)^set(rows)))
swifts=sorted(p for p in tree if p.startswith('AI_HLY/') and p.endswith('.swift'))
extension=sorted(p for p in tree if p.startswith('HanlinMiniAppsExtensions/') and (p.endswith('/Info.plist') or p.endswith('.entitlements')))
assert len(swifts)==763 and len(extension)==14
current={}
for p,row in rows.items():
 b,s=stable(E/'source'/p);assert s==pre['inputs'][p],(p,s,pre['inputs'][p])
 assert s['bytes']==row['bytes'] and s['sha256']==row['sha256'] and s['mode']==row['physicalMode'],p
 assert tree[p]['gitMode']==row['gitMode'] and tree[p]['gitObject']==row['gitObject'],p
 current[p]=s
actualpaths={p.relative_to(E/'source').as_posix() for p in (E/'source').rglob('*') if p.is_file() or p.is_symlink()}
assert actualpaths==set(rows)
ordered=sorted(rows)
batch=git('cat-file','--batch',inp=(''.join(rows[p]['gitObject']+'\n' for p in ordered)).encode())
pos=0;total=0
for p in ordered:
 end=batch.index(b'\n',pos);obj,typ,size=batch[pos:end].decode().split();n=int(size);start=end+1;body=batch[start:start+n]
 assert batch[start+n:start+n+1]==b'\n' and typ=='blob' and obj==rows[p]['gitObject'],p
 assert n==rows[p]['bytes'] and sha(body)==rows[p]['sha256'],p
 pos=start+n+1;total+=n
assert pos==len(batch) and total==9442155
for r in old['files']:
 expected='eaeacb1d3c3f100da1c212a21a7e3214c81037f47f545d0d02f5465299baff57' if r['path']=='Scripts/CI/IntegrationValidation/miniapps_provider_sources.json' else r['sha256']
 assert rows[r['path']]['sha256']==expected,r['path']
test=read(E/'source/Scripts/CI/IntegrationValidation/test_project_graph.py','fa83591696980221556f0ae86575f756a8848127752ece28e6a050d4137d5182').decode()
cls=next(n for n in ast.parse(test).body if isinstance(n,ast.ClassDef) and n.name=='ProjectGraphTests')
allmethods=[n.name for n in cls.body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)) and n.name.startswith('test_')]
excluded=['test_registered_graph','test_reject_declared_but_unlinked_product']
selected=['test_project_graph.ProjectGraphTests.'+x for x in allmethods if x not in excluded]
assert len(allmethods)==24 and len(selected)==22 and selected==mf['selectors'] and mf['priorTwoExcluded']==excluded
res=js(E/'actual01/project-graph-remaining22.json','a9bbd2da5369c21345a05b3ee922b688cae4a0647a7cee1a6341c93b6353ca91')
summary=js(E/'actual01/SUMMARY.json','3cb0d931ca60794a53682a068ee93b9d31cfeb82a185b42ab93cfa4ec27be39a')
assert res['argv']==['/usr/bin/python3','-B','-m','unittest','-v']+selected
assert pre['commands']==[['project-graph-remaining22',res['argv']]]
stdout=read(E/'actual01/project-graph-remaining22.stdout',res['stdoutSHA256'])
stderr=read(E/'actual01/project-graph-remaining22.stderr',res['stderrSHA256'])
assert stdout==b'' and stderr.decode()==res['stderr'] and res['stdout']==''
oklines=re.findall(r'^(\w+) \((test_project_graph\.ProjectGraphTests\.\w+)\) \.\.\. ok$',stderr.decode(),re.M)
assert [s for _,s in oklines]==selected and 'Ran 22 tests in 2.390s\n\nOK\n' in stderr.decode()
assert res['returncode']==0 and not res['timedOut'] and res['signals']==[] and res['pid']==3875511 and res['pgid']==3875511
assert res['knownClosure']=={'pid':'ESRCH','pgid':'ESRCH'}
assert summary['success'] and summary['selectedMethods']==22 and summary['originalCommands']==1 and summary['priorTwoReplayed'] is False
assert summary['all797InputsUnchangedDuringCommand'] is True and summary['snapshotManifestSHA256']==sha(read(E/'SOURCE-MANIFEST.json'))
assert summary['allocatedAfterBytes']<=pre['diskCapBytes']==67108864 and pre['addressSpaceCapBytes']==268435456
assert pre['freeBytes']>=5*1024**3 and pre['memAvailableBytes']>=1024**3
assert [pre[k] for k in ('childSeconds','termDrainSeconds','killWaitSeconds','outerSeconds')]==[60,5,2,180]
assert pre['perFileOutputCapBytes']==8388608 and pre['noInstall'] is True and pre['nativeAcceptance']=='NOT_RUN'
driver=read(E/'RUN.py','08e982e5255e692d7a571c710d09c94b0013855b4f1250d503dd01c40878e4e2')
assert read(E/'actual01/RUN.py')==driver
original=read(H/'miniapps-provider-product-projection-source01/immutable01/driver-source01/RUN.py','4002156666527dcc814e7b7a4dc093d87ed0301e8e86971fb66ecde9cdbe6f8c')
start=original.index(b'for name,argv in commands:')
end=original.index(b'assert git("rev-parse","HEAD").decode().strip()==head',start)
loop=original[start:end]
assert loop==read(E/'ORIGINAL-EXECUTION-LOOP.py','e8fa95d34ec6ac56ff2a95ae735cadd04d0e02f667b62f5e5b5838ee29a31603')
assert len(loop)==1639 and driver.count(loop)==1 and pre['originalLoopSHA256']==sha(loop)
assert sha(read(pathlib.Path('/usr/bin/python3')))==old['python']['sha256']=='6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410'
closure=js(E/'ROOT-KNOWN-CLOSURE.json','1e930caeb43148a6687f4b151ebd85e622f8a7dda6c40af82f95dccf2d8dddcc')
assert closure['knownPID']==res['pid'] and closure['knownPGID']==res['pgid'] and len(closure['samples'])==2
assert all(x['pid']=='ESRCH' and x['pgid']=='ESRCH' and x['atUTC']>res['endedUTC'] for x in closure['samples'])
assert closure['signalsSent']==0 and closure['arbitraryDescendantClaim'] is False
provider=js(E/'PROVIDER-RESULT.json','5448b9dba80f6bb0aff4610a095c4bdc48b874b0ea597c807aa047ea619211d2')
structured=provider.get('structuredContent') or json.loads(next(x['text'] for x in provider['content'] if x['type']=='text'))
job=structured.get('job',structured)
assert job['id']=='job_e6c9b8553907' and job['status']=='succeeded' and job['exit_code']==0 and job['error'] is None and job['output_truncated'] is False
assert res['startedUTC']>=job['started_at'] and res['endedUTC']<=job['finished_at']
assert 'a9bbd2da5369c21345a05b3ee922b688cae4a0647a7cee1a6341c93b6353ca91' in job['output'] and '3cb0d931ca60794a53682a068ee93b9d31cfeb82a185b42ab93cfa4ec27be39a' in job['output']
share=js(B/'share-system-fixture-restoration-source01/local-publication01/COMMIT.json','a7314006b676c3cdfab889c164502c440012f0a714d708b42e7ce56392770a0d')
sharepaths=git('diff','--name-only','-z',HEAD,share['commit']).decode().split('\0')[:-1]
assert set(sharepaths)==set(share['allChangedPaths']) and len(sharepaths)==41 and not (set(sharepaths)&set(rows))
merged='f43a5753216da626774ee2b2d0b0b00b4d0852c0'
mergepaths=git('diff','--name-only','-z',HEAD,merged).decode().split('\0')[:-1]
assert set(mergepaths)==set(sharepaths)
temp=list((E/'temporary').iterdir());assert temp==[]
refs=[]
for name in ['SOURCE-MANIFEST.json','PREPARE-SOURCE.py','PREPARATION.json','PREPARATION-PROVIDER-RESULT.json','RUN.py','ORIGINAL-EXECUTION-LOOP.py','DISPATCH.py','PROVIDER-RESULT.json','ROOT-KNOWN-CLOSURE.json','ROOT-REVIEW.json','RESOURCE-COMMIT.json','RESOURCE-RELEASE.json','actual01/PRE.json','actual01/RUN.py','actual01/project-graph-remaining22.json','actual01/project-graph-remaining22.stderr','actual01/project-graph-remaining22.stdout','actual01/SUMMARY.json']:
 b=read(E/name);refs.append({'path':str(E/name),'bytes':len(b),'sha256':sha(b)})
check={
 'schema':'SOURCE_INDEPENDENT_SAVED_PROJECT_GRAPH_REMAINING22_CHECKS','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'reviewer':'/root/shortcuts_source','sourceCommit':HEAD,'allAssertionsPassed':True,
 'references':refs,'snapshot':{'count':797,'bytes':total,'allGitModesObjectsAndBodiesExact':True,'completeFixedGitSelectionExact':True,'allPhysicalHashesModesAndPREInodeMtimeExact':True,'fullPhysicalMembershipExact':True,'gitTreeReadSHA256':sha(rawtree),'physicalVectorSHA256':sha(json.dumps(current,sort_keys=True,separators=(',',':')).encode()),'counts':{'allAISwift':len(swifts),'extensionInfoAndEntitlements':len(extension),'appInfo':1,'original15':len(oldpaths),'canonicalSiblingManifestsAndLocks':len(siblings)},'original15AcceptedProviderOverride':True},
 'selection':{'originalMethods':allmethods,'excludedAlreadyRun':excluded,'selected':selected,'raw22OkLinesExactlyMatch':True,'originalTestSHA256':mf['testSHA256']},
 'run':{'pid':res['pid'],'pgid':res['pgid'],'startedUTC':res['startedUTC'],'endedUTC':res['endedUTC'],'elapsedSeconds':res['elapsedSeconds'],'frameworkSeconds':2.390,'returncode':0,'timedOut':False,'signals':[],'stdoutEmpty':True,'rawOutputsMatchReceipt':True,'originalLoopBytes':len(loop),'originalLoopSHA256':sha(loop),'oldDriverSHA256':sha(original),'sameDriverAtRun':True,'pythonSHA256':old['python']['sha256'],'providerJobID':job['id'],'providerNaturalSuccess':True},
 'limits':{k:pre[k] for k in ('freeBytes','memAvailableBytes','childSeconds','termDrainSeconds','killWaitSeconds','outerSeconds','addressSpaceCapBytes','diskCapBytes','perFileOutputCapBytes')},
 'observedUsage':{k:summary[k] for k in ('allocatedAfterBytes','maxChildRSSKiB','driverPeakRSSKiB')},
 'closure':{'originalSinglePostWait':res['knownClosure'],'separateRootPairedLater':closure,'newReviewerProcessProbe':False,'temporaryDirectoryEmptyNow':True},
 'laterShareMembership':{'donor':share['commit'],'rootMerge':merged,'changedPaths':41,'inputIntersection':[],'testProvenanceRemains':HEAD,'noFullTreeEquivalenceClaim':True},
 'scope':{'testReplay':False,'compilerOrProducerInvocation':False,'nativeCalls':0,'importsOfReviewedModules':False,'gitMutation':False,'sourceCopiesMade':0},
 'reviewerUsage':{'maxRSSKiB':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,'maxGitChildRSSKiB':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'addressSpaceCapBytes':134217728,'ownDiskCapBytes':16777216}
}
P.mkdir(exist_ok=False)
data=(json.dumps(check,ensure_ascii=False,indent=2)+'\n').encode()
fd=os.open(P/'CHECKS.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
with os.fdopen(fd,'wb') as f:f.write(data)
print(json.dumps({'path':str(P/'CHECKS.json'),'bytes':len(data),'sha256':sha(data),'allAssertionsPassed':True,'snapshotCount':797,'snapshotBytes':total,'sourceCommit':HEAD,'selectedMethods':22,'currentShareIntersection':[],'reviewerUsage':check['reviewerUsage']},ensure_ascii=False))
