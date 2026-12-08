"""Derive a finite identity admission fixture from closed independent evidence.

No index enumeration, dependency resolution, downloads, or guest execution.
"""
import hashlib
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / 'compatibility-source'
EXPECTED = {
    'observation.json': '32d73de0b8695e044307326b1b1ad561cc4d5c77d31486392f377f3f8a2d6264',
    'zero-disposition/disposition.json': 'c66d76906ec2356afdd32532cbc56d02299320144373ce180bf8bcefcd3591c9',
}


def read(name):
    data = (HERE / 'metadata-review' / name).read_bytes()
    assert hashlib.sha256(data).hexdigest() == EXPECTED[name]
    return json.loads(data)


observation = read('observation.json')
disposition = read('zero-disposition/disposition.json')
assert observation['status'] == 'METADATA_BINDING_BLOCKED'
assert disposition['status'] == 'UNIQUE_METADATA_BINDING_FOR_ALL40_AFTER_ZERO_SERIALIZER_DISPOSITION'
assert disposition['initialObservation']['sha256'] == EXPECTED['observation.json']
assert disposition['unresolvedMetadataDifferences'] == []
assert observation['fullIndexRecordCount'] == 28524
assert len(observation['packages']) == len(disposition['packageBindings']) == 40
fields = ('name', 'version', 'architecture', 'repository', 'indexControlChecksum',
          'downloadURL', 'archiveBytesFromMetadata', 'installedBytesFromMetadata',
          'recordTextSHA256')


def identity(row):
    return {key: row[key] for key in fields}


packages = []
for row in observation['packages']:
    name = row['requestedBareName']
    final = next(p for p in disposition['packageBindings'] if p['name'] == name)
    assert row['directNameRecordCount'] == final['directNameRecordCount'] == 1
    direct = identity(row['directNameCandidates'][0])
    assert direct['name'] == name
    for key in fields[:-1]:
        assert final[key] == direct[key]
    assert final['directRecordTextSHA256'] == direct['recordTextSHA256']
    aliases = []
    if row['alternateProvidedNameCandidates']:
        assert name == 'nodejs' and len(row['alternateProvidedNameCandidates']) == 1
        alternate = disposition['onlyAlternateProvider']
        assert alternate['declaredToken'] == name
        assert alternate['providerPriorityUsedToJustifyExclusion'] is False
        aliases.append(dict(declared_token=name, candidate=identity(alternate['actualPackage']),
                            exclusion='original-query.c:738-different-actual-package-name'))
    assert row['samePackageProvidedNameDeclarations'] == []
    packages.append(dict(name=name, direct_candidates=[direct], excluded_aliases=aliases))

indexes = {}
for row in observation['indexes']:
    indexes[row['repository']] = dict(archive=row['archive'], plaintext=row['plaintext'],
        authentication_receipt=row['authenticationReceipt'], record_count=row['recordCount'])

proof = dict(schema=1, purpose='exact-original-apk-nonrecursive-bare-name-fetch',
    input_closure_sha256=observation['snapshotClosureSHA256'],
    apk_tools_source_revision=observation['originalSource']['revision'],
    apk_executable_sha256='2e91fc38c6409730c340d7979104cde549f6171b09fc0c159487d1ada06d4bca',
    original_source_sha256=observation['originalSource']['fileSHA256'],
    original_selector='default-nonrecursive-exact-name-no-state',
    repositories_sha256=hashlib.sha256(b'v2 https://dl-cdn.alpinelinux.org/alpine/v3.25/main\nv2 https://dl-cdn.alpinelinux.org/alpine/v3.25/community\n').hexdigest(),
    metadata_reviews_sha256=EXPECTED,
    indexes=indexes, complete_index_record_count=28524, selected_package_count=40,
    packages=sorted(packages,key=lambda p:p['name']),
    historical_selection=dict(run_id=observation['runID'],
        original_solver_admission_sha256='9c5879de5d5be37b288fb9975443f515cf1428730ee65f52027a9f0cb407ec2a',
        original_query_stdout_sha256='146b61bcb9ea7d57e4f562f68df389b41ee123bb791865b3ffe33c798b2f0f06',
        scope='Metadata derivation only; a successor must bind its own actual solver output.'),
    original_apk_alone_resolves_dependencies=True,
    ignored_alias_count=1, payload_sha256='NOT_DOWNLOADED',
    future_execution_authorized=False)
data = (json.dumps(proof,indent=2,sort_keys=True)+'\n').encode()
target = SOURCE / 'compatibility' / 'fetch-name-bindings.json'
assert not target.exists()
target.write_bytes(data)
print(json.dumps(dict(path=str(target),bytes=len(data),sha256=hashlib.sha256(data).hexdigest())))
