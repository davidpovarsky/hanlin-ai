# Native Vision service and existing OCR integration

## Implemented source

HanlinAppleVisionService is the shared original Swift service. The existing TorahOCRService now delegates to it, preserving its tuple return type, top-left coordinates and disabled language correction for rabbinic abbreviations. The original UIImage orientation utility remains available to its other callers.

Eighteen operation contracts cover installed-language/symbology discovery; OCR; QR/barcodes with raw and supplemental payloads; rectangle detection; native image classification; face regions and landmarks; human regions and body/hand joints; attention/object saliency; selected foreground masks; transparent foreground cutouts; person segmentation; feature prints and native image-distance comparison.

Each operation has a strict field set. Null or unknown fields fail instead of silently turning into defaults. Per-operation schema, Swift symbols, shared response types, Apple links and source/build/device verification remain in the existing capability catalog. The total static catalog now has 98 implemented-source descriptors; exposure and execution evidence remain separate.

## Inputs and outputs

The existing apple.invoke transport uses vision.<operation> and base64-encoded image bytes. SDK callers can pass HanlinAppleVisionInput.data(Data) or .fileURL(URL); URL access must already be authorized by the host. The service never fetches HTTP URLs. It uses security-scoped access and a coordinated immutable compressed-image snapshot for files.

ImageIO inspects the encoded input and orientation. An explicit EXIF orientation override is supported. Optional maximumImageDimension requests native thumbnail downsampling; no automatic product size ceiling is imposed. This slice uses the first image/frame of an image container.

All bounds, corners, body/hand points and face landmarks are normalized against the oriented image with a top-left origin. Native observations that extend beyond the image are preserved. OCR scores come from recognized text candidates; pose points retain their individual scores. Caller output limits report totalObservations and truncated.

Foreground and segmentation results include actual PNG bytes and dimensions. Source images are never overwritten. The existing host artifact service is responsible for storing, previewing, sharing and exporting these outputs. No unsupported external app URL is returned.

## Native constraints

The SDK's actual request revision/language/symbology support is checked at runtime. OCR exposes accuracy, languages, correction, auto-detection, custom words, text height and candidate count. A base-language alias resolves to a native identifier; unsupported explicit locales fail. The SDK's real ten-candidate maximum and revision1 six-hand maximum are respected. Rectangle maximumObservations=0 maps to the native unlimited setting.

Every call owns its Vision request. A concurrent worker queue keeps synchronous Vision work off the main actor, and Task cancellation calls VNRequest.cancel through a synchronized operation handle. Completed stale results are not published after cancellation. File provider reads can finish before cancellation is observed.

## Verification

Source/diff consistency checks were run by the implementation worker. Native compilation and test execution are exclusively owned by the coordinated Scaleway Mac build workstream; this commit does not claim those tests passed.

Real native acceptance selectors:

- HanlinAppleVisionTests.realOCRAndQRCodeRunConcurrently: renders known text and a native QR fixture, executes OCR and barcode requests concurrently, and validates recognized payloads, geometry and confidence.
- HanlinAppleVisionTests.authorizedFileAndDataUseSameNativeBarcodePipeline: runs the same real QR image through Data and coordinated file input.
- HanlinAppleVisionTests.nativeDiscoveryMatchesInstalledVision: compares discovered languages/symbologies to the current native request.
- HanlinAppleVisionTests.cancelledAndInvalidImagesDoNotPublishAnalysis: rejects cancelled work, malformed images and network URLs.

Additional contract tests cover null/unknown inputs, ROI bounds, exact operation schemas, explicit input-source ownership, language aliases and coordinate conversion. These are not substitutes for physical-device model/UI tests.

## Remaining accepted wave scope

The next native increments must still implement document layout/tables, supported custom object models, temporal tracking and VisionKit live/multipage scanning, plus PDF, PhotoKit, image editing, tabular data, Spotlight and document presentation. These remain approved execution scope, not a claim that this Vision slice completes wave 2.

## Authoritative sources

- [Vision original public API](https://developer.apple.com/documentation/vision/original-objective-c-and-swift-api)
- [VNRecognizeTextRequest](https://developer.apple.com/documentation/vision/vnrecognizetextrequest)
- [Foreground instance masks](https://developer.apple.com/documentation/vision/vngenerateforegroundinstancemaskrequest)
- [Native feature prints](https://developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequest)

The implementation was checked against the installed iPhoneOS27.0 Vision headers and Swift interface. That SDK inspection is source evidence, not execution evidence.

## Simulator compute selection

A real SDK 27 simulator test returned Vision inference-context error 9 during barcode detection. The shared service now queries public `VNRequest.supportedComputeStageDevices` and selects only a CPU device actually advertised for each simulator stage, using `setComputeDevice(_:for:)`. Unsupported stages keep native automatic selection and report that fact. The native request revision, image, symbologies, pipeline and fixture assertions stay unchanged. Physical devices retain automatic native acceleration. This is an implemented execution-path fix awaiting the next exact-source run, not a claimed pass.

References:
- https://developer.apple.com/documentation/vision/vnrequest/supportedcomputestagedevices
- https://developer.apple.com/documentation/vision/vnrequest/setcomputedevice(_:for:)
