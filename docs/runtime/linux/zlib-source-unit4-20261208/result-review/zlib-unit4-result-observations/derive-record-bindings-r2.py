from pathlib import Path, PurePosixPath
import collections
import datetime
import hashlib
import json
import re

P = Path(__file__).resolve().parent

def read(name):
    outer = json.loads((P / name).read_text())
    assert outer['toolResult']['returncode'] == 0
    return json.loads(outer['toolResult']['output'])

a = read('frozen-outcome-and-custody.json')
b = read('frozen-plan-reference-notice-and-terminal-text.json')
c = read('frozen-text-blob-parity-and-member-records.json')
files = {x['relative']: x for x in a['files']}
for item in b['files']:
    files[item['relative']] = item

def value(name):
    item = files[name]
    return item['value'] if 'value' in item else json.loads(item['text'])

def size_hash(item):
    return {k: item[k] for k in ('bytes', 'sha256')}

commit = '1720a5845275112ebffe46b0b8ee45f06c21373a'
assert a['commit'] == b['commit'] == c['commit'] == commit
receipt = value('capture/receipt.json')
plan = value('capture/frozen-plan.json')
references = value('capture/reference-bindings.json')
marker = value('capture/one-request-marker.json')
review = value('dispatch/root-review.json')
dispatch = value('dispatch/dispatch-result.json')
start = value('dispatch/dispatch-start.json')
closure = value('closure.json')
cleanup = value('dispatch/cleanup.json')
custody = value('capture/custody-manifest.json')
ledger = value('ledger-delta.json')
public = value('manifest.json')
job_wrapper = value('dispatch/sentinel-job.json')
job = job_wrapper['job']

collector_sha = '5c864cc069743013c236289a466452d7e0c1bc855bbf057adfa74faf931a08c5'
plan_sha = 'dd700bfe62745adc7576aa5a69636cb648f645950ce084763d5afabc4870a75f'
executed_commit = '06b49894a03d2e3c9d6c217abd531963bb96a702'
reviewed_commit = 'f9ab15731ffd625e7737b189b7d3df91827077f8'
assert files['capture/frozen-plan.json']['sha256'] == plan_sha
assert files['dispatch/root-review.json']['sha256'] == '8a87f2c3c02c14bd571dd70d3e76988b8a36358d01b811843f87461dc91ffb1d'
assert review['collectorSHA256'] == plan['collectorSHA256'] == dispatch['collectorSHA256'] == start['collectorSHA256'] == closure['collectorSHA256'] == receipt['controllerSHA256'] == collector_sha
assert review['planSHA256'] == receipt['planSHA256'] == dispatch['planSHA256'] == start['planSHA256'] == closure['planSHA256'] == plan_sha
assert receipt['controllerCommit'] == marker['controllerCommit'] == dispatch['expectedCommit'] == start['expectedCommit'] == closure['executedControllerCommit'] == custody['executedControllerCommit'] == executed_commit
assert review['sourceCommit'] == closure['reviewedSourceCommit'] == reviewed_commit
assert dispatch['rootReviewSHA256'] == start['rootReviewSHA256'] == closure['rootReviewSHA256'] == files['dispatch/root-review.json']['sha256']
assert review['sourceDeltaSHA256'] == files['dispatch/source-delta.patch']['sha256']
assert review['referenceBindingsSHA256'] == plan['referenceBindingsSHA256'] == files['capture/reference-bindings.json']['sha256']
assert len(references['documents']) == len(review['exactReferenceDocuments']) == receipt['referenceAuthentication']['referenceDocuments'] == 7
for actual, inherited in zip(references['documents'], review['exactReferenceDocuments']):
    assert {k: v for k, v in actual.items() if k != 'gitBlobID'} == {k: v for k, v in inherited.items() if k != 'gitBlob'}
    assert actual['gitBlobID'] == inherited['gitBlob']
auth = receipt['referenceAuthentication']
assert auth['aportsRevision'] == plan['aportsRevision'] == ledger['aportsCommit'] == 'b2950bb0ed4be3c96c018350a4d1848316bf211c'
assert auth['exactRecipeSHA256'] == plan['aportsRecipeSHA256'] == references['documents'][0]['sha256']
assert auth['recipeGitBlobID'] == references['documents'][0]['gitBlobID']
assert auth['officialRecipeResponseSHA256'] == references['documents'][1]['sha256']
assert auth['literalSubstitution'] == {'pkgver': '1.4', 'resultURL': plan['url']}
assert auth['sourceVersion'] == plan['originalSourceVersion'] == receipt['sourceVersion'] == '1.4'
assert auth['shellEvaluated'] is False and auth['signatureVerificationPerformed'] is False and auth['sourceGitRevisionAsserted'] is False

archive = receipt['qualifiedArchive']
assert archive == closure['archive'] == ledger['archive']
assert archive['filename'] == plan['archiveFilename'] == ledger['declaredFilename'] == 'zlib-1.4.tar.gz'
assert archive['sha512'] == plan['expectedSHA512'] == ledger['declaredSHA512']
assert {k: archive[k] for k in ('bytes', 'sha256', 'sha512')} == receipt['receivedBodyIdentity']
assert archive['bytes'] == 1507140
assert archive['sha256'] == '02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584'
assert plan['expectedArchiveBytes'] is None and plan['expectedArchiveSHA256'] is None
assert receipt['recipeArchiveSHA512Verified'] is True and receipt['gzipStreamCRCAndLengthChecked'] is True
assert receipt['sourceCustodyQualified'] is True and receipt['responseBodyComplete'] is True
assert receipt['requestCount'] == receipt['maximumRequests'] == marker['maximumRequests'] == plan['bounds']['maximumHTTPRequests'] == closure['requestCount'] == 1
assert receipt['url'] == marker['url'] == plan['url'] == 'https://zlib.net/fossils/zlib-1.4.tar.gz'
assert receipt['http']['status'] == closure['HTTPStatus'] == 200
assert dict(receipt['http']['safeHeaders'])['Content-Length'] == str(archive['bytes'])
assert receipt['http']['redirectsFollowed'] == receipt['retries'] == closure['redirects'] == closure['retries'] == closure['alternateURLs'] == 0
assert receipt['sourceGitRevision'] is None and receipt['archiveGlobalPAXCommentObserved'] is None
assert receipt['archiveGitRevisionAsserted'] is False and receipt['noticeInventoryComplete'] is False
assert receipt['signatureVerified'] is False

rows = [json.loads(line) for line in c['memberInventoryText'].splitlines()]
assert len(rows) == receipt['logicalMemberCount'] == closure['logicalMembers'] == 302
assert collections.Counter(row['type'] for row in rows) == {'0': 263, '5': 39}
assert len({row['path'] for row in rows}) == 302
next_offset = 0
for row in rows:
    path = PurePosixPath(row['path'])
    assert not path.is_absolute() and '..' not in path.parts and path.parts[0] == plan['expectedRootDirectory']
    assert type(row['bytes']) is int and row['bytes'] >= 0
    assert row['offset'] == next_offset and row['payloadOffset'] == row['offset'] + 512
    next_offset = row['payloadOffset'] + ((row['bytes'] + 511) // 512) * 512
    if row['type'] == '0':
        assert re.fullmatch('[0-9a-f]{64}', row['sha256'])
    else:
        assert row['bytes'] == 0 and 'sha256' not in row
assert next_offset == 3832832
assert receipt['expandedBytesIncludingHeadersAndPadding'] == closure['expandedBytesIncludingHeaders'] == 3840000
assert 3840000 - next_offset == 7168
assert receipt['physicalTar'] == {'extensionHeaderCount': 0, 'physicalHeaderCountIncludingExtensions': 302}
assert receipt['linksRecordedWithoutFollowing'] == closure['links'] == 0
assert receipt['archiveMembersExtracted'] == closure['archiveMembersExtracted'] == 0
assert len(c['memberInventoryText'].encode()) == receipt['inventoryBytes'] == 60067
by_member = {row['path']: row for row in rows}
public_verified = {item['path']: item for item in c['files']}
assert len(public_verified) == 22 and c['all22TextPayloadsMatchCommittedBlobsAndManifest'] is True
assert receipt['noticeFiles'] == closure['noticeCandidates']
assert len(receipt['noticeFiles']) == 4
for notice in receipt['noticeFiles']:
    member = by_member[notice['archivePath']]
    assert member['type'] == '0' and size_hash(member) == size_hash(notice)
    assert size_hash(public_verified['capture/' + notice['retainedPath']]) == size_hash(notice)
assert sum(item['bytes'] for item in receipt['noticeFiles']) == receipt['noticeBytes'] == closure['noticeBytes'] == 114679
assert 'Copyright' in files['capture/notice-text/0000.txt']['text']
assert 'Info-ZIP license' in files['capture/notice-text/0001.txt']['text']
assert 'zlib 1.4' in files['capture/notice-text/0002.txt']['text']
header = '\n'.join(x['text'] for x in c['noticeHeader']['firstLines'])
assert 'version 1.4, November 4th, 2026' in header and 'Copyright (C) 1995-2026' in header

bounds = plan['bounds']
assert archive['bytes'] < bounds['maximumCompressedBytes']
assert receipt['expandedBytesIncludingHeadersAndPadding'] < bounds['maximumExpandedBytesIncludingAllHeadersAndPadding']
assert receipt['logicalMemberCount'] < bounds['maximumPhysicalHeadersAndLogicalMembersEach']
assert receipt['noticeBytes'] < bounds['maximumNoticeBytes'] and len(receipt['noticeFiles']) < bounds['maximumNoticeFiles']
assert max(x['bytes'] for x in receipt['noticeFiles']) < bounds['maximumNoticeFileBytes']
assert receipt['inventoryBytes'] < bounds['maximumInventoryBytes']
assert receipt['peakStageStorageObservation']['allocatedBytes'] == closure['peakOwnedAllocatedBytes'] == 5550080
assert receipt['peakStageStorageObservation']['allocatedBytes'] < bounds['maximumOwnedStorageBytes']
assert receipt['workElapsedSeconds'] < bounds['workDeadlineSeconds'] == 570
assert bounds['closeoutReserveSeconds'] == 30 and bounds['outerTotalDeadlineSeconds'] == dispatch['outerProcessDeadlineSeconds'] == 600
assert job['timeout_s'] == 640
dt = datetime.datetime.fromisoformat
request_seconds = (dt(receipt['requestFinishedUTC']) - dt(receipt['requestStartedUTC'])).total_seconds()
assert 0 < request_seconds < bounds['requestDeadlineSeconds'] == 120

stdout = json.loads(files['dispatch/collector.stdout']['text'])
assert stdout['receiptIdentity'] == size_hash(files['capture/receipt.json'])
assert {k: v for k, v in stdout.items() if k != 'receiptIdentity'} == receipt
assert files['dispatch/collector.stderr']['text'] == ''
for name in ('collector.stdout', 'collector.stderr'):
    assert dispatch[name] == size_hash(files['dispatch/' + name])
assert dispatch['argv'] == start['argv'] and dispatch['environment'] == start['environment']
assert set(dispatch['environment']) == {'GIT_CONFIG_GLOBAL', 'GIT_CONFIG_NOSYSTEM', 'GIT_TERMINAL_PROMPT', 'LANG', 'LC_ALL', 'PATH', 'PYTHONDONTWRITEBYTECODE', 'PYTHONNOUSERSITE', 'TMPDIR'}
assert dispatch['sourceUnchangedAfter'] and dispatch['planUnchangedAfter']
assert dispatch['exitCode'] == 0 and dispatch['ownedLeaderExited'] and dispatch['retryCount'] == 0 and dispatch['actions'] == []
assert job_wrapper['ok'] and job['id'] == closure['jobID'] == 'job_fd22c7643195'
assert job['exit_code'] == 0 and job['status'] == 'succeeded' and job['error'] is None and job['output_truncated'] is False
assert json.loads(job['output']) == dispatch
assert dispatch['pid'] == dispatch['pgid'] == cleanup['ownedLeaderPID'] == cleanup['ownedPGID'] == 65298
assert cleanup['originalLeaderReaped'] and cleanup['pidAbsentAtObservation'] and cleanup['readOnlyObservationOnly']
assert cleanup['targetedPS'] == {'argv': ['/bin/ps', '-p', '65298', '-o', 'pid=,ppid=,pgid=,lstart='], 'exitCode': 1, 'stderr': '', 'stdout': ''}
assert cleanup['signalsSent'] == cleanup['outerTemporaryEntries'] == cleanup['temporaryNamedTarPaths'] == []
assert dt(job['started_at']) < dt(dispatch['startedUTC']) < dt(receipt['startedUTC']) < dt(receipt['requestStartedUTC']) < dt(receipt['requestFinishedUTC']) < dt(receipt['finishedUTC']) < dt(dispatch['finishedUTC']) < dt(job['finished_at']) < dt(cleanup['observedUTC'])

assert c['publicManifestSHA256'] == files['manifest.json']['sha256']
assert len(public['files']) == len(closure['copiedTextEvidence']) + 3 == 22
for item in closure['copiedTextEvidence']:
    assert size_hash(public_verified[item['path']]) == size_hash(item)
assert c['payloadBytes'] == 246638 and c['totalBytesIncludingManifest'] == 251658
assert len(custody['files']) == custody['fileCount'] == 21
assert sum(item['bytes'] for item in custody['files']) == custody['logicalBytes'] == 1731965
assert sum(item['allocatedBytes'] for item in custody['files']) == custody['allocatedBytes'] == 1781760
not_reopened = []
mapped = []
for item in custody['files']:
    if item['path'] in public_verified:
        assert size_hash(item) == size_hash(public_verified[item['path']])
        mapped.append(item['path'])
    else:
        not_reopened.append(item)
assert len(mapped) == 18
assert {x['path'] for x in not_reopened} == {'capture/.storage-pin', 'dispatch/.storage-pin', 'capture/zlib-1.4.tar.gz'}
assert next(x for x in not_reopened if x['rawArchive'])['sha256'] == archive['sha256']
assert closure['privateCustodyManifest']['sha256'] == files['capture/custody-manifest.json']['sha256']
assert closure['receiptSHA256'] == ledger['receipt']['sha256'] == files['capture/receipt.json']['sha256']
for key in ('G0Approved', 'distributionAllowed', 'legalClearance', 'productAcceptance', 'securityClearance', 'sourceShellEvaluated', 'rawArchivePublishedToGit'):
    assert closure[key] is False
counts = ledger['literalChecksumRowAccountingOnly']
assert counts['total'] == counts['withReferencedCustodyBefore'] + counts['withoutReferencedCustodyBefore'] == counts['withReferencedCustodyAfter'] + counts['withoutReferencedCustodyAfter'] == 266
assert counts['withReferencedCustodyAfter'] == counts['withReferencedCustodyBefore'] + 1 == 77
assert counts['withoutReferencedCustodyAfter'] == counts['withoutReferencedCustodyBefore'] - 1 == 189
assert counts['archiveFilenameHintsWithoutCustodyAfter'] == counts['archiveFilenameHintsWithoutCustodyBefore'] - 1 == 38
assert ledger['priorSnapshotModified'] is False and ledger['sourceDeclarationsReparsed'] is False

result = {
    'schema': 1,
    'observedAtUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'scope': 'Derived only from retained frozen UTF8 evidence records. No compressed archive access or archive-parser/hash rerun; root owns independent archive replication hash. No network, collector, test, signature or native action.',
    'status': 'ALL_RETAINED_UNIT4_RECORD_BINDINGS_CONSISTENT',
    'sourceCommit': reviewed_commit,
    'executedRetentionCommit': executed_commit,
    'resultCommit': commit,
    'collectorSHA256': collector_sha,
    'planSHA256': plan_sha,
    'archiveIdentityScope': 'Consistent owner-produced actual receipt/HTTP/recipe/custody declarations; compressed bytes not reopened by this reviewer.',
    'archive': archive,
    'referenceDocumentsMatchedToPriorRootReview': 7,
    'logicalMemberRecords': 302,
    'regularFileRecords': 263,
    'directoryRecords': 39,
    'recordedRegularFileBytes': 3613567,
    'recordedFinalMemberPaddedEndOffset': 3832832,
    'recordedExpandedBytesIncludingHeadersAndPadding': 3840000,
    'recordedTrailingPaddingBytes': 7168,
    'noticeCandidateRecords': receipt['noticeFiles'],
    'noticeTextAndMemberRecordHashesConsistent': True,
    'noticeInventoryComplete': False,
    'all22PublicTextGitBlobsAndHashesMatchManifest': True,
    'publicFilesIncludingManifest': 23,
    'publicBytesIncludingManifest': 251658,
    'privateManifestEntries': 21,
    'privateTextEntriesMatchedToCommittedCopies': mapped,
    'privateEntriesNotReopenedByReviewer': not_reopened,
    'privateLogicalAndAllocatedBytesScope': 'Arithmetic of retained owner custody declaration only; no live allocated-storage remeasurement.',
    'requestSecondsFromRecordedWallTimes': request_seconds,
    'collectorElapsedSeconds': receipt['elapsedSeconds'],
    'dispatcherElapsedSeconds': dispatch['elapsedSeconds'],
    'sentinelElapsedSeconds': job['duration_s'],
    'deadlineSeconds': {'request': 120, 'work': 570, 'collectorCloseoutReserve': 30, 'dispatcherWait': 600, 'sentinelSupervisor': 640},
    'actualOriginalSourceAndPlanUnchanged': 'Retained dispatcher before/after identities agree with prior root review and immutable plan.',
    'ownedPID': 65298,
    'ownedLeaderReapedAndLaterAbsent': True,
    'signalsSent': [],
    'temporaryNamedTarAndOuterEntriesRemaining': [],
    'ledgerDeltaScope': 'One additive source-custody checksum row; 76 to77 referenced rows,190 to189 without custody. Existing40-origin snapshot and full obligation graph not rebuilt.',
    'blockingFindings': [],
}
out = P / 'derived-record-bindings.json'
with out.open('x') as f:
    f.write(json.dumps(result, indent=2, sort_keys=True) + '\n')
print(json.dumps({'path': str(out), 'bytes': out.stat().st_size, 'sha256': hashlib.sha256(out.read_bytes()).hexdigest(), 'status': result['status']}))
