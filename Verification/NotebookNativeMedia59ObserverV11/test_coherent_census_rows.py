"""Focused public-API seam controls; no Apple process/runtime acceptance."""
import importlib.util
import json
import os
from pathlib import Path
import unittest
from unittest.mock import patch

import owned_rss_observer as observer
import test_owned_rss_observer as original

EPOCH = 1797011140.0
FIXTURE = Path(__file__).with_name("CoherentCensusRows") / "ACTUAL07-FAILURES.json"
CAPTURED = {row["pid"]: row for row in json.loads(FIXTURE.read_text())["failures"]}
METADATA = ("pid", "ppid", "pgid", "comm")


class CoherentRowsAPI:
    """Original API seam with actual captured scalar transitions and fresh metrics."""
    def __init__(self, changed=(), mutation=None):
        self.changed = set(changed)
        self.mutation = mutation
        self.target = 3509
        self.calls = []
        self.counts = {}
        self.census = {
            100: dict(pid=100, ppid=1, pgid=90, comm="original-runner"),
            200: dict(pid=200, ppid=100, pgid=200, comm="original-phase"),
            3500: dict(pid=3500, ppid=1, pgid=3500, comm="launchd_sim"),
            3520: dict(pid=3520, ppid=3515, pgid=3520, comm="live-child"),
            9000: dict(pid=9000, ppid=1, pgid=9000, comm="foreign-live"),
        }
        self.current = {pid: dict(row) for pid, row in self.census.items()}
        self.lifetimes = {
            100: (1000.0, "1000:000000", 10001),
            200: (1200.0, "1200:000000", 20001),
            3500: (1797011132.25, "1797011132:250000", 2200638000000),
            3520: (1797011132.4, "1797011132:400000", 2200638500000),
            9000: (1100.0, "1100:000000", 90001),
        }
        for pid, failure in CAPTURED.items():
            self.current[pid] = {key: failure["detail"][key] for key in METADATA}
            first = failure["census"] if pid in self.changed else self.current[pid]
            self.census[pid] = dict(first)
            detail = failure["detail"]
            self.lifetimes[pid] = (detail["birthEpoch"], detail["birthIdentity"],
                                   detail["resourceStartAbsoluteTime"])
        self.terminal = None
        if mutation == "closure-shrink":
            self.census[self.target].update(ppid=1, pgid=200)
            self.current[self.target].update(ppid=1, pgid=901)
        elif mutation in ("terminal-group", "terminal-group-leader"):
            self.current[self.target]["pgid"] = 9900
            terminal_pid = 9900 if mutation == "terminal-group-leader" else 9901
            self.terminal = dict(pid=terminal_pid, ppid=9800, pgid=9900,
                comm="foreign-terminal", state="Z",
                birthEpoch=1500.123456, birthIdentity="1500:123456",
                terminalEvidence="public-KERN_PROC_PID-SZOMB-SHORTBSDINFO-arg1-and-TASKINFO-zero-ESRCH")
            self.census[terminal_pid] = dict(self.terminal)
        elif mutation == "initial-parent":
            self.current[self.target]["ppid"] = 1
        elif mutation == "post-census-birth":
            self.lifetimes[self.target] = (EPOCH + 1, "1797011141:000000", 2200638339947)
        elif mutation == "launcher-name":
            self.current[self.target]["comm"] = "launchd_sim"

    def count(self, kind, pid):
        key = (kind, pid)
        self.counts[key] = self.counts.get(key, 0) + 1
        self.calls.append((kind, pid, self.counts[key]))
        return self.counts[key]

    def pids(self):
        self.calls.append(("pids",))
        return sorted(self.census)

    def short(self, pid):
        count = self.count("short", pid)
        if self.terminal and pid == self.terminal["pid"]:
            raise observer.ProcessDisappeared(pid, 13)
        row = dict(self.census[pid] if count == 1 else self.current[pid])
        if pid == self.target:
            if self.mutation == "initial-second-name" and count == 2:
                row["comm"] = "still-changing"
            elif self.mutation == "refreshed-short-group" and count == 3:
                row["pgid"] += 1
            elif self.mutation == "refreshed-short-pid" and count == 3:
                row["pid"] += 1
        return {key: row[key] for key in METADATA}

    def precise(self, pid):
        birth, identity, start = self.lifetimes[pid]
        return dict(self.current[pid], birthEpoch=birth, birthIdentity=identity)

    def bsd(self, pid):
        count = self.count("bsd", pid)
        row = self.precise(pid)
        if pid == self.target:
            if self.mutation == "before-birth" and count == 1:
                row.update(birthEpoch=row["birthEpoch"] + 0.001,
                           birthIdentity="1797011132:323055")
            elif self.mutation == "latest-birth" and count == 2:
                row.update(birthEpoch=row["birthEpoch"] + 0.001,
                           birthIdentity="1797011132:323055")
            elif self.mutation == "before-parent" and count == 1:
                row["ppid"] = 1
            elif self.mutation == "latest-name" and count == 2:
                row["comm"] = "still-changing"
            elif self.mutation == "precise-unreadable" and count == 1:
                raise observer.ObservationError("original public metadata denied")
        return row

    def detail(self, pid):
        count = self.count("detail", pid)
        row = self.precise(pid)
        row.update(rssBytes=pid * 10 + (7000 if count > 1 else 100),
                   physicalFootprintBytes=pid * 3 + (6000 if count > 1 else 50),
                   resourceStartAbsoluteTime=self.lifetimes[pid][2])
        if pid == self.target:
            if self.mutation == "current-resource-start" and count == 2:
                row["resourceStartAbsoluteTime"] += 1
            elif self.mutation == "missing-anchor-resource" and count == 1:
                del row["resourceStartAbsoluteTime"]
            elif self.mutation == "current-parent" and count == 2:
                row["ppid"] = 1
            elif self.mutation == "current-name" and count == 2:
                row["comm"] = "still-changing"
            elif self.mutation == "current-pid" and count == 2:
                row["pid"] += 1
            elif self.mutation == "current-birth" and count == 2:
                row.update(birthEpoch=row["birthEpoch"] + 0.001,
                           birthIdentity="1797011132:323055")
            elif self.mutation == "resource-unreadable" and count == 2:
                raise observer.ObservationError("original physical footprint denied")
        return row

    def arguments(self, pid):
        self.calls.append(("arguments", pid))
        if pid != 3500:
            raise AssertionError("no new or foreign launcher authority")
        return original.launcher(original.DEVICE)

    def terminal_graph_metadata(self, pid, snapshot_epoch):
        self.count("terminal", pid)
        if not self.terminal or pid != self.terminal["pid"]:
            raise AssertionError("unexpected terminal read")
        return dict(self.terminal)


class CoherentCensusRowsTests(unittest.TestCase):
    def request(self):
        return dict(mode="snapshot", ownerPID=100, deviceUUID=original.DEVICE,
                    deviceRoot=original.ROOT, minimumBirth=1797011130.0,
                    phases=[dict(name="bootstatus", pid=200, pgid=200,
                                 startedEpoch=1200.2, digest="original-phase", terminal=False)],
                    rememberedPIDs=[], rememberedProcesses=[])

    def collect(self, api, module=observer):
        with patch.object(module.time, "time", return_value=EPOCH):
            return module.collect_public_snapshot(self.request(), api)

    def test_captured_transitions_refresh_once_keep_live_descendants_and_fresh_metrics(self):
        spec = importlib.util.spec_from_file_location(
            "original_native07_coherence", os.environ["BASELINE_OBSERVER_PATH"])
        baseline = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(baseline)
        results = []
        for changed in [(3515,), (3509,), (3510,), (3509, 3510, 3515)]:
            with self.subTest(changed=changed):
                if len(changed) == 1:
                    old = CoherentRowsAPI(changed)
                    with self.assertRaisesRegex(baseline.MetadataTransition, "identity changed") as caught:
                        self.collect(old, baseline)
                    failure = baseline.public_metadata_failure_from_error(caught.exception)
                    self.assertEqual(failure["census"], CAPTURED[changed[0]]["census"])
                    self.assertEqual(failure["detail"], CAPTURED[changed[0]]["detail"])
                    self.assertIsNone(failure["latest"])
                api = CoherentRowsAPI(changed)
                sample = self.collect(api)
                expected = {100, 200, 3500, 3509, 3510, 3515, 3520}
                self.assertEqual(set(sample["detailedPIDs"]), expected)
                self.assertEqual(set(sample["rows"]), expected | {9000})
                self.assertEqual({r["pid"] for r in sample["coherentCensusRefreshes"]}, set(changed))
                self.assertEqual(sum(call[0] == "pids" for call in api.calls), 1)
                self.assertNotIn(("detail", 9000), api.counts)
                for pid in changed:
                    self.assertEqual(api.counts[("detail", pid)], 2)
                    calls = [call[0] for call in api.calls if len(call) > 1 and call[1] == pid]
                    self.assertEqual(calls, ["short", "detail", "short", "bsd", "detail", "short", "bsd"])
                    self.assertEqual(sample["rows"][pid]["rssBytes"], pid * 10 + 7000)
                    self.assertEqual(sample["rows"][pid]["physicalFootprintBytes"], pid * 3 + 6000)
                    self.assertEqual(sample["rows"][pid]["birthIdentity"], CAPTURED[pid]["detail"]["birthIdentity"])
                    self.assertEqual(sample["rows"][pid]["resourceStartAbsoluteTime"],
                                     CAPTURED[pid]["detail"]["resourceStartAbsoluteTime"])
                scope = observer.OwnedScope(100, 1000.0, original.DEVICE, original.ROOT)
                owned = scope.select(sample["rows"], sample["births"], sample["arguments"],
                                     self.request()["phases"], True)
                self.assertEqual(set(owned["coveredPIDs"]), expected)
                self.assertIn(3520, owned["deviceTreePIDs"])
                self.assertEqual(owned["ownedPhysicalFootprintBytes"],
                                 sum(sample["rows"][pid]["physicalFootprintBytes"] for pid in expected))
                self.assertEqual(owned["ownedRSSBytes"],
                                 sum(sample["rows"][pid]["rssBytes"] for pid in expected))
                self.assertEqual(set(scope.previous), expected)
                self.assertEqual(sample["verifiedAbsentCensusPIDs"], [])
                results.append(dict(changed=changed, detailed=sample["detailedPIDs"],
                                    refreshes=sample["coherentCensusRefreshes"],
                                    footprint=owned["ownedPhysicalFootprintBytes"]))
        print("CAPTURED_COHERENT_ROWS " + json.dumps(results, sort_keys=True))

    def test_precision_current_metadata_and_unreadable_metrics_still_refuse(self):
        mutations = [
            "before-birth", "current-birth", "latest-birth", "current-resource-start",
            "missing-anchor-resource", "current-pid", "refreshed-short-pid",
            "initial-parent", "before-parent", "current-parent",
            "current-name", "latest-name", "initial-second-name",
            "refreshed-short-group", "post-census-birth", "launcher-name",
            "precise-unreadable", "resource-unreadable",
        ]
        results = []
        for mutation in mutations:
            with self.subTest(mutation=mutation):
                api = CoherentRowsAPI((3509,), mutation)
                with self.assertRaises(observer.ObservationError) as caught:
                    self.collect(api)
                self.assertLessEqual(api.counts.get(("detail", 3509), 0), 2)
                self.assertEqual(sum(call[0] == "pids" for call in api.calls), 1)
                results.append(dict(mutation=mutation, error=type(caught.exception).__name__))
        print("COHERENT_ROW_REFUSALS " + json.dumps(results, sort_keys=True))

    def test_required_closure_and_new_terminal_group_contacts_refuse(self):
        for mutation, message in [
            ("closure-shrink", "required ownership closure"),
            ("terminal-group", "retained terminal touches"),
            ("terminal-group-leader", "retained terminal touches"),
        ]:
            with self.subTest(mutation=mutation):
                api = CoherentRowsAPI((3509,), mutation)
                with self.assertRaisesRegex(observer.MetadataTransition, message):
                    self.collect(api)
                self.assertEqual(api.counts[("detail", 3509)], 2)
                if api.terminal:
                    self.assertEqual(api.counts[("terminal", api.terminal["pid"])], 2)
                    self.assertNotIn(("detail", api.terminal["pid"]), api.counts)

    def test_stable_rows_keep_original_single_detail_and_foreign_metadata_only(self):
        api = CoherentRowsAPI()
        sample = self.collect(api)
        self.assertEqual(sample["coherentCensusRefreshes"], [])
        self.assertEqual(sum(call[0] == "pids" for call in api.calls), 1)
        for pid in sample["detailedPIDs"]:
            self.assertEqual(api.counts[("detail", pid)], 1)
        self.assertNotIn(("detail", 9000), api.counts)
        self.assertEqual([call for call in api.calls if call[0] == "arguments"],
                         [("arguments", 3500)])
        self.assertIsNone(sample["rows"][9000]["rssBytes"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
