# RoomPlan through the original Host and VisionKit tool

## Scope and dependencies

This leaf continues the original Apple04 and Unified Apple API requirements
(Asana 1221037366220771 and 1221038421261141). It uses the RoomPlan contracts
and the single implementation on HanlinAppleVisionService. The original
HanlinSystemServicesBroker, apple_visionkit tool, VisionKit NativeAppSession,
presentation controls and FileService retain their responsibilities.

The isolated branch starts at 57caf503a9bb4c8fccfe88b3a663207bd4333be5.
The scope is ten paths: two existing Host/Tool files, three new Host/Tool/route
extensions, two new App test files, this document, the original localization
catalog, and one narrowly amended existing VisionKit tool test. No central
catalog, capability authority, app index, canonical registration, Package,
project membership, signing or SDK producer file is changed.

RoomPlan's native leaf is independently owned and qualified. Its initial
c32ef4ab source passed the 25-method/80-case macOS suite, public plain-import
client check, JSON schema checks and original TypeScript compilers. The first
iOS build exposed a private Objective-C delegate name required by the inherited
NSCoding protocol. The one-annotation successor 36ad4cbb retains all public
contracts and behavior, and its separate iOS build-for-testing passed.
The corrected iOS public client and three-method/six-case focused runtime suite
also passed on 36ad4cbb; the original failed build and PID reconciliation remain
in the native owner's evidence. No physical capture was performed. Those native
results do not establish acceptance of this App leaf.

## Existing consumers and honest availability

The original generic apple.invoke route accepts roomplan.capabilities as a
passive read. It obtains actual platform support, hardware support, camera
authorization and usage-description presence from the original Vision service.
It does not create a capture session or request permission. Unsupported
platforms can return their actual unsupported facts.

roomplan.capture_room is an interactive continuation. Generic JSON cannot
turn canPresentUI into a live presentation, including when that flag is true.
The existing apple_visionkit tool prepares an explicit route into the existing
hanlin.apple.visionkit app with screen roomCapture. Its structured receipt says
operationExecuted=false, cameraStarted=false, captureSessionCreated=false and
automaticRetryAllowed=false. Only the original visible NativeApp can supply
the typed presentation and start the native capture.

Discovery reads only descriptors actually installed by the original global
catalog. There is no fallback descriptor list. The local consumer binding uses
the existing camera capability. Active RoomPlan discovery requires an installed
Host, actual supported platform and hardware, and a camera usage description;
it remains unavailable to headless Expo, NativeScript and free-code consumers.
Passive capabilities remain bound to those original transports under their
existing Apple API/free-code permissions. The original tool identifier stays
apple_visionkit.

The original PRO03 owner must compose the real RoomPlan descriptor and central
capability/registration membership with its existing App graph before positive
App integration tests can pass. Tests explicitly require this production
membership and do not inject a substitute catalog. The native Swift SDK API
and its physical host requirements are documented by the native RoomPlan leaf.

## Shared request admission and Composer behavior

The Host and tool use one admission helper. It validates the trusted native
wire budget before parsing, rejects duplicate JSON keys through the original
canonical JSON decoder, verifies operationID against any supplied operation,
and invokes the original immutable RoomPlan request decoder. Input resources,
output paths, presenters, grants and caller budgets are rejected.

The one tool admits both original VisionKit and RoomPlan requests. Its initial
envelope bound is the larger native budget plus the original envelope allowance.
After selecting the operation it reapplies the original VisionKit raw-wire
bound before the existing decoder. Native RoomPlan admission retains its own
budget. Responses are decoded as native DTOs and are not subjected to request
wire limits.

The existing Composer retains the original document/live-scanner panels and
adds one room-capture panel. All keys are validated together, then each original
adapter receives only its declared settings. Room preferences cannot become
document parameters, and document preferences cannot become RoomPlan fields.

The model option preserves the supplied request. Native-default selections
remove optional coaching/model/timeout/USD fields. Explicit off remains false.
No-export and JSON-only selections remove an earlier USD mode; an explicitly
incompatible USD selection is rejected before changing the caller's parameters.
Export order and explicit empty exports remain native request values. A timeout
replacement is admitted by the native trusted policy. No Composer action
starts capture.

The room route contains only requestJSON. Strict decoding requires the original
app ID, room screen and exact payload keys, applies native limits and rejects
duplicate keys and passive operations. A shallow isRoomPlanRoute check selects
the proper original View branch; it grants no authority and does not replace
strict controller decoding.

## Capture and original FileService registration

captureRoomPlan accepts the native request, a typed original
HanlinAppleVisionKitPresentation, the actual HanlinHostCallContext and optional
native progress callback. It validates the request, cancellation, original
camera/operation authority, UI capability and files capability when needed.
Every destination is generated by FileService in the actual storage scope.
No destination is decoded from JSON or accepted from the returned receipt.

Each output receives a unique AppleRooms directory and native extension.
The original FileService resolves the scoped path before and after directory
creation. Only an empty directory allocated by this invocation may be removed
during cleanup. Committed files and unknown effects are never deleted by that
cleanup. The original native RoomPlan/ResourceOutput implementation performs
the encoding and exclusive joined publication; this Host does not add a writer
or a capture registry.

When native capture returns, native export receipts are already authoritative
about which exports committed. Host registration does not throw away that
returned effect. Each committed receipt must match its previously issued
destination, exact format, encoding/commit flags, canonical positive byte count
and SHA-256 fingerprint. The original FileService opens and validates a real
read snapshot before a NativeUIFileReference is produced. A duplicate format
does not register the same destination twice.

Capture completion, native geometry processing, export commit and Host file
registration stay separate. A registration error retains the committed native
fact and has no usable file reference. Missing or noncommitted exports are not
promoted to success. A completed capture is never described as proof that all
exports were saved.

Original context and cancellation are checked around asynchronous registration.
If the presentation is revoked after native commit, the result hides room
geometry and all file locators, retains first native termination, timestamps,
native callback/cleanup observations and export commit acknowledgments, and
disallows automatic retry. Later UI context failure uses the same Host redaction
method; it cannot replace an earlier native context error or resurrect data.

## Tests and actual validation state

All new App tests are authored against the original production types. They are
not a replacement service or a local App graph. Native DTO fixtures explicitly
model already-returned receipts; file-boundary tests create real scoped files
through the original FileService and validate the resulting read snapshots.
They do not claim actual camera capture or genuine USDZ export.

| Suite | iOS methods / expanded cases | Coverage | State |
| --- | ---: | --- | --- |
| HanlinAppleRoomPlanHostTests | 14 / 30 | Shared admission, original Apple/UI policy and all-capability semantics, headless rejection, passive facts, consumer binding, real scoped registration, malformed/duplicate receipts, post-commit revocation and first-error preservation | AUTHORED_NOT_RUN |
| HanlinAppleRoomPlanToolIntegrationTests | 12 / 32 | Original route, no implicit capture, invalid transport, wire policy, schema, exact Composer defaults/overrides/isolation, strict route identity and passive cards | AUTHORED_NOT_RUN |

One existing VisionKit schema assertion includes the added original RoomPlan
operation IDs. All its other source bytes, existing assertions and original
document/live-scanner tests remain intact. Original VisionKit, native RoomPlan,
FileService, ResourceOutput, SDK and full App cohorts are not rerun here.

Portable Swift grammar checks passed on the eight affected Swift files. This
is syntax evidence only: it does not establish Apple typechecking, full App
build, simulator execution, rendering, physical LiDAR capture, privacy-prompt
behavior, background/multiwindow behavior, export correctness or TestFlight
acceptance. Those gates remain explicit and owned by their original workers.

The original Apple localization catalog receives 24 Tool and 123 UI additive
EN/HE entries, bringing it to 1,315 keys. The UI commit-status wording distinguishes
a native committed receipt from successful Host registration.
The previous 1,168 entries and both explicit symbol exclusions are preserved
by a complete inverse. All 147 new Tool/UI keys have source-reference coverage. The frozen 1,315-key
resource passed original Xcode string-catalog compilation and full EN/HE native
readback on 4 December 2026 at 22:47:13 UTC. Original symbol generation and one
standalone generated-Swift typecheck also passed. No App/SwiftPM graph or tests
were run by this resource qualification.

## Ownership and evidence

Root's original allocation is roomplan-host/ALLOCATION-01.json, SHA-256
4230903e88736c8e7f61912d27ed2fcf6405f0f1943ad913590cb4c350125e3f.
The original test addendum is ALLOCATION-ADDENDUM-02.json, SHA-256
18adcde585b0a97e1d505823519fe883251d72509a49f956777e71f5e13d5ed6.
Fresh GCP refs, physical source/status, original author releases, Asana,
Heartbeat and both actual Macs were checked. All UNKNOWN roots, foreign
component index deletions and active native phases are preserved.

MAIN-WIRING-03.json records the initial seven Broker and nine Tool hunks and
their complete source inverses. TOOL-LOCALIZATION-04.json binds the first
24 Tool translations and the full original-catalog inverse. The native
RoomPlan five-file lane belongs to Personal; the disjoint RoomPlan UI
five-file lane belongs to Vision; Media performs independent source review.
Root remains the sole writer of this Host scope and the shared locale file.

The canonical evidence directory is
/mnt/development/projects/evidence/hanlin-completion-a88b616f/roomplan-host.
Production review, final source hashes and all further validation receipts must
be bound to the exact frozen source. Original PRO03 retains global registration,
actual App/SDK integration, signing and release. This leaf is not a declaration
that the overall Hanlin AI or MiniApps project is complete.

## Closed source review and resource handoff

The production source was frozen at 76fb2d2f59431d0ffc4776629267142d39103e6c,
tree2ad34fccdce64cb17be0bbbc0769283cb95d18b3. Media's independent production
review5171fc99 and corrected-test reviewe0e04b64 are clear. The initial test
review727fde0e and its two findings remain recorded. Exactly three throwing
file reads were hoisted before unchanged equality assertions, and one test
now preserves the actual original all-capability policy instead of assuming
a sparse capability list revokes files. No production policy was changed.
The source still contains 26 methods/62 authored App cases, not executed.

The final resource is 550,124 bytes, SHA256
f3eb8e60d55c705a884bda788c2ed5da6a9985c5da3a01fb44e6de72729cbb45.
Media's actual native resultad5232ea records three successful compiler phases:
xcstringstool compile, unchanged generate-symbols and standalone Swift typecheck
with real Foundation, Apple Swift6.4, MacOSX27 SDK and arm64-apple-macosx26.0.
The original generated non-SWIFT_PACKAGE conditional branch was used, without
source injection or compiler-guard overrides. This does not qualify the original
package or App graph. Both native readbacks contain exactly1,315 original values;
all147 added keys occur in generated source. Its observed1,124 static declarations
are a separate count, not a claim of1,315 generated declarations.

Root independently verified the16 GCP raw receipts, actual Mac source and20 raw/
product entries, both1,315-value readbacks, all147 generated keys, terminated
processes and free own locks. ROOT-LOCALE-CUSTODY-09.json SHA256
218afa5c9a8ad762ceaa1aab26371e93d3a27944b21b3c7371fc8dae72b4c1c6
binds that audit; no compiler or test was replayed. The native products remain
on their original Mac and no cache/product archive was duplicated.

The coherent consumers are native final7ee4a40667413323464fc1b29614ca990aea1740
and UI final67971948316a51f984c92ca10a3ac09d14dfe372. Root's independent native
custody verified117 raw files,245 current source files plus the preserved c32
manifest, and90 actual retained Mac products. Source-specific macOS80/iOS6
results remain separate from this Host and the UI's88 authored App cases.
ROOT-INTEGRATION-REVIEW-08.json records source/route/locale agreement.

The final handoff commit changes this document only from76fb. All eight Swift
files and the qualified locale resource remain byte-identical. Original PRO03
receives the exact ten-path scope for its global catalog, source membership,
coherent App acceptance and authorized release flow. No completed App,
physical capture or TestFlight result is implied by this handoff.
