# Bluetooth Tool continuation

## Scope and original owners

This leaf adds only the original Apple Tool's Bluetooth presentation helper, its original App regression suite, and this document. It starts from root commit `86f0dca94c5298f189ecf0c9a5f4c26197d98502`.

The coordinating root owns the existing `AppleNativeTool.swift`, `HanlinSystemServicesBroker.swift`, `HanlinSystemServicesBroker+Bluetooth.swift` and localization table. The original integration owner retains global descriptor registration, capability metadata, built-in module/provider registration, package graph membership and signing. This leaf does not make those protected changes or substitute a private descriptor list.

The source implements APPLE04 `1221037366220771` and the original Unified API contract `1221038421261141`. The accepted source-allocation record is `bluetooth-tool/ALLOCATION-01.json`; the read-only discovery and exact central preimages are `personal/BLUETOOTH-TOOL-PROPOSAL-01.json` and `personal/BLUETOOTH-TOOL-SOURCE-TRACE-01.json`.

## One execution path

The existing `AppleNativeTool.Kind.allCases` registration supplies `apple_bluetooth` after root adds its enum case. The original canonical tool adapter, current catalog revision, exact schema, scoped approval factory, approval store, executor and SessionOwner remain authoritative. The new helper does not alter approval policy, create a grant or replay an approval.

The operation IDs remain the native enum's exact seven values:

| Operation | Generic Tool behavior |
| --- | --- |
| `bluetooth.capabilities` | Invoke the existing scoped Host API for actual passive native facts. |
| `bluetooth.request_authorization` | Return the original visible NativeApp continuation. |
| `bluetooth.scan` | Return the continuation with the explicit service filters. |
| `bluetooth.discover` | Return the continuation with the exact peripheral and explicit service filters. |
| `bluetooth.read_characteristic` | Return the continuation with exact peripheral, service and characteristic identifiers. |
| `bluetooth.write_characteristic` | Return the continuation with exact identifiers and canonical Base64 bytes to review. |
| `bluetooth.observe_characteristic` | Return the continuation with exact identifiers and bounded observation limits. |

The generic JSON Host executes only `capabilities`. A serialized boolean, identifier or permission text cannot supply the mandatory non-Codable `HanlinAppleBluetoothContext`. The existing typed `executeBluetooth(_:nativeContext:context:)` remains the operational Host API used by the real visible NativeApp.

## Stable integration seams

The new original Tool extension exposes:

- `bluetoothToolDescription`
- `bluetoothRequest(operationID:parameters:) throws -> HanlinAppleBluetoothRequest`
- `bluetoothSessionRequired(_:) throws -> NativeToolResult`
- `bluetoothResultBlocks(json:) throws -> [NativeUIBlock]`

The request helper is a typed call to root's single original Host decoder:

```swift
nonisolated static func bluetoothRequest(
    operationID: String,
    parametersJSON: String,
    inputCount: Int
) throws -> HanlinAppleBluetoothRequest
```

Root's decoder rejects file inputs and unknown IDs, applies the original native UTF-8 byte limit before constructing Data, admits the exact canonical JSON object, rejects an inconsistent explicit operation, injects the admitted original operation and calls the original native request decoder. It retains that decoder's field, UUID, explicit-filter, canonical binary and numeric limits. The Tool wrapper does not introduce another parser.

Root's central Tool applies the outer UTF-8 limit of the native 262,144-byte budget plus 4,096 bytes before parsing; the native parameters still obey their own original limit. The outer object accepts only `operationID` and `parameters`. The original global descriptor remains mandatory before dispatch; absence is a real integration gate, not a reason to inject a test descriptor or expose a private family array.

## Visible continuation and truthful effects

The continuation validates the immutable native request and checks cancellation. Passive capabilities cannot be turned into an interactive route.

A supported continuation requires the exact original module condition:

```swift
#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
```

Native macOS service availability alone does not imply that the original iOS module/provider is installed. On a platform without that module, the helper throws the existing `unsupportedPlatform` error and creates no action.

On supported hosts, the result contains the original `openAppRoute` for app `hanlin.apple.bluetooth`, screen `accessories`, with the single immutable `requestJSON` payload. The structured result is `requiresInteractiveSession` with `rejectedByAvailability`, and explicitly records:

- `operationExecuted = false`
- `managerCreated = false`
- `scanStarted = false`
- `writeSubmitted = false`
- `requiresExplicitAction = true`
- `automaticRetryAllowed = false`

Opening the route does not request system authorization, create a manager, scan, connect, read, write or observe. The existing NativeApp retains the immutable original Session identity and supplies its live native context only when the user explicitly starts an action from an active visible scene. Its existing inactive-authorization-sheet handling, background/closure cancellation, read-data redaction and late write receipt handling are unchanged.

The Tool does not return accessory payloads as executable instructions or URL actions. It does not guess a native write result. The original service's with-response acknowledgement and unknown-effect receipts remain distinct, and cancellation never authorizes automatic replay.

## Passive presentation

`bluetoothResultBlocks` decodes the actual native capabilities DTO and builds original `NativeUIBlock`/`NativeUIKeyValue` values. All authorization cases, optional raw native code, framework/configuration facts and the original timeout/write-mode facts remain visible. The card has no action. A framework or permission status does not establish powered-on state, pairing, a connection or delivery.

The existing `bluetoothNative.*` localized labels are reused. Nine new EN/HE pairs are supplied separately in `bluetooth-tool/LOCALIZATION-PROPOSAL-01.json` for root's original bundle/table; this leaf does not change that resource or create a fallback localization engine.

## Validation and remaining acceptance

The new original App suite is `HanlinAppleBluetoothToolIntegrationTests`: **16 methods / 68 planned executions, AUTHORED_NOT_RUN**. It covers all seven typed request mappings; six original no-effect continuations; invalid, duplicate and serialized-authority JSON; explicit scan/discovery filters; file-input rejection; native and outer UTF-8 bounds; immutable route snapshots; cancellation before navigation; all authorization states and optional raw values; original catalog/schema membership; generic Host rejection of interactive calls including a true presentation boolean; and actual passive facts.

Positive integration tests explicitly require the actual global Bluetooth catalog. The original integration owner must compose the real new source files and root central changes before running this App suite. No replacement App types, descriptor injection, source exclusion or private execution engine is used.

Portable Swift grammar checking is separate from Apple typechecking. This leaf launches no native suite, App build, simulator run or physical accessory operation. The earlier native source receipts retain their own identities: 189a's 28 methods / 90 passing cases, 321's one focused method / three passing cases, and 321's generic iOS Simulator arm64 build-for-testing. They are not recast as execution of these new App tests.

Original App compilation and 68-case execution, interactive system permission behavior, physical accessory scan/read/write/observe, original-owner global/index/package integration, signed distribution and release acceptance remain open until their corresponding real evidence exists.
