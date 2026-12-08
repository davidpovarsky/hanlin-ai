"""Read-only independent review of retained compatibility R2 index metadata.

No download, signature command, guest, solver, payload or source mutation.
The only subprocess reads an immutable Git object; stdout is the review JSON.
"""
import collections
import datetime
import hashlib
import io
import json
from pathlib import Path
import subprocess
import tarfile
import zlib

BASE = Path('/Users/m1/builds')
OLD = BASE / 'hanlin-linux-compatibility-inputs-ff770f81'
RUN = BASE / 'hanlin-linux-compatibility-0804-ff770f81-r2'
OBS = BASE / 'hanlin-linux-compatibility-index-drift-ff770f81-r2'
SOURCE = BASE / 'hanlin-linux-compatibility-source-ff770f81'
COMMIT = '6b4e6f3d34be115c8b59de741a201a50711451b0'
inputs = {}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read(path, maximum=16*1024**2):
    assert path.is_file() and not path.is_symlink() and path.stat().st_size <= maximum, path
    data = path.read_bytes()
    inputs[str(path)] = {'bytes': len(data), 'sha256': digest(data)}
    return data


def document(path, expected=None):
    data = read(path, 1024**2)
    if expected:
        assert digest(data) == expected, path
    return json.loads(data)


def index_archive(path, expected, plain_path):
    archive = read(path, 8*1024**2)
    assert (len(archive), digest(archive)) == expected
    remaining, members, tar_members = archive, [], []
    while remaining:
        assert len(members) < 2, 'unexpected extra gzip member'
        decoder = zlib.decompressobj(16 + zlib.MAX_WBITS)
        uncompressed = decoder.decompress(remaining, 16*1024**2 + 1)
        assert decoder.eof and not decoder.unconsumed_tail and len(uncompressed) <= 16*1024**2
        consumed = len(remaining) - len(decoder.unused_data)
        assert consumed > 0
        compressed = remaining[:consumed]
        remaining = decoder.unused_data
        members.append({'compressedBytes': len(compressed), 'sha256': digest(compressed),
                        'uncompressedBytes': len(uncompressed), 'compressed': compressed})
        with tarfile.open(fileobj=io.BytesIO(uncompressed), mode='r:') as tar:
            contents = {}
            for entry in tar.getmembers():
                assert entry.isfile() and entry.name not in contents
                contents[entry.name] = tar.extractfile(entry).read()
            tar_members.append(contents)
    assert len(members) == 2
    signature_name = '.SIGN.RSA.alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub'
    assert set(tar_members[0]) == {signature_name}
    assert set(tar_members[1]) == {'DESCRIPTION', 'APKINDEX'}
    plaintext = tar_members[1]['APKINDEX']
    assert plaintext == read(plain_path)
    proof = {'archive': inputs[str(path)], 'description': tar_members[1]['DESCRIPTION'].decode().strip(),
             'gzipMembers': [{k: v for k, v in row.items() if k != 'compressed'} for row in members],
             'signatureName': signature_name, 'signatureSHA256': digest(tar_members[0][signature_name]),
             'plaintextSHA256': digest(plaintext), 'plaintextBytes': len(plaintext)}
    return proof, plaintext, members[1]['compressed'], tar_members[0][signature_name]


def records(data):
    result = {}
    for block in data.decode('utf-8').strip().split('\n\n'):
        fields = {}
        for line in block.splitlines():
            assert len(line) >= 2 and line[1] == ':', line
            fields.setdefault(line[0], []).append(line[2:])
        for key in ('P', 'V', 'A', 'C', 'S', 'I', 'L'):
            assert len(fields.get(key, [])) == 1, (key, fields)
        identity = tuple(fields[key][0] for key in ('P', 'V', 'A'))
        assert identity not in result, identity
        result[identity] = fields
    return result


def words(fields, name):
    return [word for value in fields.get(name, []) for word in value.split()]


def main():
    observed = document(OBS/'observation.json', '49374b00974bd5febce1c4c5271817cdb63f88342b64bc008f52ec961efdd09e')
    old_auth = document(OLD/'community/authentication.json', '3b1b6bc4f7900430056135dc46541237638d38c35440f2e9730893dbf2755ffc')
    old_proof, old_text, old_signed, old_sig = index_archive(
        OLD/'community/APKINDEX.tar.gz',
        (2498435, '0942772d26bdc531f4b3d7117942736043dae2fc4899e6608f59f6aa78654948'), OLD/'community/APKINDEX')
    new_proof, new_text, new_signed, new_sig = index_archive(
        RUN/'raw/cache-update-0.bin',
        (2498430, '2ec0ed465d00bd863eeb4a7174f6e7f285517fad0f7817f8e264bc861c6686a5'), OBS/'APKINDEX')
    assert old_signed == read(OLD/'community/index.signed.gz') and old_sig == read(OLD/'community/index.signature')
    assert new_signed == read(OBS/'index.signed.gz') and new_sig == read(OBS/'index.signature')
    assert digest(new_signed) == observed['signedMemberSHA256'] and digest(new_sig) == observed['signatureSHA256']
    assert digest(old_signed) == old_auth['signedMember']['sha256'] and digest(old_sig) == old_auth['signature']['sha256']
    key_path = OLD/'trusted-rootfs-keys/alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub'
    key = read(key_path)
    assert key == read(RUN/'raw/key-alpine-devel-lists.alpinelinux.org-616ae350.rsa.pub')
    assert digest(key) == old_auth['key']['sha256'] == observed['keySHA256'] == 'd11f6b21c61b4274e182eb888883a8ba8acdbf820dcc7a6d82a7d9fc2fd2836d'
    assert read(OBS/'verify.stdout') == b'Verified OK\n' and read(OBS/'verify.stderr') == b''
    verify = observed['originalSignatureVerify']
    assert verify['exit'] == 0 and verify['stdout'] == 'Verified OK\n'
    assert verify['argv'] == ['/usr/bin/openssl', 'dgst', '-sha1', '-verify', str(key_path),
                              '-signature', str(OBS/'index.signature'), str(OBS/'index.signed.gz')]
    assert old_auth['exitCode'] == 0 and old_auth['stdout'] == 'Verified OK\n' and old_auth['stderr'] == ''
    old_rows, new_rows = records(old_text), records(new_text)
    common = set(old_rows) & set(new_rows)
    removed, added = sorted(set(old_rows)-set(new_rows)), sorted(set(new_rows)-set(old_rows))
    changed_same = [key for key in sorted(common) if old_rows[key] != new_rows[key]]
    assert len(old_rows) == len(new_rows) == 22402
    assert not changed_same and len(removed) == len(added) == 4
    before_by_name = {key[0]: old_rows[key] for key in removed}
    after_by_name = {key[0]: new_rows[key] for key in added}
    assert set(before_by_name) == set(after_by_name)
    delta = []
    for name in sorted(before_by_name):
        before, after = before_by_name[name], after_by_name[name]
        changed = {field: {'before': before.get(field), 'after': after.get(field)}
                   for field in sorted(set(before)|set(after)) if before.get(field) != after.get(field)}
        delta.append({'name': name, 'before': before, 'after': after, 'changedFields': changed})
    main_proof, main_text, _, _ = index_archive(
        OLD/'main/APKINDEX.tar.gz',
        (539859, 'e35bba8d209f28d517ca8b4e991c282d2d7d9c05a30a11d9203cdd039bcd6191'), OLD/'main/APKINDEX')
    assert read(OLD/'main/APKINDEX.tar.gz') == read(RUN/'raw/cache-update-1.bin')
    main_rows = records(main_text)
    catalog_bytes = subprocess.check_output(['git', 'show', COMMIT+':Scripts/Runtime/linux-poc/compatibility/catalog.json'], cwd=SOURCE, timeout=15)
    assert digest(catalog_bytes) == 'fd4fc0ddc8075ad307cb0b568687ec48f2177b938aefb46a656c7e69455fb48d'
    catalog = json.loads(catalog_bytes)
    db = read(RUN/'raw/initial-db')
    assert digest(db) == '3f2dc44df77d221b0c2ddb47fc4df82524d27770aab1ea94074a4697eaed7792'
    installed = records(db)
    assert set(catalog['installed_names']) == {key[0] for key in installed}
    selected, sums, source_counts = [], collections.Counter(), collections.Counter()
    for name, row in sorted(catalog['records'].items()):
        assert row['name'] == name
        identity = (name, row['version'], row['architecture'])
        repository = row['repository']
        before = {'community': old_rows, 'main': main_rows, 'installed-rootfs': installed}[repository][identity]
        after = {'community': new_rows, 'main': main_rows, 'installed-rootfs': installed}[repository][identity]
        assert before == after
        field_map = {'version':'V','architecture':'A','indexControlChecksum':'C','licenseFromMetadata':'L','aportsCommit':'c','originPackage':'o'}
        for field, key in field_map.items():
            assert row.get(field, '') == before.get(key, [''])[0], (name, field)
        for field, key in [('dependencies','D'), ('provides','p'), ('installIf','i')]:
            assert sorted(row[field]) == sorted(words(before, key)), (name, field)
        if 'k' in before:
            assert type(row.get('providerPriority')) in (str, int) and str(row['providerPriority']) == before['k'][0], name
        else:
            assert row.get('providerPriority') is None, name
        assert row['archiveBytesFromMetadata'] == int(before['S'][0]) and row['installedBytesFromMetadata'] == int(before['I'][0])
        assert row['archiveSha256'] == 'NOT_DOWNLOADED'
        source_counts[repository] += 1
        if repository != 'installed-rootfs':
            sums['potentialNewPackages'] += 1
            sums['archiveBytesFromMetadata'] += int(before['S'][0])
            sums['installedBytesFromMetadata'] += int(before['I'][0])
        canonical = json.dumps(before, sort_keys=True, separators=(',', ':')).encode()
        selected.append({'name':name,'version':row['version'],'repository':repository,
                         'allParsedFieldsUnchanged':True,'catalogSemanticFieldsMatch':True,
                         'parsedRecordCanonicalSHA256':digest(canonical),'indexControlChecksum':row['indexControlChecksum'],
                         'dependencies':row['dependencies'],'provides':row['provides'],'installIf':row['installIf'],
                         'archiveBytesFromMetadata':row['archiveBytesFromMetadata'],
                         'installedBytesFromMetadata':row['installedBytesFromMetadata'],
                         'archiveSHA256':'NOT_DOWNLOADED'})
    assert len(selected) == 56 and sums['potentialNewPackages'] == 40
    assert not (set(before_by_name) & set(catalog['records']))
    limits = {'potentialNewPackages':64, 'archiveBytesFromMetadata':104857600, 'installedBytesFromMetadata':314572800}
    assert all(sums[key] <= value for key, value in limits.items())
    update = document(RUN/'raw/apk-update.command.json', '57be67199e2ae27c66d59c3cccbbd3b7065c494e5e9a0c9173f62494aa4f8556')
    request = document(RUN/'gates/indexes.request.json', 'ed504dcdc9ac54730f5ebe534130c41e8678b9439283e7ba8c6cfc42f2ac3eea')
    assert update['shell_exit'] == 0 and update['termination'] == 'exited(0)' and update['timed_out'] is False
    assert '--allow-untrusted' not in update['command']['argv']
    for label in ('stdout','stderr'):
        raw = read(RUN/update[label]['path'])
        assert (len(raw), digest(raw)) == (update[label]['bytes'], update[label]['sha256'])
    assert read(RUN/'raw/apk-config') == b''
    assert read(RUN/'raw/repositories') == b'v2 https://dl-cdn.alpinelinux.org/alpine/v3.25/main\nv2 https://dl-cdn.alpinelinux.org/alpine/v3.25/community\n'
    assert read(RUN/'raw/initial-world') == b'alpine-baselayout\nalpine-keys\nalpine-release\napk-tools\nbusybox\nmusl-utils\n'
    assert digest(read(RUN/'raw/original-apk')) == '2e91fc38c6409730c340d7979104cde549f6171b09fc0c159487d1ada06d4bca'
    for row in request['indexes']:
        data = read(RUN/row['path'],8*1024**2)
        assert (len(data),digest(data)) == (row['bytes'],row['sha256'])
    assert len(request['indexes']) == 2
    gate_files = sorted(p.name for p in (RUN/'gates').iterdir())
    commands = sorted(p.name for p in (RUN/'raw').glob('*.command.json'))
    assert 'indexes.admission.json' not in gate_files
    assert commands == sorted(['apk-version.command.json','apk-help.command.json','apk-help-add.command.json',
                               'apk-help-query.command.json','apk-help-fetch.command.json','apk-help-verify.command.json','apk-update.command.json'])
    summary = document(RUN/'receipts/compatibility-summary.json')
    resources = document(RUN/'receipts/compatibility-runtime-resource-summary.json')
    assert summary['status'] == 'FAILED'
    assert 'repository index drift' in json.dumps(resources)
    for path, expected in inputs.items():
        data = Path(path).read_bytes()
        assert (len(data),digest(data)) == (expected['bytes'],expected['sha256']), path
    result = {'schema':1,'status':'RETAINED_METADATA_REVIEW_CONSISTENT','reviewedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),
              'sourceCommit':COMMIT,'catalogSHA256':digest(catalog_bytes),'inputs':inputs,
              'oldCommunity':old_proof,'newCommunity':new_proof,'mainUnchanged':main_proof,
              'metadataCounts':{'oldCommunity':len(old_rows),'newCommunity':len(new_rows),'unchangedCommon':len(common),
                                'changedSameIdentity':len(changed_same),'removedIdentities':len(removed),'addedIdentities':len(added),
                                'changedPackageFamilies':len(delta),'main':len(main_rows)},
              'fullChangedRecords':delta,'selectedCatalog':selected,'catalogRepositoryCounts':dict(source_counts),
              'catalogConstraints':catalog['constraints'],'potentialAllowlistBudget':dict(sums),'limits':limits,
              'signatureScope':'Existing owner RSA/SHA1 verification receipt only; compressed-member/signature/key/plaintext relationship independently rehashed; no signature command rerun',
              'originalUpdate':update,'gateFiles':gate_files,'retainedCommandFiles':commands,'runtimeResourceReasons':resources.get('reasons',resources.get('reason')),
              'actualSolverStatus':'NOT_RUN','packagePayloadStatus':'NOT_DOWNLOADED','promotionAllowed':False,
              'runtimeAcceptance':False,'physicalDeviceAcceptance':False,'distributionAllowed':False,
              'scope':'Read-only retained metadata and source review; no download, payload, guest, build, test suite, signature command, source mutation or upload'}
    print(json.dumps(result,indent=2,sort_keys=True))


if __name__ == '__main__':
    main()
