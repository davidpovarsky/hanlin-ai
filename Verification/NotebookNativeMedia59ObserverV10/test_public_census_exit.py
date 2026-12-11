import ctypes
import errno
import os
from pathlib import Path
import subprocess
import sys
import time
import unittest
from unittest.mock import patch

import owned_rss_observer as observer
from test_owned_rss_observer import FakePublicProc, rows, DEVICE, ROOT, launcher


ACTUAL_EXIT_PROBES = []


class DisappearingCensus(FakePublicProc):
    def __init__(self, source_rows, births, arguments, disappearing=900):
        super().__init__(source_rows, births, arguments)
        self.disappearing = disappearing
        self.enumerations = 0
        self.short_failures = 0

    def pids(self):
        self.enumerations += 1
        return sorted(pid for pid in self.rows if self.enumerations == 1 or pid != self.disappearing)

    def short(self, pid):
        if pid == self.disappearing:
            self.short_failures += 1
            raise observer.ProcessDisappeared(pid, 13)
        return super().short(pid)


class PublicCensusExitTests(unittest.TestCase):
    def setUp(self):
        self.rows = rows()
        self.births = {pid: 1000 + pid for pid in self.rows}
        self.births[100] = 1000
        self.births[200] = 1200
        self.arguments = {400: launcher(DEVICE), 500: launcher(DEVICE.replace('11111111', '22222222', 1))}
        self.phases = [dict(name='test-without-building', pid=200, pgid=200,
                            startedEpoch=1200.2, digest='phase-one', terminal=False)]
        self.request = dict(mode='snapshot', ownerPID=100, deviceUUID=DEVICE, deviceRoot=ROOT,
                            minimumBirth=1200, phases=self.phases, rememberedPIDs=[])

    def api(self, disappearing=900):
        return DisappearingCensus(self.rows, self.births, self.arguments, disappearing)

    def test_exited_unknown_pid_requires_two_fresh_absences_and_second_esrch(self):
        api = self.api()
        value = observer.collect_public_snapshot(self.request, api)
        self.assertEqual(value['verifiedAbsentCensusPIDs'], [900])
        self.assertEqual(api.enumerations, 3)
        self.assertEqual(api.short_failures, 2)
        self.assertNotIn(900, value['rows'])
        self.assertEqual(value['detailedPIDs'], [100, 101, 200, 201, 202, 400, 401, 402])

    def test_real_child_exits_between_enumeration_and_short_metadata(self):
        child = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'], start_new_session=True)
        self.assertNotIn(child.pid, self.rows)
        live_path = Path('/proc') / str(child.pid)
        self.assertTrue(live_path.exists())
        api = self.api(disappearing=child.pid)
        api.rows[child.pid] = dict(pid=child.pid, ppid=os.getpid(), pgid=child.pid,
                                   rssBytes=123, comm='harmless-exit-race')
        enumerations = []
        original_short = api.short

        def pids():
            api.enumerations += 1
            live = live_path.exists()
            enumerations.append({'pid': child.pid, 'procEntryPresent': live})
            return sorted(pid for pid in api.rows if pid != child.pid or live)

        def short(pid):
            if pid == child.pid and child.poll() is None:
                child.terminate()
                child.wait(timeout=2)
            return original_short(pid)

        api.pids, api.short = pids, short
        try:
            value = observer.collect_public_snapshot(self.request, api)
            self.assertEqual(value['verifiedAbsentCensusPIDs'], [child.pid])
            self.assertEqual([row['procEntryPresent'] for row in enumerations], [True, False, False])
            self.assertFalse(live_path.exists())
            ACTUAL_EXIT_PROBES.append({'pid': child.pid, 'exitCode': child.returncode,
                'enumerations': enumerations, 'shortESRCHCount': api.short_failures,
                'verifiedAbsentCensusPIDs': value['verifiedAbsentCensusPIDs'],
                'kind': 'Actual harmless Linux child exit; synthetic surrounding libproc graph/API rows; not a Mac adapter or native result'})
        finally:
            if child.poll() is None:
                child.terminate()
            child.wait(timeout=2)

    def test_permission_refusal_never_becomes_absence_even_if_pid_not_listed_later(self):
        api = self.api()
        original = api.short
        def denied(pid):
            if pid == 900:
                raise observer.ObservationError('metadata access denied errno=EPERM')
            return original(pid)
        api.short = denied
        with self.assertRaisesRegex(observer.ObservationError, 'access denied'):
            observer.collect_public_snapshot(self.request, api)
        self.assertEqual(api.enumerations, 1)

    def test_public_info_types_only_zero_esrch_as_disappearance(self):
        class Value(ctypes.Structure):
            _fields_ = [('value', ctypes.c_int)]
        api = object.__new__(observer.PublicLibproc)
        api.C = ctypes
        class Lib:
            error = errno.ESRCH
            size = 0
            def proc_pidinfo(self, *args):
                ctypes.set_errno(self.error)
                return self.size
        api.lib = Lib()
        with self.assertRaises(observer.ProcessDisappeared) as caught:
            api.info(900, 13, Value)
        self.assertEqual((caught.exception.pid, caught.exception.flavor), (900, 13))
        for error, size in [(errno.EPERM, 0), (errno.ESRCH, 1), (0, 0)]:
            with self.subTest(errno=error, bytes=size):
                api.lib.error, api.lib.size = error, size
                with self.assertRaises(observer.ObservationError) as caught:
                    api.info(900, 13, Value)
                self.assertNotIsInstance(caught.exception, observer.ProcessDisappeared)

    def test_esrch_pid_still_enumerated_cannot_be_omitted(self):
        api = self.api()
        api.pids = lambda: sorted(api.rows)
        with self.assertRaisesRegex(observer.MetadataTransition, 'still publicly enumerated'):
            observer.collect_public_snapshot(self.request, api)

    def test_reappearance_between_confirmations_retries_instead_of_hiding_reuse(self):
        api = self.api()
        def pids():
            api.enumerations += 1
            return sorted(pid for pid in api.rows if api.enumerations != 2 or pid != 900)
        api.pids = pids
        with self.assertRaisesRegex(observer.MetadataTransition, 'reappeared'):
            observer.collect_public_snapshot(self.request, api)

    def test_new_readable_lifetime_during_second_probe_is_not_discarded(self):
        api = self.api()
        original = api.short
        def short(pid):
            if pid == 900 and api.short_failures:
                return dict(pid=900, ppid=1, pgid=990, comm='new-foreign-lifetime')
            return original(pid)
        api.short = short
        with self.assertRaisesRegex(observer.MetadataTransition, 'became readable'):
            observer.collect_public_snapshot(self.request, api)

    def test_owner_phase_and_remembered_disappearance_do_not_use_unknown_pid_exception(self):
        for pid in [100, 200, 402]:
            with self.subTest(pid=pid):
                request = dict(self.request, rememberedPIDs=[402])
                api = self.api(pid)
                with self.assertRaises(observer.ProcessDisappeared):
                    observer.collect_public_snapshot(request, api)
                self.assertEqual(api.enumerations, 1)

    def test_dangling_parent_or_group_blocks_exclusion_of_unseen_descendants(self):
        for key in ['ppid', 'pgid']:
            with self.subTest(edge=key):
                api = self.api()
                api.rows[901] = dict(pid=901, ppid=1, pgid=901, comm='unclassified-descendant', rssBytes=999)
                api.rows[901][key] = 900
                with self.assertRaisesRegex(observer.MetadataTransition, 'anchors a live parent/group edge'):
                    observer.collect_public_snapshot(self.request, api)

    def test_verified_foreign_exit_does_not_drop_retained_reparented_owned_descendant(self):
        api = self.api()
        api.rows[402]['ppid'] = 1
        api.rows[402]['pgid'] = 777
        request = dict(self.request, rememberedPIDs=[402])
        value = observer.collect_public_snapshot(request, api)
        scope = observer.OwnedScope(100, 1000, DEVICE, ROOT)
        scope.previous[402] = (self.births[402], self.rows[402]['comm'], None)
        owned = scope.select(value['rows'], value['births'], value['arguments'], self.phases, True)
        self.assertIn(402, owned['coveredPIDs'])
        self.assertIn(402, owned['trackedReparentedPIDs'])
        self.assertIn(402, api.detail_reads)
        self.assertEqual(owned['ownedPhysicalFootprintBytes'], sum(value['rows'][pid]['physicalFootprintBytes'] for pid in owned['coveredPIDs']))


if __name__ == '__main__':
    unittest.main(verbosity=2)
