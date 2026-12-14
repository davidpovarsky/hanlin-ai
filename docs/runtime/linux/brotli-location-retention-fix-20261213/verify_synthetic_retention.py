#!/usr/bin/env python3
"""Exercise unchanged original main/collect functions with synthetic I/O boundaries.

No network, native Git, real reference authenticator, codec or archive operation.
All input headers and payloads are synthetic. Real local files and original JSON
writers expose before/after retention, including the original failure stdout.
"""
import argparse
import ast
import base64
import contextlib
import datetime
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import posixpath
import stat
import sys
import time
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parent
EVIDENCE = ROOT / 'evidence'
CASES_ROOT = EVIDENCE / 'cases'
PIN = '9e8c98a4850fd2656d9f98f0f223de15eedf75c1'
PREFIX = 'docs/runtime/linux/brotli-gcp-source-20261209'
TARGET = 'https://codeload.github.com/google/brotli/tar.gz/refs/tags/v1.2.1'
SECRET = 'NEVO_SYNTHETIC_SECRET_MARKER'
PRIVATE_URL = TARGET + '?token=' + SECRET
PAYLOAD = b'NEVO_SYNTHETIC_PAYLOAD_NOT_A_SOURCE_ARCHIVE\n'
REAL_STARTED = datetime.datetime.now(datetime.timezone.utc).isoformat()
STARTED = time.monotonic()
forbidden_events = []

def audit(event, args):
    if event in {'socket.connect', 'socket.getaddrinfo', 'subprocess.Popen', 'os.system'}:
        forbidden_events.append(event)
        raise AssertionError('Unexpected real external operation: ' + event)

sys.addaudithook(audit)

def identity(path):
    body = path.read_bytes()
    return {'path': str(path.relative_to(ROOT)), 'bytes': len(body),
            'sha256': hashlib.sha256(body).hexdigest()}

def response(status, locations=(), body=b''):
    return {'status': status, 'headers': [('Location', value) for value in locations] +
            [('Content-Length', str(len(body)))], 'body': body}

CASES = [
    {'name': 'query_location_refused', 'responses': [response(302, [PRIVATE_URL])],
     'failure': 'Location is outside the exact fixed policy', 'requests': 1},
    {'name': 'fixed_redirect_then_checksum_refused',
     'responses': [response(302, [TARGET]), response(200, body=PAYLOAD)],
     'failure': 'exact APKBUILD SHA512 mismatch; bytes retained', 'requests': 2},
    {'name': 'second_redirect_refused',
     'responses': [response(302, [TARGET]), response(302, [PRIVATE_URL])],
     'failure': 'second redirect refused', 'requests': 2},
    {'name': 'unsolicited_http200_location', 'responses': [response(200, [PRIVATE_URL], PAYLOAD)],
     'failure': 'exact APKBUILD SHA512 mismatch; bytes retained', 'requests': 1},
    {'name': 'non200_location', 'responses': [response(418, [PRIVATE_URL], b'SYNTHETIC_ERROR_PREFIX\n')],
     'failure': 'HTTP status refused without retry: 418', 'requests': 1},
    {'name': 'ambiguous_location_fields', 'responses': [response(302, [TARGET, PRIVATE_URL])],
     'failure': 'redirect requires exactly one Location field', 'requests': 1},
    {'name': 'location_over_existing_cap',
     'responses': [response(302, [PRIVATE_URL + 'x' * (8193 - len(PRIVATE_URL))])],
     'failure': 'Location exceeds fixed cap', 'requests': 1},
    {'name': 'non_ascii_location', 'responses': [response(302, [PRIVATE_URL + '\u03a9'])],
     'failure': 'Location must be nonempty ASCII', 'requests': 1},
]

class Clock:
    def __init__(self):
        self.tick = 1000.0

    def monotonic(self):
        self.tick += 0.001
        return self.tick

class SyntheticDateTime:
    @staticmethod
    def now(tz):
        return SimpleNamespace(isoformat=lambda: 'SYNTHETIC_UTC_NOT_AN_OBSERVATION')

class SyntheticSignal:
    ITIMER_REAL = 0
    SIGALRM = 14
    SIGTERM = 15

    def __init__(self):
        self.handler_calls = []
        self.timer_calls = []

    def signal(self, number, handler):
        self.handler_calls.append(number)

    def setitimer(self, which, seconds):
        assert which == self.ITIMER_REAL and 0 <= seconds <= 600
        self.timer_calls.append(seconds)

class SyntheticResponse:
    def __init__(self, data, activity):
        self.status = data['status']
        self.reason = 'SYNTHETIC_STATUS'
        self.headers = data['headers']
        self.body = data['body']
        self.position = 0
        self.activity = activity

    def getheaders(self):
        return list(self.headers)

    def read(self, maximum):
        assert 0 <= maximum <= 65536
        chunk = self.body[self.position:self.position + maximum]
        self.position += len(chunk)
        self.activity['syntheticReads'].append({'maximum': maximum, 'returned': len(chunk)})
        return chunk

def without_retained_values(trace):
    value = json.loads(json.dumps(trace))
    for hop in value['hops']:
        hop.pop('privateLocationValue', None)
        hop.pop('privateLocationValueOmittedForPrivacy', None)
    return value

def run_case(variant, case):
    case_root = CASES_ROOT / variant / case['name']
    repository = case_root / 'fixture-repository'
    source_root = repository / PREFIX
    source_root.mkdir(parents=True, exist_ok=False)
    output = case_root / 'output'
    original_code = (ROOT / variant / 'collect_brotli_source.py').read_bytes()
    original_plan = (ROOT / variant / 'plan.json').read_bytes()
    reference_body = (ROOT / 'baseline/reference-bindings.json').read_bytes()
    original_output = json.loads(original_plan)['outputDirectory']
    before = json.dumps(original_output).encode()
    after = json.dumps(str(output)).encode()
    assert original_plan.count(before) == 1 and after not in original_plan
    fixture_plan = original_plan.replace(before, after)
    assert fixture_plan.replace(after, before) == original_plan
    for name, body in [('collect_brotli_source.py', original_code), ('plan.json', fixture_plan),
                       ('reference-bindings.json', reference_body)]:
        (source_root / name).write_bytes(body)
    source_path = source_root / 'collect_brotli_source.py'
    activity = {'syntheticRequests': [], 'syntheticReads': [], 'syntheticGitCalls': [],
                'referenceAuthenticationDoubleCalls': 0, 'archiveInspectorCalls': 0,
                'responseCursor': 0, 'closeCalls': 0}

    class SyntheticConnection:
        def __init__(self, host, timeout, context):
            assert host in {'github.com', 'codeload.github.com'} and timeout > 0
            self.host = host

        def request(self, method, path, headers):
            assert method == 'GET'
            assert (self.host, path) in {
                ('github.com', '/google/brotli/archive/refs/tags/v1.2.1.tar.gz'),
                ('codeload.github.com', '/google/brotli/tar.gz/refs/tags/v1.2.1')}
            activity['syntheticRequests'].append({'method': method, 'host': self.host, 'path': path,
                                                  'headers': dict(headers)})

        def getresponse(self):
            index = activity['responseCursor']
            assert index < len(case['responses'])
            activity['responseCursor'] += 1
            return SyntheticResponse(case['responses'][index], activity)

        def close(self):
            activity['closeCalls'] += 1

    def synthetic_git(*args):
        activity['syntheticGitCalls'].append(list(args))
        if args == ('rev-parse', 'HEAD'):
            return (PIN + '\n').encode()
        if args == ('status', '--porcelain'):
            return b''
        assert args[:2] == ('cat-file', 'blob') and args[2].startswith(PIN + ':' + PREFIX + '/')
        name = args[2].split('/')[-1]
        assert name in {'collect_brotli_source.py', 'plan.json', 'reference-bindings.json'}
        return (source_root / name).read_bytes()

    def reference_double(bindings):
        activity['referenceAuthenticationDoubleCalls'] += 1
        assert bindings == json.loads(reference_body)
        return {'syntheticBoundary': True, 'realReferenceAuthenticatorExecuted': False}

    def forbidden_archive(*args):
        activity['archiveInspectorCalls'] += 1
        raise AssertionError('Archive inspector must not run on synthetic non-archive payload')

    clock = Clock()
    timers = SyntheticSignal()
    namespace = {'__file__': str(source_path), '__name__': 'synthetic_retention_probe',
                 'argparse': argparse, 'base64': base64, 'datetime': SimpleNamespace(
                     datetime=SyntheticDateTime, timezone=datetime.timezone),
                 'hashlib': hashlib, 'http': SimpleNamespace(client=SimpleNamespace(
                     HTTPSConnection=SyntheticConnection)), 'json': json, 'os': os,
                 'Path': Path, 'PurePosixPath': PurePosixPath, 'posixpath': posixpath,
                 'signal': timers, 'ssl': SimpleNamespace(create_default_context=lambda: None,
                                                        OPENSSL_VERSION='SYNTHETIC_NO_TLS'),
                 'stat': stat, 'sys': sys, 'time': clock}
    tree = ast.parse(original_code.decode())
    selected = [node for node in tree.body if isinstance(node, (ast.Assign, ast.FunctionDef, ast.ClassDef))]
    module = ast.Module(body=selected, type_ignores=[])
    exec(compile(module, str(source_path), 'exec'), namespace)
    namespace.update(REPO=repository, OUTPUT=output, git=synthetic_git,
                     authenticate_references=reference_double, inspect_archive=forbidden_archive)
    assert hashlib.sha512(PAYLOAD).hexdigest() != namespace['EXPECTED_SHA512']
    argv_before = sys.argv
    sys.argv = [str(source_path), '--execute-authorized-once', '--expected-commit', PIN,
                '--expected-plan-sha256', hashlib.sha256(fixture_plan).hexdigest()]
    stdout, stderr = io.StringIO(), io.StringIO()
    old_umask = os.umask(0o077)
    try:
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            exit_status = namespace['main']()
    finally:
        sys.argv = argv_before
        os.umask(old_umask)
    stdout_body, stderr_body = stdout.getvalue().encode(), stderr.getvalue().encode()
    (case_root / 'stdout.original.txt').write_bytes(stdout_body)
    (case_root / 'stderr.original.txt').write_bytes(stderr_body)
    printed = json.loads(stdout_body)
    receipt = json.loads((output / 'receipt.json').read_bytes())
    trace = json.loads((output / 'http-hop-trace.private.json').read_bytes())
    assert exit_status == 1 and stderr_body == b''
    assert printed['status'] == receipt['status'] == 'FAILED'
    assert printed['failure'] == receipt['failure'] == {'type': 'Refusal', 'message': case['failure']}
    assert printed['requestCount'] == receipt['requestCount'] == case['requests'] == len(activity['syntheticRequests'])
    assert not receipt['sourceCustodyQualified'] and not receipt['distributionAllowed']
    assert receipt['controllerSHA256'] == hashlib.sha256(original_code).hexdigest()
    assert receipt['planSHA256'] == hashlib.sha256(fixture_plan).hexdigest()
    assert activity['referenceAuthenticationDoubleCalls'] == 1 and activity['archiveInspectorCalls'] == 0
    assert len(activity['syntheticGitCalls']) == 5
    output_paths = sorted(path for path in output.rglob('*') if path.is_file())
    persisted = b'\n'.join(path.read_bytes() for path in output_paths)
    raw_fields = sum('privateLocationValue' in hop for hop in trace['hops'])
    if variant == 'candidate':
        assert raw_fields == 0 and SECRET.encode() not in persisted + stdout_body + stderr_body
    result = {'variant': variant, 'case': case['name'], 'originalMainReturn': exit_status,
              'expectedFailure': case['failure'], 'syntheticRequestCount': case['requests'],
              'rawLocationFields': raw_fields, 'syntheticSecretPersisted': SECRET.encode() in persisted,
              'syntheticSecretInStdoutOrStderr': SECRET.encode() in stdout_body + stderr_body,
              'candidateOmissionFlags': sum(hop.get('privateLocationValueOmittedForPrivacy') is True for hop in trace['hops']),
              'traceIdentitiesRetained': [{'index': hop['index'], 'decision': hop['decision'],
                                           'locationFieldCount': hop.get('locationFieldCount'),
                                           'locationFieldIdentities': hop.get('locationFieldIdentities')} for hop in trace['hops']],
              'activity': activity, 'syntheticTimerCalls': timers.timer_calls,
              'fixturePlanChange': 'One output-directory literal only; original source/reference/hash/redirect predicates are executed against isolated fixture inputs and synthetic Git responses.',
              'stagedSource': identity(source_path), 'stdout': identity(case_root / 'stdout.original.txt'),
              'stderr': identity(case_root / 'stderr.original.txt'),
              'outputFiles': [identity(path) for path in output_paths]}
    return result, trace

assert not CASES_ROOT.exists(), 'Never overwrite or rerun an existing evidence campaign'
results, pairs = [], []
for case in CASES:
    before, before_trace = run_case('baseline', case)
    after, after_trace = run_case('candidate', case)
    assert before['expectedFailure'] == after['expectedFailure']
    assert before['activity'] == after['activity']
    assert before['syntheticTimerCalls'] == after['syntheticTimerCalls']
    assert without_retained_values(before_trace) == without_retained_values(after_trace)
    results.extend([before, after])
    pairs.append({'case': case['name'], 'sameFailureAndRequestSequence': True,
                  'traceExactOutsideRawValueAndNewOmissionFlag': True,
                  'baselineRawValueFields': before['rawLocationFields'],
                  'candidateRawValueFields': after['rawLocationFields']})
assert not forbidden_events
report = {'schema': 1, 'state': 'SYNTHETIC_RETENTION_REGRESSION_COMPLETE',
          'startedAtUTC': REAL_STARTED, 'finishedAtUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(),
          'elapsedSeconds': time.monotonic() - STARTED,
          'scope': 'Actual copied main/collect/JSON writer/finalizer definitions exercised with synthetic HTTPS, Git, reference-authentication, clock and timer boundaries. Local files and original stdout are real. No production or native acceptance.',
          'syntheticCases': 8, 'originalFunctionInvocations': 16,
          'baselineCasesRetainingRawLocation': sum(row['rawLocationFields'] > 0 for row in results if row['variant'] == 'baseline'),
          'baselineCasesRetainingSyntheticSecret': sum(row['syntheticSecretPersisted'] for row in results if row['variant'] == 'baseline'),
          'candidateCasesRetainingRawLocationOrSecret': sum(row['rawLocationFields'] > 0 or row['syntheticSecretPersisted'] or row['syntheticSecretInStdoutOrStderr'] for row in results if row['variant'] == 'candidate'),
          'realHTTPRequests': 0, 'nativeGitCommands': 0, 'realAuthenticatorInvocations': 0,
          'codecOrArchiveInspectorInvocations': 0, 'forbiddenExternalEvents': forbidden_events,
          'pairs': pairs, 'cases': results,
          'limits': 'External timeout20s plus TERM/KILL grace2s applies to this local harness only; original collector runtime limits remain byte-identical.',
          'custodyAdded': 0, 'BUILD': 'NOT_RUN', 'NATIVE_PRODUCT': 'NOT_RUN', 'PHYSICAL': 'NOT_RUN', 'TestFlight': 'NOT_RUN'}
print(json.dumps(report, indent=2, ensure_ascii=False))
