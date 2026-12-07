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
                 + ["AI_HLYUITests/OfflineFixture/testCurrent" + str(i) for i in range(3)]},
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

    def test_exact_twenty_three_plus_five_keep_distinct_statuses(self):
        result = qualified._combine_qualified(self.plan, self.current, self.reused)
        self.assertEqual(result["status"], "PASS")
        self.assertEqual(result["counts"]["EXECUTED_PASS"], 23)
        self.assertEqual(result["counts"]["REUSED_VERIFIED_PASS"], 5)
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
        reused = [dict(row) for row in self.reused]
        reused[-1] = dict(reused[0])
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
        self.assertEqual(result["counts"]["EXECUTED_PASS"], 22)
        self.assertEqual(result["counts"]["REUSED_VERIFIED_PASS"], 5)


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


class UI15BuildProvenanceTests(unittest.TestCase):
    """Small offline proof fixtures; no native build or UI execution."""
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.proof = Path(self.temporary.name) / "copied-ui-proof"
        self.proof.mkdir()
        self.packet = self.proof / qualified.PACKET_DIRECTORY
        (self.packet / "objects").mkdir(parents=True)
        self.rows = copy.deepcopy(qualified.RUNTIME_BUILD_PROOFS)
        self.paths = {}
        self.retained = [{"variant": variant, "selector": selector, "status": "REUSED_VERIFIED_PASS",
                          "donor_source_sha": qualified.DONOR_SOURCE,
                          "candidate_source_sha": qualified.UI15_SOURCE}
                         for variant, selector in sorted(qualified.ORIGINAL_REUSED_KEYS)]
        variants = [
            {"id": "iPad-en", "selectors": [row["selector"] for row in self.retained]
             + ["AI_HLYUITests/OfflineBuild/testPad" + str(i) for i in range(6)]},
            {"id": "iPhone-en", "selectors": ["AI_HLYUITests/OfflineBuild/testPhone" + str(i) for i in range(7)]},
            {"id": "iPhone-he", "selectors": ["AI_HLYUITests/OfflineBuild/testPhoneHE" + str(i) for i in range(6)]},
            {"id": "iPad-he", "selectors": ["AI_HLYUITests/OfflineBuild/testPadHE" + str(i) for i in range(7)]},
        ]
        self.plan = {"candidate_source_sha": qualified.UI15_SOURCE,
                     "candidate_tree": qualified.UI15_TREE,
                     "variants": variants, "release_eligible": True, "coverage_gaps": []}
        self.prepared = {"source_sha": qualified.UI15_SOURCE, "source_tree": qualified.UI15_TREE,
                         "prepared_sha256": {"original-file": "a" * 64}}
        self.previous = {
            "source_sha": qualified.UI15_SOURCE, "build_number": "149203",
            "scheme": "HanlinSimulatorAcceptance", "configuration": "Release",
            "managed_wrapper": ["/offline/managed-build", "--"],
            "common_arguments": ["-scheme", "HanlinSimulatorAcceptance", "-configuration", "Release"],
            "managed_plan": {"job_key": "e3550f5715301b02eaed04de",
                             "workspace": qualified.RUNTIME_BUILD_ROOT + "/source"},
            "prepared_inputs": self.prepared,
            "prepared_identity_sha256": gate.digest(json.dumps(self.prepared, sort_keys=True).encode()),
        }
        self.closed = {"owned_process_group_empty": True, "owned_group_status": "CONFIRMED_EMPTY",
                       "forced_kill": False}
        self.bind("plan", self.plan)
        self.bind("execution_inputs", self.previous)
        self.bind("build", {
            "argv": [*self.previous["managed_wrapper"], "xcodebuild", "build-for-testing",
                     *self.previous["common_arguments"], "-destination", "generic/platform=iOS Simulator",
                     "-only-testing:AI_HLYUITests", "-resultBundlePath",
                     qualified.RUNTIME_BUILD_DONOR + "/Build.xcresult"],
            "process_exit_code": 0, "timed_out": False, "termination": self.closed})
        critical = ["HanlinSimulatorAcceptance_iphonesimulator27.2-arm64.xctestrun",
                    "Release-iphonesimulator/AI_Hanlin.app/AI_Hanlin",
                    "Release-iphonesimulator/AI_HLYUITests-Runner.app/PlugIns/AI_HLYUITests.xctest/AI_HLYUITests"]
        critical += ["offline-original-products/" + str(i) for i in range(430)]
        self.bind("custody", {
            "status": "CLOSED_PRODUCTS_CUSTODY_VERIFIED", "source": qualified.UI15_SOURCE,
            "tree": qualified.UI15_TREE, "build_receipt_sha256": self.rows["build"]["sha256"],
            "donor_unchanged": True, "metadata_differences": [],
            "critical_hashes": [{"path": name} for name in critical]})
        pending = [{"variant": variant["id"], "selector": selector, "status": "NOT_RUN"}
                   for variant in self.plan["variants"]
                   for selector in variant["selectors"]
                   if (variant["id"], selector) not in qualified.ORIGINAL_REUSED_KEYS]
        counts = {status: 0 for status in gate.STATUSES}
        counts.update(NOT_RUN=26, REUSED_VERIFIED_PASS=2)
        self.bind("summary", {"status": "BLOCKED", "counts": counts, "cases": pending + self.retained})
        context = {"device_udid": "offline-original-device", "source_sha": qualified.UI15_SOURCE,
                   "build_number": "149203", "xcodebuild_exit_code": 2}
        self.bind("refusal_context", context)
        self.bind("refusal_log", "mac-storage: RuntimeError next phase cannot fit: available_bytes=5585149952 required_bytes=7516192768\n")
        self.bind("refusal_process", {
            "argv": [*self.previous["managed_wrapper"], "xcodebuild", "test-without-building",
                     *self.previous["common_arguments"], "-destination",
                     "platform=iOS Simulator,id=" + context["device_udid"], "-parallel-testing-enabled", "NO",
                     "-resultBundlePath", qualified.RUNTIME_BUILD_DONOR + "/iPad-en/Tests.xcresult",
                     *["-only-testing:" + row["selector"] for row in pending if row["variant"] == "iPad-en"]],
            "process_exit_code": 2, "timed_out": False, "termination": self.closed})
        self.bind("terminal", {
            "source": qualified.UI15_SOURCE, "source_inputs_unchanged": True,
            "status": "RUNNER_FAILED", "runner_exit_code": 1,
            "post_runner_cleanup": {"confirmed_empty": True, "remaining": [], "unresolved_groups": {},
                                    "owned_groups": {"123": {"closed": True, "ambiguous": False}}}})
        for name, value in (("plan.json", self.plan), ("execution-inputs.json", self.previous),
                            ("prepared-inputs.json", self.prepared)):
            gate.write(self.proof / name, value)
        self.receipt = {
            "status": "ORIGINAL_BUILD_REUSED_VERIFIED", "atUTC": "2026-12-06T23:17:49+00:00",
            "source": qualified.UI15_SOURCE, "tree": qualified.UI15_TREE,
            "original_build_receipt": self.rows["build"]["path"],
            "original_build_receipt_sha256": self.rows["build"]["sha256"],
            "original_custody": self.rows["custody"]["path"],
            "original_custody_sha256": self.rows["custody"]["sha256"],
            "critical_products_verified_in_live_and_closed_roots": 433,
            "original_plan_sha256": self.rows["plan"]["sha256"],
            "prepared_identity_sha256": self.previous["prepared_identity_sha256"],
            "new_build_invocations": 0,
            "new_ui_acceptance_claim": "None; 26 original cases remain pending and the exact two previous passes remain distinctly qualified.",
            "pending_native_invocations": 26, "retained_original_invocations": 2,
            "retained_reuse_binding_sha256": qualified.UI15_REUSE_BINDING_SHA256,
            "pre_test_refusal_receipt_sha256": self.rows["refusal_process"]["sha256"],
            "raw_failed_attempt_rewritten": False,
        }
        gate.write(self.proof / "build-reuse.json", self.receipt)
        patcher = mock.patch.object(qualified, "RUNTIME_BUILD_PROOFS", self.rows)
        patcher.start()
        self.addCleanup(patcher.stop)

    def bind(self, name, value):
        raw = value.encode() if isinstance(value, str) else (json.dumps(value, indent=2) + "\n").encode()
        row = self.rows[name]
        old = self.paths.get(row["path"])
        if old is not None:
            old.unlink()
        row.update(sha256=gate.digest(raw), bytes=len(raw))
        target = self.packet / "objects" / row["sha256"]
        target.write_bytes(raw)
        self.paths[row["path"]] = target

    def verify(self):
        objects = {key: gate.read(qualified._plain_file(self.proof, relative))
                   for key, relative in (("plan", "plan.json"),
                       ("execution", "execution-inputs.json"),
                       ("prepared", "prepared-inputs.json"),
                       ("build_reuse", "build-reuse.json"))}
        paths = {**self.paths,
                 qualified.UI15_ROOT + "/build-reuse.json":
                     qualified._plain_file(self.proof, "build-reuse.json"),
                 qualified.UI15_ROOT + "/execution-inputs.json":
                     qualified._plain_file(self.proof, "execution-inputs.json")}
        return qualified._verify_ui15_build_reuse(objects, paths)

    def test_runtime_receipt_authenticates_original_build_without_creating_local_build(self):
        before = (self.proof / "build-reuse.json").read_bytes()
        result = self.verify()
        self.assertEqual(result["original_build_receipt_sha256"], self.rows["build"]["sha256"])
        self.assertEqual(result["original_custody_sha256"], self.rows["custody"]["sha256"])
        self.assertEqual(result["new_build_invocations"], 0)
        self.assertEqual(result["critical_products_qualified_by_original_runtime"], 433)
        self.assertEqual(len(result["original_proofs_sha256"]), 9)
        self.assertEqual((self.proof / "build-reuse.json").read_bytes(), before)
        self.assertFalse((self.proof / "build.log.process.json").exists())
        self.assertFalse((self.proof / "Build.xcresult").exists())

    def test_ui15_receipt_is_required_even_with_an_unrelated_fresh_build_file(self):
        reuse = self.proof / "build-reuse.json"
        raw = reuse.read_bytes()
        reuse.unlink()
        with self.assertRaisesRegex(gate.GateError, "missing"):
            self.verify()
        gate.write(self.proof / "build.log.process.json", {"unrelated_fresh_build_fixture": True})
        with self.assertRaisesRegex(gate.GateError, "missing"):
            self.verify()
        reuse.write_bytes(raw)
        result = self.verify()
        self.assertEqual(result["original_build_source_sha"], qualified.UI15_SOURCE)
        self.assertEqual(result["new_build_invocations"], 0)

    def test_changed_runtime_arguments_prepared_inputs_or_plan_are_rejected(self):
        for name, original, key in (
                ("execution-inputs.json", self.previous, "common_arguments"),
                ("prepared-inputs.json", self.prepared, "prepared_sha256"),
                ("plan.json", self.plan, "candidate_tree")):
            with self.subTest(name=name):
                changed = copy.deepcopy(original)
                changed[key] = ["foreign"] if isinstance(original[key], list) else "foreign"
                gate.write(self.proof / name, changed)
                with self.assertRaisesRegex(gate.GateError, "changed"):
                    self.verify()
                gate.write(self.proof / name, original)

    def test_foreign_receipt_counts_source_type_or_locator_are_rejected(self):
        changes = {"new_build_invocations": False, "pending_native_invocations": 25,
                   "retained_original_invocations": 3, "source": "f" * 40,
                   "original_custody": "/a/different/Mac/custody.json",
                   "critical_products_verified_in_live_and_closed_roots": 432}
        for key, value in changes.items():
            with self.subTest(key=key):
                gate.write(self.proof / "build-reuse.json", {**self.receipt, key: value})
                with self.assertRaisesRegex(gate.GateError, "receipt differs"):
                    self.verify()
        gate.write(self.proof / "build-reuse.json", self.receipt)

    def test_changed_original_proof_and_changed_retained_case_are_rejected(self):
        original = self.paths[self.rows["build"]["path"]]
        raw = original.read_bytes()
        original.write_bytes(b"x" * len(raw))
        with self.assertRaisesRegex(gate.GateError, "build proof changed"):
            self.verify()
        original.write_bytes(raw)
        summary = gate.read(self.paths[self.rows["summary"]["path"]])
        retained = next(row for row in summary["cases"] if row["status"] == "REUSED_VERIFIED_PASS")
        retained["selector"] += "Foreign"
        self.bind("summary", summary)
        with self.assertRaisesRegex(gate.GateError, "retained identities"):
            self.verify()

    def test_original_execution_or_unclosed_process_cannot_be_relabelled_as_pretest(self):
        summary = gate.read(self.paths[self.rows["summary"]["path"]])
        summary["cases"][0]["status"] = "EXECUTED_PASS"
        self.bind("summary", summary)
        with self.assertRaisesRegex(gate.GateError, "executed cases"):
            self.verify()
        summary["cases"][0]["status"] = "NOT_RUN"
        self.bind("summary", summary)
        terminal = gate.read(self.paths[self.rows["terminal"]["path"]])
        terminal["post_runner_cleanup"]["owned_groups"]["123"]["closed"] = False
        self.bind("terminal", terminal)
        with self.assertRaisesRegex(gate.GateError, "did not all close"):
            self.verify()

    def test_portable_layout_requires_all_original_build_objects_and_rejects_extra(self):
        for name in ("reuse-bindings.json", "release-impact.json", "tooling.diff"):
            (self.packet / name).write_text("{}")
        binding = {"proofFiles": list(self.rows.values())}
        result = qualified._proof_layout(self.packet, binding)
        self.assertEqual(set(result), {row["path"] for row in self.rows.values()})
        missing = self.paths[self.rows["terminal"]["path"]]
        raw = missing.read_bytes()
        missing.unlink()
        with self.assertRaisesRegex(gate.GateError, "missing"):
            qualified._proof_layout(self.packet, binding)
        missing.write_bytes(raw)
        (self.packet / "unbound-build.json").write_text("{}")
        with self.assertRaisesRegex(gate.GateError, "unexpected portable"):
            qualified._proof_layout(self.packet, binding)



class CurrentFreshBuildTests(unittest.TestCase):
    """UI17 fresh build has separate provenance and grants no UI credit."""
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.proof = Path(self.temporary.name)
        self.rows = {}
        patcher = mock.patch.object(qualified, "CURRENT_BUILD_PROOFS", self.rows)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.prepared = {"source_sha": qualified.CURRENT_SOURCE,
                         "source_tree": qualified.CURRENT_TREE,
                         "prepared_sha256": {"offline-input": "a" * 64}}
        self.execution = {
            "source_sha": qualified.CURRENT_SOURCE, "build_number": "149203",
            "scheme": "HanlinSimulatorAcceptance", "configuration": "Release",
            "managed_plan": {"job_key": "e3550f5715301b02eaed04de",
                             "workspace": qualified.RUNTIME_BUILD_ROOT + "/source"},
            "managed_wrapper": ["/offline/managed-build", "--"],
            "common_arguments": ["-scheme", "HanlinSimulatorAcceptance", "-configuration", "Release"],
            "prepared_inputs": self.prepared,
            "prepared_identity_sha256": gate.digest(json.dumps(self.prepared, sort_keys=True).encode()),
        }
        self.build = {
            "argv": [*self.execution["managed_wrapper"], "xcodebuild", "build-for-testing",
                     *self.execution["common_arguments"], "-destination",
                     "generic/platform=iOS Simulator", "-only-testing:AI_HLYUITests",
                     "-resultBundlePath", qualified.CURRENT_BUILD_ROOT + "/Build.xcresult"],
            "process_exit_code": 0, "timed_out": False,
            "termination": {"owned_process_group_empty": True,
                            "owned_group_status": "CONFIRMED_EMPTY", "forced_kill": False},
        }
        self.bind("build.log.process.json", self.build)
        self.bind("execution-inputs.json", self.execution)
        self.bind("prepared-inputs.json", self.prepared)

    def bind(self, relative, value):
        raw = (json.dumps(value, indent=2) + "\n").encode()
        (self.proof / relative).write_bytes(raw)
        self.rows[relative] = {"sha256": gate.digest(raw), "bytes": len(raw)}

    def verify(self):
        return qualified._current_build_description(self.proof)

    def test_current_build_is_distinct_from_historical_ui15_and_grants_no_ui_credit(self):
        result = self.verify()
        self.assertEqual(result["source_sha"], qualified.CURRENT_SOURCE)
        self.assertNotEqual(result["source_sha"], qualified.UI15_SOURCE)
        self.assertEqual(result["new_build_invocations"], 1)
        self.assertEqual(result["ui_acceptance_credit"], 0)
        self.assertEqual(result["build_receipt_sha256"], self.rows["build.log.process.json"]["sha256"])

    def test_historical_build_reuse_label_or_dangling_symlink_is_rejected(self):
        path = self.proof / "build-reuse.json"
        for kind in ("file", "symlink"):
            with self.subTest(kind=kind):
                if kind == "file":
                    path.write_text("{}")
                else:
                    path.symlink_to("absent-historical-proof.json")
                with self.assertRaisesRegex(gate.GateError, "genuine fresh build"):
                    self.verify()
                path.unlink()

    def test_failed_timed_out_or_unclosed_current_build_is_rejected(self):
        mutations = (
            ("process_exit_code", 65), ("timed_out", True),
            ("owned_process_group_empty", False), ("owned_group_status", "UNRESOLVED"),
            ("forced_kill", True),
        )
        for key, value in mutations:
            with self.subTest(key=key):
                build = copy.deepcopy(self.build)
                target = build["termination"] if key in build["termination"] else build
                target[key] = value
                self.bind("build.log.process.json", build)
                with self.assertRaisesRegex(gate.GateError, "did not close successfully"):
                    self.verify()
        self.bind("build.log.process.json", self.build)

    def test_foreign_source_tree_arguments_or_prepared_identity_is_rejected(self):
        for change in ("source", "tree", "workspace", "prepared_digest", "arguments"):
            with self.subTest(change=change):
                execution, prepared, build = map(copy.deepcopy, (self.execution, self.prepared, self.build))
                if change == "source":
                    execution["source_sha"] = prepared["source_sha"] = qualified.UI15_SOURCE
                elif change == "tree":
                    prepared["source_tree"] = qualified.UI15_TREE
                elif change == "workspace":
                    execution["managed_plan"]["workspace"] = "/offline/foreign/source"
                elif change == "prepared_digest":
                    execution["prepared_identity_sha256"] = "f" * 64
                else:
                    build["argv"].append("-skip-testing:AI_HLYUITests")
                execution["prepared_inputs"] = prepared
                if change != "prepared_digest":
                    execution["prepared_identity_sha256"] = gate.digest(json.dumps(prepared, sort_keys=True).encode())
                self.bind("build.log.process.json", build)
                self.bind("execution-inputs.json", execution)
                self.bind("prepared-inputs.json", prepared)
                with self.assertRaises(gate.GateError):
                    self.verify()

    def test_changed_missing_or_linked_original_build_bytes_are_rejected(self):
        path = self.proof / "build.log.process.json"
        raw = path.read_bytes()
        path.write_bytes(b"x" * len(raw))
        with self.assertRaisesRegex(gate.GateError, "proof changed"):
            self.verify()
        path.unlink()
        with self.assertRaisesRegex(gate.GateError, "missing"):
            self.verify()
        target = self.proof / "other-build.json"
        target.write_bytes(raw)
        path.symlink_to(target.name)
        with self.assertRaisesRegex(gate.GateError, "symlink"):
            self.verify()


class BranchQualifiedWorkspaceTests(unittest.TestCase):
    """A changed unmounted donor branch cannot be labelled whole-file identical."""
    def setUp(self):
        self.before = ("offline prefix\n" + qualified._HISTORY_ORIGINAL_NAVIGATION + "\noffline suffix\n").encode()
        self.current = ("offline prefix\n" + qualified._HISTORY_WRAPPED_NAVIGATION +
                        "\noffline suffix\n" + qualified._HISTORY_HOST_HELPER).encode()
        self.before_sha, self.after_sha = map(gate.digest, (self.before, self.current))
        for name, value in (("_HISTORY_WORKSPACE_BEFORE", self.before_sha),
                            ("_HISTORY_WORKSPACE_AFTER", self.after_sha)):
            patcher = mock.patch.object(qualified, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        closure = [{"path": "offline/source-" + str(i), "sha256": "a" * 64} for i in range(17)]
        row = {
            "path": qualified._HISTORY_WORKSPACE_PATH,
            "beforeSHA256": self.before_sha, "currentSHA256": self.after_sha,
            "wholeFileByteIdentity": False,
            "entireOriginalReconstructedAfterOnlyDeclaredWrapperAndHelperRemoval": True,
            "nativeFactoryInvokedByRetainedExecutionBranches": False,
            "selectedDonors": [{"selector": selector.removeprefix("AI_HLYUITests/"),
                               "decision": "RETAIN_EXACT_ORIGINAL_INVOCATION"}
                              for _, selector in sorted(qualified.REUSED_KEYS)],
            "mountTrace": copy.deepcopy(qualified._HISTORY_MOUNT_TRACE),
        }
        self.binding = {"branchQualifiedSourceClosure": [row],
                        "unchangedSourceClosure": closure}
        self.impact = {"changedSourceClosure": [copy.deepcopy(row)],
                       "unchangedSourceClosure": copy.deepcopy(closure[:12]),
                       "ui15TestAndHelperClosure": copy.deepcopy(closure[12:])}

    def verify(self, binding=None, impact=None, before=None, current=None):
        return qualified._validate_branch_qualified_workspace(
            self.binding if binding is None else binding,
            self.impact if impact is None else impact,
            self.before if before is None else before,
            self.current if current is None else current)

    def changed_row(self, key, value):
        binding, impact = copy.deepcopy(self.binding), copy.deepcopy(self.impact)
        binding["branchQualifiedSourceClosure"][0][key] = value
        impact["changedSourceClosure"][0][key] = copy.deepcopy(value)
        return binding, impact

    def test_exact_declared_wrapper_reconstructs_the_complete_original_bytes(self):
        self.assertIsNone(self.verify())
        self.assertFalse(self.binding["branchQualifiedSourceClosure"][0]["wholeFileByteIdentity"])

    def test_whole_file_identity_or_executed_native_factory_claim_is_rejected(self):
        for key, value in (("wholeFileByteIdentity", True),
                           ("nativeFactoryInvokedByRetainedExecutionBranches", True),
                           ("entireOriginalReconstructedAfterOnlyDeclaredWrapperAndHelperRemoval", False)):
            with self.subTest(key=key), self.assertRaisesRegex(gate.GateError, "independently qualified"):
                self.verify(*self.changed_row(key, value))

    def test_duplicate_foreign_missing_or_affected_donor_is_rejected(self):
        original = self.binding["branchQualifiedSourceClosure"][0]["selectedDonors"]
        for change in ("duplicate", "foreign", "missing", "affected"):
            selected = copy.deepcopy(original)
            if change == "duplicate":
                selected[-1] = copy.deepcopy(selected[0])
            elif change == "foreign":
                selected[0]["selector"] += "Foreign"
            elif change == "missing":
                selected.pop()
            else:
                selected[0]["decision"] = "AFFECTED_REQUIRES_EXECUTION"
            with self.subTest(change=change), self.assertRaisesRegex(gate.GateError, "branch-qualified donor"):
                self.verify(*self.changed_row("selectedDonors", selected))

    def test_mount_trace_or_unchanged_closure_substitution_is_rejected(self):
        with self.assertRaisesRegex(gate.GateError, "native-mount proof changed"):
            self.verify(*self.changed_row("mountTrace", {"foreign": True}))
        for change in ("duplicate", "workspace", "missing", "sha"):
            binding = copy.deepcopy(self.binding)
            rows = binding["unchangedSourceClosure"]
            if change == "duplicate":
                rows[-1] = copy.deepcopy(rows[0])
            elif change == "workspace":
                rows[-1]["path"] = qualified._HISTORY_WORKSPACE_PATH
            elif change == "missing":
                rows.pop()
            else:
                rows[-1]["sha256"] = "b" * 64
            with self.subTest(change=change), self.assertRaisesRegex(gate.GateError, "Unchanged closure"):
                self.verify(binding=binding)

    def test_unbound_before_or_after_bytes_are_rejected(self):
        for key in ("before", "current"):
            with self.subTest(key=key), self.assertRaisesRegex(gate.GateError, "Unbound Workspace"):
                self.verify(**{key: getattr(self, key) + b"foreign"})

    def test_declared_digest_cannot_hide_an_extra_source_edit_or_wrong_helper(self):
        candidates = (
            b"outside edit\n" + self.current,
            self.current[:-1] + b"wrong helper\n",
            self.current.replace(qualified._HISTORY_WRAPPED_NAVIGATION.encode(),
                                 (qualified._HISTORY_WRAPPED_NAVIGATION * 2).encode(), 1),
        )
        for index, current in enumerate(candidates):
            new_hash = gate.digest(current)
            binding, impact = self.changed_row("currentSHA256", new_hash)
            with self.subTest(index=index), mock.patch.object(qualified, "_HISTORY_WORKSPACE_AFTER", new_hash):
                with self.assertRaisesRegex(gate.GateError, "exact reviewed suffix|outside the reviewed"):
                    self.verify(binding, impact, current=current)


class UI17BindingTests(unittest.TestCase):
    """All95 frozen locators already include the nine historical build proofs."""
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.packet = Path(self.temporary.name)
        (self.packet / "objects").mkdir()
        rows = []
        for index in range(95):
            raw = (json.dumps({"offline_proof": index}) + "\n").encode()
            row = {"path": "/offline/historical/proof-" + str(index) + ".json",
                   "bytes": len(raw), "sha256": gate.digest(raw)}
            (self.packet / "objects" / row["sha256"]).write_bytes(raw)
            rows.append(row)
        self.binding = {
            "schema": "hanlin.original-ui.five-case-two-donor-source-reuse.branch-qualified.v1",
            "candidate": {"source": qualified.CURRENT_SOURCE, "tree": qualified.CURRENT_TREE},
            "donor": {"source": qualified.DONOR_SOURCE},
            "ui15Donor": {"source": qualified.UI15_SOURCE, "root": qualified.UI15_ROOT,
                          "reuse": [{"variant": variant, "selector": selector}
                                    for variant, selector in sorted(qualified.UI15_REUSED_KEYS)]},
            "reuse": [{"variant": variant, "selector": selector}
                      for variant, selector in sorted(qualified.ORIGINAL_REUSED_KEYS)],
            "proofFiles": rows,
        }
        (self.packet / "release-impact.json").write_text("{}")
        (self.packet / "tooling.diff").write_text("offline fixture\n")

    def read_binding(self, binding):
        path = self.packet / "reuse-bindings.json"
        gate.write(path, binding)
        with mock.patch.object(qualified, "BINDING_SHA256", gate.digest(path.read_bytes())):
            return qualified._read_binding(self.packet)

    def test_exact_three_source_binding_and95_unique_objects_remain_one_closure(self):
        binding = self.read_binding(self.binding)
        historical = dict(zip(qualified.RUNTIME_BUILD_PROOFS, binding["proofFiles"][:9]))
        with mock.patch.object(qualified, "RUNTIME_BUILD_PROOFS", historical):
            paths = qualified._proof_layout(self.packet, binding)
        self.assertEqual(len(paths), 95)
        self.assertTrue({row["path"] for row in historical.values()} <= set(paths))

    def test_wrong_source_schema_donor_count_or_duplicate_selection_is_rejected(self):
        for change in ("current", "original", "ui15", "schema", "count", "selection"):
            binding = copy.deepcopy(self.binding)
            if change == "current":
                binding["candidate"]["source"] = "f" * 40
            elif change == "original":
                binding["donor"]["source"] = "f" * 40
            elif change == "ui15":
                binding["ui15Donor"]["source"] = "f" * 40
            elif change == "schema":
                binding["schema"] = "foreign"
            elif change == "count":
                binding["proofFiles"].pop()
            else:
                binding["ui15Donor"]["reuse"][-1] = copy.deepcopy(binding["ui15Donor"]["reuse"][0])
            with self.subTest(change=change), self.assertRaises(gate.GateError):
                self.read_binding(binding)



class WorkspaceGitBlobTests(unittest.TestCase):
    """The real Git CLI receives a revision:path blob request, preserving bytes."""
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.repo = Path(self.temporary.name)
        self.git("init", "-q")
        self.git("config", "user.email", "offline-verifier@example.invalid")
        self.git("config", "user.name", "Offline workspace fixture")
        self.relative = "Sources/Workspace.swift"
        self.path = self.repo / self.relative
        self.path.parent.mkdir()
        self.before = "// מקור\r\nstruct Workspace {}\n".encode()
        self.current = "// מקור\r\nstruct Workspace { let wrapped = true }\n".encode()
        self.path.write_bytes(self.before)
        donor = self.commit("original donor")
        (self.repo / "Unrelated.txt").write_text("UI15 fixture\n")
        ui15 = self.commit("second donor with same workspace bytes")
        (self.repo / "Unrelated.txt").write_text("pre-wrapper fixture\n")
        predecessor = self.commit("last unwrapped workspace")
        self.path.write_bytes(self.current)
        current = self.commit("candidate wrapper fixture")
        for name, value in (("DONOR_SOURCE", donor), ("UI15_SOURCE", ui15),
                            ("WORKSPACE_UNWRAPPED_SOURCE", predecessor),
                            ("CURRENT_SOURCE", current),
                            ("_HISTORY_WORKSPACE_PATH", self.relative)):
            patcher = mock.patch.object(qualified, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.repo), *args],
                                       stderr=subprocess.PIPE).decode().strip()

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-qm", message)
        return self.git("rev-parse", "HEAD")

    def test_real_git_returns_exact_before_and_current_bytes_across_four_revisions(self):
        original, current = qualified._workspace_branch_bytes(self.repo)
        self.assertEqual(original, self.before)
        self.assertEqual(current, self.current)
        self.assertNotEqual(original, current)

    def test_any_declared_before_revision_with_changed_bytes_is_rejected(self):
        for name in ("DONOR_SOURCE", "UI15_SOURCE", "WORKSPACE_UNWRAPPED_SOURCE"):
            with self.subTest(name=name), mock.patch.object(qualified, name, qualified.CURRENT_SOURCE):
                with self.assertRaisesRegex(gate.GateError, "before-image differs"):
                    qualified._workspace_branch_bytes(self.repo)



class ShallowSourceClosureTests(unittest.TestCase):
    """A fresh shallow consumer materializes every declared source before validation."""
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.producer = self.root / "producer"
        self.producer.mkdir()
        self.git(self.producer, "init", "-q", "--initial-branch=main")
        self.git(self.producer, "config", "user.email", "offline-verifier@example.invalid")
        self.git(self.producer, "config", "user.name", "Offline shallow fixture")
        self.relative = "Sources/Workspace.swift"
        path = self.producer / self.relative
        path.parent.mkdir()
        self.before = b"struct Workspace {}\n"
        self.current = b"struct Workspace { let wrapped = true }\n"
        path.write_bytes(self.before)
        donor = self.commit("original donor")
        other = self.producer / "Unrelated.txt"
        other.write_text("UI15 fixture\n")
        ui15 = self.commit("second donor")
        other.write_text("pre-wrapper fixture\n")
        predecessor = self.commit("declared unwrapped preimage")
        path.write_bytes(self.current)
        current = self.commit("UI candidate")
        (self.producer / "ReleaseTool.py").write_text("# isolated release fixture\n")
        self.release = self.commit("release")
        self.remote = self.root / "remote.git"
        self.repo = self.root / "consumer"
        subprocess.check_output(["git", "clone", "--quiet", "--bare",
                                 str(self.producer), str(self.remote)], stderr=subprocess.PIPE)
        subprocess.check_output(["git", "clone", "--quiet", "--depth=1", "--no-tags",
                                 self.remote.as_uri(), str(self.repo)], stderr=subprocess.PIPE)
        for name, value in (("DONOR_SOURCE", donor), ("UI15_SOURCE", ui15),
                            ("WORKSPACE_UNWRAPPED_SOURCE", predecessor),
                            ("CURRENT_SOURCE", current),
                            ("_HISTORY_WORKSPACE_PATH", self.relative)):
            patcher = mock.patch.object(qualified, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.predecessor = predecessor

    def git(self, repo, *args):
        return subprocess.check_output(["git", "-C", str(repo), *args],
                                       stderr=subprocess.PIPE).decode().strip()

    def commit(self, message):
        self.git(self.producer, "add", "-A")
        self.git(self.producer, "commit", "-qm", message)
        return self.git(self.producer, "rev-parse", "HEAD")

    def test_release_entrypoint_fetches_the_declared_workspace_preimage_in_a_shallow_clone(self):
        self.assertEqual(self.git(self.repo, "rev-parse", "--is-shallow-repository"), "true")
        absent = subprocess.run(["git", "-C", str(self.repo), "cat-file", "-e",
                                 self.predecessor + "^{commit}"], capture_output=True)
        self.assertNotEqual(absent.returncode, 0)

        class SourceValidationReached(Exception):
            pass

        def next_validation_boundary(repo, current, source, paths):
            # Real source requests run after the real exact-commit fetches.
            self.assertEqual(qualified._workspace_branch_bytes(repo), (self.before, self.current))
            self.assertEqual(current, qualified.CURRENT_SOURCE)
            self.assertEqual(source, self.release)
            raise SourceValidationReached()

        with mock.patch.object(qualified, "_describe_tooling_delta",
                               side_effect=next_validation_boundary) as boundary:
            with self.assertRaises(SourceValidationReached):
                qualified._release_impact(self.repo, self.repo / "unused-proof", self.release)
            boundary.assert_called_once()
        self.assertEqual(self.git(self.repo, "cat-file", "-t", self.predecessor), "commit")

    def test_unavailable_declared_preimage_stops_before_release_source_validation(self):
        with mock.patch.object(qualified, "WORKSPACE_UNWRAPPED_SOURCE", "f" * 40):
            with mock.patch.object(qualified, "_describe_tooling_delta") as boundary:
                with self.assertRaises(subprocess.CalledProcessError):
                    qualified._release_impact(self.repo, self.repo / "unused-proof", self.release)
                boundary.assert_not_called()


if __name__ == "__main__":
    unittest.main()
