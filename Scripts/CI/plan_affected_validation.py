#!/usr/bin/env python3
"""Dependency-aware affected-tests CI routing planner for hanlin-ai.

Determines the comparison base SHA, head SHA, changed files, affected logical
components, transitive consumers, and required validation groups.

NON-NEGOTIABLE RULE: Full validation is NEVER selected automatically.
If changed paths cannot be mapped, or if comparison base cannot be established,
the planner FAILS with an actionable error.
"""

from __future__ import annotations

import argparse
import collections
import fnmatch
import json
import os
import pathlib
import re
import subprocess
import sys
from typing import Any, Dict, List, Optional, Set, Tuple


class RoutingError(Exception):
    """Base exception for CI routing failures."""


class UnmappedPathsError(RoutingError):
    """Raised when one or more changed files do not match any known rule."""

    def __init__(self, unmapped_paths: List[str]) -> None:
        super().__init__(
            f"Affected-test routing is incomplete. {len(unmapped_paths)} unmapped path(s)."
        )
        self.unmapped_paths = unmapped_paths


class BaseSHAResolutionError(RoutingError):
    """Raised when a trustworthy comparison base SHA cannot be established."""

    def __init__(
        self,
        attempted_method: str,
        head_sha: str,
        candidate_shas: List[str],
        reason: str,
    ) -> None:
        super().__init__(
            f"Could not establish comparison base SHA for {head_sha}: {reason}"
        )
        self.attempted_method = attempted_method
        self.head_sha = head_sha
        self.candidate_shas = candidate_shas
        self.reason = reason


def match_pattern(path_str: str, pattern: str) -> bool:
    """Match a POSIX relative path against a glob pattern.

    Supports:
    - 'path/to/dir/**' (prefix matching directory and all contents)
    - '**/*.ext' (matching suffix across any subdirectories)
    - '*.ext' (standard fnmatch)
    - exact file paths
    """
    normalized_path = path_str.replace("\\", "/")
    normalized_pattern = pattern.replace("\\", "/")

    if normalized_pattern.endswith("/**"):
        prefix = normalized_pattern[:-3]
        if not any(c in prefix for c in "*?["):
            return normalized_path == prefix or normalized_path.startswith(prefix + "/")

    pure_path = pathlib.PurePosixPath(normalized_path)
    if pure_path.match(normalized_pattern):
        return True

    if fnmatch.fnmatch(normalized_path, normalized_pattern):
        return True

    return False


def _matching_paths(file_paths: List[str], patterns: List[str]) -> Set[str]:
    """Match patterns in batches while retaining each path's first-match stop."""
    pending = list(dict.fromkeys(file_paths))
    matched: Set[str] = set()
    if not pending:
        return matched
    for pattern in patterns:
        remaining: List[str] = []
        for file_path in pending:
            if match_pattern(file_path, pattern):
                matched.add(file_path)
            else:
                remaining.append(file_path)
        pending = remaining
        if not pending:
            break
    return matched


def run_git(args: List[str], cwd: pathlib.Path) -> str:
    """Run a git command and return stripped stdout."""
    result = subprocess.run(
        ["git"] + args,
        cwd=cwd,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(
            f"git {' '.join(args)} failed with code {result.returncode}:\n{result.stderr.strip()}"
        )
    return result.stdout.strip()


def git_commit_exists(sha: str, cwd: pathlib.Path) -> bool:
    """Check if a commit exists in local git repository."""
    if not sha or sha == "0000000000000000000000000000000000000000":
        return False
    result = subprocess.run(
        ["git", "cat-file", "-e", f"{sha}^{{commit}}"],
        cwd=cwd,
        capture_output=True,
        check=False,
    )
    return result.returncode == 0


def fetch_commit_if_needed(sha: str, cwd: pathlib.Path) -> bool:
    """Attempt shallow fetch of a specific commit from origin if missing."""
    if git_commit_exists(sha, cwd):
        return True
    try:
        run_git(["fetch", "origin", sha, "--depth=1"], cwd=cwd)
        return git_commit_exists(sha, cwd)
    except Exception:
        return False


COLLECTOR_UNIT_SUITES = {
    "AI_HLYTests/RuntimeToolContractTests",
    "AI_HLYTests/HanlinUnifiedHostServicesAgentAcceptanceTests",
    "AI_HLYTests/RuntimePackageAcceptanceTests",
    "AI_HLYTests/HanlinUnifiedHostServicesE2ETests",
    "AI_HLYTests/CanonicalMiniAppIntegrationTests",
    "AI_HLYTests/AgentRuntimeConversationAcceptanceTests",
}

COLLECTOR_UI_SUITES = {
    "AI_HLYUITests/HanlinRuntimeInstallationUITests/testNodePackageManagerUIWorkflowAndFailure",
    "AI_HLYUITests/HanlinRuntimeInstallationUITests/testNodePackageManagerUIWorkflowAndSuccess",
    "AI_HLYUITests/HanlinRuntimeInstallationUITests/testPythonPackageManagerUIWorkflowAndFailure",
    "AI_HLYUITests/HanlinRuntimeInstallationUITests/testPythonPackageManagerUIWorkflowAndSuccess",
    "AI_HLYUITests/HanlinRuntimeInstallationUITests/testRuntimeCenterEmbeddedRuntimesSmokeAndReadiness",
    "AI_HLYUITests/HanlinRuntimeCommandAcceptanceUITests",
    "AI_HLYUITests/AgentRuntimeConversationUITests",
    "AI_HLYUITests/HanlinSkillCenterUITests",
}

COLLECTOR_BUILD_UI_SUITES = {
    "AI_HLYUITests/HanlinRuntimeInstallationUITests",
    "AI_HLYUITests/HanlinRuntimeCommandAcceptanceUITests",
    "AI_HLYUITests/AgentRuntimeConversationUITests",
    "AI_HLYUITests/HanlinSkillCenterUITests",
}


class ComparisonRange(Tuple[str, str]):
    """Holds base_sha and head_sha while preserving backwards-compatible 2-tuple unpacking."""
    base_sha: str
    head_sha: str
    method: str

    def __new__(cls, base_sha: str, head_sha: str, method: str = "unknown"):
        obj = super().__new__(cls, (base_sha, head_sha))
        obj.base_sha = base_sha
        obj.head_sha = head_sha
        obj.method = method
        return obj


def resolve_comparison_range(
    repo_root: pathlib.Path,
    event_name: str,
    event_payload: Dict[str, Any],
    compare_base_sha_input: Optional[str] = None,
    head_sha_input: Optional[str] = None,
) -> ComparisonRange:
    """Resolve the (base_sha, head_sha) comparison range.

    NEVER returns a guess that could miss commits without reporting an error.
    """
    head_sha = head_sha_input
    if not head_sha:
        try:
            head_sha = run_git(["rev-parse", "HEAD"], cwd=repo_root)
        except Exception as err:
            head_sha = os.environ.get("GITHUB_SHA", "")
            if not head_sha:
                raise BaseSHAResolutionError(
                    attempted_method="rev-parse HEAD",
                    head_sha="unknown",
                    candidate_shas=[],
                    reason=f"Failed to determine HEAD commit: {err}",
                )

    # 1. Explicit compare_base_sha override
    if compare_base_sha_input and compare_base_sha_input.strip():
        explicit_base = compare_base_sha_input.strip()
        if not git_commit_exists(explicit_base, repo_root):
            if not fetch_commit_if_needed(explicit_base, repo_root):
                raise BaseSHAResolutionError(
                    attempted_method="explicit compare_base_sha input",
                    head_sha=head_sha,
                    candidate_shas=[explicit_base],
                    reason=f"Explicit base SHA '{explicit_base}' does not exist in repository.",
                )
        return ComparisonRange(explicit_base, head_sha, "explicit compare_base_sha input")

    # 2. Pull Request event
    if event_name == "pull_request":
        pr_base = (
            event_payload.get("pull_request", {})
            .get("base", {})
            .get("sha", "")
            .strip()
        )
        if pr_base:
            if not git_commit_exists(pr_base, repo_root):
                fetch_commit_if_needed(pr_base, repo_root)
            if git_commit_exists(pr_base, repo_root):
                return ComparisonRange(pr_base, head_sha, "pull_request event payload base SHA")
            raise BaseSHAResolutionError(
                attempted_method="pull_request.base.sha",
                head_sha=head_sha,
                candidate_shas=[pr_base],
                reason=f"PR base SHA '{pr_base}' could not be resolved in git history.",
            )
        raise BaseSHAResolutionError(
            attempted_method="pull_request event payload",
            head_sha=head_sha,
            candidate_shas=[],
            reason="Event payload missing pull_request.base.sha.",
        )

    # 3. Push event
    if event_name == "push":
        push_before = event_payload.get("before", "").strip()
        if (
            push_before
            and push_before != "0000000000000000000000000000000000000000"
        ):
            if not git_commit_exists(push_before, repo_root):
                fetch_commit_if_needed(push_before, repo_root)
            if git_commit_exists(push_before, repo_root):
                return ComparisonRange(push_before, head_sha, "push before SHA")

        # If push_before is 0000... (new branch creation), derive merge-base with origin/main
        candidate_shas: List[str] = []
        for ref_target in ["origin/main", "main", "HEAD~1"]:
            try:
                candidate = run_git(
                    ["merge-base", "HEAD", ref_target]
                    if "HEAD" not in ref_target
                    else ["rev-parse", ref_target],
                    cwd=repo_root,
                )
                if git_commit_exists(candidate, repo_root):
                    return ComparisonRange(candidate, head_sha, f"push merge-base with {ref_target}")
                candidate_shas.append(candidate)
            except Exception:
                pass

        raise BaseSHAResolutionError(
            attempted_method="push before SHA and merge-base fallback",
            head_sha=head_sha,
            candidate_shas=candidate_shas,
            reason="Push 'before' SHA was invalid or zero, and no parent or merge-base could be resolved.",
        )

    # 4. workflow_dispatch event (or local test run without compare_base_sha)
    candidates: List[str] = []

    # Candidate A: GitHub CLI / API for last completed run on same branch
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    repo = os.environ.get("GITHUB_REPOSITORY")
    ref_name = os.environ.get("GITHUB_REF_NAME")
    if token and repo and ref_name:
        try:
            gh_cmd = [
                "gh",
                "run",
                "list",
                "--repo",
                repo,
                "--workflow",
                "build-ios26-unsigned-ipa.yml",
                "--branch",
                ref_name,
                "--status",
                "completed",
                "--limit",
                "5",
                "--json",
                "headSha,conclusion",
            ]
            res = subprocess.run(
                gh_cmd, capture_output=True, text=True, check=False
            )
            if res.returncode == 0:
                runs_data = json.loads(res.stdout)
                for run_entry in runs_data:
                    c_sha = run_entry.get("headSha", "")
                    if c_sha and c_sha != head_sha:
                        if git_commit_exists(c_sha, repo_root):
                            candidates.append(c_sha)
                            # Verify c_sha is an ancestor
                            is_ancestor = subprocess.run(
                                [
                                    "git",
                                    "merge-base",
                                    "--is-ancestor",
                                    c_sha,
                                    "HEAD",
                                ],
                                cwd=repo_root,
                                check=False,
                            ).returncode == 0
                            if is_ancestor:
                                return ComparisonRange(c_sha, head_sha, "GitHub API last completed run HEAD SHA")
        except Exception:
            pass

    # Candidate B: merge-base with origin/main or origin/codex/*
    for target in [
        "origin/main",
        "main",
        "origin/codex/nativescript-swiftui-production",
        "codex/nativescript-swiftui-production",
    ]:
        try:
            mb = run_git(["merge-base", "HEAD", target], cwd=repo_root)
            if mb and git_commit_exists(mb, repo_root) and mb != head_sha:
                return ComparisonRange(mb, head_sha, f"git merge-base with {target}")
        except Exception:
            pass

    # Candidate C: HEAD~1 (immediate parent)
    try:
        parent = run_git(["rev-parse", "HEAD~1"], cwd=repo_root)
        if parent and git_commit_exists(parent, repo_root):
            return ComparisonRange(parent, head_sha, "rev-parse HEAD~1 (immediate parent)")
    except Exception:
        pass

    raise BaseSHAResolutionError(
        attempted_method="workflow_dispatch candidate derivation",
        head_sha=head_sha,
        candidate_shas=candidates,
        reason=(
            "No explicit 'compare_base_sha' was supplied and could not establish "
            "a trustworthy ancestor base commit."
        ),
    )


def get_changed_files(
    repo_root: pathlib.Path, base_sha: str, head_sha: str
) -> List[str]:
    """Return list of modified/added/deleted files between base and head."""
    if base_sha == head_sha:
        return []

    diff_out = run_git(
        ["diff", "--name-only", base_sha, head_sha],
        cwd=repo_root,
    )
    files = [
        line.strip().replace("\\", "/")
        for line in diff_out.splitlines()
        if line.strip()
    ]
    return sorted(set(files))


class ValidationPlan:
    """Encapsulates the calculated CI plan and reasoning."""

    def __init__(
        self,
        base_sha: str,
        head_sha: str,
        event_name: str,
        changed_files: List[str],
        no_impact_files: List[str],
        affected_components: Dict[str, List[str]],
        selected_groups: Dict[str, List[str]],
        skipped_expensive_groups: Dict[str, str],
        step_outputs: Dict[str, Any],
        is_full_validation: bool,
        explicit_overrides: List[str],
        base_sha_method: str = "unknown",
        reused_tests: Optional[List[Dict[str, Any]]] = None,
        not_required_tests: Optional[List[str]] = None,
        decisions_rationale: Optional[Dict[str, str]] = None,
        cost_estimates: Optional[Dict[str, Any]] = None,
        manual_validation_requirements: Optional[List[Dict[str, Any]]] = None,
    ) -> None:
        self.base_sha = base_sha
        self.head_sha = head_sha
        self.event_name = event_name
        self.changed_files = changed_files
        self.no_impact_files = no_impact_files
        self.affected_components = affected_components
        self.selected_groups = selected_groups
        self.skipped_expensive_groups = skipped_expensive_groups
        self.step_outputs = step_outputs
        self.is_full_validation = is_full_validation
        self.explicit_overrides = explicit_overrides
        self.base_sha_method = base_sha_method
        self.reused_tests = reused_tests or []
        self.not_required_tests = not_required_tests or []
        self.decisions_rationale = decisions_rationale or {}
        self.cost_estimates = cost_estimates or {}
        self.manual_validation_requirements = manual_validation_requirements or []

    def get_required_build_type(self) -> str:
        if self.step_outputs.get("run_ipa_packaging"):
            return "Release Device IPA"
        if self.step_outputs.get("run_device_build"):
            return "Release Device Build"
        if self.step_outputs.get("run_simulator_job"):
            cfg = self.step_outputs.get("simulator_configuration", "Debug")
            return f"{cfg} Simulator App (Test-Only)"
        if self.step_outputs.get("run_phase1"):
            return "Phase 1 Swift Package & Baseline Validation"
        if self.manual_validation_requirements:
            return "Manual native validation required (NOT_RUN)"
        return "None (Documentation / Non-Runtime Change)"

    def get_selected_tests(self) -> List[str]:
        tests = []
        unit_filter = self.step_outputs.get("simulator_unit_filter", "")
        if unit_filter:
            tests.extend(u.strip() for u in unit_filter.split(",") if u.strip())
        ui_filter = self.step_outputs.get("simulator_ui_filter", "")
        if ui_filter:
            tests.extend(u.strip() for u in ui_filter.split(",") if u.strip())
        if self.step_outputs.get("run_simulator_scripting_acceptance"):
            tests.append("AI_HLYTests/HanlinScriptingAcceptanceTests")
        if self.step_outputs.get("run_runtime_tooling_full_acceptance"):
            tests.append("RuntimeToolingFullAcceptanceCollector")
        return sorted(set(tests))

    def to_dict(self) -> Dict[str, Any]:
        return {
            "head_sha": self.head_sha,
            "base_sha": self.base_sha,
            "base_sha_resolution_method": self.base_sha_method,
            "event_name": self.event_name,
            "is_full_validation": self.is_full_validation,
            "explicit_overrides": self.explicit_overrides,
            "changed_files_count": len(self.changed_files),
            "changed_files": self.changed_files,
            "no_impact_files": self.no_impact_files,
            "affected_components": self.affected_components,
            "selected_groups": self.selected_groups,
            "manual_validation_requirements": self.manual_validation_requirements,
            "skipped_expensive_groups": self.skipped_expensive_groups,
            "selected_tests": self.get_selected_tests(),
            "reused_tests": self.reused_tests,
            "not_required_tests": self.not_required_tests,
            "decisions_rationale": self.decisions_rationale,
            "required_build_type": self.get_required_build_type(),
            "cost_estimates": self.cost_estimates,
            "simulator_required": bool(self.step_outputs.get("run_simulator_job", False)),
            "device_build_required": bool(self.step_outputs.get("run_device_build", False)),
            "ipa_packaging_required": bool(self.step_outputs.get("run_ipa_packaging", False)),
            "step_outputs": self.step_outputs,
        }

    def render_markdown_summary(self) -> str:
        """Render a GitHub Actions step summary markdown document."""
        lines: List[str] = [
            "# Affected-Tests CI Validation Plan",
            "",
            "| Property | Value |",
            "| --- | --- |",
            f"| **Event** | `{self.event_name}` |",
            f"| **Base SHA** | `{self.base_sha[:10]}` (`{self.base_sha}`) |",
            f"| **Base SHA Resolution Method** | `{self.base_sha_method}` |",
            f"| **Head SHA** | `{self.head_sha[:10]}` (`{self.head_sha}`) |",
            f"| **Changed Files** | `{len(self.changed_files)}` |",
            f"| **Required Build Type** | `{self.get_required_build_type()}` |",
            f"| **Simulator Required** | `{str(bool(self.step_outputs.get('run_simulator_job', False))).lower()}` |",
            f"| **Device Build Required** | `{str(bool(self.step_outputs.get('run_device_build', False))).lower()}` |",
            f"| **IPA Packaging Required** | `{str(bool(self.step_outputs.get('run_ipa_packaging', False))).lower()}` |",
            f"| **Full Validation Override** | `{str(self.is_full_validation).lower()}` |",
            f"| **Estimated Duration** | `{self.cost_estimates.get('estimated_duration_human', 'N/A')}` |",
            f"| **Estimated Savings** | `{self.cost_estimates.get('estimated_saved_human', 'N/A')}` |",
            f"| **Simulator UI Filter** | `{self.step_outputs.get('simulator_ui_filter') or 'None'}` |",
            f"| **Simulator Unit Filter** | `{self.step_outputs.get('simulator_unit_filter') or 'None'}` |",
            f"| **Simulator Configuration** | `{self.step_outputs.get('simulator_configuration', 'Debug')}` |",
            f"| **Simulator Build Args** | `{self.step_outputs.get('simulator_build_for_testing_args') or 'None'}` |",
            f"| **ScriptUI Fixture Staging** | `{str(self.step_outputs.get('stage_scriptui_fixtures', False)).lower()}` |",
        ]

        if self.explicit_overrides:
            overrides_str = ", ".join(f"`{o}`" for o in self.explicit_overrides)
            lines.append(f"| **Explicit Overrides** | {overrides_str} |")

        lines.append("")

        if self.is_full_validation:
            lines.append(
                "> [!WARNING]\n"
                "> **Full validation was explicitly enabled by the operator.**\n"
                "> All component suites, device build, and simulator acceptance tests are scheduled.\n"
            )

        # Changed files
        lines.append("### Changed Files")
        if not self.changed_files:
            lines.append("*No files changed in this comparison range.*")
        elif len(self.changed_files) <= 25:
            for f in self.changed_files:
                impact = " (no runtime impact)" if f in self.no_impact_files else ""
                lines.append(f"- `{f}`{impact}")
        else:
            for f in self.changed_files[:20]:
                impact = " (no runtime impact)" if f in self.no_impact_files else ""
                lines.append(f"- `{f}`{impact}")
            lines.append(f"- *...and {len(self.changed_files) - 20} more files*")
        lines.append("")

        # Affected components
        lines.append("### Affected Logical Components")
        if not self.affected_components:
            if self.manual_validation_requirements:
                lines.append("*Dedicated manual-validation inputs changed.*")
            else:
                lines.append("*No logical runtime components affected.*")
        else:
            for comp, reasons in sorted(self.affected_components.items()):
                reasons_str = "; ".join(reasons[:2])
                lines.append(f"- **`{comp}`**: {reasons_str}")
        lines.append("")

        # Selected validation groups & tests
        lines.append("### Selected Validation Groups & Tests")
        if not self.selected_groups:
            if self.manual_validation_requirements:
                lines.append("*No automatic validation groups selected; manual validation remains required.*")
            else:
                lines.append("*None -- all expensive validations safely skipped.*")
        else:
            for group, reasons in sorted(self.selected_groups.items()):
                lines.append(f"- **`{group}`**")
                for r in sorted(set(reasons)):
                    lines.append(f"  - *Reason*: {r}")
        lines.append("")

        if self.manual_validation_requirements:
            lines.extend([
                "### Required Manual Validation",
                "",
                "The existing workflow_dispatch gate applies. Automatic-job estimates exclude these pending manual obligations.",
                "",
            ])
            for requirement in self.manual_validation_requirements:
                lines.append(
                    f"- **`{requirement['job']}`**: `{requirement['executionStatus']}`"
                )
                lines.append(
                    f"  - `target_validation_group={requirement['target_validation_group']}`"
                )
                for path in requirement["affected_files"]:
                    lines.append(f"  - Changed dedicated input: `{path}`")
            lines.append("")
            lines.append("*Dedicated-file scope only; shared dependencies retain their existing routing.*")
            lines.append("")

        # Reused Tests from Evidence
        if self.reused_tests:
            lines.append("### Reused Tests from Authentic Evidence (Unchanged Dependencies)")
            for item in self.reused_tests:
                lines.append(f"- **`{item.get('test_id') or item.get('suite')}`**: `REUSED_VERIFIED_PASS` -- {item.get('reason')}")
            lines.append("")

        # Skipped expensive groups
        lines.append("### Skipped Expensive Validations")
        if not self.skipped_expensive_groups:
            lines.append("*No expensive validations skipped (full validation active).*")
        else:
            for group_name, reason in sorted(
                self.skipped_expensive_groups.items()
            ):
                lines.append(f"- **{group_name}**: `SKIPPED` -- {reason}")
        lines.append("")

        if self.not_required_tests:
            lines.append("### Tests Not Required (Zero Impact from Changes)")
            lines.append(f"*{len(self.not_required_tests)} test suites skipped because no direct or transitive dependencies changed.*")
            lines.append("")

        return "\n".join(lines)


def plan_affected_validation(
    mapping_config: Dict[str, Any],
    changed_files: List[str],
    base_sha: str,
    head_sha: str,
    event_name: str,
    full_validation: bool = False,
    target_group: Optional[str] = None,
    manual_modes: Optional[Dict[str, bool]] = None,
    exact_test_selector: Optional[str] = None,
    base_sha_method: str = "unknown",
) -> ValidationPlan:
    """Compute the affected validation plan from changed files and mapping rules."""
    manual_modes = manual_modes or {}
    no_impact_patterns: List[str] = mapping_config.get("no_impact_patterns", [])
    components: Dict[str, Any] = mapping_config.get("components", {})
    val_groups_config: Dict[str, Any] = mapping_config.get(
        "validation_groups", {}
    )
    expensive_items: List[Dict[str, str]] = mapping_config.get(
        "expensive_groups_for_summary", []
    )

    no_impact_files: List[str] = []
    file_to_components: Dict[str, List[str]] = collections.defaultdict(list)
    unmapped_files: List[str] = []

    manual_validation_requirements: List[Dict[str, Any]] = []
    manual_input_files: Set[str] = set()
    for requirement in mapping_config.get("manual_validation_requirements", {}).values():
        affected_files = sorted(set(changed_files).intersection(requirement["paths"]))
        if affected_files:
            manual_validation_requirements.append({
                "job": requirement["job"],
                "target_validation_group": requirement["target_validation_group"],
                "affected_files": affected_files,
                "executionStatus": "NOT_RUN",
            })
            manual_input_files.update(affected_files)

    # Batch each pattern's matches, then reconstruct the original file order.
    component_matches = {
        comp_name: _matching_paths(changed_files, comp_info.get("patterns", []))
        for comp_name, comp_info in components.items()
    }
    no_impact_matches = _matching_paths(changed_files, no_impact_patterns)

    # Map every changed file
    for file_path in changed_files:
        matched_components: List[str] = []
        for comp_name, comp_info in components.items():
            if file_path in component_matches[comp_name]:
                matched_components.append(comp_name)
                file_to_components[file_path].append(comp_name)

        is_no_impact = file_path in no_impact_matches
        if is_no_impact and not matched_components and file_path not in manual_input_files:
            no_impact_files.append(file_path)

        if not is_no_impact and not matched_components and file_path not in manual_input_files:
            unmapped_files.append(file_path)

    # UNMAPPED FILES GUARD: Fail immediately if unknown files exist.
    # NEVER auto-run full validation as fallback.
    if unmapped_files:
        raise UnmappedPathsError(unmapped_files)

    explicit_overrides: List[str] = []
    selected_groups: Dict[str, List[str]] = collections.defaultdict(list)
    affected_components: Dict[str, List[str]] = collections.defaultdict(list)

    if manual_modes.get("runtime_bundle_only"):
        if full_validation or exact_test_selector or (target_group and target_group != "runtimecore_bundle"):
            raise RoutingError("runtime_bundle_only cannot be combined with full validation, exact tests or another target")
        if any(enabled for name, enabled in manual_modes.items() if name != "runtime_bundle_only"):
            raise RoutingError("runtime_bundle_only cannot be combined with another manual validation mode")

    # EXACT TEST SELECTOR GUARD & ROUTING
    if target_group == "phase2_app_with_motion" and not exact_test_selector:
        raise RoutingError("phase2_app_with_motion requires explicit exact-test-selector coverage")
    if exact_test_selector:
        exact_test_selector = exact_test_selector.strip()
        selectors = list(dict.fromkeys(part.strip() for part in exact_test_selector.split(",")))
        if any(not re.fullmatch(r"[A-Za-z0-9_]+/[A-Za-z0-9_]+(/[A-Za-z0-9_]+(?:\((?:[A-Za-z0-9_]+:)*\))?)?", part) for part in selectors):
            raise RoutingError(
                f"Invalid exact-test-selector format: '{exact_test_selector}'. "
                "Expected comma-separated <Bundle>/<Suite>[/<Method>] paths, with optional Swift Testing () or parameter-label signatures; argument values are not accepted."
            )
        if full_validation:
            raise RoutingError("Contradictory options: --exact-test-selector cannot be combined with --full-validation")

        ui_selectors = [part for part in selectors if part.startswith("AI_HLYUITests/")]
        unit_selectors = [part for part in selectors if part.startswith("AI_HLYTests/")]
        is_ui = bool(ui_selectors)
        is_unit = bool(unit_selectors)
        if len(ui_selectors) + len(unit_selectors) != len(selectors):
            raise RoutingError(
                f"Unrecognized test bundle in selector: '{exact_test_selector}'. "
                "Must start with 'AI_HLYTests/' or 'AI_HLYUITests/'."
            )

        # These workflow modes gate execution after planning. Accepting an exact
        # selector they suppress can produce a green run with zero requested cases.
        for mode, skips_requested_cases in (
            ("fast_validation_only", is_ui),
            ("simulator_e2e_only", is_unit),
            ("nativescript_poc_only", True),
        ):
            if manual_modes.get(mode) and skips_requested_cases:
                raise RoutingError(
                    f"Contradictory options: {mode}=true skips requested exact-test-selector cases. "
                    f"Disable {mode} to execute every selected case."
                )

        exact_test_selector = ",".join(selectors)
        explicit_overrides.append(f"exact_test_selector={exact_test_selector}")
        selected_groups.clear()

        step_outputs: Dict[str, Any] = {
            "run_full_validation": False,
            "run_phase1": False,
            "run_ci_router": False,
            "run_scripting_reference": False,
            "run_scripting_compiler": False,
            "run_platform_contracts": False,
            "run_nativescript_dependencies": False,
            "run_nativescript_runtime": False,
            "run_runtimecore_bundle": False,
            "run_runtimecore_host": False,
            "run_device_build": False,
            "run_ipa_packaging": False,
            "run_simulator_job": True,
            "run_simulator_unit": is_unit,
            "simulator_unit_filter": ",".join(unit_selectors),
            "run_simulator_scripting_acceptance": False,
            "run_simulator_targeted_ui": is_ui,
            "simulator_ui_filter": ",".join(ui_selectors),
            "stage_scriptui_fixtures": any(part.split("/")[1].startswith(
                ("HanlinExpo", "Expo", "HanlinScriptUI", "ScriptUI")) for part in selectors),
            "run_simulator_shell_acceptance": False,
            "run_simulator_mcp_acceptance": False,
            "run_simulator_smoke_launch": False,
            "run_simulator_nativescript_poc": False,
            "run_runtime_tooling_full_acceptance": False,
            "exact_test_selector": exact_test_selector,
            "base_sha": base_sha,
            "head_sha": head_sha,
            "changed_files_count": len(changed_files),
        }

        if is_ui:
            selected_groups["simulator_targeted_ui"].append(f"exact selector: {exact_test_selector}")
            if "HanlinNativeScriptProductionE2ETests" in exact_test_selector:
                selected_groups["nativescript_runtime"].append("required for NativeScript UI tests")
                selected_groups["nativescript_dependencies"].append("required for NativeScript UI tests")
                step_outputs["run_nativescript_dependencies"] = True
                step_outputs["run_nativescript_runtime"] = True
                step_outputs["run_phase1"] = True
        if is_unit:
            selected_groups["app_unit_tests"].append(f"exact selector: {exact_test_selector}")

        # Exact test selection narrows execution, not its bundled implementation inputs.
        # A changed Host archive must be rebuilt before those app tests consume it.
        if any("runtimecore_host" in matches for matches in file_to_components.values()):
            step_outputs["run_runtimecore_host"] = True
            selected_groups["runtimecore_host"].append("changed original Host/resource inputs required by the selected app tests")

        step_outputs["selected_groups"] = ",".join(sorted(selected_groups.keys()))

        sim_config = "Release" if "HanlinNativeScriptProductionE2ETests" in exact_test_selector else "Debug"
        step_outputs["simulator_configuration"] = sim_config
        step_outputs["simulator_build_for_testing_args"] = " ".join(f"-only-testing:{part}" for part in selectors)

        skipped_expensive: Dict[str, str] = {
            item["name"]: f"suppressed by exact_test_selector '{exact_test_selector}'"
            for item in expensive_items
        }

        all_known_suites = set()
        for comp in components.values():
            all_known_suites.update(comp.get("unit_suites", []))
            all_known_suites.update(comp.get("ui_suites", []))
        not_required_tests = sorted(suite for suite in all_known_suites
            if not any(part == suite or part.startswith(suite + "/") for part in selectors))

        est_mins = 15 if is_ui else 8
        cost_estimates = {
            "estimated_duration_minutes": est_mins,
            "estimated_duration_human": f"~{est_mins} min",
            "estimated_saved_minutes": max(0, 180 - est_mins),
            "estimated_saved_human": f"~{180 - est_mins} min saved vs full run (~180 min)",
            "baseline_full_run_minutes": 180,
        }
        decisions_rationale = {
            "exact_test_selector": f"Explicit selector '{exact_test_selector}' targeted. All unrelated validation suppressed.",
            "simulator_job": "Required to execute test on iOS simulator",
            "device_build": "Suppressed (not needed for simulator test)",
            "ipa_packaging": "Suppressed (not needed for simulator test)",
        }

        return ValidationPlan(
            base_sha=base_sha,
            head_sha=head_sha,
            event_name=event_name,
            changed_files=changed_files,
            no_impact_files=no_impact_files,
            affected_components={},
            selected_groups=dict(selected_groups),
            skipped_expensive_groups=skipped_expensive,
            step_outputs=step_outputs,
            is_full_validation=False,
            explicit_overrides=explicit_overrides,
            base_sha_method=base_sha_method,
            not_required_tests=not_required_tests,
            decisions_rationale=decisions_rationale,
            cost_estimates=cost_estimates,
            manual_validation_requirements=manual_validation_requirements,
        )

    # If full_validation is explicitly requested:
    if full_validation:
        explicit_overrides.append("full_validation=true")
        for g_name, g_info in val_groups_config.items():
            selected_groups[g_name].append(
                "explicit operator request: full_validation=true"
            )
        for c_name in components:
            affected_components[c_name].append("full_validation active")

    # If manual modes were provided via workflow_dispatch:
    if manual_modes.get("runtime_bundle_only"):
        explicit_overrides.append("runtime_bundle_only=true")
        selected_groups["runtimecore_bundle"].append(
            "operator override: runtime_bundle_only=true"
        )

    if manual_modes.get("phase1_validation_only"):
        explicit_overrides.append("phase1_validation_only=true")
        for p1_group in [
            "ci_router",
            "scripting_reference",
            "scripting_compiler",
            "platform_contracts",
            "nativescript_runtime",
        ]:
            selected_groups[p1_group].append(
                "operator override: phase1_validation_only=true"
            )

    if manual_modes.get("fast_validation_only"):
        explicit_overrides.append("fast_validation_only=true")
        selected_groups["app_unit_tests"].append(
            "operator override: fast_validation_only=true"
        )
        selected_groups["simulator_smoke_launch"].append(
            "operator override: fast_validation_only=true"
        )

    if manual_modes.get("nativescript_poc_only"):
        explicit_overrides.append("nativescript_poc_only=true")
        selected_groups["nativescript_dependencies"].append(
            "operator override: nativescript_poc_only=true"
        )
        selected_groups["simulator_nativescript_poc"].append(
            "operator override: nativescript_poc_only=true"
        )

    if manual_modes.get("simulator_e2e_only"):
        explicit_overrides.append("simulator_e2e_only=true")
        selected_groups["simulator_targeted_ui"].append(
            "operator override: simulator_e2e_only=true"
        )

    target_component_unit_suites: Set[str] = set()
    target_component_ui_suites: Set[str] = set()
    if target_group and target_group.strip():
        tgt = target_group.strip()
        if tgt in val_groups_config:
            explicit_overrides.append(f"target_validation_group={tgt}")
            selected_groups[tgt].append(
                f"explicit operator override: target_validation_group={tgt}"
            )
        elif tgt in components:
            comp_info = components[tgt]
            c_groups = comp_info.get("direct_validation_groups", [])
            explicit_overrides.append(f"target_validation_group={tgt}")
            for g in c_groups:
                if g in val_groups_config:
                    selected_groups[g].append(
                        f"explicit operator override for component '{tgt}': target_validation_group={tgt}"
                    )
            for s in comp_info.get("unit_suites", []):
                target_component_unit_suites.add(s)
            for s in comp_info.get("ui_suites", []):
                target_component_ui_suites.add(s)
        else:
            valid_targets = ", ".join(sorted(set(list(val_groups_config.keys()) + list(components.keys()))))
            raise RoutingError(
                f"Unknown target validation group or component '{tgt}'. Valid targets: {valid_targets}"
            )

    # Perform normal dependency-aware routing from changed files
    # 1. Identify directly affected components
    for file_path, comps in file_to_components.items():
        for comp_name in comps:
            affected_components[comp_name].append(
                f"directly modified: {file_path}"
            )

    # 2. Expand transitive consumers
    queue = list(affected_components.keys())
    visited = set(queue)
    while queue:
        curr = queue.pop(0)
        curr_consumers = components.get(curr, {}).get("consumers", [])
        for consumer in curr_consumers:
            if consumer in components:
                affected_components[consumer].append(f"consumes {curr}")
                if consumer not in visited:
                    visited.add(consumer)
                    queue.append(consumer)
            elif consumer in val_groups_config:
                selected_groups[consumer].append(f"consumes component '{curr}'")

    # 3. Map affected components to direct validation groups
    for comp_name, reasons in affected_components.items():
        if comp_name not in components:
            continue
        c_groups = components[comp_name].get("direct_validation_groups", [])
        for g in c_groups:
            if g in val_groups_config:
                selected_groups[g].append(
                    f"component '{comp_name}' was affected ({reasons[0]})"
                )

    # 3b. Resolve component-level prerequisites
    for comp_name in list(affected_components.keys()):
        c_prereqs = components.get(comp_name, {}).get("prerequisites", [])
        for p in c_prereqs:
            if p in val_groups_config and p not in selected_groups:
                selected_groups[p].append(f"prerequisite for component '{comp_name}'")

    # If an explicit target group or component was specified, suppress heavy groups not part of the target
    if target_group and target_group.strip():
        tgt = target_group.strip()
        if tgt in components:
            comp_info = components[tgt]
            c_direct = set(comp_info.get("direct_validation_groups", []))
            # Keep only the component's direct validation groups
            selected_groups = collections.defaultdict(
                list,
                {g: reasons for g, reasons in selected_groups.items() if g in c_direct},
            )
        else:
            if tgt != "runtime_tooling_full_acceptance":
                selected_groups.pop("runtime_tooling_full_acceptance", None)
            if tgt not in ("device_build", "ipa_packaging"):
                selected_groups.pop("device_build", None)
                selected_groups.pop("ipa_packaging", None)

    # The bundle-only mode is exclusive: source consumers are reported above,
    # but app/IPA/SDK jobs must not run before the new native artifact exists.
    if manual_modes.get("runtime_bundle_only"):
        selected_groups = collections.defaultdict(list, {
            "runtimecore_bundle": ["operator override: runtime_bundle_only=true"]
        })

    # 4. Resolve prerequisites of selected validation groups
    prereq_queue = list(selected_groups.keys())
    while prereq_queue:
        curr_g = prereq_queue.pop(0)
        prereqs = val_groups_config.get(curr_g, {}).get("prerequisites", [])
        for p in prereqs:
            if p not in selected_groups:
                selected_groups[p].append(f"prerequisite for '{curr_g}'")
                prereq_queue.append(p)

    # Apply operator overrides that suppress specific validation stages
    if target_group == "app_unit_tests" and not full_validation:
        selected_groups.pop("simulator_targeted_ui", None)
        selected_groups.pop("simulator_scripting_acceptance", None)
    elif target_group == "simulator_targeted_ui" and not full_validation:
        selected_groups.pop("app_unit_tests", None)
        selected_groups.pop("simulator_scripting_acceptance", None)

    if manual_modes.get("simulator_e2e_only") and not full_validation:
        if target_group not in ("device_build", "ipa_packaging"):
            selected_groups.pop("device_build", None)
            selected_groups.pop("ipa_packaging", None)
        if target_group != "app_unit_tests":
            selected_groups.pop("app_unit_tests", None)
        if target_group != "simulator_scripting_acceptance":
            selected_groups.pop("simulator_scripting_acceptance", None)

    # Derive targeted UI suites
    affected_ui_suites: Set[str] = set()
    if target_component_ui_suites:
        affected_ui_suites.update(target_component_ui_suites)
    elif not target_group:
        for comp_name in affected_components:
            comp_info = components.get(comp_name, {})
            for suite in comp_info.get("ui_suites", []):
                affected_ui_suites.add(suite)

    if full_validation:
        for comp_info in components.values():
            for suite in comp_info.get("ui_suites", []):
                affected_ui_suites.add(suite)
    elif target_group == "simulator_targeted_ui" and not affected_ui_suites:
        for comp_info in components.values():
            for suite in comp_info.get("ui_suites", []):
                affected_ui_suites.add(suite)
    elif manual_modes.get("simulator_e2e_only") and not affected_ui_suites and not file_to_components:
        for comp_info in components.values():
            for suite in comp_info.get("ui_suites", []):
                affected_ui_suites.add(suite)

    is_collector_active = "runtime_tooling_full_acceptance" in selected_groups
    if is_collector_active:
        affected_ui_suites = {
            s for s in affected_ui_suites
            if not (s in COLLECTOR_UI_SUITES or any(c.startswith(s + "/") for c in COLLECTOR_UI_SUITES))
        }
        if not affected_ui_suites and not full_validation:
            selected_groups.pop("simulator_targeted_ui", None)

    if "simulator_targeted_ui" in selected_groups and not full_validation:
        if not affected_ui_suites:
            raise RoutingError(
                "Targeted UI validation ('simulator_targeted_ui') was selected, "
                "but no specific UI test suite mapping was found for the affected components: "
                f"{sorted(affected_components.keys())}. "
                "Define 'ui_suites' for the affected component in Scripts/CI/affected-validation-map.json "
                "or run with explicit full_validation."
            )

    # If a parent suite is selected (e.g. AI_HLYUITests/HanlinRuntimeInstallationUITests),
    # prune child method-level selectors (e.g. .../testMethod) to prevent xcodebuild from running them twice.
    pruned_ui_suites: Set[str] = set()
    for suite in affected_ui_suites:
        if any(other != suite and suite.startswith(other + "/") for other in affected_ui_suites):
            continue
        pruned_ui_suites.add(suite)
    affected_ui_suites = pruned_ui_suites

    simulator_ui_filter_value = ",".join(sorted(affected_ui_suites))
    requires_scriptui_fixtures = (
        full_validation
        or ("AI_HLYUITests/HanlinScriptUIProductionE2ETests" in affected_ui_suites)
        or ("HanlinScriptUIProductionE2ETests" in simulator_ui_filter_value)
        or ("AI_HLYUITests/HanlinExpoProductionE2ETests" in affected_ui_suites)
        or ("HanlinExpoProductionE2ETests" in simulator_ui_filter_value)
        or ("HanlinUIPerformanceUITests" in simulator_ui_filter_value)
    )

    # Derive targeted unit suites
    affected_unit_suites: Set[str] = set()
    if target_component_unit_suites:
        affected_unit_suites.update(target_component_unit_suites)
    elif not full_validation:
        for comp_name in affected_components:
            comp_info = components.get(comp_name, {})
            for suite in comp_info.get("unit_suites", []):
                affected_unit_suites.add(suite)
    else:
        affected_unit_suites = {"AI_HLYTests"}

    if (target_group == "app_unit_tests" or manual_modes.get("fast_validation_only")) and not affected_unit_suites and not full_validation:
        for comp_info in components.values():
            for suite in comp_info.get("unit_suites", []):
                affected_unit_suites.add(suite)

    # HanlinUIPerformanceUITests emits Flows 1, 2, 3, 11-16.
    # Flows 4-10 are emitted by HanlinRuntimePerformanceTests (unit test).
    # Benchmark analysis in CI enforces that all 16 flows are present when any benchmark runs.
    # If HanlinUIPerformanceUITests is selected, we MUST also run HanlinRuntimePerformanceTests.
    if not full_validation and (
        any("HanlinUIPerformanceUITests" in s for s in affected_ui_suites)
        or "HanlinUIPerformanceUITests" in simulator_ui_filter_value
    ):
        affected_unit_suites.add("AI_HLYTests/HanlinRuntimePerformanceTests")
        selected_groups["app_unit_tests"].append(
            "HanlinUIPerformanceUITests requires HanlinRuntimePerformanceTests flows 4-10"
        )

    if is_collector_active and not full_validation:
        affected_unit_suites = {
            s for s in affected_unit_suites
            if not any(s == c or s.startswith(c + "/") or c.startswith(s + "/") for c in COLLECTOR_UNIT_SUITES)
        }
        if not affected_unit_suites:
            selected_groups.pop("app_unit_tests", None)

    if "app_unit_tests" in selected_groups and not full_validation:
        if not affected_unit_suites:
            raise RoutingError(
                "Targeted unit test validation ('app_unit_tests') was selected, "
                "but no specific unit test suite mapping was found for the affected components: "
                f"{sorted(affected_components.keys())}. "
                "Define 'unit_suites' for the affected component in Scripts/CI/affected-validation-map.json "
                "or run with explicit full_validation."
            )

    # If a parent suite is selected (e.g. AI_HLYTests), prune child selectors
    pruned_unit_suites: Set[str] = set()
    for suite in affected_unit_suites:
        if any(other != suite and suite.startswith(other + "/") for other in affected_unit_suites):
            continue
        pruned_unit_suites.add(suite)
    affected_unit_suites = pruned_unit_suites

    NODE_DEPENDENT_UNIT_SUITES = {
        "AI_HLYTests/HanlinScriptPackageProductionE2ETests",
        "AI_HLYTests/HanlinScriptingProductionCompilerAcceptanceTests",
        "AI_HLYTests/HanlinScriptPackagePhysicalIPadRegressionTests",
        "AI_HLYTests/HanlinTrustedWorkerRouteTests",
        "AI_HLYTests/HanlinRuntimePerformanceTests",
    }
    if any(
        s == "AI_HLYTests"
        or s in NODE_DEPENDENT_UNIT_SUITES
        or any(s.startswith(nd + "/") or nd.startswith(s + "/") for nd in NODE_DEPENDENT_UNIT_SUITES)
        for s in affected_unit_suites
    ):
        if "runtimecore_host" not in selected_groups:
            selected_groups["runtimecore_host"].append(
                "selected unit suite requires Node runtime host"
            )

    if full_validation:
        simulator_unit_filter_value = "AI_HLYTests"
    elif affected_unit_suites:
        simulator_unit_filter_value = ",".join(sorted(affected_unit_suites))
    else:
        simulator_unit_filter_value = ""

    # 5. Formulate step outputs
    step_outputs: Dict[str, Any] = {
        "run_full_validation": full_validation,
        "run_phase1": False,
        "run_ci_router": False,
        "run_scripting_reference": False,
        "run_scripting_compiler": False,
        "run_platform_contracts": False,
        "run_nativescript_dependencies": False,
        "run_nativescript_runtime": False,
        "run_runtimecore_bundle": False,
        "run_runtimecore_host": False,
        "run_device_build": False,
        "run_ipa_packaging": False,
        "run_simulator_job": False,
        "run_simulator_unit": False,
        "simulator_unit_filter": simulator_unit_filter_value,
        "run_simulator_scripting_acceptance": False,
        "run_simulator_targeted_ui": False,
        "simulator_ui_filter": simulator_ui_filter_value,
        "stage_scriptui_fixtures": bool(requires_scriptui_fixtures),
        "run_simulator_shell_acceptance": False,
        "run_simulator_mcp_acceptance": False,
        "run_simulator_smoke_launch": False,
        "run_simulator_nativescript_poc": False,
        "run_runtime_tooling_full_acceptance": False,
        "selected_groups": ",".join(sorted(selected_groups.keys())),
        "base_sha": base_sha,
        "head_sha": head_sha,
        "changed_files_count": len(changed_files),
    }

    # Apply workflow outputs from selected groups
    for g_name in selected_groups:
        g_info = val_groups_config.get(g_name, {})
        g_outputs = g_info.get("workflow_outputs", {})
        for out_k, out_v in g_outputs.items():
            if out_k in ("simulator_unit_filter", "simulator_ui_filter"):
                if full_validation or target_group != g_name:
                    continue
            step_outputs[out_k] = out_v

    # Enforce simulator_e2e_only strict suppression on step outputs
    if manual_modes.get("simulator_e2e_only") and not full_validation:
        if target_group not in ("device_build", "ipa_packaging"):
            step_outputs["run_device_build"] = False
            step_outputs["run_ipa_packaging"] = False
        if target_group not in ("app_unit_tests", "unified_host_services"):
            step_outputs["run_simulator_unit"] = False
        if target_group != "simulator_scripting_acceptance":
            step_outputs["run_simulator_scripting_acceptance"] = False
        if target_group and target_group not in ("simulator_targeted_ui", "performance_benchmarks"):
            step_outputs["run_simulator_targeted_ui"] = False

    # Ensure composite job flags are set correctly
    if any(
        step_outputs.get(k)
        for k in [
            "run_ci_router",
            "run_scripting_reference",
            "run_scripting_compiler",
            "run_platform_contracts",
            "run_nativescript_runtime",
        ]
    ):
        step_outputs["run_phase1"] = True

    if any(
        step_outputs.get(k)
        for k in [
            "run_simulator_unit",
            "run_simulator_scripting_acceptance",
            "run_simulator_targeted_ui",
            "run_simulator_shell_acceptance",
            "run_simulator_mcp_acceptance",
            "run_simulator_smoke_launch",
            "run_simulator_nativescript_poc",
            "run_runtime_tooling_full_acceptance",
        ]
    ):
        step_outputs["run_simulator_job"] = True

    # 6. Determine simulator configuration (Debug vs Release)
    # Routine targeted functional UI acceptance and unit tests use Debug.
    # Release is used when full validation is enabled, or when the affected
    # components/groups specifically require linker/runtime/native/production validation.
    release_triggers = {
        "nativescript_runtime",
        "nativescript_dependencies",
        "nativescript_fixtures",
        "nativescript_ui_test_files",
        "simulator_nativescript_poc",
        "runtimecore_bundle",
        "runtime_tools",
        "project_packaging",
        "python_runtime",
        "node_runtime",
        "ios_system",
        "simulator_shell_acceptance",
        "simulator_mcp_acceptance",
        "runtime_tooling_full_acceptance",
        "device_build",
        "ipa_packaging",
    }
    if full_validation:
        simulator_configuration = "Release"
    elif any(g in selected_groups for g in release_triggers):
        simulator_configuration = "Release"
    elif any(c in affected_components for c in release_triggers):
        simulator_configuration = "Release"
    else:
        simulator_configuration = "Debug"

    # 7. Formulate scoped build-for-testing arguments
    build_for_testing_args: List[str] = []
    if full_validation:
        build_for_testing_args = ["-only-testing:AI_HLYTests", "-only-testing:AI_HLYUITests"]
    else:
        if step_outputs.get("run_simulator_unit"):
            unit_filter = step_outputs.get("simulator_unit_filter", "")
            for u in unit_filter.split(","):
                u = u.strip()
                if u:
                    build_for_testing_args.append(f"-only-testing:{u}")
        if step_outputs.get("run_simulator_scripting_acceptance"):
            build_for_testing_args.append("-only-testing:AI_HLYTests/HanlinScriptingAcceptanceTests")
        if step_outputs.get("run_simulator_targeted_ui"):
            ui_filter = step_outputs.get("simulator_ui_filter", "")
            for s in ui_filter.split(","):
                s = s.strip()
                if s:
                    build_for_testing_args.append(f"-only-testing:{s}")
        if step_outputs.get("run_runtime_tooling_full_acceptance"):
            for suite in sorted(COLLECTOR_UNIT_SUITES):
                build_for_testing_args.append(f"-only-testing:{suite}")
            for suite in sorted(COLLECTOR_BUILD_UI_SUITES):
                build_for_testing_args.append(f"-only-testing:{suite}")

    seen_args = set()
    deduped_args = []
    for arg in build_for_testing_args:
        if arg not in seen_args:
            seen_args.add(arg)
            deduped_args.append(arg)

    simulator_build_for_testing_args_value = " ".join(deduped_args)

    step_outputs["simulator_configuration"] = simulator_configuration
    step_outputs["simulator_build_for_testing_args"] = simulator_build_for_testing_args_value

    # 8. Determine skipped expensive groups for clear reporting
    skipped_expensive: Dict[str, str] = {}
    for item in expensive_items:
        exp_name = item["name"]
        exp_group = item["validation_group"]
        if exp_group not in selected_groups:
            if manual_modes.get("simulator_e2e_only") and exp_group in (
                "device_build",
                "ipa_packaging",
                "app_unit_tests",
                "simulator_scripting_acceptance",
            ):
                skipped_expensive[exp_name] = "suppressed by simulator_e2e_only operator override"
            else:
                skipped_expensive[exp_name] = "not affected by changed files"

    # 9. Compute cost estimates, not-required tests, decisions rationale
    all_known_suites = set()
    for comp in components.values():
        all_known_suites.update(comp.get("unit_suites", []))
        all_known_suites.update(comp.get("ui_suites", []))

    selected_tests_set = set()
    unit_filter = step_outputs.get("simulator_unit_filter", "")
    if unit_filter:
        selected_tests_set.update(u.strip() for u in unit_filter.split(",") if u.strip())
    ui_filter = step_outputs.get("simulator_ui_filter", "")
    if ui_filter:
        selected_tests_set.update(u.strip() for u in ui_filter.split(",") if u.strip())
    if step_outputs.get("run_simulator_scripting_acceptance"):
        selected_tests_set.add("AI_HLYTests/HanlinScriptingAcceptanceTests")

    not_required_tests = sorted(all_known_suites - selected_tests_set)

    # Cost estimates
    total_est_mins = 3
    if step_outputs.get("run_phase1"):
        total_est_mins += 5
    if step_outputs.get("run_simulator_job"):
        total_est_mins += 5
        if full_validation or step_outputs.get("run_runtime_tooling_full_acceptance"):
            total_est_mins += 105
        else:
            if step_outputs.get("run_simulator_targeted_ui"):
                total_est_mins += 15
            if step_outputs.get("run_simulator_unit"):
                total_est_mins += 8
            if step_outputs.get("run_simulator_scripting_acceptance"):
                total_est_mins += 8
    if step_outputs.get("run_device_build"):
        total_est_mins += 20
    if step_outputs.get("run_ipa_packaging"):
        total_est_mins += 15

    total_est_mins = min(180, max(3, total_est_mins))
    saved_mins = max(0, 180 - total_est_mins)

    cost_estimates = {
        "estimated_duration_minutes": total_est_mins,
        "estimated_duration_human": f"~{total_est_mins} min",
        "estimated_saved_minutes": saved_mins,
        "estimated_saved_human": f"~{saved_mins} min saved vs full run (~180 min)",
        "baseline_full_run_minutes": 180,
    }

    decisions_rationale = {}
    for g, reasons in selected_groups.items():
        decisions_rationale[f"group:{g}"] = f"Selected because: {'; '.join(reasons)}"
    for g, reason in skipped_expensive.items():
        decisions_rationale[f"skipped:{g}"] = f"Skipped because: {reason}"
    if not step_outputs.get("run_device_build"):
        decisions_rationale["device_build"] = "Skipped: Device build not in consumer tree for affected components"
    if not step_outputs.get("run_ipa_packaging"):
        decisions_rationale["ipa_packaging"] = "Skipped: IPA packaging not required for simulator or focused verification"

    return ValidationPlan(
        base_sha=base_sha,
        head_sha=head_sha,
        event_name=event_name,
        changed_files=changed_files,
        no_impact_files=no_impact_files,
        affected_components=dict(affected_components),
        selected_groups=dict(selected_groups),
        skipped_expensive_groups=skipped_expensive,
        step_outputs=step_outputs,
        is_full_validation=full_validation,
        explicit_overrides=explicit_overrides,
        base_sha_method=base_sha_method,
        not_required_tests=not_required_tests,
        decisions_rationale=decisions_rationale,
        cost_estimates=cost_estimates,
        manual_validation_requirements=manual_validation_requirements,
    )


class TestDependencyLedger:
    """Dependency-aware per-test ledger computing authentic evidence reuse eligibility."""

    GLOBAL_SHARED_DEPENDENCIES = [
        "Package.resolved",
        "**/Package.resolved",
        "package-lock.json",
        "**/package-lock.json",
        "AI_HLY.xcodeproj/**",
        "AI-HLY-Info.plist",
        "AI_HLY/AI_HLY.entitlements",
        "Config.xcconfig*",
    ]

    TEST_DEPENDENCY_PATTERNS: Dict[str, List[str]] = {
        "HanlinNativeScriptProductionE2ETests": [
            "DemoMiniApps/hanlin-script-parity/**",
            "DemoMiniApps/hanlin-script-parity.hanlinNativeScript",
            "Packages/HanlinNativeScriptRuntime/**",
            "AI_HLY/Downstream/NativeScript/**",
            "AI_HLY/Downstream/HostServices/**",
            "AI_HLYUITests/HanlinNativeScriptProductionE2ETests.swift",
        ],
        "HanlinScriptUIProductionE2ETests": [
            "AI_HLY/Downstream/ScriptUI/**",
            "Packages/HanlinScriptCompiler/**",
            "AI_HLYUITests/HanlinScriptUIProductionE2ETests.swift",
        ],
        "HanlinExpoProductionE2ETests": [
            "AI_HLY/Downstream/Expo/**",
            "AI_HLYUITests/HanlinExpoProductionE2ETests.swift",
        ],
        "HanlinSkillCenterUITests": [
            "AI_HLY/Downstream/Skills/**",
            "AI_HLYUITests/HanlinSkillCenterUITests.swift",
        ],
        "HanlinRuntimeInstallationUITests": [
            "AI_HLY/Downstream/RuntimeCore/Python/**",
            "AI_HLY/Downstream/RuntimeCore/Node/**",
            "AI_HLYUITests/HanlinRuntimeInstallationUITests.swift",
        ],
        "HanlinRuntimeCommandAcceptanceUITests": [
            "AI_HLY/Downstream/RuntimeCore/Shell/**",
            "AI_HLYUITests/HanlinRuntimeCommandAcceptanceUITests.swift",
        ],
        "AgentRuntimeConversationUITests": [
            "AI_HLY/Downstream/Agent/**",
            "AI_HLYUITests/AgentRuntimeConversationUITests.swift",
        ],
        "AgentSkillsEmbeddedResultsUITests": [
            "AI_HLY/Downstream/AgentSkills/**",
            "AI_HLYUITests/AgentSkillsEmbeddedResultsUITests.swift",
        ],
        "HanlinPrimaryNavigationSmokeUITests": [
            "AI_HLY/Downstream/**",
            "AI_HLYUITests/HanlinPrimaryNavigationSmokeUITests.swift",
        ],
        "HanlinUIPerformanceUITests": [
            "AI_HLY/Downstream/**",
            "AI_HLYUITests/HanlinUIPerformanceUITests.swift",
        ],
        "MasterScenarioSemanticAcceptanceTests": [
            "AI_HLYTests/MasterScenarioSemanticAcceptanceTests.swift",
            "AI_HLY/Downstream/HostServices/**",
            "AI_HLY/Downstream/RuntimeCore/**",
            "Packages/IOSSystemLite/**",
        ],
        "SkillStoreAndImportTests": [
            "AI_HLY/Downstream/Skills/**",
            "AI_HLYTests/SkillStoreAndImportTests.swift",
        ],
        "RuntimeToolContractTests": [
            "AI_HLY/Downstream/RuntimeCore/Tools/**",
            "AI_HLYTests/RuntimeToolContractTests.swift",
        ],
        "HanlinUnifiedHostServicesAgentAcceptanceTests": [
            "AI_HLY/Downstream/HostServices/**",
            "AI_HLYTests/HanlinUnifiedHostServicesAgentAcceptanceTests.swift",
        ],
        "HanlinUnifiedHostServicesE2ETests": [
            "AI_HLY/Downstream/HostServices/**",
            "AI_HLYTests/HanlinUnifiedHostServicesE2ETests.swift",
        ],
        "HanlinUnifiedHostServicesTests": [
            "AI_HLY/Downstream/HostServices/**",
            "AI_HLYTests/HanlinUnifiedHostServicesTests.swift",
        ],
        "ProductionProviderConformanceTests": [
            "AI_HLYTests/ProviderConformance/**",
            "AI_HLY/Downstream/HostServices/Capabilities/**",
            "AI_HLY/Downstream/RuntimeCore/Tools/**",
            "AI_HLY/Downstream/AgentSkills/**",
            "AI_HLY/NativeAgentExtensions/**",
            "AI_HLY/Services/ChatServices/**",
        ],
        "AgentRuntimeConversationAcceptanceTests": [
            "AI_HLY/Downstream/Agent/**",
            "AI_HLY/Downstream/HostServices/**",
            "AI_HLYTests/AgentRuntimeConversationAcceptanceTests.swift",
        ],
        "AgentSkillsExposureTests": [
            "AI_HLY/Downstream/Skills/**",
            "AI_HLY/Downstream/AgentSkills/**",
            "AI_HLYTests/AgentSkillsExposureTests.swift",
        ],
        "AppleLocalProvidersTests": [
            "AI_HLY/Downstream/RuntimeCore/AppleAI/**",
            "AI_HLYTests/AppleLocalProvidersTests.swift",
        ],
        "CanonicalAdapterTests": [
            "AI_HLY/Downstream/**",
            "AI_HLYTests/CanonicalAdapterTests.swift",
        ],
        "CanonicalMiniAppIntegrationTests": [
            "AI_HLY/Downstream/MiniApps/**",
            "AI_HLY/Downstream/NativeScript/**",
            "Packages/HanlinNativeScriptRuntime/**",
            "AI_HLYTests/CanonicalMiniAppIntegrationTests.swift",
        ],
        "CanonicalShadowCoordinatorTests": [
            "AI_HLY/Downstream/**",
            "AI_HLYTests/CanonicalShadowCoordinatorTests.swift",
        ],
        "CanonicalToolAuthorityTests": [
            "AI_HLY/Downstream/RuntimeCore/Tools/**",
            "AI_HLYTests/CanonicalToolAuthorityTests.swift",
        ],
        "ChatCanonicalPresentationSurvivalTests": [
            "AI_HLY/Downstream/ChatPresentation/**",
            "AI_HLYTests/ChatCanonicalPresentationSurvivalTests.swift",
        ],
        "EmbeddedResultResolverTests": [
            "AI_HLY/Downstream/MiniApps/**",
            "AI_HLYTests/EmbeddedResultResolverTests.swift",
        ],
        "FoundationJSONShadowAdapterTests": [
            "AI_HLY/Downstream/**",
            "AI_HLYTests/FoundationJSONShadowAdapterTests.swift",
        ],
        "HanlinRuntimePerformanceTests": [
            "AI_HLY/Downstream/RuntimeCore/**",
            "AI_HLYTests/HanlinRuntimePerformanceTests.swift",
        ],
        "HanlinScriptingAssistantProviderAdapterTests": [
            "AI_HLY/Downstream/ScriptUI/**",
            "Packages/HanlinScriptCompiler/**",
            "AI_HLYTests/HanlinScriptingAssistantProviderAdapterTests.swift",
        ],
        "HanlinScriptingRuntimeTests": [
            "AI_HLY/Downstream/RuntimeCore/**",
            "Packages/HanlinScriptCompiler/**",
            "AI_HLYTests/HanlinScriptingRuntimeTests.swift",
        ],
        "LegacyToolMigrationTests": [
            "AI_HLY/Downstream/RuntimeCore/Tools/**",
            "AI_HLYTests/LegacyToolMigrationTests.swift",
        ],
        "ProductionSystemSkillsTests": [
            "AI_HLY/Downstream/Skills/**",
            "AI_HLYTests/ProductionSystemSkillsTests.swift",
        ],
        "RuntimePackageAcceptanceTests": [
            "AI_HLY/Downstream/RuntimeCore/Python/**",
            "AI_HLY/Downstream/RuntimeCore/Node/**",
            "AI_HLYTests/RuntimePackageAcceptanceTests.swift",
        ],
        "ScriptingCanonicalAuthorityTests": [
            "AI_HLY/Downstream/ScriptUI/**",
            "Packages/HanlinScriptCompiler/**",
            "AI_HLYTests/ScriptingCanonicalAuthorityTests.swift",
        ],
    }

    VALID_STATUSES = {
        "EXECUTED_PASS",
        "REUSED_VERIFIED_PASS",
        "FAILED",
        "NOT_RUN",
        "BLOCKED",
        "INVALIDATED",
    }

    def __init__(self, repo_root: pathlib.Path) -> None:
        self.repo_root = repo_root
        self.ledger_records: List[Dict[str, Any]] = []

    def evaluate_test_reuse(
        self,
        test_id: str,
        suite_or_name: str,
        origin_sha: str,
        target_sha: str,
        original_status: str = "Passed",
        origin_toolchain: Optional[str] = None,
        target_toolchain: Optional[str] = None,
        origin_fixture_hash: Optional[str] = None,
        target_fixture_hash: Optional[str] = None,
        origin_config: Optional[str] = None,
        target_config: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Evaluate if an authentic prior test execution can be reused at target_sha.

        Honors:
        - Exact ancestry check from origin_sha to target_sha across full commit range
        - Toolchain consistency (Xcode / Swift compiler version)
        - Fixture hash consistency
        - Build configuration consistency (Debug vs Release)
        - Global and test-specific dependency closures
        - Fail-closed on missing, corrupted, or non-passing records
        """
        norm_status = original_status.strip()
        if norm_status.lower() not in ("passed", "executed_pass", "reused_verified_pass"):
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Original execution status '{original_status}' was not passing.",
                "changed_dependencies": [],
            }

        # Toolchain check
        if origin_toolchain and target_toolchain and origin_toolchain.strip() != target_toolchain.strip():
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Toolchain version mismatch: '{origin_toolchain}' != '{target_toolchain}'.",
                "changed_dependencies": [],
            }

        # Fixture hash check
        if origin_fixture_hash and target_fixture_hash and origin_fixture_hash.strip() != target_fixture_hash.strip():
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Fixture fingerprint mismatch: '{origin_fixture_hash}' != '{target_fixture_hash}'.",
                "changed_dependencies": [],
            }

        # Build configuration check
        if origin_config and target_config and origin_config.strip() != target_config.strip():
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Build configuration mismatch: '{origin_config}' != '{target_config}'.",
                "changed_dependencies": [],
            }

        if not git_commit_exists(origin_sha, self.repo_root):
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Origin commit {origin_sha} cannot be verified in repository.",
                "changed_dependencies": [],
            }

        if not git_commit_exists(target_sha, self.repo_root):
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Target commit {target_sha} cannot be verified in repository.",
                "changed_dependencies": [],
            }

        if origin_sha == target_sha:
            return {
                "decision": "REUSE_VERIFIED",
                "status": "REUSED_VERIFIED_PASS",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": "Origin SHA matches target SHA exactly.",
                "changed_dependencies": [],
            }

        # Check reachability / ancestry
        try:
            is_ancestor = subprocess.run(
                ["git", "merge-base", "--is-ancestor", origin_sha, target_sha],
                cwd=self.repo_root,
                capture_output=True,
            ).returncode == 0
        except Exception:
            is_ancestor = False

        if not is_ancestor:
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Origin commit {origin_sha} is not an ancestor of target {target_sha}.",
                "changed_dependencies": [],
            }

        # Enumerate all changed files between origin and target
        diff_files = get_changed_files(self.repo_root, origin_sha, target_sha)

        # 1. Global shared dependencies
        global_hits = [
            f for f in diff_files
            if any(match_pattern(f, pat) for pat in self.GLOBAL_SHARED_DEPENDENCIES)
        ]
        if global_hits:
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Global shared dependency changed: {', '.join(global_hits[:3])}",
                "changed_dependencies": global_hits,
            }

        # 2. Test-specific patterns
        dep_patterns = list(self.TEST_DEPENDENCY_PATTERNS.get(suite_or_name, []))
        for key, patterns in self.TEST_DEPENDENCY_PATTERNS.items():
            if key in suite_or_name:
                dep_patterns.extend(patterns)

        # Fail closed on unknown suite or test
        if not dep_patterns:
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Suite or test '{suite_or_name}' has unknown dependency closure in TestDependencyLedger.",
                "changed_dependencies": [],
            }

        specific_hits = [
            f for f in diff_files
            if any(match_pattern(f, pat) for pat in dep_patterns)
        ]
        if specific_hits:
            return {
                "decision": "INVALIDATE",
                "status": "INVALIDATED",
                "test_id": test_id,
                "suite": suite_or_name,
                "reason": f"Test-specific dependency changed: {', '.join(specific_hits[:3])}",
                "changed_dependencies": specific_hits,
            }

        return {
            "decision": "REUSE_VERIFIED",
            "status": "REUSED_VERIFIED_PASS",
            "test_id": test_id,
            "suite": suite_or_name,
            "reason": f"Verified clean dependency closure across {len(diff_files)} changed files from {origin_sha[:10]} to {target_sha[:10]}.",
            "changed_dependencies": [],
        }

    def record_test_result(
        self,
        test_id: str,
        suite: str,
        commit_sha: str,
        run_id: str,
        status: str,
        toolchain_version: str,
        build_config: str,
        evidence_artifact: str = "",
        fixture_fingerprint: str = "",
    ) -> Dict[str, Any]:
        """Record an authentic test execution into the ledger."""
        if status not in self.VALID_STATUSES:
            raise ValueError(f"Invalid ledger status: '{status}'. Must be one of {sorted(self.VALID_STATUSES)}")
        record = {
            "test_id": test_id,
            "suite": suite,
            "commit_sha": commit_sha,
            "run_id": run_id,
            "status": status,
            "toolchain_version": toolchain_version,
            "build_configuration": build_config,
            "fixture_fingerprint": fixture_fingerprint,
            "evidence_artifact": evidence_artifact,
            "timestamp": iso_now() if "iso_now" in globals() else "",
        }
        self.ledger_records.append(record)
        return record

    def save_ledger(self, file_path: pathlib.Path) -> None:
        """Persist ledger records to a JSON file."""
        file_path.parent.mkdir(parents=True, exist_ok=True)
        with open(file_path, "w", encoding="utf-8") as f:
            json.dump({"schemaVersion": 1, "records": self.ledger_records}, f, indent=2)

    def load_ledger(self, file_path: pathlib.Path) -> List[Dict[str, Any]]:
        """Load ledger records from a JSON file."""
        if not file_path.exists():
            return []
        with open(file_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        records = data.get("records", [])
        self.ledger_records.extend(records)
        return records


def write_github_output(outputs: Dict[str, Any], output_path: str) -> None:
    """Write outputs to GitHub Actions output environment file."""
    with open(output_path, "a", encoding="utf-8") as f:
        for k, v in outputs.items():
            if isinstance(v, bool):
                str_val = "true" if v else "false"
            else:
                str_val = str(v)
            f.write(f"{k}={str_val}\n")


def write_step_summary(summary_md: str, summary_path: str) -> None:
    """Write markdown summary to GITHUB_STEP_SUMMARY."""
    with open(summary_path, "a", encoding="utf-8") as f:
        f.write(summary_md + "\n")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Plan affected CI validations based on git diff and dependency graph."
    )
    parser.add_argument(
        "--repository",
        default=".",
        help="Path to repository root (default: current directory)",
    )
    parser.add_argument(
        "--map",
        default="Scripts/CI/affected-validation-map.json",
        help="Path to affected-validation-map.json",
    )
    parser.add_argument(
        "--event-name",
        default=os.environ.get("GITHUB_EVENT_NAME", "workflow_dispatch"),
        help="GitHub event name (workflow_dispatch, push, pull_request)",
    )
    parser.add_argument(
        "--event-path",
        default=os.environ.get("GITHUB_EVENT_PATH"),
        help="Path to GitHub event JSON file",
    )
    parser.add_argument(
        "--base-sha",
        help="Explicit base commit SHA (or compare_base_sha input)",
    )
    parser.add_argument(
        "--head-sha",
        help="Explicit head commit SHA (defaults to HEAD)",
    )
    parser.add_argument(
        "--full-validation",
        action="store_true",
        default=False,
        help="Explicit operator request to run the complete validation suite across all components (DEFAULT: false)",
    )
    parser.add_argument(
        "--target-group",
        help="Explicitly run a targeted validation group (e.g. nativescript_runtime, simulator_targeted_ui)",
    )
    parser.add_argument(
        "--runtime-bundle-only",
        action="store_true",
        default=False,
    )
    parser.add_argument(
        "--phase1-validation-only",
        action="store_true",
        default=False,
    )
    parser.add_argument(
        "--fast-validation-only",
        action="store_true",
        default=False,
    )
    parser.add_argument(
        "--nativescript-poc-only",
        action="store_true",
        default=False,
    )
    parser.add_argument(
        "--simulator-e2e-only",
        action="store_true",
        default=False,
    )
    parser.add_argument(
        "--exact-test-selector",
        help="Comma-separated exact XCTest method or suite paths: Bundle/Suite[/Method]",
    )
    parser.add_argument(
        "--evaluate-reuse",
        help="Evaluate test reuse using TestDependencyLedger. Takes a JSON string or path to JSON file with query or list of queries.",
    )
    parser.add_argument(
        "--json-output",
        help="Path to write the resulting plan JSON",
    )
    parser.add_argument(
        "--github-output",
        default=os.environ.get("GITHUB_OUTPUT"),
        help="Path to GITHUB_OUTPUT file",
    )
    parser.add_argument(
        "--github-step-summary",
        default=os.environ.get("GITHUB_STEP_SUMMARY"),
        help="Path to GITHUB_STEP_SUMMARY file",
    )

    args = parser.parse_args()
    repo_root = pathlib.Path(args.repository).resolve()

    if args.evaluate_reuse:
        ledger = TestDependencyLedger(repo_root)
        raw_input = args.evaluate_reuse.strip()
        if pathlib.Path(raw_input).exists():
            with open(raw_input, "r", encoding="utf-8") as f:
                query_data = json.load(f)
        else:
            query_data = json.loads(raw_input)

        def _evaluate_single(q: Dict[str, Any]) -> Dict[str, Any]:
            return ledger.evaluate_test_reuse(
                test_id=q.get("test_id", ""),
                suite_or_name=q.get("suite", q.get("test_suite", q.get("exact_test_name", ""))),
                origin_sha=q.get("origin_sha", ""),
                target_sha=q.get("target_sha", ""),
                original_status=q.get("original_status", "Passed"),
            )

        if isinstance(query_data, list):
            eval_results = [_evaluate_single(item) for item in query_data]
        else:
            eval_results = _evaluate_single(query_data)

        output_str = json.dumps(eval_results, indent=2)
        if args.json_output:
            with open(args.json_output, "w", encoding="utf-8") as f:
                f.write(output_str + "\n")
        print(output_str)
        return 0

    map_path = (
        pathlib.Path(args.map)
        if pathlib.Path(args.map).is_absolute()
        else repo_root / args.map
    )
    if not map_path.exists():
        sys.stderr.write(f"Routing map file not found: {map_path}\n")
        return 1

    with open(map_path, "r", encoding="utf-8") as f:
        mapping_config = json.load(f)

    event_payload: Dict[str, Any] = {}
    if args.event_path and pathlib.Path(args.event_path).exists():
        try:
            with open(args.event_path, "r", encoding="utf-8") as f:
                event_payload = json.load(f)
        except Exception as e:
            sys.stderr.write(
                f"Warning: could not parse event payload from {args.event_path}: {e}\n"
            )

    manual_modes = {
        "runtime_bundle_only": args.runtime_bundle_only,
        "phase1_validation_only": args.phase1_validation_only,
        "fast_validation_only": args.fast_validation_only,
        "nativescript_poc_only": args.nativescript_poc_only,
        "simulator_e2e_only": args.simulator_e2e_only,
    }

    try:
        range_res = resolve_comparison_range(
            repo_root=repo_root,
            event_name=args.event_name,
            event_payload=event_payload,
            compare_base_sha_input=args.base_sha,
            head_sha_input=args.head_sha,
        )
        base_sha, head_sha = range_res[0], range_res[1]
        base_sha_method = getattr(range_res, "method", "unknown")
        changed_files = get_changed_files(
            repo_root=repo_root, base_sha=base_sha, head_sha=head_sha
        )
        plan = plan_affected_validation(
            mapping_config=mapping_config,
            changed_files=changed_files,
            base_sha=base_sha,
            head_sha=head_sha,
            event_name=args.event_name,
            full_validation=args.full_validation,
            target_group=args.target_group,
            manual_modes=manual_modes,
            exact_test_selector=args.exact_test_selector,
            base_sha_method=base_sha_method,
        )
    except UnmappedPathsError as err:
        err_msg = [
            "================================================================================",
            "ROUTING ERROR: Affected-test routing is incomplete.",
            "",
            "Unmapped changed paths:",
        ]
        for p in err.unmapped_paths:
            err_msg.append(f"  - {p}")
        err_msg.extend(
            [
                "",
                "Add an explicit routing rule in Scripts/CI/affected-validation-map.json before validation can continue.",
                "DO NOT RUN FULL VALIDATION AS A FALLBACK.",
                "================================================================================",
            ]
        )
        full_text = "\n".join(err_msg)
        sys.stderr.write(full_text + "\n")
        if args.github_step_summary:
            summary_err = (
                f"## ❌ Affected-Tests CI Routing Incomplete\n\n"
                f"The following changed paths have no routing rule:\n\n"
                + "\n".join(f"- `{p}`" for p in err.unmapped_paths)
                + "\n\n**Action required**: Add an explicit routing rule or classify as `no_impact` in `Scripts/CI/affected-validation-map.json`.\n"
                + "\n*Full validation will never run automatically as a fallback.*\n"
            )
            write_step_summary(summary_err, args.github_step_summary)
        return 1

    except BaseSHAResolutionError as err:
        err_msg = [
            "================================================================================",
            "ROUTING ERROR: Could not establish a reliable comparison base SHA.",
            f"Attempted comparison method: {err.attempted_method}",
            f"Head SHA: {err.head_sha}",
            f"Available candidate base SHA(s): {', '.join(err.candidate_shas) or 'None'}",
            f"Why a trustworthy diff could not be established: {err.reason}",
            "",
            "Action required: Provide an explicit 'compare_base_sha' input to workflow_dispatch.",
            "DO NOT RUN FULL VALIDATION AS A FALLBACK.",
            "================================================================================",
        ]
        full_text = "\n".join(err_msg)
        sys.stderr.write(full_text + "\n")
        if args.github_step_summary:
            summary_err = (
                f"## ❌ Comparison Base SHA Resolution Failed\n\n"
                f"- **Attempted method**: `{err.attempted_method}`\n"
                f"- **Head SHA**: `{err.head_sha}`\n"
                f"- **Candidates**: `{', '.join(err.candidate_shas) or 'None'}`\n"
                f"- **Reason**: {err.reason}\n\n"
                f"**Action required**: Supply an explicit `compare_base_sha` input.\n"
                f"*Full validation will never run automatically as a fallback.*\n"
            )
            write_step_summary(summary_err, args.github_step_summary)
        return 1

    except RoutingError as err:
        sys.stderr.write(f"ROUTING ERROR: {err}\n")
        return 1

    # Render summary and outputs
    summary_md = plan.render_markdown_summary()
    print(summary_md)

    if args.json_output:
        with open(args.json_output, "w", encoding="utf-8") as f:
            json.dump(plan.to_dict(), f, indent=2)

    if args.github_output:
        write_github_output(plan.step_outputs, args.github_output)

    if args.github_step_summary:
        write_step_summary(summary_md, args.github_step_summary)

    return 0


if __name__ == "__main__":
    sys.exit(main())
