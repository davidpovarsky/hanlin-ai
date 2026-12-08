import collections
import datetime
import hashlib
import json
import os
import pathlib
import stat
import subprocess

WORK = pathlib.Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
PREFIX = WORK / 'docs/runtime/linux/musl-source-unit5-20261208'
CAPTURE = pathlib.Path('/Users/m1/builds/hanlin-linux-musl-source-ff770f81-r1')
OUTER = pathlib.Path('/Users/m1/builds/hanlin-linux-musl-unit5-dispatch-ff770f81')
AUTH = pathlib.Path('/Users/m1/builds/hanlin-linux-musl-root-review-ff770f81/authorization.json')
HEAD = '9edf4c18acf78159debb52f1b7441cfd1e228cb1'
SOURCE = '9a35af65914d8663180d0d4169cb678ad69914d4831cb068ec37be35cd0ab7aa'
PLAN = '195571473feb68b7c1eecb5526c88ff4f6f268c1390e1f1329ac3747a33169c7'
DELTA = 'df2ab3bff5acacbfb51ea5c7f931f1c22054834a44fadbc1ac61bd8c35b487b3'
REVIEW = '527fac20ba6ea1d3a937b5092a0610ec9af8e7443a35a82689cc5426b84f95e8'
ARCHIVE = 'd585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a'
RECEIPT = 'b007cf2fbfc151e0aca9e9dc1ed38ccabd5e1bec4b01e4906644a9c0afab30a9'
UNIT = 'UNIT5_MUSL_ORIGINAL_SOURCE'


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def git(*args, data=None):
    return subprocess.run(['git', '-C', str(WORK), *args], input=data,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          timeout=12, check=True).stdout


def identity(path):
    assert path.is_file() and not path.is_symlink(), str(path)
    b = path.read_bytes()
    return {'bytes': len(b), 'sha256': hashlib.sha256(b).hexdigest()}


def write_json(path, value):
    with path.open('x', encoding='utf-8') as f:
        json.dump(value, f, indent=2, sort_keys=True)
        f.write('\n')


def copy_text(src, dst):
    b = src.read_bytes()
    b.decode('utf-8')
    assert b'\0' not in b
    dst.parent.mkdir(parents=True, exist_ok=True)
    with dst.open('xb') as f:
        f.write(b)
    assert identity(src) == identity(dst)
    return {'origin': str(src), 'path': str(dst.relative_to(EXECUTION)), **identity(dst)}


os.umask(0o077)
assert git('rev-parse', 'HEAD').decode().strip() == HEAD
assert not git('status', '--porcelain=v1', '--untracked-files=all').strip()
assert identity(PREFIX / 'collect_musl_source.py')['sha256'] == SOURCE
assert identity(PREFIX / 'plan.json')['sha256'] == PLAN
assert identity(PREFIX / 'collector-delta.patch')['sha256'] == DELTA
assert identity(PREFIX / 'source-review/closed/musl-unit5-source-review.json')['sha256'] == REVIEW
assert identity(CAPTURE / 'receipt.json') == {'bytes': 8592, 'sha256': RECEIPT}
assert identity(OUTER / 'sentinel-job.json')['sha256'] == '8f33c97a2efd5d5873b7ec33bea515299ee09229c366fc3d22030748b7a4cffb'
assert identity(OUTER / 'dispatch.py')['sha256'] == 'e4ed0c35a9992cfe72e8423167b288fd9c5025f58544487a658eccc3cc786178'
assert identity(AUTH)['sha256'] == 'd16d549217f87950dbd669400d570335379c48ae17a713a77261e2a33eea40dc'
assert identity(OUTER / 'cleanup.json')['sha256'] == '8eb4a0a0228b6f8b4936cdb1322fbfdef3d5e4fb44fcd0e7f97877a549cf47b4'
assert identity(CAPTURE / 'frozen-plan.json')['sha256'] == PLAN
assert identity(CAPTURE / 'reference-bindings.json')['sha256'] == 'c0666f8d20f65e4f1a191e442c74048b8771f9e5fa1ed5e790a788f647eebb5c'

receipt = json.loads((CAPTURE / 'receipt.json').read_bytes())
dispatch = json.loads((OUTER / 'dispatch-result.json').read_bytes())
terminal = json.loads((OUTER / 'sentinel-job.json').read_bytes())
cleanup = json.loads((OUTER / 'cleanup.json').read_bytes())
stdout = json.loads((OUTER / 'collector.stdout').read_bytes())
assert stdout.pop('receiptIdentity') == identity(CAPTURE / 'receipt.json')
assert stdout == receipt
assert terminal['job']['id'] == 'job_1c7429301600'
assert terminal['job']['status'] == 'succeeded' and terminal['job']['exit_code'] == 0
assert json.loads(terminal['job']['output']) == dispatch
assert dispatch['exitCode'] == 0 and dispatch['ownedLeaderExited']
assert dispatch['sourceUnchangedAfter'] and dispatch['planUnchangedAfter']
assert dispatch['expectedCommit'] == receipt['controllerCommit'] == HEAD
assert dispatch['actions'] == [] and dispatch['pid'] == 77543
assert cleanup['expectedOwnedPID'] == 77543 and cleanup['identityDisposition'] == 'ABSENT_AT_OBSERVATION'
assert cleanup['signalsSent'] == 0 and cleanup['temporaryDirectoryEntries'] == []
assert receipt['status'] == 'ORIGINAL_MUSL_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'
assert receipt['requestCount'] == 1 and receipt['retries'] == 0
assert receipt['http']['status'] == 200 and receipt['http']['redirectsFollowed'] == 0
assert receipt['recipeArchiveSHA512Verified'] and receipt['sourceCustodyQualified']
assert receipt['nativeExecutions'] == receipt['packageInstallations'] == receipt['archiveMembersExtracted'] == 0
assert receipt['referenceAuthentication']['otherDeclaredInputCount'] == 14

# These are already retained collector records, not a second archive parser.
members = [json.loads(line) for line in (CAPTURE / 'members.jsonl').read_text().splitlines()]
assert len(members) == receipt['logicalMemberCount'] == 2897
types = collections.Counter(x['type'] for x in members)
for notice in receipt['noticeFiles']:
    assert identity(CAPTURE / notice['retainedPath']) == {k: notice[k] for k in ('bytes', 'sha256')}
assert sum(x['bytes'] for x in receipt['noticeFiles']) == receipt['noticeBytes'] == 7224

EXECUTION = PREFIX / 'execution'
assert not EXECUTION.exists()
assert not (CAPTURE / 'custody-manifest.json').exists()
assert not (CAPTURE / '.storage-pin').exists()
assert not (OUTER / 'root-authorization.json').exists()
assert not (OUTER / 'closeout-reader.py').exists()

(CAPTURE / '.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da UNIT5 closed original musl archive and text custody; root owns replication/publication\n')
(OUTER / 'root-authorization.json').write_bytes(AUTH.read_bytes())
(OUTER / 'closeout-reader.py').write_bytes(pathlib.Path(__file__).read_bytes())
archive = CAPTURE / receipt['qualifiedArchive']['filename']
before = archive.stat()
files = []
for label, root in [('capture', CAPTURE), ('dispatch', OUTER)]:
    assert root.is_dir() and not root.is_symlink()
    for p in sorted(root.rglob('*')):
        assert not p.is_symlink(), str(p)
        if p.is_file():
            i = identity(p)
            if p == archive:
                assert i == {'bytes': 1082499, 'sha256': ARCHIVE}
            s = p.stat()
            files.append({'origin': str(p), 'path': label + '/' + str(p.relative_to(root)),
                          **i, 'allocatedBytes': s.st_blocks * 512, 'rawArchive': p == archive})
after = archive.stat()
assert (before.st_ino, before.st_size, before.st_mtime_ns) == (after.st_ino, after.st_size, after.st_mtime_ns)
custody = {
    'schema': 1, 'unit': UNIT, 'closedUTC': utc(), 'executedControllerCommit': HEAD,
    'rawArchivePrivate': True, 'manifestExcludesItself': True,
    'archiveByteHashMethod': 'One whole-file SHA256 custody read; no gzip/tar parsing or SHA512 replay.',
    'archiveUnchangedDuringCustodyRead': True,
    'archiveStat': {'inode': after.st_ino, 'bytes': after.st_size, 'mtimeNanoseconds': after.st_mtime_ns},
    'fileCount': len(files), 'logicalBytes': sum(x['bytes'] for x in files),
    'allocatedBytes': sum(x['allocatedBytes'] for x in files), 'files': files,
    'permissionsWillBeReadOnly': True, 'productAcceptance': False, 'distributionAllowed': False,
    'rootOwnsArchiveReplicationAndPublication': True,
}
write_json(CAPTURE / 'custody-manifest.json', custody)

EXECUTION.mkdir()
copied = []
capture_names = ['frozen-plan.json', 'members.jsonl', 'one-request-marker.json',
                 'receipt.json', 'reference-bindings.json', 'custody-manifest.json']
capture_names += [x['retainedPath'] for x in receipt['noticeFiles']]
for name in capture_names:
    copied.append(copy_text(CAPTURE / name, EXECUTION / 'capture' / name))
for name in ['collector.stderr', 'collector.stdout', 'dispatch-result.json', 'dispatch-start.json',
             'dispatch.py', 'sentinel-job.json', 'cleanup.json', 'root-authorization.json', 'closeout-reader.py']:
    copied.append(copy_text(OUTER / name, EXECUTION / 'dispatch' / name))

# The already retained peer review and original source delta remain canonical once.
for root in (CAPTURE, OUTER):
    for p in sorted(root.rglob('*'), key=lambda p: len(p.parts), reverse=True):
        os.chmod(p, 0o500 if p.is_dir() else 0o400)
    os.chmod(root, 0o500)
assert all(stat.S_IMODE(p.stat().st_mode) == 0o400 for root in (CAPTURE, OUTER) for p in root.rglob('*') if p.is_file())
assert (archive.stat().st_ino, archive.stat().st_size, archive.stat().st_mtime_ns) == (before.st_ino, before.st_size, before.st_mtime_ns)

private_manifest = {'path': str(CAPTURE / 'custody-manifest.json'), **identity(CAPTURE / 'custody-manifest.json'),
                    'fileCount': custody['fileCount'], 'logicalBytesExcludingManifestItself': custody['logicalBytes']}
closure = {
    'schema': 1, 'status': 'ONE_ORIGINAL_MUSL_SOURCE_CUSTODY_OPERATION_CLOSED', 'unit': UNIT,
    'jobID': 'job_1c7429301600', 'reviewedSourceCommit': 'a6f89e41e6eeb4f6cd836cc732110ef781977773',
    'executedControllerCommit': HEAD, 'collectorSHA256': SOURCE, 'planSHA256': PLAN,
    'sourceDeltaSHA256': DELTA, 'sourceAndPlanUnchanged': True,
    'sourceReview': {'path': '../source-review/closed/musl-unit5-source-review.json', 'sha256': REVIEW,
                     'owner': '/root/quality_upstream', 'additionalPublicCopy': False},
    'rootAuthorization': {'path': 'dispatch/root-authorization.json', **identity(AUTH)},
    'archive': receipt['qualifiedArchive'], 'receiptSHA256': RECEIPT,
    'requestCount': 1, 'HTTPStatus': 200, 'retries': 0, 'redirects': 0, 'alternateURLs': 0,
    'requestStartedUTC': receipt['requestStartedUTC'], 'requestFinishedUTC': receipt['requestFinishedUTC'],
    'collectorElapsedSeconds': receipt['elapsedSeconds'], 'dispatcherElapsedSeconds': dispatch['elapsedSeconds'],
    'sentinelElapsedSeconds': terminal['job']['duration_s'],
    'timingScope': 'Custody elapsed observations only; no runtime performance measurement.',
    'logicalMembers': len(members), 'memberTypes': dict(sorted(types.items())),
    'physicalHeaders': receipt['physicalTar']['physicalHeaderCountIncludingExtensions'],
    'extensionHeaders': receipt['physicalTar']['extensionHeaderCount'],
    'expandedBytesIncludingHeaders': receipt['expandedBytesIncludingHeadersAndPadding'],
    'links': receipt['linksRecordedWithoutFollowing'], 'archiveMembersExtracted': 0,
    'archiveGlobalPAXCommentObserved': receipt['archiveGlobalPAXCommentObserved'],
    'archiveGitRevisionAsserted': False, 'noticeCandidates': receipt['noticeFiles'],
    'noticeBytes': receipt['noticeBytes'], 'noticeInventoryComplete': False,
    'remainingLocalRecipeInputs': 14, 'vendorPatchesApplied': False,
    'peakOwnedAllocatedBytes': receipt['peakStageStorageObservation']['allocatedBytes'],
    'ownedLeaderReaped': True, 'ownedLeaderAbsentAtObservation': True, 'signalsSent': [],
    'cleanupEvidence': 'dispatch/cleanup.json',
    'cleanupScope': 'Original normal reap plus one later targeted PID/start observation; no descendant scan or host-wide cleanup claim.',
    'privateCustodyManifest': private_manifest, 'privateRootsReadOnlyAndPinned': [str(CAPTURE), str(OUTER)],
    'copiedTextEvidence': sorted(copied, key=lambda x: x['path']),
    'collectorStdoutReceiptIdentityComparedSeparately': True,
    'rawArchivePublishedToGit': False, 'rootOwnsArchiveReplicationAndPublication': True,
    'sourceShellEvaluated': False, 'archiveParserReplayedAtCloseout': False,
    'packageOrNativeExecutions': 0, 'signatureVerifications': 0, 'testsExecuted': 0,
    'G0Approved': False, 'productAcceptance': False, 'distributionAllowed': False,
    'legalClearance': False, 'securityClearance': False, 'completeCorrespondingSource': False,
}
write_json(EXECUTION / 'closure.json', closure)
prior_delta = WORK / 'docs/runtime/linux/zlib-source-unit4-20261208/execution/ledger-delta.json'
assert identity(prior_delta)['sha256'] == '4227a5f964fa0069e3798450bf9be3e663210210c42f50e23f84a87dde36d039'
ledger = {
    'schema': 1, 'type': 'one_additive_custody_row', 'originPackage': 'musl',
    'aportsCommit': '68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac',
    'recipeSHA256': '51df115a8622098ea4123f83bed5738ca62254e149acedb8f1a1095599ccdc06',
    'declaredFilename': 'musl-1.2.6.tar.gz', 'declaredSHA512': receipt['qualifiedArchive']['sha512'],
    'archive': receipt['qualifiedArchive'],
    'originalSourceLedger': {'gitCommit': '4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5',
                            'path': 'docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json',
                            'sha256': 'daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'},
    'precedingAdditiveDelta': {'gitCommit': '1720a5845275112ebffe46b0b8ee45f06c21373a',
                              'path': str(prior_delta.relative_to(WORK)), **identity(prior_delta)},
    'receipt': {'path': 'capture/receipt.json', **identity(CAPTURE / 'receipt.json')},
    'previousCustody': 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE',
    'currentCustody': 'UNIT5_PRIVATE_ORIGINAL_ARCHIVE_RECIPE_SHA512_VERIFIED',
    'literalChecksumRowAccountingOnly': {'total': 266, 'originalFrozenWithReferencedCustody': 76,
        'withReferencedCustodyBefore': 77, 'withReferencedCustodyAfter': 78,
        'withoutReferencedCustodyBefore': 189, 'withoutReferencedCustodyAfter': 188,
        'archiveFilenameHintsWithoutCustodyBefore': 38, 'archiveFilenameHintsWithoutCustodyAfter': 37},
    'remainingLocalMuslRecipeInputs': receipt['referenceAuthentication']['otherDeclaredInputsNotCollected'],
    'sourceDeclarationsReparsed': False, 'priorSnapshotModified': False,
    'buildInputCompletenessEstablished': False, 'noticeInventoryComplete': False,
    'productAcceptance': False, 'distributionAllowed': False,
}
write_json(EXECUTION / 'ledger-delta.json', ledger)
(EXECUTION / 'README.md').write_text('''# UNIT5: original musl 1.2.6 source custody result

One authorized request completed successfully on 2026-12-08 at 22:10:15–22:10:16 UTC. The official release archive is 1,082,499 bytes, with SHA256 `d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a`; its SHA512 matched the exact retained Alpine recipe before the original bounded tar inspection. There was no retry, redirect, substitute URL, extraction, fetched-source execution, package installation or native test.

The reviewed source was `a6f89e41e6eeb4f6cd836cc732110ef781977773`. Root dispatched the unchanged collector from the clean review-retention commit `9edf4c18acf78159debb52f1b7441cfd1e228cb1`, job `job_1c7429301600`. The independent source review remains in the existing `../source-review` directory. The exact root authorization, approved dispatcher, stdout/stderr and terminal response are retained here. The collector stdout adds a separately verified `receiptIdentity` attachment to the receipt contents.

The retained inventory has 2,897 logical members and 2,898 physical headers, including one extension header, over 5,754,880 expanded bytes. No links were followed and no members were extracted. The archive PAX comment is retained solely as observed metadata; no Git-revision identity is asserted. Original COPYRIGHT (6,196 bytes) and README (1,028 bytes) were retained byte-for-byte as notice candidates. This bounded name-based selection does not establish a complete notice inventory or legal clearance.

The collector reported peak owned allocated storage of 7,454,720 bytes. Its 1.476-second elapsed time, the dispatcher's 1.708 seconds and Sentinel's 1.86 seconds describe this source-custody operation, not runtime performance. PID 77543 was normally reaped without signals; the one later targeted PID/start observation found it absent, and the owned temporary directory was empty. No host-wide cleanup or descendant-universe claim is made.

The archive remains private. `capture/custody-manifest.json` binds the original archive and private capture/dispatcher files; the two owned roots are pinned and read-only. This public evidence directory contains text only. Root owns replication and publication; this closure makes no replica or cloud-upload claim. The closeout reader only checked retained records and whole-file custody hashes. It did not replay the request, archive parser, signature checks or runtime work.

The additive ledger entry increases referenced literal checksum rows from 77 to 78 and reduces unrepresented rows from 189 to 188, following the already closed zlib delta. The original 40-origin snapshot remains unchanged at 76 referenced rows. These counts describe source declarations, not complete build obligations. Fourteen local musl recipe inputs remain unresolved, including nine patches and five support files. No vendor patch was fetched or applied in UNIT5. Full corresponding source, notices, build/toolchain obligations, security, G0, product and distribution acceptance remain open.
''', encoding='utf-8')

entries = []
for p in sorted(EXECUTION.rglob('*')):
    if p.is_file():
        assert not p.is_symlink()
        assert p.suffix not in ('.gz', '.zip', '.apk', '.bin')
        p.read_bytes().decode('utf-8')
        entries.append({'path': str(p.relative_to(EXECUTION)), **identity(p)})
write_json(EXECUTION / 'manifest.json', {'schema': 1, 'unit': UNIT, 'scope': 'All retained result text except this manifest itself.',
    'files': entries, 'fileCount': len(entries), 'totalBytes': sum(x['bytes'] for x in entries),
    'rawArchivePublishedToGit': False, 'executedControllerCommit': HEAD})
paths = sorted(p for p in EXECUTION.rglob('*') if p.is_file())
oids = git('hash-object', '-w', '--stdin-paths', data=('\n'.join(str(p) for p in paths) + '\n').encode()).decode().splitlines()
assert len(oids) == len(paths)
git('update-index', '--index-info', data=''.join('100644 ' + oid + '\t' + str(p.relative_to(WORK)) + '\n' for p, oid in zip(paths, oids)).encode())
staged = git('diff', '--cached', '--name-only').decode().splitlines()
assert set(staged) == {str(p.relative_to(WORK)) for p in paths}
authored = [str((EXECUTION / n).relative_to(WORK)) for n in ('README.md', 'closure.json', 'ledger-delta.json', 'manifest.json')]
git('diff', '--cached', '--check', '--', *authored)
git('commit', '-m', 'docs(runtime): close original musl source custody')
result = {'head': git('rev-parse', 'HEAD').decode().strip(), 'parent': HEAD,
          'status': git('status', '--porcelain=v1', '--untracked-files=all').decode(),
          'executionPrefix': str(EXECUTION), 'publicTextFileCount': len(paths),
          'manifest': identity(EXECUTION / 'manifest.json'), 'closure': identity(EXECUTION / 'closure.json'),
          'ledgerDelta': identity(EXECUTION / 'ledger-delta.json'), 'privateCustodyManifest': private_manifest,
          'cleanup': identity(OUTER / 'cleanup.json'), 'archiveBytesUnchanged': True,
          'privatePinnedReadOnly': True, 'rawArchivePublishedToGit': False,
          'memberTypesFromRetainedInventory': dict(sorted(types.items())), 'newNetworkOrArchiveParserCalls': 0}
assert result['status'] == ''
print(json.dumps(result, sort_keys=True))
