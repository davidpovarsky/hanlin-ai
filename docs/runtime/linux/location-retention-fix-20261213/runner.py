"""New offline controls for retained Location metadata in exact original collectors.

This invokes collect(), not main(), using synthetic response objects. Reference
authentication is a named stub, source output paths are isolated, network and
process creation are denied. Original receipt-object serialization is retained;
no archive request, authenticator, Git controller or native acceptance is claimed.
"""
from pathlib import Path
import argparse
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import platform
import resource
import signal
import socket
import subprocess
import sys
import time
import types
import unittest
from unittest import mock

resource.setrlimit(resource.RLIMIT_AS, (536870912, 536870912))
resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
resource.setrlimit(resource.RLIMIT_FSIZE, (4194304, 4194304))
parser = argparse.ArgumentParser()
parser.add_argument('--stage', choices=['red', 'green'], required=True)
args = parser.parse_args()
BASE = Path(__file__).resolve().parent
STAGE = args.stage
SOURCE = BASE / ('baseline' if STAGE == 'red' else 'candidate')
EVIDENCE = BASE / 'evidence' / STAGE
CASES = EVIDENCE / 'cases'
CASES.mkdir()
MARKER = 'SYNTHETIC_PRIVATE_LOCATION_37f1ec24'
LOCATION = 'https://private.example.invalid/archive?token=' + MARKER
COMMIT = '8433f1b055cbd29bc059db518d6a0635e82e89b3'
PROFILES = {
    'zstd_gcp': 'docs/runtime/linux/zstd-gcp-source-20261209/collect_zstd_source.py',
    'zstd_mac': 'docs/runtime/linux/zstd-mac-source-20261209/collect_zstd_source.py',
    'xz_gcp': 'docs/runtime/linux/xz-gcp-source-20261209/collect_xz_source.py',
    'xz_mac': 'docs/runtime/linux/xz-mac-source-20261209/collect_xz_source.py',
    'nghttp2': 'docs/runtime/linux/nghttp2-location-diagnostic-ci-20261210/collect_nghttp2_source.py',
}
sha = lambda b: hashlib.sha256(b).hexdigest()
RECORDS = []
NETWORK_ATTEMPTS = []
PROCESS_ATTEMPTS = []

def deny_network(*a, **kw):
    NETWORK_ATTEMPTS.append('DENIED')
    raise AssertionError('actual network is forbidden in synthetic controls')

def deny_process(*a, **kw):
    PROCESS_ATTEMPTS.append('DENIED')
    raise AssertionError('process launch is forbidden in synthetic controls')

def module(profile):
    path = SOURCE / PROFILES[profile]
    spec = importlib.util.spec_from_file_location('retention_' + profile, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

class Response:
    def __init__(self, status=302, headers=None, body=b'', advance=None):
        self.status = status
        self.reason = 'SYNTHETIC_RESPONSE'
        self.headers = headers if headers is not None else [('Location', LOCATION)]
        self.body = body
        self.read_calls = 0
        self.offset = 0
        self.advance = advance
    def getheaders(self):
        return list(self.headers)
    def read(self, size):
        self.read_calls += 1
        result = self.body[self.offset:self.offset + size]
        self.offset += len(result)
        return result

def exercise(profile, label, responses, *, clock_after_response=None):
    mod = module(profile)
    case = CASES / ('%02d-' % (len(RECORDS) + 1) + profile + '-' + label)
    case.mkdir()
    output = case / 'output'
    mod.OUTPUT = output
    clock = [1000.0]
    mod.time = types.SimpleNamespace(monotonic=lambda: clock[0])
    timers = []
    mod.signal = types.SimpleNamespace(ITIMER_REAL=signal.ITIMER_REAL,
                                      setitimer=lambda kind, value: timers.append([kind, value]))
    request_events = []
    connections = []
    receipt = {'schema': 1, 'startedUTC': 'SYNTHETIC_UTC', 'controllerCommit': COMMIT,
               'status': 'FAILED', 'requestCount': 0, 'sourceCustodyQualified': False,
               'productAcceptance': False, 'distributionAllowed': False}
    plan_path = (SOURCE / PROFILES[profile]).parent / 'plan.json'
    plan = json.loads(plan_path.read_bytes())
    auth_calls = []
    def authenticate(bindings):
        auth_calls.append(bindings)
        return {'controlledStub': True, 'actualReferenceAuthentication': 'NOT_RUN'}
    class Connection:
        def __init__(self, host, *, timeout, context):
            index = len(connections)
            if index >= len(responses):
                raise AssertionError('unexpected extra request attempt')
            self.host = host
            self.response = responses[index]
            self.closed = False
            self.timeout = timeout
            connections.append(self)
        def request(self, method, path, headers):
            request_events.append({'method': method, 'host': self.host, 'path': path,
                                   'headers': headers, 'timeout': self.timeout})
        def getresponse(self):
            if clock_after_response is not None:
                clock[0] = clock_after_response
            return self.response
        def close(self):
            self.closed = True
    stdout, stderr = io.StringIO(), io.StringIO()
    failure = None
    with contextlib.ExitStack() as stack:
        stack.enter_context(mock.patch.object(mod, 'authenticate_references', authenticate))
        stack.enter_context(mock.patch.object(mod.http.client, 'HTTPSConnection', Connection))
        stack.enter_context(mock.patch.object(mod.ssl, 'create_default_context', lambda: object()))
        stack.enter_context(mock.patch.object(socket, 'socket', deny_network))
        stack.enter_context(mock.patch.object(socket, 'create_connection', deny_network))
        stack.enter_context(mock.patch.object(socket, 'getaddrinfo', deny_network))
        stack.enter_context(mock.patch.object(subprocess, 'Popen', deny_process))
        stack.enter_context(contextlib.redirect_stdout(stdout))
        stack.enter_context(contextlib.redirect_stderr(stderr))
        try:
            mod.collect(plan, {'fixture': 'CONTROLLED_REFERENCE_STUB'}, receipt, 1570.0)
        except BaseException as exc:
            failure = {'type': type(exc).__name__, 'message': str(exc)}
    receipt['syntheticFailure'] = failure
    # The original writer serializes the actual collect() receipt object. main()
    # was not called, so this filename deliberately does not claim its receipt.
    mod.write_json(case / 'receipt-object.synthetic.json', receipt)
    (case / 'collect.stdout.txt').write_text(stdout.getvalue())
    (case / 'collect.stderr.txt').write_text(stderr.getvalue())
    trace_path = output / ('location-evidence.private.json' if profile == 'nghttp2'
                           else 'http-hop-trace.private.json')
    trace = json.loads(trace_path.read_bytes()) if trace_path.exists() else None
    files = []
    for path in sorted(case.rglob('*')):
        if path.is_file():
            data = path.read_bytes()
            files.append({'path': str(path.relative_to(BASE)), 'bytes': len(data),
                          'sha256': sha(data), 'contains_synthetic_location_marker': MARKER.encode() in data})
    record = {'profile': profile, 'scenario': label,
              'source_sha256': sha((SOURCE / PROFILES[profile]).read_bytes()),
              'failure': failure, 'receipt_status': receipt['status'],
              'request_events': request_events, 'connections_closed': [c.closed for c in connections],
              'response_read_calls': [r.read_calls for r in responses], 'timer_calls': timers,
              'authentication_stub_calls': len(auth_calls), 'files': files,
              'trace_present': trace is not None,
              'real_network_attempts': len(NETWORK_ATTEMPTS),
              'process_launch_attempts': len(PROCESS_ATTEMPTS)}
    RECORDS.append(record)
    return mod, receipt, trace, record

class PrivacyControls(unittest.TestCase):
    def check_profile(self, profile):
        mod, receipt, trace, record = exercise(profile, 'private-location', [Response()])
        self.assertEqual(record['authentication_stub_calls'], 1)
        self.assertEqual(len(record['request_events']), 1)
        self.assertEqual(record['request_events'][0]['host'], 'github.com')
        self.assertEqual(record['response_read_calls'], [0])
        self.assertEqual(record['connections_closed'], [True])
        self.assertFalse(receipt['sourceCustodyQualified'])
        identity = {'bytes': len(LOCATION.encode()), 'sha256': sha(LOCATION.encode())}
        if profile == 'nghttp2':
            self.assertIsNone(record['failure'])
            self.assertEqual(receipt['status'], 'LOCATION_HEADER_DIAGNOSTIC_COMPLETE_NONACCEPTING')
            self.assertEqual(trace['fieldIdentities'], [dict(identity, index=0)])
            self.assertFalse(receipt['archiveCollectionAttempted'])
            self.assertFalse(trace['destinationParsedNormalizedOrContacted'])
        else:
            self.assertEqual(record['failure'], {'type': 'Refusal', 'message': 'Location is outside the exact fixed policy'})
            hop = trace['hops'][0]
            self.assertEqual(hop['locationFieldIdentities'], [identity])
            self.assertEqual(hop['locationSHA256'], identity['sha256'])
            self.assertEqual(hop['locationBytes'], identity['bytes'])
            self.assertEqual(hop['decision'], 'REFUSE_LOCATION_VALUE')
            self.assertEqual(trace['redirectsFollowed'], 0)
        self.assertEqual(receipt['http']['safeHeaders'], [])
        self.assertEqual(receipt['http']['omittedHeaderNames'], ['Location'])
        leaked = [f['path'] for f in record['files'] if f['contains_synthetic_location_marker']]
        self.assertEqual(leaked, [], 'raw synthetic Location reached a retained artifact')
        if profile == 'nghttp2':
            self.assertFalse(trace['completeValueRetained'])
            self.assertFalse(receipt['locationEvidenceSummary']['completeValueRetained'])
            self.assertEqual(trace['outcome'], 'SINGLE_LOCATION_IDENTITY_RETAINED_VALUE_OMITTED')
            self.assertTrue(trace['privateLocationValueOmittedForPrivacy'])
        else:
            self.assertTrue(trace['hops'][0]['privateLocationValueOmittedForPrivacy'])
    def test_zstd_gcp_raw_value_omitted(self): self.check_profile('zstd_gcp')
    def test_zstd_mac_raw_value_omitted(self): self.check_profile('zstd_mac')
    def test_xz_gcp_raw_value_omitted(self): self.check_profile('xz_gcp')
    def test_xz_mac_raw_value_omitted(self): self.check_profile('xz_mac')
    def test_nghttp2_diagnostic_raw_value_omitted(self): self.check_profile('nghttp2')

class GateControls(unittest.TestCase):
    def fixed_redirects(self, profile):
        original = module(profile)
        allowed = next(iter(original.REDIRECT_TARGETS))
        scenarios = [
            ('missing', [Response(headers=[])], 'redirect requires exactly one Location field', 1, [0]),
            ('multiple', [Response(headers=[('Location', LOCATION), ('location', allowed)])], 'redirect requires exactly one Location field', 1, [0]),
            ('empty', [Response(headers=[('Location', '')])], 'Location must be nonempty ASCII', 1, [0]),
            ('nonascii', [Response(headers=[('Location', 'https://example.invalid/\u00e9')])], 'Location must be nonempty ASCII', 1, [0]),
            ('oversize', [Response(headers=[('Location', 'x' * (original.LOCATION_CAP + 1))])], 'Location exceeds fixed cap', 1, [0]),
            ('second302', [Response(headers=[('Location', allowed)]), Response(headers=[('Location', allowed)])], 'second redirect refused', 2, [0, 0]),
            ('allowed-then-checksum', [Response(headers=[('Location', allowed)]), Response(200, [('Content-Length', '1')], b'x')], 'exact APKBUILD SHA512 mismatch; bytes retained', 2, [0, 2]),
        ]
        for label, responses, message, requests, reads in scenarios:
            with self.subTest(profile=profile, scenario=label):
                mod, receipt, trace, record = exercise(profile, label, responses)
                self.assertEqual(record['failure'], {'type': 'Refusal', 'message': message})
                self.assertEqual(len(record['request_events']), requests)
                self.assertEqual(record['response_read_calls'], reads)
                self.assertEqual(record['connections_closed'], [True] * requests)
                self.assertFalse(receipt['sourceCustodyQualified'])
                self.assertEqual(trace['maximumGETAttempts'], 2)
                self.assertEqual(trace['maximumRedirects'], 1)
                self.assertEqual(trace['sharedTransportSeconds'], 120)
                self.assertEqual(trace['maximumLocationBytes'], 8192)
                self.assertEqual(record['timer_calls'][0][1], 120.0)
                self.assertEqual(record['timer_calls'][-1][1], 570.0)
                if requests == 2:
                    event = record['request_events'][1]
                    self.assertEqual(event['host'], 'codeload.github.com')
                    self.assertEqual(event['path'], mod.REDIRECT_TARGETS[allowed])
                    self.assertEqual(trace['hops'][0]['decision'], 'ALLOW_EXACT_LOCATION_FOR_NEXT_ATTEMPT')
                if label == 'allowed-then-checksum':
                    self.assertTrue(receipt['responseBodyComplete'])
                    self.assertEqual(receipt['receivedBodyIdentity']['sha512'], hashlib.sha512(b'x').hexdigest())
    def test_zstd_original_fixed_redirect_gates(self): self.fixed_redirects('zstd_gcp')
    def test_xz_original_fixed_redirect_gates(self): self.fixed_redirects('xz_gcp')
    def test_nghttp2_primary_headers_stay_nonaccepting(self):
        cases = [
            ('no-location', 302, [], 'NO_LOCATION_FIELD'),
            ('multiple', 302, [('Location', LOCATION), ('Location', 'https://example.invalid/two')], 'MULTIPLE_LOCATION_FIELDS_VALUES_NOT_RETAINED'),
            ('oversize', 302, [('Location', 'x' * 8193)], 'SINGLE_LOCATION_EXCEEDS_CAP_VALUE_NOT_RETAINED'),
            ('http200', 200, [], 'NO_LOCATION_FIELD'),
        ]
        for label, status, headers, outcome in cases:
            with self.subTest(scenario=label):
                mod, receipt, trace, record = exercise('nghttp2', label, [Response(status, headers)])
                self.assertIsNone(record['failure'])
                self.assertEqual(trace['outcome'], outcome)
                self.assertFalse(trace['completeValueRetained'])
                self.assertEqual(len(record['request_events']), 1)
                self.assertEqual(record['response_read_calls'], [0])
                self.assertEqual(record['connections_closed'], [True])
                self.assertEqual(receipt['status'], 'LOCATION_HEADER_DIAGNOSTIC_COMPLETE_NONACCEPTING')
                self.assertEqual(receipt['http']['redirectsFollowed'], 0)
                self.assertFalse(receipt['sourceCustodyQualified'])
                self.assertFalse(receipt['archiveCollectionAttempted'])
                self.assertEqual(record['timer_calls'][0][1], 120.0)
                self.assertEqual(record['timer_calls'][-1][1], 570.0)
        for label, headers, failure_type in [
            ('duplicate-length', [('Content-Length', '1'), ('Content-Length', '2')], 'Refusal'),
            ('invalid-length', [('Content-Length', 'not-an-integer')], 'ValueError'),
        ]:
            with self.subTest(scenario=label):
                mod, receipt, trace, record = exercise('nghttp2', label, [Response(302, headers)])
                self.assertEqual(record['failure']['type'], failure_type)
                self.assertEqual(receipt['status'], 'FAILED')
                self.assertNotIn('locationDiagnosticComplete', receipt)
                self.assertEqual(record['response_read_calls'], [0])
                self.assertEqual(record['connections_closed'], [True])
    def test_header_archive_size_and_shared_deadline_guards(self):
        for profile in ('zstd_gcp', 'xz_gcp', 'nghttp2'):
            with self.subTest(profile=profile, guard='headers'):
                mod, receipt, trace, record = exercise(profile, 'header-cap', [Response(headers=[('X-Filler', 'x' * 65536)])])
                self.assertEqual(record['failure'], {'type': 'Refusal', 'message': 'HTTP header size exceeded'})
                self.assertEqual(record['response_read_calls'], [0])
                self.assertEqual(record['connections_closed'], [True])
        for profile in ('zstd_gcp', 'xz_gcp'):
            with self.subTest(profile=profile, guard='archive-length'):
                mod, receipt, trace, record = exercise(profile, 'archive-cap', [Response(200, [('Content-Length', str(8 * 1024 * 1024 + 1))])])
                self.assertEqual(record['failure'], {'type': 'Refusal', 'message': 'HTTP archive length outside cap'})
                self.assertEqual(record['response_read_calls'], [0])
            with self.subTest(profile=profile, guard='deadline'):
                mod, receipt, trace, record = exercise(profile, 'deadline', [Response()], clock_after_response=1121.0)
                self.assertEqual(record['failure'], {'type': 'Refusal', 'message': 'shared transport deadline exceeded'})
                self.assertEqual(record['response_read_calls'], [0])
                self.assertEqual(record['connections_closed'], [True])
                self.assertEqual(record['timer_calls'][0][1], 120.0)
                self.assertEqual(record['timer_calls'][-1][1], 449.0)

suite = unittest.TestSuite([unittest.defaultTestLoader.loadTestsFromTestCase(PrivacyControls),
                          unittest.defaultTestLoader.loadTestsFromTestCase(GateControls)])
text = io.StringIO()
started = time.perf_counter()
result = unittest.TextTestRunner(stream=text, verbosity=2).run(suite)
record = {'stage': STAGE, 'tests_run': result.testsRun, 'scenarios_run': len(RECORDS),
          'failures': len(result.failures), 'errors': len(result.errors), 'skips': len(result.skipped),
          'failure_tests': [test.id() for test, _ in result.failures],
          'error_tests': [test.id() for test, _ in result.errors],
          'elapsed_seconds': time.perf_counter() - started,
          'python': sys.version, 'executable': sys.executable, 'platform': platform.platform(),
          'source_manifest_sha256': sha((BASE / 'source-manifest.json').read_bytes()),
          'runner_sha256': sha(Path(__file__).read_bytes()),
          'actual_network_attempts': NETWORK_ATTEMPTS, 'actual_process_attempts': PROCESS_ATTEMPTS,
          'collect_invoked': True, 'main_invoked': False,
          'reference_authentication': 'CONTROLLED_STUB_NOT_ACCEPTED',
          'actual_HTTP_transport': 'NOT_RUN', 'source_custody': 'NOT_CLAIMED',
          'native_physical_testflight': 'NOT_RUN', 'scenarios': RECORDS}
with (EVIDENCE / 'result.json').open('x') as out:
    json.dump(record, out, indent=2)
    out.write('\n')
print(text.getvalue(), file=sys.stderr)
print(json.dumps({key: value for key, value in record.items() if key != 'scenarios'}))
sys.exit(0 if result.wasSuccessful() and not NETWORK_ATTEMPTS and not PROCESS_ATTEMPTS else 1)
