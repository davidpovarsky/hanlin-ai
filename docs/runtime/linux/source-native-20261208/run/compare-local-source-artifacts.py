"""Read-only reuse of the original Mach-O section/relocation comparison helper."""
import ast
from datetime import datetime, timezone
import collections
import hashlib
import json
from pathlib import Path
import struct
import zipfile

ROOT = Path('/Users/m1/builds/hanlin-linux-native-ci3-ff770f81')
BASE = Path('/Users/m1/builds/hanlin-linux-admission-ff770f81/docs/runtime/linux/integration-validation')
HELPER = BASE / 'compare-framework-macho-sections.py'
EXPECTED_HELPER = '658e4d43fc5a61caef9fa9f627bf96f647f458fd30e3f06ff3aa1ef2295fb79f'
CI2 = Path('/Users/m1/builds/hanlin-linux-ci-ff770f81/run-48047989349/native')
LOCAL = ROOT / 'evidence/native-r2'
PUBLISHED = Path('/Users/m1/builds/hanlin-linux-poc-ff770f81/build/artifacts/swiptermkit')
OUT = ROOT / 'comparison'
OUT.mkdir(exist_ok=False)


def fingerprint(path):
    size = path.stat().st_size
    if not 0 < size <= 512 * 1024**2:
        raise ValueError('Input exceeds explicit bound')
    h = hashlib.sha256()
    with path.open('rb') as stream:
        while chunk := stream.read(1024 * 1024):
            h.update(chunk)
    return {'sizeBytes': size, 'sha256': h.hexdigest()}


assert fingerprint(HELPER)['sha256'] == EXPECTED_HELPER
# Reuse exactly the existing pure parsers without running its old fixed-path writes.
tree = ast.parse(HELPER.read_text())
functions = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name in ('ar', 'sections')]
assert len(functions) == 2
scope = dict(struct=struct, hashlib=hashlib)
exec(compile(ast.Module(body=functions, type_ignores=[]), str(HELPER), 'exec'), scope)
ar, sections = scope['ar'], scope['sections']
(OUT / 'retained-original-comparison-helper.py').write_bytes(HELPER.read_bytes())
baseline_path = BASE / 'source-ci2-framework-member-comparison.json'
baseline = json.loads(baseline_path.read_text())
published_pins = {(row['library'], row['slice']): row for row in baseline['results']}
source_receipts = {name: json.loads((folder / 'receipt.json').read_text()) for name, folder in [('local', LOCAL), ('ci2', CI2)]}
for name, receipt in source_receipts.items():
    assert receipt['status'] == 'BUILT' and receipt['sourceRevision'] == '05619decd1b7af167232d589cbd9081931d2ad51'
    if name == 'ci2':
        assert receipt['execution']['GITHUB_RUN_ID'] == '48047989349'
        assert receipt['execution']['GITHUB_RUN_ATTEMPT'] == '1'
        assert receipt['execution']['GITHUB_SHA'] == '975b2a4e98998bf819fb153a76273a9212cd1726'
    else:
        assert receipt['execution']['localRunID'] == 'hanlin-local-ci3-ff770f81-20261208-r2'
inputs = {'helper': fingerprint(HELPER), 'publishedARBaselineReceipt': fingerprint(baseline_path),
          'sourceReceipts': {name: fingerprint(folder / 'receipt.json') for name, folder in [('local', LOCAL), ('ci2', CI2)]},
          'archives': [], 'publishedAR': []}
rows = []
for library in ('LibSwipterm', 'LibSwiptermKernel'):
    local_zip, ci2_zip = [folder / 'payload/build' / (library + '.xcframework.zip') for folder in (LOCAL, CI2)]
    for label, path in (('local', local_zip), ('ci2', ci2_zip)):
        actual = fingerprint(path)
        assert actual == source_receipts[label]['outputs']['build/' + library + '.xcframework.zip']
        inputs['archives'].append({'kind': label, 'path': str(path), **actual})
    with zipfile.ZipFile(local_zip) as local_bundle, zipfile.ZipFile(ci2_zip) as ci2_bundle:
        for platform in ('macos-arm64', 'ios-arm64', 'ios-arm64-simulator'):
            member = library + '.xcframework/' + platform + '/' + library + '.framework/' + ('Versions/A/' if platform == 'macos-arm64' else '') + library
            published_path = PUBLISHED / library / (library + '.xcframework') / platform / (library + '.framework') / library
            expected = published_pins[(library, platform)]
            actual = fingerprint(published_path)
            assert actual == {'sizeBytes': expected['publishedBytes'], 'sha256': expected['publishedSHA256']}
            inputs['publishedAR'].append({'library': library, 'platform': platform, 'path': str(published_path), **actual,
                'trust': 'Byte equality with the immutable original0801 AR identity retained by the prior CI2 comparison; not a fresh ZIP download'})
            for label, left in [('published0801', published_path.read_bytes()), ('ci2', ci2_bundle.read(member))]:
                right = local_bundle.read(member)
                result = {'baseline': label, 'library': library, 'platform': platform,
                          'baselineARSHA256': hashlib.sha256(left).hexdigest(), 'localARSHA256': hashlib.sha256(right).hexdigest(),
                          'wholeARIdentical': left == right, 'status': 'COMPARED', 'members': []}
                try:
                    a, b = ar(left), ar(right)
                    if [name for name, value in a] != [name for name, value in b]:
                        raise ValueError('Archive member count/name/order differs; no positional equivalence inferred')
                    for index, ((name, x), (name2, y)) in enumerate(zip(a, b)):
                        sx, sy = sections(x), sections(y)
                        row = {'index': index, 'name': name, 'payloadIdentical': x == y,
                               'baselinePayloadSHA256': hashlib.sha256(x).hexdigest(), 'localPayloadSHA256': hashlib.sha256(y).hexdigest()}
                        if sx is None or sy is None:
                            row['kind'] = 'NON_MACHO'
                        else:
                            if [(s['segment'], s['section']) for s in sx] != [(s['segment'], s['section']) for s in sy]:
                                raise ValueError('Mach-O section count/name/order differs at member ' + name)
                            row.update(kind='MACHO64', sectionsIdentical=sx == sy,
                                       differentSections=[{'baseline': xx, 'local': yy} for xx, yy in zip(sx, sy) if xx != yy])
                        result['members'].append(row)
                except (AssertionError, ValueError, struct.error, UnicodeError) as error:
                    result.update(status='PARSER_OR_LAYOUT_LIMITATION', error=type(error).__name__ + ': ' + str(error))
                rows.append(result)
summary_rows = []
for row in rows:
    members = row['members']
    deltas = [(m['name'], d) for m in members for d in m.get('differentSections', [])]
    summary_rows.append({key: row.get(key) for key in ('baseline', 'library', 'platform', 'status', 'error')} | {
        'membersCompared': len(members), 'wholeARIdentical': row['wholeARIdentical'],
        'payloadIdenticalMembers': sum(m['payloadIdentical'] for m in members),
        'nonMachOPayloadDifferences': [m['name'] for m in members if m['kind'] == 'NON_MACHO' and not m['payloadIdentical']],
        'nonDWARFSectionDifferences': [{'member': name, 'segment': d['baseline']['segment'], 'section': d['baseline']['section'],
                                      'payloadChanged': d['baseline']['sha256'] != d['local']['sha256'],
                                      'sizeChanged': d['baseline']['size'] != d['local']['size'],
                                      'relocationsChanged': d['baseline']['relocationsSHA256'] != d['local']['relocationsSHA256'] or
                                          d['baseline']['relocationCount'] != d['local']['relocationCount']}
                                     for name, d in deltas if d['baseline']['segment'] != '__DWARF'],
        'relocationDifferences': [{'member': name, 'segment': d['baseline']['segment'], 'section': d['baseline']['section']}
                                  for name, d in deltas if d['baseline']['relocationsSHA256'] != d['local']['relocationsSHA256'] or
                                      d['baseline']['relocationCount'] != d['local']['relocationCount']],
        'differentSectionCounts': [{'segment': key[0], 'section': key[1], 'count': count}
                                  for key, count in collections.Counter((d['baseline']['segment'], d['baseline']['section']) for name, d in deltas).items()],
    })
receipt = {'completedAt': datetime.now(timezone.utc).isoformat(), 'status': 'COMPARED' if all(row['status'] == 'COMPARED' for row in rows) else 'LIMITED',
           'scope': 'Original unchanged ar/Mach-O section and relocation parser reused read-only on exact local/published0801/CI2 inputs. No whole-binary equivalence, causal attribution, or new runtime execution.',
           'inputs': inputs, 'summary': summary_rows, 'details': rows}
(OUT / 'local-native-artifact-comparison.json').write_text(json.dumps(receipt, indent=2) + '\n')
print(json.dumps({key: value for key, value in receipt.items() if key not in ('inputs', 'details')}))
