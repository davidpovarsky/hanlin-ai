import pathlib,json,hashlib,subprocess,datetime,shutil,os,re,sys
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
staging=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1')
prep=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-fetch-source-preparation-ff770f81')
review=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-next-host-functional-source-review-ff770f81/closed')
authroot=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-fetch-root-authorization-ff770f81')
future=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-node-fetch-compatibility-ff770f81-r1')
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
assert not authroot.exists() and not os.path.lexists(future)
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True,timeout=15).strip()=='8a1b6d61a2cba0393b91bfa096ac7fe7fdc99bfb'
assert subprocess.check_output(['git','status','--porcelain'],cwd=root,text=True,timeout=15) in ('','?? .storage-pin\n')
expected={prep/'invocation.py':'bf6780f06ed84c5ea5fbd8db4bdaf2153bbfcaa863b6b2aa7617fb00aeed2f5f',prep/'profile.json':'74ade27ce8522893c298e1f2400737ad0278fd08f5f36826ad51b68351484174',prep/'manifest.json':'841e39f435f5822500a2a3c4a26a05c86680bee848c141d200f972c18d79a966',review/'qualification.json':'952faa4192e5ecd23ee7d0875fd62608e132fe1896cb623181fbf98887531cd2',review/'manifest.json':'63d911d954a5f72f1470292cb0db58755bf1499417f16f3f44cfd1e95720a68b',staging/'receipts/source-manifest.json':'237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0',staging/'receipts/g4-npm-install-r2-operation.json':'dddfb6147e624f4a56d39122510299b49db5ae2cf39a1c74d6454e11841ae095',staging/'Host/node_modules/.package-lock.json':'b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2',staging/'original-poc/vmm_driver.py':'69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4',staging/'original-poc/run_poc.py':'aa218760f02ca270c516123f373e2ec737c13bc6c00895db7574593c274b0578',pathlib.Path('/Users/m1/builds/hanlin-linux-custody148-owner-drift-reconciliation-ff770f81-3717/reconciliation.json'):'1608354d19d3ee4ef295af3a83c6b255410ff0d97e413080e8d3b01916aee4e0',pathlib.Path('/Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node'):'6f32069480ec14d52b6d7b1f3c7124cfbbc46203abf5ddf5c65b127435f3f329'}
for p,d in expected.items():assert p.is_file() and not p.is_symlink() and sha(p)==d,str(p)
m=json.loads((staging/'receipts/source-manifest.json').read_text());assert len(m['files'])==162
for row in m['files']:
 p=staging/row['stagedPath'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
profile=json.loads((prep/'profile.json').read_text())
assert profile['expectedPass']==2 and len(profile['files'])==1 and profile['pattern'] is None and profile['mcpEvidence'] is False
assert profile['files'][0]=={'path':'Tests/fetch-compatibility.test.mjs','sha256':'72b68cd74580c9bac8f48f01eb38dec4c8e1ca1541f57191dad29eae9041b7f5'}
assert profile['sourceReviewSHA256']==expected[review/'qualification.json']
import ast
original=(prep/'original-event-invocation.py.txt').read_text()
assert hashlib.sha256(original.encode()).hexdigest()=='aab92a2907b49de7bb0fa4186c02e2fc7b1b42ca1b44178de684c063f7fb6f62'
successor=(prep/'invocation.py').read_text()
class NormalizeStrings(ast.NodeTransformer):
 def visit_Constant(self,n):
  if isinstance(n.value,str):return ast.copy_location(ast.Constant(value='STRING'),n)
  return n
assert ast.dump(NormalizeStrings().visit(ast.parse(original)),include_attributes=False)==ast.dump(NormalizeStrings().visit(ast.parse(successor)),include_attributes=False)
assert [ast.get_source_segment(original,n) for n in ast.parse(original).body if isinstance(n,(ast.FunctionDef,ast.Import,ast.ImportFrom))]==[ast.get_source_segment(successor,n) for n in ast.parse(successor).body if isinstance(n,(ast.FunctionDef,ast.Import,ast.ImportFrom))]
pub=pathlib.Path('/Users/m1/builds/hanlin-linux-custody148-publication-preparation-ff770f81-3717/execution/terminal.json')
assert sha(pub)=='d54ea8ff96a17bb39a4bbd951a35e70b0db5929a4466e47b45b39797845b6a62'
assert json.loads(pub.read_text())['status']=='PUBLISHED_AND_READBACK_VERIFIED'

memory=subprocess.run(['/usr/bin/memory_pressure','-Q'],capture_output=True,timeout=5)
match=re.search(rb'System-wide memory free percentage:\s*(\d+)%',memory.stdout)
free=shutil.disk_usage('/Users/m1/builds').free
assert memory.returncode==0 and match and int(match.group(1))>=40
assert free>=8*1024**3
auth={'schema':1,'status':'ROOT_AUTHORIZED_ORIGINAL_ALTERNATE_VERSION_FIXTURE_NOT_YET_RUN','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','rootCommit':'8a1b6d61a2cba0393b91bfa096ac7fe7fdc99bfb','rootAloneDispatches':True,'automaticRetry':False,'sourceInputCountVerified':162,'inputBindings':[{'path':str(p),'sha256':d,'bytes':p.stat().st_size} for p,d in expected.items()],'profile':profile,'freshWorkDirectory':str(future),'freeDiskBytes':free,'minimumFreeDiskBytes':8*1024**3,'memoryFreePercent':int(match.group(1)),'minimumMemoryFreePercent':40,'guardSeconds':180,'callerSeconds':200,'sentinelSeconds':240,'testAndEngineSourcesUnchanged':True,'actualNodeVersion':'24.22.1','declaredNodeVersion':'24.5.0','exactDeclaredVersionAcceptance':False,'physicalMatrixRowsExecuted':False,'G0Approved':False,'G1Approved':False,'productAcceptance':False,'distributionAllowed':False,'prior31CollectorsAllClosed':True}
authroot.mkdir()
(authroot/'authorization.json').write_text(json.dumps(auth,indent=2,sort_keys=True)+'\n')
(authroot/'memory.stdout').write_bytes(memory.stdout);(authroot/'memory.stderr').write_bytes(memory.stderr)
(authroot/'read-history.json').write_text(sys.argv[1]+'\n')
(authroot/'authorization-source.py').write_bytes(pathlib.Path(__file__).read_bytes())
print(json.dumps({'status':auth['status'],'authorizationPath':str(authroot/'authorization.json'),'authorizationSHA256':sha(authroot/'authorization.json'),'freeDiskBytes':free,'memoryFreePercent':auth['memoryFreePercent'],'verifiedInputs':162,'futureWorkspaceExists':future.exists(),'testsExecuted':0}))
