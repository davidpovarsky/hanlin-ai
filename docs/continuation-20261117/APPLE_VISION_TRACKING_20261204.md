# Original Vision object tracking — source candidate, 4 December 2026

Owner: `/root/apple_vision`, HANLIN-COMPLETION-PRO. Qualified successor branch
`hanlin/completion-vision-tracking-wire-a88b616f`, from immutable bounded tracking
`030fd9b5bc04815f145faa08b3322fb1796d79a2`. The original five-file tracking leaf,
the bounded resource successor and their native requests remain preserved.
The root-owned original resource helper `d9c861c5eecdbc60f6a7d62e88db385020e652fa`
remains unchanged. This successor adds JSON byte admission before parsing.
The original 20-operation enum/service dispatch, existing tests, global catalog,
Host bindings, UI and FileService are unchanged by the tracking worker.

## Public API and integration seam

`HanlinAppleVisionService.trackObject(_:inputs:budget:progress:)` is an additive
method on the existing Sendable service. Its typed request/result are
`HanlinAppleVisionTrackingRequest` / `HanlinAppleVisionTrackingResult`.
`HanlinAppleCapabilityCatalog.visionTrackingDescriptors` supplies the single
`vision.track_object` descriptor, closed request/response schemas and the exact
same native symbol for original Host/SDK registration. The root integrator owns
that registration and all generated/installed transport checks.

Provide an ordered `inputsBase64` array or authorized original
`HanlinAppleResourceInput` values, never both. `initialBounds` uses normalized
top-left coordinates in the first orientation-corrected image. The optional
`orientations` array has one entry per frame; null entries use EXIF metadata.
Unknown/null top-level options, unknown nested bounds, unsupported revisions,
invalid ranges, all inline encodings and external URL shapes fail before leases.
The installed SDK exposes current `TrackObjectRequest.Revision.revision2` only;
an explicit different revision is never silently substituted.

One actual native stateful request is reused sequentially for the entire call.
Each frame result carries the native UUID, confidence and full-image geometry
through the original `HanlinAppleVisionObservation`. `missing` means native nil;
`lost` means confidence zero or below the caller's explicit threshold; low
confidence does not remove or replace the actual observation. No coordinate
prediction, face identity, camera capture or persistent session is introduced.

## Resource policy and cancellation

Trusted policy defaults: 120 frames, 16 MiB encoded per frame, 64 MiB encoded
total, 4096 pixels per dimension and 16777216 pixels per frame. These are service
policy defaults, not Apple API limits. Only trusted Swift/Host code supplies a
different positive budget; the model-facing request has no budget override.

`HanlinAppleVisionTrackingBudget.validateWireByteCount(_:)` is the internal
same-module admission seam used before `Data` allocation or JSON parsing. The
native request decoder calls it with `json.utf8.count`; the original Host request
projection can call this same helper before its own parameter parsing/injection.
There is no model-supplied wire limit and no second arithmetic implementation.
The limit uses the smaller of the aggregate and safely computed per-frame total,
base64 expansion plus separate-frame padding, optional Foundation slash escaping,
4096 bytes of fixed metadata and 128 bytes per possible nonempty frame. Additional
whitespace or Unicode escaping must fit this bounded JSON allowance. Arithmetic
overflow rejects an unrepresentable trusted policy; an overflowing per-frame
product still respects a smaller representable aggregate bound.

The original `HanlinAppleResourceAccess.snapshot` coordinates authorized files.
Tracking supplies `maximumByteCount` before each snapshot: the minimum of the
per-frame limit and the invocation's remaining aggregate encoded-byte budget.
An exhausted budget fails before opening the next source. The root-owned helper
checks the actual opened regular-file descriptor before destination creation,
then uses bounded reads, exclusive private output and one nonwritten lookahead
byte to reject growth past that bound. The helper's no-budget path and original
ResourceOutput remain unchanged; this worker adds no copier or resource store.
The returned snapshot is admitted again before ImageIO/Vision. Pixel metadata is
checked before full decode and actual dimensions afterwards. Only one image
encoding per frame is accepted, with no implicit resizing. ImageIO completion
and successful decode do not establish complete encoded-file integrity.

Only one snapshot and decoded image are prepared per iteration. Current snapshot
cleanup runs on success, error and cancellation. The detached worker is joined
and cancelled by the service invocation, with checks before/after native work and
after actual-frame progress. Cancellation produces no success result or artifact.

## Verification boundaries

The unchanged native portion declares 8 methods / 21 executions: 10 closed-request cases,
trusted-policy and outcome semantics, descriptor schema, 4 moving textured-image
cases (EXIF1/6/8 and explicit6 override), real byte/pixel admission, cancellation
before/after the first actual frame, malformed/multiframe rejection, and two
remaining aggregate budget cases after an actual first tracked frame. A partial
budget must reach the original helper's byte-limit failure; an exhausted budget
must fail before opening a deliberately missing next input. Moving
fixtures compare the service with a separate real native request, require actual
motion, check orientation and preserve source bytes. Synthetic confidence inputs
are used only in the explicitly pure status-classification assertions.

This wire successor adds 3 methods / 5 executions: malformed oversized ASCII and
multibyte UTF-8 must fail before parsing, Foundation slash-escaped and ordinary
JSON work at the exact byte boundary and fail one byte later, and trusted integer
overflow is rejected while a small aggregate remains usable. These focused
decoder cases do not replace or repeat the original real-frame native assertions.

Source/portable grammar, Apple typecheck, native execution, generated TS, original
App consumers and physical-device acceptance are separate gates. The exact
original030 Mac1 gate job_4e7c5a9d3ca8 ran on 4 December 2026, 07:46:52–07:47:35
UTC, and failed compilation in the root resource test helper's throwing callback
at lines77/119. Its exact source and failure receipt remain frozen; no tests ran.
The request contains the root helper's 7 methods / 10 cases plus tracking's 8 / 21:
15 methods / 31 planned executions, not a PASS claim. The root owns the minimal
test-only correction; production resource code and original assertions stay intact.
The wire successor's 3 / 5 gate and TS/App/device acceptance are NOT_RUN.
Current user authorization and live build routing permit isolated native work
according to measured capacity while preserving other owners' processes/caches.
Prior Vision/Image60 and
PDF56 receipts remain tied to their original unchanged source and are not reused
as evidence for tracking. The queued Cloud/Screen/PDF045 gate is unchanged.

Apple public references: [TrackObjectRequest](https://developer.apple.com/documentation/vision/trackobjectrequest)
and [StatefulRequest](https://developer.apple.com/documentation/vision/statefulrequest).
Installed macOS27 Vision interface SHA256:
`01b76596bfb6df20578ca686a216471d5500215163abef55d11453be1a9124c4`.
Native request availability: macOS15, iOS18, tvOS18, visionOS2, watchOS27 and later.
The extension also preserves the original service's Vision/ImageIO/CoreImage
compile guard; it does not create a replacement service on excluded platforms.
