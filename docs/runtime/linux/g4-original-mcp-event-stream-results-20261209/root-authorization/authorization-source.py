import pathlib,json,hashlib,subprocess,datetime,shutil,os,re,sys
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
staging=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1')
prep=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-mcp-event-stream-source-preparation-ff770f81')
review=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-qualitylab-next-source-review-ff770f81/closed')
authroot=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-mcp-event-stream-root-authorization-ff770f81')
future=pathlib.Path('/Users/m1/builds/hanlin-linux-g4-node-mcp-event-stream-lifetime-ff770f81-r1')
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
assert not authroot.exists() and not os.path.lexists(future)
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True,timeout=15).strip()=='f1b17fbda8cd0deace0afbb67cbe88f783ec4953'
assert subprocess.check_output(['git','status','--porcelain'],cwd=root,text=True,timeout=15) in ('','?? .storage-pin\n')
expected={prep/'invocation.py':'aab92a2907b49de7bb0fa4186c02e2fc7b1b42ca1b44178de684c063f7fb6f62',prep/'profile.json':'118edd50092fb2a0caf4b919ef87ebed28772098d105fad51dfb32bc219e5de6',prep/'manifest.json':'3f9973f2e0c5530c1599eccca20002f9917bb6ed4a178c9c85acb95ef8099d00',review/'qualification.json':'8dca72d85da4273539f1972c672bc37539db07459cdb0d728965cf58a309cafe',review/'manifest.json':'7833f5835606e42e2f751d20490e0b23605f7544eadda137bb391bee5fa051a0',staging/'receipts/source-manifest.json':'237859874da49ceec0197cb6063077ea9a003ed52cca4b8c5077f79727c475a0',staging/'receipts/g4-npm-install-r2-operation.json':'dddfb6147e624f4a56d39122510299b49db5ae2cf39a1c74d6454e11841ae095',staging/'Host/node_modules/.package-lock.json':'b3b2fd4a4582353d26a8afbbff4e7ca83186c20171032dabad51a82c2ec5bcd2',staging/'original-poc/vmm_driver.py':'69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4',staging/'original-poc/run_poc.py':'aa218760f02ca270c516123f373e2ec737c13bc6c00895db7574593c274b0578',pathlib.Path('/Users/m1/builds/hanlin-linux-g4-owner-drift-reconciliation-ff770f81-2b9/reconciliation.json'):'c3be96541b9254133410cc34e333876f9b259a6622feb46a1acfa7f76d956e19',pathlib.Path('/Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node'):'6f32069480ec14d52b6d7b1f3c7124cfbbc46203abf5ddf5c65b127435f3f329'}
for p,d in expected.items():assert p.is_file() and not p.is_symlink() and sha(p)==d,str(p)
m=json.loads((staging/'receipts/source-manifest.json').read_text());assert len(m['files'])==162
for row in m['files']:
 p=staging/row['stagedPath'];assert p.is_file() and not p.is_symlink() and p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
profile=json.loads((prep/'profile.json').read_text())
assert profile['expectedPass']==2 and len(profile['files'])==1 and profile['pattern'] is None and profile['mcpEvidence'] is False
assert profile['files'][0]=={'path':'Tests/mcp-event-stream-lifetime.test.mjs','sha256':'f1d49c40fba7fdd317b13944e6db299da77bbe6b047c3face94bc91938a67756'}
assert profile['sourceReviewSHA256']==expected[review/'qualification.json']
memory=subprocess.run(['/usr/bin/memory_pressure','-Q'],capture_output=True,timeout=5)
match=re.search(rb'System-wide memory free percentage:\s*(\d+)%',memory.stdout)
free=shutil.disk_usage('/Users/m1/builds').free
assert memory.returncode==0 and match and int(match.group(1))>=40
assert free>=8*1024**3
auth={'schema':1,'status':'ROOT_AUTHORIZED_ORIGINAL_ALTERNATE_VERSION_FIXTURE_NOT_YET_RUN','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','rootCommit':'f1b17fbda8cd0deace0afbb67cbe88f783ec4953','rootAloneDispatches':True,'automaticRetry':False,'sourceInputCountVerified':162,'inputBindings':[{'path':str(p),'sha256':d,'bytes':p.stat().st_size} for p,d in expected.items()],'profile':profile,'freshWorkDirectory':str(future),'freeDiskBytes':free,'minimumFreeDiskBytes':8*1024**3,'memoryFreePercent':int(match.group(1)),'minimumMemoryFreePercent':40,'guardSeconds':180,'callerSeconds':200,'sentinelSeconds':240,'testAndEngineSourcesUnchanged':True,'actualNodeVersion':'24.22.1','declaredNodeVersion':'24.5.0','exactDeclaredVersionAcceptance':False,'physicalMatrixRowsExecuted':False,'G0Approved':False,'G1Approved':False,'productAcceptance':False,'distributionAllowed':False,'prior31CollectorsAllClosed':True}
authroot.mkdir()
(authroot/'authorization.json').write_text(json.dumps(auth,indent=2,sort_keys=True)+'\n')
(authroot/'memory.stdout').write_bytes(memory.stdout);(authroot/'memory.stderr').write_bytes(memory.stderr)
(authroot/'read-history.json').write_text(sys.argv[1]+'\n')
(authroot/'authorization-source.py').write_bytes(pathlib.Path(__file__).read_bytes())
print(json.dumps({'status':auth['status'],'authorizationPath':str(authroot/'authorization.json'),'authorizationSHA256':sha(authroot/'authorization.json'),'freeDiskBytes':free,'memoryFreePercent':auth['memoryFreePercent'],'verifiedInputs':162,'futureWorkspaceExists':future.exists(),'testsExecuted':0}))
