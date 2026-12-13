# Original Vision tracking Host and Tool

## Connection and input ownership

The existing apple_vision tool and HanlinSystemServicesBroker now route vision.track_object to the original HanlinAppleVisionService. A request uses ordered inputAttachments or inputsBase64. Every frame is retained in the supplied order, including deliberate duplicate handles. Single-image and comparison handles are rejected for tracking; ordered frame handles are rejected by the older single-image operations.

The original trusted budget validates the Host wire size before its parse and admits the complete frame count before any attachment resolution. JSON cannot change the budget or issue resources. The common Tool envelope still uses its existing decoder; the preparse guarantee applies to the original typed Host request boundary, not a replacement envelope parser.

Original file-handle metadata and each compatibility Data value are admitted against the same native per-frame and aggregate byte limits before being retained or resolving another frame. A legacy byte resolver has already allocated its returned Data; this layer does not claim to bound that upstream allocation. Actual file bytes remain protected by the original coordinated snapshot and bounded-copy service, including remaining aggregate capacity and original pixel admission. There is no replacement reader, temporary authority registry or new image engine.

The existing attachment lease remains live through native completion. At every actual tracking progress callback, original attachment authority is rechecked even when there is no visible progress sink. Revocation cancels that same native tracking task before the next frame; the original post-lease check also remains.

## Ordered streaming and presentation

The native service keeps its original synchronous progress API and adds a streamingProgress async receiver over the same single detached worker. The worker awaits delivery for each completed frame, then checks cancellation before reading another image. The receiver must return cooperatively. No unjoined callback task or separate queue is created.

The Tool reports actual completed/total frame counts without guessed percentages. Its original composer supports explicit normalized initial bounds and minimum confidence. Omitted fields preserve the request, explicit zero is preserved, and unrelated OCR/downsampling controls do not alter tracking.

Results use the existing NativeUIBlock hierarchy, with bounded compact presentation of the complete admitted sequence. Each frame retains its actual tracked/lost/missing status, returned confidence and oriented normalized geometry. No source-image overlay, predicted location, identity match or fabricated missing observation is introduced. An incomplete or reordered result cannot become a success card. The full original typed response remains the model/result-store payload.

Nineteen English/Hebrew localization entries were added, preserving all465 earlier entries.

## Source-qualified acceptance

The SDK admission leaf0ce57e8636f5651767e07d3cafd37f84e0bf8350 contains7 new methods/19 executions. The native progress leafaf960f4dab5628ffccd43d50a04acb8ee6a334b0 contains2 new methods/2 executions using the original moving-image fixture. These are separately assigned focused native gates; their actual receipts determine acceptance. Original Tracking/Resource passes are not relabeled for these changes.

The new App Tool suite contains7 methods/14 executions for ordered handles, pre-resolution failures, explicit composer fields, lost/missing presentation, incomplete results, genuine progress counts and installed schema. It remains AUTHORED_NOT_RUN pending coherent original App integration.

The two earlier simulator protocol corrections4deea/e5df have separate real SDK typecheck/build receipts. The original Vision worker owns its frozen simulator moving-texture gate and VisionKit tests; these new tests do not duplicate that gate.

Global catalog registration remains with the original integration owner. This source does not claim full App, globally exposed consumer routes, physical-camera or release acceptance. Main, release and the original SDK producer are unchanged.
