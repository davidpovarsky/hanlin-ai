#!/usr/bin/env python3
"""Bind saved R3 text observations only. No subprocess, network, archive or source imports."""
from pathlib import Path
import datetime
import hashlib
import json

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


def sha(b):
    return hashlib.sha256(b).hexdigest()


def read_observation(n):
    v = json.loads((HERE / n).read_text())['toolResult']
    assert v['returncode'] == 0
    return json.loads(v['output'])


initial = read_observation('frozen-inventory-and-outcome.json')
files = {x['path']: x for x in initial['files']}
assert len(files) == len(initial['files']) == 103
assert sum(x['bytes'] for x in files.values()) == initial['totalBytes'] == 985497
assert files['manifest.json']['sha256'] == '311704dbabb0ae6f574e59bd2824e8c7311d7241432e598d5ebf69f701d01c70'
assert files['outcome.json']['sha256'] == 'ea257ed33edb667b184919607cdceee1a4947c27d3c3a80f1ae099e4a1cc27a0'
outcome = initial['critical']['outcome.json']['value']
texts = {}
for n in ['execution-source-and-cleanup-text.json', 'cache-resolver-generated-state-text.json',
          'original-input-custody-text.json', 'manifests-and-reader-history.json',
          'frozen-retention-mapping.json', 'device-resource-command-text.json',
          'actual-plan-and-inherited-provenance.json']:
    for row in read_observation(n)['files']:
        assert row['path'] not in texts
        raw = row['text'].encode()
        assert len(raw) == row['bytes'] == files[row['path']]['bytes']
        assert sha(raw) == row['sha256'] == files[row['path']]['sha256']
        texts[row['path']] = row['text']


def doc(n):
    return json.loads(texts[n])


manifest = doc('manifest.json')
assert len(manifest['entries']) == len({r['path'] for r in manifest['entries']}) == 102
assert {r['path'] for r in manifest['entries']} == set(files) - {'manifest.json'}
for r in manifest['entries']:
    assert all(r[k] == files[r['path']][k] for k in ['bytes', 'sha256'])
retention = doc('retention-observation.json')
assert retention['selected_file_count'] == len(retention['selected_files']) == 93
assert retention['selected_bytes'] == sum(r['bytes'] for r in retention['selected_files']) == 900849
for r in retention['selected_files']:
    assert all(r[k] == files[r['path']][k] for k in ['bytes', 'sha256'])
    prefix, relative = r['path'].split('/', 1)
    assert prefix in ['inner', 'outer']
    assert r['source_path'] == retention['source_' + prefix] + '/' + relative
for p, digest in retention['root_supplied_terminal_hashes'].items():
    assert files[p]['sha256'] == digest
assert retention['source_checklist_sha256'] == files['pre-run-retention-checklist.json']['sha256']
assert retention['actual_absences'] == outcome['absences'] and len(outcome['absences']) == 21
assert all(x['path'] not in files for x in outcome['absences'])
private = doc('private-custody.json')
assert private['originalSelectedTextFiles'] == 93 and private['originalSelectedTextBytes'] == 900849
assert private['originalWorkspaceDonorOrDeviceMutatedDuringClosure'] is False
assert private['inputBinaryAndOriginalCacheRehashedDuringClosure'] is False
recovery = doc('custody-readers/recovery.json')
transport = doc('custody-readers/transport-metadata.json')
assert recovery['files'] == transport['files'] == 95
assert recovery['compressed_bytes'] == transport['bytes'] == 156661
assert recovery['compressed_sha256'] == transport['sha256']
assert recovery['decoded_bytes'] == transport['decoded_bytes'] == 939163
assert recovery['parts'] == transport['parts'] == 14
assert recovery['result'] == 'EXACT_SAVED_SNAPSHOT_RECOVERED'

review_bytes = (ROOT / 'closed/simulator-0804-r3-source-review.json').read_bytes()
review_sha = sha(review_bytes)
assert review_sha == '416f1be42b50d79c169b9be7a83ff598f4d84e19508a06cdf3e67c0643d0db28'
source_review = json.loads(review_bytes)
spec = doc('inner/receipts/dispatch-plan.json')
source = doc('inner/receipts/source-identity.json')
summary = doc('inner/receipts/summary.json')
outer = doc('outer/dispatch-result.json')
start = doc('outer/dispatch-start.json')
authorization = doc('outer/authorization.json')
terminal = doc('outer/sentinel-job.json')
cleanup = doc('inner/receipts/cleanup.json')
compact = read_observation('compact-recorded-resources-commands-and-preflight.json')
projection = read_observation('resource-schema-and-owned-device-text-projection.json')
preflight = compact['preflight']['projected']
controller = 'ea6c895fca54ada0509859e9acfc695f1d0dde79'
head = 'aee75dca479b48f1f740c422e7271c1ea529002a'
revision = '12384d711b95fce50da5ec43acba78e3be45c0b6'
upstream_manifest = '442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf'
work = '/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r3'
assert source == summary['source'] == outcome['sourceIdentity']
assert source['controller_revision'] == outcome['controllerRevision'] == controller
assert source['observed_head'] == outcome['observedExecutionHEAD'] == head
assert source['full_status_lines'] == ['?? .storage-pin']
assert source['specification_sha256'] == files['inner/receipts/dispatch-plan.json']['sha256'] == source_review['frozenIdentity']['specification']['sha256']
assert len(source['source_files']) == 8
for p, row in source['source_files'].items():
    assert row['sha256'] == source_review['frozenIdentity']['sourceFiles'][p]
assert outer['sourceSHA256After'] == source['source_files']['Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py']['sha256']
assert outer['specSHA256After'] == source['specification_sha256']
assert source_review['limits'] == spec['limits'] == preflight['resourceBudget']
assert source_review['networkScope'] == spec['networkScope'] == summary['network_scope']
assert start['sourceController'] == authorization['sourceController'] == preflight['controllerRevision'] == controller
assert start['sourceHead'] == authorization['sourceHead'] == preflight['sourceHead'] == head
assert start['reviewSHA256'] == authorization['sourceReviewSHA256'] == preflight['reviewSHA256'] == files['outer/independent-source-review.json']['sha256'] == review_sha
assert start['preflightSHA256'] == authorization['preflightSHA256'] == files['outer/preflight.json']['sha256']
assert authorization['approvedOuterSHA256'] == files['outer/approved-outer.py']['sha256'] == files['outer/outer-dispatch.py']['sha256']
assert preflight['workspaceAbsent'] and preflight['capacityPass'] and preflight['rootAuthorizedOneBoundedAttempt']
assert preflight['originalSwiftPMSandboxEnabled'] and preflight['cpuLoadOrJobCountUsedAsGate'] is False
assert summary['workspace'] == spec['workspace'] == preflight['workspace'] == work
assert summary['attempt'] == outcome['attempt'] == spec['attempt'] == 3
assert summary['package_revision'] == outcome['packageRevision'] == spec['packageRevision'] == revision
assert terminal['job']['id'] == outcome['jobID'] == retention['job_id_supplied_by_root'] == 'job_6e32b232e219'
assert terminal['job']['status'] == 'succeeded' and terminal['job']['exit_code'] == 0
assert terminal['job']['error'] is None and terminal['job']['output_truncated'] is False
assert json.loads(terminal['job']['output']) == outer
assert outer['exitCode'] == 1 and outer['outerTimedOut'] is False
assert outer['ownedLeaderReaped'] and outer['ownedPID'] == summary['controller_pid'] == start['ownedPID'] == 22207
assert outer['signalsSent'] == [] and outer['automaticRetry'] is False
assert outer['innerSummarySHA256'] == files['inner/receipts/summary.json']['sha256']
assert outer['stdoutSHA256'] == files['outer/controller.stdout']['sha256']
assert outer['stderrSHA256'] == files['outer/controller.stderr']['sha256']
assert texts['outer/controller.stderr'] == ''
assert summary['status'] == outer['innerOutcome']['status'] == 'FAILED'
assert summary['failed_phase'] == outer['innerOutcome']['failed_phase'] == 'single-owned-simulator-boot'
assert outer['innerOutcome']['executed_test'] is None
assert outcome['classification'] == 'OWNED_SIMULATOR_READINESS_TIMEOUT_BEFORE_XCTEST; CAUSE_NOT_ESTABLISHED'

before = doc('inner/receipts/inputs-before.json')
after = doc('inner/receipts/inputs-after-failure.json')
assert len(before['inputs']) == 30 and before['inputs'] == after['inputs']
assert before['donor_mutation_requested'] is after['donor_mutation_requested'] is False
assert all(r['actual_source_sha256'] == r['sha256'] for r in before['inputs'])
assert len({r['source'] for r in before['inputs']}) == 30
original_targets = {r['target']: r for r in before['inputs']}
for p in ['inner/Package.swift','inner/Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift','inner/Tests/SwiptermSimulatorTests/Resources/README.md',
          'inner/receipts/inherited-candidate-consumed-identity.json','inner/receipts/inherited-closed-assets.json']:
    r = original_targets[work + '/' + p.removeprefix('inner/')]
    assert r['bytes'] == files[p]['bytes'] and r['sha256'] == files[p]['sha256']

commands = {x['recordIdentity']['path']: x for x in compact['commands']}
assert len(commands) == len(compact['commands']) == len(outcome['recordedCommandsWhoseStreamsRebound']) == 18
for listed in outcome['recordedCommandsWhoseStreamsRebound']:
    row = commands[listed['path']]
    assert row['record']['exit'] == listed['exit'] and row['record']['timed_out'] == listed['timed_out']
    for identity in [row['recordIdentity']] + list(row['streamIdentities'].values()):
        assert all(identity[k] == files[identity['path']][k] for k in ['bytes','sha256'])
    for name, identity in row['streamIdentities'].items():
        assert row['record'][name + '_sha256'] == identity['sha256']
layout = doc('inner/receipts/copied-cache-layout.json')
admission = doc('inner/receipts/copied-cache-admission.json')
assert layout['actual_copied_directories'] == layout['validated_source_directories']
assert len(layout['actual_copied_directories']) == 9
assert {'objects/info','refs','refs/heads','refs/tags'} <= set(layout['actual_copied_directories'])
assert layout['regular_files_copied'] == 22 and layout['regular_file_bytes'] == 2935335
assert layout['empty_directories_preserved'] and layout['file_metadata_equivalence_claimed'] is False
assert admission['bare'] and admission['commit'] == revision and admission['original_manifest_sha256'] == upstream_manifest
assert admission['original_git_admission_completed_before_resolver']
assert admission['source_repository_or_prior_failed_workspaces_modified'] is False
resolver = doc('inner/receipts/original-resolver.json')
git_records=[]
for stem in ['copied-cache-bare','copied-cache-commit','copied-cache-manifest']:
    row=commands['inner/receipts/'+stem+'.json']['record']
    assert row['exit']==0 and row['timed_out'] is False and row['seconds']<10
    assert row['command'][:2]==['/usr/bin/git','--git-dir='+layout['target']]
    assert datetime.datetime.fromisoformat(row['finished_at'])<datetime.datetime.fromisoformat(resolver['started_at'])
    git_records.append(row)
assert texts['inner/receipts/copied-cache-bare.stdout.log'].strip()=='true'
assert texts['inner/receipts/copied-cache-commit.stdout.log'].strip()==revision
assert files['inner/receipts/copied-cache-manifest.stdout.log']['sha256']==upstream_manifest
assert resolver == summary['resolver'] == outcome['actualLayers']['originalResolver']
assert resolver['exit']==0 and resolver['timed_out'] is False and resolver['timeout_seconds']==120
assert resolver['command']==['/usr/bin/nice','-n','19']+spec['commands']['resolve']
assert resolver['duration_seconds']==3.543483583
assert '--disable-sandbox' not in resolver['command'] and '/usr/bin/sandbox-exec' not in resolver['command']

consumed=doc('inner/receipts/consumed-before-test.json')
lock=doc('inner/Package.resolved')
state=doc('inner/SourcePackages/workspace-state.json')
donor=doc('inner/receipts/inherited-candidate-consumed-identity.json')
assets=doc('inner/receipts/inherited-closed-assets.json')
assert consumed==summary['consumed_before_test']
assert consumed['resolved']==lock and consumed['lock_authored_by_dispatcher'] is False
assert consumed['lock_sha256']==files['inner/Package.resolved']['sha256']
assert consumed['workspace_state_sha256']==files['inner/SourcePackages/workspace-state.json']['sha256']
assert lock['originHash']==files['inner/Package.swift']['sha256']
assert len(lock['pins'])==1 and lock['pins'][0]['state']['revision']==revision
assert lock['pins'][0]['location']==spec['networkScope']['sourceRepository']
assert consumed['package_revision']==donor['revision']==assets['package_commit']==revision
assert consumed['upstream_manifest_sha256']==donor['consumed_manifest_sha256']==assets['package_manifest_sha256']==upstream_manifest
assert consumed['checkout_origin']==work+'/SourcePackages/repositories/SwiptermKit-6a01125a'
assert consumed['checkout_object_alternates']==[consumed['checkout_origin']+'/objects']
assert state['version']==7 and len(state['object']['dependencies'])==1
assert state['object']['dependencies'][0]['state']['checkoutState']['revision']==revision
assert len(state['object']['artifacts'])==len(consumed['actual_simulator_slices'])==2
published={a['name']:a for a in assets['assets']}
for artifact in state['object']['artifacts']:
    name=artifact['targetName']; archive=name+'.xcframework.zip'
    assert artifact['source']['checksum']==spec['networkScope']['artifactSHA256'][archive]==published[archive]['actual']['sha256']
    assert artifact['source']['url']==published[archive]['download_url']
    actual=next(s for s in consumed['actual_simulator_slices'] if s['target']==name)
    member=name+'.xcframework/ios-arm64-simulator/'+name+'.framework/'+name
    assert actual['path']==artifact['path']+'/ios-arm64-simulator/'+name+'.framework/'+name
    assert all(actual[k]==donor['archive_members'][name][member][k] for k in ['bytes','sha256'])
assert consumed['actual_simulator_slices']==outcome['actualDependencyCustody']['recordedSliceIdentities']
assert files['inner/Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift']['sha256']==source_review['frozenIdentity']['sourceFiles']['Scripts/Runtime/linux-poc/simulator/Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift']

owned=doc('inner/receipts/owned-device.json')
udid=owned['udid']
assert owned==summary['owned_device']==outcome['cleanupCustody']['ownedDevice']
assert udid=='0A12CCBB-B7DB-42F7-9A8E-7A18C38AFDBD'
assert texts['inner/receipts/simulator-create.stdout.log'].strip()==udid
created=doc('inner/receipts/simulator-create.json')
assert created['exit']==0 and created['timed_out'] is False
assert datetime.datetime.fromisoformat(resolver['finished_at'])<=datetime.datetime.fromisoformat(consumed['at'])<=datetime.datetime.fromisoformat(created['started_at'])
states=projection['ownedDeviceStates']
assert len(states)==4 and states[0]['matchingOwnedDevices']==[]
assert [s['matchingOwnedDevices'][0]['device']['state'] for s in states[1:]]==['Shutdown','Booted','Shutdown']
for s in states:
    assert s['onlyOwnedUDIDProjected']==udid
    assert all(s['identity'][k]==files[s['identity']['path']][k] for k in ['bytes','sha256'])
    for match in s['matchingOwnedDevices']:
        assert match['device']['udid']==udid and match['device']['name']==owned['name']
        assert match['runtime']==owned['runtime']
readiness=doc('inner/receipts/simulator-readiness.json')
assert readiness==outcome['actualLayers']['simulatorReadiness']
assert readiness['command']==['/usr/bin/nice','-n','19','/usr/bin/xcrun','simctl','bootstatus',udid,'-b']
assert readiness['timeout_seconds']==120 and readiness['timed_out'] is True and readiness['exit']==-9
assert readiness['duration_seconds']==120.120582875
assert readiness['duration_seconds']>=120 and readiness['duration_seconds']<121
log=projection['readinessLog']
assert log['identity']['sha256']==readiness['stdout_sha256']
assert log['markers']['status']['last'][1]==outcome['observedBootStatusOnly']['lastStatusLine']
assert log['markers']['reason']['last'][1].strip()==outcome['observedBootStatusOnly']['lastReasonLine']
assert log['markers']['migration']['last'][1].strip()==outcome['observedBootStatusOnly']['lastMigrationLine']
assert 'isTerminal=NO' in log['markers']['status']['last'][1]
assert 'isTerminal=YES' not in '\n'.join(log['firstLines']+log['lastLines'])
assert outcome['actualStageDisposition']['originalXCTest']=='NOT_RUN'
assert outcome['actualStageDisposition']['testTargetBuild']=='NOT_RUN'

resource_summary={}
all_owned=set()
for part in compact['resources']:
    label=part['label'];rows=part['samples'];saved_guard=doc('inner/receipts/'+label+'-resource-summary.json')
    assert part['rawIdentity']['sha256']==saved_guard['samples_sha256']==files[part['rawIdentity']['path']]['sha256']
    assert len(rows)==saved_guard['samples']
    assert saved_guard['reason'] is None and saved_guard['thread_closed'] is True
    memory=[r['memoryFreePercent'] for r in rows if r['memoryFreePercent'] is not None]
    assert all(r['memoryCommandExit']==0 for r in rows if r['memoryFreePercent'] is not None)
    for r in rows:
        all_owned.update((p['pid'],p['started']) for p in r['observedIdentities'])
        assert r['groupRSSBytes']<spec['limits']['owned_group_rss_bytes']
        assert r['allocatedWorkspaceBytes']<spec['limits']['workspace_allocated_bytes']
        assert r['freeHostDiskBytes']>spec['limits']['host_free_disk_bytes']
    measured={'samples':len(rows),'max_sampled_owned_group_rss_bytes':max(r['groupRSSBytes'] for r in rows),
        'max_sampled_owned_workspace_allocated_bytes':max(r['allocatedWorkspaceBytes'] for r in rows),
        'min_sampled_host_free_disk_bytes':min(r['freeHostDiskBytes'] for r in rows),
        'memory_observation_count':len(memory),'min_observed_memory_free_percent':min(memory),
        'max_observed_memory_free_percent':max(memory),'guard_reason':None,'guard_thread_closed':True}
    assert all(outcome['resourceObservations'][label][k]==v for k,v in measured.items())
    resource_summary[label]=measured
assert len(all_owned)==5
assert all_owned=={(p['pid'],p['started']) for p in cleanup['observed_owned_identities']}
device_rows=compact['ownedDeviceResources']['samples']
assert len(device_rows)==19 and all(r['udid']==udid for r in device_rows)
assert device_rows[0]['allocated_bytes']==outcome['resourceObservations']['owned_device']['first_sampled_allocated_bytes']==18345984
assert device_rows[-1]['allocated_bytes']==max(r['allocated_bytes'] for r in device_rows)==477257728
assert cleanup==summary['cleanup']==outer['innerOutcome']['cleanup']
assert cleanup['complete'] and cleanup['errors']==[] and cleanup['remaining_matching_identities']==[]
assert cleanup['owned_udid']==udid and cleanup['other_devices_targeted'] is False
assert cleanup['delete_erase_or_restart_requested'] is False and cleanup['final_owned_device_state']=='Shutdown'
shutdown=doc('inner/receipts/cleanup-owned-device-shutdown.json')
assert shutdown['command']==['/usr/bin/xcrun','simctl','shutdown',udid]
assert shutdown['exit']==0 and shutdown['timed_out'] is False
storage=texts['inner/receipts/cleanup-owned-device-storage.stdout.log'].strip().split(maxsplit=1)
assert int(storage[0])*1024==cleanup['final_owned_device_allocated_bytes']==474611712
assert storage[1]==owned['path']
assert cleanup['final_owned_device_allocated_bytes']<spec['limits']['simulator_allocated_bytes']
assert outer['elapsedSeconds']<start['waitSeconds']==650
assert terminal['job']['timeout_s']==700
notification=doc('outer/notification-check-error.json')
assert notification['toolResult']['isError'] is True
assert any('-32603: Internal error' in item.get('text', '') and 'sentinelx.notifications_check' in item.get('text', '') for item in notification['toolResult']['content'])
assert outcome['notificationTransportFailure']['record']['sha256']==files['outer/notification-check-error.json']['sha256']
assert outcome['currentCandidateSimulatorAccepted'] is False
for key in ['G0Accepted','G1Accepted','distributionAllowed','physicalDeviceAccepted','productAccepted','securityClearance']:
    assert outcome[key] is False
assert outcome['rootCauseDiagnosis'].startswith('NOT_ESTABLISHED_AT_OUTCOME_FREEZE')

derived={
 'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'FROZEN_R3_FIRST_READINESS_FAILURE_RECORD_BINDINGS_CONSISTENT',
 'scope':'Saved text and sampled-record projections only; original commands and private payloads untouched.',
 'resultCommit':initial['declaredFrozenCommit'],'sourceController':controller,'executionHead':head,
 'sourceSHA256':outer['sourceSHA256After'],'specSHA256':outer['specSHA256After'],'sourceReviewSHA256':review_sha,
 'manifestSHA256':files['manifest.json']['sha256'],'outcomeSHA256':files['outcome.json']['sha256'],
 'retainedFiles':103,'retainedBytes':985497,'manifestPayloads':102,'originalSelectedTextFiles':93,'originalSelectedTextBytes':900849,
 'savedSnapshotTransportFiles':95,'allSelectedAndManifestTextIdentitiesMatch':True,
 'jobID':outcome['jobID'],'wrapperExit':0,'controllerExit':1,'resolverExit':0,'resolverSeconds':3.543483583,
 'readinessExit':-9,'readinessTimedOut':True,'readinessSeconds':120.120582875,'readinessLimitSeconds':120,
 'outerSeconds':outer['elapsedSeconds'],'controllerSeconds':summary['duration_seconds'],'wrapperSeconds':terminal['job']['duration_s'],
 'copiedDirectories':9,'copiedRegularFiles':22,'copiedRegularFileBytes':2935335,'threeOriginalGitChecksExitZeroBeforeResolver':True,
 'originalInputsEqualBeforeAfterFailure':30,'successPathAfterAbsent':True,
 'generatedLock':files['inner/Package.resolved'],'generatedWorkspaceState':files['inner/SourcePackages/workspace-state.json'],
 'generatedStateOriginalPinAndArtifactDeclarationsMatch':True,'actualRecordedSimulatorSlices':consumed['actual_simulator_slices'],
 'binaryHashesReexecutedByReviewer':False,'testTargetBuild':'NOT_RUN','XCTest':'NOT_RUN','runtimeCheckRows':'NOT_RUN',
 'ownedDevice':owned,'deviceStateSequence':['ABSENT_IN_PRECREATE_LIST','Shutdown','Booted','Shutdown'],
 'readinessStatusIsObservationNotCause':True,'resourceObservations':resource_summary,
 'ownedDeviceResourceSamples':19,'maxSampledOwnedDeviceAllocatedBytes':477257728,
 'finalOwnedDeviceAllocatedBytes':474611712,'sampledOwnedPIDStartIdentities':5,'recordedRemainingMatchingIdentities':0,
 'outerControllerReaped':True,'otherDevicesTargeted':False,'hostWideCleanupClaim':False,
 'notificationInternalErrorSeparate':True,'ownerSnapshotAndResourceReaderErrorsPreserved':True,
 'currentSimulatorAccepted':False,'rootCauseEstablished':False,'productOrSecurityOrLicenseOrPhysicalOrDistributionAcceptance':False,
 'reviewerOperations':{'liveGit':0,'liveSimulator':0,'processProbe':0,'jobQuery':0,'request':0,'archive':0,'binaryHash':0,'native':0,'test':0,'sourceImport':0}
}
target=HERE/'derived-r3-result-bindings.json'
with target.open('xb') as f:
    f.write((json.dumps(derived,sort_keys=True,indent=2)+'\n').encode())
print(json.dumps({'path':str(target),'bytes':target.stat().st_size,'sha256':sha(target.read_bytes()),'status':derived['status']}))
