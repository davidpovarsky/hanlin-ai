# Native Share qualification — 2026-12-07

**Focused native gate: PASS — 104 executed cases, 60 test methods, seven suites, zero failures and zero skips.**

The actual source targets were built and linked with Xcode 27.2 for arm64 iOS Simulator 27.0, then executed on an owned iPhone 18 Pro simulator running iOS 27.2 (24B8117). This is a source-bound SDK/runtime/provider qualification. The installed app, Apple Shortcuts host and physical-device acceptance gates below remain **NOT_RUN**.

## Executed suites

| Suite | Methods | Executed cases | Outcome |
| --- | ---: | ---: | --- |
| Original Expo toggles in native presentations | 2 | 8 | PASS |
| Exact background MiniApp result | 7 | 14 | PASS |
| Confirmed native MiniApp snippet lifecycle | 14 | 19 | PASS |
| Original Share Inbox MiniApp request ingress | 13 | 26 | PASS |
| Original MiniApp Share request admission | 13 | 24 | PASS |
| Original Share provider file URL request names | 2 | 3 | PASS |
| Native Share session confirmation and cancellation | 9 | 10 | PASS |
| **Total** | **60** | **104** | **PASS** |

Xcode's top-level summary counts **60 methods**. Its device configuration counts **104 cases**, including the parameterized executions. The test tree contains seven suites and two actual unit-test bundles. The checked-in `acceptance.json` reconciles both counts; no historical RC results are added to them.

## Exact source and build boundary

The final source snapshot is preserved on Mac2 at:

`/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/native-ui-attempt02`

The native build compiled **153 original production Swift files** across these eight actual targets:

- HanlinPlatformContracts
- HanlinScriptStore
- HanlinScriptExtensions
- HanlinLocalization, including the current original resources
- HanlinExpoWidgetNative
- HanlinShareExtensionUI
- HanlinTranslationUI, including all 13 original source files
- HanlinMiniAppShareUI

The build uses 117 original cached dependency objects, individually hashed in the preparation manifest. Fresh targets are excluded from that dependency archive. Resources used by the original cached dependencies and fresh targets are copied and hashed in each test bundle. There are no substitute runtime, store or presentation implementations.

Relevant committed inputs:

- Native confirmation/Share/ordinary-JSON codec: `90aafc8482cb5f5f55cf0f901afd6f49257c505b`.
- Share request envelope: `ec05a4b4bd1af2dbe05d1a8ac0adf96e22386ba2`.
- Exact retained-batch ingress: `8b9a50efc372c8b8c05f8d495ad0d798047d4ae0`.
- Explicit request filename fail-closed policy: `3690f4f18b3b68dcb0195ce3a13cfa48f3613e53`.
- Stronger complete receipt and byte-preservation regression: `689de0a14cd48ac41b8064b42b92e9d001102923`.

The Share UI, base controller, Prepare intent, loader name-preservation fix and localization came from the integration owner's frozen working-tree cut based on `b2e7b497e8e625cd617d87eaee4cb787e8b450e8`. Their complete file hashes are in `native/ROOT-SOURCE-MANIFEST.json`; the combined production/test source hashes are in `native/PREPARATION.json`. **Map these hashes to the final integration commit before release; this report does not imply the entire working tree was already committed.**

Both the original diagnostic build and the final build remain separate. The final build-for-testing returned 0 in **126.82 seconds**. The final test command returned 0 in **81.59 seconds**. The source files, test binaries and xctestrun descriptor were verified unchanged across execution. The owned process group was empty after completion.

## What the tests demonstrate

The ingress tests operate on the original retained Share Inbox. They bind to the supplied batch, preserve ordinary data, keep the execution-store factory lazy, reject malformed/ambiguous requests, enforce size limits and verify owned-file integrity. The explicit `.hanlin-share.json` filename declares a request and cannot silently become ordinary sharing when its format marker is absent or wrong.

The provider tests use actual `NSItemProvider`, `NSExtensionItem`, file URLs and the original loader/inbox. They verify suggested-name preservation, the filename fallback, exactly one imported provider item and retained original bytes. They do not execute the Apple Shortcuts Share action.

The Session tests use the original Expo program, installed publication, native presentation executor and persistent state. They verify explicit output including JSON null, loading acknowledgement, durable confirmation, stale-revision recovery, view-generation fencing, cancellation tombstones, a real filesystem failure during cancellation, and cancellation while presentation throws. They do not substitute a model for the original store.

## Receipt failure investigation and stronger regression

The earlier native candidate in `native-runtime-attempt03/execution01` had **90 PASS / 1 FAIL**. Its immutable evidence remains recorded in commit `90aafc8482cb5f5f55cf0f901afd6f49257c505b`.

The failed assertion compared the in-memory receipt returned by the original cancellation API with a receipt decoded from its stored JSON. An actual iOS 27.2 diagnostic reproduced a difference of **−1.1920928955078125e−07 seconds** in `updatedAt` after the original milliseconds-since-1970 codec roundtrip. The complete canonical roundtrip equalled the stored receipt, and Get left the stored receipt unchanged. The diagnostic preserved the original failing assertion and is included in this archive.

Commit `689de0a14cd48ac41b8064b42b92e9d001102923` strengthens the relevant test with exact returned identity, cancellation, status, output/failure and lease assertions; complete original-codec equality; decoded receipt equality before/after Get; and byte-identical persisted records before/after both cancelled and successful reads. It adds no timestamp tolerance and changes no production store behavior.

## Remaining acceptance gates — NOT_RUN

- Apple Shortcuts opening the installed Share extension, interactive user input, extension return items and the next Shortcut action consuming the returned value.
- Interactive SnippetIntent confirmation and result forwarding inside the real Shortcuts host.
- Actual NSExtensionContext completion/cancellation and process dismissal behavior.
- Physical iPhone/iPad execution and installed app/extension App Group entitlements.
- Full application build, distribution signing, archive/export, Apple validation and TestFlight.
- Visual native UI, VoiceOver/accessibility, RTL, dark mode and user interaction acceptance.
- Full performance, memory, latency and long-running process/crash-recovery acceptance.

No foreground fallback, physical-device result, distribution or complete-product acceptance is claimed by this focused gate.

## Evidence

- `acceptance.json`: case/method reconciliation, scope and explicit remaining gates.
- `native-share-evidence.tar.gz`: complete build and test xcresults, source/object/resource hashes, logs, preparation records, runners and the retained receipt diagnostic.
- Archive SHA-256: `7cbaa1032f05d25efcafce9eeb581f16f4754274490e95aca35c3ebae1230068`.
- Archive bytes: **567529**.

The archive contains `SHA256-MANIFEST.json` for its individual evidence files. The actual target source files and compiled binaries remain in the pinned Mac namespace above; existing original caches were read without modification.
