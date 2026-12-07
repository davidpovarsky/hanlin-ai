"""Adversarial synthetic transport tests, never native/signing/UI acceptance proof."""
import copy
import datetime as dt
import io
import json
import os
from pathlib import Path
import plistlib
import shutil
import signal
import subprocess
import tempfile
import time
import unittest
from unittest import mock
import zipfile

import gate
import release_gate
import scaleway_release as native
import test_gate
from _owned_process_test_fixture import OwnedGroupModel

ROOT = Path(__file__).resolve().parents[3]


def zip_bytes(folder):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(folder.rglob("*")):
            if path.is_file():
                archive.write(path, path.relative_to(folder).as_posix())
    return stream.getvalue()


def make_ipa(path, changes=None):
    """A structurally complete synthetic ZIP; none of its binaries are signed."""
    values = {}; root = "Payload/Synthetic.app/"
    for role, (relative, identifier) in native.ROLES.items():
        info = {"CFBundleIdentifier": identifier, "CFBundleVersion": "123", "CFBundleExecutable": "Executable"}
        if role == "main":
            info.update(CFBundleDisplayName="Hanlin AI", CFBundleShortVersionString="0.7.3")
            info.update({key: "Synthetic purpose" for key in native.PRIVACY_KEYS})
            info["com.apple.developer.translation-ui-provider.network-access"] = True
        if role == "translation":
            info.update(CFBundleDisplayName="Translation", EXAppExtensionAttributes={"EXExtensionPointIdentifier": "com.apple.public.translation-ui-provider"})
        values[root + relative + "Info.plist"] = plistlib.dumps(info)
        values[root + relative + "Executable"] = b"SYNTHETIC UNSIGNED EXECUTABLE " + role.encode()
        values[root + relative + "embedded.mobileprovision"] = b"SYNTHETIC PROFILE " + role.encode()
    values[root + "Frameworks/NodeMobile.framework/Info.plist"] = plistlib.dumps({"CFBundlePackageType": "FMWK", "MinimumOSVersion": "26.0"})
    values[root + "Frameworks/NodeMobile.framework/NodeMobile"] = b"SYNTHETIC NODE BINARY"
    values[root + "AI_Hanlin.bundle/RuntimeHostResources.zip"] = b"synthetic runtime host"
    values[root + "AI_Hanlin.bundle/RuntimeManifest.json"] = b"{}\n"
    if changes:
        changes(values)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, data in values.items():
            archive.writestr(name, data)


class FakeGitHub:
    repository = native.REPOSITORY

    def __init__(self, source):
        self.run = {"id": 91, "run_attempt": 1, "path": native.WORKFLOW, "event": "workflow_dispatch", "status": "in_progress", "conclusion": None,
                    "head_sha": source, "repository": {"full_name": self.repository, "id": 1295277723}, "head_repository": {"id": 1295277723},
                    "actor": {"id": 22}, "triggering_actor": {"id": 22}, "created_at": "2026-12-01T01:00:00Z", "run_started_at": "2026-12-01T01:00:00Z"}
        self.release = {"id": 31, "draft": True, "target_commitish": source, "tag_name": "hanlin-scaleway-release-" + source, "author": {"id": 22}}
        self.assets = {}; self.blobs = {}; self.artifacts = {}; self.downloads = []

    def asset(self, name, raw, created="2026-12-01T00:00:00Z"):
        identity = len(self.assets) + 101
        asset = {"id": identity, "name": name, "size": len(raw), "digest": "sha256:" + gate.digest(raw), "state": "uploaded", "uploader": {"id": 22}, "created_at": created}
        self.assets[identity] = asset; self.blobs[identity] = raw
        return native.asset_ref(asset)

    def pages(self, suffix, key=None):
        if suffix == "releases": return [copy.deepcopy(self.release)]
        if suffix == "releases/31/assets": return copy.deepcopy(list(self.assets.values()))
        if suffix.startswith("actions/artifacts?"): return copy.deepcopy(list(self.artifacts.values()))
        raise AssertionError("Unexpected synthetic API page " + suffix)

    def get(self, suffix):
        if suffix == "actions/runs/91": return copy.deepcopy(self.run)
        if suffix == "releases/31": return copy.deepcopy(self.release)
        if suffix.startswith("releases/assets/"): return copy.deepcopy(self.assets[int(suffix.rsplit("/", 1)[1])])
        if suffix.startswith("actions/artifacts/"): return copy.deepcopy(self.artifacts[int(suffix.rsplit("/", 1)[1])])
        raise AssertionError("Unexpected synthetic API GET " + suffix)

    def download(self, asset, path):
        self.downloads.append(asset["id"])
        with path.open("xb") as stream: stream.write(self.blobs[asset["id"]])
        gate.require(path.stat().st_size == asset["size"] and "sha256:" + native.file_hash(path) == asset["digest"], "Synthetic downloaded asset changed")


class MetadataBoundaryTests(unittest.TestCase):
    def setUp(self):
        self.api = FakeGitHub("a" * 40)

    def test_github_utc_timestamps_and_explicit_offsets_bind_the_same_instant(self):
        self.assertEqual(native.timestamp("2026-12-01T01:00:00Z"), native.timestamp("2026-12-01T03:00:00+02:00"))
        with self.assertRaises(gate.GateError): native.timestamp("2026-12-01T01:00:00")

    def test_actual_run_context_rejects_stale_fork_wrong_workflow_or_actor(self):
        native.live_run(self.api, 91, 1, "a" * 40)
        for key, value in (("id", 92), ("run_attempt", 2), ("head_sha", "b" * 40), ("path", ".github/workflows/other.yml"), ("event", "pull_request"), ("status", "completed"), ("conclusion", "success"), ("head_repository", {"id": 99}), ("triggering_actor", {"id": 23})):
            with self.subTest(key=key), mock.patch.dict(self.api.run, {key: value}), self.assertRaises(gate.GateError):
                native.live_run(self.api, 91, 1, "a" * 40)
        for run_id in ("91", 0, True):
            with self.assertRaises(gate.GateError): native.live_run(self.api, run_id, 1, "a" * 40)

    def test_draft_and_asset_ownership_are_authenticated_and_pinned(self):
        ref = self.api.asset("proof.zip", b"actual transport bytes")
        native.release_for_source(self.api, "a" * 40, 22)
        native.asset_metadata(self.api, 31, ref["id"], 22, ref)
        for key, value in (("draft", False), ("target_commitish", "main"), ("author", {"id": 23})):
            with self.subTest(key=key), mock.patch.dict(self.api.release, {key: value}), self.assertRaises(gate.GateError):
                native.release_for_source(self.api, "a" * 40, 22)
        for key, value in (("uploader", {"id": 23}), ("state", "new"), ("digest", ""), ("size", 0), ("name", "../unsafe.zip")):
            with self.subTest(key=key), mock.patch.dict(self.api.assets[ref["id"]], {key: value}), self.assertRaises(gate.GateError):
                native.asset_metadata(self.api, 31, ref["id"], 22, ref)
        with self.assertRaises(gate.GateError): native.asset_metadata(self.api, 31, 999, 22)

    def test_download_requires_authenticated_digest_before_unpack(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "proof.zip"
            api = native.GitHub()
            def changed_download(argv, **kwargs):
                kwargs["stdout"].write(b"replacement")
            with mock.patch.object(native.subprocess, "run", side_effect=changed_download), self.assertRaises(gate.GateError):
                api.download({"id": 101, "size": 11, "digest": "sha256:" + "0" * 64}, target)
            self.assertEqual(target.read_bytes(), b"replacement")
            self.assertEqual(list(Path(folder).iterdir()), [target])

    def test_process_recorder_keeps_actual_failure_and_redacts_private_arguments(self):
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder)
            argv = ["/usr/bin/python3", "-c", "import sys; print('fixture child'); sys.exit(7)", "--apiKey", "synthetic-private-id", "--apiIssuer", "synthetic-private-issuer"]
            with self.assertRaises(gate.GateError): native.capture_process(argv, output, "fixture", timeout=5)
            record = gate.read(output / "fixture.process.json")
            self.assertEqual(record["exit_code"], 7)
            self.assertEqual((output / "fixture.stdout.log").read_text(), "fixture child\n")
            self.assertNotIn("synthetic-private", json.dumps(record))

    def test_timeout_retains_real_receipt_and_terminates_owned_descendant(self):
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder); pid_file = output / "owned-child.pid"
            marker = "hanlin-synthetic-release-timeout-child"
            script = "import pathlib,subprocess,time; p=subprocess.Popen(['/usr/bin/python3','-c','import time; time.sleep(60)'," + repr(marker) + "]); pathlib.Path(" + repr(str(pid_file)) + ").write_text(str(p.pid)); print('owned descendant started',flush=True); time.sleep(60)"
            child = None
            try:
                with self.assertRaisesRegex(gate.GateError, "timed out"):
                    native.capture_process(["/usr/bin/python3", "-c", script], output, "deadline", timeout=1)
                record = gate.read(output / "deadline.process.json")
                self.assertTrue(record["timed_out"])
                self.assertLess(record["exit_code"], 0)
                self.assertTrue(record["termination"]["signal_sent"])
                self.assertIn("owned descendant started", (output / "deadline.stdout.log").read_text())
                child = int(pid_file.read_text()); stat = Path("/proc") / str(child) / "stat"
                def running():
                    try: return stat.read_text().split()[2] != "Z"
                    except FileNotFoundError: return False
                for _ in range(50):
                    if not running(): break
                    time.sleep(0.02)
                self.assertFalse(running(), "Owned upload descendant survived its deadline")
            finally:
                if child is None and pid_file.exists(): child = int(pid_file.read_text())
                if child is not None:
                    cmdline = Path("/proc") / str(child) / "cmdline"
                    try:
                        if marker.encode() in cmdline.read_bytes(): os.kill(child, signal.SIGKILL)
                    except (FileNotFoundError, ProcessLookupError): pass


    def test_process_terminal_outcomes_require_owned_group_closure(self):
        # All four modeled outcomes preserve the original execution/receipt rules.
        with self.subTest(outcome="success"):
            model = OwnedGroupModel()
            with tempfile.TemporaryDirectory() as temp, model.installed():
                folder = Path(temp)
                record = native.capture_process(
                    ["synthetic-control", "--apiKey", "synthetic-non-secret"], folder, "release", timeout=7)
                self.assertEqual(record["stdout_sha256"], native.file_hash(folder / record["stdout"]))
                self.assertEqual(record["stderr_sha256"], native.file_hash(folder / record["stderr"]))
            self.assertEqual(record["exit_code"], 0)
            self.assertEqual(record["argv"][-1], "<existing-private-setting>")
            self.assertTrue(record["termination"]["owned_process_group_empty"])
            self.assertEqual(model.signals, [signal.SIGTERM, signal.SIGKILL])

        with self.subTest(outcome="timeout"), tempfile.TemporaryDirectory() as temp:
            model = OwnedGroupModel(timeout=True)
            folder = Path(temp)
            with model.installed():
                with self.assertRaises(gate.GateError):
                    native.capture_process(["synthetic-control"], folder, "release", timeout=7)
                record = json.loads((folder / "release.process.json").read_text())
            self.assertEqual(model.signals[0], signal.SIGKILL)
            self.assertTrue(record["timed_out"])
            self.assertTrue(record["termination"]["owned_process_group_empty"])

        with self.subTest(outcome="interruption"), tempfile.TemporaryDirectory() as temp:
            model = OwnedGroupModel(interrupted=True)
            with model.installed(), self.assertRaises(KeyboardInterrupt):
                native.capture_process(["synthetic-control"], Path(temp), "release", timeout=7)
            self.assertEqual(model.signals[0], signal.SIGKILL)
            self.assertFalse(model.present)

        with self.subTest(outcome="unresolved"), tempfile.TemporaryDirectory() as temp:
            model = OwnedGroupModel(denied=True, table="incomplete process observation\n")
            folder = Path(temp)
            with model.installed(), self.assertRaises(RuntimeError) as caught:
                native.capture_process(["synthetic-control"], folder, "release", timeout=7)
            failure = caught.exception.termination
            self.assertFalse(failure["owned_process_group_empty"])
            self.assertEqual(failure["owned_group_status"], "UNRESOLVED")
            record = json.loads((folder / "release.process.json").read_text())
            self.assertEqual(record["termination"], failure)
            self.assertIn("finished_at", record)


class CompleteProofFixture:
    """Reuse the original adversarial gate fixture, without executing native tests."""
    def __init__(self):
        self.fixture = test_gate.GateTests(); self.fixture.setUp()
        self.root, self.repo, self.ui = self.fixture.root, self.fixture.repo, self.fixture.evidence
        for relative in (native.HELPER, "Scripts/CI/SimulatorAcceptance/scaleway_release.py", "Scripts/CI/verify_testflight_build.py"):
            path = self.repo / relative; path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / relative, path)
        prepared = {"Package.swift": b"// synthetic fixture\n", "docs/agent-sdk/unified-package-manifest.json": b"{}\n", "RuntimeDependencies.lock.json": b"{}\n",
                    "AI_HLY/RuntimeHostResources.zip": b"synthetic runtime host", "AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json": b"{}\n", "build/nativescript-metadata-tool/provenance.json": b"{}\n"}
        for relative, data in prepared.items():
            path = self.repo / relative; path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(data)
        subprocess.run(["git", "-C", str(self.repo), "add", "."], check=True, capture_output=True)
        subprocess.run(["git", "-C", str(self.repo), "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "synthetic complete release inputs"], check=True, capture_output=True)
        self.plan = gate.prepare(self.repo, "123", self.fixture.policy_path)
        self.source = self.plan["candidate_source_sha"]
        gate.write(self.ui / "plan.json", self.plan)
        for variant in self.plan["variants"]:
            path = self.ui / variant["id"] / "context.json"
            record = gate.read(path); record["source_sha"] = self.source; gate.write(path, record)
        gate.write(self.ui / "prepared-inputs.json", native.snapshot(self.repo))
        gate.verify(self.ui, "123", self.source)
        self.ipa = self.root / "synthetic.ipa"; make_ipa(self.ipa)
        self.signed = self.root / "signed"; self.signed.mkdir()
        process = {"argv": ["bash", str(self.repo / native.HELPER), "--source-sha", self.source], "exit_code": 0, "timed_out": False, "interrupted": False, "started_at": "2026-12-01T00:00:00+00:00", "finished_at": "2026-12-01T00:01:00+00:00", "stdout": "signed.stdout.log", "stderr": "signed.stderr.log"}
        for key in ("stdout", "stderr"):
            path = self.signed / process[key]; path.write_text("SYNTHETIC NATIVE PROCESS FIXTURE ONLY\n")
            process[key + "_sha256"] = native.file_hash(path)
            shutil.copyfile(path, self.signed / (key + ".log"))
        gate.write(self.signed / "signed.process.json", process)
        actual = native.ipa_facts(self.ipa, "123")
        roles = {role: {"bundle_id": identifier, "ipa_profile_sha256": actual["bundles"][role]["profile_sha256"], "application_identifier": "TEAM." + identifier,
                        "profile_application_identifier": "TEAM." + identifier, "app_groups": ["group.com.itorah.chavrusachat", "group.com.itorah.shared"]} for role, (_, identifier) in native.ROLES.items()}
        gate.write(self.signed / "native-facts.json", {"team_id": "TEAM", "roles": roles, "runtime": {"sourceSHA": self.source, "packagedManifestMatches": True,
                   "runtimeHostArchiveSha256": gate.digest(b"synthetic runtime host"), "resourceBundle": "AI_Hanlin.bundle"}})
        process.update(runner_os="Darwin", xcode_version="Xcode 27.2")
        gate.write(self.signed / "signed-verification.json", {"schema_version": 1, "kind": "original-native-signed-verification", "source_sha": self.source,
                   "source_tree": self.plan["candidate_tree"], "build_number": "123", "process": process, "ipa": actual,
                   "validator_sha256": native.committed_hash(self.repo, self.source, native.HELPER), "producer_sha256": native.committed_hash(self.repo, self.source, "Scripts/CI/SimulatorAcceptance/scaleway_release.py"),
                   "prepared_inputs_sha256": native.file_hash(self.ui / "prepared-inputs.json"), "files_sha256": {name: native.file_hash(self.signed / name) for name in ("stdout.log", "stderr.log", "native-facts.json")}})
        self.api = FakeGitHub(self.source)
        self.output = self.root / "admitted"

    def close(self): self.fixture.tearDown()

    def stage_request(self):
        assets = {"ui": self.api.asset("pre-ui.zip", zip_bytes(self.ui)), "ipa": self.api.asset("actual.ipa", self.ipa.read_bytes()), "signed": self.api.asset("signed.zip", zip_bytes(self.signed))}
        request = {"schema_version": 1, "kind": "scaleway-native-request", "repository": self.api.repository, "repository_id": self.api.run["repository"]["id"],
                   "source_sha": self.source, "source_tree": self.plan["candidate_tree"], "build_number": "123", "marketing_version": "0.7.3", "contract_sha256": native.file_hash(gate.POLICY_PATH), "assets": assets}
        return self.api.asset("request.json", (json.dumps(request, indent=2) + "\n").encode())

    def admit(self):
        self.stage_request()
        return native.admit(self.api, self.repo, self.output, self.source, 91, 1)

    def admission_artifact(self, admission):
        folder = self.root / "artifact-source"; folder.mkdir()
        shutil.copyfile(self.output / "admission.json", folder / "admission.json")
        raw = zip_bytes(folder); archive = self.root / "admission.zip"; archive.write_bytes(raw)
        self.api.artifacts[401] = {"id": 401, "name": "Hanlin-Scaleway-Admission-91-1", "expired": False, "size_in_bytes": len(raw), "digest": "sha256:" + gate.digest(raw),
                                   "workflow_run": {"id": 91, "head_sha": self.source, "repository_id": 1295277723, "head_repository_id": 1295277723}}
        return archive

    def final_packet(self, admission):
        release_gate.seal(self.repo, self.ui, "123", self.ipa, "91")
        upload = self.root / "upload"; upload.mkdir()
        readiness = {"appID": "app", "buildID": "build", "buildNumber": "123", "processingState": "VALID", "internalBuildState": "IN_BETA_TESTING", "sourceSHA": self.source}
        gate.write(upload / "readiness.json", readiness)
        gate.write(upload / "asc-readback/logs/testflight-readiness.json", readiness)
        (upload / "admission").mkdir()
        shutil.copyfile(self.output / "admission.json", upload / "admission/admission.json")
        release_gate.bind_uploaded(self.ui, upload / "readiness.json")
        processes = {}
        for label in ("validate", "upload", "readback"):
            argv = ["xcrun", "altool", "--" + label + "-app", "-f", str(self.ipa), "--apiKey", "<existing-private-setting>", "--apiIssuer", "<existing-private-setting>"]
            if label == "readback": argv = ["python", str(self.repo / "Scripts/CI/verify_testflight_build.py"), "123", "--source-sha", self.source]
            process = {"argv": argv, "exit_code": 0, "timed_out": False, "interrupted": False, "started_at": admission["admitted_at"], "finished_at": admission["admitted_at"]}
            for stream in ("stdout", "stderr"):
                name = label + "." + stream + ".log"; (upload / name).write_text("SYNTHETIC APPLE RESPONSE FIXTURE ONLY\n")
                process[stream] = name; process[stream + "_sha256"] = native.file_hash(upload / name)
            processes[label] = process
            gate.write(upload / (label + ".process.json"), process)
        receipt = {key: admission[key] for key in ("source_sha", "source_tree", "build_number", "run_id", "run_attempt", "ipa_sha256")}
        receipt.update(schema_version=1, kind="original-native-upload", runner_os="Darwin", xcode_version="Xcode 27.2", processes=processes,
                       admission_sha256=native.file_hash(self.output / "admission.json"), readiness_sha256=native.file_hash(upload / "readiness.json"),
                       producer_sha256=native.committed_hash(self.repo, self.source, "Scripts/CI/SimulatorAcceptance/scaleway_release.py"), asc_verifier_sha256=native.committed_hash(self.repo, self.source, "Scripts/CI/verify_testflight_build.py"))
        gate.write(upload / "native-upload.json", receipt)
        final = {key: admission[key] for key in ("repository", "repository_id", "source_sha", "source_tree", "run_id", "run_attempt", "build_number", "contract_sha256", "ipa_sha256")}
        final.update(schema_version=1, kind="scaleway-native-final", admission_sha256=native.file_hash(self.output / "admission.json"), request_asset=admission["request_asset"],
                     assets={"ui": self.api.asset("final-ui.zip", zip_bytes(self.ui)), "upload": self.api.asset("upload.zip", zip_bytes(upload))})
        ref = self.api.asset("final-91-1.json", (json.dumps(final, indent=2) + "\n").encode(), created="2026-12-01T02:00:00+00:00")
        return self.api.assets[ref["id"]]


class ProofBoundaryTests(unittest.TestCase):
    def setUp(self):
        self.f = CompleteProofFixture(); self.addCleanup(self.f.close)

    def test_full_synthetic_protocol_uses_original_ui_and_existing_payload_gate(self):
        f = self.f; admission = f.admit()
        self.assertEqual(admission["ui_counts"]["EXECUTED_PASS"], 4)
        archive = f.admission_artifact(admission)
        verified = native.authenticate_admission(f.api, f.repo, 401, archive, f.root / "mac-admission", f.source, 91, 1)
        self.assertEqual(verified, admission)
        final = f.final_packet(admission)
        result = native.verify_final(f.api, f.repo, f.output, admission, final)
        self.assertEqual(result["counts"]["EXECUTED_PASS"], 4)
        self.assertEqual(gate.read(f.output / "finalization.json")["status"], "ORIGINAL_PROOF_VERIFIED_PENDING_WORKFLOW_COMPLETION")
        # This in-progress proof still cannot pass the original existing-build origin.
        with self.assertRaises(gate.GateError):
            release_gate.validate_origin({"name": "Hanlin-App-UI-123"}, f.api.run, native.REPOSITORY, "123", gate.read(gate.POLICY_PATH))

    def test_changed_raw_ui_cannot_be_replaced_by_a_pass_summary(self):
        f = self.f
        path = f.ui / "iPhone-en/tests.json"; record = gate.read(path); record["testNodes"][0]["result"] = "Skipped"; gate.write(path, record)
        with self.assertRaises(gate.GateError): f.admit()
        self.assertFalse((f.output / "admission.json").exists())

    def test_actual_ipa_roles_privacy_placement_and_metadata_are_checked(self):
        f = self.f
        def changed_plist(name, change):
            def mutate(values):
                info = plistlib.loads(values[name]); change(info); values[name] = plistlib.dumps(info)
            return mutate
        mutations = [
            changed_plist("Payload/Synthetic.app/Info.plist", lambda x: x.pop("NSCameraUsageDescription")),
            changed_plist("Payload/Synthetic.app/PlugIns/ChavrusaChatShare.appex/Info.plist", lambda x: x.update(CFBundleVersion="999")),
            changed_plist("Payload/Synthetic.app/Frameworks/NodeMobile.framework/Info.plist", lambda x: x.update(MinimumOSVersion="ios_version_min")),
            lambda values: values.update({"Payload/Synthetic.app/PlugIns/ChavrusaChatTranslationProvider.appex/unexpected": b"wrong placement"}),
        ]
        for change in mutations:
            make_ipa(f.ipa, change)
            with self.assertRaises(gate.GateError): native.ipa_facts(f.ipa, "123")

    def test_signed_label_without_original_execution_or_actual_bytes_is_rejected(self):
        f = self.f; path = f.signed / "signed-verification.json"; original = gate.read(path)
        for change in (lambda r: r.update(process={"exit_code": 0}), lambda r: r["process"].update(timed_out=True), lambda r: r.update(validator_sha256="0" * 64), lambda r: r.update(files_sha256={}), lambda r: r["ipa"].update(ipa_sha256="0" * 64)):
            record = copy.deepcopy(original); change(record); gate.write(path, record)
            with self.assertRaises(gate.GateError): native.verify_signed_receipt(f.repo, f.signed, f.ipa, f.ui, f.source, "123")
        gate.write(path, original)
        (f.signed / "stdout.log").write_text("altered execution log")
        with self.assertRaises(gate.GateError): native.verify_signed_receipt(f.repo, f.signed, f.ipa, f.ui, f.source, "123")

    def test_ipa_runtime_bytes_must_match_ui_prepared_source(self):
        f = self.f
        make_ipa(f.ipa, lambda values: values.update({"Payload/Synthetic.app/AI_Hanlin.bundle/RuntimeHostResources.zip": b"different runtime"}))
        path = f.signed / "signed-verification.json"; record = gate.read(path); record["ipa"] = native.ipa_facts(f.ipa, "123"); gate.write(path, record)
        with self.assertRaises(gate.GateError): native.verify_signed_receipt(f.repo, f.signed, f.ipa, f.ui, f.source, "123")

    def test_replayed_or_post_dispatch_request_is_rejected(self):
        f = self.f; ref = f.stage_request(); f.api.assets[ref["id"]]["created_at"] = "2026-12-01T02:00:00+00:00"
        with self.assertRaises(gate.GateError): native.admit(f.api, f.repo, f.output, f.source, 91, 1)
        self.assertFalse(f.output.exists())

    def test_public_metadata_authenticates_transferred_admission_zip_before_mac_seal(self):
        f = self.f; admission = f.admit(); archive = f.admission_artifact(admission)
        for field, value in (("expired", True), ("name", "Hanlin-Scaleway-Admission-91-2"), ("digest", "sha256:" + "0" * 64), ("workflow_run", {"id": 91, "head_sha": f.source, "repository_id": 1295277723, "head_repository_id": 99})):
            with self.subTest(field=field), mock.patch.dict(f.api.artifacts[401], {field: value}), self.assertRaises(gate.GateError):
                native.authenticate_admission(f.api, f.repo, 401, archive, f.root / "rejected", f.source, 91, 1)
        self.assertFalse((f.root / "rejected").exists())

    def test_invalid_admission_blocks_before_any_apple_or_seal_operation(self):
        f = self.f; admission = f.admit(); archive = f.admission_artifact(admission); f.api.artifacts[401]["expired"] = True
        with mock.patch.object(native, "require_native", return_value="Xcode 27.2"), mock.patch.object(native, "GitHub", return_value=f.api), mock.patch.object(native, "capture_process") as child, mock.patch.object(release_gate, "seal") as seal, self.assertRaises(gate.GateError):
            native.native_upload(f.repo, f.source, f.ipa, f.ui, f.signed, f.root / "native-output", 401, archive, 91, 1, Path("/synthetic/python"))
        child.assert_not_called(); seal.assert_not_called()

    def test_native_orchestration_produces_the_receiver_schema_from_actual_child_records(self):
        # The Apple boundary is simulated; original seal/readback binding and
        # emitted transport schema execute for real against the synthetic repo.
        f = self.f; admission = f.admit(); archive = f.admission_artifact(admission)
        key = f.root / "synthetic-private-key"; key.write_text("SYNTHETIC NON-KEY")
        interpreter = f.root / "synthetic-python"; interpreter.write_text("SYNTHETIC NON-EXECUTABLE")
        readiness = {"appID": "app", "buildID": "build", "buildNumber": "123", "processingState": "VALID", "internalBuildState": "IN_BETA_TESTING", "sourceSHA": f.source}
        def child(argv, output, label, env=None, timeout=None):
            self.assertGreater(timeout, 0)
            command = [str(x) for x in argv]
            for flag in ("--apiKey", "--apiIssuer"):
                if flag in command: command[command.index(flag) + 1] = "<existing-private-setting>"
            record = {"argv": command, "exit_code": 0, "timed_out": False, "interrupted": False, "started_at": native.now(), "finished_at": native.now()}
            for stream in ("stdout", "stderr"):
                name = label + "." + stream + ".log"; (output / name).write_text("SIMULATED APPLE BOUNDARY\n")
                record[stream] = name; record[stream + "_sha256"] = native.file_hash(output / name)
            gate.write(output / (label + ".process.json"), record)
            if label == "readback": gate.write(Path(env["BUILD_DIR"]) / "logs/testflight-readiness.json", readiness)
            return record
        output = f.root / "native-output"
        with mock.patch.object(native, "require_native", return_value="Xcode 27.2"), mock.patch.object(native.platform, "system", return_value="Darwin"), mock.patch.object(native, "GitHub", return_value=f.api), mock.patch.object(native, "capture_process", side_effect=child) as invocation, mock.patch.dict(os.environ, {"ASC_KEY_ID": "synthetic-id", "ASC_ISSUER_ID": "synthetic-issuer", "ASC_KEY_PATH": str(key)}, clear=True):
            native.native_upload(f.repo, f.source, f.ipa, f.ui, f.signed, output, 401, archive, 91, 1, interpreter)
        self.assertEqual([x.args[2] for x in invocation.call_args_list], ["validate", "upload", "readback"])
        native.verify_upload_receipt(output, admission, gate.read(f.ui / "uploaded-build.json"), native.file_hash(f.output / "admission.json"))

    def test_final_proof_cannot_change_pre_admitted_bytes(self):
        f = self.f; admission = f.admit()
        (f.ui / "iPhone-en/screenshots/synthetic.png").write_bytes(b"\x89PNG\r\n\x1a\nALTERED_SYNTHETIC")
        final = f.final_packet(admission)
        with self.assertRaises(gate.GateError): native.verify_final(f.api, f.repo, f.output, admission, final)
        self.assertFalse((f.output / "finalization.json").exists())

    def test_wrong_run_attempt_and_failed_actual_upload_receipts_block(self):
        f = self.f; admission = f.admit(); f.final_packet(admission)
        path = f.root / "upload/native-upload.json"; original = gate.read(path)
        uploaded = gate.read(f.ui / "uploaded-build.json"); digest = native.file_hash(f.output / "admission.json")
        for change in (lambda r: r.update(run_attempt=2), lambda r: r.update(admission_sha256="0" * 64), lambda r: r["processes"]["upload"].update(exit_code=1), lambda r: r.update(runner_os="Linux")):
            receipt = copy.deepcopy(original); change(receipt); gate.write(path, receipt)
            with self.assertRaises(gate.GateError): native.verify_upload_receipt(path.parent, admission, uploaded, digest)
        receipt = copy.deepcopy(original); receipt["processes"]["upload"]["timed_out"] = True
        gate.write(path, receipt); gate.write(path.parent / "upload.process.json", receipt["processes"]["upload"])
        with self.assertRaisesRegex(gate.GateError, "failed or timed out"):
            native.verify_upload_receipt(path.parent, admission, uploaded, digest)

    def test_missing_final_manifest_times_out_without_fabrication(self):
        f = self.f; f.admit(); current = [0]
        def sleep(seconds): current[0] += seconds
        with self.assertRaises(gate.GateError):
            native.wait_final(f.api, f.repo, f.output, wait_seconds=60, clock=lambda: current[0], sleep=sleep)
        self.assertEqual(current[0], 60)
        self.assertFalse((f.output / "final.json").exists())
        self.assertFalse((f.output / "finalization.json").exists())

    def test_final_manifest_must_bind_actual_transferred_local_bytes(self):
        f = self.f; refs = {"ui": f.api.asset("ui.zip", zip_bytes(f.ui)), "ipa": f.api.asset("app.ipa", f.ipa.read_bytes()), "signed": f.api.asset("signed.zip", zip_bytes(f.signed))}
        files = {}
        for role, ref in refs.items():
            path = f.root / ("transfer-" + role); path.write_bytes(f.api.blobs[ref["id"]]); files[role] = str(path)
        gate.write(f.root / "refs.json", refs); gate.write(f.root / "files.json", files)
        Path(files["ipa"]).write_bytes(b"replaced transfer")
        with self.assertRaises(gate.GateError): native.write_manifest(f.repo, f.source, f.root / "request.json", f.root / "refs.json", f.root / "files.json", "123")
        self.assertFalse((f.root / "request.json").exists())


class CaptureArtifactOwnershipTests(unittest.TestCase):
    def test_any_existing_capture_artifact_blocks_before_launch_without_writes(self):
        suffixes = (".stdout.log", ".stderr.log", ".process.json")
        for mask in range(1, 8):
            with self.subTest(existing=mask), tempfile.TemporaryDirectory() as temp:
                folder = Path(temp)
                for index, suffix in enumerate(suffixes):
                    if mask & (1 << index):
                        (folder / ("retained" + suffix)).write_bytes(
                            b"original retained evidence: " + suffix.encode())
                before = {p.name: p.read_bytes() for p in folder.iterdir()}
                with mock.patch.object(native.subprocess, "Popen") as child:
                    with self.assertRaises(gate.GateError):
                        native.capture_process(["must-not-launch"], folder, "retained", timeout=5)
                child.assert_not_called()
                self.assertEqual({p.name: p.read_bytes() for p in folder.iterdir()}, before)

    def test_real_failed_capture_survives_repeated_label_byte_for_byte(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            with self.assertRaises(gate.GateError):
                native.capture_process(
                    ["/usr/bin/python3", "-c", "import sys; print('original child'); sys.exit(7)"],
                    folder, "retained", timeout=5)
            first = gate.read(folder / "retained.process.json")
            self.assertEqual(first["exit_code"], 7)
            self.assertTrue(first["termination"]["owned_process_group_empty"])
            before = {p.name: p.read_bytes() for p in folder.iterdir()}
            with mock.patch.object(native.subprocess, "Popen") as child:
                with self.assertRaises(gate.GateError):
                    native.capture_process(["must-not-launch"], folder, "retained", timeout=5)
            child.assert_not_called()
            self.assertEqual({p.name: p.read_bytes() for p in folder.iterdir()}, before)

    def test_same_label_during_real_child_keeps_the_first_capture_owner(self):
        from concurrent.futures import ThreadPoolExecutor
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            ready, release, forbidden = (folder / x for x in ("ready", "release", "second-child"))
            first_script = (
                "import pathlib,time; print('original running child',flush=True); "
                "pathlib.Path(" + repr(str(ready)) + ").write_text('ready')\n"
                "while not pathlib.Path(" + repr(str(release)) + ").exists(): time.sleep(0.01)\n")
            second_script = "import pathlib; pathlib.Path(" + repr(str(forbidden)) + ").write_text('launched')"
            with ThreadPoolExecutor(max_workers=1) as pool:
                future = pool.submit(native.capture_process,
                    ["/usr/bin/python3", "-c", first_script], folder, "retained", timeout=8)
                try:
                    deadline = time.monotonic() + 5
                    while not ready.exists() and not future.done() and time.monotonic() < deadline:
                        time.sleep(0.01)
                    self.assertTrue(ready.exists(), "First actual child did not become ready")
                    artifacts = [folder / ("retained" + suffix)
                                 for suffix in (".stdout.log", ".stderr.log", ".process.json")]
                    before = {p.name: p.read_bytes() for p in artifacts}
                    with self.assertRaises((gate.GateError, FileExistsError)):
                        native.capture_process(
                            ["/usr/bin/python3", "-c", second_script], folder, "retained", timeout=5)
                    self.assertFalse(forbidden.exists())
                    self.assertEqual({p.name: p.read_bytes() for p in artifacts}, before)
                finally:
                    release.write_text("release")
                record = future.result(timeout=10)
            self.assertEqual(record["exit_code"], 0)
            self.assertTrue(record["termination"]["owned_process_group_empty"])
            self.assertEqual(gate.read(folder / "retained.process.json"), record)
            self.assertEqual((folder / "retained.stdout.log").read_text(), "original running child\n")
            self.assertFalse(forbidden.exists())

    def test_dangling_capture_link_is_preserved_without_launch_or_target_creation(self):
        for suffix in (".stdout.log", ".stderr.log", ".process.json"):
            with self.subTest(artifact=suffix), tempfile.TemporaryDirectory() as temp:
                folder = Path(temp)
                artifact, target = folder / ("retained" + suffix), folder / "absent-target"
                artifact.symlink_to(target)
                with mock.patch.object(native.subprocess, "Popen") as child:
                    with self.assertRaises(gate.GateError):
                        native.capture_process(["must-not-launch"], folder, "retained", timeout=5)
                child.assert_not_called()
                self.assertTrue(artifact.is_symlink())
                self.assertEqual(os.readlink(artifact), str(target))
                self.assertFalse(target.exists())
                self.assertEqual(list(folder.iterdir()), [artifact])

    def test_failure_before_child_start_keeps_its_own_failure_receipt(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            with mock.patch.object(native.subprocess, "Popen", side_effect=OSError("synthetic launch refused")):
                with self.assertRaisesRegex(OSError, "synthetic launch refused"):
                    native.capture_process(["synthetic-refused-launch"], folder, "refused", timeout=5)
            record = gate.read(folder / "refused.process.json")
            self.assertIsNone(record["exit_code"])
            self.assertNotIn("owned_process_group", record)
            self.assertNotIn("termination", record)
            self.assertFalse(record["timed_out"])
            for stream in ("stdout", "stderr"):
                path = folder / record[stream]
                self.assertEqual(path.read_bytes(), b"")
                self.assertEqual(record[stream + "_sha256"], native.file_hash(path))


if __name__ == "__main__":
    unittest.main()
