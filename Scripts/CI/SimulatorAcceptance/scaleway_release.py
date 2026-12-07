#!/usr/bin/env python3
"""Authenticate Scaleway's original release proof in the registered Actions run.

The Mac executes Apple verification and upload. Actions independently verifies
the actual IPA, complete original UI evidence and immutable transfer bindings.
No caller-provided PASS count substitutes for those inputs.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.request
import zipfile

import gate
import release_gate
import source_qualified_ui
from run_app import snapshot
from execution import finish_owned

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from verify_testflight_build import validated_source_sha

WORKFLOW = ".github/workflows/build-ios26-unsigned-ipa.yml"
HELPER = "Scripts/CI/verify_signed_release.sh"
REPOSITORY = "davidpovarsky/hanlin-ai"
MAX_ZIP_BYTES = 2 * 1024**3  # Preserve the original release-artifact bound.
RELEASE_WINDOW_SECONDS = 120 * 60  # Original full TestFlight job window.
ROLES = {
    "main": ("", "com.itorah.chavrusachat"),
    "share": ("PlugIns/ChavrusaChatShare.appex/", "com.itorah.chavrusachat.share"),
    "widgets": ("PlugIns/HanlinScriptingWidgets.appex/", "com.itorah.chavrusachat.widgets"),
    "translation": ("Extensions/ChavrusaChatTranslationProvider.appex/", "com.itorah.chavrusachat.translation-provider"),
    "notification": ("PlugIns/ChavrusaChatNotificationService.appex/", "com.itorah.chavrusachat.notification-service"),
}
PRIVACY_KEYS = (
    "NSAlarmKitUsageDescription", "NSCalendarsFullAccessUsageDescription", "NSCameraUsageDescription",
    "NSContactsUsageDescription", "NSFaceIDUsageDescription", "NSHealthClinicalHealthRecordsShareUsageDescription",
    "NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription", "NSLocationAlwaysAndWhenInUseUsageDescription",
    "NSLocationWhenInUseUsageDescription", "NSMicrophoneUsageDescription", "NSPhotoLibraryAddUsageDescription",
    "NSPhotoLibraryUsageDescription", "NSRemindersFullAccessUsageDescription", "NSSpeechRecognitionUsageDescription",
)


def now():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def timestamp(value):
    # GitHub emits UTC Z; Python 3.9 on an existing Mac needs the explicit offset.
    gate.require(isinstance(value, str), "Actual timestamp required")
    result = dt.datetime.fromisoformat(value.removesuffix("Z") + "+00:00" if value.endswith("Z") else value)
    gate.require(result.tzinfo is not None, "Timestamp timezone is required")
    return result


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":")).encode()


def file_hash(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def positive_id(value, label):
    gate.require(type(value) is int and value > 0, f"Actual positive {label} required")
    return value


def sha(value):
    gate.require(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value), "Exact SHA256 required")
    return value


def inventory(root):
    result = {}
    for path in sorted(root.rglob("*")):
        gate.require(not path.is_symlink(), "Evidence symlink is not admitted")
        if path.is_file():
            result[path.relative_to(root).as_posix()] = file_hash(path)
    return result


class GitHub:
    """Existing gh auth for draft transport, public HTTPS metadata on the Mac."""
    def __init__(self, repository=REPOSITORY, public=False):
        gate.require(repository == REPOSITORY, "Only the original Hanlin repository is admitted")
        self.repository, self.public = repository, public

    def get(self, suffix):
        endpoint = f"repos/{self.repository}/{suffix}"
        if self.public:
            request = urllib.request.Request("https://api.github.com/" + endpoint, headers={
                "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2026-03-10",
                "User-Agent": "Hanlin-Original-Release-Proof"})
            with urllib.request.urlopen(request, timeout=45) as response:
                return json.load(response)
        return json.loads(subprocess.check_output(["gh", "api", endpoint], timeout=60))

    def pages(self, suffix, key=None):
        rows = []
        for page in range(1, 1001):
            value = self.get(suffix + ("&" if "?" in suffix else "?") + f"per_page=100&page={page}")
            items = value[key] if key else value
            rows.extend(items)
            if len(items) < 100:
                return rows
        raise gate.GateError("GitHub pagination did not terminate")

    def download(self, asset, destination):
        gate.require(not self.public, "Authenticated draft downloads remain on the existing authorized route")
        gate.require(not destination.exists(), "Transfer destination already exists")
        with destination.open("xb") as stream:
            subprocess.run(["gh", "api", f"repos/{self.repository}/releases/assets/{asset['id']}",
                            "-H", "Accept: application/octet-stream"], stdout=stream, check=True, timeout=1800)
        gate.require(destination.stat().st_size == asset["size"], "Transferred asset size mismatch")
        gate.require("sha256:" + file_hash(destination) == asset["digest"], "Transferred asset digest mismatch")


def live_run(api, run_id, attempt, source):
    positive_id(run_id, "run ID"); positive_id(attempt, "run attempt")
    run = api.get(f"actions/runs/{run_id}")
    gate.require(run.get("id") == run_id and run.get("run_attempt") == attempt, "Stale/wrong actual run attempt")
    gate.require(run.get("path") == WORKFLOW and run.get("event") == "workflow_dispatch", "Unapproved native release invocation")
    gate.require(run.get("status") == "in_progress" and run.get("conclusion") is None, "Original release run is not currently running")
    gate.require(run.get("head_sha") == source and re.fullmatch(r"[0-9a-f]{40}", source), "Actual workflow source mismatch")
    repository = run.get("repository", {})
    gate.require(repository.get("full_name") == api.repository, "Foreign release repository")
    positive_id(repository.get("id"), "repository ID")
    gate.require(run.get("head_repository", {}).get("id") == repository["id"], "Forked release source")
    positive_id(run.get("actor", {}).get("id"), "dispatch actor")
    gate.require(run.get("triggering_actor", {}).get("id") == run["actor"]["id"], "Different retry actor requires a separate review")
    return run


def asset_metadata(api, release_id, asset_id, actor_id, expected=None):
    positive_id(release_id, "draft release ID"); positive_id(asset_id, "asset ID")
    members = api.pages(f"releases/{release_id}/assets")
    gate.require(sum(x.get("id") == asset_id for x in members) == 1, "Asset does not belong uniquely to the admitted draft")
    asset = api.get(f"releases/assets/{asset_id}")
    gate.require(asset.get("id") == asset_id and asset.get("state") == "uploaded", "Incomplete/mismatched repository asset")
    gate.require(asset.get("uploader", {}).get("id") == actor_id, "Asset uploader differs from the authenticated release actor")
    gate.require(isinstance(asset.get("name"), str) and PurePosixPath(asset["name"]).name == asset["name"] and "\\" not in asset["name"], "Invalid asset name")
    gate.require(type(asset.get("size")) is int and 0 < asset["size"] <= MAX_ZIP_BYTES, "Missing/oversized transfer asset")
    gate.require(re.fullmatch(r"sha256:[0-9a-f]{64}", asset.get("digest", "")), "Authenticated asset SHA256 missing")
    if expected is not None:
        gate.require({key: asset[key] for key in ("id", "name", "size", "digest")} == expected,
                     "Pinned asset ID/name/size/digest changed")
    return asset


def asset_ref(asset):
    return {key: asset[key] for key in ("id", "name", "size", "digest")}


def release_for_source(api, source, actor_id):
    matches = [x for x in api.pages("releases") if x.get("tag_name") == "hanlin-scaleway-release-" + source]
    gate.require(len(matches) == 1, "Exactly one source-specific draft release is required")
    release = api.get(f"releases/{positive_id(matches[0]['id'], 'release ID')}")
    gate.require(release.get("draft") is True and release.get("target_commitish") == source,
                 "Expected unpublished draft targeting the exact frozen source")
    gate.require(release.get("author", {}).get("id") == actor_id, "Draft author differs from the original dispatcher")
    return release


def named_asset(api, release_id, name, actor_id, optional=False):
    matches = [x for x in api.pages(f"releases/{release_id}/assets") if x.get("name") == name]
    if optional and not matches:
        return None
    gate.require(len(matches) == 1, "Missing/ambiguous named release asset: " + name)
    return asset_metadata(api, release_id, matches[0]["id"], actor_id)


def unpack(path, asset, destination):
    release_gate.extract_verified(path.read_bytes(), asset, destination)


def committed_hash(repo, source, relative):
    return gate.digest(subprocess.check_output(["git", "-C", str(repo), "show", f"{source}:{relative}"]))


def committed_ui(repo, proof, build, source):
    before = inventory(proof)
    result = source_qualified_ui.verify(repo, proof, build, source)
    gate.require(inventory(proof) == before, "Transferred UI summary was not canonical or checks changed proof")
    plan = gate.read(proof / "plan.json")
    expected_state = source_qualified_ui.expected_prepared(repo, proof, source)
    gate.require(gate.git(repo, "rev-parse", source + "^{tree}") == expected_state["source_tree"], "Full release source tree differs")
    for relative, expected in plan["inputs_sha256"].items():
        gate.require(committed_hash(repo, source, relative) == expected, "Original assertion/fixture/source bytes differ")
    state = gate.read(proof / "prepared-inputs.json")
    gate.require(state.get("source_sha") == plan["candidate_source_sha"]
                 and state.get("source_tree") == plan["candidate_tree"] and state.get("prepared_sha256")
                 and expected_state.get("source_sha") == source,
                 "Complete original prepared source/input and release identity missing")
    return result


def ipa_facts(ipa, build):
    """Recompute portable original IPA identities from bytes, never a PASS label.

    Native codesign/security/lipo/dwarfdump checks remain in the original Mac
    validator; their execution is separately bound to this exact IPA digest.
    """
    with zipfile.ZipFile(ipa) as archive:
        names = archive.namelist()
        gate.require(len(names) == len(set(names)), "Duplicate IPA ZIP entry")
        gate.require(all(not PurePosixPath(n).is_absolute() and ".." not in PurePosixPath(n).parts and "\\" not in n for n in names), "Unsafe IPA member")
        roots = [n.removesuffix("Info.plist") for n in names if re.fullmatch(r"Payload/[^/]+\.app/Info.plist", n)]
        gate.require(len(roots) == 1, "Exactly one actual main application required")
        root = roots[0]; bundles = {}
        for role, (relative, bundle_id) in ROLES.items():
            prefix = root + relative
            info = plistlib.loads(archive.read(prefix + "Info.plist"))
            gate.require(info.get("CFBundleIdentifier") == bundle_id and str(info.get("CFBundleVersion")) == build, "IPA app/extension identity or build mismatch")
            executable = info.get("CFBundleExecutable", "")
            gate.require(executable and "/" not in executable and "\\" not in executable and executable not in {".", ".."}, "Invalid bundle executable")
            binary = archive.read(prefix + executable)
            profile = archive.read(prefix + "embedded.mobileprovision")
            gate.require(binary and profile, "Actual signed executable/profile bytes missing")
            bundles[role] = {"bundle_id": bundle_id, "build_number": build,
                             "info_sha256": gate.digest(archive.read(prefix + "Info.plist")),
                             "executable_sha256": gate.digest(binary), "profile_sha256": gate.digest(profile)}
            if role == "main":
                gate.require(info.get("CFBundleDisplayName") == "Hanlin AI", "Unexpected original app display name")
                gate.require(all(isinstance(info.get(k), str) and info[k].strip() for k in PRIVACY_KEYS), "Missing original privacy-purpose string")
                gate.require(info.get("com.apple.developer.translation-ui-provider.network-access") is True, "Translation network capability missing")
                marketing = info["CFBundleShortVersionString"]
            if role == "translation":
                gate.require(info.get("CFBundleDisplayName") and info.get("EXAppExtensionAttributes", {}).get("EXExtensionPointIdentifier") == "com.apple.public.translation-ui-provider", "Translation extension contract differs")
        gate.require(not any(n.startswith(root + "PlugIns/ChavrusaChatTranslationProvider.appex/") for n in names), "Translation extension is in PlugIns")
        frameworks = {}
        pattern = re.escape(root) + r"Frameworks/([^/]+)\.framework/Info\.plist"
        for name in names:
            match = re.fullmatch(pattern, name)
            if match:
                info = plistlib.loads(archive.read(name)); binary_name = name.removesuffix("Info.plist") + match[1]
                gate.require(info.get("CFBundlePackageType") == "FMWK" and re.fullmatch(r"[0-9]+(\.[0-9]+){0,2}", str(info.get("MinimumOSVersion", ""))), "Invalid embedded framework metadata")
                frameworks[match[1]] = {"binary_sha256": gate.digest(archive.read(binary_name)), "minimum_os": str(info["MinimumOSVersion"])}
        gate.require("NodeMobile" in frameworks, "Original packaged Node framework missing")
        return {"ipa_sha256": file_hash(ipa), "ipa_bytes": ipa.stat().st_size,
                "marketing_version": marketing, "bundles": bundles, "frameworks": frameworks}


def verify_signed_receipt(repo, signed, ipa, proof, source, build):
    receipt = gate.read(signed / "signed-verification.json")
    gate.require(receipt.get("schema_version") == 1 and receipt.get("kind") == "original-native-signed-verification", "Original signed verification receipt missing")
    gate.require(receipt.get("source_sha") == source and receipt.get("source_tree") == gate.git(repo, "rev-parse", source + "^{tree}") and receipt.get("build_number") == build, "Signed verification source/tree/build mismatch")
    process = receipt.get("process", {})
    gate.require(process.get("runner_os") == "Darwin" and type(process.get("exit_code")) is int and process["exit_code"] == 0 and process.get("timed_out") is False and process.get("interrupted") is False and str(process.get("xcode_version", "")).startswith("Xcode 27."), "Actual original native validation did not succeed")
    gate.require(receipt.get("validator_sha256") == committed_hash(repo, source, HELPER), "Signed verification used another validator source")
    gate.require(receipt.get("producer_sha256") == committed_hash(repo, source, "Scripts/CI/SimulatorAcceptance/scaleway_release.py"), "Native receipt producer source differs")
    for name, expected in receipt.get("files_sha256", {}).items():
        gate.require(file_hash(gate.safe_path(signed, name)) == sha(expected), "Signed execution evidence changed")
    gate.require(set(receipt.get("files_sha256", {})) == {"stdout.log", "stderr.log", "native-facts.json"}, "Incomplete original native execution evidence")
    gate.require(process.get("stdout_sha256") == receipt["files_sha256"]["stdout.log"] and process.get("stderr_sha256") == receipt["files_sha256"]["stderr.log"], "Native process/log binding differs")
    argv = process.get("argv", [])
    gate.require(len(argv) > 3 and argv[0] == "bash" and str(argv[1]).endswith("/" + HELPER) and "--source-sha" in argv and argv[argv.index("--source-sha") + 1] == source, "Actual original validator command missing")
    gate.require(receipt.get("prepared_inputs_sha256") == file_hash(proof / "prepared-inputs.json"), "Signed validation did not use the UI-tested prepared inputs")
    gate.require(set(inventory(signed)) == {"signed-verification.json", "stdout.log", "stderr.log", "native-facts.json", "signed.stdout.log", "signed.stderr.log", "signed.process.json"}, "Unexpected or missing signed evidence files")
    stored_process = gate.read(signed / "signed.process.json")
    gate.require(stored_process == {k: v for k, v in process.items() if k not in {"runner_os", "xcode_version"}}, "Stored actual native process differs")
    gate.require(file_hash(signed / "signed.stdout.log") == process["stdout_sha256"] and file_hash(signed / "signed.stderr.log") == process["stderr_sha256"], "Original native process logs differ")
    actual = ipa_facts(ipa, build)
    gate.require(receipt.get("ipa") == actual, "Actual IPA bytes differ from native-verified payload")
    facts = gate.read(signed / "native-facts.json")
    gate.require(set(facts.get("roles", {})) == set(ROLES), "Native role evidence is incomplete")
    for role, (_, bundle_id) in ROLES.items():
        role_facts = facts["roles"][role]
        gate.require(role_facts.get("bundle_id") == bundle_id and role_facts.get("ipa_profile_sha256") == actual["bundles"][role]["profile_sha256"], "Native profile does not bind actual IPA")
        gate.require(role_facts.get("application_identifier") == facts["team_id"] + "." + bundle_id and role_facts.get("profile_application_identifier") == role_facts["application_identifier"], "Native signed/profile identities differ")
        gate.require({"group.com.itorah.chavrusachat", "group.com.itorah.shared"} <= set(role_facts.get("app_groups", [])), "Native signed App Groups missing")
    runtime = facts["runtime"]
    state = gate.read(proof / "prepared-inputs.json")["prepared_sha256"]
    gate.require(runtime.get("sourceSHA") == source and runtime.get("packagedManifestMatches") is True, "Original packaged runtime source differs")
    gate.require(runtime.get("runtimeHostArchiveSha256") == state.get("AI_HLY/RuntimeHostResources.zip"), "Runtime Host differs from UI-prepared input")
    with zipfile.ZipFile(ipa) as archive:
        root = next(n.removesuffix("Info.plist") for n in archive.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info.plist", n))
        resource = runtime.get("resourceBundle", "")
        gate.require(resource and not PurePosixPath(resource).is_absolute() and ".." not in PurePosixPath(resource).parts, "Invalid original runtime resource location")
        gate.require(gate.digest(archive.read(root + resource + "/RuntimeHostResources.zip")) == runtime["runtimeHostArchiveSha256"], "IPA Runtime Host bytes differ")
        gate.require(gate.digest(archive.read(root + resource + "/RuntimeManifest.json")) == state.get("AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json"), "IPA runtime manifest differs from UI-prepared input")
    return actual, receipt


def admit(api, repo, output, source, run_id, attempt):
    validated_source_sha(repo, source)
    run = live_run(api, run_id, attempt, source)
    actor = run["actor"]["id"]
    release = release_for_source(api, source, actor)
    request_asset = named_asset(api, release["id"], "request.json", actor)
    gate.require(request_asset["size"] <= 1024**2 and timestamp(request_asset["created_at"]) <= timestamp(run["created_at"]), "Request was not frozen before the original dispatch")
    output.mkdir(parents=True, exist_ok=False)
    api.download(request_asset, output / "request.json")
    request = gate.read(output / "request.json")
    gate.require(request.get("schema_version") == 1 and request.get("kind") == "scaleway-native-request", "Invalid native release request")
    gate.require(request.get("repository") == api.repository and request.get("repository_id") == run["repository"]["id"], "Request repository differs")
    gate.require(request.get("source_sha") == source and request.get("source_tree") == gate.git(repo, "rev-parse", "HEAD^{tree}"), "Request source/tree differs")
    gate.require(request.get("contract_sha256") == file_hash(gate.POLICY_PATH), "Request changed the original UI contract")
    build = request.get("build_number", "")
    gate.require(re.fullmatch(r"[0-9]+", build), "Exact reserved build required")
    gate.require(set(request.get("assets", {})) == {"ui", "ipa", "signed"}, "Complete pre-upload asset closure required")
    gate.require(len({v.get("id") for v in request["assets"].values()}) == 3, "Repeated pre-upload asset IDs")
    resolved = {}
    for role, expected in request["assets"].items():
        metadata = asset_metadata(api, release["id"], expected["id"], actor, expected)
        path = output / (role + (".ipa" if role == "ipa" else ".zip"))
        api.download(metadata, path); resolved[role] = asset_ref(metadata)
        if role != "ipa":
            unpack(path, metadata, output / role)
    proof = output / "ui"
    gate.require(not (proof / "release-binding.json").exists() and not (proof / "uploaded-build.json").exists(), "Pre-upload request contains replayed upload binding")
    ui_result = committed_ui(repo, proof, build, source)
    actual, native = verify_signed_receipt(repo, output / "signed", output / "ipa.ipa", proof, source, build)
    gate.require(actual["marketing_version"] == request.get("marketing_version"), "Requested marketing version differs from IPA")
    existing = api.pages(f"actions/artifacts?name=Hanlin-App-UI-{build}", "artifacts")
    gate.require(not [x for x in existing if x.get("name") == "Hanlin-App-UI-" + build and not x.get("expired")], "Build already has retained original UI proof; do not create an ambiguous origin")
    record = {"schema_version": 1, "kind": "scaleway-release-admission", "status": "ADMITTED_NOT_UPLOADED",
              "repository": api.repository, "repository_id": run["repository"]["id"], "run_id": run_id,
              "run_attempt": attempt, "source_sha": source, "source_tree": request["source_tree"],
              "build_number": build, "contract_sha256": request["contract_sha256"],
              "release_id": release["id"], "uploader_id": actor, "request_asset": asset_ref(request_asset),
              "assets": resolved, "ipa_sha256": actual["ipa_sha256"], "marketing_version": actual["marketing_version"],
              "ui_inventory_sha256": gate.digest(canonical(inventory(proof))),
              "signed_receipt_sha256": file_hash(output / "signed/signed-verification.json"),
              "ui_counts": ui_result["counts"], "admitted_at": now()}
    gate.write(output / "admission.json", record)
    return record


def authenticate_admission(api, repo, artifact_id, archive, output, source, run_id, attempt):
    """The Mac verifies Windows-transferred bytes against live public metadata."""
    run = live_run(api, run_id, attempt, source)
    artifact = api.get(f"actions/artifacts/{positive_id(artifact_id, 'admission artifact ID')}")
    gate.require(artifact.get("id") == artifact_id and artifact.get("name") == f"Hanlin-Scaleway-Admission-{run_id}-{attempt}" and not artifact.get("expired"), "Wrong/expired admission artifact")
    origin = artifact.get("workflow_run", {})
    gate.require(origin.get("id") == run_id and origin.get("head_sha") == source and origin.get("repository_id") == origin.get("head_repository_id") == run["repository"]["id"], "Admission artifact origin mismatch")
    gate.require(0 < archive.stat().st_size == artifact.get("size_in_bytes", 0) <= 16 * 1024**2, "Invalid admission ZIP size")
    release_gate.extract_verified(archive.read_bytes(), artifact, output)
    gate.require(set(inventory(output)) == {"admission.json"}, "Unexpected admission artifact members")
    admission = gate.read(output / "admission.json")
    gate.require(admission.get("schema_version") == 1 and admission.get("kind") == "scaleway-release-admission" and admission.get("status") == "ADMITTED_NOT_UPLOADED", "Original pre-upload admission missing")
    gate.require(admission.get("run_id") == run_id and admission.get("run_attempt") == attempt and admission.get("source_sha") == source and admission.get("repository_id") == run["repository"]["id"] and admission.get("repository") == api.repository, "Replayed/different admission identity")
    gate.require(admission.get("source_tree") == gate.git(repo, "rev-parse", "HEAD^{tree}") and admission.get("contract_sha256") == file_hash(gate.POLICY_PATH), "Admission source tree/contract changed")
    return admission


def verify_final(api, repo, output, admission, final_asset):
    source, build = admission["source_sha"], admission["build_number"]
    run = live_run(api, admission["run_id"], admission["run_attempt"], source)
    gate.require(final_asset["size"] <= 1024**2 and timestamp(final_asset["created_at"]) >= timestamp(run["run_started_at"]), "Stale final manifest predates this real run attempt")
    asset_metadata(api, admission["release_id"], admission["request_asset"]["id"], admission["uploader_id"], admission["request_asset"])
    api.download(final_asset, output / "final.json")
    final = gate.read(output / "final.json")
    for key in ("repository", "repository_id", "source_sha", "source_tree", "run_id", "run_attempt", "build_number", "contract_sha256", "ipa_sha256"):
        gate.require(final.get(key) == admission[key], "Final evidence changed admitted " + key)
    gate.require(final.get("schema_version") == 1 and final.get("kind") == "scaleway-native-final", "Invalid final release manifest")
    gate.require(final.get("admission_sha256") == file_hash(output / "admission.json") and final.get("request_asset") == admission["request_asset"], "Final evidence lacks exact pre-admission binding")
    gate.require(set(final.get("assets", {})) == {"ui", "upload"}, "Final original proof/upload evidence missing")
    for role, expected in final["assets"].items():
        metadata = asset_metadata(api, admission["release_id"], expected["id"], admission["uploader_id"], expected)
        path = output / ("final-" + role + ".zip")
        api.download(metadata, path); unpack(path, metadata, output / ("final-" + role))
    proof, upload = output / "final-ui", output / "final-upload"
    for relative, expected in inventory(output / "ui").items():
        gate.require(file_hash(gate.safe_path(proof, relative)) == expected, "Final proof changed a pre-admitted original input/result")
    gate.require(set(inventory(proof)) - set(inventory(output / "ui")) == {"release-binding.json", "uploaded-build.json"}, "Unexpected final UI additions or omitted binding")
    result, binding, uploaded = release_gate.verify_bound_payload(repo, proof, build, source, admission["run_id"])
    gate.require(binding["ipa_sha256"] == admission["ipa_sha256"] and binding["marketing_version"] == admission["marketing_version"], "Upload differs from actual pre-verified IPA")
    execution = gate.read(upload / "native-upload.json")
    gate.require(execution.get("producer_sha256") == committed_hash(repo, source, "Scripts/CI/SimulatorAcceptance/scaleway_release.py") and execution.get("asc_verifier_sha256") == committed_hash(repo, source, "Scripts/CI/verify_testflight_build.py"), "Actual native upload/ASC verifier source changed")
    verify_upload_receipt(upload, admission, uploaded, file_hash(output / "admission.json"))
    gate.write(output / "finalization.json", {"status": "ORIGINAL_PROOF_VERIFIED_PENDING_WORKFLOW_COMPLETION",
               "source_sha": source, "run_id": admission["run_id"], "run_attempt": admission["run_attempt"],
               "build_number": build, "final_asset": asset_ref(final_asset), "ui_counts": result["counts"],
               "app_store_build_id": uploaded["app_store_build_id"], "app_store_app_id": uploaded["app_store_app_id"]})
    return result


def wait_final(api, repo, output, wait_seconds=RELEASE_WINDOW_SECONDS, clock=time.monotonic, sleep=time.sleep):
    gate.require(0 < wait_seconds <= RELEASE_WINDOW_SECONDS, "Invalid original release wait window")
    admission = gate.read(output / "admission.json")
    deadline = clock() + wait_seconds
    name = f"final-{admission['run_id']}-{admission['run_attempt']}.json"
    while True:
        live_run(api, admission["run_id"], admission["run_attempt"], admission["source_sha"])
        asset = named_asset(api, admission["release_id"], name, admission["uploader_id"], optional=True)
        if asset:
            return verify_final(api, repo, output, admission, asset)
        gate.require(clock() < deadline, "Original release window elapsed; no final proof was fabricated")
        sleep(min(30, max(0, deadline - clock())))


def capture_process(argv, output, label, env=None, timeout=RELEASE_WINDOW_SECONDS):
    """Record an actual child result, including failures; never accept a result argument."""
    started = now()
    stdout, stderr = output / (label + ".stdout.log"), output / (label + ".stderr.log")
    receipt_path = output / (label + ".process.json")
    # Existing evidence belongs to the earlier invocation, including partial
    # captures and dangling links. Claim the receipt exclusively before launch
    # so concurrent callers cannot both own the same label.
    for artifact in (stdout, stderr, receipt_path):
        gate.require(not os.path.lexists(artifact), "Original capture artifact already exists: " + str(artifact))
    redacted = [str(x) for x in argv]
    for flag in ("--apiKey", "--apiIssuer"):
        if flag in redacted:
            redacted[redacted.index(flag) + 1] = "<existing-private-setting>"
    record = {"argv": redacted, "started_at": started, "timeout_seconds": timeout,
              "timed_out": False, "interrupted": False, "stdout": stdout.name, "stderr": stderr.name}
    process = None
    with receipt_path.open("x", encoding="utf-8", newline="\n") as receipt_stream:
        try:
            with stdout.open("xb") as out, stderr.open("xb") as err:
                process = subprocess.Popen([str(x) for x in argv], stdout=out, stderr=err, env=env, start_new_session=True)
                record["owned_process_group"] = process.pid
                try:
                    process.wait(timeout=timeout)
                except subprocess.TimeoutExpired:
                    record["timed_out"] = True
                except BaseException:
                    record["interrupted"] = True
                    raise
        finally:
            try:
                if process is not None:
                    # Transporter descendants can outlive a successful leader too.
                    # Keep the original timeout/interruption signal and close the group.
                    try:
                        record["termination"] = finish_owned(process, signal.SIGKILL
                            if record["timed_out"] or record["interrupted"] else signal.SIGTERM)
                    except BaseException as error:
                        record["termination"] = getattr(error, "termination", {
                            "owned_process_group": process.pid, "owned_group_status": "UNRESOLVED",
                            "owned_process_group_empty": False, "error": repr(error)})
                        raise
            finally:
                record.update(exit_code=process.returncode if process is not None else None, finished_at=now())
                for name, path in (("stdout", stdout), ("stderr", stderr)):
                    if path.is_file(): record[name + "_sha256"] = file_hash(path)
                receipt_stream.write(json.dumps(record, indent=2) + "\n")
    gate.require(not record["timed_out"], "Original native command timed out: " + label)
    gate.require(record["exit_code"] == 0, "Original native command failed: " + label)
    return record


def require_native(repo, source):
    gate.require(platform.system() == "Darwin", "Actual native execution requires the Mac")
    validated_source_sha(repo, source)
    for relative in (HELPER, "Scripts/CI/SimulatorAcceptance/scaleway_release.py", "Scripts/CI/SimulatorAcceptance/release_gate.py",
                     "Scripts/CI/SimulatorAcceptance/source_qualified_ui.py", "Scripts/CI/verify_testflight_build.py"):
        gate.require(file_hash(repo / relative) == committed_hash(repo, source, relative), "Native release implementation is not frozen in source")
    xcode = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
    gate.require(xcode.startswith("Xcode 27."), "Original stable Xcode 27 required")
    return xcode


def native_verify(repo, source, build, ipa, ui, output, build_dir, verify_dir, team_id, runtime_run_id=""):
    xcode = require_native(repo, source)
    gate.require(snapshot(repo) == source_qualified_ui.expected_prepared(repo, ui, source), "Native verification source differs from UI inputs")
    committed_ui(repo, ui, build, source)
    output.mkdir(parents=True, exist_ok=False)
    before = file_hash(ipa)
    process = capture_process(["bash", repo / HELPER, "--source-sha", source, "--ipa", ipa,
        "--build-number", build, "--build-dir", build_dir, "--verify-dir", verify_dir,
        "--team-id", team_id, "--runtime-artifact-run-id", runtime_run_id], output, "signed")
    gate.require(file_hash(ipa) == before and snapshot(repo) == source_qualified_ui.expected_prepared(repo, ui, source), "IPA or prepared inputs changed during native verification")
    actual = ipa_facts(ipa, build)
    roles = {}
    logs = build_dir / "logs"
    for role, (_, bundle_id) in ROLES.items():
        entitlements = plistlib.loads((logs / (role + "-signed-entitlements.plist")).read_bytes())
        profile = plistlib.loads((logs / (role + "-embedded-profile.plist")).read_bytes())
        roles[role] = {"bundle_id": bundle_id, "ipa_profile_sha256": actual["bundles"][role]["profile_sha256"],
                       "application_identifier": entitlements["application-identifier"],
                       "profile_application_identifier": profile["Entitlements"]["application-identifier"],
                       "app_groups": entitlements["com.apple.security.application-groups"],
                       "profile_uuid": profile["UUID"],
                       "signed_entitlements_sha256": file_hash(logs / (role + "-signed-entitlements.plist"))}
    facts = {"team_id": team_id, "roles": roles, "runtime": gate.read(logs / "runtime-distribution.json"),
             "source_node_uuids": (logs / "node-source-uuid.txt").read_text().splitlines(),
             "packaged_node_uuids": (logs / "node-packaged-uuid.txt").read_text().splitlines()}
    gate.require(facts["source_node_uuids"] and facts["source_node_uuids"] == facts["packaged_node_uuids"], "Original Node UUID binding differs")
    gate.write(output / "native-facts.json", facts)
    shutil.copyfile(output / "signed.stdout.log", output / "stdout.log")
    shutil.copyfile(output / "signed.stderr.log", output / "stderr.log")
    process.update(runner_os=platform.system(), xcode_version=xcode)
    receipt = {"schema_version": 1, "kind": "original-native-signed-verification",
               "source_sha": source, "source_tree": gate.git(repo, "rev-parse", "HEAD^{tree}"), "build_number": build,
               "validator_sha256": committed_hash(repo, source, HELPER), "ipa": actual, "process": process,
               "producer_sha256": committed_hash(repo, source, "Scripts/CI/SimulatorAcceptance/scaleway_release.py"),
               "prepared_inputs_sha256": file_hash(ui / "prepared-inputs.json"),
               "files_sha256": {name: file_hash(output / name) for name in ("stdout.log", "stderr.log", "native-facts.json")}}
    gate.write(output / "signed-verification.json", receipt)
    verify_signed_receipt(repo, output, ipa, ui, source, build)
    return receipt


def native_upload(repo, source, ipa, ui, signed, output, artifact_id, admission_zip, run_id, attempt, asc_python, audience_source=None):
    """Only an actual Mac command can create the upload execution receipt."""
    xcode = require_native(repo, source)
    output.mkdir(parents=True, exist_ok=False)
    api = GitHub(public=True)
    admission = authenticate_admission(api, repo, artifact_id, admission_zip, output / "admission", source, run_id, attempt)
    build = admission["build_number"]
    gate.require(file_hash(ipa) == admission["ipa_sha256"] and file_hash(signed / "signed-verification.json") == admission["signed_receipt_sha256"], "Native upload is not the admitted signed IPA")
    gate.require(gate.digest(canonical(inventory(ui))) == admission["ui_inventory_sha256"], "Native upload UI packet changed after admission")
    verify_signed_receipt(repo, signed, ipa, ui, source, build)
    for name in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH"):
        gate.require(bool(os.environ.get(name)), "Existing signing setting missing: " + name)
    gate.require(Path(os.environ["ASC_KEY_PATH"]).is_file(), "Existing private ASC key file missing")
    gate.require(asc_python.is_file(), "Existing ASC verifier Python missing")
    release_gate.seal(repo, ui, build, ipa, str(run_id))
    common = ["xcrun", "altool"]
    tail = ["-f", str(ipa), "-t", "ios", "--apiKey", os.environ["ASC_KEY_ID"], "--apiIssuer", os.environ["ASC_ISSUER_ID"]]
    started = time.monotonic(); processes = {}
    for label, flag in (("validate", "--validate-app"), ("upload", "--upload-app")):
        live_run(api, run_id, attempt, source)
        gate.require(file_hash(ipa) == admission["ipa_sha256"], "Admitted IPA changed before Apple operation")
        remaining = RELEASE_WINDOW_SECONDS - (time.monotonic() - started)
        gate.require(remaining > 0, "Original release window elapsed before Apple operation")
        processes[label] = capture_process(common + [flag] + tail, output, label, timeout=remaining)
    live_run(api, run_id, attempt, source)
    env = dict(os.environ, BUILD_DIR=str(output / "asc-readback"))
    args = [str(asc_python), str(repo / "Scripts/CI/verify_testflight_build.py"), build, "--source-sha", source]
    if audience_source is not None:
        gate.require(str(audience_source).isdigit(), "Invalid existing audience build")
        args += ["--reuse-internal-audience-from", str(audience_source)]
    remaining = RELEASE_WINDOW_SECONDS - (time.monotonic() - started)
    gate.require(remaining > 0, "Original release window elapsed before ASC readback")
    processes["readback"] = capture_process(args, output, "readback", env=env, timeout=remaining)
    readiness = output / "asc-readback/logs/testflight-readiness.json"
    release_gate.bind_uploaded(ui, readiness)
    shutil.copyfile(readiness, output / "readiness.json")
    gate.require(file_hash(ipa) == admission["ipa_sha256"] and snapshot(repo) == source_qualified_ui.expected_prepared(repo, ui, source), "Uploaded IPA/source changed")
    receipt = {"schema_version": 1, "kind": "original-native-upload", "source_sha": source,
               "source_tree": admission["source_tree"], "build_number": build, "run_id": run_id, "run_attempt": attempt,
               "admission_sha256": file_hash(output / "admission/admission.json"), "ipa_sha256": file_hash(ipa),
               "runner_os": platform.system(), "xcode_version": xcode, "processes": processes,
               "producer_sha256": committed_hash(repo, source, "Scripts/CI/SimulatorAcceptance/scaleway_release.py"),
               "asc_verifier_sha256": committed_hash(repo, source, "Scripts/CI/verify_testflight_build.py"),
               "readiness_sha256": file_hash(output / "readiness.json")}
    gate.write(output / "native-upload.json", receipt)
    return receipt


def verify_upload_receipt(upload, admission, uploaded, admission_sha256):
    receipt = gate.read(upload / "native-upload.json")
    gate.require(receipt.get("schema_version") == 1 and receipt.get("kind") == "original-native-upload", "Original actual upload execution receipt missing")
    for key in ("source_sha", "source_tree", "build_number", "run_id", "run_attempt", "ipa_sha256"):
        gate.require(receipt.get(key) == admission[key], "Actual upload differs from admitted " + key)
    gate.require(receipt.get("admission_sha256") == sha(admission_sha256), "Actual upload admission changed")
    gate.require(receipt.get("runner_os") == "Darwin" and str(receipt.get("xcode_version", "")).startswith("Xcode 27."), "Native upload executor identity missing")
    gate.require(set(receipt.get("processes", {})) == {"validate", "upload", "readback"}, "Actual validation/upload/readback processes missing")
    expected_files = {"native-upload.json", "readiness.json", "admission/admission.json", "asc-readback/logs/testflight-readiness.json"}
    expected_files.update(label + suffix for label in ("validate", "upload", "readback") for suffix in (".stdout.log", ".stderr.log", ".process.json"))
    gate.require(set(inventory(upload)) == expected_files, "Unexpected or missing native upload evidence files")
    gate.require(file_hash(upload / "admission/admission.json") == admission_sha256, "Retained actual admission differs")
    previous = timestamp(admission["admitted_at"])
    for label in ("validate", "upload", "readback"):
        process = receipt["processes"][label]
        gate.require(gate.read(upload / (label + ".process.json")) == process, "Stored actual Apple process differs")
        gate.require(type(process.get("exit_code")) is int and process["exit_code"] == 0 and process.get("timed_out") is False and process.get("interrupted") is False, "Original Apple operation failed or timed out")
        start, finish = timestamp(process["started_at"]), timestamp(process["finished_at"])
        gate.require(previous <= start <= finish, "Replayed/out-of-order native upload execution")
        previous = finish
        for stream in ("stdout", "stderr"):
            gate.require(file_hash(gate.safe_path(upload, process[stream])) == sha(process[stream + "_sha256"]), "Raw Apple operation log changed")
        argv = process.get("argv", [])
        if label in {"validate", "upload"}:
            gate.require(argv[:3] == ["xcrun", "altool", "--" + label + "-app"] and "--apiKey" in argv and "--apiIssuer" in argv and "-f" in argv, "Original altool invocation missing")
        else:
            gate.require(len(argv) >= 5 and str(argv[1]).endswith("/Scripts/CI/verify_testflight_build.py") and argv[2] == admission["build_number"] and "--source-sha" in argv and argv[argv.index("--source-sha") + 1] == admission["source_sha"], "Original source-bound ASC verifier was not used")
    readiness = gate.read(upload / "readiness.json")
    gate.require(file_hash(upload / "readiness.json") == receipt.get("readiness_sha256"), "ASC readback bytes changed")
    gate.require(file_hash(upload / "asc-readback/logs/testflight-readiness.json") == receipt["readiness_sha256"], "Original ASC verifier output differs")
    gate.require(readiness == uploaded.get("readiness"), "Uploaded binding differs from original ASC response")
    gate.require(readiness.get("sourceSHA", readiness.get("verificationSHA")) == admission["source_sha"], "Actual ASC readback source differs")
    gate.require(readiness.get("processingState") == "VALID" and readiness.get("internalBuildState") in {"READY_FOR_BETA_TESTING", "IN_BETA_TESTING"}, "Actual ASC processing/internal availability not accepted")
    gate.require(readiness.get("buildNumber") == admission["build_number"] and readiness.get("appID") == uploaded["app_store_app_id"] and readiness.get("buildID") == uploaded["app_store_build_id"], "Actual ASC app/build binding differs")


def write_manifest(repo, source, output, refs_path, files_path, build=None, admission_path=None):
    validated_source_sha(repo, source)
    refs, files = gate.read(refs_path), gate.read(files_path)
    expected = {"ui", "ipa", "signed"} if admission_path is None else {"ui", "upload"}
    gate.require(set(refs) == set(files) == expected, "Exact transfer closure required")
    for role, reference in refs.items():
        gate.require(set(reference) == {"id", "name", "size", "digest"}, "Exact GitHub asset identity fields required")
        positive_id(reference["id"], "uploaded asset ID")
        local = Path(files[role])
        gate.require(local.is_file() and local.stat().st_size == reference["size"] and "sha256:" + file_hash(local) == reference["digest"], "Local file differs from authenticated uploaded asset")
    if admission_path is None:
        actual = ipa_facts(Path(files["ipa"]), build)
        manifest = {"schema_version": 1, "kind": "scaleway-native-request", "repository": REPOSITORY,
                    "repository_id": 1295277723, "source_sha": source, "source_tree": gate.git(repo, "rev-parse", "HEAD^{tree}"),
                    "build_number": build, "marketing_version": actual["marketing_version"], "contract_sha256": file_hash(gate.POLICY_PATH), "assets": refs}
    else:
        admission = gate.read(admission_path)
        gate.require(admission["source_sha"] == source, "Final manifest source changed")
        manifest = {key: admission[key] for key in ("repository", "repository_id", "source_sha", "source_tree", "run_id", "run_attempt", "build_number", "contract_sha256", "ipa_sha256")}
        manifest.update(schema_version=1, kind="scaleway-native-final", assets=refs, request_asset=admission["request_asset"], admission_sha256=file_hash(admission_path))
    gate.require(not output.exists(), "Do not overwrite an immutable transfer manifest")
    gate.write(output, manifest)
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("admit", "finalize", "native-verify", "native-upload", "request", "final-manifest"))
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--repository", default=REPOSITORY)
    parser.add_argument("--run-id", type=int)
    parser.add_argument("--run-attempt", type=int)
    parser.add_argument("--build-number")
    parser.add_argument("--ipa", type=Path)
    parser.add_argument("--ui-evidence", type=Path)
    parser.add_argument("--signed-evidence", type=Path)
    parser.add_argument("--build-dir", type=Path)
    parser.add_argument("--verify-dir", type=Path)
    parser.add_argument("--team-id")
    parser.add_argument("--runtime-artifact-run-id", default="")
    parser.add_argument("--admission-zip", type=Path)
    parser.add_argument("--admission-artifact-id", type=int)
    parser.add_argument("--admission", type=Path)
    parser.add_argument("--asc-python", type=Path)
    parser.add_argument("--audience-source")
    parser.add_argument("--asset-refs", type=Path)
    parser.add_argument("--asset-files", type=Path)
    args = parser.parse_args(); repo = Path.cwd().resolve()
    try:
        validated_source_sha(repo, args.source_sha)
        if args.action == "admit":
            result = admit(GitHub(args.repository), repo, args.output, args.source_sha, args.run_id, args.run_attempt)
        elif args.action == "finalize":
            admission = gate.read(args.output / "admission.json")
            gate.require(admission["source_sha"] == args.source_sha and admission["run_id"] == args.run_id and admission["run_attempt"] == args.run_attempt, "Finalization context changed")
            result = wait_final(GitHub(args.repository), repo, args.output)
        elif args.action == "native-verify":
            gate.require(all((args.build_number, args.ipa, args.ui_evidence, args.build_dir, args.verify_dir, args.team_id)), "Complete native verification arguments required")
            result = native_verify(repo, args.source_sha, args.build_number, args.ipa.resolve(), args.ui_evidence.resolve(), args.output.resolve(), args.build_dir.resolve(), args.verify_dir.resolve(), args.team_id, args.runtime_artifact_run_id)
        elif args.action == "native-upload":
            gate.require(all((args.ipa, args.ui_evidence, args.signed_evidence, args.admission_zip, args.admission_artifact_id, args.run_id, args.run_attempt, args.asc_python)), "Complete real admission/upload arguments required")
            result = native_upload(repo, args.source_sha, args.ipa.resolve(), args.ui_evidence.resolve(), args.signed_evidence.resolve(), args.output.resolve(), args.admission_artifact_id, args.admission_zip.resolve(), args.run_id, args.run_attempt, args.asc_python.resolve(), args.audience_source)
        else:
            gate.require(args.asset_refs and args.asset_files and (args.build_number if args.action == "request" else args.admission), "Complete transferred asset references required")
            result = write_manifest(repo, args.source_sha, args.output, args.asset_refs, args.asset_files, args.build_number, args.admission if args.action == "final-manifest" else None)
        print(json.dumps({"status": "COMPLETED", "action": args.action, "source_sha": args.source_sha,
                          "build_number": result.get("build_number"), "output": str(args.output)}))
    except (gate.GateError, ValueError, OSError, KeyError, TypeError, subprocess.CalledProcessError, subprocess.TimeoutExpired, zipfile.BadZipFile) as error:
        if args.output.is_dir():
            gate.write(args.output / "rejection.json", {"status": "BLOCKED", "action": args.action, "reason": str(error)})
        sys.exit(str(error))


if __name__ == "__main__":
    main()
