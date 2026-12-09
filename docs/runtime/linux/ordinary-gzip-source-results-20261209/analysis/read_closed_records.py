"""One-off retained-record reader derived from UNIT7 closeout comparisons.

SOURCE PREPARATION ONLY. It must not be invoked before root's STOP/ALL_DONE
terminal handoff. It never opens archive payloads, calls a collector, invokes a
process, issues a request, changes permissions, stages Git files or commits.
"""
from pathlib import Path
import argparse
import collections
import datetime
import hashlib
import json

EXECUTION_HEAD = '18d1247b321f3ac3c159250cff1b94dea9b760bc'
PROFILE_HEAD = '8ed5f6372fe27d7bb2a133411232e8a371f5e5a0'
PREPARATION = Path('/Users/m1/builds/hanlin-linux-four-source-outer-preparation-ff770f81')
PROFILE_PREFIX = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81/docs/runtime/linux/ordinary-gzip-source-batch-20261208')
PROFILES = ['libidn2', 'mpdecimal', 'bzip2', 'ncurses']
PLAN_SHA = {
    'libidn2': 'ab7d61a65cb7afd6bf022f94c8965c4e9285ca7fb674f6ea3dffb4794def4ded',
    'mpdecimal': 'eb06b67da65b3ae113c707ac68b9fba5fd7787c74c6e8de78a32af9f7b359e65',
    'bzip2': '2df31441a2f594f0d441ed3fa31d802e20078b1e937235d0115eea2be2365171',
    'ncurses': '06f55c30935f74738d9131768a1e6c8fd5dfb240a7573f3859f9d59f21e3de8f',
}
OUTER_SHA = {
    'libidn2': 'cdda69f844e1e769aafc97ed3d16d6196de088717e76b98b747bbb47d0bd6b01',
    'mpdecimal': '4f460e0a563d926d0d38a3423b628191aeefad2ef4834995953fad5d27ae35e0',
    'bzip2': 'a74eb2e377a467691e5b1deb529403d0611276701ae90431c33eeba4e0c123ce',
    'ncurses': 'f4bee08b9182b201cde2720c684adc30220c237bf69133dfa187338990245a9c',
}
PEER_SHA = '11e674c3ff5567f02ec3390a228b3107f05b556f29806a54d9a26259eede6fd8'
TEXT_CAP = 8 * 1024 * 1024


def sha(data):
    return hashlib.sha256(data).hexdigest()


def text(path, expected=None):
    path = Path(path)
    # No archive, response body or arbitrary binary can pass this text reader.
    assert path.name not in ('response-body.bin', 'index.signed.gz')
    assert not path.name.endswith(('.tar.gz', '.tgz', '.gz', '.zip', '.bin'))
    assert path.is_file() and not path.is_symlink(), str(path)
    before = path.stat()
    assert 0 <= before.st_size <= TEXT_CAP, str(path)
    data = path.read_bytes()
    after = path.stat()
    assert (before.st_ino, before.st_size, before.st_mtime_ns) == (after.st_ino, after.st_size, after.st_mtime_ns)
    assert len(data) == before.st_size and b'\0' not in data
    data.decode('utf-8')
    identity = {'bytes': len(data), 'sha256': sha(data)}
    if expected is not None:
        assert identity == expected, str(path)
    return data, identity


def record(path, expected=None):
    data, identity = text(path, expected)
    value = json.loads(data)
    assert isinstance(value, dict), str(path)
    return value, identity


def inspect_saved_attempt(spec):
    name = spec['profile']
    assert name in PROFILES
    capture = Path('/Users/m1/builds/hanlin-linux-' + name + '-source-ff770f81-r1')
    outer = Path('/Users/m1/builds/hanlin-linux-' + name + '-profile-dispatch-ff770f81')
    plan, plan_id = record(PROFILE_PREFIX / name / 'plan.json')
    assert plan_id['sha256'] == PLAN_SHA[name]
    binding, _ = record(PREPARATION / (name + '-binding.json'))
    assert binding['executionControllerHEAD'] == EXECUTION_HEAD and binding['profileSourceCommit'] == PROFILE_HEAD
    assert binding['dispatcher']['sha256'] == OUTER_SHA[name]
    assert binding['review']['sha256'] == PEER_SHA
    terminal, terminal_id = record(outer / 'sentinel-job.json', spec['terminalIdentity'])
    dispatch, dispatch_id = record(outer / 'dispatch-result.json', spec['dispatchIdentity'])
    assert terminal['job']['id'] == spec['jobID']
    assert terminal['job']['status'] in ('succeeded', 'failed', 'cancelled', 'timed_out')
    assert json.loads(terminal['job']['output']) == dispatch
    assert dispatch['unit'] == plan['unit'] and dispatch['expectedCommit'] == EXECUTION_HEAD
    assert dispatch['collectorSHA256'] == plan['collectorSHA256']
    assert dispatch['planSHA256'] == PLAN_SHA[name] and dispatch['rootReviewSHA256'] == PEER_SHA
    assert text(outer / 'dispatch.py')[1]['sha256'] == OUTER_SHA[name]
    assert text(outer / 'root-review.json')[1]['sha256'] == PEER_SHA
    for stream in ('collector.stdout', 'collector.stderr'):
        text(outer / stream, dispatch[stream])
    stdout, _ = record(outer / 'collector.stdout')
    receipt_identity = stdout.pop('receiptIdentity', None)
    receipt_path = capture / 'receipt.json'
    if receipt_identity is not None:
        receipt, receipt_id = record(receipt_path, receipt_identity)
        assert spec['receiptIdentity'] == receipt_id and stdout == receipt
    else:
        assert spec.get('receiptIdentity') is None and not receipt_path.exists()
        receipt = stdout
        receipt_id = None
    assert receipt['unit'] == plan['unit'] and receipt['controllerCommit'] == EXECUTION_HEAD
    assert receipt['controllerSHA256'] == plan['collectorSHA256'] and receipt['planSHA256'] == PLAN_SHA[name]
    assert receipt['requestCount'] in (0, 1) and receipt['retries'] == receipt['substitutions'] == 0
    for field in ('productAcceptance', 'distributionAllowed', 'archiveGitRevisionAsserted', 'signatureVerified'):
        assert receipt[field] is False
    for field in ('nativeExecutions', 'packageInstallations', 'archiveMembersExtracted'):
        assert receipt[field] == 0
    result = {
        'profile': name, 'jobID': spec['jobID'], 'terminal': terminal_id, 'dispatch': dispatch_id,
        'receipt': receipt_id, 'collectorStatus': receipt['status'],
        'terminalStatus': terminal['job']['status'], 'outerExit': terminal['job']['exit_code'],
        'collectorExit': dispatch.get('exitCode'), 'requestCount': receipt['requestCount'],
        'outerStartedUTC': dispatch['startedUTC'], 'outerFinishedUTC': dispatch['finishedUTC'],
        'normallyReaped': dispatch['ownedLeaderExited'], 'signals': dispatch['actions'],
        'archivePayloadReadOrHashed': False, 'archiveParserReplayed': False,
        'processOrJobQueried': False, 'requestsRepeated': False,
        'sourceShellOrPatchExecuted': False, 'qualified': False,
    }
    cleanup, cleanup_id = record(outer / 'root-closeout.json', spec['rootCloseoutIdentity'])
    assert cleanup['ownedPID'] == dispatch['pid'] and cleanup['originalLeaderNormallyReaped'] is True
    assert cleanup['postTerminalPSExit'] == 1
    assert cleanup['postTerminalPSStdout'] == cleanup['postTerminalPSStderr'] == ''
    assert cleanup['signals'] == [] and cleanup['temporaryDirectoryEmpty'] is True
    result['savedRootCloseoutObservation'] = {'identity': cleanup_id, 'record': cleanup,
        'scope': 'Original normal reap and root\'s one saved post-terminal observation; no new process query.'}
    expected_status = 'ORIGINAL_' + name.upper() + '_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'
    if receipt['status'] != expected_status:
        assert receipt['status'] == 'FAILED'
        result['failure'] = receipt.get('failure')
        result['http'] = receipt.get('http')
        result['receivedBodyIdentityDeclaredByCollector'] = receipt.get('receivedBodyIdentity', receipt.get('retainedResponseBody'))
        return result
    assert terminal['job']['status'] == 'succeeded' and terminal['job']['exit_code'] == 0
    assert dispatch['exitCode'] == 0 and dispatch['ownedLeaderExited'] and not dispatch.get('outerTimedOut')
    assert dispatch['sourceUnchangedAfter'] and dispatch['planUnchangedAfter']
    assert receipt['requestCount'] == 1 and receipt['http']['status'] == 200
    assert receipt['http']['redirectsFollowed'] == 0
    assert receipt['recipeArchiveSHA512Verified'] and receipt['sourceCustodyQualified']
    assert receipt['sourceVersion'] == plan['originalSourceVersion']
    assert receipt['referenceAuthentication']['otherDeclaredInputCount'] == plan['remainingRecipeInputsNotCollected']
    assert receipt['referenceAuthentication']['installedPackagesInClosedLedger'] == plan['installedPackagesInClosedLedger']
    assert text(capture / 'frozen-plan.json')[1] == plan_id
    assert text(capture / 'reference-bindings.json')[1] == text(PROFILE_PREFIX / name / 'reference-bindings.json')[1]
    archive_identity = receipt['qualifiedArchive']
    assert archive_identity['filename'] == plan['archiveFilename']
    assert archive_identity['privatePath'] == str(capture / plan['archiveFilename'])
    assert archive_identity['sha512'] == plan['expectedSHA512']
    assert 0 < archive_identity['bytes'] <= plan['bounds']['maximumCompressedBytes']
    member_bytes, member_identity = text(capture / 'members.jsonl')
    members = [json.loads(line) for line in member_bytes.decode().splitlines()]
    assert len(members) == receipt['logicalMemberCount'] <= 10000
    assert receipt['physicalTar']['physicalHeaderCountIncludingExtensions'] <= 10000
    assert receipt['expandedBytesIncludingHeadersAndPadding'] <= 64 * 1024 * 1024
    assert len(receipt['noticeFiles']) <= 32
    for notice in receipt['noticeFiles']:
        path = Path(notice['retainedPath'])
        assert not path.is_absolute() and '..' not in path.parts
        text(capture / path, {key: notice[key] for key in ('bytes', 'sha256')})
        assert notice['bytes'] <= 256 * 1024
    assert sum(row['bytes'] for row in receipt['noticeFiles']) == receipt['noticeBytes'] <= 4 * 1024 * 1024
    assert receipt['noticeInventoryComplete'] is False
    result.update({'qualified': True, 'archiveIdentityDeclaredByOriginalCollector': archive_identity,
        'membersRecordIdentity': member_identity, 'logicalMembers': len(members),
        'memberTypesFromSavedRecords': dict(collections.Counter(row['type'] for row in members)),
        'physicalTarFromSavedReceipt': receipt['physicalTar'],
        'expandedBytesFromSavedReceipt': receipt['expandedBytesIncludingHeadersAndPadding'],
        'noticeCandidates': receipt['noticeFiles'], 'noticeBytes': receipt['noticeBytes'],
        'sourceVersion': receipt['sourceVersion'], 'otherDeclaredInputs': plan['remainingRecipeInputsNotCollected'],
        'collectorElapsedSeconds': receipt['elapsedSeconds'], 'outerElapsedSeconds': dispatch['elapsedSeconds'],
        'archiveIdentityIndependentlyRecomputedAtCloseout': False})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root-terminal-spec', type=Path, required=True)
    parser.add_argument('--expected-spec-sha256', required=True)
    args = parser.parse_args()
    spec, identity = record(args.root_terminal_spec)
    assert identity['sha256'] == args.expected_spec_sha256
    assert spec['rootFinalState'] in ('STOP', 'ALL_DONE') and spec['executionControllerHEAD'] == EXECUTION_HEAD
    attempts = spec['attempts']
    assert 1 <= len(attempts) <= 4
    assert [row['profile'] for row in attempts] == PROFILES[:len(attempts)]
    results = [inspect_saved_attempt(row) for row in attempts]
    assert all(row['qualified'] for row in results[:-1])
    for previous, current in zip(results, results[1:]):
        assert datetime.datetime.fromisoformat(previous['outerFinishedUTC']) <= datetime.datetime.fromisoformat(current['outerStartedUTC'])
    if spec['rootFinalState'] == 'ALL_DONE':
        assert len(results) == 4 and results[-1]['qualified']
    else:
        assert not results[-1]['qualified'] or spec.get('rootStoppedBeforeNextOperation') is True
    accepted = sum(row['qualified'] for row in results)
    result = {'schema': 1, 'state': 'RETAINED_RECORDS_READ_ONLY', 'terminalSpec': identity,
        'executionControllerHEAD': EXECUTION_HEAD, 'profileSourceCommit': PROFILE_HEAD,
        'rootFinalState': spec['rootFinalState'], 'attempts': results,
        'savedOuterIntervalsSerialAndOrdered': True,
        'qualifiedLiteralRows': accepted, 'prospectiveAdditiveCoverageOnly': {'before': 93, 'after': 93 + accepted, 'total': 266},
        'originalLedgerMutation': False, 'archivePayloadReads': 0, 'collectorOrOuterExecutions': 0,
        'requests': 0, 'processQueries': 0, 'tests': 0, 'permissionsChanged': False,
        'productAcceptance': False, 'distributionAllowed': False, 'completeCorrespondingSource': False}
    print(json.dumps(result, sort_keys=True, allow_nan=False))


if __name__ == '__main__':
    main()
