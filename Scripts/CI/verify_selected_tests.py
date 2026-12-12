"""Reject an empty/omitted requested XCTest or Swift Testing execution.

Uses actual xcresulttool test nodes, never the xcodebuild exit code or a suite
heading. A failed case counts as executed; xcodebuild still owns its failure.
"""
import argparse
import json
from pathlib import Path
from urllib.parse import unquote, urlparse


def missing_selectors(results, selectors):
    executed = []
    pending = list(results.get("testNodes", []))
    while pending:
        node = pending.pop()
        pending.extend(node.get("children", []))
        if node.get("nodeType") != "Test Case" or node.get("result") not in {"Passed", "Failed", "Expected Failure"}:
            continue
        identifier = node.get("nodeIdentifierURL") or node.get("nodeIdentifier", "")
        if identifier.startswith("test://"):
            identifier = unquote(urlparse(identifier).path).strip("/")
        executed.append(identifier.removesuffix("()"))
    missing = []
    for selector in selectors:
        requested = selector.strip().removesuffix("()")
        if not any(value == requested or value.endswith("/" + requested)
                   or ("/" + requested + "/") in ("/" + value + "/") for value in executed):
            # Older xcresult versions omit the bundle in nodeIdentifier.
            suffix = requested.split("/", 1)[-1]
            if not any(value == suffix or value.startswith(suffix + "/") for value in executed):
                missing.append(selector)
    return missing




# Exact source-derived collectors from original fe84/cc6c, without their
# private host, workspace, lease, or command bindings. Default verifier above
# remains unchanged. The current workflow still requires actual native exit0.
import math
import re
import urllib.parse


def _original_require(condition, message):
    if not condition:
        raise RuntimeError(message)


COMPOSER55_SELECTORS = (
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
COMPOSER55_EXPECTED_ARGUMENTS = {
    **{selector: ((),) for selector in COMPOSER55_SELECTORS},
    COMPOSER55_SELECTORS[1]: (("Model picker keeps this draft",), ("שלום 👋 טיוטה ארוכה",), ("Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text Wrapped accessible draft text ",),),
    COMPOSER55_SELECTORS[2]: (("Run the local Python acceptance tool and report the result.",), ("Draft preserved across switch",), ("שלום 👋🏽 טיוטה ארוכה",),),
    COMPOSER55_SELECTORS[3]: (("PAIRED_CANCEL_12345678-1234-1234-1234-123456789ABC",), ("PAIRED_OPEN_12345678-1234-1234-1234-123456789ABC",), ("שלום 👋🏽 טיוטה\nשורה שנייה",),),
    COMPOSER55_SELECTORS[8]: ((False,), (True,),),
    COMPOSER55_SELECTORS[9]: (("interactionDisabled",), ("readOnly",), ("detached",),),
    COMPOSER55_SELECTORS[14]: ((False,), (True,),),
    COMPOSER55_SELECTORS[15]: ((False,), (True,),),
    COMPOSER55_SELECTORS[34]: ((False,), (True,),),
}
COMPOSER55_EXPECTED_INVOCATIONS = sum(len(values) for values in COMPOSER55_EXPECTED_ARGUMENTS.values())
assert len(COMPOSER55_SELECTORS) == 43 and COMPOSER55_EXPECTED_INVOCATIONS == 55

APP28_SELECTORS = (
    "AI_HLYTests/ChatMarkdownViewLifetimeTests/originalAppLiveStreamingMountsApprovedRendererAndRetiresForHistory(_:)",
    "AI_HLYTests/HanlinA2UIAppCatalogActivationTests/motionProfileSerializesOnlyItsInstalledA2UISubset()",
    "AI_HLYTests/HanlinPresentationSnapshotWriteAuthorityTests/exactMotionVersionPersistsWithoutReinterpretingExistingMessage()",
    "AI_HLYTests/HanlinComposerCapabilityIntegrationTests/liveComposerCatalogIncludesCanonicalAgentAndWorkflowExportsAcrossReloadAndRevision()",
    "AI_HLYTests/HanlinComposerCapabilityIntegrationTests/liveComposerCatalogExcludesDeletedDetachedInvalidRowsAndDisabledExports()",
    "AI_HLYTests/HanlinConversationLiveInterventionTests/publicControllerAdmitsPersistedAgentAndWorkflowCapabilities(workflow:)",
    "AI_HLYTests/HanlinConversationLiveInterventionTests/publicControllerRejectsChangedSavedCapabilitiesBeforeRowsOrHTTP(workflow:rejection:)",
    "AI_HLYTests/AgentRuntimeConversationAcceptanceTests/liveAgentAndWorkflowCapabilitiesReachProvider()",
    "AI_HLYTests/AgentRuntimeConversationAcceptanceTests/changedAgentCapabilitiesRejectBeforeAdmission(_:)",
    "AI_HLYTests/HanlinThinkingLevelPickerTests/nativeAdjustmentsKeepOriginalBindingAndRetireUnavailableActions(_:)",
    "AI_HLYTests/HanlinThinkingLevelPickerTests/measuredStopsHandleUnequalRowHeightsAndFiniteProjection()",
    "AI_HLYTests/HanlinThinkingLevelPickerTests/thinkingChipOmitsAnUnavailableEffortWithoutDisablingReasoning()",
    "AI_HLYTests/HanlinQuickThinkingSelectionTests/allFiveOptionalStopsAndMandatoryEfforts()",
)
# Declared source obligations only. No invocation is credited without original
# xcodebuild exit0, unchanged original completeness verifier and actual Apple
# typed argument-specific run nodes, or authenticated ordinary execution leaves.
APP28_EXPECTED_ARGUMENTS = {
    APP28_SELECTORS[0]: (("en",), ("he",)),
    **{selector: ((),) for selector in APP28_SELECTORS[1:5]},
    APP28_SELECTORS[5]: ((False,), (True,)),
    APP28_SELECTORS[6]: tuple((workflow, rejection) for workflow in (False, True)
        for rejection in ("stale-attachment", "disabled-attachment", "stale-restriction", "disabled-restriction")),
    APP28_SELECTORS[7]: ((),),
    APP28_SELECTORS[8]: tuple((scenario,) for scenario in (
        "revision-attachment", "revision-restriction", "disabled-attachment",
        "disabled-restriction", "deleted-attachment", "deleted-restriction")),
    APP28_SELECTORS[9]: (("en",), ("he",)),
    **{selector: ((),) for selector in APP28_SELECTORS[10:]},
}
APP28_EXPECTED_INVOCATIONS = sum(len(values) for values in APP28_EXPECTED_ARGUMENTS.values())
assert len(APP28_SELECTORS) == 13 and APP28_EXPECTED_INVOCATIONS == 28

CLIPBOARD2_SELECTORS = (
    "AI_HLYTests/HanlinRenderedCopyNativeHostTests/testRenderedCopyPublishesGeneralClipboardRepresentations",
    "AI_HLYTests/HanlinRenderedCopyNativeHostTests/testSelectedTextCopyKeepsLiteralRepresentationsAndEmptyCopyDoesNotReplaceThem"
,)
ZOOM1_SELECTORS = ("AI_HLYTests/ModelPopoverZoomOrderTests/nativeCallbacksAreDeferredAndSuperseded()",)


class OriginalNativeCollector:
    """Original typed-leaf rules; no native execution or synthetic test IDs."""

    def __init__(self, kind):
        self.kind = kind
        if kind == "composer55":
            self.SELECTORS = COMPOSER55_SELECTORS
            self.EXPECTED_ARGUMENTS = COMPOSER55_EXPECTED_ARGUMENTS
            self.observation_status = "FIFTY_FIVE_SELECTED_COMPOSER_OBLIGATIONS_OBSERVED_PASS"
        elif kind == "app28":
            self.SELECTORS = APP28_SELECTORS
            self.EXPECTED_ARGUMENTS = APP28_EXPECTED_ARGUMENTS
            self.observation_status = "TWENTY_EIGHT_ORIGINAL_OBLIGATIONS_OBSERVED_PASS"
        elif kind in ("clipboard2", "zoom1"):
            self.SELECTORS = CLIPBOARD2_SELECTORS if kind == "clipboard2" else ZOOM1_SELECTORS
            self.EXPECTED_ARGUMENTS = {selector: ((),) for selector in self.SELECTORS}
            self.observation_status = "ORIGINAL_ORDINARY_OBLIGATIONS_OBSERVED_PASS"
        else:
            raise ValueError("Unknown original qualification scope")
        self.EXPECTED_INVOCATIONS = sum(len(values) for values in self.EXPECTED_ARGUMENTS.values())

    def parameterized_argument_leaves(self, results, entry, selector, expected_device):
        if self.kind == "composer55":
            return self._composer_argument_leaves(results, entry, selector, expected_device)
        if self.kind == "app28":
            return self._app28_argument_leaves(results, entry, selector, expected_device)
        return []

    def selector_identity(self, value):
        if not isinstance(value, str):
            return ""
        if value.startswith("test://"):
            value = urllib.parse.unquote(urllib.parse.urlparse(value).path)
        else:
            value = urllib.parse.unquote(value)
        return value.strip("/").removesuffix("()")


    def matches_selector(self, value, selector):
        value, selector = self.selector_identity(value), self.selector_identity(selector)
        suffix = selector.split("/", 1)[-1]
        return (value == selector or value.endswith("/" + selector)
                or value.startswith(selector + "/") or ("/" + selector + "/") in ("/" + value + "/")
                or value == suffix or value.startswith(suffix + "/"))


    def nodes(self, value):
        pending = list(value)
        while pending:
            node = pending.pop(0)
            if not isinstance(node, dict):
                continue
            yield node
            children = node.get("children", [])
            if isinstance(children, list):
                pending.extend(children)



    def full_selector_matches(self, value, selector):
        """Require the complete native target identity; short class names are not authority."""
        if not isinstance(value, str) or not value.startswith("test://"):
            return False
        complete_selector = self.selector_identity(selector)
        value = self.selector_identity(value)
        exact = value == complete_selector or value.endswith("/" + complete_selector)
        parameterized = any(arguments for arguments in self.EXPECTED_ARGUMENTS.get(selector, ()))
        descendant = (value.startswith(complete_selector + "/")
                      or ("/" + complete_selector + "/") in ("/" + value + "/"))
        return exact or (parameterized and descendant)


    def ordinary_configuration_leaf(self, results, entry, selector, expected_device):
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
        if (not self.full_selector_matches(url, selector)
                or entry.get("requestedActualIdentifier") != url):
            return None
        cases = [case for case in self.nodes(results.get("testNodes", []))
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


    def detail_requests(self, results):
        """Use actual Apple node identifiers, never invent parameterized test IDs."""
        identifiers = []
        for case in self.nodes(results.get("testNodes", [])):
            if case.get("nodeType") != "Test Case":
                continue
            identity = case.get("nodeIdentifierURL")
            chosen = [s for s in self.SELECTORS if self.full_selector_matches(identity, s)]
            if not chosen:
                continue
            identifiers.append(identity)
            if any(any(arguments for arguments in self.EXPECTED_ARGUMENTS[selector]) for selector in chosen):
                for child in self.nodes(case.get("children", [])):
                    if child.get("nodeType") in {"Arguments", "Test Case", "Test Case Run"}:
                        actual = child.get("nodeIdentifierURL")
                        if any(self.full_selector_matches(actual, selector) for selector in chosen):
                            identifiers.append(actual)
        result = list(dict.fromkeys(x for x in identifiers if isinstance(x, str) and x))
        _original_require(len(result) <= len(self.SELECTORS) + 3 * self.EXPECTED_INVOCATIONS,
                "Unexpected result expansion; retain raw results for review")
        return result


    def scalar_argument(self, value):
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


    def argument_identity(self, arguments):
        # Keep Bool distinct from integers; Python otherwise compares False == 0.
        return tuple((type(value).__name__, value) for value in arguments)


    def obligation_key(self, selector, arguments):
        return selector + (" " + json.dumps(list(arguments), ensure_ascii=False, separators=(",", ":"))
                           if arguments else "")



    def selected_pass_observations(self, results, details, expected_device=None):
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
            chosen = [selector for selector in self.SELECTORS if self.full_selector_matches(identity, selector)]
            if len(chosen) != 1:
                continue
            ordinary_selector = chosen[0]
            if not isinstance(document.get("testRuns", []), list):
                continue
            actual_run_nodes = [n for n in self.nodes(document.get("testRuns", []))
                                if n.get("nodeType") == "Test Case Run"]
            if self.EXPECTED_ARGUMENTS[ordinary_selector] != ((),) and not actual_run_nodes:
                for leaf in self.parameterized_argument_leaves(results, entry, ordinary_selector, expected_device):
                    observed.setdefault(self.obligation_key(ordinary_selector, leaf["arguments"]), []).append(leaf)
                continue
            if self.EXPECTED_ARGUMENTS[ordinary_selector] == ((),) and not actual_run_nodes:
                leaf = self.ordinary_configuration_leaf(results, entry, ordinary_selector, expected_device)
                if leaf is not None:
                    observed.setdefault(self.obligation_key(ordinary_selector, ()), []).append(leaf)
                continue
            runs = [n for n in self.nodes(document.get("testRuns", []))
                    if n.get("nodeType") == "Test Case Run"]
            if not runs or any(n.get("result") != "Passed" for n in runs):
                continue
            raw_arguments = document.get("arguments", [])
            if not isinstance(raw_arguments, list) or any(not isinstance(x, dict) for x in raw_arguments):
                continue
            arguments = tuple(self.scalar_argument(x.get("value")) for x in raw_arguments)
            if any(value is None for value in arguments):
                continue
            for selector in self.SELECTORS:
                if not self.matches_selector(identity, selector):
                    continue
                expected = self.EXPECTED_ARGUMENTS[selector]
                if self.argument_identity(arguments) not in {self.argument_identity(values) for values in expected}:
                    continue
                key = self.obligation_key(selector, arguments)
                observed.setdefault(key, []).append({
                    "testIdentifier": identity,
                    "arguments": list(arguments),
                    "actualPassedRunNodes": len(runs),
                    "detailPath": entry["path"],
                    "detailSHA256": entry["sha256"],
                })
        expected = [self.obligation_key(selector, values) for selector in self.SELECTORS
                    for values in self.EXPECTED_ARGUMENTS[selector]]
        missing = [key for key in expected if not observed.get(key)]
        return {
            "status": self.observation_status if not missing else "UNPROVED",
            "requiredObligations": expected,
            "passedObligationCount": len(expected) - len(missing),
            "missing": missing,
            "observations": observed,
            "qualification": "Actual full-target Apple details: typed argument-specific run nodes or strictly joined Arguments execution leaves, and exact ordinary case/device/configuration leaves. No suite-parent or source-only credit.",
        }


    def _composer_argument_leaves(self, results, entry, selector, expected_device):
        """Join real Xcode Arguments execution leaves; never a parent Passed label."""
        document = entry.get("document")
        signatures = {
            self.SELECTORS[1]: (("input", "Swift.String"),),
            self.SELECTORS[2]: (("input", "Swift.String"),),
            self.SELECTORS[3]: (("input", "Swift.String"),),
            self.SELECTORS[8]: (("nativeMatchesRequest", "Swift.Bool"),),
            self.SELECTORS[9]: (("reason", "AI_HLYTests.NativeComposerLineSizingTests.IneligibleSelectionFocus"),),
            self.SELECTORS[14]: (("switchOwner", "Swift.Bool"),),
            self.SELECTORS[15]: (("clearOriginal", "Swift.Bool"),),
            self.SELECTORS[34]: (("rightToLeft", "Swift.Bool"),),
        }
        signature = signatures.get(selector)
        if (not signature or entry.get("exitCode") != 0 or not isinstance(document, dict)
                or not isinstance(results, dict) or not isinstance(expected_device, str)
                or not expected_device or document.get("testResult") != "Passed"
                or document.get("testFailures", []) != []):
            return []
        url = document.get("testIdentifierURL")
        if (not self.full_selector_matches(url, selector)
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
        cases = [case for case in self.nodes(results.get("testNodes", []))
                 if case.get("nodeType") == "Test Case" and case.get("nodeIdentifierURL") == url]
        if len(cases) != 1:
            return []
        case = cases[0]
        duration = document.get("durationInSeconds")
        expected = {self.argument_identity(values) for values in self.EXPECTED_ARGUMENTS[selector]}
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
        # Xcode encodes this declared enum's stable argument IDs as literal UTF-8
        # hex. Other argument kinds retain the original 64-hex identifier contract.
        enum_query_displays = {"args=" + display.encode("utf-8").hex(): display
                               for display in (".interactionDisabled", ".readOnly", ".detached")}
        by_url = {}
        for leaf in leaves:
            leaf_url = leaf.get("nodeIdentifierURL") if isinstance(leaf, dict) else None
            query = urllib.parse.urlsplit(leaf_url).query if isinstance(leaf_url, str) else None
            valid_query = (query in enum_query_displays if selector == self.SELECTORS[9]
                           else isinstance(query, str) and re.fullmatch(r"args=[0-9a-f]{64}", query))
            if (not isinstance(leaf_url, str) or not leaf_url.startswith(url + "?args=")
                    or not valid_query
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
                    if (decoded is None
                            or enum_query_displays.get(urllib.parse.urlsplit(run_url).query) != display):
                        return []
                else:
                    try:
                        # This typed display field is Swift text, not a JSON document.
                        # Preserve a literal LF exactly by escaping only that character
                        # for the JSON string decoder. CR/other controls remain invalid.
                        decoded = json.loads(display.replace("\n", "\\n")
                                             if swift_type == "Swift.String" else display)
                    except (json.JSONDecodeError, ValueError):
                        return []
                    if ((swift_type == "Swift.Bool" and type(decoded) is not bool)
                            or (swift_type == "Swift.String" and type(decoded) is not str)):
                        return []
                arguments.append(decoded)
            identity = self.argument_identity(arguments)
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


    def _app28_argument_leaves(self, results, entry, selector, expected_device):
        """Join real Xcode Arguments execution leaves; never a parent Passed label."""
        document = entry.get("document")
        signatures = {
            self.SELECTORS[0]: (("language", "Swift.String"),),
            self.SELECTORS[5]: (("workflow", "Swift.Bool"),),
            self.SELECTORS[6]: (("workflow", "Swift.Bool"), ("rejection", "Swift.String")),
            self.SELECTORS[8]: (("scenario", "Swift.String"),),
            self.SELECTORS[9]: (("language", "AI_HLYTests.HanlinThinkingLevelPickerTests.Language"),),
        }
        signature = signatures.get(selector)
        if (not signature or entry.get("exitCode") != 0 or not isinstance(document, dict)
                or not isinstance(results, dict) or not isinstance(expected_device, str)
                or not expected_device or document.get("testResult") != "Passed"
                or document.get("testFailures", []) != []):
            return []
        url = document.get("testIdentifierURL")
        if (not self.full_selector_matches(url, selector)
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
        cases = [case for case in self.nodes(results.get("testNodes", []))
                 if case.get("nodeType") == "Test Case" and case.get("nodeIdentifierURL") == url]
        if len(cases) != 1:
            return []
        case = cases[0]
        duration = document.get("durationInSeconds")
        expected = {self.argument_identity(values) for values in self.EXPECTED_ARGUMENTS[selector]}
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
                if swift_type == "AI_HLYTests.HanlinThinkingLevelPickerTests.Language":
                    # Exact original enum raw values; the file remains a contract source guard.
                    decoded = {".english": "en", ".hebrew": "he"}.get(display)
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
            identity = self.argument_identity(arguments)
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




if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--results", type=Path, required=True)
    parser.add_argument("--selectors", required=True)
    args = parser.parse_args()
    missing = missing_selectors(json.loads(args.results.read_text(encoding="utf-8")), args.selectors.split(","))
    if missing:
        raise SystemExit("Requested tests did not execute: " + ", ".join(missing))
    print("Requested test execution found in actual xcresult nodes.")
