# Original Share form validation and native-view callback composition

## Status and exact scope

This is a five-production-file source proposal on Hanlin PR68 commit `e46f792c95dd76c03a966c54d1fa1b260ccc0b1f` (tree `7a2dffaefc515be1a75c62b66ddc1f271cdc754c`). It reuses the original rich Share implementation at `48f747530cf03290b1a72fce9a4b0ecbbb940050` while preserving the newer receiving code. No source, compiler, JavaScript, generator, unit fixture, mounted UI, native job, or host operation was executed. No Git tree, commit, branch, or PR was changed.

The five proposed files total 115,314 bytes, an increase of 6,336 bytes over the current 108,978 bytes. The complete inverse contains 20 sequential groups; the strict cumulative patch has 15 hunks. Every whole forward and reverse operation was checked as text and bytes. Five modes remain `100644`.

| Existing path | Current blob | Proposed blob |
| --- | --- | --- |
| `Packages/HanlinAppExtensionsSDK/Sources/HanlinTranslationUI/HanlinNativePresentationView.swift` | `f227999eebc3f0df3c407e9135e5c5bb0d412f86` | `5268b11aafe0a886cf05a8254dbe2d32505f8cac` |
| `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/OpenUICommitScope.swift` | `ba19272562fb3dae04da22b1c27b40eabe28ce22` | `17754de0fb00194f7a9bb0aa9c8f3d81184dc64c` |
| `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/OpenUIBlock.swift` | `d4c551c964cb3b9e39148e8e7dcd8079eb3186c3` | `dd89a6cbcd13d39db949aafa7238ac68173ae1af` |
| `Scripts/OpenUI/bridge.jsx` | `ec63e8bd231c29917d634bcea7e1bdab7dceedf8` | `f490e691c3aaecb99766ef8957b1bb367206290f` |
| `Scripts/OpenUI/native-runtime.mjs` | `497ff42b64697df81dfe033f6e3aa5048963d39a` | `66916518e37b95adb62c3cd920f42a2f8195eee8` |

## Original form-validation chain

The original optional Share host calls `commitPendingChanges(for:validatingFormRules:validating:)` with the form flag set to true. This proposal restores that existing chain through `OpenUICommitScope`, `OpenUIBridgeModel`, the original JavaScript bridge, and the original native interpreter. It adds no renderer, state store, action engine, or validation language.

The public ACK-only overload remains available with its original signature and delegates with form validation disabled. Its ordinary reply stays `{ generation, editSequence }`. The explicit form path first crosses the existing native-input ACK, then validates the same acknowledged state and returns `formsValid`. Missing or unsupported validation cannot authorize Done. A rejected form keeps the editable draft and its existing field errors; it does not submit a Form action or authorize terminal persistence. The original ACK itself may already have persisted the editable draft.

The original 15-second deadline, cancellation, registration/generation checks, host-action exclusion, and native edit acknowledgement checks remain. `OpenUICommitScope.swift` is byte-exact to the original donor. In `OpenUIBlock.swift`, only the commit argument and validation-reply handling change. The current clipboard, preview, lifecycle and document handling remain. In `bridge.jsx`, only the original commit method changes; current tree/status reporting, Motion handling and ResizeObserver behavior remain. In `native-runtime.mjs`, only the original shared form validator and the primary Form-button delegation change; current readOnly/tree metadata, MotionDownload primary-button treatment, and MotionRating/MotionStudyCard fields remain.

The original Share OpenUI caller is `f5819ba25a41637f1427b00ba723179ef7ef0834`; the explicit form flag and subsequent authority checks were read. The original public ACK fixture remains `0c8e299c305f73f7bdc36f4c0ddf8df7940def0a`, unchanged at both source refs and not executed.

## Native view: lifecycle first, original callbacks second

PR68 still contains `f227999eebc3f0df3c407e9135e5c5bb0d412f86`. The actual reviewed lifecycle commit is `b41f183bd4661d24b9618bc5d18d6bc4fc229e83`, tree `a8d1623a94cff4b77766c12b7ce1e4da285eea41`, sole parent `1b039c61c08ce315985d5d12a64dd9dc6aad13d9`. Its view is `775da25789355d7b3c35a862180e928da534aa83`.

The proposal first reuses that exact lifecycle correction, then adds the original explicit `onExecution` and `onLoadingChanged` overload. The old trailing-closure initializer remains and supplies no-op callbacks. Retained action-task ownership, invalidation before cancellation, request replacement, worker cancellation propagation, and lifetime/execution error fences remain.

Two composition checks protect the newly introduced callback boundaries. Loading=true is emitted after the existing state setup and cleanup defer are installed; the same cancellation/lifetime/execution predicate is checked before work starts. After acknowledgement is reported, that predicate is checked again before the effect callback. Loading=false is the last operation inside the existing current-execution cleanup, after `actionTask` is cleared, so callback reentrancy cannot have a new task cleared by old cleanup. Retired mounts do not emit a new loading callback from retirement.

The original Share session `4e76d5603d33c8de7dddc57797b9233af3bec857` and controller `de877baa299240b2cb3511f2968ff813af2a7491` were read. Their mount-generation, terminal-outcome, confirmation and cancellation guards remain their own responsibility. The separately authored lower execution body `b0ad267814890d693e43e531c5f2859bf1e34b5e` was read for its public execution/request/prepare contracts. This is source composition, not proof that either a mounted action or a terminal confirmation has run.

All existing public AppIntent/entity code after `HanlinNativeSnippetEntity` remains byte-exact to the receiving/lifecycle file. This proposal does not import the older donor's Run MiniApp Snippet intent, reload action, localization sweep, or execution-target declarations.

## Concrete held test-file prerequisite

The current existing `Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/HanlinRichDocumentCommitTests.swift` is `9f27312c83ce98f5e214523ee48c7c7910ad5b40` (25,323 bytes). Its private Participant still implements the old protocol method without the form flag. The original donor is `7d0bc43085268c39d583b4afd2be0ce00dc2f12e`.

This sixth path was read and qualified, but remains **unmodified pending Root's exact Main owner join**. The smallest compile dependency is its matching method parameter. The meaningful original delta also records the received flag and adds three existing original test methods: explicit form validation versus the public ACK-only overload, retryable rule rejection, and cancellation/generation retention (the last has two arguments). The current SwiftUI import and all six newer authoring tests must remain byte-exact. Copying the older whole test file would delete those tests and is not proposed.

The five production blobs therefore do not yet establish a compilable, accepted HanlinChatUITests cohort. No additional conformer coverage or whole-repository search is claimed. Root must resolve this exact prerequisite before test-target integration; all test results remain NOT_RUN.

## Reviewed b41 companion adoption

The following three companion leaves are not present in PR68: its current bodies still equal the original 1b preimages. To carry the complete already-reviewed b41 correction into the receiver, Root must explicitly integrate or account for them. They are companion adoption requirements, not claims that every leaf is required to compile this five-file form change.

| Path | PR68 / original 1b | Reviewed b41 |
| --- | --- | --- |
| `AI_HLYTests/HanlinNativePresentationTests.swift` | `4e353a9b24fb442795aa8848b72b45cc8de45e76` | `d50869a409c9c8d1ec7f40b4c9d404b84d4718ff` |
| `Packages/HanlinWidgetSDK/Sources/HanlinScriptingWidgets/HanlinScriptingAppIntents.swift` | `15efd4f895c0aa21caf2b57d0f4a1e043c83dadb` | `9c7c5e1a72a071d4e29d0d21b8642038d6d1513e` |
| `HanlinMiniAppsTests/MiniAppsShortcutIntentTests.swift` | `2ea78322384c6c69ba86613b4043d4d58d17a106` | `50b06959d316b2eecd0cc821bac6bcec20e72d73` |

Those changes were P-authored under the original Main owner grant. The lifecycle source peer is `a66c9ad893f13e6dc06e643a7eef37ec278ffb94`; the initialized-host legacy fixture peer is `a6d0498f3bf59c0fd75f611720705fd3e677cfa2`. Their native/compiler and original-host outcomes remain NOT_RUN. This proposal does not recreate or mutate those leaves.

## Remaining integration and original acceptance

Share owns the other 28 rich Share core paths, including the lower request/state/descriptor and optional Share UI. Main/SQC owns the application publisher. Root owns graph/generator/resource composition and the current PR68 seven protected paths; none is silently included here.

The two original form-error localization keys must be accounted for in Root's current resource composition. The existing `Scripts/OpenUI/build.mjs`, package and lock are unchanged; its original build must materialize current renderer resources later. The tracked generated bridge has not been regenerated, replaced, or claimed compatible. Current package graph/reachability and product-boundary evidence likewise remain pending.

After owner/source composition, use the existing HanlinChatUITests public-ACK and document-commit fixtures, original Share OpenUI/session fixtures, and the b41 original mounted lifecycle fixture in their qualified original targets/hosts. This document grants no execution route or shared-store access. Compilation, generator/resource output, package tests, mounted UIKit/WebKit behavior, Share/Shortcuts system behavior, and owner adoption all remain separate gates.

## Evidence

- Complete inverse: `73d84213b6d3632377064b6e692c558fc6c3ea6c`.
- Strict cumulative patch: `9e6f3575b728d975bc47633a3e31373f3dd39a8d`.
- Original source map: `6409ddc06a249b6ed7276c786a3ca46a2a93dbf0`.
- The source receipt records all five whole identities, current path/mode joins, the 12 reconstructed immediate tree hashes, protected lifecycle spans, the unmodified sixth-file qualification, and the explicit b41 companion identities.
