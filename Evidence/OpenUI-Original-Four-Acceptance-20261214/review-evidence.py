import ast
import datetime
import hashlib
import json
import pathlib
import re
import zipfile

BASE = pathlib.Path('/tmp/presentation-review-resume-49371506310-01')
ARTIFACT = pathlib.Path('/tmp/shortcuts-openui-49371506310-3be487f3-01')
ZIP = ARTIFACT / 'original-openui-services-49371506310-1.zip'
def pin(data):
    return {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest(), 'git': hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()}
def read(name):
    return json.loads((BASE/name).read_bytes())
def tree_hash(rows):
    body = b''.join((('40000' if x['type']=='tree' else x['mode'])+' '+x['path']).encode()+b'\0'+bytes.fromhex(x['sha']) for x in sorted(rows,key=lambda x:(x['path']+('/' if x['type']=='tree' else '')).encode()))
    return hashlib.sha1(b'tree '+str(len(body)).encode()+b'\0'+body).hexdigest()

started = datetime.datetime.now(datetime.timezone.utc).isoformat()
expected = {
    'receipt.json': '6226e4ada28e13003365962343ff1e1952d723af',
    'streams.json': '63fdee163ecbd52d54280e1b20ec737e7c72e79b',
    'run.json': '767f671cadd8c4b76146afc5316a8876300ecfca',
    'jobs.json': '69f80d525f39085b50fd5d0ad3b32b0fa3444880',
    'artifact.json': '000ef66d72575d94d9e63b53f32d4c75296f9150',
    'checkpoint.json': '1ba61516c4a191a17175f9afd59b64c3f816c2e8',
    'controller.py': 'ed0a2797ba4ba78a308046c4f6275579fa9999d7',
    'workflow.yml': '4d7ac696e15def632d82c81a18a543b29861e5a6',
    'scriptwidget-services.test.mjs': 'cfd1b74d05567b0c024c05404b939aade351f62d',
}
fetched_pins = {}
for name, git in expected.items():
    p = pin((BASE/name).read_bytes())
    assert p['git'] == git, name
    fetched_pins[name] = p
receipt = read('receipt.json')
run = read('run.json')
jobs = read('jobs.json')['jobs']
artifact = read('artifact.json')['artifacts']
assert len(artifact) == 1
artifact = artifact[0]
assert run['id']==49371506310 and run['run_attempt']==1 and run['status']=='completed' and run['conclusion']=='success'
assert run['head_sha']==receipt['workflowCommit']=='6bc467df9a86dbaea43845974c25e1402700e9c7'
assert artifact['id']==16799636986 and artifact['workflow_run']['id']==run['id'] and artifact['workflow_run']['head_sha']==run['head_sha']
assert artifact['name']=='original-openui-services-49371506310-1'
zip_data = ZIP.read_bytes()
zip_pin = {'bytes':len(zip_data),'sha256':hashlib.sha256(zip_data).hexdigest()}
assert zip_pin == {'bytes':7904096,'sha256':'d62f4c235b9c064c4dd20f55f4b7a5531fa682e1555a6196bac23f7b0b7d2875'}
assert artifact['size_in_bytes']==zip_pin['bytes'] and artifact['digest']=='sha256:'+zip_pin['sha256']
with zipfile.ZipFile(ZIP) as z:
    assert z.testzip() is None
    assert len(z.infolist())==30 and len({i.filename for i in z.infolist()})==30
    payloads={i.filename:z.read(i) for i in z.infolist()}
    inventory=json.loads((ARTIFACT/'zip-inventory.json').read_bytes())
    assert sum(map(len,payloads.values()))==inventory['logicalBytes']==7899222
    member_proofs=[]
    for member in inventory['members']:
        observed=pin(payloads[member['path']])
        assert observed=={k:member[k] for k in observed}
        assert z.getinfo(member['path']).CRC==member['CRC']
        member_proofs.append({'path':member['path'],**observed,'CRC':member['CRC']})
assert payloads['result.json']==(BASE/'receipt.json').read_bytes()==(ARTIFACT/'result.json').read_bytes()
inputs=json.loads(payloads['inputs.json'])
installed=json.loads(payloads['installed.json'])
assert pin(payloads['inputs.json'])=={k:receipt['controlsAfter']['inputs'][k] for k in ('bytes','git','sha256')}
assert pin(payloads['installed.json'])=={k:receipt['controlsAfter']['installed'][k] for k in ('bytes','git','sha256')}
assert inputs['sourceCommit']==receipt['sourceCommit']=='0314486abb46e489a2f11cce285bfbc80403ac8e'
assert inputs['sourceTree']==receipt['sourceTree']=='b81e38e6101338c34fb06da35c63d669f44d9979'

# Hash the exact inline body; parse the controller as data, never execute it.
workflow=(BASE/'workflow.yml').read_text()
section=workflow.split('      - name: Run original OpenUI freshness and four service cases\n',1)[1]
inline=section.split("          python3 - <<'PY'\n",1)[1].split('          PY\n',1)[0]
inline='\n'.join(line[10:] for line in inline.splitlines())+'\n'
assert inline.encode()==(BASE/'controller.py').read_bytes()
controller_ast=ast.parse(inline)
pin_assignment=next(n for n in controller_ast.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='PINS' for t in n.targets))
controller_pins=json.loads(ast.literal_eval(pin_assignment.value.args[0]))
for name in ('inputs','installed'):
    assert pin(payloads[name+'.json'])==controller_pins[name]
tree_chain=[]
for sha in ['7d1cf7b993c466cd794f532a6e9571717a5f7c64','e65c583ce7dd14e5cd1828177f656d83dd537509','aa5b7232da17724ce5e7ad2b1f8a4121944dcb0a']:
    value=read('tree-'+sha+'.json')
    assert value['sha']==sha and value['truncated'] is False and tree_hash(value['tree'])==sha
    tree_chain.append({'git':sha,'entries':len(value['tree']),'canonicalGitHashVerified':True})
assert next(x for x in read('tree-7d1cf7b993c466cd794f532a6e9571717a5f7c64.json')['tree'] if x['path']=='.github')['sha']=='e65c583ce7dd14e5cd1828177f656d83dd537509'
assert next(x for x in read('tree-e65c583ce7dd14e5cd1828177f656d83dd537509.json')['tree'] if x['path']=='workflows')['sha']=='aa5b7232da17724ce5e7ad2b1f8a4121944dcb0a'
assert next(x for x in read('tree-aa5b7232da17724ce5e7ad2b1f8a4121944dcb0a.json')['tree'] if x['path']=='build-runtime-bundle.yml')['sha']==expected['workflow.yml']
assert read('workflow-commit.json')['sha']==run['head_sha'] and read('workflow-commit.json')['tree']['sha']==tree_chain[0]['git']
assert read('source-commit.json')['sha']==receipt['sourceCommit'] and read('source-commit.json')['tree']['sha']==receipt['sourceTree']

commands=receipt['commands']
assert len(commands)==13
command_proofs=[]
for c in commands:
    assert c['returncode']==0 and c['status']=='RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT'
    assert c['elapsedSeconds']<=c['secondsLimit']
    assert len(c['returnSamples'])==2 and all(x['members']==[] for x in c['returnSamples'])
    assert c['directIdentity']['pid']==c['directPID'] and c['directIdentity']['pgid']==c['directIdentity']['sid']==c['directPID']
    item={k:c[k] for k in ('label','argv','role','cwd','returncode','elapsedSeconds','secondsLimit','returnSamples','directIdentity')}
    for stream in ('stdout','stderr'):
        raw=payloads['execution/logs/'+c['label']+'.'+stream]
        observed=pin(raw)
        assert observed=={k:c[stream][k] for k in observed}
        assert c[stream]['capture']=='COMPLETE_STABLE' and c[stream+'After']['capture']=='COMPLETE_STABLE'
        assert {k:v for k,v in c[stream].items() if k!='allocatedBytes'}=={k:v for k,v in c[stream+'After'].items() if k!='allocatedBytes'}
        assert len(raw)<=c[stream+'LimitBytes']
        if stream=='stderr': assert raw==b''
        item[stream]=observed
    command_proofs.append(item)
for path,text in read('streams.json').items(): assert payloads[path]==text.encode()
fresh=json.loads(payloads['execution/logs/original-freshness.stdout'])
assert fresh=={'globals':43,'nativeObjects':25,'nativeMethods':125,'output':receipt['source']+'/Scripts/MiniApps/scriptwidget'}
raw_cases=payloads['execution/logs/original-openui-four.stdout'].decode()
lines=raw_cases.splitlines()
case_lines=lines[:4]
case_names=[]
for line in case_lines:
    match=re.fullmatch(r'✔ (.+) \(([0-9.]+)ms\)',line)
    assert match is not None
    case_names.append(match.group(1))
expected_tail=['ℹ tests 4','ℹ suites 0','ℹ pass 4','ℹ fail 0','ℹ cancelled 0','ℹ skipped 0','ℹ todo 0','ℹ duration_ms 1693.951518']
assert lines[4:]==expected_tail
assert case_names==inputs['oracle']['selectedNames']==receipt['fixtureSelection']['selectedNames']
fixture=(BASE/'scriptwidget-services.test.mjs').read_text()
declared=re.findall(r"^test\('([^']+)', async (?:\(\)|t) => \{",fixture,flags=re.M)
assert declared==inputs['oracle']['declaredNames'] and len(declared)==19
assert [name for name in declared if re.search(inputs['oracle']['pattern'],name)]==case_names
assert inputs['oracle']==receipt['fixtureSelection'] and inputs['oracle']['testGit']==expected['scriptwidget-services.test.mjs']
products=[c for c in commands if c['role'] in ('original-producer','original-fixture')]
assert len(products)==2
for c, original in zip(products,inputs['commands']):
    assert c['label']==original['name'] and c['argv'][1:]==original['argv'][1:] and c['role']==original['role'] and c['secondsLimit']==original['seconds']
    assert original['allowedWrites']==[] and c['cwd']==receipt['source']

# Compare both complete NUL streams and independently rebuild the original root tree.
raw_tree=payloads['execution/logs/actual-full-tree.stdout']
raw_index=payloads['execution/logs/actual-stage-zero-index.stdout']
assert raw_tree.endswith(b'\0') and raw_index.endswith(b'\0')
tree_rows={};index_rows={};nested={}
for raw in raw_tree[:-1].split(b'\0'):
    header,path=raw.split(b'\t',1);mode,kind,git=header.decode().split(' ');name=path.decode()
    assert name not in tree_rows and kind in ('blob','commit')
    tree_rows[name]={'mode':mode,'git':git}
    parent=nested
    components=name.split('/')
    for part in components[:-1]:parent=parent.setdefault(part,{})
    assert components[-1] not in parent
    parent[components[-1]]=(mode,kind,git)
for raw in raw_index[:-1].split(b'\0'):
    header,path=raw.split(b'\t',1);mode,git,stage=header.decode().split(' ');name=path.decode()
    assert stage=='0' and name not in index_rows
    index_rows[name]={'mode':mode,'git':git}
tree_count=0
def recursive_tree(node):
    global tree_count
    tree_count+=1
    rows=[]
    for name,entry in node.items():
        if isinstance(entry,dict):rows.append({'mode':'040000','path':name,'type':'tree','sha':recursive_tree(entry)})
        else:rows.append({'mode':entry[0],'path':name,'type':entry[1],'sha':entry[2]})
    return tree_hash(rows)
assert recursive_tree(nested)==receipt['sourceTree']
assert tree_rows==index_rows and len(tree_rows)==23722 and sum(p.endswith('.swift') for p in tree_rows)==2991
assert payloads['execution/logs/actual-head.stdout']==(receipt['sourceCommit']+'\n').encode()
assert payloads['execution/logs/actual-tree.stdout']==(receipt['sourceTree']+'\n').encode()
assert payloads['execution/logs/source-status-before.stdout']==payloads['execution/logs/source-status-after.stdout']==b''
assert receipt['sourceBefore']==receipt['sourceAfter'] and len(receipt['sourceBefore'])==63
assert len(inputs['sourceRows'])==63 and sum(x['bytes'] for x in inputs['sourceRows'])==1190932
for row in inputs['sourceRows']:
    observed=receipt['sourceBefore'][row['path']]
    assert {k:observed[k] for k in ('bytes','git','sha256')}=={k:row[k] for k in ('bytes','git','sha256')}
    assert index_rows[row['path']]=={k:row[k] for k in ('mode','git')}
source_digest=pin((json.dumps(receipt['sourceBefore'],sort_keys=True,separators=(',',':'))+'\n').encode())
assert len(receipt['sourceCheckpoints'])==5
for sample in receipt['sourceCheckpoints']:
    assert sample['record']==source_digest and sample['selectedCount']==sample['immutableCount']==63
    assert sample['permittedWrites']==[] and sample['outputs']=={}
assert receipt['actualModifiedPaths']==[] and receipt['capturedOutputs']=={} and receipt['sourceOutputAllocationBaseline']=={}
assert receipt['compilerBefore']==receipt['compilerAfter'] and receipt['toolsBefore']==receipt['toolsAfter']
compiler=receipt['compilerBefore']
assert compiler['originalPackageFiles']==len(installed)==149 and len(compiler['files'])==152
assert set(compiler['files'])=={x['path'] for x in installed}|{'package.json','package-lock.json','node_modules/.package-lock.json'}
for row in installed:
    assert {k:compiler['files'][row['path']][k] for k in ('bytes','git','sha256')}=={k:row[k] for k in ('bytes','git','sha256')}
for name,key in [('package.json','package'),('package-lock.json','lock')]:
    assert {k:compiler['files'][name][k] for k in ('bytes','git','sha256')}=={k:controller_pins[key][k] for k in ('bytes','git','sha256')}
assert compiler['links']=={'node_modules/.bin/tsc':'../@typescript/old/bin/tsc','node_modules/.bin/tsserver':'../@typescript/old/bin/tsserver','node_modules/.bin/tsc6':'../typescript/bin/tsc6'}
assert len(receipt['toolsBefore'])==4

samples=receipt['resourceCheckpoints']
assert len(samples)==52 and receipt['errors']==[]
assert max(x['controllerAndFamilyRSSBytes'] for x in samples)==receipt['maxSampledControllerAndFamilyRSSBytes']==127279104
assert max(x['allocatedBytes'] for x in samples)==receipt['maximumObservedAllocatedBytes']==39804928
assert all(x['controllerAndFamilyRSSBytes']<=536870912 and x['allocatedBytes']+8388608<=134217728 for x in samples)
assert all(x['memoryAvailableBytes']>=2684354560 and x['freeBytes']>=2281701376 and x['elapsedSeconds']<=585 for x in samples)
assert receipt['entry']['memoryAvailableBytes']>=3221225472 and receipt['entry']['freeBytes']>=2415919104
assert receipt['elapsedSeconds']<=600 and receipt['allocatedBytesBeforeReceipt']+8388608<=134217728
assert receipt['terminalBudgetWithReceiptReservePassed'] is True
assert receipt['ownLockAcquired'] is True and receipt['ownLockReleased'] is True and receipt['lockDescriptorClosed'] is True
assert receipt['ownedFamilyAbsent'] is True and len(receipt['finalOwnedFamilySamples'])==2 and all(x['members']==[] for x in receipt['finalOwnedFamilySamples'])
assert receipt['uid']==receipt['euid']==1001 and receipt['subreaperVerified'] is True
assert receipt['status']=='ORIGINAL_FRESHNESS_AND_FOUR_TEST_COMMAND_COMPLETED_RAW_CASE_REVIEW_REQUIRED'
assert receipt['originalCaseAcceptance']=='PENDING_INDEPENDENT_RAW_CASE_REVIEW'
assert receipt['independentAcceptance']=='PENDING_ROOT_RAW_LOG_OUTPUT_AND_JOB_REVIEW'
assert receipt['nativeAcceptance']=='NOT_RUN'
assert receipt['newNode17Execution'] is False and receipt['sourceHygiene67Execution'] is False and receipt['noHostedAuditFourOrPythonFiveExecution'] is True
by_name={x['name']:x for x in jobs}
assert by_name['Plan immutable runtime bundle']['conclusion']=='success' and by_name['prepare-runtime-host']['conclusion']=='success'
for name in ['prepare-python-runtime','build-node-${{ matrix.artifact_suffix }}','assemble-runtime-bundle','publish-runtime-release']:
    assert by_name[name]['conclusion']=='skipped'
host=by_name['prepare-runtime-host']
for name in ['Checkout fixed original OpenUI source','Set up original OpenUI Node','Set up original hosted Python','Run original OpenUI freshness and four service cases','Preserve original OpenUI complete evidence']:
    assert next(x for x in host['steps'] if x['name']==name)['conclusion']=='success'
acquisition=json.loads((ARTIFACT/'local-acquisition.json').read_bytes())
assert acquisition['downloadRequestCount']==acquisition['successfulByteCopies']==1 and acquisition['zipSHA256']==zip_pin['sha256']
report={
 'schema':'OPENUI_FOUR_ACTUAL_EXECUTION_INDEPENDENT_EVIDENCE_REVIEW_V1',
 'reviewStartedUTC':started,'reviewFinishedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'reviewer':read('reviewer-identity.json'),
 'verdict':'CLEAR_FOR_ORIGINAL_FRESHNESS_AND_EXACT_FOUR_CASE_ACCEPTANCE_ON_PINNED_0314486_SOURCE',
 'scope':'Additive independent execution-evidence review. No original receipt field is rewritten, no original test executes, no workflow dispatch occurs, and no artifact is downloaded in this review.',
 'reviewerIndependence':{'rootExecutedRun':True,'thisWorkerDidNotExecuteOrAuthorTheFix':True,'historicalPresentationAgentAuthoredAndMaterializedTMPFix':True,'thisReviewIsNotAClaimOfNewIndependentCodeReviewOfThatFix':True},
 'inputs':fetched_pins,'workflowHead':run['head_sha'],'workflowSourceTree':tree_chain[0]['git'],'workflowCanonicalTreeChain':tree_chain,
 'workflowInlineControllerEqualsPinnedWholeBody':True,'productSource':receipt['sourceCommit'],'productTree':receipt['sourceTree'],
 'artifact':{'id':artifact['id'],'run':run['id'],'attempt':1,'name':artifact['name'],**zip_pin,'fullCRCChecks':30,'members':member_proofs,'logicalBytes':7899222,'existingLocalArtifactReadOnly':True,'newDownloadRequestsByReviewer':0,'historicalAcquisition':acquisition,'acquisitionRecord':pin((ARTIFACT/'local-acquisition.json').read_bytes()),'inventoryRecord':pin((ARTIFACT/'zip-inventory.json').read_bytes())},
 'actualFreshness':{'returncode':0,'raw':payloads['execution/logs/original-freshness.stdout'].decode(),'values':fresh},
 'actualCases':{'declared':19,'selected':4,'unselected':15,'pattern':inputs['oracle']['pattern'],'fixture':fetched_pins['scriptwidget-services.test.mjs'],'names':case_names,'exactRawStdout':raw_cases,'stderrBytes':0,'reported':{'tests':4,'suites':0,'pass':4,'fail':0,'cancelled':0,'skipped':0,'todo':0,'duration_ms':1693.951518},'unselectedAreNotReportedSkippedOrPassed':True,'fiveNegativeAuthoredDeclarationExamplesAreNotFiveAdditionalReportedTests':True},
 'commands':command_proofs,'originalProductCommands':2,'qualificationInstallAndStatusCommands':11,
 'sourceCustody':{'selectedFiles':63,'selectedBytes':1190932,'allSelectedBeforeAfterPhysicalTuplesEqual':True,'fiveCompleteCheckpointDigestsEqual':True,'checkpointDigest':source_digest,'fullIndexAndFullTreeEntries':23722,'fullSwiftEntries':2991,'allNULDelimitedBytesReadAndJoined':True,'independentlyRecomputedOriginalRootTree':receipt['sourceTree'],'reconstructedTreeObjects':tree_count,'cleanStatusBeforeAndAfter':True,'modifiedPaths':[],'workflowHeadIsNotProductSource':True},
 'compilerCustody':{'originalPackageFiles':149,'originalPackageBytes':sum(x['bytes'] for x in installed),'totalRecordedFiles':152,'additionalRecordedFiles':['package.json','package-lock.json','node_modules/.package-lock.json'],'allCompleteBeforeAfterRecordsEqual':True,'original149ManifestHashJoinVerified':True,'threeBinSymlinkTargets':compiler['links'],'actualCompilerEntry':compiler['files']['node_modules/@typescript/old/lib/typescript.js'],'freshHostedPhysicalIdentities':True},
 'toolsCustody':{'count':4,'allCompleteBeforeAfterRecordsEqual':True,'nodeVersion':payloads['execution/logs/node-version.stdout'].decode().strip(),'pythonVersion':payloads['execution/logs/python-version.stdout'].decode().strip(),'gitVersion':payloads['execution/logs/git-version.stdout'].decode().strip(),'npmVersion':payloads['execution/logs/npm-version.stdout'].decode().strip()},
 'resources':{'checkpoints':52,'phaseElapsedSeconds':receipt['elapsedSeconds'],'wholePhaseSecondsLimit':600,'maxSampledControllerAndFamilyRSSBytes':127279104,'sampledRSSLimitBytes':536870912,'maxObservedAccountedAllocationBytes':39804928,'newAccountedAllocationLimitBytes':134217728,'receiptReserveBytes':8388608,'terminalAllocationPlusReserveBytes':receipt['allocatedBytesBeforeReceipt']+8388608,'allRecordedResidualResourceChecksPass':True,'managedCheckoutAndSetupOutsideExecutionPhaseBudget':True,'peakBetweenSamplesNotClaimed':True,'networkAllowedFieldsAreControllerMetadataNotEvidenceOfOSNetworkDenial':True},
 'closure':{'all13CommandReturncodesZero':True,'all26StreamsWholeHashedAndStable':True,'all13CommandTwoEmptyReturnSamples':True,'lockAcquiredReleasedAndDescriptorClosed':True,'finalOwnedFamilySamples':receipt['finalOwnedFamilySamples'],'knownObservedBirthIdentities':len(receipt['knownProcessIdentities']),'onlyOwnedDescendantsInScope':True,'hostGlobalIdleNotClaimed':True},
 'runAndJobs':{'run':run['id'],'attempt':1,'conclusion':run['conclusion'],'updatedUTC':run['updated_at'],'hostJob':host['id'],'allRequiredOriginalStepsSucceeded':True,'skippedJobs':[x['name'] for x in jobs if x['conclusion']=='skipped']},
 'originalFieldsPreserved':{k:receipt[k] for k in ['status','originalCaseAcceptance','independentAcceptance','nativeAcceptance']},
 'historicalFailuresPreserved':[{'run':49342969908,'status':'FAIL_BEFORE_PRODUCT','reason':'Python 3.12.3 unavailable on the prior Ubuntu 26.04 hosted image','notRerunOrReinterpretedByThisReview':True},{'run':49351001543,'status':'FAIL_BEFORE_PRODUCT','receipt':'026662fa14477355d2bfc2c279e4ade95d98db8b','reason':'Original temporary namespace nonempty before original product commands; actual 10 setup commands returned zero and 0 product commands ran. Leftover name and creator remained unobserved.','notRerunOrReinterpretedByThisReview':True}],
 'notAcceptedByThisReview':['15 unselected original cases','new Node17 suite','sourceHygiene67 suite','hosted audit four or Python five suite','authoring32 on PR106','declared-risk fixture on PR114','current integrated candidate','JSC execution','native Swift compilation or tests','AppIntentsTesting','real Snippet or Shortcuts interaction','real Share Extension or downstream Shortcut output','iPhone or iPad physical execution','signing, archive, export, Apple validation, TestFlight'],
 'archiveOffload':'ROOT_OWNED_SEPARATE_WORK_NOT_CLAIMED_BY_THIS_REVIEW',
 'mutationScope':{'productSourceChanges':0,'branchChanges':0,'dispatches':0,'artifactDownloads':0,'originalReceiptChanges':0,'createdOnlyReviewerAnalysisAndAdditiveEvidence':True},
 'analysisScript':pin((BASE/'review_evidence.py').read_bytes()),
 'reviewerAnalysisCorrection':'Two initial reviewer-only enumeration attempts required an empty callback parameter list. Three canonical declarations use async t rather than async (); both original forms are now enumerated. The intermediate supposition about synchronous declarations was incorrect. No original fixture, oracle, raw output or acceptance expectation changed.',
}
raw=(json.dumps(report,ensure_ascii=False,indent=2)+'\n').encode()
target=BASE/'ACTUAL-OPENUI-REVIEW.json'
assert not target.exists(),'Do not overwrite an existing review; inspect it first.'
target.write_bytes(raw)
print(json.dumps({'verdict':report['verdict'],'review':str(target),**pin(raw),'sourceTree':receipt['sourceTree'],'reconstructedTrees':tree_count,'reportedTests':4,'reportedPass':4,'reportedFail':0,'allStreamsVerified':26,'compilerFiles':152,'reviewer':report['reviewer']['agent']}))
