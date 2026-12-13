# Original Screen Capture Host and native controls

This leaf continues the published native ScreenCaptureKit/ReplayKit service
`7e14e321e441fb8d72ca4744e24befbc328a08b5` / local
`a3f58bef5e24fa2e9a40ecb4d017c68d61751d92`. It does not replace the
original broker, file service, Session owner, renderer, audio owner or native
capture driver. Root owns their shared registration edits.

## Host binding

The original `HanlinSystemServicesBroker.executeApple` dispatches each validated
`screen_capture.*` request to `executeScreenCaptureRequest(_:context:)`.
Its caller identity is the SHA-256 of a versioned, canonically encoded tuple of
the original storage scope, permission subject and app session. Agent scope also
includes the original workspace storage identifier. A transient runtime ID is
not part of ownership, so separate calls within one original Session remain
compatible. A missing agent workspace fails closed. Capabilities are global
read-only inspection and do not create ownership.

The broker retains one `HanlinAppleScreenCaptureHostOutputLease` for a recording
destination. This is an original FileService output grant, not another capture
or audio registry. The grant is reserved before asynchronous file preparation,
uses a unique nonce, and is checked again before the native writer starts.
Stop/Cancel revoke preparation. A stale continuation cannot clear or publish
through a later recording's grant. Native session/stream serialization stays in
`HanlinAppleScreenCaptureService.shared`.

Frames, clips and recording files are placed in original scoped
`AppleOutputs/<UUID>/...` storage. Response paths cannot issue access. The native
receipt must match the issued destination; its byte count and SHA-256 are
verified with the original descriptor-held `HanlinFileService.openReadSnapshot`.
Original `NativeUIFileReference` values preserve their app/package/agent scope.
An original agent workspace handle registers an artifact when it was actually
issued. Missing or revoked indexing authority is reported without deleting a
committed file or repeating native work.

The additive `hostOutputs` schema is supplied by
`screenCaptureHostDescriptor(_:)`. Each output preserves `nativeReceipt`, an
optional original `file`/`artifactReceipt`, registration/naming errors and
`automaticRetryAllowed: false`. Recording fingerprints are additive and optional
for older DTO compatibility. Current native writers hash completed private
staging files through `HanlinAppleMediaService.hashFile`, using its existing
bounded reader off the main actor, before exclusive commit.

If recording publication succeeds and a later stream/clip stop fails, the native
result retains the recording receipt and reports the actual failed stop status.
Once the native stream has acknowledged stop, inactive clip output ownership is
released. A recording still awaiting its terminal delegate remains owned, with
an explicit retry Stop/Cancel status.

## Native UI and lifecycle

New native module: `HanlinAppleScreenCaptureNativeAppModule()`.
Compiled provider: `HanlinAppleScreenCaptureMiniAppProvider()`.
Canonical app ID: `hanlin.apple.screen-capture`.

Root-owned existing registration points are:

- `AI_HLY/NativeAppPlatform/BuiltinApps/BuiltinAppsIndex.swift`:
  append the module to `modules()`.
- `AI_HLY/NativeAppPlatform/BuiltinApps/BuiltinCanonicalRegistrations.swift`:
  register the compiled provider and include the canonical app ID in the native
  builtin predicate.

The view uses the existing `NativeAppSession`, its task tracking and its
`SwiftMiniAppHostServicesAdapter` context. Session close and view disposal revoke
only that admitted owner. A 500 ms metadata refresh reads native status only;
it does not capture, encode, recognize or send frames. System consent may make
the scene inactive; only actual backgrounding cancels foreground-only capture.
Background capture still requires the original native driver and bundle modes.

Buttons execute actual broker requests for selection, one frame, local OCR,
recording start/finalize, rolling buffer start/stop/export and Stop/Cancel.
Stop joins and saves recording output; Cancel discards uncommitted recording
output. Neither button is a serialized unsupported `runAssistantTool` action.
Preview and share resolve the current controller's actual output through the
original FileService and original immutable context. They reuse Quick Look and
the existing `ActivityViewController`.

Selection choices are visible and explicit: current app/full display, native
backend, application audio, microphone picker choice, background capture,
sampling, optional pixel budget and paired dimensions. Codec/type choices are
the actual native capability values. ReplayKit incompatibilities are rejected;
they never silently remove the person's audio/background/resize choices.
Composer configuration likewise overrides only fields explicitly supplied by
the user and applicable to the selected operation, including explicit `false`.

## Agent continuation and trusted presentation

The original `.forAgent()` remains `canPresentUI == false`. A selection from the
builtin tool returns `requiresInteractiveSession`, `operationExecuted: false`
and an original `.openAppRoute` action. Opening that route configures a separate
native application's original session. It does not claim ownership of the
agent's capture, workspace or existing session.

Routes accept only a validated new selection/capability request. They reject
extra payload keys and existing session operations. They contain no host
context, owner identity, output URL, workspace grant or audio lease.

`HanlinAppleScreenCapturePresentation` is a nonserializable injection seam for
an original host presenter. It accepts only an already interactive context,
captures the original owner and revalidates it for each operation and file
access. It never changes `canPresentUI`, copies a headless agent context into an
interactive one or recreates authority from wire identifiers. An original
agent-owned interactive presenter is not registered by this leaf; until such
a real original owner supplies the seam, agent picker requests stay denied.

Captured text remains untrusted displayed data. No screen contents trigger
navigation, tools, clicks, native automation or model transmission. Files reach
sharing only through the person's explicit button and current original scope.

## Integration seam owned by root

The actor adds these stored properties and calls the family helpers:

```swift
var screenCaptureRecordingLease: HanlinAppleScreenCaptureHostOutputLease?
var prepareScreenCaptureBackgroundMicrophone:
    (@MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease)?
```

The microphone closure must acquire the application's existing audio-owner
lease. This leaf does not request microphone permission or change/deactivate
`AVAudioSession`. A requested background microphone without that original lease
is rejected before capture. Existing usage descriptions/background modes and
their release approval are root-owned metadata.

The builtin tool integration uses `screenCaptureToolDescription`,
`screenCaptureComposer`, `applyScreenCaptureComposer`, `screenCaptureRequest`,
`screenCaptureSessionRequired`, `screenCaptureResultBlocks` and
`hasCommittedScreenCaptureFile`. Root integrates the original registry and
capability catalog; this leaf does not modify those shared files.

## Verification and remaining gates

The accepted native baseline has 13 methods / 49 executed cases passing on
iOS 27 Simulator, plus an actual iPhoneOS 27 compilation containing public
ScreenCaptureKit symbols. These unchanged cases are reused.

This leaf adds two focused native methods: a real AVAssetWriter finalized movie
whose SHA-256/count/duration are verified through the actual recording helper,
including cancellation and no premature publication; and legacy receipt plus
closed schema compatibility. Device SDK compilation covers the real SCK branch.
Exact candidate SHA, environment, counts, failures and result bundle paths are
recorded beside the source in the Screen Host evidence directory.

Seven original App boundary methods cover immutable owner/session separation,
headless rejection without capture, route authority rejection, explicit composer
choices, failed native recording preparation cleanup, original presenter
revocation, and capability inspection through Swift/Expo/NativeScript adapters.
Their execution requires the coherent original App target with root's shared
bindings. FINAL04 retains the sole all-target producer; no competing full App
build is launched. Swift syntax parsing alone is not reported as App compilation
or test execution.

Physical gates remain explicit: native full-display/own-app picker consent and
cancel; protected/blank content; system stop and late callbacks; real capture,
recording and rolling clips; native microphone/audio/background interruptions;
multitasking, sustained memory/energy and original UI rendering. No physical
device capture or picker verification is claimed from a Simulator or SDK build.
