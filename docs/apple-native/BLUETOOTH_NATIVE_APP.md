# Bluetooth native app continuation

## Source scope and integration

This leaf adds exactly six new files on `hanlin/completion-bluetooth-nativeapp-a88b616f`, based on native handoff `3f8e32c45d081ce44f5efd8ecb5d235d98e33a4c`. It preserves all five native Bluetooth files and every existing App, Host, metadata, catalog, registry, localization and entitlement file.

The required behavior belongs to APPLE04 task `1221037366220771` under Apple master `1221037595047730`. Ownership was refreshed against 1,672 refs / 1,227 unique HEADs and 570 physical/registered roots immediately before the isolated branch was created. The preceding physical changed/untracked NativeApp/test scan checked 525 actual Git worktrees and found no Bluetooth implementation. Both other Apple workers explicitly disclaimed this UI scope. Root owns the separate original Host extension and tests.

| Surface | Exact symbol |
| --- | --- |
| App identity | `HanlinAppleBluetoothRoute.appID = "hanlin.apple.bluetooth"` |
| Screen | `HanlinAppleBluetoothRoute.screen = "accessories"` |
| Typed route | `HanlinAppleBluetoothRoute.route(request:)` and `request(from:)` |
| Original module | `HanlinAppleBluetoothNativeAppModule()` |
| Canonical registration | `HanlinAppleBluetoothRegistration()` |
| Compiled provider | `HanlinAppleBluetoothNativeAppProvider()` |
| Controller / view | `HanlinAppleBluetoothNativeAppController` / `HanlinAppleBluetoothNativeAppView` |
| Localization | `RuntimeL10n.appleNative("bluetoothNative." + key)` |

Module/provider/view/controller compile under the existing iOS + UIKit + CoreBluetooth conditions. The route is available to the original cross-platform Tool/registration source. This does not claim a macOS NativeApp implementation.

The module uses the original `NativeAppSessionContainerView`, `NativeAppLaunchRequest`, `NativeAppContext`, `NativeAppSession`, `NativeAppModule`, canonical descriptor and compiled-provider protocols. Its declared `bluetooth` capability has write risk and requires native system authorization. Assistant tools are disabled by default. Global capability metadata, index/provider registration, catalog exposure and the usage-description integration remain the original owners' work; defining this module does not assert that those global surfaces are already enabled.

## Original Host and native service

The production controller calls the root-owned Host seams without constructing a manager or importing CoreBluetooth implementation classes:

```swift
@MainActor
func bluetoothCapabilities(context: HanlinHostCallContext) throws
    -> HanlinAppleBluetoothCapabilities

@MainActor
func executeBluetooth(
    _ request: HanlinAppleBluetoothRequest,
    nativeContext: HanlinAppleBluetoothContext,
    context: HanlinHostCallContext
) async throws -> HanlinAppleBluetoothResult

nonisolated static func bluetoothReceipt(
    _ receipt: HanlinAppleBluetoothResult,
    afterContextFailure error: any Error
) -> HanlinAppleBluetoothResult
```

These signatures reuse `HanlinAppleBluetoothService.capabilities()` and `execute(_:context:budget:)`. Root retains the original capability, operation allowlist, cancellation and immutable Host-context checks. There is no parallel JSON decoder, grant store, manager, session registry, reconnect loop or accessory engine in this UI.

The original platform context must have exactly the same app ID and lowercased session UUID as the live original NativeAppSession and must already permit UI presentation. A route never creates that authority. The Swift-only native current-context closure checks the same tracked task generation, original session, visibility, foreground state and cancellation. Root composes its existing Host policy with that closure.

## Interaction behavior

Opening, refreshing or returning to the screen performs only passive capability observation. The static native capability query does not construct a central or peripheral manager, request permission, observe the radio or begin a scan. After an explicit operation ends, one passive status refresh updates authorization without replaying the operation.

The initial route contains exactly one `requestJSON` key. Its original bounded native decode rejects extra authority fields, null/unknown fields, malformed identifiers and oversized UTF-8. Passive capabilities cannot become an interactive route. The initial request is an immutable value retained separately from the editable draft.

The visible controls allow:

- Explicit authorization when the passive native authorization state is not determined.
- A scan for explicitly supplied service UUIDs; an empty editor invents no filters or accessory.
- Discovery of an exact peripheral identifier with explicitly supplied service UUIDs; unfiltered discovery is not offered.
- Read, reviewed with-response write, or bounded observation of an exact service and characteristic.
- Cancellation of the currently tracked original operation.

Selecting an actual returned accessory or characteristic changes only editor data. It does not connect, discover, read, write or observe. Exact identifiers remain visible; native duplicate/ambiguous identity rejection remains authoritative.

The editor checks the native wire-byte ceiling before trimming/splitting/copying text, limits service-filter count using the native budget, creates only the fields accepted by the selected operation, and calls the original request validation. Optional limits remain nil when empty, preserving native defaults. A submitted operation captures a separate immutable request. Later editor or caller-context changes cannot modify it.

Each call starts only from an active, visible scene after an explicit button action. The system authorization sheet may make the scene foreground-inactive; that does not cancel an existing call. Background, disappearance or original Session closure cancels the same tracked task. It remains joined until the native service returns its bounded cleanup result. There is no restart, retry, automatic scan or replay on scene activation.

## Receipts and disclosure

The UI displays the original typed receipt: operation, first termination, actual authorization/radio observation, exact identifiers, advertised values, discovered services/characteristics, ordered bounded values, callback observations and cleanup facts.

A native with-response acknowledgment remains distinct from accessory application processing. A submitted write without a conclusive callback, including a native failure callback, retains its original unknown-effect state. Cancellation is not presented as rollback. The automatic retry policy remains false.

If the original context is revoked after submission, the original Host projection annotates the receipt and redacts accessory identities and read payloads. It preserves first termination, dates, native errors, write state/callback/byte count/limit and cleanup observations. Synchronous Session closure also redacts a previously completed read before SwiftUI delivers its lifecycle callback. Returning to the foreground never restores withheld data or replays a request.

Displayed values use bounded previews of native Base64 and retain the original DTO value. Characteristic property bits and native error codes remain their canonical decimal strings. Optional RSSI zero and an explicitly false advertisement value remain distinguishable from absent observations.

This UI does not add AccessorySetupKit pairing/setup or claim general control of Bluetooth devices. Those separate public APIs and physical acceptance remain distinct requirements.

## Verification boundaries

The new original App suite `HanlinAppleBluetoothNativeAppTests` contains **29 methods / 76 planned executions**. These are **AUTHORED_NOT_RUN** until the original App owner compiles and runs them on the composed source. They use the original App session/controller/request/result types and deterministic closure observations; no test creates a Bluetooth manager, prompts for permission, scans, pairs or writes a real accessory.

The cases cover route identity and authority rejection, native request/editor bounds, exact immutable request capture, passive opening, explicit authorization, unavailable states, active versus inactive/background behavior, one joined task, cancellation/session closure, late acknowledged/unknown write receipts, read redaction, exact result selection, response mismatch and native capability registration metadata.

Only the changed Swift grammar is checked locally; grammar is not Apple typechecking. App membership, the root Host successor, global discovery, localized resource compilation, actual UI rendering/interaction, permission prompts, accessory hardware, pairing/setup and full App/SDK/release acceptance remain separate gates.

No native Bluetooth cohort is repeated by this leaf. The unchanged native evidence is source-qualified:

| Exact native source | Evidence |
| --- | --- |
| `189a2ac9769b39210180b40850f35130780d897d` | 28 methods / 90 native executions passed; public plain-import typecheck passed |
| `321fecdf4e2a3d5345a031d4562e46e66bf4fde3` | Only the new typed UUID regression ran: 1 method / 3 executions passed |
| `321fecdf4e2a3d5345a031d4562e46e66bf4fde3` | Generic iOS27 Simulator arm64 build-for-testing passed; zero runtime tests |
| Unchanged native catalog/codec from `189a` | 14 schemas, 18 valid / 27 invalid fixtures, 13 Node wire checks and 10 negative TypeScript assertions passed in both original compilers |

These component results do not prove this App UI. Closed native custody contains 676 verified source/product/evidence files, byte and mode verified on Mac2 and GCP. Its encrypted archive attempt returned an actual Google Drive quota error; the failure and original artifacts are preserved, with no deletion or fabricated offload success.

The separate EN/HE localization proposal and exact source/grammar manifest live under `evidence/hanlin-completion-a88b616f/bluetooth-nativeapp`. Root integrates only reviewed immutable source and additive owner handoffs.

## Discovery-filter correction

The initial UI source checkpoint `8bd08a1ebc629fd4197f094cf5083a4f437eae4f` incorrectly described empty discovery filters as optional. The original native request validator already rejected them. This isolated UI successor corrects the visible guidance and the documentation, makes the existing editor helper explicitly require nonempty service UUIDs for both scan and discovery, and adds one five-case App regression covering blank, whitespace and separator-only discovery input before native entry. No native Bluetooth file or permission policy changes. All 28 prior App methods remain unchanged; the new 29-method/76-case suite is authored but not run. Localization proposal revision 2 replaces only the inaccurate discovery key; root owns resource integration.
