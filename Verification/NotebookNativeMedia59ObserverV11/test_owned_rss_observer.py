import unittest
from unittest.mock import patch
import hashlib
import json
from pathlib import Path
import tempfile
import struct
import sys

from owned_rss_observer import (GIB, ObservationError, OwnedScope, evaluate,
                                exact_launchers, parse_processes,
                                new_device_birth_floor, public_snapshot_request,
                                collect_public_snapshot, MetadataTransition, parse_public_argv)


DEVICE = "11111111-1111-4111-8111-111111111111"
OTHER = "22222222-2222-4222-8222-222222222222"
ROOT = "/Users/m1/Library/Developer/CoreSimulator/Devices"


def launcher(device):
    return "launchd_sim %s/%s/data/var/run/launchd_bootstrap.plist" % (ROOT, device)


def rows():
    return parse_processes("""
100 1 90 100 /bin/original-runner
101 100 90 20 /bin/resource-observer
200 100 200 200 /bin/mac-storage
201 200 200 300 /bin/xcodebuild
202 1 200 400 /bin/reparented-test-child
400 1 400 500 launchd_sim
401 400 401 600 /bin/SimulatorHost
402 401 402 700 /bin/WebContent
500 1 500 800 launchd_sim
501 500 501 900 /bin/ForeignApp
900 1 900 1000 /bin/foreign-compiler
""")


class FakePublicProc:
    def __init__(self, source_rows, births, arguments):
        self.rows = {pid: dict(row) for pid, row in source_rows.items()}
        self.births = dict(births)
        self.arguments_by_pid = dict(arguments)
        self.argv_reads = []
        self.detail_reads = []

    def pids(self):
        return sorted(self.rows)

    def short(self, pid):
        return {key: self.rows[pid][key] for key in ('pid', 'ppid', 'pgid', 'comm')}

    def bsd(self, pid):
        if pid not in self.births:
            raise ObservationError('birth is unavailable')
        return dict(self.short(pid), birthEpoch=self.births[pid], birthIdentity=str(self.births[pid]))

    def detail(self, pid):
        self.detail_reads.append(pid)
        return dict(self.bsd(pid), rssBytes=self.rows[pid]['rssBytes'],
                    physicalFootprintBytes=self.rows[pid]['rssBytes']//2)

    def arguments(self, pid):
        self.argv_reads.append(pid)
        return self.arguments_by_pid[pid]


class OwnedResourceTests(unittest.TestCase):
    def setUp(self):
        self.scope = OwnedScope(100, 1000, DEVICE, ROOT)
        self.rows = rows()
        self.births = {pid: 1000 + pid for pid in self.rows}
        self.births[100] = 1000
        self.births[200] = 1200
        self.arguments = {400: launcher(DEVICE), 500: launcher(OTHER)}
        self.phases = [dict(name="test-without-building", pid=200, pgid=200,
                            startedEpoch=1200.2, digest="phase-one", terminal=False)]

    def sample(self):
        return self.scope.select(self.rows, self.births, self.arguments,
                                 self.phases, True)

    def test_public_adapter_request_uses_same_bounded_child_without_ps(self):
        with patch('owned_rss_observer.command', return_value=json.dumps(
                dict(state='OK', value=dict(births={'100': 1000})))) as command:
            result = public_snapshot_request(dict(mode='births', pids=[100]))
        argv = command.call_args.args[0]
        self.assertEqual(argv[0], sys.executable)
        self.assertEqual(argv[2], '--public-libproc-snapshot')
        self.assertNotIn('/bin/ps', argv)
        self.assertEqual(result['births'], {100: 1000})

    def test_full_phase_group_and_device_tree_without_foreign_processes(self):
        sample = self.sample()
        self.assertEqual(sample["coveredPIDs"], [100, 101, 200, 201, 202, 400, 401, 402])
        self.assertEqual(sample["ownedRSSBytes"], (100 + 20 + 200 + 300 + 400 + 500 + 600 + 700) * 1024)
        self.assertEqual(sample["deviceTreePIDs"], [400, 401, 402])
        self.assertEqual(sample["activePhaseGroups"], [200])

    def test_reparented_device_child_stays_counted_and_pid_reuse_is_excluded(self):
        self.sample()
        self.rows[402]["ppid"] = 1
        self.assertIn(402, self.sample()["coveredPIDs"])
        self.births[402] += 200
        self.assertNotIn(402, self.sample()["coveredPIDs"])

    def test_ended_phase_does_not_acquire_a_reused_foreign_group(self):
        self.sample()
        for pid in [200, 201, 202]:
            self.rows.pop(pid)
            self.births.pop(pid)
        self.phases[0]["terminal"] = True
        self.sample()
        self.rows[200] = dict(pid=200, ppid=1, pgid=200, rssBytes=12 * GIB,
                              comm="/bin/foreign-compiler")
        self.births[200] = 5000
        sample = self.sample()
        self.assertNotIn(200, sample["coveredPIDs"])
        self.assertEqual(sample["activePhaseGroups"], [])

    def test_reparented_child_exec_with_same_birth_fails_closed(self):
        self.sample()
        self.rows[402]["ppid"] = 1
        self.rows[402]["pgid"] = 999
        self.rows[402]["comm"] = "/bin/replacement-binary"
        with self.assertRaisesRegex(ObservationError, "command changed with unchanged birth"):
            self.sample()

    def test_open_unattributed_phase_fails_instead_of_reporting_zero(self):
        for pid in [200, 201, 202]:
            self.rows.pop(pid)
            self.births.pop(pid)
        with self.assertRaisesRegex(ObservationError, "cannot be attributed"):
            self.sample()

    def test_terminal_marker_does_not_hide_unbound_live_group_members(self):
        self.phases[0]["terminal"] = True
        self.rows.pop(200)
        self.births.pop(200)
        with self.assertRaisesRegex(ObservationError, "unbound original phase group"):
            self.sample()

    def test_reused_leader_in_other_group_does_not_release_old_live_group(self):
        self.phases[0]["terminal"] = True
        self.rows[200]["ppid"] = 1
        self.rows[200]["pgid"] = 999
        self.births[200] = 5000
        with self.assertRaisesRegex(ObservationError, "unbound original phase group"):
            self.sample()

    def test_live_device_coverage_is_mandatory_after_boot(self):
        self.arguments = {500: launcher(OTHER)}
        with self.assertRaisesRegex(ObservationError, "not covered"):
            self.sample()

    def test_duplicate_launcher_and_owner_pid_reuse_fail_closed(self):
        with self.assertRaisesRegex(ObservationError, "ambiguous"):
            exact_launchers({400: launcher(DEVICE), 500: launcher(DEVICE)}, DEVICE, ROOT)
        self.births[100] = 9999
        with self.assertRaisesRegex(ObservationError, "runner identity"):
            self.sample()

    def test_rss_cap_and_remaining_headroom_use_occupied_own_rss_once(self):
        sample = {"ownedRSSBytes": 3 * GIB}
        machine = {"pressure": 1, "availableBytes": 5 * GIB}
        policy = evaluate(sample, machine, 4 * GIB, 2 * GIB, 2 * GIB, 1)
        self.assertEqual(policy["requiredAvailableBytes"], 5 * GIB)
        self.assertEqual(policy["violations"], [])
        machine["availableBytes"] -= 1
        self.assertEqual(evaluate(sample, machine, 4 * GIB, 2 * GIB, 2 * GIB, 1)["violations"],
                         ["available_margin_insufficient"])
        sample["ownedRSSBytes"] = 4 * GIB + 1
        self.assertIn("owned_rss_ceiling_exceeded",
                      evaluate(sample, machine, 4 * GIB, 2 * GIB, 2 * GIB, 1)["violations"])

    def test_invalid_minimal_process_census_is_not_accepted(self):
        for value in ["", "100 1 100 -1 /bin/a", "100 1 100 5 /bin/a\n100 1 100 6 /bin/b", "broken"]:
            with self.subTest(value=value), self.assertRaises(ObservationError):
                parse_processes(value)

    def public_request(self):
        return dict(mode='snapshot', ownerPID=100, deviceUUID=DEVICE, deviceRoot=ROOT,
                    minimumBirth=1200, phases=self.phases, rememberedPIDs=[])

    def fake_api(self):
        return FakePublicProc(self.rows, self.births, self.arguments)

    def test_old_foreign_launchers_never_have_arguments_requested(self):
        api = self.fake_api()
        api.births[500] = 500
        sample = collect_public_snapshot(self.public_request(), api)
        self.assertEqual(api.argv_reads, [400])
        self.assertEqual(exact_launchers(sample['arguments'], DEVICE, ROOT), [400])

    def test_unknown_launcher_birth_fails_before_any_argument_request(self):
        api = self.fake_api()
        api.births.pop(400)
        with self.assertRaisesRegex(ObservationError, 'birth is unavailable'):
            collect_public_snapshot(self.public_request(), api)
        self.assertEqual(api.argv_reads, [])

    def test_full_global_graph_but_details_only_for_prospective_owned_trees(self):
        api = self.fake_api()
        sample = collect_public_snapshot(self.public_request(), api)
        self.assertIn(900, sample['rows'], 'Foreign metadata is visible, never silently omitted')
        self.assertEqual(api.detail_reads, [100, 101, 200, 201, 202, 400, 401, 402])
        self.assertIsNone(sample['rows'][900]['rssBytes'])
        selected = self.scope.select(sample['rows'], sample['births'], sample['arguments'], self.phases, True)
        self.assertEqual(selected['coveredPIDs'], api.detail_reads)
        self.assertEqual(selected['ownedPhysicalFootprintBytes'], selected['ownedRSSBytes'] // 2)

    def test_remembered_reparented_child_keeps_resource_detail(self):
        api = self.fake_api()
        api.rows[402]['ppid'] = 1
        api.rows[402]['pgid'] = 777
        request = self.public_request()
        request['rememberedPIDs'] = [402]
        sample = collect_public_snapshot(request, api)
        self.assertIn(402, api.detail_reads)
        self.assertIsInstance(sample['rows'][402]['physicalFootprintBytes'], int)

    def test_identity_change_between_short_and_detailed_snapshots_retries_fail_closed(self):
        api = self.fake_api()
        original = api.detail
        def changed(pid):
            result = original(pid)
            if pid == 201:
                result['pgid'] = 999
            return result
        api.detail = changed
        with self.assertRaisesRegex(MetadataTransition, 'identity changed'):
            collect_public_snapshot(self.public_request(), api)

    def test_birth_change_after_short_confirmation_retries_fail_closed(self):
        api = self.fake_api()
        original = api.bsd
        reads = {}
        def changed(pid):
            result = original(pid)
            reads[pid] = reads.get(pid, 0) + 1
            if pid == 201 and reads[pid] > 1:
                result['birthIdentity'] = 'reused'
            return result
        api.bsd = changed
        with self.assertRaisesRegex(MetadataTransition, 'birth changed'):
            collect_public_snapshot(self.public_request(), api)

    def test_unreadable_live_metadata_never_disappears_from_global_graph(self):
        api = self.fake_api()
        original = api.short
        def denied(pid):
            if pid == 900:
                raise ObservationError('metadata access denied')
            return original(pid)
        api.short = denied
        with self.assertRaisesRegex(ObservationError, 'access denied'):
            collect_public_snapshot(self.public_request(), api)

    def test_public_argv_parser_stops_before_environment_and_keeps_exact_uuid(self):
        argv = ['launchd_sim', ROOT + '/' + DEVICE + '/data/var/run/launchd_bootstrap.plist']
        raw = struct.pack('=i', 2) + b'/original/launchd_sim\0\0' + b'\0'.join(x.encode() for x in argv) + b'\0PRIVATE_ENV=never-return\0'
        parsed = parse_public_argv(raw)
        self.assertNotIn('PRIVATE_ENV', parsed)
        self.assertEqual(exact_launchers({400: parsed}, DEVICE, ROOT), [400])
        with self.assertRaises(ObservationError):
            parse_public_argv(struct.pack('=i', 2) + b'no-terminator')

    def test_explicit_footprint_policy_preserves_separate_raw_rss_and_unknown_guard(self):
        owned = dict(ownedRSSBytes=19*GIB, ownedPhysicalFootprintBytes=2*GIB)
        machine = dict(pressure=1, availableBytes=10*GIB)
        policy = evaluate(owned, machine, 4*GIB, 4*GIB, 2*GIB, 1, 'physical-footprint')
        self.assertEqual(policy['violations'], [])
        self.assertEqual(policy['requiredAvailableBytes'], 8*GIB)
        self.assertIsNone(policy['ownRSSCeilingBytes'])
        self.assertEqual(policy['ownPhysicalFootprintCeilingBytes'], 4*GIB)
        self.assertIn('owned_rss_ceiling_exceeded', evaluate(owned, machine, 4*GIB, 4*GIB, 2*GIB, 1)['violations'])
        owned['ownedPhysicalFootprintBytes'] = None
        with self.assertRaisesRegex(ObservationError, 'incomplete coverage'):
            evaluate(owned, machine, 4*GIB, 4*GIB, 2*GIB, 1, 'physical-footprint')

    def test_birth_filter_requires_exact_original_new_device_receipt(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            owned = dict(createdByThisRun=True, uuid=DEVICE, name='Owned new device',
                         deviceType='original-type', runtime='original-runtime')
            result = dict(name='create-simulator', command=['/usr/bin/xcrun', 'simctl', 'create',
                          owned['name'], owned['deviceType'], owned['runtime']],
                          exitCode=0, timedOut=False, startedAt='1970-01-01T00:20:00.900000+00:00')
            raw = json.dumps(result).encode()
            (directory / 'RESULT-create-simulator.json').write_bytes(raw)
            owned['creationReceiptSHA256'] = hashlib.sha256(raw).hexdigest()
            (directory / 'PROCESS-create-simulator.json').write_text(json.dumps(dict(runnerPID=100, pid=200, processGroup=200)))
            (directory / 'create-simulator.log').write_text(DEVICE+'\n')
            (directory / 'OWNED-SIMULATOR.json').write_text(json.dumps(owned))
            self.assertEqual(new_device_birth_floor(directory, 100, DEVICE, 1000), 1200)
            for field, value in [('createdByThisRun', False), ('uuid', OTHER), ('creationReceiptSHA256', '0'*64)]:
                changed = dict(owned, **{field: value})
                (directory / 'OWNED-SIMULATOR.json').write_text(json.dumps(changed))
                with self.subTest(field=field), self.assertRaisesRegex(ObservationError, 'not bound'):
                    new_device_birth_floor(directory, 100, DEVICE, 1000)


if __name__ == "__main__":
    unittest.main(verbosity=2)

