#!/usr/bin/env python3
"""Unexecuted offline controls for the fixed live OpenSSL Location policy."""
import argparse
import base64
from contextlib import ExitStack, contextmanager
import copy
import datetime
import gzip
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import socket
import sys
import tarfile
import tempfile
import types
import unittest
from unittest import mock
from urllib.parse import quote

EXPECTED_COLLECTOR_BYTES = 61366
EXPECTED_COLLECTOR_SHA256 = '0c46cbce161d0b20f17ea178b562a8133712357a9ad803bea5f7d4991830753a'
COLLECTOR = None
FROZEN_MAIN_INPUTS = {}
ROOT = 'openssl-3.5.10'
FIXTURE_NOW = 1900000000
FIXTURE_TARGET = ''
ASSET_PATH = '/github-production-release-asset/123/owned-offline-fixture'
KEYS = ('sp', 'sv', 'sr', 'spr', 'se', 'rscd', 'rsct', 'skoid', 'sktid',
        'skt', 'ske', 'sks', 'skv', 'sig', 'jwt',
        'response-content-disposition', 'response-content-type')


def payload(value):
    return json.dumps(value, sort_keys=True, indent=2, allow_nan=False).encode() + b'\n'


def identity(raw):
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}


def b64url(raw):
    return base64.urlsafe_b64encode(raw).decode().rstrip('=')


def token(claims, header=None, signature=b'J' * 32, raw_payload=None):
    header = {'alg': 'HS256', 'typ': 'JWT'} if header is None else header
    hb = json.dumps(header, sort_keys=True, separators=(',', ':')).encode()
    cb = (json.dumps(claims, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()
          if raw_payload is None else raw_payload)
    return '.'.join([b64url(hb), b64url(cb), b64url(signature)])


def fixture_values(now=FIXTURE_NOW, changes=None, claim_changes=None,
                   jwt_header=None, jwt_signature=b'J' * 32, raw_payload=None):
    utc = lambda v: datetime.datetime.fromtimestamp(v, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
    claims = {'aud': 'release-assets.githubusercontent.com', 'iss': 'github.com',
              'key': 'fixture-key', 'path': 'owned-offline-fixture.invalid',
              'nbf': now, 'exp': now + 1800}
    if claim_changes:
        claims.update(claim_changes)
    values = {
        'sp': 'r', 'sv': '2020-01-01', 'sr': 'b', 'spr': 'https',
        'se': utc(now + 3544), 'rscd': 'attachment; filename=openssl-3.5.10.tar.gz',
        'rsct': 'application/octet-stream', 'skoid': 'owned-object-id',
        'sktid': 'owned-tenant-id', 'skt': utc(now - 60), 'ske': utc(now + 3544),
        'sks': 'b', 'skv': '2020-01-01',
        'sig': base64.b64encode(b'S' * 32).decode(),
        'jwt': token(claims, jwt_header, jwt_signature, raw_payload),
        'response-content-disposition': 'attachment; filename=openssl-3.5.10.tar.gz',
        'response-content-type': 'application/octet-stream'}
    if changes:
        values.update(changes)
    return values


def location_from_values(values, raw_changes=None, keys=KEYS, path=ASSET_PATH):
    raw = {key: quote(values[key], safe='') for key in KEYS}
    if raw_changes:
        raw.update(raw_changes)
    return ('https://release-assets.githubusercontent.com' + path + '?' +
            '&'.join(key + '=' + raw[key] for key in keys))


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


class LiveLocationControls(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='hanlin-openssl-live-location-controls-')
        self.root = Path(self.temp.name).resolve()
        self.collect_index = 0
        self.binding = BindingFixture(self.root,
            target=location_from_values(fixture_values()), expiry=FIXTURE_NOW + 1800)
        self.stack = ExitStack()
        for name in ('getaddrinfo', 'create_connection', 'socket'):
            self.stack.enter_context(mock.patch.object(socket, name,
                side_effect=AssertionError('Network prohibited in offline Location controls')))

    def tearDown(self):
        self.stack.close()
        self.temp.cleanup()

    @contextmanager
    def fixed_inputs(self, now=FIXTURE_NOW, monotonic=1000.0):
        c = COLLECTOR
        with self.binding.active(now=now), ExitStack() as stack:
            stack.enter_context(mock.patch.object(c, 'SAVED_ASSET_PATH_BYTES', len(ASSET_PATH.encode())))
            stack.enter_context(mock.patch.object(c, 'SAVED_ASSET_PATH_SHA256', hashlib.sha256(ASSET_PATH.encode()).hexdigest()))
            stack.enter_context(mock.patch.object(c.time, 'monotonic', return_value=monotonic))
            yield

    def qualify(self, values=None, location=None, now=FIXTURE_NOW, deadline=1120.0):
        c = COLLECTOR
        with self.fixed_inputs(now=now):
            baseline = c.load_live_policy_baseline()
            current = location_from_values(fixture_values() if values is None else values) if location is None else location
            return c.qualify_new_release_location(current, baseline, deadline)

    def run_collect(self, responses, expected_body=None, private_write_error=None,
                    write_delay=0.0, require_raw_before_second=False):
        c = COLLECTOR
        self.collect_index += 1
        output = self.root / ('output-' + str(self.collect_index))
        clock = FixtureClock()
        factory = FixtureHTTPS(responses, clock)
        body = fixture_archive() if expected_body is None else expected_body
        receipt = {'startedUTC': 'SYNTHETIC_OFFLINE_FIXTURE', 'controllerCommit': '0' * 40,
                   'requestCount': 0, 'sourceCustodyQualified': False, 'url': c.URL}
        timers = []
        original_write = c.write_json
        writes = []
        def write(path, value):
            if path.name == 'location-hop-0.private.json':
                if private_write_error is not None:
                    with path.open('xb') as stream:
                        stream.write(b'{"controlledPartial":')
                    raise private_write_error
                result = original_write(path, value)
                writes.append({'logicalName': path.name, 'identity': result})
                clock.advance(write_delay)
                return result
            return original_write(path, value)
        def connection(host, timeout, context):
            if require_raw_before_second and len(factory.connections) == 1:
                record = json.loads((output / 'location-hop-0.private.json').read_bytes())
                self.assertEqual(record['privateLocationValue'], responses[0].headers[0][1])
                self.assertEqual(record['responseStatus'], 302)
            return factory(host, timeout, context)
        error = None
        with self.fixed_inputs(), ExitStack() as stack:
            stack.enter_context(mock.patch.object(c, 'OUTPUT', output))
            stack.enter_context(mock.patch.object(c, 'authenticate_references',
                return_value={'controlledFixtureOnly': True}))
            stack.enter_context(mock.patch.object(c, 'EXPECTED_SHA512', hashlib.sha512(body).hexdigest()))
            self.binding.records['proposal']['originalRecipeSHA512'] = hashlib.sha512(body).hexdigest()
            self.binding.persist('proposal')
            stack.enter_context(mock.patch.object(c.time, 'monotonic', side_effect=clock))
            stack.enter_context(mock.patch.object(c.time, 'time',
                side_effect=lambda: FIXTURE_NOW + (clock.value - 1000.0)))
            stack.enter_context(mock.patch.object(c, 'utc', return_value='SYNTHETIC_OFFLINE_FIXTURE'))
            stack.enter_context(mock.patch.object(c.os, 'statvfs',
                return_value=types.SimpleNamespace(f_bavail=4000000, f_frsize=4096)))
            stack.enter_context(mock.patch.object(c.ssl, 'create_default_context', return_value=object()))
            stack.enter_context(mock.patch.object(c.http.client, 'HTTPSConnection', side_effect=connection))
            stack.enter_context(mock.patch.object(c.signal, 'setitimer',
                side_effect=lambda *args: timers.append(args) or (0.0, 0.0)))
            stack.enter_context(mock.patch.object(c, 'write_json', side_effect=write))
            try:
                c.collect({}, {}, receipt, 1570.0)
            except (c.Refusal, OSError, AssertionError) as exc:
                error = exc
        self.binding.rebuild()
        return {'receipt': receipt, 'error': error, 'output': output, 'factory': factory,
                'clock': clock, 'timers': timers, 'immediateWrites': writes}

    def test_01_closed_chain_supplies_fixed_identities_without_reviving_old_time_grant(self):
        c = COLLECTOR
        with self.fixed_inputs(now=FIXTURE_NOW + 100000):
            baseline = c.load_live_policy_baseline()
        self.assertEqual(baseline['rawPath'], ASSET_PATH)
        self.assertTrue(baseline['safeIdentity']['expiredSavedTargetWillNotBeRequested'])
        self.assertTrue(baseline['safeIdentity']['oldProposalIsNotNewAuthorization'])
        self.assertFalse(baseline['safeIdentity']['signatureVerified'])
        for role in ('proposal', 'trace', 'receipt', 'closeout'):
            path = Path(self.binding.identities[role]['path'])
            raw = path.read_bytes()
            path.write_bytes(raw + b'x')
            try:
                with self.subTest(role=role), self.fixed_inputs(), self.assertRaises(c.Refusal):
                    c.load_live_policy_baseline()
            finally:
                path.write_bytes(raw)

    def test_02_five_variable_roles_are_validated_and_original_new_bytes_preserved(self):
        values = fixture_values(FIXTURE_NOW + 10, changes={
            'sig': base64.b64encode(b'T' * 32).decode()}, jwt_signature=b'K' * 32)
        raw = location_from_values(values)
        raw = raw.replace('se=' + quote(values['se'], safe=''),
                          'se=' + quote(values['se'], safe='').replace('%3A', '%3a'))
        qualified = self.qualify(location=raw, now=FIXTURE_NOW + 10)
        self.assertEqual(qualified['requestPath'], raw[len('https://release-assets.githubusercontent.com'):])
        self.assertIn('%3a', qualified['requestPath'])
        safe = qualified['safeSummary']
        self.assertEqual(safe['queryVariableRoles'], ['se', 'skt', 'ske', 'sig', 'jwt'])
        self.assertFalse(safe['signatureCryptographicallyVerified'])
        self.assertFalse(safe['timeClaimsCryptographicallyVerified'])
        self.assertFalse(safe['remoteAcceptanceProven'])
        self.assertNotIn(values['jwt'], json.dumps(safe))
        self.assertNotIn(values['sig'], json.dumps(safe))
        self.assertNotIn('privateDeclaredTimes', json.dumps(safe))

    def test_03_authority_asset_path_schema_duplicates_blanks_and_escaping_fail_closed(self):
        c = COLLECTOR
        good = location_from_values(fixture_values())
        bad_values = [
            good.replace('https://', 'http://', 1),
            good.replace('https://', 'https://user@', 1),
            good.replace('.com/', '.com:443/', 1),
            good.replace('.com/', '.com.evil.invalid/', 1),
            good + '#fragment', good + '\r\n',
            good.replace(ASSET_PATH, ASSET_PATH + '/extra', 1),
            good.replace(ASSET_PATH, ASSET_PATH.replace('123', '124'), 1),
            good.replace('&sv=', '&sp=', 1),
            good.replace('sp=r', 'sp=', 1), good + '&extra=x',
            good.replace('&sig=', '&sig=%Q0', 1),
            good.replace('&sig=', '&sig=%0A', 1),
            good.replace('&sig=', '&sig=%FF', 1),
            location_from_values(fixture_values(), keys=tuple(reversed(KEYS)))]
        for index, bad in enumerate(bad_values):
            with self.subTest(index=index), self.assertRaises(c.Refusal):
                self.qualify(location=bad)

    def test_04_every_nonvariable_query_identity_and_fixed_representation_are_bound(self):
        c = COLLECTOR
        values = fixture_values()
        for key in KEYS:
            if key in ('se', 'skt', 'ske', 'sig', 'jwt'):
                continue
            changed = dict(values)
            changed[key] += 'x'
            with self.subTest(key=key), self.assertRaises(c.Refusal):
                self.qualify(values=changed)
        raw = location_from_values(values)
        changed_representation = raw.replace('rscd=attachment%3B', 'rscd=attachment%3b', 1)
        self.assertNotEqual(raw, changed_representation)
        with self.assertRaises(c.Refusal):
            self.qualify(location=changed_representation)

    def test_05_jwt_and_signature_shapes_and_fixed_claims_are_explicit(self):
        c = COLLECTOR
        bad_values = [
            fixture_values(jwt_header={'alg': 'none', 'typ': 'JWT'}),
            fixture_values(jwt_signature=b'x' * 31),
            fixture_values(claim_changes={'aud': 'other.invalid'}),
            fixture_values(claim_changes={'iss': 'other.invalid'}),
            fixture_values(claim_changes={'key': 'rotated-without-policy'}),
            fixture_values(claim_changes={'path': 'another-asset-container.invalid'}),
            fixture_values(claim_changes={'nbf': True}),
            fixture_values(claim_changes={'exp': float(FIXTURE_NOW + 1800)}),
            fixture_values(changes={'sig': base64.b64encode(b'x' * 31).decode()}),
            fixture_values(changes={'sig': '!' * 44}),
            fixture_values(changes={'jwt': 'a.b'}),
            fixture_values(changes={'jwt': 'e30=.e30.AAAA'})]
        valid_claims = {
            'aud': 'release-assets.githubusercontent.com', 'iss': 'github.com',
            'key': 'fixture-key', 'path': 'owned-offline-fixture.invalid',
            'nbf': FIXTURE_NOW, 'exp': FIXTURE_NOW + 1800}
        raw = json.dumps(valid_claims, separators=(',', ':')).encode()
        duplicate = raw[:-1] + b',"aud":"release-assets.githubusercontent.com"}'
        bad_values.append(fixture_values(raw_payload=duplicate))
        bad_values.append(fixture_values(raw_payload=raw.replace(str(FIXTURE_NOW).encode(), b'NaN', 1)))
        for index, values in enumerate(bad_values):
            with self.subTest(index=index), self.assertRaises(c.Refusal):
                self.qualify(values=values)

    def test_06_new_claims_must_cover_remaining_shared_budget_and_finite_intervals(self):
        c = COLLECTOR
        cases = [
            fixture_values(claim_changes={'exp': FIXTURE_NOW + 120}),
            fixture_values(claim_changes={'exp': FIXTURE_NOW + 119}),
            fixture_values(claim_changes={'nbf': FIXTURE_NOW + 1}),
            fixture_values(claim_changes={'exp': FIXTURE_NOW + 1801}),
            fixture_values(changes={'ske': datetime.datetime.fromtimestamp(
                FIXTURE_NOW + 3545, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}),
            fixture_values(changes={'se': datetime.datetime.fromtimestamp(
                FIXTURE_NOW + 1700, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}),
            fixture_values(changes={'se': '2030-03-17T17:46:40+00:00'}),
            fixture_values(changes={'skt': 'not-a-time'})]
        for index, values in enumerate(cases):
            with self.subTest(index=index), self.assertRaises(c.Refusal):
                self.qualify(values=values)
        for now in (float('nan'), float('inf'), FIXTURE_NOW - 1, FIXTURE_NOW + 1800):
            with self.subTest(clock=str(now)), self.assertRaises(c.Refusal):
                self.qualify(now=now)
        with self.assertRaises(c.Refusal):
            self.qualify(deadline=1000.0)

    def test_07_original_direct200_path_remains_one_request_with_real_fixture_inspection(self):
        c = COLLECTOR
        body = fixture_archive()
        response = FixtureResponse(200, [('Content-Length', str(len(body)))], body)
        out = self.run_collect([response], body)
        self.assertIsNone(out['error'])
        self.assertTrue(out['receipt']['sourceCustodyQualified'])
        self.assertTrue(out['receipt']['recipeArchiveSHA512Verified'])
        self.assertEqual(out['receipt']['requestCount'], 1)
        self.assertEqual(out['receipt']['redirectsFollowed'], 0)
        self.assertEqual(len(out['factory'].requests), 1)
        request = out['factory'].requests[0]
        self.assertEqual((request['host'], request['method'], request['path']),
                         ('github.com', 'GET', c.HTTP_PATH))
        self.assertTrue(all(x.closed for x in out['factory'].connections))
        marker = json.loads((out['output'] / 'one-request-marker.json').read_bytes())
        self.assertEqual(marker['url'], c.URL)
        self.assertEqual(marker['maximumRequests'], 2)
        self.assertEqual(out['immediateWrites'], [])

    def test_08_new302_value_is_persisted_before_exact_second_get_and_no_budget_reset(self):
        body = fixture_archive()
        location = location_from_values(fixture_values(FIXTURE_NOW + 10))
        first = FixtureResponse(302, [('Location', location)], b'UNREAD302', response_delay=10)
        final = FixtureResponse(200, [('Content-Length', str(len(body)))], body)
        out = self.run_collect([first, final], body, require_raw_before_second=True)
        self.assertIsNone(out['error'])
        self.assertEqual(first.read_calls, 0)
        self.assertEqual(len(out['factory'].requests), 2)
        self.assertEqual(out['factory'].requests[1]['host'], 'release-assets.githubusercontent.com')
        self.assertEqual(out['factory'].requests[1]['path'], location[len('https://release-assets.githubusercontent.com'):])
        self.assertLessEqual(out['factory'].requests[1]['timeout'], 110.0)
        self.assertEqual(out['receipt']['redirectsFollowed'], 1)
        self.assertTrue(out['receipt']['sourceCustodyQualified'])
        self.assertEqual(len(out['immediateWrites']), 1)
        immediate = json.loads((out['output'] / 'location-hop-0.private.json').read_bytes())
        self.assertEqual(immediate['privateLocationValue'], location)
        self.assertTrue(immediate['privateOnly'])
        self.assertNotIn(location, json.dumps(out['receipt']))
        self.assertNotIn('privateDeclaredTimes', json.dumps(out['receipt']))
        self.assertTrue(all(x.closed for x in out['factory'].connections))

    def test_09_missing_ambiguous_oversize_and_second_redirect_never_get_a_fallback(self):
        c = COLLECTOR
        good = location_from_values(fixture_values())
        variants = [[], [('Location', '')], [('Location', good), ('Location', good)],
                    [('Location', good + 'x' * 8192)]]
        for index, headers in enumerate(variants):
            with self.subTest(index=index):
                response = FixtureResponse(302, headers, b'UNREAD302')
                out = self.run_collect([response])
                self.assertIsInstance(out['error'], c.Refusal)
                self.assertEqual(len(out['factory'].requests), 1)
                self.assertEqual(response.read_calls, 0)
                self.assertFalse(out['receipt']['sourceCustodyQualified'])
                self.assertTrue(all(x.closed for x in out['factory'].connections))
        first = FixtureResponse(302, [('Location', good)], b'UNREAD-FIRST')
        second = FixtureResponse(302, [('Location', good)], b'UNREAD-SECOND')
        out = self.run_collect([first, second])
        self.assertIsInstance(out['error'], c.Refusal)
        self.assertEqual(len(out['factory'].requests), 2)
        self.assertEqual((first.read_calls, second.read_calls), (0, 0))
        self.assertFalse(out['receipt']['sourceCustodyQualified'])
        self.assertTrue(all(x.closed for x in out['factory'].connections))

    def test_10_shared_expiry_and_private_write_failure_or_cancellation_stop_before_follow(self):
        c = COLLECTOR
        good = location_from_values(fixture_values(FIXTURE_NOW + 119))
        late = FixtureResponse(302, [('Location', good)], response_delay=119)
        out = self.run_collect([late], write_delay=2)
        self.assertIsInstance(out['error'], c.Refusal)
        self.assertEqual(len(out['factory'].requests), 1)
        self.assertEqual(late.read_calls, 0)
        self.assertTrue(all(x.closed for x in out['factory'].connections))
        for error in (OSError('owned fixture write failure'), c.Refusal('fixture cancellation')):
            with self.subTest(error=type(error).__name__):
                first = FixtureResponse(302, [('Location', location_from_values(fixture_values()))])
                out = self.run_collect([first], private_write_error=error)
                self.assertIs(out['error'], error)
                self.assertEqual(len(out['factory'].requests), 1)
                self.assertEqual(out['immediateWrites'], [])
                self.assertTrue(all(x.closed for x in out['factory'].connections))
                self.assertFalse(out['receipt']['sourceCustodyQualified'])
                hop = out['receipt']['httpHopSummaries'][0]
                self.assertNotIn('locationEvidenceIdentity', hop)
                self.assertEqual(first.read_calls, 0)


    def run_main_entry(self, mutate=None):
        """Run original main admission over exact frozen input copies, without collect."""
        c = COLLECTOR
        self.collect_index += 1
        owned_repo = self.root / ('main-entry-' + str(self.collect_index))
        source_dir = owned_repo / c.PREFIX
        source_dir.mkdir(parents=True)
        files = {name: bytes(raw) for name, raw in FROZEN_MAIN_INPUTS.items()}
        if mutate is not None:
            mutate(files)
        for name, raw in files.items():
            (source_dir / name).write_bytes(raw)
        expected_commit = '0' * 40
        observed = {'gitCalls': [], 'collectCalls': [], 'timers': []}
        def frozen_git(*args):
            observed['gitCalls'].append(args)
            if args == ('rev-parse', 'HEAD'):
                return (expected_commit + '\n').encode()
            if args == ('status', '--porcelain'):
                return b''
            for name, raw in files.items():
                if args == ('cat-file', 'blob', expected_commit + ':' + c.PREFIX + '/' + name):
                    return raw
            raise AssertionError('Unexpected command in controlled main admission')
        def collect_boundary(plan, bindings, receipt, deadline):
            observed['collectCalls'].append({
                'plan': copy.deepcopy(plan), 'bindings': copy.deepcopy(bindings),
                'controllerSHA256': receipt['controllerSHA256'],
                'planSHA256': receipt['planSHA256'], 'deadline': deadline})
            receipt['status'] = 'CONTROLLED_MAIN_ADMISSION_ONLY'
        argv = [str(source_dir / 'collect_openssl_source.py'), '--execute-authorized-once',
                '--expected-commit', expected_commit, '--expected-plan-sha256',
                hashlib.sha256(files['plan.json']).hexdigest()]
        stdout = io.StringIO()
        with ExitStack() as stack:
            stack.enter_context(mock.patch.object(c, 'REPO', owned_repo))
            stack.enter_context(mock.patch.object(c, '__file__', str(source_dir / 'collect_openssl_source.py')))
            stack.enter_context(mock.patch.object(c, 'git', side_effect=frozen_git))
            stack.enter_context(mock.patch.object(c, 'collect', side_effect=collect_boundary))
            stack.enter_context(mock.patch.object(c, 'write_json',
                side_effect=AssertionError('Main-only fixture must not write actual output receipts')))
            stack.enter_context(mock.patch.object(c.time, 'monotonic', return_value=1000.0))
            stack.enter_context(mock.patch.object(c, 'utc', return_value='SYNTHETIC_OFFLINE_MAIN_ENTRY'))
            stack.enter_context(mock.patch.object(c.signal, 'signal', return_value=None))
            stack.enter_context(mock.patch.object(c.signal, 'setitimer',
                side_effect=lambda *args: observed['timers'].append(args) or (0.0, 0.0)))
            stack.enter_context(mock.patch.object(c.os, 'umask', return_value=0o077))
            stack.enter_context(mock.patch.object(c.sys, 'argv', argv))
            stack.enter_context(mock.patch.object(c.sys, 'stdout', stdout))
            observed['returnCode'] = c.main()
        observed['receipt'] = json.loads(stdout.getvalue())
        observed['files'] = files
        return observed

    def test_11_main_accepts_real_frozen_plan_and_policy_before_controlled_collect_boundary(self):
        c = COLLECTOR
        out = self.run_main_entry()
        self.assertEqual(out['returnCode'], 0)
        self.assertEqual(len(out['collectCalls']), 1)
        self.assertEqual(out['collectCalls'][0]['plan'], json.loads(FROZEN_MAIN_INPUTS['plan.json']))
        self.assertEqual(out['collectCalls'][0]['bindings'], json.loads(FROZEN_MAIN_INPUTS['reference-bindings.json']))
        self.assertEqual(out['collectCalls'][0]['controllerSHA256'], EXPECTED_COLLECTOR_SHA256)
        self.assertEqual(out['collectCalls'][0]['planSHA256'], hashlib.sha256(FROZEN_MAIN_INPUTS['plan.json']).hexdigest())
        self.assertEqual(out['collectCalls'][0]['deadline'], 1000.0 + c.WORK_SECONDS)
        self.assertEqual(out['receipt']['status'], 'CONTROLLED_MAIN_ADMISSION_ONLY')
        self.assertEqual(out['receipt']['requestCount'], 0)
        self.assertFalse(out['receipt']['sourceCustodyQualified'])
        self.assertNotIn('failure', out['receipt'])
        self.assertNotIn('outputCreatedByThisInvocation', out['receipt'])
        self.assertEqual(out['timers'][-1], (c.signal.ITIMER_REAL, 0))
        seen = [args[2] for args in out['gitCalls'] if args[:2] == ('cat-file', 'blob')]
        self.assertEqual(set(seen), {'0' * 40 + ':' + c.PREFIX + '/' + name for name in FROZEN_MAIN_INPUTS})

    def test_12_main_refuses_policy_hash_embedded_value_and_constant_mismatch_before_collect(self):
        c = COLLECTOR
        def embedded_value(files):
            plan = json.loads(files['plan.json'])
            plan['liveLocationPolicy']['maximumGETAttempts'] = 3
            files['plan.json'] = payload(plan)
        def policy_hash(files):
            policy = json.loads(files['live-location-policy.json'])
            policy['maximumGETAttempts'] = 3
            files['live-location-policy.json'] = payload(policy)
        def code_constant(files):
            policy = json.loads(files['live-location-policy.json'])
            policy['maximumGETAttempts'] = 3
            files['live-location-policy.json'] = payload(policy)
            plan = json.loads(files['plan.json'])
            plan['liveLocationPolicy'] = policy
            plan['liveLocationPolicySHA256'] = hashlib.sha256(files['live-location-policy.json']).hexdigest()
            files['plan.json'] = payload(plan)
        for mutate, message in [
                (embedded_value, 'embedded live Location policy differs'),
                (policy_hash, 'live Location policy SHA256 mismatch'),
                (code_constant, 'fixed live Location transport policy mismatch')]:
            with self.subTest(mutation=mutate.__name__):
                out = self.run_main_entry(mutate)
                self.assertEqual(out['returnCode'], 1)
                self.assertEqual(out['collectCalls'], [])
                self.assertEqual(out['receipt']['failure']['type'], c.Refusal.__name__)
                self.assertIn(message, out['receipt']['failure']['message'])
                self.assertEqual(out['receipt']['requestCount'], 0)
                self.assertFalse(out['receipt']['sourceCustodyQualified'])
                self.assertNotIn('outputCreatedByThisInvocation', out['receipt'])
                self.assertEqual(out['timers'][-1], (c.signal.ITIMER_REAL, 0))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--run-controlled-fixtures', action='store_true', required=True)
    parser.add_argument('--collector', required=True)
    parser.add_argument('--plan', required=True)
    parser.add_argument('--expected-plan-sha256', required=True)
    args = parser.parse_args()
    path = Path(args.collector).resolve()
    raw = path.read_bytes()
    if len(raw) != EXPECTED_COLLECTOR_BYTES or hashlib.sha256(raw).hexdigest() != EXPECTED_COLLECTOR_SHA256:
        raise SystemExit('Exact frozen collector required; no import performed')
    plan_path = Path(args.plan).resolve()
    if plan_path != path.parent / 'plan.json':
        raise SystemExit('Frozen plan must accompany the exact collector')
    expected_plan_hash = args.expected_plan_sha256
    if len(expected_plan_hash) != 64 or any(x not in '0123456789abcdef' for x in expected_plan_hash):
        raise SystemExit('Root-supplied exact frozen plan SHA256 required')
    with plan_path.open('rb') as stream:
        plan_raw = stream.read(256 * 1024 + 1)
    if len(plan_raw) > 256 * 1024 or hashlib.sha256(plan_raw).hexdigest() != expected_plan_hash:
        raise SystemExit('Exact frozen plan required; no import performed')
    frozen_plan = json.loads(plan_raw)
    if frozen_plan['collectorSHA256'] != EXPECTED_COLLECTOR_SHA256:
        raise SystemExit('Frozen plan collector binding mismatch')
    files = {'collect_openssl_source.py': raw, 'plan.json': plan_raw}
    for name, key in [('reference-bindings.json', 'referenceBindingsSHA256'),
                      ('live-location-policy.json', 'liveLocationPolicySHA256')]:
        with (path.parent / name).open('rb') as stream:
            value = stream.read(256 * 1024 + 1)
        if len(value) > 256 * 1024 or hashlib.sha256(value).hexdigest() != frozen_plan[key]:
            raise SystemExit('Frozen main-entry input mismatch: ' + name)
        files[name] = value
    global COLLECTOR, FROZEN_MAIN_INPUTS
    FROZEN_MAIN_INPUTS = files
    spec = importlib.util.spec_from_file_location('hanlin_openssl_live_location_controlled', path)
    if spec is None or spec.loader is None:
        raise SystemExit('Collector module spec unavailable')
    COLLECTOR = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(COLLECTOR)
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(LiveLocationControls)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    raise SystemExit(main())
