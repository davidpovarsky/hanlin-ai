import hashlib
import json
from pathlib import Path

BASE = Path(__file__).resolve().parent.parent
OUT = BASE / 'terminal'

def row(path):
    raw = path.read_bytes()
    return {'path': str(path.relative_to(BASE)), 'localPath': str(path), 'mode': '100644',
            'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()}

run = json.loads((OUT / 'run.original.json').read_text())
jobs = json.loads((BASE / 'observation5/jobs.original.json').read_text())
artifacts = json.loads((OUT / 'artifacts.original.json').read_text())
assert run['id'] == 46482464098 and run['run_attempt'] == 2 and run['workflow_id'] == 419196373
assert run['head_sha'] == '56f06088a05dae88bc1a4dbc9fb691cde267cf51'
assert run['status'] == 'completed' and run['conclusion'] == 'failure'
assert jobs['total_count'] == len(jobs['jobs']) == 8
selected = [x for x in jobs['jobs'] if x['id'] == 142084670188]
assert len(selected) == 1
job = selected[0]
assert job['run_id'] == run['id'] and job['run_attempt'] == 2 and job['head_sha'] == run['head_sha']
assert job['status'] == 'completed' and job['conclusion'] == 'cancelled'
assert job['runner_id'] == job['runner_group_id'] == 0 and job['steps'] == []
assert job['labels'] == ['xcode-27']
assert all(x['status'] == 'completed' and x['conclusion'] == 'skipped' and x['steps'] == []
           for x in jobs['jobs'] if x['id'] != job['id'])
assert artifacts['total_count'] == len(artifacts['artifacts']) == 0
names = ['observation1/run.original.json', 'observation1/jobs.original.json',
         'observation2/jobs.original.json', 'observation3/jobs.original.json',
         'observation4/jobs.original.json', 'observation5/jobs.original.json',
         'terminal/run.original.json', 'terminal/artifacts.original.json']
payloads = [row(BASE / name) for name in names]
value = {'schema': 'hanlin-completed-host441-reuse-no-run-terminal-v1',
    'status': 'WORKFLOW_FAILURE_SELECTED_JOB_CANCELLED_NO_RUNNER',
    'repository': 'davidpovarsky/hanlin-ai', 'runID': run['id'], 'runAttempt': 2,
    'workflowID': run['workflow_id'], 'workflowPath': run['path'],
    'sourceCommit': run['head_sha'], 'branch': run['head_branch'],
    'sourceTree': '63cdd8caa05a82425e4f3088986a7cce04c2d5e5',
    'sourceHandoff': '594ffe0601e9ad89585b27490393f3bc0752d303',
    'activeSpec': '3d6c09b52d5f54be9e0f3d9af1eb979f6707e957',
    'jobID': job['id'], 'jobName': job['name'], 'labels': job['labels'],
    'runnerID': 0, 'steps': 0, 'artifactCount': 0, 'otherSkippedJobs': 7,
    'createdAt': run['created_at'], 'jobCreatedAt': job['created_at'],
    'completedAt': job['completed_at'],
    'priorAttemptHandoff': 'a634a51a5e79990fd8caa0a3bff4d464663860bf',
    'rootRetry': {'at': '2026-11-30T18:34:12Z', 'custodian': '/root',
        'record': '/workspace/scratch/ae335eba85e3/root_host441_continuation_review1/attempt2-retry.json',
        'recordReauthenticatedHere': False},
    'providerCause': 'UNKNOWN; the terminal source metadata does not state a cancellation reason.',
    'originalCheckRunURL': job['check_run_url'], 'checkRunOrAnnotationsRead': False,
    'freshPreparationExecuted': False, 'completedHostReuseExecuted': False,
    'originalFiveReuseExecuted': False, 'companionBuildOrExportExecuted': False,
    'companionProduct': None, 'artifactDownloadCount': 0, 'jobLogRequested': False,
    'retryOrDispatchByCustodian': False, 'originals': payloads,
    'historicalHost441Attempt2': {'runID': 46464161362, 'runAttempt': 2,
        'aggregate': 'FAIL', 'host': 191, 'lifecycle': 7, 'relocatedCLI': 1,
        'acceptedExecutionRelabeled': False},
    'rootControlRun': {'runID': 46482447526, 'jobID': 142073087615,
                       'custodian': '/root', 'separateFromProductExecution': True}}
(OUT / 'qualification.json').write_text(json.dumps(value, indent=2) + '\n')
plan = payloads + [row(OUT / 'qualification.json'), row(Path(__file__))]
(OUT / 'publication-plan.json').write_text(json.dumps(plan, indent=2) + '\n')
print(json.dumps({'status': value['status'], 'originals': len(payloads),
                  'originalBytes': sum(x['bytes'] for x in payloads), 'artifactDownloads': 0,
                  'newRuntimeOrProductAcceptance': False}))
