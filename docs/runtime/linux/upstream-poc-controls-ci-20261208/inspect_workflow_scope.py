"""Read-only source comparison for the original updater controls extension."""

import ast
import hashlib
import json
from pathlib import Path
import re
import subprocess


BASE = '3249fce8570743688401efe39b93789e90bd996c'
ROOT = Path(__file__).resolve().parents[4]
WORKFLOW = '.github/workflows/check-runtime-dependency-updates.yml'
TESTS = 'Scripts/Runtime/Tests/test_updater_dispatcher.py'


def original(path):
    return subprocess.check_output(['git', 'show', BASE + ':' + path], cwd=ROOT, timeout=15).decode()


def job(source, name):
    tail = source.split('  ' + name + ':\n', 1)[1]
    return re.split(r'^  [A-Za-z][A-Za-z0-9_-]*:\s*$', tail, maxsplit=1, flags=re.MULTILINE)[0]


def python_body(source, name):
    tail = job(source, name).split('        run: |\n', 1)[1]
    lines = []
    for line in tail.splitlines():
        if line and not line.startswith('          '):
            break
        lines.append(line[10:])
    return '\n'.join(lines)


def methods(source):
    return {node.name + '.' + method.name: ast.dump(method, include_attributes=False)
            for node in ast.parse(source).body if isinstance(node, ast.ClassDef)
            for method in node.body if isinstance(method, ast.FunctionDef) and method.name.startswith('test_')}


def main():
    before = original(WORKFLOW)
    after = (ROOT / WORKFLOW).read_text()
    old_tests = methods(original(TESTS))
    current_tests = methods((ROOT / TESTS).read_text())
    protected_jobs = ('update-and-verify', 'swiftpm', 'linux-source-native')
    producer_calls = lambda source: [line.strip() for line in source.splitlines()
                                     if 'swipterm-source-poc.py ' in line]
    report = {
        'schema': 1,
        'scope': 'Read-only source comparison, not execution of child suites or hosted CI',
        'baseCommit': BASE,
        'workflowSHA256': hashlib.sha256(after.encode()).hexdigest(),
        'originalWorkflowSHA256': hashlib.sha256(before.encode()).hexdigest(),
        'dispatcherTestSHA256': hashlib.sha256((ROOT / TESTS).read_bytes()).hexdigest(),
        'originalTestCount': len(old_tests),
        'originalTestASTsUnchanged': {name: current_tests.get(name) == value for name, value in old_tests.items()},
        'protectedJobBodiesUnchanged': {name: job(before, name) == job(after, name) for name in protected_jobs},
        'originalDispatcherPythonUnchanged': python_body(before, 'dispatch') == python_body(after, 'dispatch'),
        'sourceProducerCallsUnchanged': producer_calls(before) == producer_calls(after),
        'sourceProducerCalls': producer_calls(after),
        'originalSourceDefaultUnchanged': "options: [original-0801, original-0804]\n        default: original-0801\n" in after,
        'runtimeAcceptance': False,
        'physicalDeviceAcceptance': False,
        'distributionAllowed': False,
    }
    passed = (all(report['originalTestASTsUnchanged'].values())
              and all(report['protectedJobBodiesUnchanged'].values())
              and report['originalDispatcherPythonUnchanged']
              and report['sourceProducerCallsUnchanged']
              and len(report['sourceProducerCalls']) == 10
              and report['originalSourceDefaultUnchanged'])
    report['status'] = 'SOURCE_SCOPE_MATCH' if passed else 'FAILED'
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
