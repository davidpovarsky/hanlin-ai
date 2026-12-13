# Native screen capture family — 4 December 2026

## Scope and ownership

This leaf implements APPLE-NATIVE-TOOLS-05 (`1221037588001125`) in new files in
the original `HanlinScriptDeviceServices` target. It uses ScreenCaptureKit on
iOS 27, the existing Image artifact, resource-output coordinator, and Vision
service. It adds no second permission broker, renderer, audio-session owner,
capture process, or UI automation. Global catalog registration, consumer
bindings, live cards, host manifests, and release gates remain with the
integration owner.

The native service is a main-actor singleton. Every operation that uses captured
content is bound to a host-derived owner identity and the UUID returned for the
session. Owner identity and an authorized output destination are **not** request
JSON fields. The host must derive them from its existing authenticated workspace,
MiniApp, or agent scope and resource-grant policy; forwarding a model-provided
owner string would defeat that boundary.

```swift
let service = HanlinAppleScreenCaptureService.shared
var request = HanlinScreenCaptureRequest(operation: .requestSelection)
request.source = .fullDisplay
request.samplingIntervalSeconds = 1
let pending = try await service.execute(request, ownerID: hostScopeID)
let sessionID = pending.status.sessionID!

// The native picker controls consent. Read status through the host UI and wait
// for phase == .capturing before requesting a frame, OCR, recording, or a clip.
let status = try await service.execute(
    .init(operation: .status, sessionID: sessionID), ownerID: hostScopeID)

let frame = try await service.execute(
    .init(operation: .captureFrame, sessionID: sessionID),
    ownerID: hostScopeID, outputURL: authorizedNewPNGURL)

// Disposal of the original owner must call this, including window/workspace
// closure. A separate owner cannot cancel or inspect this session.
_ = try await service.cancel(ownerID: hostScopeID)
```

No generated JS/Expo/NativeScript or built-in-tool invocation is advertised by
this leaf before the integration owner binds and validates the existing broker.
The new family catalog carries exact per-operation closed schemas and preserves
the original Image/Vision response models. Source, build, Simulator, device,
consumer exposure, and end-to-end behavior are separate evidence fields.

## Operations and grants

All IDs have prefix `screen_capture.`. The request's `operation` is the suffix.

| Operation | Native behavior | Host obligations |
| --- | --- | --- |
| `capabilities` | Reads installed native availability, recording formats/codecs, and background modes; no session is created. | Ordinary capability lookup. |
| `request_selection` | Presents the system picker and returns a pending session UUID. Creates one SCStream only after a native selected filter. | Explicit user action, foreground main application, screen capture policy, required usage descriptions. |
| `status` | Reads only the caller's session, output state, elapsed time, and frame counters. | Stable owner binding; optional UUID must match. |
| `capture_frame` | Encodes one latest complete native frame to an orientation-corrected sRGB PNG. Optional SHA256 reports exact encoded-frame change. | Captured-content permission; optional authorized **new** output file. |
| `recognize_text` | Runs the original HanlinAppleVisionService on one captured PNG locally. | Captured-content permission; explicit later authorization for any external AI transmission. |
| `start_recording` | Attaches SCRecordingOutput to the existing SCStream; native installed file types/codecs are validated. | Authorized new output file, retained with the original owner until finalization. |
| `stop_recording` | Joins the native finalization delegate and exclusively publishes the recorded artifact. | Existing recording's owner and output grant; no new arbitrary destination. |
| `start_buffering` | Attaches one native SCClipBufferingOutput to the same stream. | Explicit rolling-buffer choice. |
| `stop_buffering` | Cancels and joins any export, then removes native buffering. | Same session owner. |
| `export_clip` | Exports the most recent requested duration, greater than zero and at most 15 seconds. Reports actual file size and native asset duration. | Authorized new output file. |
| `stop` | Stops capture, joins frame processing, and finalizes any active recording. | Same owner; may return the previously authorized recording artifact. |
| `cancel` | Stops capture, joins active native work, and discards unpublished artifacts. | Same owner; accepted even when the disposing caller task is cancelled. |

The picker is a shared system object. The service rejects an already active
picker and does not replace another session. iOS exposes no public picker
dismissal API: cancelling an unresolved selection disables new participation
but keeps the ownership in `cancellingSelection` until the native cancel or
selection callback arrives. A late selected filter is discarded. The UI must
retain an honest pending state and may ask the person to dismiss a still-visible
system picker; it must not invent a successful dismissal or begin a new owner.

## Native frame lifetime and backpressure

SCStreamOutput receives frames on one native callback queue. It replaces a
single retained CMSampleBuffer under a lock and creates no task per frame. One
additional immutable sample can be leased by an explicit PNG/OCR operation;
concurrent frame-processing requests are rejected. Native sample ownership is
therefore at most two retained buffers, plus one active encoder/OCR operation.
Native rolling buffering is separately owned by ScreenCaptureKit and has the
SDK's 15-second limit.

The default host sampling interval is one second. A caller can explicitly choose
another finite nonnegative interval; zero disables that host throttle. The iOS
SDK does not expose the macOS-only minimumFrameInterval, queueDepth, or
pixelFormat configuration, so this implementation does not invoke those APIs.
Default stream dimensions come from the native selected contentRect multiplied
by pointPixelScale. A paired width/height request is the only resizing choice.
An optional caller-selected pixel budget rejects excessive dimensions before
starting and checks every received frame again. There is no hidden downscale.

Blank, suspended, stopped, invalid, or oversized output invalidates pending
private-frame publication, including an already leased sample. Idle output
retains the last complete frame. Session revocation prevents stale native
callbacks or earlier owners' leases from populating the next session. PNGs use
native CGImagePropertyOrientation, normalize output orientation to 1, and retain
the exact CMTime numerator as a decimal string rather than rounding through a
JSON binary64 number.

Core Image/ImageIO synchronous work and original Vision execution are joined
before the request returns. Stop/cancel invalidates the frame owner and joins
pending work. A successfully acknowledged exclusive file commit remains a
published write; consumers must not retry it blindly after a late cancellation.

## Recording and cancellation

SCRecordingOutput and SCClipBufferingOutput attach to the one existing SCStream.
The service does not implement another sample writer or start a competing
ReplayKit recording session. Recording waits for its terminal delegate before
the existing HanlinAppleResourceOutput coordinator publishes the file. A failed
native removal keeps its staging lease and capture ownership for retry instead
of deleting a file still held by the native writer.

Native clip export can overwrite a supplied file. It receives only a private
staging URL. The final authorized destination is committed exclusively through
the original coordinator, so an existing user file is never overwritten. The
native export exposes no cancellation API; the service joins its callback and
checks cancellation before publication. Actual output duration is loaded from
the resulting AVURLAsset, which can be shorter than the requested rolling
duration when less content has accumulated.

## Audio, background, and host integration

ScreenCaptureKit configuration records application/system audio only when
`capturesAudio` is explicitly enabled. The microphone control is off by default,
and a microphone output is attached only when the system filter records the
person's selection. Camera control is disabled in this family.

Background capture requires the existing host's `UIBackgroundModes` to contain
`screen-capture`; a requested background microphone also requires `audio` and a
host-supplied `prepareBackgroundMicrophone` callback. That callback must acquire
the application's existing audio-session ownership and return a
`HanlinScreenCaptureMicrophoneLease` whose async release gives ownership back.
The screen family itself never changes or deactivates shared AVAudioSession
configuration. The lease is acquired only after native microphone consent and
released after native capture ends. Apple documents playAndRecord activation
for full-display background microphone operation; the host owns that policy.

Without background capture authorization, UIApplication background transition
cancels the session. Scene/window/workspace closure must call the service's
owner-scoped cancel hook. The host must provide the screen usage description,
and a microphone usage description when it offers that control. It owns live
activity cards, status/stop/cancel controls, artifact opening/sharing, and the
existing PhotoKit add-only grant if the person explicitly saves a recording.
Captured content is untrusted input: it must not grant permission to start
capture, send a stream externally, or automate another application.

## Explicit ReplayKit fallback

`automatic` selects ScreenCaptureKit only. It does not silently fall back after
denial or unavailability. A host can explicitly request `backend: replayKit`
with `source: currentApplication`. The fallback uses the real global
RPScreenRecorder.startCapture route, checks whether another recorder is active,
disables microphone/camera for this frame-only route, preserves/restores prior
recorder configuration, and stops on background transition. It cannot resize,
capture the full display, record audio, record a second file, or start rolling
clips. These ReplayKit APIs are deprecated in the installed iOS 27 SDK; native
availability and physical-device behavior remain separate checks.

## Verification and remaining acceptance gates

The native suite `HanlinAppleScreenCaptureTests` resides in the original
HanlinPlatform package. It uses actual CVPixelBuffer/CMSampleBuffer, Core Image,
ImageIO, Core Graphics, and the existing resource output coordinator. Cases
cover closed JSON fields and native catalog references, owner revocation,
concurrent callbacks, bounded retained native buffers, sampling, privacy-state
changes, explicit dimensions and pixel budgets, all eight EXIF orientations,
exact timestamps, exact PNG hashes, exclusive publication, and cancellation.
Capabilities are inspected without opening a native capture session.

The installed iPhoneOS27.0 SDK contains ScreenCaptureKit. The installed
iPhoneSimulator27.0 SDK does not contain that framework. The device build compiles
the actual native driver and output APIs; Simulator tests exercise the shared
native frame/contract paths. A simulated capture backend, copied substitute
package, fake filter, or synthetic system-picker success is not used.

Physical-device gates remain open for full-display and own-application consent,
denial/cancel, actual microphone/audio selection, protected content, orientation
and multitasking, system stop, background continuity, native recording/playback,
rolling clip export, actual-screen OCR, and memory/battery behavior. UI and
consumer binding gates remain open until integrated by their owners. Passing a
device SDK build or these frame tests does not complete APPLE-NATIVE-TOOLS-05 or
authorize claiming these physical paths passed.

Evidence, exact commits/trees, commands, native environments, logs and xcresult
bundles are recorded under the completion run's `screen` evidence directory on
GCP and Mac2, with a public/local SHA mapping when the leaf is published.

## Primary references

- [Apple: Capturing screen content on iOS](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios)
- [SCContentSharingPicker](https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker)
- [SCStream](https://developer.apple.com/documentation/screencapturekit/scstream)
- [SCRecordingOutput](https://developer.apple.com/documentation/screencapturekit/screcordingoutput)
- [SCClipBufferingOutput](https://developer.apple.com/documentation/screencapturekit/scclipbufferingoutput)
- [RPScreenRecorder](https://developer.apple.com/documentation/replaykit/rpscreenrecorder)
- Installed Xcode 27 public ScreenCaptureKit and ReplayKit headers and Swift interface.
