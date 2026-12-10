import ast,datetime,hashlib,json,os,re,resource,stat,subprocess
from pathlib import Path
resource.setrlimit(resource.RLIMIT_AS,(128*1024*1024,128*1024*1024))
H=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
A=H/'miniapps-provider-product-projection-source01/immutable01'
E=H/'peer-miniapps-provider-product-projection-source01'
W=Path('/mnt/development/projects/worktrees/hanlin-miniapps-provider-products-3be487f3')
R=Path('/mnt/development/projects/git-mirrors/hanlin-ai.git')
base='7c2454c971953e31fa08090cbcec19e534f13123'
owned='Scripts/CI/IntegrationValidation/miniapps_provider_sources.json'
sha=lambda b:hashlib.sha256(b).hexdigest()
def save(rel,obj):
 p=E/rel;p.parent.mkdir(parents=True,exist_ok=True);b=(json.dumps(obj,ensure_ascii=False,indent=2)+'\n').encode()
 with p.open('xb') as f:f.write(b)
 return {'path':str(p),'bytes':len(b),'sha256':sha(b)}
def copy(rel,src):
 p=E/rel;p.parent.mkdir(parents=True,exist_ok=True);b=src.read_bytes()
 if p.exists():assert p.read_bytes()==b
 else:
  with p.open('xb') as f:f.write(b)
 return {'path':rel,'origin':str(src),'bytes':len(b),'sha256':sha(b),'mode':stat.S_IMODE(p.lstat().st_mode)}
env={**os.environ,'GIT_OPTIONAL_LOCKS':'0','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_NO_REPLACE_OBJECTS':'1'}
def git(*args,wt=False):
 cmd=['git','--no-optional-locks']
 cmd+=['-C',str(W)] if wt else ['--git-dir='+str(R)]
 cmd+=['-c','core.packedGitWindowSize=8m','-c','core.packedGitLimit=16m','-c','core.preloadIndex=false','-c','index.threads=1',*args]
 p=subprocess.run(cmd,env=env,capture_output=True,timeout=12)
 assert p.returncode==0,(cmd,p.returncode,p.stderr.decode())
 return p.stdout
scriptCopy=copy('VERIFY-STATIC.py',Path(__file__))
mraw=(A/'MANIFEST.json').read_bytes();m=json.loads(mraw);assert sha(mraw)=='f16a205dfa73f43eb1c2f7452382731c9f5f368da85316d58d6d121003761a77'
manifestRows=[]
for row in m['files']:
 p=A/row['path'];s=p.lstat();b=p.read_bytes()
 assert stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode)==row['mode']
 assert len(b)==row['bytes'] and sha(b)==row['sha256'],row['path']
 manifestRows.append({**row,'verified':True})
actualNames={str(p.relative_to(A)) for p in A.rglob('*') if p.is_file()}
assert actualNames=={x['path'] for x in m['files']}|{'MANIFEST.json'}
assert len(manifestRows)==61 and sum(x['bytes'] for x in manifestRows)==3994440
origins=json.loads((A/'SOURCE-COPY-MAP.json').read_bytes())['rows'];originRows=[]
for row in origins:
 src=Path(row['origin']);b=src.read_bytes();s=src.lstat()
 assert stat.S_ISREG(s.st_mode)
 assert len(b)==row['bytes'] and sha(b)==row['sha256']
 assert b==(A/row['path']).read_bytes()
 originRows.append({**row,'originMode':stat.S_IMODE(s.st_mode),'bytesExact':True})
assert len(originRows)==60
manifestProof=save('AUTHOR-MANIFEST-CHECKS.json',{'authorRoot':str(A),'manifestSHA256':sha(mraw),'payloads':61,'payloadBytes':3994440,'membershipExact':True,'rows':manifestRows,'originCount':60,'originRows':originRows})
vector=json.loads((A/'TEST-INPUT-VECTOR-ACTUAL.json').read_bytes())
beforeStatus=git('status','--porcelain=v1','-z',wt=True)
assert beforeStatus==b' M '+owned.encode()+b'\0'
assert git('rev-parse','HEAD',wt=True).decode().strip()==base
gd=Path(git('rev-parse','--absolute-git-dir',wt=True).decode().strip());idxBefore=sha((gd/'index').read_bytes())
candidate=(A/'candidate-source01'/owned).read_bytes();original=(A/'original'/owned).read_bytes()
old=json.loads(original);new=json.loads(candidate)
append=['iTorahShortcutsKit','iTorahShortcutsActions','HanlinSchemaValidation']
assert old['products']==new['products'][:-3] and new['products'][-3:]==append
assert len(old['products'])==37 and len(new['products'])==40 and len(set(new['products']))==40
assert {k:v for k,v in old.items() if k!='products'}=={k:v for k,v in new.items() if k!='products'}
sc=json.loads((A/'SOURCE-CHECKS.json').read_bytes());op=sc['oneLiteralInverse']
assert candidate.count(op['after'].encode())==1
assert candidate.replace(op['after'].encode(),op['before'].encode(),1)==original
rows=[];copies=[]
for row in vector['files']:
 rel=row['path'];b=git('cat-file','blob',base+':'+rel)
 assert len(b)==row['bytes'] and sha(b)==row['sha256'] and b==(A/'original'/rel).read_bytes()
 mode,kind,blob=git('ls-tree',base,'--',rel).decode().split('\t',1)[0].split()
 assert mode==row['gitMode'] and blob==row['gitObject'] and kind=='blob'
 live=(W/rel).read_bytes();s=(W/rel).lstat();expected=candidate if rel==owned else b
 assert live==expected and stat.S_ISREG(s.st_mode)
 assert stat.S_IMODE(s.st_mode)==row['physicalMode'] and s.st_uid==row['physicalUID'] and s.st_nlink==row['physicalNlink']
 copies.append(copy('Readset/'+rel,A/'original'/rel))
 rows.append({'path':rel,'originalBytes':len(b),'originalSHA256':sha(b),'gitBlob':blob,'gitMode':mode,'currentBytes':len(live),'currentSHA256':sha(live),'physicalMode':stat.S_IMODE(s.st_mode),'uid':s.st_uid,'nlink':s.st_nlink,'role':row['role'],'matchesFrozenExpected':True})
assert len(rows)==15
patch=git('diff','--no-ext-diff','--binary',wt=True);assert patch==(A/'PRODUCT.patch').read_bytes()
assert git('diff','--cached','--name-only',wt=True)==b''
assert git('status','--porcelain=v1','-z',wt=True)==beforeStatus and sha((gd/'index').read_bytes())==idxBefore
preservation=save('CURRENT-INPUT-CHECKS.json',{'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'baseCommit':base,'worktree':str(W),'statusZSHA256':sha(beforeStatus),'indexSHA256':idxBefore,'indexUnchanged':True,'stagedPaths':[],'onlyModifiedPath':owned,'all15GitOriginalRowsExact':True,'all15CurrentFrozenExpectedRowsExact':True,'rows':rows,'physicalModeNote':'Materialized sources remain0664/Git100644; immutable evidence copies0644. No chmod.','patchBytes':len(patch),'patchSHA256':sha(patch),'singleLiteralInverseExact':True,'prior37ProductsAndOrderExact':True,'otherJSONValuesExact':True})
pbx=(E/'Readset/AI_HLY.xcodeproj/project.pbxproj').read_text()
def block(ident):
 start=re.search(r'(?m)^\s*'+re.escape(ident)+r'\s*=\s*\{',pbx)
 assert start,ident
 i=pbx.index('{',start.start());depth=0;quoted=False;escaped=False
 for k in range(i,len(pbx)):
  c=pbx[k]
  if quoted:
   if escaped:escaped=False
   elif c=='\\':escaped=True
   elif c=='"':quoted=False
  elif c=='"':quoted=True
  elif c=='{':depth+=1
  elif c=='}':
   depth-=1
   if depth==0:return pbx[start.start():k+2]
 raise AssertionError(ident)
def scalar(body,key,required=True):
 mm=re.search(r'(?m)^\s*"?'+re.escape(key)+r'"?\s*=\s*(?:"([^"]*)"|([^;\n]+));',body)
 if not mm:
  assert not required,(key,body)
  return None
 return (mm.group(1) if mm.group(1) is not None else mm.group(2)).strip()
def ids(body,key):
 mm=re.search(r'"?'+re.escape(key)+r'"?\s*=\s*\(([\s\S]*?)\);',body);assert mm,key
 return re.findall(r'\b[A-F0-9]{24}\b',mm.group(1))
target='F80000000000000000000001';phase='F8000000000000000000000B'
decl=ids(block(target),'packageProductDependencies');phaseIDs=ids(block(phase),'files')
declRows=[{'productID':i,'name':scalar(block(i),'productName'),'packageID':scalar(block(i),'package')} for i in decl]
linkRows=[];otherRows=[]
for i in phaseIDs:
 ref=scalar(block(i),'productRef',False)
 if ref:linkRows.append({'buildID':i,'productID':ref,'name':scalar(block(ref),'productName')})
 else:otherRows.append({'buildID':i,'body':block(i)})
assert len(declRows)==40 and len(linkRows)==40 and len(set(x['name'] for x in declRows))==40
assert set(x['productID'] for x in declRows)==set(x['productID'] for x in linkRows)
assert set(x['name'] for x in declRows)==set(new['products'])
assert set(x['name'] for x in declRows)-set(old['products'])==set(append)
bindingRows=[]
for name in append:
 d=next(x for x in declRows if x['name']==name);l=next(x for x in linkRows if x['name']==name);p=block(d['packageID'])
 bindingRows.append({**d,**l,'productBody':block(d['productID']),'buildBody':block(l['buildID']),'packageBody':p})
graph=save('PRODUCT-GRAPH-CHECKS.json',{'baseCommit':base,'pbxSHA256':sha(pbx.encode()),'target':target,'frameworkPhase':phase,'originalProducts':old['products'],'candidateProducts':new['products'],'declaredRows':declRows,'linkedRows':linkRows,'nonProductFrameworkRows':otherRows,'declaredAndLinkedProductIDSetExact':True,'orderedProductIDVectorsEqual':[x['productID'] for x in declRows]==[x['productID'] for x in linkRows],'onlyPreviouslyMissingNames':append,'bindings':bindingRows,'method':'Read-only extraction from fixed PBX text; original parse_project/validator/generator not invoked.'})
driver=(A/'driver-source01/RUN.py').read_bytes();originalDriver=(A/'original-driver/RUN.py').read_bytes()
rev=json.loads((A/'driver-source01/REVERSE-OPERATIONS.json').read_bytes());reversedSource=driver
for op in reversed(rev['operations']):
 n=op['new'].encode();o=op['old'].encode();assert reversedSource.count(n)==op['count'];reversedSource=reversedSource.replace(n,o)
assert reversedSource==originalDriver
def loop(b):
 start=b.index(b'records=[]\n');end=b.index(b'assert git("rev-parse","HEAD").decode().strip()==head\n',start)
 return b[start:end]
l=loop(driver);assert l==loop(originalDriver) and len(l)==1650
def fun(b,name):
 text=b.decode();tree=ast.parse(text);node=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name==name)
 return ast.get_source_segment(text,node),ast.dump(node,include_attributes=False)
assert fun(driver,'write')==fun(originalDriver,'write')
test=(A/'original/Scripts/CI/IntegrationValidation/test_project_graph.py').read_bytes()
names=[n.name for n in ast.walk(ast.parse(test)) if isinstance(n,ast.FunctionDef) and n.name.startswith('test_')]
assert len(names)==24 and names==sc['all24OriginalTestMethodsRetained']
driverProof=save('DRIVER-AND-TEST-SOURCE-CHECKS.json',{'driverSHA256':sha(driver),'originalSHA256':sha(originalDriver),'inverseGroups':len(rev['operations']),'wholeInverseExact':True,'processControlLoopBytes':len(l),'processControlLoopSHA256':sha(l),'processControlLoopExact':True,'writeHelperBytesAndASTExact':True,'testSHA256':sha(test),'testBytes':len(test),'all24OriginalMethodNames':names,'candidateTestBytesIdenticalToOriginalGit':True,'selectedOriginalMethods':['test_registered_graph','test_reject_declared_but_unlinked_product'],'reviewerExecutedOriginalModules':False})
for rel in ['MANIFEST.json','PLAN.json','README.md','TEST-LEDGER.json','TEST-INPUT-VECTOR-ACTUAL.json','SOURCE-CHECKS.json','SOURCE-EDIT.json','FINAL-CUSTODY.json','PRODUCT.patch','driver-source01/RUN.py','driver-source01/REVERSE-OPERATIONS.json','driver-source01/SOURCE-CHECKS.json','original-driver/RUN.py','Diagnostics/WORKTREE-SETUP-FAILURES.json','Diagnostics/FREEZE-CONNECTOR-ERROR.json']:
 copies.append(copy('Author/'+rel,A/rel))
for phase in ['baseline01','candidate01']:
 for p in sorted((A/phase).iterdir()):
  if p.is_file():copies.append(copy('Author/'+phase+'/'+p.name,p))
copies.append(copy('Source/'+owned,A/'candidate-source01'/owned))
copies.append(copy('Author/IMMUTABLE01-READBACK.json',A.parent/'IMMUTABLE01-READBACK.json'))
copyProof=save('COPIED-ORIGINS.json',{'rows':copies})
print(json.dumps({'proofs':[manifestProof,preservation,graph,driverProof,copyProof],'manifestRows':len(manifestRows),'origins':len(originRows),'declared':len(declRows),'linked':len(linkRows),'otherFrameworks':len(otherRows),'copyCount':len(copies),'resourceMaxRSSBytes':{'self':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,'child':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}},ensure_ascii=False))
