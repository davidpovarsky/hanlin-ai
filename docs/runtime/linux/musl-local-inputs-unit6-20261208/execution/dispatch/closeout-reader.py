"""Retain the completed UNIT6 records; no source collector or network execution."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess

WORK = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
PREFIX = WORK / 'docs/runtime/linux/musl-local-inputs-unit6-20261208'
CAPTURE = Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-ff770f81-r1')
OUTER = Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-unit6-dispatch-ff770f81')
AUTH = Path('/Users/m1/builds/hanlin-linux-musl-unit6-root-review-ff770f81/authorization.json')
HEAD = '8d0ae363524dfd3f16233b7bad224a4143b963a6'
SOURCE_COMMIT = 'ddd6dfb96decb3b269483d4ade591c63ae7186dd'
SOURCE = '6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'
SPEC = '44ef15c95cc84c0838e826d0b79d42b9833fc5e7bf24fe92d40a50acc3442da6'
PLAN = 'c366fc9b7d72ac88b8a496b6190a13ffed9c9241553066d99e7e36a660ebb3d1'
REVIEW = '9fea47dde542b3e277afba9cbd9bfcfe41de3712dd3e163f97feaa80a4188b5e'
SUMMARY = 'd7b4f081e87123a3f8d23815a8dfd1bb90b84f94bdf2e803f718a822a58c7068'
UNIT = 'UNIT6_MUSL_ORIGINAL_LOCAL_INPUTS'


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def git(*args, data=None):
    return subprocess.run(['git', '-C', str(WORK), *args], input=data,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          timeout=12, check=True).stdout


def identity(path):
    assert path.is_file() and not path.is_symlink(), str(path)
    assert path.stat().st_size <= 2 * 1024 * 1024, str(path)
    b = path.read_bytes()
    return {'bytes': len(b), 'sha256': hashlib.sha256(b).hexdigest()}


def write_json(path, value):
    with path.open('x', encoding='utf-8') as f:
        json.dump(value, f, indent=2, sort_keys=True)
        f.write('\n')


def copy_text(src, dst):
    b = src.read_bytes()
    b.decode('utf-8')
    assert b'\0' not in b, str(src)
    dst.parent.mkdir(parents=True, exist_ok=True)
    with dst.open('xb') as f:
        f.write(b)
    assert identity(src) == identity(dst)
    return {'origin': str(src), 'path': str(dst.relative_to(EXECUTION)), **identity(dst)}


os.umask(0o077)
assert git('rev-parse', 'HEAD').decode().strip() == HEAD
assert not git('status', '--porcelain=v1', '--untracked-files=all').strip()
assert identity(PREFIX / 'collect_support.py')['sha256'] == SOURCE
assert identity(PREFIX / 'specification.json')['sha256'] == SPEC
assert identity(PREFIX / 'plan.json')['sha256'] == PLAN
assert identity(PREFIX / 'source-review/closed/musl-unit6-source-review.json')['sha256'] == REVIEW
assert identity(CAPTURE / 'collector.py')['sha256'] == SOURCE
assert identity(CAPTURE / 'specification.json')['sha256'] == SPEC
assert identity(CAPTURE / 'summary.json') == {'bytes': 14713, 'sha256': SUMMARY}
assert identity(CAPTURE / 'manifest.json')['sha256'] == 'd060ec82afa71c60220f39a4e0829a13872c51832551809de754df1dcfe644f2'
assert identity(OUTER / 'sentinel-job.json')['sha256'] == '5a3daafd5182363ad9e058c5f93c9a8b8be916083502c9096accabfca0d0a711'
assert identity(OUTER / 'dispatch.py')['sha256'] == 'bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
assert identity(AUTH)['sha256'] == '74e28593cb5910400cb075eec4c22c0e173100c3c01a959fb24cf7e68be9f818'
assert identity(OUTER / 'cleanup.json')['sha256'] == '9c15fccbb80ef7308356eaea3e1fd896dbf04c020b73b07cb4afa00e2934cf18'

summary = json.loads((CAPTURE / 'summary.json').read_bytes())
spec = json.loads((PREFIX / 'specification.json').read_bytes())
dispatch = json.loads((OUTER / 'dispatch-result.json').read_bytes())
terminal = json.loads((OUTER / 'sentinel-job.json').read_bytes())
cleanup = json.loads((OUTER / 'cleanup.json').read_bytes())
stdout_rows = [json.loads(line) for line in (OUTER / 'collector.stdout').read_text().splitlines()]
assert len(stdout_rows) == 15
assert stdout_rows[-1]['event'] == 'campaign_closed'
assert stdout_rows[-1]['summarySHA256'] == SUMMARY
for key in ('aggregateDecodedBytes', 'aggregateResponseBytes', 'authenticatedInputs',
            'failure', 'requestsStarted', 'status'):
    assert stdout_rows[-1][key] == summary[key]
assert terminal['job']['id'] == 'job_ffcde5e40ae1'
assert terminal['job']['status'] == 'succeeded' and terminal['job']['exit_code'] == 0
assert terminal['job']['timeout_s'] == 640
assert json.loads(terminal['job']['output']) == dispatch
assert dispatch['exitCode'] == 0 and dispatch['ownedLeaderExited']
assert dispatch['sourceUnchangedAfter'] and dispatch['specUnchangedAfter']
assert dispatch['expectedCommit'] == summary['controllerCommit'] == HEAD
assert dispatch['actions'] == [] and dispatch['pid'] == 10108
assert dispatch['retryCount'] == 0 and dispatch['outerProcessDeadlineSeconds'] == 600
for name in ('collector.stdout', 'collector.stderr'):
    assert identity(OUTER / name) == dispatch[name]
assert cleanup['expectedOwnedPID'] == 10108 and cleanup['identityDisposition'] == 'ABSENT_AT_OBSERVATION'
assert cleanup['signalsSent'] == 0 and cleanup['temporaryDirectoryEntries'] == []
assert summary['status'] == 'ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED'
assert summary['requestsStarted'] == summary['authenticatedInputs'] == len(summary['inputs']) == 14
assert summary['failure'] is None and summary['inputsNotStarted'] == []
assert summary['automaticRetries'] == summary['alternateRequests'] == summary['sourceArchivesFetched'] == 0
for flag in ('sourcePatchesApplied', 'sourceShellEvaluated', 'securityBehaviorOrReproducerExecuted',
             'G0Approved', 'productAcceptance', 'distributionAllowed', 'legalClearance', 'securityClearance'):
    assert summary[flag] is False
assert len(spec['inputs']) == 14
assert len({row['filename'] for row in summary['inputs']}) == 14
for index, (expected, actual, logged) in enumerate(zip(spec['inputs'], summary['inputs'], stdout_rows), 1):
    assert expected['filename'] == actual['filename'] == logged['filename']
    assert expected['path'] == actual['expectedPath']
    assert expected['expectedSHA512FromExactRecipe'] == actual['expectedRecipeSHA512'] == actual['decodedSHA512']
    assert actual['expectedAportsCommit'] == '68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac'
    assert actual['requestNumber'] == logged['requestsCompleted'] == index
    assert actual['httpStatus'] == 200
    assert actual['status'] == logged['status'] == 'AUTHENTICATED_EXACT_RECIPE_SUPPORT_CONTENT'
    assert logged['event'] == 'support_file_closed'
    assert identity(CAPTURE / actual['decodedSourcePath']) == {'bytes': actual['decodedBytes'], 'sha256': actual['decodedSHA256']}
assert sum(row['decodedBytes'] for row in summary['inputs']) == summary['aggregateDecodedBytes'] == 54403
assert sum((CAPTURE / row['requestDirectory'] / 'response.body').stat().st_size for row in summary['inputs']) == summary['aggregateResponseBytes'] == 78989

# Verify the existing original capture manifest, without invoking its collector.
capture_manifest = json.loads((CAPTURE / 'manifest.json').read_bytes())
assert len(capture_manifest['files']) == 74
expected_paths = []
for row in capture_manifest['files']:
    rel = Path(row['path'])
    assert not rel.is_absolute() and '..' not in rel.parts
    expected_paths.append(row['path'])
    assert identity(CAPTURE / rel) == {k: row[k] for k in ('bytes', 'sha256')}
assert len(set(expected_paths)) == 74
actual_paths = sorted(str(p.relative_to(CAPTURE)) for p in CAPTURE.rglob('*') if p.is_file())
assert actual_paths == sorted(expected_paths + ['manifest.json'])

prior_delta_path = WORK / 'docs/runtime/linux/musl-source-unit5-20261208/execution/ledger-delta.json'
assert identity(prior_delta_path)['sha256'] == '0e5eec608a0860d43cbcf68f081070ed5408082999350c67683f75f1d3040b1f'
prior_delta = json.loads(prior_delta_path.read_bytes())
prior_rows = {(r['filename'], r['declaredSHA512']) for r in prior_delta['remainingLocalMuslRecipeInputs']}
actual_rows = {(r['filename'], r['decodedSHA512']) for r in summary['inputs']}
assert len(prior_rows) == len(actual_rows) == 14 and prior_rows == actual_rows
assert prior_delta['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter'] == 78
assert prior_delta['literalChecksumRowAccountingOnly']['withoutReferencedCustodyAfter'] == 188

EXECUTION = PREFIX / 'execution'
assert not EXECUTION.exists()
assert not (CAPTURE / 'custody-manifest.json').exists()
assert not (CAPTURE / '.storage-pin').exists()
assert not (OUTER / 'root-authorization.json').exists()
assert not (OUTER / 'closeout-reader.py').exists()
(CAPTURE / '.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da UNIT6 closed original musl local input custody; root owns replication/publication\n')
(OUTER / 'root-authorization.json').write_bytes(AUTH.read_bytes())
(OUTER / 'closeout-reader.py').write_bytes(Path(__file__).read_bytes())

files = []
for label, root in [('capture', CAPTURE), ('dispatch', OUTER)]:
    assert root.is_dir() and not root.is_symlink()
    for path in sorted(root.rglob('*')):
        assert not path.is_symlink(), str(path)
        if path.is_file():
            info = identity(path)
            files.append({'origin': str(path), 'path': label + '/' + str(path.relative_to(root)),
                          **info, 'allocatedBytes': path.stat().st_blocks * 512})
custody = {
    'schema': 1, 'unit': UNIT, 'closedUTC': utc(), 'executedControllerCommit': HEAD,
    'manifestExcludesItself': True, 'fileCount': len(files),
    'logicalBytes': sum(row['bytes'] for row in files),
    'allocatedBytes': sum(row['allocatedBytes'] for row in files), 'files': files,
    'custodyReadScope': 'SHA256 of retained inert text records; no API, signature, source execution or archive parsing.',
    'permissionsWillBeReadOnly': True, 'productAcceptance': False, 'distributionAllowed': False,
    'rootOwnsReplicationAndPublication': True,
}
write_json(CAPTURE / 'custody-manifest.json', custody)

EXECUTION.mkdir()
copied = []
for path in sorted(CAPTURE.rglob('*')):
    if path.is_file() and path.name != '.storage-pin':
        copied.append(copy_text(path, EXECUTION / 'capture' / path.relative_to(CAPTURE)))
for name in ('collector.stderr', 'collector.stdout', 'dispatch-result.json', 'dispatch-start.json',
             'dispatch.py', 'sentinel-job.json', 'cleanup.json', 'root-authorization.json', 'closeout-reader.py'):
    copied.append(copy_text(OUTER / name, EXECUTION / 'dispatch' / name))

for root in (CAPTURE, OUTER):
    for path in sorted(root.rglob('*'), key=lambda p: len(p.parts), reverse=True):
        os.chmod(path, 0o500 if path.is_dir() else 0o400)
    os.chmod(root, 0o500)
assert all(stat.S_IMODE(path.stat().st_mode) == 0o400 for root in (CAPTURE, OUTER) for path in root.rglob('*') if path.is_file())

ledger_rows = [{'filename': row['filename'], 'declaredSHA512': row['expectedRecipeSHA512'],
               'decodedBytes': row['decodedBytes'], 'decodedSHA256': row['decodedSHA256'],
               'gitBlob': row['gitBlob'], 'aportsPath': row['expectedPath'],
               'evidence': 'capture/' + row['decodedSourcePath']} for row in summary['inputs']]
ledger = {
    'schema': 1, 'type': 'fourteen_additive_local_input_custody_rows', 'originPackage': 'musl',
    'aportsCommit': '68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac',
    'recipeSHA256': '51df115a8622098ea4123f83bed5738ca62254e149acedb8f1a1095599ccdc06',
    'originalSourceLedger': prior_delta['originalSourceLedger'],
    'precedingAdditiveDelta': {'gitCommit': '43b7d71862120b3a7bfcb1f510f710a5bca437dd',
                             'path': str(prior_delta_path.relative_to(WORK)), **identity(prior_delta_path)},
    'summary': {'path': 'capture/summary.json', **identity(CAPTURE / 'summary.json')},
    'previousCustody': 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE',
    'currentCustody': 'UNIT6_ORIGINAL_LOCAL_INPUTS_API_AND_RECIPE_SHA512_AUTHENTICATED',
    'rows': ledger_rows, 'newDistinctRows': 14, 'priorUnresolvedRowsMatchedExactly': True,
    'literalChecksumRowAccountingOnly': {'total': 266, 'originalFrozenWithReferencedCustody': 76,
        'withReferencedCustodyBefore': 78, 'withReferencedCustodyAfter': 92,
        'withoutReferencedCustodyBefore': 188, 'withoutReferencedCustodyAfter': 174,
        'archiveFilenameHintsWithoutCustodyBefore': 37, 'archiveFilenameHintsWithoutCustodyAfter': 37},
    'muslDeclaredChecksumRowsWithCustody': 15, 'muslDeclaredChecksumRows': 15,
    'remainingDeclaredLocalMuslChecksumRowsWithoutCustody': 0,
    'sourceDeclarationsReparsed': False, 'priorSnapshotModified': False,
    'buildInputCompletenessEstablished': False, 'noticeInventoryComplete': False,
    'productAcceptance': False, 'distributionAllowed': False,
}
write_json(EXECUTION / 'ledger-delta.json', ledger)

closure = {
    'schema': 1, 'status': 'ONE_ORIGINAL_MUSL_FOURTEEN_LOCAL_INPUT_CUSTODY_OPERATION_CLOSED', 'unit': UNIT,
    'jobID': 'job_ffcde5e40ae1', 'reviewedSourceCommit': SOURCE_COMMIT, 'executedControllerCommit': HEAD,
    'collectorSHA256': SOURCE, 'specSHA256': SPEC, 'planSHA256': PLAN, 'sourceAndSpecUnchanged': True,
    'sourceReview': {'path': '../source-review/closed/musl-unit6-source-review.json', 'sha256': REVIEW,
                     'owner': '/root/quality_upstream', 'additionalPublicCopy': False},
    'rootAuthorization': {'path': 'dispatch/root-authorization.json', **identity(AUTH)},
    'summarySHA256': SUMMARY, 'originalCaptureManifest': identity(CAPTURE / 'manifest.json'),
    'originalCaptureFilesVerified': 74, 'requestsStarted': 14, 'authenticatedInputs': 14,
    'decodedTextBytes': 54403, 'rawResponseBytes': 78989,
    'automaticRetries': 0, 'alternateRequests': 0, 'redirectsAllowed': False, 'firstFailure': None,
    'startedUTC': summary['startedAtUTC'], 'finishedUTC': summary['finishedAtUTC'],
    'collectorDurationSeconds': summary['durationSeconds'], 'outerDurationSeconds': dispatch['elapsedSeconds'],
    'sentinelDurationSeconds': terminal['job']['duration_s'],
    'timeBudgetsSeconds': {'collectorWork': 570, 'collectorClosure': 30, 'outerProcess': 600, 'sentinelMargin': 640},
    'timingScope': 'Source-custody elapsed observations only; no runtime performance measurement.',
    'stdoutFormat': 'JSONL: fourteen support_file_closed records and one campaign_closed record',
    'stdoutFinalSummaryIdentityVerified': True,
    'rootReportedSingleJSONParseFailure': {
        'attribution': '/root terminal handoff',
        'scope': 'After terminal was safely retained, a single-JSON read of JSONL failed; no job or operation replay.',
        'originalErrorTraceSupplied': False},
    'cleanup': {'ownedPID': 10108, 'normallyReaped': True, 'laterTargetedPIDAbsent': True,
                'signalsSent': 0, 'temporaryDirectoryEmpty': True, 'observation': 'dispatch/cleanup.json',
                'scope': 'Original normal reap plus one saved targeted PID/start observation; no host-wide claim.'},
    'privateCustodyManifest': {'path': str(CAPTURE / 'custody-manifest.json'), **identity(CAPTURE / 'custody-manifest.json'),
                              'filesExcludingManifestItself': custody['fileCount'],
                              'logicalBytesExcludingManifestItself': custody['logicalBytes'],
                              'allocatedBytesExcludingManifestItself': custody['allocatedBytes']},
    'privateRootsReadOnlyAndPinned': [str(CAPTURE), str(OUTER)],
    'copiedTextEvidence': sorted(copied, key=lambda row: row['path']),
    'sourceHeadersNoticesAndAttribution': 'All fourteen original decoded text files retained byte-for-byte; no transformation or semantic evaluation.',
    'copyrightOrLicenseConclusion': 'No new license, notice-completeness or redistribution clearance is asserted.',
    'rawArchivesPublishedToGit': False, 'rootOwnsReplicationAndPublication': True,
    'sourceShellEvaluated': False, 'sourcePatchesApplied': False, 'securityBehaviorOrReproducerExecuted': False,
    'archiveOperations': 0, 'packageOrNativeExecutions': 0, 'signatureVerifications': 0, 'testsExecuted': 0,
    'G0Approved': False, 'productAcceptance': False, 'distributionAllowed': False,
    'legalClearance': False, 'securityClearance': False, 'completeCorrespondingSource': False,
}
write_json(EXECUTION / 'closure.json', closure)
(EXECUTION / 'README.md').write_text('''# UNIT6: original musl local-input custody result

The one authorized collection completed on 2026-12-08 at 22:56:02–22:56:07 UTC. All 14 exact local inputs from the frozen Alpine musl 1.2.6-r7 recipe were authenticated against the pinned aports commit and original SHA512 declarations. The operation retained 78,989 raw API-response bytes and 54,403 decoded source-text bytes. There was no retry, redirect, alternate URL, archive request, fetched-source execution, patch application or security-behavior test.

Root dispatched the unchanged reviewed collector from clean controller `8d0ae363524dfd3f16233b7bad224a4143b963a6`, job `job_ffcde5e40ae1`. Its source was frozen at `ddd6dfb96decb3b269483d4ade591c63ae7186dd`; the attributed source review remains once in `../source-review`. The exact root authorization, approved original dispatcher, raw stdout/stderr and terminal response are retained here. The stdout is JSONL, with fourteen per-file rows and one final summary row. Root reported an initial single-JSON reading error after safely saving the terminal; no collection or job query was repeated. This closeout binds the existing final JSONL row to the actual summary hash.

The collector took 4.459 seconds, the outer dispatcher 4.724 seconds and Sentinel reported 4.87 seconds. These are source-custody elapsed observations, not runtime benchmarks. The reviewed collector allocated 570 seconds for work and 30 seconds for closeout; the dispatcher had a 600-second process cap, with Sentinel's separately declared 640-second margin. PID 10108 was normally reaped without signals. The single saved later PID/start observation found it absent and the owned temporary directory empty. There is no host-wide cleanup claim.

All fourteen original decoded files, including their existing headers, notices and attribution, are retained byte-for-byte as inert text, together with the original API bodies and authentication records. The original 74-entry capture manifest and the added private custody manifest bind those records. Both private roots are pinned and read-only. This evidence directory contains text only; root owns replication and publication. The closeout reads retained records and custody hashes, without invoking the source collector or any fetched text.

The additive ledger matches exactly the fourteen distinct unresolved local rows from UNIT5. Referenced literal checksum rows increase from 78 to 92 of 266, leaving 174 unrepresented rows; the historical original snapshot stays at 76. The archive-hint gap stays at 37. All fifteen declared musl checksum rows now have referenced custody when combined with the separate UNIT5 archive, but declared-row coverage does not establish all build obligations, selected patch applicability, notice completeness, corresponding-source completeness, legal clearance, security acceptance or distribution permission. All product and distribution gates remain false.
''', encoding='utf-8')

entries = []
for path in sorted(EXECUTION.rglob('*')):
    if path.is_file():
        assert not path.is_symlink()
        assert path.suffix not in ('.gz', '.zip', '.apk', '.bin')
        path.read_bytes().decode('utf-8')
        entries.append({'path': str(path.relative_to(EXECUTION)), **identity(path)})
write_json(EXECUTION / 'manifest.json', {
    'schema': 1, 'unit': UNIT, 'scope': 'All retained result text except this manifest itself.',
    'files': entries, 'fileCount': len(entries), 'totalBytes': sum(row['bytes'] for row in entries),
    'rawSourceBytesPreserved': True, 'productAcceptance': False, 'distributionAllowed': False,
})

assert identity(PREFIX / 'collect_support.py')['sha256'] == SOURCE
assert identity(PREFIX / 'specification.json')['sha256'] == SPEC
assert identity(PREFIX / 'plan.json')['sha256'] == PLAN
paths = sorted(path for path in EXECUTION.rglob('*') if path.is_file())
oids = git('hash-object', '-w', '--stdin-paths',
           data=('\n'.join(str(path) for path in paths) + '\n').encode()).decode().splitlines()
assert len(oids) == len(paths)
git('update-index', '--index-info',
    data=''.join('100644 ' + oid + '\t' + str(path.relative_to(WORK)) + '\n'
                 for path, oid in zip(paths, oids)).encode())
staged = git('diff', '--cached', '--name-only').decode().splitlines()
assert staged == sorted(str(path.relative_to(WORK)) for path in paths)
git('diff', '--cached', '--check', '--', str((EXECUTION / 'README.md').relative_to(WORK)),
    str((EXECUTION / 'closure.json').relative_to(WORK)), str((EXECUTION / 'ledger-delta.json').relative_to(WORK)),
    str((EXECUTION / 'manifest.json').relative_to(WORK)))
git('commit', '-m', 'docs(runtime): retain exact musl local-input custody result')
new_head = git('rev-parse', 'HEAD').decode().strip()
status = git('status', '--porcelain=v1', '--untracked-files=all').decode()
assert not status.strip()
assert git('rev-parse', 'HEAD^').decode().strip() == HEAD
print(json.dumps({'head': new_head, 'parent': HEAD, 'status': status, 'fileCount': len(paths),
    'prefix': str(EXECUTION), 'manifest': identity(EXECUTION / 'manifest.json'),
    'summary': identity(EXECUTION / 'capture/summary.json'), 'closure': identity(EXECUTION / 'closure.json'),
    'custody': identity(EXECUTION / 'capture/custody-manifest.json'), 'cleanup': identity(EXECUTION / 'dispatch/cleanup.json'),
    'ledgerDelta': identity(EXECUTION / 'ledger-delta.json'), 'privateFileCount': custody['fileCount'],
    'privateLogicalBytes': custody['logicalBytes'], 'privateAllocatedBytes': custody['allocatedBytes'],
    'collectorUnchanged': True, 'specUnchanged': True, 'priorDeltaUnchanged': True}, sort_keys=True))
