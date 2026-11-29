#!/usr/bin/env python3
"""Portable proof-contract fixtures; never executes Node, npm or Apple builds."""
import ast
import copy
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch
import zipfile

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import host_test_proof as proof


def passed_log(count, *, cli=False):
    names = [proof.CLI_CASE] if cli else [f"fixture case {index}" for index in range(count)]
    return "\n".join([*(f"✔ {name} (1.0ms)" for name in names), f"ℹ tests {count}",
                      "ℹ suites 0", f"ℹ pass {count}", "ℹ fail 0", "ℹ cancelled 0",
                      "ℹ skipped 0", "ℹ todo 0", "ℹ duration_ms 1.0", ""])


def sdk():
    names = sorted(proof.DOCUMENTATION_DRIFT) + ["original/engine.js", "types/index.d.ts"]
    return {"schemaVersion": 1, "upstreams": {"engine": "original-commit"},
            "compiler": "pinned", "sourceInputs": [{"path": "source.swift"}],
            "inputSHA256": "original-input", "files": [
                {"path": name, "bytes": 3, "sha256": proof.digest(b"one")} for name in names]}


class SummariesAndPayload(unittest.TestCase):
    def test_original_host_count_is_exactly_179(self):
        raw = "> node --test Tests/*.test.mjs\n" + passed_log(179)
        self.assertEqual(proof.host_summary(raw)["counts"]["tests"], 179)
        for altered in [raw.replace("ℹ tests 179", "ℹ tests 153"), raw + "ℹ pass 179\n",
                        raw.replace("ℹ skipped 0", "ℹ skipped 1"),
                        raw.replace("ℹ cancelled 0", "ℹ cancelled 1"),
                        raw.replace("fixture case 178", "fixture case 177"),
                        raw.replace("> node --test Tests/*.test.mjs\n", "")]:
            with self.subTest(altered=altered[-100:]), self.assertRaises(ValueError):
                proof.host_summary(altered)

    def test_only_documentation_payload_and_inventory_hash_can_drift(self):
        original = sdk()
        current = copy.deepcopy(original)
        current["inputSHA256"] = "current-input"
        current["sourceInputs"].append({"path": "changed-native.swift"})
        for row in current["files"]:
            if row["path"] in proof.DOCUMENTATION_DRIFT:
                row.update(bytes=4, sha256=proof.digest(b"next"))
        proof.same_sdk(original, current)
        for property_name in ("upstreams", "compiler"):
            altered = copy.deepcopy(current)
            altered[property_name] = "changed"
            with self.subTest(property_name=property_name), self.assertRaises(ValueError):
                proof.same_sdk(original, altered)
        for name in ("original/engine.js", "types/index.d.ts"):
            altered = copy.deepcopy(current)
            next(row for row in altered["files"] if row["path"] == name)["sha256"] = "changed"
            with self.subTest(name=name), self.assertRaises(ValueError):
                proof.same_sdk(original, altered)

    def test_sdk_payload_inventory_changes_or_duplicates_are_ineligible(self):
        for rows in [sdk()["files"][:-1], sdk()["files"] + [sdk()["files"][0]]]:
            altered = sdk()
            altered["files"] = rows
            with self.assertRaises(ValueError):
                proof.same_sdk(sdk(), altered)

    def test_non_sdk_payload_matches_find_regular_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name in ("main.mjs", ".hidden", "node_modules/pkg/index.js", "Tests/test.mjs", "MiniAppSDK/a"):
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(name)
            (root / "node_modules/tool").symlink_to(root / "main.mjs")
            actual = proof.disk_payload(root)
            self.assertEqual(set(actual), {"main.mjs", ".hidden", "node_modules/pkg/index.js"})
            packed_bytes = io.BytesIO()
            with zipfile.ZipFile(packed_bytes, "w") as packed:
                for name in actual:
                    packed.write(root / name, "./" + name)
                packed.writestr("MiniAppSDK/ignored", "new-sdk")
            with zipfile.ZipFile(packed_bytes) as packed:
                self.assertEqual(proof.zip_payload(packed), actual)

    def test_mac_node_and_python_must_all_match(self):
        actual = {"platform": "macOS 27.0.1 arm64 Xcode 27.2", "node": {
            "platform": "darwin", "arch": "arm64", "versions": {"node": "24.5.0", "v8": "fixed"}},
            "pythonPath": "/fixed/python3", "pythonVersion": "Python 3.12.10", "longJobs": True}
        preflight = actual["platform"] + "\n/fixed/python3\nPython 3.12.10\n"
        producer = {"node": actual["node"], "longJobs": True}
        proof.same_runtime(preflight, producer, actual)
        for name, value in [("platform", "Xcode 27.0"), ("pythonPath", "/different/python3"),
                            ("pythonVersion", "Python 3.12.11")]:
            changed = copy.deepcopy(actual)
            changed[name] = value
            with self.subTest(name=name), self.assertRaises(ValueError):
                proof.same_runtime(preflight, producer, changed)
        changed = copy.deepcopy(actual)
        changed["node"]["versions"]["v8"] = "different"
        with self.assertRaises(ValueError):
            proof.same_runtime(preflight, producer, changed)


class SourceClosure(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.root_patch = patch.object(proof, "ROOT", self.root)
        self.root_patch.start()
        self.addCleanup(self.root_patch.stop)
        self.git("init", "-q")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "user.name", "Proof fixture")
        for name in (*proof.FILES, proof.HOST + "/Tests/Fixtures/node_modules/pkg/index.js",
                     proof.DIRECTORIES[1] + "/fixture.json"):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(name + "\n")
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, stderr=subprocess.STDOUT, text=True).strip()

    def test_tracked_node_modules_fixture_is_bound(self):
        inputs = proof.source_inputs(materialized=True)
        name = proof.HOST + "/Tests/Fixtures/node_modules/pkg/index.js"
        self.assertIn(name, inputs)
        (self.root / name).write_text("changed fixture")
        with self.assertRaisesRegex(ValueError, "differs from Git"):
            proof.source_inputs(materialized=True)

    def test_missing_or_untracked_source_cannot_reuse(self):
        name = proof.FILES[0]
        (self.root / name).unlink()
        with self.assertRaises(ValueError):
            proof.source_inputs(materialized=True)
        self.git("checkout", "--", name)
        (self.root / proof.HOST / "extra.mjs").write_text("untracked")
        with self.assertRaisesRegex(ValueError, "Untracked"):
            proof.source_inputs(materialized=True)

    def test_changed_committed_fixture_changes_complete_identity(self):
        original = proof.source_inputs()
        (self.root / proof.DIRECTORIES[1] / "fixture.json").write_text("new fixture")
        self.git("add", ".")
        self.git("commit", "-qm", "new fixture")
        self.assertNotEqual(original, proof.source_inputs(materialized=True))


class EvidenceContract(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.evidence = self.root / "build/app-split-evidence"
        self.evidence.mkdir(parents=True)
        self.work = self.root / "work"
        (self.work / "Tests").mkdir(parents=True)
        (self.work / "node_modules").mkdir()
        for name in ("miniapp-authoring.mjs", "Tests/miniapp-authoring.test.mjs", "Tests/package-lifecycle.test.mjs"):
            (self.work / name).write_text(name)
        (self.work / "MiniAppSDK").mkdir()
        proof.write(self.work / "MiniAppSDK/miniapp-sdk.json", sdk())
        self.binding = {"sourceCommit": "current-source", "sourceTree": "current-tree", "runID": "999",
                        "runAttempt": "1", "sourceInputs": {"source": "same"}, "inputSHA256": "input"}
        self.runtime = {"platform": "authenticated-runtime"}
        self.validators = [{"path": "helper", "sha256": "validator", "bytes": 1}]
        for patcher in [patch.object(proof, "ROOT", self.root), patch.object(proof, "evidence", return_value=self.evidence),
                        patch.object(proof, "current_binding", side_effect=lambda: copy.deepcopy(self.binding)),
                        patch.object(proof, "runtime", side_effect=lambda: copy.deepcopy(self.runtime)),
                        patch.object(proof, "validators", side_effect=lambda: copy.deepcopy(self.validators)),
                        patch.dict(os.environ, {"RUNNER_TEMP": str(self.root), "HOST_PREREQUISITES_DEFERRED": "true"})]:
            patcher.start()
            self.addCleanup(patcher.stop)
        origin = self.evidence / "host179-origin/46198966816/1"
        origin.mkdir(parents=True)
        producer = {"repository": "owner/repository", "runID": "46198966816", "runAttempt": "1",
                    "sourceCommit": "original-source", "sourceTree": "original-tree",
                    "hostArchive": {"bytes": 100, "sha256": "original-archive"}}
        raw = {"host-sdk-producer.json": producer, "host-metadata.json": {"archiveSha256": "original-archive"},
               "origin-run.json": {"id": 46198966816, "run_attempt": 1, "head_sha": "original-source",
                                   "head_repository": {"full_name": "owner/repository"}, "conclusion": "failure"},
               "origin-job.json": {"id": 123}, "origin-artifact.json": {"id": 456, "size_in_bytes": 1000, "digest": "sha256:original-artifact"},
               "miniapp-sdk.json": sdk()}
        for name, value in raw.items():
            proof.write(origin / name, value)
        logs = {"native-dependencies.log": "> node --test Tests/*.test.mjs\n" + passed_log(179),
                "package-lifecycle.log": passed_log(7), "miniapp-cli-relocation.log": passed_log(1, cli=True)}
        for name, value in logs.items():
            (origin / name).write_text(value)
        proof.write(origin / "host-payload.json", proof.disk_payload(self.work))
        self.pending = {"schemaVersion": 2, "status": "ELIGIBLE_PENDING_DEPENDENCY_CHECK",
                        "validatorSources": self.validators, "currentSourceBinding": copy.deepcopy(self.binding),
                        "runtime": self.runtime, "raw": {name: proof.record(origin / name) for name in [*raw, *logs]},
                        "hostPayload": proof.record(origin / "host-payload.json"),
                        "origin": {"repository": "owner/repository", "runID": "46198966816", "runAttempt": "1",
                                   "sourceCommit": "original-source", "sourceTree": "original-tree", "jobID": 123,
                                   "workflowConclusion": "failure", "hostPhaseConclusion": "success", "artifactID": 456,
                                   "artifactBytes": 1000, "artifactSHA256": "original-artifact", "hostArchive": producer["hostArchive"]},
                        "results": {"host": proof.host_summary(logs["native-dependencies.log"]),
                                    "lifecycle": proof.summary(logs["package-lifecycle.log"], 7),
                                    "relocatedCLI": proof.summary(logs["miniapp-cli-relocation.log"], 1)}}
        self.path = self.evidence / "host179-source-proof.json"
        proof.write(self.path, self.pending)
        proof.write(self.evidence / "host179-prerequisites-deferred.json", {"proof": proof.record(self.path)})
        self.calls = []

    def logged(self, argv, cwd, path, environment=None):
        self.calls.append((argv, cwd, environment))
        if argv == ["npm", "test"]:
            raw = passed_log(179)
        elif "--test-name-pattern=" + proof.CLI_CASE in argv:
            self.assertNotEqual(cwd, self.work)
            self.assertTrue((cwd / "miniapp-authoring.mjs").is_file())
            self.assertTrue((cwd / "node_modules").is_symlink())
            self.assertEqual(environment["HANLIN_MINIAPP_REPOSITORY_ROOT"], str(self.root))
            self.assertNotIn("HANLIN_AUTHORING_TYPESCRIPT", environment)
            raw = passed_log(1, cli=True)
        else:
            self.assertEqual(argv, ["node", "--test", str(self.work / "Tests/package-lifecycle.test.mjs")])
            raw = passed_log(7)
        path.write_text(raw)
        return raw

    def run_tests(self):
        with patch.object(proof, "run_logged", side_effect=self.logged), redirect_stdout(io.StringIO()):
            proof.run_tests(self.work)
        return json.loads((self.evidence / "host-test-evidence.json").read_text())

    def assert_fallback(self):
        result = self.run_tests()
        self.assertEqual([call[0][0] for call in self.calls], ["node", "node", "npm"])
        self.assertEqual(result["status"], "EXECUTED_PASS")
        self.assertIs(result["executedCurrentHostTests"], True)
        self.assertEqual(json.loads((self.evidence / "host179-eligibility.json").read_text())["status"], "INVALIDATED")

    def packed_metadata(self):
        root = self.root / "build/runtime-host"
        root.mkdir(parents=True)
        archive = root / "RuntimeHostResources.zip"
        with zipfile.ZipFile(archive, "w") as packed:
            for name in proof.disk_payload(self.work):
                packed.write(self.work / name, name)
            packed.write(self.work / "MiniAppSDK/miniapp-sdk.json", "MiniAppSDK/miniapp-sdk.json")
        result = json.loads((self.evidence / "host-test-evidence.json").read_text())
        metadata = {"archiveSha256": proof.digest(archive.read_bytes()), "tests": "passed", "jitlessArchiveSmoke": "passed",
                    "hostTests": result["status"], "hostTestEvidence": proof.record(self.evidence / "host-test-evidence.json")}
        path = root / "host-metadata.json"
        proof.write(path, metadata)
        return path

    def test_eligible_reuse_preserves_failed_origin_and_does_not_execute(self):
        proof.validate_source_proof(self.pending)
        result = self.run_tests()
        self.assertEqual(self.calls, [])
        self.assertEqual(result["status"], "REUSED_VERIFIED_PASS")
        self.assertIs(result["executedCurrentHostTests"], False)
        self.assertEqual(result["origin"]["workflowConclusion"], "failure")
        self.assertEqual(result["origin"]["runID"], "46198966816")
        receipt = proof.verify_metadata(self.packed_metadata())
        self.assertEqual(receipt["counts"]["host"]["tests"], 179)
        self.assertEqual(receipt["currentRunID"], "999")

    def test_each_original_identity_is_cross_bound_to_raw_authority(self):
        for key in self.pending["origin"]:
            changed = copy.deepcopy(self.pending)
            changed["origin"][key] = ({"bytes": 101, "sha256": "tampered"} if key == "hostArchive" else "tampered")
            with self.subTest(key=key), self.assertRaises(ValueError):
                proof.validate_source_proof(changed)

    def test_raw_proof_mutation_fails_its_hash(self):
        path = proof.inside(self.pending["raw"]["native-dependencies.log"]["path"])
        path.write_text(path.read_text() + "changed")
        with self.assertRaisesRegex(ValueError, "Proof file changed"):
            proof.validate_source_proof(self.pending)

    def test_missing_pending_proof_executes_all_deferred_commands(self):
        self.path.unlink()
        self.assert_fallback()

    def test_malformed_pending_proof_executes_all_deferred_commands(self):
        self.path.write_text("{malformed")
        proof.write(self.evidence / "host179-prerequisites-deferred.json", {"proof": proof.record(self.path)})
        self.assert_fallback()

    def test_changed_pending_proof_fails_the_early_lookup_seal(self):
        self.path.write_text(self.path.read_text() + "\n")
        self.assert_fallback()

    def test_missing_deferred_marker_executes_all_deferred_commands(self):
        (self.evidence / "host179-prerequisites-deferred.json").unlink()
        self.assert_fallback()

    def test_prepared_dependency_change_executes_all_deferred_commands(self):
        (self.work / "node_modules/new.js").write_text("dependency changed")
        self.assert_fallback()

    def test_prepared_original_sdk_type_change_executes_all_deferred_commands(self):
        changed = sdk()
        changed["files"][-1]["sha256"] = "different"
        proof.write(self.work / "MiniAppSDK/miniapp-sdk.json", changed)
        self.assert_fallback()

    def test_no_defer_executes_npm_with_already_executed_prerequisites(self):
        os.environ["HOST_PREREQUISITES_DEFERRED"] = "false"
        (self.evidence / "package-lifecycle.log").write_text(passed_log(7))
        (self.evidence / "miniapp-cli-relocation.log").write_text(passed_log(1, cli=True))
        result = self.run_tests()
        self.assertEqual([call[0] for call in self.calls], [["npm", "test"]])
        self.assertEqual(result["status"], "EXECUTED_PASS")
        self.assertEqual(proof.verify_metadata(self.packed_metadata())["status"], "EXECUTED_PASS")

    def test_current_source_run_attempt_helper_and_runtime_invalidate_reuse(self):
        self.run_tests()
        metadata = self.packed_metadata()
        for key in ("sourceCommit", "sourceTree", "runID", "runAttempt", "inputSHA256"):
            previous = self.binding[key]
            self.binding[key] = "changed"
            with self.subTest(key=key), self.assertRaises(ValueError):
                proof.verify_metadata(metadata)
            self.binding[key] = previous
        self.validators.append({"path": "contract-changed"})
        with self.assertRaises(ValueError):
            proof.verify_metadata(metadata)
        self.validators.pop()
        self.runtime["platform"] = "different"
        with self.assertRaises(ValueError):
            proof.verify_metadata(metadata)

    def test_pending_status_cannot_be_accepted_as_final(self):
        self.run_tests()
        result_path = self.evidence / "host-test-evidence.json"
        result = json.loads(result_path.read_text())
        result["status"] = "ELIGIBLE_PENDING_DEPENDENCY_CHECK"
        proof.write(result_path, result)
        with self.assertRaisesRegex(ValueError, "provenance"):
            proof.verify_metadata(self.packed_metadata())

    def test_final_reuse_cannot_claim_current_host_execution(self):
        self.run_tests()
        result_path = self.evidence / "host-test-evidence.json"
        result = json.loads(result_path.read_text())
        result["executedCurrentHostTests"] = True
        proof.write(result_path, result)
        with self.assertRaisesRegex(ValueError, "original execution"):
            proof.verify_metadata(self.packed_metadata())

    def test_final_packed_archive_mutation_is_rejected(self):
        self.run_tests()
        metadata = self.packed_metadata()
        archive = metadata.parent / "RuntimeHostResources.zip"
        archive.write_bytes(archive.read_bytes() + b"changed")
        with self.assertRaisesRegex(ValueError, "archive changed"):
            proof.verify_metadata(metadata)

    def test_failed_fallback_prerequisite_prevents_a_final_pass(self):
        self.path.unlink()
        with patch.object(proof, "run_logged", side_effect=subprocess.CalledProcessError(1, "node")):
            with self.assertRaises(subprocess.CalledProcessError):
                proof.run_tests(self.work)
        self.assertFalse((self.evidence / "host-test-evidence.json").exists())


if __name__ == "__main__":
    unittest.main()
