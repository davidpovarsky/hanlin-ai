"""Root read-only source/whole-tree review; never imports carrier code."""
import ast
import hashlib
import json
import re
from pathlib import Path

ROOT = Path('/workspace/scratch/ae335eba85e3')
OUT = ROOT / 'root_carrier_review1'
ROWS = json.loads((ROOT / 'root_continuation_v178/intake/carrier-complete-primary-index.json').read_bytes())
DATA = {role: row['body'].encode() for row in ROWS for role in row['row']['roles']}


def identity(data):
    return {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()}


def bound(data, expected):
    actual = identity(data)
    assert all(actual[key] == expected[key] for key in actual), (actual, expected)
    return actual


def tree_hash(rows):
    rows = sorted(rows, key=lambda row: (row['path'] + ('/' if row['type'] == 'tree' else '')).encode())
    data = b''.join((row['mode'].lstrip('0') + ' ' + row['path']).encode() + b'\0' + bytes.fromhex(row['sha']) for row in rows)
    return hashlib.sha1(b'tree ' + str(len(data)).encode() + b'\0' + data).hexdigest()


def verify_tree(raw):
    value = json.loads(raw)
    assert value.get('truncated') is False
    paths = [row['path'] for row in value['tree']]
    assert len(paths) == len(set(paths))
    direct = [row for row in value['tree'] if '/' not in row['path']]
    assert tree_hash(direct) == value['sha']
    for directory in [row for row in value['tree'] if row['type'] == 'tree']:
        prefix = directory['path'] + '/'
        children = [{**row, 'path': row['path'][len(prefix):]} for row in value['tree']
                    if row['path'].startswith(prefix) and '/' not in row['path'][len(prefix):]]
        if children:
            assert tree_hash(children) == directory['sha'], directory['path']
    return value


for row in ROWS:
    bound(row['body'].encode(), row['row'])
assert len(ROWS) == 68 and sum(len(row['body'].encode()) for row in ROWS) == 3152990

anchors = {row['name']: json.loads(row['body']) for row in json.loads((OUT / 'primary/anchors.json').read_bytes())}
inverse = json.loads(DATA['packet/FULL-INVERSE.json'])
source_proof = json.loads(DATA['source-proof.json'])
trees = {}
tree_records = []
for role in ('old', 'current'):
    tables = {}
    for label, directory in [('root', ''), ('scripts', 'Scripts'), ('tests', 'AI_HLYTests'),
                             ('app', 'AI_HLY'), ('project', 'AI_HLY.xcodeproj'), ('docs', 'docs')]:
        tree = verify_tree(DATA[f'primary-basis/{role}/{label}-tree.original.json'])
        tables[directory] = tree
        tree_records.append({'role': role, 'directory': directory, 'sha': tree['sha'], 'entries': len(tree['tree'])})
    tables['.github'] = verify_tree(DATA['primary-basis/common/github-tree.original.json'])
    root_rows = {row['path']: row for row in tables['']['tree']}
    assert tables['']['sha'] == anchors[role + '-commit']['tree']['sha']
    assert anchors[role + '-commit']['sha'] == source_proof['roles'][role]['base']['commit']
    for directory, tree in tables.items():
        if directory:
            assert root_rows[directory]['sha'] == tree['sha'] and root_rows[directory]['type'] == 'tree'
    trees[role] = tables


def leaf(role, path):
    directory, _, relative = path.partition('/')
    table = trees[role].get(directory)
    if not relative:
        table, relative = trees[role][''], directory
    assert table is not None, path
    return next((row for row in table['tree'] if row['path'] == relative), None)


verified_operations = []
for operation in inverse['operations']:
    role, path, action = (operation[key] for key in ('role', 'path', 'action'))
    after = DATA[f'source/{role}/{path}']
    bound(after, operation['after'])
    assert operation['after']['mode'] == '100644'
    before_leaf = leaf(role, path)
    if action == 'A':
        assert before_leaf is None and operation['before'] is None and operation['sequentialUTF8Operations'] == []
        count = 0
    else:
        before = DATA[f'before/{role}/{path}']
        bound(before, operation['before'])
        assert before_leaf['sha'] == operation['before']['gitBlob'] and before_leaf['mode'] == operation['before']['mode']
        value = before
        for splice in operation['sequentialUTF8Operations']:
            at = splice['offset']; old = splice['beforeUTF8'].encode(); new = splice['afterUTF8'].encode()
            assert value[at:at + len(old)] == old
            value = value[:at] + new + value[at + len(old):]
        assert value == after
        for splice in reversed(operation['sequentialUTF8Operations']):
            at = splice['offset']; old = splice['beforeUTF8'].encode(); new = splice['afterUTF8'].encode()
            assert value[at:at + len(new)] == new
            value = value[:at] + old + value[at + len(new):]
        assert value == before
        count = len(operation['sequentialUTF8Operations'])
    verified_operations.append({'role': role, 'path': path, 'action': action, 'splices': count,
                                'before': operation['before'], 'after': operation['after']})
assert len(verified_operations) == 27
assert sum(row['action'] == 'A' for row in verified_operations) == 24

source_checks = []
for role, app_count, prefix_count in [('old', 532, 16), ('current', 533, 25)]:
    config = json.loads(DATA[f'source/{role}/Scripts/CI/OriginalApplicationAcceptance/inputs.json'])
    request = json.loads(DATA[f'source/{role}/Scripts/CI/OriginalApplicationAcceptance/request.json'])
    assert request['ready'] is False
    assert config['productionSource'] == source_proof['roles'][role]['base']
    expected_changes = sorted((row['action'], row['path']) for row in verified_operations if row['role'] == role)
    assert sorted(map(tuple, config['sourceCarrierChanges'])) == expected_changes
    checked_fixed = []
    for path, expected in config['fixedSources'].items():
        possibilities = [f'source/{role}/{path}', f'primary-basis/{role}/{path}']
        matching = [DATA[key] for key in possibilities if key in DATA]
        if matching:
            bound(matching[0], expected)
        else:
            existing = leaf(role, path)
            assert existing and existing['sha'] == expected['gitBlob'] and existing['mode'] == expected['mode']
            matching = [row['body'].encode() for row in ROWS if row['row']['gitBlob'] == expected['gitBlob']]
            if matching:
                bound(matching[0], expected)
        checked_fixed.append({'path': path, **expected, 'wholeBodyPresent': bool(matching)})
    old = DATA[f'before/{role}/AI_HLYTests/HanlinApplicationEmbeddingTests.swift']
    new = DATA[f'source/{role}/AI_HLYTests/HanlinApplicationEmbeddingTests.swift']
    assert new.startswith(old)
    original_helper = DATA['original-helpers/' + ('oldcarrier.swift' if role == 'old' else 'newcarrier.swift')]
    assert original_helper.startswith(old)
    old_candidate = b'648130787fb9cdf1b893635dd9f3931bd9b5eaba'
    current_candidate = b'9e35545895e5da16fc7f8e961ee6d42cc75e2140'
    assert original_helper.count(old_candidate) == 1
    assert original_helper.replace(old_candidate, current_candidate, 1) == new
    package = DATA[f'primary-basis/{role}/Package.swift']
    bound(package, config['sourceEvidence']['fullAIHanlinSourceList'])
    text = package.decode()
    target = text.index('.target(name: "AI_Hanlin"')
    source_start = text.index('sources: [', target) + len('sources: [')
    source_end = text.index(']', source_start)
    compiler_sources = ['AI_HLY/' + value for value in re.findall(r'"([^"\\]*)"', text[source_start:source_end])]
    assert compiler_sources == config['requiredCompilerSources']['AI_Hanlin']
    assert len(compiler_sources) == app_count
    test_sources = sorted('AI_HLYTests/' + row['path'] for row in trees[role]['AI_HLYTests']['tree']
                          if row['type'] == 'blob' and row['path'].endswith('.swift'))
    assert test_sources == config['requiredCompilerSources']['AI_HLYTests'] and len(test_sources) == 107
    assert config['requiredCompilerSources']['HanlinApp'] == ['AI_HLY/AI_HLY.swift']
    source_checks.append({'role': role, 'production': config['productionSource'], 'fixedSources': checked_fixed,
                          'unchangedEmbeddingPrefix': identity(old), 'expectedOriginalEmbeddingMethods': prefix_count,
                          'appCompilerSourceCount': app_count, 'testCompilerSourceCount': 107,
                          'requestInactive': True, 'requiredCompilerSources': config['requiredCompilerSources']})

pins = json.loads(DATA['source/current/Scripts/CI/OriginalApplicationAcceptance/expected-pins.json'])
lock = DATA['primary-basis/current/AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved']
bound(lock, pins['seed'])
assert pins['pins'] == json.loads(lock)['pins'] and len(pins['pins']) == 41
assert DATA['source/old/docs/native-artifacts.json'] == DATA['primary-basis/current/docs/native-artifacts.json']
assert identity(DATA['source/current/Scripts/ProductSplit/original_application_owner.py'])['gitBlob'] == '6916e1acc279338482a2366bc2d180cdd5f8d8c1'
assert identity(DATA['source/current/Scripts/CI/OriginalApplicationAcceptance/darwin_owned_descendants.py'])['gitBlob'] == '28abb17f585261d6f3a46c894ed588755e4d0d8f'
old_store = DATA['original-helpers/store.py']
new_store = DATA['source/current/Scripts/CI/OriginalApplicationAcceptance/store_custody.py']
assert old_store.count(b'648130787fb9cdf1b893635dd9f3931bd9b5eaba') == 1
assert old_store.replace(b'648130787fb9cdf1b893635dd9f3931bd9b5eaba', b'9e35545895e5da16fc7f8e961ee6d42cc75e2140', 1) == new_store

report = {'schema': 'root-original-application-carrier-source-review-v1',
          'status': 'PASS_SOURCE_ONLY_ORIGINAL_APPLICATION_CARRIERS',
          'payloads': len(ROWS), 'payloadBytes': 3152990, 'treeRecords': tree_records,
          'operations': verified_operations, 'sourceChecks': source_checks, 'pinCount': 41,
          'catalogOldFollowerExactCurrent': True, 'candidateImports': 0,
          'swiftTests': 0, 'simulatorOperations': 0, 'productAcceptance': False,
          'semanticReview': [
              'Whole driver and original hooks reviewed: exact direct parent/tree and fixed sources precede creation/build; original 532/533 library sources and 107 test sources retained.',
              'Whole original owner and descendant monitor are reused; every direct command has a fresh monitor without within-command identity eviction. Original resource caps remain explicit and cold full-App fit is unknown.',
              'Genuine full41 resolution is checked against the whole committed seed and actual physical checkout states before/after test execution.',
              'Native15 frameworks and5 supports use the canonical current4e35 catalog and unchanged original installer/verifier; two original Expo receipts must equal literal Xcode27.2 producer identity.',
              'Original test enumeration is distinct from test acceptance; exact methods require literal Passed XCResult leaves plus actual original command and descendant closure.',
              'The old writer appends the reviewed disk probe to its untouched original16 methods. Current original25 methods, App3 and NativeScript1 sources remain whole; only three candidate identity literals follow9e355.',
              'Old store export happens after positive original process/simulator/source closure, retains ten raw origin roles, and forbids SQL synthesis or rewriting.',
              'Current import authenticates exact original successful run/job/artifact before build; transport bounds, every member identity, exact store inventory and location-only relocation are checked.',
              'Migration and reopen execute as separate original test processes and require distinct process nonces; real disk/SDK/runtime acceptance is still pending.',
              'Products are retained whole with original inventories and one genuine archive; failed tests and unknown closure remain failures.',
              'Workflow is manual-only with read-only actions/contents permission. Default registration and Root activation remain separate required steps.'
          ],
          'remainingGates': ['Root exact source publication and manual workflow registration',
                             'Real hosted original old-writer build and original SQL output',
                             'Current request binding to the genuine old artifact',
                             'Current original App3, NativeScript handler-state and migration/reopen runtime acceptance']}
(OUT / 'whole-source-inverse-review.json').write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps({'status': report['status'], 'payloads': 68, 'changes': len(verified_operations),
                  'added': 24, 'modified': 3, 'trees': len(tree_records), 'pins': 41}))
