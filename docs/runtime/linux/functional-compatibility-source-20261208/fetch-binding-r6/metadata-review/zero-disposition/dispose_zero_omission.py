"""Dispose only two observed zero-field differences; no full-index rescan."""
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import subprocess

BASE = Path('/Users/m1/builds/hanlin-linux-compatibility-uniqueness-r5-ff770f81')
OUT = BASE / 'zero-disposition'
REPO = Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
RUN = Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r5')
R5 = '8d2a4be9ab848b07576cf22d5d0047ba76279c7f'
OBSERVATION_SHA = '32d73de0b8695e044307326b1b1ad561cc4d5c77d31486392f377f3f8a2d6264'
QUERY_SHA = '0eefb3339d1fcd3b257b619f034493d3cbe80aec93963fd6554932ca045e945a'
CONTRACT_SHA = '6b65e13ae1b73ad525f7dde914e1d582a93910ae66fa19b61483feacae691c6e'
INPUTS = []

def sha(b):
    return hashlib.sha256(b).hexdigest()

def read(path, expected):
    assert path.is_file() and not path.is_symlink() and path.stat().st_size <= 256 * 1024, path
    b = path.read_bytes()
    assert sha(b) == expected, (path, sha(b))
    INPUTS.append({'path': str(path), 'bytes': len(b), 'sha256': sha(b)})
    return b

def excerpt(lines, first, last):
    return {'firstLine': first, 'lastLine': last, 'text': '\n'.join(lines[first-1:last])}

def main():
    assert not OUT.exists(), 'Immutable supplement already exists'
    observation = json.loads(read(BASE/'observation.json', OBSERVATION_SHA))
    read(BASE/'manifest.json', '0bb0c7054fb3a18f5044eee373669eb36f88f0e67e87d0cae4455e433f10726c')
    query_path = REPO/'docs/runtime/linux/functional-compatibility-source-20261208/cli-references/original/src/query.c'
    source = read(query_path, QUERY_SHA).decode().splitlines()
    assert '#define FIELD_SERIALIZE_NUMERIC(_f, _val)' in source[360]
    assert 'if (_val) FIELD_SERIALIZE(_f, apk_ser_numeric(ser, _val, 0));' in source[360]
    assert 'FIELD_SERIALIZE_NUMERIC(APK_Q_FIELD_INSTALLED_SIZE, pkg->installed_size);' in source[385]
    assert 'if (p->pkg->name != name) continue;' in source[737]
    contract_path = 'Scripts/Runtime/linux-poc/compatibility_contract.py'
    contract = subprocess.run(['git', '--no-optional-locks', 'show', R5+':'+contract_path],
                              cwd=REPO, capture_output=True, check=True, timeout=15).stdout
    assert sha(contract) == CONTRACT_SHA
    INPUTS.append({'commit': R5, 'path': contract_path, 'bytes': len(contract), 'sha256': sha(contract)})
    contract_lines = contract.decode().splitlines()
    assert 'value = row.get(field,0)' in contract_lines[265]
    assert 'type(value) is int and value >= 0 and value == expected[key]' in contract_lines[266]
    raw_query = json.loads(read(RUN/'raw/apk-query.stdout',
                               '146b61bcb9ea7d57e4f562f68df389b41ee123bb791865b3ffe33c798b2f0f06'))
    query = {row['name']: row for row in raw_query}
    assert len(query) == len(raw_query) == 56
    expected_ambiguities = [{'name': n, 'failures': ['Original query mismatch: installed-size']}
                            for n in ['pyc', 'python3-pyc']]
    assert observation['status'] == 'METADATA_BINDING_BLOCKED'
    assert observation['ambiguities'] == expected_ambiguities
    assert observation['selectedPackageCount'] == observation['uniqueDirectNameCount'] == 40
    assert observation['fullIndexRecordCount'] == 28524
    assert observation['unqualifiedProviderTokens'] == []
    assert observation['selectedNamesWithAlternateProviders'] == ['nodejs']
    rows = {row['requestedBareName']: row for row in observation['packages']}
    assert len(rows) == len(observation['packages']) == 40
    resolutions = []
    decisions = []
    for name, row in rows.items():
        assert row['directNameRecordCount'] == len(row['directNameCandidates']) == 1
        assert row['originalQuery'] == query[name]
        if name in ('pyc', 'python3-pyc'):
            assert row['failures'] == ['Original query mismatch: installed-size']
            assert 'installed-size' not in query[name]
            assert type(row['directNameCandidates'][0]['installedBytesFromMetadata']) is int
            assert row['directNameCandidates'][0]['installedBytesFromMetadata'] == 0
            assert row['originalSolverSelection']['installedBytesFromMetadata'] == 0
            resolutions.append({'name': name, 'observedJSONField': 'ABSENT',
                'indexInstalledBytes': 0, 'catalogAndSolverInstalledBytes': 0,
                'originalSerializer': 'query.c:361 emits only nonzero numeric values; line386 uses that macro',
                'existingContract': 'Frozen R5 compatibility_contract.py:265-267 normalizes omitted numeric size to0 and requires exact metadata equality',
                'disposition': 'EXPECTED_ORIGINAL_ZERO_OMISSION',
                'changesToRawQueryOrInitialObservation': False})
        else:
            assert not row['failures'] and row['metadataUniqueBeforeBareNameFetch'] is True
        direct = row['directNameCandidates'][0]
        assert direct['architecture'] == 'aarch64'
        decisions.append({'name': name, 'directNameRecordCount': 1,
            'version': direct['version'], 'architecture': direct['architecture'],
            'repository': direct['repository'], 'indexControlChecksum': direct['indexControlChecksum'],
            'downloadURL': direct['downloadURL'], 'archiveBytesFromMetadata': direct['archiveBytesFromMetadata'],
            'installedBytesFromMetadata': direct['installedBytesFromMetadata'],
            'directRecordTextSHA256': direct['recordTextSHA256'],
            'literalAlternateProviderCount': row['alternateProvidedNameRecordCount'],
            'metadataUniquelyBoundWithinClosedSnapshot': True})
    aliases = rows['nodejs']['alternateProvidedNameCandidates']
    assert len(aliases) == 1 and aliases[0]['declaredToken'] == 'nodejs'
    alias = aliases[0]
    assert alias['declaredOperator'] == alias['declaredVersion'] == ''
    assert alias['actualPackage']['name'] == 'nodejs-current'
    assert alias['actualPackage']['version'] == '26.13.1-r2'
    result = {'schemaVersion': 1, 'observer': '/root/mac2_inventory',
        'conversation': 'conv-ff770f81be75451e8b0afb40f1d7e7da',
        'observedUTC': datetime.now(timezone.utc).isoformat(),
        'status': 'UNIQUE_METADATA_BINDING_FOR_ALL40_AFTER_ZERO_SERIALIZER_DISPOSITION',
        'scope': 'Source-backed adjudication of the two recorded omitted-zero differences only; retained observation supplies the exhaustive index enumeration',
        'initialObservation': {'path': str(BASE/'observation.json'), 'sha256': OBSERVATION_SHA,
            'statusUnchanged': 'METADATA_BINDING_BLOCKED', 'rewritten': False},
        'originalSourceRevision': '06d2fcf249ff45257f695d422c00aca108c4fb23',
        'sourceCommit': R5, 'snapshotClosureSHA256': observation['snapshotClosureSHA256'],
        'inputs': INPUTS, 'fullIndexRecordCountFromRetainedObservation': 28524,
        'selectedPackageCount': 40, 'metadataUniqueCountAfterDisposition': 40,
        'resolvedRepresentations': resolutions, 'unresolvedMetadataDifferences': [],
        'packageBindings': decisions,
        'onlyAlternateProvider': {'declaredToken': 'nodejs', 'actualPackage': alias['actualPackage'],
            'sourceDisposition': 'EXCLUDED by original query.c:738 because actual package name nodejs-current differs from requested interned name nodejs',
            'providerPriorityUsedToJustifyExclusion': False,
            'sourceProofScope': 'Original nonrecursive exact-name matcher; does not transfer to recursive/search/allmatches modes'},
        'sourceExcerpts': {'query.c': [excerpt(source, 353, 362), excerpt(source, 379, 388), excerpt(source, 732, 745)],
            'compatibility_contract.py': [excerpt(contract_lines, 260, 267)]},
        'totalsFromRetainedObservation': observation['totals'],
        'conditionsForLaterBareNameFetch': [
            'A new execution must independently retain its own original solver/admission output; this report does not transfer R5 runtime acceptance.',
            'Require its selected set/version/arch/control checksum/URL/archive size to equal this qualified snapshot/catalog and original solver solution.',
            'Rebind both exact full signed-index archive hashes and repository bytes immediately before the original nonrecursive bare-name fetch; reject any drift or multiplicity.',
            'Keep original package verification plus complete downloaded archive hashes/size/control identity checks before any install; no payload is downloaded or accepted here.'],
        'controlChecksumMeaning': 'APKINDEX Q1 control checksum, not whole APK SHA256; archive SHA256 remains NOT_DOWNLOADED',
        'fullIndexEnumerationRepeated': False, 'originalSignatureVerificationRepeated': False,
        'ownerModulesImportedOrTestsRun': False, 'alternateSolverExecuted': False,
        'networkRequests': 0, 'nativeOrGuestExecution': False, 'packageDownloadOrInstall': False,
        'fetchSuccessProved': False, 'runtimeAcceptance': False, 'productAcceptance': False,
        'distributionAllowed': False}
    OUT.mkdir()
    (OUT/'disposition.json').write_text(json.dumps(result, indent=2, sort_keys=True)+'\n')
    (OUT/'dispose_zero_omission.py').write_bytes(Path(__file__).read_bytes())
    manifest = {'schemaVersion': 1, 'scope': 'Immutable supplement to existing observation; original receipt and source remain unchanged',
        'priorManifestSHA256': '0bb0c7054fb3a18f5044eee373669eb36f88f0e67e87d0cae4455e433f10726c',
        'files': [{'path': n, 'bytes': (OUT/n).stat().st_size, 'sha256': sha((OUT/n).read_bytes())}
                  for n in ('disposition.json', 'dispose_zero_omission.py')]}
    (OUT/'manifest.json').write_text(json.dumps(manifest, indent=2, sort_keys=True)+'\n')
    for name in ('disposition.json', 'dispose_zero_omission.py', 'manifest.json'):
        (OUT/name).chmod(0o444)
    assert sha((BASE/'observation.json').read_bytes()) == OBSERVATION_SHA
    print(json.dumps({'directory': str(OUT), 'status': result['status'], 'selectedPackageCount': 40,
        'metadataUniqueCountAfterDisposition': 40, 'manifest': manifest,
        'manifestSHA256': sha((OUT/'manifest.json').read_bytes())}, sort_keys=True))

if __name__ == '__main__':
    main()
