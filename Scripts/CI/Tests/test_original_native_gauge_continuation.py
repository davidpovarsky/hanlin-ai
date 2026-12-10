"""Pure continuation provenance checks using authentic Gauge05 retained records."""
from __future__ import annotations

import copy
import json
from pathlib import Path
from types import SimpleNamespace
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1] / "IntegrationValidation"
sys.path.insert(0, str(ROOT))
import run_original_native as native
import run_original_native_local_gauge as local
from original_native import gauge, gauge_continuation as continuation


class OriginalGaugeContinuationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.actual = json.loads((Path(__file__).parent / "fixtures/gauge05-build-boot-failure.json").read_text())
        cls.contract = gauge.load_contract()

    def inputs(self):
        data = copy.deepcopy(self.actual)
        return data, data["receipt"]["sourceBefore"]

    def validate(self, data, prepared=None):
        return continuation.validate_build_provenance(
            data["receipt"], data["closure"], data["lease"],
            prepared if prepared is not None else data["receipt"]["sourceBefore"],
            data["resolver"], self.contract, {key: data["provenance"]["receipt"][key]
                                             for key in ("path", "sha256")})

    def test_actual_failed_boot_retains_only_the_completed_build(self):
        data, _ = self.inputs()
        self.assertEqual(data["provenance"]["receipt"]["sha256"],
                         "cad008da3f41b56e63b441edc23bda498da6dd64bfcf326fda5ebc0c52da0e7a")
        self.assertEqual(data["provenance"]["closure"]["sha256"],
                         "fa20debc743eea6795c81fc436de7e316118827187149f60571d218b182caf8a")
        result = self.validate(data)
        self.assertEqual(data["receipt"]["status"], "FAILED")
        self.assertEqual(data["receipt"]["testCommandsStarted"], 0)
        self.assertEqual(result["priorBuildPhase"]["exitCode"], 0)
        self.assertEqual(result["priorBuildPhase"]["elapsedSeconds"], 217.45585391717032)
        self.assertEqual(data["receipt"]["sameProducts"]["selectedProducts"][0]["sha256"],
                         "88038e0ed2aafd96e1e0b6d6300f05a9b0e491b6f543ba788c5d7ac05788b4a6")
        self.assertEqual(len(data["receipt"]["sourceBefore"]["trackedAndAddedInputs"]), 738)
        self.assertEqual(len(data["receipt"]["sourceBefore"]["preparedChanges"]), 38)

    def test_no_previous_test_or_fictional_overall_pass(self):
        for field, value in (("status", "PASSED"), ("testCommandsStarted", 1),
                             ("buildCommandsStarted", 0), ("executionKind", "hosted"),
                             ("githubIdentityClaimed", True)):
            with self.subTest(field=field):
                data, _ = self.inputs()
                data["receipt"][field] = value
                with self.assertRaises(native.AdmissionError):
                    self.validate(data)

    def test_build_failure_forced_cleanup_and_changed_original_flags_are_rejected(self):
        changes = (
            lambda row: row.update(exitCode=65),
            lambda row: row.update(processExitCode=False),
            lambda row: row["termination"].update(forced_kill=True),
            lambda row: row["termination"].update(owned_process_group_empty=False),
            lambda row: row.update(elapsedSeconds=0),
            lambda row: row.update(elapsedSeconds=float("nan")),
            lambda row: row["command"].__setitem__(row["command"].index("-parallel-testing-enabled") + 1, "YES"),
            lambda row: row["command"].__setitem__(-2, "-only-testing:HanlinScriptExtensionsTests/AnotherCase()"),
            lambda row: row.update(originalLimitSeconds=6600),
        )
        for index, change in enumerate(changes):
            with self.subTest(change=index):
                data, _ = self.inputs()
                change(continuation.phase_named(data["receipt"], "original-package-build-for-testing"))
                with self.assertRaises(native.AdmissionError):
                    self.validate(data)

    def test_closure_must_cover_the_real_controller_and_every_recorded_group(self):
        changes = (
            lambda d: d["closure"].update(canonicalWorkspaceLockAvailable=False),
            lambda d: d["closure"]["receipt"].update(sha256="0" * 64),
            lambda d: d["lease"].update(allKnownGroupsClosed=False),
            lambda d: d["lease"].update(sourceSHA="0" * 40),
            lambda d: d["closure"]["observations"].pop(),
            lambda d: d["closure"]["observations"][0]["groups"].pop(),
            lambda d: d["closure"]["observations"][0]["groups"][0].update(state="PRESENT"),
            lambda d: d["lease"]["ownedGroups"].remove(94537),
        )
        for index, change in enumerate(changes):
            with self.subTest(change=index):
                data, _ = self.inputs()
                change(data)
                with self.assertRaises(native.AdmissionError):
                    self.validate(data)

    def test_original_resolver_and_compiled_snapshot_cannot_be_substituted(self):
        for index in range(4):
            with self.subTest(change=index):
                data, prepared = self.inputs()
                prepared = copy.deepcopy(prepared)
                if index == 0:
                    prepared["trackedAndAddedInputs"].pop()
                elif index == 1:
                    prepared["trackedAndAddedInputs"][0]["sha256"] = "0" * 64
                elif index == 2:
                    data["resolver"]["sourceUpdates"]["scriptWidgetCommit"] = "0" * 40
                else:
                    data["receipt"]["originalResolver"]["exitCode"] = 1
                with self.assertRaises(native.AdmissionError):
                    self.validate(data, prepared)

    def test_continuation_requires_every_same_compiled_byte_and_mode(self):
        data, prepared = self.inputs()
        runner = SimpleNamespace(execution_binding={"continuationData": {"prepared": prepared}})
        continuation.verify_compiled_snapshot(runner, copy.deepcopy(prepared))
        changes = (
            lambda d: d["trackedAndAddedInputs"][0].update(sha256="0" * 64),
            lambda d: d["trackedAndAddedInputs"][0].update(mode="100755"),
            lambda d: d["trackedAndAddedInputs"].pop(),
            lambda d: d.update(resolverReportSHA256="0" * 64),
            lambda d: d["preparedChanges"].pop(next(iter(d["preparedChanges"]))),
        )
        for index, change in enumerate(changes):
            with self.subTest(change=index):
                current = copy.deepcopy(prepared)
                change(current)
                with self.assertRaises(native.AdmissionError):
                    continuation.verify_compiled_snapshot(runner, current)

    def test_actual_booted_state_does_not_substitute_for_failed_readiness(self):
        data, _ = self.inputs()
        receipt = data["receipt"]
        request = {"host": receipt["actualHost"], "ownerConversation": data["lease"]["ownerConversation"],
                   "workspace": data["lease"]["workspace"], "sessionRoot": "/test-only-new-session"}
        ready = {"schemaVersion": 1, "status": "ORIGINAL_GAUGE_OWNED_SIMULATOR_READY",
                 "host": request["host"], "ownerConversation": request["ownerConversation"],
                 "workspace": request["workspace"], "retainedForSessionRoot": request["sessionRoot"],
                 "simulator": self.contract["simulator"], "allKnownOwnedGroupsClosed": True,
                 "canonicalWorkspaceLockReleased": True, "deviceRetainedForContinuation": True,
                 "finishedAt": data["lease"]["finishedAt"], "owner": receipt["ownedSimulator"],
                 "runtimeObservation": receipt["ownedSimulator"]["runtimeObservation"],
                 "creationPhase": continuation.phase_named(receipt, "hosted-device-create"),
                 "readinessPhase": continuation.phase_named(receipt, "owned-simulator-ready")}
        inventories = data["inventories"]
        current = inventories["cleanup-device-readback"]
        self.assertEqual(native.owned_device(current, ready["owner"], self.contract["simulator"])["state"], "Booted")
        with self.assertRaisesRegex(native.AdmissionError, "Original phase did not naturally pass/close"):
            continuation.validate_ready_device(
                ready, data["closure"], data["closure"]["receipt"], request, self.contract,
                inventories["hosted-before-create"], inventories["hosted-created-device-readback"],
                current, ready["owner"]["udid"] + "\n")

    def test_extracted_original_test_tail_keeps_descriptor_and_execution_guards(self):
        # Mechanical control-flow fixture only: no Apple tool or native result is
        # produced. This executes the actual extracted tail through its original
        # descriptor/product/source checks and catches lost local bindings.
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            original, execution, binary = (root / name for name in ("original.xctestrun", "execution.xctestrun", "test-binary"))
            original.write_bytes(b"original descriptor fixture")
            execution.write_bytes(b"evidence descriptor fixture")
            binary.write_bytes(b"selected binary fixture")
            log = root / "phase.json"
            log.write_text("{}")
            result = root / "ios79/test/PlatformTests.xcresult"
            result.mkdir(parents=True)
            (result / "Info.plist").write_bytes(b"mock result marker")
            calls = []
            def original_phase(spec, **kwargs):
                calls.append(spec["name"])
                return {"log": str(log), "status": "PASSED", "exitCode": 0}
            data = {"sameProducts": {"executionSHA256": native.sha_file(execution)},
                    "sourceBefore": {"fixture": "unchanged"}}
            runner = SimpleNamespace(contract=self.contract, owner={}, proof=root, data=data,
                original_phase=original_phase, free=lambda: 10**12, disk_admission=mock.Mock(),
                pins=mock.Mock(), reconcile_native=mock.Mock(return_value={"acceptancePassed": True}),
                source_snapshot=lambda: {"fixture": "unchanged"})
            products = [{"path": str(binary), "sha256": native.sha_file(binary),
                         "mode": binary.stat().st_mode & 0o7777}]
            with mock.patch.object(native, "owned_device", return_value={"state": "Booted"}):
                native.Runner.run_ios_test_phases(runner, root, original, original.read_bytes(), execution, products)
                self.assertEqual(calls, [self.contract["ios"]["testPhases"][i]["name"] for i in (0, 2, 3, 4, 5)])
                self.assertEqual(data["status"], "PASSED")
                self.assertEqual(runner.pins.call_args.args[1], "after-original-native")
                execution.write_bytes(b"changed descriptor")
                with self.assertRaisesRegex(native.AdmissionError, "descriptors changed"):
                    native.Runner.run_ios_test_phases(runner, root, original, original.read_bytes(), execution, products)


    def test_full_run_default_and_explicit_test_only_routing_remain_distinct(self):
        runner = object.__new__(local.LocalGaugeRunner)
        with mock.patch.object(gauge.GaugeRunner, "run_ios", return_value="original-full") as full, \
             mock.patch.object(continuation, "run_test_only", return_value="explicit-test-only") as resume:
            runner.test_only = False
            self.assertEqual(runner.run_ios(), "original-full")
            full.assert_called_once_with()
            resume.assert_not_called()
            runner.test_only = True
            self.assertEqual(runner.run_ios(), "explicit-test-only")
            resume.assert_called_once_with(runner)
            full.assert_called_once_with()


if __name__ == "__main__":
    unittest.main()
