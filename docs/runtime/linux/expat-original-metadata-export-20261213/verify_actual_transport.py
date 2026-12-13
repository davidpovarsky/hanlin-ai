#!/usr/bin/env python3
"""Verify saved original Expat receipts and opaque pack; never invoke Git or a collector."""
import base64
import datetime
import hashlib
import json
import pathlib
import struct

ROOT = pathlib.Path(__file__).resolve().parent
ACTUAL = ROOT / 'actual'
ORIGINAL = ROOT / 'originals'

def provider(name):
    value = json.loads((ACTUAL / name).read_text())
    if 'value' in value:
        assert value['status'] == 'fulfilled'
        value = value['value']
    while 'structuredContent' in value:
        value = value['structuredContent']
    assert value['returncode'] == 0
    return value

def identity(path):
    body = path.read_bytes()
    return {'path': str(path), 'bytes': len(body),
            'sha256': hashlib.sha256(body).hexdigest(),
            'gitBlobID': hashlib.sha1(b'blob ' + str(len(body)).encode() + b'\0' + body).hexdigest()}

def retain(name, body):
    path = ACTUAL / name
    if path.exists():
        assert path.read_bytes() == body
    else:
        with path.open('xb') as handle:
            handle.write(body)
    return path

for kind in ['record', 'qualification-source']:
    received = json.loads(provider('readback-' + kind + '.provider.json')['output'])
    for row in received['files']:
        body = base64.b64decode(row['bodyBase64'], validate=True)
        assert len(body) == row['bytes']
        assert hashlib.sha256(body).hexdigest() == row['sha256']
        retain(pathlib.Path(row['path']).name, body)

parts = []
offset = 0
for number in range(4):
    row = json.loads(provider('readback-pack-part-' + str(number) + '.provider.json')['output'])
    body = base64.b64decode(row['bodyBase64'], validate=True)
    assert row['offset'] == offset and len(body) == row['bytes']
    assert hashlib.sha256(body).hexdigest() == row['sha256']
    assert row['wholeBytes'] == 93687
    assert row['wholeSHA256'] == '79e6811d3f887bea4355dd8b3a8a11314afa603f320d5cd8d728bc40bbcb045a'
    parts.append(body)
    offset += len(body)
pack = b''.join(parts)
pack_path = retain('expat-source-objects.pack', pack)

record = json.loads((ACTUAL / 'source-transport.original.json').read_text())
qualifier = json.loads((ACTUAL / 'qualification.original.json').read_text())
binding = json.loads((ORIGINAL / 'donor-refs.original.json').read_text())
closure = json.loads((ORIGINAL / 'donor-closure.original.json').read_text())
contract = json.loads((ORIGINAL / 'donor-entry.original.json').read_text())
q_request = json.loads((ORIGINAL / 'donor-qualification-request.original.json').read_text())['request']
e_request = json.loads((ORIGINAL / 'donor-export-request.original.json').read_text())['request']
assert (ACTUAL / 'export-fixed-git-objects.py').read_bytes() == (ORIGINAL / 'donor-exporter.original.py').read_bytes() == e_request['content'].encode()
assert q_request['content'].encode() == (ORIGINAL / 'donor-qualifier.original.py').read_bytes()
assert (ROOT / 's6/reference-bindings.json').read_bytes() == (ORIGINAL / 'donor-refs.original.json').read_bytes()
assert q_request['env'] == e_request['env'] == contract['invocation']['environment'] == qualifier['effectiveSelectedEnvironment'] == qualifier['expectedSelectedEnvironment']
assert len(e_request['env']) == 10
assert q_request['timeout'] == 100 and e_request['timeout'] == 600 and e_request['cleanup'] is False
for request in [q_request, e_request]:
    assert request['sudo'] is True and request['host_id'] == 'host_d9371d7904a92eba'
    assert request['link_id'] == 'link_6b037fa8537081919acb0c7a2cb11e3e'
assert qualifier['state'] == 'QUALIFIED_FOR_ROOT_SELECTED_FINITE_ENTRY_ONLY'
assert qualifier['exclusiveOutputAbsent'] and qualifier['isBareRepository'] == 'true' and qualifier['objectFormat'] == 'sha1'
assert not qualifier['unexpectedGitEnvironmentKeys'] and not qualifier['unexpectedLocalConfigKeys']
assert all(qualifier['alternateFilesAbsent'].values())
assert set(qualifier['localConfigKeys']) == {'core.repositoryformatversion', 'core.filemode', 'core.bare'}
assert len(qualifier['calls']) == 9
assert all(row['returncode'] == 0 and row['stderrBytes'] == 0 and row['stderr'] == '' for row in qualifier['calls'])
references = [{'bytes': row['bytes'], 'commit': row['gitCommit'], 'gitBlob': row['gitBlobID'], 'path': row['path'], 'sha256': row['sha256']} for row in binding['documents']]
assert references == record['fixedReferences'] and len(references) == 7
assert sum(row['bytes'] for row in references) == 629198
objects = {row['oid']: row for row in record['objects']}
assert len(objects) == len(record['objects']) == record['objectCount'] == 25
assert sum(row['bytes'] for row in objects.values()) == record['objectPayloadBytes'] == 654297
assert all(0 <= row['bytes'] <= 1048576 for row in objects.values())
assert record['objectPayloadBytes'] <= 2097152
known = closure['requiredCommits'] + [row for row in closure['requiredTreePaths'] if row['oid'] is not None]
expected_oids = set()
for row in known:
    assert objects[row['oid']] == {key: row[key] for key in ['bytes', 'oid', 'sha256', 'type']}
    expected_oids.add(row['oid'])
for row in references:
    assert objects[row['gitBlob']] == {'bytes': row['bytes'], 'oid': row['gitBlob'], 'sha256': row['sha256'], 'type': 'blob'}
    expected_oids.add(row['gitBlob'])
new_leaf = [row for oid, row in objects.items() if oid not in expected_oids]
assert len(new_leaf) == 1 and new_leaf[0]['type'] == 'tree'
assert len(record['calls']) == 51
assert all(row['returncode'] == 0 and row['stderrBytes'] == 0 for row in record['calls'])
call_oids = []
for index in range(0, 50, 2):
    size_call, body_call = record['calls'][index:index + 2]
    assert size_call['argv'][:2] == ['cat-file', '-s']
    oid = size_call['argv'][2]
    obj = objects[oid]
    assert body_call['argv'] == ['cat-file', obj['type'], oid]
    assert body_call['stdoutBytes'] == obj['bytes']
    assert size_call['stdoutBytes'] == len(str(obj['bytes'])) + 1
    call_oids.append(oid)
assert set(call_oids) == set(objects) and len(call_oids) == len(set(call_oids))
assert record['calls'][-1]['argv'] == ['pack-objects', '--stdout', '--compression=6', '--no-reuse-delta', '--no-reuse-object']
assert len(pack) == record['pack']['bytes'] == record['calls'][-1]['stdoutBytes'] == 93687
assert len(pack) <= record['maximumPackedBytes'] == 2097152
assert hashlib.sha256(pack).hexdigest() == record['pack']['sha256']
assert pack[:4] == b'PACK' and struct.unpack('>II', pack[4:12]) == (2, 25)
assert hashlib.sha1(pack[:-20]).digest() == pack[-20:]
assert pack[-20:].hex() == record['packTrailerSHA1']
assert record['sourceObjectsReadOnly'] and not record['sourceRefsMutated']
assert not record['collectorOrAuthenticatorExecuted']
assert record['networkCalls'] == record['archiveRequests'] == 0
assert record['sourceRepository'] == contract['nativeRepository'] == qualifier['sourceStore']['path']
assert datetime.datetime.fromisoformat(qualifier['completedAtUTC']) < datetime.datetime.fromisoformat(record['recordedAtUTC'])
q_actual = provider('qualifier-actual.provider.json')
e_actual = provider('exporter-actual.provider.json')
preflight = json.loads(provider('exporter-preflight.provider.json')['output'])
assert preflight['exportOutputAbsent'] and not preflight['sameScopeProcesses']
assert preflight['processQueryReturncode'] == 0 and preflight['processQueryStderr'] == ''
assert preflight['MemAvailableBytes'] > 8 * 1024 ** 3 + 134217728
assert preflight['diskAvailableBytes'] > 4194304
actual_export = json.loads(e_actual['output'])
assert actual_export['objects'] == 25 and actual_export['newCustodyRows'] == actual_export['archiveRequests'] == 0
for field, name in [('pack', 'expat-source-objects.pack'), ('record', 'source-transport.original.json'), ('source', 'export-fixed-git-objects.py')]:
    actual = identity(ACTUAL / name)
    assert actual['bytes'] == actual_export[field]['bytes'] and actual['sha256'] == actual_export[field]['sha256']
result = {
    'schema': 1, 'verifiedAtUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'state': 'ORIGINAL_EXPAT_FINITE_METADATA_EXPORT_AND_EXACT_TRANSFER_VERIFIED',
    'verifierScope': 'Saved receipts, source byte comparison and opaque pack identity only; no Git process, import, collector, archive decoder, tests or network executed by this verifier.',
    'runtimeSourceCommit': 'cd77d76632486db6da6a53f5e1809f29abcf9efa',
    'qualifierRecordedAtUTC': qualifier['recordedAtUTC'], 'exporterRecordedAtUTC': record['recordedAtUTC'],
    'qualifierManagedSeconds': q_actual['duration'], 'exporterManagedSeconds': e_actual['duration'],
    'qualifierCalls': 9, 'exporterCalls': 51, 'allRecordedReturncodesZeroAndStderrEmpty': True,
    'objectCount': 25, 'objectPayloadBytes': 654297, 'fixedReferenceCount': 7, 'fixedReferenceBytes': 629198,
    'knownClosureObjectsMatched': len(expected_oids), 'newlyObservedPackageLeafTree': new_leaf[0],
    'originalExporterAndRequestsByteExact': True, 'selectedEnvironmentFieldCount': 10,
    'pack': identity(pack_path), 'packVersion': 2, 'packTrailerSHA1': record['packTrailerSHA1'],
    'record': identity(ACTUAL / 'source-transport.original.json'),
    'qualification': identity(ACTUAL / 'qualification.original.json'),
    'exporterSelfCopy': identity(ACTUAL / 'export-fixed-git-objects.py'),
    'preflight': preflight,
    'custody': {'accepted': 243, 'total': 266, 'new': 0, 'G0': 'OPEN', 'G1': 'OPEN', 'G6': 'OPEN'},
    'acceptance': {'SOURCE': 'EXACT_ORIGINAL_TRANSPORT_VERIFIED', 'BUILD': 'NOT_RUN', 'NATIVE_METADATA_EXPORT': 'PASS_SCOPED_TO_ORIGINAL_QUALIFIER_AND_EXPORTER', 'NATIVE_PRODUCT': 'NOT_RUN', 'PHYSICAL': 'INDEPENDENT_PAIRED_PID_PGID_ABSENCE_NOT_ESTABLISHED_BY_ORIGINAL_ROUTE', 'TestFlight': 'NOT_RUN'},
    'hostedArchive': 'NOT_ENTERED; root holds further Expat binding because its strict GitHub release route is the same route class that returned PCRE2 HTTP302. No redirect or other policy change authorized.'
}
print(json.dumps(result, indent=2, ensure_ascii=False))
