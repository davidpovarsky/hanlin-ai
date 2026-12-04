# Room capture in the original VisionKit NativeApp

## User-visible behavior

This consumer adds room capture to the existing VisionKit NativeApp and its
original session. Opening the room screen reads passive native capabilities.
It does not start a camera session, request camera authorization or write an
export. The user can explicitly request camera permission through the existing
Host action, then open the native capture view. The original VisionKit
presentation supplies the native Start, Stop and Cancel controls over the
single original RoomCaptureView. No second camera, AR session, room builder,
renderer, scene registry or permission grant is introduced.

The original document/data-scanner entry still uses its existing bound View.
A room route is selected only by the existing app ID plus the root-owned
roomCapture screen. The new controller then requires the original strict
roomPlanRequest decoder, including its native request policy and duplicate-key
checks. A malformed room route reaches an error, rather than silently opening
a different scanner. A local Room capture link opens a passive overview under
the same original context/session. That trusted Swift navigation flag is never
read from route JSON and supplies no additional authority.

The overview offers omitted/enabled/disabled coaching and native-model options,
omitted/empty/explicit export selections, mesh/parametric/native-default USDZ
representation, and an optional capture duration. The original typed native
validator admits every edited request. Invalid duration text disables capture
instead of running the previous valid request. Explicit removal of USDZ clears
only its now-inapplicable USD mode. Other options remain unchanged. No output
file is requested merely by opening the screen or leaving the export option
unspecified.

A request arriving from the Tool/Composer is sealed. Omitted fields, explicit
false, an explicit empty export list, format order, USD mode and fractional
timeout are preserved exactly. Generic overview controls cannot overwrite
these choices. The existing root-owned Tool/Composer remains responsible for
its own configuration and immutable send snapshot; this leaf does not replace it.

## Source and responsibility

The branch is hanlin/completion-roomplan-ui-a88b616f, based on
804d1bdabeaeab94f4f59ba4363949277cd487d1. Exactly five files are allocated:

| File | Responsibility |
|---|---|
| AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleVisionKitView.swift | Additive room-route branch and passive overview navigation |
| AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleRoomPlanController.swift | Bind the current original session to the native Host, options, progress and receipts |
| AI_HLY/NativeAppPlatform/BuiltinApps/AppleVisionKit/HanlinAppleRoomPlanView.swift | Actual SwiftUI presentation, native facts, controls and original file preview |
| AI_HLYTests/HanlinAppleRoomPlanNativeAppTests.swift | New original App boundary tests |
| docs/apple-native/ROOM_CAPTURE_NATIVE_APP.md | Source contract and acceptance limits |

The existing View preimage is blob
0bfe2c31731dc6daaa923855ab9d5870930d580a,
SHA2567c50a93999f83c0e3f2fb137c9302526d50d1c94ac7c59162c622596297de699.
Its three additive hunks are independently invertible to the complete original
file. All other original VisionKit UI/controller/native-presentation, native
service/contracts, FileService, module/registration, catalog, Tool/Host and
existing test files remain unchanged.

Original UI source621d7aa and qualified handoffa6eac7d8 were affirmatively
released by their owner and intaken earlier. Fresh ownership at22:17–22:19UTC
covered the union of the root's1,419 and this lane's973 prior physical
inventories, current registrations and new roots:1,491 roots,1,839 refs and
1,322 heads. Existing View preimage and absence of the four new paths were
rechecked. Both actual Macs had no scoped writer/process.136 unresolved roots
and the foreign empty OpenUI index remain protected. Unrelated Lorvex/FINAL01
native jobs were observed and untouched. Root explicitly authorized this
isolated exact scope; absence of activity was not treated as an ownership release.

Evidence is under
/mnt/development/projects/evidence/hanlin-completion-a88b616f/roomplan-ui.
ALLOCATION-08.json SHA8fe78762 and proposal/prewrite receipts retain the
complete scope/provenance. The first redundant full-ref census timeout and
subsequent bounded seven-head reconciliation remain recorded. No source was
edited by the failed read.

## Exact original dependencies

The native RoomPlan leaf is owned and delivered separately by Personal:
c32ef4abf33c7ca64d20cd9cc8dd4939c9a87a28, followed by the qualified iOS
annotation successor36ad and final doc handoff
7ee4a40667413323464fc1b29614ca990aea1740. Its public request, result,
capabilities, original VisionKit presentation and capture APIs are unchanged
by that annotation correction. Its reported macOS25 methods80 executions and
iOS3 methods6 executions are source-specific native evidence; this UI leaf
does not rerun or convert them into App/device acceptance.

Root owns HanlinSystemServicesBroker+RoomPlan.swift and the root-owned route
extension. The route API is roomPlanRoute(request:), roomPlanRequest(from:)
and isRoomPlanRoute(_:); the reviewed route source hash is
9a2727a70f4e8717a608a027d493b479fd2ae063058ef689d35aa6ac91731bc5.
The Host supplies roomPlanCapabilities(context:) and
captureRoomPlan(_:presentation:context:progress:). Its typed
HanlinAppleRoomPlanHostResult separates the native result from Host output
registration and includes the original redactingForContextFailure projection.
These are dependencies for coherent integration, not additional files in this branch.

The existing HanlinAppleVisionKitNativeAnchor attaches to the real current
View hierarchy. HanlinAppleVisionKitNativePresentation owns the one UIKit
presentation, calls the original native controls and joins dismissal. This
consumer does not look up a global window, construct another RoomCaptureSession,
replace the native model view or copy the native export encoder.

## Ownership and lifecycle

The controller verifies the original NativeAppSession, app ID, host app ID,
host session ID and canPresentUI. These values come from the existing context,
not from the serialized request. Entry, refresh, permission action and capture
remain distinct. A capture is admitted only while the original view is current,
visible, foreground-active, idle, and actual native capability/authorization
facts allow it.

One immutable request is captured when the user presses Open. One original
session-tracked task owns the native presentation until its cleanup joins.
Option edits and a second invocation are rejected while that task is working.
Native Start/Stop use the existing presentation's current-user-action callback;
foreground-inactive permission/system sheets preserve an already admitted
invocation but cannot authorize another start.

Hidden/background/closed context revokes the current generation, cancels the
owned task/presentation and withholds data. Returning to the foreground does
not make that old generation current again. Late progress is ignored. The
original Host/native return is retained, including effects that were already
committed, and is projected through the Host's original redaction helper.
A late cancellation check never throws away a returned committed receipt.

After the tracked operation joins, the current View's isWorking-false callback
may consume one pending passive refresh. Scene restoration uses that same
synchronous path. The cancelled task never performs the Host read. Automatic
refresh failure leaves availability unknown and preserves the operation error;
only an explicit refresh or new operation clears that error. No automatic
capture/export retry is scheduled.

The new View retains its controller when the same native modal covers and
reveals it. A new original session ID resets that view identity. Reappearance
does not silently replace the in-flight owner or discard its returned result.
The original document/data View is not refactored by this change.

## Results, export receipts and preview

Progress displays only received native phases, timestamps and export formats.
There is no synthetic completion percentage or inferred capture success.
The UI presents the native first termination separately from processing,
cleanup, cancellation, projection and export observations.

Room identifiers, surface/object counts, native dimensions, confidence,
section centres and coordinate metadata come directly from the native DTO.
Missing geometry is distinct from an observed empty room. The original
RoomCaptureView provides the native model visualization. This consumer does
not infer floor area, interpolate geometry, change coordinate spaces or
promise accuracy beyond the native result.

Native export state and Host file registration are separate facts.
HostOutput.committed preserves the native commit even when registration fails.
A nil file reference or registrationError therefore does not turn a native
saved-file receipt into failure or into an openable file. The UI retains the
recorded byte count/hash/errors/effects and displays a preview only for an
actual committed original Host file reference in a non-withheld result.
The shared locale correction explicitly says that the native receipt records
a saved file; it does not claim that the file was registered.

Preview uses the original HanlinFileService.openReadSnapshot and
requireReadSnapshotCurrent APIs, with the exact received byte count and
SHA256. The reference must belong to the current retained committed receipt,
match the original storage scope/owner/agent workspace, and be in documents.
The same receipt generation and authority are checked again after the
asynchronous read. An unrelated or altered reference is rejected before
resolution. The original QuickLook preview consumes that verified URL.
A preview request is cancelled and its local URL cleared when the presentation
retires, backgrounds, closes or starts a new capture. There is no arbitrary
file-URL navigation or file grant from model text.

A redacted result never regains room data or file locators just because
availability becomes true again. The original first native/context errors,
export states, native cleanup observations and automaticRetryAllowed=false
remain separate and intact.

## Localization and accessibility

The proposed123 English/Hebrew pairs use only roomPlanNative.*. Root is the
sole writer of AppleNativeLocalizable.xcstrings; this branch does not edit it.
LOCALIZATION-PROPOSAL-11.json SHA7dc61db4 retains the original table, with the
root-reviewed committedFileWithheld wording corrected separately in the
successor proposal receipt. Tool keys remain roomPlanTool.*.

The screen uses the existing native Form, Picker, Button, DisclosureGroup,
LabeledContent, dynamic text and QuickLook paths, with explicit accessibility
identifiers for permission, capture, cancellation, timeout and previews.
Actual VoiceOver, RTL, large Dynamic Type, modal/reappearance and device
interaction acceptance require the original coherent App/UI gate. Source
use of SwiftUI does not establish those outcomes.

## Authored verification and limitations

The new suite has **31 methods /88 expanded cases, AUTHORED_NOT_RUN**.
It uses the original App controller/session/context and original native DTOs
with typed injected Host operations. Suspended operations are deterministic
late-return fixtures with bounded five-second entry waits, cancellation
checks, explicit release and session cleanup. No camera/session/export/TCC
operation runs in these fixtures.

The cases cover passive routed/overview entry; genuine original session
admission; nil/false/empty/ordered immutable requests; editable options;
invalid-duration rejection; native availability and lifecycle gates;
separate permission and capture; one invocation; actual progress only;
inactive sheets; cancellation/background/hidden/closed late receipts;
before/after-join passive restoration; first errors and all native first
terminations; missing/empty geometry; file scope/fingerprint/receipt ownership;
mismatched operations; preserved committed native exports with unavailable
Host registration; and permanent redaction after restoration.

The valid-file test exercises only the pure receipt/scope boundary and
explicitly does not claim that its DTO fixture path exists. Actual FileService
resolution, QuickLook, native capture controls, physical LiDAR scan, export,
permission UI and all App tests remain NOT_RUN in this lane. The original
existing VisionKit tests and accepted native suites are byte-preserved and
not replayed.

Portable Swift6.4.3 grammar and whole-source inverse/tree checks are recorded
with exact hashes. Grammar is not Apple SDK/App typecheck. Root and an
independent peer review the frozen source. Original PRO03/FINAL owners retain
source membership, global catalog/metadata registration, App/SDK graph,
coherent native queue, physical acceptance and TestFlight release.

## Final source handoff

The reviewed source is a3a3f170c66a237ecde018de47d024103f8c2575,
tree98e58d7f5091af55e2b6af75f01aef349b72efa7. Independent Personal review
PERSONAL-PEER-A3A3-15.json (SHA256
6edff905baa75d32bd1ae95abe1fe1f0c6dd66b81e90d2d70603cacb8bf0dc54)
read all five files, all31 authored methods/88 expanded cases, and the exact
original Host76fb/native7ee dependencies. It closed SOURCE_REVIEW_CLEAR with
no concrete finding. The reviewer verified all source hashes, the complete
three-hunk original View inverse, unchanged files outside this scope, and the
unchanged original VisionKit tests. Its initial method-ledger parser diagnostic
is retained separately; that was a reviewer receipt correction, not a source
or test change.

This handoff successor changes this document only. The four Swift files remain
byte-identical to the reviewed a3a3 source. All31/88 App cases, Apple App
typecheck, real UI/device/capture/preview acceptance remain NOT_RUN; the four
distinct portable Swift grammar checks and independent source review are the
only new acceptance claimed by this UI leaf. Earlier native RoomPlan evidence
belongs to the separately released native7ee leaf and is not replayed or
attributed to these App tests.

Root receives the exact five-file leaf and sole ownership of its integration.
The accepted123-key locale table and explicit committedFileWithheld correction
remain separate source inputs for the root-owned shared catalog. There is no
leaf publication, shared manifest edit, App/native job or active simulator/cache
reservation from this lane at release. Full source and preservation evidence,
including the original failures and current UNKNOWN workspaces, remains under
roomplan-ui in the completion evidence root.
