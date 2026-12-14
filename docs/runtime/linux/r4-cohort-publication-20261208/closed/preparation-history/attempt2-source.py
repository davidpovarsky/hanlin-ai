import pathlib,json,hashlib,subprocess,datetime,sys,re,ast
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81');base=pathlib.Path('/Users/m1/builds/hanlin-linux-r4-publication-preparation-ff770f81');execution=base/'execution'
head='69a8ee5af611303677d73bea6945038cdabc44db';old='202fb176545125edf45f8ff2a39b67f21ebcef9f';inventoryHead='7af662dcaf9eda324141db783be57fc29fee8f90';app160='b597867b63772a6bf8e691348466bafaf7fbe5b6'
def git(*args,**kw):return subprocess.check_output(['git']+list(args),cwd=str(root),timeout=45,**kw)
def sha(b):return hashlib.sha256(b).hexdigest()
assert base.is_dir() and not execution.exists()
(base/'preparation-history/attempt2-source.py').write_text(sys.argv[2])
(base/'preparation-history/attempt1-disposition.json').write_text(sys.argv[3]+'\n')
assert git('rev-parse','HEAD',text=True).strip()==head
assert git('status','--porcelain',text=True) in ('','?? .storage-pin\n')
assert git('branch','--show-current',text=True).strip()=='hanlin/linux-admission-20261208-ff770f81'
assert git('remote','get-url','origin',text=True).strip()=='https://github.com/davidpovarsky/hanlin-ai.git'
assert subprocess.run(['git','merge-base','--is-ancestor','67937c41e1dc2a33bc33c84ed90d76380aa19115',head],cwd=str(root),capture_output=True,timeout=30).returncode==1
subprocess.run(['git','merge-base','--is-ancestor',old,head],cwd=str(root),check=True,timeout=30)
changes=git('diff','--name-status',old,head,text=True).splitlines();assert changes
prefixes=('docs/runtime/linux/','Scripts/Runtime/linux-poc/simulator/candidate-0804/')
assert all(x.split('\t')[0] in ('A','M') and x.split('\t')[-1].startswith(prefixes) for x in changes)
paths=[x.split('\t')[-1] for x in changes]
assert 'docs/runtime/linux/simulator-0804-dispatch-source-20261208/apple-man/sandbox-exec.1' not in paths
assert 'docs/runtime/linux/simulator-0804-dispatch-source-20261208/dispatch-source-review/simulator-0804-dispatch-observations/frozen-apple-documentation-and-qualification.json' not in paths
tree={}
for item in git('ls-tree','-rz',head).split(b'\x00'):
 if not item:continue
 meta,p=item.split(b'\t',1);mode,kind,oid=meta.decode().split();tree[p.decode()]=(kind,oid)
v=json.loads((root/'docs/runtime/linux/r4-cohort-original-inventory-20261208/verification.json').read_text())
names={'Package.swift','Package.resolved','package.json','package-lock.json','dependency-lock.json'}
verifierBytes=(root/'docs/runtime/linux/r4-cohort-original-inventory-20261208/verify_final_inventory.py').read_bytes()
assert sha(verifierBytes)=='fb32400fa871acaf1f1615ff754d10e890d20998b1edad953a1557676c676b5c'
assignments=[x for x in ast.parse(verifierBytes).body if isinstance(x,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='EXCLUDED' for t in x.targets)]
assert len(assignments)==1
originalExcluded=re.compile(ast.literal_eval(assignments[0].value.args[0]))
selected={p for p in tree if (pathlib.PurePosixPath(p).name in names or p=='RuntimeDependencies.lock.json') and not originalExcluded.search(p)}
assert len(selected)==1933 and selected=={x['path'] for x in v['manifestParity']}
for x in v['manifestParity']+v['explicitInputParity']:assert tree[x['path']]==('blob',x['gitBlobID']),x['path']
for x in v['passedGatePayloadParity']:assert sha(git('show',head+':'+x['path']))==x['sha256']
ci=json.loads((root/'docs/runtime/linux/r4-cohort-publication-20261208/ci183-scoped-reuse.json').read_text())
assert len(ci['sourceFiles'])==39
for x in ci['sourceFiles']:assert sha(git('show',head+':'+x['path']))==x['sha256'],x['path']
later=git('diff','--name-only',inventoryHead,head,text=True).splitlines()
assert all(x.startswith('docs/runtime/linux/') for x in later)
own=set(git('diff','--name-only',app160,head,text=True).splitlines())
fresh=json.loads((root/'docs/runtime/linux/freshness-publication-r4-final-20261208/source-comparison.json').read_text())
assert not own.intersection(fresh['miniAppsIncremental']['paths'])
assert not own.intersection(fresh['releaseOwner']['previouslyReviewedPaths'])
for p,oid in fresh['protectedProductObjects']['base'].items():assert git('rev-parse',head+':'+p,text=True).strip()==oid
admission=json.loads((root/'docs/runtime/linux/admission-status.json').read_text())
for k in ['automaticRoutingEnabled','distributionAllowed','featureEnabledByDefault','productionDependencyAdded','productionProviderRegistered']:assert admission[k] is False
requests=('\n'.join(head+':'+p for p in paths)+'\n').encode()
sizes=git('cat-file','--batch-check',input=requests).decode().splitlines();assert len(sizes)==len(paths)
total=sum(int(x.split()[2]) for x in sizes);assert total<64*1024*1024
raw=git('cat-file','--batch',input=requests);off=0;records=[]
for path in paths:
 end=raw.index(b'\n',off);oid,kind,size=raw[off:end].decode().split();size=int(size);assert kind=='blob';off=end+1;b=raw[off:off+size];off+=size;assert raw[off:off+1]==b'\n';off+=1
 b.decode('utf8');assert b'\0' not in b
 assert hashlib.sha1(('blob '+str(size)+'\0').encode()+b).hexdigest()==oid
 assert not re.search(rb'(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{50,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)',b),path
 records.append({'path':path,'bytes':size,'gitBlobID':oid,'sha256':sha(b)})
assert off==len(raw)
body=sys.argv[1];bodypath=base/'pr-body-r4-cohort.md';assert not bodypath.exists();bodypath.write_text(body);execution.mkdir()
p=subprocess.run(['/opt/homebrew/bin/gh','api','repos/davidpovarsky/hanlin-ai/pulls/48'],cwd=str(root),capture_output=True,timeout=30)
(execution/'pr-before.stdout').write_bytes(p.stdout);(execution/'pr-before.stderr').write_bytes(p.stderr);assert p.returncode==0
pr=json.loads(p.stdout);assert pr['head']['sha']==old and pr['state']=='open' and pr['draft'] is True
assert pr['base']['sha']==app160
assert sha(pr['body'].encode())=='c4c18b061a000fe9af04195c2ffa6bf98779c2a28e12eb1010991f056942cbdd'
remote=git('ls-remote','origin','refs/heads/hanlin/linux-admission-20261208-ff770f81')
(execution/'remote-before.stdout').write_bytes(remote);assert remote.decode().split()[0]==old
audit={'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'head':head,'oldPublishedHead':old,'count':len(records),'bytes':total,'files':records,'allChangedFilesUTF8AndNULFree':True,'deletedPaths':[],'privateAncestorAbsent':True,'allowedPrefixes':list(prefixes),'documentationOnlyClaim':False,'originalInventoryExclusionsApplied':True,'initialOfflineAuditFailureRetained':True,'inventorySourceHead':inventoryHead,'all1933InventoryPathsAndBlobsUnchanged':True,'fiveExplicitInventoryInputBlobsUnchanged':True,'monitorPayloadSHA256Unchanged':True,'ciReuseScope':{'runID':48150539677,'attempt':1,'unchangedConsumedFiles':39,'newCICoverageClaimed':False,'wholeRuntimeTreeEqualityClaimed':False},'protectedProductScopesEqualApp160':5,'miniAppsExactOverlap':[],'releaseExactOverlap':[],'allProductFlagsFalse':True,'bodySHA256':sha(body.encode()),'oldBodySHA256':sha(pr['body'].encode()),'published':False}
ap=base/'publication-audit-r4-cohort.json';assert not ap.exists();ap.write_text(json.dumps(audit,indent=2,sort_keys=True)+'\n')
(execution/'prepared.json').write_text(json.dumps({'head':head,'oldPublishedHead':old,'bodyPath':str(bodypath),'bodySHA256':audit['bodySHA256'],'auditSHA256':sha(ap.read_bytes()),'draft':True,'state':'PREPARED_NOT_PUBLISHED'},indent=2,sort_keys=True)+'\n')
print(json.dumps({k:v for k,v in audit.items() if k!='files'}|{'auditSHA256':sha(ap.read_bytes()),'preparedDirectory':str(execution)}))
