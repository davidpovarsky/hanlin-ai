import pathlib,json,hashlib,subprocess,datetime,sys,re
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
base=pathlib.Path('/Users/m1/builds/hanlin-linux-publication-ff770f81-next')
execution=base/'publication-closed-execution';assert not execution.exists()
head='202fb176545125edf45f8ff2a39b67f21ebcef9f';old='d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8'
def git(*args,**kw):return subprocess.check_output(['git',*args],cwd=str(root),timeout=45,**kw)
def sha(b):return hashlib.sha256(b).hexdigest()
assert git('rev-parse','HEAD',text=True).strip()==head
assert not git('diff','--name-only',text=True).strip() and not git('diff','--cached','--name-only',text=True).strip()
assert subprocess.run(['git','merge-base','--is-ancestor','67937c41e1dc2a33bc33c84ed90d76380aa19115',head],cwd=str(root),capture_output=True,timeout=30).returncode==1
subprocess.run(['git','merge-base','--is-ancestor',old,head],cwd=str(root),check=True,timeout=30)
changes=git('diff','--name-status',old,head,text=True).splitlines();assert changes
assert all(x[0] in ['A','M'] and x.split('\t')[-1].startswith('docs/runtime/linux/') for x in changes)
paths=[x.split('\t')[-1] for x in changes]
assert not any(pathlib.PurePosixPath(p).name in {'Package.swift','Package.resolved','package.json','package-lock.json','dependency-lock.json','RuntimeDependencies.lock.json'} for p in paths)
for p,oid in [('.github/workflows/check-runtime-dependency-updates.yml','ae68606b9f7de2172281195c5a9da0ed3f386f53'),('Scripts/CI','9c4fc291bfbe3a9db67410b29263fbc428435cb8'),('Scripts/Runtime','6324020542e25cfa09b97b2fddc8953bef52ca23')]:
 assert git('rev-parse',head+':'+p,text=True).strip()==oid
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
body=sys.argv[1];assert '{{' not in body
bodypath=base/'pr-body-r6-closed.md';assert not bodypath.exists();bodypath.write_text(body)
execution.mkdir()
cmd=['/opt/homebrew/bin/gh','api','repos/davidpovarsky/hanlin-ai/pulls/48']
p=subprocess.run(cmd,cwd=str(root),capture_output=True,timeout=30)
(execution/'pr-before.stdout').write_bytes(p.stdout);(execution/'pr-before.stderr').write_bytes(p.stderr);assert p.returncode==0
pr=json.loads(p.stdout);assert pr['head']['sha']==old and pr['state']=='open' and pr['draft'] is True
assert pr['base']['sha']=='b597867b63772a6bf8e691348466bafaf7fbe5b6'
assert sha(pr['body'].encode())=='26b0ddf226946c72a1da6a44c325d8dc28b1280b12af14e513a9352345fe4a81'
remote=git('ls-remote','origin','refs/heads/hanlin/linux-admission-20261208-ff770f81')
(execution/'remote-before.stdout').write_bytes(remote);assert remote.decode().split()[0]==old
audit={'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'head':head,'oldPublishedHead':old,'count':len(records),'bytes':total,'files':records,'allNewChangedFilesUTF8AndNULFree':True,'deletedPaths':[],'privateAncestorAbsent':True,'changesDocumentationOnly':True,'ciSourceObjectsUnchanged':True,'inventorySelectedBasenamesChanged':False,'bodySHA256':sha(body.encode()),'oldBodySHA256':sha(pr['body'].encode()),'published':False}
ap=base/'publication-audit-r6-closed.json';assert not ap.exists();ap.write_text(json.dumps(audit,indent=2,sort_keys=True)+'\n')
(execution/'prepared.json').write_text(json.dumps({'head':head,'oldPublishedHead':old,'bodyPath':str(bodypath),'bodySHA256':audit['bodySHA256'],'auditSHA256':sha(ap.read_bytes()),'draft':True,'state':'PREPARED_NOT_PUBLISHED'},indent=2,sort_keys=True)+'\n')
print(json.dumps({k:v for k,v in audit.items() if k!='files'}|{'auditSHA256':sha(ap.read_bytes()),'preparedDirectory':str(execution)}))
