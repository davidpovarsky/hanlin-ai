import pathlib,subprocess,hashlib,json,datetime,os,re
repo='/mnt/development/projects/hanlin-linux-source-authority-ff770f81.git'
base=pathlib.Path('/mnt/development/projects/hanlin-linux-expat-ci-git-source-ff770f81-r1')
assert not base.exists() and not base.is_symlink()
prefix='docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/11-expat-main/'
recipe='24aa7058009ff57c1d0363cb8846a91b1dff87ae'
ledger='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
refs=[
(recipe,prefix+'APKBUILD','26e072120af3cc5bade88ce27ff73d9d07bd0511',2750,'639f1221c09ac2f3598cd8b4497c78be21a9e20ce671b298becf8531473ddf57'),
(recipe,prefix+'response.body','827a9ef2b2aacc8b7863a41111707ae84fde7eee',4097,'6868197ae9571bee2f59cb17e297df30898d1724cd39f037c19e2ee406ae504b'),
(recipe,prefix+'response-receipt.json','995a1cc2cfee6eced802700fb547e094a32faad5',1916,'824711d3a6c06420ea9820444f947460097c851c56b382dce24ab649a764aba3'),
(recipe,prefix+'request.json','d384a38e569c5fcb837ab5372812c6d958d2721e',699,'bc06647aee623e8744dbb52c0a7604c5286eedc8abceebea4df3724ac59c3e0c'),
(recipe,prefix+'authenticated-source.json','f8367e914c7eba62e4df73c86c75438fb5308f7b',1334,'aa81bde5a7012975fd7db5885a5cfabbc395260043d528c3035d30df49ccf7ee'),
(recipe,prefix+'lexical-declarations.json','a7ec480c1ffb8c4828c456ec9968ddef997ee4ad',5341,'581a19bcd3f89c81341b641d247131e2aa42e142859721c7a68be6b119b45acd'),
(ledger,'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json','965e7628836e00c6701be858451e58509774c03d',613061,'daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b')]
objects={};calls=[]
def git(args,cap=1048576,stdin=None):
 p=subprocess.run(['/usr/bin/git','--git-dir='+repo,*args],input=stdin,capture_output=True,timeout=10)
 calls.append({'argv':args,'returncode':p.returncode,'stdoutBytes':len(p.stdout),'stderrBytes':len(p.stderr)})
 assert p.returncode==0 and not p.stderr,(args,p.returncode,p.stderr.decode(errors='replace'))
 assert len(p.stdout)<=cap,(args,len(p.stdout),cap)
 return p.stdout
def obj(oid,kind):
 assert re.fullmatch('[0-9a-f]{40}',oid)
 if oid in objects:
  assert objects[oid]['type']==kind
  return objects[oid]['body']
 size=int(git(['cat-file','-s',oid],64).strip())
 assert 0<=size<=1048576
 body=git(['cat-file',kind,oid])
 assert len(body)==size
 assert hashlib.sha1(kind.encode()+b' '+str(size).encode()+b'\0'+body).hexdigest()==oid
 objects[oid]={'type':kind,'body':body}
 assert sum(len(v['body']) for v in objects.values())<=2097152
 return body
def tree_entries(oid):
 body=obj(oid,'tree');out={}
 while body:
  mark=body.index(b'\0');head=body[:mark];mode,name=head.split(b' ',1)
  raw=body[mark+1:mark+21];assert len(raw)==20 and name not in out
  out[name]=(mode,raw.hex());body=body[mark+21:]
 return out
root={}
for commit in (recipe,ledger):
 body=obj(commit,'commit');first=body.split(b'\n',1)[0]
 assert first.startswith(b'tree ')
 root[commit]=first[5:].decode('ascii')
joins=[]
for commit,path,expected_oid,size,digest in refs:
 oid=root[commit];parts=path.split('/')
 for i,name in enumerate(parts):
  entries=tree_entries(oid);assert name.encode() in entries
  mode,oid=entries[name.encode()]
  assert mode in ([b'40000'] if i<len(parts)-1 else [b'100644'])
 assert oid==expected_oid
 body=obj(oid,'blob')
 assert len(body)==size and hashlib.sha256(body).hexdigest()==digest
 joins.append({'commit':commit,'path':path,'gitBlob':oid,'bytes':size,'sha256':digest})
ids=sorted(objects)
pack=git(['pack-objects','--stdout','--compression=6','--no-reuse-delta','--no-reuse-object'],2097152,('\n'.join(ids)+'\n').encode())
assert pack[:4]==b'PACK' and int.from_bytes(pack[4:8],'big')==2 and int.from_bytes(pack[8:12],'big')==len(ids)
assert hashlib.sha1(pack[:-20]).digest()==pack[-20:]
os.umask(0o022);base.mkdir(mode=0o755)
def write(name,body):
 p=base/name
 with p.open('xb') as f:f.write(body)
 return {'path':str(p),'bytes':len(body),'sha256':hashlib.sha256(body).hexdigest()}
pack_id=write('expat-source-objects.pack',pack)
record={'schema':1,'kind':'GENUINE_FIXED_GIT_OBJECT_TRANSPORT_SOURCE','recordedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'sourceRepository':repo,'sourceObjectsReadOnly':True,'networkCalls':0,'sourceRefsMutated':False,'collectorOrAuthenticatorExecuted':False,'archiveRequests':0,'objectCount':len(ids),'objectPayloadBytes':sum(len(v['body']) for v in objects.values()),'objects':[{'oid':k,'type':objects[k]['type'],'bytes':len(objects[k]['body']),'sha256':hashlib.sha256(objects[k]['body']).hexdigest()} for k in ids],'fixedReferences':joins,'pack':pack_id,'packTrailerSHA1':pack[-20:].hex(),'calls':calls,'qualification':'Native existing Git pack-objects/index-pack transport; this narrow fixed-object export wrapper is newly written. No full ancestry closure, legal clearance, target runtime pass or archive acceptance is claimed. Git objects are exact original object bytes, not reconstructed JSON or synthetic callbacks.','maximumPackedBytes':2097152}
record_id=write('source-transport.original.json',(json.dumps(record,indent=2,sort_keys=True)+'\n').encode())
source_id=write('export-fixed-git-objects.py',pathlib.Path(__file__).read_bytes())
print(json.dumps({'pack':pack_id,'record':record_id,'source':source_id,'objects':len(ids),'objectPayloadBytes':record['objectPayloadBytes'],'fixedReferenceBytes':sum(x['bytes'] for x in joins),'newCustodyRows':0,'archiveRequests':0}))
