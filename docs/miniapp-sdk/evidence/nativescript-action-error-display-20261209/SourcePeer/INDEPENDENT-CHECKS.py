import pathlib,hashlib,json,stat,os,subprocess,re,collections,datetime
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/nativescript-action-error-display-source01/immutable01')
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-nativescript-action-error-display-3be487f3')
O=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/peer-nativescript-action-error-display-source01')
base='b4f82c2e981882056aa0c1df8a41323673d33480'
child='1f05e66d2d8a3cc2d4e8499eac516070a8dd3227'
env=dict(os.environ,GIT_OPTIONAL_LOCKS='0')
sha=lambda b:hashlib.sha256(b).hexdigest()
def git(args):
 p=subprocess.run(['git','-C',str(W)]+args,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=10)
 assert p.returncode==0,(args,p.returncode,p.stderr.decode())
 return p.stdout
mb=(E/'MANIFEST.json').read_bytes()
assert sha(mb)=='df8bcd60e5c16f922bab7efd2557fbee9056dfded44a09a07e4b5f3104f4bd27'
mf=json.loads(mb); files=mf['files']
assert len(files)==len({r['path'] for r in files})==92
assert sum(r['bytes'] for r in files)==1262067
assert {str(p.relative_to(E)) for p in E.rglob('*') if p.is_file()}=={'MANIFEST.json'}|{r['path'] for r in files}
payloads=[]
for r in files:
 rel=pathlib.PurePosixPath(r['path']);assert not rel.is_absolute() and '..' not in rel.parts
 p=E/r['path'];s=p.lstat();b=p.read_bytes()
 assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==r['mode'],r['path']
 assert len(b)==r['bytes'] and sha(b)==r['sha256'],r['path']
 payloads.append(dict(r))
assert git(['rev-parse','HEAD']).decode().strip()==base
assert git(['symbolic-ref','--short','HEAD']).decode().strip()==mf['branch']
assert not git(['diff','--cached','--name-only'])
assert not git(['ls-files','--others','--exclude-standard'])
changed=git(['diff','--name-only']).decode().splitlines()
assert changed==mf['productPaths']
assert git(['diff','--no-ext-diff','--no-color'])==(E/'PRODUCT.patch').read_bytes()
git(['diff','--check','--']+changed)
freeze=json.loads((E/'GENERATED-SOURCE-FREEZE.json').read_text())
assert len(freeze['rows'])==31
originals=[]
for row in freeze['rows']:
 path=row['path'];original=(E/'Original'/path).read_bytes()
 assert original==git(['show',base+':'+path])==git(['show',child+':'+path]),path
 assert sha(original)==row['originalSHA256']
 b=(W/path).read_bytes();s=(W/path).lstat()
 assert sha(b)==row['sha256'] and len(b)==row['bytes'],path
 assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and f'{stat.S_IMODE(s.st_mode):04o}'==row['physicalMode'],path
 mode=git(['ls-tree',base,'--',path]).decode().split()[0]
 assert mode=='100644'
 if path in changed: assert b==(E/'Source'/path).read_bytes()
 else: assert b==original
 originals.append({'path':path,'baseSHA256':sha(original),'candidateSHA256':sha(b),'bytes':len(b),'gitMode':mode,'physicalMode':row['physicalMode'],'sameOnPinChild':True})
ops=json.loads((E/'FULL-REVERSE-OPERATIONS.json').read_text())
assert len(ops)==12
group=collections.defaultdict(list)
for op in ops:group[op['path']].append(op)
assert set(group)==set(changed)
reverse=[]
for path in changed:
 original=(E/'Original'/path).read_text()
 candidate=(E/'Source'/path).read_text()
 restored=candidate
 for op in reversed(group[path]):
  assert restored.count(op['new'])==1,(path,'literal-count')
  if op.get('kind')=='exact-suffix':assert restored.endswith(op['new'])
  if op.get('kind')=='exact-banner':assert restored.startswith(op['new'])
  restored=restored.replace(op['new'],op['old'],1)
 assert restored==original,path
 reverse.append({'path':path,'operations':len(group[path]),'originalSHA256':sha(original.encode()),'candidateSHA256':sha(candidate.encode()),'wholeFileReverseExact':True})
sourcePaths=['Scripts/NativeScript/host-services.ts','Packages/HanlinExpoUI/src/system-surfaces.ts','Packages/HanlinExpoUI/src/miniapp-assistant.ts','Packages/HanlinExpoUI/src/apple-services.ts']
newHash=sha(b''.join((W/p).read_bytes() for p in sourcePaths))
oldHash=sha(b''.join((E/'Original'/p).read_bytes() for p in sourcePaths))
assert newHash==freeze['sourceHashBanner']
assert oldHash=='310bce23cfe08166dcd7e241321a9047c133e253f7c32bd51c68c83d75a873e2'
bannerOnly=[]
for path in freeze['generatedChangedPaths']:
 a=(E/'Original'/path).read_bytes();b=(E/'Source'/path).read_bytes()
 assert a.split(b'\n',1)[0].endswith(oldHash.encode()) and b.split(b'\n',1)[0].endswith(newHash.encode())
 if a.split(b'\n',1)[1]==b.split(b'\n',1)[1]:bannerOnly.append(path)
assert len(bannerOnly)==8 and bannerOnly==freeze['bodyIdenticalGeneratedFiles']
testPath='Scripts/NativeScript/host-service-actions.test.mjs'
oldTests=(E/'Original'/testPath).read_bytes();newTests=(E/'Source'/testPath).read_bytes()
assert len(oldTests)==4764 and newTests.startswith(oldTests)
assert newTests[len(oldTests):]==(E/'TEST-ADDITION.mjs.txt').read_bytes()
method=lambda b:re.findall(r"^test\('([^']+)'",b.decode(),re.M)
oldNames=method(oldTests);newNames=method(newTests);fileNames=method((E/'Original/Scripts/NativeScript/host-service-files.test.mjs').read_bytes())
assert len(oldNames)==4 and len(newNames)==6 and newNames[:4]==oldNames and len(fileNames)==5
ledger=json.loads((E/'CASE-LEDGER.json').read_text())
assert ledger['oldActionNames']==oldNames and ledger['newActionNames']==newNames[4:] and ledger['unchangedFileNames']==fileNames
runs={}
for phase in ['actual-baseline01','actual-generator-write01','actual-candidate-check01']:
 rb=(E/phase/'RESULT.json').read_bytes();r=json.loads(rb);stdout=(E/phase/'stdout.log').read_bytes();stderr=(E/phase/'stderr.log').read_bytes()
 assert sha(stdout)==r['stdoutSHA256'] and sha(stderr)==r['stderrSHA256']
 assert r['testSHA256']==sha(newTests)==r['postTestSHA256']
 assert r['deadlineSeconds']==60 and r['drainSeconds']==5 and r['timedOut'] is False and r['signals']==[]
 assert r['closure']=={'pid':'ESRCH','pgid':'ESRCH'}
 assert r['exit']==(1 if phase=='actual-baseline01' else 0)
 assert r['nodeSHA256']=='67ca5783febb8bf85736c79fcdd92c8d6d465a0eb2a082672bcdfa76a506751c'
 pre=json.loads((E/phase/'PRE-RUN.json').read_text())
 assert all(r[k]==v for k,v in pre.items())
 run={'phase':phase,'receiptSHA256':sha(rb),'stdoutSHA256':sha(stdout),'stderrSHA256':sha(stderr),'exit':r['exit'],'elapsedSeconds':r['elapsedSeconds'],'pid':r['pid'],'pgid':r['pgid'],'closure':r['closure'],'command':r['command'],'outcomes':[]}
 if phase!='actual-generator-write01':
  summary=stdout.decode().split('✖ failing tests:')[0]
  outcomes=[{'name':n,'outcome':'PASS' if mark=='✔' else 'FAIL'} for mark,n in re.findall(r'^([✔✖]) (.+) \([0-9.]+ms\)$',summary,re.M)]
  counts={name:int(number) for name,number in re.findall(r'^ℹ (tests|suites|pass|fail|cancelled|skipped|todo) (\d+)$',summary,re.M)}
  assert len(outcomes)==len({x['name'] for x in outcomes})==counts['tests']
  expectedNames=newNames[4:] if phase=='actual-baseline01' else newNames+fileNames
  assert [x['name'] for x in outcomes]==expectedNames
  assert counts==ledger['actual'][phase]['counts']
  assert [{k:v for k,v in x.items() if k!='durationMilliseconds'} for x in ledger['actual'][phase]['outcomes']]==outcomes
  assert ledger['actual'][phase]['receiptSHA256']==sha(rb)
  run.update(outcomes=outcomes,counts=counts)
 runs[phase]=run
postInputs=json.loads((E/'actual-candidate-check01/POST-INPUTS.json').read_text())
assert len(postInputs)==31
assert {r['path']:r['sha256'] for r in postInputs}=={r['path']:r['sha256'] for r in freeze['rows']}
assert all(r['unchangedDuringCheck'] for r in postInputs)
closure=json.loads((E/'POST-PORTABLE-CLOSURE02.json').read_text())
assert closure['originalReceiptSHA256']==sha((E/'POST-PORTABLE-CLOSURE.json').read_bytes())
for row in closure['observations']:
 r=runs[row['phase']]
 assert (row['recordedPID'],row['recordedPGID'])==(r['pid'],r['pgid'])
 assert row['pidStatus']==row['pgidStatus']=='ESRCH' and row['resultSHA256']==r['receiptSHA256']
impact=json.loads((E/'IMPACT.json').read_text());vectors=[]
for row in impact['a2uiVectors']:
 b=pathlib.Path(row['path']).read_bytes();assert sha(b)==row['sha256']
 data=json.loads(b);names={r['path'] for r in data['files']}
 assert len(names)==len(data['files'])==row['count']
 intersection=sorted(names&set(changed));assert not intersection and intersection==row['changedPathIntersection']
 vectors.append({'name':row['name'],'path':row['path'],'sha256':sha(b),'count':len(names),'intersection':intersection})
inventory=json.loads((E/'Readset/docs/miniapp-sdk/source-inventory.json').read_text())
assert len(inventory['sources'])==104
affected=[]
for row in inventory['sources']:
 if row['path'] in changed:
  original=(E/'Original'/row['path']).read_bytes();candidate=(E/'Source'/row['path']).read_bytes()
  assert sha(original)==row['sha256']
  affected.append({'path':row['path'],'inventorySHA256':row['sha256'],'candidateSHA256':sha(candidate)})
assert affected==impact['sourceInventory']['affectedRows'] and len(affected)==4
for rel in ['AI_HLY/Downstream/HostServices/Adapters/NativeScriptHostServicesAdapter.swift','Packages/HanlinPlatform/Sources/HanlinMiniAppCore/HanlinMiniAppActionCompletion.swift']:
 assert (E/'Readset'/rel).read_bytes()==git(['show',base+':'+rel])==git(['show',child+':'+rel])
compilerProof=(O/'COMPILER-CUSTODY-CHECK.json').read_bytes()
assert sha(compilerProof)=='b5920d80321dcb62f10a692136b72a212903a2a5d3cdb466e67e81aee6a75e8e'
assert sha((E/'Toolchain/QUALIFICATION.json').read_bytes())=='9bc71a34e41e83de16e979524237ead30fc30ee07aa80e80ad948efb091d3492'
report={'schema':'INDEPENDENT-NATIVESCRIPT-ACTION-ERROR-SOURCE-CHECKS-1','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'reviewer':'/root/shortcuts_source','authorManifestSHA256':sha(mb),'payloadCount':92,'payloadBytes':1262067,'payloads':payloads,'base':base,'pinChild':child,'originalRows':originals,'reversals':reverse,'reverseOperationCount':12,'livePatchExact':True,'liveIndexUnchanged':True,'untracked':[],'sourceHashRecipeInputs':sourcePaths,'oldSourceHash':oldHash,'newSourceHash':newHash,'bannerOnly':bannerOnly,'publicDeclarationBodiesUnchanged':True,'oldActionMethods':oldNames,'newActionMethods':newNames[4:],'unchangedFileMethods':fileNames,'runs':runs,'knownClosureOnly':closure,'a2uiMembership':vectors,'sourceInventoryAffectedRows':affected,'compilerCustodySHA256':sha(compilerProof),'onlyStaticDataAndReadOnlyGitCommandsExecuted':True,'testsOrCompilerOrGeneratorOrNativeExecutedByReviewer':False}
for name,b in [('INDEPENDENT-CHECKS.py',pathlib.Path(__file__).read_bytes()),('INDEPENDENT-CHECKS.json',(json.dumps(report,ensure_ascii=False,indent=2)+'\n').encode())]:
 p=O/name
 with p.open('xb') as f:f.write(b)
 p.chmod(0o644)
 assert p.read_bytes()==b
 print(json.dumps({'path':str(p),'bytes':len(b),'sha256':sha(b)}))
print(json.dumps({'status':'PASS','payloadCount':92,'original31':True,'wholeFileReversals':11,'literalOperations':12,'bannerOnlyGenerated':8,'baseline':'2 FAIL','candidate':'11 PASS','noTestReplay':True}))
