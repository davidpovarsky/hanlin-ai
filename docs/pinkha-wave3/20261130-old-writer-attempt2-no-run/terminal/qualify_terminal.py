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
jobs = json.loads((BASE / 'observation6/jobs.original.json').read_text())
artifacts = json.loads((OUT / 'artifacts.original.json').read_text())
assert run['id'] == 46480782148 and run['run_attempt'] == 2 and run['workflow_id'] == 436012701
assert run['head_sha'] == '92933d3dca0ee1b495a961ceed9a03d318097897'
assert run['status'] == 'completed' and run['conclusion'] == 'failure'
assert jobs['total_count'] == len(jobs['jobs']) == 1
job = jobs['jobs'][0]
assert job['id'] == 142097512017 and job['run_id'] == run['id'] and job['run_attempt'] == 2
assert job['head_sha'] == run['head_sha'] and job['status'] == 'completed' and job['conclusion'] == 'cancelled'
assert job['runner_id'] == job['runner_group_id'] == 0 and job['steps'] == []
assert job['labels'] == ['xcode-27']
assert artifacts['total_count'] == len(artifacts['artifacts']) == 0
names = ['observation1/run.original.json', 'observation1/jobs.original.json',
         'observation2/jobs.original.json', 'observation3/jobs.original.json',
         'observation4/jobs.original.json', 'observation5/jobs.original.json',
         'observation6/jobs.original.json',
         'terminal/run.original.json', 'terminal/artifacts.original.json']
payloads = [row(BASE / name) for name in names]
value = {'schema': 'original-application-old-writer-no-run-terminal-v1',
    'status': 'WORKFLOW_FAILURE_SELECTED_JOB_CANCELLED_NO_RUNNER',
    'repository': 'davidpovarsky/hanlin-ai', 'runID': run['id'], 'runAttempt': 2,
    'workflowID': run['workflow_id'], 'workflowPath': run['path'],
    'sourceCommit': run['head_sha'], 'branch': run['head_branch'],
    'jobID': job['id'], 'jobName': job['name'], 'labels': job['labels'],
    'runnerID': 0, 'steps': 0, 'artifactCount': 0,
    'createdAt': run['created_at'], 'jobCreatedAt': job['created_at'],
    'completedAt': job['completed_at'],
    'sourceTree': '86bfa26bb354ab7ae99090ae119b44aeee53b67e',
    'sourceHandoff': 'd26fa123e5c37061f8dba4a4e08a34ea20afef81',
    'priorAttemptHandoff': 'c702c4405f0bcf10129e46e6067acf52bb46b147',
    'rootRetry': {'reportedAt': '2026-11-30T18:54:19Z', 'custodian': '/root',
                  'separatePrimaryRetryRecordNotReadHere': True},
    'providerCause': 'UNKNOWN; the terminal source metadata does not state a cancellation reason.',
    'originalCheckRunURL': job['check_run_url'], 'checkRunOrAnnotationsRead': False,
    'compilerOrTestStarted': False, 'oldStoreProduced': False,
    'oldSchemaMigrationOrReopenAcceptance': False, 'artifactDownloadCount': 0,
    'jobLogRequested': False, 'retryOrDispatchByCustodian': False,
    'originals': payloads,
    'rootControlRun': {'runID': 46480757753, 'jobID': 142067104225,
                       'custodian': '/root', 'separateFromProductExecution': True}}
(OUT / 'qualification.json').write_text(json.dumps(value, indent=2) + '\n')
plan = payloads + [row(OUT / 'qualification.json'), row(Path(__file__))]
(OUT / 'publication-plan.json').write_text(json.dumps(plan, indent=2) + '\n')
print(json.dumps({'status': value['status'], 'originals': len(payloads),
                  'originalBytes': sum(x['bytes'] for x in payloads), 'artifactDownloads': 0,
                  'runtimeOrStoreAcceptance': False}))
