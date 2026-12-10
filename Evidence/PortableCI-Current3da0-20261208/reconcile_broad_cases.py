"""Read the one original unittest raw output; never import or execute tests."""
from pathlib import Path
import collections
import datetime
import hashlib
import json
import re

H = Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
E = H / 'ci-router-broad-current-candidate01'
W = Path('/mnt/development/projects/worktrees/hanlin-ci-router-source-contracts-3be487f3')

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

prior = json.loads((H / 'ci-router-contract-correction01/FINAL-CASE-LEDGER.json').read_text())
expected = {row['id']: row for row in prior['cases']}
assert len(expected) == len(prior['cases']) == 834
result = json.loads((E / 'RESULT.json').read_text())
raw_path = E / 'ci-router-cache-inputs.log'
assert sha(raw_path) == result['log']['sha256']
text = raw_path.read_text()
lines = text.splitlines()
cut = next((i for i, value in enumerate(lines) if value == '=' * 70), len(lines))
starts = []
for index, value in enumerate(lines[:cut]):
    match = re.match(r'^(test\w+) \(([\w.]+)\)(?: \.\.\. (.*))?$', value)
    if match:
        starts.append((index, match[2], match[3]))
records = []
for pos, (index, identity, tail) in enumerate(starts):
    end = starts[pos + 1][0] if pos + 1 < len(starts) else cut
    block = lines[index:end]
    status = {'ok': 'PASS', 'FAIL': 'FAIL', 'ERROR': 'ERROR'}.get(tail)
    reason = None
    if tail and tail.startswith('skipped '):
        status, reason = 'SKIPPED', tail[len('skipped '):]
    if status is None:
        terminals = [value for value in block if value == 'ok' or value.endswith(' ... ok')]
        if terminals:
            status = 'PASS'
    if status is None:
        status = 'UNRESOLVED_RAW_RECORD'
    records.append({'id': identity, 'status': status, 'line': index + 1, 'endLine': end,
                    'skipReasonRaw': reason, 'header': lines[index]})
for kind, identity in re.findall(r'^(ERROR|FAIL): \w+ \(([\w.]+)\)', text, re.M):
    for row in records:
        if row['id'] == identity:
            row['status'] = kind
counts = collections.Counter(row['id'] for row in records)
duplicates = {identity: count for identity, count in counts.items() if count != 1}
unknown = sorted(set(counts) - set(expected))
missing = sorted(set(expected) - set(counts))
source_cache = {}
for row in records:
    definition = expected.get(row['id'])
    if definition:
        relative = definition['sourcePath']
        if relative not in source_cache:
            source_cache[relative] = sha(W / relative)
        row['sourcePath'] = relative
        row['sourceSHA256'] = source_cache[relative]
        row['sourceMatchesCurrentDefinitionLedger'] = source_cache[relative] == definition['sourceSHA256']
        row['methodASTSHA256'] = definition['methodASTSHA256']
        row['outcomeOrigin'] = 'THIS_BROAD_INVOCATION_ONLY'
        row['previousDispositionForHistoryOnly'] = definition['disposition']
summary = collections.Counter(row['status'] for row in records)
complete = (not duplicates and not unknown and not missing and len(records) == 834
            and all(row.get('sourceMatchesCurrentDefinitionLedger') is True for row in records)
            and summary.get('UNRESOLVED_RAW_RECORD', 0) == 0)
ledger = {'schemaVersion': 1, 'createdUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
          'sourceCommit': result['sourceCommit'], 'rawPath': str(raw_path), 'rawSHA256': sha(raw_path),
          'resultSHA256': sha(E / 'RESULT.json'), 'commandStatus': result['status'],
          'expectedDefinitions': len(expected), 'actualUniqueIdentities': len(counts),
          'actualRecordCount': len(records), 'actualStatusCounts': dict(summary),
          'duplicateIdentities': duplicates, 'unexpectedIdentities': unknown,
          'expectedButMissingIdentities': missing, 'exactCurrentSetReconciled': complete,
          'reportedSummary': result['summary'], 'terminalSummary': result['terminalSummary'],
          'historicalResultsUsedAsCurrentOutcomes': 0, 'testsExecutedByThisParser': 0,
          'definitionLedgerSHA256': sha(H / 'ci-router-contract-correction01/FINAL-CASE-LEDGER.json'),
          'definitionReuseScope': 'Identity/source metadata only; every outcome comes from this exact broad raw log.',
          'cases': records}
with (E / 'UNIQUE-CASE-LEDGER.json').open('x') as stream:
    json.dump(ledger, stream, indent=2)
    stream.write('\n')
print(json.dumps({'ledgerSHA256': sha(E / 'UNIQUE-CASE-LEDGER.json'), 'bytes': (E / 'UNIQUE-CASE-LEDGER.json').stat().st_size,
                  'counts': dict(summary), 'unique': len(counts), 'complete': complete,
                  'duplicates': duplicates, 'unknown': unknown, 'missing': missing}))
