"""Bind frozen R6 inputs and execute only three affected CI receipt controls."""
import ast
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
OWNER = Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
INTEGRATED = Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
INTEGRATED_REFERENCE = '8e10fc2e'
BASE = '155cb5ba3d3fcde0f6ad255520f0b6dce8f1719e'
R6 = 'a57e71263429906c7dd95b1124313a82b0833cab'
R5 = '8d2a4be9ab848b07576cf22d5d0047ba76279c7f'
W = '.github/workflows/check-runtime-dependency-updates.yml'
T = 'Scripts/Runtime/Tests/test_updater_dispatcher.py'
CT = 'Scripts/Runtime/linux-poc/test_compatibility.py'
NEW = 'Scripts/Runtime/linux-poc/compatibility/fetch-name-bindings.json'
EVIDENCE = ROOT/'docs/runtime/linux/upstream-poc-controls-ci-20261208/compatibility44'
EXPECTED = {W: 'fdd22ed0dbb40a8b894c5cdcbed4e31de2da3443016fcfc45aac340fc04aa28b',
            T: '2b424e5fd697726ec346cdd30269653f13e4babdfcb1472ee2cb1fc39f6e39c7'}
METHODS = [
    'ControlJobTests.test_exact_read_only_job_captures_source_run_and_raw_suite_evidence',
    'ControlJobTests.test_missing_required_control_is_a_recorded_failure_without_execution',
    'ControlJobTests.test_zero_exit_with_skipped_or_insufficient_controls_is_not_accepted',
]

def sha(b):
    return hashlib.sha256(b).hexdigest()

def git(repo, *args):
    return subprocess.run(['git', '--no-optional-locks', *args], cwd=repo,
                          capture_output=True, check=True, timeout=15).stdout

def object_bytes(path, commit=R6):
    return git(OWNER, 'show', commit+':'+path)

def git_oid(b):
    return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()

def test_methods(b):
    found = {}
    for cls in ast.parse(b).body:
        if isinstance(cls, ast.ClassDef):
            for fun in cls.body:
                if isinstance(fun, (ast.FunctionDef, ast.AsyncFunctionDef)) and fun.name.startswith('test_'):
                    found[cls.name+'.'+fun.name] = ast.dump(fun, include_attributes=False)
    return found

def controller_values(text):
    lines = text.splitlines()
    start = lines.index('          import datetime, hashlib, json, os, pathlib, platform, re, subprocess, sys, time, traceback')
    end = next(i for i in range(start+1, len(lines)) if lines[i] and not lines[i].startswith('          '))
    code = '\n'.join(line[10:] if line else '' for line in lines[start:end])
    tree = ast.parse(code)
    assignments = {target.id: node.value for node in tree.body if isinstance(node, ast.Assign)
                   for target in node.targets if isinstance(target, ast.Name)}
    required = ast.literal_eval(assignments['SOURCE_FILES'])
    suites = []
    for row in assignments['SUITES'].elts:
        name, cwd, argv, minimum = row.elts
        command = []
        for element in argv.elts:
            if isinstance(element, ast.Attribute) and isinstance(element.value, ast.Name) and element.value.id == 'sys' and element.attr == 'executable':
                command.append('sys.executable')
            else:
                command.append(ast.literal_eval(element))
        suites.append({'id': ast.literal_eval(name), 'cwd': ast.literal_eval(cwd),
                       'argv': command, 'minimumTests': ast.literal_eval(minimum)})
    return required, suites

def main():
    assert not EVIDENCE.exists(), 'One-shot evidence directory already exists'
    assert git(ROOT, 'rev-parse', 'HEAD').decode().strip() == BASE
    source_bytes = {path: (ROOT/path).read_bytes() for path in EXPECTED}
    assert {path: sha(b) for path, b in source_bytes.items()} == EXPECTED
    changed_paths = set(git(ROOT, 'diff', '--name-only').decode().splitlines())
    assert changed_paths == {W, T}, changed_paths
    old_workflow = git(ROOT, 'show', BASE+':'+W).decode()
    workflow = source_bytes[W].decode()
    old_min = "[sys.executable, '-m', 'unittest', '-v', 'test_compatibility'], 37)"
    new_min = "[sys.executable, '-m', 'unittest', '-v', 'test_compatibility'], 44)"
    new_line = "              '"+NEW+"',\n"
    assert workflow.count(new_line) == workflow.count(new_min) == 1
    assert workflow.replace(new_line, '', 1).replace(new_min, old_min, 1) == old_workflow
    required, suites = controller_values(workflow)
    old_required, old_suites = controller_values(old_workflow)
    assert len(required) == len(set(required)) == 39
    assert [path for path in required if path != NEW] == list(old_required)
    assert len(suites) == 4 and [s['minimumTests'] for s in suites] == [24, 91, 24, 44]
    assert [{k: v for k, v in row.items() if k != 'minimumTests'} for row in suites] == [
        {k: v for k, v in row.items() if k != 'minimumTests'} for row in old_suites]
    own = test_methods(source_bytes[T])
    old_own = test_methods(git(ROOT, 'show', BASE+':'+T))
    assert len(own) == len(old_own) == 24 and set(own) == set(old_own)
    assert sorted(k for k in own if own[k] != old_own[k]) == sorted(METHODS)
    compatibility = object_bytes(CT)
    assert sha(compatibility) == 'b110827b28eb9ba48cadd96919f173fb5b1909a4c62ffdde17ff6596bdc73599'
    compatibility_methods = test_methods(compatibility)
    old_compatibility_methods = test_methods(object_bytes(CT, R5))
    assert len(compatibility_methods) == 44 and len(old_compatibility_methods) == 37
    added = sorted(set(compatibility_methods)-set(old_compatibility_methods))
    changed_old = sorted(k for k in old_compatibility_methods
                         if compatibility_methods.get(k) != old_compatibility_methods[k])
    assert len(added) == 7
    assert changed_old == ['EvidenceAdmissionTests.test_successful_admission_is_bound_once_to_actual_request']
    new_bytes = object_bytes(NEW)
    assert len(new_bytes) == 28884 and sha(new_bytes) == 'b8bde241f099096f4732970542e4c359a4b58b087847a4146d4f78a9f616dbb6'
    prefix = 'Scripts/Runtime/linux-poc/compatibility/'
    old_inventory = git(OWNER, 'ls-tree', '-r', '--name-only', R5, '--', prefix).decode().splitlines()
    inventory = git(OWNER, 'ls-tree', '-r', '--name-only', R6, '--', prefix).decode().splitlines()
    assert set(inventory)-set(old_inventory) == {NEW}
    assert not set(old_inventory)-set(inventory)
    fixture_paths = [path for path in inventory if path.startswith(prefix+'fixtures/')]
    assert len(fixture_paths) == 11
    for path in fixture_paths:
        assert object_bytes(path) == object_bytes(path, R5), path
    bindings = []
    integrated_commit = git(INTEGRATED, 'rev-parse', INTEGRATED_REFERENCE+'^{commit}').decode().strip()
    comparator_paths = {'Scripts/Runtime/Tests/test_framework_artifact_sections.py',
                        'Scripts/Runtime/compare_framework_artifact_sections.py'}
    integrated_differences = []
    for path in required:
        if path in source_bytes:
            b = source_bytes[path]
            origin = {'kind': 'owned-ci-successor-working-bytes', 'baseCommit': BASE}
        elif path in comparator_paths:
            b = git(INTEGRATED, 'show', integrated_commit+':'+path)
            origin = {'kind': 'immutable-integrated-root-source', 'commit': integrated_commit}
        else:
            b = object_bytes(path)
            origin = {'kind': 'immutable-owner-git-source', 'commit': R6}
        if path not in source_bytes:
            previous = subprocess.run(['git', '--no-optional-locks', 'show', integrated_commit+':'+path],
                                      cwd=INTEGRATED, capture_output=True, timeout=15)
            if previous.returncode != 0 or previous.stdout != b:
                integrated_differences.append({'path': path,
                    'integratedReferenceExists': previous.returncode == 0,
                    'integratedReferenceSHA256': sha(previous.stdout) if previous.returncode == 0 else None,
                    'selectedSourceSHA256': sha(b)})
        bindings.append({'path': path, 'bytes': len(b), 'sha256': sha(b), 'gitBlobID': git_oid(b),
                         'origin': origin})
    binding = {'schemaVersion': 1, 'scope': 'Static immutable Git/source/AST binding; no owner module imported or executed',
        'ciBase': BASE, 'compatibilityCommit': R6,
        'compatibilityParent': git(OWNER, 'rev-parse', R6+'^').decode().strip(),
        'referenceCompatibilityCommit': R5, 'requiredInputs': list(required),
        'requiredInputCount': len(required), 'sourceBindings': bindings,
        'integratedRootReference': integrated_commit,
        'separatelyIntegratedComparatorPaths': sorted(comparator_paths),
        'ownerInputsDifferingFromIntegratedRootReference': integrated_differences,
        'testSource': {'path': CT, 'bytes': len(compatibility), 'sha256': sha(compatibility),
            'gitBlobID': git_oid(compatibility), 'testMethodCount': 44, 'newTestMethods': added,
            'changedExistingMethodASTs': changed_old, 'unchangedExistingMethodASTCount': 36},
        'newMetadataFixture': {'path': NEW, 'bytes': len(new_bytes), 'sha256': sha(new_bytes), 'gitBlobID': git_oid(new_bytes)},
        'compatibilityDirectoryAddedPaths': [NEW], 'compatibilityDirectoryRemovedPaths': [],
        'unchangedGuestFixtureFileCount': 11, 'dispatcherTestMethodCount': 24,
        'changedDispatcherTestMethods': METHODS, 'unchangedOtherDispatcherMethodASTCount': 21,
        'workflowDeltaExactlyOneRequiredPathAndOneMinimumInteger': True,
        'otherWorkflowBytesUnchanged': True, 'suiteCommandsUnchanged': True,
        'suites': suites, 'totalMinimum': 183, 'ownerModuleExecuted': False,
        'hostedCIExecuted': False, 'runtimeAcceptance': False}
    EVIDENCE.mkdir(parents=True)
    (EVIDENCE/'source-binding.json').write_text(json.dumps(binding, indent=2, sort_keys=True)+'\n')
    (EVIDENCE/'validate_and_run_once.py').write_bytes(Path(__file__).read_bytes())
    argv = ['/Applications/Xcode.app/Contents/Developer/usr/bin/python3', T, '-v', *METHODS]
    started = datetime.now(timezone.utc).isoformat()
    clock = time.monotonic()
    result = subprocess.run(argv, cwd=ROOT, capture_output=True, timeout=45,
                            env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
    duration = time.monotonic()-clock
    (EVIDENCE/'controls.stdout').write_bytes(result.stdout)
    (EVIDENCE/'controls.stderr').write_bytes(result.stderr)
    receipt = {'schemaVersion': 1, 'baseCommit': BASE, 'compatibilityCommit': R6,
        'startedUTC': started, 'finishedUTC': datetime.now(timezone.utc).isoformat(),
        'durationSeconds': duration, 'argv': argv, 'exitCode': result.returncode,
        'pythonVersion': sys.version, 'actualExecutedTestMethods': 3,
        'scope': 'Only three affected receipt-controller methods with synthetic suite processes.44 accepted;43 with exit-zero OK rejected; skipped controls rejected; missing required metadata fixture stops before any child suite. No owner compatibility, POC, comparator, full dispatcher, hostedCI or native execution.',
        'sourceSHA256': EXPECTED, 'compatibilitySource': binding['testSource'],
        'newMetadataFixture': binding['newMetadataFixture'], 'dispatcherMethodCount': 24,
        'unchangedOtherTestMethodASTs': 21, 'suiteCount': 4, 'requiredInputCount': 39,
        'requiredMinimums': {'dispatcher': 24, 'poc': 91, 'frameworkIdentity': 24, 'compatibility': 44},
        'totalMinimum': 183, 'unchangedGuestFixtureFileCount': 11,
        'workflowDeltaExactlyOneRequiredPathAndOneMinimumInteger': True,
        'sourceBindingSHA256': sha((EVIDENCE/'source-binding.json').read_bytes()),
        'stdoutSHA256': sha(result.stdout), 'stderrSHA256': sha(result.stderr),
        'hostedCIExecuted': False, 'runtimeAcceptance': False,
        'physicalDeviceAcceptance': False, 'distributionAllowed': False}
    (EVIDENCE/'controls.json').write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n')
    (EVIDENCE/'delta.patch').write_bytes(git(ROOT, 'diff', '--', W, T))
    assert {path: sha((ROOT/path).read_bytes()) for path in EXPECTED} == EXPECTED
    print(json.dumps({'evidence': str(EVIDENCE), 'exitCode': result.returncode,
        'durationSeconds': duration, 'sourceBindingSHA256': receipt['sourceBindingSHA256'],
        'controlsSHA256': sha((EVIDENCE/'controls.json').read_bytes()), 'stderr': result.stderr.decode(),
        'sourceSHA256': EXPECTED}, sort_keys=True))
    raise SystemExit(result.returncode)

if __name__ == '__main__':
    main()
