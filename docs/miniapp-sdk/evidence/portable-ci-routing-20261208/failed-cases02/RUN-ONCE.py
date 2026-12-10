"""One authorised original portable unittest command; no test implementation changes."""
from pathlib import Path
import datetime
import hashlib
import json
import os
import re
import resource
import shutil
import signal
import subprocess
import time

W = Path('/mnt/development/projects/worktrees/hanlin-miniapp-response-contract-3be487f3')
H = Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
E = H / 'ci-evidence-routing-failed-cases02'
COMMIT = '289b78e94283d254d5403b5d3ed9c2db8f4f4010'
EXPECTED_STATUS = ' M Scripts/CI/affected-validation-map.json\n D docs/miniapp-sdk/evidence/primary-live-activity-mainactor-observation-attempt19-20261125/raw/build/primary-control/focused19-v1/native-result/paired-prefix/AIBuild.xcresult/Info.plist\n D docs/miniapp-sdk/evidence/primary-live-activity-mainactor-observation-attempt19-20261125/raw/build/primary-control/focused19-v1/native-result/paired-prefix/MiniBuild.xcresult/Info.plist\n D docs/miniapp-sdk/evidence/primary-notification-delegate-build-attempt14-20261125/raw/raw/build/primary-control/paired52-continuation-v1/evidence/paired-product/MiniBuild.xcresult/Info.plist\n D docs/miniapp-sdk/evidence/primary-repair-import-lifetime-attempt19-20261125/raw-case/native-result/paired-prefix/FocusedRepair1.xcresult/Info.plist\n'
ARGV = ['python3', '-m', 'unittest', '-v', 'Scripts.CI.Tests.test_affected_validation.ComprehensiveValidationInfrastructureTests.test_i_bounded_diagnostics_timeout', 'Scripts.CI.Tests.test_affected_validation.ComprehensiveValidationInfrastructureTests.test_n_workflow_safety_and_permissions']

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def save(name, value):
    with (E / name).open('x') as stream:
        json.dump(value, stream, indent=2)
        stream.write('\n')

def git(*args):
    return subprocess.check_output(['git', '-C', str(W), *args], text=True, timeout=10)

def group_state(pid):
    try:
        os.killpg(pid, 0)
        return 'PRESENT'
    except ProcessLookupError:
        return 'ABSENT_ESRCH'
    except PermissionError:
        return 'UNKNOWN_EPERM'

def sample():
    mem = Path('/proc/meminfo').read_text()
    return {'utc': utc(), 'disk': shutil.disk_usage(str(W))._asdict(),
            'memAvailableBytes': int(re.search(r'^MemAvailable:\s+(\d+)', mem, re.M)[1]) * 1024,
            'rawMeminfo': mem}

assert E.is_dir() and not (E / 'DISPATCH.json').exists() and not (E / 'RESULT.json').exists()
plan = json.loads((E / 'PLAN.json').read_text())
assert plan['oneRunAuthorized'] is True and plan['argv'] == ARGV
assert plan['operationalSeconds'] == 180 and plan['cleanupSeconds'] == 5 and plan['outerSeconds'] == 220
assert git('rev-parse', 'HEAD').strip() == COMMIT and git('status', '--porcelain') == EXPECTED_STATUS
review = json.loads((H / 'ci-evidence-routing-failed-cases02/TEST-SOURCE-REVIEW.json').read_text())
for row in review['files']:
    assert sha(W / row['path']) == row['sha256']
protected_paths = [
    H / 'ci-evidence-routing-focused01/RESULT.json',
    H / 'ci-evidence-routing-focused01/ci-router-cache-inputs.log',
    H / 'recovery-evidence-publication01/RESULT.json',
    H / 'recovery-evidence-publication01/ci-router-cache-inputs.log',
    H / 'ci-router-contract-correction01/FOCUSED-RESULT.json',
    H / 'ci-router-contract-correction01/focused-unittest.log',
    H / 'ci-router-contract-correction01/FINAL-CASE-LEDGER.json',
]
protected = [{'path': str(p), 'bytes': p.stat().st_size, 'sha256': sha(p)} for p in protected_paths]
env = dict(os.environ)
assert env.get('PYTHONPATH') is None
env['PYTHONDONTWRITEBYTECODE'] = '1'
pre = sample()
assert pre['disk']['free'] > 1024**3 and pre['memAvailableBytes'] > 2 * 1024**3
source_files = [W / row['path'] for row in review['files']]
source_files += sorted((W / 'Scripts/CI/Tests').glob('test_*.py'))
source_files += [W / 'Scripts/Runtime/Tests/test_python_packaging.py']
sources = [{'path': str(p.relative_to(W)), 'bytes': p.stat().st_size, 'sha256': sha(p)}
           for p in sorted(set(source_files))]
save('PREFLIGHT.json', {'sourceCommit': COMMIT, 'sourceStatus': EXPECTED_STATUS, 'sample': pre,
                      'originalFailures': protected, 'sourceFiles': sources,
                      'environment': {key: env.get(key) for key in
                                      ['PATH', 'PYTHONPATH', 'PYTHONDONTWRITEBYTECODE', 'TMPDIR',
                                       'LANG', 'LC_ALL', 'CI', 'GITHUB_ACTIONS', 'RUNNER_TEMP']},
                      'environmentOverrides': {'PYTHONDONTWRITEBYTECODE': '1'},
                      'inheritedPrivateEnvironmentRecorded': False,
                      'python': subprocess.check_output(['python3', '--version'], text=True).strip(),
                      'node': subprocess.check_output(['node', '--version'], text=True).strip(),
                      'python3Resolved': str(Path(shutil.which('python3')).resolve()),
                      'incrementalForecastBytes': 1024**3,
                      'forecastIsNotMeasuredPeakOrHardAllocationCap': True})
started = time.monotonic()
started_utc = utc()
timed_out = False
signals = []
errors = []
process = None
with (E / 'ci-router-cache-inputs.log').open('xb', buffering=0) as log:
    process = subprocess.Popen(ARGV, cwd=W, env=env, stdout=log, stderr=subprocess.STDOUT,
                               start_new_session=True)
    pgid = os.getpgid(process.pid)
    assert pgid == process.pid
    save('DISPATCH.json', {'utc': started_utc, 'argv': ARGV, 'cwd': str(W),
                          'sourceCommit': COMMIT, 'pid': process.pid, 'pgid': pgid,
                          'operationalSeconds': 180, 'cleanupSeconds': 5,
                          'outerSeconds': 220, 'historicalWrapperBound': 'NOT_RETAINED',
                          'historicalRecordedElapsedSeconds': 77.74510047002696,
                          'originalWorkflowOuterMinutes': 60,
                          'controllerPID': os.getpid(), 'controllerPGID': os.getpgrp()})
    try:
        process.wait(timeout=180)
    except subprocess.TimeoutExpired:
        timed_out = True
        errors.append('CURRENT_OPERATIONAL_180_SECOND_CEILING')
    finally:
        state = group_state(pgid)
        if state == 'PRESENT':
            cleanup_deadline = time.monotonic() + 5
            try:
                os.killpg(pgid, signal.SIGTERM)
                signals.append({'signal': 'SIGTERM', 'pgid': pgid, 'utc': utc()})
            except ProcessLookupError:
                pass
            hard_sent = False
            while time.monotonic() < cleanup_deadline:
                process.poll()
                if group_state(pgid) == 'ABSENT_ESRCH':
                    break
                if not hard_sent and time.monotonic() >= cleanup_deadline - 1:
                    try:
                        os.killpg(pgid, signal.SIGKILL)
                        signals.append({'signal': 'SIGKILL', 'pgid': pgid, 'utc': utc()})
                    except ProcessLookupError:
                        pass
                    hard_sent = True
                time.sleep(.05)
        process.poll()
        closure = group_state(pgid)
        if closure != 'ABSENT_ESRCH':
            errors.append('OWN_TEST_GROUP_NOT_CLOSED:' + closure)
        if signals and not timed_out:
            errors.append('NORMAL_RETURN_REQUIRED_OWN_GROUP_CLEANUP')
post = sample()
current_status = git('status', '--porcelain')
if current_status != EXPECTED_STATUS or git('rev-parse', 'HEAD').strip() != COMMIT:
    errors.append('CANDIDATE_SOURCE_STATE_CHANGED')
for row in sources:
    if sha(W / row['path']) != row['sha256']:
        errors.append('SOURCE_BYTES_CHANGED:' + row['path'])
protected_unchanged = all(Path(row['path']).stat().st_size == row['bytes'] and sha(Path(row['path'])) == row['sha256']
                          for row in protected)
if not protected_unchanged:
    errors.append('HISTORICAL_PROOF_CHANGED')
raw = (E / 'ci-router-cache-inputs.log').read_bytes()
text = raw.decode(errors='replace')
usage = resource.getrusage(resource.RUSAGE_CHILDREN)
result = {'schemaVersion': 1, 'scope': 'Exactly two existing cases previously blocked by missing sparse workflow; original113 passing cases are not replayed or relabeled',
          'sourceCommit': COMMIT, 'argv': ARGV, 'cwd': str(W), 'startedUTC': started_utc,
          'finishedUTC': utc(), 'elapsedSeconds': time.monotonic() - started,
          'returncode': process.returncode, 'timedOut': timed_out, 'pid': process.pid, 'pgid': pgid,
          'finalGroupState': closure, 'signals': signals, 'errors': errors,
          'sourceStatusAfter': current_status, 'sourceFilesUnchanged': not any(x.startswith('SOURCE_') for x in errors),
          'historicalProofsUnchanged': protected_unchanged,
          'summary': re.findall(r'^Ran (\d+) tests in ([\d.]+)s$', text, re.M),
          'terminalSummary': re.findall(r'^(?:OK(?: \(.*\))?|FAILED(?: \(.*\))?)$', text, re.M),
          'log': {'path': str(E / 'ci-router-cache-inputs.log'), 'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()},
          'resourcesAfter': post, 'childrenMaximumRSSKiB': usage.ru_maxrss,
          'bounds': {'currentOperationalSeconds': 180, 'cleanupSeconds': 5, 'outerSeconds': 220,
                     'originalWorkflowOuterMinutes': 60, 'historicalGCPWrapperBound': 'NOT_RETAINED'},
          'environmentOverrides': {'PYTHONDONTWRITEBYTECODE': '1'}, 'PYTHONPATH': None,
          'nativeOrMacWork': False, 'retry': False}
result['status'] = 'PASSED_CURRENT_PORTABLE_COMMAND' if process.returncode == 0 and not timed_out and not errors else 'FAILED_OR_BLOCKED'
save('RESULT.json', result)
print(json.dumps({'status': result['status'], 'returncode': process.returncode,
                  'pid': process.pid, 'pgid': pgid, 'groupState': closure,
                  'summary': result['summary'], 'terminalSummary': result['terminalSummary'],
                  'resultSHA256': sha(E / 'RESULT.json'), 'log': result['log'], 'errors': errors}), flush=True)
