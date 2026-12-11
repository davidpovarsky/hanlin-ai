#!/usr/bin/env python3
"""Run independent Runtime/Host Services/Agent acceptance groups and collect one report."""

from __future__ import annotations

import argparse
import datetime as dt
import importlib.util
import json
import pathlib
import re
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from typing import Any
from urllib.parse import unquote, urlparse


@dataclass(frozen=True)
class AcceptanceCase:
    case_id: str
    selector_fragment: str
    expected_outcome: str = "pass"


@dataclass(frozen=True)
class AcceptanceGroup:
    name: str
    selectors: tuple[str, ...]
    cases: tuple[AcceptanceCase, ...]


GROUPS = (
    AcceptanceGroup(
        "tool-contracts",
        ("AI_HLYTests/RuntimeToolContractTests",),
        (
            AcceptanceCase("schema.all-tools.unique-routed-valid", "preparedSchemasHaveUniqueAliasesRoutesAndValidObjectContracts"),
            AcceptanceCase("schema.python.local-remote-unambiguous", "localAndRemotePythonAreUnambiguous"),
            AcceptanceCase("schema.shell.structured-enum", "shellSchemaIsStructurallyConstrained"),
            AcceptanceCase("schema.runtime.parameters-match", "runtimeSchemasAdvertiseOnlyHandledParameters"),
            AcceptanceCase("schema.runtime.malformed-rejection", "runtimeToolsRejectMalformedArgumentsSemantically", "rejection"),
            AcceptanceCase("runtime.jsc.value-preserved", "javaScriptCoreExpressionValueReachesModel"),
            AcceptanceCase("diagnostics.semantic-failure-count", "diagnosticsCountSemanticFailureInsideCompletedRun"),
        ),
    ),
    AcceptanceGroup(
        "runtime-host-services",
        ("AI_HLYTests/HanlinUnifiedHostServicesAgentAcceptanceTests",),
        (
            AcceptanceCase("host.agent.context", "agentContextCreation"),
            AcceptanceCase("host.agent.adapter-context", "agentAdapterMakesContextWithAllCapabilities"),
            AcceptanceCase("host.agent.session-isolation", "agentContextSessionIDsAreUnique"),
            AcceptanceCase("runtime.permissions.python-grantless", "runtimeBrokerRunsPythonWithoutInternalGrants"),
            AcceptanceCase("runtime.jsc.basic", "agentToolExecutesJavaScriptCore"),
            AcceptanceCase("runtime.node.basic", "agentToolExecutesNode"),
            AcceptanceCase("runtime.python.basic", "agentToolExecutesPython"),
            AcceptanceCase("runtime.typescript.execute", "agentToolExecutesTypeScript"),
            AcceptanceCase("runtime.shell.structured", "agentToolExecutesShell"),
            AcceptanceCase("runtime.shell.all-23-and-policy", "shellAllApprovedCommandsAndPolicies"),
            AcceptanceCase("runtime.availability.tool-outcome", "agentToolRespectsDisabledRuntimeToggle", "rejection"),
            AcceptanceCase("runtime.python.full-contract", "pythonFullContract"),
            AcceptanceCase("runtime.javascript.backends-full-contract", "javaScriptBackendsFullContract"),
            AcceptanceCase("runtime.typescript.full-contract", "typeScriptFullContract"),
            AcceptanceCase("runtime.shell.rejection-matrix", "shellRejectionMatrix", "rejection"),
            AcceptanceCase("runtime.permissions.legacy-grant-revocation-does-not-disable", "legacyRuntimeGrantChangesDoNotDisableTheSameSession"),
        ),
    ),
    AcceptanceGroup(
        "packages",
        (
            "AI_HLYTests/RuntimePackageAcceptanceTests",
            "AI_HLYUITests/HanlinRuntimeInstallationUITests/testNodePackageManagerUIWorkflowAndFailure",
            "AI_HLYUITests/HanlinRuntimeInstallationUITests/testNodePackageManagerUIWorkflowAndSuccess",
            "AI_HLYUITests/HanlinRuntimeInstallationUITests/testPythonPackageManagerUIWorkflowAndFailure",
            "AI_HLYUITests/HanlinRuntimeInstallationUITests/testPythonPackageManagerUIWorkflowAndSuccess",
        ),
        (
            AcceptanceCase("packages.npm.install-import-typescript-esm-uninstall", "npmInstallImportPersistenceAndUninstall"),
            AcceptanceCase("packages.npm.invalid-rollback", "npmInvalidInputsRollback", "rejection"),
            AcceptanceCase("packages.python.install-dependencies-import-uninstall", "pythonInstallDependencyImportPersistenceAndUninstall"),
            AcceptanceCase("packages.python.native-wheel-invalid-reject", "pythonUnsupportedAndInvalidInputs", "rejection"),
            AcceptanceCase("packages.npm.ui-invalid", "testNodePackageManagerUIWorkflowAndFailure", "rejection"),
            AcceptanceCase("packages.npm.ui-persistence", "testNodePackageManagerUIWorkflowAndSuccess"),
            AcceptanceCase("packages.python.ui-invalid", "testPythonPackageManagerUIWorkflowAndFailure", "rejection"),
            AcceptanceCase("packages.python.ui-persistence", "testPythonPackageManagerUIWorkflowAndSuccess"),
        ),
    ),
    AcceptanceGroup(
        "files-sqlite-capabilities",
        ("AI_HLYTests/HanlinUnifiedHostServicesE2ETests",),
        (
            AcceptanceCase("runtime.availability.broker-auto-start", "runtimeBrokerAutoStartsStoppedRuntime"),
            AcceptanceCase("capability.grant-revoke", "capabilityAuthorityGrantRevokePersists"),
            AcceptanceCase("capability.legacy-package-metadata-grantless-network", "legacyPackageGrantMetadataDoesNotGateNetwork"),
            AcceptanceCase("host.concurrent-callers", "crossCallerConcurrency"),
            AcceptanceCase("files.app-isolation", "storageIsolationBetweenApps"),
            AcceptanceCase("files.ordinary-grantless-access", "fileOperationsWorkWithoutInternalGrants"),
            AcceptanceCase("files.scopes-delete-symlink-shared", "fileScopesOverwriteDeleteSharedAccessAndSymlinkProtection"),
            AcceptanceCase("sqlite.path-bound-parameters", "sqliteScopeAndTraversalRejection"),
            AcceptanceCase("sqlite.crud-transaction-fk-types-concurrency-scopes", "sqliteTransactionsTypesConcurrencyAndScopeIsolation"),
            AcceptanceCase("engine.nativescript.session-binding", "nativeScriptSessionsResolveExactlyAndTeardownIndependently"),
            AcceptanceCase("engine.expo.app-context-binding", "expoAppContextsResolveExactlyAndTeardownIndependently"),
        ),
    ),
    AcceptanceGroup(
        "miniapp-engines",
        ("AI_HLYTests/CanonicalMiniAppIntegrationTests",),
        (
            AcceptanceCase("engine.swift.catalog", "catalogEngineGrouping"),
            AcceptanceCase("engine.scriptui.runtime-bridge", "nativeServicesExecution"),
            AcceptanceCase("engine.cross-engine.capability", "interAppRequestBrokering"),
            AcceptanceCase("engine.storage.path-protection", "privateStoragePathTraversalRejected"),
            AcceptanceCase("engine.entrypoint.isolation", "perEntrypointIsolationHybrid"),
            AcceptanceCase("engine.four-providers.registered", "allCompiledProvidersRegistered"),
            AcceptanceCase("engine.nativescript.active-container", "bridgeContainerAndCapabilityGating"),
        ),
    ),
    AcceptanceGroup(
        "agent-e2e",
        ("AI_HLYTests/AgentRuntimeConversationAcceptanceTests",),
        (
            AcceptanceCase("agent.conversation.runtime-sequence", "successfulRuntimeChain"),
            AcceptanceCase("agent.conversation.failure-recovery", "recoversAfterRejectedShellCall", "rejection"),
            AcceptanceCase("agent.conversation.parameters", "runtimeParameters"),
            AcceptanceCase("agent.conversation.malformed-recovery", "malformedCallsRecover", "rejection"),
            AcceptanceCase("agent.conversation.code-skill-local-python", "productionCodeSkillLocalPythonCompletesSameUserTurn"),
            AcceptanceCase("agent.conversation.tool-failure-card", "productionToolFailureRecoversAndAnswersSameTurn", "rejection"),
            AcceptanceCase("agent.conversation.cancel-stops-tools", "cancelDuringAgentWorkStopsAllLaterToolExecution"),
            AcceptanceCase("agent.conversation.new-run-cancels-old", "startingNewRunCancelsOldRunWithoutGhostWork"),
            AcceptanceCase("agent.conversation.terminal-immutable", "terminalDiagnosticsAreImmutable"),
            AcceptanceCase("agent.conversation.unexpected-stream-end", "unexpectedSDKStreamEndIsFailureNotCompleted", "rejection"),
            AcceptanceCase("agent.conversation.exact-step-order", "roundOrderUsesExactSDKStepNumbers"),
            AcceptanceCase("agent.conversation.continuation-diagnostics", "diagnosticsCaptureActualContinuationRequest"),
        ),
    ),
    AcceptanceGroup(
        "agent-skills",
        (
            "AI_HLYTests/ProductionSystemSkillsTests",
            "AI_HLYTests/SkillStoreAndImportTests",
        ),
        (
            AcceptanceCase("skills.system.code-prefers-local-python", "productionCodeSkillPrefersLocalPythonAndDropsRemote"),
            AcceptanceCase("skills.system.code-local-only", "codeSkillPrefersLocalPythonOnly"),
            AcceptanceCase("skills.system.tool-integrity", "systemSkillsDescriptionsAndToolIntegrity"),
            AcceptanceCase("skills.system.canonical-aliases", "productionSystemSkillAliasesResolveAgainstActualCanonicalAuthority"),
            AcceptanceCase("skills.system.disabled-domain-hidden", "disabledDomainDisappearsFromSkillIndex"),
            AcceptanceCase("skills.system.discoverable-by-alias", "canonicalToolsRemainDiscoverableByExactAlias"),
            AcceptanceCase("skills.catalog.collision-override-required", "catalogCollisionRequiresExplicitOverride", "rejection"),
            AcceptanceCase("skills.catalog.package-tracks-generation", "packageSkillRefreshTracksCurrentGeneration"),
            AcceptanceCase("skills.catalog.package-disable-uninstall-immediate", "packageDisableAndUninstallRemoveSkillImmediately"),
            AcceptanceCase("skills.store.markdown-parser-roundtrip", "markdownParserRoundtrip"),
            AcceptanceCase("skills.store.custom-lifecycle", "customSkillLifecycle"),
            AcceptanceCase("skills.store.override-precedence-reset", "overridePrecedenceAndReset"),
            AcceptanceCase("skills.store.path-traversal-rejection", "pathTraversalRejected", "rejection"),
            AcceptanceCase("skills.store.direct-markdown", "directMarkdownSkillInstallsSuccessfully"),
            AcceptanceCase("skills.store.atomic-replacement-failure-preserves-old", "failedReplacementPreservesPreviouslyInstalledSkill"),
            AcceptanceCase("skills.importer.reject-non-https", "rejectsNonHTTPSURL", "rejection"),
            AcceptanceCase("skills.archive.allows-without-script-json", "archivePolicyAllowsSkillWithoutScriptJSON"),
            AcceptanceCase("skills.archive.security-rejections", "archivePolicyRejectsSecurityThreats", "rejection"),
            AcceptanceCase("skills.resource.contract-and-bounds", "resourceReadingContract"),
            AcceptanceCase("skills.resource.symlink-escape-rejection", "resourceReadingSymlinkEscapeRejected", "rejection"),
            AcceptanceCase("skills.resource.python-read-not-executed", "importedPythonScriptCanBeReadButIsNotExecutedDuringInstall"),
            AcceptanceCase("skills.downloader.network-limits", "boundedDownloaderEnforcesNetworkLimits", "rejection"),
        ),
    ),
    AcceptanceGroup(
        "runtime-ui",
        (
            "AI_HLYUITests/HanlinRuntimeInstallationUITests/testRuntimeCenterEmbeddedRuntimesSmokeAndReadiness",
            "AI_HLYUITests/HanlinRuntimeCommandAcceptanceUITests",
            "AI_HLYUITests/AgentRuntimeConversationUITests",
            "AI_HLYUITests/HanlinSkillCenterUITests",
        ),
        (
            AcceptanceCase("ui.runtime-center.smoke-relaunch", "testRuntimeCenterEmbeddedRuntimesSmokeAndReadiness"),
            AcceptanceCase("ui.runtime.commands-coherence", "testRuntimeCenterCommandSmokeAndCoherence"),
            AcceptanceCase("ui.runtime.session-restart-persistence", "testRuntimeSessionStateAndRestartPersistence"),
            AcceptanceCase("ui.chat.real-agent-tool-loop", "testRealChatUISendsPromptShowsToolActivityAndFinalAnswer"),
            AcceptanceCase("ui.skill-center.navigation-and-interaction", "testSkillCenterNavigationAndInteraction"),
            AcceptanceCase("ui.skill-center.settings-entry", "testSettingsContainsSkillCenter"),
            AcceptanceCase("ui.skill-center.custom-crud-lifecycle", "testCreateEditDisableDeleteCustomSkill"),
            AcceptanceCase("ui.skill-center.override-and-reset", "testOverrideAndResetBuiltInSkill"),
            AcceptanceCase("ui.skill-center.import-preview-install", "testImportSkillZipPreviewInstall"),
            AcceptanceCase("ui.skill-center.install-from-url", "testInstallSkillFromURL"),
            AcceptanceCase("ui.skill-center.installed-skill-next-chat-run", "testInstalledSkillAppearsInNextChatRun"),
            AcceptanceCase("ui.chat.code-skill-no-nudge", "testProductionCodeSkillLocalPythonNeedsNoUserNudge"),
            AcceptanceCase("ui.chat.stop-no-ghost-work", "testStopThenNewMessageHasNoGhostOldRun"),
        ),
    ),
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    native_fields = ("project", "scheme", "configuration", "destination", "derived-data", "source-packages",
                     "commit", "branch", "xcode-version", "simulator-device", "simulator-os")
    for field in native_fields:
        parser.add_argument("--" + field)
    parser.add_argument("--output-dir", required=True)
    parser.add_argument("--benchmark-evidence", help="Validate an existing raw benchmark manifest only; executes no native tests")
    parser.add_argument("--group", help="Filter execution to a single acceptance group by name")
    parser.add_argument("--case", help="Filter execution to a single acceptance case by case_id")
    parser.add_argument("--phase-timeout", type=int, default=900, help="Subprocess timeout in seconds per phase (default: 900)")
    parser.add_argument("--max-test-time", type=int, default=300, help="Maximum execution time allowance per test in seconds (default: 300)")
    parser.add_argument("--reuse-report", help="Deprecated: an unverified prior JSON report cannot supply test acceptance")
    args = parser.parse_args()
    if args.benchmark_evidence:
        if args.group or args.case or args.reuse_report:
            parser.error("--benchmark-evidence cannot be combined with native group/case/reuse selection")
    else:
        missing = ["--" + field for field in native_fields if not getattr(args, field.replace("-", "_"))]
        if missing:
            parser.error("Native acceptance requires " + ", ".join(missing))
    return args


def iso_now() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat().replace("+00:00", "Z")


def normalized(value: str) -> str:
    return re.sub(r"[^a-z0-9]", "", value.lower())


def test_nodes(payload: Any) -> list[dict[str, Any]]:
    found: list[dict[str, Any]] = []
    if isinstance(payload, dict):
        name = payload.get("name") or payload.get("testIdentifier") or payload.get("nodeIdentifier")
        status = payload.get("result") or payload.get("testStatus") or payload.get("status")
        # Current xcresulttool exports explicit case types. A passing suite or
        # plan heading, including a zero-case run, is not executed evidence.
        if isinstance(name, str) and status is not None and payload.get("nodeType") == "Test Case":
            found.append(payload)
        for value in payload.values():
            found.extend(test_nodes(value))
    elif isinstance(payload, list):
        for value in payload:
            found.extend(test_nodes(value))
    return found


def node_status(node: dict[str, Any]) -> str:
    raw = node.get("result") or node.get("testStatus") or node.get("status") or "unknown"
    if isinstance(raw, dict):
        raw = raw.get("value") or raw.get("name") or "unknown"
    return str(raw).lower()


def node_name(node: dict[str, Any]) -> str:
    return " ".join(
        str(node.get(key) or "")
        for key in ("name", "testIdentifier", "nodeIdentifier", "nodeIdentifierURL")
    )


def node_duration(node: dict[str, Any]) -> float | None:
    raw = node.get("duration")
    if isinstance(raw, dict):
        raw = raw.get("value")
    try:
        return float(raw)
    except (TypeError, ValueError):
        return None


def node_belongs_to_selectors(node: dict[str, Any], selectors: tuple[str, ...]) -> bool:
    """Same-named methods in another suite must never supply acceptance."""
    if node.get("nodeType") != "Test Case":
        return False
    for key in ("nodeIdentifierURL", "nodeIdentifier", "testIdentifier"):
        identifier = node.get(key)
        if not isinstance(identifier, str):
            continue
        if identifier.startswith("test://"):
            identifier = urlparse(identifier).path
        identifier = unquote(identifier).strip("/").removesuffix("()")
        for selector in selectors:
            # Some xcresult exports omit the bundle, but retain the actual suite.
            owner = selector.split("/", 1)[-1].removesuffix("()")
            if identifier == owner or ("/" + owner + "/") in ("/" + identifier + "/"):
                return True
    return False


@dataclass(frozen=True)
class PhaseExecutionResult:
    phase_name: str
    returncode: int
    duration_seconds: float
    log_path: pathlib.Path
    result_bundle: pathlib.Path
    xcresult_json: pathlib.Path
    nodes: list[dict[str, Any]]
    process_crashed: bool


def partition_selectors(groups: tuple[AcceptanceGroup, ...]) -> tuple[list[str], list[str]]:
    unit_selectors: list[str] = []
    ui_selectors: list[str] = []
    seen = set()
    for group in groups:
        for selector in group.selectors:
            if selector in seen:
                continue
            seen.add(selector)
            if selector.startswith("AI_HLYTests/"):
                unit_selectors.append(selector)
            elif selector.startswith("AI_HLYUITests/"):
                ui_selectors.append(selector)
            else:
                raise ValueError(f"Unrecognized selector prefix for '{selector}'")
    return unit_selectors, ui_selectors


def is_case_ui(case: AcceptanceCase, group: AcceptanceGroup) -> bool:
    if all(s.startswith("AI_HLYUITests/") for s in group.selectors):
        return True
    if all(s.startswith("AI_HLYTests/") for s in group.selectors):
        return False
    return any(case.selector_fragment in s for s in group.selectors if s.startswith("AI_HLYUITests/"))


def run_xcodebuild_phase(
    args: argparse.Namespace,
    phase_name: str,
    selectors: list[str],
    output: pathlib.Path,
) -> PhaseExecutionResult:
    phase_dir = output / "phases" / phase_name
    phase_dir.mkdir(parents=True, exist_ok=True)
    result_bundle = phase_dir / "Result.xcresult"
    log_path = phase_dir / "xcodebuild.log"
    xcresult_json = phase_dir / "test-results.json"
    if result_bundle.exists():
        shutil.rmtree(result_bundle)

    max_test_time = getattr(args, "max_test_time", 300)
    phase_timeout = getattr(args, "phase_timeout", 900)

    command = [
        "xcodebuild", "test-without-building",
        "-project", args.project,
        "-scheme", args.scheme,
        "-configuration", args.configuration,
        "-destination", args.destination,
        "-derivedDataPath", args.derived_data,
        "-clonedSourcePackagesDirPath", args.source_packages,
        "-resultBundlePath", str(result_bundle),
        "-skipPackagePluginValidation",
        "-skipMacroValidation",
        "-parallel-testing-enabled", "NO",
        "-test-timeouts-enabled", "YES",
        "-maximum-test-execution-time-allowance", str(max_test_time),
    ]
    command.extend(f"-only-testing:{selector}" for selector in selectors)
    started = time.monotonic()
    timed_out = False
    process_returncode = 0
    try:
        with log_path.open("w", encoding="utf-8", errors="replace") as log:
            process = subprocess.run(
                command, stdout=log, stderr=subprocess.STDOUT, check=False, text=True, timeout=phase_timeout
            )
            process_returncode = process.returncode
    except subprocess.TimeoutExpired:
        timed_out = True
        process_returncode = 124
        with log_path.open("a", encoding="utf-8") as log:
            log.write(f"\n[TIMEOUT] Phase '{phase_name}' exceeded maximum phase timeout of {phase_timeout}s\n")
    duration = time.monotonic() - started
    log_text = log_path.read_text(encoding="utf-8", errors="replace")
    process_crashed = timed_out or (process_returncode != 0 and any(
        marker in log_text.lower()
        for marker in (
            "test runner exited before completing",
            "lost connection to the test process",
            "terminated due to signal",
            "test process crashed",
            "unexpectedly quit",
            "timed out",
        )
    ))

    nodes: list[dict[str, Any]] = []
    if result_bundle.exists():
        result = subprocess.run(
            ["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(result_bundle), "--format", "json"],
            capture_output=True,
            text=True,
            check=False,
        )
        xcresult_json.write_text(result.stdout or result.stderr, encoding="utf-8")
        if result.returncode == 0:
            try:
                nodes = test_nodes(json.loads(result.stdout))
            except json.JSONDecodeError:
                nodes = []

    return PhaseExecutionResult(
        phase_name=phase_name,
        returncode=process_returncode,
        duration_seconds=duration,
        log_path=log_path,
        result_bundle=result_bundle,
        xcresult_json=xcresult_json,
        nodes=nodes,
        process_crashed=process_crashed,
    )


def select_best_match(matches: list[dict[str, Any]], expected: AcceptanceCase) -> dict[str, Any] | None:
    if not matches:
        return None
    if len(matches) == 1:
        return matches[0]

    exact_matches = []
    target_norm = normalized(expected.selector_fragment)
    for node in matches:
        node_id = str(node.get("nodeIdentifier") or node.get("testIdentifier") or "")
        node_name_val = str(node.get("name") or "")
        method_part = node_id.split("/")[-1] if "/" in node_id else node_id
        method_part = method_part.split("(")[0].strip()
        name_clean = node_name_val.split("(")[0].strip()

        if normalized(method_part) == target_norm or normalized(name_clean) == target_norm:
            exact_matches.append(node)

    if len(exact_matches) == 1:
        return exact_matches[0]
    elif len(exact_matches) > 1:
        # Only byte-equivalent nodes are harmless duplicates. A shared test ID
        # with conflicting outcomes/retry evidence must not credit the first PASS.
        if all(node == exact_matches[0] for node in exact_matches):
            return exact_matches[0]
        return None

    return None


def evaluate_acceptance(
    output: pathlib.Path,
    groups: tuple[AcceptanceGroup, ...],
    unit_phase: PhaseExecutionResult | None,
    ui_phase: PhaseExecutionResult | None,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    group_results: list[dict[str, Any]] = []
    all_case_results: list[dict[str, Any]] = []

    for group in groups:
        case_results: list[dict[str, Any]] = []
        for expected in group.cases:
            case_is_ui = is_case_ui(expected, group)
            phase = ui_phase if case_is_ui else unit_phase
            phase_nodes = phase.nodes if phase else []
            phase_crashed = phase.process_crashed if phase else False
            log_path = phase.log_path if phase else output / "missing.log"
            result_bundle = phase.result_bundle if phase else output / "missing.xcresult"
            xcresult_json = phase.xcresult_json if phase else output / "missing.json"

            needle = normalized(expected.selector_fragment)
            matches = [node for node in phase_nodes if needle in normalized(node_name(node))
                       and node_belongs_to_selectors(node, group.selectors)]
            selected = select_best_match(matches, expected)

            status = node_status(selected) if selected else "missing"
            passed = status in {"passed", "success", "succeeded"}
            crashed = selected is None and phase_crashed
            if passed and expected.expected_outcome == "rejection":
                actual_outcome = "expected-rejection"
            elif passed:
                actual_outcome = "passed"
            elif crashed:
                actual_outcome = "crashed"
            else:
                actual_outcome = status
            case_results.append({
                "caseID": expected.case_id,
                "group": group.name,
                "expectedOutcome": expected.expected_outcome,
                "actualOutcome": actual_outcome,
                "passed": passed,
                "reused": False,
                "durationSeconds": node_duration(selected) if selected else None,
                "errorCategory": None if passed else ("process_crash" if crashed else "test_failure"),
                "diagnosticReferences": [str(log_path), str(result_bundle), str(xcresult_json)],
            })

        has_unit = any(s.startswith("AI_HLYTests/") for s in group.selectors)
        has_ui = any(s.startswith("AI_HLYUITests/") for s in group.selectors)
        primary_phase = unit_phase if (has_unit and unit_phase) else ui_phase

        group_exit_code = 0
        if has_unit and unit_phase and unit_phase.returncode != 0:
            group_exit_code = unit_phase.returncode
        elif has_ui and ui_phase and ui_phase.returncode != 0:
            group_exit_code = ui_phase.returncode

        group_duration = sum((c["durationSeconds"] or 0.0) for c in case_results)
        if group_duration == 0.0 and primary_phase:
            group_duration = primary_phase.duration_seconds

        group_dir = output / "groups" / group.name
        group_dir.mkdir(parents=True, exist_ok=True)
        group_log = str(primary_phase.log_path) if primary_phase else str(group_dir / "xcodebuild.log")
        group_bundle = str(primary_phase.result_bundle) if primary_phase else str(group_dir / "Result.xcresult")

        group_passed = group_exit_code == 0 and all(case["passed"] for case in case_results)
        group_result = {
            "name": group.name,
            "status": "passed" if group_passed else "failed",
            "exitCode": group_exit_code,
            "durationSeconds": round(group_duration, 3),
            "caseCount": len(case_results),
            "passedCount": sum(1 for case in case_results if case["passed"]),
            "failedCount": sum(1 for case in case_results if not case["passed"] and case["actualOutcome"] != "crashed"),
            "crashedCount": sum(1 for case in case_results if case["actualOutcome"] == "crashed"),
            "reusedCount": sum(1 for case in case_results if case.get("reused")),
            "log": group_log,
            "resultBundle": group_bundle,
        }
        group_results.append(group_result)
        all_case_results.extend(case_results)

    return group_results, all_case_results


def markdown(report: dict[str, Any]) -> str:
    lines = [
        "# Runtime / Tooling Acceptance",
        "",
        f"- Commit: `{report['commitSHA']}`",
        f"- Branch: `{report['branch']}`",
        f"- Xcode: `{report['xcodeVersion']}`",
        f"- Simulator: `{report['simulator']['device']}` / `{report['simulator']['os']}`",
        f"- Result: **{'PASS' if report['failedCount'] == 0 and report['crashedCount'] == 0 else 'FAIL'}**",
        f"- Cases: {report['caseCount']} total, {report['passedCount']} passed ({report.get('reusedCount', 0)} reused), {report['failedCount']} failed, {report['crashedCount']} crashed",
        "",
        "## Groups",
        "",
        "| Group | Status | Passed | Reused | Failed | Crashed | Duration |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]
    for group in report["groupSummaries"]:
        lines.append(
            f"| {group['name']} | {group['status'].upper()} | {group['passedCount']} | "
            f"{group.get('reusedCount', 0)} | {group['failedCount']} | {group['crashedCount']} | {group['durationSeconds']:.1f}s |"
        )
    lines.extend(["", "## Cases", "", "| Case ID | Group | Expected | Actual | Reused |", "|---|---|---|---|---|"])
    for case in report["cases"]:
        lines.append(f"| `{case['caseID']}` | {case['group']} | {case['expectedOutcome']} | {case['actualOutcome']} | {str(case.get('reused', False)).lower()} |")
    lines.append("")
    return "\n".join(lines)


def main(runner=run_xcodebuild_phase) -> int:
    args = parse_args()
    output = pathlib.Path(args.output_dir)
    output.mkdir(parents=True, exist_ok=True)
    if getattr(args, "reuse_report", None):
        sys.stderr.write("Error: --reuse-report cannot verify source, dependency, toolchain or executed-case identity. "
                         "Use fresh acceptance execution; retain prior reports as historical evidence only.\n")
        return 2
    if getattr(args, "benchmark_evidence", None):
        spec = importlib.util.spec_from_file_location(
            "runtime_benchmark_evidence", pathlib.Path(__file__).with_name("runtime_benchmark_evidence.py"))
        assert spec is not None and spec.loader is not None
        collector = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(collector)
        try:
            report = collector.collect(pathlib.Path(args.benchmark_evidence))
            if getattr(args, "commit", None) and report["sourceSHA"] != args.commit:
                raise collector.EvidenceError("Requested commit does not match benchmark campaign")
        except (collector.EvidenceError, OSError, UnicodeError) as exc:
            sys.stderr.write(f"Benchmark evidence rejected: {exc}\n")
            return 2
        (output / "runtime-benchmark-evidence.json").write_text(
            json.dumps(report, indent=2, ensure_ascii=False, allow_nan=False) + "\n", encoding="utf-8")
        (output / "runtime-benchmark-evidence.md").write_text(collector.markdown(report), encoding="utf-8")
        print(collector.markdown(report))
        return 0 if report["status"] == "MEASUREMENTS_COMPLETE" else 1
    started_at = iso_now()

    active_groups: list[AcceptanceGroup] = list(GROUPS)
    if getattr(args, "group", None):
        target_group = args.group.strip()
        active_groups = [g for g in active_groups if g.name == target_group]
        if not active_groups:
            sys.stderr.write(f"Error: Acceptance group '{target_group}' not found in known groups: {[g.name for g in GROUPS]}\n")
            return 1

    if getattr(args, "case", None):
        target_case = args.case.strip()
        filtered_groups = []
        for g in active_groups:
            matched_cases = tuple(c for c in g.cases if c.case_id == target_case)
            if matched_cases:
                filtered_groups.append(AcceptanceGroup(g.name, g.selectors, matched_cases))
        active_groups = filtered_groups
        if not active_groups:
            sys.stderr.write(f"Error: Acceptance case '{target_case}' not found in specified groups.\n")
            return 1

    unit_selectors, ui_selectors = partition_selectors(tuple(active_groups))
    unit_phase: PhaseExecutionResult | None = None
    ui_phase: PhaseExecutionResult | None = None

    if unit_selectors:
        print(f"Starting Phase 1 (UNIT): {len(unit_selectors)} selector(s)...", flush=True)
        unit_phase = runner(args, "unit", unit_selectors, output)
        print(f"Phase 1 (UNIT) completed with code {unit_phase.returncode} in {unit_phase.duration_seconds:.1f}s", flush=True)

    if ui_selectors:
        print(f"Starting Phase 2 (UI): {len(ui_selectors)} selector(s)...", flush=True)
        ui_phase = runner(args, "ui", ui_selectors, output)
        print(f"Phase 2 (UI) completed with code {ui_phase.returncode} in {ui_phase.duration_seconds:.1f}s", flush=True)

    group_results, cases = evaluate_acceptance(output, tuple(active_groups), unit_phase, ui_phase)
    for group_result in group_results:
        print(f"[{group_result['status'].upper()}] {group_result['name']}: {group_result['passedCount']}/{group_result['caseCount']}", flush=True)

    report = {
        "schemaVersion": 1,
        "commitSHA": args.commit,
        "branch": args.branch,
        "xcodeVersion": args.xcode_version,
        "simulator": {"device": args.simulator_device, "os": args.simulator_os},
        "startedAt": started_at,
        "endedAt": iso_now(),
        "caseCount": len(cases),
        "passedCount": sum(1 for case in cases if case["passed"]),
        "reusedCount": sum(1 for case in cases if case.get("reused")),
        "failedCount": sum(1 for case in cases if not case["passed"] and case["actualOutcome"] != "crashed"),
        "crashedCount": sum(1 for case in cases if case["actualOutcome"] == "crashed"),
        "expectedRejectionCount": sum(1 for case in cases if case["expectedOutcome"] == "rejection" and case["passed"]),
        "unexpectedSuccessCount": 0,
        "groupSummaries": group_results,
        "cases": cases,
        "diagnosticArtifactPaths": [str(output / "phases"), str(output / "groups")],
    }
    (output / "runtime-tooling-acceptance.json").write_text(
        json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    (output / "runtime-tooling-acceptance.md").write_text(markdown(report), encoding="utf-8")
    print(markdown(report))
    return 0 if report["failedCount"] == 0 and report["crashedCount"] == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
