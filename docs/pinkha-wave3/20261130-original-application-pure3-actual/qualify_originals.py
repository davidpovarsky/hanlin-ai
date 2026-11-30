import hashlib
import json
import stat
from pathlib import Path

OUT = Path(__file__).resolve().parent
ROOT = OUT.parent / 'app-carrier-pure3-actual1'
REVIEW = Path('/workspace/scratch/ae335eba85e3/root_carrier_review1')
NAMES = ['controller.original.py', 'original.log', 'policy.json', 'process-exit.json',
         'receipt.json', 'result.json', 'source/original_application_test_hooks.py',
         'source/original_store_transport.py', 'source/source-inputs.json',
         'source/test_original_application_admission.py', 'source-after.json', 'source-before.json']

def whole(path):
    a = path.lstat()
    assert stat.S_ISREG(a.st_mode) and a.st_nlink == 1 and 0 <= a.st_size <= 1024 * 1024
    b = path.read_bytes()
    z = path.lstat()
    assert tuple(getattr(a, k) for k in ('st_dev', 'st_ino', 'st_mode', 'st_uid', 'st_gid',
                                       'st_nlink', 'st_size', 'st_mtime_ns', 'st_ctime_ns')) == tuple(
        getattr(z, k) for k in ('st_dev', 'st_ino', 'st_mode', 'st_uid', 'st_gid',
                               'st_nlink', 'st_size', 'st_mtime_ns', 'st_ctime_ns'))
    assert len(b) == a.st_size
    return b, {'bytes': len(b), 'sha256': hashlib.sha256(b).hexdigest(),
               'gitBlob': hashlib.sha1(b'blob ' + str(len(b)).encode() + b'\0' + b).hexdigest()}

raw = {}
rows = []
for name in NAMES:
    raw[name], pin = whole(ROOT / name)
    rows.append({'path': name, 'localPath': str(ROOT / name), 'mode': '100644', **pin})
assert len(rows) == 12 and sum(row['bytes'] for row in rows) == 78573
receipt = json.loads(raw['receipt.json'])
result = json.loads(raw['result.json'])
exit_record = json.loads(raw['process-exit.json'])
before = json.loads(raw['source-before.json'])
assert raw['source-before.json'] == raw['source-after.json']
assert hashlib.sha256(raw['receipt.json']).hexdigest() == '1e1a3af9e6fc03a2ea0c4cd8a6ee22aeb00147bd522a28a7a0f1281c3bb22e16'
assert receipt['status'] == 'PASS_THREE_NEW_PURE_ORIGINAL_APPLICATION_ADMISSIONS_ONLY'
assert receipt['sourceUnchanged'] is True and receipt['exitCode'] == exit_record['exitCode'] == 0
assert receipt['pid'] == exit_record['pid'] and exit_record['actualMethods'] == result['testsRun'] == 3
assert not result['failures'] and not result['errors'] and not result['skipped']
assert result['expectedFailures'] == result['unexpectedSuccesses'] == 0 and result['successful'] is True
assert receipt['policy']['wallSeconds'] == 60 and receipt['policy']['addressSpaceBytes'] == 536870912
assert receipt['policy']['ownedBytes'] == receipt['policy']['fileBytes'] == 8388608
assert receipt['audit']['networkAttempts'] == receipt['audit']['processAttempts'] == 0
assert receipt['audit']['denied'] == [] and receipt['childrenBefore'] == receipt['childrenAfter'] == []
assert len(receipt['childObservations']) == 2
assert all(row['status'] == 'NO_CHILDREN_ECHILD' and row['errno'] == 10
           and row['reapingRequested'] is False for row in receipt['childObservations'])
assert receipt['fixtureDirectoriesRemaining'] == []
assert receipt['productAcceptance'] is False and receipt['swiftTests'] == receipt['simulatorTests'] == receipt['remoteCalls'] == 0
assert len(result['events']) == 6
for index, method in enumerate(receipt['selectedMethods']):
    first, last = result['events'][2 * index:2 * index + 2]
    assert first['event'] == 'started' and last['event'] == 'passed'
    assert first['id'] == last['id'] == 'test_original_application_admission.OriginalApplicationAdmissionTests.' + method
for name, pin in before['staged'].items():
    data, actual = whole(ROOT / 'source' / name)
    assert all(actual[key] == pin[key] == before['frozen'][name][key] for key in ('bytes', 'sha256', 'gitBlob'))
assert rows[0]['gitBlob'] == receipt['controllerOriginal']['gitBlob'] == 'b15bbdbf72098c6c359bd74496487bee1e4fc8ba'
review_rows = []
for name in ('pure3-source-review.json', 'pure3-actual-review.json'):
    _, pin = whole(REVIEW / name)
    review_rows.append({'path': 'root-review/' + name, 'localPath': str(REVIEW / name), 'mode': '100644', **pin})
qualification = {'schema': 'hanlin-original-application-pure3-original-custody-v1',
    'status': 'PASS_EXISTING_THREE_NEW_PURE_BOUNDARY_ORIGINALS',
    'originalExecutionOwner': '/root', 'newTestExecutionByThisReader': False,
    'receipt': next({k: row[k] for k in ('bytes', 'sha256', 'gitBlob')} for row in rows if row['path'] == 'receipt.json'),
    'actualMethods': receipt['selectedMethods'], 'tests': 3, 'passed': 3, 'failed': 0,
    'originalElapsedSeconds': receipt['durationSeconds'], 'originalExitCode': 0,
    'sourceBeforeAfterWhole': 'IDENTICAL', 'inputBodies': 4,
    'positiveNoChildObservations': 2, 'networkAttempts': 0, 'processAttempts': 0,
    'originalBounds': receipt['policy'], 'originalPayloads': rows, 'rootReviewPayloads': review_rows,
    'originalPayloadCount': 12, 'originalPayloadBytes': 78573,
    'scope': 'Compiled-identifier, literal-result, and closed old-writer-origin admission predicates only.',
    'appSwiftSimulatorMigrationOrProductAcceptance': False, 'refsChanged': False}
(OUT / 'qualification.json').write_text(json.dumps(qualification, ensure_ascii=False, indent=2) + '\n')
(OUT / 'publication-plan.json').write_text(json.dumps(rows + review_rows, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({'status': qualification['status'], 'originalPayloads': 12, 'originalBytes': 78573,
                  'testsReplayed': 0, 'candidateImports': 0, 'rootReviews': 2}))
