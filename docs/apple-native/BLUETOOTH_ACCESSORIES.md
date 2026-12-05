# Bluetooth accessories: original CoreBluetooth operations

## Scope and integration

This additive family implements seven original SDK operations through CoreBluetooth.
The five-file leaf preserves every existing service, shared dispatcher, global
catalog, Host, Tool, usage-description and entitlement source. The original host
must register the family and supply its current authority. This source does not
claim App, MiniApp, AccessorySetupKit, pairing UI or signed-host acceptance.

Public native seams:

- HanlinAppleBluetoothService.capabilities() is a passive main-actor query.
- HanlinAppleBluetoothService.execute(_:context:budget:) accepts an immutable
  typed request and the required non-Codable HanlinAppleBluetoothContext.
- HanlinAppleBluetoothContext(requireCurrent:) takes the original host's live
  main-actor throwing closure. Neither JSON nor this wrapper creates a grant.
- HanlinAppleCapabilityCatalog.bluetoothDescriptors provides the seven family
  descriptors. Use the existing typeScriptDeclarations(for:) generator for this
  isolated family; no parallel schema emitter or global registration is added.

| Operation | Required request fields beyond operation | Native behavior |
| --- | --- | --- |
| bluetooth.capabilities | none | Static authorization, framework and actual bundle usage-description facts; no manager or radio observation |
| bluetooth.request_authorization | none | Explicit foreground central-manager creation only when needed; observe Apple's authorization callback without scanning |
| bluetooth.scan | serviceUUIDs | Filtered native scan, up to maximumResults, with one call-scoped central |
| bluetooth.discover | peripheralID, serviceUUIDs | Retrieve the exact known peripheral, connect and discover its requested services and characteristics |
| bluetooth.read_characteristic | peripheralID, serviceUUID, characteristicUUID | One actual native characteristic read |
| bluetooth.write_characteristic | the read identity and valueBase64 | Explicit .withResponse write, within Apple's actual maximum length |
| bluetooth.observe_characteristic | the read identity | Subscribe and collect bounded native notifications/indications until maximumValues or the deadline |

All active operations accept optional timeoutSeconds. Its default is thirty
seconds for explicit authorization and ten for other operations, with a finite
positive ceiling of sixty. Scan and observe default to sixteen results/values;
their ceiling is sixty-four. A tighter host budget also tightens omitted defaults.
This family does not issue an implicit unfiltered scan to recover an unknown ID.

## Authorization and native lifetime

Passive capability discovery reads CBManager.authorization without constructing
CBCentralManager or CBPeripheralManager. It deliberately omits unobserved radio
state and feature support: some native feature queries are reliable only after
a powered-on manager exists. The result says managerCreated=false and
hardwareStateObserved=false.

Every active call validates the request, checks task cancellation and the original
context, verifies authorization and actual foreground state, and checks
NSBluetoothAlwaysUsageDescription before allocating native state. Only the
explicit request_authorization operation may enter while authorization is
notDetermined. Denied/restricted operations fail before manager construction.
CBCentralManagerOptionShowPowerAlertKey=false suppresses a power warning; it is
not treated as permission-prompt suppression. Secured GATT characteristics can
still invoke Apple's native pairing behavior after authorization.

The manager uses the main queue and actor-isolated native delegate conformances.
There is one manager/peripheral lifetime per call, no restoration identifier,
shared registry, automatic reconnect, retry or replacement permission store.
The latest native disconnect callback is retained with isReconnecting observed.
An unexpected reconnect indication is reported as an invalid native response.

Initial entry requires an active foreground application. iOS inactivity while
Apple's authorization UI is visible does not discard the call; actual background
entry terminates it. The original live context is rechecked at native boundaries
and return. Immediate host revocation uses the original task cancellation path,
not a new polling engine. macOS foreground checks use the existing NSApp and do
not create a new application object.

The operation deadline selects a terminal cause and requests cleanup. Scan stop,
notification disable and connection cancellation are each requested at most once.
A connection attempt has no native timeout, so a finite operation deadline is
required. Native disconnect is awaited for at most two additional seconds; a
missing callback is recorded with cleanupDeadlineExpired. Submitted cleanup and
observed cleanup are separate receipt fields. A cancelled system permission alert
is not falsely reported as programmatically dismissed.

## Identity, values and receipts

Peripheral IDs are exact UUIDs returned by the original native manager. Service
and characteristic UUID spellings must be valid ASCII before constructing an
Apple CBUUID. Native equality resolves 16-, 32- and 128-bit aliases; equivalent
duplicate filters and ambiguous native matches are rejected. Discovery is bounded
and sequential. A service invalidation does not trigger rediscovery or retry.

Characteristic properties and native raw bitmasks are preserved. Bitmasks and
native error integer codes travel as canonical decimal strings to avoid
JavaScript integer rounding. Actual optional false is retained. Native RSSI 127
means unavailable and is omitted, while real zero remains zero. Dates use the
original canonical DTO codec so fractional timestamps survive JSON transport.

Payloads are canonical Base64 over actual native bytes. Empty Data is a legitimate
zero-byte value; missing native data is an invalid response. Limits are checked
before Base64 projection: 64 KiB per value, 256 KiB aggregate, at most 64 values,
16 explicit service UUIDs and 256 discovered characteristics. Native names are
bounded by 1,024 UTF-8 bytes. Wire JSON is bounded by 256 KiB before Data
allocation/JSON parsing. HanlinAppleBluetoothBudget is a tightening-only,
non-Codable Swift policy and cannot be supplied as caller JSON.

Writes always use .withResponse, after checking the actual characteristic
property and maximumWriteValueLength(for:). The result keeps two independent
facts:

- termination is the first selected terminal cause.
- writeState records not_submitted, submitted_outcome_unknown,
  acknowledged or failed_outcome_unknown, together with
  writeCallbackObserved and byte counts.

A successful native write callback means Apple acknowledged the GATT write; it
does not establish accessory application processing. Cancellation/timeout followed
by a late callback retains both facts. A missing or failed callback cannot prove
that the remote accessory was unchanged. Context revocation removes peripheral
identity and all read/discovery payloads while preserving actual write and cleanup
receipts. automaticRetryAllowed is always false.

## Validation and open acceptance

The focused suite is HanlinAppleBluetoothTests. It uses actual Apple CBUUID,
CBMutableService and CBMutableCharacteristic value constructors, actual static
authorization, the production request/receipt logic, native enum mapping and
original schema/TypeScript generation. It creates no Bluetooth manager and performs
no scan, connection, permission prompt, pairing, radio write or notification
subscription. Cancellation is tested before native entry.

HANLIN_BLUETOOTH_OUTPUT must point to the qualified gate's owned output directory.
The suite exports fourteen request/response schemas, native value projections,
truthfully labelled receipt-contract fixtures and TypeScript from the original
generator. Receipt fixtures are not physical accessory execution evidence.

Closed source-qualified gates:

| Source | Actual gate | Result |
| --- | --- | --- |
| 189a2ac9 | Original full four-module macOS build and new Bluetooth suite | PASS: 28 methods / 90 executions, no manager/radio |
| 189a2ac9 | Plain public import client against the actual emitted module | Typecheck PASS; no execution |
| 321fecdf | Typed UUID pre-copy correction; only the three new oversized typed-field cases | PASS: 1 method / 3 executions |
| 321fecdf | First original four-module generic iOS27 Simulator arm64 build-for-testing | PASS, 228 files unchanged, zero runtime tests |
| 189a2ac9, unchanged catalog/codec in 321fecdf | Actual exported JSON and original generated types | PASS: 14 schemas, 18 valid and 27 malformed fixtures; 13 Node JSON/byte/integer checks; 10 negative TypeScript assertions in both existing Expo/NativeScript compilers |

The successor replaces only the avoidable Array copy in typed UUID validation
with the original UTF8 view. The full original test file is unchanged apart from
one new parameterized method; the ninety earlier cases were not replayed. Service,
catalog and generation blobs are identical, so their original native exports are
reused with explicit provenance. The combined evidence covers 29 distinct methods
and 93 executions across the two qualified native runs, not one 93-case run.

The public-client probe initially assumed a conventional SwiftPM Modules path and
stopped before invoking a compiler. Its corrected original Xcode-backed module
path passed; the failed harness-location receipt remains preserved. The original
Expo compiler package metadata reports 6.0.2 while its actual --version reports
6.0.3; both facts and compiler hashes are recorded. NativeScript reports 5.9.3.
No consumer installation or compiler mutation was performed.

App/Host/Tool, MiniApp runtime bridge, native authorization UI, AccessorySetupKit
and physical accessory acceptance remain **NOT_RUN**. No simulator was booted and
no authorization, radio scan, connection or write was performed by these gates.
All owned native phase and workspace/cache locks were verified released. The
machine-readable handoff and custody records retain full source/runner/raw-log,
export, compiler, architecture and artifact hashes; archive status is reported
separately from functional acceptance.

Closed gates, source hashes, full logs, actual command, compiler metadata, source
drift and artifact custody will be recorded under
evidence/hanlin-completion-a88b616f/bluetooth without rewriting earlier failures.

## Native source references

Installed Xcode 27 CoreBluetooth headers were read before implementation, including
CBManager.h, CBCentralManager.h, CBPeripheral.h, CBUUID.h,
CBService.h, CBCharacteristic.h, advertisement keys and central options.

- https://developer.apple.com/documentation/corebluetooth
- https://developer.apple.com/documentation/corebluetooth/cbmanager/authorization-swift.type.property
- https://developer.apple.com/documentation/corebluetooth/cbcentralmanager
- https://developer.apple.com/documentation/corebluetooth/cbperipheral
- https://developer.apple.com/documentation/corebluetooth/cbperipheraldelegate

AccessorySetupKit setup/pairing is deliberately a remaining separate family task;
this leaf does not claim it by exposing a general Bluetooth control command.
