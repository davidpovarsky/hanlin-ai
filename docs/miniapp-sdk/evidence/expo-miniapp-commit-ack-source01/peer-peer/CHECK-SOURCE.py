
import pathlib,json,hashlib,stat,os,subprocess,base64,tarfile,io,re,datetime,traceback
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/expo-miniapp-commit-ack-source01/immutable01')
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-expo-miniapp-commit-ack-3be487f3')
P=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/peer-expo-miniapp-commit-ack-source01')
BASE='57d53ea69dc5ba43ea943c6e9b7006c504e76dbe'
MF='400a98b39012fb51c8db10f013598a973ef33fa216e8f82f66df57fbb9e8dfbc'
paths=['Packages/HanlinExpoUI/src/host-services.ts','Scripts/Expo/Tests/host-services.test.mjs']
def sha(b):return hashlib.sha256(b).hexdigest()
def read(p):
 s=p.lstat();assert stat.S_ISREG(s.st_mode),str(p)
 b=p.read_bytes();t=p.lstat()
 assert (s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns,s.st_mode,s.st_uid,s.st_nlink)==(t.st_dev,t.st_ino,t.st_size,t.st_mtime_ns,t.st_mode,t.st_uid,t.st_nlink),str(p)
 return b,{'path':str(p),'bytes':len(b),'sha256':sha(b),'mode':stat.S_IMODE(s.st_mode),'uid':s.st_uid,'nlink':s.st_nlink,'device':s.st_dev,'inode':s.st_ino,'mtimeNs':s.st_mtime_ns}
def j(rel):return json.loads((E/rel).read_bytes())
def git(args,input=None):
 q=subprocess.run(['git','--no-optional-locks','-C',str(W),*args],input=input,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20,env=dict(os.environ,GIT_OPTIONAL_LOCKS='0'))
 assert q.returncode==0,(args,q.returncode,q.stderr.decode())
 return q.stdout
P.mkdir(parents=True,exist_ok=True)
try:
 out={'schema':'EXPO_MINIAPP_ACK_INDEPENDENT_STATIC_CHECKS_1','reviewer':'/root/shortcuts_source','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'base':BASE,'candidateOrHarnessExecuted':False,'macCalls':0}
 mb=(E/'MANIFEST.json').read_bytes();assert sha(mb)==MF
 m=json.loads(mb);rows=m['files'];names=[x['path'] for x in rows]
 assert len(names)==len(set(names))==110 and sum(x['bytes'] for x in rows)==2516333
 checked=[]
 for row in rows:
  pp=pathlib.PurePosixPath(row['path']);assert not pp.is_absolute() and '..' not in pp.parts
  b,r=read(E/row['path']);assert all(r[k]==row[k] for k in ('bytes','sha256','mode')),row['path']
  assert r['nlink']==1
  checked.append(r)
 actual=set(str(q.relative_to(E)) for q in E.rglob('*') if q.is_file() or q.is_symlink())
 assert actual==set(names)|{'MANIFEST.json'}
 out['manifest']={'sha256':MF,'payloadCount':110,'payloadBytes':2516333,'membershipExact':True,'rows':checked}
 origins=[]
 for row in j('COPY-MAP.json')['copies']:
  b,r=read(pathlib.Path(row['origin']))
  assert all(r[k]==row[k] for k in ('bytes','sha256','mode')),row['path']
  assert b==(E/row['path']).read_bytes()
  origins.append({'path':row['path'],'origin':row['origin'],'sha256':r['sha256'],'mode':r['mode']})
 out['copyMapOrigins']={'count':len(origins),'exact':True,'rows':origins}
 originals=[r['path'] for r in rows if r['path'].startswith('Original/')]
 readset=j('READSET-COPY-MAP.json')['gitOriginals']
 requests={p[len('Original/'):]:[] for p in originals}
 for p in originals:requests[p[len('Original/'):]].append(p)
 for r in readset:requests.setdefault(r['path'],[]).append('Readset/'+r['path'])
 inv=j('Readset/docs/miniapp-sdk/source-inventory.json')['sources'];assert len(inv)==104
 for r in inv:requests.setdefault(r['path'],[])
 req=list(requests);data=git(['cat-file','--batch'],''.join(BASE+':'+p+'\n' for p in req).encode())
 offset=0;blobs={};proof=[]
 for path in req:
  end=data.index(b'\n',offset);header=data[offset:end].decode().split();assert len(header)==3 and header[1]=='blob'
  size=int(header[2]);b=data[end+1:end+1+size];offset=end+1+size+1;assert len(b)==size
  blobs[path]=b
  for rel in requests[path]:assert b==(E/rel).read_bytes(),rel
  if requests[path]:proof.append({'path':path,'gitBlob':header[0],'bytes':size,'sha256':sha(b),'copies':requests[path]})
 assert offset==len(data)
 out['gitOriginals']={'originalCopies':len(originals),'readsetCopies':len(readset),'distinctBoundPaths':len(proof),'allWholeBodiesExact':True,'rows':proof}
 head=git(['rev-parse','HEAD']).decode().strip();assert head==BASE,head
 diff=git(['diff','--no-ext-diff','--binary',BASE,'--',*paths])
 assert diff==(E/'PRODUCT.patch').read_bytes()
 changed=git(['diff','--name-only',BASE,'--']).decode().splitlines()
 assert set(changed)==set(paths),changed
 live=[]
 for path in paths:
  b,r=read(W/path);assert b==(E/'Source'/path).read_bytes()
  live.append(r)
 out['liveSource']={'head':head,'trackedChangedPaths':changed,'fullProductPatchExact':True,'patchSHA256':sha(diff),'rows':live}
 reversedRows=[]
 for op in j('FULL-REVERSE-OPERATIONS.json')['operations']:
  b=(E/'Source'/op['path']).read_bytes()
  if 'new' in op:
   n=op['new'].encode();old=op['old'].encode();assert b.count(n)==op['count']==1
   reverse=b.replace(n,old,1)
  else:
   a=op['append'].encode();assert b.endswith(a);reverse=b[:-len(a)];assert len(reverse)==op['originalBytes']==6270
  assert reverse==(E/'Original'/op['path']).read_bytes()==blobs[op['path']]
  reversedRows.append({'path':op['path'],'candidateSHA256':sha(b),'reversedSHA256':sha(reverse),'originalBytes':len(reverse),'exact':True})
 oldtest=(E/'Original'/paths[1]).read_bytes();newtest=(E/'Source'/paths[1]).read_bytes()
 assert newtest[:6270]==oldtest and newtest[6270:]==(E/'AUTHORED-TEST-APPEND.mjs').read_bytes()
 method=lambda b:re.findall(r"^test\('([^']+)'",b.decode(),re.M)
 oldnames=method(oldtest);newnames=method(newtest);assert len(oldnames)==6 and len(newnames)==9 and newnames[:6]==oldnames
 export=lambda b:[x for x in b.decode().splitlines() if x.startswith('export ')]
 assert export(blobs[paths[0]])==export((E/'Source'/paths[0]).read_bytes())
 out['sourceReversals']={'operations':reversedRows,'unchangedOldTestPrefixBytes':6270,'oldMethods':oldnames,'newMethods':newnames[6:],'all21ExportLinesExact':len(export(blobs[paths[0]]))==21,'outsideInvokeWholeBytesExact':True}
 bf=j('BASELINE-SOURCE-FREEZE.json');cf=j('CANDIDATE-SOURCE-FREEZE.json')
 assert [r['path'] for r in bf['rows']]==[r['path'] for r in cf['rows']]
 delta=[a['path'] for a,b in zip(bf['rows'],cf['rows']) if a!=b];assert delta==[paths[0]]
 for r in cf['rows']:
  b=(W/r['path']).read_bytes();assert len(b)==r['bytes'] and sha(b)==r['sha256']
 out['selectedInputClosure']={'count':len(cf['rows']),'baselineCandidateDifferentOnly':delta,'testByteIdentity':sha(newtest),'allCurrentRowsExact':True,'rows':cf['rows']}
 d=(E/'DRIVER-CANDIDATE.py').read_text()
 for r in reversed(j('CANDIDATE-DRIVER-DERIVATION.json')['replacements']):
  assert d.count(r['new'])==r['count'];d=d.replace(r['new'],r['old'])
 assert d==(E/'DRIVER-BASELINE.py').read_text()
 deriv=j('DRIVER-DERIVATION.json');extra=deriv['insertedDependencySHAOnlyCheck'];assert d.count(extra)==1;d=d.replace(extra,'')
 for old,new in reversed(deriv['replacements']):
  assert new in d;d=d.replace(new,old)
 assert d==(E/'ORIGINAL-DRIVER.py').read_text()
 out['driverReversal']={'candidateToBaselineExact':True,'baselineToOriginalExact':True,'originalSHA256':sha(d.encode()),'childTimeoutSeconds':60,'termDrainSeconds':5,'killDrainSeconds':2}
 plan=j('PLAN.json');closure=j('CLOSURE.json')
 assert closure['currentInputRows']==cf['rows']
 dep=j('DEPENDENCY-QUALIFICATION01/RESULT.json')
 assert dep['pre']==dep['post']==plan['dependencyInputs']==closure['qualifiedDependenciesStable']
 liveDeps=[]
 for r in dep['post']:
  p=pathlib.Path(r['path']);s=p.lstat();assert stat.S_ISREG(s.st_mode)
  h=hashlib.sha256()
  with p.open('rb') as f:
   for chunk in iter(lambda:f.read(1024*1024),b''):h.update(chunk)
  t=p.lstat();now={'path':str(p),'bytes':s.st_size,'sha256':h.hexdigest(),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
  assert s==t and now==r,(str(p),'physical identity mismatch')
  liveDeps.append(now)
 lock=j('Original/Scripts/Expo/package-lock.json')['packages']
 alias=lock['node_modules/typescript'];old=lock['node_modules/@typescript/old'];base64lock=lock['node_modules/base64-js']
 assert alias['version']=='6.0.2' and alias['name']=='@typescript/typescript6' and old['name']=='typescript' and old['version']=='6.0.3'
 prov=j('Tooling/retained-typescript6/typescript-provenance.json')
 assert old['integrity']==prov['integrity'] and old['resolved']==prov['resolved']
 assert (E/'Tooling/retained-typescript6/typescript-alias-6.0.2/package/lib/typescript.js').read_bytes()==b'module.exports = require("@typescript/old");\n'
 assert dep['moduleResolution']['reportedVersion']=='6.0.3'
 tar=(E/'Tooling/base64-js-1.5.1-recovery01/base64-js-1.5.1.tgz').read_bytes()
 integrity='sha512-'+base64.b64encode(hashlib.sha512(tar).digest()).decode()
 assert integrity==base64lock['integrity'] and sha(tar)=='b1b7a945b52685269083425216d6597e33d97bf21699d656e92fdb3eb5210a85'
 tr=[]
 with tarfile.open(fileobj=io.BytesIO(tar),mode='r:gz') as tf:
  members=tf.getmembers();assert len(members)==6 and len(set(m.name for m in members))==6
  for m in members:
   pp=pathlib.PurePosixPath(m.name);assert m.isfile() and not m.issym() and not m.islnk() and not m.isdev() and not pp.is_absolute() and '..' not in pp.parts and pp.parts[0]=='package' and m.mode==0o644
   b=tf.extractfile(m).read();assert len(b)==m.size and b==(E/'Tooling/base64-js-1.5.1-recovery01/extracted'/m.name).read_bytes()
   tr.append({'path':m.name,'bytes':m.size,'mode':m.mode,'regular':True,'sha256':sha(b)})
 assert tr==j('Tooling/base64-js-1.5.1-recovery01/ARCHIVE-MEMBERS.json')['rows']
 out['dependencies']={'prePostPlanClosureExact':True,'all13CurrentPhysicalIdentitiesExact':True,'actualNodeVersion':dep['moduleResolution']['node'],'lockedAliasVersion':alias['version'],'lockedUnderlyingCompilerVersion':old['version'],'underlyingCompilerSHA256':prov['compiler_sha256'],'bothCompilerVersionsBoundBySameExpoLock':True,'archiveIntegrity':integrity,'archiveSHA256':sha(tar),'archiveMembersExact':tr,'archiveExtractedByReviewer':False,'dependencyLoadedByReviewer':False,'currentPhysicalRows':liveDeps}
 runs={}
 for label in ('actual-baseline01','actual-candidate01'):
  r=j(label+'/RESULT.json');raw=(E/label/'stdout.log').read_bytes();err=(E/label/'stderr.log').read_bytes()
  assert sha(raw)==r['stdoutSHA256'] and sha(err)==r['stderrSHA256'] and not err and not r['timedOut'] and not r['signals']
  assert r['testSHA256']==r['postTestSHA256']==sha(newtest)
  stats={k:int(v) for k,v in re.findall(r'^ℹ (tests|pass|fail|cancelled|skipped|todo) (\d+)$',raw.decode(),re.M)}
  assert stats==({'tests':15,'pass':2,'fail':13,'cancelled':0,'skipped':0,'todo':0} if label=='actual-baseline01' else {'tests':21,'pass':21,'fail':0,'cancelled':0,'skipped':0,'todo':0}),stats
  runs[label]={'resultSHA256':sha((E/label/'RESULT.json').read_bytes()),'stdoutSHA256':sha(raw),'stats':stats,'exit':r['exit'],'pid':r['pid'],'pgid':r['pgid'],'sourceSHA256':r['sourceSHA256'],'testSHA256':r['testSHA256'],'elapsedSeconds':r['elapsedSeconds']}
 out['rawRuns']={'rows':runs,'closureSHA256':sha((E/'CLOSURE.json').read_bytes()),'allKnownAbsentTwiceRecorded':closure['allKnownAbsentTwice'],'reviewerObservedProcesses':False}
 inc=[];pre=[]
 for row in inv:
  p=row['path'];basehash=sha(blobs[p]);candidate=(E/'Source'/p).read_bytes() if p in paths else blobs[p]
  if sha(candidate)!=basehash:inc.append({'path':p,'baseSHA256':basehash,'candidateSHA256':sha(candidate)})
  if row['sha256']!=basehash:pre.append({'path':p,'inventorySHA256':row['sha256'],'baseSHA256':basehash})
 assert len(inc)==1 and inc[0]['path']==paths[0] and len(pre)==4
 vectors={}
 for rel,n in [('Readset/A2UI/source05.json',837),('Readset/A2UI/source03.json',837),('Readset/A2UI/authored14.json',14)]:
  v=j(rel);ps=[r['path'] for r in v['files']];assert len(ps)==len(set(ps))==n
  inter=sorted(set(ps)&set(paths));assert not inter
  vectors[rel]={'sha256':sha((E/rel).read_bytes()),'count':n,'intersection':inter}
 out['impact']={'canonicalSourceRows':104,'incrementalChanges':inc,'preexistingInventoryDifferences':pre,'vectors':vectors,'fullTreeEquivalenceClaimed':False,'nativePacketRefreshed':False}
 out['meaning']='Independent static byte/structure/Git/data-only verification. No candidate, test, compiler, generator, recovery helper, package install, Mac or native operation invoked.'
 blob=(json.dumps(out,indent=2,ensure_ascii=False)+'\n').encode()
 p=P/'INDEPENDENT-CHECKS.json'
 with p.open('xb') as f:f.write(blob)
 os.chmod(p,0o644)
 print(json.dumps({'ok':True,'path':str(p),'sha256':sha(blob),'bytes':len(blob),'payloadCount':110,'payloadBytes':2516333,'originalCopies':len(originals),'readsetCopies':len(readset),'gitDistinct':len(proof),'sourceReversals':2,'dependencyPhysicalRows':len(liveDeps),'archiveMembers':len(tr),'rawRuns':runs,'impact':out['impact']},ensure_ascii=False))
except Exception as ex:
 d={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'error':type(ex).__name__+': '+str(ex),'traceback':traceback.format_exc(),'scope':'Reviewer static data verification only; no candidate/test/Mac execution.'}
 p=P/'INITIAL-CHECK-DIAGNOSTIC.json'
 with p.open('x') as f:json.dump(d,f,indent=2);f.write('\n')
 print(json.dumps({'ok':False,'diagnostic':str(p),**d}))
 raise
