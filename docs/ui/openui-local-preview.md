# Local preview with the original OpenUI renderer

`OpenUIRendererConfiguration` has an additive, finite consumer policy. The
existing default remains `.live`. `.localPreview` uses the same bundled native
OpenUI parser, evaluator, state store, WK bridge and SwiftUI controls, with
acquisition and external action entry points closed.

This policy is for a caller-owned, ephemeral preview. It does not create a
provider, session, permission grant, persistent document, alternate interpreter,
or new action dispatcher.

## Public API

```swift
public enum OpenUIRendererPolicy: Sendable, Equatable {
    case live
    case localPreview
}

// OpenUIRendererConfiguration remains @MainActor.
public init(
    resourceDirectory: URL? = OpenUICatalogs.resourceDirectory,
    policy: OpenUIRendererPolicy = .live,
    onPreviewAction: (@MainActor (PresentationAction) async throws -> Void)? = nil,
    nativeComponent: ((OpenUINativeElement, OpenUINativeActions) -> AnyView?)? = nil
)
```

The optional `nativeComponent` remains the last parameter, preserving existing
trailing-closure callers. `.bundled`, the ordinary `OpenUIBlock` initializer and
existing live callbacks keep their defaults. `PresentationAction` and the
canonical OpenUI event wire schema are unchanged.

A preview caller supplies a separate `MessageOpenUIStateStore` initialized from
its supplied snapshot. Do not reuse a live message/document store, install a
persistence callback on that preview store, or pass a callback that performs a
business action. For example, after creating that local store, a host can bind
only the canonical prompt to its local draft:

```swift
let previewConfiguration = OpenUIRendererConfiguration(
    policy: .localPreview,
    onPreviewAction: { action in
        guard action.identity == previewState.identity,
              action.partID == part.id,
              action.name == "action",
              let event = action.parameters["event"]?.object,
              event["type"] == .string("continue_conversation"),
              let prompt = event["humanFriendlyMessage"]?.string,
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        localDraft = prompt
    }
)

OpenUIBlock(part: part, state: previewState,
    configuration: previewConfiguration,
    perform: existingLiveCallback)
```

The final callback remains required by the original block API. The strict
preview path never invokes it. `onPreviewAction` is a distinct, declared local
callback; its presence does not enable tools, queries, URL opening or custom
actions. A host must keep this callback local. The SDK cannot constrain code
inside a caller callback or an external observer of the supplied state store.

## Supported behavior

| Original feature | `.localPreview` behavior |
| --- | --- |
| Input, selection, dates, toggles and other native form bindings | Original local state updates and validation remain available. |
| `Set` and `Reset` | Original evaluator updates only the supplied local state. |
| `ToAssistant` and the original implicit button prompt | Enabled only when `onPreviewAction` is present; delivers canonical `continue_conversation` to that callback. |
| Canonical prompt metadata | The original `humanFriendlyMessage`, `params.context`, `formName`, `formState`, message identity and part ID are retained. |
| Initial queries, rerender queries and queries after local edits | Query acquisition is not activated; no provider is supplied to the original query manager. |
| `Run`, `OpenUrl`, custom actions and unknown action steps | Controls are disabled and direct action execution is rejected. |
| Composed action plans | The entire original plan is checked before its first step. A forbidden later action prevents an earlier `Set` or `Reset`. Original parser diagnostics also fail closed when an unknown step could have been dropped during composition. |
| Images and image galleries/list rows | Existing alt text/placeholder is retained. Preview does not construct `AsyncImage` or acquire any URL, including local-file or data URLs. No image-byte import API is added. |
| Native Markdown | Visible text, inline formatting, whitespace and selection remain. Link and image URL attributes are removed; the native subtree also discards `openURL`. |
| Ordinary production `perform`, tool messages and native URL navigation | No invocation from the strict preview; direct bridge messages are validated independently of the visual disabled state. |

A missing `onPreviewAction` disables/rejects prompts instead of reporting a
successful no-op. It does not disable forms or local `Set`/`Reset` operations.
Live actions and resource behavior retain their existing paths.

## Explicitly unsupported preview configurations

Strict preview supports only `.swiftui`, the bundled resource directory and the
original native components. React, missing/custom resource directories and a
custom `nativeComponent` closure produce the existing localized **Preview
unavailable** presentation before the evaluator or custom mapping is mounted.
The accessibility identifier is `hanlin-openui-preview-unavailable`.

The package-only block initializer with `OpenUICommitScope` and/or
`validateState` is also unavailable in preview: those callbacks may flush or
validate a persistent document. Use the ordinary public initializer and the
preview's ephemeral original state store. The policy cannot infer whether an
arbitrary external `onChange` closure persists state.

The canonical bundled hidden page loads its local `bridge.js` and `bridge.css`.
Its existing CSP confines scripts/styles/fonts to local or declared inline/data
sources and denies connections. The live React CSP still permits HTTPS images
and media; it is not a blanket network prohibition. Strict preview never mounts
that React target, and the current bundled stylesheet contains no URL imports
or remote font/image URLs. Its native image acquisition is blocked separately
as described above. This unit does not add a browser or loosen the CSP. Custom
assets are never accepted as strict preview assets, even if a caller labels
them as local.

## Ownership and generation changes

Policy and local-callback availability participate in the original coordinator
source generation. Reconfiguring the same part/state/assets from live to
preview retires pending live replies and replaces the original JS native
runtime through its existing disposal path. Old-generation bridge messages
cannot enter the new callback path. No second runtime or lifetime store is
introduced.

The standardized resource directory also forms the identity of the original
WK representable. Changing custom live assets to bundled preview therefore
recreates the actual WK page; checking only the new configuration would leave
the old page loaded. Same-resource policy changes retain that WK owner and use
the existing generation mechanism.

An action that already entered a live host callback before a policy change may
have started external work. Cancellation and stale-reply rejection do not roll
that work back or force a non-cooperative host task to stop. The preview policy
governs new work and replies after the boundary, not effects already performed
by a prior live caller.

## Reproducible source and portable checks

The JS changes belong to `Scripts/OpenUI/native-runtime.mjs` and `bridge.jsx`.
The upstream parser/evaluator/query manager and lockfile are unchanged. Rebuild
the packaged asset only through the existing pinned `build.mjs`:

```sh
cd Scripts/OpenUI
npm ci --offline --ignore-scripts --no-audit --no-fund
npm_config_offline=true node build.mjs
node --test native-preview.test.mjs
node --test bridge.test.mjs native-input-order.test.mjs
```

Reuse an already verified install and matching build/test evidence when the
source has not changed. The offline install requires the exact locked packages
and platform esbuild binary to be present in the existing cache. It must fail
rather than silently fetch a fallback binary. Only packaged `bridge.js` changes
in this unit; CSS, HTML, catalogs, prompts and legal files remain unchanged.

The 18 new Node cases execute the original runtime and shipping bridge, with
the existing WK endpoint/DOM test seam. They cover query suppression at initial
render and local updates, atomic mixed actions, original parser diagnostics,
custom and unknown actions, nil callback, local form metadata, list-item gates,
live positive controls, source generation retirement, and the exact Agent Home
preview program. The two existing affected suites contribute 17 further cases.
Node results do not establish SwiftUI or WK runtime acceptance.

## Apple acceptance still required

`OpenUILocalPreviewTests` adds nine methods / fifteen cases to the existing
`HanlinChatUITests` source directory. It uses the actual public block, original
bridge/resources, native controls and an actual scene supplied by the original
native test host. It is not an alternate application or provider harness.

The cases cover dedicated versus production callback counts, source/state
hydration, nil-callback rejection, pending live action retirement, custom-page
to bundled-page replacement, unsupported configurations and persistent hooks,
Markdown URL-attribute removal, and all four image mappings. Image observation
requires a real live `AsyncImage` URL request through the Foundation URLProtocol
seam before the preview zero-request assertion is eligible. If that platform
pipeline cannot be observed, the test fails its positive control; missing
observability is not accepted as proof of no acquisition.

The Markdown attribute case verifies the original native mapping helper. The
separate original Agent Home UI suite must verify visible text, no actionable
link, real form typing, disabled external controls, local-draft behavior and
Cancel/reopen on the app's actual editor route in English and Hebrew. Source
inspection covers all image URL schemes; the mounted request observation uses
unique HTTPS URLs and does not claim to observe every filesystem API.

At source handoff, Google Swift frontend checks are syntax-only. Apple SDK
compilation, test target membership, real scene/window lifecycle, WK resource
ownership, callback behavior, URL observation and the original-app UI suite
remain **NOT_RUN** until the integration manager admits and records native
execution. Existing unrelated successful tests are retained, not replayed to
inflate this unit's acceptance.
