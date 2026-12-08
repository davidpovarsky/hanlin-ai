"""Adversarial local source-continuation evidence controls; no native build claims."""

import copy
import gzip
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[3]
loader = importlib.util.spec_from_file_location("local_source_poc", ROOT / "Scripts/Runtime/swipterm-source-poc.py")
poc = importlib.util.module_from_spec(loader)
loader.loader.exec_module(poc)


class LocalContinuationTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-local-origin-test-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.source, self.incoming, self.output = (self.root / name for name in ("source", "incoming", "evidence"))
        self.source.mkdir()
        self.source_files = {"go.mod": b"module original.fixture\ngo 1.26.8\n", "go.sum": b"fixture checksum\n",
                             "LICENSE": b"original source license fixture\n", "empty": b""}
        for name, data in self.source_files.items():
            (self.source / name).write_bytes(data)
        self.spec = {"schemaVersion": 1, "sourceRevision": poc.SOURCE,
                     "localRunID": "hanlin-local-fixture-20261208", "executorID": "host_0123456789abcdef",
                     "controllerRevision": "b" * 40, "controllerHelperSHA256": "c" * 64,
                     "source": str(self.source), "output": str(self.output), "inputRoot": str(self.incoming),
                     "origin": {"repository": poc.HANLIN_REPOSITORY, "workflowPath": poc.SOURCE_WORKFLOW,
                                "headSHA": "a" * 40, "runID": 1234, "attempt": 1, "workflowID": 99},
                     "artifacts": {}}
        self.execution = poc.origin_identity(self.spec)
        self.metadata = {
            "run": {"id": 1234, "run_attempt": 1, "head_sha": "a" * 40, "path": poc.SOURCE_WORKFLOW,
                    "workflow_id": 99, "event": "workflow_dispatch", "status": "completed", "conclusion": "failure",
                    "repository": {"id": 42, "full_name": poc.HANLIN_REPOSITORY}},
            "source": {"sha": poc.SOURCE, "tree": {"sha": "d" * 40}},
            "jobs": {"total_count": 2, "jobs": []},
        }
        for index, stage in enumerate(("guest", "kernel")):
            stage_dir = self.incoming / stage
            stage_dir.mkdir(parents=True)
            files = {}
            for name in poc.OUTPUTS[stage]:
                path = stage_dir / "payload" / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(("original output fixture " + name).encode())
                files[name] = poc.digest(path)
            raw = io.BytesIO()
            with tarfile.open(fileobj=raw, mode="w:gz") as archive:
                for name, data in self.source_files.items():
                    member = tarfile.TarInfo(name)
                    member.size = len(data)
                    archive.addfile(member, io.BytesIO(data))
            archive = stage_dir / ("source/SwiptermKit-" + poc.SOURCE + ".tar.gz")
            archive.parent.mkdir()
            archive.write_bytes(raw.getvalue())
            row = {"stage": stage, "sourceRevision": poc.SOURCE, "execution": self.execution,
                   "goVersion": poc.GO, "distributionAllowed": False, "sourceArchive": poc.digest(archive),
                   "goMod": poc.digest(self.source / "go.mod"), "goSum": poc.digest(self.source / "go.sum")}
            poc.write_json(stage_dir / "preflight.json", row)
            poc.write_json(stage_dir / "receipt.json", {**row, "status": "BUILT", "producerOutcome": "success", "outputs": files})
            (stage_dir / "toolchain.log").write_text("original toolchain fixture\n")
            self.repack(stage, index + 10)
            self.metadata["jobs"]["jobs"].append({"name": "Original SwiptermKit " + stage + " source producer",
                "status": "completed", "conclusion": "success", "run_id": 1234, "run_attempt": 1, "head_sha": "a" * 40})
        self.environment = patch.dict(os.environ, {}, clear=True)
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.context = patch.object(poc, "LOCAL_CONTEXT", None)
        self.context.start()
        self.addCleanup(self.context.stop)
        self.git = patch.object(poc, "run", side_effect=self.git_read)
        self.git.start()
        self.addCleanup(self.git.stop)

    def git_read(self, argv, cwd=None, **kwargs):
        if argv == ["git", "ls-files", "-z"]:
            return "\0".join(self.source_files) + "\0"
        if argv == ["git", "ls-files", "--others", "-z"]:
            return ""
        raise AssertionError("Unexpected command in fixture-only test: " + repr(argv))

    def repack(self, stage, identifier=None):
        container = self.incoming / (stage + "-artifact.zip")
        with zipfile.ZipFile(container, "w") as bundle:
            for path in sorted((self.incoming / stage).rglob("*")):
                if path.is_file():
                    bundle.write(path, str(path.relative_to(self.incoming / stage)))
        item = {"id": identifier or self.spec["artifacts"][stage]["id"], **poc.digest(container)}
        self.spec["artifacts"][stage] = item
        self.metadata[stage] = {"id": item["id"], "name": "linux-source-" + stage + "-1234-1",
            "size_in_bytes": item["sizeBytes"], "digest": "sha256:" + item["sha256"], "expired": False,
            "workflow_run": {"id": 1234, "head_sha": "a" * 40, "repository_id": 42, "head_repository_id": 42}}

    def edit_stage(self, stage, filename, edit):
        path = self.incoming / stage / filename
        value = json.loads(path.read_text())
        edit(value)
        poc.write_json(path, value)

    def authenticate(self):
        poc.validate_local_spec(self.spec, self.source, self.output)
        poc.validate_origin_api(self.spec, self.metadata)
        return poc.authenticate_containers(self.spec, self.source)

    def test_exact_origin_containers_and_all_four_outputs_are_qualified(self):
        result = self.authenticate()
        self.assertEqual(set(result), {"guest", "kernel"})
        self.assertEqual(sum(len(item["outputs"]) for item in result.values()), 4)
        self.assertEqual(list(self.output.rglob("*")), [])
        self.assertEqual(self.metadata["run"]["conclusion"], "failure")

    def test_failed_overall_workflow_does_not_erase_successful_linux_origin(self):
        self.authenticate()
        self.assertEqual(self.metadata["run"]["conclusion"], "failure")
        for name in ("GITHUB_RUN_ID", "GITHUB_SHA", "GITHUB_ACTIONS", "GITHUB_TOKEN"):
            with self.subTest(name=name), patch.dict(os.environ, {name: "fixture only"}):
                with self.assertRaisesRegex(poc.EvidenceError, "GitHub execution environment"):
                    self.authenticate()

    def test_wrong_origin_repository_workflow_attempt_head_or_run_is_rejected(self):
        original = copy.deepcopy(self.metadata)
        for key, value in (("id", 999), ("run_attempt", 2), ("head_sha", "e" * 40),
                           ("path", ".github/workflows/unreviewed.yml"), ("workflow_id", 111),
                           ("event", "push"), ("repository", {"id": 42, "full_name": "untrusted/repo"})):
            with self.subTest(key=key):
                self.metadata = copy.deepcopy(original)
                self.metadata["run"][key] = value
                with self.assertRaisesRegex(poc.EvidenceError, "workflow run and attempt"):
                    self.authenticate()

    def test_wrong_official_source_api_identity_is_rejected(self):
        self.metadata["source"]["sha"] = "e" * 40
        with self.assertRaisesRegex(poc.EvidenceError, "original producer source"):
            self.authenticate()

    def test_missing_duplicate_failed_or_cross_attempt_linux_job_is_rejected(self):
        original = copy.deepcopy(self.metadata["jobs"])
        for case in ("missing", "duplicate", "failed", "attempt"):
            with self.subTest(case=case):
                jobs = self.metadata["jobs"] = copy.deepcopy(original)
                if case == "missing":
                    jobs["jobs"].pop()
                elif case == "duplicate":
                    jobs["jobs"].append(copy.deepcopy(jobs["jobs"][0]))
                else:
                    jobs["jobs"][0]["conclusion" if case == "failed" else "run_attempt"] = "failure" if case == "failed" else 2
                jobs["total_count"] = len(jobs["jobs"])
                with self.assertRaises(poc.EvidenceError):
                    self.authenticate()

    def test_api_digest_artifact_id_name_size_and_repository_must_match(self):
        original = copy.deepcopy(self.metadata["guest"])
        for key, value in (("digest", "sha256:" + "f" * 64), ("id", 999), ("size_in_bytes", 1),
                           ("expired", True), ("name", "linux-source-guest-1234-2"),
                           ("workflow_run", {**original["workflow_run"], "repository_id": 999})):
            with self.subTest(key=key):
                self.metadata["guest"] = {**copy.deepcopy(original), key: value}
                with self.assertRaisesRegex(poc.EvidenceError, "artifact origin or immutable container digest"):
                    self.authenticate()

    def test_changed_container_is_rejected_even_with_unchanged_selected_payloads(self):
        with (self.incoming / "guest-artifact.zip").open("ab") as stream:
            stream.write(b"unreviewed appended bytes")
        with self.assertRaisesRegex(poc.EvidenceError, "container digest mismatch"):
            self.authenticate()

    def test_extracted_receipt_and_payload_must_match_the_original_container(self):
        self.edit_stage("guest", "receipt.json", lambda row: row.update(status="FAILED"))
        with self.assertRaisesRegex(poc.EvidenceError, "differs from authenticated container"):
            self.authenticate()

    def test_self_consistent_tampered_payload_cannot_change_authenticated_container(self):
        path = self.incoming / "kernel/payload/build/vmlinux"
        path.write_bytes(b"tampered kernel fixture")
        self.edit_stage("kernel", "receipt.json", lambda row: row["outputs"].update({"build/vmlinux": poc.digest(path)}))
        with self.assertRaises(poc.EvidenceError):
            self.authenticate()

    def test_failed_or_partial_payload_is_rejected_even_if_container_digest_is_reanchored(self):
        self.edit_stage("kernel", "receipt.json", lambda row: row["outputs"].pop("build/modules.cpio"))
        self.repack("kernel")
        with self.assertRaisesRegex(poc.EvidenceError, "failed or partial"):
            self.authenticate()

    def test_wrong_receipt_source_or_ci_identity_cannot_be_reanchored(self):
        self.edit_stage("guest", "receipt.json", lambda row: row.update(sourceRevision="f" * 40))
        self.repack("guest")
        with self.assertRaisesRegex(poc.EvidenceError, "different source, origin or execution"):
            self.authenticate()

    def test_original_source_archive_must_cover_and_match_actual_official_checkout(self):
        (self.source / "LICENSE").write_bytes(b"modified source notice")
        with self.assertRaisesRegex(poc.EvidenceError, "source archive bytes differ"):
            self.authenticate()

    def test_missing_input_file_and_symlinked_container_are_rejected(self):
        (self.incoming / "kernel/payload/build/modules.cpio").unlink()
        with self.assertRaises(OSError):
            self.authenticate()
        container = self.incoming / "guest-artifact.zip"
        outside = self.root / "outside.zip"
        container.replace(outside)
        container.symlink_to(outside)
        with self.assertRaisesRegex(poc.EvidenceError, "symlink or escape"):
            self.authenticate()

    def test_default_ci_identity_still_requires_actual_same_run_environment(self):
        with self.assertRaises(poc.EvidenceError):
            poc.identity()
        with patch.dict(os.environ, self.execution):
            self.assertEqual(poc.identity(), self.execution)
            with patch.dict(os.environ, {"GITHUB_RUN_ID": ""}):
                with self.assertRaises(poc.EvidenceError):
                    poc.identity()

    def test_local_staging_records_local_executor_and_keeps_ci_origin_separate(self):
        self.authenticate()
        local = {"kind": "local-native-continuation", "localRunID": self.spec["localRunID"]}
        context = {"execution": local, "originExecution": self.execution, "inputRoot": self.incoming,
                   "authentication": {"sizeBytes": 123, "sha256": "f" * 64}}
        with patch.object(poc, "LOCAL_CONTEXT", context):
            result = poc.verify_inputs(self.source, self.incoming, self.output)
            self.assertEqual(len(result), 4)
            receipt = poc.read_json(self.output / "verified-inputs.json")
            self.assertEqual(receipt["execution"], local)
            self.assertEqual(receipt["originExecution"], self.execution)
            self.assertFalse(any(key.startswith("GITHUB_") for key in receipt["execution"]))
            self.assertFalse(receipt["publishedReleaseFallbackAllowed"])

    def test_local_receipt_cannot_supply_an_input_from_a_different_ci_attempt(self):
        self.edit_stage("guest", "receipt.json", lambda row: row["execution"].update(GITHUB_RUN_ATTEMPT="2"))
        context = {"execution": {"kind": "local-native-continuation"}, "originExecution": self.execution,
                   "inputRoot": self.incoming, "authentication": {}}
        with patch.object(poc, "LOCAL_CONTEXT", context):
            with self.assertRaisesRegex(poc.EvidenceError, "same-run"):
                poc.verify_inputs(self.source, self.incoming, self.output)
        self.assertFalse((self.source / "build").exists())

    def test_unqualified_input_root_cannot_replace_authenticated_container_inputs(self):
        context = {"execution": {"kind": "local-native-continuation"}, "originExecution": self.execution,
                   "inputRoot": self.incoming, "authentication": {}}
        with patch.object(poc, "LOCAL_CONTEXT", context):
            with self.assertRaisesRegex(poc.EvidenceError, "authenticated original artifact directory"):
                poc.verify_inputs(self.source, self.root / "other", self.output)

    def qualified_configuration(self):
        self.spec["controllerHelperSHA256"] = poc.digest(Path(poc.__file__))["sha256"]
        spec_path = self.root / "local-spec.json"
        poc.write_json(spec_path, self.spec)
        def git(argv, cwd=None, **kwargs):
            if argv == ["git", "rev-parse", "HEAD"]:
                return poc.SOURCE if cwd == self.source else self.spec["controllerRevision"]
            if argv == ["git", "rev-parse", "HEAD^{tree}"]:
                return "d" * 40
            if argv == ["git", "status", "--porcelain", "--untracked-files=no"]:
                return ""
            if argv == ["git", "remote", "get-url", "origin"]:
                return "https://github.com/" + poc.SOURCE_REPOSITORY + ".git"
            return self.git_read(argv, cwd, **kwargs)
        def fetch(spec, destination):
            destination.mkdir(parents=True)
            for name, value in self.metadata.items():
                poc.write_json(destination / (name + ".json"), value)
            return copy.deepcopy(self.metadata)
        self.configuration_git = patch.object(poc, "run", side_effect=git)
        self.configuration_fetch = patch.object(poc, "fetch_origin_metadata", side_effect=fetch)
        self.configuration_git.start()
        self.configuration_fetch.start()
        self.addCleanup(self.configuration_git.stop)
        self.addCleanup(self.configuration_fetch.stop)
        poc.configure_local(spec_path, self.source, self.output, authenticate=True)
        return spec_path

    def test_frozen_configuration_keeps_real_origin_separate_from_new_local_run(self):
        spec_path = self.qualified_configuration()
        receipt = poc.read_json(self.output / "local-origin/authentication.json")
        self.assertEqual(receipt["status"], "AUTHENTICATED")
        self.assertEqual(receipt["originalWorkflowConclusion"], "failure")
        self.assertFalse(receipt["originalGitHubWorkflowPassed"])
        self.assertEqual(receipt["execution"]["kind"], "local-native-continuation")
        self.assertEqual(receipt["origin"]["runID"], 1234)
        poc.configure_local(spec_path, self.source, self.output)
        self.assertEqual(poc.identity(), receipt["execution"])

    def test_changed_local_run_cannot_reuse_previous_authentication(self):
        spec_path = self.qualified_configuration()
        self.spec["localRunID"] = "hanlin-local-different-fixture"
        poc.write_json(spec_path, self.spec)
        with self.assertRaisesRegex(poc.EvidenceError, "authentication receipt or original inputs changed"):
            poc.configure_local(spec_path, self.source, self.output)
        self.assertIsNone(poc.LOCAL_CONTEXT)

    def test_changed_semantically_valid_api_bytes_invalidate_frozen_authentication(self):
        spec_path = self.qualified_configuration()
        path = self.output / "local-origin/github/run.json"
        row = poc.read_json(path)
        row["extraMetadata"] = "changed after authentication"
        poc.write_json(path, row)
        with self.assertRaisesRegex(poc.EvidenceError, "authentication receipt or original inputs changed"):
            poc.configure_local(spec_path, self.source, self.output)

    def test_source_tree_or_controller_hash_drift_is_rejected(self):
        spec_path = self.qualified_configuration()
        self.spec["controllerHelperSHA256"] = "f" * 64
        poc.write_json(spec_path, self.spec)
        with self.assertRaisesRegex(poc.EvidenceError, "frozen clean source"):
            poc.configure_local(spec_path, self.source, self.output)

    def test_source_tar_bounds_headers_before_tar_parsing(self):
        raw = gzip.compress(b'\0' * 4097)
        with patch.object(poc, "MAX_SOURCE_TAR", 4096), patch.object(poc.tarfile, "open", side_effect=AssertionError("parsed before total bound")):
            with self.assertRaisesRegex(poc.EvidenceError, "total decompressed byte bound"):
                poc.verify_source_tar(raw, self.source)

    def test_source_tar_directory_members_count_toward_finite_limit(self):
        raw = io.BytesIO()
        with tarfile.open(fileobj=raw, mode="w:gz") as bundle:
            for index in range(4):
                member = tarfile.TarInfo("dir" + str(index))
                member.type = tarfile.DIRTYPE
                bundle.addfile(member)
        with patch.object(poc, "MAX_SOURCE_MEMBERS", 3):
            with self.assertRaisesRegex(poc.EvidenceError, "finite member count"):
                poc.verify_source_tar(raw.getvalue(), self.source)

    def test_initial_untracked_or_ignored_source_cannot_be_authenticated(self):
        for name in ("internal/cmd/build_libswipterm/injected.go", "VMM/cpu/injected.c", "build/generated/injected.inc"):
            with self.subTest(name=name), patch.object(poc, "run", return_value=name + "\0"):
                with self.assertRaisesRegex(poc.EvidenceError, "no untracked or ignored files"):
                    poc.verify_local_untracked(self.source, pristine=True)

    def test_later_generated_inputs_are_explicit_and_do_not_allow_new_engine_sources(self):
        allowed = ["build/vmlinux", "build/generated/a64_decode.inc", "Frameworks/LibSwipterm.xcframework/Info.plist",
                   "Tools/gen_a64/__pycache__/decode.cpython-313.pyc"]
        with patch.object(poc, "run", return_value="\0".join(allowed)):
            self.assertEqual(poc.verify_local_untracked(self.source, pristine=False), allowed)
        for name in ("internal/cmd/build_libswipterm/injected.go", "VMM/cpu/injected.c", "Tools/gen_a64/injected.py", "build/../injected.go"):
            with self.subTest(name=name), patch.object(poc, "run", return_value=name):
                with self.assertRaisesRegex(poc.EvidenceError, "outside explicit generated locations"):
                    poc.verify_local_untracked(self.source, pristine=False)


if __name__ == "__main__":
    unittest.main(verbosity=2)
