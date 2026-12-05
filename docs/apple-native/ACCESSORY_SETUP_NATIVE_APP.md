# Accessory setup in the original Bluetooth NativeApp

## Source and acceptance status

This leaf adds the `accessory_setup` subroute to the existing `hanlin.apple.bluetooth` NativeApp. It uses the existing NativeAppSession, platform Host context and Bluetooth service. It does not register another app or construct an ASAccessorySession, CBCentralManager, product profile or replacement accessory engine.

The six-path allocation is based on `83fa9fd72c32bc19b579caac77ec4d8a670d1b0a`. The initial four production files were frozen as `6bfe82389561738db9847722abf7217b77cb6349`, followed by source-only test/documentation completion at `3b9d18c2e9a7a667029fb96d426608b297ecb269`. Independent source peer then found that the real scene-phase restoration path did not refresh capability facts after backgrounding. The narrow successor changes this controller lifecycle behavior, adds the existing new Accessory View's passive observation of operation completion, adds two source regression methods, and updates this document. The original Bluetooth View/route files and all native invocation, receipt, cancellation and cleanup behavior remain identical. Its native API dependency is Personal's original five-file AccessorySetupKit leaf `f9f61aec29b447a4b407505eac58a0d874103a87`. The agreed original Broker methods are supplied by root's separately owned Host leaf. None of those native or Host files is edited here.

The new suite contains **35 methods / 87 planned executions, AUTHORED_NOT_RUN**. The portable Swift 6.4.3 frontend grammar check is recorded separately from App typechecking and execution. No App build, simulator invocation, picker, pairing, rename, removal, physical accessory operation, model download or new native service cohort is performed by this leaf. Personal's separately executed 29-method/90-case native contract gate is dependency evidence; it does not prove this UI, physical hardware support or an accessory session. Further native constructor/iOS evidence remains owned and reported by that native author.

**Global composition remains pending the original owner.** PRO03 retains the global capability catalog, Host capability metadata, BuiltinAppsIndex, BuiltinCanonicalRegistrations, NativeCapabilityRequest and NativeAppCanonicalShadowAdapter. The current source basis does not include the original Bluetooth family in global catalog membership. Root's Host must retain `requireAppleOperation`. An absent membership or a rejected Host call remains unavailable; this UI cannot manufacture configuration or authority to compensate. Source delivery and authored App tests do not establish a globally exposed operation or a released application.

## Exact source scope

| Path | Change |
| --- | --- |
| `AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothNativeAppView.swift` | Three additive branches: route selection, title selection, and one explicit navigation link to the passive overview. |
| `AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothRoute+AccessorySetup.swift` | Data-only immutable subroute using the original native encoder/decoder. |
| `AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothAccessorySetupController.swift` | Original-session presentation lifetime and one explicit Host invocation. |
| `AI_HLY/NativeAppPlatform/BuiltinApps/AppleBluetooth/HanlinAppleBluetoothAccessorySetupView.swift` | Existing SwiftUI Form/Section presentation, profile choices, explicit actions and honest receipts. |
| `AI_HLYTests/HanlinAppleBluetoothAccessorySetupNativeAppTests.swift` | New route, context, passive-discovery, cancellation/join and receipt tests. |
| `docs/apple-native/ACCESSORY_SETUP_NATIVE_APP.md` | This source-qualified behavior and acceptance record. |

Removing the three additions from the existing Bluetooth View recovers its entire original 19,389-byte source. The original Bluetooth Controller, Module, Route, original 29-method/76-case NativeApp suite and documentation remain byte-identical. The original 16-method/68-case Bluetooth Tool suite is outside this allocation; root is separately qualifying the narrowly affected same-tool schema/outer-envelope assertions. This leaf does not alter existing registration, source membership, entitlements, Info.plist, Host/Tool, shared localization, native catalogs or the five original native AccessorySetupKit files.

## Immutable request and original Host APIs

The existing app receives these three exact route helper entry points:

```swift
HanlinAppleBluetoothRoute.accessorySetupOverviewRoute
HanlinAppleBluetoothRoute.accessorySetupRoute(request: request)
HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
```

The overview has the original app ID, screen `accessory_setup`, and an empty payload. An action route contains only `requestJSON`. It preserves the native immutable operation, logical profile IDs, exact accessory UUID and optional timeout. It uses the actual native `encodedJSON` / `decode` methods and their standard UTF-8/collection/value policy. Unknown payload fields, raw authority, configuration/image/discovery definitions, another app/screen, null or malformed native fields, and an interactive `capabilities` route are rejected. The route is request data; it never grants permission. Constructing or receiving a route does not execute it.

The controller calls only root's original Broker methods:

```swift
@MainActor
accessorySetupCapabilities(context: HanlinHostCallContext)
    throws -> HanlinAppleAccessorySetupCapabilities

@MainActor
executeAccessorySetup(
    _ request: HanlinAppleAccessorySetupRequest,
    nativeContext: HanlinAppleBluetoothContext,
    context: HanlinHostCallContext
) async throws -> HanlinAppleAccessorySetupResult
```

Root owns their global operation/capability admission, fixed optional trusted configuration and non-Codable policy. No policy/configuration is supplied by this route or UI. The controller verifies the original live NativeAppSession, app identity, exact platform session UUID and `canPresentUI` before retaining its context. The original default platform factory produces a real original Host context; tests do not replace it with a fake authority adapter.

## Passive overview and explicit actions

Opening, refreshing, navigation and foreground restoration request passive capabilities only. After an actual background transition, the same presentation callback used by the View refreshes these facts once the screen is visible and active again, including a background → foreground-inactive → active transition. It does not rely on onAppear or a manual open call. A closed or hidden context cannot refresh; an in-flight cleanup marks a passive refresh pending until the original invocation joins. The actual View observes `isWorking` becoming false and then calls `operationDidJoin()` in its current presentation context. The native operation task itself does not call passive Host discovery after cancellation: the original Host correctly checks task cancellation even for capabilities. No detached task, alternate context, cancellation bypass or replay is added. A foreground-only inactive native sheet does not trigger this background refresh. The controller does not create or activate a native accessory session while doing so. It reports the actual capability result: platform support, configured profile summaries, valid or invalid configuration, and available operations. If the Host has no genuine configuration, the actual native result is shown as unconfigured. If Host membership/admission fails, capabilities remain unknown/unavailable; the UI does not invent a successful unconfigured response.

The current Host has no genuine product profiles, images or declared discovery configuration. None is fabricated by this leaf. Native support is not inferred from a compiled UI, a simulator, or passive `platformSupported`. A physical device and a genuine Host-provided product configuration are separate acceptance requirements.

Available profile choices come only from native capability summaries. Selecting them changes request data and cannot start a session. The picker action submits the exact selected logical IDs; unknown IDs and stale selections are rejected. Native request validation remains authoritative. The initial request stays immutable even if a caller later changes its local NativeAppContext.

| User action | Original native request | Presentation requirement |
| --- | --- | --- |
| Read accessories | `accessories` | Explicit button, visible active original session. |
| Choose accessories | `show_picker` | Explicit button plus at least one actual configured profile. |
| Run a supplied request | Its immutable operation and fields | Explicit button after the same current capability checks. |
| Rename a returned accessory | `rename_accessory` with the exact returned UUID | Explicit row action; the original native rename UI supplies the name. |
| Remove a returned accessory | `remove_accessory` with the exact returned UUID | Explicit row action followed by review/confirmation before invocation. |
| Cancel | Existing invocation only | Cancels and invalidates the controller's current generation. |

A returned accessory's display name is never used as its identity. Row actions require an exact UUID from the current, nonredacted native result. The confirmation retains the exact immutable request; it does not resolve a partial name or retarget the request. No arbitrary discovered product, image, file path, Open URL, autoplay, automatic retry or automatic follow-up native operation is generated.

## Lifetime, cancellation and late completion

Only one operation can be active per controller. An explicit action captures the immutable request and a generation token. Its task is tracked by the original NativeAppSession and retained by the controller until the original invocation finishes. Additional action clicks and profile changes cannot replace an in-flight request.

A new invocation requires visible, foreground **and active** presentation. An already running native picker or rename sheet may make the scene inactive while remaining foreground; that state does not cancel the existing operation. Disappearance, background, original session closure or explicit cancellation revokes the current generation and cancels its task. Native context checks use the original `HanlinAppleBluetoothContext(requireCurrent:)` closure. They never reconstruct an authorization token from route JSON.

`cancelAndWait()` waits for the same invocation, including the original service's cleanup completion or bounded cleanup deadline. The UI cannot begin a replacement controller until its previous invocation joins. Original `NativeAppSession.close()` cancels and clears its task registry immediately; the controller's retained task is the join guarantee. This leaf does not claim that closed-session registry entries remain present or that cancellation can undo a native effect already acknowledged.

A response for a different operation is rejected. If the native service returns after revocation, the controller uses its existing immutable `redactingForContextFailure` projection. The following native facts remain unchanged:

- First termination and separately derived effect state.
- Submitted action, native completion observation and optional completion success.
- Actual native/picker/invalidation observations and cleanup deadline.
- Response-limit disclosure, even if a different first termination occurred.
- Actual native/completion errors and any earlier context error.
- Original dates and prohibition on automatic retry.

Target UUID, accessory rows and event identity payloads are removed on context failure. Previously displayed identity data is withheld synchronously when the original session is closed, even before SwiftUI delivers its next state notification. Hiding/backgrounding the view also clears profile choices and removal review. Returning to foreground refreshes passive facts only and does not replay an action.

## Result presentation

The receipt keeps the first termination separate from its native effect/acknowledgment. A successful native API callback is not labeled as a GATT connection, radio delivery, verified product configuration or successful physical-device processing. Missing completion success remains absent; a returned false value remains false. Native errors use their original domain and exact string code without exposing raw request/configuration JSON.

Accessory and event lists initially show at most 32 returned rows, with an explicit local Show more action for the next 32. Counts describe the rows actually returned. There is no inferred total from outside that response. `responseLimitExceeded` is disclosed as a separate receipt fact. No output file, URL or Open action is manufactured.

Root integrated these 92 EN/HE `accessorySetupNative.*` pairs, plus the existing Tool's 13 new pairs, into the original shared resource at `fe832bf3359871f760b00f272723fff92e231320`. The original 1,063 entries and both prior symbol-suppression values remain exact. The resulting 1,168-key catalog (SHA256 `08cb00a792eb5b3fd0ec2fcf8e538784c8a2963297dc65866d236bfa92d7d805`) passed actual original Xcode `xcstringstool compile` and `generate-symbols` at 2026-12-04 21:18:33 UTC. All 1,168 compiled values in each of English and Hebrew match the source. The UI pair map remains `LOCALIZATION-PAIRS-03.json`, SHA256 `35e1aba02e223edd7bcf59b00dd0e715c634ac3dd18c8adf7c296061ab33eaa8`. This root resource qualification ran zero App tests and does not establish rendered UI acceptance. Existing `bluetoothNative.*` keys are reused where their meaning matches.

## Authored verification and remaining gates

The new 35-method/87-execution suite uses original NativeAppSession, NativeAppContext, controller, request and receipt types. Small injected closures provide deterministic completion and cancellation timing; they are explicitly UI unit-test fixtures, not a replacement accessory engine or evidence of native hardware activity. All tests remain **AUTHORED_NOT_RUN**.

The original 33 methods / 80 authored executions remain byte-identical. The first additional method has four source regression cases: direct active restoration, restoration through inactive foreground, closed original session and hidden presentation. No manual open or refresh call is made after background in that method. The second has three cases for restoration while a cancelled invocation is still joining: current visible, hidden and closed contexts. It mirrors the real Host's cancellation check in passive discovery and uses the same synchronous `operationDidJoin()` hook as the View after awaiting that actual invocation. These seven additional cases remain AUTHORED_NOT_RUN as well.

Coverage includes exact same-app routes, all four interactive requests, forbidden authority fields, native admission and UTF-8 limits, original session/platform mismatch, passive-only opening, missing-membership failure, operation/profile eligibility, immutable initial requests, duplicate-click suppression, inactive foreground sheets, pre-start cancellation, background/closure revocation, actual task joining, every native first termination/effect state, late receipt redaction, exact returned-identity actions and original-session navigation.

Whole-file inverse and complete Git tree checks protect unrelated paths. Portable grammar checks are not App typechecks. The original UI suite, Tool suite and native service cohorts are not replayed here.

Outstanding acceptance remains explicit:

1. Original PRO03 global catalog/metadata/registration and App graph composition, with fail-closed membership retained until then.
2. Original App integration of root's independently source-reviewed Host/Tool (`0472bdf797ab4034f7538b2aafa83eadf7793198`) and compiled localization (`fe832bf3359871f760b00f272723fff92e231320`); those component results do not execute the App tests.
3. Original App target compilation and execution of the new 35/87 tests.
4. Real SwiftUI navigation, active/inactive/background behavior, removal confirmation and accessibility inspection on the original application.
5. Genuine Host product configuration, declared native discovery requirements, physical-device accessory session, native picker/rename/remove and late-callback behavior.

No part of this source-only UI handoff implies those outstanding gates have passed.
