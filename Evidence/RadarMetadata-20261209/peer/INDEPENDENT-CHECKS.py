import hashlib
import json
import re
import stat
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BASE = ROOT / 'intake'
meta = json.loads((ROOT / 'MANIFEST.json').read_text())
manifest = meta.get('manifest', meta)
sha = lambda b: hashlib.sha256(b).hexdigest()
rows = []
for row in manifest['rows']:
    path = BASE / row['path']
    observed = path.lstat()
    assert stat.S_ISREG(observed.st_mode) and not path.is_symlink(), row['path']
    data = path.read_bytes()
    assert len(data) == row['bytes'], row['path']
    assert sha(data) == row['sha256'], row['path']
    assert oct(stat.S_IMODE(observed.st_mode)) == row['mode'], row['path']
    rows.append(dict(row))
assert len(rows) == 33 and sum(r['bytes'] for r in rows) == 565713
operations = json.loads((BASE / 'REVERSAL.json').read_text())['operations']
assert len(operations) == 5
sources = [r['path'][len('Source/'):] for r in rows if r['path'].startswith('Source/')]
assert len(sources) == 2
reversals = []
for name in sources:
    candidate = (BASE / 'Source' / name).read_text()
    restored = candidate
    selected = [x for x in operations if x['path'] == name]
    for op in reversed(selected):
        assert restored.count(op['after']) == 1, op['name']
        restored = restored.replace(op['after'], op['before'], 1)
    original = (BASE / 'Original' / name).read_bytes()
    assert restored.encode() == original, name
    assert (BASE / 'Readset/Git' / name).read_bytes() == original
    reversals.append({'path': name, 'operationCount': len(selected),
                      'candidateSHA256': sha(candidate.encode()),
                      'restoredSHA256': sha(restored.encode()),
                      'originalSHA256': sha(original), 'wholeFileExact': True})
source_name = sources[0]
test_name = sources[1]
assert source_name.endswith('/OpenUIComponentMetadata.swift')
assert test_name.endswith('/OpenUIComponentMetadataTests.swift')
old_source = (BASE / 'Original' / source_name).read_text()
new_source = (BASE / 'Source' / source_name).read_text()
old_tests = (BASE / 'Original' / test_name).read_text()
new_tests = (BASE / 'Source' / test_name).read_text()
old_names = re.findall(r'definition\("([A-Za-z0-9]+)"', old_source)
new_names = re.findall(r'definition\("([A-Za-z0-9]+)"', new_source)
assert len(old_names) == 20 and new_names == ['RadarChart', 'Series'] + old_names
old_body = old_source[old_source.index('            // Original react-ui 0.18.9 owns column topology'):]
assert new_source.endswith(old_body)
start = '    private static let reviewedResourceTuples:'
end = '    /// The manifest, selected catalog'
old_tuples = old_source.split(start, 1)[1].split(end, 1)[0]
new_tuples = new_source.split(start, 1)[1].split(end, 1)[0]
assert old_tuples == new_tuples
assert old_tuples.count('"catalog-manifest.json":') == 4

def argument_count(text):
    if not text.strip():
        return 0
    depth = 0
    quoted = False
    escaped = False
    count = 1
    for char in text.strip().rstrip(','):
        if quoted:
            if escaped:
                escaped = False
            elif char == '\\':
                escaped = True
            elif char == '"':
                quoted = False
        elif char == '"':
            quoted = True
        elif char in '([{':
            depth += 1
        elif char in ')]}':
            depth -= 1
        elif char == ',' and depth == 0:
            count += 1
    assert not quoted and depth == 0
    return count

def methods(text):
    result = []
    for item in re.finditer(r'@Test(?P<args>\(arguments:\s*\[(.*?)\]\))?\s+func\s+(?P<name>[A-Za-z0-9_]+)\(', text, re.S):
        args = item.group('args')
        cases = argument_count(args[args.index('[')+1:args.rindex(']')]) if args else 1
        result.append({'name': item.group('name'), 'authoredCases': cases, 'status': 'NOT_RUN'})
    return result

old_methods, new_methods = methods(old_tests), methods(new_tests)
assert len(old_methods) == 9 and sum(r['authoredCases'] for r in old_methods) == 16
assert len(new_methods) == 11 and sum(r['authoredCases'] for r in new_methods) == 22
assert new_methods[:9] == old_methods
assert [r['authoredCases'] for r in new_methods[9:]] == [2, 4]
assert new_tests.split('private func requiredMetadata', 1)[1] == old_tests.split('private func requiredMetadata', 1)[1]
package = json.loads((BASE / 'Readset/Upstream/react-ui/package.json').read_text())
assert package['name'] == '@openuidev/react-ui' and package['version'] == '0.18.9'
catalog = json.loads((BASE / 'Readset/Git/Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/catalog-manifest.json').read_text())
assert catalog['packages']['@openuidev/react-ui'] == '0.18.9'
for name in ['RadarChart', 'Series']:
    assert name in catalog['original']['components'] and name in catalog['torah']['components'] and name in catalog['native']
result = {
    'status': 'PASS_SOURCE_COMPARISONS_ONLY',
    'manifestSHA256': '3b405be20f319db6caea1e11f49e326d098096829724c3a61654d09cb1be883e',
    'verifiedPayloadCount': len(rows), 'verifiedPayloadBytes': sum(r['bytes'] for r in rows),
    'payloads': rows, 'wholeFileReversals': reversals,
    'priorDefinitionNames': old_names, 'newDefinitionNames': new_names,
    'priorDefinitionBodyAndOrderExact': True, 'fourResourceTuplesExact': True,
    'resourceTupleBodySHA256': sha(old_tuples.encode()),
    'oldMethods': old_methods, 'newMethods': new_methods,
    'oldAssertionsRetained': 'Whole-file reverse except two explicit aggregate membership additions; requiredMetadata helper exact.',
    'upstreamPackage': {'name': package['name'], 'version': package['version']},
    'bothCatalogsAndNativeIncludeRadarAndSeries': True,
    'executions': {'candidateHelpers': 0, 'Swift': 0, 'unitTests': 0, 'Mac': 0, 'native': 0}
}
out = ROOT / 'INDEPENDENT-CHECKS.json'
with out.open('x') as stream:
    json.dump(result, stream, ensure_ascii=False, indent=2)
    stream.write('\n')
print(json.dumps({'result': str(out), 'bytes': out.stat().st_size,
                  'sha256': sha(out.read_bytes()), 'payloads': len(rows),
                  'reversals': len(operations), 'oldMethodsCases': [9,16],
                  'newMethodsCases': [11,22], 'SwiftTestsNative': 'NOT_RUN'}))
