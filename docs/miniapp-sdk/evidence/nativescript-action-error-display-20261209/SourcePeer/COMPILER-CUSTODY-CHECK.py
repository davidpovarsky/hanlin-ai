from pathlib import Path,PurePosixPath
import hashlib,json,stat,zipfile,collections,datetime
B=Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3')
E=B/'nativescript-action-error-display-source01'
T=B/'nativescript-action-error-display-tooling01'
projection=json.loads((E/'toolchain01/AUTHENTIC-COMPILER-ARCHIVE-PROJECTION.json').read_bytes())
q=json.loads((T/'QUALIFICATION.json').read_bytes())
sha=lambda b:hashlib.sha256(b).hexdigest()
def hashfile(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  while True:
   b=f.read(1024*1024)
   if not b:break
   h.update(b)
 return h.hexdigest()
a=Path(projection['zip']['path']);s=a.lstat()
assert stat.S_ISREG(s.st_mode) and not a.is_symlink()
assert s.st_size==projection['zip']['bytes']==q['archive']['bytes']==81922318
assert hashfile(a)==projection['zip']['sha256']==q['archive']['sha256']
mp=Path(projection['manifest']['path']);mb=mp.read_bytes()
assert len(mb)==projection['manifest']['bytes'] and sha(mb)==projection['manifest']['sha256']==q['sdkManifest']['sha256']
assert mb==(E/'toolchain01/ORIGINAL-SDK-MANIFEST.json').read_bytes()
expected={r['path'].removeprefix('nativescript/node_modules/typescript/'):r for r in projection['packageRows']}
assert len(expected)==q['fileCount']==130
qual={r['path']:r for r in q['members']};assert set(qual)==set(expected)
prefix='MiniAppSDK/nativescript/node_modules/typescript/'
destination=Path(q['destination'])
physical={str(p.relative_to(destination)) for p in destination.rglob('*') if p.is_file()}
assert physical==set(expected)
checked=[];modes=collections.Counter()
with zipfile.ZipFile(a) as z:
 infos=[i for i in z.infolist() if i.filename.startswith(prefix) and not i.is_dir()]
 assert len(infos)==130 and len({i.filename for i in infos})==130
 assert {i.filename[len(prefix):] for i in infos}==set(expected)
 for info in infos:
  name=info.filename[len(prefix):];p=PurePosixPath(name)
  assert p.as_posix()==name and not p.is_absolute() and '..' not in p.parts
  archive_mode=info.external_attr>>16
  assert stat.S_ISREG(archive_mode),name
  blob=z.read(info)
  row=expected[name];r=qual[name]
  assert len(blob)==row['bytes']==r['bytes']==info.file_size and sha(blob)==row['sha256']==r['sha256']
  actual=destination/name;ls=actual.lstat();assert stat.S_ISREG(ls.st_mode) and not actual.is_symlink() and ls.st_nlink==1
  assert actual.read_bytes()==blob
  assert stat.S_IMODE(ls.st_mode)==int(r['mode'],8)
  modes[(oct(stat.S_IMODE(archive_mode)),oct(stat.S_IMODE(ls.st_mode)))]+=1
  checked.append({'path':name,'bytes':len(blob),'sha256':sha(blob),'archiveMode':stat.S_IMODE(archive_mode),'materializedMode':stat.S_IMODE(ls.st_mode),'nlink':ls.st_nlink})
assert sum(r['bytes'] for r in checked)==q['bytes']==23624971
pj=json.loads((destination/'package.json').read_bytes())
assert pj['name']=='typescript' and pj['version']=='5.9.3' and pj['main']=='./lib/typescript.js'
assert hashfile(Path(q['node']['path']))==q['node']['sha256']
r={'schema':'INDEPENDENT_RETAINED_TS593_ARCHIVE_READ01','status':'PASS_BYTES_AND_METADATA_ONLY','utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'archive':q['archive'],'originalSDKManifestSHA256':sha(mb),'qualificationSHA256':sha((T/'QUALIFICATION.json').read_bytes()),'projectionSHA256':sha((E/'toolchain01/AUTHENTIC-COMPILER-ARCHIVE-PROJECTION.json').read_bytes()),'materializedDestination':str(destination),'memberCount':130,'totalBytes':23624971,'members':checked,'modePairs':[{ 'archive':a,'materialized':b,'count':n} for (a,b),n in modes.items()],'packageName':pj['name'],'packageVersion':pj['version'],'compilerMain':pj['main'],'compilerSHA256':hashfile(destination/'lib/typescript.js'),'actualNodeSourceReceipt':q['node'],'independentNodeBytesMatch':True,'noCompilerExecution':True,'noArchiveExtraction':True,'noSourceOrCacheWrites':True,'noMacCalls':True}
print(json.dumps(r,indent=2))
