from pathlib import Path
import sys,os,json,hashlib,stat,datetime,gzip,base64,shlex
sys.dont_write_bytecode=True;os.environ['PYTHONDONTWRITEBYTECODE']='1'
c=Path('/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01/consumer-framework02')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
result=c/'execution-build02/RESULT.json';assert sha(result)=='598533cdf5b97229d0dde7b5d26d5973a870259bdae4d8c56cf541df944f2d8f'
r=json.loads(result.read_text());assert r['status']=='PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW'
review=c/'build02-product-review/PRODUCT-SIGNATURE-SUPPORT-REVIEW.json';assert sha(review)=='221edb2346120e3d15c3760c4b9b0e8a16e63b7a032be05a5054a6e71b4304ba'
product=json.loads(review.read_text());fixtures={x['path']:x for x in json.loads((c/'fixture/CONSUMER_FIXTURE_MANIFEST.json').read_text())['files']}
compile_lists=[];compiled=[]
for p in sorted((c/'xcode-derived/Build/Intermediates.noindex').rglob('*.SwiftFileList')):
 rows=[]
 for line in p.read_text().splitlines():
  q=Path(line);relative=q.relative_to(c/'fixture').as_posix();f=fixtures[relative]
  assert q.is_file() and not q.is_symlink() and sha(q)==f['sha256'] and q.stat().st_size==f['bytes']
  rows.append({'path':str(q),'fixtureRelative':relative,'sha256':sha(q),'bytes':q.stat().st_size})
  compiled.append(relative)
 compile_lists.append({'path':str(p),'sha256':sha(p),'files':rows})
expected={'host/Sources/HanlinRequestFileHost.swift','host/Sources/NativeLinkIdentity.swift','tests/HanlinScriptExtensionsTests/HanlinSharedMiniAppRequestFileTests.swift','tests/HanlinScriptExtensionsTests/HanlinSharedMiniAppRequestTests.swift'}
assert len(compile_lists)==2 and len(compiled)==4 and set(compiled)==expected
log=c/'execution-build02/native.log';lines=log.read_text().splitlines();links=[]
for i,line in enumerate(lines):
 stripped=line.strip()
 if not stripped.startswith('/Applications/Xcode_27.2.app/') or '/usr/bin/clang ' not in stripped:continue
 argv=shlex.split(stripped)
 if '-o' not in argv:continue
 files=[]
 for n,a in enumerate(argv[:-1]):
  if a=='-filelist':
   index=n+2 if argv[n+1]=='-Xlinker' else n+1
   p=Path(argv[index]);assert c/'xcode-derived' in p.parents and p.is_file() and not p.is_symlink()
   data=p.read_text()
   objects=[]
   for item in data.splitlines():
    parts=shlex.split(item);assert len(parts)==1
    q=Path(parts[0])
    is_owned=c/'xcode-derived' in q.parents
    is_preview_stub=str(q)=='/Applications/Xcode_27.2.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/usr/lib/libPreviewsJITStubExecutor.a'
    assert is_owned or is_preview_stub
    assert q.is_file() and not q.is_symlink()
    objects.append({'path':str(q),'sha256':sha(q),'bytes':q.stat().st_size,'scope':'OWN_CONSUMER_OBJECT_OR_DEBUG_IMAGE' if is_owned else 'INSTALLED_XCODE_PREVIEW_EXECUTOR_ARCHIVE'})
   files.append({'path':str(p),'sha256':sha(p),'objects':objects})
 forbidden=[a for a in argv if any(x in a for x in ('RetainedOriginalDependencies','ReusedOriginalObjects','ReusedOriginalTargets','HanlinRichStateNativeHost'))]
 assert not forbidden
 links.append({'line':i+1,'argv':argv,'output':argv[argv.index('-o')+1],'fileLists':files,'forbiddenOriginalRawInputs':forbidden})
assert len(links)==4
audit={'owner':'/root/miniapps_share','observedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'resultSHA256':sha(result),'nativeLogSHA256':sha(log),'compileLists':compile_lists,'actualSwiftSourceFiles':compiled,'actualFreshProductionSwiftSourceCount':0,'actualHostAndWholeTestSwiftCount':4,'linkCommands':links,'scope':'Actual generated file lists plus compiler/link commands; no production source recompilation observed. Static link proof only; no test/device/runtime claim.'}
audit_path=c/'build02-product-review/SOURCE-COMPILE-LINK-REVIEW.json';data=(json.dumps(audit,indent=2)+'\n').encode()
with audit_path.open('xb') as f:f.write(data)
audit_path.chmod(0o644)
native=[
c/'CONSUMER-BUILD-BINDING-STAGE01.json',c/'CONSUMER-BUILD-BINDING-STAGE01-CLOSURE.json',
c/'CONSUMER-BUILD-ACTIVATION01.json',c/'CONSUMER-BUILD-ACTIVATION01-CLOSURE.json',
c/'CONSUMER-BUILD-ACTIVATION02.json',c/'CONSUMER-BUILD-ACTIVATION02-CLOSURE.json',
c/'BUILD02-INDEPENDENT-CLOSURE01.json',
c/'build-activation02/ORIGINAL-RUN_CONFIG.json',c/'build-activation02/ACTIVATED-RUN_CONFIG.json']
native+=sorted(p for p in (c/'controller-consumer03').iterdir() if p.is_file() and p.suffix in ('.json','.py'))
native+=sorted(p for p in (c/'execution-build02').iterdir() if p.is_file())
native+=sorted(p for p in (c/'build02-product-review').iterdir() if p.is_file())
native+=[Path(x['path']) for x in product['linkMaps']]
native+=[Path(x['path']) for x in compile_lists]
native+=[Path(x['path']) for link in links for x in link['fileLists']]
native+=[Path(product['xctestrun']['path'])]
rows=[];payload=[]
for p in native:
 m=p.lstat();assert stat.S_ISREG(m.st_mode) and not p.is_symlink()
 b=p.read_bytes();b.decode('utf-8')
 row={'path':p.relative_to(c).as_posix(),'bytes':len(b),'mode':stat.S_IMODE(m.st_mode),'sha256':hashlib.sha256(b).hexdigest()}
 assert not any(x['path']==row['path'] for x in rows)
 rows.append(row);payload.append(dict(row,base64=base64.b64encode(b).decode()))
assert len(payload)<80 and sum(x['bytes'] for x in rows)<6*1024**2
retained=[]
for p in sorted((c/'execution-build02/Build.xcresult').rglob('*')):
 if p.is_file():retained.append({'path':str(p),'bytes':p.stat().st_size,'mode':stat.S_IMODE(p.stat().st_mode),'sha256':sha(p)})
manifest={'schema':1,'owner':'/root/miniapps_share','sourceCommit':r['sourceCommit'],'runUUID':r['runUUID'],'buildResultSHA256':sha(result),'closureSHA256':sha(c/'BUILD02-INDEPENDENT-CLOSURE01.json'),'runtimeTests':0,'deviceActions':0,'files':rows,'fileCount':len(rows),'fileBytes':sum(x['bytes'] for x in rows),'binaryProductsTransferred':False,'originalXcresultRetainedNotTransferred':retained,'noDuplicateGenerationProof':'82fa/a24/3ff and three project files already preserved in b09; exact references retained in config/result only.'}
out=c/'build02-transfer02';out.mkdir(exist_ok=False)
mf=(json.dumps(manifest,indent=2)+'\n').encode();(out/'MANIFEST.json').write_bytes(mf)
packed=(json.dumps({'manifest':manifest,'files':payload},separators=(',',':'))+'\n').encode()
z=gzip.compress(packed,compresslevel=9,mtime=0);zp=out/'native-text-proof.json.gz';zp.write_bytes(z)
for p in out.iterdir():p.chmod(0o644)
assert sha(result)=='598533cdf5b97229d0dde7b5d26d5973a870259bdae4d8c56cf541df944f2d8f'
print(json.dumps({'packetPath':str(zp),'packetBytes':len(z),'packetSHA256':sha(zp),'manifestPath':str(out/'MANIFEST.json'),'manifestSHA256':hashlib.sha256(mf).hexdigest(),'files':len(rows),'fileBytes':manifest['fileBytes'],'sourceCompileAuditSHA256':hashlib.sha256(data).hexdigest(),'actualCompiled':compiled,'linkCommandCount':len(links),'runtimeTests':0}))
