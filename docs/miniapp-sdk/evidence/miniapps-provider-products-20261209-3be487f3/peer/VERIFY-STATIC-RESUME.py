import ast,datetime,hashlib,json,os,re,resource,stat
from pathlib import Path
resource.setrlimit(resource.RLIMIT_AS,(128*1024*1024,128*1024*1024))
H=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
A=H/'miniapps-provider-product-projection-source01/immutable01'
E=H/'peer-miniapps-provider-product-projection-source01'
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
copy('VERIFY-STATIC-RESUME.py',Path(__file__))
m=json.loads((A/'MANIFEST.json').read_bytes());manifestRows=m['files']
origins=json.loads((A/'SOURCE-COPY-MAP.json').read_bytes())['rows']
vector=json.loads((A/'TEST-INPUT-VECTOR-ACTUAL.json').read_bytes())
copies=[copy('Readset/'+r['path'],A/'original'/r['path']) for r in vector['files']]
candidate=(A/'candidate-source01'/owned).read_bytes();original=(A/'original'/owned).read_bytes()
old=json.loads(original);new=json.loads(candidate)
append=['iTorahShortcutsKit','iTorahShortcutsActions','HanlinSchemaValidation']
sc=json.loads((A/'SOURCE-CHECKS.json').read_bytes())
save('Diagnostics/STATIC-PBX-EXTRACTOR-CORRECTION.json',{
 'priorDiagnosticSHA256':'2a39a93fd5e1d426d69ae7f5a555f62054c21bb65bc917650701135bbd7c63a0',
 'exactObservedCause':'Original PBX uses an inline /* HanlinChatUI */ comment between AC1800000000000000000004 and =, and one-line semicolon-delimited scalar fields. The prior speculative description of unquoted identifiers was imprecise.',
 'correctedReviewerExtraction':'Accept the observed optional object comment; strip comments only within the small selected object fields and match inline scalar fields.',
 'priorCandidateOrOriginalExecution':False,'sourceChanges':0,'testsReplayed':0,
 'completedBeforeDiagnostic':['AUTHOR-MANIFEST-CHECKS.json','CURRENT-INPUT-CHECKS.json']})
pbx=(E/'Readset/AI_HLY.xcodeproj/project.pbxproj').read_text()
def block(ident):
 start=re.search(r'(?m)^\s*"?'+re.escape(ident)+r'"?\s*(?:/\*[^\n]*?\*/\s*)?=\s*\{',pbx)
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
 body=re.sub(r'/\*[\s\S]*?\*/','',body)
 mm=re.search(r'(?<![A-Za-z0-9_])"?'+re.escape(key)+r'"?\s*=\s*(?:"([^"]*)"|([^;\n]+));',body)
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
print(json.dumps({'proofs':[graph,driverProof,copyProof],'manifestRows':len(manifestRows),'origins':len(originRows),'declared':len(declRows),'linked':len(linkRows),'otherFrameworks':len(otherRows),'copyCount':len(copies),'resourceMaxRSSBytes':{'self':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,'child':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}},ensure_ascii=False))
