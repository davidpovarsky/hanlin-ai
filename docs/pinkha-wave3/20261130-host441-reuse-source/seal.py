import ast
import copy
import hashlib
import json
from pathlib import Path

B = Path(__file__).resolve().parent
PATHS = {'controller.py': 'Scripts/ProductSplit/sdk_mini_composition.py',
         'helper.py': 'Scripts/Runtime/current_preparation_reuse.py',
         'workflow.yml': '.github/workflows/validate-app-split.yml',
         'spec.json': 'Scripts/ProductSplit/sdk_mini_composition_inputs.json'}
ORIGINAL = {'controller.py': '64b05137e904c70b52528a0e3ab6f165e3b3b3cd',
            'helper.py': '39cf3ccc921d6061b9d4308d371eaa02f717c122',
            'workflow.yml': '17eda469bab85075d3376c47156c3046e7e1efd8',
            'spec.json': '177120cfc442fcb1ed9df1103d509d70d3f7e005'}


def identity(raw):
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()}


def output(name, value):
    (B / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n')


splices = json.loads((B / 'source-splices.json').read_bytes())
operations = json.loads((B / 'spec-operations.json').read_bytes())
pairs, definitions = [], {}
for name, repo_path in PATHS.items():
    before, after = (B / 'before' / name).read_bytes(), (B / 'after' / name).read_bytes()
    assert identity(before)['gitBlob'] == ORIGINAL[name]
    if name == 'spec.json':
        current = json.loads(before)
        for op in operations:
            parent = current
            for key in op['path'][:-1]: parent = parent[key]
            key = op['path'][-1]
            assert list(parent) == op['parentKeyOrderBefore'] and (key in parent) == op['beforePresent']
            assert not op['beforePresent'] or parent[key] == op['before']
            parent[key] = copy.deepcopy(op['after'])
            assert list(parent) == op['parentKeyOrderAfter']
        assert (json.dumps(current, ensure_ascii=False, indent=2) + '\n').encode() == after
        for op in reversed(operations):
            parent = current
            for key in op['path'][:-1]: parent = parent[key]
            key = op['path'][-1]
            assert list(parent) == op['parentKeyOrderAfter'] and parent[key] == op['after']
            if op['beforePresent']: parent[key] = op['before']
            else: del parent[key]
            assert list(parent) == op['parentKeyOrderBefore']
        assert (json.dumps(current, ensure_ascii=False, indent=2) + '\n').encode() == before
    else:
        rows = [row for row in splices if row['file'] == name]
        current = before
        for row in rows:
            at, old, new = row['byteOffset'], row['before'].encode(), row['after'].encode()
            assert current[at:at + len(old)] == old
            current = current[:at] + new + current[at + len(old):]
        assert current == after
        for row in reversed(rows):
            at, old, new = row['byteOffset'], row['before'].encode(), row['after'].encode()
            assert current[at:at + len(new)] == new
            current = current[:at] + old + current[at + len(new):]
        assert current == before
    pairs.append({'path': repo_path, 'mode': '100644', 'localName': name,
                  'before': identity(before), 'after': identity(after), 'wholeForward': 'PASS', 'wholeInverse': 'PASS'})
    if name.endswith('.py'):
        def declarations(raw):
            text = raw.decode()
            return {node.name: ast.get_source_segment(text, node).encode() for node in ast.parse(text).body
                    if isinstance(node, (ast.FunctionDef, ast.ClassDef))}
        old, new = declarations(before), declarations(after)
        assert not old.keys() - new.keys()
        definitions[name] = {
            'unchanged': [{'name': name, **identity(old[name])} for name in sorted(old.keys() & new.keys()) if old[name] == new[name]],
            'changed': [{'name': name, 'before': identity(old[name]), 'after': identity(new[name])}
                        for name in sorted(old.keys() & new.keys()) if old[name] != new[name]],
            'added': [{'name': name, **identity(new[name])} for name in sorted(new.keys() - old.keys())],
            'removed': []}
        if name == 'controller.py':
            assert identity(new['retain_native_compiler_receipts'])['sha256'] == '0255cd512f19fe66c663553447da96e9896715c6f013578be751533aaa15be68'
            for name in ('metadata', 'file_identity', 'ProducerOwner', 'copy_original_file', 'run_observed',
                         'observed_owner', 'reuse_lifetime', 'resolve_dependencies', 'generate_current_fixtures'):
                assert old[name] == new[name]
        else:
            for name in ('whole', 'live', 'physical', 'stable', 'require_system_compiler_metadata',
                         'system_compiler_identity', 'exact_merged_swift_version', 'lineage_regression_admission',
                         'four_regression_admission', 'verify_originals', 'foreground_admission',
                         'host_admission', 'host_refresh_policy', 'fresh_host_admission',
                         'join_host_refresh_preparation_source'):
                assert old[name] == new[name]

before_spec = json.loads((B / 'before/spec.json').read_bytes())
spec = json.loads((B / 'after/spec.json').read_bytes())
assert spec['ready'] is False and before_spec['ready'] is True
assert spec['fixedSources']['Scripts/Runtime/current_preparation_reuse.py'] == {
    key: identity((B / 'after/helper.py').read_bytes())[key] for key in ('bytes', 'sha256')}
for key in ('nativeInputs', 'sharedSourceRows', 'outsideSourceRows', 'packageRoots', 'unmodifiedFiveReuse',
            'expectedResolvedPins', 'companionExport', 'changedPaths'):
    assert spec[key] == before_spec[key]
for path, pin in spec['fixedSources'].items():
    if path != 'Scripts/Runtime/current_preparation_reuse.py': assert pin == before_spec['fixedSources'][path]
assert spec['preparationEvidenceReuse']['hostRefresh'] == before_spec['preparationEvidenceReuse']['hostRefresh']
unchanged_limits = {k: v for k, v in before_spec['limits'].items()
                    if k not in ('maximumRestorationOwnedCommands', 'totalDirectOwnerRunCalls', 'physicalRestorationAccounting')}
assert all(spec['limits'][k] == v for k, v in unchanged_limits.items())
for key, old in before_spec['limits']['physicalRestorationAccounting'].items():
    assert spec['limits']['physicalRestorationAccounting'][key] == old
assert spec['limits']['maximumRestorationOwnedCommands'] == 61 and spec['limits']['totalDirectOwnerRunCalls'] == 73

old_workflow, workflow = [(B / side / 'workflow.yml').read_text() for side in ('before', 'after')]
marker = '\n  sdk-mini-composition:\n'
assert old_workflow.split(marker)[0] == workflow.split(marker)[0]
selected = workflow.split(marker)[1]
assert selected.count('fetch-depth: 18') == 1 and 'fetch-depth: 17' not in selected
assert 'timeout-minutes: 210' in selected and 'HOST_PROOF_MODE: host441-completed-reuse-v1' in selected
tree = ast.parse((B / 'after/controller.py').read_text())
head = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == 'head_scope')
call = next(n for n in ast.walk(head) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute)
            and n.func.attr == 'run' and n.args and isinstance(n.args[0], ast.List))
operands = ast.literal_eval(call.args[0])[2:]
depth = max(s.count('^1') + s.count('^2') for s in operands)
assert len(operands) == 38 and depth == 17
head_labels = [ast.literal_eval(n.args[1]) for n in ast.walk(head)
               if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == 'run']
assert len(head_labels) == 9 and head_labels.count('composition-exact-completed-host-child') == 1
groups = [
    {'name': 'fixed system compiler observation and actual Swift version', 'ownerCalls': 2},
    {'name': 'exact source generations/deltas/clean status', 'ownerCalls': 9, 'labels': head_labels},
    {'name': 'complete current source census before restore', 'ownerCalls': 1},
    {'name': 'four original5fa run/job/artifact/ZIP reads', 'ownerCalls': 4},
    {'name': 'original current target membership', 'ownerCalls': 1},
    {'name': 'original native release metadata', 'ownerCalls': 1},
    {'name': 'twenty original exact native/support archive reads', 'ownerCalls': 20},
    {'name': 'original tracked native Git-tree preservation', 'ownerCalls': 1},
    {'name': 'two original selective native/support installers', 'ownerCalls': 2},
    {'name': 'four-API-GET completed441 custody phase', 'ownerCalls': 1, 'apiGETs': 4, 'maximumTokenFreeStorageGETs': 1, 'childCommands': 0},
    {'name': 'unchanged original export, verify and publish', 'ownerCalls': 3},
    {'name': 'unchanged original full current catalog install', 'ownerCalls': 1},
    {'name': 'unchanged original native source verification', 'ownerCalls': 1},
    {'name': 'ten original signed root checks', 'ownerCalls': 10},
    {'name': 'original deterministic widget fixture generation', 'ownerCalls': 1},
    {'name': 'complete current source census after restore', 'ownerCalls': 1},
    {'name': 'exact effective tracked-source diff', 'ownerCalls': 1},
    {'name': 'current original preparation/source/runtime admission', 'ownerCalls': 1},
]
assert sum(row['ownerCalls'] for row in groups) == 61
budget = json.loads((B / 'budget-proof.json').read_bytes())
budget['fullPreparationOwnerCallAllocation'] = groups
budget['unmodifiedOwnerAndResourceConstants'] = unchanged_limits
output('budget-proof.json', budget)

inverse = {'schema': 'hanlin-completed441-four-file-whole-inverse-v1',
    'base': {'repository': 'davidpovarsky/hanlin-ai', 'commit': '441b0cb4ca01e4bbd4db477cb5ca9e68a514f868',
             'tree': '07ef07fb106c7f17ecdccf4c70ba9c7dcc8c4c51'},
    'status': 'WHOLE_FORWARD_AND_REVERSE_PASS', 'files': pairs,
    'sourceFormat': 'SEQUENTIAL_UTF8_BYTE_OFFSET_SPLICES', 'sourceOperations': splices,
    'specFormat': 'TYPED_JSON_REPLACE_OR_APPEND_WITH_EXACT_PARENT_KEY_ORDER', 'specOperations': operations,
    'jsonEncoding': 'UTF8 ensure_ascii=false indent=2 final newline; whole numeric/key-order roundtrip'}
output('full-inverse.json', inverse)
output('declaration-proof.json', definitions)
output('qualification.json', {
    'schema': 'hanlin-completed441-source-qualification-v1', 'status': 'PASS_SOURCE_ONLY',
    'sourcePairs': pairs, 'sourceSplices': len(splices), 'typedJSONOperations': len(operations),
    'wholeForwardInverse': 'PASS', 'localPythonAST': {'files': 2, 'status': 'PASS_PARSE_ONLY'},
    'otherWorkflowJobs': 'WHOLE_PREFIX_IDENTICAL',
    'lineage': {'parent': inverse['base']['commit'], 'exactDelta': '4M', 'operands': 38, 'maximumParentDepth': 17, 'checkoutFetchDepth': 18},
    'originalOwnerAndObservedMonitorAndPairedAndLifetimeSources': 'WHOLE_UNCHANGED',
    'all16NativeInputsAnd19ReusedArchives': 'EXACT_ORIGINAL_IDENTITIES_REQUIRED',
    'nativeWrapperAdmission': 'Original support_paths/provenance guard plus exact whole checked-in wrapper, CRC/archive member, installed mode and preserved upstream bytes; no reconstitution or validator waiver.',
    'nativeCacheHardlink': 'Only the original archive plus its one explicitly created cache link; exact shared nine-field metadata and nlink2 required. Generic single-link file policy stays whole.',
    'newCatalogTrackedInputRebinding': 'Call original bind_regenerated_tracked_inputs; retain its receipt and require all ten leaf expectations and changed paths unchanged.',
    'actualOriginalScopes': {'runID': '46464161362', 'attempt': '2', 'aggregate': 'FAIL',
        'host': 191, 'lifecycle': 7, 'relocatedCLI': 1, 'packedProbe': 'EXECUTED_PASS',
        'currentCompanion': 'NOT_RUN', 'actualFailedLauncherBytes': 'NOT_RETAINED'},
    'original199ReuseRequired': 'Exact original full command/closure/results, all151 current inputs and runtime, whole81951109-byte archive and complete404 current fingerprint; genuine441 generated docs keep source attribution.',
    'source404Or151ProductionInputsChangedByProposal': False,
    'application9eSourceAndCatalog': 'UNCHANGED; no whole1025 or ABI equivalence inferred',
    'budget': budget,
    'runtime': 'NOT_RUN', 'behavioralTestsReplayed': 0, 'newPredicateTests': 'NOT_RUN',
    'refsAdvanced': False, 'dispatch': 'NOT_RUN'})
output('receiver-shape.json', {
    'schema': 'hanlin-completed441-receiver-shape-v1', 'status': 'INACTIVE_SOURCE_CONTRACT',
    'originalBoundCompatibilityGit': 'fa03e243315499185bef58e8b924596acefd445b',
    'sourceDelta': 'Four named controls only, direct441; the actual two-Swift validator relocation remains unchanged from48. Exactly18 Application rows,16 paired plus2 primary-only and extra AI runtime witness remain unchanged.',
    'preparationStatus': 'PASS_COMPLETED_HOST441_AND_CURRENT_PREPARATION',
    'admissionStatus': 'VERIFIED_COMPLETED_HOST441_AND_NATIVE_REUSE',
    'hostStatus': 'REUSED_VERIFIED_COMPLETED_HOST441_PASS',
    'hostOrigin': spec['preparationEvidenceReuse']['completedHostReuse']['origin'],
    'executedCurrentHostTests': False, 'originalOverallStatus': 'FAIL',
    'originalSDKManifestAndMetadata': 'Whole original441 bytes, never relabeled',
    'currentSourceBinding': 'Original151 source/test/fixture/lock closure joined to fresh checkout/runtime',
    'sdkInputCount': 404, 'preparedDocumentOutputs': 'Four whole/mode-exact original441 generated docs',
    'currentHostRefresh.status': 'ORIGINAL_HOST441_RESTORED_AND_ORIGINAL_CATALOG_PUBLISHED',
    'currentHostRefresh.nativeLauncherAdmission': 'VERIFIED_ORIGINAL_WRAPPER_AND_UPSTREAM',
    'currentTrackedCatalogBinding': 'Original function receipt; ten leaf identities and changed paths exact',
    'currentNativePublication': 'Still genuine original export/verify/publish/full install,19 archive bytes unchanged',
    'lifetimeFive': 'Actual original003c unmodified5 reused with original384/six-pin/runtime custody',
    'pairedAndCompanionProduct': 'Actual original current Mini build/export required; all products remain null',
    'actualRunID': None, 'actualCompanionProduct': None, 'activation': False})
print(json.dumps({'wholeInverse': 'PASS', 'splices': len(splices), 'typedOperations': len(operations),
                  'unchangedDeclarations': {k: len(v['unchanged']) for k, v in definitions.items()},
                  'preparationCalls': 61, 'totalCalls': 73, 'runtime': 'NOT_RUN'}))
