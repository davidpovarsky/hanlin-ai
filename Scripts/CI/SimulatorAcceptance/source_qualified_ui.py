"""Portable verification of the reviewed 26-current + 2-original UI contract.

Raw UI plans, contexts, summaries and prepared inputs keep their tested source.
The release may add only one reviewed CI-only commit on that exact source.
This module neither executes native tests nor changes any raw result.
"""
from __future__ import annotations

from collections import Counter
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import tempfile

import gate
from gate import STATUSES, digest, nodes, read, require, required_tags, safe_path, test_identity

POLICY_PATH = gate.POLICY_PATH
CURRENT_SOURCE = "550d57aac0c7b2032a5035d277b010e18cd3c12b"
CURRENT_TREE = "a7dbf601dea4aa96d4cf07f6806c6594d5399610"
DONOR_SOURCE = "00a86f8c66824d5d87173cc10cf52910d88e3f78"
BINDING_SHA256 = "41735e46e105e750e31847bf56c3ccb6f4ee23ff78bbc802d09b804977d007fc"
PACKET_DIRECTORY = "source-qualified-ui"
PACKET_SCHEMA = "hanlin.portable-source-qualified-ui.v1"
RELEASE_SCHEMA = "hanlin.ui-tested-source-plus-ci-only-release.v1"
REUSED_KEYS = {
    ("iPad-en", "AI_HLYUITests/AgentRuntimeConversationUITests/testUI07StopAndRetryRecoveryWithoutDuplicateBubbles"),
    ("iPad-en", "AI_HLYUITests/AgentRuntimeConversationUITests/testUserBubbleLongPressKeepsNativeActionsAndOriginalMessage"),
}
_ALLOWED_SOURCE_DELTA = {
    "AI_HLYUITests/HanlinDynamicTypeAcceptanceUITests.swift",
    "AI_HLY/Downstream/ChatPresentation/HanlinPersonalLibraryView.swift",
}
TOOLING_PATHS = {
    "Scripts/CI/SimulatorAcceptance/scaleway_release.py",
    "Scripts/CI/SimulatorAcceptance/release_gate.py",
    "Scripts/CI/SimulatorAcceptance/source_qualified_ui.py",
    "Scripts/CI/SimulatorAcceptance/test_source_qualified_ui.py",
}
ORIGINAL_HELPER_HASHES = {
    "Scripts/CI/SimulatorAcceptance/gate.py": "e26c78c8def3fc27ccf256e8e3f8413649391c89677c3f8703804293f313ae7c",
    "Scripts/CI/SimulatorAcceptance/run_app.py": "7ba32bc948f2e3f3d015c8f467126093abc5d7dad4219bc310fc9e8f042da0ef",
}

# These fixed original UI14 locators are archival identities. Verification reads
# only the packet's hash-named objects; only the Mac packet writer reads donors.
RUNTIME_BUILD_ROOT = "/Users/m1/builds/hanlin-integration-release-7d404929"
RUNTIME_BUILD_DONOR = RUNTIME_BUILD_ROOT + "/ui-release-149203-550d57aa-attempt14"
RUNTIME_BUILD_PROOFS = {
    "plan": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-550d57aa-attempt14/plan.json",
        "sha256": "3700e0fc255864f7e19aebfefb49b43be7a54251066c08e4eecb7fd8249846db",
        "bytes": 6613
    },
    "build": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-550d57aa-attempt14/build.log.process.json",
        "sha256": "14f1735dd939afeb8f62f3cbcafdad47330f9bc0a655def5a4ee38fec18a27d2",
        "bytes": 5347
    },
    "execution_inputs": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-550d57aa-attempt14/execution-inputs.json",
        "sha256": "d314c8772d8de85130a42c4bc21903ffc2c5c91de1e2b91f40ffa469aa5aeb5a",
        "bytes": 3388226
    },
    "summary": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-550d57aa-attempt14/summary.json",
        "sha256": "6e7b67f2b5fd47cddb0116d7f11a200d404d291dda2cfaf0eacd092ada9628b0",
        "bytes": 8117
    },
    "refusal_log": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-550d57aa-attempt14/iPad-en/test.log",
        "sha256": "fb1b406800229c2155f7d947f6df438e4f7b6a8a019e93e1e7c53c4c0de1ed91",
        "bytes": 102
    },
    "refusal_process": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-550d57aa-attempt14/iPad-en/test.log.process.json",
        "sha256": "91d8824509ca95499b4fd82f82c5091f76838e59c5b4365dc05571a8a02d6995",
        "bytes": 6136
    },
    "refusal_context": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-550d57aa-attempt14/iPad-en/context.json",
        "sha256": "1061df9fa92316c0a8849cac46353c7b31e682f6b6ebe8dadad859399daf50bc",
        "bytes": 462
    },
    "custody": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/closed-products-custody-ui-release-149203-550d57aa-attempt14/proof/RESULT.json",
        "sha256": "62f8fd9224a6a9aed372cc83535cb38481ba255a52b516d6887adf066945aaa6",
        "bytes": 111650
    },
    "terminal": {
        "path": "/Users/m1/builds/hanlin-integration-release-7d404929/evidence/original-ui-supervisor-550d57aa-attempt14/terminal.json",
        "sha256": "a4a2ed0822698f9a3461da900878cc688677da84ccdee00b4ddeadc25f799f43",
        "bytes": 10537
    }
}


def _plain_file(root, relative):
    require(isinstance(relative, str) and relative and "\\" not in relative,
            "Invalid portable proof path")
    item = PurePosixPath(relative)
    require(not item.is_absolute() and item.as_posix() == relative
            and all(part not in {"", ".", ".."} for part in item.parts),
            "Invalid portable proof relative path")
    path = Path(root)
    require(not path.is_symlink(), "Portable proof root cannot be a symlink")
    for part in item.parts:
        path = path / part
        require(not path.is_symlink(), "Portable proof cannot follow a symlink")
    require(path.is_file(), "Portable proof file is missing: " + relative)
    return path


def _file_hash(path):
    path = Path(path)
    before = path.stat()
    signature = lambda value: (value.st_dev, value.st_ino, value.st_mode,
                               value.st_size, value.st_mtime_ns, value.st_ctime_ns)
    hasher = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            hasher.update(block)
    require(signature(before) == signature(path.stat()), "Proof changed while hashing")
    return hasher.hexdigest()


def _has_packet(proof):
    path = Path(proof) / PACKET_DIRECTORY
    if not path.exists() and not path.is_symlink():
        return False
    require(path.is_dir() and not path.is_symlink(), "Invalid portable qualification directory")
    return True


def _read_binding(packet):
    path = _plain_file(packet, "reuse-bindings.json")
    require(_file_hash(path) == BINDING_SHA256, "Source-impact binding changed")
    binding = read(path)
    require(binding["schema"] == "hanlin.original-ui.two-case-source-reuse.v1",
            "Foreign source-impact binding")
    require(binding["candidate"]["source"] == CURRENT_SOURCE
            and binding["candidate"]["tree"] == CURRENT_TREE
            and binding["donor"]["source"] == DONOR_SOURCE,
            "Source-impact reuse is limited to the reviewed source pair")
    require(Counter((row["variant"], row["selector"]) for row in binding["reuse"])
            == Counter(REUSED_KEYS), "Duplicate, missing or foreign reused invocation")
    require(len(binding["proofFiles"]) == 25, "Incomplete original donor proof set")
    return binding


def _proof_layout(packet, binding, runtime_reuse=False):
    """Map pinned historical locators to portable bytes, never read those locators."""
    rows = list(binding["proofFiles"])
    if runtime_reuse:
        rows.extend(RUNTIME_BUILD_PROOFS.values())
    require(len({row["path"] for row in rows}) == len(rows),
            "Duplicate historical proof locator")
    expected = {"reuse-bindings.json", "release-impact.json", "tooling.diff"}
    paths = {}
    for row in rows:
        require(re.fullmatch(r"[0-9a-f]{64}", row["sha256"])
                and type(row["bytes"]) is int and row["bytes"] > 0,
                "Invalid pinned donor file identity")
        relative = "objects/" + row["sha256"]
        path = _plain_file(packet, relative)
        require(path.stat().st_size == row["bytes"] and _file_hash(path) == row["sha256"],
                "Original donor or impact proof changed: " + row["path"])
        expected.add(relative)
        paths[row["path"]] = path
    actual = set()
    for path in Path(packet).rglob("*"):
        require(not path.is_symlink(), "Portable proof has an unexpected symlink")
        if path.is_file():
            actual.add(path.relative_to(packet).as_posix())
        else:
            require(path.is_dir() and path.relative_to(packet).as_posix() == "objects",
                    "Unexpected portable proof directory")
    require(actual == expected, "Missing or unexpected portable proof files")
    return paths


def _runtime_build_description(proof):
    proof = Path(proof)
    reuse = proof / "build-reuse.json"
    local_build = proof / "build.log.process.json"
    if not reuse.exists() and not reuse.is_symlink():
        # The original full-build route keeps its local receipt. A continuation
        # cannot silently lose both its reuse receipt and original-build identity.
        _plain_file(proof, "build.log.process.json")
        return None
    require(not local_build.exists() and not local_build.is_symlink()
            and not (proof / "Build.xcresult").exists()
            and not (proof / "Build.xcresult").is_symlink(),
            "Runtime reuse cannot also claim a new local build")
    return {
        "schema": "hanlin.portable-original-ui14-build-reuse.v1",
        "runtime_receipt_sha256": _file_hash(_plain_file(proof, "build-reuse.json")),
        "current_execution_inputs_sha256": _file_hash(_plain_file(proof, "execution-inputs.json")),
        "original_build_receipt_sha256": RUNTIME_BUILD_PROOFS["build"]["sha256"],
        "original_custody_sha256": RUNTIME_BUILD_PROOFS["custody"]["sha256"],
        "original_proofs_sha256": {name: row["sha256"] for name, row in RUNTIME_BUILD_PROOFS.items()},
        "original_build_source_sha": CURRENT_SOURCE,
        "original_build_tree": CURRENT_TREE,
        "critical_products_qualified_by_original_runtime": 433,
        "new_build_invocations": 0,
    }


def _checked_runtime_build_objects(paths):
    result = {}
    for name, row in RUNTIME_BUILD_PROOFS.items():
        require(row["path"] in paths, "Missing original build proof: " + name)
        path = paths[row["path"]]
        require(path.stat().st_size == row["bytes"] and _file_hash(path) == row["sha256"],
                "Original build proof changed: " + name)
        result[name] = path.read_text() if name == "refusal_log" else read(path)
    return result


def _verify_runtime_build_reuse(proof, paths, retained):
    """Authenticate original build provenance without reading Mac Product paths.

    The runtime writer checked all433 live and closed Products before execution.
    This portable check authenticates that exact receipt and its immutable
    original proof closure; it neither repeats those file reads nor credits UI.
    """
    description = _runtime_build_description(proof)
    if description is None:
        return None
    objects = _checked_runtime_build_objects(paths)
    plan = read(_plain_file(proof, "plan.json"))
    previous = objects["execution_inputs"]
    current = read(_plain_file(proof, "execution-inputs.json"))
    prepared = read(_plain_file(proof, "prepared-inputs.json"))
    require(plan == objects["plan"] and plan["candidate_source_sha"] == CURRENT_SOURCE
            and plan["candidate_tree"] == CURRENT_TREE,
            "Runtime continuation changed the original full UI plan")
    require(current == previous and prepared == previous["prepared_inputs"]
            and previous["prepared_identity_sha256"]
                == digest(json.dumps(prepared, sort_keys=True).encode()),
            "Runtime continuation changed original build arguments or prepared inputs")
    require(previous["source_sha"] == CURRENT_SOURCE
            and previous["build_number"] == "149203"
            and previous["scheme"] == "HanlinSimulatorAcceptance"
            and previous["configuration"] == "Release"
            and previous["managed_plan"]["job_key"] == "e3550f5715301b02eaed04de"
            and previous["managed_plan"]["workspace"] == RUNTIME_BUILD_ROOT + "/source",
            "Foreign original build identity")
    wrapper = previous["managed_wrapper"]
    common = previous["common_arguments"]
    build = objects["build"]
    require(build["argv"] == [
                *wrapper, "xcodebuild", "build-for-testing", *common,
                "-destination", "generic/platform=iOS Simulator",
                "-only-testing:AI_HLYUITests", "-resultBundlePath",
                RUNTIME_BUILD_DONOR + "/Build.xcresult"]
            and build["process_exit_code"] == 0 and build["timed_out"] is False
            and build["termination"]["owned_process_group_empty"] is True
            and build["termination"]["owned_group_status"] == "CONFIRMED_EMPTY",
            "Original actual build did not close successfully")
    custody = objects["custody"]
    critical = custody["critical_hashes"]
    critical_paths = {row["path"] for row in critical}
    require(custody["status"] == "CLOSED_PRODUCTS_CUSTODY_VERIFIED"
            and custody["source"] == CURRENT_SOURCE and custody["tree"] == CURRENT_TREE
            and custody["build_receipt_sha256"] == RUNTIME_BUILD_PROOFS["build"]["sha256"]
            and custody["donor_unchanged"] is True and custody["metadata_differences"] == []
            and len(critical_paths) == len(critical) == 433
            and {"HanlinSimulatorAcceptance_iphonesimulator27.2-arm64.xctestrun",
                 "Release-iphonesimulator/AI_Hanlin.app/AI_Hanlin",
                 "Release-iphonesimulator/AI_HLYUITests-Runner.app/PlugIns/AI_HLYUITests.xctest/AI_HLYUITests"}
                <= critical_paths,
            "Original433 Product custody differs")
    expected_current = [(variant["id"], selector) for variant in _runtime_plan(plan)["variants"]
                        for selector in variant["selectors"]]
    summary = objects["summary"]
    pending = [row for row in summary["cases"] if row["status"] == "NOT_RUN"]
    reused = [row for row in summary["cases"] if row["status"] == "REUSED_VERIFIED_PASS"]
    require(summary["status"] == "BLOCKED" and len(summary["cases"]) == 28
            and len(pending) == 26
            and summary["counts"]["NOT_RUN"] == 26
            and summary["counts"]["REUSED_VERIFIED_PASS"] == 2
            and all(value == 0 for key, value in summary["counts"].items()
                    if key not in {"NOT_RUN", "REUSED_VERIFIED_PASS"})
            and Counter((row["variant"], row["selector"]) for row in pending) == Counter(expected_current)
            and sorted(reused, key=lambda row: (row["variant"], row["selector"]))
                == sorted(retained, key=lambda row: (row["variant"], row["selector"])),
            "Original failed attempt executed cases or changed retained identities")
    failure = objects["refusal_process"]
    context = objects["refusal_context"]
    require(objects["refusal_log"]
                == "mac-storage: RuntimeError next phase cannot fit: available_bytes=5585149952 required_bytes=7516192768\n"
            and failure["argv"] == [
                *wrapper, "xcodebuild", "test-without-building", *common,
                "-destination", "platform=iOS Simulator,id=" + context["device_udid"],
                "-parallel-testing-enabled", "NO", "-resultBundlePath",
                RUNTIME_BUILD_DONOR + "/iPad-en/Tests.xcresult",
                *["-only-testing:" + selector for variant, selector in expected_current if variant == "iPad-en"]]
            and failure["process_exit_code"] == 2 and failure["timed_out"] is False
            and failure["termination"]["owned_process_group_empty"] is True
            and failure["termination"]["owned_group_status"] == "CONFIRMED_EMPTY"
            and failure["termination"]["forced_kill"] is False
            and context["source_sha"] == CURRENT_SOURCE and context["build_number"] == "149203"
            and context["xcodebuild_exit_code"] == 2,
            "Original14 failure is not its authenticated pre-test storage refusal")
    terminal = objects["terminal"]
    cleanup = terminal["post_runner_cleanup"]
    require(terminal["source"] == CURRENT_SOURCE and terminal["source_inputs_unchanged"] is True
            and terminal["status"] == "RUNNER_FAILED" and terminal["runner_exit_code"] == 1
            and cleanup["confirmed_empty"] is True and cleanup["remaining"] == []
            and cleanup["unresolved_groups"] == {}
            and all(row["closed"] is True and row["ambiguous"] is False
                    for row in cleanup["owned_groups"].values()),
            "Original14 owned processes did not all close")
    receipt = read(_plain_file(proof, "build-reuse.json"))
    expected = {
        "status": "ORIGINAL_BUILD_REUSED_VERIFIED", "source": CURRENT_SOURCE, "tree": CURRENT_TREE,
        "original_build_receipt": RUNTIME_BUILD_PROOFS["build"]["path"],
        "original_build_receipt_sha256": RUNTIME_BUILD_PROOFS["build"]["sha256"],
        "original_custody": RUNTIME_BUILD_PROOFS["custody"]["path"],
        "original_custody_sha256": RUNTIME_BUILD_PROOFS["custody"]["sha256"],
        "critical_products_verified_in_live_and_closed_roots": 433,
        "original_plan_sha256": RUNTIME_BUILD_PROOFS["plan"]["sha256"],
        "prepared_identity_sha256": previous["prepared_identity_sha256"],
        "new_build_invocations": 0,
        "new_ui_acceptance_claim": "None; 26 original cases remain pending and the exact two previous passes remain distinctly qualified.",
        "pending_native_invocations": 26, "retained_original_invocations": 2,
        "retained_reuse_binding_sha256": BINDING_SHA256,
        "pre_test_refusal_receipt_sha256": RUNTIME_BUILD_PROOFS["refusal_process"]["sha256"],
        "raw_failed_attempt_rewritten": False,
    }
    require(set(receipt) == set(expected) | {"atUTC"}
            and all(type(receipt[key]) is type(value) and receipt[key] == value
                    for key, value in expected.items())
            and isinstance(receipt["atUTC"], str) and receipt["atUTC"],
            "Runtime build-reuse receipt differs from its original authenticated build")
    return description


def _ensure_commit(repo, source):
    require(re.fullmatch(r"[0-9a-f]{40}", source), "Exact Git commit required")
    if subprocess.run(["git", "-C", str(repo), "cat-file", "-e", source + "^{commit}"],
                      capture_output=True).returncode:
        # Same bounded exact-commit fetch as the original release verifier.
        subprocess.run(["git", "-C", str(repo), "fetch", "--no-tags", "--depth=1",
                        "origin", source], check=True, capture_output=True)


def _git_bytes(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args], stderr=subprocess.PIPE)


def _blob_hash(repo, source, relative):
    return digest(_git_bytes(repo, "show", source + ":" + relative))


def _tree_entry(repo, source, relative):
    raw = _git_bytes(repo, "ls-tree", "-z", source, "--", relative)
    if not raw:
        return None
    require(raw.count(b"\0") == 1, "Ambiguous tooling source path")
    metadata, name = raw[:-1].split(b"\t", 1)
    mode, kind, blob = metadata.decode("ascii").split()
    require(name.decode("utf-8") == relative and kind == "blob" and mode == "100644",
            "Release tooling must be an ordinary committed Python source file")
    return {"mode": mode, "git_blob": blob,
            "sha256": _blob_hash(repo, source, relative)}


def _describe_tooling_delta(repo, tested_source, release_source, allowed_paths):
    require(release_source != tested_source, "CI qualification requires its own release commit")
    commit = _git_bytes(repo, "cat-file", "commit", release_source)
    headers = commit.split(b"\n\n", 1)[0].splitlines()
    parents = [line[7:].decode("ascii") for line in headers if line.startswith(b"parent ")]
    require(parents == [tested_source],
            "Release must be one explicit CI-only child of the UI-tested commit")
    names = _git_bytes(repo, "diff", "--name-only", "-z", "--no-renames",
                       tested_source, release_source, "--")
    changed = [name.decode("utf-8") for name in names.split(b"\0") if name]
    require(len(changed) == len(set(changed)) and set(changed) == set(allowed_paths),
            "Release changes a compiled input or an unreviewed tooling path")
    entries = []
    for relative in sorted(allowed_paths):
        before = _tree_entry(repo, tested_source, relative)
        after = _tree_entry(repo, release_source, relative)
        require(after is not None, "Reviewed release tooling was deleted")
        entries.append({"path": relative, "before": before, "after": after})
    patch = _git_bytes(repo, "diff", "--binary", "--full-index", "--no-color",
                       "--no-ext-diff", "--no-textconv", "--no-renames",
                       "--src-prefix=a/", "--dst-prefix=b/", tested_source, release_source, "--")
    return {
        "tested_source_sha": tested_source,
        "tested_source_tree": gate.git(repo, "rev-parse", tested_source + "^{tree}"),
        "release_source_sha": release_source,
        "release_source_tree": gate.git(repo, "rev-parse", release_source + "^{tree}"),
        "changed_files": entries, "full_git_diff_sha256": digest(patch),
    }, patch


def _release_impact(repo, proof, source):
    for commit in (source, CURRENT_SOURCE, DONOR_SOURCE):
        _ensure_commit(repo, commit)
    delta, patch = _describe_tooling_delta(repo, CURRENT_SOURCE, source, TOOLING_PATHS)
    require(delta["tested_source_tree"] == CURRENT_TREE, "Foreign tested full source tree")
    for row in delta["changed_files"]:
        require(_file_hash(_plain_file(repo, row["path"])) == row["after"]["sha256"],
                "Loaded release tooling differs from its committed source")
    for relative, expected in ORIGINAL_HELPER_HASHES.items():
        require(_blob_hash(repo, source, relative) == expected
                and _file_hash(_plain_file(repo, relative)) == expected,
                "Original UI verification or input snapshot implementation changed")
    require(Path(gate.__file__).resolve() == (Path(repo) / "Scripts/CI/SimulatorAcceptance/gate.py").resolve(),
            "Foreign imported original UI gate")
    state = read(_plain_file(proof, "prepared-inputs.json"))
    require(set(state) == {"source_sha", "source_tree", "prepared_sha256"}
            and state["source_sha"] == CURRENT_SOURCE and state["source_tree"] == CURRENT_TREE
            and isinstance(state["prepared_sha256"], dict) and state["prepared_sha256"],
            "Original prepared input identity is incomplete or relabelled")
    record = {
        "schema": PACKET_SCHEMA, **delta, "donor_source_sha": DONOR_SOURCE,
        "reuse_binding_sha256": BINDING_SHA256,
        "original_plan_sha256": _file_hash(_plain_file(proof, "plan.json")),
        "original_prepared_inputs_sha256": _file_hash(_plain_file(proof, "prepared-inputs.json")),
        "original_summary_sha256": _file_hash(_plain_file(proof, "summary.json")),
        "current_native_invocations": 26, "reused_original_invocations": 2,
        "original_full_contract_invocations": 28,
        "raw_result_rewrites": 0, "native_replays_for_tooling_change": 0,
        "runtime_build_reuse": _runtime_build_description(proof),
    }
    return record, patch, state


def _checked_impact(repo, proof, source):
    packet = Path(proof) / PACKET_DIRECTORY
    expected, patch, state = _release_impact(repo, proof, source)
    require(read(_plain_file(packet, "release-impact.json")) == expected,
            "Release source/complete diff/prepared-input impact binding differs")
    require(_plain_file(packet, "tooling.diff").read_bytes() == patch,
            "Full tested-to-release Git diff differs")
    return expected, state


def expected_prepared(repo, proof, source):
    """Return expected release identity without modifying UI-tested input bytes."""
    if not _has_packet(proof):
        return read(Path(proof) / "prepared-inputs.json")
    _read_binding(Path(proof) / PACKET_DIRECTORY)
    impact, state = _checked_impact(repo, proof, source)
    return {**state, "source_sha": source, "source_tree": impact["release_source_tree"]}


def source_qualification(repo, proof, source):
    if not _has_packet(proof):
        return None
    impact, _ = _checked_impact(repo, proof, source)
    return {
        "schema": RELEASE_SCHEMA, "tested_source_sha": CURRENT_SOURCE,
        "tested_source_tree": CURRENT_TREE, "donor_source_sha": DONOR_SOURCE,
        "release_source_sha": source, "release_source_tree": impact["release_source_tree"],
        "full_git_diff_sha256": impact["full_git_diff_sha256"],
        "reuse_binding_sha256": BINDING_SHA256,
        "current_native_invocations": 26, "reused_original_invocations": 2,
        "original_full_contract_invocations": 28, "raw_result_rewrites": 0,
        "runtime_build_reuse": impact["runtime_build_reuse"],
    }


def _validate_full_contract(root: Path, build_number: str, source_sha: str, policy_path: Path = POLICY_PATH):
    policy = read(policy_path)
    plan = read(root / "plan.json")
    require(plan.get("scope") == policy["scope"], "Component/isolated proof is not full app UI acceptance")
    require(plan.get("release_eligible") is True and not plan.get("coverage_gaps"), "Authored partial UI execution cannot satisfy comprehensive release coverage")
    require(plan.get("contract_sha256") == digest(policy_path.read_bytes()), "UI contract differs from current version")
    require(plan.get("configuration") == policy["configuration"], "Candidate configuration mismatch")
    require(plan.get("candidate_source_sha") == source_sha and plan.get("build_number") == build_number, "UI evidence is for another candidate/build")
    require(re.fullmatch(r"[0-9a-f]{40}", source_sha) and re.fullmatch(r"[0-9]+", build_number), "Invalid candidate identity")
    require(plan.get("variants"), "Empty acceptance matrix")
    require({(v["family"], v["locale"]) for v in plan["variants"]} ==
            {(f, l) for f in policy["device_families"] for l in policy["locales"]}, "Incomplete acceptance matrix")
    require(len(plan["variants"]) == len(policy["device_families"]) * len(policy["locales"]), "Duplicate acceptance matrix entry")
    for variant in plan["variants"]:
        require(variant["id"] == f"{variant['family']}-{variant['locale']}" and variant.get("selectors"), "Invalid/empty matrix entry")
        require(len(variant["selectors"]) == len(set(variant["selectors"])), "Duplicate required case")
    # The complete frozen coverage and test/fixture inputs are retained, including
    # cases' applicability. A claimed plan cannot silently shrink that contract.
    archived = root / "inputs"
    policy_relative = "Scripts/CI/SimulatorAcceptance/contract.json"
    require(plan.get("inputs_sha256", {}).get(policy_relative) == plan["contract_sha256"], "Current contract bytes not bound to source inputs")
    require(policy["coverage_file"] in plan["inputs_sha256"], "Coverage contract not bound to source inputs")
    for path, expected in plan["inputs_sha256"].items():
        require(digest(safe_path(archived, path).read_bytes()) == expected, "Retained source/fixture bytes differ")
    coverage = read(safe_path(archived, policy["coverage_file"]))
    require(coverage.get("schema_version") == 1 and coverage.get("cases") and not coverage.get("required_gaps"), "Invalid archived coverage")
    selectors = [case["selector"] for case in coverage["cases"]]
    require(len(selectors) == len(set(selectors)), "Duplicate archived required case")
    for case in coverage["cases"]:
        require(re.fullmatch(r"AI_HLYUITests/[A-Za-z_][A-Za-z_0-9]*/test[A-Za-z_0-9]+", case["selector"]), "Non-app archived selector")
        suite = case["selector"].split("/")[1]
        require(f"AI_HLYUITests/{suite}.swift" in plan["inputs_sha256"], "Whole owner test source not retained")
        require(all(path in plan["inputs_sha256"] for path in case.get("fixture_paths", [])), "Fixture inputs not retained")
    for variant in plan["variants"]:
        selected = [case for case in coverage["cases"] if variant["family"] in case["device_families"] and variant["locale"] in case["locales"]]
        require(variant["selectors"] == [case["selector"] for case in selected], "Required cases were omitted or substituted")
        require(required_tags(policy, variant["locale"]) <= {tag for case in selected for tag in case["coverage_tags"]}, "Coverage tags missing")
    require(all(str(item).startswith("AI_HLYUITests/") for v in plan["variants"] for item in v["selectors"]), "Wrong test target")
    return plan, policy


def _check_full_plan(binding, plan):
    require(plan == binding["candidate"]["plan"], "Affected or unbound candidate plan")
    require(sum(len(v["selectors"]) for v in plan["variants"]) == 28,
            "Original 28-case contract must remain complete")
    require(plan["candidate_source_sha"] == CURRENT_SOURCE
            and plan["build_number"] == "149203"
            and plan["configuration"] == "Release",
            "Foreign candidate identity")
    keys = [(v["id"], selector) for v in plan["variants"] for selector in v["selectors"]]
    require(len(keys) == len(set(keys)) and REUSED_KEYS <= set(keys),
            "Duplicate or missing full contract identity")


def _check_source_impact(binding, impact):
    require(impact["originalSource"] == DONOR_SOURCE
            and impact["frozenCandidateHead"] == CURRENT_SOURCE
            and impact["decision"]["retainOnlyTheseOriginalInvocations"] == 2
            and impact["decision"]["rerunRequiredSolelyByTheseTwoFrozenLeaves"] is False
            and set(impact["frozenCandidatePaths"]) == _ALLOWED_SOURCE_DELTA,
            "Independent source-impact review does not qualify this candidate")


def runtime_selectors(variant):
    # Only the two fixed iPad/en invocations are omitted from new native execution.
    return [selector for selector in variant["selectors"]
            if (variant["id"], selector) not in REUSED_KEYS]


def _runtime_plan(plan):
    value = json.loads(json.dumps(plan))
    for variant in value["variants"]:
        variant["selectors"] = runtime_selectors(variant)
    require(sum(len(v["selectors"]) for v in value["variants"]) == 26,
            "Current native selection must contain exactly 26 original invocations")
    return value


def _validate_donor_records(binding, objects):
    plan = objects["plan"]
    require(plan == binding["donor"]["plan"], "Donor full plan changed")
    require(plan["candidate_source_sha"] == DONOR_SOURCE
            and plan["build_number"] == "149203", "Foreign donor source/build")
    variant = next(v for v in plan["variants"] if v["id"] == "iPad-en")
    expected = [selector.split("/", 1)[1] for selector in variant["selectors"]]
    raw = objects["tests"]
    actual = [node for node in nodes(raw) if node.get("nodeType") == "Test Case"]
    require(Counter(test_identity(node) for node in actual) == Counter(expected),
            "Donor raw cohort has duplicate, missing or unexpected actual cases")
    context = objects["context"]
    require(context["source_sha"] == DONOR_SOURCE
            and context["build_number"] == "149203"
            and context["bundle_id"] == "com.itorah.chavrusachat"
            and context["configuration"] == "Release"
            and context["family"] == "iPad" and context["locale"] == "en"
            and context["runner_os"] == "Darwin"
            and context["sdk_version"] == "27.2"
            and context["xcode_version"] == "Xcode 27.2\nBuild version 27B52"
            and context["xcodebuild_exit_code"] == 65,
            "Donor context differs; failed original cohort must remain explicit")
    device = context["device_udid"]
    require(device == "E615A550-244D-4F32-AF07-DD7CCA12102D",
            "Foreign donor device")
    creation = objects["creation"]
    require(creation["device_udid"] == device
            and creation["created_by_this_run"] is True
            and creation["was_in_original_inventory"] is False
            and creation["preexisting_app_container"] is False,
            "Donor did not use its original fresh dedicated container")
    normalize = lambda value: str(value).replace("-", "").lower()
    require(raw.get("devices") and all(
        normalize(d["deviceId"]) == normalize(device)
        and d["modelName"].startswith("iPad")
        and d["osVersion"].split(".")[0] == "27"
        and d["platform"] == "iOS Simulator"
        for d in raw["devices"]), "Donor actual device export differs")
    for name, exit_code in (("build", 0), ("test", 65), ("shutdown", 0)):
        record = objects[name]
        require(record["process_exit_code"] == exit_code
                and record["timed_out"] is False
                and record["termination"]["owned_process_group_empty"] is True
                and record["termination"]["owned_group_status"] == "CONFIRMED_EMPTY",
                "Donor original native process did not close: " + name)
    selected_args = [arg.removeprefix("-only-testing:") for arg in objects["test"]["argv"]
                     if arg.startswith("-only-testing:")]
    require(selected_args == variant["selectors"], "Donor native command selection changed")
    require("-destination" in objects["test"]["argv"]
            and "platform=iOS Simulator,id=" + device in objects["test"]["argv"],
            "Donor native destination changed")
    require(objects["summary"]["status"] == "BLOCKED"
            and objects["summary"]["counts"] == {
                "EXECUTED_PASS": 0, "REUSED_VERIFIED_PASS": 0,
                "FAILED": 5, "SKIPPED": 0, "NOT_RUN": 20, "BLOCKED": 3},
            "Original full failed/blocked result must remain preserved")
    recording = objects["recording"]
    require(recording["device_udid"] == device
            and recording["status"] == "CAPTURED_REQUIRES_VISUAL_REVIEW"
            and recording["termination"]["owned_process_group_empty"] is True
            and recording["termination"]["owned_group_status"] == "CONFIRMED_EMPTY"
            and recording["termination"]["exit_code"] == 0
            and recording["bytes"] > 0,
            "Donor original recording is missing or did not close")
    records = {test_identity(node): node for node in actual}
    result = []
    for selected in binding["reuse"]:
        identity = selected["selector"].split("/", 1)[1]
        node = records[identity]
        require(node["result"] == "Passed" and node == selected["rawNode"],
                "Reused node is not the exact original actual PASS")
        require(objects["attachments"].get(identity) == selected["attachmentPaths"]
                and bool(selected["attachmentPaths"]),
                "Reused case lacks its exact original retained screenshots")
        result.append({
            "variant": selected["variant"], "selector": selected["selector"],
            "status": "REUSED_VERIFIED_PASS", "donor_source_sha": DONOR_SOURCE,
            "candidate_source_sha": CURRENT_SOURCE, "donor_evidence": binding["donor"]["root"],
            "donor_device_udid": device, "original_result": "Passed",
            "original_duration_seconds": node["durationInSeconds"],
            "source_impact_peer_sha256": binding["sourceImpact"]["sha256"],
            "original_cohort_status": "BLOCKED", "original_cohort_exit_code": 65,
            "new_native_execution": False,
        })
    return result



def _combine_qualified(plan, current, reused):
    expected_current = [(v["id"], selector) for v in _runtime_plan(plan)["variants"]
                        for selector in v["selectors"]]
    actual_current = [(row["variant"], row["selector"]) for row in current["cases"]]
    require(Counter(actual_current) == Counter(expected_current),
            "Current native summary has duplicate, missing or unexpected required cases")
    require(all(row["status"] != "REUSED_VERIFIED_PASS" for row in current["cases"]),
            "Current raw evidence cannot supply a reused status")
    require(Counter((row["variant"], row["selector"]) for row in reused) == Counter(REUSED_KEYS)
            and all(row["status"] == "REUSED_VERIFIED_PASS" for row in reused),
            "Reused case set differs from the exact two source-qualified invocations")
    by_key = {(row["variant"], row["selector"]): row for row in current["cases"] + reused}
    cases = [by_key[(variant["id"], selector)] for variant in plan["variants"]
             for selector in variant["selectors"]]
    counts = {status: sum(case["status"] == status for case in cases) for status in STATUSES}
    passed = (not current["errors"] and not plan.get("coverage_gaps")
              and plan.get("release_eligible") is True
              and counts["EXECUTED_PASS"] == 26 and counts["REUSED_VERIFIED_PASS"] == 2)
    return {**current, "status": "PASS" if passed else "BLOCKED", "counts": counts, "cases": cases,
            "qualification_mode": "CURRENT_26_PLUS_EXACT_SOURCE_QUALIFIED_ORIGINAL_2",
            "current_native_invocations_required": 26, "reused_original_invocations_required": 2,
            "original_full_contract_invocations": 28, "reuse_binding_sha256": BINDING_SHA256,
            "raw_results_rewritten": False}


def _qualified_donor(repo, proof, binding, paths):
    changed = set(gate.git(repo, "diff", "--name-only", DONOR_SOURCE, CURRENT_SOURCE).splitlines())
    require(changed == _ALLOWED_SOURCE_DELTA, "Donor impact source delta changed")
    for row in binding["unchangedSourceClosure"]:
        require(all(_blob_hash(repo, source, row["path"]) == row["sha256"]
                    for source in (DONOR_SOURCE, CURRENT_SOURCE)),
                "Original donor called source closure differs: " + row["path"])
    impact = read(paths[binding["sourceImpact"]["path"]])
    _check_source_impact(binding, impact)
    objects = {name: read(paths[locator]) for name, locator in binding["donor"]["objects"].items()}
    reused = _validate_donor_records(binding, objects)
    folder = PurePosixPath(binding["donor"]["root"]) / "iPad-en"
    for selected in binding["reuse"]:
        for relative in selected["attachmentPaths"]:
            path = paths[str(folder / relative)]
            with path.open("rb") as stream:
                header = stream.read(8)
            require(header == b"\x89PNG\r\n\x1a\n" or header.startswith(b"\xff\xd8"),
                    "Donor screenshot is not original PNG/JPEG data")
    return reused


def verify(repo, proof, build_number, source_sha, policy_path=gate.POLICY_PATH):
    if not _has_packet(proof):
        return gate.verify(proof, build_number, source_sha, policy_path)
    packet = Path(proof) / PACKET_DIRECTORY
    binding = _read_binding(packet)
    impact, _ = _checked_impact(repo, proof, source_sha)
    paths = _proof_layout(packet, binding, runtime_reuse=impact["runtime_build_reuse"] is not None)
    plan, policy = _validate_full_contract(proof, build_number, CURRENT_SOURCE, policy_path)
    _check_full_plan(binding, plan)
    for relative, expected in plan["inputs_sha256"].items():
        require(all(_blob_hash(repo, source, relative) == expected
                    for source in (CURRENT_SOURCE, source_sha)),
                "Release changed an original assertion, fixture or compiled acceptance input")
    reused = _qualified_donor(repo, proof, binding, paths)
    require(_verify_runtime_build_reuse(proof, paths, reused) == impact["runtime_build_reuse"],
            "Runtime build provenance differs from the release impact binding")
    current = gate.summarize(proof, _runtime_plan(plan), policy)
    result = _combine_qualified(plan, current, reused)
    require(read(_plain_file(proof, "summary.json")) == result,
            "Retained summary is not the exact raw-26 plus qualified-2 result")
    require(result["status"] == "PASS", "Original complete 28 UI obligations did not all pass")
    return result


def _require_release_copy(proof, binding):
    original_parent = Path(binding["donor"]["root"]).resolve().parent
    target = Path(proof).resolve()
    require(all(not (path.parent == original_parent and path.name.startswith("ui-release-"))
                for path in (target, *target.parents)),
            "Package only a separate release proof copy, never any original UI attempt or descendant")


def package_donor(repo, proof, source_sha, binding_path):
    """Prepare only a new portable packet beside an existing copied UI proof.

    The caller's original release preparation owns storage admission and the
    separate current-proof copy. Original native evidence is never rewritten.
    """
    proof = Path(proof)
    require(not (proof / PACKET_DIRECTORY).exists()
            and not (proof / PACKET_DIRECTORY).is_symlink(),
            "Portable qualification already exists")
    binding_path = Path(binding_path)
    require(_file_hash(binding_path) == BINDING_SHA256, "Original reuse binding changed")
    binding = read(binding_path)
    _require_release_copy(proof, binding)
    impact, patch, _ = _release_impact(repo, proof, source_sha)
    plan, policy = _validate_full_contract(proof, "149203", CURRENT_SOURCE)
    _check_full_plan(binding, plan)
    source_paths = {}
    for row in binding["proofFiles"]:
        path = Path(row["path"])
        require(not path.is_symlink() and path.is_file()
                and path.stat().st_size == row["bytes"] and _file_hash(path) == row["sha256"],
                "Authentic donor input changed before packet construction")
        source_paths[row["path"]] = path
    reused = _qualified_donor(repo, proof, binding, source_paths)
    if impact["runtime_build_reuse"] is not None:
        for row in RUNTIME_BUILD_PROOFS.values():
            relative = PurePosixPath(row["path"]).relative_to(RUNTIME_BUILD_ROOT).as_posix()
            source_paths[row["path"]] = _plain_file(RUNTIME_BUILD_ROOT, relative)
    require(_verify_runtime_build_reuse(proof, source_paths, reused) == impact["runtime_build_reuse"],
            "Original build reuse must authenticate before packet construction")
    current = gate.summarize(proof, _runtime_plan(plan), policy)
    result = _combine_qualified(plan, current, reused)
    require(result["status"] == "PASS" and read(proof / "summary.json") == result,
            "Do not package an incomplete or relabelled UI result")
    # Failed staging is retained for diagnosis. Nothing replaces an old packet.
    staging = Path(tempfile.mkdtemp(prefix=".source-qualified-ui-staging-", dir=proof))
    (staging / "objects").mkdir()
    shutil.copyfile(binding_path, staging / "reuse-bindings.json")
    packet_rows = list(binding["proofFiles"])
    if impact["runtime_build_reuse"] is not None:
        packet_rows.extend(RUNTIME_BUILD_PROOFS.values())
    for row in packet_rows:
        shutil.copyfile(source_paths[row["path"]], staging / "objects" / row["sha256"])
    gate.write(staging / "release-impact.json", impact)
    (staging / "tooling.diff").write_bytes(patch)
    _read_binding(staging)
    _proof_layout(staging, binding, runtime_reuse=impact["runtime_build_reuse"] is not None)
    staging.rename(proof / PACKET_DIRECTORY)
    verify(repo, proof, "149203", source_sha)
    return source_qualification(repo, proof, source_sha)
