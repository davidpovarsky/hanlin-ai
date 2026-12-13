import pathlib, json, hashlib, subprocess, shutil, datetime, sys, re, os
x = json.loads(sys.argv[1])
assert re.fullmatch('[0-9a-f]{40}', x['expectedWorkflowCommit'])
assert re.fullmatch('[a-z0-9-]{8,100}', x['dispatchToken'])
assert x['root'] == '/mnt/development/projects/hanlin-linux-ca-certificates-hosted-dispatch-37f1ec24-r1'
root = pathlib.Path(x['root'])
assert not root.exists()
os.umask(0o077)
root.mkdir(mode=0o700)
(root / 'entry.original.py').write_bytes(pathlib.Path(__file__).read_bytes())
request = {'ref': 'hanlin/linux-admission-20261208-ff770f81',
           'inputs': {'operation': 'linux-source-archive', 'archive_profile': 'ca-certificates', 'dispatch_token': x['dispatchToken']}}
request_raw = (json.dumps(request, separators=(',', ':')) + '\n').encode()
(root / 'request.original.json').write_bytes(request_raw)
report = {'schema': 1, 'scope': 'ONE_EXISTING_AUTHENTICATED_GH_WORKFLOW_DISPATCH_WITH_FRESH_BRANCH_CHECK',
          'state': 'NOT_SUBMITTED', 'expectedWorkflowCommitW': x['expectedWorkflowCommit'],
          'runtimeSourceCommitS': '33098916f9950d27d4c47991b91074d57b3c166e',
          'workflowID': 423297153, 'dispatchToken': x['dispatchToken'],
          'expectedRunName': 'Upstream linux-source-archive PRnone ' + x['dispatchToken'],
          'dispatchCLIInvocations': 0, 'retryCount': 0, 'manualConsumerInvocation': False,
          'credentialConfigurationChanged': False, 'newCustodyRows': 0}
def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()
try:
    gh = shutil.which('gh')
    assert gh is not None
    report['startedAtUTC'] = now()
    read = subprocess.run([gh, 'api', 'repos/davidpovarsky/hanlin-ai/git/ref/heads/hanlin/linux-admission-20261208-ff770f81'],
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=15, check=False)
    (root / 'branch-before.stdout').write_bytes(read.stdout)
    (root / 'branch-before.stderr').write_bytes(read.stderr)
    report['branchReadExitCode'] = read.returncode
    assert read.returncode == 0 and len(read.stdout) <= 65536 and len(read.stderr) <= 65536
    branch = json.loads(read.stdout)
    report['observedBranchHeadBefore'] = branch['object']['sha']
    assert branch['ref'] == 'refs/heads/hanlin/linux-admission-20261208-ff770f81'
    assert branch['object']['sha'] == x['expectedWorkflowCommit']
    report['state'] = 'SUBMITTING'
    report['submissionStartedAtUTC'] = now()
    report['dispatchCLIInvocations'] = 1
    (root / 'submission-intent.original.json').write_bytes((json.dumps(report, indent=2, sort_keys=True) + '\n').encode())
    try:
        response = subprocess.run([gh, 'api', '--method', 'POST',
                                   'repos/davidpovarsky/hanlin-ai/actions/workflows/423297153/dispatches', '--input', '-'],
                                  input=request_raw, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30, check=False)
        (root / 'dispatch.stdout').write_bytes(response.stdout)
        (root / 'dispatch.stderr').write_bytes(response.stderr)
        report['dispatchExitCode'] = response.returncode
        report['state'] = 'DISPATCH_REQUEST_ACCEPTED_RUN_ID_NOT_YET_OBSERVED' if response.returncode == 0 else 'DISPATCH_CLI_FAILED_NO_RETRY'
    except subprocess.TimeoutExpired as error:
        (root / 'dispatch.stdout').write_bytes(error.stdout or b'')
        (root / 'dispatch.stderr').write_bytes(error.stderr or b'')
        report['state'] = 'DISPATCH_OUTCOME_UNKNOWN_NO_RETRY'
        report['errorType'] = type(error).__name__
except BaseException as error:
    if report['dispatchCLIInvocations'] == 0:
        report['state'] = 'STOPPED_BEFORE_DISPATCH'
    elif report['state'] == 'SUBMITTING':
        report['state'] = 'DISPATCH_OUTCOME_UNKNOWN_NO_RETRY'
    report['errorType'] = type(error).__name__
    report['error'] = str(error)
finally:
    report['finishedAtUTC'] = now()
    report['files'] = []
    for p in sorted(root.iterdir()):
        if p.is_file():
            raw = p.read_bytes()
            report['files'].append({'path': p.name, 'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()})
    raw = (json.dumps(report, indent=2, sort_keys=True) + '\n').encode()
    path = root / 'result.original.json'
    path.write_bytes(raw)
    print(json.dumps({'identity': {'path': str(path), 'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}, 'data': report}))
if report['state'] != 'DISPATCH_REQUEST_ACCEPTED_RUN_ID_NOT_YET_OBSERVED':
    raise SystemExit(3)
