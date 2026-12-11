"""Complete terminal graph metadata controls; no Apple/native acceptance."""
import ctypes as C
import errno
import unittest
from unittest.mock import patch

import owned_rss_observer as observer
import test_public_terminal_libproc as legacy_adapter_fixture
import test_owned_rss_observer as original_graph_fixture


class RetainedTerminalGraph(original_graph_fixture.FakePublicProc):
    def __init__(self, source_rows, births, arguments, terminal=900):
        super().__init__(source_rows, births, arguments)
        self.terminal = terminal
        self.metadata_reads = 0
        self.short_failures = 0
        self.metadata = dict(pid=terminal, ppid=899, pgid=899, comm="foreign-done",
                             state="Z", birthEpoch=1500.123456,
                             birthIdentity="1500:123456",
                             terminalEvidence="public-KERN_PROC_PID-SZOMB-SHORTBSDINFO-arg1-and-TASKINFO-zero-ESRCH")
        self.second = None

    def short(self, pid):
        if pid == self.terminal:
            self.short_failures += 1
            raise observer.ProcessDisappeared(pid, 13)
        return super().short(pid)

    def terminal_graph_metadata(self, pid, snapshot_epoch):
        self.metadata_reads += 1
        return dict(self.second if self.metadata_reads > 1 and self.second else self.metadata)


class RetainedTerminalTests(unittest.TestCase):
    def adapter(self, cls=observer.PublicRetainedTerminalLibproc):
        api, fixture, reads, overrides = legacy_adapter_fixture.TerminalAdapterTests().make_api(cls)
        original = api.lib.proc_pidinfo.side_effect
        short_count = [0]

        def read(pid, flavor, arg, pointer, size):
            if (flavor, arg) != (13, 1):
                return original(pid, flavor, arg, pointer, size)
            reads.append((pid, flavor, arg, size))
            short_count[0] += 1
            value = C.cast(pointer, C.POINTER(api.Short)).contents
            actual = dict(fixture)
            actual.update(overrides.get("terminal_short", {}))
            if short_count[0] > 1:
                actual.update(overrides.get("terminal_short_second", {}))
            value.pid, value.ppid, value.pgid = actual["pid"], actual["ppid"], actual["pgid"]
            value.status = actual["status"]
            value.comm = actual.get("comm", b"qualifier")
            C.set_errno(overrides.get("terminal_short_errno", 0))
            return overrides.get("terminal_short_size", C.sizeof(value))

        api.lib.proc_pidinfo.side_effect = read
        api.pids = lambda: [2810]
        return api, fixture, reads, overrides

    def graph(self, terminal=900):
        source = original_graph_fixture.rows()
        births = {pid: 1000 + pid for pid in source}
        births[100], births[200] = 1000, 1200
        arguments = {400: original_graph_fixture.launcher(original_graph_fixture.DEVICE),
                     500: original_graph_fixture.launcher(
                         original_graph_fixture.DEVICE.replace("11111111", "22222222", 1))}
        phases = [dict(name="test-without-building", pid=200, pgid=200,
                       startedEpoch=1200.2, digest="phase-one", terminal=False)]
        request = dict(mode="snapshot", ownerPID=100, deviceUUID=original_graph_fixture.DEVICE,
                       deviceRoot=original_graph_fixture.ROOT, minimumBirth=1200,
                       phases=phases, rememberedPIDs=[])
        return RetainedTerminalGraph(source, births, arguments, terminal), request

    def test_two_complete_public_proofs_retain_young_identity_without_resource_values(self):
        api, fixture, reads, overrides = self.adapter()
        with patch("owned_rss_observer.command", side_effect=AssertionError("no ps fallback")):
            value = observer.verify_retained_terminal_census_pid(
                api, 2810, observer.ProcessDisappeared(2810, 13), set(), 200)
        self.assertEqual(reads, [
            ("sysctl", (1, 14, 1, 2810), 648), (2810, 13, 1, 64), (2810, 4, 0, 96),
            (2810, 13, 0, 64),
            ("sysctl", (1, 14, 1, 2810), 648), (2810, 13, 1, 64), (2810, 4, 0, 96)])
        self.assertEqual((value["pid"], value["ppid"], value["pgid"], value["comm"]),
                         (2810, 2809, 2809, "qualifier"))
        self.assertEqual(value["birthIdentity"], "100:123456")
        self.assertEqual(value["state"], "Z")
        self.assertTrue(value["terminalEvidence"])
        self.assertFalse(set(value) & {"rssBytes", "physicalFootprintBytes",
                                      "resourceStartAbsoluteTime"})
        with self.assertRaisesRegex(observer.MetadataTransition, "does not predate"):
            api.terminal_census_metadata(2810, 100)

    def test_live_partial_denied_or_incomplete_public_metadata_never_becomes_terminal(self):
        bad = [
            dict(kernel_result=-1, kernel_errno=errno.EPERM),
            dict(kernel_size=647), dict(kernel_size=649),
            dict(terminal_short_size=0, terminal_short_errno=errno.EPERM),
            dict(terminal_short_size=0, terminal_short_errno=0),
            dict(terminal_short_size=63), dict(terminal_short_size=65),
            dict(terminal_short=dict(status=2)),
            dict(terminal_short=dict(pid=2811)),
            dict(terminal_short=dict(ppid=1)),
            dict(terminal_short=dict(pgid=1)),
            dict(terminal_short=dict(comm=b"")),
            dict(task_size=96, task_errno=0),
            dict(task_size=95), dict(task_size=0, task_errno=errno.EPERM),
            dict(task_size=0, task_errno=0),
        ]
        for changes in bad:
            with self.subTest(changes=changes):
                api, fixture, reads, overrides = self.adapter()
                overrides.update(changes)
                with patch("owned_rss_observer.command", side_effect=AssertionError("no fallback")):
                    with self.assertRaises(observer.ObservationError):
                        api.terminal_graph_metadata(2810, 200)
        for values in [dict(pid=2811), dict(ppid=0), dict(pgid=0),
                       dict(status=2), dict(startsec=0), dict(startusec=1000000)]:
            with self.subTest(kernel=values):
                api, fixture, reads, overrides = self.adapter()
                fixture.update(values)
                with self.assertRaises(observer.MetadataTransition):
                    api.terminal_graph_metadata(2810, 200)
        api, fixture, reads, overrides = self.adapter()
        with self.assertRaisesRegex(observer.MetadataTransition, "after the snapshot"):
            api.terminal_graph_metadata(2810, 100)

    def test_complete_proof_rejects_microsecond_reuse_parent_group_or_command_change(self):
        changes = [dict(second=dict(startusec=123457)),
                   dict(second=dict(ppid=2808)), dict(second=dict(pgid=2808)),
                   dict(terminal_short_second=dict(comm=b"changed"))]
        for change in changes:
            with self.subTest(change=change):
                api, fixture, reads, overrides = self.adapter()
                overrides.update(change)
                with self.assertRaises(observer.MetadataTransition):
                    observer.verify_retained_terminal_census_pid(
                        api, 2810, observer.ProcessDisappeared(2810, 13), set(), 200)

    def test_live_reappearance_permission_or_wrong_esrch_cannot_complete_proof(self):
        for outcome in ["live", "denied", "wrong-pid", "wrong-flavor"]:
            with self.subTest(outcome=outcome):
                api, fixture, reads, overrides = self.adapter()
                if outcome == "live":
                    overrides.update(short_size=64, short_errno=0)
                elif outcome == "denied":
                    overrides.update(short_size=0, short_errno=errno.EPERM)
                else:
                    def reject(pid, outcome=outcome):
                        raise observer.ProcessDisappeared(
                            2811 if outcome == "wrong-pid" else 2810,
                            3 if outcome == "wrong-flavor" else 13)
                    api.short = reject
                with self.assertRaises(observer.ObservationError):
                    observer.verify_retained_terminal_census_pid(
                        api, 2810, observer.ProcessDisappeared(2810, 13), set(), 200)

    def test_complete_foreign_terminal_preserves_both_live_edges_and_owned_metrics(self):
        api, request = self.graph()
        api.rows[901] = dict(pid=901, ppid=900, pgid=900, comm="foreign-live",
                             rssBytes=999)
        api.rows[902] = dict(pid=902, ppid=901, pgid=900, comm="foreign-child",
                             rssBytes=777)
        value = observer.collect_public_snapshot(request, api)
        self.assertEqual(value["retainedTerminalCensusNodes"], [api.metadata])
        self.assertIn(900, value["rows"])
        self.assertEqual(observer.descendants(value["rows"], {900}), {900, 901, 902})
        self.assertEqual(value["rows"][901]["pgid"], 900)
        self.assertEqual(value["rows"][902]["ppid"], 901)
        self.assertIsNone(value["rows"][900]["rssBytes"])
        self.assertNotIn("physicalFootprintBytes", value["rows"][900])
        self.assertEqual(value["verifiedOldZombieCensusPIDs"], [])
        self.assertEqual(value["verifiedAbsentCensusPIDs"], [])
        self.assertEqual(value["globalProcessCount"], len(api.rows))
        self.assertEqual(api.metadata_reads, 2)
        self.assertEqual(api.short_failures, 2)
        self.assertEqual(value["detailedPIDs"], [100, 101, 200, 201, 202, 400, 401, 402])
        scope = observer.OwnedScope(100, 1000, original_graph_fixture.DEVICE,
                                    original_graph_fixture.ROOT)
        selected = scope.select(value["rows"], value["births"], value["arguments"],
                                request["phases"], True)
        self.assertEqual(selected["coveredPIDs"], api.detail_reads)
        self.assertEqual(selected["ownedPhysicalFootprintBytes"],
                         sum(value["rows"][pid]["physicalFootprintBytes"]
                             for pid in api.detail_reads))
        self.assertNotIn(900, scope.previous)

    def test_runner_phase_and_remembered_roots_refuse_before_new_terminal_reads(self):
        for pid in [100, 200, 402]:
            with self.subTest(pid=pid):
                api, request = self.graph(terminal=pid)
                request["rememberedPIDs"] = [402]
                with self.assertRaises(observer.ProcessDisappeared):
                    observer.collect_public_snapshot(request, api)
                self.assertEqual(api.metadata_reads, 0)

    def test_prospective_owned_parent_group_or_shared_group_never_receives_zero_metrics(self):
        for key, value in [("ppid", 200), ("ppid", 401), ("pgid", 200),
                           ("pgid", 401), ("pgid", 90)]:
            with self.subTest(edge=key, value=value):
                api, request = self.graph()
                api.metadata[key] = value
                with self.assertRaisesRegex(observer.MetadataTransition, "prospective owned"):
                    observer.collect_public_snapshot(request, api)
                self.assertEqual(api.detail_reads, [])
                self.assertNotIn("rssBytes", api.metadata)
                self.assertNotIn("physicalFootprintBytes", api.metadata)

    def test_terminal_launcher_never_supplies_device_authority_or_argv(self):
        api, request = self.graph()
        api.metadata["comm"] = "launchd_sim"
        with self.assertRaisesRegex(observer.MetadataTransition, "launcher.*authority"):
            observer.collect_public_snapshot(request, api)
        self.assertNotIn(900, api.argv_reads)

    def test_first_permission_or_wrong_typed_failure_never_reads_terminal_metadata(self):
        for mode in ["permission", "wrong-pid", "wrong-flavor"]:
            with self.subTest(mode=mode):
                api, request = self.graph()
                original = api.short
                def short(pid, mode=mode):
                    if pid != 900:
                        return original(pid)
                    if mode == "permission":
                        raise observer.ObservationError("EPERM")
                    raise observer.ProcessDisappeared(901 if mode == "wrong-pid" else 900,
                                                       3 if mode == "wrong-flavor" else 13)
                api.short = short
                with self.assertRaises(observer.ObservationError):
                    observer.collect_public_snapshot(request, api)
                self.assertEqual(api.metadata_reads, 0)


    def test_pre_run_foreign_terminal_launcher_is_retained_without_device_authority(self):
        api, request = self.graph()
        api.metadata.update(comm="launchd_sim", birthEpoch=100.123456,
                            birthIdentity="100:123456")
        value = observer.collect_public_snapshot(request, api)
        self.assertEqual(value["retainedTerminalCensusNodes"], [api.metadata])
        self.assertIn(900, value["rows"])
        self.assertIsNone(value["rows"][900]["rssBytes"])
        self.assertNotIn(900, api.argv_reads)
        self.assertNotIn(900, value["arguments"])
        self.assertNotIn(900, value["detailedPIDs"])
        self.assertEqual(value["detailedPIDs"], [100, 101, 200, 201, 202, 400, 401, 402])

    def test_real_original_warm_protocol_preserves_null_metrics_and_complete_fresh_edges(self):
        import json
        from pathlib import Path
        import tempfile
        import test_warm_snapshot_worker as original_warm

        fixture = original_warm.FIXTURE.replace(
            "from test_owned_rss_observer import FakePublicProc",
            "from test_retained_terminal_graph import RetainedTerminalGraph")
        fixture = fixture.replace("api=FakePublicProc(", "api=RetainedTerminalGraph(")
        self.assertNotEqual(fixture, original_warm.FIXTURE)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            script, data_path = root / "fixture.py", root / "processes.json"
            script.write_text(fixture)
            api, request = self.graph()
            api.rows[901] = dict(pid=901, ppid=900, pgid=900, comm="foreign-live", rssBytes=77)
            data = dict(rows=api.rows, births=api.births, arguments=api.arguments_by_pid)
            data_path.write_text(json.dumps(data))
            worker = original_warm.FixtureWorker(script, data_path)
            try:
                with patch.object(observer, "_WARM_SNAPSHOT_WORKER", worker):
                    first = observer.public_snapshot_request(request)
                    data["rows"][902] = dict(pid=902, ppid=901, pgid=900,
                                             comm="foreign-child", rssBytes=88)
                    data_path.write_text(json.dumps(data))
                    second = observer.public_snapshot_request(request)
                self.assertEqual(first["snapshotTransport"]["workerPID"],
                                 second["snapshotTransport"]["workerPID"])
                self.assertEqual(len(worker.launched), 1)
                self.assertEqual(second["snapshotTransport"]["requestSequence"], 2)
                self.assertFalse(second["snapshotTransport"]["reusedSnapshot"])
                self.assertNotIn(902, first["rows"])
                self.assertIn(902, second["rows"])
                self.assertEqual(observer.descendants(second["rows"], {900}), {900, 901, 902})
                for value in [first, second]:
                    self.assertIsNone(value["rows"][900]["rssBytes"])
                    self.assertNotIn("physicalFootprintBytes", value["rows"][900])
                    self.assertNotIn("resourceStartAbsoluteTime", value["rows"][900])
                    self.assertEqual(value["retainedTerminalCensusNodes"], [api.metadata])
            finally:
                worker.close()
            self.assertTrue(all(p.poll() is not None for p in worker.launched))
            print("REAL_RETAINED_WARM_PROBE " + json.dumps(dict(
                workerPID=worker.launched[0].pid, processCount=len(worker.launched),
                requestSequences=[first["snapshotTransport"]["requestSequence"],
                                  second["snapshotTransport"]["requestSequence"]],
                requestSeconds=[first["snapshotTransport"]["requestSeconds"],
                                second["snapshotTransport"]["requestSeconds"]],
                exactOwnedChildReaped=True, foreignGraphFixture=True,
                retainedNullMetrics=True, nativeAcceptance=False)))


if __name__ == "__main__":
    unittest.main(verbosity=2)
