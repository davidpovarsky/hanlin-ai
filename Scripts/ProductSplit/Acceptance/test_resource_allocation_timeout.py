"""Portable checks of the real resource guard; no native build or simulator."""
from pathlib import Path
import importlib.util
import json
import os
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch


HERE = Path(__file__).resolve().parent
with patch.dict(os.environ, {"GITHUB_WORKSPACE": str(HERE.parents[2])}):
    spec = importlib.util.spec_from_file_location("resource_allocation_guard", HERE / "current_native_groups.py")
    guard = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(guard)


class AllocationTimeoutTests(unittest.TestCase):
    # Existing Mini build ceiling + workspace + two 1GiB reserves, less the
    # fixture's actual successful 2GiB allocation observation. Unknown product
    # allocation, including partial du output, contributes no credit.
    REQUIRED = 9_846_959_872

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.derived = self.root / "build/derived"
        self.products = self.derived / "Build/Products"
        self.intermediates = self.derived / "Build/Intermediates.noindex"
        self.products.mkdir(parents=True)
        self.intermediates.mkdir()
        self.evidence = self.root / "evidence"
        self.evidence.mkdir()
        self.assessment = json.loads((HERE / "resource-model.json").read_text())
        self.assessment.update(status="CURRENT_HOSTED_PHASE_ESTIMATES",
                               root=str(self.root), derivedData=str(self.derived),
                               source="portable-allocation-timeout-fixture")
        self.original = Mock(return_value=(7, "original failure result"))
        self.argv = ["original-command", "--unchanged"]
        self.du_calls = []

    def records(self):
        path = self.evidence / "resource-phase-observations.jsonl"
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def invoke(self, free_bytes, error, name="mini-build.log"):
        def measurement(argv, **options):
            if argv[:2] == ["/usr/bin/du", "-sk"]:
                self.assertEqual(options, {"text": True, "capture_output": True, "timeout": 20})
                self.du_calls.append(argv)
                path = Path(argv[2])
                if path == self.intermediates:
                    return subprocess.CompletedProcess(argv, 0, "2097152\t" + str(path) + "\n", "")
                if error is not subprocess.TimeoutExpired:
                    raise error("external interruption")
                raise subprocess.TimeoutExpired(argv, 20, output=b"1048576 partial\n", stderr=b"partial diagnostic\n")
            self.assertEqual(argv, ["/bin/df", "-k", str(self.root)])
            return subprocess.CompletedProcess(argv, 0, "fixture disk observation\n", "")

        with patch.object(guard, "ROOT", self.root), \
                patch.object(guard.subprocess, "run", measurement), \
                patch.object(guard.os, "statvfs", return_value=SimpleNamespace(f_bavail=free_bytes, f_frsize=1)):
            checked = guard.make_resource_checked_command(
                self.original, self.assessment, self.evidence, self.derived, {})
            return checked(self.argv, name, timeout=3600, allow_failure=True)

    def test_timeout_withholds_credit_and_preserves_original_dispatch_and_result(self):
        result = self.invoke(self.REQUIRED, subprocess.TimeoutExpired)
        self.assertEqual(result, (7, "original failure result"))
        self.original.assert_called_once_with(self.argv, "mini-build.log", timeout=3600, allow_failure=True)
        before, after = self.records()
        self.assertEqual((before["kind"], after["kind"]), ("before-command", "after-command"))
        self.assertTrue(before["admitted"])
        need = before["requirement"]
        self.assertEqual(need["requiredBytes"], self.REQUIRED)
        self.assertEqual((need["concurrentGrowthReserveBytes"], need["modestOSMarginBytes"]), (1073741824, 1073741824))
        rows = need["allocations"]
        self.assertTrue(rows[0]["exists"])
        self.assertIsNone(rows[0]["allocatedBytes"])
        self.assertEqual(rows[0]["measurementStatus"], "TIMED_OUT")
        self.assertEqual(rows[0]["timeoutSeconds"], 20)
        self.assertEqual(rows[0]["argv"], ["/usr/bin/du", "-sk", str(self.products)])
        self.assertEqual(rows[0]["partialStdout"], "1048576 partial\n")
        self.assertEqual(rows[0]["partialStderr"], "partial diagnostic\n")
        self.assertEqual(rows[1]["allocatedBytes"], 2 * 1073741824)
        self.assertTrue(all(row["exists"] is False and row["allocatedBytes"] == 0 for row in rows[2:]))
        self.assertEqual(len(self.du_calls), 2)
        self.assertEqual(after["resourceStop"], [])

    def test_one_byte_below_conservative_requirement_still_blocks_dispatch(self):
        with self.assertRaisesRegex(RuntimeError, "RESOURCE_ADMISSION_BLOCKED"):
            self.invoke(self.REQUIRED - 1, subprocess.TimeoutExpired)
        self.original.assert_not_called()
        records = self.records()
        self.assertEqual(len(records), 1)
        self.assertFalse(records[0]["admitted"])
        self.assertEqual(records[0]["requirement"]["requiredBytes"], self.REQUIRED)
        self.assertIsNone(records[0]["requirement"]["allocations"][0]["allocatedBytes"])

    def test_installation_timeout_remains_failure_without_dispatch(self):
        (self.products / "Debug-iphonesimulator/HanlinMiniApps.app").mkdir(parents=True)
        with self.assertRaises(subprocess.TimeoutExpired):
            self.invoke(self.REQUIRED * 10, subprocess.TimeoutExpired,
                        name="com.itorah.hanlinminiapps-install.log")
        self.original.assert_not_called()
        self.assertEqual(self.records(), [])

    def test_cancellation_is_not_reclassified_as_unknown_allocation(self):
        with self.assertRaises(KeyboardInterrupt):
            self.invoke(self.REQUIRED * 10, KeyboardInterrupt)
        self.original.assert_not_called()
        self.assertEqual(self.records(), [])


if __name__ == "__main__":
    unittest.main()
