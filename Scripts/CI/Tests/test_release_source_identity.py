"""Portable source/ASC protocol regressions; no real Apple request or upload."""
import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import verify_testflight_build as verifier


class ReleaseSourceIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="hanlin-release-source-")
        self.addCleanup(self.temp.cleanup)
        self.repo = Path(self.temp.name)
        (self.repo / "source.txt").write_text("synthetic committed source\n")
        for args in (("init", "-q"), ("add", "."), ("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "synthetic source")):
            subprocess.run(["git", "-C", str(self.repo), *args], check=True, capture_output=True)
        self.source = subprocess.check_output(["git", "-C", str(self.repo), "rev-parse", "HEAD"], text=True).strip()

    def test_local_source_is_explicit_and_compared_to_real_checkout(self):
        self.assertEqual(verifier.validated_source_sha(self.repo, self.source, {}), self.source)
        for explicit, env in ((None, {}), (None, {"GITHUB_SHA": self.source}), ("0" * 40, {}), (self.source[:12], {})):
            with self.subTest(explicit=explicit, env=env), self.assertRaises(ValueError):
                verifier.validated_source_sha(self.repo, explicit, env)

    def test_actions_fallback_and_explicit_identity_must_match_real_actions_head(self):
        env = {"GITHUB_ACTIONS": "true", "GITHUB_SHA": self.source}
        self.assertEqual(verifier.validated_source_sha(self.repo, None, env), self.source)
        with self.assertRaises(ValueError):
            verifier.validated_source_sha(self.repo, self.source, dict(env, GITHUB_SHA="f" * 40))

    def test_invalid_source_exits_before_any_asc_request(self):
        with mock.patch.object(Path, "cwd", return_value=self.repo), mock.patch.object(verifier, "get") as request, contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            verifier.main(["123", "--source-sha", "f" * 40])
        request.assert_not_called()

    def run_readback(self, responses, audience=None):
        args = ["123", "--source-sha", self.source]
        if audience:
            args += ["--reuse-internal-audience-from", audience]
        with mock.patch.object(Path, "cwd", return_value=self.repo), mock.patch.dict(os.environ, {"BUILD_DIR": str(self.repo / "result")}, clear=True), mock.patch.object(verifier, "get", side_effect=responses) as get, mock.patch.object(verifier.time, "sleep") as sleep, contextlib.redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as stopped:
            verifier.main(args)
        return stopped.exception.code, get, sleep

    def test_actual_response_path_keeps_exact_source_and_processing_rules(self):
        responses = [
            {"data": [{"id": "app"}]},
            {"data": [{"id": "build", "attributes": {"processingState": "VALID"}}]},
            {"data": {"attributes": {"internalBuildState": "READY_FOR_BETA_TESTING"}}},
        ]
        code, request, sleep = self.run_readback(responses)
        self.assertEqual(code, 0)
        self.assertEqual(request.call_count, 3)
        sleep.assert_not_called()
        record = json.loads((self.repo / "result/logs/testflight-readiness.json").read_text())
        self.assertEqual((record["sourceSHA"], record["buildNumber"], record["appID"], record["buildID"]), (self.source, "123", "app", "build"))

    def test_existing_audience_checks_real_relationship_and_retains_verification_source(self):
        group = {"id": "group", "type": "betaGroups", "attributes": {"isInternalGroup": True}}
        responses = [
            {"data": [{"id": "app"}]},
            {"data": [{"id": "build", "attributes": {"processingState": "VALID"}}]},
            {"data": [{"id": "previous"}]}, {"included": [group]}, {"included": [group]},
            {"data": {"attributes": {"internalBuildState": "IN_BETA_TESTING"}}},
        ]
        code, request, _ = self.run_readback(responses, audience="122")
        self.assertEqual(code, 0)
        self.assertEqual(request.call_count, 6)
        record = json.loads((self.repo / "result/logs/testflight-readiness.json").read_text())
        self.assertEqual(record["verificationSHA"], self.source)
        self.assertEqual(record["internalBetaGroupIDs"], ["group"])
        self.assertNotIn("sourceSHA", record)

    def test_pending_readback_preserves_original_forty_attempts_and_twenty_minutes(self):
        code, request, sleep = self.run_readback([{"data": [{"id": "app"}]}] + [{"data": []}] * 40)
        self.assertIn("within 20 minutes", str(code))
        self.assertEqual(request.call_count, 41)
        self.assertEqual(sleep.call_args_list, [mock.call(30)] * 40)
        self.assertFalse((self.repo / "result/logs/testflight-readiness.json").exists())


if __name__ == "__main__":
    unittest.main()
