# Original application SDK coverage and model selection — 2026-11-28

## Scope and source ownership

This audit starts from the shipping source of Hanlin AI 0.7.3 (149201),
commit `27c76c023a379dab86734b5d7ec51662f2c8eb59`. It covers the original
application's UI, engines and model-management integration. It does not claim
that the separate, unfinished MiniApps integration branch has shipped.

The original application is already an SDK consumer. The root `Package.swift`
exports product `HanlinApplication` with module `AI_Hanlin`. That module
compiles the original `AI_HLY` implementation files in place. Its source list
contains every Swift file under `AI_HLY` except `AI_HLY.swift`: 517 original
implementation sources in the shipping base, with no omitted implementation
file and no second copy created by this change.

`AI_HLY/AI_HLY.swift` is the host's `@main` entry point. It imports
`AI_Hanlin`, constructs one `HanlinApplicationContext(configuration: .hanlin)`,
uses `HanlinApplicationScene`, and registers the SDK's App Intents packages.
The native `HanlinApp` target links `HanlinApplication`. The executable
source exclusions in `Scripts/SDK/update_project.py` prevent compiling the
original implementations a second time in the app target.

Internal access control on an implementation view or engine is not a missing
extraction. Those implementations already live in the shared module; public
facades expose the appropriate composition boundaries.

The accompanying JSON records the audited manifest, original source list,
native target ownership and public products. The source inventory is tied to
this shipping base and SDK lane; it is not native runtime or TestFlight proof.

## Coverage by capability

| Capability | Shared implementation and public boundary | Remaining host responsibility |
| --- | --- | --- |
| Complete application lifecycle and workspace | Original `AI_Hanlin` sources; `HanlinApplicationContext`, `HanlinApplicationScene`, `HanlinWorkspaceView` | Own the process entry point, application identity and context lifetime |
| Original conversation, transcript and composer | `HanlinConversationView`, `HanlinConversationTranscriptView`, `HanlinConversationComposerView`, `HanlinConversationPresentation`; original `ChatView` and composer sources | Choose placement and conversation route |
| Headless conversation execution and persisted activity | `HanlinConversationController`, request/update/approval types, snapshot adapters; original API/session/stream implementations | Supply host policy, observe updates and answer approvals |
| Provider creation, credentials and model administration | Existing provider/model APIs on `HanlinApplicationContext`; `HanlinApplicationPanelView(panel: .providers / .models)` mounts original `APIKeysView` and `ModelsView` | Supply credentials and permitted endpoints |
| Model addition, enabling and selection UI | Original models panel already includes online/local/agent add/edit/delete/reorder/visibility flows. This change exposes `HanlinModelPickerView` using the original compact/full searchable picker | Own picker presentation and bind the selected UUID |
| Persisted per-conversation model choice | This change adds `selectModel(_:forConversation:)` and `selectedModel(forConversation:)`, plus `setModelEnabled(_:forModel:)` | Choose when to persist a user selection |
| Tool execution, web search, citations and activity presentation | Original tool/search/runtime sources compiled in `AI_Hanlin`; `HanlinToolActivityView`, activity UI/core and rich/chat UI products | Host approvals and service configuration |
| Skills, MCP, runtime and tool administration | Original panels `.skills`, `.mcp`, `.runtimes`, `.toolPermissions`; public `HanlinApplicationMCP` lifecycle/install/tool-selection APIs | Supply trusted packages, environment and credentials |
| MiniApps, scripting, compiler and native runtimes | Canonical MiniApps, Platform, Expo, NativeScript, QuickJS, iOS-system and runtime bridge targets referenced by the root package; original `.miniApps` panel | Bundle/sign required original native artifacts and declare platform capabilities |
| Library, knowledge, memory, prompts and translations | `HanlinLibraryView` and original panels `.knowledge`, `.memory`, `.prompts`, `.translations` | Own navigation destinations |
| Camera, vision and multimodal content | `HanlinVisionView` plus original request/attachment implementations and capability metadata | Declare camera/microphone/photo permissions and present consent |
| Share Inbox, notifications, App Intents, widgets and extension UI | `HanlinShareInboxView`, draft preparation APIs, original system integrations; extension, translation and widget products | Own extension targets, app groups, signing and system registration |
| Help, costs, support and diagnostics | Original public panels `.guide`, `.costs`, `.support`, `.diagnostics` | Choose presentation |
| Original persistent schema and resources | `HanlinApplicationContext.schema / modelTypes`; original SwiftData types remain in `AI_Hanlin`; original resource paths and native dependency graph | Choose supported storage configuration, entitlements and host assets |

Host-only files include the executable entry point, app entitlements and
application identity/assets. These are intentional host integration, not
unextracted UI or engine implementations. Native bridges and resources remain
at their existing authoritative package/target paths.

## Gaps closed in this change

### Public model picker

`HanlinModelPickerView(context:selection:onSelect:)` accepts a
`Binding<UUID?>` and returns the original model metadata after a successful
selection. It composes `HanlinModelPickerPopover`; it does not implement a
second catalog, provider grouping, capability-badge system or model editor.
The same original picker now filters disabled, missing and duplicate provider
routing identities. The native Apple model keeps its original availability
rule and does not require a remote provider row.

Adding and administering models remains available through the original
`.models` and `.providers` panels and their existing public APIs.

### Stable original identity

Previously, `ChatRecords.useModel` stored only an array index. Reordering or
deleting a catalog row could make that index identify an unrelated model.

The existing `AI_Hanlin.ChatRecords` entity now also has
`selectedModelID: UUID?`, default `nil`. The UUID is authoritative when
present. The old index is retained and written alongside the UUID for
compatibility. A legacy record with a nil UUID retains its old index until
selection is written. Readback alone does not mutate the store.

An explicitly selected model that is missing, hidden, ambiguous, or belongs to
a disabled/missing/ambiguous provider produces an error. Its old index cannot
silently substitute another model. Native Apple availability is checked
through the original provider adapter.

The same access adapter serves the public SDK API, the mounted original
conversation and the original headless controller. New-conversation creation
and the Home composer's first-turn handoff write the UUID alongside the old
index. Explicit temporary conversations retain in-memory selection without
creating a persistent record. A failed persistence write restores both prior
selection fields and reports the error.

The legacy nil-UUID default-selection branch remains in the mounted and
headless chat. A per-request headless model override continues to be possible
without changing the conversation's stored selection.

### Migration boundary

This is one additive nullable property on the original SwiftData entity.
There is no renamed model/module, replaced persistent store, deleted entity,
or explicit model-version bump. Existing optional-index values, conversations,
messages and drafts are retained.

The source-level nil-legacy test and current-schema disk tests do not by
themselves prove an upgrade of an installed 149201 store. Native validation
must open a store created by the exact 149201 model, verify nil UUID plus
unchanged history/draft/index, select a model, reopen, and verify the persisted
UUID. That run belongs to the single Apple validation owner.

## Verification and integration

The existing `HanlinApplicationEmbeddingTests` suite contains focused cases
for catalog reorder plus context reload, selected-row deletion, activation,
disabled/missing providers, ambiguous UUIDs, foreign/deleted/temporary
conversations, legacy nil identity, picker provider/native visibility, and
read-only save failure. These are behavioral persistence/identity regressions;
they are not implementation-text assertions.

`Scripts/SDK/Fixtures/ModelSelection/PublicClient.swift` imports
`AI_Hanlin` without `@testable` and references the model administration
panels, picker and public configuration/selection APIs. Compile it against the
built SDK to verify public visibility. It has no entry point and does not
perform network requests unless its explicit method is invoked.

No package manifest, Xcode project, original runtime dependency or source
location is changed by this SDK lane. Root integration must run the native
embedding suite, external-client typecheck, original-store migration and the
shared UI acceptance checks before treating this as release-qualified.
