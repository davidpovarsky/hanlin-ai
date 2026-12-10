# MiniApp broker response contracts

## Change and ownership

The existing HanlinMiniAppRequestBroker can prepare one response validator after authorization and before invoking a handler. It captures that validator with the admitted route, applies the original response-size limit first, checks cancellation around preparation and validation, and records success only after validation succeeds. The original register(target:action:capability:handler:) declaration remains present; an explicit additional overload accepts prepareResponseValidation. Core keeps its original PlatformContracts dependency.

HanlinMiniAppHost binds the original installed action's outputSchema to the existing standalone HanlinSchemaValidation product. It validates ordinary native JSON from HanlinValue.jsonValue(), preserving the existing Int64 representation. Tagged persistence encoding is not used as the declared JSON result. No renderer, schema engine, catalog, cache, result store or execution queue is added.

HanlinScriptingPlatform compares the captured action descriptor and uniqueness before its first handler-launch suspension. This prevents an already-replaced declaration from running under the earlier output contract. The original later cold NativeScript generation check stays intact. This change does not establish every later Expo/live-NativeScript generation-race guarantee.

## Scope

The original dispatcher routes prepared Expo and NativeScript actions through this broker. The standalone host's existing fallback routes also use it, covering their existing Expo session, live NativeScript, cold/native factory and legacy headless returns. The separate compiled-provider performIntent route and direct legacy JavaScript resume path do not pass through this broker and are not claimed as newly validated here. Existing native Snippet and Share confirmation validation retains its separate source and acceptance record.

The 13 new expanded broker cases cover legacy direct-call compatibility, validated identity, rejected preparation, rejected output, response size, authorization, cancellation, a cancelled request followed by a valid request, and contract isolation during route replacement. The concurrency test drains its first task before rethrowing a second-request failure.

## Original graph and localization fixes

The canonical application product definition now declares HanlinSchemaValidation directly. The original Xcode project updater adds the matching MiniApps product and framework edge. Generation reuses 27 source-identical real native package evaluations; the original manifest generator remains byte-identical at 2fe5defc. The generated root changes only the direct AI_Hanlin dependency, and the Xcode project changes exactly four objects. Counts remain 60 products, 133 targets and 761 application source paths.

The original AppIntents resource check exposed two pre-existing result-error strings in the generated host table that were absent from its canonical localization source and key selection. Their exact existing English, Hebrew and Chinese entries are now in HanlinLocalization and selected by the original resource generator. All 82 host-table entries remain byte-for-byte unchanged at SHA256 85b97653ade061d87e1a962bfd6ae250fc4a28bd75678675f96565665747d54f.

regenerate_graph.py loads only the unchanged verification/input-loading prefix of the earlier replay; its historical output writes are excluded. It invokes the original generator and updater, checks exact graph deltas and idempotence, and records the source hashes. The prior native root dump is reused only for unchanged reachability and C++ import settings, with its exact recorded source-root prefix relocated. The exact original native root evaluation subsequently passed on 1d1c0af1. All 29 evaluated source inputs are identical at successor 371cb45a; that declaration result is reused only for those identical inputs.

## Actual verification

- Source diff whitespace check: passed.
- Original AppIntents generator --check: passed, 82 unchanged host entries.
- Original graph generation, exact change scope and repeated generation checks: passed.
- Focused peer source review: the missing original register signature and task-cleanup findings were corrected. The exact review receipt is retained here.
- Native attempt01 on 1d1c0af1: compilation failed before any tests or XML were emitted. Swift6 rejected the test-only partial reference to the actor-isolated legacy register method. The successor calls that exact original overload directly with explicit labels; all test attributes, assertions and other case bodies are unchanged. Native successor 371cb45a: PASS, 25 actual expanded executions; see the separately preserved Native-371cb45a proof and reconciliation. See TestCallSiteCorrection.json; the failed raw log and result are preserved.
- Actual focused native set on 371cb45a: 13 new broker cases, one existing broker case, three original request-lifetime cases and eight original schema cases all PASS. XML records 17 functions; the raw log independently proves 15 parameter start/pass pairs plus 10 nonparameter passes, totaling 25 executions with zero failures, errors or skips. The unchanged original long-running case took 16.636 seconds. Native child exit 0, no guardian signals or errors, 176 source files unchanged, and all five observed process IDs/groups closed. The 175 original Git source files also match the evidence-only intake HEAD; the remaining file is the explicitly recorded generated fixture Package.swift.
- Actual native root declaration evaluation: PASS, 133 targets, 60 products and 28 dependencies, including the direct AI_Hanlin to HanlinSchemaValidation edge. The child exited 0 and all owned groups closed. All 29 evaluated inputs are byte-identical at successor 371cb45a. See Native-1d1c0af1/ROOT-INTAKE.json and the unmodified native output.
- Full application compilation, full app integration and Apple Shortcuts UI: NOT_RUN.
- Existing native8/native17, RC51 and earlier graph results retain their original scope and are not assigned to this candidate.
- No main merge, signing, archive, export, TestFlight or physical-device acceptance is claimed.

## Preserved preparation failures

graph-attempt01.log records the original resource-projection guard refusing the stale source definition. graph-attempt02-resource-check.log records the missing canonical translation entries. Neither failure was converted to a pass or bypassed; the original source definition was corrected.

graph-attempt03.log and its prefix diff/receipt preserve the rejected generated project with unrelocated historical Mac source-root flags. The eight unrelated build-setting changes were rejected. Only that task-owned generated file was restored to its exact original bytes, then the exact native source-root prefix was relocated using the original verified replay helper. graph-attempt04.log records the successful original generation with exactly four intended project objects and no changed compiler settings.

The proposed native work remains subject to fresh host, ownership, source, resource and result-identity checks. No simulated test output is used as native evidence.

## Test call-site correction after actual native attempt01

The original public overload remains unchanged. Its direct actor-isolated invocation is the supported Swift6 client call. Replacing the invalid partial reference changes no product code, validation rule, case selection, timeout or assertion. The corrected 13 new expanded cases and the complete original 25-case selection subsequently passed on 371cb45a. The failed compiler run is not counted as a test pass. The exact original root-manifest evaluation and the failed test compilation are both retained under Native-1d1c0af1, with all 34 raw payloads unchanged. The failed result remains a failure; it is not replaced by the successor outcome.


## Native successor acceptance boundary

Native-371cb45a retains the complete original log, Swift Testing XML, source and controller manifests, resource samples, process closure, exact argument/line reconciliation and native XCTest product identity. The minimal native fixture contains six whole original production targets and two whole original test targets. This establishes those 25 selected macOS executions. The app host/dispatcher, iOS consumer, Shortcuts Share/Snippet interfaces and physical-device flows still require their separate original gates. The ad-hoc XCTest signatures are not distribution signing. No runtime replay or encrypted-archive custody is inferred.
