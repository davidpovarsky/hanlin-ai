"""Close retained UNIT7 text/custody only; no collector or archive-parser invocation."""
from pathlib import Path
import collections
import datetime
import hashlib
import json
import os
import stat
import subprocess

WORK = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
PREFIX = WORK / 'docs/runtime/linux/readline-source-unit7-20261208'
CAPTURE = Path('/Users/m1/builds/hanlin-linux-readline-source-ff770f81-r1')
OUTER = Path('/Users/m1/builds/hanlin-linux-readline-unit7-dispatch-ff770f81')
ROOT_REVIEW = Path('/Users/m1/builds/hanlin-linux-readline-unit7-root-review-ff770f81')
HEAD = '579a452ef1b8d75661f8226527f3373d410ff212'
COLLECTOR = 'b7a4fcc314dcccd6f15a73fbb82a9fd874bc796cdbf5c2bcbde8823bc8517a70'
PLAN = '82ebb7eae4d9bbaab78eea6d8097371c630bce5a2be4d5fdf7e046b8f2077236'
REVIEW = '59229d7bcf63f7c2d19420e5ae3a524e3868d19081947355ae5361179598672a'
RECEIPT = 'a7c2c6d2b11d8b2d6523ee796197f992940c7dffa39b29b08a3bda192f068195'
ARCHIVE = 'fe5383204467828cd495ee8d1d3c037a7eba1389c22bc6a041f627976f9061cc'
UNIT = 'UNIT7_READLINE_ORIGINAL_SOURCE'


def git(*args, data=None):
    return subprocess.run(['git', '--no-optional-locks', '-C', str(WORK), *args], input=data,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=12, check=True).stdout


def identity(path):
    assert path.is_file() and not path.is_symlink(), str(path)
    assert path.stat().st_size <= 8 * 1024 * 1024, str(path)
    b = path.read_bytes()
    return {'bytes': len(b), 'sha256': hashlib.sha256(b).hexdigest()}


def write_json(path, value):
    with path.open('x') as f:
        json.dump(value, f, indent=2, sort_keys=True)
        f.write('\n')


def copy_text(src, dest):
    b = src.read_bytes()
    b.decode('utf-8')
    assert b'\0' not in b
    dest.parent.mkdir(parents=True, exist_ok=True)
    with dest.open('xb') as f:
        f.write(b)
    assert identity(src) == identity(dest)
    return {'origin': str(src), 'path': str(dest.relative_to(EXECUTION)), **identity(dest)}


os.umask(0o077)
assert git('rev-parse', 'HEAD').decode().strip() == HEAD
assert not git('status', '--porcelain=v1', '--untracked-files=all').strip()
assert identity(PREFIX / 'collect_readline_source.py')['sha256'] == COLLECTOR
assert identity(PREFIX / 'plan.json')['sha256'] == PLAN
assert identity(CAPTURE / 'frozen-plan.json')['sha256'] == PLAN
assert identity(CAPTURE / 'reference-bindings.json') == identity(PREFIX / 'reference-bindings.json')
assert identity(CAPTURE / 'receipt.json') == {'bytes': 6714, 'sha256': RECEIPT}
assert identity(OUTER / 'sentinel-job.json') == {'bytes': 2562, 'sha256': '7ea6955e0b5a0d5beba401207c9fdfc0f18f4a43bb0595702f366238e84bd221'}
assert identity(OUTER / 'cleanup-observation.json') == {'bytes': 305, 'sha256': '1b6307c02bf5f03327b42d43e473a8a98143809bbb97a071af926b8d9d840c99'}
assert identity(OUTER / 'root-review.json') == identity(ROOT_REVIEW / 'source-review.json')
assert identity(ROOT_REVIEW / 'source-review.json')['sha256'] == REVIEW
assert identity(ROOT_REVIEW / 'review_source.py')['sha256'] == '4e787580956cded033de2279af7815001fec77eb68564b0e3f2a9e79d649823d'
assert identity(ROOT_REVIEW / 'authorization.json')['sha256'] == '0fef93f5f9481fa8eb47d8f5363e7015cbf7e7f455c89e5771bf4c75ce8582ba'
assert identity(ROOT_REVIEW / 'source-delta.patch') == identity(PREFIX / 'collector-delta.patch')
assert identity(ROOT_REVIEW / 'source-delta.patch')['sha256'] == '3f1ac338da4090b2a9501768ede4adacfec3b8c2b914a61a977552f26e550634'
assert identity(ROOT_REVIEW / 'approved-dispatch.py') == identity(OUTER / 'dispatch.py')
assert identity(OUTER / 'dispatch.py')['sha256'] == 'e3c160a6d2970b6df2ca573862d13c4423c24120562a37238be31e4844011c55'

receipt = json.loads((CAPTURE / 'receipt.json').read_bytes())
dispatch = json.loads((OUTER / 'dispatch-result.json').read_bytes())
terminal = json.loads((OUTER / 'sentinel-job.json').read_bytes())
cleanup = json.loads((OUTER / 'cleanup-observation.json').read_bytes())
source_review = json.loads((ROOT_REVIEW / 'source-review.json').read_bytes())
auth = json.loads((ROOT_REVIEW / 'authorization.json').read_bytes())
stdout = json.loads((OUTER / 'collector.stdout').read_bytes())
assert stdout.pop('receiptIdentity') == identity(CAPTURE / 'receipt.json')
assert stdout == receipt
assert terminal['job']['id'] == 'job_67ef132f6b60'
assert terminal['job']['status'] == 'succeeded' and terminal['job']['exit_code'] == 0
assert json.loads(terminal['job']['output']) == dispatch
assert dispatch['exitCode'] == 0 and dispatch['ownedLeaderExited']
assert dispatch['sourceUnchangedAfter'] and dispatch['planUnchangedAfter']
assert dispatch['expectedCommit'] == receipt['controllerCommit'] == auth['sourceCommit'] == source_review['sourceCommit'] == HEAD
assert dispatch['actions'] == [] and dispatch['pid'] == 35094
assert dispatch['rootReviewSHA256'] == auth['independentReviewSHA256'] == REVIEW
assert source_review['status'] == 'SOURCE_REVIEW_QUALIFIED_FOR_ONE_ROOT_CONTROLLED_CUSTODY_ATTEMPT'
assert cleanup['pid'] == 35094 and cleanup['psExit'] == 1 and cleanup['psOutput'] == cleanup['psStderr'] == ''
assert cleanup['signalsByObserver'] == 0 and cleanup['tmpEntries'] == []
assert receipt['status'] == 'ORIGINAL_READLINE_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'
assert receipt['requestCount'] == 1 and receipt['retries'] == 0
assert receipt['http']['status'] == 200 and receipt['http']['redirectsFollowed'] == 0
assert receipt['recipeArchiveSHA512Verified'] and receipt['sourceCustodyQualified']
assert receipt['nativeExecutions'] == receipt['packageInstallations'] == receipt['archiveMembersExtracted'] == 0
assert receipt['referenceAuthentication']['otherDeclaredInputCount'] == 5
assert receipt['referenceAuthentication']['staticLocalInputCount'] == 2
assert receipt['sourceVersion'] == '8.3' and receipt['referenceAuthentication']['installedPackagesInClosedLedger'][0]['version'] == '8.3.3-r1'
for flag in ('productAcceptance', 'distributionAllowed', 'archiveGitRevisionAsserted', 'signatureVerified', 'noticeInventoryComplete'):
    assert receipt[flag] is False
for name in ('collector.stdout', 'collector.stderr'):
    assert identity(OUTER / name) == dispatch[name]

# Existing retained member records only; the compressed archive is not parsed again.
members = [json.loads(line) for line in (CAPTURE / 'members.jsonl').read_text().splitlines()]
assert len(members) == receipt['logicalMemberCount'] == receipt['physicalTar']['physicalHeaderCountIncludingExtensions'] == 173
assert receipt['physicalTar']['extensionHeaderCount'] == 0
assert receipt['expandedBytesIncludingHeadersAndPadding'] == 8308224
assert receipt['linksRecordedWithoutFollowing'] == 0
types = collections.Counter(row['type'] for row in members)
assert len(receipt['noticeFiles']) == 2 and receipt['noticeBytes'] == 43293
for notice in receipt['noticeFiles']:
    assert identity(CAPTURE / notice['retainedPath']) == {key: notice[key] for key in ('bytes', 'sha256')}
assert sum(row['bytes'] for row in receipt['noticeFiles']) == 43293

prior_path = WORK / 'docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/ledger-delta.json'
assert identity(prior_path)['sha256'] == '90f7434b7e15b75411fda39577e8b12ed4e91223957966c605cd67ccc6ec647b'
prior = json.loads(prior_path.read_bytes())
assert prior['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter'] == 92
assert prior['literalChecksumRowAccountingOnly']['withoutReferencedCustodyAfter'] == 174
assert prior['literalChecksumRowAccountingOnly']['archiveFilenameHintsWithoutCustodyAfter'] == 37
scope = json.loads((PREFIX / 'source-scope.json').read_bytes())
assert scope['archiveDeclaration']['filename'] == receipt['qualifiedArchive']['filename'] == 'readline-8.3.tar.gz'
assert scope['archiveDeclaration']['declaredSHA512'] == receipt['qualifiedArchive']['sha512']
assert scope['archiveDeclaration']['custody'] == 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
assert scope['remainingRecipeInputCount'] == 5

EXECUTION = PREFIX / 'execution'
assert not EXECUTION.exists()
assert (CAPTURE / '.storage-pin').is_file() and (OUTER / '.storage-pin').is_file()
assert not (CAPTURE / 'custody-manifest.json').exists()
assert not (OUTER / 'closeout-reader.py').exists()
(OUTER / 'closeout-reader.py').write_bytes(Path(__file__).read_bytes())
archive = CAPTURE / 'readline-8.3.tar.gz'
before = archive.stat()
files = []
for label, root in [('capture', CAPTURE), ('dispatch', OUTER)]:
    assert root.is_dir() and not root.is_symlink()
    for path in sorted(root.rglob('*')):
        assert not path.is_symlink()
        if path.is_file():
            i = identity(path)
            if path == archive:
                assert i == {'bytes': 3419642, 'sha256': ARCHIVE}
            files.append({'origin': str(path), 'path': label + '/' + str(path.relative_to(root)),
                          **i, 'allocatedBytes': path.stat().st_blocks * 512, 'rawArchive': path == archive})
after = archive.stat()
assert (before.st_ino, before.st_size, before.st_mtime_ns) == (after.st_ino, after.st_size, after.st_mtime_ns)
review_files = [{'origin': str(ROOT_REVIEW / name), 'path': name, **identity(ROOT_REVIEW / name)} for name in
                ('source-review.json', 'review_source.py', 'source-delta.patch', 'authorization.json', 'approved-dispatch.py')]
custody = {
    'schema': 1, 'unit': UNIT, 'closedUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'executedControllerCommit': HEAD, 'manifestExcludesItself': True,
    'rawArchivePrivate': True, 'archiveByteHashMethod': 'One whole-file SHA256 custody read; no gzip/tar parsing or SHA512 replay.',
    'archiveUnchangedDuringCustodyRead': True,
    'archiveStat': {'inode': after.st_ino, 'bytes': after.st_size, 'mtimeNanoseconds': after.st_mtime_ns},
    'files': files, 'fileCount': len(files), 'logicalBytes': sum(row['bytes'] for row in files),
    'allocatedBytes': sum(row['allocatedBytes'] for row in files),
    'rootOwnedReviewReferencesReadOnly': review_files, 'rootReviewDirectoryMutated': False,
    'ownedCaptureAndOuterPermissionsWillBeReadOnly': True, 'rootOwnsReplicationAndPublication': True,
    'productAcceptance': False, 'distributionAllowed': False,
}
write_json(CAPTURE / 'custody-manifest.json', custody)

EXECUTION.mkdir()
copied = []
capture_names = ['reference-bindings.json', 'one-request-marker.json', 'frozen-plan.json',
                 'receipt.json', 'members.jsonl', 'custody-manifest.json']
capture_names += [row['retainedPath'] for row in receipt['noticeFiles']]
for name in capture_names:
    copied.append(copy_text(CAPTURE / name, EXECUTION / 'capture' / name))
for name in ('collector.stdout', 'collector.stderr', 'dispatch-result.json', 'dispatch-start.json',
             'dispatch.py', 'sentinel-job.json', 'cleanup-observation.json', 'closeout-reader.py'):
    copied.append(copy_text(OUTER / name, EXECUTION / 'dispatch' / name))
for row in review_files:
    copied.append(copy_text(Path(row['origin']), EXECUTION / 'root-review' / row['path']))
for root in (CAPTURE, OUTER):
    for path in sorted(root.rglob('*'), key=lambda p: len(p.parts), reverse=True):
        os.chmod(path, 0o500 if path.is_dir() else 0o400)
    os.chmod(root, 0o500)
assert all(stat.S_IMODE(path.stat().st_mode) == 0o400 for root in (CAPTURE, OUTER) for path in root.rglob('*') if path.is_file())
assert (archive.stat().st_ino, archive.stat().st_size, archive.stat().st_mtime_ns) == (before.st_ino, before.st_size, before.st_mtime_ns)

ledger = {
    'schema': 1, 'type': 'one_additive_archive_custody_row', 'originPackage': 'readline',
    'aportsCommit': 'a854c03acdac188901fb012f7acbee70a36e8041',
    'recipeSHA256': 'd6ea7771ae1475b0f0843ed543664beba1beea893a99000dbb34ef20878cf4e9',
    'declaredFilename': 'readline-8.3.tar.gz', 'declaredSHA512': receipt['qualifiedArchive']['sha512'],
    'archive': receipt['qualifiedArchive'], 'sourceVersion': '8.3', 'installedPackageVersion': '8.3.3-r1',
    'originalSourceLedger': prior['originalSourceLedger'],
    'precedingAdditiveDelta': {'gitCommit': 'e18bc0373c4f4316cf3165fa585e91613e584f52',
                             'path': str(prior_path.relative_to(WORK)), **identity(prior_path)},
    'receipt': {'path': 'capture/receipt.json', **identity(CAPTURE / 'receipt.json')},
    'previousCustody': 'NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE',
    'currentCustody': 'UNIT7_PRIVATE_ORIGINAL_ARCHIVE_RECIPE_SHA512_VERIFIED',
    'literalChecksumRowAccountingOnly': {'total': 266, 'originalFrozenWithReferencedCustody': 76,
        'withReferencedCustodyBefore': 92, 'withReferencedCustodyAfter': 93,
        'withoutReferencedCustodyBefore': 174, 'withoutReferencedCustodyAfter': 173,
        'archiveFilenameHintsWithoutCustodyBefore': 37, 'archiveFilenameHintsWithoutCustodyAfter': 36},
    'remainingReadlineRecipeInputs': receipt['referenceAuthentication']['otherDeclaredInputsNotCollected'],
    'staticLocalInputsUncollected': 2, 'appendedUpstreamPatchRowsUncollected': 3,
    'appendedSourceLoopEvaluated': False, 'sourceDeclarationsReparsed': False, 'priorSnapshotModified': False,
    'buildInputCompletenessEstablished': False, 'noticeInventoryComplete': False,
    'productAcceptance': False, 'distributionAllowed': False,
}
write_json(EXECUTION / 'ledger-delta.json', ledger)
closure = {
    'schema': 1, 'status': 'ONE_ORIGINAL_READLINE_SOURCE_CUSTODY_OPERATION_CLOSED', 'unit': UNIT,
    'jobID': 'job_67ef132f6b60', 'reviewedAndExecutedControllerCommit': HEAD,
    'collectorSHA256': COLLECTOR, 'planSHA256': PLAN, 'sourceAndPlanUnchanged': True,
    'rootSourceReview': {'path': 'root-review/source-review.json', 'sha256': REVIEW, 'reviewer': '/root'},
    'rootAuthorization': {'path': 'root-review/authorization.json', **identity(ROOT_REVIEW / 'authorization.json')},
    'archive': receipt['qualifiedArchive'], 'receiptSHA256': RECEIPT,
    'requestCount': 1, 'HTTPStatus': 200, 'retries': 0, 'redirects': 0, 'alternateURLs': 0,
    'requestStartedUTC': receipt['requestStartedUTC'], 'requestFinishedUTC': receipt['requestFinishedUTC'],
    'collectorElapsedSeconds': receipt['elapsedSeconds'], 'dispatcherElapsedSeconds': dispatch['elapsedSeconds'],
    'sentinelElapsedSeconds': terminal['job']['duration_s'],
    'timeBudgetsSeconds': {'collectorWork': 570, 'collectorClosure': 30, 'outerProcess': 600, 'sentinelMargin': terminal['job']['timeout_s']},
    'timingScope': 'Source-custody elapsed observations only; no runtime performance measurement.',
    'logicalMembers': len(members), 'memberTypes': dict(sorted(types.items())),
    'physicalHeaders': 173, 'extensionHeaders': 0, 'expandedBytesIncludingHeaders': 8308224,
    'links': 0, 'archiveMembersExtracted': 0, 'archiveGitRevisionAsserted': False,
    'archiveGlobalPAXCommentObserved': receipt['archiveGlobalPAXCommentObserved'],
    'noticeCandidates': receipt['noticeFiles'], 'noticeBytes': 43293, 'noticeInventoryComplete': False,
    'sourceVersion': '8.3', 'installedPackageVersion': '8.3.3-r1', 'remainingDeclaredInputs': 5,
    'peakOwnedAllocatedBytes': receipt['peakStageStorageObservation']['allocatedBytes'],
    'cleanup': {'ownedPID': 35094, 'normallyReaped': True, 'savedLaterPIDObservationAbsent': True,
                'signalsSent': 0, 'temporaryDirectoryEmpty': True, 'path': 'dispatch/cleanup-observation.json',
                'scope': 'Original normal reap plus the already saved root-owned targeted observation; no second process query.'},
    'privateCustodyManifest': {'path': str(CAPTURE / 'custody-manifest.json'), **identity(CAPTURE / 'custody-manifest.json'),
                              'filesExcludingManifestItself': custody['fileCount'],
                              'logicalBytesExcludingManifestItself': custody['logicalBytes'],
                              'allocatedBytesExcludingManifestItself': custody['allocatedBytes']},
    'privateRootsReadOnlyAndPinned': [str(CAPTURE), str(OUTER)],
    'copiedTextEvidence': sorted(copied, key=lambda row: row['path']),
    'stdoutReceiptIdentityComparedSeparately': True, 'rawArchivePublishedToGit': False,
    'rootOwnsArchiveReplicationAndPublication': True, 'rootReviewDirectoryMutated': False,
    'sourceShellEvaluated': False, 'archiveParserReplayedAtCloseout': False, 'sourcePatchesApplied': False,
    'appendedSourceLoopEvaluated': False, 'securityBehaviorOrReproducerExecuted': False,
    'packageOrNativeExecutions': 0, 'signatureVerifications': 0, 'testsExecuted': 0,
    'G0Approved': False, 'productAcceptance': False, 'distributionAllowed': False,
    'legalClearance': False, 'securityClearance': False, 'completeCorrespondingSource': False,
}
write_json(EXECUTION / 'closure.json', closure)
(EXECUTION / 'README.md').write_text('''# UNIT7: original readline 8.3 source custody result

The one authorized original request completed on 2026-12-08 at 23:26:07–23:26:08 UTC. The 3,419,642-byte archive matched the exact frozen Alpine recipe SHA512 before the original bounded archive inspection. Its actual SHA256 is fe5383204467828cd495ee8d1d3c037a7eba1389c22bc6a041f627976f9061cc. There was one HTTP 200 response and no redirect, retry or alternate URL.

Root independently reviewed the frozen source and dispatched collector b7a4fcc3 from clean controller 579a452ef1b8d75661f8226527f3373d410ff212, job job_67ef132f6b60. Exact root review, review reader, source delta, authorization and approved dispatcher are retained with the actual dispatcher and terminal response. The collector stdout's receiptIdentity attachment is compared separately from the byte-exact retained receipt.

The original inspection recorded 173 logical members and 173 physical headers, with no extension headers, over 8,308,224 expanded bytes including headers and padding. No links were present and no members were extracted. Original COPYING (35,147 bytes) and README (8,146 bytes) are retained byte-for-byte as notice candidates. This bounded candidate selection does not establish complete notices or legal clearance. No source Git identity is inferred from the archive.

The collector took 1.560 seconds and the dispatcher 1.884 seconds; these describe source custody, not runtime performance. Peak allocated storage was 11,829,248 bytes. PID 35094 was normally reaped without signals. Root's already saved later targeted observation found the PID absent and the owned temporary directory empty. Closure reused that observation without another process query or host-wide cleanup claim.

The archive remains private, pinned and read-only with the original capture and dispatcher records. The custody manifest includes one whole-file SHA256 read and unchanged inode/size/mtime checks, without gzip/tar parsing or SHA512 replay. This Git directory contains derived records and original text only. No collector/request/job query, source execution, patch application, test, signing or native operation was repeated. Root owns archive replication and publication.

The additive ledger is bound to UNIT6's frozen 92-row checkpoint: referenced literal checksum rows increase from 92 to 93 of 266, leaving 173 unrepresented rows and 36 archive filename hints. Source archive version 8.3 remains distinct from installed readline 8.3.3-r1. Two static local inputs and three appended upstream patch declarations remain uncollected; the append loop was not evaluated. Historical ledgers remain unchanged. Corresponding-source completeness, build/toolchain requirements, complete notices, security, legal, G0, product and distribution acceptance remain open.
''')

entries = []
for path in sorted(EXECUTION.rglob('*')):
    if path.is_file():
        assert not path.is_symlink() and path.suffix not in ('.gz', '.zip', '.apk', '.bin')
        path.read_bytes().decode('utf-8')
        entries.append({'path': str(path.relative_to(EXECUTION)), **identity(path)})
write_json(EXECUTION / 'manifest.json', {'schema': 1, 'unit': UNIT,
    'scope': 'All retained original/derived result text except this manifest itself; binary archive stays private.',
    'files': entries, 'fileCount': len(entries), 'totalBytes': sum(row['bytes'] for row in entries),
    'productAcceptance': False, 'distributionAllowed': False})
assert identity(PREFIX / 'collect_readline_source.py')['sha256'] == COLLECTOR
assert identity(PREFIX / 'plan.json')['sha256'] == PLAN
paths = sorted(path for path in EXECUTION.rglob('*') if path.is_file())
oids = git('hash-object', '-w', '--stdin-paths', data=('\n'.join(str(path) for path in paths) + '\n').encode()).decode().splitlines()
assert len(oids) == len(paths)
git('update-index', '--index-info', data=''.join('100644 ' + oid + '\t' + str(path.relative_to(WORK)) + '\n'
                                             for path, oid in zip(paths, oids)).encode())
assert git('diff', '--cached', '--name-only').decode().splitlines() == sorted(str(path.relative_to(WORK)) for path in paths)
git('diff', '--cached', '--check', '--', str((EXECUTION / 'README.md').relative_to(WORK)),
    str((EXECUTION / 'closure.json').relative_to(WORK)), str((EXECUTION / 'ledger-delta.json').relative_to(WORK)))
git('commit', '-m', 'docs(runtime): retain original readline source custody result')
head = git('rev-parse', 'HEAD').decode().strip()
status = git('status', '--porcelain=v1', '--untracked-files=all').decode()
assert not status.strip() and git('rev-parse', 'HEAD^').decode().strip() == HEAD
print(json.dumps({'head': head, 'parent': HEAD, 'status': status, 'prefix': str(EXECUTION), 'fileCount': len(paths),
    'manifest': identity(EXECUTION / 'manifest.json'), 'receipt': identity(EXECUTION / 'capture/receipt.json'),
    'closure': identity(EXECUTION / 'closure.json'), 'custody': identity(EXECUTION / 'capture/custody-manifest.json'),
    'cleanup': identity(EXECUTION / 'dispatch/cleanup-observation.json'), 'ledgerDelta': identity(EXECUTION / 'ledger-delta.json'),
    'privateFileCount': custody['fileCount'], 'privateLogicalBytes': custody['logicalBytes'],
    'privateAllocatedBytes': custody['allocatedBytes'], 'collectorUnchanged': True, 'planUnchanged': True,
    'archivePrivateAndUnchanged': True, 'rootReviewUnchanged': True}, sort_keys=True))
