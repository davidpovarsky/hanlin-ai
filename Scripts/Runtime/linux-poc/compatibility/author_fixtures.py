"""One-time deterministic authoring helper, never a guest package downloader."""
import base64
import hashlib
import json
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'compatibility'
FIX = OUT / 'fixtures'
EVIDENCE = ROOT.parents[2] / 'docs/runtime/linux/functional-compatibility-preparation-20261208'

def main():
    OUT.mkdir(exist_ok=True)
    FIX.mkdir(exist_ok=True)
    source = json.loads((EVIDENCE/'dependency-inventory.json').read_text())
    identity = json.loads((EVIDENCE/'input-identity.json').read_text())
    conditional = json.loads((EVIDENCE/'conditional-package-metadata.json').read_text())
    records = {row['name']: row for row in source['records']}
    for row in identity['installedPackages']:
        records[row['name']] = row
    for item in conditional['records']:
        f = {k: v[0] for k, v in item['fields'].items()}
        records[f['P']] = dict(name=f['P'], version=f['V'], repository='main', architecture=f['A'],
            licenseFromMetadata=f['L'], archiveBytesFromMetadata=int(f['S']), installedBytesFromMetadata=int(f['I']),
            indexControlChecksum=f['C'], recordSha256=item['recordSha256'], aportsCommit=f['c'], originPackage=f['o'],
            dependencies=f.get('D', '').split(), provides=f.get('p', '').split(), installIf=f.get('i', '').split(),
            archiveSha256='NOT_DOWNLOADED')
    catalog = dict(schema=1, scope='Authenticated metadata admission allowlist; not a dependency solver',
        constraints=json.loads((EVIDENCE/'plan.json').read_text())['proposedConstraints'],
        installed_names=[r['name'] for r in identity['installedPackages']], records=dict(sorted(records.items())))
    (OUT/'catalog.json').write_text(json.dumps(catalog, indent=2, sort_keys=True)+'\n')
    wheel = {
        'hanlin_compat_fixture.py': b'def answer():\n    return 42\n',
        'hanlin_compat_fixture-1.0.0.dist-info/METADATA': b'Metadata-Version: 2.1\nName: hanlin-compat-fixture\nVersion: 1.0.0\nSummary: Owned local compatibility fixture\nLicense: MIT\n\n',
        'hanlin_compat_fixture-1.0.0.dist-info/WHEEL': b'Wheel-Version: 1.0\nGenerator: Hanlin-owned-fixture\nRoot-Is-Purelib: true\nTag: py3-none-any\n',
    }
    record = 'hanlin_compat_fixture-1.0.0.dist-info/RECORD'
    wheel[record] = (''.join(k+',sha256='+base64.urlsafe_b64encode(hashlib.sha256(v).digest()).decode().rstrip('=')+','+str(len(v))+'\n'
        for k,v in sorted(wheel.items()))+record+',,\n').encode()
    with zipfile.ZipFile(FIX/'hanlin_compat_fixture-1.0.0-py3-none-any.whl', 'w', compression=zipfile.ZIP_STORED) as z:
        for name, data in sorted(wheel.items()):
            item = zipfile.ZipInfo(name, date_time=(2026,1,1,0,0,0))
            item.external_attr = 0o100644 << 16
            z.writestr(item, data)
    hello = (FIX/'hello.txt').read_bytes()
    expected = dict(sh=b'42\n'+hello.replace(b'Hanlin',b'HANLIN'), git=hello, bash=b'15\n'+hello, npm=b'42\n', pip=b'42\n')
    result = dict(sum=5050, text=hello.decode(), input_sha256=hashlib.sha256(hello).hexdigest())
    expected['python'] = expected['node'] = (json.dumps(result,ensure_ascii=False,sort_keys=True,separators=(',',':'))+'\n').encode()
    manifest = dict(schema=1,
        files={p.relative_to(FIX).as_posix():dict(bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest())
            for p in sorted(FIX.rglob('*')) if p.is_file()},
        expected_outputs={name:dict(hex=data.hex(),bytes=len(data),sha256=hashlib.sha256(data).hexdigest()) for name,data in sorted(expected.items())})
    (OUT/'fixtures.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
    print(json.dumps(dict(catalog_records=len(records),fixture_files=len(manifest['files']),fixture_bytes=sum(f['bytes'] for f in manifest['files'].values()))))

if __name__ == '__main__':
    main()
