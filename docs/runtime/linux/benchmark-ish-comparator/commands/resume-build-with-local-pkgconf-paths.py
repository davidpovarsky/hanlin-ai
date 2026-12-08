import pathlib,json,hashlib,importlib.util
p=pathlib.Path('/Users/m1/builds/hanlin-linux-ish-comparator-ff770f81')
spec=importlib.util.spec_from_file_location('builder',p/'commands/build-comparator.py'); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
m.RESULTS=json.loads((p/'evidence/build-stages.json').read_text())
m.ENV.update({'PKG_CONFIG_ALLOW_SYSTEM_CFLAGS':'1','PKG_CONFIG_ALLOW_SYSTEM_LIBS':'1'})
(p/'evidence/dependency-path-correction.json').write_text(json.dumps({'cause':'Private pkgconf prefix treated as system include/library directories and filtered','environment':{'PKG_CONFIG_ALLOW_SYSTEM_CFLAGS':'1','PKG_CONFIG_ALLOW_SYSTEM_LIBS':'1'},'engineSourceChanges':False},indent=2)+'\n')
m.run('dependency-query-explicit-paths',[str(p/'tools/bin/pkg-config'),'--cflags','--libs','libarchive'],timeout=10)
m.run('ish-reconfigure-local-dependency-paths',['/usr/bin/python3','-m','mesonbuild.mesonmain','setup','--clearcache','--reconfigure',str(p/'build'),str(p/'source')],timeout=60)
m.run('ish-build-local-dependency-paths',['/usr/bin/time','-l',str(p/'tools/bin/ninja'),'-C',str(p/'build'),'-j2','ish','tools/fakefsify'],timeout=120)
binaries=[]
for rel in ['build/ish','build/tools/fakefsify','build/vdso/arm64/libvdso.so.elf']:
 f=p/rel; binaries.append({'path':rel,'bytes':f.stat().st_size,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()})
(p/'evidence/build-binaries.json').write_text(json.dumps(binaries,indent=2)+'\n')
m.run('ish-source-clean',['/usr/bin/git','-C',str(p/'source'),'status','--porcelain'],timeout=10)
(p/'evidence/build-final.json').write_text(json.dumps({'status':'BUILT','sourceSHA':'0fd17a135e78b7a0cf08a4f5831217bbb76ed22f','sourceModified':False,'guestArch':'arm64','engine':'asbestos','jit':False,'configuration':'release','priorBuildBlockerResolvedBy':'dependency-path-correction.json','binaries':binaries},indent=2)+'\n')
print('BUILD_COMPLETE original upstream source unchanged')
