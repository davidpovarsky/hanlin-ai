"""Independent Root whole-source review. Imports no candidate code."""
import ast
import copy
import hashlib
import json
from pathlib import Path
import yaml

ROOT = Path('/workspace/scratch/ae335eba85e3/root_host441_continuation_review1')
payloads = json.loads((ROOT / 'matched-primary-source-index.json').read_bytes())
data = {row['row']['name']: row['body'].encode() for row in payloads}


def identity(body):
    return {'bytes': len(body), 'sha256': hashlib.sha256(body).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(body)).encode() + b'\0' + body).hexdigest()}


def bound(body, pin):
    observed = identity(body)
    assert all(observed[key] == pin[key] for key in observed), (observed, pin)
    return observed


def typed_equal(left, right):
    return json.dumps(left, ensure_ascii=False, separators=(',', ':')) == json.dumps(right, ensure_ascii=False, separators=(',', ':'))


for row in payloads:
    bound(row['body'].encode(), row['row'])
assert len(payloads) == 20 and sum(len(row['body'].encode()) for row in payloads) == 4239504
inverse = json.loads(data['full-inverse.json'])
assert len(inverse['files']) == 4 and len(inverse['sourceOperations']) == 45 and len(inverse['specOperations']) == 20
for row in inverse['files']:
    name = row['localName']
    before, after = data['before/' + name], data['after/' + name]
    bound(before, row['before']); bound(after, row['after'])
    if name != 'spec.json':
        operations = [op for op in inverse['sourceOperations'] if op['file'] == name]
        observed = before
        for op in operations:
            at = op['byteOffset']; old, new = op['before'].encode(), op['after'].encode()
            assert observed[at:at + len(old)] == old
            observed = observed[:at] + new + observed[at + len(old):]
        assert observed == after
        for op in reversed(operations):
            at = op['byteOffset']; old, new = op['before'].encode(), op['after'].encode()
            assert observed[at:at + len(new)] == new
            observed = observed[:at] + old + observed[at + len(new):]
        assert observed == before
    else:
        value = json.loads(before)
        for op in inverse['specOperations']:
            parent = value
            for key in op['path'][:-1]:
                parent = parent[key]
            leaf = op['path'][-1]
            assert list(parent) == op['parentKeyOrderBefore']
            assert (leaf in parent) is op['beforePresent']
            if op['beforePresent']:
                assert typed_equal(parent[leaf], op['before'])
            parent[leaf] = copy.deepcopy(op['after'])
            assert list(parent) == op['parentKeyOrderAfter']
        assert (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode() == after
        for op in reversed(inverse['specOperations']):
            parent = value
            for key in op['path'][:-1]:
                parent = parent[key]
            leaf = op['path'][-1]
            assert list(parent) == op['parentKeyOrderAfter'] and typed_equal(parent[leaf], op['after'])
            if op['beforePresent']:
                parent[leaf] = copy.deepcopy(op['before'])
            else:
                del parent[leaf]
            reordered = {key: parent[key] for key in op['parentKeyOrderBefore']}
            parent.clear(); parent.update(reordered)
        assert (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode() == before

declarations = {}
for name in ('controller.py', 'helper.py'):
    before, after = data['before/' + name].decode(), data['after/' + name].decode()
    old = {n.name: ast.get_source_segment(before, n) for n in ast.parse(before).body if isinstance(n, (ast.FunctionDef, ast.ClassDef))}
    new = {n.name: ast.get_source_segment(after, n) for n in ast.parse(after).body if isinstance(n, (ast.FunctionDef, ast.ClassDef))}
    assert set(old).issubset(new)
    declarations[name] = {'unchanged': sorted(k for k in old if old[k] == new[k]),
                          'changed': sorted(k for k in old if old[k] != new[k]),
                          'added': sorted(set(new) - set(old))}
assert len(declarations['controller.py']['unchanged']) == 30
assert len(declarations['helper.py']['unchanged']) == 37
assert declarations['controller.py']['added'] == ['retain_original_nativescript_wrapper']
assert declarations['helper.py']['added'] == ['completed_host_admission', 'completed_host_original', 'completed_host_policy',
                                            'completed_host_root', 'join_completed_host_preparation_source', 'restore_completed_host_originals']

old = json.loads(data['before/spec.json']); new = json.loads(data['after/spec.json'])
assert old['ready'] is True and new['ready'] is False
limits = copy.deepcopy(new['limits'])
assert limits.pop('maximumRestorationOwnedCommands') == 61
assert limits.pop('totalDirectOwnerRunCalls') == 73
new_accounting = limits['physicalRestorationAccounting'].pop('completedHost441Continuation')
old_limits = copy.deepcopy(old['limits'])
assert old_limits.pop('maximumRestorationOwnedCommands') == 60
assert old_limits.pop('totalDirectOwnerRunCalls') == 72
assert typed_equal(limits, old_limits)
assert new_accounting['restorationMaximum'] == 61 and new_accounting['totalMaximum'] == 73
assert new_accounting['originalPerOwnerCap'] == 80
budget = json.loads(data['budget-proof.json'])
assert sum(row['ownerCalls'] for row in budget['fullPreparationOwnerCallAllocation']) == 61
assert budget['totalMaximum'] == 61 + 7 + 5 == 73
assert budget['transportAPIGETs'] == new_accounting['transportAPIGETs'] and len(budget['transportAPIGETs']) == 4
assert budget['maximumTokenFreeStorageRedirectGETs'] == 1 and budget['childCommandsBatchedInsideTransport'] == 0

controller = ast.parse(data['after/controller.py'])
head = next(node for node in controller.body if isinstance(node, ast.FunctionDef) and node.name == 'head_scope')
rev_parse = [node for node in ast.walk(head) if isinstance(node, ast.List) and len(node.elts) > 2
             and all(isinstance(leaf, ast.Constant) and isinstance(leaf.value, str) for leaf in node.elts)
             and [leaf.value for leaf in node.elts[:2]] == ['git', 'rev-parse']]
assert len(rev_parse) == 1
operands = [leaf.value for leaf in rev_parse[0].elts][2:]
assert len(operands) == 38 and max(value.count('^') for value in operands) <= 18
workflow_before = yaml.load(data['before/workflow.yml'], Loader=yaml.BaseLoader)
workflow_after = yaml.load(data['after/workflow.yml'], Loader=yaml.BaseLoader)
assert typed_equal(workflow_before['on'], workflow_after['on'])
assert typed_equal(workflow_before['permissions'], workflow_after['permissions'])
assert workflow_before['jobs'].keys() == workflow_after['jobs'].keys()
for job in workflow_before['jobs']:
    if job != 'sdk-mini-composition':
        assert typed_equal(workflow_before['jobs'][job], workflow_after['jobs'][job])
job = workflow_after['jobs']['sdk-mini-composition']
assert job['timeout-minutes'] == '210' and job['runs-on'] == 'xcode-27'
assert [step['with']['fetch-depth'] for step in job['steps'] if step.get('uses', '').startswith('actions/checkout@')] == ['18']
assert new['fixedSources']['Scripts/Runtime/current_preparation_reuse.py'] == {
    key: identity(data['after/helper.py'])[key] for key in ('bytes', 'sha256')}
owner = (ROOT / 'original-query-owner.py').read_bytes()
assert len(owner) == 70154 and hashlib.sha256(owner).hexdigest() == '2f0670a53e752dcc266e2b9cd961a35735f6531330a10a25eaa200ab60e11143'
assert new['fixedSources']['Scripts/ProductSplit/query_isolation_route.py'] == old['fixedSources']['Scripts/ProductSplit/query_isolation_route.py']

report = {'schema': 'root-completed-host441-continuation-source-review-v1', 'status': 'PASS_SOURCE_ONLY_FOUR_FILE_CONTINUATION',
          'parent': inverse['base'], 'files': inverse['files'], 'wholeForwardInverse': True,
          'sourceSplices': 45, 'typedJSONOperations': 20, 'payloads': 20, 'payloadBytes': 4239504,
          'declarations': declarations, 'lineageOperands': operands, 'fetchDepth': 18,
          'budget': {'prepare': 61, 'reuseFive': 7, 'paired': 5, 'total': 73, 'originalMaximum': 80,
                     'onlyResourceAllocationChange': 'One explicit extra direct441 ancestry diff; original disk/memory/deadline/process/log/cleanup controls unchanged.'},
          'originalBinder': {'source': identity(owner), 'name': 'bind_regenerated_tracked_inputs',
                             'changed': False, 'requiredPostcondition': 'All ten expected leaf identities and changed-path set must remain whole; only actual published catalog binding may update.'},
          'semantics': [
              'Original19 install retained; whole installed NativeScript wrapper and upstream must match the original support ZIP and original checked-in wrapper. No source or wrapper synthesis.',
              'New transport has four same-repository authenticated API GETs, at most one explicitly token-free storage hop, no redirect following, no child commands and no retries.',
              'Whole234618057B artifact SHA,449 original members,272477227B expanded inventory and every original selected role must match before reuse.',
              'Actual441 aggregate/exporter failure remains literal; original successful199 command, positive descendant closure, exact case names/order and packed Jitless are separate evidence.',
              'Current151 Host source/test/fixture/lock/validator inputs,404 SDK inputs, runtime and whole archive are qualified against the original; generated documentation retains441 attribution.',
              'No Host199, foreground53, accepted five or other accepted behavioral suites are replayed. Original pending paired product/build/test/export remains real execution.',
              'Exact4M direct441 source ancestry is required; current Anytype9e pin/catalog and standalone original App source are not changed.',
              'No original owner/global bound is raised; unknown later paired-build process demand remains an explicit risk. Failure cannot trigger automatic fallback.'
          ], 'runtimeExecuted': False, 'nativeCompiled': False, 'testsExecuted': 0,
          'remaining': ['Exact ready-only Root activation and source ref publication', 'Single original workflow dispatch',
                        'Actual catalog export/install/admission and paired companion production']}
(ROOT / 'independent-review.json').write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps({'status': report['status'], 'sourceSplices': 45, 'typedJSONOperations': 20,
                  'unchangedDeclarations': [30, 37], 'lineageOperands': 38, 'totalCommands': 73}))
