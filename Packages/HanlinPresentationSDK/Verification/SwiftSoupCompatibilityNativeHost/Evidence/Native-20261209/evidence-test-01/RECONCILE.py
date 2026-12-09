import pathlib,json,hashlib,datetime,subprocess,os
ROOT=pathlib.Path('/Users/m1/builds/hanlin-swiftsoup-compat-f19b6fc7')
EV=ROOT/'evidence-test-01';BUILD=ROOT/'evidence-native-03';SRC=ROOT/'source'
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
expected=json.loads((EV/'EXPECTED.json').read_text())
assert sha(EV/'EXPECTED.json')=='52086a003fb732feef302a4b919c1407d0575413e0d42f523adc7a53aa9a6130'
actual=json.loads((EV/'test-results-tests.log').read_text())
summary=json.loads((EV/'test-results-summary.log').read_text())
raw=json.loads((EV/'RESULT.json').read_text())
build=json.loads((BUILD/'RESULT-BUILD.json').read_text())
nodes=[]
def walk(x):
    if isinstance(x,dict):
        if 'nodeType' in x:nodes.append(x)
        for v in x.values():
            if isinstance(v,(dict,list)):walk(v)
    elif isinstance(x,list):
        for v in x:walk(v)
walk(actual)
cases=[x for x in nodes if x['nodeType']=='Test Case']
assert len(cases)==13
assert len([x for x in nodes if x['nodeType']=='Test Suite'])==3
assert {x['nodeIdentifier'] for x in cases}==set(expected['expectedMethods'])
observed=[]
for case in cases:
    method=case['nodeIdentifier']
    assert case['result']=='Passed'
    arguments=expected['expectedMethods'][method]
    children=[x for x in case.get('children',[]) if x.get('nodeType')=='Arguments']
    if arguments is None:
        assert not children,method
        observed.append({'method':method,'argument':None,'status':case['result'],'nodeIdentifierURL':case['nodeIdentifierURL']})
    else:
        assert len(children)==len(arguments),method
        assert sorted(json.loads(x['name']) for x in children)==sorted(arguments),method
        for item in children:
            assert item['result']=='Passed',item
            assert item['nodeIdentifierURL'].startswith(case['nodeIdentifierURL']+'?args=')
            observed.append({'method':method,'argument':json.loads(item['name']),'status':item['result'],'nodeIdentifierURL':item['nodeIdentifierURL']})
assert len(observed)==20 and len({x['nodeIdentifierURL'] for x in observed})==20
assert summary['result']=='Passed' and summary['passedTests']==13 and summary['totalTestCount']==13
assert summary['failedTests']==0 and summary['skippedTests']==0 and summary['expectedFailures']==0
assert raw['testProcessExitCode']==0 and not raw['testTimedOut'] and not raw['changedInputs']
assert build['state']=='BUILT_FOR_TESTING' and build['signatures']=='PASS' and not build['changedInputs']
assert raw['sourceSHA']==build['sourceSHA']==expected['sourceSHA']=='4c82825f28eb539fa2ce22885dc9ac5c72aa935d'
manifest=json.loads((ROOT/'inputs/source-4c82825f/SOURCE.json').read_text())
changed=[]
for f in manifest['files']:
    p=SRC/f['path'];b=p.read_bytes()
    if hashlib.sha256(b).hexdigest()!=f['sha256'] or hashlib.sha1(('blob '+str(len(b))+'\0').encode()+b).hexdigest()!=f['gitBlob'] or ('100755' if p.stat().st_mode&0o111 else '100644')!=f['mode']:changed.append(f['path'])
assert not changed,changed
assert sha(build['descriptorPath'])==build['descriptorSHA256']=='4f3e2591c910076c3ccb4dccb2a4948fc07c107b264c48b68d0307cc9d3252b3'
for product in build['products']:assert sha(product['path'])==product['sha256'],product['path']
lock=SRC/'Packages/HanlinPresentationSDK/Verification/SwiftSoupCompatibilityNativeHost/HanlinSwiftSoupCompatibilityNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
assert sha(lock)=='9dbbeaa414de035b1810ab27f206f936c9ed267d6a111861eaa9193e19b41e87'
env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode_27.2.app/Contents/Developer')
owned=json.loads((BUILD/'OWNED-SIMULATOR.json').read_text())
devices=json.loads(subprocess.check_output(['/usr/bin/xcrun','simctl','list','devices','-j'],env=env,text=True))
device=[x for group in devices['devices'].values() for x in group if x['udid']==owned['uuid']]
assert len(device)==1 and device[0]['state']=='Shutdown'
active=subprocess.run(['/bin/ps','-p','63494,63886','-o','pid=,comm='],text=True,capture_output=True)
assert not active.stdout.strip(),active.stdout
report={'status':'PASS','scope':'Original Hanlin rich-media metadata parser/transaction component only; no full app, media-picker, release or provider activation acceptance','sourceSHA':raw['sourceSHA'],'observedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'testProcessExitCode':raw['testProcessExitCode'],'declaredMethods':13,'expandedInvocations':20,'failed':0,'skipped':0,'observed':observed,'expectedSourceSHA256':sha(EV/'EXPECTED.json'),'rawResultsSHA256':sha(EV/'test-results-tests.log'),'rawSummarySHA256':sha(EV/'test-results-summary.log'),'rawExecutionReceiptSHA256':sha(EV/'RESULT.json'),'rawExecutionFieldQualification':'RESULT.json nativeStatus retains its initial NOT_RUN placeholder; its EXECUTED_REQUIRES_EXACT_RECONCILIATION state and actual process/xcresult are preserved. This report performs the explicit exact-identity reconciliation.','nativeLogSHA256':sha(EV/'test-without-building.log'),'buildLogSHA256':sha(BUILD/'build-for-testing.log'),'sourceInputFiles':len(manifest['files']),'changedSourcePaths':changed,'sourceContentGitBlobsAndModesVerified':True,'lockSHA256':sha(lock),'descriptorSHA256':sha(build['descriptorPath']),'productsUnchangedAfterNativeRun':True,'appAndTestStrictSignatures':'PASS before launch; same product bytes retained','ownedSimulator':{'uuid':owned['uuid'],'state':device[0]['state']},'nativeRunnerAndWrapperAbsent':True,'rawPrelaunchFailuresPreserved':['evidence-native-01','evidence-native-02']}
(EV/'RECONCILIATION.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps({k:v for k,v in report.items() if k not in ['observed','rawExecutionFieldQualification']}))
