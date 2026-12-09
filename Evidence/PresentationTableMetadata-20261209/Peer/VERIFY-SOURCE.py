import pathlib,json,hashlib,stat,subprocess,re
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-table-metadata-source01/immutable01')
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-table-metadata-3be487f3')
base='d78ad756534baa07a46c6b84e6f4c8f0922b96a2'
sha=lambda b:hashlib.sha256(b).hexdigest()
mbytes=(E/'MANIFEST.json').read_bytes()
assert sha(mbytes)=='34639120710f396d4e59bccf110cb77e81e7ac6f52263d7e617973d34230c635'
m=json.loads(mbytes); verified=[]
for row in m['files']:
 p=E/row['path']; st=p.lstat(); b=p.read_bytes()
 assert stat.S_ISREG(st.st_mode) and not p.is_symlink(),row['path']
 assert len(b)==row['bytes'] and sha(b)==row['sha256'] and stat.S_IMODE(st.st_mode)==int(row['mode'],8),row['path']
 verified.append(row)
actual={str(p.relative_to(E)) for p in E.rglob('*') if p.is_file() or p.is_symlink()}
assert actual=={r['path'] for r in verified}|{'MANIFEST.json'}
assert len(verified)==26 and sum(r['bytes'] for r in verified)==372719
def git(*args):
 r=subprocess.run(['git','-C',str(W),*args],capture_output=True,timeout=10,check=True)
 return r.stdout
assert git('rev-parse','HEAD').decode().strip()==base
ops=json.loads((E/'REVERSAL.json').read_bytes())['operations']
paths=list(dict.fromkeys(o['path'] for o in ops)); reversals=[]
for path in paths:
 b=(E/'Source'/path).read_bytes(); original=(E/'Original'/path).read_bytes()
 assert git('show',base+':'+path)==original
 assert (W/path).read_bytes()==b
 changed=b
 matching=[o for o in ops if o['path']==path]
 for op in reversed(matching):
  before=op['new'].encode(); after=op['old'].encode()
  assert changed.count(before)==1,(path,op)
  changed=changed.replace(before,after,1)
 assert changed==original
 forward=original
 for op in matching:
  assert forward.count(op['old'].encode())==1
  forward=forward.replace(op['old'].encode(),op['new'].encode(),1)
 assert forward==b
 reversals.append({'path':path,'reverseOperations':len(matching),'originalGitSHA256':sha(original),'candidateSHA256':sha(b),'wholeReverseExact':True,'wholeForwardExact':True})
assert git('diff','--no-ext-diff','--binary',base,'--',*paths)==(E/'PRODUCT.patch').read_bytes()
diff=git('diff','--name-only',base).decode().splitlines()
assert sorted(diff)==sorted(paths)
gcheck=subprocess.run(['git','-C',str(W),'diff','--check',base,'--',*paths],capture_output=True,timeout=10)
assert gcheck.returncode==0
readset=json.loads((E/'READSET.json').read_bytes())['files']
readset_verified=[]
for row in readset:
 b=(E/row['path']).read_bytes()
 assert sha(b)==row['sha256'] and len(b)==row['bytes']
 if row['origin'].startswith(base+':'):
  assert git('show',row['origin'])==b
 else:
  assert pathlib.Path(row['origin']).read_bytes()==b
 readset_verified.append({'path':row['path'],'origin':row['origin'],'byteIdentity':True})
assert json.loads((E/'Readset/react-ui/package.json').read_bytes())['version']=='0.18.9'
a=(E/'Original'/paths[0]).read_text(); b=(E/'Source'/paths[0]).read_text()
names=lambda s:re.findall(r'^\s*definition\("([^"]+)"',s,re.M)
assert names(b)[2:]==names(a) and len(names(a))==18 and names(b)[:2]==['Table','Col']
tuple_body=lambda s:s.split('private static let reviewedResourceTuples:',1)[1].split('    /// The manifest,',1)[0]
assert tuple_body(a)==tuple_body(b)
a=(E/'Original'/paths[1]).read_text(); b=(E/'Source'/paths[1]).read_text()
methods=lambda s:[n for n in re.findall(r'\bfunc\s+(\w+)\s*\(',s) if n!='requiredMetadata']
assert methods(b)[:7]==methods(a) and len(methods(a))==7 and len(methods(b))==9
ledger=json.loads((E/'TEST-LEDGER.json').read_bytes())
assert sum(r['cases'] for r in ledger['original'])==9 and sum(r['cases'] for r in ledger['added'])==7
assert ledger['status']=='ALL_SWIFT_NOT_RUN'
print(json.dumps({'schemaVersion':1,'reviewer':'/root/miniapps_share','sourceOnly':True,'candidateRoot':str(E),'manifestSHA256':sha(mbytes),'payloadCount':len(verified),'payloadBytes':sum(r['bytes'] for r in verified),'allPayloadBytesModesAndSetVerified':True,'base':base,'reversals':reversals,'patchExactGitDiff':True,'changedProductPaths':diff,'readsetOriginsVerified':readset_verified,'originalDefinitionsCount':18,'addedDefinitions':['Table','Col'],'originalDefinitionOrderAndBodiesPreserved':True,'fourReviewedResourceTuplesUnchanged':True,'originalMethods':methods(a),'candidateMethods':methods(b),'oldAuthoredCases':9,'newAuthoredCases':7,'allSwiftMethods':'NOT_RUN','gitDiffCheck':{'exit':gcheck.returncode,'stdout':gcheck.stdout.decode(),'stderr':gcheck.stderr.decode()},'candidateSourceExecution':False,'testExecution':False,'MacCalls':0},indent=2))
