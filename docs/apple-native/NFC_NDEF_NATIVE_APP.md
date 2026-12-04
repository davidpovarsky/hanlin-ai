# NFC NDEF — original visible NativeApp continuation

## Scope and source

This leaf adds exactly eight new App/Host/test/documentation files from
1159c3238c50bca0ce48ad57be96fcc0ccb6ed52. That base already contains the five
original NFC native files at final source e6de991261869ef2c54fc60e5b480d2b51143224.
Their verified native source is 7ad11a65005c8a8f14b0778a26bd70c1573fe973.

No native service, contract, descriptor, permission engine, parser, global catalog,
existing controller, registry, capability projection, localization resource,
entitlement or project file is replaced. Original native 25-method/86-execution
evidence is reused, not run again.

## Public continuation and original registration

| Surface | Exact source symbol |
| --- | --- |
| App identity / screen | HanlinAppleNFCRoute.appID = hanlin.apple.nfc; screen = ndef |
| Route payload | Exactly one requestJSON string, validated by HanlinAppleNFCRequest |
| Native module | HanlinAppleNFCNativeAppModule |
| Canonical registration | HanlinAppleNFCRegistration |
| Compiled provider | HanlinAppleNFCMiniAppProvider |
| Passive broker | @MainActor nfcCapabilities(context:) throws |
| Interactive broker | @MainActor executeNFC(_:presentation:context:) async throws |
| Shared Tool/Host binding | nonisolated static nfcRequest(operationID:parametersJSON:inputCount:) throws |
| Late disclosure projection | nonisolated static nfcReceipt(_:afterContextFailure:) |

The registration declares the existing canonical capability namespace nfc, write
risk, main-application context and an original system authorization requirement.
It does not assert a persistent NFC grant. Actual registered-operation admission
is retained. The original owners must add the catalog/metadata/index/provider
bindings and signed host entitlement/usage description before claiming an
integrated runnable feature. This source leaf does not inject those entries.

The Tool returns a genuine original NativeApp route after validating its
interactive request. It does not execute the requested scan/write in the
headless agent context. Standalone opening defaults to a read request;
a validated write continuation displays its immutable NDEF records for review.

## Shared binding

nfcRequest accepts only the three original exact operation IDs and zero resource
inputs. It checks the original 262,144-byte UTF-8 wire budget before Data or JSON
allocation. The existing HanlinJSONValue canonical codec reads the parameter
object. An existing operation field must match exactly; otherwise the native
operation value is injected. The resulting request passes the same original
strict native decoder and all original record/message/time limits.

This function remains outside any CoreNFC/UIKit platform guard so original Tool
and Host callers use one decoder. It never constructs presentation, filesystem,
session, capability or user-gesture authority from JSON.

## Original session and user action

The controller requires the original NativeAppSession and NativeAppContext.
Platform app ID, native session ID and immutable Host appSessionID must agree;
the existing Host context must already allow UI. The controller captures that
unchanged context. Neither a route nor a test fixture can grant authority.

Open/refresh only query passive availability. A new Scan/Write requires visible,
foreground, active state and actual available/configured native reader facts.
The explicit button seals the immutable typed request and a fresh invocation
token. The operation is registered with original session.track and released
through session.finishTask after its joined native result.

Core NFC's own system sheet may make the scene inactive. The original Music
controller pattern is retained: active is required only at start. Foreground
inactive keeps the same current operation. Backgrounding, hiding the original
view, explicit cancellation or NativeAppSession.close cancels it. Reappearing,
refreshing and returning foreground never replay the operation.

The mandatory Swift-only HanlinAppleNFCPresentation.requireCurrent closure
checks the token, original session, visibility, foreground state and cancellation.
The broker composes it with the existing capability and registered-operation
policy. There is no second native scanner, presentation registry or permission
store.

## Actual receipts and revocation

Native first termination and writeState stay separate. The controller and broker
never convert a late cancellation/Host failure into a thrown error that erases a
returned write receipt. succeeded, submitted_outcome_unknown,
failed_outcome_unknown and not_submitted retain their original meaning, fields,
timestamps, native errors and observed invalidation. automaticRetryAllowed
remains false. The view displays the first termination and write state separately.

A later Host/UI failure annotates the actual contextError. Read message, native
message length, status, capacity and tag-availability metadata are removed while
the first cause and event receipt remain. Even a synchronous original session
close makes the controller's public receipt property withhold a previous read
before the next SwiftUI lifecycle callback. Previously completed native writes
remain recorded when the screen closes.

Tag records are untrusted opaque data. The native view displays NDEF fields as
Base64 with bounded 2,048-character field previews; it does not interpret payload
instructions, build tag URLs, or open external destinations. The original DTO
still retains complete admitted record bytes while the context permits them.

## User interface and localization

The view uses original SwiftUI Form, LabeledContent, DisclosureGroup and
NativeAppSessionContainerView patterns. It has passive availability, immutable
request review, explicit Scan/Write, cancel, separate result/write status and
receipt details. No NFC reader session is created by rendering.

All dynamic UI strings use the existing RuntimeL10n.appleNative helper.
The separate evidence file LOCALIZATION-PROPOSAL-01.json supplies exact EN/HE
pairs to the root owner. This leaf does not edit AppleNativeLocalizable.xcstrings.

## Tests and honest acceptance

Authored original App suites:

| Suite | Methods | Planned executions | Current status |
| --- | ---: | ---: | --- |
| HanlinAppleNFCNativeAppTests | 20 | 40 | AUTHORED_NOT_RUN |
| HanlinAppleNFCHostBridgeTests | 14 | 39 | AUTHORED_NOT_RUN |
| Total | 34 | 79 | AUTHORED_NOT_RUN |

They use the actual original Session/Context/route/Host/DTO types. Narrow
operation closures observe lifecycle admission and explicitly labelled returned
receipt fixtures. No replacement NFC reader, simulated native callback engine
or physical tag acceptance is asserted.

The cases cover strict request/route binding, exact UTF-8 boundary before parse,
operation injection/conflict, resource and authority-field rejection, passive
launch, original session mismatch/closure, one invocation, immutable request,
active-only start, foreground-inactive continuation, joined cancellation,
background/no replay, retained late write results, and read redaction.
Registered-operation cases require the actual central NFC catalog entry with
a test failure if it is absent; no test-only catalog injection bypasses the
production guard.

The earlier original SDK 25/86 native cases, iOS Simulator arm64 build of all
223 original files, six schema/ten valid/twenty-five invalid fixtures and eight
negative TypeScript assertions in both existing compilers remain qualified to
7ad. They do not establish App controller/broker/UI compilation or runtime.

Full original App build/test, catalog/consumer discovery, live NFC system
presentation, supported physical iPhone/tag read/write, signed entitlement and
usage-description acceptance, multi-window/RTL/VoiceOver UI, MiniApps/SDK and
TestFlight remain separate gates. No new native or App job is dispatched by
this source leaf.

Evidence:
 /mnt/development/projects/evidence/hanlin-completion-a88b616f/nfc-nativeapp/
Original SDK/native evidence:
 /mnt/development/projects/evidence/hanlin-completion-a88b616f/nfc-ndef/
