#!/usr/bin/env python3
"""Eight unexecuted, no-network controls for private Location retention.

Future execution requires --run-controlled-fixtures and an explicit collector
path whose bytes and SHA256 match the frozen source. The original collect(),
write_json(), digest comparison, archive inspector and all size limits run
unchanged. Authentication, capacity, clock, alarm delivery, TLS and HTTPS are
controlled boundaries. The expected digest is replaced only by the digest of a
small archive created by this harness; both mismatch and wrong-root cases remain
negative controls. No actual recipe authentication or upstream body is tested.
All generated output is below a TemporaryDirectory and is removed after each
scenario. No real source output, dispatcher, main(), or previous test is invoked.
"""
import argparse
import gzip
import hashlib
import http.client
import importlib.util
import io
import json
from pathlib import Path
import socket
import ssl
import sys
import tarfile
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock

EXPECTED_COLLECTOR_SHA256 = '6f01a10bdc822a067bdbc2d1d66e104b3c0d1fb0683f3a93137c127da5717c8d'
EXPECTED_COLLECTOR_BYTES = 33152
FIXTURE_EXECUTION_AUTHORIZED = False
COLLECTOR_PATH = None
ROOT = 'openssl-3.5.10'
TRACE_NAME = 'location-evidence.private.json'

class FixtureClock:
    def __init__(self):
        self.value = 1000.0

    def __call__(self):
        return self.value

    def advance(self, seconds):
        self.value += seconds


class FixtureResponse:
    def __init__(self, status, headers=(), body=b'', response_delay=0,
                 read_delays=(), close_delay=0, response_error=None):
        self.status = status
        self.reason = 'CONTROLLED_FIXTURE'
        self.headers = list(headers)
        self.body = body
        self.response_delay = response_delay
        self.read_delays = list(read_delays)
        self.close_delay = close_delay
        self.response_error = response_error
        self.position = 0
        self.read_calls = 0
        self.clock = None

    def getheaders(self):
        return list(self.headers)

    def read(self, maximum):
        self.read_calls += 1
        if self.read_delays:
            self.clock.advance(self.read_delays.pop(0))
        block = self.body[self.position:self.position + maximum]
        self.position += len(block)
        return block


class FixtureHTTPS:
    def __init__(self, responses, clock):
        self.responses = list(responses)
        self.clock = clock
        self.connections = []
        self.requests = []

    def __call__(self, host, timeout, context):
        index = len(self.connections)
        if index >= len(self.responses):
            raise AssertionError('unexpected additional connection attempt')
        response = self.responses[index]
        response.clock = self.clock
        factory = self

        class Connection:
            closed = False

            def request(self, method, path, headers):
                factory.requests.append({'host': host, 'method': method, 'path': path,
                                         'headers': dict(headers), 'timeout': timeout})

            def getresponse(self):
                factory.clock.advance(response.response_delay)
                if response.response_error is not None:
                    raise response.response_error
                return response

            def close(self):
                if not self.closed:
                    factory.clock.advance(response.close_delay)
                    self.closed = True

        connection = Connection()
        self.connections.append(connection)
        return connection


def fixture_archive(root=ROOT):
    """Create a small owned USTAR/gzip fixture, never an upstream archive."""
    tar_bytes = io.BytesIO()
    with tarfile.open(fileobj=tar_bytes, mode='w', format=tarfile.USTAR_FORMAT) as tar:
        directory = tarfile.TarInfo(root)
        directory.type = tarfile.DIRTYPE
        directory.mode = 0o755
        directory.mtime = 0
        tar.addfile(directory)
        notice = b'Owned controlled test fixture. No upstream source or legal claim.\n'
        entry = tarfile.TarInfo(root + '/LICENSE')
        entry.size = len(notice)
        entry.mode = 0o644
        entry.mtime = 0
        tar.addfile(entry, io.BytesIO(notice))
    return gzip.compress(tar_bytes.getvalue(), mtime=0)

class LocationRetentionControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not FIXTURE_EXECUTION_AUTHORIZED or COLLECTOR_PATH is None:
            raise RuntimeError('requires explicit controlled-fixture authorization and collector path')
        path = Path(COLLECTOR_PATH)
        data = path.read_bytes()
        if (len(data) != EXPECTED_COLLECTOR_BYTES or
                hashlib.sha256(data).hexdigest() != EXPECTED_COLLECTOR_SHA256):
            raise RuntimeError('collector differs from the exact frozen source binding')
        # ssl/http.client were loaded before these tripwires. The target's future
        # import and all test methods are denied real socket creation and DNS.
        for attribute in ('create_connection', 'socket', 'getaddrinfo'):
            patcher = mock.patch.object(
                socket, attribute, side_effect=AssertionError('real network forbidden'))
            patcher.start()
            cls.addClassCleanup(patcher.stop)
        spec = importlib.util.spec_from_file_location('controlled_openssl_location_target', path)
        cls.target = importlib.util.module_from_spec(spec)
        with mock.patch.object(sys, 'dont_write_bytecode', True):
            spec.loader.exec_module(cls.target)

    def scenario(self, response, expected_body=None, expected_sha512=None, write_fault=None):
        target = self.target
        body = fixture_archive() if expected_body is None else expected_body
        expected = (hashlib.sha512(body).hexdigest()
                    if expected_sha512 is None else expected_sha512)
        clock = FixtureClock()
        factory = FixtureHTTPS([response], clock)
        reads = mock.Mock(wraps=response.read)
        response.read = reads
        alarms, write_events = [], []
        authentication = mock.Mock(return_value={'controlledFixtureOnly': True})
        inspector = mock.Mock(wraps=target.inspect_archive)
        receipt = {'startedUTC': 'CONTROLLED_FIXTURE', 'controllerCommit': '0' * 40,
                   'requestCount': 0, 'status': 'FAILED', 'sourceCustodyQualified': False,
                   'archiveMembersExtracted': 0, 'productAcceptance': False,
                   'distributionAllowed': False}
        fault = (OSError('controlled trace write failure') if write_fault == 'io'
                 else target.Refusal('controlled cancellation during trace write')
                 if write_fault == 'cancel' else None)
        original_open = Path.open
        with tempfile.TemporaryDirectory(prefix='openssl-location-controlled-') as temporary:
            parent = Path(temporary).resolve()
            output = parent / 'single-fixture-output'
            trace_path = output / TRACE_NAME

            class TraceStream:
                def __init__(self, stream):
                    self.stream = stream

                def __enter__(self):
                    self.stream.__enter__()
                    return self

                def __exit__(self, *args):
                    return self.stream.__exit__(*args)

                def write(self, data):
                    write_events.append({
                        'stage': 'before_write',
                        'identityPresent': 'locationEvidenceIdentity' in receipt,
                        'summaryPresent': 'locationEvidenceSummary' in receipt,
                        'bytesOffered': len(data)})
                    if write_fault == 'io':
                        raise fault
                    if write_fault == 'cancel':
                        # A bounded, deliberately incomplete private file may
                        # remain. This is injected exception propagation, not
                        # a test of OS signal delivery or elapsed wall time.
                        self.stream.write(data[:19])
                        clock.advance(121.0)
                        raise fault
                    count = self.stream.write(data)
                    write_events.append({
                        'stage': 'after_write_before_return',
                        'identityPresent': 'locationEvidenceIdentity' in receipt,
                        'summaryPresent': 'locationEvidenceSummary' in receipt,
                        'bytesWritten': count})
                    return count

            def audited_open(path, *args, **kwargs):
                stream = original_open(path, *args, **kwargs)
                mode = args[0] if args else kwargs.get('mode', 'r')
                return TraceStream(stream) if path == trace_path and mode == 'xb' else stream

            with mock.patch.object(target, 'OUTPUT', output), \
                 mock.patch.object(target, 'EXPECTED_SHA512', expected), \
                 mock.patch.object(target, 'authenticate_references', authentication), \
                 mock.patch.object(target.os, 'statvfs',
                                   return_value=SimpleNamespace(f_bavail=1024 * 1024, f_frsize=4096)), \
                 mock.patch.object(target.time, 'monotonic', clock), \
                 mock.patch.object(target.signal, 'setitimer',
                                   side_effect=lambda *args: alarms.append(args)), \
                 mock.patch.object(target.ssl, 'create_default_context', return_value=object()), \
                 mock.patch.object(target.http.client, 'HTTPSConnection', factory), \
                 mock.patch.object(target, 'inspect_archive', inspector), \
                 mock.patch.object(Path, 'open', audited_open):
                error = None
                try:
                    target.collect({'controlledFixtureOnly': True}, {}, receipt, 1570.0)
                except Exception as exc:
                    error = exc
                trace_bytes = trace_path.read_bytes() if trace_path.exists() else None
                trace = (json.loads(trace_bytes) if trace_bytes is not None and fault is None
                         else None)
                raw = output / 'response-body.bin'
                raw_size = raw.stat().st_size if raw.exists() else None
                raw_prefix = raw.read_bytes() if raw_size is not None and raw_size <= 65536 else None
                qualified_exists = (output / target.ARCHIVE_NAME).exists()
        # The original single connection and finally must be reached in every
        # scenario, including header refusal and an exception in trace writing.
        authentication.assert_called_once_with({})
        self.assertEqual(len(factory.connections), 1)
        self.assertEqual(len(factory.requests), 1)
        self.assertTrue(factory.connections[0].closed)
        self.assertEqual(factory.requests[0]['host'], 'github.com')
        self.assertEqual(factory.requests[0]['method'], 'GET')
        self.assertEqual(factory.requests[0]['path'],
                         '/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz')
        self.assertEqual(factory.requests[0]['timeout'], 120)
        self.assertEqual(factory.requests[0]['headers']['Accept-Encoding'], 'identity')
        self.assertEqual(receipt['requestCount'], 1)
        self.assertEqual(len(alarms), 2)
        self.assertEqual(alarms[0], (target.signal.ITIMER_REAL, 120.0))
        self.assertEqual(alarms[-1], (target.signal.ITIMER_REAL,
                                     449.0 if write_fault == 'cancel' else 570.0))
        self.assertTrue(all(call.args and 0 < call.args[0] <= 65536
                            for call in reads.call_args_list))
        self.assertFalse(receipt['productAcceptance'])
        self.assertFalse(receipt['distributionAllowed'])
        return SimpleNamespace(receipt=receipt, error=error, trace=trace,
                               trace_bytes=trace_bytes, write_events=write_events,
                               inspector_calls=inspector.call_count, raw_size=raw_size,
                               raw_prefix=raw_prefix, qualified_exists=qualified_exists,
                               read_sizes=[call.args[0] for call in reads.call_args_list],
                               response=response, fault=fault)

    def assert_refused(self, result, message):
        self.assertIsInstance(result.error, self.target.Refusal)
        self.assertIn(message, str(result.error))
        self.assertFalse(result.receipt['sourceCustodyQualified'])

    def assert_trace_identity(self, result):
        trace, raw = result.trace, result.trace_bytes
        self.assertIsNotNone(trace)
        self.assertEqual(result.receipt['locationEvidenceIdentity'],
                         {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest(),
                          'logicalName': TRACE_NAME, 'privateOnly': True})
        self.assertTrue(trace['privateOnly'])
        self.assertEqual(trace['maximumLocationValueBytes'], 8192)
        self.assertEqual(trace['redirectsFollowed'], 0)
        self.assertFalse(trace['destinationParsedNormalizedOrContacted'])
        self.assertFalse(trace['priorLocationValueInferred'])
        self.assertEqual(trace['valueEncoding'],
                         'UTF-8 of each unchanged HTTPResponse.getheaders() value; not HTTP wire bytes')
        self.assertEqual(result.receipt['http']['redirectsFollowed'], 0)
        self.assertNotIn('privateLocationValue', json.dumps(result.receipt, sort_keys=True))
        self.assertEqual([row['stage'] for row in result.write_events],
                         ['before_write', 'after_write_before_return'])
        self.assertTrue(all(not row['identityPresent'] and not row['summaryPresent']
                            for row in result.write_events))
        summary_keys = {'responseStatus', 'locationFieldCount', 'maximumLocationValueBytes',
                        'outcome', 'completeValueRetained'}
        if trace['locationFieldCount'] == 1:
            summary_keys.add('singleFieldIdentity')
        self.assertEqual(set(result.receipt['locationEvidenceSummary']), summary_keys)

    def test_absent_location_keeps_zero_count_and_original_status_refusal(self):
        result = self.scenario(FixtureResponse(302, (), b'controlled error'))
        self.assert_refused(result, 'HTTP status refused without retry: 302')
        self.assert_trace_identity(result)
        self.assertEqual(result.trace['outcome'], 'NO_LOCATION_FIELD')
        self.assertEqual(result.trace['locationFieldCount'], 0)
        self.assertEqual(result.trace['fieldIdentities'], [])
        self.assertFalse(result.trace['completeValueRetained'])
        self.assertNotIn('privateLocationValue', result.trace)
        self.assertEqual(result.read_sizes, [65536])
        self.assertEqual(result.raw_prefix, b'controlled error')
        self.assertEqual(result.inspector_calls, 0)

    def test_single_empty_and_nonempty_values_are_retained_privately(self):
        for value in ('', 'not a URL', 'https://example.invalid/fixed?x=1#fragment'):
            with self.subTest(value=value):
                result = self.scenario(FixtureResponse(302, [('Location', value)]))
                self.assert_refused(result, 'HTTP status refused without retry: 302')
                self.assert_trace_identity(result)
                self.assertEqual(result.trace['outcome'], 'SINGLE_COMPLETE_LOCATION_VALUE_RETAINED')
                self.assertEqual(result.trace['locationFieldCount'], 1)
                self.assertTrue(result.trace['completeValueRetained'])
                self.assertEqual(result.trace['privateLocationValue'], value)
                identity = {'index': 0, 'bytes': len(value.encode('utf-8')),
                            'sha256': hashlib.sha256(value.encode('utf-8')).hexdigest()}
                self.assertEqual(result.trace['fieldIdentities'], [identity])
                self.assertEqual(result.receipt['locationEvidenceSummary']['singleFieldIdentity'],
                                 identity)
                self.assertNotIn(value, [entry[1] for entry in result.receipt['http']['safeHeaders']])
                self.assertEqual(result.inspector_calls, 0)

    def test_utf8_8192_boundary_is_inclusive_and_8193_is_not_truncated(self):
        boundary = '\u00e9' * 4096
        for value, size, retained in ((boundary, 8192, True), (boundary + 'a', 8193, False)):
            with self.subTest(utf8_bytes=size):
                self.assertEqual(len(value.encode('utf-8')), size)
                result = self.scenario(FixtureResponse(302, [('Location', value)]))
                self.assert_refused(result, 'HTTP status refused without retry: 302')
                self.assert_trace_identity(result)
                self.assertEqual(result.trace['fieldIdentities'],
                                 [{'index': 0, 'bytes': size,
                                   'sha256': hashlib.sha256(value.encode('utf-8')).hexdigest()}])
                self.assertEqual(result.trace['completeValueRetained'], retained)
                if retained:
                    self.assertEqual(result.trace['outcome'], 'SINGLE_COMPLETE_LOCATION_VALUE_RETAINED')
                    self.assertEqual(result.trace['privateLocationValue'], value)
                else:
                    self.assertEqual(result.trace['outcome'], 'SINGLE_LOCATION_EXCEEDS_CAP_VALUE_NOT_RETAINED')
                    self.assertNotIn('privateLocationValue', result.trace)
                    self.assertNotIn('\u00e9', json.dumps(result.trace, ensure_ascii=False))

    def test_duplicate_equal_and_different_fields_keep_ordered_identities_only(self):
        for values in (('same-value', 'same-value'), ('second', 'first')):
            with self.subTest(values=values):
                result = self.scenario(FixtureResponse(
                    302, [('Location', values[0]), ('lOcAtIoN', values[1])]))
                self.assert_refused(result, 'HTTP status refused without retry: 302')
                self.assert_trace_identity(result)
                self.assertEqual(result.trace['outcome'], 'MULTIPLE_LOCATION_FIELDS_VALUES_NOT_RETAINED')
                self.assertEqual(result.trace['locationFieldCount'], 2)
                self.assertFalse(result.trace['completeValueRetained'])
                self.assertNotIn('privateLocationValue', result.trace)
                self.assertNotIn('singleFieldIdentity', result.receipt['locationEvidenceSummary'])
                self.assertEqual(result.trace['fieldIdentities'],
                                 [{'index': index, 'bytes': len(value.encode('utf-8')),
                                   'sha256': hashlib.sha256(value.encode('utf-8')).hexdigest()}
                                  for index, value in enumerate(values)])
                self.assertEqual(result.inspector_calls, 0)

    def test_unicode_and_json_escapes_preserve_the_returned_string(self):
        value = ' \thttps://EXAMPLE.invalid:443/a/../b?q="\u00e9\u96ea"\\tail\nend '
        result = self.scenario(FixtureResponse(302, [('LOCATION', value)]))
        self.assert_refused(result, 'HTTP status refused without retry: 302')
        self.assert_trace_identity(result)
        self.assertEqual(result.trace['privateLocationValue'], value)
        self.assertEqual(json.loads(result.trace_bytes)['privateLocationValue'], value)
        self.assertEqual(result.trace['fieldIdentities'][0]['bytes'], len(value.encode('utf-8')))
        digest = hashlib.sha256(value.encode('utf-8')).hexdigest()
        self.assertEqual(result.trace['fieldIdentities'][0]['sha256'], digest)
        self.assertNotEqual(digest, hashlib.sha256(json.dumps(value).encode('utf-8')).hexdigest())
        self.assertIn(b'\\u00e9', result.trace_bytes)
        self.assertIn(b'\\u96ea', result.trace_bytes)
        self.assertIn(b'\\n', result.trace_bytes)
        self.assertIn(b'\\\\tail', result.trace_bytes)

    def test_original_header_cap_refuses_before_location_trace(self):
        # len("Location") + len(value) + 4 is the original character accounting.
        admitted = self.scenario(FixtureResponse(302, [('Location', 'x' * 65524)]))
        self.assert_refused(admitted, 'HTTP status refused without retry: 302')
        self.assert_trace_identity(admitted)
        self.assertEqual(admitted.trace['outcome'], 'SINGLE_LOCATION_EXCEEDS_CAP_VALUE_NOT_RETAINED')
        refused = self.scenario(FixtureResponse(302, [('Location', 'x' * 65525)]))
        self.assert_refused(refused, 'HTTP header size exceeded')
        self.assertIsNone(refused.trace_bytes)
        self.assertEqual(refused.write_events, [])
        self.assertNotIn('http', refused.receipt)
        self.assertNotIn('locationEvidenceIdentity', refused.receipt)
        self.assertNotIn('locationEvidenceSummary', refused.receipt)
        self.assertEqual(refused.read_sizes, [])
        self.assertIsNone(refused.raw_size)
        self.assertEqual(refused.inspector_calls, 0)

    def test_original_302_prefix_and_200_body_guards_remain_in_force(self):
        with self.subTest(path='302 bounded error prefix'):
            error_body = b'E' * 70000
            result = self.scenario(FixtureResponse(
                302, [('Location', 'https://example.invalid/no-follow'),
                      ('Content-Length', '70000')], error_body))
            self.assert_refused(result, 'HTTP status refused without retry: 302')
            self.assert_trace_identity(result)
            self.assertEqual(result.read_sizes, [65536])
            self.assertEqual(result.raw_size, 65536)
            self.assertEqual(result.raw_prefix, error_body[:65536])
            self.assertTrue(result.receipt['errorBodyIsBoundedPrefix'])
            self.assertNotIn('receivedBodyIdentity', result.receipt)
            self.assertFalse(result.qualified_exists)
            self.assertEqual(result.inspector_calls, 0)

        body = fixture_archive()
        with self.subTest(path='200 checksum and original archive inspector'):
            result = self.scenario(FixtureResponse(
                200, [('Content-Length', str(len(body))), ('Location', 'not followed')], body),
                expected_body=body)
            self.assertIsNone(result.error)
            self.assert_trace_identity(result)
            self.assertTrue(result.receipt['responseBodyComplete'])
            self.assertTrue(result.receipt['recipeArchiveSHA512Verified'])
            self.assertTrue(result.receipt['sourceCustodyQualified'])
            self.assertEqual(result.receipt['receivedBodyIdentity']['sha512'],
                             hashlib.sha512(body).hexdigest())
            self.assertEqual(result.inspector_calls, 1)
            self.assertEqual(result.receipt['logicalMemberCount'], 2)
            self.assertEqual(len(result.receipt['noticeFiles']), 1)
            self.assertFalse(result.receipt['noticeInventoryComplete'])
            self.assertEqual(result.receipt['archiveMembersExtracted'], 0)
            self.assertTrue(result.qualified_exists)
            self.assertIsNone(result.raw_size)

        no_read_cases = (
            ('declared oversize', [('Content-Length', '8388609')], 'HTTP archive length outside cap'),
            ('duplicate length', [('Content-Length', '1'), ('content-length', '1')],
             'ambiguous HTTP content length'),
            ('encoding', [('Content-Encoding', 'gzip')], 'unexpected HTTP content encoding'),
        )
        for name, headers, message in no_read_cases:
            with self.subTest(path='200 ' + name):
                result = self.scenario(FixtureResponse(200, headers, body))
                self.assert_refused(result, message)
                self.assert_trace_identity(result)
                self.assertEqual(result.read_sizes, [])
                self.assertIsNone(result.raw_size)
                self.assertNotIn('receivedBodyIdentity', result.receipt)
                self.assertEqual(result.inspector_calls, 0)

        for name, headers, payload in (
                ('empty', [], b''),
                ('incomplete', [('Content-Length', str(len(body) + 1))], body)):
            with self.subTest(path='200 ' + name):
                result = self.scenario(FixtureResponse(200, headers, payload))
                self.assert_refused(result, 'incomplete HTTP archive body')
                self.assert_trace_identity(result)
                self.assertNotIn('receivedBodyIdentity', result.receipt)
                self.assertEqual(result.inspector_calls, 0)

        with self.subTest(path='200 unknown length reaches unchanged compressed cap'):
            result = self.scenario(FixtureResponse(200, (), b'x' * (8 * 1024 * 1024)))
            self.assert_refused(result, 'compressed cap reached without exact declared completion')
            self.assert_trace_identity(result)
            self.assertEqual(result.response.position, 8388608)
            self.assertEqual(result.raw_size, 8388608)
            self.assertEqual(len(result.read_sizes), 128)
            self.assertEqual(set(result.read_sizes), {65536})
            self.assertNotIn('receivedBodyIdentity', result.receipt)
            self.assertEqual(result.inspector_calls, 0)

        with self.subTest(path='200 digest mismatch precedes rename and inspection'):
            result = self.scenario(FixtureResponse(
                200, [('Content-Length', str(len(body)))], body), expected_sha512='0' * 128)
            self.assert_refused(result, 'exact APKBUILD SHA512 mismatch')
            self.assert_trace_identity(result)
            self.assertIn('receivedBodyIdentity', result.receipt)
            self.assertFalse(result.qualified_exists)
            self.assertEqual(result.inspector_calls, 0)

        with self.subTest(path='200 original archive root guard remains active'):
            wrong = fixture_archive(root='different-controlled-root')
            result = self.scenario(FixtureResponse(
                200, [('Content-Length', str(len(wrong)))], wrong), expected_body=wrong)
            self.assert_refused(result, 'archive path is not safely inside expected source root')
            self.assert_trace_identity(result)
            self.assertTrue(result.receipt['recipeArchiveSHA512Verified'])
            self.assertEqual(result.inspector_calls, 1)

    def test_write_failure_and_cancellation_propagate_without_receipt_identity(self):
        for fault_kind, retained_length in (('io', 0), ('cancel', 19)):
            with self.subTest(fault=fault_kind):
                result = self.scenario(FixtureResponse(
                    302, [('Location', 'https://example.invalid/private-fixture')]),
                    write_fault=fault_kind)
                self.assertIs(result.error, result.fault)
                self.assertFalse(result.receipt['sourceCustodyQualified'])
                self.assertNotIn('locationEvidenceIdentity', result.receipt)
                self.assertNotIn('locationEvidenceSummary', result.receipt)
                self.assertEqual(result.read_sizes, [])
                self.assertIsNone(result.raw_size)
                self.assertFalse(result.qualified_exists)
                self.assertEqual(result.inspector_calls, 0)
                self.assertEqual(len(result.trace_bytes), retained_length)
                self.assertEqual([event['stage'] for event in result.write_events], ['before_write'])
                self.assertFalse(result.write_events[0]['identityPresent'])
                self.assertFalse(result.write_events[0]['summaryPresent'])
                with self.assertRaises(json.JSONDecodeError):
                    json.loads(result.trace_bytes)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument('--run-controlled-fixtures', action='store_true', required=True)
    parser.add_argument('--collector', required=True)
    options, remaining = parser.parse_known_args()
    FIXTURE_EXECUTION_AUTHORIZED = options.run_controlled_fixtures
    COLLECTOR_PATH = options.collector
    unittest.main(argv=[sys.argv[0], *remaining], verbosity=2)
