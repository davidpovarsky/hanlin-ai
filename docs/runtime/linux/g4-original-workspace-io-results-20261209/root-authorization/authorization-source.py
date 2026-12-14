import pathlib,json,hashlib,subprocess,datetime,shutil,os,re,sys
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
staging=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1')
prep=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-workspace-io-source-preparation-ff770f81')
review=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-workspace-io-source-review-ff770f81/closed')
authroot=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-workspace-io-root-authorization-ff770f81')
future=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-node-workspace-io-ff770f81-r1')
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
assert not authroot.exists() and not os.path.lexists(future)
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True,timeout=15).strip()=='3c4e2c73e03fa31a4d90dbbd5a127808184492b3'
assert subprocess.check_output(['git','status','--porcelain'],cwd=root,text=True,timeout=15) in ('','?? .storage-pin\n')
expected={prep/'invocation.py':'45f04d599bc7897e608d241c6b050364dc71ded3c588012db5286373bedfb875',prep/'profile.json':'3f90eb2cafdf07b919b7f65d52aa0c39ca324bb203c04b4b0ab09449afd806f4',prep/'manifest.json':'7d101bae5323dadbbc85d9c601a9e7595a0b38b3b87debfc67876cd81609e20a',review/'qualification.json':'b35d47dc7b8f1120eda095d175152faa713cdca32420bd314af439db37a553a3',review/'manifest.json':'01dc8930e6e1ae65e9b3ac837eef5aaace416cda54515140b47c5b9e61ebc8f5',staging/'receipts/source-manifest.json':'237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0',staging/'receipts/g4-npm-install-r2-operation.json':'dddfb6147e624f4a56d39122510299b49db5ae2cf39a1c74d6454e11841ae095',staging/'Host/node_modules/.package-lock.json':'b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2',staging/'original-poc/vmm_driver.py':'69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4',staging/'original-poc/run_poc.py':'aa218760f02ca270c516123f373e2ec737c13bc6c00895db7574593c274b0578',pathlib.Path('/Users/m1/builds/hanlin-linux-custody148-owner-drift-reconciliation-ff770f81-3717/reconciliation.json'):'1608354d19d3ee4ef295af3a83c6b255410ff0d97e413080e8d3b01916aee4e0',pathlib.Path('/Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node'):'6f32069480ec14d52b6d7b1f3c7124cfbbc46203abf5ddf5c65b127435f3f329'}
latest_reconciliation=pathlib.Path('/Users/m1/builds/hanlin-linux-custody201-owner-drift-reconciliation-ff770f81-724d/reconciliation.json')
expected[latest_reconciliation]='6478d661dcddf365ee77c1c62029d62c9545fed3623180fce68438655037cec0'
for p,d in expected.items():assert p.is_file() and not p.is_symlink() and sha(p)==d,str(p)
m=json.loads((staging/'receipts/source-manifest.json').read_text());assert len(m['files'])==162
for row in m['files']:
 p=staging/row['stagedPath'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
profile=json.loads((prep/'profile.json').read_text())
assert profile['expectedPass']==2 and len(profile['files'])==1 and profile['pattern'] is None and profile['mcpEvidence'] is False
assert profile['files'][0]=={'path':'Tests/workspace-io.test.mjs','sha256':'d817d3b2d244013c900dfa2b72287bee4d577a07b4a1cb3aaddd4b681ab9f2a2'}
assert profile['sourceReviewSHA256']==expected[review/'qualification.json']
import ast
original=(prep/'original-fetch-invocation.py.txt').read_text()
assert hashlib.sha256(original.encode()).hexdigest()=='bf6780f06ed84c5ea5fbd8db4bdaf2153bbfcaa863b6b2aa7617fb00aeed2f5f'
successor=(prep/'invocation.py').read_text()
class NormalizeStrings(ast.NodeTransformer):
 def visit_Constant(self,n):
  if isinstance(n.value,str):return ast.copy_location(ast.Constant(value='STRING'),n)
  return n
assert ast.dump(NormalizeStrings().visit(ast.parse(original)),include_attributes=False)==ast.dump(NormalizeStrings().visit(ast.parse(successor)),include_attributes=False)
assert [ast.get_source_segment(original,n) for n in ast.parse(original).body if isinstance(n,(ast.FunctionDef,ast.Import,ast.ImportFrom))]==[ast.get_source_segment(successor,n) for n in ast.parse(successor).body if isinstance(n,(ast.FunctionDef,ast.Import,ast.ImportFrom))]
pub=pathlib.Path('/Users/m1/builds/hanlin-linux-custody201-publication-preparation-ff770f81-724d/execution/terminal.json')
assert sha(pub)=='eabda46b756b116dcad1c88b56141742006995766d2c84a1029306a4e20651fc'
assert json.loads(pub.read_text())['status']=='PUBLISHED_AND_READBACK_VERIFIED'

fresh_reconciliation=json.loads(latest_reconciliation.read_bytes())
assert fresh_reconciliation['status']=='SOURCE_RECONCILIATION_CLOSED' and fresh_reconciliation['entireHostTreeEqual'] is True
assert fresh_reconciliation['newObservedRevision']=='724dfc83ec2b4212ee3152fe1b60621bba46fe85'
assert fresh_reconciliation['rootHEADObservations']['before']==fresh_reconciliation['rootHEADObservations']['after']=='3c4e2c73e03fa31a4d90dbbd5a127808184492b3'

memory=subprocess.run(['/usr/bin/memory_pressure','-Q'],capture_output=True,timeout=5)
match=re.search(rb'System-wide memory free percentage:\s*(\d+)%',memory.stdout)
free=shutil.disk_usage('/Users/m1/builds').free
assert memory.returncode==0 and match and int(match.group(1))>=40
assert free>=8*1024**3
auth={'schema':1,'status':'ROOT_AUTHORIZED_ORIGINAL_ALTERNATE_VERSION_FIXTURE_NOT_YET_RUN','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','rootCommit':'3c4e2c73e03fa31a4d90dbbd5a127808184492b3','rootAloneDispatches':True,'automaticRetry':False,'sourceInputCountVerified':162,'inputBindings':[{'path':str(p),'sha256':d,'bytes':p.stat().st_size} for p,d in expected.items()],'profile':profile,'freshWorkDirectory':str(future),'freeDiskBytes':free,'minimumFreeDiskBytes':8*1024**3,'memoryFreePercent':int(match.group(1)),'minimumMemoryFreePercent':40,'guardSeconds':180,'callerSeconds':200,'sentinelSeconds':240,'testAndEngineSourcesUnchanged':True,'actualNodeVersion':'24.22.1','declaredNodeVersion':'24.5.0','exactDeclaredVersionAcceptance':False,'physicalMatrixRowsExecuted':False,'G0Approved':False,'G1Approved':False,'productAcceptance':False,'distributionAllowed':False,'prior53CollectorsAllClosed':True,'freshQualifiedOwnerRevision':'724dfc83ec2b4212ee3152fe1b60621bba46fe85','freshOwnerReconciliationSHA256':'6478d661dcddf365ee77c1c62029d62c9545fed3623180fce68438655037cec0','originalInvocation3717QualificationKeptHistorical':True}
authroot.mkdir()
(authroot/'authorization.json').write_text(json.dumps(auth,indent=2,sort_keys=True)+'\n')
(authroot/'memory.stdout').write_bytes(memory.stdout);(authroot/'memory.stderr').write_bytes(memory.stderr)
(authroot/'read-history.json').write_text(sys.argv[1]+'\n')
(authroot/'authorization-source.py').write_bytes(pathlib.Path(__file__).read_bytes())
print(json.dumps({'status':auth['status'],'authorizationPath':str(authroot/'authorization.json'),'authorizationSHA256':sha(authroot/'authorization.json'),'freeDiskBytes':free,'memoryFreePercent':auth['memoryFreePercent'],'verifiedInputs':162,'futureWorkspaceExists':future.exists(),'testsExecuted':0}))
