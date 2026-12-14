#!/usr/bin/env python3
"""Correct only the reviewer's saved-snapshot path convention, no source rerun."""
import gzip
import hashlib
import json
from pathlib import Path, PurePosixPath

root = Path(__file__).resolve().parents[1]
first_path = root / 'observations/static-bindings.json'
first_raw = first_path.read_bytes()
first = json.loads(first_raw)
raw = (root / 'source-read.json.gz').read_bytes()
snapshot = json.loads(gzip.decompress(raw))
prefix = 'docs/runtime/linux/ordinary-local-source-batch-20261209/'
assert snapshot['prefix'] == prefix
assert snapshot['revision'] == '1b41c57d91f5c14eaff36560eb115fe2b5c9c894'
expected_failed = {'source_blob:' + x['path'] for x in snapshot['files']}
assert {x['check'] for x in first['failedChecks']} == expected_failed
assert len(first['failedChecks']) == 28
assert all(x['passed'] for x in first['checks'] if x['check'] not in expected_failed)
rows = []
for x in snapshot['files']:
    p = PurePosixPath(x['path'])
    b = x['text'].encode('utf-8')
    checks = {
        'relativeSafePath': not p.is_absolute() and str(p) == x['path'] and '..' not in p.parts,
        'size': len(b) == x['bytes'],
        'sha256': hashlib.sha256(b).hexdigest() == x['sha256'],
        'gitBlob': hashlib.sha1(b'blob ' + str(len(b)).encode() + b'\0' + b).hexdigest() == x['gitBlob'],
    }
    rows.append({'relativePath': x['path'], 'qualifiedGitPath': prefix + x['path'], 'bytes': len(b), 'sha256': x['sha256'], 'gitBlob': x['gitBlob'], 'checks': checks})
assert all(all(x['checks'].values()) for x in rows)
result = {
    'schema': 1,
    'status': 'REVIEWER_RELATIVE_PATH_ASSERTION_RESOLVED',
    'originalObservationSHA256': hashlib.sha256(first_raw).hexdigest(),
    'originalObservationUnchanged': True,
    'sourceSnapshotSHA256': hashlib.sha256(raw).hexdigest(),
    'cause': 'The saved source snapshot has one fixed full prefix and per-file relative paths. The original reviewer condition incorrectly required each relative path to begin with the full prefix. All other original checks passed.',
    'correction': 'Join the pinned snapshot prefix to each validated relative path. Independently recheck only the 28 affected byte/SHA/Git-blob identities; reuse the already completed other static comparisons.',
    'unaffectedOriginalChecks': len(first['checks']) - len(first['failedChecks']),
    'resolvedSourceChecks': len(rows),
    'rows': rows,
    'collectorImports': 0,
    'collectorExecutions': 0,
    'testsExecuted': 0,
    'networkRequests': 0,
    'sourceMutation': False,
    'nativeOperations': 0,
    'archivePayloadReads': 0,
}
out = root / 'observations/relative-path-disposition.json'
with out.open('x') as f:
    json.dump(result, f, indent=2, sort_keys=True)
    f.write('\n')
print(json.dumps({'status': result['status'], 'resolvedSourceChecks': len(rows), 'unaffectedOriginalChecks': result['unaffectedOriginalChecks'], 'bytes': out.stat().st_size, 'sha256': hashlib.sha256(out.read_bytes()).hexdigest()}))
