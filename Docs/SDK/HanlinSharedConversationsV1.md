# Shared conversations and host presentation — PRO-01 implementation

This delivery extends the original Hanlin SDK and original application source. It does not replace the AgentSession, host dispatcher, original conversation renderer, component catalogs, tool receipts, consent or credential stores.

Canonical starting tree: `f2e6b256ae7b94a0da938f30bd2998d1003fe71c`. Integration owner: Unified PRO-01. Final composition, production pins, signing and release remain PRO-03.

## Identity and authority

| Concept | Contract |
| --- | --- |
| Canonical conversation | One existing UUID. Opening, continuing, migration and relaunch do not create a replacement UUID. |
| Original provenance | The original `HanlinConversationNamespace` is retained, including app, account, workspace and space. Old message/run IDs and receipt contexts are not rewritten. |
| Shared visibility | Exact UTF-8 account and workspace, under a fresh trusted host context and revocable access lease. A source object's space is not the history visibility boundary. |
| Host membership | Conversation UUID plus exact app/account/workspace. A fresh scene or changed source space does not create another membership or bypass revocation. |
| Execution records | Original namespace and canonical conversation ID identify a live execution subrecord. The existing record validation and revision rules remain. |
| Historical children | Original child UUIDs/spaces and lineage are retained as read-only historical snapshots. They are not live child-store capabilities. |
| Presentation | Trusted app descriptors, profiles, shell/layout tokens and restored routes confer no data or execution authority. |

`HanlinSharedConversationAccess(verifiedContext:isTemporary:isPrivate:)` requires the composing host to supply its real verified identity. Private/temporary installations are rejected. Membership is never an authentication mechanism. Account changes must revoke the old access before replacing the account.

The current SDK does **not** map legacy `default` accounts, Hanlin's `local-personal-library/swiftdata`, or a downstream app's signed-in account into a common principal. Such a mapping must be explicitly established by the owning identity integration. Reusing a guessed constant would defeat isolation.

## Canonical persistence

New public models/protocols live in the existing `HanlinHostContracts`; the implementation lives in the existing `HanlinPersistenceAdapters`. `CSQLite` is a system-library dependency, not another SDK or another conversation writer.

`HanlinSQLiteConversationStore` provides:

- SQLite WAL transactions and `BEGIN IMMEDIATE` coordination across independent processes.
- Compare-and-swap revisions, atomic membership/message commits, stable operation IDs and changed-payload rejection.
- Read-only opening; membership is added only by explicit continuation or an admitted first user message.
- Separate host-history removal, origin-host revocation and explicit global deletion/tombstones.
- Original execution-record storage through `HanlinSharedExecutionConversationStore: HanlinConversationStore`.
- Hash-verified attachment blobs, bounded scope/record/attachment quotas, page limits and orphan cleanup.
- Metadata-first message pages with an 8 MiB default aggregate budget, sufficient for the configured single-message limit. Page cursors continue from the last returned ordinal.
- Bounded execution/checkpoint materialization and protected storage paths.

The original `PrivateConversationStore` remains unchanged. It must not be placed in an App Group to obtain cross-process semantics.

The host chooses a real entitled container URL and a conversation-only directory. The corpus remains separate. This delivery does not create signing assets, change entitlements, put credentials in shared storage, or claim installed downstream provisioning profiles are compatible. Existing Hanlin source entitlements include `group.com.itorah.chavrusachat` and `group.com.itorah.shared`; those source declarations are not a physical-device entitlement acceptance result.

## Public read/write integration

`HanlinSharedConversationStore` exposes the live `context`, paged `history`, `conversation`, `messages` and read-only `executionRecords`. `HanlinSharedConversationWriter` adds creation, atomic append and original execution-record writes.

Use a fresh per-conversation host context for an actual AgentSession. Its namespace must match the execution adapter's store exactly. A history-scoped context is sufficient for authorized browsing; it is not an execution grant.

The existing `HanlinAgentSession` can consume `HanlinSharedExecutionConversationStore`. The host must still supply the original verified `HanlinHostSession`, integration, capability and interaction sources. Original consent, stale-context, revision, model and host dispatch checks remain final authority. A historical record never reconstructs those grants.

A presentation selection calls the read contract only. The UI does not manufacture a `ChatRecords` clone for a foreign UUID and does not start a hidden Session.

## Versioned migration

Migration input version is 1. The SQLite schema is version 2; these are separate version domains. Schema 2 retains explicit migration-origin metadata and upgrades a supported schema-1 checkpoint transactionally.

Migration producer APIs are restricted to the exact original app/account/workspace, including receipt/checkpoint reads, replay and rollback. A readable shared conversation does not authorize another host to inspect or roll back its producer's checkpoint. The owner survives rolled-back or tombstoned states.

`HanlinLegacyConversationExporter` captures real original SwiftData `ChatRecords`/`ChatMessages`. The public entry point is `HanlinApplicationContext.exportSharedConversation`. It requires a persisted, clean source context; it does not silently save pending edits or export a detached temporary row.

The export retains original IDs, source namespace, message order, timestamps, reasoning, original model names, citations, structured/UI payloads, original tool/run bytes, presentation snapshots, drafts, metadata and child-record bytes. Unsupported future records and malformed legacy encodings remain inert in the opaque source envelope, with readable text fallback. Valid supported execution records retain their original validation. Empty image/audio data stays in the source envelope without creating an invalid zero-byte attachment descriptor. Nullable original title/draft provenance remains distinct from a canonical empty display string.

Encoding, hashing and bounded value processing occur away from the UI actor after the owning actor captures the source values. Metadata-only and complete-envelope limits are enforced. A stale original `lastEdited` is retained verbatim in metadata; the canonical summary timestamp is at least the latest source message timestamp.

`HanlinLegacyConversationExport.importAndVerify(into:)` imports verified blobs, performs the idempotent migration, checks checkpoint SHA-256 and counts, and reads every paged message and historical execution record back. Rollback rejects later canonical edits and retains the immutable source checkpoint.

### Required cutover sequence

1. The original producer stops admission and drains/cancels every pending legacy writer for the conversation.
2. Persist the source and durably fence its old writer. The fence must survive relaunch.
3. Export, import, and verify canonical readback.
4. Switch that producer to the canonical writer.
5. Publish the verified UUID in `migratedConversationIDs` so the old history projection is hidden.
6. On rollback, re-enable the legacy producer only after canonical rollback succeeds and the retained checkpoint is verified.

The retirement ID set is a UI projection. It does not itself fence SwiftData, stop an old Session or establish a second writable truth. The original `HanlinAppAgentSessionOwner` and its active producer ownership have not been replaced. A production cutover requires that owner's coordinated integration.

## Original sidebar, history and scene lifecycle

The original wide sidebar and compact conversation library now consume the shared coordinator:

- Trusted app icons/names appear as top-level shortcuts.
- A shortcut opens the central history screen with the app's optional trusted surface tokens.
- Search, sorting, grouped dates, loaded counts, bounded pagination, empty/loading/error/retry states and accessibility identifiers are provided.
- Selection and restoration revalidate through the canonical store.
- Source provenance remains visible. A missing source descriptor uses Hanlin presentation fallback; opening the source app still requires its trusted registration and callback.
- Regular Hanlin history queries Hanlin membership and deduplicates against remaining local rows.
- Existing MiniApps access remains in the original alternative menu.
- The original renderer factory receives the same canonical UUID. History routes do not activate the legacy local composer accidentally.

`HanlinSharedHistoryApplication` is a public trusted descriptor. Its registration does not grant access.

`HanlinSharedHistoryInstallation` owns the coordinator and its access lease. Its factory is mounted through the new explicit overloads of `HanlinApplicationScene`, `HanlinWorkspaceView` and `hanlinApplicationContext`. Existing initializer/method forms remain. A child component without its own factory inherits only a valid coordinator with exactly matching app/account/workspace. A mismatched child clears its own projection without revoking the parent.

The mount validates the actual receiving scene and exact app/account/workspace against the original application context. Cancellation, scene deactivation, disappearance and explicit invalidation revoke access and clear the installed history. A failed factory produces a localized retry state. The default original app installation remains unchanged until a real identity/container/renderer factory is supplied.

### Concrete composing API

The three public opt-in forms are:

| Surface | Entry point |
| --- | --- |
| Complete original scenes | `HanlinApplicationScene(context:sharedConversations:)` |
| Embedded original workspace | `HanlinWorkspaceView(context:sharedConversations:deepLinkTarget:)` |
| Custom original component arrangement | `.hanlinApplicationContext(_:sharedConversations:)` |

Each factory invocation receives the actual scene UUID. The host supplies its own verified context, real container URL, registered applications and original renderer. With those actual values, the installation constructor is:

```swift
let access = try HanlinSharedConversationAccess(
    verifiedContext: verifiedContext,
    isTemporary: originalProducerIsTemporary,
    isPrivate: originalProducerIsPrivate
)
let store = try HanlinSQLiteConversationStore(
    directory: entitledConversationDirectory,
    access: access
)
let installation = try HanlinSharedHistoryInstallation(
    store: store,
    access: access,
    applications: trustedApplications,
    migratedConversationIDs: durablyRetiredConversationIDs,
    conversationView: originalConversationView,
    openSource: originalSourceNavigation
)
```

The values in this example are host-owned inputs, not substitute identities. Pass the actual producer privacy flags; temporary or private sources are rejected. The access object must be the exact instance passed to the SQLite store, not another lease with equal context fields. The renderer callback is `@MainActor (HanlinSharedConversationSummary) -> AnyView`; source navigation is optional `@MainActor (HanlinSharedConversationSummary) async throws -> Void`. The renderer receives the canonical UUID; continuation still obtains the original fresh execution context/Session separately.

Call `invalidate()` before actual account/workspace replacement or sign-out. `refresh()` reloads authorized history. `updateMigratedConversationIDs(_:)` publishes only completed, durably fenced migrations. A callback does not make an unavailable source application available and must not treat an opaque legacy URL as trusted navigation.

## Presentation compatibility

The existing `HostPresentationDescriptor`, `PresentationProfile`, `ProfileResolver`, `HanlinChatAppearance` and `HanlinChatView` remain the implementation.

Optional typed host surfaces define semantic colors/background/material/insets and body/headline/source/code/metadata/composer roles. Nil preserves original defaults. Per-view state prevents one embedded host's appearance from changing another. Historical profile snapshots remain separate from current host display selection.

The exact original 12-parameter `HanlinChatAppearance` initializer and 7-parameter `HostPresentationDescriptor` initializer remain as forwarding overloads. This preserves named/typed constructor references, not just ordinary defaulted call sites. Expanded initializers require an explicit new argument to avoid ambiguity.

All six roles are consumed by the original components: Markdown body/headings/code, source labels, tool metadata, the native message composer and search field. A per-view UIFont resolver applies Dynamic Type and retains the original Markdown configuration transform as the final hook. SwiftUI explicit appearance fonts override merged SwiftUI roles; UIKit consumers resolve typed descriptors directly, so an opaque SwiftUI Font does not override a UIFont consumer. Nil retains the exact old fonts. Active marked-text composition defers font changes; completion or cancellation applies the pending font without replacing the draft, selection or first responder.

No new catalog provider, shell permission, downloaded UI executable or tool authority is introduced. See `HanlinSharedHostSurfaceV1.md` for the exact typed surface API and component-consumption map.

## Executed evidence and remaining acceptance

Evidence root on Google:
`/mnt/development/projects/evidence/hanlin-unified-p1-20261202/`.

| Area | Actual evidence |
| --- | --- |
| Canonical store/helper compilation | Actual Mac Xcode 27A266a / Swift 6.4 compilation passed against original source paths. |
| New store tests | 24 unique new declarations passed across attempts 03/04/05, with 0 skips in successful runs; five affected original persistence declarations passed in attempt 02. This is retained combined evidence with focused correction reruns. |
| Multiple processes | Four distinct OS processes committed 80 messages without loss. |
| Crash recovery | The test observed an acquired write lock, killed the owned writer with SIGKILL, verified zero partial committed messages and continued from a fresh process. |
| Large history | One measured 3,000-history fixture: 50-row SQLite page about 3.81 ms; legacy full decode about 28.83 ms; main-actor roundtrip about 0.109 ms. This is a recorded local comparison, not a universal performance guarantee. |
| Presentation | Combined retained native evidence covers 52 unique declarations / 73 expanded cases, including actual UIKit mounts, all six typography roles and exact old constructor-reference tests. Separate focused editor and search unchanged-content composition followups each passed 1/1; they extend existing declarations and do not add unique counts. Failed intermediate attempts remain in evidence; this is not one full-suite rerun. |
| Original history/application | 29/29 passed in the actual original AI_HLY app at `1c4c01d70daed0dbc470c4294e7ee3475a693bbf`: ten route, eight real SwiftData export, four installation and seven affected original model-import cases. Structured xcresult: zero failures/skips/expected failures; exact source-inventory match. Later search-field changes have separate focused UIKit evidence. |
| Physical acceptance | Real cross-app kill/relaunch, device layouts/accessibility and installed common-group provisioning remain PRO-03 acceptance gates. No physical-device or TestFlight success is claimed. |

The full source/receipt mapping, retained failures and archive states are in [the native evidence index](Evidence/HanlinSharedConversationsNative-20261202.json) and [acceptance ledger](HanlinSharedConversationAcceptance.md). Original runtime/AgentSession/A2UI/OpenUI regression evidence remains owned by its existing lanes. This delivery does not relabel unrelated historical results as tests of a new tree.

## Source intake

Consume the final immutable owner handoff and its exact source-file hashes. Do not pin an intermediate source snapshot merely because its components compiled. PRO-03 performs final canonical composition and publishes consumer SDK revisions. No force-push, active-worktree overwrite or final deployment is part of this source lane.
