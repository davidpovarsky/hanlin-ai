#!/usr/bin/env python3
"""Bounded original operational controller for 55 selected Hanlin composer-unit obligations.

Preparation/review artifact; no source/runtime SDK implementation is replaced.
Execution requires an isolated, already prepared original checkout and a fresh
root-coordinated capacity window. The manual path is necessary because original
current_unit_xctestrun requires checkout/build/.../Build/Products, whereas the
original mac-storage wrapper owns an external DerivedData path and explicitly
allows a manual legacy command when necessary. We use its canonical workspace
flock and actual capacity measurement, not a fabricated managed native lease.
"""
from __future__ import annotations
import argparse
import datetime
import fcntl
import hashlib
import importlib
import json
import math
import os
from pathlib import Path
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import time
import traceback
import urllib.parse
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
CONTRACT = HERE / "original_contract.json"
CONVERSATION = "conv-f0c3921f61a54a17bf01be2393d744fa"
SOURCE = "740b351a2ba0941b23f55c77d3ed1c2812ed752a"  # Inactive until bound to the actual reviewed clean prepared commit.
UNIT_WORKSPACE = Path("/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/source")
PRODUCTION_WORKSPACES = (
    Path("/Users/m1/builds/hanlin-ui-sdk-product-f0c3921f/source"),
)
SELECTORS = (
    "AI_HLYTests/NativeComposerLineSizingTests/editingKeepsDraftAndSelection()",
    "AI_HLYTests/NativeComposerLineSizingTests/layoutDuringNativeEditPreservesCharactersAndCursor(_:)",
    "AI_HLYTests/NativeComposerLineSizingTests/coalescedNativeEditsPreserveTextAndSelection(_:)",
    "AI_HLYTests/NativeComposerLineSizingTests/retainedRenderSnapshotPreservesNativeDraftAndCursor(_:)",
    "AI_HLYTests/NativeComposerLineSizingTests/liveOwnerClearAndReplacementBeforeRenderAcknowledgement()",
    "AI_HLYTests/NativeComposerLineSizingTests/selectionRequestDefaultsToCaretOnly()",
    "AI_HLYTests/NativeComposerLineSizingTests/explicitSelectionFocusIsOneShotAndPreservesInsertionPoint()",
    "AI_HLYTests/NativeComposerLineSizingTests/selectionFocusRejectsStaleOwner()",
    "AI_HLYTests/NativeComposerLineSizingTests/selectionFocusRejectsCanonicalEquivalentByteMismatch(_:)",
    "AI_HLYTests/NativeComposerLineSizingTests/selectionFocusRejectsIneligibleNativeView(_:)",
    "AI_HLYTests/NativeComposerLineSizingTests/selectionFocusRevalidatesAfterSynchronousOwnerChange()",
    "AI_HLYTests/NativeComposerLineSizingTests/selectionFocusAcceptsEmptyDraftPlaceholder()",
    "AI_HLYTests/NativeComposerLineSizingTests/equalStringOwnerSwitchKeepsPendingInputAndLateDelegateScoped()",
    "AI_HLYTests/NativeComposerLineSizingTests/canonicalEquivalentOwnerAndNativeReplacementsPreserveExactText()",
    "AI_HLYTests/NativeComposerLineSizingTests/sameValueClearPrecedesLateNativeDelegate(_:)",
    "AI_HLYTests/NativeComposerLineSizingTests/markedTextOwnerSwitchPreservesCompositionAndAuthoritativeClear(_:)",
    "AI_HLYTests/NativeComposerLineSizingTests/programmaticDraftUpdatesWhileEditing()",
    "AI_HLYTests/NativeComposerLineSizingTests/wrappedLinesAndScrolling()",
    "AI_HLYTests/NativeComposerLineSizingTests/textKit2WrappedLinesKeepNativeLayout()",
    "AI_HLYTests/NativeComposerLineSizingTests/textKit2ParagraphCoverageAndConservativeFallback()",
    "AI_HLYTests/NativeComposerLineSizingTests/originalSurfaceExplicitDynamicTypeFitsNativeLineAndControls()",
    "AI_HLYTests/NativeComposerLineSizingTests/wideShallowCapabilitiesPreserveNativeLineAndControlBudget()",
    "AI_HLYTests/NativeComposerLineSizingTests/fontAndViewport()",
    "AI_HLYTests/HanlinMorphComposerTests/unifiedInputAndPanelLayout()",
    "AI_HLYTests/HanlinMorphComposerTests/unifiedAccessoryBudget()",
    "AI_HLYTests/HanlinMorphComposerTests/keyboardViewportRoundTrip()",
    "AI_HLYTests/HanlinMorphComposerTests/landscapeAccessibilityLine()",
    "AI_HLYTests/HanlinMorphComposerTests/heightAndOverflow()",
    "AI_HLYTests/HanlinMorphComposerTests/remainingViewportBudget()",
    "AI_HLYTests/HanlinMorphComposerTests/editorAndShellShareViewport()",
    "AI_HLYTests/HanlinMorphComposerTests/originalLauncherConnection()",
    "AI_HLYTests/HanlinMorphComposerTests/rejectsInvalidNativeBounds()",
    "AI_HLYTests/HanlinMorphComposerTests/attachmentsCannotConsumeTheOpenPage()",
    "AI_HLYTests/HanlinMorphComposerTests/backSwipeThreshold()",
    "AI_HLYTests/HanlinMorphComposerTests/leadingEdgeBackSwipeUsesLayoutDirection(rightToLeft:)",
    "AI_HLYTests/HanlinMorphComposerTests/pageIdentity()",
    "AI_HLYTests/HanlinMorphComposerTests/coordinatorNavigationPreservesOpenState()",
    "AI_HLYTests/HanlinMorphComposerTests/capabilityRoutesReturnToOpenHome()",
    "AI_HLYTests/HanlinMorphComposerTests/expandedEditorFitsRemainingViewport()",
    "AI_HLYTests/HanlinMorphComposerTests/modelDismissalRespectsGeneration()",
    "AI_HLYTests/HanlinMorphComposerTests/modelProviderLabels()",
    "AI_HLYTests/HanlinMorphComposerTests/modelAndFocusKeepDrawerOpen()",
    "AI_HLYTests/HanlinModelHostingEnvironmentTests/nativeHostRetainsCatalogContextAcrossRootUpdates()",
)
# Declared source obligations only. No invocation is credited without original
# xcodebuild exit0, unchanged original completeness verifier and actual Apple
# typed argument-specific run nodes, or authenticated ordinary execution leaves.
EXPECTED_ARGUMENTS = {
    **{selector: ((),) for selector in SELECTORS},
    SELECTORS[1]: (("Model picker keeps this draft",), ("שלום 👋 טיוטה ארוכה",), ("Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text ",),),
    SELECTORS[2]: (("Run the local Python acceptance tool and report the result.",), ("Draft preserved across switch",), ("שלום 👋🏽 טיוטה ארוכה",),),
    SELECTORS[3]: (("PAIRED_CANCEL_12345678-1234-1234-1234-123456789ABC",), ("PAIRED_OPEN_12345678-1234-1234-1234-123456789ABC",), ("שלום 👋🏽 טיוטה\nשורה שנייה",),),
    SELECTORS[8]: ((False,), (True,),),
    SELECTORS[9]: (("interactionDisabled",), ("readOnly",), ("detached",),),
    SELECTORS[14]: ((False,), (True,),),
    SELECTORS[15]: ((False,), (True,),),
    SELECTORS[34]: ((False,), (True,),),
}
EXPECTED_INVOCATIONS = sum(len(values) for values in EXPECTED_ARGUMENTS.values())
assert len(SELECTORS) == 43 and EXPECTED_INVOCATIONS == 55

GENERATED_PROVENANCE = "AI_HLY/Downstream/AgentDiagnostics/HanlinDiagnosticsBuildProvenance.json"
DEVELOPER = "/Applications/Xcode_27.2.app/Contents/Developer"
PYTHON = "/opt/homebrew/bin/python3.12"
NODE_DIRECTORY = "/Users/m1/builds/hanlin-ui-sdk-native-f0c3921f/tools/node-v24.5.0-darwin-arm64/bin"
NODE_SHA256 = "336b5b3ebc5deb86df842102b20b6e4761605b7a667823e68dda7761b91a161b"
OWNED_SOURCE_CACHE = Path("/Users/m1/caches/managed/sources/b394a9edf68c6e507be59fea")
SOURCE_CACHE_PIN_SHA256 = "13ac0e6c67c1aa65c26d94035fdd9bfbe8d700e096db67e0df18ad096d30f73c"
MANAGER_DIRECTORY = Path("/Users/m1/.local/share/mac-storage")
COMMA_SELECTORS = ",".join(SELECTORS)


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def atomic(path, value):
    path = Path(path)
    temporary = path.with_name(path.name + ".tmp-" + str(os.getpid()))
    with temporary.open("x", encoding="utf-8") as stream:
        json.dump(value, stream, indent=2, sort_keys=True)
        stream.write("\n")
    temporary.replace(path)


def selector_identity(value):
    if not isinstance(value, str):
        return ""
    if value.startswith("test://"):
        value = urllib.parse.unquote(urllib.parse.urlparse(value).path)
    else:
        value = urllib.parse.unquote(value)
    return value.strip("/").removesuffix("()")


def matches_selector(value, selector):
    value, selector = selector_identity(value), selector_identity(selector)
    suffix = selector.split("/", 1)[-1]
    return (value == selector or value.endswith("/" + selector)
            or value.startswith(selector + "/") or ("/" + selector + "/") in ("/" + value + "/")
            or value == suffix or value.startswith(suffix + "/"))


def nodes(value):
    pending = list(value)
    while pending:
        node = pending.pop(0)
        if not isinstance(node, dict):
            continue
        yield node
        children = node.get("children", [])
        if isinstance(children, list):
            pending.extend(children)



def full_selector_matches(value, selector):
    """Require the complete native target identity; short class names are not authority."""
    if not isinstance(value, str) or not value.startswith("test://"):
        return False
    complete_selector = selector_identity(selector)
    value = selector_identity(value)
    exact = value == complete_selector or value.endswith("/" + complete_selector)
    parameterized = any(arguments for arguments in EXPECTED_ARGUMENTS.get(selector, ()))
    descendant = (value.startswith(complete_selector + "/")
                  or ("/" + complete_selector + "/") in ("/" + value + "/"))
    return exact or (parameterized and descendant)


def ordinary_configuration_leaf(results, entry, selector, expected_device):
    """Recognize only the actual qualified ordinary Apple execution shape.

    Four genuine UIKit cases used a terminal Passed Test Plan Configuration,
    without a Test Case Run child. This shape is evidence only when its exact
    case URL, duration, configuration and actual owned device all agree.
    """
    document = entry.get("document")
    if not isinstance(results, dict) or not isinstance(results.get("testNodes"), list):
        return None
    if (entry.get("exitCode") != 0 or not isinstance(document, dict)
            or not isinstance(expected_device, str) or not expected_device
            or document.get("testResult") != "Passed"
            or document.get("testFailures", []) != []
            or document.get("testDescription") != "Test case with 1 run"
            or document.get("arguments", []) != []):
        return None
    url = document.get("testIdentifierURL")
    if (not full_selector_matches(url, selector)
            or entry.get("requestedActualIdentifier") != url):
        return None
    cases = [case for case in nodes(results.get("testNodes", []))
             if case.get("nodeType") == "Test Case" and case.get("nodeIdentifierURL") == url]
    if len(cases) != 1:
        return None
    case = cases[0]
    duration = document.get("durationInSeconds")
    if (case.get("result") != "Passed"
            or case.get("nodeIdentifier") != document.get("testIdentifier")
            or not isinstance(case.get("nodeIdentifier"), str) or not case["nodeIdentifier"]
            or case.get("durationInSeconds") != duration
            or type(duration) not in (int, float) or not math.isfinite(duration) or duration <= 0
            or case.get("testFailures", []) != []):
        return None
    actual_devices, tree_devices = document.get("devices"), results.get("devices")
    if (not isinstance(actual_devices, list) or len(actual_devices) != 1
            or not isinstance(tree_devices, list) or len(tree_devices) != 1
            or not isinstance(actual_devices[0], dict) or actual_devices != tree_devices
            or actual_devices[0].get("deviceId") != expected_device):
        return None
    plans = document.get("testPlanConfigurations")
    if (not isinstance(plans, list) or len(plans) != 1 or not isinstance(plans[0], dict)
            or plans != results.get("testPlanConfigurations")
            or not isinstance(plans[0].get("configurationId"), str) or not plans[0]["configurationId"]):
        return None
    runs = document.get("testRuns")
    if not isinstance(runs, list) or len(runs) != 1 or not isinstance(runs[0], dict):
        return None
    run = runs[0]
    if (run.get("nodeType") != "Device" or run.get("nodeIdentifier") != expected_device
            or run.get("result") != "Passed" or run.get("durationInSeconds") != duration):
        return None
    children = run.get("children")
    if not isinstance(children, list) or len(children) != 1 or not isinstance(children[0], dict):
        return None
    leaf = children[0]
    if (leaf.get("nodeType") != "Test Plan Configuration"
            or leaf.get("nodeIdentifier") != plans[0]["configurationId"]
            or leaf.get("nodeIdentifierURL") != url
            or leaf.get("result") != "Passed" or leaf.get("durationInSeconds") != duration
            or leaf.get("children", []) != [] or leaf.get("testFailures", []) != []):
        return None
    return {
        "testIdentifier": url, "arguments": [], "actualPassedConfigurationLeaves": 1,
        "device": actual_devices[0], "durationSeconds": duration,
        "detailPath": entry["path"], "detailSHA256": entry["sha256"],
        "schemaQualification": "Actual same-case/device terminal Passed Test Plan Configuration; no invented Test Case Run.",
    }


def detail_requests(results):
    """Use actual Apple node identifiers, never invent parameterized test IDs."""
    identifiers = []
    for case in nodes(results.get("testNodes", [])):
        if case.get("nodeType") != "Test Case":
            continue
        identity = case.get("nodeIdentifierURL")
        chosen = [s for s in SELECTORS if full_selector_matches(identity, s)]
        if not chosen:
            continue
        identifiers.append(identity)
        if any(any(arguments for arguments in EXPECTED_ARGUMENTS[selector]) for selector in chosen):
            for child in nodes(case.get("children", [])):
                if child.get("nodeType") in {"Arguments", "Test Case", "Test Case Run"}:
                    actual = child.get("nodeIdentifierURL")
                    if any(full_selector_matches(actual, selector) for selector in chosen):
                        identifiers.append(actual)
    result = list(dict.fromkeys(x for x in identifiers if isinstance(x, str) and x))
    require(len(result) <= len(SELECTORS) + 3 * EXPECTED_INVOCATIONS,
            "Unexpected result expansion; retain raw results for review")
    return result


def scalar_argument(value):
    # Xcode27.2 supplies arguments[].value as a display string. Decode only
    # JSON scalar strings/bools; unknown layouts stay unproved.
    if not isinstance(value, str):
        return None
    candidate = value.strip()
    try:
        decoded = json.loads(candidate)
    except (json.JSONDecodeError, ValueError):
        decoded = candidate
    return decoded if type(decoded) in (str, bool) else None


def argument_identity(arguments):
    # Keep Bool distinct from integers; Python otherwise compares False == 0.
    return tuple((type(value).__name__, value) for value in arguments)


def obligation_key(selector, arguments):
    return selector + (" " + json.dumps(list(arguments), ensure_ascii=False, separators=(",", ":"))
                       if arguments else "")



def parameterized_argument_leaves(results, entry, selector, expected_device):
    """Join real Xcode Arguments execution leaves; never a parent Passed label."""
    document = entry.get("document")
    signatures = {
        SELECTORS[1]: (("input", "Swift.String"),),
        SELECTORS[2]: (("input", "Swift.String"),),
        SELECTORS[3]: (("input", "Swift.String"),),
        SELECTORS[8]: (("nativeMatchesRequest", "Swift.Bool"),),
        SELECTORS[9]: (("reason", "AI_HLYTests.NativeComposerLineSizingTests.IneligibleSelectionFocus"),),
        SELECTORS[14]: (("switchOwner", "Swift.Bool"),),
        SELECTORS[15]: (("clearOriginal", "Swift.Bool"),),
        SELECTORS[34]: (("rightToLeft", "Swift.Bool"),),
    }
    signature = signatures.get(selector)
    if (not signature or entry.get("exitCode") != 0 or not isinstance(document, dict)
            or not isinstance(results, dict) or not isinstance(expected_device, str)
            or not expected_device or document.get("testResult") != "Passed"
            or document.get("testFailures", []) != []):
        return []
    url = document.get("testIdentifierURL")
    if (not full_selector_matches(url, selector)
            or entry.get("requestedActualIdentifier") != url):
        return []
    parsed = urllib.parse.urlsplit(url)
    if (parsed.scheme != "test" or parsed.netloc != "com.apple.xcode"
            or parsed.query or parsed.fragment):
        return []
    actual_devices, tree_devices = document.get("devices"), results.get("devices")
    plans = document.get("testPlanConfigurations")
    if (not isinstance(actual_devices, list) or len(actual_devices) != 1
            or not isinstance(actual_devices[0], dict) or actual_devices != tree_devices
            or actual_devices[0].get("deviceId") != expected_device
            or not isinstance(plans, list) or len(plans) != 1
            or not isinstance(plans[0], dict) or plans != results.get("testPlanConfigurations")
            or not isinstance(plans[0].get("configurationId"), str)
            or not plans[0]["configurationId"]):
        return []
    cases = [case for case in nodes(results.get("testNodes", []))
             if case.get("nodeType") == "Test Case" and case.get("nodeIdentifierURL") == url]
    if len(cases) != 1:
        return []
    case = cases[0]
    duration = document.get("durationInSeconds")
    expected = {argument_identity(values) for values in EXPECTED_ARGUMENTS[selector]}
    runs, leaves = document.get("testRuns"), case.get("children")
    if (case.get("result") != "Passed"
            or case.get("nodeIdentifier") != document.get("testIdentifier")
            or case.get("testFailures", []) != []
            or type(duration) not in (int, float) or not math.isfinite(duration) or duration <= 0
            or case.get("durationInSeconds") != duration
            or document.get("testDescription") != f"Test case with {len(expected)} runs"
            or not isinstance(runs, list) or not isinstance(leaves, list)
            or len(runs) != len(expected) or len(leaves) != len(expected)):
        return []
    by_url = {}
    for leaf in leaves:
        leaf_url = leaf.get("nodeIdentifierURL") if isinstance(leaf, dict) else None
        if (not isinstance(leaf_url, str) or not leaf_url.startswith(url + "?args=")
                or not re.fullmatch(r"args=[0-9a-f]{64}", urllib.parse.urlsplit(leaf_url).query)
                or urllib.parse.urlsplit(leaf_url).fragment or leaf_url in by_url):
            return []
        by_url[leaf_url] = leaf
    observed, seen_values, seen_urls = [], set(), set()
    for run in runs:
        if not isinstance(run, dict):
            return []
        run_url = run.get("nodeIdentifierURL")
        leaf = by_url.get(run_url)
        elapsed = run.get("durationInSeconds")
        if (not isinstance(leaf, dict) or run_url in seen_urls
                or run.get("nodeType") != "Arguments" or leaf.get("nodeType") != "Arguments"
                or run.get("result") != "Passed" or leaf.get("result") != "Passed"
                or run.get("testFailures", []) != [] or leaf.get("testFailures", []) != []
                or leaf.get("children", []) != []
                or type(elapsed) not in (int, float) or not math.isfinite(elapsed) or elapsed <= 0
                or leaf.get("durationInSeconds") != elapsed or leaf.get("name") != run.get("name")):
            return []
        children = run.get("children")
        if (not isinstance(children, list) or len(children) != 1
                or not isinstance(children[0], dict)
                or children[0].get("nodeType") != "Arguments"
                or children[0].get("name") != "Arguments"):
            return []
        values = children[0].get("children")
        if not isinstance(values, list) or len(values) != len(signature):
            return []
        arguments = []
        for value, (name, swift_type) in zip(values, signature):
            if (not isinstance(value, dict) or value.get("nodeType") != "Test Value"
                    or value.get("details") != swift_type or value.get("children", []) != []
                    or not isinstance(value.get("name"), str)
                    or not value["name"].startswith(name + " : ")):
                return []
            display = value["name"][len(name + " : "):]
            if swift_type == "AI_HLYTests.NativeComposerLineSizingTests.IneligibleSelectionFocus":
                # Exact declared enum cases; the test file remains a contract source guard.
                decoded = {".interactionDisabled": "interactionDisabled",
                           ".readOnly": "readOnly", ".detached": "detached"}.get(display)
                if decoded is None:
                    return []
            else:
                try:
                    decoded = json.loads(display)
                except (json.JSONDecodeError, ValueError):
                    return []
                if ((swift_type == "Swift.Bool" and type(decoded) is not bool)
                        or (swift_type == "Swift.String" and type(decoded) is not str)):
                    return []
            arguments.append(decoded)
        identity = argument_identity(arguments)
        if identity not in expected or identity in seen_values:
            return []
        seen_values.add(identity)
        seen_urls.add(run_url)
        observed.append({
            "testIdentifier": run_url, "caseIdentifier": url, "arguments": arguments,
            "actualPassedArgumentExecutionLeaves": 1, "device": actual_devices[0],
            "configurationId": plans[0]["configurationId"], "durationSeconds": elapsed,
            "detailPath": entry["path"], "detailSHA256": entry["sha256"],
            "schemaQualification": "Exact result leaf and detail run URL/duration/typed values on the one owned device/configuration; no parent-only credit.",
        })
    return observed if seen_values == expected and seen_urls == set(by_url) else []


def selected_pass_observations(results, details, expected_device=None):
    """Additional evidence; original verifier and actual xcode exit remain required.

    Original typed Test Case Run evidence is retained. The observed parameterized
    Arguments leaf schema additionally requires a full result/detail, typed-value,
    duration, owned-device and configuration join. Ordinary cases keep their exact
    terminal configuration leaf. Unknown or contradictory detail stays unproved.
    """
    observed = {}
    for entry in details:
        document = entry.get("document")
        if entry.get("exitCode") != 0 or not isinstance(document, dict):
            continue
        identity = document.get("testIdentifierURL")
        if document.get("testResult") != "Passed" or document.get("testFailures", []) != []:
            continue
        chosen = [selector for selector in SELECTORS if full_selector_matches(identity, selector)]
        if len(chosen) != 1:
            continue
        ordinary_selector = chosen[0]
        if not isinstance(document.get("testRuns", []), list):
            continue
        actual_run_nodes = [n for n in nodes(document.get("testRuns", []))
                            if n.get("nodeType") == "Test Case Run"]
        if EXPECTED_ARGUMENTS[ordinary_selector] != ((),) and not actual_run_nodes:
            for leaf in parameterized_argument_leaves(results, entry, ordinary_selector, expected_device):
                observed.setdefault(obligation_key(ordinary_selector, leaf["arguments"]), []).append(leaf)
            continue
        if EXPECTED_ARGUMENTS[ordinary_selector] == ((),) and not actual_run_nodes:
            leaf = ordinary_configuration_leaf(results, entry, ordinary_selector, expected_device)
            if leaf is not None:
                observed.setdefault(obligation_key(ordinary_selector, ()), []).append(leaf)
            continue
        runs = [n for n in nodes(document.get("testRuns", []))
                if n.get("nodeType") == "Test Case Run"]
        if not runs or any(n.get("result") != "Passed" for n in runs):
            continue
        raw_arguments = document.get("arguments", [])
        if not isinstance(raw_arguments, list) or any(not isinstance(x, dict) for x in raw_arguments):
            continue
        arguments = tuple(scalar_argument(x.get("value")) for x in raw_arguments)
        if any(value is None for value in arguments):
            continue
        for selector in SELECTORS:
            if not matches_selector(identity, selector):
                continue
            expected = EXPECTED_ARGUMENTS[selector]
            if argument_identity(arguments) not in {argument_identity(values) for values in expected}:
                continue
            key = obligation_key(selector, arguments)
            observed.setdefault(key, []).append({
                "testIdentifier": identity,
                "arguments": list(arguments),
                "actualPassedRunNodes": len(runs),
                "detailPath": entry["path"],
                "detailSHA256": entry["sha256"],
            })
    expected = [obligation_key(selector, values) for selector in SELECTORS
                for values in EXPECTED_ARGUMENTS[selector]]
    missing = [key for key in expected if not observed.get(key)]
    return {
        "status": "FIFTY_FIVE_SELECTED_COMPOSER_OBLIGATIONS_OBSERVED_PASS" if not missing else "UNPROVED",
        "requiredObligations": expected,
        "passedObligationCount": len(expected) - len(missing),
        "missing": missing,
        "observations": observed,
        "qualification": "Actual full-target Apple details: typed argument-specific run nodes or strictly joined Arguments execution leaves, and exact ordinary case/device/configuration leaves. No suite-parent or source-only credit.",
    }


def layout(repository, run_id, attempt):
    repository = Path(repository)
    base = repository / "build/HanlinSDKComposerUnitAcceptance-740b351a"
    return {
        "repository": repository,
        "base": base,
        "derived": base / "DerivedData",
        "packages": OWNED_SOURCE_CACHE,
        "log": base / ("run-" + run_id + "-" + str(attempt)),
    }


def environment(run_id, attempt, source):
    require(not any(k in os.environ for k in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT"))
            and os.environ.get("GITHUB_ACTIONS", "").lower() != "true",
            "Local controller cannot relabel a GitHub Actions identity")
    env = dict(os.environ)
    env.update(
        DEVELOPER_DIR=DEVELOPER, PYTHONDONTWRITEBYTECODE="1", GIT_OPTIONAL_LOCKS="0",
        HANLIN_LOCAL_RUN_ID=run_id, HANLIN_LOCAL_RUN_ATTEMPT=str(attempt),
        HANLIN_LOCAL_SOURCE_SHA=source,
        PATH=NODE_DIRECTORY + ":/opt/homebrew/opt/python@3.12/libexec/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",
    )
    return env


def planned_commands(repository, run_id, attempt, import_settings):
    paths = layout(repository, run_id, attempt)
    log, derived = paths["log"], paths["derived"]
    current = [PYTHON, "-B", "Scripts/CI/current_unit_xctestrun.py"]
    common = ["--repository", str(repository), "--derived-data", str(derived),
              "--log-dir", str(log), "--configuration", "Debug", "--selectors", COMMA_SELECTORS]
    return {
        "descriptorPrepare": [*current, "prepare", *common],
        "buildForTesting": [
            "xcodebuild", "-project", "AI_HLY.xcodeproj", "-scheme", "AI_HLY",
            "-configuration", "Debug", "-destination", "generic/platform=iOS Simulator",
            "-derivedDataPath", str(derived), "-clonedSourcePackagesDirPath", str(paths["packages"]),
            "-resultBundlePath", str(log / "SimulatorBuildResult.xcresult"), "-jobs", "2",
            "-showBuildTimingSummary", "-skipPackagePluginValidation", "-skipMacroValidation",
            "-onlyUsePackageVersionsFromResolvedFile",
            *import_settings,
            "IPHONEOS_DEPLOYMENT_TARGET=27.0", "ARCHS=arm64", "ONLY_ACTIVE_ARCH=YES",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) HANLIN_TESTING",
            *("-only-testing:" + s for s in SELECTORS), "build-for-testing",
        ],
        "descriptorSeal": [*current, "seal", *common],
        "descriptorAdmit": [*current, "admit", *common, "--simulator-udid", "ACTUAL_OWNED_DEVICE_UUID"],
        "originalTestRunner": [
            "xcodebuild", "test-without-building", "-xctestrun", "ACTUAL_ORIGINAL_ADMITTED_MANIFEST",
            "-destination", "platform=iOS Simulator,id=ACTUAL_OWNED_DEVICE_UUID",
            "-resultBundlePath", str(log / "DownstreamTestsResult.xcresult"),
            "-parallel-testing-enabled", "NO", "-test-timeouts-enabled", "YES",
            "-maximum-test-execution-time-allowance", "300",
            *("-only-testing:" + s for s in SELECTORS),
        ],
        "originalCompletenessVerifier": [
            PYTHON, "-B", "Scripts/CI/verify_selected_tests.py", "--results",
            str(log / "08-downstream-unit-test-results.json"), "--selectors", COMMA_SELECTORS],
    }


def make_plan(args, contract):
    paths = layout(args.repository, args.run_id, args.attempt)
    return {
        "status": "PREPARED_OPERATIONAL_CONTROLLER_NOT_NATIVE_ACCEPTANCE",
        "source": args.source_sha, "runProvider": "local-mac", "runID": args.run_id,
        "runAttempt": str(args.attempt), "selectors": list(SELECTORS), "requiredInvocations": EXPECTED_INVOCATIONS,
        "configuration": "Debug", "scheme": "AI_HLY", "schemeSuppliedHostEnvironment": "HANLIN_UNIT_TEST_HOST=1",
        "paths": {k: str(v) for k, v in paths.items()},
        "sourceContractSHA256": sha(CONTRACT),
        "manualAllowance": contract["manualAllowance"],
        "commands": planned_commands(args.repository, args.run_id, args.attempt,
            contract["originalImporterSettingsForUnitWorkspace"]),
        "phases": {
            "build": "Prepared payload preflight; original strict resolver and diagnostics producer; original Debug headers/A2UI; descriptor prepare, bounded original full app BFT, seal.",
            "test": "Verify same sealed source/toolchain/selectors/products; original new local owned simulator and boot receipts; admit/calendar adapter; original exact test command/completeness verifier; actual 55-obligation argument/configuration observations; targeted owned shutdown.",
        },
        "bounds": {"controllerSeconds": args.max_seconds, "originalBFTSeconds": 1800,
                   "originalTestSeconds": 1200, "originalOtherCommandSeconds": 120,
                   "sentinelRequiredTimeoutSeconds": 3600},
        "resourceForecast": {"incrementalGiB": args.need_gib, "marginGiB": args.margin_gib,
                             "qualifiedByThisPlan": False},
        "prerequisites": [
            "Root/A admit actual host capacity and writer ownership after the current product/release custody window.",
            "Use the root-authorized current workspace at its final reviewed prepared commit, with original qualified native binaries, Node/Python tooling, HostZIP and Config; this controller never clones, installs dependencies or invents payloads.",
            "Use only the exact retained root-owned b394 source cache after canonical path, historical pin, manager retention and live lease-overlap checks; original strict resolve still qualifies the current package graph.",
            "The sole planned tracked generated resource is written by original write_diagnostics_build_provenance.py before descriptor prepare; its exact bytes/diff are bound at every phase.",
            "A cold full Debug app/test target build remains substantial; filtering forty-three selectors does not make compilation a small fixture host.",
        ],
        "actualNativeActions": "NOT_RUN",
    }


class Controller:
    def __init__(self, args, contract):
        self.args, self.contract = args, contract
        self.paths = layout(args.repository, args.run_id, args.attempt)
        self.repo, self.log = self.paths["repository"], self.paths["log"]
        self.started = time.monotonic()
        self.lock = None
        self.device = None
        self.owns_log = False
        self.process_closure_blocked = False
        self.modules = {}
        self.state = {
            "schemaVersion": 1, "phase": args.phase, "started": utc(), "controllerPID": os.getpid(),
            "source": args.source_sha, "runProvider": "local-mac", "runID": args.run_id,
            "runAttempt": str(args.attempt), "configuration": "Debug", "scheme": "AI_HLY",
            "selectors": list(SELECTORS), "requiredInvocations": EXPECTED_INVOCATIONS, "commands": [],
            "managedWrapperInvoked": False,
            "mode": "original-allowed-manual-checkout-build-route",
            "status": "STARTING",
        }
        self.state_path = self.log / ("controller-" + args.phase + ".json")

    def save(self):
        atomic(self.state_path, self.state)

    def git(self, *arguments):
        return subprocess.check_output(["git", *arguments], cwd=self.repo, text=True,
                                       stderr=subprocess.STDOUT, timeout=120).strip()

    def remaining(self):
        require(time.monotonic() - self.started < self.args.max_seconds,
                "Controller deadline reached; no next action admitted")
        return self.args.max_seconds - (time.monotonic() - self.started)

    def authenticate(self):
        require(sys.platform == "darwin", "Actual Apple host required")
        require(os.getuid() == 501 and os.geteuid() == 501, "Run as the actual m1 owner")
        require(str(self.repo).startswith("/Users/m1/builds/")
                and self.repo == self.repo.resolve(strict=True), "Actual nonsymlink owned workspace required")
        require(self.repo == UNIT_WORKSPACE and self.repo not in PRODUCTION_WORKSPACES,
                "Only the root-authorized current unit workspace is admitted; other workspaces remain excluded")
        require(self.args.source_sha == self.contract["source"] == SOURCE,
                "Source differs from the reviewed composer contract; requalify explicitly")
        require(self.git("rev-parse", "HEAD") == self.args.source_sha, "Live source differs")
        changed = self.git("diff", "--name-only", "HEAD", "--", ".").splitlines()
        require(set(changed) <= {GENERATED_PROVENANCE}, "Original implementation/build inputs are modified")
        for relative, expected in self.contract["sourceFiles"].items():
            path = self.repo / relative
            require(path.is_file() and sha(path) == expected, "Original contract source changed: " + relative)
            require(path.read_bytes() == subprocess.check_output(
                ["git", "show", "HEAD:" + relative], cwd=self.repo, timeout=30),
                "Original contract file differs from commit: " + relative)
        manager = MANAGER_DIRECTORY / "mac_storage.py"
        require(sha(manager) == self.contract["managerSHA256"], "Original storage manager changed")
        require("use manual legacy command only when necessary" in manager.read_text(),
                "Original manual allowance no longer present")
        tree = ET.parse(self.repo / "AI_HLY.xcodeproj/xcshareddata/xcschemes/AI_HLY.xcscheme")
        action = tree.find("TestAction")
        require(action is not None and action.get("buildConfiguration") == "Debug",
                "Original Debug test action changed")
        env = action.find("EnvironmentVariables")
        require(env is not None and any(e.get("key") == "HANLIN_UNIT_TEST_HOST"
                and e.get("value") == "1" and e.get("isEnabled") == "YES" for e in env),
                "Original scheme does not supply HOST1")
        for path in (self.paths["base"], self.paths["derived"], self.log):
            require(path.resolve().is_relative_to(self.repo / "build") and path == path.resolve(),
                    "Manual output escapes actual checkout/build")
        cache = self.paths["packages"]
        cache_state = cache / "workspace-state.json"
        require(cache == OWNED_SOURCE_CACHE and cache.is_dir() and not cache.is_symlink()
                and cache == cache.resolve(strict=True),
                "Only the exact canonical owned source cache is admitted")
        require(cache_state.is_file() and not cache_state.is_symlink()
                and cache_state == cache_state.resolve(strict=True),
                "Owned source-cache state is absent or aliased")
        node = Path(NODE_DIRECTORY, "node")
        require(node.is_file() and not node.is_symlink() and node == node.resolve(strict=True)
                and sha(node) == NODE_SHA256,
                "Original qualified Node24.5 executable changed")
        if self.args.phase == "build":
            require(not self.log.exists(), "Build invocation log already exists; use a new real attempt")
        else:
            require(self.log.is_dir() and not self.state_path.exists(),
                    "Original build evidence required; a test invocation cannot be overwritten")
        os.environ.update(environment(self.args.run_id, self.args.attempt, self.args.source_sha))
        os.chdir(self.repo)
        sys.path[:0] = [str(MANAGER_DIRECTORY), str(self.repo / "Scripts/CI"),
                        str(self.repo / "Scripts/CI/SimulatorAcceptance"),
                        str(self.repo / "Scripts/CI/IntegrationValidation")]
        for name in ("mac_storage", "execution", "current_unit_xctestrun",
                     "owned_simulator_receipts", "run_cache_app_native", "native_metadata_tooling",
                     "simulator_test_allowance"):
            self.modules[name] = importlib.import_module(name)
        identity = self.modules["owned_simulator_receipts"].simulator_run_from_environment()
        require(identity["run_provider"] == "local-mac", "Actual local run identity required")
        self.state["originalRunIdentity"] = identity
        self.state["originalXcodeIdentity"] = self.modules["current_unit_xctestrun"].current_xcode_identity(self.repo)
        require(self.state["originalXcodeIdentity"]["xcode_version"].startswith("Xcode 27.2\n"),
                "Prepared native input requires the reviewed stable Xcode27.2")
        m = self.modules["mac_storage"]
        m.init()
        plan = m.plan(argparse.Namespace(workspace=str(self.repo), project="hanlin-ai",
                    profile="original-23-unit-debug-f0c3921f", dependency_file=[]))
        self.lock = (m.STATE / "locks" / plan["workspace_lock_key"]).open("a")
        fcntl.flock(self.lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        live = [x for x in m.leases() if Path(x.get("workspace", "")).resolve() == self.repo]
        require(not live, "An original managed writer already owns this workspace")
        cache_pin = cache / ".storage-pin"
        require(cache_pin.is_file() and not cache_pin.is_symlink()
                and cache_pin == cache_pin.resolve(strict=True)
                and sha(cache_pin) == SOURCE_CACHE_PIN_SHA256,
                "Original owned source-cache retention pin changed")
        cache_custody = json.loads(cache_pin.read_text())
        require(cache_custody.get("owner") == CONVERSATION
                and cache_custody.get("conversation_id") == CONVERSATION
                and cache_custody.get("job_key") == "b394a9edf68c6e507be59fea"
                and cache_custody.get("source_sha") == "e25acf008c7c2c16db853e0ccf1bc11ccb2a6ab8"
                and cache_custody.get("retentionOnly") is True
                and cache_custody.get("activeProcessClaim") is False,
                "Historical source-cache ownership differs; do not relabel it")
        require(m.pinned(cache), "Original manager does not recognize source-cache retention")
        checked_leases = m.leases()
        for lease in checked_leases:
            for key in ("workspace", "derived", "sources", "packages"):
                value = lease.get(key)
                if value is None or value == "":
                    continue
                require(isinstance(value, str) and Path(value).is_absolute(),
                        "Active original lease has an unqualified path: " + key)
                candidate = Path(value).resolve()
                require(not m.within(candidate, cache) and not m.within(cache, candidate),
                        "An active original lease overlaps the selected source cache: " + key)
        self.state["ownedSourceCacheCustody"] = {
            "path": str(cache), "pin": str(cache_pin), "pinSHA256": sha(cache_pin),
            "historicalSourceSHA": cache_custody["source_sha"],
            "ownerConversation": CONVERSATION,
            "workspaceStateSHA256AtEntry": sha(cache_state),
            "originalManagerRecognizesRetention": True,
            "activeLeaseOverlapRejected": True,
            "originalLiveLeaseRecordsChecked": len(checked_leases),
            "qualification": "Current retained source-cache custody; historical pin is preserved. Original strict resolver and current native gates still qualify dependencies and products.",
        }
        free = m.free()
        require(free >= int((self.args.need_gib + self.args.margin_gib) * 1024**3),
                "Actual free bytes do not satisfy this phase's declared capacity floor")
        self.state["capacity"] = {
            "availableBytes": free, "incrementalEstimateGiB": self.args.need_gib,
            "marginGiB": self.args.margin_gib, "observedAt": utc(),
            "coordination": "Execution invoked only in root/A-admitted slot; no allocation inferred from this file.",
        }
        self.state["canonicalWorkspaceLock"] = plan["workspace_lock_key"]
        self.state["managerPlanForLockIdentityOnly"] = plan
        self.state["actualManualDerivedData"] = str(self.paths["derived"])
        self.state["manualAllowance"] = self.contract["manualAllowance"]
        self.log.mkdir(parents=True, exist_ok=self.args.phase == "test")
        self.owns_log = True
        pin = self.repo / "build/.storage-pin"
        if pin.exists():
            existing = json.loads(pin.read_text())
            require(existing.get("conversation_id") == CONVERSATION
                    and existing.get("workspace") == str(self.repo),
                    "Existing retention marker belongs to another owner; do not relabel")
            created = False
        else:
            atomic(pin, {"conversation_id": CONVERSATION, "workspace": str(self.repo),
                         "created_utc": utc(), "purpose": "Retain original unit preparation/products and evidence across genuine bounded build/test phases.",
                         "custodian": "/root", "release_condition": "Root explicitly releases after accepted unit evidence/partial build custody.",
                         "asserts_active_process": False})
            created = True
        require(m.pinned(self.paths["derived"]), "Original manager does not recognize own retention")
        self.state["retention"] = {"path": str(pin), "sha256": sha(pin), "createdThisPhase": created}
        self.state["status"] = "ADMITTED_MANUAL_PHASE"
        self.save()

    def run(self, name, arguments, *, log_name=None, allow_failure=False, stream=False, cleanup=False):
        execution = self.modules["execution"]
        require(not self.process_closure_blocked, "Unresolved original process group blocks further commands")
        remaining = 120 if cleanup else self.remaining()
        original_limit = execution.deadline(arguments)
        require(remaining >= min(original_limit, 30) + 30, "Insufficient bounded time for next original action")
        output = self.log / (log_name or name + ".stdout.log")
        error = self.log / (name + ".stderr.log")
        process_path = output.with_suffix(output.suffix + ".process.json")
        require(not output.exists() and not error.exists() and not process_path.exists(),
                "Refusing to overwrite actual command evidence")
        row = {"name": name, "argv": [str(x) for x in arguments], "started": utc(),
               "status": "DISPATCHING", "stdout": str(output)}
        self.state["commands"].append(row)
        self.save()
        try:
            if stream:
                require(remaining >= original_limit + 30,
                        "Original native deadline cannot fit remaining bounded phase")
                code = execution.logged([str(x) for x in arguments], output, env=os.environ.copy())
                proof = json.loads(process_path.read_text())
                value = subprocess.CompletedProcess(arguments, code, "", "")
            else:
                value, proof = execution.captured([str(x) for x in arguments],
                    timeout_seconds=min(original_limit, remaining - 30))
                output.write_text(value.stdout)
                error.write_text(value.stderr)
                atomic(process_path, proof)
        except BaseException as error:
            termination = getattr(error, "termination", None)
            if process_path.is_file():
                try:
                    termination = json.loads(process_path.read_text()).get("termination")
                except (ValueError, OSError):
                    pass
            proved = isinstance(termination, dict) and termination.get("owned_group_status") == "CONFIRMED_EMPTY" and termination.get("owned_process_group_empty") is True
            self.process_closure_blocked = not proved
            row.update(status="INTERRUPTED_CLOSED" if proved else "CLOSURE_UNPROVED", error=repr(error), termination=termination)
            self.save()
            raise
        row.update(status="CLOSED", exitCode=value.returncode, finished=utc(),
                   processReceipt=str(process_path), processReceiptSHA256=sha(process_path))
        self.save()
        termination = proof.get("termination", {})
        proved = termination.get("owned_group_status") == "CONFIRMED_EMPTY" and termination.get("owned_process_group_empty") is True
        self.process_closure_blocked = not proved
        row["originalGroupClosureProved"] = proved
        self.save()
        require(proved, "Original child process-group closure is unresolved")
        require(not proof.get("timed_out"), "Original command timed out")
        if not allow_failure:
            require(value.returncode == 0, "Original command failed: " + name)
        return value

    def required_prepared_inputs(self):
        required = [
            "Config.xcconfig", "AI_HLY/RuntimeHostResources.zip",
            "build/nativescript-metadata-tool/provenance.json",
            "build/nativescript-metadata-tool/bin/objc-metadata-generator",
            "Scripts/NativeScript/node_modules/@nativescript/ios/package.json",
            "Vendor/NodeMobile/NodeMobile.xcframework/Info.plist",
            "Vendor/Python/Python.xcframework/Info.plist",
            "Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework/Info.plist",
            "Packages/HanlinNativeScriptRuntime/Artifacts/NSCWinterTC.xcframework/Info.plist",
            "Packages/HanlinNativeScriptRuntime/Artifacts/TNSWidgets.xcframework/Info.plist",
            "Packages/HanlinExpoRuntime/Artifacts/ExpoUI.xcframework/Info.plist",
        ]
        absent = [p for p in required if not (self.repo / p).is_file()]
        require(not absent, "Complete original qualified preparation first; missing: " + ", ".join(absent))
        cache_state = self.paths["packages"] / "workspace-state.json"
        require(cache_state.is_file() and not cache_state.is_symlink()
                and cache_state == cache_state.resolve(strict=True),
                "Complete original preparation first; owned source-cache state is missing or aliased")
        require(Path(NODE_DIRECTORY, "node").is_file(), "Original pinned Node24.5 executable unavailable")
        self.state["preparedInputReadiness"] = {"requiredPathsPresent": required + [str(cache_state)],
            "qualification": "Presence only; original raw Host and metadata inspection below own validation."}
        self.save()
        self.run("original-host-validate", [PYTHON, "-B", "Scripts/Runtime/runtime_host_archive.py",
                 "validate", self.repo / "AI_HLY/RuntimeHostResources.zip"])
        probe = ("import json,sys; from pathlib import Path; "
                 "sys.path.insert(0,str(Path.cwd()/'Scripts/CI/IntegrationValidation')); "
                 "from native_metadata_tooling import inspect_tooling; "
                 "print(json.dumps(inspect_tooling(Path.cwd()),sort_keys=True))")
        self.run("original-metadata-inspection", [PYTHON, "-B", "-c", probe])

    def unit_command(self, action, simulator=None):
        command = [PYTHON, "-B", "Scripts/CI/current_unit_xctestrun.py", action,
                   "--repository", self.repo, "--derived-data", self.paths["derived"],
                   "--log-dir", self.log, "--configuration", "Debug", "--selectors", COMMA_SELECTORS]
        if simulator:
            command += ["--simulator-udid", simulator]
        return command

    def build(self):
        self.required_prepared_inputs()
        self.run("original-manifest-check", [PYTHON, "-B", "Scripts/SDK/generate_manifest.py", "--check"])
        self.run("original-project-check", [PYTHON, "-B", "Scripts/SDK/update_project.py", "--check"])
        lock = self.repo / "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        lock_before = sha(lock)
        self.run("original-strict-resolve", [
            "xcodebuild", "-project", "AI_HLY.xcodeproj", "-scheme", "AI_HLY",
            "-resolvePackageDependencies", "-clonedSourcePackagesDirPath", self.paths["packages"],
            "-onlyUsePackageVersionsFromResolvedFile", "-skipPackagePluginValidation", "-skipMacroValidation"])
        require(sha(lock) == lock_before, "Resolver changed original lock; review/commit before a new attempt")
        require(set(self.git("diff", "--name-only", "HEAD", "--", ".").splitlines()) <= {GENERATED_PROVENANCE},
                "Resolver changed tracked source/locks; review/commit before a new attempt")
        self.run("original-diagnostics-provenance", [
            PYTHON, "-B", "Scripts/CI/write_diagnostics_build_provenance.py",
            "--retain-safe-lock", self.log / "Resolved-Package.resolved"])
        original = self.repo / GENERATED_PROVENANCE
        shutil.copyfile(original, self.log / "06-diagnostics-build-provenance.json")
        self.state["originalGeneratedDiagnosticResource"] = {
            "path": GENERATED_PROVENANCE, "sha256": sha(original),
            "producer": "Scripts/CI/write_diagnostics_build_provenance.py",
        }
        self.save()
        self.run("original-debug-modular-headers", [
            PYTHON, "-B", "Scripts/CI/stage_modular_headers.py",
            "--source-packages-path", self.paths["packages"],
            "--expo-artifacts-path", self.repo / "Packages/HanlinExpoRuntime/Artifacts",
            "--derived-data-path", self.paths["derived"], "--configuration", "Debug"])
        self.run("original-a2ui-generation", [
            PYTHON, "-B", "Scripts/CI/stage_a2ui_schemas.py",
            "--source-packages-path", self.paths["packages"],
            "--derived-data-path", self.paths["derived"], "--evidence", self.log / "a2ui-generation"])
        self.run("06-unit-xctestrun-prepare", self.unit_command("prepare"))
        settings = self.modules["run_cache_app_native"].original_import_settings()
        require("ENABLE_TESTABILITY=YES" in settings, "Original unit importer/testability settings changed")
        require(settings == self.contract["originalImporterSettingsForUnitWorkspace"],
                "Original workflow importer settings differ from the reviewed concrete command")
        command = planned_commands(self.repo, self.args.run_id, self.args.attempt, settings)["buildForTesting"]
        self.state["actualOriginalBuildArguments"] = command
        self.save()
        self.run("original-build-for-testing", command, log_name="06-xcodebuild-simulator.log", stream=True)
        self.run("06-unit-xctestrun-seal", self.unit_command("seal"))
        receipt = self.log / "06-current-unit-xctestrun.json"
        self.state.update(status="ORIGINAL_UNIT_PRODUCTS_SEALED_NOT_EXECUTED",
                          originalSealSHA256=sha(receipt))
        self.save()

    def collect_results(self, bundle):
        result = self.run("08-xcresult-tests", [
            "xcrun", "xcresulttool", "get", "test-results", "tests", "--path", bundle])
        raw = self.log / "08-downstream-unit-test-results.json"
        raw.write_text(result.stdout)
        results = json.loads(result.stdout)
        self.run("08-original-selected-completeness", [
            PYTHON, "-B", "Scripts/CI/verify_selected_tests.py",
            "--results", raw, "--selectors", COMMA_SELECTORS])
        details = []
        for number, actual in enumerate(detail_requests(results), 1):
            value = self.run("08-test-details-" + str(number).zfill(2), [
                "xcrun", "xcresulttool", "get", "test-results", "test-details",
                "--path", bundle, "--test-id", actual], allow_failure=True)
            path = self.log / ("08-test-details-" + str(number).zfill(2) + ".stdout.log")
            document = None
            if value.returncode == 0:
                try:
                    document = json.loads(value.stdout)
                except json.JSONDecodeError:
                    pass
            details.append({"requestedActualIdentifier": actual, "exitCode": value.returncode,
                            "path": str(path), "sha256": sha(path), "document": document})
        observation = selected_pass_observations(results, details, expected_device=self.device)
        atomic(self.log / "08-original-composer-55-obligations.json", observation)
        self.state["caseObservation"] = observation
        self.save()
        require(not observation["missing"],
                "Every declared composer/layout/hosting argument and unparameterized case must be proven; retain raw evidence")

    def test(self):
        previous_path = self.log / "controller-build.json"
        previous = json.loads(previous_path.read_text())
        require(previous.get("status") == "ORIGINAL_UNIT_PRODUCTS_SEALED_NOT_EXECUTED"
                and previous.get("source") == self.args.source_sha
                and previous.get("runID") == self.args.run_id
                and previous.get("runAttempt") == str(self.args.attempt)
                and previous.get("workspaceLockReleased") is True
                and previous.get("originalExecutionGroupsClosed") is True,
                "Same original successful closed build phase is required")
        require(not self.modules["mac_storage"].alive(previous.get("controllerPID")),
                "Previous build controller is still alive; no overlapping phase")
        admission = self.modules["current_unit_xctestrun"]
        context = admission.build_context(self.repo, self.paths["derived"] / "Build/Products",
                                         self.log, "Debug", COMMA_SELECTORS)
        admission.read_receipt(self.log, context, "SEALED")
        identity = self.state["originalRunIdentity"]
        selected = self.run("08-original-create-owned-simulator", [
            PYTHON, "-B", "Scripts/CI/select_installed_simulator.py",
            "--output", self.log / "verified-simulator-environment.json",
            "--selectors", COMMA_SELECTORS, "--create-owned", identity["name"], "--tsv"])
        simulator = selected.stdout.strip().split("\t")[0].upper()
        require(re.fullmatch(r"[A-F0-9]{8}(?:-[A-F0-9]{4}){3}-[A-F0-9]{12}", simulator) is not None,
                "Original selector did not return an actual UUID")
        (self.log / "simulator-udid.txt").write_text(simulator + "\n")
        ownership = self.modules["owned_simulator_receipts"]
        owner = ownership.verify_owned_simulator_creation(
            self.log, self.args.run_id, str(self.args.attempt), run_provider="local-mac")
        require(owner["simulator"] == simulator, "Created simulator receipt mismatch")
        self.device = simulator
        self.state["actualOwnedSimulator"] = owner
        self.save()
        self.run("08-original-targeted-boot", ["xcrun", "simctl", "boot", simulator])
        boot = self.run("08-original-targeted-bootstatus",
                        ["xcrun", "simctl", "bootstatus", simulator, "-b"])
        ownership.record_owned_boot(self.log, simulator, boot)
        admitted = self.run("08-current-unit-admit", self.unit_command("admit", simulator))
        manifest = Path(admitted.stdout.strip()).resolve(strict=True)
        require(manifest.is_relative_to(self.paths["derived"] / "Build/Products"),
                "Admitted manifest escaped owned original products")
        _, target = admission.original_unit_target(plistlib.loads(manifest.read_bytes()))
        require(target.get("EnvironmentVariables", {}).get("HANLIN_UNIT_TEST_HOST") == "1",
                "Actual generated manifest does not carry original HOST1")
        self.run("08-original-calendar-adapter", [
            PYTHON, "-B", "Scripts/CI/prepare_calendar_acceptance.py",
            "--selectors", COMMA_SELECTORS, "--xctestrun", manifest,
            "--derived-data", self.paths["derived"], "--log-dir", self.log])
        allowance = self.modules["simulator_test_allowance"].unit_allowance(COMMA_SELECTORS)
        require(allowance == 300, "Original selected-unit timeout allowance changed")
        bundle = self.log / "DownstreamTestsResult.xcresult"
        command = [
            "xcodebuild", "test-without-building", "-xctestrun", manifest,
            "-destination", "platform=iOS Simulator,id=" + simulator,
            "-resultBundlePath", bundle, "-parallel-testing-enabled", "NO",
            "-test-timeouts-enabled", "YES", "-maximum-test-execution-time-allowance", str(allowance),
            *("-only-testing:" + value for value in SELECTORS),
        ]
        native = self.run("08-original-exact-unit-tests", command,
                          log_name="08-downstream-unit-tests.log", stream=True, allow_failure=True)
        self.state["actualXcodeTestExitCode"] = native.returncode
        self.save()
        require(bundle.is_dir(), "Original test runner produced no xcresult")
        self.collect_results(bundle)
        require(native.returncode == 0, "Original xcodebuild reports failure")
        context_after = admission.build_context(self.repo, self.paths["derived"] / "Build/Products",
                                               self.log, "Debug", COMMA_SELECTORS)
        require(context_after == context, "Original source/toolchain/context changed during actual tests")
        self.state["status"] = "FIFTY_FIVE_SELECTED_COMPOSER_UNIT_OBLIGATIONS_EXECUTED_PASS"
        self.save()

    def close_device(self):
        if self.device is None:
            return
        ownership = self.modules["owned_simulator_receipts"]
        owner = ownership.verify_owned_simulator_creation(
            self.log, self.args.run_id, str(self.args.attempt), run_provider="local-mac")
        require(owner["simulator"] == self.device, "Refuse to act on an unproved device")
        self.run("09-original-owned-shutdown", ["xcrun", "simctl", "shutdown", self.device], cleanup=True)
        self.state["ownedSimulatorShutdown"] = True
        self.state["simulatorDeleted"] = False

    def execute(self):
        code = 1
        try:
            self.authenticate()
            if self.args.phase == "build":
                self.build()
            else:
                self.test()
            code = 0
        except BaseException as error:
            self.state.update(status="FAILED", error=repr(error), traceback=traceback.format_exc())
            print(json.dumps({"phase": self.args.phase, "status": "FAILED", "error": repr(error)}), file=sys.stderr, flush=True)
        finally:
            # The finite phase ends here. Allow only targeted owned cleanup
            # inside the remaining <300-second Sentinel reserve.
            signal.alarm(0)
            if self.owns_log:
                try:
                    if self.device and not self.process_closure_blocked:
                        self.close_device()
                    elif self.device:
                        self.state["ownedSimulatorShutdownNotAttemptedReason"] = "Original process-group closure remains unproved"
                except BaseException as error:
                    code = 1
                    self.state.update(status="FAILED", deviceCleanupError=repr(error))
            if self.lock is not None:
                self.lock.close()
                self.lock = None
                self.state["workspaceLockReleased"] = True
            if self.owns_log:
                self.state.update(
                    finished=utc(), exitCode=code, seconds=time.monotonic() - self.started,
                    originalExecutionGroupsClosed=not self.process_closure_blocked
                    and all(row.get("originalGroupClosureProved") is True for row in self.state["commands"]),
                    controllerFinalizing=True,
                    qualification="Own process exit is established by the caller's actual job result, not by this in-process receipt.")
                self.save()
        return code


def parse(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--phase", choices=("plan", "build", "test"), required=True)
    p.add_argument("--repository", type=Path, required=True)
    p.add_argument("--source-sha", required=True)
    p.add_argument("--run-id", required=True)
    p.add_argument("--attempt", type=int, required=True)
    p.add_argument("--need-gib", type=float, required=True)
    p.add_argument("--margin-gib", type=float, default=6)
    p.add_argument("--max-seconds", type=int, default=3300)
    p.add_argument("--execute", action="store_true")
    p.add_argument("--plan-output", type=Path)
    args = p.parse_args(argv)
    require(args.repository.is_absolute() and args.repository == UNIT_WORKSPACE,
            "Only the explicit root-authorized current unit checkout is admitted")
    require(args.source_sha == SOURCE, "Exact reviewed source required; requalify another candidate explicitly")
    require(re.fullmatch(r"[a-f0-9]{40}", args.source_sha) is not None, "Exact commit required")
    require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}", args.run_id) is not None,
            "Actual bounded local run ID required")
    require(args.attempt > 0, "Positive local attempt required")
    require(0 < args.need_gib <= 100 and 6 <= args.margin_gib <= 100, "Explicit truthful resource estimate required")
    require(180 <= args.max_seconds <= 3300, "Supported bounded phase required")
    require((args.phase == "plan") != args.execute, "Only explicit build/test --execute dispatches; plan cannot execute")
    return args


def main(argv=None):
    args = parse(argv)
    contract = json.loads(CONTRACT.read_text())
    if args.phase == "plan":
        plan = make_plan(args, contract)
        if args.plan_output:
            require(not args.plan_output.exists(), "Plan output exists")
            require(args.plan_output.parent.resolve().is_relative_to(HERE.parent.resolve()),
                    "Preparation plan must stay in the owned operational lane")
            atomic(args.plan_output, plan)
        print(json.dumps(plan, indent=2, sort_keys=True))
        return 0
    def stop(signum, frame):
        raise KeyboardInterrupt("Bounded controller stop: " + str(signum))
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGALRM, stop)
    signal.alarm(args.max_seconds)
    try:
        return Controller(args, contract).execute()
    finally:
        signal.alarm(0)


if __name__ == "__main__":
    raise SystemExit(main())
