"""Read frozen bytes and logs only; never import or execute the reviewed code."""
from pathlib import Path
import hashlib
import json
import re
import stat
from datetime import datetime, timezone

BASE = Path(__file__).resolve().parent
ROOT = BASE / 'readset'
OUT = BASE / 'publication'
OUT.mkdir(exist_ok=True)
checks = []

def sha(data):
    return hashlib.sha256(data).hexdigest()

def check(name, condition, evidence=None):
    checks.append({'name': name, 'passed': bool(condition), 'evidence': evidence})
    if not condition:
        raise AssertionError(name)

def put(name, obj):
    data = (json.dumps(obj, indent=2, ensure_ascii=False) + '\n').encode()
    path = OUT / name
    if path.exists():
        assert path.read_bytes() == data, 'refuse changed existing evidence'
    else:
        with path.open('xb') as f:
            f.write(data)
        path.chmod(0o644)
    return {'path': name, 'bytes': len(data), 'sha256': sha(data), 'mode': '0644'}

manifest_bytes = (ROOT / 'MANIFEST.json').read_bytes()
manifest = json.loads(manifest_bytes)
check('frozenManifestIdentity', sha(manifest_bytes) == '1313037db14e3a3ffe106b484eb3212fd6f7f4af8fe249e1a43245a6eff6c323')
observed = []
for row in manifest['files']:
    path = ROOT / row['path']
    info = path.lstat()
    data = path.read_bytes()
    actual = {'path': row['path'], 'bytes': len(data), 'sha256': sha(data), 'mode': format(stat.S_IMODE(info.st_mode), '04o')}
    check('payload:' + row['path'], stat.S_ISREG(info.st_mode) and actual == row, actual)
    observed.append(actual)
check('payloadTotals', len(observed) == manifest['fileCount'] == 22 and sum(x['bytes'] for x in observed) == manifest['payloadBytes'] == 106591)

service_path = 'Packages/HanlinExpoUI/src/miniapp-actions.ts'
test_path = 'Packages/HanlinExpoUI/tests/miniapp-actions.test.mjs'
old = (ROOT / 'original' / service_path).read_bytes()
new = (ROOT / 'source' / service_path).read_bytes()
old_test = (ROOT / 'original' / test_path).read_bytes()
new_test = (ROOT / 'source' / test_path).read_bytes()
added = (ROOT / 'ADDED-TESTS.mjs.txt').read_bytes()
reverse = json.loads((ROOT / 'REVERSAL.json').read_bytes())['literalReverse']
before = reverse['replace'].encode()
after = reverse['find'].encode()
check('uniqueCatchReplacement', old.count(before) == 1 and new.count(after) == 1)
check('wholeServiceReverse', new.replace(after, before, 1) == old)
old_prefix, old_suffix = old.split(before)
new_prefix, new_suffix = new.split(after)
check('prefixAndEntireCompletionSuffixExact', old_prefix == new_prefix and old_suffix == new_suffix,
      {'prefixSHA256': sha(old_prefix), 'suffixSHA256': sha(old_suffix)})
check('capturedIdentityAndSnapshotBeforeChange', all(x in old_prefix for x in [b'const invocationID = request.id;', b'const deliveryID = request.deliveryID;', b'const snapshot = snapshotJSONValue(value);']))
check('completionAndACKAfterChange', all(x in old_suffix for x in [b"invoke<unknown>('actions.complete', response)", b'ack.id !== invocationID', b'ack.deliveryID !== deliveryID', b"ack.disposition !== 'completed'", b"ack.disposition !== 'cancelled'"]))
check('originalTestPrefixAndExactSuffix', len(old_test) == 17366 and len(added) == 2838 and new_test == old_test + added)
check('identicalBaselineAndCandidateTests', (ROOT / 'test-before-product-edit' / test_path).read_bytes() == new_test)
methods = lambda data: re.findall(r"^test\('([^']+)'", data.decode(), re.M)
old_methods = methods(old_test)
new_methods = methods(new_test)
added_methods = methods(added)
check('methodMembershipPreserved', len(old_methods) == 17 and len(added_methods) == 4 and new_methods == old_methods + added_methods)

git_read = json.loads((ROOT / 'PEER-GIT-READ.json').read_bytes())
commands = git_read['commands']
check('recordedGitReadsSucceeded', all(x['exit'] == 0 for x in commands))
check('recordedGitHEADIsExactBase', commands[0]['stdout'].strip() == manifest['baseCommit'])
check('liveStagedProductDiffEqualsFrozenPatch', commands[2]['stdout'].encode() == (ROOT / 'PRODUCT.patch').read_bytes())
check('recordedOriginalAndLiveBytesExact', git_read['baseOriginalsExact'] is True and git_read['liveTwoFilesExact'] is True)
git_blob = lambda data: hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
for path, data in [(service_path, old), (test_path, old_test)]:
    check('baseGitOID:' + path, ('100644 blob ' + git_blob(data) + '\t' + path + '\n') in commands[3]['stdout'])

def parse_log(data):
    text = data.decode()
    initial = text.split('\nℹ tests ', 1)[0]
    outcomes = []
    parent = None
    for line in initial.splitlines():
        if line.startswith('▶ '):
            parent = line[2:]
            continue
        match = re.fullmatch(r'( *)([✔✖]) (.+) \(([0-9.]+)ms\)', line)
        if not match:
            continue
        indent, symbol, name, elapsed = match.groups()
        is_nested = bool(indent)
        if is_nested:
            assert parent is not None
        outcome = {'id': parent + ' / ' + name if is_nested else name,
                   'name': name, 'parent': parent if is_nested else None,
                   'nested': is_nested, 'status': 'PASS' if symbol == '✔' else 'FAIL',
                   'reportedMilliseconds': float(elapsed)}
        outcomes.append(outcome)
        if not is_nested:
            parent = None
    counts = {name: int(number) for name, number in re.findall(r'^ℹ (tests|suites|pass|fail|cancelled|skipped|todo) (\d+)$', text, re.M)}
    return outcomes, counts

ledgers = {}
for label, source in [('baseline01', old), ('focused01', new)]:
    receipt = json.loads((ROOT / label / 'RESULT.json').read_bytes())
    stdout = (ROOT / label / 'stdout.log').read_bytes()
    stderr = (ROOT / label / 'stderr.log').read_bytes()
    rows, counts = parse_log(stdout)
    check(label + ':rawHashes', sha(stdout) == receipt['stdoutSHA256'] and sha(stderr) == receipt['stderrSHA256'])
    check(label + ':sourceAndSameTestBinding', receipt['files'] == [{'path': service_path, 'sha256': sha(source)}, {'path': test_path, 'sha256': sha(new_test)}])
    check(label + ':reportedCountsMatchParsed', counts == receipt['reportedNodeCounts'] and len(rows) == counts['tests'] and sum(x['status'] == 'PASS' for x in rows) == counts['pass'] and sum(x['status'] == 'FAIL' for x in rows) == counts['fail'])
    check(label + ':uniqueCaseIdentities', len({x['id'] for x in rows}) == len(rows))
    check(label + ':originalTimeAndNoReplayClaim', receipt['outerTestSeconds'] == 15 and receipt['timeoutOccurred'] is False and receipt['nativeSwift'] == 'NOT_RUN' and receipt['externalService'] is False)
    ledgers[label] = {'resultSHA256': sha((ROOT / label / 'RESULT.json').read_bytes()), 'stdoutSHA256': sha(stdout), 'argv': receipt['argv'], 'exitCode': receipt['exitCode'], 'counts': counts, 'cases': rows}

baseline = ledgers['baseline01']
candidate = ledgers['focused01']
check('baselineFourOnlyNoFailureFooterDoubleCount', len(baseline['cases']) == 4 and [x['name'] for x in baseline['cases']] == added_methods and [x['status'] for x in baseline['cases']] == ['FAIL', 'FAIL', 'FAIL', 'PASS'] and baseline['exitCode'] == 1)
top = [x['name'] for x in candidate['cases'] if not x['nested']]
nested = [x for x in candidate['cases'] if x['nested']]
check('currentCandidateThirtySevenPass', len(candidate['cases']) == 37 and candidate['counts']['pass'] == 37 and candidate['counts']['fail'] == 0 and candidate['exitCode'] == 0)
check('candidateExactlyTwentyOneTopAndSixteenNested', top == new_methods and len(top) == 21 and len(nested) == 16)
check('candidateAllOriginalThirtyThreeOutcomesPresent', sum(x['name'] in old_methods and not x['nested'] for x in candidate['cases']) + len(nested) == 33 and all(x['parent'] in old_methods for x in nested))

put('CASE-LEDGER.json', {'kind': 'INDEPENDENT_PARSE_OF_RETAINED_NODE_OUTPUT_NO_REPLAY', 'baselineFailureFooterExcludedFromCaseCounts': True, 'ordinaryTextFourVariantsRemainOneTopLevelMethod': True, 'runs': ledgers})
put('INPUT-BINDINGS.json', {'baseCommit': manifest['baseCommit'], 'sourceDirectory': '/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/expo-action-error-display-source01', 'manifestSHA256': sha(manifest_bytes), 'files': observed, 'gitReadSHA256': sha((ROOT / 'PEER-GIT-READ.json').read_bytes()), 'servicePrefixSHA256': sha(old_prefix), 'serviceSuffixSHA256': sha(old_suffix)})
put('STATIC-CHECKS.json', {'kind': 'INDEPENDENT_BYTES_STRING_AND_RETAINED_LOG_CHECKS', 'atUTC': datetime.now(timezone.utc).isoformat(), 'reviewedCodeExecuted': False, 'nodeSwiftTestsExecuted': False, 'checks': checks, 'allPassed': all(x['passed'] for x in checks)})
print(json.dumps({'checks': len(checks), 'allPassed': True, 'baseline': baseline['counts'], 'candidate': candidate['counts'], 'publication': str(OUT)}))
