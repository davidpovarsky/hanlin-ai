from pathlib import Path
import json,hashlib,stat,subprocess,re
base=Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/miniapp-broker-audit-privacy-source01/immutable01')
manifest_bytes=(base/'MANIFEST.json').read_bytes();assert hashlib.sha256(manifest_bytes).hexdigest()=='2b52c63db27e7bccdf06fbe59d0d0075edf3873e9822f24996d5c52fd1cfeddb'
m=json.loads(manifest_bytes);rows=m['files'];assert len(rows)==16
checked=[]
for row in rows:
 p=base/row['path'];b=p.read_bytes();assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256']
 assert row['mode']=='0644' and stat.S_IMODE(p.stat().st_mode)==0o644
 checked.append({'path':row['path'],'bytes':len(b),'sha256':row['sha256'],'mode':row['mode']})
paths=['Packages/HanlinPlatform/Sources/HanlinMiniAppCore/HanlinMiniAppRequestBroker.swift','Packages/HanlinPlatform/Tests/HanlinMiniAppCoreTests/HanlinMiniAppResponseValidationTests.swift']
mirror=Path('/mnt/development/projects/git-mirrors/hanlin-ai.git');commit='3a57178d0739a852b12180ebcb6bd41bfa653d6b'
git_rows=[]
for rel in paths:
 p=subprocess.run(['git','--git-dir',str(mirror),'show',commit+':'+rel],capture_output=True,timeout=3)
 assert p.returncode==0,p.stderr
 old=(base/'original'/rel).read_bytes();assert p.stdout==old
 git_rows.append({'path':rel,'bytes':len(old),'sha256':hashlib.sha256(old).hexdigest(),'baseCommit':commit,'exactGitBlob':True})
broker=(base/'source'/paths[0]).read_text();old_broker=(base/'original'/paths[0]).read_text()
new='outcome: "failure: action_failed"';old='outcome: "failure: \\(error)"'
assert broker.count(new)==1 and broker.replace(new,old)==old_broker
fixture=(base/'ADDED-ERROR-FIXTURE.swift.txt').read_text();method=(base/'ADDED-TEST-METHOD.swift.txt').read_text()
test=(base/'source'/paths[1]).read_text();old_test=(base/'original'/paths[1]).read_text()
assert test.count(fixture)==1 and test.count(method)==1 and test.replace(fixture,'').replace(method,'')==old_test
assert len(re.findall(r'^\s*@Test\b',old_test,re.M))==8 and len(re.findall(r'^\s*@Test\b',test,re.M))==9
assert old_test.count('@Test(arguments: [false, true])')==5
assert '@Test(arguments: [false, true], ["preparation", "handler", "validation"])' in method
consumers=[]
for rel,start,end in [('AI_HLYTests/CanonicalMiniAppIntegrationTests.swift',65,106),('AI_HLYTests/HanlinAppSplitOriginTests.swift',224,265),('Packages/HanlinPlatform/Tests/HanlinMiniAppCoreTests/HanlinMiniAppRequestLifetimeTests.swift',39,76)]:
 p=subprocess.run(['git','--git-dir',str(mirror),'show',commit+':'+rel],capture_output=True,timeout=3);assert p.returncode==0,p.stderr
 lines=p.stdout.decode().splitlines();consumers.append({'path':rel,'fullFileSHA256':hashlib.sha256(p.stdout).hexdigest(),'startLine':start,'endLine':min(end,len(lines)),'text':'\n'.join(lines[start-1:end])})
readme=(base/'README.md').read_bytes();status=(base/'TEST-STATUS.json').read_bytes()
peer=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/peer-a2ui-original-generator-control-source01/REVIEW.json');pb=peer.read_bytes();assert hashlib.sha256(pb).hexdigest()=='08072cfafb6ae205706e55f3f15b2baba68091acb5888f308984b4091cca5a00'
print(json.dumps({'immutableManifestSHA256':hashlib.sha256(manifest_bytes).hexdigest(),'verifiedRows':checked,'originalGitRows':git_rows,'brokerSingleLiteralReverseExact':True,'wholeOriginalTestReverseExact':True,'oldMethods':8,'oldExpandedCases':13,'newMethods':1,'newExpandedCases':6,'swiftTestsRun':False,'consumers':consumers,'README':{'bytes':len(readme),'sha256':hashlib.sha256(readme).hexdigest(),'text':readme.decode()},'TEST-STATUS':{'sha256':hashlib.sha256(status).hexdigest(),'text':status.decode()},'generatorPeer':{'sha256':hashlib.sha256(pb).hexdigest(),'text':pb.decode()},'reviewerCorrection':'Original manifest records mode as octal string0644. Prior reader integer-vs-string comparison stopped before Git reads; exact representation and actual mode now compared explicitly. No source change.'},ensure_ascii=False))