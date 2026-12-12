# Optional native TaskWorkspace adapter for A2UI

## Status and ownership

This is an opt-in adapter over the original Hanlin A2UI processor and
TaskVisualizationKit. It does not install a new task store, task data format,
parser, renderer engine, event queue or permission broker.

The source is additive under
`Packages/HanlinPresentationSDK/Sources/HanlinTaskVisualizationUI/`.
The corresponding tests live under
`Packages/HanlinPresentationSDK/Tests/HanlinTaskVisualizationUITests/`.

### Current source and acceptance scope

At reviewed Hanlin `7c651ecbd9ca36e6d26b61a607185322d712dc3a`, the root
manifest and Presentation SDK both pin TaskVisualizationKit
`c26ea9b07345e0950d2849830bb6e8883016d626`. The tracked
[adapter suite](../../Packages/HanlinPresentationSDK/Tests/HanlinTaskVisualizationUITests/HanlinTaskWorkspaceCatalogTests.swift)
contains 15 Swift Testing methods, including public renderer-capability
serialization. These are current source facts, not a new native execution.

The historical macOS 27 result below remains 14 methods / 27 cases on its
recorded 7 December sources. A later accepted macOS package result at Hanlin
`d32e74e286ef136ffb614d37ed524b3773ecfc63` with the `c26ea9` Kit pin
passed 15 methods / 28 invocations with zero failures. Its
[original evidence](https://github.com/davidpovarsky/hanlin-ai/tree/878ea23bc2894f0cd2fad8d2fd580caf65daa1e6/docs/miniapp-sdk/evidence/a2ui-native-capabilities-macos01)
and [canonical TaskVisualization handoff](https://app.asana.com/0/0/1220883442886052)
retain the distinct source and acceptance scope. Neither package result proves
mounted iOS interaction or an application's durable task commit.

The existing six-method mounted iOS route described below remains
**NOT_RUN for the current source review**. The initial failure and original
publication status are retained verbatim in the historical subsection; they
do not replace the later accepted package results.

### Initial publication record — 7 December 2026 (historical)

The initial source cut is based on Hanlin
`95dfb60041f3e8ea913c2dfa39a5515104068cce`, original A2UI
`3ed9601862ecc78027e20ac80ad8b1b98a5d9079`, and the original
TaskVisualizationKit binding API at
`6492b3bc8c72f1cd8d83f1443df73f0d98b839a0`.

Native adapter runtime execution is **NOT_RUN** at this publication. The original product/dependency sources compiled, but the first focused native cut stopped at a test-only @Observable Host visibility error before executing cases. The one-token private-to-fileprivate test correction is frozen separately for the next actual run; all 27 assertions/arguments and production sources are unchanged.

The optional `HanlinTaskVisualizationUI` package product and its test target are now exposed with the exact Kit pin above. The original generated root graph has been evaluated by native Swift: 131 targets, 59 products and 28 dependencies. All previous graph entries are unchanged, and the original Xcode project producer remains byte-idempotent. See `Evidence/TaskWorkspaceA2UI-20261207/Graph/README.md` for exact source and raw evidence.

This is explicit host opt-in. It adds no default catalog/profile and no application linkage; the original full application resolver/build and a mounted consumer remain separate acceptance gates. Authored tests and successful TaskVisualizationKit-only tests are not adapter acceptance.

Owner handoff:
https://app.asana.com/0/0/1221269337137494

## One original schema and native implementation

`HanlinTaskWorkspaceCatalog.makeExtension(resolveWorkspace:)` returns the
original `HanlinA2UICatalogExtension`. That value contains a single
`TaskWorkspace` schema and its native implementation. The host installs the
extension in the same immutable `HanlinA2UICatalogConfiguration` used for
capability serialization, validation and rendering.

The catalog identifier is
`https://hanlin.ai/a2ui/catalogs/task-workspace/v1`. The presentation reference
is `hanlin.a2ui.task-workspace@1`.

The following function uses only the original configuration API and the
adapter's public resolver type:

```swift
import HanlinA2UI
import HanlinTaskVisualizationUI

@MainActor
func workspaceConfiguration(
    resolveWorkspace: @escaping HanlinTaskWorkspaceCatalog.WorkspaceResolver
) throws -> HanlinA2UICatalogConfiguration {
    try HanlinA2UICatalogConfiguration(extensions: [
        HanlinTaskWorkspaceCatalog.makeExtension(
            resolveWorkspace: resolveWorkspace
        )
    ])
}
```

Supply that same configuration to
`HanlinA2UISession(catalogs:onEvent:)` and call its original
`rendererCapabilitiesJSON(includeInlineCatalogs:)` serializer when composing
the host's AI instructions. `HanlinTaskWorkspaceCatalog.modelGuidance` states
the adapter's actual input and surface limits. A descriptive component entry,
an uninstalled catalog identifier, or model-generated task JSON cannot install
the component.

This adapter does not modify the default catalog, any presentation profile,
Studio, the OpenUI catalog, React, JavaScript, Shortcuts Snippet or Share
Extension. Those consumers require their own original source integration and
surface acceptance before they can advertise support.

## Inputs and original mode binding

Only three component properties are accepted:

| Property | Source and meaning |
| --- | --- |
| `component` | Exactly `TaskWorkspace`. |
| `workspaceID` | An exact host-issued workspace identifier, 1–128 characters. Leading/trailing whitespace and unknown identifiers are unavailable. |
| `presentation` | An original A2UI `@path` binding whose current value is an original `TaskWorkspacePresentation` raw value. |

The original common component fields, including `id`, remain governed by the
original A2UI schema. Additional task records, callbacks and action declarations
are rejected by that schema.

A valid original message sequence is:

```json
{"version":"1.0","createSurface":{"surfaceId":"workspace","catalogId":"https://hanlin.ai/a2ui/catalogs/task-workspace/v1"}}
{"version":"1.0","updateDataModel":{"surfaceId":"workspace","path":"/","value":{"mode":"board"}}}
{"version":"1.0","updateComponents":{"surfaceId":"workspace","components":[{"id":"root","component":"TaskWorkspace","workspaceID":"tasks","presentation":{"@path":"/mode"}}]}}
```

Here `tasks` is valid only if the current host supplied that exact authorized
identifier. The JSON does not define tasks or grant access to them.

The supported mode values come directly from TaskVisualizationKit:
`graph`, `board`, `timeline`, `network` and `table`.
A host/model update to the existing data-model path selects the native mode.
The original native mode picker writes the same path through the original
A2UI data binding. It does not dispatch a task operation or an A2UI event.

Malformed resolved values fail closed; booleans, numbers, objects, arrays,
null and unknown mode names are not coerced into a mode.

## Host-owned source and action authority

The resolver returns an optional `HanlinTaskWorkspaceSource`. Its required
inputs are the original `PresentationMessageIdentity`,
`TaskWorkspaceSnapshot`, a live `isActive` closure, and the host's original
async `TaskWorkspaceAction` handler. The original display-state binding and
graph overlay exclusion frame can also be forwarded.

The source is a typed host value. It is never decoded from model JSON. A host
must resolve only snapshots the current user/session may display. Returning
`nil` makes the component unavailable. Historical snapshots may remain visible
when the host explicitly permits reading them; inactive sources cannot change
mode or perform domain operations.

The `isActive` closure must consult the existing host authority on every call.
That includes session seal/close, cancellation, account or message replacement,
workspace retirement, and the host's current authorization. Capturing a constant
`true` does not establish those guarantees.

The original action handler remains responsible for validating task IDs,
permissions, dependencies and canonical persisted data. It must return only
after the existing durable commit acknowledgment. Dispatching or queuing an
event is insufficient. Errors and task cancellation must propagate from that
handler.

The adapter performs no A2UI void action relay as a substitute for this
acknowledgment. It adds no background worker, retry policy, persistence or
independent cancellation registry.

### Stale work and outcome ordering

Before a domain action starts, the adapter checks the original node identity,
workspace identifier, binding path, original message identity, current host
authority, mount/enable state, and the exact snapshot that was displayed.
A changed snapshot requires a fresh rendered callback before a task operation
can proceed. Mode changes may follow a newer authorized snapshot because they
only affect the original display binding.

A retained binding cannot adopt another node, workspace or data path. A retained
action cannot start work after the original session is retired or after its
view is unmounted/disabled. Each mounted/enabled interval has a local lease;
remounting or re-enabling the same view cannot revive older callbacks. The
optional original display-state binding uses the same live authority and lease
checks, so retired callbacks cannot write current host preferences. No display
state is copied into a new store. Identically named nodes in separate sessions retain
their original identities and cannot substitute for each other.

An already-cancelled caller does not enter the host handler. Cancellation while
waiting is carried by the same Swift task to the original async handler; the
host must implement its real cancellation behavior and report whether a commit
has already won. The adapter does not claim that closing a view can undo a
durable host operation.

A successful acknowledged host commit remains successful if the view/session
is retired or the caller is cancelled afterward. The adapter deliberately has
no post-success cancellation or retirement check that would falsely relabel
committed work as a failure. Future work is still rejected by the original
authority checks.

## State and surface limits

The existing TaskWorkspaceView receives the original snapshot, bound mode,
optional TaskWorkspacePresentationState binding, graph overlay exclusion frame
and async domain action handler. No visual task mapping or task store is copied.

The view keeps its identity across same-workspace snapshot updates, and changes
identity when the original message/workspace owner changes. It uses the original
Kit's five native views and their own controls. The host must provide a
sufficiently sized scrolling surface.

There is no claim that this workspace is suitable for a constrained Snippet,
a Share Extension, a JavaScript runtime or every presentation profile. There
is no change to the original MiniApps main screen.

## Focused validation contract

The new test suite executes the actual original Hanlin A2UI processor, schema,
Node, data model and native implementation lookup. The async host closure is
an explicit test boundary: it verifies waiting, cancellation, failure and
ordering, not any application's real database persistence.

The following 14-method / 27-case inventory records the original 7 December
suite. The current 15-method source and later macOS package result are
distinguished above.

The authored suite has 14 test methods / 27 expanded cases covering:

- Explicit catalog installation, original capability serialization and native
  builder lookup.
- Rejection of undeclared data/action fields and invalid component inputs.
- Original mode binding in both directions, all five modes, snapshot refresh,
  retained binding isolation and zero domain/event dispatch for mode changes.
- Real production mount leases across unmount/remount and disable/re-enable;
  retired mode, display-state and domain callbacks stay invalid while fresh
  callbacks work. Original display-state changes survive snapshot refresh.
- Unknown sources, stale node/workspace/path/message/snapshot, disabled or
  unmounted content, and original sealed/closed session isolation.
- A held original async handler that must acknowledge before completion.
- Exact host failure, task cancellation and prevention of later work.
- Successful committed outcome retained after retirement or late cancellation.

The 27 adapter runtime cases are **PASS** on the exact source and native
artifact documented in the acceptance section below. Earlier failed and
unexecuted attempts retain their original evidence and are not relabeled. A native mounted
consumer, production host persistence, iPhone/iPad layout, Hebrew/English,
RTL, dark mode, accessibility and physical-device acceptance are separate
gates. None is inferred from source-only checks or the previous Kit-only proof.


## Native contract acceptance — 7 December 2026

The optional adapter's original macOS contract gate passed 27 of 27 authored cases (14 Swift Testing methods) on the unchanged product source d7f239d81244a6fc7137066d48f479dbd9f166fd and final test source 592f2d32724d085b2a24e377f923e9a389f45d8d. The gate uses the original A2UI processor, schema, Node/data model and TaskVisualizationKit interfaces with real asynchronous handler acknowledgment and cancellation. The host-handler fixture does not claim application database persistence.

The original native catalog retains only the renderer-local system function @index. Its original v1 wire serializer omits system functions and emits a rejecting empty anyFunction union. The adapter does not advertise a domain callback or task operation to model content.

See [the full acceptance report and retained failures](../../Evidence/TaskWorkspaceA2UIAdapter-20261207/ACCEPTANCE.md). This result does not qualify a mounted Hanlin consumer, iOS UI, Share Extension, Snippet, or a release. Those remain separate gates; default catalogs and profiles are unchanged.

## Existing mounted consumer and remaining host integration

The original [MediaReplayUI host](../../docs/a2ui/MediaReplayUI/App.swift)
already contains `TaskWorkspaceReplayFixture`. It installs the optional catalog
in one `HanlinA2UICatalogConfiguration`, passes that same `catalogs:` value to
`HanlinA2UIResultStore.registerModelPart`, and renders the registered projection
through `HanlinA2UIProjectedResultView`. Its typed action acknowledgment changes
only fixture-owned in-memory state. It is not evidence of application database
persistence.

Reuse the original [preparer](../../docs/a2ui/prepare_media_replay_ui.py),
[runner](../../docs/a2ui/run_media_replay_ui.sh), and
[UI methods](../../docs/a2ui/MediaReplayUI/MediaReplayUITests.swift).
The existing [native workflow](../../.github/workflows/build-ios26-unsigned-ipa.yml)
accepts `target_validation_group: a2ui_media_replay_ui` with
`testflight_upload: false`. Set `exact_test_selector` to these six existing
names, separated by commas or whitespace:

- `testTaskWorkspaceUsesInstalledCatalogAndOriginalModeBinding`
- `testTaskWorkspaceWaitsForTypedAcknowledgmentAndReportsFailure`
- `testTaskWorkspaceDisableUnmountAndRetirementKeepOriginalAuthority`
- `testTaskWorkspaceRejectsUnknownSourcesInvalidModesAndHistoryActions`
- `testTaskWorkspacePendingHideCancelsAndRemountKeepsTheOwner`
- `testTaskWorkspacePendingDisableCancelsAndReenableAcceptsANewAction`

The runner also accepts each name prefixed with
`MediaReplayUITests/MediaReplayUITests/`. An empty selector selects all 18
original UI methods, including the 12 media methods. The workflow uses the
existing `xcode-27` job with its 35-minute limit and always uploads the original
evidence directory. The runner retains its 10 GiB disk preflight, fresh
scratch/device setup, exact dependency pins, bounded native execution, and
checks for every selected passed case, unchanged resolved lock and actual UI
screenshots. Listing this route does not claim that it has run for the current
source.

A production MiniApps host still needs an explicit owner-approved integration:
select the optional `HanlinTaskVisualizationUI` product through the original
SDK generator/installer, supply authorized workspace identifiers and current
typed snapshots/message identities, and connect the existing live authority
predicate and async action handler to that host's real task store. The handler
must acknowledge the actual durable commit; the mounted fixture's acknowledgment
cannot substitute for it. Keep the same catalog configuration through
capability serialization, validation, registration and rendering.

The existing mounted route exercises the adapter. Production host acceptance
must additionally exercise the real host's authorization, cancellation,
replacement and durable commit boundary. It does not register TaskWorkspace in default profiles or establish
JavaScript/TSX, Share Extension, Shortcuts Snippet, or physical-device support.
Those surfaces retain their existing restrictions and separate acceptance.
