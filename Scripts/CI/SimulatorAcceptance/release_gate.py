"""Bind fresh publication and authenticated existing-build distribution to UI proof."""
from __future__ import annotations

import argparse
import hashlib
import io
import json
from pathlib import Path
import plistlib
import re
import stat
import subprocess
import sys
import zipfile

import gate
from run_app import snapshot


def gh_json(endpoint, paginate=False):
    args = ["gh", "api", endpoint]
    if paginate:
        args += ["--paginate", "--slurp"]
    return json.loads(subprocess.check_output(args))


def validate_origin(artifact, run, repository, build_number, policy, artifact_name=None):
    expected_name = artifact_name if artifact_name is not None else f"Hanlin-App-UI-{build_number}"
    gate.require(artifact.get("name") == expected_name and not artifact.get("expired"), "Missing/expired/wrong artifact")
    gate.require(run.get("status") == "completed" and run.get("conclusion") == "success", "Original release workflow did not complete successfully")
    gate.require(run.get("path") in policy["accepted_workflow_paths"] and run.get("event") == "workflow_dispatch", "Unapproved original release workflow/event")
    gate.require(run.get("repository", {}).get("full_name") == repository, "Foreign evidence repository")
    origin = artifact.get("workflow_run", {})
    gate.require(origin.get("id") == run.get("id") and origin.get("head_sha") == run.get("head_sha"), "Artifact/source/run mismatch")
    gate.require(origin.get("repository_id") == run["repository"]["id"] == origin.get("head_repository_id"), "Forked artifact source is not release proof")
    gate.require(re.fullmatch(r"[0-9a-f]{40}", run.get("head_sha", "")), "Original source SHA missing")
    gate.require(re.fullmatch(r"sha256:[0-9a-f]{64}", artifact.get("digest", "")), "Authenticated artifact digest missing")
    gate.require(0 < artifact.get("size_in_bytes", 0) <= 2 * 1024**3, "Invalid/oversized UI artifact")


def extract_verified(raw, artifact, output):
    gate.require("sha256:" + gate.digest(raw) == artifact["digest"], "Downloaded artifact ZIP digest mismatch")
    output.mkdir(parents=True, exist_ok=False)
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        gate.require(sum(item.file_size for item in archive.infolist()) <= 4 * 1024**3, "Expanded evidence exceeds bound")
        names = set()
        for item in archive.infolist():
            gate.require(item.filename not in names, "Duplicate archive member")
            names.add(item.filename)
            gate.require(not stat.S_ISLNK(item.external_attr >> 16), "Evidence archive symlink")
            path = gate.safe_path(output, item.filename.rstrip("/"))
            if item.is_dir():
                path.mkdir(parents=True, exist_ok=True)
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(archive.read(item))


def seal(repo: Path, evidence: Path, build_number: str, ipa: Path, run_id: str):
    sha = gate.git(repo, "rev-parse", "HEAD")
    result = gate.verify(evidence, build_number, sha)
    state = gate.read(evidence / "prepared-inputs.json")
    gate.require(snapshot(repo) == state, "Signed archive inputs differ from UI-tested prepared inputs")
    gate.require(ipa.is_file(), "Actual verified signed IPA missing")
    with zipfile.ZipFile(ipa) as archive:
        names = [name for name in archive.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info.plist", name)]
        gate.require(len(names) == 1, "Exactly one signed main application required")
        info = plistlib.loads(archive.read(names[0]))
    policy = gate.read(gate.POLICY_PATH)
    gate.require(info["CFBundleIdentifier"] == policy["app_bundle_id"] and str(info["CFBundleVersion"]) == build_number, "Signed IPA differs from UI-tested app/build")
    hasher = hashlib.sha256()
    with ipa.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            hasher.update(block)
    record = {"schema_version": 1, "scope": result["scope"], "source_sha": sha,
              "source_tree": state["source_tree"], "build_number": build_number,
              "upload_run_id": int(run_id), "ipa_sha256": hasher.hexdigest(),
              "app_bundle_id": info["CFBundleIdentifier"], "marketing_version": info["CFBundleShortVersionString"],
              "contract_sha256": result["contract_sha256"],
              "summary_sha256": gate.digest((evidence / "summary.json").read_bytes()),
              "prepared_inputs_sha256": gate.digest((evidence / "prepared-inputs.json").read_bytes())}
    gate.write(evidence / "release-binding.json", record)
    return {"status": "UI_GATE_PASS", "candidate_source_sha": sha, "build_number": build_number, "counts": result["counts"]}


def bind_uploaded(evidence: Path, readiness: Path):
    binding = gate.read(evidence / "release-binding.json")
    record = gate.read(readiness)
    gate.require(record.get("buildNumber") == binding["build_number"] and record.get("buildID") and record.get("appID"), "Uploaded build readback is missing/different")
    gate.require(record.get("sourceSHA", record.get("verificationSHA")) == binding["source_sha"], "Upload readback comes from a different release run")
    result = {"schema_version": 1, "source_sha": binding["source_sha"], "build_number": binding["build_number"],
              "app_store_build_id": record["buildID"], "app_store_app_id": record["appID"],
              "release_binding_sha256": gate.digest((evidence / "release-binding.json").read_bytes()),
              "readiness": record}
    gate.write(evidence / "uploaded-build.json", result)
    return {"status": "UPLOADED_BUILD_ID_BOUND", "build_number": binding["build_number"]}


def verify_bound_payload(repo: Path, proof: Path, build_number: str, source: str, run_id: int, policy=None):
    """Recheck the original complete UI/upload/source binding; origin admission stays with the caller."""
    policy = policy if policy is not None else gate.read(gate.POLICY_PATH)
    binding = gate.read(proof / "release-binding.json")
    gate.require(binding.get("schema_version") == 1 and binding.get("build_number") == build_number, "Build receipt absent or for a different build")
    gate.require(binding.get("source_sha") == source and binding.get("upload_run_id") == run_id, "Uploaded build's source/run is not the UI-tested candidate")
    gate.require(binding.get("contract_sha256") == gate.digest(gate.POLICY_PATH.read_bytes()), "Versioned reuse contract changed")
    gate.require(re.fullmatch(r"[0-9a-f]{64}", binding.get("ipa_sha256", "")), "Original IPA binding absent")
    gate.require(binding.get("app_bundle_id") == policy["app_bundle_id"], "Uploaded IPA is for a different application")
    uploaded = gate.read(proof / "uploaded-build.json")
    gate.require(uploaded.get("source_sha") == source and uploaded.get("build_number") == build_number, "Exact uploaded build/source provenance missing")
    gate.require(uploaded.get("release_binding_sha256") == gate.digest((proof / "release-binding.json").read_bytes()), "Uploaded build is not bound to this IPA/UI proof")
    gate.require(uploaded.get("app_store_build_id") and uploaded.get("app_store_app_id"), "Original App Store Connect build identity missing")
    gate.require(binding.get("summary_sha256") == gate.digest((proof / "summary.json").read_bytes()), "Original UI summary changed")
    gate.require(binding.get("prepared_inputs_sha256") == gate.digest((proof / "prepared-inputs.json").read_bytes()), "Original transitive/resource inputs changed")
    state = gate.read(proof / "prepared-inputs.json")
    gate.require(state["source_sha"] == binding["source_sha"] and state["source_tree"] == binding["source_tree"] and state.get("prepared_sha256"), "Incomplete original source/input provenance")
    result = gate.verify(proof, build_number, source)
    if subprocess.run(["git", "-C", str(repo), "cat-file", "-e", source + "^{commit}"], capture_output=True).returncode:
        subprocess.run(["git", "-C", str(repo), "fetch", "--no-tags", "--depth=1", "origin", source], check=True, capture_output=True)
    plan = gate.read(proof / "plan.json")
    gate.require(gate.git(repo, "rev-parse", source + "^{tree}") == plan["candidate_tree"] == binding["source_tree"], "Original full source tree differs")
    for path, expected in plan["inputs_sha256"].items():
        raw_input = subprocess.check_output(["git", "-C", str(repo), "show", f"{source}:{path}"])
        gate.require(gate.digest(raw_input) == expected, "Original committed assertion/fixture/contract bytes differ")
    if "held_producer_run_id" in binding:
        verify_held_lineage(proof, binding)
    return result, binding, uploaded


def existing(repository: str, build_number: str, destination: Path):
    gate.require(re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repository), "Invalid repository")
    gate.require(re.fullmatch(r"[0-9]+", build_number), "Exact existing build number required")
    policy = gate.read(gate.POLICY_PATH)
    gate.require(policy["same_build_reuse"] == "authenticated-original-successful-release-run-only", "Contract does not permit existing-build reuse")
    pages = gh_json(f"repos/{repository}/actions/artifacts?name=Hanlin-App-UI-{build_number}&per_page=100", paginate=True)
    matches = [a for page in pages for a in page["artifacts"] if a.get("name") == f"Hanlin-App-UI-{build_number}" and not a.get("expired")]
    gate.require(len(matches) == 1, "A unique authenticated original build UI artifact is required")
    artifact = gh_json(f"repos/{repository}/actions/artifacts/{matches[0]['id']}")
    run = gh_json(f"repos/{repository}/actions/runs/{artifact['workflow_run']['id']}")
    validate_origin(artifact, run, repository, build_number, policy)
    raw = subprocess.check_output(["gh", "api", f"repos/{repository}/actions/artifacts/{artifact['id']}/zip"])
    proof = destination / "original-ui-proof"
    extract_verified(raw, artifact, proof)
    result, binding, uploaded = verify_bound_payload(Path.cwd(), proof, build_number, run["head_sha"], run["id"], policy)
    counts = {status: 0 for status in gate.STATUSES}
    counts["REUSED_VERIFIED_PASS"] = result["counts"]["EXECUTED_PASS"]
    receipt = {"status": "UI_GATE_PASS", "scope": result["scope"], "build_number": build_number,
               "candidate_source_sha": run["head_sha"], "counts": counts,
               "app_store_build_id": uploaded["app_store_build_id"], "app_store_app_id": uploaded["app_store_app_id"],
               "original_run_id": run["id"], "artifact_id": artifact["id"], "artifact_zip_sha256": gate.digest(raw),
               "reuse_basis": "The exact already-uploaded build and original successful release run; no cross-source, cross-build, partial-range or environment-substitution reuse."}
    gate.write(destination / "existing-build-ui-gate.json", receipt)
    return receipt


def _held_file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def _held_time(value):
    from datetime import datetime
    result = datetime.fromisoformat(value.replace("Z", "+00:00"))
    gate.require(result.tzinfo is not None, "Review time must include its timezone")
    return result


def verify_held_lineage(proof, binding):
    """Verify the separately retained producer/review; never claim a second signing run."""
    admission_path = proof / "held-candidate-admission.json"
    gate.require(_held_file_hash(admission_path) == binding["held_candidate_admission_sha256"],
                 "Held admission changed")
    admission = gate.read(admission_path)
    original = gate.read(proof / "held-release-binding.json")
    gate.require(_held_file_hash(proof / "held-release-binding.json") == admission["held_release_binding_sha256"],
                 "Original held release binding changed")
    for key in ("source_sha", "source_tree", "build_number", "ipa_sha256", "app_bundle_id",
                "marketing_version", "contract_sha256", "summary_sha256", "prepared_inputs_sha256"):
        gate.require(binding[key] == original[key], "Held candidate changed: " + key)
    gate.require(original["upload_run_id"] == admission["producer_run_id"] == binding["held_producer_run_id"]
                 and binding["upload_run_id"] == admission["upload_run_id"],
                 "Producer and actual upload-run identities differ")
    gate.require(admission["status"] == "HELD_CANDIDATE_APPROVED_NOT_UPLOADED",
                 "Missing pre-upload held-candidate admission")
    for relative, expected in admission["retained_origins_sha256"].items():
        gate.require(_held_file_hash(gate.safe_path(proof, relative)) == expected,
                     "Retained original authority/review changed")
    gate.require(_held_file_hash(proof / "held-visual-approval.json") == admission["visual_approval_sha256"],
                 "Root visual approval changed")
    return admission


def held(repo, repository, evidence, build, producer_run_id, approval_path):
    """Admit an exact held CI candidate after real review; does not validate/upload with Apple."""
    import os
    from scaleway_release import committed_ui, committed_hash, ipa_facts
    from run_app import require_closed_native_process

    gate.require(os.environ.get("GITHUB_ACTIONS") == "true", "Genuine Actions execution required")
    gate.require(re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repository), "Invalid repository")
    gate.require(re.fullmatch(r"[0-9]+", build), "Explicit reserved build required")
    source = gate.git(repo, "rev-parse", "HEAD")
    gate.require(source == os.environ.get("GITHUB_SHA"), "Actual Actions source differs")
    upload_run_id = int(os.environ["GITHUB_RUN_ID"])
    producer_run_id = int(producer_run_id)
    gate.require(producer_run_id > 0 and upload_run_id > 0 and producer_run_id != upload_run_id,
                 "Distinct actual producer and upload runs required")
    producer = gh_json(f"repos/{repository}/actions/runs/{producer_run_id}")
    current = gh_json(f"repos/{repository}/actions/runs/{upload_run_id}")
    for run in (producer, current):
        gate.require(run.get("head_sha") == source
                     and run.get("path") == ".github/workflows/testflight.yml"
                     and run.get("event") == "workflow_dispatch"
                     and run.get("repository", {}).get("full_name") == repository
                     and run.get("head_repository", {}).get("id") == run.get("repository", {}).get("id"),
                     "Held/source/current workflow identity differs")
    gate.require(current.get("status") == "in_progress" and current.get("conclusion") is None,
                 "Current upload run is not live")
    gate.require(producer.get("status") == "completed" and producer.get("conclusion") == "success",
                 "Original held workflow did not succeed")
    pages = gh_json(f"repos/{repository}/actions/runs/{producer_run_id}/artifacts?per_page=100", paginate=True)
    artifacts = [item for page in pages for item in page["artifacts"]]
    policy = gate.read(gate.POLICY_PATH)
    selected = {}
    for role, name in (("ui", f"Hanlin-App-UI-held-{build}"),
                       ("signed", f"ChavrusaChat-signed-ipa-{build}")):
        matches = [item for item in artifacts if item.get("name") == name and not item.get("expired")]
        gate.require(len(matches) == 1, "A unique exact held artifact is required: " + name)
        item = gh_json(f"repos/{repository}/actions/artifacts/{matches[0]['id']}")
        validate_origin(item, producer, repository, build, policy, artifact_name=name)
        selected[role] = item

    job_pages = gh_json(f"repos/{repository}/actions/runs/{producer_run_id}/attempts/{producer['run_attempt']}/jobs?per_page=100",
                        paginate=True)
    jobs = [job for page in job_pages for job in page["jobs"]]
    required_steps = {
        "Freeze the exact committed release source and dependency pins",
        "Verify original upstream preparation preserved the frozen graph",
        "Verify the complete original preparation retained source and pins",
        "Verify source and pins after actual native UI execution",
        "Verify frozen source and pins after the signed archive",
        "Execute mandatory actual iPhone and iPad 27 Release UI acceptance",
        "Verify archive, signatures, profiles, and entitlements",
        "Enforce UI proof bound to the exact signed candidate before upload",
        "Validate with App Store Connect",
        "Record the retained signed candidate",
        "Upload signed IPA and verification logs",
        "Retain mandatory app UI proof including blocked or failed execution",
    }
    candidates = [job for job in jobs if job.get("conclusion") == "success"
                  and required_steps <= {step.get("name") for step in job.get("steps", [])
                                         if step.get("conclusion") == "success"}]
    gate.require(len(candidates) == 1, "Original actual signing/UI/hold steps are not authenticated")
    producer_job = candidates[0]
    for name in ("Upload to App Store Connect and TestFlight", "Verify uploaded build appears in TestFlight",
                 "Bind the uploaded App Store build identity to its UI proof"):
        steps = [step for step in producer_job["steps"] if step.get("name") == name]
        gate.require(len(steps) == 1 and steps[0].get("conclusion") == "skipped",
                     "Original candidate was not held before upload")
    previous_pages = gh_json(f"repos/{repository}/actions/artifacts?name=Hanlin-App-UI-{build}&per_page=100", paginate=True)
    gate.require(not [item for page in previous_pages for item in page["artifacts"]
                      if item.get("name") == f"Hanlin-App-UI-{build}" and not item.get("expired")],
                 "Reserved build already has canonical UI proof; do not create an ambiguous upload origin")
    signed = evidence.parent / "held-signed-candidate"
    for role, target in (("ui", evidence), ("signed", signed)):
        item = selected[role]
        raw = subprocess.check_output(["gh", "api", f"repos/{repository}/actions/artifacts/{item['id']}/zip"], timeout=1200)
        gate.require(len(raw) == item["size_in_bytes"], "Exact artifact ZIP length differs")
        extract_verified(raw, item, target)
    gate.require(not (evidence / "uploaded-build.json").exists(), "Held proof already records an upload")
    plan = gate.read(evidence / "plan.json")
    gate.require(plan == gate.prepare(repo, build), "Held source/coverage plan differs from this exact candidate")
    result = committed_ui(repo, evidence, build, source)
    binding_path = evidence / "release-binding.json"
    original_binding_bytes = binding_path.read_bytes()
    binding = gate.read(binding_path)
    prepared = gate.read(evidence / "prepared-inputs.json")
    gate.require(binding["source_sha"] == source and binding["source_tree"] == plan["candidate_tree"]
                 and binding["build_number"] == build and binding["upload_run_id"] == producer_run_id
                 and binding["scope"] == result["scope"]
                 and binding["app_bundle_id"] == policy["app_bundle_id"]
                 and binding["contract_sha256"] == result["contract_sha256"]
                 and binding["summary_sha256"] == _held_file_hash(evidence / "summary.json")
                 and binding["prepared_inputs_sha256"] == _held_file_hash(evidence / "prepared-inputs.json"),
                 "Original held source/UI/prepared binding differs")
    lock = "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    gate.require(prepared["prepared_sha256"][lock] == _held_file_hash(repo / lock)
                 == committed_hash(repo, source, lock),
                 "UI-tested exact resolved lock differs from the frozen candidate")
    ipa = signed / "export" / f"ChavrusaChat-{build}.ipa"
    actual = ipa_facts(ipa, build)
    retained = gate.read(signed / "logs/retained-candidate.json")
    gate.require(retained.get("status") == "held_before_upload" and retained.get("upload_attempted") is False
                 and retained.get("source_sha") == source and retained.get("build_number") == build
                 and retained.get("workflow_run_id") == str(producer_run_id)
                 and retained.get("ipa_name") == ipa.name
                 and retained.get("ipa_sha256") == binding["ipa_sha256"] == actual["ipa_sha256"]
                 and actual["marketing_version"] == binding["marketing_version"]
                 and Path(str(ipa) + ".sha256").read_text().split()[0] == actual["ipa_sha256"],
                 "Retained receipt/checksum/actual signed IPA differs")
    require_closed_native_process(gate.read(evidence / "build.log.process.json"), successful=True)
    expected_videos = {}
    for variant in plan["variants"]:
        folder = evidence / variant["id"]
        require_closed_native_process(gate.read(folder / "test.log.process.json"), successful=True)
        recording = gate.read(folder / "screen-recording.json")
        require_closed_native_process(recording, successful=True, recording=True)
        video = folder / "screen-recording.mp4"
        gate.require(recording.get("status") == "CAPTURED_REQUIRES_VISUAL_REVIEW"
                     and recording.get("device_udid") == gate.read(folder / "context.json")["device_udid"]
                     and recording.get("bytes") == video.stat().st_size
                     and recording.get("sha256") == _held_file_hash(video), "Original recording changed")
        expected_videos[variant["id"] + "/screen-recording.mp4"] = recording["sha256"]
    gate.require(approval_path.stat().st_size <= 65536, "Visual approval exceeds its finite input bound")
    approval_bytes = approval_path.read_bytes()
    approval = json.loads(approval_bytes)
    gate.require(approval.get("schema_version") == 1
                 and approval.get("decision") == "APPROVE_EXACT_HELD_CANDIDATE_UPLOAD"
                 and isinstance(approval.get("reviewer"), str) and approval["reviewer"].strip()
                 and approval.get("review_scope") == ["case_screenshots", "cohort_recordings", "attached_runtime_metrics"],
                 "Actual explicit visual/runtime review is required")
    expected_review = {
        "source_sha": source, "source_run_id": producer_run_id, "source_run_attempt": producer["run_attempt"],
        "build_number": build, "ipa_sha256": actual["ipa_sha256"],
        "marketing_version": binding["marketing_version"], "app_bundle_id": binding["app_bundle_id"],
        "ui_artifact_id": selected["ui"]["id"], "ui_artifact_digest": selected["ui"]["digest"],
        "signed_artifact_id": selected["signed"]["id"], "signed_artifact_digest": selected["signed"]["digest"],
        "release_binding_sha256": gate.digest(original_binding_bytes),
        "summary_sha256": binding["summary_sha256"], "prepared_inputs_sha256": binding["prepared_inputs_sha256"],
        "recording_summary_sha256": _held_file_hash(evidence / "recording-summary.json"),
        "reviewed_recordings_sha256": expected_videos,
    }
    gate.require(all(approval.get(key) == value for key, value in expected_review.items()),
                 "Visual approval is for different source/build/artifacts/evidence")
    required_case_ids = sorted(case["variant"] + "::" + case["selector"] for case in result["cases"])
    reviewed = approval.get("reviewed_case_ids")
    gate.require(isinstance(reviewed, list) and all(isinstance(item, str) for item in reviewed)
                 and len(reviewed) == len(set(reviewed)) and sorted(reviewed) == required_case_ids,
                 "Visual approval does not cover every original executed case")
    gate.require(_held_time(producer["updated_at"]) <= _held_time(approval["reviewed_at"])
                 <= _held_time(current["created_at"]), "Review must follow the completed held run and precede upload dispatch")

    (evidence / "held-release-binding.json").write_bytes(original_binding_bytes)
    (evidence / "held-visual-approval.json").write_bytes(approval_bytes)
    origins = {
        "held-source-run.json": producer, "held-upload-run.json": current,
        "held-source-job.json": producer_job, "held-ui-artifact.json": selected["ui"],
        "held-signed-artifact.json": selected["signed"], "held-retained-candidate.json": retained,
    }
    for name, value in origins.items():
        gate.write(evidence / name, value)
    admission = {
        "schema_version": 1, "status": "HELD_CANDIDATE_APPROVED_NOT_UPLOADED",
        "source_sha": source, "source_tree": plan["candidate_tree"], "build_number": build,
        "producer_run_id": producer_run_id, "upload_run_id": upload_run_id,
        "ipa_path": str(ipa.resolve()), "ipa_sha256": actual["ipa_sha256"],
        "held_release_binding_sha256": gate.digest(original_binding_bytes),
        "visual_approval_sha256": gate.digest(approval_bytes),
        "retained_origins_sha256": {name: _held_file_hash(evidence / name) for name in origins},
        "signed_verification": "REUSED_AUTHENTICATED_ORIGINAL_SUCCESSFUL_STEP_FOR_EXACT_IPA",
        "signed_validator_sha256": committed_hash(repo, source, "Scripts/CI/verify_signed_release.sh"),
        "producer_workflow_sha256": committed_hash(repo, source, ".github/workflows/testflight.yml"),
        "signature_verification_reexecuted": False, "archive_reexecuted": False,
        "build_reexecuted": False, "upload_attempted": False,
    }
    gate.write(evidence / "held-candidate-admission.json", admission)
    binding.update(upload_run_id=upload_run_id, held_producer_run_id=producer_run_id,
                   held_candidate_admission_sha256=_held_file_hash(evidence / "held-candidate-admission.json"))
    gate.write(binding_path, binding)
    verify_held_lineage(evidence, binding)
    return {"status": admission["status"], "source_sha": source, "build_number": build,
            "producer_run_id": producer_run_id, "upload_run_id": upload_run_id,
            "ipa_sha256": actual["ipa_sha256"], "counts": result["counts"]}


def check_held_upload(evidence):
    """Recheck admitted bytes immediately before the original Apple upload command."""
    import os
    binding = gate.read(evidence / "release-binding.json")
    admission = verify_held_lineage(evidence, binding)
    gate.require(str(admission["upload_run_id"]) == os.environ.get("GITHUB_RUN_ID")
                 and admission["source_sha"] == os.environ.get("GITHUB_SHA")
                 == gate.git(Path.cwd(), "rev-parse", "HEAD"), "Held upload-run source changed")
    gate.require(_held_file_hash(evidence / "summary.json") == binding["summary_sha256"]
                 and _held_file_hash(evidence / "prepared-inputs.json") == binding["prepared_inputs_sha256"],
                 "Admitted original UI/prepared proof changed before re-verification")
    result = gate.verify(evidence, admission["build_number"], admission["source_sha"])
    gate.require(result["status"] == "PASS"
                 and _held_file_hash(evidence / "summary.json") == binding["summary_sha256"]
                 and _held_file_hash(evidence / "prepared-inputs.json") == binding["prepared_inputs_sha256"],
                 "Admitted original UI/prepared proof changed before upload")
    gate.require(_held_file_hash(Path(admission["ipa_path"])) == admission["ipa_sha256"] == binding["ipa_sha256"],
                 "Held IPA bytes changed before upload")
    return admission


def freeze_source(repo: Path, evidence: Path, build_number: str, phase: str):
    """Retain the existing full-source snapshot around the original release steps."""
    import os

    phases = ("checkout", "upstream", "prepared", "after-ui", "archived")
    gate.require(phase in phases, "Exact original release source phase required")
    gate.require(os.environ.get("GITHUB_ACTIONS") == "true"
                 and os.environ.get("GITHUB_REPOSITORY") == "davidpovarsky/hanlin-ai",
                 "Frozen release evidence requires the actual original GitHub run")
    source = gate.git(repo, "rev-parse", "HEAD")
    gate.require(source == os.environ.get("GITHUB_SHA")
                 and re.fullmatch(r"[0-9a-f]{40}", source),
                 "The actual checkout must equal the release workflow source")
    gate.require(re.fullmatch(r"[1-9][0-9]*", build_number), "Reserved positive build number required")
    run_id, run_attempt = os.environ["GITHUB_RUN_ID"], os.environ["GITHUB_RUN_ATTEMPT"]
    gate.require(run_id.isdecimal() and run_attempt.isdecimal(), "Actual GitHub run identity required")
    evidence.mkdir(parents=True, exist_ok=True)
    label = "frozen-" + phase
    receipt_path = evidence / (label + ".json")
    gate.require(not receipt_path.exists() and not (evidence / (label + "-sources.json")).exists(),
                 "Refusing to replace frozen source evidence")
    # Reuse the original tracked-input/active-lock snapshot; no second inventory.
    module_dir = repo / "Scripts/CI/IntegrationValidation"
    sys.path.insert(0, str(module_dir))
    try:
        import run_cache_app_native as original
        gate.require(original.ROOT == repo, "Original source snapshot belongs to another checkout")
        try:
            current = original.snapshot(evidence, label)
        except RuntimeError as error:
            raise gate.GateError("Original source snapshot failed: " + str(error)) from error
    finally:
        sys.path.remove(str(module_dir))
    initial_path = evidence / "frozen-checkout-sources.json"
    initial_receipt_path = evidence / "frozen-checkout.json"
    if phase == "checkout":
        gate.require(not gate.git(repo, "status", "--porcelain", "--untracked-files=normal"),
                     "Frozen release must start from a clean exact checkout")
        gate.require("Config.xcconfig" not in current["files"],
                     "The original release must generate its own blank CI configuration")
        initial = current
    else:
        initial = gate.read(initial_path)
        admission = gate.read(initial_receipt_path)
        gate.require(admission.get("status") == "FROZEN_RELEASE_SOURCE_VERIFIED"
                     and admission.get("source_sha") == source
                     and admission.get("build_number") == build_number
                     and admission.get("run_id") == run_id
                     and admission.get("run_attempt") == run_attempt
                     and admission.get("snapshot_sha256") == gate.digest(initial_path.read_bytes()),
                     "Original checkout snapshot/run/build binding changed")
    gate.require(initial["sourceSHA"] == current["sourceSHA"] == source,
                 "Original source identity changed during release preparation")
    gate.require(initial["locks"] and initial["locks"] == current["locks"],
                 "Original resolved dependency bytes changed; review a new candidate")
    allowed = set()
    if phase in ("prepared", "after-ui", "archived"):
        expected_config = ("// Generated by GitHub Actions. Do not commit secrets here.\n"
                           "HANLIN_API_KEY =\nHANLIN_OPEN_API_KEY =\n"
                           "SWIFT_ENABLE_EXPLICIT_MODULES = NO\n")
        gate.require((repo / "Config.xcconfig").read_bytes() == expected_config.encode(),
                     "Original blank release configuration changed")
        allowed.add("Config.xcconfig")
    # This exact JSON file is emitted by the original Xcode provenance phase.
    # Its observed bytes are retained; no implementation or lock path is exempt.
    if phase in ("after-ui", "archived"):
        allowed.add("AI_HLY/Downstream/AgentDiagnostics/HanlinDiagnosticsBuildProvenance.json")
    changed = sorted(name for name in initial["files"].keys() | current["files"].keys()
                     if initial["files"].get(name) != current["files"].get(name))
    gate.require(set(changed) <= allowed,
                 "Original preparation changed tracked source/test/dependency inputs: "
                 + ", ".join(name for name in changed if name not in allowed))
    untracked = gate.git(repo, "ls-files", "--others", "--exclude-standard").splitlines()
    gate.require(not untracked, "Unreviewed untracked inputs appeared: " + ", ".join(untracked[:12]))
    snapshot_path = evidence / (label + "-sources.json")
    receipt = {"status": "FROZEN_RELEASE_SOURCE_VERIFIED", "phase": phase,
               "source_sha": source, "build_number": build_number,
               "run_id": run_id, "run_attempt": run_attempt,
               "snapshot_sha256": gate.digest(snapshot_path.read_bytes()),
               "initial_snapshot_sha256": gate.digest(initial_path.read_bytes()),
               "changed_generated_paths": changed,
               "generated_input_sha256": {name: current["files"][name] for name in changed},
               "dependency_lock_sha256": current["locks"],
               "preparation_policy": "Original preparation retained; source/test/lock drift rejects this candidate."}
    gate.write(receipt_path, receipt)
    return receipt


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["seal", "existing", "uploaded", "held", "freeze-source"])
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--build-number", required=True)
    parser.add_argument("--ipa", type=Path)
    parser.add_argument("--repository")
    parser.add_argument("--run-id")
    parser.add_argument("--readiness", type=Path)
    parser.add_argument("--phase", choices=("checkout", "upstream", "prepared", "after-ui", "archived"))
    parser.add_argument("--approval", type=Path)
    args = parser.parse_args()
    try:
        if args.action == "freeze-source":
            gate.require(args.phase, "Exact original release source phase required")
            receipt = freeze_source(Path.cwd().resolve(), args.evidence.resolve(), args.build_number, args.phase)
        elif args.action == "seal":
            gate.require(args.ipa and args.run_id, "Actual IPA and original release run required")
            receipt = seal(Path.cwd().resolve(), args.evidence.resolve(), args.build_number, args.ipa, args.run_id)
        elif args.action == "existing":
            gate.require(args.repository, "Authenticated original repository required")
            receipt = existing(args.repository, args.build_number, args.evidence.resolve())
        elif args.action == "held":
            gate.require(args.repository and args.run_id and args.approval, "Exact held run and actual visual approval required")
            receipt = held(Path.cwd().resolve(), args.repository, args.evidence.resolve(),
                           args.build_number, args.run_id, args.approval.resolve())
        else:
            gate.require(args.readiness, "Actual upload readback required")
            receipt = bind_uploaded(args.evidence, args.readiness)
        print(json.dumps(receipt))
    except (gate.GateError, OSError, KeyError, TypeError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        gate.write(args.evidence / "release-gate-rejection.json", {"status": "BLOCKED", "reason": str(error), "counts": {s: 0 for s in gate.STATUSES}})
        sys.exit(str(error))
