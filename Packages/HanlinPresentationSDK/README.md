# Hanlin Presentation SDK

An iOS/iPadOS 27 Swift package for presentation in an existing host. It contains
no model engine, account singleton, permission broker, application database, or
network backend. The original Hanlin app imports these canonical implementations.

## Products

- `HanlinLocalization`: the original localized string catalogs, images, semantic
  colors and shared bundle access.
- `HanlinPresentationKit`: versioned profiles/catalogs/shells, conversation
  assignments, per-message state and chronological OpenUI inline framing.
- `HanlinRichUI`: the original pinned Thesys React renderer and component library
  in a local WKWebView; native SwiftUI controls and Swift Charts use the same
  upstream `lang-core` parser, evaluator, bindings, action plans and query manager.
- `HanlinChatUI`: the original Composer, native editor, message bubbles, Markdown,
  code fences, scrolling, motion, shimmer, inline consent and host composition.
- `HanlinAgentActivityCore`: original activity/run DTOs, composition, projection
  and immutable activity snapshots.
- `HanlinAgentActivityUI`: the original activity hierarchy, detail disclosures,
  step rows and approval presentation with host-owned callbacks.
- `HanlinA2UI`: original A2UI sessions, result ownership, official surfaces and
  rich media; see [the A2UI entry points below](#original-a2ui-and-rich-media).
- `HanlinMiniAppsUI`: the original independent `HanlinMiniAppsLibrary` and
  `HanlinMiniAppsServices`. The current rich catalog and runtime-aware companion
  composition belong to `HanlinApplication`; see [the MiniApps guide](../../docs/SDK/HanlinMiniAppsSourceOwnership.md).

Hanlin imports the canonical `HanlinMarkdownView`, A2UI renderer and rich-result
owners from these products. Its former UI implementation paths are aliases or
host adapters; the host retains its actual conversation, persistence and transport
ownership. Marked rich blocks stay ordered inside the same existing assistant
row. OpenUI itself has no A2UI compile flag.

## Host configuration

```swift
import HanlinPresentationKit
import HanlinRichUI
import HanlinChatUI

let descriptor = try OpenUICatalogs.host(appID: "my-app", research: true,
                                      capabilities: ["original-host-actions"])
let resolved = try ProfileResolver.resolve(host: descriptor,
    conversationID: conversationID, assignment: savedAssignment)
let state = MessageOpenUIStateStore(snapshot: savedMessageSnapshot)
state.onChange = { snapshot in
    // Persist in this host's EXISTING message row, not a new chat database.
}
```

The host supplies its original transcript and composer to `HanlinChatView`, and
its source viewer to `HanlinResearchShell`. Profiles choose a shell independently
of their component catalog. The bundled standard and Torah research catalogs
are examples, not hardcoded global application settings. A second host can use
different defaults and conversation assignments without sharing message state.

`OpenUIRendererConfiguration` accepts a host-owned local resource directory and
optional native component provider. Extend the original upstream library in the
asset build, export its exact versioned schema/prompt, and provide the corresponding
native view through this hook. Neither prompts nor model output may install code.
Keep previous catalog IDs and assets when registering a new version, so saved
messages continue using their original `ResolvedPresentationProfile` snapshot.

## Canonical Composer and Markdown

`HanlinChatUI` now owns the original `HanlinMorphComposer`,
`NativeMultilineTextEditor`, `HanlinDetachedCapabilityChips` and
`HanlinMarkdownView`, alongside motion, tool headers and inline consent.
Hanlin's old file paths contain compatibility aliases or host adapters, not a
second implementation. Drafts, selected models, capabilities, SwiftData,
selection destinations and source navigation remain with the importing host.

```swift
import SwiftUI
import HanlinChatUI

struct HostInput: View {
    @Binding var draft: String
    @State private var height: CGFloat = 38
    let send: () -> Void

    var body: some View {
        NativeMultilineTextEditor(text: $draft, textHeight: $height,
            maxHeight: 180, usesAutomaticLineLimits: true,
            onSendMessage: send)
            .frame(height: height)
    }
}

// Uses the exact original SwiftStreamingMarkdown dependency and LaTeX renderer.
// Host menus, selection, code-fence and source-link modifiers stay injectable.
// HanlinMarkdownView(text: answer, onRendered: didRender)
```

The Markdown dependency is pinned to the same commit as the app. Existing media,
fonts, selection menus and citation rendering have one implementation. A host
explicitly supplies its image policy and scoped citations; the SDK stores no
source or conversation database. Favicon decoding is bounded and performed away
from the main actor.

## Stream and state

Use the existing model text stream. No Thesys API key is required:

````text
Ordinary Markdown before the controls.
```openui-lang renderTarget=react
$budget = [1200]
$nights = "3"
root = Stack([Input("nights", "Nights", "text", null, $nights)])
```
Ordinary Markdown between the blocks.
```openui-lang renderTarget=swiftui
root = Stack([TextContent("Budget: " + $budget[0] + ", nights: " + $nights)])
```
````

The model chooses each block's target. A full answer may be one fenced program;
it is not required for shared state. Each message owns one state store. Original
React `initialState/onStateUpdate` and native control bindings read/write that same
store. Renderer deltas preserve sibling form fields and avoid echo loops. The
host persists snapshots with the original message and conversation identity.

`Scripts/OpenUI/build.mjs` emits the exact catalog instructions with the upstream
`inlineMode` option. Supply them through the host's existing system/developer
prompt for any selected text model. The native catalog advertises only implemented
controls; the React target retains the complete upstream library.

## Actions and authority

`OpenUIBlock.perform` returns every tool, action and link event to the original
host with immutable application, conversation, message and part identity.
Hanlin's adapter resolves its original Session/Host, original catalog, consent,
dispatcher and ordered pending-before-effect persistence. It does not execute
JavaScript produced by the model. Read-only history recreates no tool grants.

The existing model-tool numeric provenance guard is retained for normalized
Query/Mutation arguments: unverified numeric leaves are rejected before dispatch.
Local numeric form bindings work normally. This existing restriction is not
silently bypassed or relabeled as provider-original input by the presentation SDK.

## Building the pinned assets

From `Scripts/OpenUI`: `npm ci --ignore-scripts --no-audit --no-fund`, then
`npm run build` and `npm test`. Versions and integrity are pinned in the lockfile.
Generated runtime/CSS/prompts/notices are committed as package resources; app
builds do not need npm or a remote rendering website. The community Swift port
is not copied because its source license was not verified. Native views use the
MIT upstream core rather than reimplementing the grammar or expression language.

## Verification scope

Portable Foundation tests cover scope, catalog version persistence, state merge,
disclosure state, JSON and mixed-stream framing. Node tests exercise the actual
upstream parser/store/evaluator, cross-block bindings and Query/action handoff.
These do not prove UIKit/WebKit rendering. Original-app XCUITest and exact-source
Xcode evidence are recorded separately under `docs/continuation-20261117`.

The Torah sample is a reusable catalog and reference shell. It is not an Otzaria
ActionCore adapter, has no local Torah database, and does not prove Otzaria native
integration. That work belongs to the separately authorized Otzaria phase.

## Original code fences and transcript scrolling

The SDK also owns the production Mermaid/diff renderer and its pinned local assets.
ChatCodeFenceView(blockID:kind:source:onTrace:) provides the original source toggle,
copy/share/expand actions, diff layouts and WebKit preview. ChatCodeFenceEngine,
ChatCodeFenceDocument and ChatCodeFenceWebView are public for hosts composing
their own containers. Asset validation, renderer cache, cancellation and the
script-disabled visible document remain the original implementation.

ChatAutoFollowController, ChatAutoFollowLayout and ChatScrollViewHandle expose
the original coalescing, user pause/resume, finite geometry checks and native
viewport lifetime management. A host binds its real UIScrollView and conversation
ID; it keeps ownership of its transcript and scroll position actions. Creating a
controller does not select a conversation or access an application singleton.

An optional HanlinPresentationTraceHandler routes diagnostics to the host's
existing sink on the main actor. The SDK does not open an application log file.
Hanlin injects its existing logger; importing apps can provide their own sink.
The app's former source paths are aliases, and the asset builder writes directly
to the shared package so upgrades cannot recreate an app-only renderer.


## Original A2UI and rich media

`import HanlinA2UI` provides the original Hanlin A2UI implementation as a separately
selectable module. The app's former A2UI and media files now contain aliases to this
module; the original schemas, renderer, owner lifecycle, interactions and visual
implementation have one owner. The module enables its Apple UI implementation
without requiring the host to define `HANLIN_A2UI_POC`.

- `HanlinA2UIResultStore`, `HanlinA2UIResultKey` and `HanlinA2UIResultEventSink`
  preserve the existing run/result identity, ordered input and generation lifetime.
- `HanlinA2UIResultProjection`, `HanlinA2UIResultProjectionSource`,
  `HanlinChatContentProjection` and `HanlinChatContentProjectionSource` provide the
  original read-only tool and model content projections.
- `HanlinA2UIProjectedResultView` and `HanlinA2UIResultView` render the same official
  surfaces that Hanlin uses. The caller chooses placement, sizing and inherited
  SwiftUI locale, layout direction, accessibility and enablement.
- `HanlinYouTubePlayerView`, `HanlinImageGallery`, `HanlinSourceCard` and their data
  types expose the original iOS media components separately. The original request
  buttons, background/disappearance cleanup, source links and preview interactions
  are preserved. `HanlinRichMediaStore.shared` retains its bounded on-demand cache.
- `HanlinA2UIIngress`, `HanlinMediaCatalog`, `HanlinRemoteMediaURL`,
  `HanlinMediaAddressPolicy`, `HanlinYouTubeVideo` and `HanlinYouTubeDocument` expose
  the shared admission, catalog and normalized-media contracts.

Register a result outside `View.body` using the host's existing run/result/call
identity, retain the event sink, and feed complete ordered messages through
`store.receive(_:sequence:for:)`. Render its projection with
`HanlinA2UIProjectedResultView(projection:)` wherever the host needs it. Successful
producer EOF calls `finishRun` and keeps original controls alive under their
existing owner. Cancellation/failure calls `sealRun`; chat teardown calls
`discardAll`. An inline or expanded view does not own teardown and cannot revive a
replaced generation. `HanlinA2UISession` is also public for standalone original
surfaces and complete-graph validation.

The upstream A2UI revision remains
`3ed9601862ecc78027e20ac80ad8b1b98a5d9079`; SwiftSoup retains the app's revision
`bba848db50462894e7fc0891d018dfecad4ef11e` (2.8.7). Media typography comes from
`HanlinPresentationKit`. There are no copied A2UI resource assets. YouTube's
`Bundle.main.bundleIdentifier` deliberately remains the installed host identity,
not a package bundle identifier.

`docs/a2ui/prepare_exact_pin_proof.py` stages the canonical SDK module and actual
app aliases as separate targets. Existing test assertions are retained; the
internal lifecycle-test hook remains `DEBUG` and requires `@testable import
HanlinA2UI`. The Oracle portable proof passed the original eight ingress and seven
media-admission tests through the public module. The 38 original Apple SDK/SwiftUI
cases require the native proof route; a Linux result does not certify those cases.


## Original translations and visual resources

`HanlinLocalization` owns the original `Localizable`, `MCPLocalizable` and
`RuntimeLocalizable` catalogs, preserving all English, Hebrew and Simplified
Chinese values. Its public `HanlinLocalization.bundle` is shared by the original
application module, chat UI, A2UI and OpenUI. Hosts do not need to copy Hanlin's
translation tables or visual assets into their own bundles.

The 70 original image sets and 18 original color sets live in the same resource
target. `Color.hanlinHLBlue` and the other prefixed color accessors keep the
original colors and dark/light variants. `Image(hanlinAsset:)` selects the shared
bundle for original Hanlin assets and preserves host-bundle lookup for names
owned by a hosting app. Hanlin's app-only AppIcon and AccentColor remain in its
app catalog. Its original launch storyboard still refers to `applogo`; an asset
catalog symlink points to the single canonical SDK image source.

SwiftUI controls use narrow `hanlin:` forwarding initializers that build the same
native control and original `Text` label, selecting the SDK bundle. Native Text
overloads handle navigation, alerts and accessibility. Original labels still
follow the host's SwiftUI locale; dynamic model/user content remains verbatim.
The legacy rename field retains its original `onCommit` callback and reads the
host locale for its localized prompt. `MCPL10n`, `RuntimeL10n` and `SkillL10n`
retain their original dictionary/table lookup and formatting implementations in
the shared module.

The package manifest must set `defaultLocalization: "zh-Hans"`, process the
`HanlinLocalization/Resources` directory and add `HanlinLocalization` as a
dependency of UI consumers. Canonical resources are processed into their own
bundle; they are not resolved through the host's `Bundle.main`. The runtime/JSON
application bundle remains a separate concern.

### Maintaining resource routing

`Scripts/Localization/route_shared_resources.py` compiles its adjacent SwiftSyntax
source using the selected Swift toolchain's own parser modules. It audits the
original application and presentation sources, selects actual syntax nodes, and
checks every original string segment before applying any write. Embedded scripts,
comments, dynamic message text, unrelated bytes and callback structure are
preserved. Reapplying the transform is idempotent.

```sh
python3 Scripts/Localization/route_shared_resources.py --root . --report /tmp/hanlin-resource-routing.json
python3 Scripts/Localization/route_shared_resources.py --root . --report /tmp/hanlin-resource-routing.json --apply
```

The migration receipt records 115 transformed source files and 301 unchanged
original resource files. Oracle verification covers parsing, literal/source
provenance, original catalog integrity, idempotency and public bundle ownership.
`HanlinLocalizationTests` contains focused Apple acceptance cases for all three
locale tables, native control types and original UIKit assets. Native compilation,
visual locale checks and Xcode's launch-asset symlink handling require the Apple
gate; portable results do not certify them. The existing packaged-translation
validator now checks the SDK bundle embedded in a built app and keeps historical
`--git-ref` support for earlier app-bundle receipts.

The forwarding API follows Apple's documented native types and initializers:
[Text localization](https://developer.apple.com/documentation/SwiftUI/Text),
[Picker labels](https://developer.apple.com/documentation/swiftui/picker/init(selection:content:label:)),
[Section headers](https://developer.apple.com/documentation/SwiftUI/Section/init(content:header:)),
[TextField labels](https://developer.apple.com/documentation/swiftui/textfield/init(text:prompt:label:)),
and [ContentUnavailableView](https://developer.apple.com/documentation/swiftui/contentunavailableview/init(_:systemimage:description:)-4490a).


## Durable rich task and reminder content

`HanlinRichDocument` in `HanlinPresentationKit` persists ordinary mixed Markdown
and original OpenUI source, a human-readable `plainText` fallback, and the existing
`MessagePresentationSnapshot`. The format has one immutable host/container/item
identity and schema version 1. It does not add another parser, component library,
backend, task store, or task/reminder authority.

```swift
let document = try OpenUICatalogs.richDocument(
    appID: "my-app", containerID: workspaceID, documentID: taskID,
    source: existingDescription, plainText: existingDescription)

HanlinRichDocumentView(document: document, onChange: saveThroughExistingTaskStore) { action in
    // Check action.identity against this live item and allowlist the action ID.
    // Route accepted actions through the existing task/reminder mutation path.
    try await performOriginalHostAction(action)
}

// In the host's existing draft/save/undo flow:
HanlinRichDocumentEditor(document: $draft, actions: [
    .init(id: "complete", title: "Complete task")
], perform: performOriginalHostAction)
```

The editor offers text, checklists, cards, editable tables, charts, forms, links,
and host-approved action buttons. Table/chart rows and form/checklist fields are
normal labeled controls; users do not write OpenUI or JSON. Original bound values
remain editable inline and survive reopening. Text sections retain their position
between rich blocks; content can be reordered and removed. Whole-document draft
undo and the final transaction remain in the host's existing editor/store.

The actual content is drawn by `HanlinMarkdownView` and `OpenUIBlock`. The original
OpenUI interpreter, React components and local assets are used unchanged. Native
controls use the same upstream evaluated tree. EditableTable selects the original
React renderer because it has no native component mapping. OpenUIBlock now has
UIKit and AppKit adapters to that same runtime, and passes the host's locale and
layout direction to the bundled web content. On macOS, prose uses Foundation's
Markdown attributed-string presentation because the original streaming Markdown
implementation is UIKit-specific.

Select `HanlinPresentationKit`, `HanlinRichUI` and `HanlinChatUI` through the
original SDK installer, retaining the host's existing selected products. Do not
copy these renderer sources into a consumer or replace its dependency resolver.

Use `encodedJSON()` and `decodeJSON(_:expectedIdentity:)` at persistence/transport
boundaries. Source and plain text are each bounded to 64 KiB, state to 64 KiB,
the complete JSON document to 128 KiB, and the mixed document to 128 parts. Hosts
may impose smaller combined envelope limits. Failed validation never truncates or
rewrites source. Keep unsupported/future JSON untouched, display the existing
plain description, and let a newer compatible application reopen it. Use
`reidentified(to:)` when copying an item; a new item gets a new scoped identity
and independent persisted state. Cross-host rebinding is rejected.

`HanlinRichDocumentAction` uses the original `@ToAssistant` event with an explicit
`hanlinDocumentAction` context field. `PresentationAction.richDocumentActionID`
extracts that field and `richDocumentURL` extracts original link events. Saved
button labels, state and capabilities never authorize an effect. Hosts validate
the current item identity, resolve live state and their own permitted actions,
and reject unhandled tool/query events. Rendering a block is not a task action.

Cloud/MCP consumers use the original portable helper `Scripts/SDK/rich_document.mjs`
and its pinned `Fixtures/RichDocument/catalog-template.json` from the same SDK
revision. `createRichDocument` receives trusted host/item identities plus source
and plain text, with optional validated same-item previous state; `decodeRichDocument`,
`encodeRichDocument` and `reidentifyRichDocument` apply matching bounds and scope.
The helper uses the original immutable catalog, never executes the DSL, and does
not accept model-provided identities, profiles or permission grants. Consumer
copies must be pinned and mechanically verified against this original source.

The exact-source Foundation and original-runtime proof is recorded in
`docs/agent-sdk/evidence/rich-documents-20261129`. Native consumer compilation,
real UI acceptance and release evidence remain separate gates.


### Human fallbacks after interactive edits

`try document.updatingSnapshot(snapshot)` returns a complete normalized document.
It keeps original source and typed field state intact, updates `plainText` with
current human values, and preserves the original human summary as a prefix. An
optional `plainTextBaseBytes` UTF-8 boundary identifies that prefix, so repeated
edits and JSON reopening replace the generated suffix rather than accumulating
old values. Technical field keys, component type tags and row IDs are omitted.
The generated suffix is bounded by both the plain-text and complete-document byte
limits; an ellipsis may shorten that summary while the full source/state remain
unchanged. The decoder validates that the optional boundary ends on valid UTF-8.
Older version-1 documents do not need this optional field.

`HanlinRichDocumentView` performs this normalization for original field callbacks.
The manual editor also normalizes insertion and prose edits. A host replacing
source/summary through AI or MCP should normalize before deriving its existing
plain description, search text, or opted-in notification content:

```swift
draft.source = newSource
draft.plainText = newHumanSummary // Explicitly starts a new summary prefix.
if resetState { draft.snapshot.values = [:] } // Only when explicitly requested.
let normalized = try draft.updatingSnapshot(draft.snapshot)
let richJSON = try normalized.encodedJSON()
let fallback = normalized.plainText
```

`encodedJSON()` remains a validating codec; it does not silently mutate a host's
draft. In the portable original SDK, `createRichDocument` normalizes retained
state automatically and `projectRichDocumentState(document, values?)` handles
explicit state updates. A requested reset passes no previous document to the
factory, or reprojects after clearing its state. Normalizing a saved snapshot
never invokes an action, query or tool.
