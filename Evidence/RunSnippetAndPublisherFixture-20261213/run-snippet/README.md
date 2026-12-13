# Original confirmed MiniApp Snippet route — isolated source proposal

Status: SOURCE_ONLY. Exact Main/SQC tail ownership is pending. This is an unreferenced one-file proposal, not an adopted product change or Apple execution result.

## Concrete gap and receiving source

The immutable receiving commit is 979c6eefdd67157100e53a30a1a37e9e521b3d76, tree 35a8e986c79fe551525bd9fe382304f738922c07. Its `Packages/HanlinAppExtensionsSDK/Sources/HanlinTranslationUI/HanlinNativePresentationView.swift` is blob 5268b11aafe0a886cf05a8254dbe2d32505f8cac (17,605 bytes).

That file has the legacy Show intent and interactive Snippet renderer, but no `HanlinRunMiniAppSnippetIntent` or system-confirmation call. The exact original donor at 48f747530cf03290b1a72fce9a4b0ecbbb940050 provides the route in the same path, blob 3406983a80355d60211b79cf6085ef3449e9e333 (21,806 bytes). The donor's whole older file is not a suitable replacement for the receiving lifecycle/P5 composition.

## Three original groups

The proposed postimage is 24749953e60e112e0676701bb3138c1930ba2a6d (21,212 bytes), a 3,607-byte increase. It takes exactly:

1. The complete original Run intent and its preceding comment, 3,070 bytes, before the existing Snippet intent. This includes the original conditional execution-target metadata, localized parameters, bounded canonical input decoding, confirmation request, cancellation handler, exact revision confirmation, native schema adapter and original result-file conversion.
2. The original two Snippet metadata lines, 109 bytes: nondiscoverable and background mode. Returning a value otherwise changes Apple's default discoverability behavior for a Snippet intent.
3. The complete original Snippet `perform` method, 1,841 bytes replacing 1,413 bytes. It adds the original snippet-kind check, propagates cancellation to its detached worker, returns the displayed revision as a String, and retains the existing renderer with the donor's accessibility-containment line.

The Run intent and renderer must be consumed together. Apple's value-returning confirmation overload requires the Snippet's perform result to conform to ReturnsValue; the receiving renderer currently does not expose that conformance.

All 16,192 bytes outside these three groups remain exact. This includes the full 13,247-byte renderer/ContentView/lifecycle/P5/entity/query/legacy-Show prefix, the existing Snippet title, request parameter and constructors, and the Action/Toggle/package suffix. Existing Show input policy and its session-ID result remain unchanged. No other query, metadata, localization, callback or lifecycle delta is included.

The complete three-group sequential inverse is 16b2e8115b77205b8025b902de872424f3630617. The strict one-hunk, whole-Snippet-region patch is 302753364ff8ece26384a0e612b206790fc1d8f3. Both directions reproduce complete source identities exactly.

## Existing dependencies and scope

The current receiving tree already has the required APIs:

- `HanlinNativePresentation.swift` b0ad267814890d693e43e531c5f2859bf1e34b5e provides confirmation-required requests, execution revisions, prepare/confirm/cancel, and validation before terminal persistence.
- `HanlinNativePresentationOutputSchemaValidation.swift` 36948ce0ff3658a60f494125b7d1a7869174e56a provides the exact native schema adapter.
- `HanlinShortcutValueCodec.swift` d2c531fa5daffa911f59458188d502bbade216fd provides the canonical-limit overload.
- `HanlinInvocationResultFile.swift` 96ff0d2f6f71c7d251f8a94ccf2a6f9ee765793e provides the public shared result-file conversion. The existing Get result intent f40e47bd73f7f87cb0085b8f5efabe9ff91dc9f8 already uses the same IntentFile result contract.
- AppExtensions manifest 5d6981e20ffb710ef2610d767dc599dd75552a07 already supplies the target's original dependencies, including HanlinSchemaValidation.
- AI host 60534af2366820d04daed2da519f5817274a570d and MiniApps host dbcd35c23828bb9bb752438334221963e0577489 both register HanlinNativePresentationIntentsPackage. No new provider, host or package registration is proposed.
- The actual generated 160-key table c71c6ff9b5fc1bd3af383b53cc251b986758d022, at Packages/HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings, already contains the Run title/description and other required labels in English, Hebrew and Simplified Chinese. No resource output is authored here.

The route selects the original native descriptor and engines. It does not add OpenUI Snippet support; OpenUI remains the separately qualified Share-only variant. It creates no new catalog, renderer, state store or execution engine.

The original Run error handler cancels the session and rethrows. The shared core fixture's ability to correct a rejected draft does not establish same-session retry through the public Run intent. Cancellation persistence failure can itself throw, as in the exact donor. Confirmation still requires the displayed revision and validates declared output before the original terminal write.

## API/platform qualification

Primary Apple documentation directly describes the value-returning requestConfirmation overload as returning the Snippet's value when its perform result conforms to ReturnsValue. SnippetIntent and supportedModes are documented for iOS/iPadOS/macOS 26 and later. The receiving package declares iOS 27 and macOS 26, with Swift tools 6.2.

The donor's optional allowedExecutionTargets declaration is under compiler(>=6.4) and explicit OS-27 availability. Apple's documentation also dates that property to OS 27. Those are source/API constraints; no installed SDK, macro expansion, module build, metadata extraction or device support was observed here. No additional platform is claimed from the documentation's unspecified Mac Catalyst availability.

Primary references:
- https://developer.apple.com/documentation/appintents/appintent/requestconfirmation(conditions:actionname:dialog:showdialogasprompt:snippetintent:)-jxb8.md
- https://developer.apple.com/documentation/appintents/snippetintent.md
- https://developer.apple.com/documentation/appintents/appintent/supportedmodes.md
- https://developer.apple.com/documentation/appintents/appintent/allowedexecutiontargets.md

## Existing acceptance and remaining gap

Current `HanlinNativeSnippetConfirmationTests.swift` 9a710f36a59a0e5d76384b2794ddf37c2a5f1362 contains 20 original test methods for shared-core revision fencing, cancellation tombstones, output/schema and legacy behavior. It uses private temporary stores and calls the executor directly. It does not import AppIntents, call requestConfirmation, or execute the public Run intent. These tests are unchanged and no historical outcome is attributed to this proposal.

The original donor reachability fixture is Scripts/Audit/Tests/test_native_presentation_reachability.py at 17acd4b20e1b17d78f8e6c24f27baa34d7c61dc3. Source's separate compatible subset deliberately excludes its four-route Run method while this production route is absent. That audit source/fixture is not modified by this packet. Any future restoration belongs to Source's separately scoped work and still proves source wiring only.

A meaningful next acceptance needs: exact receiving-source adoption and dependency resolution; compilation/type checking against a qualified Apple SDK; the existing core fixture under its original qualified route; and an independently admitted application/AppIntents host that can perform real system confirmation and inspect the next Shortcut's actual result. No such public Run host/fixture receipt is held here.

Public perform uses `HanlinScriptExtensionStore()`, which resolves the executable's declared host configuration and AppGroup storage. A temporary store in the core fixture does not redirect that public namespace. Ownership, startup completion, installed descriptor publication, real output-schema binding and permission to exercise that default store must be established by the original host owner. The separately proposed application-publisher correction and its missing public-query assertions remain separate prerequisites, not acceptance supplied by this View change.

## Ownership and operations

Root sent exact tail-only writer requests to Main (msg-8e08363688e344d6ad53d1807e226f1e) and SQC (msg-8bea79bf21244e9f89edca25db2b4639) at the reported 11:47:11 UTC. Replies were pending when this packet was authored. Source and Share report no active/pending/unpublished/equivalent writer in this exact tail. The prior lifecycle grant is not implicitly extended.

Only immutable source/evidence blobs were prepared and read back. There was no host operation, public-store call, compiler/test/generator execution, tree/commit/ref mutation or Main adoption. This is author preparation, not an independent source peer.
