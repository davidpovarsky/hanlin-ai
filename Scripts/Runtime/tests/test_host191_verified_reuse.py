"""Focused reuse-refusal tests. Fixtures are not Host execution evidence."""
from copy import deepcopy
import importlib.util
import os
import sys
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

SCRIPT = Path(__file__).resolve().parents[1] / "host191_verified_reuse.py"
spec = importlib.util.spec_from_file_location("host191_verified_reuse", SCRIPT)
reuse = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reuse)


class HostReuseTests(unittest.TestCase):
    def inputs(self):
        inputs = {"fixture/" + str(i): {"bytes": i, "sha256": str(i).zfill(64)} for i in range(151)}
        current = {"sourceCommit": "a" * 40, "sourceTree": "b" * 40,
                   "runID": "2", "runAttempt": "1", "sourceInputs": inputs,
                   "inputSHA256": reuse.INPUT_SHA}
        runtime = {"platform": "fixture-platform", "node": {"versions": {"node": "fixture"}}}
        original = {"currentSourceBinding": {"sourceInputs": deepcopy(inputs)},
                    "validatorSources": deepcopy(reuse.VALIDATORS), "runtime": deepcopy(runtime)}
        reader = SimpleNamespace(current_binding=Mock(return_value=current),
                                 runtime=Mock(return_value=runtime),
                                 validators=Mock(return_value=deepcopy(reuse.VALIDATORS)),
                                 HOST="fixture-host")
        policy = SimpleNamespace(input_hash=Mock(return_value="fingerprint"),
                                 validate_archive=Mock(return_value=[]))
        environment = {"HOST_PROOF_MODE": reuse.MODE, "HOST_PROOF_RUN_ID": reuse.ORIGIN["runID"],
                       "GITHUB_SHA": current["sourceCommit"]}
        return original, reader, policy, environment

    def test_source_drift_refuses_reuse_before_archive_validation(self):
        original, reader, policy, environment = self.inputs()
        reader.current_binding.return_value["sourceInputs"]["fixture/0"]["sha256"] = "f" * 64
        with patch.dict(os.environ, environment), patch.object(reuse, "archive_policy", return_value=policy):
            with self.assertRaisesRegex(ValueError, "complete Host source"):
                reuse.current_admission(reader, original, {"sourceInputsHash": "fingerprint"}, Path("fixture.zip"))
        reader.runtime.assert_not_called()
        policy.input_hash.assert_not_called()

    def test_actual_runtime_drift_refuses_reuse(self):
        original, reader, policy, environment = self.inputs()
        reader.runtime.return_value["platform"] = "a different actual platform"
        with patch.dict(os.environ, environment), patch.object(reuse, "archive_policy", return_value=policy):
            with self.assertRaisesRegex(ValueError, "Actual Node/Python/Darwin"):
                reuse.current_admission(reader, original, {"sourceInputsHash": "fingerprint"}, Path("fixture.zip"))
        policy.input_hash.assert_not_called()

    def test_changed_sdk_dependency_fingerprint_has_no_fresh_test_fallback(self):
        original, reader, policy, environment = self.inputs()
        policy.input_hash.return_value = "changed-sdk"
        with patch.dict(os.environ, environment), \
             patch.object(reuse, "checked", return_value=b'{"sourceCommit":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'), \
             patch.object(reuse, "reference", return_value={}), \
             patch.object(reuse, "archive_policy", return_value=policy):
            with self.assertRaisesRegex(ValueError, "fingerprint changed; no test fallback"):
                reuse.current_admission(reader, original, {"sourceInputsHash": "fingerprint"}, Path("fixture.zip"))
        policy.validate_archive.assert_not_called()

    def test_original_archive_policy_refusal_cannot_be_reported_as_reuse(self):
        original, reader, policy, environment = self.inputs()
        policy.validate_archive.return_value = ["A current module differs from the packed source"]
        with patch.dict(os.environ, environment), \
             patch.object(reuse, "checked", return_value=b'{"sourceCommit":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'), \
             patch.object(reuse, "reference", return_value={}), \
             patch.object(reuse, "archive_policy", return_value=policy):
            with self.assertRaisesRegex(ValueError, "archive/source policy refused reuse"):
                reuse.current_admission(reader, original, {"sourceInputsHash": "fingerprint"}, Path("fixture.zip"))
        policy.validate_archive.assert_called_once_with(Path("fixture.zip"), reuse.ROOT / "fixture-host",
                                                        check_sources=True)

    def sdk_reader(self):
        # Load the unchanged actual original policy; no copied substitute policy.
        sys.path.insert(0, str(SCRIPT.parent))
        policy_spec = importlib.util.spec_from_file_location(
            "original_host_sdk_policy_for_test", SCRIPT.parent / "host_test_proof_sdk_mini.py")
        reader = importlib.util.module_from_spec(policy_spec)
        policy_spec.loader.exec_module(reader)
        return reader

    def sdk_fixture(self):
        return {"schemaVersion": 1, "engines": {"fixture": {"version": "unchanged"}},
                "inputSHA256": "old", "sourceInputs": [
                    {"path": "docs/miniapp-sdk/source-inventory.json", "sha256": "old-doc"},
                    {"path": "original.js", "sha256": "unchanged-js"}],
                "files": [
                    {"path": "docs/miniapp-sdk/source-inventory.json", "bytes": 10, "sha256": "old-doc"},
                    {"path": "original.js", "bytes": 11, "sha256": "unchanged-js"}]}

    def test_original_documentation_policy_allows_only_named_provenance_change(self):
        reader = self.sdk_reader()
        original = self.sdk_fixture()
        current = deepcopy(original)
        current["inputSHA256"] = "current"
        current["sourceInputs"][0]["sha256"] = "current-doc"
        current["files"][0].update(bytes=12, sha256="current-doc")
        self.assertEqual(reuse.same_sdk_inputs(reader, original, current),
                         ["docs/miniapp-sdk/source-inventory.json"])
        self.assertEqual(original, self.sdk_fixture())

    def test_original_sdk_policy_rejects_changed_javascript_even_with_new_fingerprint(self):
        reader = self.sdk_reader()
        original = self.sdk_fixture()
        current = deepcopy(original)
        current["inputSHA256"] = "current"
        current["sourceInputs"][1]["sha256"] = "changed-js"
        current["files"][1]["sha256"] = "changed-js"
        with self.assertRaisesRegex(ValueError, "upstream/type/JavaScript payload changed"):
            reuse.same_sdk_inputs(reader, original, current)



if __name__ == "__main__":
    unittest.main()
