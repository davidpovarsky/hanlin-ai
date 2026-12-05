# Original RoomPlan capture

## Source and ownership

This additive five-file leaf implements the Apple04 RoomPlan requirement from Asana task
[1221037366220771](https://app.asana.com/0/0/1221037366220771).
It extends the existing HanlinAppleVisionService. It does not create a camera service,
ARSession registry, geometry reconstruction engine, file service or permission store.

The isolated branch is hanlin/completion-roomplan-a88b616f, based on
a64f4da4231d44ab13ff73df9f02465e3de05740. Its scope is exactly:

- HanlinAppleRoomPlanContracts.swift
- HanlinAppleVisionService+RoomPlan.swift
- HanlinAppleCapabilityCatalog+RoomPlan.swift
- HanlinAppleRoomPlanTests.swift
- this document

Original Vision/VisionKit services, their presentation contract, ResourceAccess/output,
HomeKit/Widget implementation, Host/Tool, global catalog/metadata/registrations, Package graph,
localizations and application plist remain unchanged. PRO03 retains its six global composition
files. All retained owners and UNKNOWN worktrees remain protected.

The allocation is recorded in roomplan-discovery/ALLOCATION-05.json SHA256
64c2142ea2959d902380dd659a4ce73cf10f278cb04646a728e975744fbfa164, with fresh
PREWRITE-DELTA-04.json SHA256
6b00f8004d7083f18ba2f35244021fbef8e90e0811d718cd872ee98a8783c034:
1,823 refs, 1,101 physical roots, 47 retained UNKNOWN roots, no conflicting RoomPlan file,
engine or process. Both connected Mac observations and explicit peer scope statements are
in the preceding proposal. The common Git configuration was byte-preserved.

## Actual installed API and semantic sources

The installed iPhoneOS27.0 SDK RoomPlan arm64e Swift interface is 30,541 bytes, SHA256
5db7ddd326b6067448650291165c45085bfdb0b33bfe99eee0b42c50d0fb1c79.
It declares the real RoomCaptureView, RoomCaptureSession, their delegates, CapturedRoomData,
Codable/Sendable CapturedRoom, RoomBuilder and native USD export options. This source uses
the original view's built-in processing, not a second RoomBuilder pass over the same capture.

Primary Apple references:

- [RoomPlan overview](https://developer.apple.com/documentation/roomplan)
- [RoomCaptureView](https://developer.apple.com/documentation/roomplan/roomcaptureview)
- [RoomCaptureViewDelegate](https://developer.apple.com/documentation/roomplan/roomcaptureviewdelegate)
- [isModelEnabled](https://developer.apple.com/documentation/roomplan/roomcaptureview/ismodelenabled)
- [RoomCaptureSession](https://developer.apple.com/documentation/roomplan/roomcapturesession)
- [CapturedRoom](https://developer.apple.com/documentation/roomplan/capturedroom)

Apple documents that returning true from shouldPresent permits native processing and that
didPresent supplies the actual processed result. isModelEnabled controls the native miniature
room rendering; it is not a replacement model, capture grant or automatic start. The installed
delegate protocols are not MainActor annotated. This implementation therefore transfers only
Sendable values into the call's MainActor and never assumes a callback queue.

## Public surface

The two operation IDs are roomplan.capabilities and roomplan.capture_room. The additive
HanlinAppleCapabilityCatalog.roomPlanOperations property describes this exact native family;
it does not register or bypass original Host membership.

~~~swift
let service = HanlinAppleVisionService()

// Passive facts; no view/session/ARSession construction or permission prompt.
let facts = await service.roomPlanCapabilities()

let request = try HanlinAppleRoomPlanRequest.decode(requestJSON)

// This is called from a genuine explicit visible NativeApp action.
// The original host supplies its existing Swift presentation closures and
// original FileService-authorized new destinations, never model JSON paths.
let result = try await service.captureRoom(
    request,
    presentation: originalPresentation,
    outputURLs: originalNewDestinations,
    budget: trustedRoomPlanBudget,
    progress: originalProgressReceiver
)
~~~

captureRoom is the existing service's MainActor instance method. Its presentation parameter
is the unchanged HanlinAppleVisionKitPresentation. Start, stop and cancel are the unchanged
HanlinAppleVisionKitControls callbacks. This is reuse of an original native presentation
contract, not a second session or scene registry.

The capture implementation is compiled only for the original iOS/iPadOS main application
framework set, excluding Mac Catalyst. The public contract and passive unsupported result
remain available on other original module platforms. This leaf requires iOS17+ native
semantics for floor/story/section data and explicit stop(pauseARSession:). The actual current
project gates use iOS27. Hardware support is always read from RoomCaptureSession.isSupported;
SDK availability alone is never treated as working LiDAR/camera hardware.

## Request and work admission

The immutable request contains only operation, optional isCoachingEnabled, isModelEnabled,
exportFormats, usdMode and timeoutSeconds. Omitted native booleans leave Apple's defaults
unchanged. Omitted exportFormats means no export; an explicit empty list is also valid.
The only output formats are native_json and usdz, each at most once. usdMode is mesh or
parametric and requires a selected usdz export. There is no implicit .model option with
unconfigured custom model assets.

The capability request accepts only operation. Raw JSON rejects unknown operation-specific
keys, nulls and incompatible types. The raw UTF8 limit runs before Data or JSON parsing.
The intrinsic two-format collection check runs before decoding/bridging the typed enum array.
Typed entry checks fields, finite timeouts and format identity before encoding, then checks
actual encoded bytes. No caller can send a budget, URL, grant, session identity, AR object,
native room or presentation closure in JSON.

HanlinAppleRoomPlanBudget is an immutable, non-Codable, configurable Swift work policy.
It bounds wire bytes, native projection element/vertex processing, encoded projection bytes,
native export bytes/aggregate export bytes, capture wait and bounded callback cleanup.
Subtraction-based accounting does not sum untrusted counts into an overflowing integer.
These are host-configurable work-admission limits, not quotas on physical room dimensions,
surface count as a product feature, distance, measured accuracy or camera quality.

Apple owns capture memory and native encoding. This service cannot impose a hard preallocation
limit inside RoomPlan, JSONEncoder or synchronous native USD export. Counts are checked before
the corresponding Hanlin projection loops, encoded size is checked when the native encoder
returns, and USDZ size is checked on the actual staged file before hashing or publication.
No physical capture/storage bound is claimed beyond those actual boundaries.

## Visible capture lifetime

1. Validate the immutable request and exact trusted output shape. Check caller cancellation,
   the original current presentation context, active application, real native hardware support
   and the original VisionKit Camera usage/authorization admission. No broad permission is
   fabricated. An absent NSCameraUsageDescription fails before view construction.
2. Prepare only new original ResourceOutput destinations, then recheck cancellation/current
   context before constructing a real RoomCaptureView.
3. Present through the original host. The native camera does not start automatically.
   Only an explicit Controls.start from an attached visible view, while the application is
   active, invokes that view's captureSession.run. A second start, replay or start after a
   terminal/cancellation event is rejected.
4. The original view supplies AR graphics, coaching and the miniature 3D room. No per-frame
   geometry/event queue is retained. Progress represents actual lifecycle observations:
   waiting for start, native start, explicit stop, native processing, export and finish.
5. Explicit Controls.stop invokes the same session's stop(pauseARSession: true) once.
   The native shouldPresent/didPresent path supplies the actual final CapturedRoom.
   No hand-built CapturedRoom fixture, alternate reconstruction or second camera is used.
6. Native callbacks and caller cancellation record the first terminal cause in the same
   call-local lock-protected value state before crossing actor scheduling boundaries.
   The lock stores no UIKit/AR object or permission. First cause and later observed native
   completion are distinct. Capture/processing flags are factual observations, not success
   inferred from a stop request.
7. Caller cancellation, original session closure, actual backgrounding, native error,
   dismissal or timeout requests stop/pause once. Ordinary inactive system permission UI is
   allowed to finish; only entry/start require active state. The original host still owns
   immediate session revocation and cancellation of its tracked invocation.
8. Finish joins the owned presentation task and observed native end/processing, or records
   cleanupDeadlineExpired at the trusted finite callback boundary. It disables future
   callbacks, releases observers/delegates, and awaits the original dismissal closure.
   A missing native callback is not reported as completed. The dismissal flag means that
   the original closure returned, not a fabricated physical UI acceptance result.

The native end flag can be observed through didEnd or through the documented post-stop
shouldPresent callback. Native start is separately observed through didStartWith. A native
processing callback that has already arrived cannot be overwritten by later cancellation;
context failure still removes its sensitive output. Queued callback payload delivery is
joined before successful room return.

## Room values

The structured result preserves actual UUIDs, categories, confidence, native Float-derived
values, parent identifiers, native story/version integers, completed edges, door isOpen,
native curves, polygon corners, object attributes and sections.

Dimensions are native metres. Matrices preserve native column-major AR world order.
No floor area, distance, object identity or measurement accuracy is inferred. Native
Float values convert exactly into Double; non-finite values are rejected instead of
being fabricated as zero or valid JSON. Curve angles preserve their native value and
unit symbol. Story/version use canonical decimal strings, so JavaScript does not round
native integers through JSON.parse. Dates in the original DTO transport retain fractional
seconds. Service observation timestamps are not represented as camera frame timestamps.

The native_json file is Apple's original CapturedRoom Codable representation. The structured
DTO is a consumer projection of current documented fields. Future unsupported native enum
cases appear honestly as unknown in that projection; the native export remains original.

## Exports and late effects

outputURLs is a trusted Swift dictionary whose keys must exactly equal selected formats.
Every destination must be a distinct new file URL with the correct extension. No URL is
decoded from route/model JSON. The original host is responsible for FileService authorization
and subsequent artifact registration.

Each export uses the original HanlinAppleResourceOutput staging primitive and its existing
exclusive coordinated commit. Existing files are never replaced. Native encode/export runs
in one owned worker, joined before staging cleanup. Cancellation cannot interrupt Apple's
synchronous export halfway through its own implementation; the caller waits for that worker,
records observed completion and then makes no new commit.

The staged file must fit the remaining aggregate and per-file work budget. Its actual bytes
are hashed incrementally. A commit acknowledgment survives later cancellation or context loss.
Earlier successful exports remain committed when a later export fails; later formats remain
not_started. No automatic retry, replay or hidden fallback is allowed.

Each receipt separates nativeEncodingCompleted, commitAttempted, state, actual byte count,
hash, authorized locator and native error code/domain. Error descriptions/userInfo are not
serialized. The result's public redactingForContextFailure removes room geometry and output
locators while preserving the first termination, original times, actual committed facts and
independent callback/cleanup observations. The original Host must apply this same projection
if its scope changes after the SDK returns.

## Original Host, AI and MiniApps follow-on

This leaf is a native SDK surface only. It is NOT_EXPOSED through the current original global
catalog or a generic Tool until the original owners compose it. There is no local descriptor
fallback around requireAppleOperation.

Root's separately allocated original Host/Tool/NativeApp integration must:

- use current original camera and file authority, operation allowlist, Task and immutable
  NativeAppSession/scene identity;
- expose passive facts truthfully, and return an unexecuted visible continuation for capture;
- reuse these exact request/DTO/public APIs, not another parser/capture registry;
- supply a genuine visible presentation and explicit attached-view start/stop controls;
- allocate scoped new FileService outputs, preserve partial commits and redact after revocation;
- use actual native view and supported file preview/share actions, never a fabricated Room URL.

PRO03 retains global descriptors/metadata aliases/registrations, actual Package/App membership,
Camera usage descriptions, graph composition and SDK/release gates. Swift direct calls are the
surface described here. Expo/NativeScript consume the same original generated declarations and
Host apple.invoke boundary only after that original integration. Actual discovery-to-call,
App/NativeApp/physical scan/export and MiniApp parity remain separate pending gates.

## Verified source-specific gates and remaining acceptance

The authored cohort contains **28 methods / 86 expanded cases**. It was completed as
two disjoint native selections, each tied to the actual source below:

| Actual phase | Source | Result and boundary |
|---|---|---|
| Original macOS four-module suite, jobs 1 | c32ef4abf33c7ca64d20cd9cc8dd4939c9a87a28 | **25 methods / 80 cases PASS**, 0 failures/skips, 22:01:21–22:02:36 UTC on 4 December 2026 |
| Original public macOS external-import client | c32ef4ab | **PASS**, typecheck only; no capture invocation |
| Original emitted JSON and generated TypeScript | c32ef4ab | **PASS**: 4 schemas, 13 valid and 13 invalid fixtures, 88 Node JSON checks, 8 negative TS assertions; both installed original Expo and NativeScript strict compilers |
| First generic iOS27 Simulator arm64 build-for-testing, jobs 1 | c32ef4ab | **FAILED 65 / 0 runtime tests**: private NSCoding delegate needed a stable Objective-C runtime name; original log and xcresult retained |
| Affected generic iOS27 Simulator arm64 build-for-testing, jobs 1 | 36ad4cbb7088d65f5ec7d32c2f65524a38f9e625 | **PASS / 0 runtime tests**, 22:15:23–22:16:20 UTC; sole source correction is the iOS delegate annotation |
| Original public iOS external-import client | 36ad4cbb | **PASS**, typecheck only, 22:19:31 UTC |
| Actual built-product test enumeration | 36ad4cbb | **PASS / 0 runtime tests**; exact three original method identifiers discovered without changing the xctestrun |
| Distinct iOS27 Simulator methods, jobs 1 | 36ad4cbb | **3 methods / 6 cases PASS**, 0 failures/skips, 22:22:28–22:22:34 UTC; real RoomPlan enum values and cancellation before native view construction |

The 36ad successor changes only an Objective-C runtime-name annotation inside the iOS
compilation guard. Contracts, catalog, tests and the active macOS source region remain
byte-identical to c32. Its accepted macOS 80 cases, public import and emitted schema/TS
checks were retained with this source proof; they were not replayed or represented as
a fresh macOS run on another commit.

Both profiles contain the complete original four production modules: 244 Git source/resource/
test files plus the unchanged original 747-byte focused Package.swift. Every staged source
hash was checked before and after its actual phase. The public clients use plain external
imports. No replacement service/protocol/native type or production-source exclusion was
introduced. Product hashes and actual arm64 architecture were verified before simulator use.

The schema receipt retains the actual installed compiler provenance: the original Expo
package metadata reports 6.0.2 while its CLI reports 6.0.3; NativeScript reports 5.9.3.
Entry points, resolved compiler files and package metadata hashes were unchanged.
The validator executed actual emitted JSON through Node and the installed strict TypeScript
compilers; this is not a claim of an Expo/NativeScript runtime bridge or App execution.

No camera session, physical room, native USDZ from captured geometry, system permission
prompt, RoomCaptureView interaction, signed App, MiniApp runtime, global discovery, archive
build or TestFlight acceptance executed for this leaf. Tests use explicitly labeled immutable
DTO fixtures for receipt/schema checks and never decode or fabricate a CapturedRoom.
The genuinely remaining gates are separately admitted physical supported-device capture/
native export, visible original NativeApp/Host behavior, original global composition and
App/SDK/MiniApp parity. Old Vision, VisionKit and other accepted cohorts were not rerun.

## Pre-native peer correction

The independent review of frozen source 3891b863 identified a receipt race: native
error domain/code were queued to MainActor separately from the synchronously recorded
terminal cause. Cancellation could close the callback fence first and drop that
already observed error. The successor records the first immutable native error in
the same lock-protected facts before queuing any event. The final receipt reads
those facts; closing the fence does not erase them, and a later native error cannot
replace the first one. Six new pure callback-gate cases cover each native error
callback with and without earlier cancellation, finish/close, and later callbacks.
No native room, camera, view or session is constructed by these cases. The original
source and finding are retained; no native gate ran on source 3891b863.

The same peer review identified the projection catch misclassifying an already
latched foreground/context failure as a projection error when the task itself was
not cancelled. That branch now applies the existing checked-result projection
whenever boundaryFailure is present. Genuine geometry/encoding errors retain the
original projectionError path; late context failure remains separate from first
native termination and committed output facts.

## Native compiler correction and preserved reporting evidence

The first iOS compiler reported that the private RoomCaptureViewDelegate adapter had an
unstable archive name because the original public protocol inherits NSCoding. The qualified
successor adds only:

~~~swift
@objc(HanlinAppleRoomPlanNativeDelegate)
private final class HanlinAppleRoomPlanNativeDelegate: NSObject, ...
~~~

The actual source contains the complete original declaration; this excerpt illustrates the
one annotation. Removing that exact annotation recovers the entire prior service. NSCoding
methods, callbacks, actor transfers, lifecycle, assertions and every other leaf file are
unchanged. Media's independent source peer closed this correction before the affected iOS
compiler phase. The first failed build remains visible rather than being replaced.

A separate start-acknowledgment reporting defect was found in the reused managed-build
profile: the first acknowledgment briefly read the previous finished lease's child PID
86093 before the new wrapper published its lease. The actual new managed lease and process
observations prove wrapper 90335 / xcodebuild 90339. START-ACK-RECONCILIATION-07.json records
this correction while preserving the original started/result receipts. It changes no source,
test, build result or execution count.

## Final custody and handoff

Evidence root:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/roomplan`.

Actual immutable source/phase receipts include:

- PEER-CORRECTION-02.json for the two pre-native receipt fixes; independent full and narrow
  Media reviews remain under media/roomplan-peer.
- NSCODING-CORRECTION-07.json for the exact one-annotation iOS successor.
- native-custody-04/CROSS-RUNTIME-C32EF4AB-04.json for actual emitted JSON/strict TS provenance.
- final-custody-10/native/NATIVE-RESULT-04.json for macOS 25/80.
- final-custody-10/ios/BFT-RESULT-06.json and its failed log/xcresult for c32 iOS 65/0.
- final-custody-10/ios/BFT-RESULT-07.json plus START-ACK-RECONCILIATION-07.json for the
  actual affected 36ad iOS build.
- final-custody-10/ios/PUBLIC-IOS-CLIENT-RESULT-08.json and ENUMERATED-TESTS-08.json.
- final-custody-10/ios/RUNTIME-RESULT-09.json for the distinct 36ad iOS 3/6.
- GCP-FINAL-CUSTODY-10.json, final-custody-10/RAW-MANIFEST-10.json,
  final-custody-10/FINAL-CUSTODY-10.json and final-custody-10/CUSTODY-RELEASE-10.json.

The current source manifest SHA256 is
dcf6494eddfe49d9fa2d3b8024a1da1be3b78a900088250bb400e47f3f7ad2b8.
The preserved c32 manifest SHA256 is
5c5007a7804f2c3e0c7ebe8ff43800febf1e0ff000563444290bc04100cab4e1.
Both complete 244-file Git maps were independently reconciled with their exact commit;
the unchanged focused Package.swift is 747 bytes, SHA256
4054b15ed3072f1b1bc31e60c313659d32432fcaa0f136fe68c89beb5f31deb0.

Final custody rehashed **117 raw artifacts / 1,489,457 bytes** and **90 retained original
product entries / 214,309,664 regular-file bytes** across the closed macOS and iOS profiles.
The original products stay on the connected Mac for original-owner audit; no duplicate build
cache or product archive was copied to GCP. The raw packet includes the original failed and
successful xcresults. No optional cold offload is claimed by this handoff.

Actual source workspace:
`/Users/m1/builds/hanlin-completion-roomplan-c32ef4ab-a88b616f`.
Its historical directory name is not its current source identity: SOURCE_MANIFEST.json now
pins 36ad, while frozen-c32-source preserves the original manifest and sole changed service.

The macOS product root is
`/Users/m1/caches/managed/derived/3d15b10fd4666564d73a9d8a/swift-roomplan/out/Products/Debug`.
The iOS product root is
`/Users/m1/caches/managed/derived/fa2aea072c2a551ec1ee7012/Build/Products`.
REQUIRED-PRODUCTS-10.json records actual paths, source identities, bytes, modes, timestamps,
symlinks and hashes for both groups. Its SHA256 is
5584e069841b7c761c3ccc2c85794352950efedac82d7f95261db8087a9f72d8.

All own native/build/test processes were terminal. Custody independently acquired and
released the original workspace, macOS cache, iOS cache and simulator locks. Simulator
8A49E3DE-96F8-4AD7-B6B7-8CBB532D232E was preserved Booted, with no future reservation.
The shared original package depot and every foreign job/device were untouched.
