import importlib.util
import json
import os
from pathlib import Path
import unittest
from unittest.mock import patch

import owned_rss_observer as candidate
import test_owned_rss_observer as fixtures


class CensusClock(fixtures.FakePublicProc):
    """Deterministic original API seam, not a claim about an actual Mac PID."""
    def __init__(self, scenario):
        rows = fixtures.rows()
        births = {pid: 1000 + pid for pid in rows}
        births[100] = 1000
        births[200] = 1200
        super().__init__(rows, births, {
            400: fixtures.launcher(fixtures.DEVICE),
            500: fixtures.launcher(fixtures.OTHER),
        })
        self.now = 10000.0
        self.scenario = scenario
        self.trace = []
        self.bsd_reads = {}
        self.replaced = False

    def pids(self):
        self.trace.append(dict(event="census-enter", epoch=self.now))
        self.rows[777] = dict(pid=777, ppid=100, pgid=90,
                             comm="listed-child", rssBytes=4096)
        self.births[777] = 10000.5
        self.trace.append(dict(event="child-listed", birthEpoch=self.births[777]))
        self.now = 10001.0
        captured = sorted(self.rows)
        self.trace.append(dict(event="census-return", epoch=self.now, pids=captured))
        return captured

    def short(self, pid):
        if pid == 777 and self.scenario == "after-census" and not self.replaced:
            self.replaced = True
            self.now = 10001.5
            self.births[777] = self.now
            self.trace.append(dict(event="replacement-after-census", birthEpoch=self.now))
        return super().short(pid)

    def bsd(self, pid):
        result = super().bsd(pid)
        self.bsd_reads[pid] = self.bsd_reads.get(pid, 0) + 1
        if pid == 777 and self.scenario == "precise-reuse" and self.bsd_reads[pid] == 2:
            result["birthIdentity"] = "different-precise-lifetime"
        return result


class PublicCensusTimeAnchorTests(unittest.TestCase):
    def test_child_listed_during_census_and_later_reuse_boundaries(self):
        spec = importlib.util.spec_from_file_location(
            "native59_census_original_anchor", os.environ["BASELINE_OBSERVER_PATH"])
        baseline = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(baseline)
        phases = [dict(name="test-without-building", pid=200, pgid=200,
                       startedEpoch=1200.2, digest="phase-one", terminal=False)]
        request = dict(mode="snapshot", ownerPID=100, deviceUUID=fixtures.DEVICE,
                       deviceRoot=fixtures.ROOT, minimumBirth=1200,
                       phases=phases, rememberedPIDs=[])
        evidence = {}
        original_api = CensusClock("during-census")
        with patch.object(baseline.time, "time", side_effect=lambda: original_api.now):
            with self.assertRaisesRegex(baseline.MetadataTransition, "identity changed") as caught:
                baseline.collect_public_snapshot(request, original_api)
        original_failure = baseline.public_metadata_failure_from_error(caught.exception)
        self.assertEqual(original_failure["detail"]["birthEpoch"], 10000.5)
        self.assertEqual(original_failure["snapshotStartedEpoch"], 10000.0)
        self.assertEqual(original_failure["observedEpoch"], 10001.0)
        for name in ("census", "second"):
            for key in ("pid", "ppid", "pgid", "comm"):
                self.assertEqual(original_failure[name][key], original_failure["detail"][key])
        evidence["baseline"] = dict(
            outcome="EXPECTED_ORIGINAL_REFUSAL", trace=original_api.trace,
            publicMetadataFailure=original_failure)

        api = CensusClock("during-census")
        with patch.object(candidate.time, "time", side_effect=lambda: api.now):
            snapshot = candidate.collect_public_snapshot(request, api)
        self.assertEqual(snapshot["startedEpoch"], 10000.0)
        self.assertEqual(snapshot["censusCompletedEpoch"], 10001.0)
        self.assertEqual(sorted(snapshot["rows"]), sorted(api.rows))
        self.assertEqual(snapshot["births"][777], 10000.5)
        self.assertIn(777, snapshot["detailedPIDs"])
        scope = candidate.OwnedScope(100, 1000, fixtures.DEVICE, fixtures.ROOT)
        owned = scope.select(snapshot["rows"], snapshot["births"],
                             snapshot["arguments"], phases, True)
        self.assertIn(777, owned["coveredPIDs"])
        self.assertEqual(owned["ownedPhysicalFootprintBytes"],
                         sum(snapshot["rows"][pid]["physicalFootprintBytes"]
                             for pid in owned["coveredPIDs"]))
        evidence["candidate"] = dict(outcome="COMPLETE_FRESH_GRAPH", trace=api.trace,
                                     coveredPIDs=owned["coveredPIDs"],
                                     startedEpoch=snapshot["startedEpoch"],
                                     censusCompletedEpoch=snapshot["censusCompletedEpoch"])
        for scenario, message in [("after-census", "identity changed"),
                                  ("precise-reuse", "birth changed")]:
            api = CensusClock(scenario)
            with patch.object(candidate.time, "time", side_effect=lambda: api.now):
                with self.assertRaisesRegex(candidate.MetadataTransition, message) as caught:
                    candidate.collect_public_snapshot(request, api)
            failure = candidate.public_metadata_failure_from_error(caught.exception)
            self.assertEqual(failure["snapshotStartedEpoch"], 10000.0)
            self.assertEqual(failure["censusCompletedEpoch"], 10001.0)
            evidence[scenario] = dict(outcome="REFUSED", trace=api.trace,
                                      publicMetadataFailure=failure)
        print("CENSUS_ANCHOR_CONTROL " + json.dumps(evidence, sort_keys=True))


if __name__ == "__main__":
    unittest.main(verbosity=2)
