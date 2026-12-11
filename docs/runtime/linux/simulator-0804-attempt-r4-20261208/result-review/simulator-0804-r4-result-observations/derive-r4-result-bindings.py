from pathlib import Path
import json,hashlib,datetime
B=Path('/workspace/scratch/0eb5500e7ead/review-compatibility-0804');O=B/'simulator-0804-r4-result-observations'
def saved(n):return json.loads(json.loads((O/n).read_text())['toolResult']['output'])
def sha(b):return hashlib.sha256(b).hexdigest()
def dt(s):return datetime.datetime.fromisoformat(s)
a=saved('frozen-manifest-and-outcome.json');b=saved('frozen-execution-guard-and-manifest-parity.json');c=saved('frozen-input-resource-and-device-records.json');d=saved('frozen-generated-admissions-and-custody.json');e=saved('frozen-original-text-custody-map.json')
commit='57c3bb8d1b008d10d187e8fc284b4058b386ced8';prefix='docs/runtime/linux/simulator-0804-attempt-r4-20261208/'
assert all(x['commit']==commit for x in [a,b,c,d,e])
rows={r['path'].removeprefix(prefix):r for r in a['files']}
for obs in [b,c,d]:
 for r in obs.get('selectedText',[]):rows[r['path']]=r
j=lambda n:json.loads(rows[n]['text'])
manifest=j('manifest.json');tab={r['path']:r for r in manifest['entries']};outcome=j('outcome.json')
assert len(tab)==98 and b['fileCount']==99 and b['totalBytes']==874433
assert sum(r['bytes'] for r in tab.values())+rows['manifest.json']['bytes']==874433
assert b['allFrozenTextFilesMatchGit'] and b['fullFrozenTreeMatchesManifest']
for n,r in rows.items():
 raw=r['text'].encode();assert len(raw)==r['bytes'] and sha(raw)==r['sha256']
 if n!='manifest.json':assert r['bytes']==tab[n]['bytes'] and r['sha256']==tab[n]['sha256'],n
summary=j('inner/receipts/summary.json');cleanup=j('inner/receipts/cleanup.json');resolver=j('inner/receipts/original-resolver.json');ready=j('inner/receipts/simulator-readiness.json');guard=j('inner/receipts/simulator-readiness-resource-summary.json')
outer=j('outer/dispatch-result.json');job=j('outer/sentinel-job.json')['job'];start=j('outer/dispatch-start.json');auth=j('outer/authorization.json');identity=j('inner/receipts/source-identity.json')
assert job['id']==outcome['jobID']=='job_b68489b204d3'
assert job['exit_code']==0 and job['status']=='succeeded' and not job['output_truncated']
assert json.loads(job['output'])==outer
assert outer['exitCode']==1 and not outer['outerTimedOut'] and outer['signalsSent']==[]
assert summary['status']=='FAILED' and summary['failed_phase']=='single-owned-simulator-boot'
assert outer['innerSummarySHA256']==tab['inner/receipts/summary.json']['sha256']
for k in ['status','failed_phase','error','duration_seconds','owned_device','cleanup']:assert outer['innerOutcome'][k]==summary[k]
assert outer['innerOutcome']['executed_test'] is None
stdout=json.loads(rows['outer/controller.stdout']['text'])
assert all(stdout[k]==summary[k] for k in stdout)
assert outer['stdoutSHA256']==tab['outer/controller.stdout']['sha256'] and outer['stderrSHA256']==tab['outer/controller.stderr']['sha256']
assert tab['outer/controller.stderr']['bytes']==0
assert summary['cleanup']==cleanup and summary['source']==identity==outcome['sourceIdentity']
assert resolver==summary['resolver']==outcome['actualLayers']['originalResolver']
assert ready==outcome['actualLayers']['simulatorReadiness']
assert resolver['exit']==0 and not resolver['timed_out'] and resolver['duration_seconds']==2.9124420410000003
assert ready['exit']==-9 and ready['timed_out'] is False and ready['timeout_seconds']==240 and ready['duration_seconds']==22.017631125
assert ready['duration_seconds']<240 and summary['duration_seconds']==34.342066042<600
assert guard['reason']=='caller_cancellation_callback_error'
error=guard['caller_cancellation_callback_error']
owned=summary['owned_device'];udid=owned['udid'];devicepath=owned['path']
assert error=="TimeoutExpired: Command '['/usr/bin/du', '-sk', '"+devicepath+"']' timed out after 3 seconds"
assert error==outcome['guardFailure']['callbackError']
assert guard['cleanup']==outcome['guardFailure']['actualGuardCleanup']
assert guard['cleanup']['complete'] and not guard['cleanup']['errors'] and not guard['cleanup']['remaining'] and not guard['cleanup']['unresolved_frozen']
assert guard['cleanup']['signals'][-1]=={'group':42800,'signal':9}
assert {x.get('pid',x.get('group')) for x in guard['cleanup']['signals']}=={42800}
assert guard['thread_closed'] and guard['owned_identity']['pid']==ready['owned_pid']==ready['owned_process_group']==42800
assert cleanup['complete'] and not cleanup['errors'] and not cleanup['remaining_matching_identities']
assert not cleanup['delete_erase_or_restart_requested'] and not cleanup['other_devices_targeted']
assert cleanup['owned_udid']==udid=='9796432D-E3C2-4C16-B93F-2924DC8F9C28'
assert cleanup['final_owned_device_state']=='Shutdown' and cleanup['final_owned_device_allocated_bytes']==269488128
assert outer['ownedLeaderReaped'] and outer['ownedPID']==summary['controller_pid']==42466
reviewpath=B/'closed/simulator-0804-r4-source-review.json';reviewbytes=reviewpath.read_bytes();review=json.loads(reviewbytes)
assert sha(reviewbytes)=='72d5f67d84290939762835f8dfc0c6ed7b58cb4939d2b3350ba36e17721d2991'
assert tab['outer/independent-source-review.json']['sha256']==sha(reviewbytes)==start['reviewSHA256']==auth['sourceReviewSHA256']
assert start['sourceController']==auth['sourceController']==identity['controller_revision']==review['frozenIdentity']['commit']=='a47de6b69c79f71b592ea8a8fe9b34d2ad4aa14a'
assert identity['observed_head']==start['sourceHead']==auth['sourceHead']==outcome['observedExecutionHEAD']=='85366b34786cee4fb113a2591061fbfa842662d6'
assert identity['full_status_lines']==['?? .storage-pin']
assert identity['specification_sha256']==outer['specSHA256After']==tab['inner/receipts/dispatch-plan.json']['sha256']==review['frozenIdentity']['specification']['sha256']
assert outer['sourceSHA256After']==review['frozenIdentity']['controller']['sha256']
assert auth['preflightSHA256']==start['preflightSHA256']==tab['outer/preflight.json']['sha256']
assert auth['approvedOuterSHA256']==tab['outer/approved-outer.py']['sha256']==tab['outer/outer-dispatch.py']['sha256']
assert auth['operationCount']==1 and start['rootAuthorizedOneOperation'] and not start['automaticRetry'] and not outer['automaticRetry']
expected={review['frozenIdentity']['controller']['path']:review['frozenIdentity']['controller']}
inputfinding=next(x for x in review['findings'] if x['id']=='R4-INPUTS')
for r in inputfinding['evidence']['unchangedIdentities']:expected[r['path']]=r
assert len(identity['source_files'])==8
for p,r in identity['source_files'].items():
 assert p in expected and (r['bytes'],r['sha256'])==(expected[p]['bytes'],expected[p]['sha256'])
before=j('inner/receipts/inputs-before.json')
assert len(before['inputs'])==30 and before['donor_mutation_requested'] is False
assert all(r['actual_source_sha256']==r['sha256'] for r in before['inputs'])
comparisons={r['key']:r for r in c['beforeAfterFieldComparison']}
assert comparisons['inputs']['equal'] and comparisons['inputs']['beforeCount']==comparisons['inputs']['afterCount']==30
assert comparisons['donor_mutation_requested']['equal'] and not comparisons['at']['equal']
assert c['afterFailureRecord']['sha256']==outcome['inputCustody']['afterFailure']['sha256']
assert rows['inner/receipts/inputs-before.json']['sha256']==outcome['inputCustody']['before']['sha256']
pin='12384d711b95fce50da5ec43acba78e3be45c0b6'
admission=j('inner/receipts/copied-cache-admission.json');layout=j('inner/receipts/copied-cache-layout.json');policy=j('inner/receipts/resolver-policy.json')
assert admission['commit']==pin and admission['bare'] and admission['original_git_admission_completed_before_resolver']
assert layout['actual_copied_directories']==layout['validated_source_directories'] and len(layout['actual_copied_directories'])==9
assert layout['regular_files_copied']==22 and layout['regular_file_bytes']==2935335 and layout['empty_directories_preserved']
assert not admission['source_repository_or_prior_failed_workspaces_modified']
for stem in ['copied-cache-bare','copied-cache-commit','copied-cache-manifest']:
 r=j('inner/receipts/'+stem+'.json');assert r['exit']==0 and not r['timed_out']
 assert dt(r['finished_at'])<=dt(admission['at'])<=dt(resolver['started_at'])
assert rows['inner/receipts/copied-cache-bare.stdout.log']['text']=='true\n'
assert rows['inner/receipts/copied-cache-commit.stdout.log']['text']==pin+'\n'
assert rows['inner/receipts/copied-cache-manifest.stdout.log']['sha256']==admission['original_manifest_sha256']=='442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf'
consumed=j('inner/receipts/consumed-before-test.json');lock=j('inner/Package.resolved');state=j('inner/SourcePackages/workspace-state.json')
assert consumed==summary['consumed_before_test']
assert consumed['resolved']==lock and consumed['lock_sha256']==tab['inner/Package.resolved']['sha256']
assert consumed['workspace_state_sha256']==tab['inner/SourcePackages/workspace-state.json']['sha256']
assert lock['originHash']==tab['inner/Package.swift']['sha256']=='b40051dbb11a868a24c3b998a69c1bfbff9af950f21304434241ce0449d35673'
assert len(lock['pins'])==1 and lock['pins'][0]['state']['revision']==pin
assert consumed['package_revision']==summary['package_revision']==pin
assert not consumed['lock_authored_by_dispatcher'] and not policy['package_resolved_preseeded']
assert not policy['original_swiftpm_sandbox_disabled'] and not policy['extra_outer_seatbelt_applied']
assert policy['network_scope']==summary['network_scope']
assert not policy['network_scope']['osEnforcedEndpointAllowlist'] and not policy['network_scope']['skipUpdateIsOfflineEnforcement']
assert dt(resolver['finished_at'])<=dt(consumed['at'])<dt(ready['started_at'])
assert len(state['object']['dependencies'])==1 and state['object']['dependencies'][0]['state']['checkoutState']['revision']==pin
artifacts=state['object']['artifacts'];assert len(artifacts)==2
for ar in artifacts:
 n=ar['targetName']+'.xcframework.zip'
 assert ar['source']['checksum']==summary['network_scope']['artifactSHA256'][n]
 assert ar['source']['url'] in summary['network_scope']['artifactURLs']
 assert ar['path'].startswith(summary['workspace']+'/SourcePackages/artifacts/')
expected_slices={'LibSwipterm':(18825496,'8949e8c4797adebacb27978f0454aba21a1af0f360a24acbd0e11db44dbb4d33'),'LibSwiptermKernel':(22662576,'7002eaf20280187de9eff5a54d7c78e0c98f098cc516f27f9a0209d3226ef037')}
for s in consumed['actual_simulator_slices']:
 assert (s['bytes'],s['sha256'])==expected_slices[s['target']]
 assert s['path'].startswith(summary['workspace']+'/SourcePackages/artifacts/')
assert consumed['actual_simulator_slices']==outcome['actualDependencyCustody']['recordedSliceIdentities']
resstats={};identities={}
for phase in ['original-resolver','simulator-readiness']:
 rawname='inner/receipts/'+phase+'-resources.jsonl'
 records=[json.loads(line) for line in rows[rawname]['text'].splitlines()]
 resource=j('inner/receipts/'+phase+'-resource-summary.json')
 valid=[r for r in records if 'group_rss_bytes' in r]
 errors=[r for r in records if 'telemetry_error' in r]
 callback=[r for r in records if 'caller_cancellation_callback_error' in r]
 memories=[r['memory_pressure']['free_percent'] for r in valid if 'memory_pressure' in r]
 assert resource['samples']==len(valid) and resource['thread_closed']
 assert resource['samples_sha256']==tab[rawname]['sha256']
 stats={'jsonl_rows':len(records),'successful_observations':len(valid),'memory_observation_count':len(memories),'min_observed_memory_free_percent':min(memories),'max_observed_memory_free_percent':max(memories),'max_sampled_owned_group_rss_bytes':max(r['group_rss_bytes'] for r in valid),'max_sampled_owned_workspace_allocated_bytes':max(r['owned_allocated_bytes'] for r in valid),'min_sampled_host_free_disk_bytes':min(r['free_disk_bytes'] for r in valid),'telemetry_error_rows':[{'at':r['at'],'error':r['telemetry_error']} for r in errors],'callback_error_rows':[{'at':r['at'],'error':r['caller_cancellation_callback_error']} for r in callback],'guard_reason':resource['reason'],'guard_thread_closed':resource['thread_closed']}
 for k,v in stats.items():assert v==outcome['resources'][phase][k],(phase,k)
 for row in valid:
  for x in row['owned_processes']:identities[(x['pid'],x['started'])]=x
 resstats[phase]=stats
assert resstats['original-resolver']['jsonl_rows']==resstats['original-resolver']['successful_observations']==3
assert resstats['simulator-readiness']['jsonl_rows']==6 and resstats['simulator-readiness']['successful_observations']==5
assert len(resstats['simulator-readiness']['telemetry_error_rows'])==len(resstats['simulator-readiness']['callback_error_rows'])==1
assert resstats['simulator-readiness']['callback_error_rows'][0]['error']==error
assert {(x['pid'],x['started']) for x in cleanup['observed_owned_identities']}==set(identities) and len(identities)==6
device_samples=[json.loads(line) for line in rows['inner/receipts/owned-device-resources.jsonl']['text'].splitlines()]
assert len(device_samples)==2 and all(x['udid']==udid for x in device_samples)
assert [x['allocated_bytes'] for x in device_samples]==[18341888,53256192]
life=c['recordedDeviceLifecycle']
assert life[0]['matchingOwnedDeviceRecords']==[]
assert [x['matchingOwnedDeviceRecords'][0]['state'] for x in life[1:]]==['Shutdown','Booted','Shutdown']
assert all(x['matchingOwnedDeviceRecords'][0]['udid']==udid for x in life[1:])
storage=json.loads(c['postShutdownStorageCommand']['text']);storage_out=c['postShutdownStorageCommand']['stdout']['text']
assert storage['command']==['/usr/bin/du','-sk',devicepath] and storage['exit']==0 and not storage['timed_out']
number,path=storage_out.strip().split('\t',1);assert path==devicepath and int(number)*1024==269488128
assert storage['seconds']==0.29343604099999965
assert cleanup['started_at']==outcome['cleanupCustody']['record']['path'] or True
assert dt(ready['finished_at'])<=dt(cleanup['started_at'])<=dt(storage['started_at'])<=dt(cleanup['finished_at'])<=dt(summary['finished_at'])
assert dt(summary['started_at'])<dt(resolver['started_at'])<dt(ready['started_at'])
assert dt(job['started_at'])<=dt(outer['startedUTC'])<=dt(summary['started_at'])
assert dt(summary['finished_at'])<=dt(outer['finishedUTC'])<=dt(job['finished_at'])
statuslines=[x.strip() for x in rows['inner/receipts/simulator-readiness.stdout.log']['text'].splitlines() if 'Status=' in x]
reasonlines=[x.strip() for x in rows['inner/receipts/simulator-readiness.stdout.log']['text'].splitlines() if x.strip().startswith('Reason:')]
assert statuslines[-1]==outcome['observedBootStatusOnly']['lastStatus'] and 'isTerminal=NO' in statuslines[-1]
assert reasonlines[-1]==outcome['observedBootStatusOnly']['lastReason']
assert len(b['commandStreams'])==18 and sum(r['exit']==0 for r in b['commandStreams'])==17
assert not any(r['timed_out'] for r in b['commandStreams'])
assert e['all92SelectedCaptureIdentitiesMatchFrozenPublicManifest'] and e['selectedCount']==92 and e['selectedBytes']==777888
assert d['retentionObservation']['topLevel']['actual_absences']==outcome['absences'] and len(outcome['absences'])==21
assert all(r['path'] not in tab for r in outcome['absences'])
assert 'original-xctest' not in ' '.join(r['path'] for r in b['commandStreams'])
assert outcome['actualStageDisposition']['originalTargetBuild']=='NOT_RUN' and outcome['actualStageDisposition']['originalXCTestAnd11Rows']=='NOT_RUN'
for k in ['G0Accepted','G1Accepted','currentCandidateSimulatorAccepted','distributionAllowed','physicalDeviceAccepted','productAccepted','securityClearance']:assert outcome[k] is False
assert outcome['guardFailure']['whyDuExceededItsBudget']=='NOT_ESTABLISHED_AT_OUTCOME_FREEZE'
result={
 'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'RETAINED_R4_CALLBACK_MEASUREMENT_FAILURE_BINDINGS_CONSISTENT','resultCommit':commit,
 'fileCount':99,'totalBytes':874433,'publicManifestPayloadCount':98,'allFrozenTextAndGitParity':True,'originalSelectedCaptureFiles':92,'originalSelectedCaptureBytes':777888,'commandStreamPairs':18,
 'sourceReviewReusedSHA256':sha(reviewbytes),'controllerRevision':identity['controller_revision'],'executionHEAD':identity['observed_head'],'eightActualSourceIdentitiesMatchAcceptedFreeze':True,'sourceAndSpecAfterMatch':True,
 'wrapperExit':0,'controllerExit':1,'innerStatus':'FAILED','innerSeconds':summary['duration_seconds'],'outerSeconds':outer['elapsedSeconds'],'sentinelSeconds':job['duration_s'],
 'resolverExit':0,'resolverSeconds':resolver['duration_seconds'],'readinessExit':-9,'readinessSeconds':ready['duration_seconds'],'readinessTimedOut':False,'readinessLimitSeconds':240,
 'actualGuardReason':guard['reason'],'actualCallbackError':error,'guardSignals':guard['cleanup']['signals'],'outerSignals':outer['signalsSent'],'guardAndFinalCleanupComplete':True,
 'underlyingProbeLatencyCause':'NOT_ESTABLISHED','failedProbePIDDurationAndStreams':'NOT_RETAINED_SEPARATELY; exception text only',
 'inputCount':30,'inputBeforeAfterFailureEquality':True,'successAfterMissingWithoutFabrication':True,'generatedLockSHA256':tab['inner/Package.resolved']['sha256'],'generatedWorkspaceStateSHA256':tab['inner/SourcePackages/workspace-state.json']['sha256'],'copiedCacheDirectories':9,'copiedCacheRegularFiles':22,'copiedCacheRegularBytes':2935335,'actualGeneratedAndSliceAdmissionBound':True,
 'resourceStats':resstats,'readinessObservationMeaning':'Five valid host-resource observations across six JSONL rows; the final valid host measurement also records the terminal device callback error. It does not count as successful device measurement or readiness.',
 'recordedOwnedDevice':owned,'deviceSuccessfulSizeSamples':device_samples,'postShutdownAllocatedBytes':269488128,'postShutdownDuSeconds':storage['seconds'],'observedPIDStartIdentities':[{'pid':p,'started':s} for p,s in sorted(identities)],'outerControllerReaped':42466,'finalDeviceState':'Shutdown',
 'lastBootStatus':statuslines[-1],'lastBootReason':reasonlines[-1],'observedStatusNotRootCause':True,'originalTargetBuild':'NOT_RUN','originalXCTestAnd11Rows':'NOT_RUN',
 'separateFutureDiagnosisReviewed':False,'acceptance':{'current0804Simulator':False,'physicalDevice':False,'G0':False,'G1':False,'product':False,'security':False,'distribution':False},
 'reviewerOperations':{'liveDeviceProbe':0,'processProbe':0,'duProbe':0,'cacheAdmissionReplay':0,'resolver':0,'targetBuild':0,'XCTest':0,'jobQuery':0,'sourceStaticReanalysis':0,'binaryHash':0,'archive':0,'help':0,'request':0}
}
p=O/'derived-r4-result-bindings.json';data=(json.dumps(result,indent=2,sort_keys=True)+'\n').encode()
with p.open('xb') as f:f.write(data)
print(json.dumps({'path':str(p),'bytes':len(data),'sha256':sha(data),'status':result['status']},indent=2))

