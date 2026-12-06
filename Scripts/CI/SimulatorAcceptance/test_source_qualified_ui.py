"""Offline verifier contract tests; none execute or credit native UI cases."""
from __future__ import annotations

import copy
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

import gate
import release_gate
import source_qualified_ui as qualified


class ToolingImpactTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.repo = Path(self.temporary.name)
        self.git("init", "-q")
        self.git("config", "user.email", "offline-verifier@example.invalid")
        self.git("config", "user.name", "Offline verifier fixture")
        self.paths = {"tools/release.py", "tools/gate.py", "tools/qualified.py", "tools/test_qualified.py"}
        self.write("tools/release.py", "original release\n")
        self.write("tools/gate.py", "original gate\n")
        self.write("App.swift", "original compiled source\n")
        self.base = self.commit("tested fixture")

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.repo), *args],
                                       stderr=subprocess.PIPE).decode().strip()

    def write(self, relative, value):
        path = self.repo / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(value)

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-qm", message)
        return self.git("rev-parse", "HEAD")

    def change_tooling(self):
        for index, relative in enumerate(sorted(self.paths)):
            self.write(relative, "reviewed fixture tooling " + str(index) + "\n")

    def describe(self, source):
        return qualified._describe_tooling_delta(self.repo, self.base, source, self.paths)

    def test_single_tooling_child_retains_distinct_source_and_complete_patch(self):
        self.change_tooling()
        source = self.commit("four tooling changes")
        record, patch = self.describe(source)
        self.assertEqual(record["tested_source_sha"], self.base)
        self.assertEqual(record["release_source_sha"], source)
        self.assertNotEqual(record["tested_source_tree"], record["release_source_tree"])
        self.assertEqual(record["full_git_diff_sha256"], hashlib.sha256(patch).hexdigest())
        self.assertEqual({row["path"] for row in record["changed_files"]}, self.paths)
        self.assertEqual(sum(row["before"] is None for row in record["changed_files"]), 2)
        self.assertEqual(self.git("show", source + ":App.swift"), "original compiled source")
        self.assertEqual(patch.count(b"diff --git "), 4)

    def test_additional_compiled_change_is_rejected(self):
        self.change_tooling()
        self.write("App.swift", "different compiled source\n")
        with self.assertRaisesRegex(gate.GateError, "compiled input"):
            self.describe(self.commit("unexpected app change"))

    def test_missing_reviewed_tooling_path_is_rejected(self):
        self.change_tooling()
        (self.repo / "tools/test_qualified.py").unlink()
        with self.assertRaisesRegex(gate.GateError, "unreviewed tooling"):
            self.describe(self.commit("incomplete tooling"))

    def test_second_descendant_is_not_silently_accepted(self):
        self.change_tooling()
        self.commit("first tooling change")
        self.write("tools/release.py", "later unreviewed release change\n")
        with self.assertRaisesRegex(gate.GateError, "one explicit"):
            self.describe(self.commit("second tooling change"))

    def test_symlink_tooling_cannot_qualify(self):
        self.change_tooling()
        (self.repo / "tools/qualified.py").unlink()
        (self.repo / "tools/qualified.py").symlink_to("gate.py")
        with self.assertRaisesRegex(gate.GateError, "ordinary committed"):
            self.describe(self.commit("symlink fixture"))


class PortableProofTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.packet = Path(self.temporary.name)
        (self.packet / "objects").mkdir()
        self.payload = b"original offline proof fixture\n"
        self.sha = hashlib.sha256(self.payload).hexdigest()
        self.locator = "/a/historical/Mac/path/that/is/not/read/proof.json"
        self.binding = {"proofFiles": [{
            "path": self.locator, "bytes": len(self.payload), "sha256": self.sha,
        }]}
        (self.packet / "objects" / self.sha).write_bytes(self.payload)
        (self.packet / "reuse-bindings.json").write_text("{}")
        (self.packet / "release-impact.json").write_text("{}")
        (self.packet / "tooling.diff").write_text("offline fixture")

    def test_historical_locator_resolves_only_to_verified_portable_bytes(self):
        result = qualified._proof_layout(self.packet, self.binding)
        self.assertEqual(result[self.locator], self.packet / "objects" / self.sha)
        self.assertEqual(result[self.locator].read_bytes(), self.payload)

    def test_changed_donor_content_is_rejected(self):
        (self.packet / "objects" / self.sha).write_bytes(b"x" * len(self.payload))
        with self.assertRaisesRegex(gate.GateError, "proof changed"):
            qualified._proof_layout(self.packet, self.binding)

    def test_missing_donor_is_rejected(self):
        (self.packet / "objects" / self.sha).unlink()
        with self.assertRaisesRegex(gate.GateError, "missing"):
            qualified._proof_layout(self.packet, self.binding)

    def test_duplicate_original_locator_is_rejected(self):
        self.binding["proofFiles"].append(dict(self.binding["proofFiles"][0]))
        with self.assertRaisesRegex(gate.GateError, "Duplicate"):
            qualified._proof_layout(self.packet, self.binding)

    def test_extra_file_is_rejected(self):
        (self.packet / "unbound.json").write_text("{}")
        with self.assertRaisesRegex(gate.GateError, "unexpected portable"):
            qualified._proof_layout(self.packet, self.binding)

    def test_symlink_payload_is_rejected(self):
        original = self.packet / "objects" / self.sha
        original.unlink()
        original.symlink_to("../tooling.diff")
        with self.assertRaisesRegex(gate.GateError, "symlink"):
            qualified._proof_layout(self.packet, self.binding)

    def test_relative_path_escape_or_alias_is_rejected(self):
        for value in ("../tooling.diff", "/tooling.diff", "objects/../tooling.diff",
                      "./tooling.diff", "objects//file", "objects\\file"):
            with self.subTest(path=value), self.assertRaises(gate.GateError):
                qualified._plain_file(self.packet, value)

    def test_changed_release_impact_or_full_diff_is_rejected(self):
        proof = self.packet / "proof"
        packet = proof / qualified.PACKET_DIRECTORY
        packet.mkdir(parents=True)
        gate.write(packet / "release-impact.json", {"source": "old"})
        (packet / "tooling.diff").write_bytes(b"old patch")
        with mock.patch.object(qualified, "_release_impact",
                               return_value=({"source": "current"}, b"current patch", {})):
            with self.assertRaisesRegex(gate.GateError, "impact binding"):
                qualified._checked_impact(None, proof, "fixture")
            gate.write(packet / "release-impact.json", {"source": "current"})
            with self.assertRaisesRegex(gate.GateError, "Git diff"):
                qualified._checked_impact(None, proof, "fixture")


class CompleteObligationTests(unittest.TestCase):
    def setUp(self):
        retained = sorted(qualified.REUSED_KEYS)
        self.plan = {
            "variants": [
                {"id": "iPad-en", "selectors": [selector for _, selector in retained]
                 + ["AI_HLYUITests/OfflineFixture/testCurrent" + str(i) for i in range(6)]},
                {"id": "iPhone-en", "selectors": ["AI_HLYUITests/OfflineFixture/testCurrent" + str(i) for i in range(7)]},
                {"id": "iPhone-he", "selectors": ["AI_HLYUITests/OfflineFixture/testCurrent" + str(i) for i in range(6)]},
                {"id": "iPad-he", "selectors": ["AI_HLYUITests/OfflineFixture/testCurrent" + str(i) for i in range(7)]},
            ],
            "release_eligible": True, "coverage_gaps": [],
        }
        self.current = {
            "cases": [{"variant": variant["id"], "selector": selector, "status": "EXECUTED_PASS"}
                      for variant in qualified._runtime_plan(self.plan)["variants"]
                      for selector in variant["selectors"]],
            "errors": [],
        }
        self.reused = [{"variant": variant, "selector": selector,
                        "status": "REUSED_VERIFIED_PASS"}
                       for variant, selector in retained]

    def test_exact_twenty_six_plus_two_keep_distinct_statuses(self):
        result = qualified._combine_qualified(self.plan, self.current, self.reused)
        self.assertEqual(result["status"], "PASS")
        self.assertEqual(result["counts"]["EXECUTED_PASS"], 26)
        self.assertEqual(result["counts"]["REUSED_VERIFIED_PASS"], 2)
        self.assertEqual(len(result["cases"]), 28)
        self.assertFalse(result["raw_results_rewritten"])
        self.assertEqual(result["reuse_binding_sha256"], qualified.BINDING_SHA256)

    def test_duplicate_missing_or_foreign_current_case_is_rejected(self):
        for action in ("duplicate", "missing", "foreign"):
            current = copy.deepcopy(self.current)
            if action == "duplicate":
                current["cases"][-1] = dict(current["cases"][0])
            elif action == "missing":
                current["cases"].pop()
            else:
                current["cases"][-1]["selector"] += "Foreign"
            with self.subTest(action=action), self.assertRaises(gate.GateError):
                qualified._combine_qualified(self.plan, current, self.reused)

    def test_duplicate_donor_or_current_claiming_reuse_is_rejected(self):
        reused = [dict(self.reused[0]), dict(self.reused[0])]
        with self.assertRaises(gate.GateError):
            qualified._combine_qualified(self.plan, self.current, reused)
        current = copy.deepcopy(self.current)
        current["cases"][0]["status"] = "REUSED_VERIFIED_PASS"
        with self.assertRaises(gate.GateError):
            qualified._combine_qualified(self.plan, current, self.reused)

    def test_failed_current_case_and_process_error_remain_blocked(self):
        current = copy.deepcopy(self.current)
        current["cases"][0]["status"] = "FAILED"
        current["errors"] = ["original native cohort exit 65"]
        result = qualified._combine_qualified(self.plan, current, self.reused)
        self.assertEqual(result["status"], "BLOCKED")
        self.assertEqual(result["counts"]["FAILED"], 1)
        self.assertEqual(result["counts"]["EXECUTED_PASS"], 25)
        self.assertEqual(result["counts"]["REUSED_VERIFIED_PASS"], 2)


class OriginalRouteTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.proof = Path(self.temporary.name)

    def test_unqualified_proof_uses_original_gate_with_original_arguments(self):
        with mock.patch.object(gate, "verify", return_value={"original": True}) as original:
            result = qualified.verify(None, self.proof, "123", "a" * 40)
        self.assertEqual(result, {"original": True})
        original.assert_called_once_with(self.proof, "123", "a" * 40, gate.POLICY_PATH)

    def test_unqualified_prepared_state_remains_exact(self):
        state = {"source_sha": "a" * 40, "source_tree": "b" * 40,
                 "prepared_sha256": {"original": "c" * 64}}
        gate.write(self.proof / "prepared-inputs.json", state)
        self.assertEqual(qualified.expected_prepared(None, self.proof, "a" * 40), state)
        self.assertIsNone(qualified.source_qualification(None, self.proof, "a" * 40))

    def test_original_native_attempts_and_descendants_cannot_be_packaging_targets(self):
        parent = self.proof / "original-integration"
        donor = parent / "ui-release-149203-00a86f8c-attempt11"
        binding = {"donor": {"root": str(donor)}}
        for target in (donor,
                       parent / "ui-release-149203-550d57aa-attempt13",
                       parent / "ui-release-149203-550d57aa-attempt14",
                       parent / "ui-release-149203-550d57aa-attempt14/iPad-en"):
            with self.subTest(target=target), self.assertRaisesRegex(gate.GateError, "original UI"):
                qualified._require_release_copy(target, binding)
        qualified._require_release_copy(parent / "release-signed/ui-proof", binding)

    def test_incomplete_packet_cannot_fall_back_to_original_gate(self):
        (self.proof / qualified.PACKET_DIRECTORY).mkdir()
        with mock.patch.object(gate, "verify") as original:
            with self.assertRaises(gate.GateError):
                qualified.verify(None, self.proof, "123", "a" * 40)
        original.assert_not_called()


class ExistingBuildObligationTests(unittest.TestCase):
    def test_same_build_preserves_all_qualified_cases_and_legacy_receipt(self):
        policy = {"same_build_reuse": "authenticated-original-successful-release-run-only"}
        artifact = {"id": 700, "name": "Hanlin-App-UI-123", "expired": False,
                    "workflow_run": {"id": 701}}
        run = {"id": 701, "head_sha": "a" * 40}
        uploaded = {"app_store_build_id": "702", "app_store_app_id": "703"}
        raw = b"offline authenticated artifact fixture"
        for reused_count in (0, 2):
            with self.subTest(original_reused=reused_count), tempfile.TemporaryDirectory() as temporary:
                destination = Path(temporary)
                counts = {status: 0 for status in gate.STATUSES}
                counts["EXECUTED_PASS"] = 28 - reused_count
                counts["REUSED_VERIFIED_PASS"] = reused_count
                cases = [{"variant": "iPad-en", "selector": "OfflineCase/test" + str(index),
                          "status": "REUSED_VERIFIED_PASS" if index < reused_count else "EXECUTED_PASS",
                          "original_source": "b" * 40 if index < reused_count else "c" * 40}
                         for index in range(28)]
                result = {"status": "PASS", "scope": "new_build", "counts": counts, "cases": cases}
                qualification = {"tested_source_sha": "c" * 40, "donor_source_sha": "b" * 40,
                                 "release_source_sha": run["head_sha"]}
                binding = {"ui_source_qualification": qualification} if reused_count else {}
                original_result = copy.deepcopy(result)
                with mock.patch.object(gate, "read", return_value=policy), \
                     mock.patch.object(release_gate, "gh_json", side_effect=[
                         [{"artifacts": [artifact]}], artifact, run]), \
                     mock.patch.object(release_gate, "validate_origin") as origin, \
                     mock.patch.object(release_gate, "extract_verified") as extract, \
                     mock.patch.object(release_gate, "verify_bound_payload",
                                       return_value=(result, binding, uploaded)) as verified, \
                     mock.patch.object(release_gate.subprocess, "check_output", return_value=raw):
                    receipt = release_gate.existing("fixture/repository", "123", destination)
                origin.assert_called_once_with(artifact, run, "fixture/repository", "123", policy)
                extract.assert_called_once_with(raw, artifact, destination / "original-ui-proof")
                verified.assert_called_once()
                expected_counts = {status: 0 for status in gate.STATUSES}
                expected_counts["REUSED_VERIFIED_PASS"] = 28
                expected = {"status": "UI_GATE_PASS", "scope": result["scope"], "build_number": "123",
                            "candidate_source_sha": run["head_sha"], "counts": expected_counts,
                            "app_store_build_id": "702", "app_store_app_id": "703",
                            "original_run_id": 701, "artifact_id": 700,
                            "artifact_zip_sha256": gate.digest(raw),
                            "reuse_basis": "The exact already-uploaded build and original successful release run; no cross-source, cross-build, partial-range or environment-substitution reuse."}
                if reused_count:
                    expected["original_verified_result"] = original_result
                    expected["source_qualification"] = qualification
                self.assertEqual(receipt, expected)
                self.assertEqual(json.loads((destination / "existing-build-ui-gate.json").read_text()), expected)
                self.assertEqual(result, original_result)
                self.assertEqual(len({(row["variant"], row["selector"]) for row in cases}), 28)


if __name__ == "__main__":
    unittest.main()
