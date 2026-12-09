#!/usr/bin/env python3
"""Explicitly selected, offline tests of the exact saved-target binding.

This module is authored as source only. The root dispatcher must separately
review it and opt in. Synthetic URLs/clock claims are test data, not a live
target, a signed-token verifier, or authority to contact any service.
"""
import argparse
from contextlib import ExitStack, contextmanager
import copy
import datetime
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import socket
import sys
import tempfile
import types
import unittest
from unittest import mock

EXPECTED_COLLECTOR_BYTES = 43194
EXPECTED_COLLECTOR_SHA256 = 'dbff16973b5de7db07ce99bc2cc7a7d4a65dc0d3429c60e709ff25a61467d8fb'
COLLECTOR = None
FIXTURE_NOW = 1900000000
FIXTURE_TARGET = ('https://release-assets.githubusercontent.com/'
                  'github-production-release-asset/1/fixture'
                  '?opaque=A%2B%2f&sig=LOCAL_ONLY%3D&key=one&key=two')
FIXTURE_PATH = ('/github-production-release-asset/1/fixture'
                '?opaque=A%2B%2f&sig=LOCAL_ONLY%3D&key=one&key=two')


def payload(value):
    return json.dumps(value, sort_keys=True, indent=2, allow_nan=False).encode('utf-8') + b'\n'


def identity(raw):
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}


class BindingFixture:
    """Four small synthetic records with explicit provenance relationships."""
    def __init__(self, root, target=FIXTURE_TARGET, expiry=None):
        self.root = Path(root)
        self.target = target
        self.expiry = FIXTURE_NOW + 1000 if expiry is None else expiry
        self.records = {}
        self.identities = {}
        self.rebuild()

    def rebuild(self):
        c = COLLECTOR
        field = dict(identity(self.target.encode('utf-8')), index=0)
        summary = {
            'responseStatus': 302, 'locationFieldCount': 1,
            'maximumLocationValueBytes': 8192,
            'outcome': 'SINGLE_COMPLETE_LOCATION_VALUE_RETAINED',
            'completeValueRetained': True, 'singleFieldIdentity': field}
        self.records['trace'] = {
            'schema': 1, 'privateOnly': True, 'responseStatus': 302,
            'locationFieldCount': 1, 'completeValueRetained': True,
            'maximumLocationValueBytes': 8192,
            'outcome': 'SINGLE_COMPLETE_LOCATION_VALUE_RETAINED',
            'redirectsFollowed': 0, 'destinationParsedNormalizedOrContacted': False,
            'priorLocationValueInferred': False, 'fieldIdentities': [field],
            'privateLocationValue': self.target}
        self.persist('trace')
        trace_id = {k: self.identities['trace'][k] for k in ('bytes', 'sha256')}
        self.records['receipt'] = {
            'controllerCommit': c.SAVED_SOURCE_COMMIT,
            'controllerSHA256': c.SAVED_SOURCE_SHA256,
            'planSHA256': c.SAVED_PLAN_SHA256,
            'status': 'FAILED', 'url': c.URL, 'requestCount': 1,
            'maximumRequests': 1, 'retries': 0, 'sourceCustodyQualified': False,
            'http': {'status': 302, 'redirectsFollowed': 0},
            'locationEvidenceIdentity': dict(trace_id,
                logicalName='location-evidence.private.json', privateOnly=True),
            'locationEvidenceSummary': copy.deepcopy(summary)}
        self.persist('receipt')
        receipt_id = {k: self.identities['receipt'][k] for k in ('bytes', 'sha256')}
        self.records['closeout'] = {
            'status': 'ORIGINAL_FAILED_OPERATION_CLOSED_WITH_PRIVATE_LOCATION_EVIDENCE',
            'sourceCommit': c.SAVED_SOURCE_COMMIT, 'originalStatus': 'FAILED',
            'httpStatus': 302, 'requestCount': 1, 'newCustodyRows': 0,
            'originalSourceAndPlanUnchanged': True, 'originalLeaderExited': True,
            'rootObservedLeaderAbsent': True, 'fullDescendantClearanceClaimed': False,
            'receiptIdentity': receipt_id, 'privateLocationIdentity': trace_id,
            'locationEvidenceSummary': copy.deepcopy(summary)}
        self.persist('closeout')
        self.records['proposal'] = {
            'schema': 1, 'sourceCommit': c.SAVED_SOURCE_COMMIT,
            'actualAuthorization': False, 'status': 'PROPOSAL_ONLY_ROOT_DECISION_REQUIRED',
            'provenanceOriginalDeclaredURL': c.URL,
            'originalRecipeSHA512': c.EXPECTED_SHA512,
            'newDistinctOperationMaximumGETs': 1,
            'newFiniteRequestBudgetSeconds': 120,
            'redirects': 0, 'retries': 0, 'targetFallbackAllowed': False,
            'targetReserializationOrNormalizationAllowed': False,
            'expirySignatureVerified': False,
            'oldClosedOperationDeadlineNotExtended': True,
            'initialRequestWouldNotBeReplayed': True,
            'savedTrace': dict(self.identities['trace']),
            'exactLocationBytes': field['bytes'], 'exactLocationSHA256': field['sha256'],
            'exactTargetField': '/privateLocationValue', 'exactPrivateLocation': self.target,
            'savedEarliestDeclaredExpiryUTC':
                datetime.datetime.fromtimestamp(self.expiry, datetime.timezone.utc).isoformat()}
        self.persist('proposal')

    def persist(self, role):
        raw = payload(self.records[role])
        path = self.root / (role + '.json')
        path.write_bytes(raw)
        self.identities[role] = dict(identity(raw), path=str(path))

    def persist_with_dependent_identities(self, role):
        """Update fixture hashes only, so semantic mutations reach their guards."""
        self.persist(role)
        if role == 'trace':
            trace_id = {k: self.identities['trace'][k] for k in ('bytes', 'sha256')}
            self.records['receipt']['locationEvidenceIdentity'] = dict(trace_id,
                logicalName='location-evidence.private.json', privateOnly=True)
            self.persist('receipt')
            self.records['closeout']['privateLocationIdentity'] = trace_id
            self.records['proposal']['savedTrace'] = dict(self.identities['trace'])
            self.persist('proposal')
        if role in ('trace', 'receipt'):
            self.records['closeout']['receiptIdentity'] = {
                k: self.identities['receipt'][k] for k in ('bytes', 'sha256')}
            self.persist('closeout')

    @contextmanager
    def active(self, now=FIXTURE_NOW):
        c = COLLECTOR
        # Only fixture-specific immutable input bindings and clock are substituted.
        # No source text, validator predicate, or runtime cap is weakened.
        rest = self.target[len(c.SAVED_TARGET_PREFIX):]
        substitutions = {
            'SAVED_BINDING_RECORDS': self.identities,
            'SAVED_TARGET_BYTES': len(self.target.encode('utf-8')),
            'SAVED_TARGET_SHA256': hashlib.sha256(self.target.encode('utf-8')).hexdigest(),
            'SAVED_REQUEST_PATH_BYTES': len(rest.encode('utf-8')),
            'SAVED_REQUEST_PATH_SHA256': hashlib.sha256(rest.encode('utf-8')).hexdigest()}
        with ExitStack() as stack:
            for name, value in substitutions.items():
                stack.enter_context(mock.patch.object(c, name, value))
            stack.enter_context(mock.patch.object(c.time, 'time', return_value=now))
            yield


class FakeResponse:
    status = 302
    reason = 'Found'
    def __init__(self):
        self.reads = []
    def getheaders(self):
        return [('Content-Length', '6')]
    def read(self, amount):
        self.reads.append(amount)
        return b'prefix'


class FakeConnection:
    def __init__(self, response):
        self.response = response
        self.calls = []
        self.closed = False
        self.responses = 0
    def request(self, *args, **kwargs):
        self.calls.append((args, kwargs))
    def getresponse(self):
        self.responses += 1
        return self.response
    def close(self):
        self.closed = True


@contextmanager
def controlled_collect(root, fixture, wall_values):
    c = COLLECTOR
    response = FakeResponse()
    connection = FakeConnection(response)
    construction = []
    timers = []
    output = Path(root) / 'output'
    def new_connection(*args, **kwargs):
        construction.append((args, kwargs))
        return connection
    def timer(*args):
        timers.append(args)
        return (0.0, 0.0)
    receipt = {
        'startedUTC': 'SYNTHETIC_FIXTURE',
        'controllerCommit': '0' * 40, 'requestCount': 0,
        'sourceCustodyQualified': False, 'url': c.URL}
    with fixture.active(), ExitStack() as stack:
        stack.enter_context(mock.patch.object(c, 'OUTPUT', output))
        stack.enter_context(mock.patch.object(c, 'authenticate_references',
            return_value={'controlledFixtureOnly': True}))
        stack.enter_context(mock.patch.object(c.os, 'statvfs',
            return_value=types.SimpleNamespace(f_bavail=1000000, f_frsize=4096)))
        stack.enter_context(mock.patch.object(c.time, 'time', side_effect=wall_values))
        stack.enter_context(mock.patch.object(c.time, 'monotonic', return_value=500.0))
        stack.enter_context(mock.patch.object(c, 'utc', return_value='SYNTHETIC_FIXTURE'))
        stack.enter_context(mock.patch.object(c.ssl, 'create_default_context', return_value=object()))
        stack.enter_context(mock.patch.object(c.http.client, 'HTTPSConnection', side_effect=new_connection))
        stack.enter_context(mock.patch.object(c.signal, 'setitimer', side_effect=timer))
        stack.enter_context(mock.patch.object(c, 'digest_file',
            side_effect=AssertionError('No digest should run for this controlled302')))
        stack.enter_context(mock.patch.object(c, 'inspect_archive',
            side_effect=AssertionError('No archive inspector should run for this controlled302')))
        yield receipt, output, connection, construction, response, timers


class SavedTargetBindingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='hanlin-openssl-saved-target-controls-')
        self.root = Path(self.temp.name).resolve()
        self.fixture = BindingFixture(self.root)
        self.stack = ExitStack()
        # Network tripwires cover both hostname resolution and socket creation.
        for name in ('getaddrinfo', 'create_connection', 'socket'):
            self.stack.enter_context(mock.patch.object(socket, name,
                side_effect=AssertionError('Network prohibited in saved-target controls')))

    def tearDown(self):
        self.stack.close()
        self.temp.cleanup()

    def test_01_exact_chain_preserves_opaque_path_query_and_safe_identity(self):
        with self.fixture.active():
            target = COLLECTOR.qualify_saved_target()
        self.assertEqual(target['url'], FIXTURE_TARGET)
        self.assertEqual(target['requestPath'], FIXTURE_PATH)
        self.assertIn('%2f', target['requestPath'])
        self.assertIn('&key=one&key=two', target['requestPath'])
        safe = target['safeIdentity']
        self.assertEqual(safe['completeTargetUTF8Bytes'], len(FIXTURE_TARGET.encode()))
        self.assertEqual(safe['completeTargetSHA256'], hashlib.sha256(FIXTURE_TARGET.encode()).hexdigest())
        self.assertFalse(safe['timeClaimsCryptographicallyVerified'])
        self.assertFalse(safe['remotePresentValidityEstablished'])
        self.assertEqual((safe['redirects'], safe['retries'], safe['fallbacks']), (0, 0, 0))
        rendered = json.dumps(safe)
        self.assertNotIn('LOCAL_ONLY', rendered)
        self.assertNotIn('declaredExpiryEpoch', rendered)
        self.assertNotIn('savedEarliestDeclaredExpiryUTC', rendered)
        self.assertFalse(self.fixture.records['proposal']['actualAuthorization'])

    def test_02_every_private_record_requires_exact_bytes_and_digest(self):
        for role in ('proposal', 'trace', 'receipt', 'closeout'):
            for change in ('append', 'same_length'):
                with self.subTest(role=role, change=change):
                    path = Path(self.fixture.identities[role]['path'])
                    raw = path.read_bytes()
                    changed = raw + b'x' if change == 'append' else b' ' + raw[1:]
                    path.write_bytes(changed)
                    try:
                        with self.fixture.active(), self.assertRaises(COLLECTOR.Refusal):
                            COLLECTOR.qualify_saved_target()
                    finally:
                        path.write_bytes(raw)

    def test_03_file_type_missing_read_failure_and_cancellation_are_not_accepted(self):
        path = Path(self.fixture.identities['trace']['path'])
        raw = path.read_bytes()
        path.unlink()
        with self.fixture.active(), self.assertRaises(FileNotFoundError):
            COLLECTOR.qualify_saved_target()
        path.mkdir()
        with self.fixture.active(), self.assertRaises(COLLECTOR.Refusal):
            COLLECTOR.qualify_saved_target()
        path.rmdir()
        other = self.root / 'other-owned-file.json'
        other.write_bytes(raw)
        path.symlink_to(other)
        with self.fixture.active(), self.assertRaises(COLLECTOR.Refusal):
            COLLECTOR.qualify_saved_target()
        path.unlink()
        path.write_bytes(raw)
        original_open = Path.open
        for error in (OSError('fixture read failure'), COLLECTOR.Refusal('fixture cancellation')):
            def failing_open(p, *args, **kwargs):
                if p == path:
                    raise error
                return original_open(p, *args, **kwargs)
            with self.subTest(error=type(error).__name__):
                with self.fixture.active(), mock.patch.object(Path, 'open', failing_open):
                    with self.assertRaises(type(error)) as caught:
                        COLLECTOR.qualify_saved_target()
                self.assertIs(caught.exception, error)

    def test_04_hash_bound_records_must_still_form_the_exact_closed_chain(self):
        scenarios = [
            ('proposal', 'actualAuthorization', True),
            ('proposal', 'originalRecipeSHA512', '0' * 128),
            ('proposal', 'newDistinctOperationMaximumGETs', 2),
            ('trace', 'locationFieldCount', 2),
            ('trace', 'completeValueRetained', False),
            ('receipt', 'controllerCommit', '1' * 40),
            ('receipt', 'sourceCustodyQualified', True),
            ('closeout', 'originalLeaderExited', False),
            ('closeout', 'newCustodyRows', 1),
            ('closeout', 'receiptIdentity', {'bytes': 1, 'sha256': '0' * 64})]
        for role, key, bad in scenarios:
            with self.subTest(role=role, key=key):
                self.fixture.rebuild()
                self.fixture.records[role][key] = bad
                self.fixture.persist_with_dependent_identities(role)
                with self.fixture.active(), self.assertRaises(COLLECTOR.Refusal):
                    COLLECTOR.qualify_saved_target()

    def test_05_exact_fixed_authority_and_byte_identity_reject_alternatives(self):
        alternatives = [
            FIXTURE_TARGET.replace('https://', 'http://', 1),
            FIXTURE_TARGET.replace('.com/', '.com.evil.invalid/', 1),
            FIXTURE_TARGET.replace('.com/', '.com:443/', 1),
            FIXTURE_TARGET.replace('https://', 'https://user@', 1),
            FIXTURE_TARGET + '#fragment',
            FIXTURE_TARGET + '\r\n',
            FIXTURE_TARGET.replace('LOCAL_ONLY', 'LOCAL ONLY'),
            FIXTURE_TARGET.replace('LOCAL_ONLY', '\u00e9')]
        for bad in alternatives:
            with self.subTest(kind=alternatives.index(bad)):
                fixture = BindingFixture(self.root, target=bad)
                with fixture.active(), self.assertRaises(COLLECTOR.Refusal):
                    COLLECTOR.qualify_saved_target()
        self.fixture = BindingFixture(self.root)
        # Change matching trace/proposal strings while keeping the expected
        # complete value digest fixed: normalization or replacement is refused.
        self.fixture.records['trace']['privateLocationValue'] = FIXTURE_TARGET.replace('%2f', '%2F')
        self.fixture.records['proposal']['exactPrivateLocation'] = self.fixture.records['trace']['privateLocationValue']
        self.fixture.persist_with_dependent_identities('trace')
        with self.fixture.active(), self.assertRaises(COLLECTOR.Refusal):
            COLLECTOR.qualify_saved_target()

    def test_06_declared_expiry_window_is_strict_and_not_remote_validity(self):
        for remaining, succeeds in [(121, True), (120, False), (119, False), (0, False), (-1, False)]:
            fixture = BindingFixture(self.root, expiry=FIXTURE_NOW + remaining)
            with self.subTest(remaining=remaining), fixture.active():
                if succeeds:
                    result = COLLECTOR.qualify_saved_target()
                    self.assertFalse(result['safeIdentity']['remotePresentValidityEstablished'])
                else:
                    with self.assertRaises(COLLECTOR.Refusal):
                        COLLECTOR.qualify_saved_target()
        self.fixture = BindingFixture(self.root)
        for now in (float('nan'), float('inf'), -1):
            with self.subTest(clock=str(now)), self.fixture.active(now=now):
                with self.assertRaises(COLLECTOR.Refusal):
                    COLLECTOR.qualify_saved_target()
        for timestamp in ('not-a-timestamp', '2030-03-17T17:46:40',
                          '2030-03-17T17:46:40+01:00'):
            self.fixture.records['proposal']['savedEarliestDeclaredExpiryUTC'] = timestamp
            self.fixture.persist('proposal')
            with self.subTest(timestamp=timestamp), self.fixture.active():
                with self.assertRaises(COLLECTOR.Refusal):
                    COLLECTOR.qualify_saved_target()

    def test_07_expiry_stops_before_allocation_and_is_rechecked_before_request(self):
        c = COLLECTOR
        self.fixture = BindingFixture(self.root, expiry=FIXTURE_NOW + 120)
        class NoOutputAccess:
            def __getattr__(self, name):
                raise AssertionError('Expired target reached output admission: ' + name)
        with self.fixture.active(), mock.patch.object(c, 'OUTPUT', NoOutputAccess()), \
                mock.patch.object(c, 'authenticate_references', return_value={'fixture': True}), \
                mock.patch.object(c.http.client, 'HTTPSConnection',
                    side_effect=AssertionError('Expired target reached connection construction')):
            with self.assertRaises(c.Refusal):
                c.collect({}, {}, {'requestCount': 0}, 9000)
        self.fixture = BindingFixture(self.root, expiry=FIXTURE_NOW + 121)
        with controlled_collect(self.root, self.fixture, [FIXTURE_NOW, FIXTURE_NOW + 1]) as observed:
            receipt, output, connection, constructions, response, timers = observed
            with self.assertRaises(c.Refusal):
                c.collect({}, {}, receipt, 9000)
            self.assertEqual(receipt['requestCount'], 0)
            self.assertEqual(connection.calls, [])
            self.assertEqual(connection.responses, 0)
            self.assertEqual(response.reads, [])
            self.assertTrue(connection.closed)
            self.assertEqual(timers[-1][1], 8500.0)
            self.assertFalse((output / 'response-body.bin').exists())

    def test_08_original_collect_uses_one_saved_target_get_and_never_follows(self):
        c = COLLECTOR
        with controlled_collect(self.root, self.fixture, [FIXTURE_NOW, FIXTURE_NOW]) as observed:
            receipt, output, connection, constructions, response, timers = observed
            with self.assertRaisesRegex(c.Refusal, 'HTTP status refused without retry: 302'):
                c.collect({}, {}, receipt, 9000)
            self.assertEqual(len(constructions), 1)
            self.assertEqual(constructions[0][0], ('release-assets.githubusercontent.com',))
            self.assertEqual(constructions[0][1]['timeout'], 120)
            self.assertEqual(len(connection.calls), 1)
            args, kwargs = connection.calls[0]
            self.assertEqual(args, ('GET', FIXTURE_PATH))
            self.assertEqual(kwargs['headers']['Accept-Encoding'], 'identity')
            self.assertEqual(kwargs['headers']['Connection'], 'close')
            self.assertNotIn('Authorization', kwargs['headers'])
            self.assertEqual(connection.responses, 1)
            self.assertEqual(response.reads, [65536])
            self.assertTrue(connection.closed)
            self.assertEqual(receipt['requestCount'], 1)
            self.assertEqual(receipt['http']['redirectsFollowed'], 0)
            self.assertFalse(receipt['sourceCustodyQualified'])
            self.assertEqual((output / 'response-body.bin').read_bytes(), b'prefix')
            marker = json.loads((output / 'one-request-marker.json').read_bytes())
            self.assertEqual(marker['url'], c.URL)
            self.assertEqual(marker['originalRecipeURL'], c.URL)
            self.assertEqual(marker['actualRequestURL'], FIXTURE_TARGET)
            self.assertNotIn('LOCAL_ONLY', json.dumps(receipt))
            self.assertNotIn('savedEarliestDeclaredExpiryUTC', json.dumps(receipt))
            self.assertNotIn('declaredExpiryEpoch', json.dumps(receipt))
            self.assertEqual(timers[-1][1], 8500.0)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--run-controlled-fixtures', action='store_true', required=True)
    parser.add_argument('--collector', required=True)
    args = parser.parse_args()
    path = Path(args.collector)
    raw = path.read_bytes()
    if len(raw) != EXPECTED_COLLECTOR_BYTES or hashlib.sha256(raw).hexdigest() != EXPECTED_COLLECTOR_SHA256:
        raise SystemExit('Exact reviewed collector identity required; no import performed')
    global COLLECTOR
    spec = importlib.util.spec_from_file_location('hanlin_fixed_saved_target_fixture', path)
    if spec is None or spec.loader is None:
        raise SystemExit('Collector module spec unavailable')
    COLLECTOR = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(COLLECTOR)
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(SavedTargetBindingTests)
    outcome = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if outcome.wasSuccessful() else 1


if __name__ == '__main__':
    raise SystemExit(main())
