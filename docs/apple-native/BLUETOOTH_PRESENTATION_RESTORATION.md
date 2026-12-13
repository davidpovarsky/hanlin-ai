# Bluetooth passive presentation restoration

## Scope and original ownership

This correction stays in the existing Bluetooth NativeApp controller and its bound view. It adds one regression suite and this document. It does not create a second app, manager, task engine, session registry or Bluetooth implementation. The current AccessorySetupKit route and overview link in the original view remain intact.

The isolated source starts at root commit `57caf503a9bb4c8fccfe88b3a663207bd4333be5`. Original controller blob: `efe7928187f47e8c8b86cfa438a65d1698acd8e9`. Original view blob, including the accepted Accessory continuation: `3bbe9bfefd96521a88991e304ad978a2e9e56b39`.

Personal affirmatively released the original Bluetooth UI at `3494cbf3dcae98b63d97ce97ff8f0c35efdf5907`; root subsequently integrated it. The current four-path allocation followed actual refs, physical worktrees, scoped processes, both Macs, Asana and Heartbeat checks. Unknown or unreadable worktrees remain unknown in the ownership receipts. Those gaps do not transfer foreign ownership.

## Observed source defects

When the scene entered the background, the original controller cancelled its invocation and cleared passive capabilities. Its existing view received foreground restoration through `scenePhase`, which only updated presentation flags. SwiftUI does not need to repeat the view's task or appearance for that transition. Capabilities could therefore remain absent and all explicit Bluetooth actions disabled until a manual refresh.

The original invocation also refreshed capabilities in its completion `defer`, including when that task had been cancelled. The actual Host's `requireBluetoothAuthority` begins with `Task.checkCancellation()`. Passive discovery from the cancelled task therefore fails and cannot recover capabilities. Ignoring that cancellation would violate the original authority boundary.

These are source-level findings. They were not inferred from a new device, radio or physical-accessory session.

## Bounded lifecycle change

A private pending-observation flag records an invalidated presentation or a cancelled completion. Returning to a current, visible, foreground, active presentation consumes it only after `isWorking` is false. The actual view also observes `controller?.isWorking` and synchronously calls `operationDidJoin()` when the original invocation has finished. This covers restoration that arrives while cancelled native cleanup is still joining.

The pending observer calls only the original passive capabilities closure. It neither calls the operation closure nor replays the immutable route or editor request. It creates no task or manager. The existing Host still checks cancellation, global operation membership and capability authority on the passive read.

Hidden or closed sessions cannot read passive facts or restart work. A foreground inactive native authorization sheet preserves its existing call; only a new explicit action requires active presentation. Returning from background through inactive waits until active. Manual refresh consumes the pending observation so that a later view callback does not repeat it.

A successful passive observation preserves any existing operation error and native receipt. A failed automatic observation clears capabilities but does not replace the actual operation error or spin in an automatic retry loop. A later explicit refresh or actual new restoration can attempt another passive observation.

## Compatibility that remains intact

The original noncancelled completion still reads capabilities before `waitForCurrentOperation()` returns. In particular, explicit authorization from `notDetermined` can become `allowedAlways` without depending on a subsequent view callback. The original `onlyExplicitAuthorizationCanRunFromNotDetermined` contract and the original wait implementation remain unchanged.

Original request validation, sealed invocation data, current-session checks, task registration and cleanup, receipt-operation matching, first native termination, write acknowledgement, context error projection and read redaction remain unchanged. Refreshing passive availability cannot erase a late write effect or make a redacted read payload visible again.

The original 29-method / 76-case Bluetooth NativeApp suite is preserved byte for byte. The Accessory controller, view, route extension and its 35-method / 87-case source suite are also outside this correction. No existing native service, Host, Tool, localization, global catalog, registration index, build graph or release pipeline is changed.

## New regression source

`HanlinAppleBluetoothPresentationRestorationTests` contains 10 methods / 18 parameterized cases:

| Method | Cases | Boundary |
| --- | ---: | --- |
| `foregroundRestorationRefreshesWithoutReopeningOrReplaying` | 2 | Direct and inactive-mediated restoration; no manual open, route replay or duplicate observation |
| `restorationWaitsForCancelledCleanupAndRequiresCurrentView` | 3 | Return before cancelled cleanup joins; visible, hidden and closed contexts; actual task cancellation check in passive closure |
| `explicitCancellationRefreshesOnlyFromTheJoinedPresentation` | 1 | Explicit foreground cancellation; no passive Host read inside the cancelled invocation |
| `successfulAuthorizationStillRefreshesBeforeOriginalWaitReturns` | 1 | Original noncancelled authorization and wait contract |
| `inactiveNativeSheetRetainsTheCallAndSuccessfulCompletionRefresh` | 1 | Inactive foreground authorization sheet; retained call and original completion observation |
| `passiveRestorationPreservesTheOperationErrorAndDoesNotLoop` | 2 | Successful and failing passive reads retain the operation error without repeated callbacks |
| `manualRefreshConsumesThePendingJoinedObservation` | 1 | Explicit refresh consumes pending work |
| `passiveRefreshCannotRewriteLateNativeWriteAndCleanupFacts` | 3 | Submitted-unknown, acknowledged and failed-unknown write receipts survive restoration |
| `completedReadStaysRedactedAfterForegroundRefresh` | 2 | Read and observation identities/values remain redacted |
| `pendingPassiveReadCannotRestartAHiddenOrClosedPresentation` | 2 | No passive observation in hidden or closed presentation |

The tests use the original App controller/session and native DTOs with injected lifecycle observations. Their small continuation fixture waits for deterministic entry and cleanup; it is not a Bluetooth service substitute. No test constructs a native central manager, prompts for authorization, scans, connects or writes a device.

## Verification and remaining acceptance

At source freeze, only source identity, whole-file inverse preservation, exact four-path scope and the existing portable Swift grammar check are appropriate local claims. New App tests are **AUTHORED_NOT_RUN** until the original App owner compiles and executes them through the actual composition and membership graph. This change does not claim App compilation, UI automation, live permission flow, physical hardware acceptance or a TestFlight release.

No old cohort, native suite, simulator job, App build or release pipeline is replayed by this leaf. Original global registration and policy remain authoritative; absent membership continues to fail closed. Evidence is kept under `media/bluetooth-restoration` within the existing completion evidence root.
