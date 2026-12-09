import sys,json,pathlib,hashlib,stat,subprocess,resource,re,datetime,os
E=pathlib.Path(sys.argv[1]); repo=sys.argv[2]
def sha(b): return hashlib.sha256(b).hexdigest()
def read(p):
 st=p.lstat(); assert stat.S_ISREG(st.st_mode),str(p)
 b=p.read_bytes(); return b,{'path':str(p),'bytes':len(b),'sha256':sha(b),'mode':stat.S_IMODE(st.st_mode),'nlink':st.st_nlink}
def git(args,cwd=None):
 cmd=['git','--no-optional-locks']+(['-C',str(cwd)] if cwd else ['--git-dir='+repo])+args
 p=subprocess.run(cmd,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12)
 assert p.returncode==0,(cmd,p.returncode,p.stderr.decode())
 return p.stdout
mb,mr=read(E/'MANIFEST.json'); assert mr['sha256']=='2ee990d9b4722ca3b9fe5c5f1e890316e82b23ac1b878f3c95f827d2e08803d5'
m=json.loads(mb); base=m['base']; W=pathlib.Path(m['worktree']); checks=[]
actual={str(p.relative_to(E)) for p in E.rglob('*') if p.is_file() or p.is_symlink()}
expected={r['path'] for r in m['files']}|{'MANIFEST.json'}; assert actual==expected,(actual-expected,expected-actual)
for row in m['files']:
 b,got=read(E/row['path']); assert all(got[k]==row[k] for k in ['bytes','sha256','mode']),row['path']; checks.append(got)
assert len(checks)==43 and sum(r['bytes'] for r in checks)==894214
origins=[]
for row in json.loads((E/'COPY-MAP.json').read_bytes()):
 b,got=read(pathlib.Path(row['source'])); dest=(E/row['destination']).read_bytes()
 assert b==dest and got['bytes']==row['bytes'] and got['sha256']==row['sha256'] and got['mode']==row['sourceMode'] and got['nlink']==row['sourceNlink'],row
 origins.append({'source':row['source'],'destination':row['destination'],'bytes':len(b),'sha256':sha(b),'sourceMode':got['mode'],'destinationMode':stat.S_IMODE((E/row['destination']).stat().st_mode)})
readset=[]
for row in m['files']:
 if row['path'].startswith(('Original/','Readset/')):
  rel=row['path'].split('/',1)[1]; b=git(['show',base+':'+rel]); want=(E/row['path']).read_bytes(); assert b==want,row['path']
  readset.append({'path':rel,'sourceCopy':row['path'],'bytes':len(b),'sha256':sha(b),'gitRevision':base})
source_rel=m['candidateRows'][0]['path']; test_rel=m['candidateRows'][1]['path']
source=(E/'Source'/source_rel).read_bytes(); old=(E/'Original'/source_rel).read_bytes()
ops=json.loads((E/'SOURCE-REVERSE-OPERATIONS.json').read_bytes())['forwardOperations']; rev=source; steps=[]
for op in reversed(ops):
 a=op['new'].encode(); b=op['old'].encode(); assert rev.count(a)==1,op['label']; assert sha(rev)==op['newSHA256']
 rev=rev.replace(a,b,1);assert sha(rev)==op['oldSHA256'];steps.append({'label':op['label'],'restoredSHA256':sha(rev)})
assert rev==old
test=(E/'Source'/test_rel).read_bytes(); oldtest=(E/'Original'/test_rel).read_bytes()
insert=json.loads((E/'TEST-REVERSE-OPERATIONS.json').read_bytes())['removeExactlyOnce'].encode()
assert insert==(E/'TEST-INSERTION.swift').read_bytes() and len(insert)==3940 and test.count(insert)==1
assert test.replace(insert,b'',1)==oldtest
idx=oldtest.index(b'    private func recordBytes'); assert test==oldtest[:idx]+insert+oldtest[idx:]
oldnames=re.findall(rb'\bfunc\s+(\w+)\s*\(',oldtest); newnames=re.findall(rb'\bfunc\s+(\w+)\s*\(',test)
assert oldtest.count(b'@Test')==8 and test.count(b'@Test')==10
assert len(oldnames)==11 and len(newnames)==13
preamble=b'public struct HanlinAwaitInvocationResultIntent: AppIntent {'; suffix=b'private enum HanlinInvocationResultError: LocalizedError {'
assert source.split(preamble)[0]==old.split(preamble)[0] and source.split(suffix)[1]==old.split(suffix)[1]
start=b'        guard let command = try store.command(for: id) else {'
end=b'\n    }\n}\n\nprivate enum HanlinInvocationResultError'
oldbody=old[old.index(start):old.index(end)]
body=source[source.index(start):source.index(end)]
cancel=b'            case .cancelled:\n                throw CancellationError()\n'
assert body.count(cancel)==1
normal=body.replace(cancel,b'',1).replace(b'                return result',b'                return .result(value: result, snippetIntent: HanlinInvocationSnippetIntent(invocationID: id))',1)
assert normal==oldbody and sha(normal)=='bc17fae6d063bcb7e73ab4ae5aa03a9d7c96399fc35591f5a5d692cd14f62315'
members=[]
for n,count in [('A2UI-837.json',837),('A2UI-AUTHORED14.json',14),('SDK-CURRENT44.json',44)]:
 data=json.loads((E/'Membership'/n).read_bytes()); paths=[x['path'] for x in data['files']]; assert len(paths)==count
 hit=sorted(set(paths)&{source_rel,test_rel}); assert not hit
 members.append({'path':n,'count':len(paths),'intersection':hit})
indexpath=pathlib.Path(git(['rev-parse','--git-path','index'],W).decode().strip())
if not indexpath.is_absolute():indexpath=W/indexpath
ib=indexpath.read_bytes()
head=git(['rev-parse','HEAD'],W).decode().strip(); assert head==base
status=git(['status','--porcelain=v1','--untracked-files=all'],W).decode()
assert status==''.join(' M '+p+'\n' for p in [source_rel,test_rel])
patch=git(['diff','--no-ext-diff','--binary','--',source_rel,test_rel],W);assert patch==(E/'PRODUCT.patch').read_bytes()
assert not git(['diff','--cached','--name-only'],W)
live=[]
for row in m['candidateRows']:
 b,got=read(W/row['path']); assert b==(E/'Source'/row['path']).read_bytes() and got['mode']==row['physicalMode'] and got['nlink']==1
 entry=git(['ls-files','-s','--',row['path']],W).decode().strip(); assert entry.startswith('100644 ')
 before9d=git(['show','9d0a2ba436fbe0bc39bb95ffee00b9746e70bef5:'+row['path']]); assert sha(before9d)==row['fixed9d0SHA256']
 live.append({'path':row['path'],'bytes':got['bytes'],'sha256':got['sha256'],'physicalMode':got['mode'],'nlink':got['nlink'],'indexEntry':entry,'fixed9d0SHA256':sha(before9d)})
assert indexpath.read_bytes()==ib and git(['rev-parse','HEAD'],W).decode().strip()==head
pkg=git(['show',base+':Packages/HanlinPlatform/Package.swift']); assert sha(pkg)=='b9a0f78cdd43aab5af95e5fb2923fad23b6876e94c71b714e5493a394d002b82'
out={'schema':'INDEPENDENT_LEGACY_WAIT_SOURCE_CHECKS_1','utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'manifest':mr,'payloadCount':len(checks),'payloadBytes':sum(x['bytes'] for x in checks),'payloadRows':checks,'exactManifestMembership':True,'originCount':len(origins),'originRows':origins,'fixedGitRows':readset,'sourceReversal':steps,'testInsertion':{'bytes':len(insert),'sha256':sha(insert),'fullOriginalRestored':True,'originalPrefixBytes':idx,'originalSuffixBytes':len(oldtest)-idx,'oldMethodCount':8,'newMethodCount':10,'oldFunctionNames':[x.decode() for x in oldnames],'newFunctionNames':[x.decode() for x in newnames]},'originalBodyNormalization':{'bytes':len(normal),'sha256':sha(normal),'equalsWholeOriginal':True,'onlyNormalizations':['Remove newly added cancelled branch','Restore String return to original result/Snippet expression'],'allNonWaitTypesExact':True,'privateErrorSuffixExact':True},'membership':members,'worktree':{'head':head,'status':status,'indexSHA256':sha(ib),'indexUnchangedByReview':True,'cachedDiffEmpty':True,'patchSHA256':sha(patch),'rows':live},'package':{'path':'Packages/HanlinPlatform/Package.swift','bytes':len(pkg),'sha256':sha(pkg),'swiftTools':'6.2','swiftLanguageModes':['v6'],'testTargetHasOriginalModuleDependency':True},'execution':{'Swift':False,'test':False,'producer':False,'native':False,'Mac':False,'authorWorktreeMutation':False},'resources':{'selfMaxRSSBytes':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,'childMaxRSSBytes':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}}
print(json.dumps(out,ensure_ascii=False,indent=2))
