#!/usr/bin/env python3
"""Controlled fixtures for the fixed HDR redirect transport; NOT real source custody.

This file is prepared as source only. It loads the adjacent frozen collector only
after an explicit future --run-controlled-fixtures invocation. It calls collect()
with fake authentication, capacity, clock, TLS context and HTTPS connections.
The original checksum comparison and archive inspector operate on a small,
locally generated fixture whose expected digest is overridden inside the test.
The real recipe checksum, real reference authentication, main(), outer dispatcher,
original network, actual output paths, and actual HDR archive are never exercised.
A fixture PASS cannot authenticate an upstream archive or authorize a request.
"""
import argparse
import gzip
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import socket
import sys
import tarfile
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock

EXPECTED_COLLECTOR_SHA256 = '446c6dd9c9fd72ee86b26c790222bc0e7cc066a3d2a33f143a415da486346ad9'
FIXTURE_EXECUTION_AUTHORIZED = False
ROOT = 'HdrHistogram_c-0.12.1'
ALLOWED = (
    'https://codeload.github.com/HdrHistogram/HdrHistogram_c/tar.gz/0.12.1',
    'https://codeload.github.com/HdrHistogram/HdrHistogram_c/tar.gz/refs/tags/0.12.1',
)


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


class FixedRedirectControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not FIXTURE_EXECUTION_AUTHORIZED:
            raise RuntimeError('fixture execution requires --run-controlled-fixtures')
        path = Path(__file__).with_name('collect_hdrhistogram_c_source.py')
        data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() != EXPECTED_COLLECTOR_SHA256:
            raise RuntimeError('adjacent collector differs from the frozen test binding')
        spec = importlib.util.spec_from_file_location('controlled_hdr_redirect_target', path)
        cls.target = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.target)

    def scenario(self, responses, expected_body=None, expected_sha512=None):
        target = self.target
        body = fixture_archive() if expected_body is None else expected_body
        expected = (hashlib.sha512(body).hexdigest()
                    if expected_sha512 is None else expected_sha512)
        clock = FixtureClock()
        factory = FixtureHTTPS(responses, clock)
        alarm_calls = []
        inspector = mock.Mock(wraps=target.inspect_archive)
        receipt = {'startedUTC': 'CONTROLLED_FIXTURE', 'controllerCommit': '0' * 40,
                   'requestCount': 0, 'status': 'FAILED', 'sourceCustodyQualified': False,
                   'archiveMembersExtracted': 0, 'productAcceptance': False,
                   'distributionAllowed': False}
        with tempfile.TemporaryDirectory(prefix='hdr-redirect-controlled-') as temporary:
            owned_parent = Path(temporary).resolve()
            output = owned_parent / 'single-fixture-output'
            with mock.patch.object(target, 'OUTPUT', output), \
                 mock.patch.object(target, 'EXPECTED_SHA512', expected), \
                 mock.patch.object(target, 'authenticate_references',
                                   return_value={'controlledFixtureOnly': True}), \
                 mock.patch.object(target.os, 'statvfs',
                                   return_value=SimpleNamespace(f_bavail=1024 * 1024, f_frsize=4096)), \
                 mock.patch.object(target.time, 'monotonic', clock), \
                 mock.patch.object(target.signal, 'setitimer',
                                   side_effect=lambda *args: alarm_calls.append(args)), \
                 mock.patch.object(target.ssl, 'create_default_context', return_value=object()), \
                 mock.patch.object(target.http.client, 'HTTPSConnection', factory), \
                 mock.patch.object(target, 'inspect_archive', inspector), \
                 mock.patch.object(socket, 'create_connection',
                                   side_effect=AssertionError('real network forbidden')):
                error = None
                try:
                    target.collect({'controlledFixtureOnly': True}, {}, receipt,
                                   clock.value + target.WORK_SECONDS)
                except Exception as exc:
                    error = exc
                trace_path = output / 'http-hop-trace.private.json'
                trace = json.loads(trace_path.read_text()) if trace_path.exists() else None
                raw = output / 'response-body.bin'
                retained_body_bytes = raw.stat().st_size if raw.exists() else None
                qualified = output / target.ARCHIVE_NAME
                qualified_exists = qualified.exists()
        self.assertTrue(all(connection.closed for connection in factory.connections))
        self.assertLessEqual(len(factory.connections), 2)
        return SimpleNamespace(receipt=receipt, error=error, trace=trace, factory=factory,
                               inspector_calls=inspector.call_count,
                               retained_body_bytes=retained_body_bytes,
                               qualified_exists=qualified_exists, alarm_calls=alarm_calls,
                               responses=responses, clock=clock)

    def success_response(self, body=None, **kwargs):
        body = fixture_archive() if body is None else body
        return FixtureResponse(200, [('Content-Length', str(len(body)))], body, **kwargs)

    def assert_refused(self, result, message):
        self.assertIsInstance(result.error, self.target.Refusal)
        self.assertIn(message, str(result.error))
        self.assertFalse(result.receipt['sourceCustodyQualified'])

    def test_original_url_direct_200_keeps_checksum_and_inspector(self):
        result = self.scenario([self.success_response()])
        self.assertIsNone(result.error)
        self.assertEqual(len(result.factory.requests), 1)
        self.assertEqual(result.factory.requests[0]['host'], 'github.com')
        self.assertEqual(result.factory.requests[0]['path'], self.target.HTTP_PATH)
        self.assertEqual(result.receipt['redirectsFollowed'], 0)
        self.assertTrue(result.receipt['recipeArchiveSHA512Verified'])
        self.assertTrue(result.receipt['sourceCustodyQualified'])
        self.assertEqual(result.inspector_calls, 1)
        self.assertEqual(result.receipt['logicalMemberCount'], 2)
        self.assertEqual(len(result.receipt['noticeFiles']), 1)
        self.assertFalse(result.receipt['noticeInventoryComplete'])
        self.assertEqual(result.receipt['archiveMembersExtracted'], 0)

    def test_each_exact_allowed_location_reaches_final_digest_and_inspection(self):
        for location in ALLOWED:
            with self.subTest(location=location):
                redirect = FixtureResponse(302, [('Location', location)], b'not read')
                result = self.scenario([redirect, self.success_response()])
                self.assertIsNone(result.error)
                self.assertEqual([r['host'] for r in result.factory.requests],
                                 ['github.com', 'codeload.github.com'])
                self.assertEqual(result.factory.requests[1]['path'],
                                 self.target.REDIRECT_TARGETS[location])
                self.assertEqual(result.receipt['requestCount'], 2)
                self.assertEqual(result.receipt['redirectsFollowed'], 1)
                self.assertEqual(redirect.read_calls, 0)
                self.assertEqual(result.trace['hops'][0]['privateLocationValue'], location)
                self.assertNotIn('privateLocationValue', result.receipt['httpHopSummaries'][0])
                self.assertEqual(result.trace['hops'][0]['decision'], 'ALLOW_EXACT_LOCATION_FOR_NEXT_ATTEMPT')
                self.assertTrue(result.receipt['recipeArchiveSHA512Verified'])
                self.assertTrue(result.receipt['sourceCustodyQualified'])
                self.assertEqual(result.inspector_calls, 1)

    def test_nonexact_locations_are_refused_without_normalization_or_connection(self):
        candidate = ALLOWED[0]
        rejected = (
            candidate + '?download=1', candidate + '#fragment',
            candidate.replace('https://', 'http://'),
            candidate.replace('codeload.github.com', 'github.com'),
            candidate.replace('codeload.github.com', 'codeload.github.com:443'),
            candidate.replace('codeload.github.com', 'user@codeload.github.com'),
            candidate.replace('HdrHistogram/HdrHistogram_c', 'other/HdrHistogram_c'),
            candidate.replace('0.12.1', '0.12.2'),
            candidate.replace('https://codeload.github.com', ''),
            candidate.replace('codeload.github.com', 'CODELOAD.GITHUB.COM'),
            candidate.replace('0.12.1', '%30.12.1'),
            ' ' + candidate, candidate + ' ', '\t' + candidate, candidate + '\r\n',
        )
        for value in rejected:
            with self.subTest(value=value):
                response = FixtureResponse(302, [('Location', value)])
                result = self.scenario([response])
                self.assert_refused(result, 'outside the exact fixed policy')
                self.assertEqual(len(result.factory.requests), 1)
                self.assertEqual(response.read_calls, 0)
                self.assertNotIn(value, str(result.error))
                self.assertEqual(result.inspector_calls, 0)

    def test_missing_duplicate_empty_and_nonascii_location_fields_fail_closed(self):
        variants = (
            ([], 'exactly one Location'),
            ([('Location', ALLOWED[0]), ('location', ALLOWED[0])], 'exactly one Location'),
            ([('Location', '')], 'nonempty ASCII'),
            ([('Location', ALLOWED[0] + '\u00e9')], 'nonempty ASCII'),
        )
        for headers, message in variants:
            with self.subTest(headers=headers):
                result = self.scenario([FixtureResponse(302, headers)])
                self.assert_refused(result, message)
                self.assertEqual(len(result.factory.requests), 1)
                self.assertEqual(result.inspector_calls, 0)

    def test_location_over_cap_retains_only_bounded_identity(self):
        value = 'x' * 8193
        result = self.scenario([FixtureResponse(302, [('Location', value)])])
        self.assert_refused(result, 'Location exceeds fixed cap')
        hop = result.trace['hops'][0]
        self.assertEqual(hop['locationBytes'], 8193)
        self.assertEqual(hop['locationSHA256'], hashlib.sha256(value.encode()).hexdigest())
        self.assertTrue(hop['privateLocationValueOmittedAboveCap'])
        self.assertNotIn('privateLocationValue', hop)
        self.assertNotIn(value, str(result.error))
        self.assertEqual(len(result.factory.requests), 1)

    def test_other_statuses_do_not_follow_and_keep_original_error_prefix_bound(self):
        for status in (301, 303, 307, 308, 401, 403, 429, 500):
            with self.subTest(status=status):
                response = FixtureResponse(status, [('Location', ALLOWED[0])], b'x' * 65537)
                result = self.scenario([response])
                self.assert_refused(result, 'HTTP status refused without retry')
                self.assertEqual(len(result.factory.requests), 1)
                self.assertEqual(result.receipt['redirectsFollowed'], 0)
                self.assertEqual(result.retained_body_bytes, 65536)
                self.assertEqual(result.inspector_calls, 0)

    def test_second_redirect_is_refused_without_a_third_attempt(self):
        first = FixtureResponse(302, [('Location', ALLOWED[0])])
        second = FixtureResponse(302, [('Location', ALLOWED[1])])
        result = self.scenario([first, second])
        self.assert_refused(result, 'second redirect refused')
        self.assertEqual(len(result.factory.requests), 2)
        self.assertEqual(result.receipt['redirectsFollowed'], 1)
        self.assertEqual(first.read_calls + second.read_calls, 0)
        self.assertEqual(result.inspector_calls, 0)

    def test_transport_exception_is_retained_without_retry(self):
        response = FixtureResponse(302, response_error=OSError('controlled transport failure'))
        result = self.scenario([response])
        self.assertIsInstance(result.error, OSError)
        self.assertEqual(len(result.factory.requests), 1)
        self.assertEqual(result.trace['hops'][0]['failureType'], 'OSError')
        self.assertFalse(result.trace['hops'][0]['responseReceived'])
        self.assertEqual(result.inspector_calls, 0)

    def test_shared_deadline_expiry_before_second_connection_stops(self):
        first = FixtureResponse(302, [('Location', ALLOWED[0])],
                                response_delay=119, close_delay=2)
        result = self.scenario([first, self.success_response()])
        self.assert_refused(result, 'shared transport deadline exceeded')
        self.assertEqual(len(result.factory.requests), 1)
        self.assertEqual(result.receipt['redirectsFollowed'], 0)
        self.assertEqual(result.inspector_calls, 0)

    def test_second_response_uses_remaining_budget_not_a_fresh_120_seconds(self):
        first = FixtureResponse(302, [('Location', ALLOWED[0])], response_delay=60)
        second = self.success_response(response_delay=61)
        result = self.scenario([first, second])
        self.assert_refused(result, 'shared transport deadline exceeded')
        self.assertEqual(len(result.factory.requests), 2)
        self.assertEqual(result.factory.requests[0]['timeout'], 120)
        self.assertEqual(result.factory.requests[1]['timeout'], 60)
        self.assertEqual(second.read_calls, 0)
        self.assertEqual(result.inspector_calls, 0)
        self.assertEqual([call[1] for call in result.alarm_calls], [120, 449])

    def test_body_read_crossing_shared_deadline_cannot_accept_even_at_eof(self):
        response = self.success_response(read_delays=[121])
        result = self.scenario([response])
        self.assert_refused(result, 'shared transport deadline exceeded')
        self.assertFalse(result.receipt.get('responseBodyComplete', False))
        self.assertEqual(result.inspector_calls, 0)
        self.assertFalse(result.qualified_exists)

    def test_declared_compressed_oversize_is_refused_before_body_read(self):
        response = FixtureResponse(200, [('Content-Length', str(self.target.COMPRESSED_CAP + 1))])
        result = self.scenario([response])
        self.assert_refused(result, 'HTTP archive length outside cap')
        self.assertEqual(response.read_calls, 0)
        self.assertIsNone(result.retained_body_bytes)
        self.assertEqual(result.inspector_calls, 0)

    def test_unknown_length_never_reads_past_original_compressed_cap(self):
        response = FixtureResponse(200, body=b'x' * (self.target.COMPRESSED_CAP + 1))
        result = self.scenario([response])
        self.assert_refused(result, 'compressed cap reached without exact declared completion')
        self.assertEqual(response.position, self.target.COMPRESSED_CAP)
        self.assertEqual(result.retained_body_bytes, self.target.COMPRESSED_CAP)
        self.assertEqual(result.inspector_calls, 0)

    def test_incomplete_declared_body_is_not_checksummed_or_inspected(self):
        body = fixture_archive()
        response = FixtureResponse(200, [('Content-Length', str(len(body) + 1))], body)
        result = self.scenario([response])
        self.assert_refused(result, 'incomplete HTTP archive body')
        self.assertNotIn('receivedBodyIdentity', result.receipt)
        self.assertEqual(result.inspector_calls, 0)

    def test_recipe_digest_gate_precedes_rename_and_archive_inspection(self):
        result = self.scenario([self.success_response()], expected_sha512='0' * 128)
        self.assert_refused(result, 'exact APKBUILD SHA512 mismatch')
        self.assertIn('receivedBodyIdentity', result.receipt)
        self.assertEqual(result.inspector_calls, 0)
        self.assertFalse(result.qualified_exists)
        self.assertFalse(result.receipt.get('recipeArchiveSHA512Verified', False))

    def test_digest_matching_fixture_with_wrong_root_is_refused_by_original_inspector(self):
        body = fixture_archive(root='different-controlled-root')
        result = self.scenario([self.success_response(body)], expected_body=body)
        self.assert_refused(result, 'archive path is not safely inside expected source root')
        self.assertTrue(result.receipt['recipeArchiveSHA512Verified'])
        self.assertEqual(result.inspector_calls, 1)
        self.assertFalse(result.receipt['sourceCustodyQualified'])

    def test_original_header_limit_precedes_location_follow(self):
        response = FixtureResponse(302, [('Location', ALLOWED[0]), ('X-Fixture', 'x' * 65537)])
        result = self.scenario([response])
        self.assert_refused(result, 'HTTP header size exceeded')
        self.assertEqual(len(result.factory.requests), 1)
        self.assertEqual(response.read_calls, 0)
        self.assertEqual(result.inspector_calls, 0)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument('--run-controlled-fixtures', action='store_true', required=True)
    options, remaining = parser.parse_known_args()
    FIXTURE_EXECUTION_AUTHORIZED = options.run_controlled_fixtures
    unittest.main(argv=[sys.argv[0], *remaining], verbosity=2)
