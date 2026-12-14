"""One attributed read-only review of retained CI183 evidence; no test execution."""
import ast
from datetime import datetime, timezone, timedelta
import hashlib
import io
import json
import math
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import zipfile

BASE = Path('/Users/m1/builds/hanlin-linux-ci183-ff770f81')
REPO = Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
OUT = Path('/Users/m1/builds/hanlin-linux-ci183-review-ff770f81')
HEAD = 'd5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8'
RUN = 48150539677
ATTEMPT = 1
JOB = 147776188937
ARTIFACT = 16209602656
BRANCH = 'hanlin/linux-admission-20261208-ff770f81'
WORKFLOW = '.github/workflows/check-runtime-dependency-updates.yml'
WORKFLOW_SHA = 'fdd22ed0dbb40a8b894c5cdcbed4e31de2da3443016fcfc45aac340fc04aa28b'
ARCHIVE_SHA = '853a0dd8d494f01835c64f2d044394f349acf74751dcf06217d5c9386eddaf68'
INPUTS = {}

def sha(b):
    return hashlib.sha256(b).hexdigest()

def git_oid(kind, b):
    return hashlib.sha1(kind.encode()+b' '+str(len(b)).encode()+b'\0'+b).hexdigest()

def read(relative, expected=None):
    path = BASE/relative
    assert path.is_file() and not path.is_symlink() and path.stat().st_size <= 1024*1024, path
    b = path.read_bytes()
    if expected:
        assert sha(b) == expected, (relative, sha(b))
    INPUTS[relative] = {'path': str(path), 'bytes': len(b), 'sha256': sha(b)}
    return b

def doc(relative, expected=None):
    return json.loads(read(relative, expected))

def git(*args, data=None):
    return subprocess.run(['git', '--no-optional-locks', *args], cwd=REPO,
                          input=data, capture_output=True, check=True, timeout=15).stdout

def utc(value):
    return datetime.fromisoformat(value.replace('Z', '+00:00'))

def embedded_values(text):
    lines = text.splitlines()
    start = lines.index('          import datetime, hashlib, json, os, pathlib, platform, re, subprocess, sys, time, traceback')
    end = next(i for i in range(start+1, len(lines)) if lines[i] and not lines[i].startswith('          '))
    code = '\n'.join(line[10:] if line else '' for line in lines[start:end])
    tree = ast.parse(code)
    assigns = {target.id: node.value for node in tree.body if isinstance(node, ast.Assign)
               for target in node.targets if isinstance(target, ast.Name)}
    paths = ast.literal_eval(assigns['SOURCE_FILES'])
    suites = []
    for row in assigns['SUITES'].elts:
        name, cwd, argv, minimum = row.elts
        command = []
        for element in argv.elts:
            if isinstance(element, ast.Attribute) and isinstance(element.value, ast.Name) and element.value.id == 'sys' and element.attr == 'executable':
                command.append('/usr/bin/python')
            else:
                command.append(ast.literal_eval(element))
        suites.append({'id': ast.literal_eval(name), 'cwd': ast.literal_eval(cwd),
                       'argv': command, 'minimumTests': ast.literal_eval(minimum)})
    return paths, suites

def source_method_ids(b, module):
    return {module+'.'+cls.name+'.'+method.name
            for cls in ast.parse(b).body if isinstance(cls, ast.ClassDef)
            for method in cls.body if isinstance(method, (ast.FunctionDef, ast.AsyncFunctionDef))
            and method.name.startswith('test_')}

def main():
    assert not OUT.exists(), 'Review directory already exists'
    run = doc('run-attempt1.json', '39f80cadcc797a08a56d64c5f6343629a0fa31d1a84af1a743b247d45c55625c')
    identified = doc('run-identified.json', '4cab1b6ac20b8d6ee02cdc35c22175117a1d48bbb261c7b17fb46adcc8a5800e')
    jobs_doc = doc('jobs-attempt1.json', '1dc0cc665aaef77bdf3447fb44cf9002edc0921b6f58e3783b00c9cd17f38c1e')
    artifacts = doc('artifacts.json', 'a96d91c53e91be12554be9de92c384a33534d38e10b892158a8673b73d8f4f4d')
    dispatch = doc('dispatch-receipt.json', '4f9f1084c99bdc5dca930331ee77396a93c5860779622346786e5283d18c6f2d')
    request = doc('dispatch-request.json', 'c48d08fcbbb99d3878f713fe4b5236bb59c8b7daad7ec7ad22a2c0b807615b16')
    intake = doc('artifact-intake.json', '8e6d9db0c4adfa2c5fa11bea9edc0d9564c7f59337a4b4f5db430c798c8f3e6b')
    receipt_bytes = read('artifact/receipt.json', '8d873bf81e00dbf92cb8a65767086816fc7b516ae7252df25c4f280b17ffc8f3')
    receipt = json.loads(receipt_bytes)
    for item in (run, identified):
        assert item['id'] == RUN and item['run_attempt'] == ATTEMPT
        assert item['head_sha'] == HEAD and item['head_commit']['id'] == HEAD
        assert item['event'] == 'workflow_dispatch' and item['head_branch'] == BRANCH
        assert item['path'] == WORKFLOW and item['workflow_id'] == 423297153
        assert item['status'] == 'completed' and item['conclusion'] == 'success'
        assert item['repository']['id'] == item['head_repository']['id'] == 1295277723
        assert item['repository']['full_name'] == item['head_repository']['full_name'] == 'davidpovarsky/hanlin-ai'
    assert request == {'ref': BRANCH, 'inputs': {'operation': 'linux-poc-controls',
                       'dispatch_token': 'hanlin-linux-controls-ff770f81-20261208T200950Z'}}
    token = request['inputs']['dispatch_token']
    assert run['name'] == identified['name'] == 'Upstream linux-poc-controls PRnone '+token
    assert run['display_title'] == identified['display_title'] == run['name']
    assert dispatch['head'] == HEAD and dispatch['workflowSHA256'] == WORKFLOW_SHA
    assert dispatch['dispatchToken'] == token and dispatch['operation'] == 'linux-poc-controls'
    assert dispatch['dispatchAttempts'] == 1 and dispatch['exit'] == 0
    for stream in ('stdout', 'stderr'):
        assert sha(read('dispatch.'+stream)) == dispatch[stream+'SHA256']
    assert utc(dispatch['startedAtUTC']) <= utc(run['created_at']) <= utc(dispatch['finishedAtUTC'])
    assert jobs_doc['total_count'] == len(jobs_doc['jobs']) == 7
    jobs = jobs_doc['jobs']
    assert len({job['id'] for job in jobs}) == 7
    selected = [job for job in jobs if job['id'] == JOB]
    assert len(selected) == 1
    job = selected[0]
    for item in jobs:
        assert item['run_id'] == RUN and item['run_attempt'] == ATTEMPT and item['head_sha'] == HEAD
        assert item['status'] == 'completed'
    assert job['name'] == 'Original Linux POC evidence controls'
    assert job['conclusion'] == 'success' and job['labels'] == ['ubuntu-24.04'] and job['runner_id'] > 0
    assert len(job['steps']) == 6
    assert all(step['status'] == 'completed' and step['conclusion'] == 'success' for step in job['steps'])
    required_step = [step for step in job['steps'] if step['name'] == 'Run required original controls and retain actual evidence']
    assert len(required_step) == 1
    skipped = [item for item in jobs if item['id'] != JOB]
    assert len(skipped) == 6 and all(item['conclusion'] == 'skipped' and not item['steps'] and not item['runner_id'] for item in skipped)
    assert artifacts['total_count'] == len(artifacts['artifacts']) == 1
    artifact = artifacts['artifacts'][0]
    assert artifact['id'] == ARTIFACT and artifact['name'] == 'linux-poc-controls-48150539677-1'
    assert artifact['workflow_run']['id'] == RUN and artifact['workflow_run']['head_sha'] == HEAD
    assert artifact['workflow_run']['head_branch'] == BRANCH
    assert artifact['digest'] == 'sha256:'+ARCHIVE_SHA and artifact['size_in_bytes'] == 8780
    assert artifact['expired'] is False
    archive = read('linux-poc-controls-48150539677-1.zip', ARCHIVE_SHA)
    assert len(archive) == 8780
    assert intake['head'] == HEAD and intake['runID'] == RUN and intake['attempt'] == ATTEMPT
    assert intake['artifactID'] == ARTIFACT and intake['archiveSHA256'] == ARCHIVE_SHA
    assert intake['archiveBytes'] == 8780 and intake['authenticatedMetadataDigest'] == artifact['digest']
    assert intake['downloadAttempts'] == 1 and intake['crcPassed'] is True and intake['allMembersUTF8AndNULFree'] is True
    expected_files = {item['path']: item for item in intake['files']}
    assert len(expected_files) == len(intake['files']) == 9
    assert set(expected_files) == {'receipt.json'} | {
        name+'.'+stream+'.log' for name in ('dispatcher', 'poc', 'framework-identity', 'compatibility') for stream in ('stdout', 'stderr')}
    member_bindings = []
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        members = z.infolist()
        assert len(members) == len({m.filename for m in members}) == 9
        assert {m.filename for m in members} == set(expected_files)
        assert sum(m.file_size for m in members) < 256*1024
        for member in members:
            path = PurePosixPath(member.filename)
            assert len(path.parts) == 1 and not path.is_absolute() and not member.is_dir()
            assert not stat.S_ISLNK(member.external_attr >> 16) and member.file_size <= 64*1024
            b = z.read(member)
            assert '\x00' not in b.decode('utf-8')
            extracted = read('artifact/'+member.filename)
            item = expected_files[member.filename]
            assert b == extracted and len(b) == item['bytes'] and sha(b) == item['sha256']
            member_bindings.append({'path': member.filename, 'bytes': len(b), 'sha256': sha(b),
                                    'zipMemberEqualsRetainedFile': True})
    assert receipt['schema'] == 1 and receipt['status'] == 'PASS'
    assert receipt['runID'] == str(RUN) and receipt['runAttempt'] == str(ATTEMPT)
    assert receipt['sourceSHA'] == HEAD and receipt['operation'] == 'linux-poc-controls'
    assert receipt['ref'] == 'refs/heads/'+BRANCH
    assert receipt['workflowRef'] == 'davidpovarsky/hanlin-ai/'+WORKFLOW+'@refs/heads/'+BRANCH
    assert receipt['pythonExecutable'] == '/usr/bin/python' and receipt['pythonVersion'].startswith('3.12.3 ')
    assert receipt['architecture'] == 'x86_64' and receipt['platform'].startswith('Linux-')
    for name in ('runtimeAcceptance', 'physicalDeviceAcceptance', 'distributionAllowed'):
        assert receipt[name] is False
    assert utc(job['started_at']) <= utc(receipt['startedAt']) < utc(receipt['finishedAt']) <= utc(job['completed_at'])
    assert utc(required_step[0]['started_at']) <= utc(receipt['startedAt'])
    assert utc(receipt['finishedAt']) < utc(required_step[0]['completed_at']) + timedelta(seconds=1)
    commit_bytes = git('cat-file', 'commit', HEAD)
    assert git_oid('commit', commit_bytes) == HEAD
    tree = commit_bytes.splitlines()[0].decode().removeprefix('tree ') if hasattr(str, 'removeprefix') else commit_bytes.splitlines()[0].decode()[5:]
    assert tree == run['head_commit']['tree_id'] == identified['head_commit']['tree_id']
    workflow_bytes = git('show', HEAD+':'+WORKFLOW)
    assert sha(workflow_bytes) == WORKFLOW_SHA
    assert read('workflow.yml', WORKFLOW_SHA) == workflow_bytes
    required_paths, planned_suites = embedded_values(workflow_bytes.decode())
    assert len(required_paths) == len(set(required_paths)) == 39
    assert set(receipt['sourceFilesSHA256']) == set(required_paths)
    assert planned_suites == receipt['plannedSuites']
    assert [item['minimumTests'] for item in planned_suites] == [24, 91, 24, 44]
    # Read immutable Git objects once; no owner module is imported or executed.
    listing = git('ls-tree', '-rz', HEAD, '--', *required_paths)
    object_rows = {}
    for raw in listing.split(b'\0'):
        if not raw:
            continue
        meta, path = raw.split(b'\t', 1)
        mode, kind, oid = meta.decode().split()
        path = path.decode()
        assert kind == 'blob' and mode in ('100644', '100755') and path not in object_rows
        object_rows[path] = (mode, oid)
    assert set(object_rows) == set(required_paths)
    payload = git('cat-file', '--batch', data=''.join(object_rows[path][1]+'\n' for path in required_paths).encode())
    cursor = 0
    source_blobs = {}
    source_bindings = []
    for path in required_paths:
        newline = payload.index(b'\n', cursor)
        oid, kind, size_text = payload[cursor:newline].decode().split()
        size = int(size_text)
        assert kind == 'blob' and oid == object_rows[path][1] and 0 <= size <= 16*1024**2
        start = newline+1
        b = payload[start:start+size]
        assert len(b) == size and payload[start+size:start+size+1] == b'\n'
        cursor = start+size+1
        assert git_oid('blob', b) == oid and sha(b) == receipt['sourceFilesSHA256'][path]
        source_blobs[path] = b
        source_bindings.append({'path': path, 'mode': object_rows[path][0], 'bytes': size,
            'gitBlobID': oid, 'sha256': sha(b), 'receiptMatchesExactDispatchedGitBlob': True})
    assert cursor == len(payload) and sum(len(b) for b in source_blobs.values()) < 128*1024**2
    expected_trees = {WORKFLOW: 'blob', 'Scripts/CI': 'tree', 'Scripts/Runtime': 'tree'}
    assert set(receipt['sourceTreeObjects']) == set(expected_trees)
    tree_bindings = []
    for path, kind in expected_trees.items():
        oid = git('rev-parse', HEAD+':'+path).decode().strip()
        assert oid == receipt['sourceTreeObjects'][path]
        assert git('cat-file', '-t', oid).decode().strip() == kind
        tree_bindings.append({'path': path, 'type': kind, 'gitObjectID': oid, 'matches': True})
    qualification_path = 'docs/runtime/linux/upstream-poc-controls-ci-20261208/compatibility44/source-binding.json'
    qualified_bytes = git('show', HEAD+':'+qualification_path)
    assert sha(qualified_bytes) == '34e6ad8bc76d282d087ab3c4bba919e43ac553e3b2be6e2fdaa7c7d421f48f45'
    qualification = json.loads(qualified_bytes)
    assert {row['path']: row['sha256'] for row in qualification['sourceBindings']} == receipt['sourceFilesSHA256']
    assert qualification['compatibilityCommit'] == 'a57e71263429906c7dd95b1124313a82b0833cab'
    suite_sources = {
        'dispatcher': [('Scripts/Runtime/Tests/test_updater_dispatcher.py', '__main__')],
        'poc': [('Scripts/Runtime/linux-poc/'+module+'.py', module) for module in ('test_vmm', 'test_vmm_benchmark', 'test_pairing')],
        'framework-identity': [('Scripts/Runtime/Tests/test_framework_artifact_sections.py', '__main__')],
        'compatibility': [('Scripts/Runtime/linux-poc/test_compatibility.py', 'test_compatibility')],
    }
    suites = receipt['executedSuites']
    assert len(suites) == 4 and [item['id'] for item in suites] == [item['id'] for item in planned_suites]
    counts = []
    suite_reviews = []
    for executed, planned in zip(suites, planned_suites):
        assert {key: executed[key] for key in ('id', 'cwd', 'argv', 'minimumTests')} == planned
        assert executed['status'] == 'PASS' and type(executed['exitCode']) is int and executed['exitCode'] == 0
        duration = executed['durationSeconds']
        assert type(duration) in (int, float) and math.isfinite(duration) and 0 <= duration <= 120
        for stream in ('stdout', 'stderr'):
            raw = executed['raw'][stream]
            expected_name = executed['id']+'.'+stream+'.log'
            assert raw['path'] == expected_name and raw == expected_files[expected_name]
            assert INPUTS['artifact/'+expected_name]['sha256'] == raw['sha256']
        stdout = (BASE/'artifact'/executed['raw']['stdout']['path']).read_bytes()
        stderr = (BASE/'artifact'/executed['raw']['stderr']['path']).read_text()
        assert stdout == b''
        matches = re.findall(r'^Ran ([0-9]+) tests? in ([0-9]+(?:\.[0-9]+)?)s$', stderr, re.MULTILINE)
        assert len(matches) == 1
        count, reported_seconds = int(matches[0][0]), float(matches[0][1])
        assert count == executed['reportedTestCount'] == planned['minimumTests']
        assert re.search(r'\nOK\n\Z', stderr) and not re.search(r'^OK\s*\(', stderr, re.MULTILINE)
        assert not re.search(r'^(?:FAILED|ERROR:|FAIL:)|\.\.\. (?:skipped|expected failure|unexpected success|FAIL|ERROR)', stderr, re.MULTILINE)
        expected_methods = set()
        module_counts = []
        for path, module in suite_sources[executed['id']]:
            ids = source_method_ids(source_blobs[path], module)
            assert not expected_methods.intersection(ids)
            expected_methods.update(ids)
            module_counts.append({'path': path, 'module': module, 'staticMethodCount': len(ids)})
        assert len(expected_methods) == count
        verbose = re.findall(r'^test_[^\s]+ \(([^()]+)\) \.\.\. ok$', stderr, re.MULTILINE)
        if executed['id'] == 'framework-identity':
            assert not verbose and stderr.splitlines()[0] == '.'*count
            method_scope = '24 original unittest success dots plus summary/static source count; individual names are not emitted by this configured command'
        else:
            assert len(verbose) == len(set(verbose)) == count and set(verbose) == expected_methods
            method_scope = 'Every verbose passed method identity matches the exact dispatched source AST, without duplicates'
        counts.append(count)
        suite_reviews.append({'id': executed['id'], 'argv': executed['argv'], 'cwd': executed['cwd'],
            'minimumTests': planned['minimumTests'], 'rawReportedTests': count,
            'exitCode': 0, 'skipCount': 0, 'status': 'VERIFIED_PASS',
            'durationSeconds': duration, 'unittestReportedSeconds': reported_seconds,
            'raw': executed['raw'], 'sourceModules': module_counts,
            'methodIdentityScope': method_scope, 'verbosePassedMethodIDs': verbose})
    assert counts == [24, 91, 24, 44] and sum(counts) == 183
    assert sum(suite['durationSeconds'] for suite in suites) <= (utc(receipt['finishedAt'])-utc(receipt['startedAt'])).total_seconds()
    # Check that no retained input changed during this review.
    for item in INPUTS.values():
        p = Path(item['path'])
        assert p.is_file() and not p.is_symlink() and p.stat().st_size == item['bytes']
        assert sha(p.read_bytes()) == item['sha256']
    result = {'schemaVersion': 1, 'reviewer': '/root/mac2_inventory',
        'conversation': 'conv-ff770f81be75451e8b0afb40f1d7e7da',
        'reviewedUTC': datetime.now(timezone.utc).isoformat(),
        'status': 'HOSTED_CI183_RECEIPTS_AND_SOURCE_BINDINGS_VERIFIED', 'findings': [],
        'runID': RUN, 'attempt': ATTEMPT, 'headSHA': HEAD, 'headTreeID': tree,
        'workflow': {'path': WORKFLOW, 'id': 423297153, 'sha256': WORKFLOW_SHA,
            'dispatchToken': token, 'exactReviewedWorkflowAndRetainedSnapshotMatch': True},
        'requiredJob': {'id': JOB, 'name': job['name'], 'conclusion': job['conclusion'],
            'labels': job['labels'], 'runnerID': job['runner_id'], 'startedAt': job['started_at'],
            'completedAt': job['completed_at'], 'allSixRecordedStepsSucceeded': True},
        'intentionallySkippedUnrelatedJobs': [{'id': item['id'], 'name': item['name'],
            'conclusion': item['conclusion'], 'executedSteps': 0} for item in skipped],
        'artifact': {'id': ARTIFACT, 'name': artifact['name'], 'bytes': len(archive),
            'sha256': ARCHIVE_SHA, 'matchesRetainedAuthenticatedAPIDigest': True,
            'memberCount': 9, 'memberByteParity': member_bindings},
        'receiptSHA256': sha(receipt_bytes), 'qualificationSHA256': sha(qualified_bytes),
        'sourcePathCount': 39, 'sourceBindings': source_bindings, 'sourceTreeBindings': tree_bindings,
        'suiteReviews': suite_reviews, 'actualPassedTests': 183, 'actualSkippedTests': 0,
        'hostedEnvironment': {key: receipt[key] for key in ('pythonExecutable', 'pythonVersion', 'architecture', 'platform')},
        'inputs': list(INPUTS.values()), 'retainedInputsUnchangedAtReviewEnd': True,
        'reviewerTestExecutions': 0, 'reviewerNativeOrGuestExecutions': 0,
        'reviewerNetworkRequests': 0, 'reviewerDownloads': 0, 'reviewerDispatches': 0,
        'reviewerSignatureCommands': 0, 'ownerModulesImported': False,
        'scope': 'Independent read-only correlation of root-retained GitHub API/dispatch/artifact bytes, raw results and immutable Git source; no test replay',
        'limitations': [
            'This verifies the four pure-control suites, not a new producer, guest, simulator, physical device or application acceptance run.',
            'Six unrelated workflow jobs were intentionally skipped by operation routing; zero tests were skipped in the four executed suites.',
            'The framework-identity command emits aggregate dots rather than individual test names; all24 dots, summary count, exact source and exit0 are verified.',
            'GitHub evidence uses the one authenticated capture retained by root; the reviewer made no fresh API request or second artifact download.'],
        'runtimeAcceptance': False, 'physicalDeviceAcceptance': False, 'distributionAllowed': False}
    OUT.mkdir()
    (OUT/'review.json').write_text(json.dumps(result, indent=2, sort_keys=True)+'\n')
    (OUT/'review_ci183.py').write_bytes(Path(__file__).read_bytes())
    (OUT/'.storage-pin').write_text(json.dumps({'project': 'hanlin-ai', 'owner': '/root/mac2_inventory',
        'conversation': result['conversation'], 'do_not_cleanup': True})+'\n')
    manifest = {'schemaVersion': 1, 'runID': RUN, 'attempt': ATTEMPT, 'headSHA': HEAD,
        'files': [{'path': name, 'bytes': (OUT/name).stat().st_size, 'sha256': sha((OUT/name).read_bytes())}
                  for name in ('review.json', 'review_ci183.py')]}
    (OUT/'manifest.json').write_text(json.dumps(manifest, indent=2, sort_keys=True)+'\n')
    for name in ('review.json', 'review_ci183.py', 'manifest.json'):
        (OUT/name).chmod(0o444)
    print(json.dumps({'directory': str(OUT), 'status': result['status'], 'passedTests': 183,
        'skippedTests': 0, 'sourcePathCount': 39, 'manifest': manifest,
        'manifestSHA256': sha((OUT/'manifest.json').read_bytes())}, sort_keys=True))

if __name__ == '__main__':
    main()
