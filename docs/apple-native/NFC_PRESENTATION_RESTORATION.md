# Original NFC presentation restoration

## Defect and corrected behavior

The existing NFC NativeApp clears passive reader availability when its presentation
becomes hidden or enters the background. Its real View forwards later scene
changes to the same controller, but a background-to-active return does not
necessarily trigger onAppear or recreate the controller. The previous controller
did not re-read availability on that path. Scan/Write therefore remained disabled
until an explicit Refresh or reopening.

The correction keeps the original NativeApp, immutable route, original
NativeAppSession, Core NFC service and Host bridge. An invalidated presentation
records one pending passive availability observation. The current visible,
foreground-active View can consume that pending observation when the original
operation is no longer working. If the user returns before cancelled cleanup
finishes, the real View's isWorking-false callback invokes the same synchronous
controller helper after the original task joins.

Only the existing passive capabilities provider is called. Launch, scene
restoration and cleanup completion do not call begin, replay a route, construct a
reader, prompt for permission, or submit an NFC operation. Scan/Write still needs
the original explicit button and original active/current-session admission.

## Exact scope and source authority

The isolated branch starts at
57caf503a9bb4c8fccfe88b3a663207bd4333be5 and changes exactly four paths:

| Path | Contribution |
|---|---|
| AI_HLY/NativeAppPlatform/BuiltinApps/AppleNFC/HanlinAppleNFCController.swift | One private pending flag and synchronous passive-restoration helper |
| AI_HLY/NativeAppPlatform/BuiltinApps/AppleNFC/HanlinAppleNFCView.swift | Actual current View callback after isWorking becomes false |
| AI_HLYTests/HanlinAppleNFCPresentationRestorationTests.swift | New focused source-level lifecycle regressions |
| docs/apple-native/NFC_PRESENTATION_RESTORATION.md | Behavior, preservation evidence and acceptance boundaries |

The original controller preimage is blob92a59d4ad88cba19b4349542ec82c2e347d4b19d
(SHA2563116646e7b3bbda44cc1bcf1551b9ff76b1d691474800d03fc6b5ef5e094ca21).
The original View is blob2c1c16053687eee30d09dc1640aaeb9f17650748
(SHA256b241efa400f6670555b0e0c1fd546d046b3490a5fc610f5fdfd17799afe9fb5b).

Original NFC UI22a2 was affirmatively released by its owner and adopted through the
original PRO03 handoff. A fresh December4 ownership check examined actual
references, physical worktrees, Heartbeat, Asana and both Macs before this branch
was created. Retained owners and unresolved/permission-limited paths remain
recorded in the allocation evidence; lack of a process is not a release.

## Lifecycle and compatibility

The private needsPassiveRefresh flag is set only by the existing invalidate()
path. The existing manual refresh consumes it after passing its original guard.
The automatic helper consumes it only when original canInteract is true:
current open session, visible View, foreground, active scene, and no operation
still working. Consuming it before the passive read prevents automatic retry
loops on failure.

| Event | Result |
|---|---|
| Background or hidden presentation | Existing task cancellation, capability clearing and receipt redaction; mark pending |
| Return to foreground but inactive | Keep pending; do not make an automatic passive observation |
| Return active with no running operation | Observe passive availability once for the pending restoration |
| Return active before cancelled cleanup joins | Keep pending; leave actions disabled |
| Original task joins while View is current and active | Real View callback performs the pending passive observation |
| Join while hidden, closed or inactive | Keep availability unavailable; no observation from that context |
| Existing foreground-inactive native sheet | Original in-flight operation remains admitted; no invalidation or restart |
| Successful operation or foreground explicit cancellation | Original completion/wait behavior remains; no newly scheduled passive read |
| Explicit manual Refresh | Original admission and error reporting remain; pending automatic observation is consumed |

NFC's original task defer never performed a passive capabilities read. This
change preserves that entire task/receipt/defer/cancel/wait section byte for byte;
it does not add a read inside a cancelled task. The new View callback runs in the
current presentation's context. The original onAppear/open/manual-refresh paths
are retained, including their explicit observations; this document does not
claim to eliminate those separate reads.

Automatic passive observation updates capabilities without replacing an existing
operation error or any receipt. If that read fails, capabilities stay unavailable
and no automatic retry is scheduled. The original explicit Refresh can report
its own availability error or clear the prior error after a successful read.

## Receipts and privacy

The original invocation verifies the returned operation and applies the existing
Host receipt projection after context loss. That code is unchanged. A late
write acknowledgment keeps its real writeState, callback observation, first
termination, native error, invalidation error and cleanup facts. Restoration
cannot turn an unknown outcome into success or mark unconfirmed cleanup complete.

A read already redacted by the original context policy remains redacted after
availability is restored. The new helper never revisits stored content, copies a
prior request into a new operation, or restores message bytes, tag metadata or
capacity values. Original automaticRetryAllowed remains false. The fixture
receipts used by the new tests are labeled authored values and prove no physical
tag interaction.

## Authored verification

The new suite contains **10 methods / 19 expanded cases, AUTHORED_NOT_RUN**:

| Method | Cases |
|---|---:|
| foregroundRestorationReadsOnceWithoutReopeningOrReplaying | 2 |
| restorationWaitsForCancelledCleanupAndRequiresCurrentView | 3 |
| restorationAfterCleanupReadsThroughTheActualLifecycle | 2 |
| inactiveNativeSheetAndSuccessfulCompletionDoNotObserveAgain | 1 |
| foregroundExplicitCancellationDoesNotCreateAnExtraObservation | 1 |
| passiveFailurePreservesOperationErrorAndDoesNotLoop | 2 |
| manualRefreshConsumesPendingObservationWithoutReplaying | 1 |
| lateWriteAndCleanupFactsSurvivePassiveRestoration | 3 |
| readDataCannotReappearAfterRestoringAvailability | 2 |
| pendingReadCannotReviveHiddenOrClosedPresentation | 2 |

The tests call the same presentationChanged and operationDidJoin entry points as
the real View. Restoration tests never call open() to conceal the missing
lifecycle behavior. An explicit continuation holds a test invocation only to
observe cleanup ordering. Waiting for that fixture to start has a five-second
ContinuousClock deadline, cancellation checks and a throwing requirement. Every
suspended fixture is released and its original session is closed by defer.

The original HanlinAppleNFCNativeAppTests.swift remains byte-identical:
20 methods / 40 authored cases,
SHA2560cb04443cf82824c3ae3d0b0fc6d28f7452cb45b1e176244f62949a65a7f1cb1.
It is not replayed. Whole-file inverse verification reconstructs both original
production files; all tree entries outside the four allocated paths are
preserved. Portable Swift6.4.3 grammar receipts, source hashes, full review bundle
and independent peer results are stored beside the source handoff. Grammar
acceptance is not an original App compiler/runtime result.

## Integration and remaining acceptance

No native service, Host/Tool, route/module, locale, entitlement, Bundle declaration,
global catalog or source-membership file is changed. The original PRO03 owner
retains all six global registration paths and the coherent App/SDK graph. This
leaf requests inclusion of only the new App test file through that existing
composition; the two production paths already belong to the original NFC app.

Actual App typecheck, SwiftUI lifecycle execution, simulator/device UI and physical
NFC acceptance remain pending the original owner's source-qualified gate. No new
App build, native service suite, simulator lease, camera/radio operation, permission
prompt, SDK producer or release pipeline is dispatched by this leaf.
