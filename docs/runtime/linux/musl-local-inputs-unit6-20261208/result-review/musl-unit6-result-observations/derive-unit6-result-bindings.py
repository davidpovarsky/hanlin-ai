#!/usr/bin/env python3
"""Compare saved UNIT6 record identities only; never execute a collector or source."""
from pathlib import Path
import datetime
import hashlib
import json

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


def sha(data):
    return hashlib.sha256(data).hexdigest()


def observed(name):
    wrapper = json.loads((HERE / name).read_text())
    assert wrapper['toolResult']['returncode'] == 0
    return json.loads(wrapper['toolResult']['output'])


inventory = observed('recovered-frozen-inventory.json')
assert inventory['head'] == inventory['commit'] == 'e18bc0373c4f4316cf3165fa585e91613e584f52'
assert inventory['status'] == '' and inventory['allWorkingFilesMatchFrozenGit']
files = {row['path']: row for row in inventory['files']}
assert len(files) == len(inventory['files']) == 89
assert sum(row['bytes'] for row in files.values()) == inventory['totalBytes'] == 396311
saved = {}
for name in ['recovered-summary-cleanup.json', 'recovered-closure.json',
             'public-and-original-manifests.json', 'private-custody-manifest.json',
             'dispatch-terminal-and-marker.json']:
    for row in observed(name)['files']:
        assert row['path'] not in saved
        b = row['text'].encode()
        assert len(b) == row['bytes'] == files[row['path']]['bytes']
        assert sha(b) == row['sha256'] == files[row['path']]['sha256']
        saved[row['path']] = row['text']


def doc(name):
    return json.loads(saved[name])


public = doc('manifest.json')
assert public['fileCount'] == len(public['files']) == 88
assert {x['path'] for x in public['files']} == set(files) - {'manifest.json'}
assert sum(x['bytes'] for x in public['files']) == public['totalBytes'] == 379341
for row in public['files']:
    assert all(row[k] == files[row['path']][k] for k in ['bytes', 'sha256'])

original = doc('capture/manifest.json')
assert len(original['files']) == 74
assert len({row['path'] for row in original['files']}) == 74
for row in original['files']:
    assert all(row[k] == files['capture/' + row['path']][k] for k in ['bytes', 'sha256'])
assert len([x for x in original['files'] if x['path'].startswith('requests/')]) == 70

summary = doc('capture/summary.json')
closure = doc('closure.json')
marker = doc('capture/one-campaign-marker.json')
start = doc('dispatch/dispatch-start.json')
result = doc('dispatch/dispatch-result.json')
terminal = doc('dispatch/sentinel-job.json')
cleanup = doc('dispatch/cleanup.json')
authorization = doc('dispatch/root-authorization.json')
ledger = doc('ledger-delta.json')
private = doc('capture/custody-manifest.json')
source_review_bytes = (ROOT / 'closed/musl-unit6-source-review.json').read_bytes()
assert sha(source_review_bytes) == '9fea47dde542b3e277afba9cbd9bfcfe41de3712dd3e163f97feaa80a4188b5e'
source_review = json.loads(source_review_bytes)
unit5_review_bytes = (ROOT / 'closed/musl-unit5-result-review.json').read_bytes()
assert sha(unit5_review_bytes) == '4ac9d0be57976619cec7ebf9171992a08312071b7871062db7ad94582450306a'
unit5_review = json.loads(unit5_review_bytes)
collector_sha = source_review['frozenIdentity']['collector']['sha256']
spec_sha = source_review['frozenIdentity']['specification']['sha256']
plan_sha = source_review['frozenIdentity']['plan']['sha256']
source_commit = source_review['frozenIdentity']['commit']
executed_commit = '8d0ae363524dfd3f16233b7bad224a4143b963a6'
assert files['capture/collector.py']['sha256'] == collector_sha
assert files['capture/specification.json']['sha256'] == spec_sha
assert closure['reviewedSourceCommit'] == authorization['sourceCommit'] == source_commit
assert summary['controllerCommit'] == marker['controllerCommit'] == executed_commit
assert closure['executedControllerCommit'] == result['expectedCommit'] == start['expectedCommit'] == executed_commit
assert authorization['controllerHead'] == executed_commit
for row in [summary, marker, closure, result, start, authorization]:
    assert row['collectorSHA256'] == collector_sha and row['specSHA256'] == spec_sha
assert closure['planSHA256'] == authorization['planSHA256'] == plan_sha
assert authorization['approvedOuterSHA256'] == files['dispatch/dispatch.py']['sha256']
assert authorization['independentReviewSHA256'] == result['independentSourceReviewSHA256'] == sha(source_review_bytes)
assert start['independentSourceReviewSHA256'] == sha(source_review_bytes)
assert result['sourceUnchangedAfter'] and result['specUnchangedAfter'] and closure['sourceAndSpecUnchanged']
assert start['argv'] == result['argv']
assert result['argv'][-3:] == [executed_commit, '--expected-spec-sha256', spec_sha]
assert result['exitCode'] == terminal['job']['exit_code'] == 0
assert terminal['job']['id'] == closure['jobID'] == 'job_ffcde5e40ae1'
assert terminal['job']['status'] == 'succeeded' and terminal['job']['error'] is None
assert terminal['job']['output_truncated'] is False and json.loads(terminal['job']['output']) == result
assert result['actions'] == start['actions'] == [] and result['retryCount'] == 0
assert result['ownedLeaderExited'] and result['pid'] == result['pgid'] == 10108
for n in ['collector.stdout', 'collector.stderr']:
    assert result[n]['bytes'] == files['dispatch/' + n]['bytes']
    assert result[n]['sha256'] == files['dispatch/' + n]['sha256']
assert saved['dispatch/collector.stderr'] == ''
stdout = [json.loads(line) for line in saved['dispatch/collector.stdout'].splitlines()]
assert len(stdout) == 15 and [x['event'] for x in stdout] == ['support_file_closed'] * 14 + ['campaign_closed']
assert stdout[-1]['summarySHA256'] == files['capture/summary.json']['sha256'] == closure['summarySHA256']
for k in ['aggregateDecodedBytes', 'aggregateResponseBytes', 'authenticatedInputs', 'requestsStarted', 'status', 'failure']:
    assert stdout[-1][k] == summary[k]
assert summary['authenticatedInputs'] == summary['requestsStarted'] == 14
assert summary['failure'] is None and summary['inputsNotStarted'] == []
assert summary['automaticRetries'] == summary['alternateRequests'] == summary['sourceArchivesFetched'] == 0
assert summary['status'] == 'ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED'

request_rows = []
for name in ['request-records-1-5.json', 'request-records-6-10.json', 'request-records-11-14.json']:
    request_rows += observed(name)['rows']
expected = source_review['originalInputBinding']['exactInputBindings']
assert len(expected) == len(request_rows) == len(summary['inputs']) == len(ledger['rows']) == 14
assert len({row['filename'] for row in expected}) == 14
aports = source_review['originalInputBinding']['aportsCommit']
running_raw = running_decoded = 0
last_finished = None
row_bindings = []
for number, (expected_row, captured, s, l) in enumerate(zip(expected, request_rows, summary['inputs'], ledger['rows']), 1):
    assert expected_row['filename'] == captured['filename'] == s['filename'] == l['filename']
    assert captured['requestNumber'] == s['requestNumber'] == number
    texts = captured['texts']
    for v in texts.values():
        assert len(v['text'].encode()) == v['bytes'] == files[v['path']]['bytes']
        assert sha(v['text'].encode()) == v['sha256'] == files[v['path']]['sha256']
    request = json.loads(texts['request.json']['text'])
    response = json.loads(texts['response-receipt.json']['text'])
    auth = json.loads(texts['authenticated-source.json']['text'])
    api = captured['retainedAPIResponseMetadataWithoutContent']
    assert request['number'] == number and request['method'] == 'GET' and request['origin'] == 'musl'
    assert request['url'] == response['responseURL'] == expected_row['url']
    assert request['expectedAportsCommit'] == s['expectedAportsCommit'] == api['ref'] == api['commit_id'] == aports
    assert request['expectedPath'] == expected_row['path'] == s['expectedPath'] == api['file_path'] == l['aportsPath']
    assert request['expectedRecipeSHA512'] == expected_row['expectedSHA512FromExactRecipe'] == s['expectedRecipeSHA512']
    assert auth['decodedSHA512'] == response['decodedSourceSHA512'] == s['decodedSHA512'] == l['declaredSHA512'] == request['expectedRecipeSHA512']
    assert request['authorizationOrCookiesSent'] is False and request['redirectsAllowed'] is False and request['retries'] == 0
    assert request['requestDeadlineSeconds'] == 20
    assert response['httpStatus'] == s['httpStatus'] == 200 and response['error'] is None
    assert response['status'] == s['status'] == stdout[number - 1]['status'] == 'AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT'
    assert response['responseBodyComplete'] and response['responseBodyPath'] == 'response.body'
    decoded_path = 'capture/' + s['decodedSourcePath']
    raw_path = 'capture/' + s['requestDirectory'] + '/response.body'
    assert decoded_path == l['evidence']
    assert files[decoded_path]['bytes'] == api['size'] == auth['decodedBytes'] == response['decodedSourceBytes'] == s['decodedBytes'] == l['decodedBytes']
    assert files[decoded_path]['sha256'] == api['content_sha256'] == auth['decodedSHA256'] == response['decodedSourceSHA256'] == s['decodedSHA256'] == l['decodedSHA256']
    assert files[decoded_path]['gitBlob'] == api['blob_id'] == auth['computedGitBlob'] == response['gitBlob'] == s['gitBlob'] == l['gitBlob']
    assert files[raw_path]['bytes'] == captured['rawResponseBytes'] == response['responseBodyBytes'] == response['responseBytesObserved']
    assert files[raw_path]['sha256'] == captured['rawResponseSHA256'] == response['responseBodySHA256']
    assert api['encoding'] == 'base64' and api['file_name'] == expected_row['filename']
    for key, value in api.items():
        assert auth[key] == value
    for key, value in auth['matchedSafeIdentityHeaders'].items():
        assert response['safeHeaders'][key] == value
    assert auth['originalRecipeSHA512Verified'] is True
    assert int(response['safeHeaders']['content-length']) == response['responseBodyBytes']
    started = datetime.datetime.fromisoformat(request['startedAtUTC'])
    finished = datetime.datetime.fromisoformat(response['finishedAtUTC'])
    assert started <= finished and (last_finished is None or started >= last_finished)
    assert 0 <= response['durationSeconds'] < 20
    last_finished = finished
    assert response['aggregateResponseBytesBefore'] == running_raw
    running_raw += response['responseBodyBytes']
    running_decoded += s['decodedBytes']
    assert response['aggregateResponseBytesAfter'] == running_raw
    assert stdout[number - 1]['filename'] == expected_row['filename']
    assert stdout[number - 1]['requestsCompleted'] == number
    assert stdout[number - 1]['aggregateResponseBytes'] == running_raw
    assert stdout[number - 1]['aggregateDecodedBytes'] == running_decoded
    row_bindings.append({'number':number,'filename':s['filename'],'aportsPath':s['expectedPath'],
        'responseBytes':response['responseBodyBytes'],'decodedBytes':s['decodedBytes'],
        'decodedSHA256':s['decodedSHA256'],'recipeSHA512':s['decodedSHA512'],'gitBlob':s['gitBlob'],
        'httpStatus':200,'durationSeconds':response['durationSeconds'],
        'startedAtUTC':request['startedAtUTC'],'finishedAtUTC':response['finishedAtUTC'],
        'approvedPlanAndRequestAndAPIAndAuthAndSummaryAndLedgerBound':True})
assert running_raw == summary['aggregateResponseBytes'] == closure['rawResponseBytes'] == 78989
assert running_decoded == summary['aggregateDecodedBytes'] == closure['decodedTextBytes'] == 54403
assert marker['limits'] == authorization['resourceLimits'] == source_review['bounds']['specificationLimits']
assert marker['hostFreeBytesAtStart'] > marker['limits']['minimum_host_free_bytes']
assert max(r['responseBytes'] for r in row_bindings) <= marker['limits']['maximum_response_bytes']
assert max(r['decodedBytes'] for r in row_bindings) <= marker['limits']['maximum_decoded_bytes']
assert running_raw < marker['limits']['maximum_aggregate_response_bytes']
assert running_decoded < marker['limits']['maximum_aggregate_decoded_bytes']
assert summary['durationSeconds'] < marker['limits']['work_seconds']
assert result['elapsedSeconds'] < result['outerProcessDeadlineSeconds'] == 600
assert terminal['job']['duration_s'] < terminal['job']['timeout_s'] == 640
assert closure['collectorDurationSeconds'] == summary['durationSeconds']
assert closure['outerDurationSeconds'] == result['elapsedSeconds']
assert closure['sentinelDurationSeconds'] == terminal['job']['duration_s']
assert cleanup['expectedOwnedPID'] == result['pid'] == 10108
assert cleanup['dispatcherReportedNormalReap'] and cleanup['identityDisposition'] == 'ABSENT_AT_OBSERVATION'
assert cleanup['pidPresentAtObservation'] is False and cleanup['signalsSent'] == 0
assert cleanup['exitCode'] == 1 and cleanup['stdout'] == cleanup['stderr'] == ''
assert cleanup['temporaryDirectoryEntries'] == cleanup['dispatcherActions'] == []

assert len(closure['copiedTextEvidence']) == 85
for row in closure['copiedTextEvidence']:
    assert all(row[k] == files[row['path']][k] for k in ['bytes', 'sha256'])
assert private['fileCount'] == len(private['files']) == 87
assert sum(row['bytes'] for row in private['files']) == private['logicalBytes'] == 333717
assert sum(row['allocatedBytes'] for row in private['files']) == private['allocatedBytes'] == 552960
private_only = []
for row in private['files']:
    if row['path'] in files:
        assert all(row[k] == files[row['path']][k] for k in ['bytes', 'sha256'])
    else:
        private_only.append(row)
assert len(private_only) == 3
assert {x['path'] for x in private_only} == {'capture/.storage-pin','dispatch/.storage-pin','dispatch/independent-source-review.json'}
assert next(x for x in private_only if x['path'].endswith('independent-source-review.json'))['sha256'] == sha(source_review_bytes)
assert private['allocatedBytes'] < marker['limits']['maximum_owned_bytes']
assert closure['originalCaptureFilesVerified'] == 74
assert closure['originalCaptureManifest']['sha256'] == files['capture/manifest.json']['sha256']
assert closure['privateCustodyManifest']['sha256'] == files['capture/custody-manifest.json']['sha256']

prior_delta = unit5_review['additiveLedger']
assert ledger['precedingAdditiveDelta']['sha256'] == prior_delta['evidence']['sha256']
assert ledger['originalSourceLedger'] == prior_delta['originalSourceLedger']
assert ledger['aportsCommit'] == aports and ledger['recipeSHA256'] == marker['recipeSHA256']
assert ledger['priorUnresolvedRowsMatchedExactly'] and ledger['priorSnapshotModified'] is False
assert ledger['sourceDeclarationsReparsed'] is False
account = ledger['literalChecksumRowAccountingOnly']
assert account['withReferencedCustodyBefore'] == prior_delta['checksumRowAccounting']['withReferencedCustodyAfter'] == 78
assert account['withoutReferencedCustodyBefore'] == prior_delta['checksumRowAccounting']['withoutReferencedCustodyAfter'] == 188
assert ledger['newDistinctRows'] == len({(x['aportsPath'], x['declaredSHA512']) for x in ledger['rows']}) == 14
assert account['withReferencedCustodyAfter'] == 78 + 14 == 92
assert account['withoutReferencedCustodyAfter'] == 188 - 14 == 174
assert account['withReferencedCustodyAfter'] + account['withoutReferencedCustodyAfter'] == account['total'] == 266
assert account['originalFrozenWithReferencedCustody'] == 76
assert account['archiveFilenameHintsWithoutCustodyAfter'] == account['archiveFilenameHintsWithoutCustodyBefore'] == 37
assert ledger['muslDeclaredChecksumRows'] == ledger['muslDeclaredChecksumRowsWithCustody'] == 15
assert ledger['remainingDeclaredLocalMuslChecksumRowsWithoutCustody'] == 0
for row in [summary, closure]:
    for key in ['G0Approved','distributionAllowed','legalClearance','productAcceptance','securityClearance',
                'securityBehaviorOrReproducerExecuted','sourcePatchesApplied','sourceShellEvaluated']:
        assert row[key] is False
for key in ['completeCorrespondingSource','rawArchivesPublishedToGit']:
    assert closure[key] is False
for key in ['archiveOperations','packageOrNativeExecutions','signatureVerifications','testsExecuted']:
    assert closure[key] == 0

derived = {
 'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'FROZEN_UNIT6_RETAINED_RESULT_BINDINGS_CONSISTENT',
 'scope':'Pure comparisons of saved retained-record fields and inert text identities; no collector, API, payload decoding/evaluation, source patching, archive, process or test operation.',
 'resultCommit':inventory['commit'],'reviewedSourceCommit':source_commit,'executedControllerCommit':executed_commit,
 'frozenTextFiles':89,'frozenTextBytes':396311,'allFrozenGitBlobsMatch':True,
 'publicManifestPayloads':88,'originalCapturePayloads':74,'originalRequestPayloads':70,
 'privateCustodyPayloads':87,'publicMappedPrivatePayloads':84,'privateOnlyReferences':private_only,
 'collectorSHA256':collector_sha,'specSHA256':spec_sha,'planSHA256':plan_sha,
 'summarySHA256':files['capture/summary.json']['sha256'],'closureSHA256':files['closure.json']['sha256'],
 'jobID':terminal['job']['id'],'wrapperExit':terminal['job']['exit_code'],'collectorExit':result['exitCode'],
 'requests':14,'authenticatedInputs':14,'responseBytes':78989,'decodedBytes':54403,
 'stdoutJSONLRecords':15,'noRetryOrAlternateOrRedirect':True,'sequentialRecordedRequestTimes':True,
 'maximumRequestSeconds':max(x['durationSeconds'] for x in row_bindings),
 'maximumResponseBytes':max(x['responseBytes'] for x in row_bindings),
 'maximumDecodedBytes':max(x['decodedBytes'] for x in row_bindings),
 'collectorSeconds':summary['durationSeconds'],'outerSeconds':result['elapsedSeconds'],'sentinelSeconds':terminal['job']['duration_s'],
 'startFreeBytesRecorded':marker['hostFreeBytesAtStart'],'privateAllocatedBytesAtClosure':private['allocatedBytes'],
 'resourceNumbersAreElapsedOrCustodyObservationsNotRuntimeBenchmarks':True,
 'singleOwnedPID':10108,'normalReapAndLaterOneTargetedAbsence':True,'signalsSent':0,'hostWideCleanupClaim':False,
 'additiveChecksumRowAccounting':account,'all14ApprovedLocalRowsBound':True,
 'all15MuslDeclaredChecksumRowsHaveReferencesWithUNIT5Archive':True,
 'completeBuildInputsOrNoticesOrCorrespondingSourceOrLegalClearance':False,
 'rootReportedPostTerminalJSONLReaderFailurePreserved':closure['rootReportedSingleJSONParseFailure'],
 'rowBindings':row_bindings,
 'reviewerOperations':{'requests':0,'collectorExecution':0,'sourceEvaluation':0,'sourcePatchApplication':0,'securityBehavior':0,'signatureVerification':0,'archiveParsing':0,'archiveHashing':0,'native':0,'processProbe':0,'jobQuery':0,'tests':0}
}
target=HERE/'derived-unit6-result-bindings.json'
with target.open('xb') as f:
    f.write((json.dumps(derived,sort_keys=True,indent=2)+'\n').encode())
print(json.dumps({'path':str(target),'bytes':target.stat().st_size,'sha256':sha(target.read_bytes()),'status':derived['status']}))
