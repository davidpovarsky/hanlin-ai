import copy
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

import owned_rss_observer as observer
import test_owned_rss_observer as fixtures


class CompletePublicAPI(fixtures.FakePublicProc):
    def __init__(self, target=402, stage="short", scenario="absent", module=observer):
        source = fixtures.rows()
        births = {pid: 1000 + pid for pid in source}
        births[100], births[200] = 1000, 1200
        super().__init__(source, births, {
            400: fixtures.launcher(fixtures.DEVICE),
            500: fixtures.launcher(fixtures.OTHER)})
        self.target, self.stage, self.scenario, self.module = target, stage, scenario, module
        self.enumerations = 0
        self.short_failures = 0
        self.disappeared = False
        self.detail_done = set()
        self.terminal_reads = 0
        self.probes = []

    def pids(self):
        self.enumerations += 1
        present = (not self.disappeared or self.scenario == "enumerated"
                   or (self.scenario == "reappeared" and self.enumerations >= 3))
        self.probes.append(dict(kind="whole-census", targetPresent=present))
        return sorted(pid for pid in self.rows if pid != self.target or present)

    def short(self, pid):
        if pid == self.target and (self.stage == "short" or self.disappeared
                or (pid in self.detail_done and self.stage == "detail13")):
            if self.scenario == "readable" and (self.disappeared or self.short_failures):
                self.probes.append(dict(kind="short", state="READABLE_NEW_LIFETIME"))
                return dict(pid=pid, ppid=1, pgid=pid, comm="replacement")
            self.disappeared = True
            self.short_failures += 1
            self.probes.append(dict(kind="short", state="ZERO_ESRCH"))
            raise self.module.ProcessDisappeared(pid, 13)
        return super().short(pid)

    def bsd(self, pid):
        if pid == self.target and pid in self.detail_done and self.stage == "detail3":
            self.disappeared = True
            raise self.module.ProcessDisappeared(pid, 3)
        birth = self.births[pid]
        seconds = int(birth)
        micros = int(round((birth - seconds) * 1000000))
        return dict(self.short(pid), birthEpoch=birth,
                    birthIdentity="%s:%06d" % (seconds, micros))

    def detail(self, pid):
        if pid == self.target and self.stage == "detail2":
            self.disappeared = True
            raise self.module.ProcessDisappeared(pid, 2)
        self.detail_reads.append(pid)
        result = dict(self.bsd(pid), rssBytes=self.rows[pid]["rssBytes"],
                      physicalFootprintBytes=self.rows[pid]["rssBytes"] // 2,
                      resourceStartAbsoluteTime=100000 + pid)
        self.detail_done.add(pid)
        return result

    def terminal_graph_metadata(self, *args):
        self.terminal_reads += 1
        raise AssertionError("remembered-child absence must not call a terminal adapter")

    def terminal_census_metadata(self, *args):
        self.terminal_reads += 1
        raise AssertionError("remembered-child absence must not call an old-zombie adapter")


class RememberedChildAbsenceTests(unittest.TestCase):
    def setUp(self):
        self.phases = [dict(name="test-without-building", pid=200, pgid=200,
                            startedEpoch=1200.2, digest="phase-one", terminal=False)]
        api = CompletePublicAPI(stage="live")
        self.request = dict(mode="snapshot", ownerPID=100, deviceUUID=fixtures.DEVICE,
                            deviceRoot=fixtures.ROOT, minimumBirth=1200,
                            phases=copy.deepcopy(self.phases), rememberedPIDs=[])
        self.initial = observer.collect_public_snapshot(self.request, api)
        self.scope = observer.OwnedScope(100, 1000, fixtures.DEVICE, fixtures.ROOT)
        self.initial_owned = self.scope.select(
            self.initial["rows"], self.initial["births"], self.initial["arguments"],
            self.phases, True)
        self.request["rememberedPIDs"] = sorted(self.scope.previous)
        self.request["rememberedProcesses"] = [
            dict(pid=pid, birthEpoch=identity[0], comm=identity[1],
                 birthIdentity=identity[2][0], resourceStartAbsoluteTime=identity[2][1])
            for pid, identity in sorted(self.scope.previous.items())]

    def assert_complete_absence(self, api, snapshot):
        pid = api.target
        self.assertEqual(api.enumerations, 3)
        self.assertNotIn(pid, snapshot["rows"])
        self.assertNotIn(pid, snapshot["births"])
        self.assertNotIn(pid, snapshot["detailedPIDs"])
        self.assertEqual(snapshot["verifiedAbsentCensusPIDs"], [pid])
        self.assertEqual(api.terminal_reads, 0)
        proof, = snapshot["verifiedAbsentRememberedChildren"]
        previous = next(row for row in self.request["rememberedProcesses"] if row["pid"] == pid)
        self.assertEqual(proof["lastAcceptedIdentity"], previous)
        self.assertFalse(proof["currentMetricsIncluded"])
        self.assertFalse(proof["priorMetricsReused"])
        self.assertNotIn("physicalFootprintBytes", proof)
        self.assertNotIn("rssBytes", proof)
        scope = copy.deepcopy(self.scope)
        result = scope.select(snapshot["rows"], snapshot["births"], snapshot["arguments"],
                              self.phases, True)
        self.assertNotIn(pid, result["coveredPIDs"])
        self.assertNotIn(pid, scope.previous)
        self.assertEqual(result["observedPeakPhysicalFootprintBytes"],
                         self.initial_owned["observedPeakPhysicalFootprintBytes"])
        self.assertEqual(result["ownedPhysicalFootprintBytes"],
                         sum(snapshot["rows"][p]["physicalFootprintBytes"]
                             for p in result["coveredPIDs"]))
        self.assertEqual(set(result["coveredPIDs"]),
                         set(self.initial_owned["coveredPIDs"]) - {pid})

    def test_original_refusal_and_both_short_and_detail_absence_routes(self):
        spec = importlib.util.spec_from_file_location(
            "native59_before_owned_absence", os.environ["BASELINE_OBSERVER_PATH"])
        baseline = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(baseline)
        old_api = CompletePublicAPI(module=baseline)
        with self.assertRaises(baseline.ProcessDisappeared):
            baseline.collect_public_snapshot(self.request, old_api)
        self.assertEqual(old_api.enumerations, 1)
        evidence = {"baseline": {"state": "EXPECTED_STRICT_REFUSAL", "censuses": 1}}
        for stage in ("short", "detail2", "detail13", "detail3"):
            with self.subTest(stage=stage):
                api = CompletePublicAPI(stage=stage)
                snapshot = observer.collect_public_snapshot(self.request, api)
                self.assert_complete_absence(api, snapshot)
                evidence[stage] = {"proof": snapshot["verifiedAbsentRememberedChildren"][0],
                                   "publicProbes": api.probes}
        print("REMEMBERED_ABSENCE_CONTROL " + json.dumps(evidence, sort_keys=True))

    def test_real_child_reaped_during_detail_is_proved_absent_at_original_api_seam(self):
        child = subprocess.Popen(
            [sys.executable, "-c",
             "import sys; print('READY', flush=True); sys.stdin.readline()"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, start_new_session=True)
        try:
            self.assertEqual(child.stdout.readline().strip(), "READY")
            live = Path("/proc") / str(child.pid)
            self.assertTrue(live.exists())
            api = CompletePublicAPI(target=child.pid, stage="live")
            api.rows[child.pid] = dict(pid=child.pid, ppid=400, pgid=child.pid,
                                      comm="controlled-child", rssBytes=123456)
            api.births[child.pid] = 1700000000
            request = copy.deepcopy(self.request)
            prior = dict(pid=child.pid, comm="controlled-child", birthEpoch=1700000000,
                         birthIdentity="1700000000:000000", resourceStartAbsoluteTime=987654321)
            request["rememberedPIDs"].append(child.pid)
            request["rememberedProcesses"].append(prior)
            probes = []
            def pids():
                api.enumerations += 1
                present = live.exists()
                probes.append({"kind": "actual-proc-census", "present": present})
                return sorted(pid for pid in api.rows if pid != child.pid or present)
            original_short, original_detail = api.short, api.detail
            def short(pid):
                if pid == child.pid and not live.exists():
                    api.short_failures += 1
                    probes.append({"kind": "original-public-API-seam", "state": "ZERO_ESRCH"})
                    raise observer.ProcessDisappeared(pid, 13)
                return original_short(pid)
            def detail(pid):
                if pid == child.pid:
                    child.stdin.write("\n")
                    child.stdin.flush()
                    child.wait(timeout=2)
                    self.assertFalse(live.exists())
                    raise observer.ProcessDisappeared(pid, 2)
                return original_detail(pid)
            api.pids, api.short, api.detail = pids, short, detail
            snapshot = observer.collect_public_snapshot(request, api)
            self.assertEqual([row["present"] for row in probes if "present" in row],
                             [True, False, False])
            self.assertEqual(api.short_failures, 2)
            self.assertNotIn(child.pid, snapshot["rows"])
            self.assertEqual(snapshot["verifiedAbsentRememberedChildren"][0]["lastAcceptedIdentity"], prior)
            self.assertEqual(child.returncode, 0)
            print("REAL_CONTROLLED_CHILD " + json.dumps({
                "pid": child.pid, "returnCode": child.returncode, "reaped": True,
                "probes": probes, "nativeAppleClaim": False,
                "scope": "Linux child lifetime with original deterministic public-API seam"}))
        finally:
            if child.poll() is None:
                child.terminate()
                child.wait(timeout=2)
            if child.stdin: child.stdin.close()
            if child.stdout: child.stdout.close()

    def test_missing_duplicate_or_imprecise_history_does_not_unprotect_remembered_pid(self):
        for change in ("missing", "duplicate", "wrong-birth", "missing-start", "wrong-pid"):
            with self.subTest(change=change):
                request = copy.deepcopy(self.request)
                target = next(row for row in request["rememberedProcesses"] if row["pid"] == 402)
                if change == "missing":
                    request.pop("rememberedProcesses")
                elif change == "duplicate":
                    request["rememberedProcesses"].append(dict(target))
                elif change == "wrong-birth":
                    target["birthIdentity"] = "1403:000000"
                elif change == "missing-start":
                    target.pop("resourceStartAbsoluteTime")
                else:
                    target["pid"] = 999999
                api = CompletePublicAPI()
                with self.assertRaises(observer.ProcessDisappeared):
                    observer.collect_public_snapshot(request, api)
                self.assertEqual(api.enumerations, 1)

    def test_owner_phase_group_and_launcher_anchors_remain_protected(self):
        for target, as_phase_group in ((100, False), (200, False), (400, False), (402, True)):
            for stage in ("short", "detail2"):
                with self.subTest(target=target, stage=stage, phaseGroup=as_phase_group):
                    request = copy.deepcopy(self.request)
                    if as_phase_group:
                        request["phases"][0]["pgid"] = target
                    api = CompletePublicAPI(target=target, stage=stage)
                    with self.assertRaises(observer.ProcessDisappeared):
                        observer.collect_public_snapshot(request, api)
                    self.assertEqual(api.enumerations, 1)

    def test_enumerated_zombie_readable_and_reappeared_pid_still_refuse(self):
        for stage in ("short", "detail2"):
            for scenario in ("enumerated", "readable", "reappeared"):
                with self.subTest(stage=stage, scenario=scenario):
                    api = CompletePublicAPI(stage=stage, scenario=scenario)
                    with self.assertRaises(observer.MetadataTransition):
                        observer.collect_public_snapshot(self.request, api)
                    self.assertEqual(api.terminal_reads, 0)

    def test_all_current_parent_and_group_edges_block_both_absence_entrypoints(self):
        for stage in ("short", "detail2"):
            for edge in ("ppid", "pgid"):
                with self.subTest(stage=stage, edge=edge):
                    api = CompletePublicAPI(stage=stage)
                    api.rows[901] = dict(pid=901, ppid=1, pgid=901,
                                         comm="not-previously-owned", rssBytes=500000)
                    api.rows[901][edge] = 402
                    api.births[901] = 1901
                    with self.assertRaisesRegex(observer.MetadataTransition,
                                                "anchors a live parent/group edge"):
                        observer.collect_public_snapshot(self.request, api)

    def test_partial_permission_wrong_pid_and_flavor_never_become_absence(self):
        for kind in ("permission", "partial", "wrong-pid", "wrong-flavor"):
            with self.subTest(kind=kind):
                api = CompletePublicAPI(stage="live")
                original = api.detail
                def detail(pid):
                    if pid == 402:
                        if kind in ("permission", "partial"):
                            raise observer.ObservationError(kind)
                        raise observer.ProcessDisappeared(
                            403 if kind == "wrong-pid" else 402,
                            4 if kind == "wrong-flavor" else 2)
                    return original(pid)
                api.detail = detail
                with self.assertRaises(observer.ObservationError):
                    observer.collect_public_snapshot(self.request, api)
                self.assertEqual(api.enumerations, 1)

    def test_changed_captured_command_is_not_a_precise_exit_identity(self):
        api = CompletePublicAPI(stage="detail2")
        api.rows[402]["comm"] = "unproven-exec"
        with self.assertRaisesRegex(observer.MetadataTransition, "matching captured command"):
            observer.collect_public_snapshot(self.request, api)
        self.assertEqual(api.enumerations, 1)

    def test_original_tick_serializes_prior_identity_and_preserves_absence_proof(self):
        api = CompletePublicAPI(stage="detail2")
        request_capture = []
        original_phase = dict(name="resource-observer", pid=101, pgid=90,
                              startedEpoch=1101.2, digest="observer-phase", terminal=False)
        class Dispatch:
            def read(self, phase_dir):
                return original_phase
        def command(argv, **kwargs):
            request = json.loads(argv[-1])
            request_capture.append(request)
            result = observer.collect_public_snapshot(request, api)
            return json.dumps(dict(state="OK", value=result))
        with tempfile.TemporaryDirectory() as directory:
            with patch.object(observer, "read_phases", return_value=self.phases), \
                 patch.object(observer, "command", side_effect=command), \
                 patch.object(observer, "_WARM_SNAPSHOT_WORKER", None):
                snapshot, owned, retries = observer.snapshot_for_tick(
                    Path(directory), self.scope, 1200, time.monotonic() + 8, Dispatch())
        self.assertEqual(len(request_capture), 1)
        self.assertEqual(retries, 0)
        self.assertEqual(request_capture[0]["rememberedProcesses"], self.request["rememberedProcesses"])
        self.assertEqual(snapshot["verifiedAbsentRememberedChildren"][0]["lastAcceptedIdentity"],
                         next(row for row in self.request["rememberedProcesses"] if row["pid"] == 402))
        self.assertNotIn(402, owned["coveredPIDs"])
        self.assertEqual(snapshot["metadataTransitions"], [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
