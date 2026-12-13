# Original AccessorySetupKit Bluetooth setup

## Source scope and exposure

This leaf adds five new files on the isolated `hanlin/completion-accessory-setup-a88b616f` branch from `3a2652d1a6fe95885ae3fad1c3da414dc4f219d7`. It extends the existing `HanlinAppleBluetoothService`; the released CoreBluetooth contracts, service, catalog, NativeApp and accepted native cohorts are unchanged.

The additive family is **NOT_EXPOSED** through the original global catalog, AI tools, MiniApps or NativeApp registration by this leaf. Original PRO03 retains the six protected composition paths (central catalog, capability metadata, Builtin index/registrations, NativeCapabilityRequest and canonical shadow adapter), as recorded in handoff `0d4c5b61` / Asana `1221173746166009`. Those owners must review and add the composition expressions. Existing `requireAppleOperation` membership checks must remain fail-closed.

Root owns a separate original Host/Tool integration. Media owns a separate proposed continuation inside the existing Bluetooth NativeApp. Neither is implemented or tested by this source leaf. No app plist, entitlements, product assets, profile registry, renderer, engine or permission store is added here.

## Public API

```swift
@MainActor
HanlinAppleBluetoothService.accessorySetupCapabilities(
    configuration: HanlinAppleAccessorySetupConfiguration? = nil,
    budget: HanlinAppleAccessorySetupBudget = .standard
) -> HanlinAppleAccessorySetupCapabilities

@MainActor
HanlinAppleBluetoothService.executeAccessorySetup(
    _ request: HanlinAppleAccessorySetupRequest,
    configuration: HanlinAppleAccessorySetupConfiguration,
    context: HanlinAppleBluetoothContext,
    budget: HanlinAppleAccessorySetupBudget = .standard
) async throws -> HanlinAppleAccessorySetupResult
```

The request has immutable `operation`, optional `profileIDs`, optional `accessoryID` and optional `timeoutSeconds`. Public `decode(_:budget:)`, `validate(budget:)` and `encodedJSON(budget:)` apply the same admission. Operations are:

| Operation ID | Input | Native behavior |
| --- | --- | --- |
| accessory_setup.capabilities | operation only | Passive actual configuration and Bundle facts; no session or radio observation. |
| accessory_setup.accessories | optional timeout | Activate one native session and read its previously selected Bluetooth accessories. |
| accessory_setup.show_picker | explicit configured profile IDs, optional timeout | Native picker for those profiles after explicit original visible user action. |
| accessory_setup.rename_accessory | exact native Bluetooth UUID, optional timeout | Native rename view for exactly one currently selected accessory. |
| accessory_setup.remove_accessory | exact native Bluetooth UUID, optional timeout | Native remove for exactly one currently selected accessory. |

The passive operation uses its dedicated API; calling it through the active-result API is rejected. Requests cannot carry discovery identities, native images, a new name, a native session, a grant, Bundle configuration or a user-gesture boolean. There is no discover-all default.

`HanlinAppleCapabilityCatalog.accessorySetupOperations` exposes five descriptors without registering them globally. The original descriptor generator creates JSON schemas and TypeScript declarations directly from this array; there is no duplicate generator.

## Trusted configuration and real app declarations

`HanlinAppleAccessorySetupConfiguration` and native profiles are MainActor, non-Codable values. A profile contains immutable `HanlinAppleAccessorySetupProfileIdentity` plus an actual host-provided `UIImage`. Profile identity contains a logical ID, display name, Bluetooth service UUID, name substring, optional company identifier and explicit LE-pairing support. The service creates a fresh native descriptor and display item per call instead of retaining mutable caller-created native descriptors.

There is no default profile. A nil configuration returns `configuration_missing` and only passive capabilities. The supplied configuration must contain valid unique IDs and nonempty native images. Before any `ASAccessorySession`, the service checks actual `Bundle.main.infoDictionary` declarations:

- `NSAccessorySetupKitSupports` includes Bluetooth.
- `NSAccessorySetupBluetoothServices` includes every used native service UUID.
- `NSAccessorySetupBluetoothNames` includes every used name substring.
- `NSAccessorySetupBluetoothCompanyIdentifiers` includes every used optional company identifier.

The arrays must be present and correctly typed. A used service may be a native-equivalent 16-bit or 128-bit UUID; Apple’s original CBUUID equality handles that equivalence. Arbitrary 32-bit filter syntax is not accepted by this narrow AccessorySetupKit profile. The profile combines service plus name; no raw manufacturer data parser or discovery filter DSL is introduced.

Apple documents that undeclared profile filters can terminate the app. This validation therefore occurs before session construction, not after a failed picker. Passive facts do not prove signing, entitlement validity, radio availability or a connected accessory.

Root’s proposed original Broker injection is optional and defaults to nil. The actual current app has not been supplied with a real product configuration by this leaf. Physical operation remains unconfigured until the original host owner supplies real assets/identities and matching Bundle declarations. No fixtures are installed as product configuration.

## Original authority and lifecycle

Every active entry uses the existing `HanlinAppleBluetoothContext.requireCurrent`, preserves the original Host’s immutable NativeApp/session/token/operation authority, and requires the main application to be active at entry. An inactive native system sheet is allowed while the application has not entered the background. Original UI/session background and closure handling must cancel and join the tracked task. The service rechecks the original live context at native event/completion and final-return boundaries.

AccessorySetupKit supplies per-accessory consent. This leaf does not construct a CBCentralManager or request broad Bluetooth authorization. Any later GATT operation remains an explicit operation of the original Bluetooth service and original Host authority.

One call-scoped `ASAccessorySession` activates on the main queue. Its actual activated event admits the operation. Rename/remove refetch from `session.accessories`, require exactly one matching Bluetooth UUID, and retain that exact native object through cleanup. The service does not read SSIDs, Wi-Fi credentials, advertisement secrets or bridging identifiers.

The installed session header explicitly guarantees the supplied queue for event callbacks. It does not give that guarantee for completion handlers. Event handling uses the supplied main queue; completion handlers copy only immutable Sendable error observations into a MainActor task. No unsupported queue assumption is made for completions.

The first termination is recorded once. Native callback observations, picker presentation/dismissal, accessory-added/changed/removed events, native authorization state and action acknowledgement are separate. A native completion is **not** proof of pairing, a GATT connection, device processing or recipient delivery. A user-cancel error retains Apple’s native code and is classified as cancelled.

Task cancellation, timeout, context invalidation, native failure or success initiates exactly one native invalidation. The call joins its actual invalidated event or an explicit trusted cleanup deadline. The exact session, target and native display items remain retained through that boundary. There is no automatic retry, reconnect, restart, polling registry or background continuation.

The result keeps `termination`, `actionSubmitted`, `completionObserved`, optional `completionSucceeded`, `effectState`, native errors and cleanup facts. Missing callbacks remain `submitted_outcome_unknown`; an error callback remains `failed_outcome_unknown`. Late acknowledgements observed before the cleanup boundary survive earlier cancellation. No claim is made about callbacks occurring after the returned receipt.

Public `redactingForContextFailure(_:)` preserves all effect and first-cause facts while removing accessory identities/events/target. A response budget reached during cleanup is separately visible as `responseLimitExceeded`, even if an earlier terminal cause was already recorded.

## Configurable work admission

`HanlinAppleAccessorySetupBudget` is immutable, Sendable and deliberately non-Codable. The host can change its finite positive wire/text/profile/accessory/event/time policies. Defaults are 1 MiB wire and aggregate text, 64 KiB per text, 256 profiles, 4096 accessories/events, 300 seconds maximum operation time and 2 seconds cleanup. These are work-admission defaults, not a fixed product, discovery or result quota.

Raw UTF8 bytes are checked before Data/JSON allocation. NSArray count precedes typed row walking. Typed collection count and text ledger precede encoding. Exact encoded request byte count is checked after encoding; that is not described as a pre-encoding byte guarantee. Profile/declaration counts and text are checked before their own copies and native descriptors. Native framework arrays necessarily exist before the service can count and project them; the service does not claim to constrain Apple’s internal allocation.

The timeout default is the smaller of 120 seconds and the trusted policy maximum. Timer conversion has a finite overflow-safe bound. The system API’s own discovery/authorization semantics remain unchanged.

## Source-qualified component evidence

All four Swift files below remain byte-identical to the reviewed and tested source `f9f61aec29b447a4b407505eac58a0d874103a87` (tree `ba6a580d0bdd9c9e496217d82b04dd9d7a711448`). The final successor changes this documentation only.

Root independently read all five source files and verified their Git and physical hashes. Its source-only CLEAR receipt is `accessory-setup/ROOT-SOURCE-PEER-03.json`, SHA256 `1bba46605c0194005167f8d05769456b046fd03f5e34f2cc4ffb130bb825200a`. Portable Swift6.4.3 grammar passed for all four Swift files before the separate Apple gates.

| Gate | Actual source-bound result | Boundary |
| --- | --- | --- |
| Original complete four-module macOS suite | 29 methods / 90 executions PASS, zero skipped; job `job_b999024520ea`, 20:34:50–20:36:06 UTC | Only the new contract, configuration and production receipt-projection suite. |
| Public import client | Typecheck PASS; job `job_49e6bbea2f35`, 20:42:20–20:42:24 UTC | Actual public service references, immutable request, trusted configuration/budget and redaction; no invocation. |
| Generic iOS27 Simulator arm64 build-for-testing | PASS; job `job_2086cac3b418`, 20:45:20–20:46:46 UTC | Original four modules and test target compile; zero runtime cases in this build gate. |
| Previously unrun native iOS value constructors | 1 method / 2 executions PASS, zero skipped; job `job_0bbaaf89a81a`, 20:56:13–20:56:20 UTC | Genuine ASDiscoveryDescriptor and ASPickerDisplayItem values with LE-pairing option false/true; no native session. |
| Native-emitted schema and JSON | 10 schemas, 17 valid and 20 invalid fixtures PASS; 70 actual Node assertions PASS | Actual passive facts and production value projections are labelled separately from physical callbacks. |
| Original installed Expo and NativeScript compilers | Strict TypeScript PASS, including 9 negative assertions | Exact generated declarations/native fixtures; strict exact-optional and noUncheckedIndexedAccess, no emit or installation. |

The complete source closure contains 245 files: 243 original production/resource files, this new test file and the unchanged original 747-byte four-module Package.swift. Source manifest SHA256 is `50915145f6f3feff147ce5b6c9743af8cbb07194085e904b9253484233d16a2d`; Package.swift SHA256 is `4054b15ed3072f1b1bc31e60c313659d32432fcaa0f136fe68c89beb5f31deb0`. Every gate rechecked the manifest, and no source drift was found.

The new suite therefore has actual evidence for all 30 authored methods / 92 executions across the two disjoint native selections. The suite never constructs an ASAccessorySession or CBCentralManager, scans, pairs, connects or removes a real accessory. Constructor fixtures remain private test values; no ASAccessory or ASAccessoryEvent is fabricated (Apple disables their initializers). Existing Bluetooth 90+3, NFC 86 and other accepted cohorts were not selected again.

Coverage includes exact operation fields, UTF8/pre-copy admission, configurable budgets, declared filter parity, native CBUUID aliases, passive missing configuration, pre-entry cancellation and context failure, first-cause versus late-ack projection, redaction, output-budget receipts, exact native integer/date transport and original descriptor shapes.

The owned export gate supplied `HANLIN_ACCESSORY_SETUP_OUTPUT`; only that export method is explicitly disabled when the environment is absent in ordinary package runs. Its focused gate executed with zero skipped selected cases. The original descriptor generator emitted the schemas and TypeScript; no duplicate generator was introduced. Both installed compiler entry points, package metadata and implementation hashes were unchanged before/after validation. Expo's installed package metadata reports 6.0.2 while its CLI reports Version 6.0.3; those two observed values are retained separately. NativeScript reports 5.9.3. This is JSON/schema/Node/TypeScript evidence, not an unexecuted SDK bridge claim.

### Preserved unsuccessful attempts

The first public-client wrapper timed out at its own 50-second limit before producing a compiler result. Its exact command, source/client bytes, failure and closed-process reconciliation are retained. The same client then passed in a separate 180-second wrapper without rerunning the 90 native cases; no underlying cause is invented.

The first iOS constructor selector used the internal parameter name `(pairing:)`, resulting in exit 0 but zero discovered tests. It is explicitly recorded as `FAIL_OR_NOT_RUN`, never PASS. Original public `xcodebuild -enumerate-tests` then identified the actual built node `nativeDisplayItemConstructorsPreserveTrustedFiltersWithoutASession(_:)`. The qualified successor changed only CLI selection and receipt paths, preserved the original generated xctestrun byte-for-byte, and executed the two previously unrun cases. Both original and successful xcresults are retained. The successful raw log SHA256 is `1817104781d2302d8026d3298df1fa265ce0bece27ba5b99c14af25fe2e6e1b6`.

An initial custody collector used the wrong receipt field name and stopped before product inventory. That tooling failure is retained; the corrected collector reads the actual receipt schema and independently recounts the raw logs. It did not rerun any tests or change source.

### Closed custody and remaining acceptance

Mac2 source workspace is `/Users/m1/builds/hanlin-completion-accessory-setup-f9f61aec-a88b616f`. Native and iOS evidence directories are respectively `/Users/m1/evidence/hanlin-completion-a88b616f/accessory-setup-f9f61aec` and `/Users/m1/evidence/hanlin-completion-a88b616f/accessory-setup-ios-f9f61aec`.

The final collector independently verified all 245 source files, 70 original raw artifacts, and 155 required product/xcresult files totalling 213,082,366 bytes. The product groups preserve 53 native products, 37 iOS products and all three relevant xcresults (7 build, 27 zero-discovery and 31 successful runtime files). It reacquired and released only the original owned workspace, two job-cache and device locks. Simulator 8A49 remains Booted unchanged, with no future reservation from this lane.

Authoritative Mac custody is `FINAL-CUSTODY-06.json`, SHA256 `ef99964250228296beedfcdd8dc2c8063fb2dae4eddbd1a21dc9af3b740a6d08`. Formal phase/device release is `PHASE-AND-SIMULATOR-RELEASE-06.json`, SHA256 `0140e6a4e39e70c87a2e9e0c4f60f70070bbee1899fece1dd378ce41693d3e0e`. Their exact absolute product and lock paths are recorded; no basename inference is needed.

GCP `accessory-setup/closed-custody-06/` contains 73 verified raw/manifest/closure files, 1,259,106 bytes. The copy/readback receipt `GCP-CUSTODY-06.json` has SHA256 `892581f1a6aaf5e8dc2a68307680f819b5bfd9b893e1216660ef02b5cb3f2017`. Closed binary/xcresult payloads remain in the stated Mac paths; this leaf makes no new encrypted-offload or deletion claim. Generated validation receipt `native-custody-04/CROSS-RUNTIME-F9F61AEC-01.json` has SHA256 `0ec5e59fd8b250afc14a7bb7dbd13542c41ca7bc14577d233cd34352a0258cd8`.

**NOT RUN:** physical system picker, real product selection, actual pairing/rename/remove, signed app Bundle acceptance, complete original App/SDK/Host/NativeApp/MiniApps, global registration and TestFlight. No component result upgrades those gates. The actual host remains honestly unconfigured without real owner-supplied products, images and matching Bundle declarations; the original global six-file owner must compose the family before exposure.

## Primary provenance

Installed Xcode27A266a / iPhoneOS27.0 AccessorySetupKit headers are captured in `home-accessory-discovery/INSTALLED-ACCESSORY-SDK-06.json` (SHA256 `6eb582e8f53a666e49d9c027f6047f65cfec021f6b4ef6c8a7ae6b9608c82952`). The source allocation is `accessory-setup/ALLOCATION-01.json` (SHA256 `530ad66fea59a4299a73ceec0cf1f7536c458f93ecf63feb575d3c1bf6587e06`). Asana allocation milestone: `1221184675103955`. Actual native/schema milestone: `1221186075656456`.

- https://developer.apple.com/documentation/accessorysetupkit
- https://developer.apple.com/documentation/accessorysetupkit/discovering-and-configuring-accessories
- https://developer.apple.com/documentation/accessorysetupkit/asaccessorysession
- https://developer.apple.com/documentation/accessorysetupkit/aserror/code
- https://developer.apple.com/documentation/bundleresources/information-property-list/nsaccessorysetupbluetoothservices
