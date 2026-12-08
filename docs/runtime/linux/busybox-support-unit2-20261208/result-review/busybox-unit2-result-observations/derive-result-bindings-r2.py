from pathlib import Path
import datetime
import hashlib
import json

HERE = Path(__file__).resolve().parent

def load(name):
    outer = json.loads((HERE / name).read_text())
    assert outer['toolResult']['returncode'] == 0
    return json.loads(outer['toolResult']['output'])

def small(record):
    return {k: record[k] for k in ('bytes', 'sha256')}

def save(name, value):
    path = HERE / name
    with path.open('x') as f:
        f.write(json.dumps(value, indent=2, sort_keys=True) + '\n')
    return path

raw = load('raw-summary-manifest.json')
verified = load('all-30-raw-identities-and-custody-corrected.json')
inventory = load('frozen-result-inventory.json')
terminal = load('frozen-terminal-and-result.json')
custody_read = load('frozen-custody-and-source-review.json')
raw_files = {r['name']: r for r in raw['files']}
frozen = {r['name']: r for r in terminal['files'] + custody_read['files']}
summary = raw_files['summary.json']['value']
marker = raw_files['one-campaign-marker.json']['value']
original_manifest = raw_files['manifest.json']
public_manifest = frozen['manifest.json']
custody_manifest = frozen['custody-manifest.json']
closure = frozen['closure.json']['value']
start = frozen['dispatch-start.json']['value']
dispatch = frozen['dispatch-result.json']['value']
cleanup = frozen['cleanup.json']['value']
sentinel = frozen['sentinel-job.json']['value']
job = sentinel['job']

approved = '0c3a0c42bc825216b8e31d8e82030d9dcd9fb2d7'
executed = 'e36af9fa5cba6bcd6560e8eab0341b7a1b30ce05'
result_commit = 'f5d14b95f455c9ce60b30e404dafee34d3447e6c'
source_sha = '3b852f8217528f157f383b3537ca27d2a6a78f9690a264026fe396d81e4204d4'
spec_sha = '600e3e689cf36713afbdfc0e2905e66267a72b61ee3036fb828cdc23c36dffee'
source_review_sha = 'f0bbf5821006beb1d1d75dcb1ea212c9355c358b6c88acf89cd9ea6e19b612fe'
assert terminal['commit'] == custody_read['commit'] == inventory['commit'] == result_commit
assert closure['reviewedSource'] == approved
assert closure['executedController'] == executed
assert summary['controllerCommit'] == marker['controllerCommit'] == dispatch['expectedCommit'] == start['expectedCommit'] == executed
for value in (summary, marker, closure, dispatch, start):
    assert value['collectorSHA256'] == source_sha
    assert value['specSHA256'] == spec_sha
assert all(r['matchesApprovedGitBlob'] for r in raw['sourceFiles'])
assert {r['name']: r['sha256'] for r in raw['sourceFiles']} == {'collector.py': source_sha, 'specification.json': spec_sha}
assert frozen['independent-source-review.json']['sha256'] == source_review_sha
assert dispatch['independentSourceReviewSHA256'] == start['independentSourceReviewSHA256'] == closure['independentSourceReviewSHA256'] == source_review_sha
assert dispatch['sourceUnchangedAfter'] is True and dispatch['specUnchangedAfter'] is True
assert verified['allOriginalPayloadsHashVerified'] and verified['all30APIAndRecipeSHA512BindingsPass'] and verified['sequentialTimestampsVerified']
assert summary['authenticatedInputs'] == summary['requestsStarted'] == len(summary['inputs']) == len(verified['rows']) == 30
assert summary['inputsNotStarted'] == [] and summary['failure'] is None
assert summary['alternateRequests'] == summary['automaticRetries'] == 0
assert summary['aggregateResponseBytes'] == verified['rawResponseBytes'] == 84409
assert summary['aggregateDecodedBytes'] == verified['decodedSourceBytes'] == 53429
assert type(summary['sourceArchivesFetched']) is int and summary['sourceArchivesFetched'] == 0
for key in ('G0Approved', 'distributionAllowed', 'legalClearance', 'productAcceptance', 'securityClearance', 'sourceShellEvaluated', 'redirectsAllowed'):
    assert summary[key] is False

# Compare the existing raw and frozen read results; do not reopen or replay requests.
capture = {r['path']: small(r) for r in original_manifest['value']['files']}
assert len(capture) == 154 and sum(x['bytes'] for x in capture.values()) == 346614
capture['manifest.json'] = small(original_manifest)
assert len(capture) == 155 and sum(x['bytes'] for x in capture.values()) == 373926
declared_public = {r['path']: small(r) for r in public_manifest['value']['entries']}
assert len(declared_public) == len(public_manifest['value']['entries']) == 167
expected_public = {'capture/' + k: v for k, v in capture.items()}
expected_public.update({name: small(record) for name, record in frozen.items() if name != 'manifest.json'})
assert declared_public == expected_public
assert sum(r['bytes'] for r in declared_public.values()) == public_manifest['value']['totalBytes'] == 459395
assert inventory['totalGitFiles'] == 168 and inventory['topLevelCounts']['capture'] == 155

private_capture = dict(capture)
for row in verified['extraPostCaptureOwnershipMetadata']:
    assert row['path'] not in private_capture
    private_capture[row['path']] = small(row)
assert len(private_capture) == 156 and sum(x['bytes'] for x in private_capture.values()) == 374039
private_entries = custody_manifest['value']['files']
assert len(private_entries) == 165
assert {(r['area'], r['path']) for r in private_entries}.__len__() == 165
assert {r['path']: small(r) for r in private_entries if r['area'] == 'capture'} == private_capture
inherited_only = []
dispatch_bindings = []
for row in private_entries:
    if row['area'] != 'dispatch':
        continue
    if row['path'] == '.storage-pin':
        assert row['bytes'] == 88
        inherited_only.append({**row, 'reviewScope': 'Owner-retained custody declaration; these private marker bytes were not independently read.'})
    else:
        assert small(row) == small(frozen[row['path']])
        dispatch_bindings.append(row['path'])
assert len(inherited_only) == 1 and len(dispatch_bindings) == 8
assert sum(r['bytes'] for r in private_entries) == custody_manifest['value']['totalBytes'] == closure['retainedPrivateBytesBeforeCustodyManifest'] == 399642
assert custody_manifest['value']['allocatedBytesBeforeManifest'] == closure['allocatedPrivateBytesBeforeCustodyManifest'] == 868352
assert closure['privateCustodyManifestSHA256'] == custody_manifest['sha256']
assert closure['captureManifestSHA256'] == original_manifest['sha256']
assert closure['summarySHA256'] == raw_files['summary.json']['sha256']

events = [json.loads(line) for line in frozen['collector.stdout']['value'].splitlines()]
assert len(events) == 31
raw_total = decoded_total = 0
for index, (event, row, selected) in enumerate(zip(events[:-1], verified['rows'], summary['inputs']), 1):
    assert event['event'] == 'support_file_closed'
    assert event['filename'] == row['filename'] == selected['filename']
    assert event['requestsCompleted'] == row['number'] == selected['requestNumber'] == index
    assert event['status'] == selected['status'] == 'AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT'
    raw_total += row['responseBytes']
    decoded_total += row['decodedBytes']
    assert event['aggregateResponseBytes'] == raw_total
    assert event['aggregateDecodedBytes'] == decoded_total
assert events[-1] == {'aggregateDecodedBytes': 53429, 'aggregateResponseBytes': 84409, 'authenticatedInputs': 30, 'event': 'campaign_closed', 'failure': None, 'requestsStarted': 30, 'status': summary['status'], 'summarySHA256': raw_files['summary.json']['sha256']}
for name in ('collector.stdout', 'collector.stderr'):
    b = frozen[name]['value'].encode('utf-8')
    assert len(b) == frozen[name]['bytes']
    assert hashlib.sha256(b).hexdigest() == frozen[name]['sha256']
    assert dispatch[name] == small(frozen[name])
assert frozen['collector.stderr']['value'] == ''
assert sentinel['ok'] and job['id'] == closure['jobID'] == 'job_bee1035a6764'
assert job['status'] == 'succeeded' and job['exit_code'] == 0 and job['error'] is None and job['output_truncated'] is False
assert json.loads(job['output']) == dispatch
assert dispatch['exitCode'] == 0 and dispatch['ownedLeaderExited'] and dispatch['retryCount'] == 0 and not dispatch.get('outerTimedOut', False)
assert dispatch['actions'] == [] and dispatch['pid'] == dispatch['pgid'] == 40554
assert cleanup['argv'] == ['/bin/ps', '-p', '40554', '-o', 'pid=,ppid=,lstart=,comm=']
assert cleanup['exitCode'] == 1 and cleanup['stdout'] == cleanup['stderr'] == ''
assert cleanup['signalsSent'] == [] and cleanup['dispatchTempEntries'] == [] and cleanup['dispatcherReapedOwnedLeader'] is True
assert dispatch['argv'] == start['argv'] and dispatch['environment'] == start['environment']
assert set(dispatch['environment']) == {'GIT_CONFIG_GLOBAL', 'GIT_CONFIG_NOSYSTEM', 'GIT_TERMINAL_PROMPT', 'LANG', 'LC_ALL', 'PATH', 'PYTHONDONTWRITEBYTECODE', 'PYTHONNOUSERSITE', 'TMPDIR'}
assert job['timeout_s'] == 640 and marker['limits']['campaign_seconds'] == 600 and marker['limits']['work_seconds'] == 570 and marker['limits']['closeout_reserve_seconds'] == 30
assert dispatch['outerProcessDeadlineSeconds'] == 600 and dispatch['terminationGraceSeconds'] == 10 and dispatch['killGraceSeconds'] == 5
dt = datetime.datetime.fromisoformat
assert dt(job['started_at']) < dt(dispatch['startedUTC']) < dt(summary['startedAtUTC']) < dt(summary['finishedAtUTC']) < dt(dispatch['finishedUTC']) < dt(job['finished_at']) < dt(cleanup['observedUTC'])
assert verified['maximumRequestSeconds'] < marker['limits']['request_seconds']
assert summary['durationSeconds'] < marker['limits']['work_seconds']
assert frozen['retention-observation.json']['value']['actualExecutionRepeated'] is False
assert frozen['retention-observation.json']['value']['rawCaptureChanged'] is False

result = {
    'schema': 1,
    'observedAtUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'scope': 'Derived solely from six already retained read-only observations. No remote requests, collector, test, runtime, signature or source execution.',
    'status': 'ALL_RETAINED_CROSS_BINDINGS_MATCH',
    'reviewedSourceCommit': approved,
    'executedRetentionCommit': executed,
    'resultCommit': result_commit,
    'collectorSHA256': source_sha,
    'specSHA256': spec_sha,
    'sourceReviewSHA256': source_review_sha,
    'requestsIndependentlyBound': 30,
    'rawResponseBytes': raw_total,
    'decodedBytes': decoded_total,
    'collectorEventCount': len(events),
    'collectorEventsMatchEachOrderedRequestAndCumulativeByteCount': True,
    'sentinelOutputStructurallyEqualsRetainedDispatcherResult': True,
    'sourceAndSpecBindingsUnchanged': True,
    'originalCapturePayloadsRehashedByPriorBoundedRead': 154,
    'originalCaptureFilesIncludingManifest': 155,
    'publicManifestEntriesMatchedToPriorReads': 167,
    'publicResultFilesIncludingManifest': 168,
    'publicResultBytesIncludingManifest': 500507,
    'publicGitBlobParityScope': 'Frozen top-level records read directly from Git; all capture entries matched by exact size/SHA to independently read raw originals. This reader did not independently reopen every retained capture Git blob.',
    'privateCustodyEntries': 165,
    'privateCustodyCaptureBindings': 156,
    'privateCustodyDispatchBindings': dispatch_bindings,
    'privateCustodyInheritedOnly': inherited_only,
    'privateLogicalBytesBeforeCustodyManifest': 399642,
    'privateAllocatedBytesBeforeCustodyManifest': {'value': 868352, 'scope': 'Owner-retained measurement, not remeasured by reviewer.'},
    'ownedPID': 40554,
    'ownedLeaderReaped': True,
    'laterOwnedPIDAbsent': True,
    'signalsSent': [],
    'deadlines': {'requestSeconds': 20, 'collectorWorkSeconds': 570, 'collectorCloseoutReserveSeconds': 30, 'collectorCampaignSeconds': 600, 'dispatcherWaitSeconds': 600, 'unusedTerminationGraceSeconds': 10, 'unusedKillGraceSeconds': 5, 'sentinelSupervisorSeconds': 640},
    'durations': {'collectorSeconds': summary['durationSeconds'], 'dispatcherSeconds': dispatch['elapsedSeconds'], 'sentinelSeconds': job['duration_s']},
    'documentationRetentionToolTimeoutClassification': 'After successful actual collection, one per-file Git staging tool call timed out; same bytes were then staged in a batch. No request or collector retry; original raw capture unchanged.',
    'blockingFindings': [],
}
path = save('derived-terminal-manifest-bindings.json', result)
print(json.dumps({'path': str(path), 'bytes': path.stat().st_size, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(), 'status': result['status']}))
