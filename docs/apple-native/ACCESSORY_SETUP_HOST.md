# Accessory Setup in the original Host and Bluetooth Tool

## Scope and actual implementation

AccessorySetupKit uses the existing Bluetooth service, Host broker, `apple_bluetooth` Tool and Bluetooth NativeApp. The Host accepts an optional trusted Swift `HanlinAppleAccessorySetupConfiguration` and an explicit `HanlinAppleAccessorySetupBudget`. Existing initializer callers keep the native standard budget and an absent configuration by default.

No product image, discovery identity, Bundle declaration, permission or active NativeApp context is constructed from Tool JSON. A real host must supply genuine product profiles and actual Bundle declarations. The native implementation is the exact four Swift files qualified at `f9f61aec29b447a4b407505eac58a0d874103a87`; its released `3064df66c6b126918c1444534803ab90efe8a361` changes only the native documentation.

The two new Host/Tool extension files share the original native request decoder and DTO. The two central files contain only the reviewed original integration seams. No additional Tool kind, service engine, authorization store, native session owner or request format is introduced.

## Authority and operation routing

The original Host capability remains `bluetooth`. Every passive or active Host call checks cancellation, the actual original globally registered Apple operation, the existing Apple API policy and operation grant. Active execution additionally requires the original visible presentation authority and the live native context. The wrapped context rechecks both the Host authority and caller context during the native lifecycle.

The original `HanlinHostCallContext` capability normalization is preserved. Generic JSON cannot turn `canPresentUI`, an operation name or a session-looking string into an active native context. The generic Host dispatch accepts passive `accessory_setup.capabilities` only; active requests require the typed original native entry point.

The typed active entry validates the original native request before native work, checks the current context before reporting absent trusted configuration, and invokes the existing Bluetooth service. If authority is revoked before the result returns, the original native result redaction removes accessory identity while preserving the first termination cause, submitted-effect facts, cleanup state and response-limit observation. It does not erase an action that may already have happened or replay an action.

The broker advertises Accessory Setup only from descriptors already present in the original global catalog. This leaf never inserts fallback descriptors or edits the six protected global integration files. Active operations remain unavailable for an unconfigured host or unsupported runtime. Expo, NativeScript and free-code callers cannot use the generic interface to start native setup.

## Tool behavior and the original NativeApp

The existing `apple_bluetooth` operation enum is the union of eligible globally registered Bluetooth and Accessory Setup operations. The original Bluetooth operation IDs and native decoder remain unchanged.

An active Tool call validates its complete immutable native request and returns one original `openAppRoute` continuation. The structured receipt states `operationExecuted=false`, `sessionCreated=false`, `actionSubmitted=false`, `requiresExplicitAction=true` and `automaticRetryAllowed=false`. Opening the route is not permission to perform the native operation. The original visible Bluetooth screen owns review, explicit action, session tracking and cancellation.

The route extension comes from the separately owned Accessory Setup NativeApp leaf. Source composition must include that exact original route and its accepted lifecycle successor; these App dependencies are not replaced by test descriptors or stand-in controllers.

Passive Tool results display the actual native configuration/platform facts and complete configured profile list. A configured profile is not proof of device support, accessory authorization, pairing or a connection. The native DTO's `nativeSessionCreated` and `hardwareSupportObserved` fields remain explicit. The four-item compact presentation limit does not remove items from the underlying card.

## Input and response boundaries

The mixed Bluetooth Tool admits raw UTF-8 envelope bytes before creating `Data` or parsing JSON, using the maximum of the two original native wire limits plus the existing 4,096-byte envelope allowance. The canonical decoder still rejects duplicate object keys. After bounded envelope parsing and family selection, the original Bluetooth family checks its entire original raw envelope against its original smaller limit before its decoder or continuation runs. Each native typed decoder also retains its own exact parameter budget.

This distinction fixes the first independent peer finding: a legal Accessory Setup request containing five distinct 60,000-byte logical profile IDs fits its original 1 MiB native budget but exceeds Bluetooth's older 262,144-byte budget. The shared envelope must admit that request while preserving the original Bluetooth ceiling. Oversized malformed multibyte input remains rejected before shared JSON parsing.

The passive renderer receives a trusted result produced by the original Host, not caller request JSON. JSON escaping can make a legal native profile response larger than the request wire limit. The renderer therefore decodes the original capabilities DTO and preserves all native facts and profiles without applying an unrelated request-input quota. This fixes the second independent peer finding. The regression fixture uses 16 legal 60,000-byte quoted display names; it is a DTO presentation fixture and is not a product configuration, Bundle fixture or physical accessory claim.

Both initial peer findings and the pre-correction source `ca6afda5435a60016f02c3d664ddd2de50f7004b` remain recorded. No failed or unqualified checkpoint is relabeled as accepted.

## Authored App verification

The two new original App test files contain **27 methods / 76 planned executions**:

| Suite | Methods | Planned cases | Principal checks |
| --- | ---: | ---: | --- |
| `HanlinAppleAccessorySetupHostTests` | 12 | 30 | Original policy denial, operation grants, cancellation, passive configuration facts, visible active authority, invalid request ordering, revoked context, absent configuration, generic JSON rejection and original catalog availability. |
| `HanlinAppleAccessorySetupToolIntegrationTests` | 15 | 46 | Shared native decoding, conflicting/authority fields, resource inputs, UTF-8 budgets, trusted Swift policy, sealed routes, original Tool continuation, mixed-family request ceilings and complete escaped native capability rendering. |

Only two already-existing Bluetooth Tool test methods are adjusted: the mixed-envelope overflow case and the exact mixed-schema case. The other original Bluetooth test bodies and helpers remain unchanged. The schema still requires every original Bluetooth ID, exact eligible Accessory Setup IDs, no duplicate/unknown operation IDs, and no JSON authority or trusted configuration fields.

Positive integration tests require actual original global descriptors. Missing composition is an explicit prerequisite failure, not a skip or an injected registry. These are original `@testable import AI_Hanlin` tests. They have been authored but **have not executed**. Portable Swift grammar checks are source checks only and do not establish Apple SDK typechecking, App linking, simulator execution, native UI behavior or physical-device acceptance.

The already completed native component gates are separate: 29 methods / 90 macOS cases, one method / two iOS native display-item constructor cases, public import, iOS 27 arm64 build-for-testing, original generated schemas and original Expo/NativeScript compiler checks. None is relabeled as an App Host/Tool pass.

## Localization and handoff

New Tool keys use `accessorySetupTool.*`; the same native screen uses `accessorySetupNative.*`. Root integrated 105 new English/Hebrew pairs in the existing resource: 92 screen keys and 13 Tool keys. All 1,063 prior entries and metadata remain exact; removing the additions restores the entire prior file byte for byte. The resulting catalog has 1,168 keys.

The concurrent FINAL01 owner explicitly released its one-field Type correction. This current catalog already contained that identical correction, so the older 664-key whole file was not substituted. Fresh GCP and both Mac ownership checks preceded the existing root allocation's resumption; unknown foreign roots and all six protected integration files remain untouched.

The locale-only source `fe832bf3359871f760b00f272723fff92e231320` contains resource SHA256 `08cb00a792eb5b3fd0ec2fcf8e538784c8a2963297dc65866d236bfa92d7d805`. On Mac2 at 2026-12-04 21:18:33 UTC, the original Xcode27A266a `xcstringstool compile` and `generate-symbols` commands both exited zero. Original `plutil` readback compared every English and Hebrew value against the source, including all 105 additions. Both prior symbol-suppression entries were preserved; no new generation exclusion was needed. The resource and tool hashes remained unchanged and the owned locks were released. Receipt `LOCALIZATION-NATIVE-10.json`, SHA256 `e58164725ea1b1b78a7f27dd91fd412fc10800001d9c30a1c7a984c65c04e92a`, records zero App/native runtime tests. This resource gate does not establish UI rendering or App acceptance.

The final documentation successor leaves the seven Swift files byte-identical to independently reviewed `0472bdf797ab4034f7538b2aafa83eadf7793198` and the resource byte-identical to the compiled `fe832bf3359871f760b00f272723fff92e231320`. Independent Host peer `VISION-HOST-0472-PEER-07.json` (SHA256 `09628ccbfc4a8966bd328c960b5632be533279d512489734446fef3d341251ec`) closes both initial boundary findings. NativeApp peer `VISION-UI-E713-PEER-06.json` separately accepts the source restoration fix, with App execution still pending.

The original global/App owner retains descriptor registration, Host metadata, NativeApp indexing/canonical registration, permission integration, canonical shadowing, full App gates and signing/TestFlight. Without that actual composition, the feature remains unexposed or unavailable by the original authority rules.

Source, ownership, first independent peer findings, corrected boundaries, authored case ledger and grammar receipts are retained under:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/accessory-setup-host`.

No App runtime pass, physical accessory selection, native rename/removal, pairing, connection, distribution or TestFlight success is claimed by this leaf.
