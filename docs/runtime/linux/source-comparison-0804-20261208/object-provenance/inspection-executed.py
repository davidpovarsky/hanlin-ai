from pathlib import Path
import json,hashlib,zipfile,importlib.util,sys,subprocess,datetime,time,os,signal
sys.dont_write_bytecode=True
outer=Path('/Users/m1/builds/hanlin-linux-object-provenance-0804-ff770f81')
assert not outer.exists()
outer.mkdir();(outer/'inputs').mkdir();(outer/'raw').mkdir()
(outer/'inspection-executed.py').write_bytes(Path(__file__).read_bytes())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def hbytes(x):return hashlib.sha256(x).hexdigest()
def hfile(p):
 h=hashlib.sha256()
 with Path(p).open('rb') as f:
  for block in iter(lambda:f.read(1024*1024),b''):h.update(block)
 return h.hexdigest()
def save(p,v):
 with Path(p).open('x') as f:json.dump(v,f,indent=2,sort_keys=True);f.write('\n')
tool=Path('/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/dwarfdump')
source=Path('/Users/m1/builds/hanlin-linux-comparator-analysis-ff770f81/comparator-executed.py')
report=Path('/Users/m1/builds/hanlin-linux-comparator-analysis-ff770f81/analysis-r1/comparison.json')
result={'schema':1,'startedAt':now(),'status':'FAILED','scope':'Exactly three macOS object pairs: bounded CU metadata and literal embedded LLVM command-line fields, no artifact execution','nativeExecution':False,'rebuild':False,'automaticRetry':False,'semanticEquivalenceClaim':False,'compilerCauseEstablished':False,'objects':[]}
started=time.monotonic()
try:
 assert hfile(source)=='414816fe5fd57e2ccf3e2391c5ac42c1d670cd9b62106afc06dc7490031b85b5'
 assert hfile(report)=='a3446808c4f9e0963e2d4fc9bef7e8c1e41063aa0528dd68f7102a48139c6783'
 assert hfile(tool)=='a1cbe74582bcd0bb0bdb1e51663d79eceac2d229fa9041e3003245d7d7f4bb0b'
 data=json.loads(report.read_text())
 spec=importlib.util.spec_from_file_location('frozen_artifact_parser',source);parser=importlib.util.module_from_spec(spec);spec.loader.exec_module(parser)
 version=subprocess.run([str(tool),'--version'],capture_output=True,timeout=3)
 result['tool']={'path':str(tool),'resolved':str(tool.resolve()),'sha256':hfile(tool),'versionExit':version.returncode,'version':version.stdout.decode(),'stderr':version.stderr.decode()}
 assert version.returncode==0
 (outer/'raw/tool-version.stdout').write_bytes(version.stdout);(outer/'raw/tool-version.stderr').write_bytes(version.stderr)
 selected=[('LibSwipterm','000005.o'),('LibSwiptermKernel','runtime.c.o'),('LibSwipterm','machine.c.o')]
 refs=data['inputArchives'];before=[];staged=[]
 for ref in refs:
  archive=Path(ref['path']);st=archive.stat()
  assert not archive.is_symlink() and archive.resolve()==archive and st.st_size==ref['sizeBytes'] and st.st_size<64*1024**2 and hfile(archive)==ref['sha256']
  before.append({'path':str(archive),'sha256':ref['sha256'],'bytes':st.st_size,'device':st.st_dev,'inode':st.st_ino,'mtimeNs':st.st_mtime_ns,'ctimeNs':st.st_ctime_ns})
  library=ref['library'];side='local' if ref['kind']=='local' else 'published';row=next(x for x in data['details'] if x['library']==library and x['platform']=='macos-arm64')
  memberpath=library+'.xcframework/macos-arm64/'+library+'.framework/Versions/A/'+library
  with zipfile.ZipFile(archive) as z:
   assert len([x for x in z.namelist() if x==memberpath])==1
   item=z.getinfo(memberpath);assert item.file_size<=64*1024**2
   arbytes=z.read(item)
  assert hbytes(arbytes)==row['localARSHA256' if side=='local' else 'baselineARSHA256']
  members=parser.ar(arbytes)
  for wanted_library,name in selected:
   if wanted_library!=library:continue
   matches=[(i,b) for i,(n,b) in enumerate(members) if n==name];assert len(matches)==1
   index,payload=matches[0];old=next(x for x in row['members'] if x['name']==name)
   assert len(payload)<1024**2 and hbytes(payload)==old['localPayloadSHA256' if side=='local' else 'baselinePayloadSHA256']
   assert index==old['index']
   filename=side+'-'+library+'-'+name;path=outer/'inputs'/filename;path.write_bytes(payload);path.chmod(0o444)
   embedded=[]
   for section in parser.sections(payload):
    if section['segment']=='__LLVM' and section['section']=='__cmdline':
     assert section['size']<=64*1024
     raw=payload[section['fileOffset']:section['fileOffset']+section['size']]
     assert hbytes(raw)==section['sha256']
     field=outer/'raw'/(filename+'.llvm-cmdline.bin');field.write_bytes(raw)
     try:tokens=[x.decode('utf-8') for x in raw.split(b'\0') if x];status='LITERAL_NUL_SEPARATED_UTF8'
     except UnicodeDecodeError:tokens=[];status='UNSUPPORTED_ENCODING'
     embedded.append({'section':section['segment']+','+section['section'],'rawPath':str(field.relative_to(outer)),'bytes':len(raw),'sha256':hbytes(raw),'status':status,'literalTokens':tokens})
   staged.append({'library':library,'member':name,'side':side,'platform':'macos-arm64','container':ref,'arMemberPath':memberpath,'arSHA256':hbytes(arbytes),'memberIndex':index,'objectPath':str(path),'objectBytes':len(payload),'objectSHA256':hbytes(payload),'embeddedLLVMCommandLine':embedded})
 save(outer/'inputs-before.json',{'at':now(),'archives':before,'reportSHA256':hfile(report),'parserSHA256':hfile(source),'stagedObjects':staged})
 assert len(staged)==6
 order={(library,name):i for i,(library,name) in enumerate(selected)}
 staged.sort(key=lambda x:(order[(x['library'],x['member'])],x['side']))
 for item in staged:
  assert time.monotonic()-started<30
  name=Path(item['objectPath']).name;out=outer/'raw'/(name+'.dwarf.stdout');err=outer/'raw'/(name+'.dwarf.stderr')
  argv=['/usr/bin/nice','-n','19',str(tool),'--debug-info','--recurse-depth=0',item['objectPath']]
  run={'argv':argv,'startedAt':now(),'timeoutSeconds':5,'maximumStdoutBytes':1024**2,'maximumStderrBytes':65536}
  tick=time.monotonic()
  with out.open('xb') as stdout,err.open('xb') as stderr:
   proc=subprocess.Popen(argv,stdout=stdout,stderr=stderr,env={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C'},start_new_session=True)
   reason=None
   while proc.poll() is None:
    if time.monotonic()-tick>5:reason='TIMEOUT'
    if out.stat().st_size>1024**2 or err.stat().st_size>65536:reason='OUTPUT_LIMIT'
    if reason:
     try:os.killpg(proc.pid,signal.SIGTERM)
     except ProcessLookupError:pass
     try:proc.wait(timeout=0.5)
     except subprocess.TimeoutExpired:
      try:os.killpg(proc.pid,signal.SIGKILL)
      except ProcessLookupError:pass
      proc.wait(timeout=0.5)
     break
    time.sleep(0.02)
   run.update(exit=proc.returncode,finishedAt=now(),durationSeconds=time.monotonic()-tick,reason=reason,ownedPID=proc.pid)
  run.update(stdoutPath=str(out.relative_to(outer)),stdoutBytes=out.stat().st_size,stdoutSHA256=hfile(out),stderrPath=str(err.relative_to(outer)),stderrBytes=err.stat().st_size,stderrSHA256=hfile(err))
  text=out.read_text(errors='replace')
  item.update(dwarf=run,compileUnitAttributes=[line.strip() for line in text.splitlines() if any(key in line for key in ['DW_AT_producer','DW_AT_name','DW_AT_comp_dir','DW_AT_language','DW_AT_APPLE_flags','DW_AT_LLVM_sysroot'])],producerPresent='DW_AT_producer' in text)
  result['objects'].append(item)
  if proc.returncode!=0 or reason:
   result['status']='LIMITED_UNSUPPORTED_OR_BOUNDED_TOOL_FAILURE';break
 else:result['status']='RECORDED_COMPILE_UNIT_METADATA' if all(x['producerPresent'] for x in result['objects']) else 'LIMITED_PRODUCER_NOT_PRESENT_IN_SELECTED_QUERY'
 after=[]
 for ref in before:
  path=Path(ref['path']);st=path.stat();after.append({'path':str(path),'sha256':hfile(path),'bytes':st.st_size,'device':st.st_dev,'inode':st.st_ino,'mtimeNs':st.st_mtime_ns,'ctimeNs':st.st_ctime_ns})
 save(outer/'inputs-after.json',{'at':now(),'archives':after,'archivesUnchanged':before==after,'objectsUnchanged':all(hfile(x['objectPath'])==x['objectSHA256'] for x in staged),'toolUnchanged':hfile(tool)==result['tool']['sha256']})
 assert before==after and all(hfile(x['objectPath'])==x['objectSHA256'] for x in staged)
 result.update(archivesUnchanged=True,objectsUnchanged=True,sourceReportUnchanged=hfile(report)=='a3446808c4f9e0963e2d4fc9bef7e8c1e41063aa0528dd68f7102a48139c6783',sourceParserUnchanged=hfile(source)=='414816fe5fd57e2ccf3e2391c5ac42c1d670cd9b62106afc06dc7490031b85b5')
except BaseException as error:result['error']=type(error).__name__+': '+str(error)
finally:
 result.update(finishedAt=now(),durationSeconds=time.monotonic()-started,wholeArchiveDump=False)
 save(outer/'result.json',result)
print(json.dumps({'status':result['status'],'error':result.get('error'),'resultSHA256':hfile(outer/'result.json'),'durationSeconds':result['durationSeconds'],'objects':[{'library':x['library'],'member':x['member'],'side':x['side'],'objectSHA256':x['objectSHA256'],'compileUnitAttributes':x['compileUnitAttributes'],'toolExit':x['dwarf']['exit'],'stdoutBytes':x['dwarf']['stdoutBytes'],'embeddedCommandLineFields':len(x['embeddedLLVMCommandLine'])} for x in result['objects']]},indent=2))
