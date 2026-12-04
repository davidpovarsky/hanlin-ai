from __future__ import annotations
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest
import zipfile
from contextlib import redirect_stdout
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("host_archive", Path(__file__).parents[1] / "runtime_host_archive.py")
archive_module = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(archive_module)

class RuntimeHostArchiveTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / "source"
        self.source.mkdir()
        self.manifest = {"name":"host", "type":"module", "dependencies":{"node-fetch":"3.3.2"}}
        self.lock = {"lockfileVersion":3,"packages":{"node_modules/node-fetch":{"version":"3.3.2"}}}
        (self.source / "package.json").write_text(json.dumps(self.manifest), encoding="utf-8")
        (self.source / "package-lock.json").write_text(json.dumps(self.lock), encoding="utf-8")
        (self.source / "host.mjs").write_text("export default 'current';", encoding="utf-8")
        self.archive = self.root / "Host.zip"

    def write_archive(self, destination, *, old_dependencies=False, missing_package=False, old_modules=False):
        with zipfile.ZipFile(destination, "w") as packed:
            manifest = {**self.manifest, "dependencies":{}} if old_dependencies else self.manifest
            lock = {"lockfileVersion":3,"packages":{}} if old_dependencies else self.lock
            packed.writestr("./package.json", json.dumps(manifest, indent=2))
            packed.writestr("./package-lock.json", json.dumps(lock, indent=2))
            if not old_dependencies and not missing_package:
                packed.writestr("./node_modules/node-fetch/package.json", json.dumps({"name":"node-fetch","version":"3.3.2"}))
            packed.writestr("./host.mjs", "export default 'old';" if old_modules else (self.source / "host.mjs").read_text())
            if old_modules:
                packed.writestr("obsolete.mjs", "obsolete")

    def fail_builder(self):
        self.fail("An unchanged dependency closure must not reinstall/retest packages")

    def test_build_only_grammar_compiler_cannot_leak_into_the_mobile_archive(self):
        self.write_archive(self.archive)
        with zipfile.ZipFile(self.archive, "a") as packed:
            packed.writestr("node_modules/pegjs/package.json", '{"version":"0.10.0"}')
        self.assertTrue(any("Build-only grammar compiler" in error for error in archive_module.validate_archive(self.archive, self.source)))

    def test_real_archive_requires_the_actual_audited_dependency_patch_bytes(self):
        payload = b"actual patched dependency"
        name = "node_modules/node-fetch/patched.js"
        patches = {"files": [{"path": name, "patchedSHA256": hashlib.sha256(payload).hexdigest()}]}
        (self.source / "host-dependency-patches.json").write_text(json.dumps(patches), encoding="utf-8")
        self.write_archive(self.archive)
        with zipfile.ZipFile(self.archive, "a") as packed:
            packed.writestr("host-dependency-patches.json", json.dumps(patches))
            packed.writestr(name, payload)
        self.assertEqual(archive_module.validate_archive(self.archive, self.source), [])
        tampered = self.root / "tampered.zip"
        with zipfile.ZipFile(self.archive) as old, zipfile.ZipFile(tampered, "w") as updated:
            for entry in old.infolist():
                updated.writestr(entry, b"unpatched or tampered" if entry.filename == name else old.read(entry))
        errors = archive_module.validate_archive(tampered, self.source)
        self.assertTrue(any("patch digest mismatch" in value for value in errors))

    def test_generated_unicode_license_is_retained_and_tampering_fails(self):
        payload = (archive_module.REPOSITORY / "AI_HLY/Downstream/RuntimeCore/Node/Host/UNICODE-LICENSE.txt").read_bytes()
        name = "UNICODE-LICENSE.txt"
        patches = {"files": [], "licenses": [{"path": name, "sha256": hashlib.sha256(payload).hexdigest()}]}
        (self.source / name).write_bytes(payload)
        (self.source / "host-dependency-patches.json").write_text(json.dumps(patches), encoding="utf-8")
        self.write_archive(self.archive)
        with zipfile.ZipFile(self.archive, "a") as packed:
            packed.writestr("host-dependency-patches.json", json.dumps(patches))
            packed.writestr(name, payload)
        self.assertEqual(archive_module.validate_archive(self.archive, self.source), [])
        tampered = self.root / "license-tampered.zip"
        with zipfile.ZipFile(self.archive) as old, zipfile.ZipFile(tampered, "w") as updated:
            for entry in old.infolist():
                updated.writestr(entry, b"changed" if entry.filename == name else old.read(entry))
        self.assertTrue(any("license digest mismatch" in value for value in archive_module.validate_archive(tampered, self.source)))

    def test_matching_archive_is_reused_without_rebuilding(self):
        self.write_archive(self.archive)
        before = self.archive.read_bytes()
        result = archive_module.synchronize_archive(self.archive, self.source, self.fail_builder)
        self.assertIn("verified existing", result)
        self.assertEqual(self.archive.read_bytes(), before)

    def test_real_zip_with_old_dependencies_is_rebuilt_not_just_overlaid(self):
        self.write_archive(self.archive, old_dependencies=True)
        self.assertTrue(archive_module.validate_archive(self.archive, self.source))
        rebuilt = self.root / "rebuilt.zip"
        self.write_archive(rebuilt)
        calls = []
        def builder():
            calls.append(True)
            return rebuilt
        self.assertIn("rebuilt", archive_module.synchronize_archive(self.archive, self.source, builder))
        self.assertEqual(calls, [True])
        self.assertEqual(archive_module.validate_archive(self.archive, self.source, check_sources=True), [])
        with zipfile.ZipFile(self.archive) as packed:
            value = json.loads(packed.read("./node_modules/node-fetch/package.json"))
            self.assertEqual(value["version"], "3.3.2")

    def test_matching_lock_without_actual_required_package_fails(self):
        self.write_archive(self.archive, missing_package=True)
        self.assertTrue(archive_module.validate_archive(self.archive, self.source))

    def test_source_only_update_preserves_packages_and_removes_obsolete_modules(self):
        self.write_archive(self.archive, old_modules=True)
        self.assertEqual(archive_module.validate_archive(self.archive, self.source), [])
        self.assertTrue(archive_module.validate_archive(self.archive, self.source, check_sources=True))
        archive_module.synchronize_archive(self.archive, self.source, self.fail_builder)
        with zipfile.ZipFile(self.archive) as packed:
            self.assertEqual(packed.read("host.mjs"), (self.source / "host.mjs").read_bytes())
            self.assertNotIn("obsolete.mjs", packed.namelist())
            self.assertEqual(json.loads(packed.read("./node_modules/node-fetch/package.json"))["version"], "3.3.2")

    def test_bad_rebuild_does_not_replace_the_original_archive(self):
        self.write_archive(self.archive, old_dependencies=True)
        before = self.archive.read_bytes()
        broken = self.root / "broken.zip"
        self.write_archive(broken, missing_package=True)
        with self.assertRaisesRegex(RuntimeError, "Rebuilt Host failed"):
            archive_module.synchronize_archive(self.archive, self.source, lambda: broken)
        self.assertEqual(self.archive.read_bytes(), before)

    def make_prepared(self):
        output = self.root / "prepared"
        output.mkdir()
        target = output / "RuntimeHostResources.zip"
        self.write_archive(target)
        fingerprint = '{"node":"24.5.0","platform":"test"}'
        metadata = {"sourceInputsHash":archive_module.input_hash(self.source, fingerprint),
                    "archiveSha256":hashlib.sha256(target.read_bytes()).hexdigest(),
                    "tests":"passed", "jitlessArchiveSmoke":"passed"}
        (output / "host-metadata.json").write_text(json.dumps(metadata), encoding="utf-8")
        return output, fingerprint, metadata

    def test_prepared_reuse_requires_matching_inputs_and_completed_archive_smoke(self):
        output, fingerprint, metadata = self.make_prepared()
        self.assertTrue(archive_module.reusable_prepared_archive(output, self.source, fingerprint))
        metadata["jitlessArchiveSmoke"] = "failed"
        (output / "host-metadata.json").write_text(json.dumps(metadata))
        self.assertFalse(archive_module.reusable_prepared_archive(output, self.source, fingerprint))

    def test_source_or_node_engine_change_invalidates_prepared_reuse(self):
        output, fingerprint, _ = self.make_prepared()
        self.assertFalse(archive_module.reusable_prepared_archive(output, self.source, '{"node":"24.6.0"}'))
        (self.source / "host.mjs").write_text("export default 'changed';")
        self.assertFalse(archive_module.reusable_prepared_archive(output, self.source, fingerprint))

    def test_changed_archive_bytes_cannot_reuse_successful_metadata(self):
        output, fingerprint, _ = self.make_prepared()
        with zipfile.ZipFile(output / "RuntimeHostResources.zip", "a") as packed:
            packed.writestr("unexpected.txt", "changed")
        self.assertFalse(archive_module.reusable_prepared_archive(output, self.source, fingerprint))

    def test_ambiguous_or_escaping_archive_paths_are_rejected(self):
        self.write_archive(self.archive)
        with zipfile.ZipFile(self.archive, "a") as packed:
            packed.writestr("package.json", json.dumps(self.manifest))
        self.assertTrue(archive_module.validate_archive(self.archive, self.source))
        self.write_archive(self.archive)
        with zipfile.ZipFile(self.archive, "a") as packed:
            packed.writestr("../outside.txt", "invalid")
        self.assertTrue(archive_module.validate_archive(self.archive, self.source))


    def test_miniapp_sdk_missing_from_authoring_host_is_an_archive_error(self):
        self.write_archive(self.archive)
        with patch.object(archive_module, "miniapp_sdk_inputs", return_value={"sha256":"current"}):
            self.assertTrue(archive_module.validate_archive(self.archive, self.source))

    def test_miniapp_sdk_requires_current_inputs_and_original_declaration_bytes(self):
        self.write_archive(self.archive)
        data = b"export declare const original: number;"
        files = [{"path":"expo/types.d.ts","sha256":hashlib.sha256(data).hexdigest()}]
        engine = {"tsconfigPath":"expo/tsconfig.json","typescriptPath":"expo/compiler.js"}
        sdk = {"schemaVersion":1,"inputSHA256":"current","engines":{name:engine for name in ["expo","nativescript","scriptwidget"]},"files":files}
        with zipfile.ZipFile(self.archive,"a") as packed:
            packed.writestr("MiniAppSDK/miniapp-sdk.json",json.dumps(sdk))
            packed.writestr("MiniAppSDK/expo/types.d.ts",data)
            packed.writestr("MiniAppSDK/expo/tsconfig.json","{}")
            packed.writestr("MiniAppSDK/expo/compiler.js","original compiler")
        with patch.object(archive_module, "miniapp_sdk_inputs", return_value={"sha256":"current"}):
            self.assertEqual(archive_module.validate_archive(self.archive,self.source),[])
        with patch.object(archive_module, "miniapp_sdk_inputs", return_value={"sha256":"updated"}):
            self.assertTrue(any("SDK differs" in e for e in archive_module.validate_archive(self.archive,self.source)))
        tampered = self.root/"changed-sdk.zip"
        with zipfile.ZipFile(self.archive) as old, zipfile.ZipFile(tampered,"w") as new:
            for entry in old.infolist():
                new.writestr(entry,b"export declare const original: any;" if entry.filename=="MiniAppSDK/expo/types.d.ts" else old.read(entry))
        with patch.object(archive_module, "miniapp_sdk_inputs", return_value={"sha256":"current"}):
            self.assertTrue(any("SDK source digest mismatch" in e for e in archive_module.validate_archive(tampered,self.source)))


class RequiredPreparedHostSyncTests(unittest.TestCase):
    """Constructed ZIP/proof controls, using the real validator and current Node.

    The metadata below is a test fixture, never evidence of Host/native execution.
    Only the external Host builder is intercepted; the fingerprint and ZIP/source
    verification execute normally. No provider, npm, native suite or audit runs.
    """

    setUp = RuntimeHostArchiveTests.setUp
    write_archive = RuntimeHostArchiveTests.write_archive

    @classmethod
    def setUpClass(cls):
        cls.fingerprint = subprocess.check_output([
            "node", "-p", "JSON.stringify({versions:process.versions,platform:process.platform,arch:process.arch})"
        ], text=True)

    def proof(self, fingerprint=None, **archive_options):
        output = self.root / "build/runtime-host"
        output.mkdir(parents=True, exist_ok=True)
        self.prepared = output / "RuntimeHostResources.zip"
        self.metadata = output / "host-metadata.json"
        self.write_archive(self.prepared, **archive_options)
        with patch.object(archive_module, "REPOSITORY", self.root):
            data = {"sourceInputsHash": archive_module.input_hash(self.source, fingerprint or self.fingerprint),
                    "archiveSha256": hashlib.sha256(self.prepared.read_bytes()).hexdigest(),
                    "tests": "passed", "jitlessArchiveSmoke": "passed"}
        self.metadata.write_text(json.dumps(data))
        return data

    def sync(self, mode="1", fingerprint=None):
        arguments = [str(SPEC.origin), "sync", str(self.archive), "--source-root", str(self.source)]
        if fingerprint is not None:
            arguments += ["--node-fingerprint", fingerprint]
        actual_run = subprocess.run
        def external(command, **kwargs):
            self.assertEqual(command[0], "node", "The required path must never invoke the Host builder/audits")
            return actual_run(command, **kwargs)
        with patch.dict(os.environ, {"HANLIN_REQUIRE_PREPARED_HOST_REUSE": mode}), \
                patch.object(archive_module, "REPOSITORY", self.root), \
                patch.object(sys, "argv", arguments), \
                patch.object(archive_module.subprocess, "run", side_effect=external), \
                redirect_stdout(io.StringIO()):
            return archive_module.main()

    def assert_refused_without_copy(self, *, mode="1", fingerprint=None):
        self.write_archive(self.archive)
        before_target = self.archive.read_bytes()
        before_proof = {path.name: path.read_bytes() for path in (self.root / "build/runtime-host").glob("*")}
        with patch.object(archive_module.shutil, "copyfile", wraps=shutil.copyfile) as copy:
            with self.assertRaisesRegex(RuntimeError, "required|Required"):
                self.sync(mode=mode, fingerprint=fingerprint)
            copy.assert_not_called()
        self.assertEqual(self.archive.read_bytes(), before_target)
        self.assertEqual({path.name: path.read_bytes() for path in (self.root / "build/runtime-host").glob("*")}, before_proof)

    def test_nested_sync_restores_exact_prepared_bytes_after_bundle_overwrite(self):
        self.proof()
        self.write_archive(self.archive, old_dependencies=True)
        retained = self.prepared.read_bytes(), self.metadata.read_bytes()
        self.assertEqual(self.sync(), 0)
        self.assertEqual(self.archive.read_bytes(), retained[0])
        self.assertEqual((self.prepared.read_bytes(), self.metadata.read_bytes()), retained)
        self.assertEqual(archive_module.validate_archive(self.archive, self.source, check_sources=True), [])

    def test_required_sync_preserves_the_prepared_archive_mode(self):
        self.proof()
        self.write_archive(self.archive, old_dependencies=True)
        self.prepared.chmod(0o644)
        self.archive.chmod(0o644)
        retained = self.prepared.read_bytes(), self.metadata.read_bytes()
        self.assertEqual(self.sync(), 0)
        self.assertEqual(stat.S_IMODE(self.archive.stat().st_mode), 0o644)
        self.assertEqual(stat.S_IMODE(self.prepared.stat().st_mode), 0o644)
        self.assertEqual(self.archive.read_bytes(), retained[0])
        self.assertEqual((self.prepared.read_bytes(), self.metadata.read_bytes()), retained)

    def test_missing_metadata_refuses_before_copy_or_builder(self):
        self.proof()
        self.metadata.unlink()
        self.assert_refused_without_copy()

    def test_missing_archive_refuses_before_copy_or_builder(self):
        self.proof()
        self.prepared.unlink()
        self.assert_refused_without_copy()

    def test_stale_source_refuses_before_copy_or_builder(self):
        self.proof()
        (self.source / "host.mjs").write_text("export default 'changed';")
        self.assert_refused_without_copy()

    def test_corrupt_retained_bytes_refuse_before_copy_or_builder(self):
        self.proof()
        self.prepared.write_bytes(b"corrupt retained archive")
        self.assert_refused_without_copy()

    def test_matching_hash_without_required_package_fails_full_verifier(self):
        self.proof(missing_package=True)
        self.assert_refused_without_copy()

    def test_incomplete_jitless_proof_refuses_before_copy_or_builder(self):
        data = self.proof()
        data["jitlessArchiveSmoke"] = "failed"
        self.metadata.write_text(json.dumps(data))
        self.assert_refused_without_copy()

    def test_current_node_is_required_even_if_a_different_fingerprint_is_supplied(self):
        different = json.loads(self.fingerprint)
        different["versions"]["node"] += ".different-control"
        different = json.dumps(different)
        self.proof(fingerprint=different)
        self.assert_refused_without_copy(fingerprint=different)

    def test_changed_helper_invalidates_its_own_prior_proof(self):
        helper = self.root / "helper-inputs" / "runtime_host_archive.py"
        helper.parent.mkdir()
        for name in ("runtime_host_archive.py", "prepare-runtime-host.sh",
                     "generate-yarn-unicode-patch.mjs", "generate-yarn-multiline-patch.mjs"):
            shutil.copyfile(Path(SPEC.origin).with_name(name), helper.with_name(name))
        shutil.copytree(Path(SPEC.origin).with_name("HostGrammarTools"), helper.with_name("HostGrammarTools"))
        with patch.object(archive_module, "__file__", str(helper)):
            self.proof()
            helper.write_bytes(helper.read_bytes() + b"\n# Changed helper source control\n")
            self.assert_refused_without_copy()

    def test_invalid_required_mode_refuses_before_copy_or_builder(self):
        self.proof()
        self.assert_refused_without_copy(mode="unexpected")

    def test_atomic_replace_failure_preserves_target_and_retained_proof(self):
        self.proof()
        self.write_archive(self.archive, old_dependencies=True)
        before = self.archive.read_bytes(), self.prepared.read_bytes(), self.metadata.read_bytes()
        before_names = set(self.root.iterdir())
        with patch.object(archive_module.os, "replace", side_effect=OSError("atomic replacement control")):
            with self.assertRaisesRegex(OSError, "atomic replacement control"):
                self.sync()
        self.assertEqual((self.archive.read_bytes(), self.prepared.read_bytes(), self.metadata.read_bytes()), before)
        self.assertEqual(set(self.root.iterdir()), before_names)

    def test_changed_copy_cannot_replace_target(self):
        self.proof()
        self.write_archive(self.archive, old_dependencies=True)
        before = self.archive.read_bytes(), self.prepared.read_bytes(), self.metadata.read_bytes()
        actual_copy = shutil.copyfile
        def corrupt_copy(source, target):
            actual_copy(source, target)
            Path(target).write_bytes(b"corrupted during copy control")
        with patch.object(archive_module.shutil, "copyfile", side_effect=corrupt_copy):
            with self.assertRaisesRegex(RuntimeError, "copy|copied"):
                self.sync()
        self.assertEqual((self.archive.read_bytes(), self.prepared.read_bytes(), self.metadata.read_bytes()), before)

    def test_default_sync_remains_available_without_any_prepared_proof(self):
        self.write_archive(self.archive)
        before = self.archive.read_bytes()
        self.assertEqual(self.sync(mode=""), 0)
        self.assertEqual(self.archive.read_bytes(), before)


def workflow_step(name):
    workflow = (Path(SPEC.origin).parents[2] / ".github/workflows/validate-app-split.yml").read_text()
    step = workflow.split("      - name: " + name + "\n", 1)[1].split("\n      - name:", 1)[0]
    run = step.split("        run: ", 1)[1]
    script = textwrap.dedent(run.split("\n", 1)[1]) if run.startswith("|\n") else run.strip() + "\n"
    return step, script


class PreparedHostSyncWorkflowTests(unittest.TestCase):
    """Execute the changed Bash preparation fragment with declared npm/Core ports."""

    def execute(self, reused, *, npm_exit=0, core_exit=0):
        _, script = workflow_step("Prepare existing native dependencies and Runtime host")
        start = script.index("node Scripts/ExpoNativeAPI/build-probes.mjs\n") + len("node Scripts/ExpoNativeAPI/build-probes.mjs\n")
        end = script.index("if [[ '${{ steps.host-proof.outputs.reused }}' == 'true' ]]; then", start)
        fragment = script[start:end]
        fragment = fragment.replace("${{ steps.host-proof.outputs.reused == 'true' && '1' || '' }}", "1" if reused == "true" else "")
        fragment = fragment.replace("${{ steps.host-proof.outputs.reused }}", reused)
        with tempfile.TemporaryDirectory() as temporary:
            program = '''set -euo pipefail
npm() { printf 'GRAMMAR'; printf ' <%s>' "$@"; printf '\\n'; return "$NPM_EXIT"; }
bash() { printf 'CORE <%s> MODE <%s>\\n' "$*" "${HANLIN_REQUIRE_PREPARED_HOST_REUSE-}"; return "$CORE_EXIT"; }
{
''' + fragment + "printf 'DOWNSTREAM\\n'\n} 2>&1 | tee \"$SPLIT_EVIDENCE/native-dependencies.log\"\n"
            return subprocess.run(["bash", "--noprofile", "--norc", "-c", program], capture_output=True, text=True,
                                  cwd=temporary, env=dict(os.environ, NPM_EXIT=str(npm_exit), CORE_EXIT=str(core_exit),
                                                         SPLIT_EVIDENCE=temporary, HANLIN_REQUIRE_PREPARED_HOST_REUSE=""))

    def test_authenticated_reuse_installs_original_grammar_before_required_nested_sync(self):
        result = self.execute("true")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("GRAMMAR <ci> <--prefix>", result.stdout)
        self.assertIn("/Scripts/Runtime/HostGrammarTools> <--ignore-scripts> <--workspaces=false> <--no-audit> <--no-fund>", result.stdout)
        self.assertIn("CORE <Scripts/Runtime/prepare-runtime-core.sh> MODE <1>", result.stdout)
        self.assertLess(result.stdout.index("GRAMMAR"), result.stdout.index("CORE"))

    def test_fresh_or_unrequested_host_retains_default_core_mode(self):
        for reused in ("false", "", "unexpected"):
            with self.subTest(reused=reused):
                result = self.execute(reused)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertNotIn("GRAMMAR", result.stdout)
                self.assertIn("CORE <Scripts/Runtime/prepare-runtime-core.sh> MODE <>", result.stdout)
                self.assertIn("DOWNSTREAM", result.stdout)

    def test_grammar_failure_is_terminal_before_core(self):
        result = self.execute("true", npm_exit=61)
        self.assertEqual(result.returncode, 61, result.stdout + result.stderr)
        self.assertNotIn("CORE", result.stdout)
        self.assertNotIn("DOWNSTREAM", result.stdout)

    def test_required_nested_sync_failure_propagates_through_original_pipeline(self):
        result = self.execute("true", core_exit=62)
        self.assertEqual(result.returncode, 62, result.stdout + result.stderr)
        self.assertNotIn("DOWNSTREAM", result.stdout)


class RequiredForegroundWorkflowTests(unittest.TestCase):
    """Run the actual workflow guard; the original helper result is a fixture port.

    Source/artifact/compiler authentication belongs to the unchanged original
    helper. These controls claim only requested-proof enforcement and failure flow.
    """

    required_expression = ("${{ inputs.sdk_native_locked_inputs && !inputs.paired_product_acceptance "
                           "&& !inputs.signed_release_archives && inputs.host_proof_run_id == '' "
                           "&& inputs.foreground_proof_run_id != '' }}")

    def receipt(self):
        return {"status": "REUSED_VERIFIED_PASS", "origin_run": "47237753102", "current_sha": "a" * 40,
                "count": 53, "source_files": 46, "runner_sources": 2,
                "origin_sha": "b" * 40, "origin_job": 145000000000, "artifact_id": 1,
                "artifact_sha256": "sha256:" + "c" * 64, "toolchain": "constructed helper-bound toolchain"}

    def execute(self, *, receipt=None, output="reused=false\nforeground_reused=true\n", required="true", helper_exit=0):
        _, script = workflow_step("Validate authentic unchanged Host and foreground proofs before reuse")
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            helper = root / "constructed-helper-port.py"
            helper.write_text('''import os, pathlib, sys
pathlib.Path(os.environ["GITHUB_OUTPUT"]).write_text(os.environ["CONTROL_OUTPUT"])
receipt = os.environ["CONTROL_RECEIPT"]
if receipt != "MISSING":
    (pathlib.Path(os.environ["SPLIT_EVIDENCE"]) / "foreground-reuse.json").write_text(receipt)
print("ORIGINAL_HELPER_BOUNDARY")
sys.exit(int(os.environ["CONTROL_HELPER_EXIT"]))
''')
            program = '''set -euo pipefail
python3() {
  if [[ "$1" == 'Scripts/ProductSplit/restore_host_proof.py' ]]; then
    command "$CONTROL_PYTHON" "$CONTROL_HELPER"
  else
    command "$CONTROL_PYTHON" "$@"
  fi
}
''' + script + "\nprintf 'DOWNSTREAM_FOREGROUND_OR_HOST\\n'\n"
            return subprocess.run(["bash", "--noprofile", "--norc", "-c", program], capture_output=True, text=True,
                                  cwd=root, env=dict(os.environ, CONTROL_PYTHON=sys.executable, CONTROL_HELPER=str(helper),
                                  CONTROL_OUTPUT=output, CONTROL_HELPER_EXIT=str(helper_exit),
                                  CONTROL_RECEIPT=json.dumps(self.receipt() if receipt is None else receipt) if not isinstance(receipt, str) else receipt,
                                  GITHUB_OUTPUT=str(root / "outputs"), SPLIT_EVIDENCE=str(root),
                                  REQUIRE_FOREGROUND_PROOF_REUSE=required, FOREGROUND_PROOF_RUN_ID="47237753102", GITHUB_SHA="a" * 40))

    def assert_terminal(self, **kwargs):
        result = self.execute(**kwargs)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("ORIGINAL_HELPER_BOUNDARY", result.stdout)
        self.assertNotIn("DOWNSTREAM_FOREGROUND_OR_HOST", result.stdout)

    def test_guard_is_scoped_to_explicit_locked_standalone_foreground_only(self):
        step, script = workflow_step("Validate authentic unchanged Host and foreground proofs before reuse")
        self.assertIn("REQUIRE_FOREGROUND_PROOF_REUSE: " + self.required_expression, step)
        self.assertIn("set -euo pipefail", script)
        self.assertLess(script.index("python3 Scripts/ProductSplit/restore_host_proof.py"), script.index("foreground-reuse.json"))

    def test_valid_original_output_and_exact_receipt_allow_continuation(self):
        result = self.execute()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("DOWNSTREAM_FOREGROUND_OR_HOST", result.stdout)

    def test_invalidated_or_unrequested_receipt_is_terminal(self):
        for status in ("INVALIDATED", "NOT_REQUESTED"):
            with self.subTest(status=status):
                self.assert_terminal(receipt={**self.receipt(), "status": status})

    def test_missing_false_or_duplicate_original_output_is_terminal(self):
        for output in ("reused=false\n", "foreground_reused=false\n", "foreground_reused=true\nforeground_reused=false\n",
                       "foreground_reused=true\nforeground_reused=true\n"):
            with self.subTest(output=output):
                self.assert_terminal(output=output)

    def test_wrong_origin_current_or_counts_are_terminal(self):
        for key, value in (("origin_run", "other-run"), ("current_sha", "b" * 40), ("count", 52),
                           ("source_files", 45), ("runner_sources", 1), ("count", "53"),
                           ("source_files", "46"), ("runner_sources", 2.0)):
            with self.subTest(key=key, value=value):
                self.assert_terminal(receipt={**self.receipt(), key: value})

    def test_missing_or_malformed_receipt_is_terminal(self):
        for receipt in ("MISSING", "{malformed", "[]"):
            with self.subTest(receipt=receipt):
                self.assert_terminal(receipt=receipt)

    def test_actual_helper_failure_cannot_be_masked_by_valid_receipt(self):
        self.assert_terminal(helper_exit=63)

    def test_original_other_modes_retain_their_fallback_semantics(self):
        result = self.execute(required="false", receipt={"status": "INVALIDATED"}, output="foreground_reused=false\n")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("DOWNSTREAM_FOREGROUND_OR_HOST", result.stdout)


if __name__ == "__main__":
    unittest.main()
