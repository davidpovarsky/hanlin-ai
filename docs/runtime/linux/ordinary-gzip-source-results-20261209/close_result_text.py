"""Retain the four already closed source results as text only; no archive read."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import subprocess

WORK = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD = '18d1247b321f3ac3c159250cff1b94dea9b760bc'
SOURCE = '8ed5f6372fe27d7bb2a133411232e8a371f5e5a0'
SOURCE_PREFIX = 'docs/runtime/linux/ordinary-gzip-source-batch-20261208'
PREFIX = 'docs/runtime/linux/ordinary-gzip-source-results-20261209'
DEST = WORK / PREFIX
READ = Path('/Users/m1/builds/hanlin-linux-four-source-results-ff770f81')
OUTER_PREP = Path('/Users/m1/builds/hanlin-linux-four-source-outer-preparation-ff770f81')
PEER_COMMIT = '8cbc3965f77b04e43330cbd4781d49cc621987e7'
PEER_PATH = SOURCE_PREFIX + '/source-review/closed/four-gzip-profile-source-review.json'
PEER_SHA = '11e674c3ff5567f02ec3390a228b3107f05b556f29806a54d9a26259eede6fd8'
NAMES = ['libidn2', 'mpdecimal', 'bzip2', 'ncurses']


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git(*args, data=None):
    return subprocess.run(['git', '--no-optional-locks', '-C', str(WORK), *args],
                          input=data, check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, timeout=15).stdout


def text_bytes(path):
    path = Path(path)
    assert not path.name.endswith(('.tar.gz', '.tgz', '.gz', '.zip', '.bin')), str(path)
    assert path.is_file() and not path.is_symlink()
    before = path.stat()
    assert before.st_size <= 8 * 1024 * 1024
    data = path.read_bytes()
    after = path.stat()
    assert (before.st_ino, before.st_size, before.st_mtime_ns) == (after.st_ino, after.st_size, after.st_mtime_ns)
    assert len(data) == before.st_size and b'\0' not in data
    data.decode('utf-8')
    return data


def identity(path):
    data = text_bytes(path)
    return {'bytes': len(data), 'sha256': sha(data)}


def write_json(path, value):
    with path.open('x') as stream:
        json.dump(value, stream, indent=2, sort_keys=True, allow_nan=False)
        stream.write('\n')


copied = []


def copy_text(source, target, expected=None):
    data = text_bytes(source)
    ident = {'bytes': len(data), 'sha256': sha(data)}
    if expected is not None:
        assert ident == expected
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open('xb') as stream:
        stream.write(data)
    assert identity(target) == ident
    row = {'origin': str(source), 'path': str(target.relative_to(DEST)), **ident}
    copied.append(row)
    return row


os.umask(0o077)
assert git('rev-parse', 'HEAD').decode().strip() == HEAD
assert not git('status', '--porcelain=v1', '--untracked-files=all').strip()
assert git('diff', SOURCE, HEAD, '--', SOURCE_PREFIX) == b''
assert not DEST.exists()
reader_stdout = text_bytes(READ / 'reader.stdout')
assert sha(reader_stdout) == '2356b9764560af9fcc5a789b5f713e4011b31534643dcd79a0a97828603ce551'
analysis = json.loads(reader_stdout)
assert analysis['rootFinalState'] == 'ALL_DONE' and analysis['qualifiedLiteralRows'] == 4
assert analysis['savedOuterIntervalsSerialAndOrdered'] is True
assert [row['profile'] for row in analysis['attempts']] == NAMES
assert all(row['qualified'] for row in analysis['attempts'])
terminal_spec = json.loads(text_bytes(READ / 'root-terminal-spec.json'))
assert identity(READ / 'root-terminal-spec.json')['sha256'] == '5ed33a2bd459a214cfed55f1230731320c8a7ebc41eaa8052098252de2ac987f'
assert identity(READ / 'read_closed_records.py')['sha256'] == '4d93f2b31f8c471f5aa4d97f495993bda95e39aa8da9488afafea8f9d318901d'
reader_execution = json.loads(text_bytes(READ / 'reader-execution.json'))
assert reader_execution['exitCode'] == 0 and reader_execution['stderrBytes'] == 0
batch_bytes = git('show', SOURCE + ':' + SOURCE_PREFIX + '/batch-plan.json')
assert sha(batch_bytes) == 'b6eb4d0fbc614e52240a4d7dcaad2c51884199eec7a1c3fe4215e2a609179750'
batch = json.loads(batch_bytes)
assert [row['profile'] for row in batch['profiles']] == NAMES
peer_bytes = git('show', PEER_COMMIT + ':' + PEER_PATH)
assert len(peer_bytes) == 20034 and sha(peer_bytes) == PEER_SHA
peer_reference = {'gitCommit': PEER_COMMIT, 'path': PEER_PATH, 'bytes': len(peer_bytes),
                  'sha256': PEER_SHA, 'canonicalBundleReusedWithoutRecopy': True}
prior_commit = '2e8158935368738ae91c80e6e504ed0c61aa917c'
prior_path = 'docs/runtime/linux/readline-source-unit7-20261208/execution/ledger-delta.json'
prior_bytes = git('show', prior_commit + ':' + prior_path)
assert sha(prior_bytes) == 'da57744376c892e9cd98a45eaccd503a8209b020f4c7507a6b607bf62853b37d'
prior = json.loads(prior_bytes)
accounting = prior['literalChecksumRowAccountingOnly']
assert accounting['withReferencedCustodyAfter'] == 93 and accounting['withoutReferencedCustodyAfter'] == 173
assert accounting['archiveFilenameHintsWithoutCustodyAfter'] == 36
DEST.mkdir(parents=True)
for name in ('read_closed_records.py', 'root-terminal-spec.json', 'reader.stdout', 'reader.stderr', 'reader-execution.json'):
    copy_text(READ / name, DEST / 'analysis' / name)
copy_text(OUTER_PREP / 'manifest.json', DEST / 'dispatch-preparation-manifest.json',
          {'bytes': 3433, 'sha256': '059913d7a428793a82c0d4fbae3ad3f9ceb3ed4f8a1f5fc7e2ec179257f4b61d'})
copy_text(OUTER_PREP / 'preparation.json', DEST / 'dispatch-preparation.json',
          {'bytes': 31179, 'sha256': 'b637a75b77941c8b8d83de9057a622a0274aade381910f5206ccc594ce967986'})
write_json(DEST / 'source-review-reference.json', peer_reference)
write_json(DEST / 'reader-adaptation.json', {
    'schema': 1, 'originalUNIT7Closure': {'path': 'readline-unit7-close-result.py', 'sha256': '779082305fa3d3588533f8dfae7fdd482ad33fc5317a68dcd0f1ceea0e48927a'},
    'preparedReaderNotInvoked': {'sha256': '3b58946a94ead8c56c39786ce90bdcb67ac17df7432f6b7fe592ae7f3cb89618', 'bytes': 11534},
    'actualReader': {'path': 'analysis/read_closed_records.py', **identity(READ / 'read_closed_records.py')},
    'preExecutionAdaptation': 'Bind the actual root-closeout.json field names, and compare the saved outer interval ordering. The earlier prepared reader was never invoked.',
    'readerInvocations': 1, 'originalCollectorOrOuterReexecutions': 0, 'archivePayloadReads': 0,
    'archiveParses': 0, 'liveProcessOrJobQueries': 0, 'requests': 0, 'tests': 0})
attempts = []
ledger_rows = []
private_files = []
private_archives = []
excluded = []
for index, profile in enumerate(batch['profiles']):
    name = profile['profile']
    result = analysis['attempts'][index]
    spec = terminal_spec['attempts'][index]
    capture = Path(profile['outputDirectory'])
    outer = Path(profile['futureOuterDirectory'])
    receipt_bytes = text_bytes(capture / 'receipt.json')
    receipt = json.loads(receipt_bytes)
    assert {'bytes': len(receipt_bytes), 'sha256': sha(receipt_bytes)} == result['receipt'] == spec['receiptIdentity']
    dispatch = json.loads(text_bytes(outer / 'dispatch-result.json'))
    root_closeout = json.loads(text_bytes(outer / 'root-closeout.json'))
    assert root_closeout == result['savedRootCloseoutObservation']['record']
    assert root_closeout['ownedPID'] == dispatch['pid']
    scope_bytes = git('show', SOURCE + ':' + SOURCE_PREFIX + '/' + name + '/source-scope.json')
    scope = json.loads(scope_bytes)
    declaration = scope['archiveDeclaration']
    archive = receipt['qualifiedArchive']
    assert declaration['filename'] == archive['filename'] and declaration['declaredSHA512'] == archive['sha512']
    assert declaration['custody'] == 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
    assert scope['remainingRecipeInputCount'] == profile['excludedDeclaredInputs']
    excluded.extend({'origin': name, **row} for row in scope['remainingRecipeInputsNotFetched'])
    capture_names = ['reference-bindings.json', 'one-request-marker.json', 'frozen-plan.json', 'receipt.json', 'members.jsonl']
    capture_names += [row['retainedPath'] for row in receipt['noticeFiles']]
    attempt_files = []
    for filename in capture_names:
        assert not Path(filename).is_absolute() and '..' not in Path(filename).parts
        attempt_files.append(copy_text(capture / filename, DEST / name / 'capture' / filename))
    for filename in ('collector.stdout', 'collector.stderr', 'dispatch-start.json', 'dispatch-result.json',
                     'dispatch.py', 'sentinel-job.json', 'source-delta.patch', 'root-closeout.json'):
        attempt_files.append(copy_text(outer / filename, DEST / name / 'dispatch' / filename))
    # The actual peer-review copy is checked, but its canonical bundle is not
    # duplicated into four public result directories.
    peer_copy = identity(outer / 'root-review.json')
    assert peer_copy == {'bytes': 20034, 'sha256': PEER_SHA}
    private_files.extend(attempt_files)
    private_files.append({'origin': str(outer / 'root-review.json'), 'canonicalReference': peer_reference,
                          **peer_copy, 'publicCopyOmittedToPreserveSingleCanonicalReview': True})
    private_archives.append({'profile': name, **archive,
        'identitySource': {'path': name + '/capture/receipt.json', **result['receipt']},
        'bytesHashedByOriginalCollectorOnly': True, 'payloadOpenedHashedParsedOrStatQueriedAtClosure': False,
        'inodeAndMtimeNotReobserved': True, 'futureReplicationOwnedByRoot': True})
    peak = receipt['peakStageStorageObservation']['allocatedBytes']
    assert peak <= 96 * 1024 * 1024
    summary = {'schema': 1, 'profile': name, 'position': index + 1, 'status': 'ORIGINAL_SOURCE_CUSTODY_CLOSED',
        'jobID': result['jobID'], 'executionControllerCommit': HEAD, 'profileSourceCommit': SOURCE,
        'collector': profile['collector'], 'plan': profile['plan'],
        'receipt': {'path': 'capture/receipt.json', **result['receipt']},
        'terminal': {'path': 'dispatch/sentinel-job.json', **result['terminal']},
        'dispatcher': {'path': 'dispatch/dispatch-result.json', **result['dispatch']},
        'sourceReviewCanonicalReference': peer_reference, 'archive': archive,
        'archiveIdentityAtClosureIsDeclaredOriginalReceiptOnly': True,
        'requestCount': receipt['requestCount'], 'httpStatus': receipt['http']['status'],
        'requestStartedUTC': receipt['requestStartedUTC'], 'requestFinishedUTC': receipt['requestFinishedUTC'],
        'retries': 0, 'redirects': 0, 'alternateURLs': 0,
        'outerStartedUTC': dispatch['startedUTC'], 'outerFinishedUTC': dispatch['finishedUTC'],
        'collectorElapsedSeconds': receipt['elapsedSeconds'], 'outerElapsedSeconds': dispatch['elapsedSeconds'],
        'timingScope': 'Source custody observations only; not engine benchmark evidence.',
        'logicalMembers': receipt['logicalMemberCount'], 'physicalTar': receipt['physicalTar'],
        'expandedBytesIncludingHeadersAndPadding': receipt['expandedBytesIncludingHeadersAndPadding'],
        'linksRecordedWithoutFollowing': receipt['linksRecordedWithoutFollowing'], 'archiveMembersExtracted': 0,
        'noticeCandidates': receipt['noticeFiles'], 'noticeCandidateCount': len(receipt['noticeFiles']),
        'noticeBytes': receipt['noticeBytes'], 'noticeInventoryComplete': False,
        'archiveGlobalPAXCommentObserved': receipt['archiveGlobalPAXCommentObserved'],
        'archiveGitRevisionAsserted': False, 'peakOwnedAllocatedBytes': peak,
        'savedRootCloseout': {'path': 'dispatch/root-closeout.json', **spec['rootCloseoutIdentity'], 'record': root_closeout},
        'newProcessOrJobQueryAtClosure': False, 'sourceAndPlanUnchanged': True,
        'sourceVersion': receipt['sourceVersion'], 'installedPackages': scope['installedPackagesInClosedLedger'],
        'remainingRecipeInputsNotCollected': scope['remainingRecipeInputsNotFetched'],
        'remainingRecipeInputCount': scope['remainingRecipeInputCount'],
        'sourceExecutedOrPatchesApplied': False, 'newRequestsOrCollectorExecutions': 0,
        'G0Approved': False, 'productAcceptance': False, 'distributionAllowed': False,
        'legalClearance': False, 'securityClearance': False, 'completeCorrespondingSource': False}
    write_json(DEST / name / 'closure.json', summary)
    attempts.append(summary)
    ledger_rows.append({'originPackage': name, 'aportsRevision': scope['aportsRevision'],
        'recipeSHA256': scope['exactRecipe']['sha256'], 'declaredFilename': declaration['filename'],
        'declaredSHA512': declaration['declaredSHA512'], 'archiveIdentityFromOriginalReceipt': archive,
        'receipt': {'path': name + '/capture/receipt.json', **result['receipt']},
        'previousCustody': declaration['custody'], 'currentCustody': 'PRIVATE_ORIGINAL_ARCHIVE_RECIPE_SHA512_VERIFIED'})

assert len(ledger_rows) == len({(row['originPackage'], row['declaredFilename'], row['declaredSHA512']) for row in ledger_rows}) == 4
assert len(excluded) == 7
assert sum(row['archive']['bytes'] for row in attempts) == 7190247
assert sum(row['logicalMembers'] for row in attempts) == 3189
assert sum(row['noticeCandidateCount'] for row in attempts) == 17
assert sum(row['noticeBytes'] for row in attempts) == 110374
ledger = {'schema': 1, 'type': 'four_additive_original_archive_custody_rows', 'rows': ledger_rows,
    'originalSourceLedger': prior['originalSourceLedger'],
    'precedingAdditiveDelta': {'gitCommit': prior_commit, 'path': prior_path, 'bytes': len(prior_bytes), 'sha256': sha(prior_bytes)},
    'literalChecksumRowAccountingOnly': {'total': 266, 'originalFrozenWithReferencedCustody': 76,
        'withReferencedCustodyBefore': 93, 'withReferencedCustodyAfter': 97,
        'withoutReferencedCustodyBefore': 173, 'withoutReferencedCustodyAfter': 169,
        'archiveFilenameHintsWithoutCustodyBefore': 36, 'archiveFilenameHintsWithoutCustodyAfter': 32},
    'otherDeclaredInputsExcludedFromTheseFourProfiles': excluded, 'excludedInputCountForThisBatch': 7,
    'sourceDeclarationsReparsedOrEvaluated': False, 'priorSnapshotModified': False,
    'buildInputCompletenessEstablished': False, 'noticeInventoryComplete': False,
    'productAcceptance': False, 'distributionAllowed': False, 'completeCorrespondingSource': False}
write_json(DEST / 'ledger-delta.json', ledger)
custody = {'schema': 1, 'closedUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'executionControllerCommit': HEAD, 'profileSourceCommit': SOURCE,
    'archiveIdentities': private_archives, 'retainedTextFiles': private_files,
    'archiveIdentityMethod': 'Exact original qualified receipts only; no archive open/read/hash/decompression/member parsing/stat at closure.',
    'privateArchivePermissionsChanged': False, 'originalCaptureOrOuterFilesChanged': False,
    'rootOwnsAllArchiveReplicationAndPublication': True, 'archivePayloadsPublishedToGit': False,
    'sourceReviewCanonicalReference': peer_reference}
write_json(READ / 'private-custody.json', custody)
copy_text(READ / 'private-custody.json', DEST / 'private-custody.json')
closure = {'schema': 1, 'status': 'FOUR_ORIGINAL_SOURCE_CUSTODY_OPERATIONS_CLOSED',
    'closedUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'conversation': 'conv-ff770f81be75451e8b0afb40f1d7e7da', 'owner': '/root/mac2_inventory',
    'rootFinalState': 'ALL_DONE', 'executedControllerCommit': HEAD, 'reviewedProfileCommit': SOURCE,
    'sourceOnlyPreparationDocumentsModified': False, 'requestCount': 4,
    'oneRequestPerProfile': True, 'fixedSerialOrder': NAMES, 'savedOuterIntervalsSerialAndOrdered': True,
    'qualifiedArchiveCount': 4, 'archiveBytesDeclaredByOriginalReceipts': 7190247,
    'totalLogicalMemberRecords': 3189, 'noticeCandidateCount': 17, 'noticeBytes': 110374,
    'singleReaderExecution': {'path': 'analysis/reader-execution.json', **identity(READ / 'reader-execution.json')},
    'readerOutput': {'path': 'analysis/reader.stdout', **identity(READ / 'reader.stdout')},
    'privateCustody': {'path': 'private-custody.json', **identity(READ / 'private-custody.json')},
    'sourceReviewCanonicalReference': peer_reference,
    'results': [{'profile': row['profile'], 'jobID': row['jobID'], 'path': row['profile'] + '/closure.json',
                 **identity(DEST / row['profile'] / 'closure.json')} for row in attempts],
    'newHTTPRequests': 0, 'collectorOrDispatcherReexecutions': 0, 'archivePayloadReadsHashesParsesOrStats': 0,
    'newProcessOrJobQueries': 0, 'sourceOrPatchExecution': False, 'testsExecuted': 0,
    'replicaTransfersPerformedByThisClosure': 0, 'rawArchivesPublished': False,
    'G0Approved': False, 'productAcceptance': False, 'distributionAllowed': False,
    'legalClearance': False, 'securityClearance': False, 'completeCorrespondingSource': False}
write_json(DEST / 'closure.json', closure)
(DEST / 'README.md').write_text('''# Four original source archive custody results

Root completed the fixed serial libidn2, mpdecimal, bzip2 and ncurses operations on9 December2026, then handed off ALL_DONE. Every original collector and outer returned0, received exactly oneHTTP200 response, and verified the frozen recipe SHA512 before its original bounded archive inspection. There were no redirects, retries, alternate archives, source execution or extraction. The executed controller was18d1247b; the reviewed profile source was8ed5f637. Those identities remain distinct from later integration commits.

| Original archive | Bytes from original receipt | Logical members | Notice candidates |
| --- | ---: | ---: | ---: |
| libidn2 2.3.8 | 2,234,804 | 1,676 | 4 |
| mpdecimal 4.0.1 | 316,268 | 158 | 2 |
| bzip2 1.0.8 | 810,029 | 56 | 2 |
| ncurses 6.6-20261114 | 3,829,146 | 1,299 | 9 |

The four original receipts declare7,190,247 archive bytes,3,189 logical members and17 notice candidates totaling110,374 bytes. Exact archive SHA256/SHA512, original HTTP headers, physical-header counts, storage observations, stdout/stderr, per-operation timing and saved cleanup records are retained. Timings describe source custody, not runtime performance. All saved outer intervals are ordered and nonoverlapping.

The original root-closeout observations record each owned leader normally reaped, one later PID observation absent, empty temporary directories and no signals. Closure reuses those saved observations and makes no process or job query. One retained-record reader passed with empty stderr. Its initial prepared source was never invoked; before the one actual read, it was bound to the supplied root-closeout schema and saved serial intervals. This directory preserves that provenance.

The archive bytes remain private and were not opened, hashed, parsed, decompressed, stat-queried, transferred or permission-modified by closure. Private custody takes exact archive identities only from the original qualified receipts; root independently owns subsequent replica custody. Only existing original text and derived records are included here. The source-only NOT_RUN plans and immutable source review are preserved as historical preparation. Root's canonical source-review bundle is referenced by commit/path/hash and is not recopied into four result directories.

The additive ledger binds UNIT7's93-row checkpoint and adds four distinct original archive checksum rows:97 of266 rows now have referenced custody evidence,169 remain unrepresented, and archive filename hints without custody fall from36 to32. These are literal-row counts, not complete corresponding-source or selected-build-input conclusions. Within this batch, six bzip2 inputs and one ncurses patch remain excluded, with all seven original checksum declarations retained. Other source, build/toolchain, notice, licensing and distribution obligations remain open.

Notice files retain original attribution and text. Their bounded filename selection does not establish complete notices, legal clearance or copyright ownership. No recipe, shell, patch or security behavior was evaluated. Product, G0, legal, security, signing, physical-device and distribution acceptance remain unapproved by this source-custody result.
''')
copy_text(Path(__file__), DEST / 'close_result_text.py')
write_json(DEST / 'retention-observation.json', {'schema': 1,
    'createdUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'baseHEAD': HEAD,
    'copiedTextEvidence': sorted(copied, key=lambda row: row['path']),
    'sourceProfilePrefixUnchanged': SOURCE_PREFIX, 'archivePayloadsOpened': 0,
    'liveRequestsProcessesJobsOrTests': 0, 'canonicalSourcePeerBundleNotDuplicated': True})
paths = sorted(p for p in DEST.rglob('*') if p.is_file())
entries = [{'path': str(p.relative_to(DEST)), **identity(p)} for p in paths]
write_json(DEST / 'manifest.json', {'schema': 1, 'scope': 'Four immutable retained-text execution results; excludes this manifest.',
    'files': entries, 'fileCount': len(entries), 'totalBytes': sum(row['bytes'] for row in entries),
    'binaryArchivesIncluded': False})
paths = sorted(p for p in DEST.rglob('*') if p.is_file())
assert git('rev-parse', 'HEAD').decode().strip() == HEAD
assert git('diff', SOURCE, HEAD, '--', SOURCE_PREFIX) == b''
oids = git('hash-object', '-w', '--stdin-paths', data=('\n'.join(str(p) for p in paths) + '\n').encode()).decode().splitlines()
assert len(oids) == len(paths)
git('update-index', '--index-info', data=''.join('100644 ' + oid + '\t' + str(p.relative_to(WORK)) + '\n'
                                             for p, oid in zip(paths, oids)).encode())
assert git('diff', '--cached', '--name-only').decode().splitlines() == sorted(str(p.relative_to(WORK)) for p in paths)
# The notice and source-delta text is retained exactly; formatting checks apply
# only to authored summary code/JSON/README, not original third-party notices.
authored = [p for p in paths if not any(part in ('capture', 'dispatch') for part in p.relative_to(DEST).parts)]
git('diff', '--cached', '--check', '--', *[str(p.relative_to(WORK)) for p in authored])
git('commit', '-m', 'docs(runtime): close four original source archive custody results')
new_head = git('rev-parse', 'HEAD').decode().strip()
status = git('status', '--porcelain=v1', '--untracked-files=all').decode()
assert not status.strip() and git('rev-parse', 'HEAD^').decode().strip() == HEAD
assert git('diff', HEAD, new_head, '--', SOURCE_PREFIX) == b''
print(json.dumps({'head': new_head, 'parent': HEAD, 'status': status, 'prefix': PREFIX,
    'files': len(paths), 'manifest': identity(DEST / 'manifest.json'),
    'closure': identity(DEST / 'closure.json'), 'ledger': identity(DEST / 'ledger-delta.json'),
    'privateCustody': identity(READ / 'private-custody.json'), 'sourceProfilesUnchanged': True,
    'receiptIdentities': {row['profile']: row['receipt'] for row in attempts},
    'archivePayloadReads': 0, 'liveRequestsOrProcessQueries': 0}, sort_keys=True))
