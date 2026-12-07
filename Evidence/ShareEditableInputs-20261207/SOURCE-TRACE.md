# Editable inputs in the original MiniApp Share surface: source trace

## Status and source boundary

This is a read-only design trace against `95dfb60041f3e8ea913c2dfa39a5515104068cce`, prepared while the separate native/system gates were running. No form support has been implemented or qualified by this document. The actual counter, cancellation and accessibility tests establish only their recorded native subset. The immutable 95 fixture is unchanged.

## Reuse already present

| Original source | Existing responsibility | Use in an explicit Share profile |
| --- | --- | --- |
| `HanlinRichUI/OpenUIBlock.swift` | Original native SwiftUI renderer with its original WebKit interpreter; generation, mounted-view and asynchronous action fencing | Mount the actual original part and state; keep all actions under the existing invocation authority |
| `HanlinRichUI/OpenUICommitScope.swift` | Public `commitPendingChanges(for:validating:)` waits for mounted original input acknowledgments and revalidates owner/generation before and after | Explicit Done completes marked text, awaits ACK, rechecks authority, then persists through the original presentation transaction |
| `HanlinRichUI/OpenUINativeInputState.swift` | Pending native edits win over delayed interpreter snapshots; edit/event sequences reject stale callbacks | Reuse directly; do not mirror pending text in another store |
| `HanlinPresentationKit/MessageOpenUIStateStore.swift` | Original observable typed state and sibling-field delta merge, without database/network/runtime ownership | One state instance for the exact immutable invocation identity; persist its validated snapshot only through the original presentation state |
| `HanlinPresentationKit/PresentationProfile.swift` | Pinned catalog/profile references and host capability/render-target intersection | An explicit extension-specific native OpenUI profile; no implicit promotion of widget or Snippet capabilities |
| `HanlinComponentKit/HanlinOpenUIComponentOverride.swift` | Existing native Input/TextArea bindings and existing Button actions via nativeComponent | Reuse its original input nodes and binding/event behavior, with the actual supported property subset |

All paths in this table are below `Packages/HanlinPresentationSDK/Sources/`. HanlinRichUI depends on HanlinPresentationKit and HanlinLocalization, not HanlinChatUI. The existing AppExtensionsSDK already depends on PresentationSDK; adding the original RichUI product to the optional Share UI target need not pull Hanlin chat or create a renderer/engine.

`OpenUICommitScope` is an acknowledgment coordinator, not a state store or host action. Its source explicitly forbids awaiting commit from a `perform` callback, because that callback would wait for its own interpreter reply. The Share toolbar's Done action is the correct boundary. Failed ACK/validation leaves the draft mounted; it does not authorize persistence, reload, discard or replay. The original package-private cancellation helpers must not be assumed to be public API.

## Exact current gap

The current `HanlinNativePresentationDescriptor` and execution are coupled to `HanlinWidgetEngine` and `HanlinPreparedWidget`. `HanlinExpoWidgetNative/ViewRenderer.swift` supports the declared native widget subset including Button and Toggle but has no TextField, TextEditor or Picker implementation. Adding a form label to that descriptor would not create a functional form.

The original publisher is `AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift`: it publishes native artifacts and the same installed intentEntities. The original Share envelope resolves that installed identity/action and generation; this remains the sole admission route. No separate MiniApp list or result receipts store is appropriate.

A source search in Platform/MiniAppsBridge found no existing PresentationValue-to-HanlinValue conversion at this boundary. This is a scoped search result, not a claim that no converter exists anywhere; before implementing, trace the original Presentation host adapters and reuse a matching conversion if found.

## Proposed smallest coordinated implementation scope

1. Extend the original declaration/publication contract with an explicit immutable rich-presentation artifact/profile reference alongside legacy native-widget presentation. Keep old decoding and widget behavior intact. Resolve this reference in the original installed catalog, including exact action identity, active generation, artifact digest and declared capability profile. Do not mislabel OpenUI as an Expo or ScriptWidget program.
2. Extend the original `HanlinSharedMiniAppRequest` admission for the explicitly declared Share form profile. Keep exact command UUID, text and typed input, canonical limits, expiry, disabled-install rejection and stale-generation rejection. Preparing a request still does not enqueue it. Snippet/widget support remains explicitly separate.
3. Add a thin content adapter inside the existing optional `HanlinMiniAppShareUI` target that mounts original OpenUIBlock, profile and state. Reuse ComponentKit overrides only where the original native target permits them. Do not add a new renderer, JavaScript runtime or action catalog.
4. Extend the original presentation/session implementation to seal the acknowledged validated form output through its existing transaction and revision/terminal rules. Keep the original invocation executor and Get result path. Platform must not import PresentationSDK, which already depends on Platform; presentation-specific adaptation belongs in the upper optional UI layer and lower contracts must stay engine-neutral.
5. Adapt the original Share session's Done path to finish marked text, await the original scope, recheck invocation/mount/profile/generation/revision, and persist/confirm only the resulting acknowledged revision. Cancellation drains the original work and persists the existing tombstone before extension completion. A late ACK cannot reopen a cancelled or committed session.
6. Extend the actual original manifest/compiler/catalog projection after declaration ownership is agreed. Do not advertise components before the native renderer/profile and installed publication path accept them. The independent iTorahShortcutsKit package and existing legacy actions remain independent.

Proposed source owners: root integration owns original Share controller/session and graph; the source-contract owner owns ScriptExtensions contract/admission/state changes; Presentation owner owns original OpenUI/profile extensions only if a missing public capability is demonstrated. This is a review scope, not authorization to modify other owners' live files.

## Definition of done for the first editable form

- Publish a two-field native form through the actual original installer/catalog, then prepare and share its real immutable request; do not insert a competing picker or bypass installation with a synthetic shipping record.
- Type Hebrew and English, including marked-text composition and rapid edits in two fields. The latest values survive delayed interpreter responses and sibling updates; focus/typing are not reset by refresh.
- Delay the original interpreter acknowledgment: Done waits, never closes early, and preserves the mounted draft on timeout or state/schema validation failure. Run the original OpenUI input/commit suites rather than duplicating their implementation assertions.
- Replace generation/profile/artifact or cancel while input and actions are pending: stale callbacks and replies cannot write the next invocation or produce success. Two concurrent invocations keep values and output isolated.
- Exercise cancel-before-ACK, confirm-before-cancel and actual persistence failure with the same durable-winner semantics already qualified for native Share. The system context and exact persisted receipt agree.
- The resulting exact typed output passes the original canonical schema/value limits, is read by the original Get intent for that UUID and is used by the next real Shortcuts action, with the main app absent from the foreground throughout the extension path.
- Verify the actual original input capability/property subset, RTL, accessibility, dark mode and extension memory/loading cost. Unsupported widget/Snippet inputs remain rejected or unadvertised until independently qualified there.

Physical-device and actual Apple Snippet form gates remain NOT_RUN. The original input infrastructure's source safeguards are not a substitute for these real UI tests.

## Coordinated upper-boundary conversion follow-up

Root located the original conversion in `AI_HLY/Downstream/SDK/HanlinApplicationAgentHome.swift`, `performPresentationToolInvocation` (source hash `8adb07a753f2787c66af6412561459ea7ae096028cc620a08a8fbeadb045098c`). The actual source was independently read: canonical JSON is decoded by HanlinJSONValue, converted through HanlinValue.jsonValue(destination: .javaScriptBinary64), then decoded as PresentationValue with its original decoder. An integer the JavaScript destination cannot represent exactly is rejected. The surrounding function also performs an AI host tool invocation; a Share form must not call that dispatching function merely to convert data. Reuse or extract its existing pure conversion at an appropriate upper boundary, preserving that destination check, instead of introducing another codec or importing the AI controller. Validate representability and unsupported native values before entering the interpreter; never silently round arbitrary integers. This remains read-only design work, with no production converter or form implementation added.
