# VisionKit native continuation — 4 December 2026

## Scope and original services

This leaf adds public native document-camera and live data-scanner entry points to the existing `HanlinAppleVisionService`. It uses `VNDocumentCameraViewController` and `DataScannerViewController`, with one controller/delegate lifetime per call. It does not add an AVCaptureSession, camera registry, persistent session store, photo inbox, PDF encoder, FileService implementation or UI renderer.

The source is isolated from `18ba24f91511bc0d43fb0108eae93e00c910c283` in `hanlin/completion-visionkit-a88b616f`. The initial contracts commit is `6b123fdc5e8d15c206d7246451cfcb0b3cd713e5`. The original global catalog, Host, tool registrations and other workers' files are outside this seven-file leaf.

## Public API

All controller entry points run on MainActor and are compiled only for iOS, excluding Mac Catalyst.

```swift
HanlinAppleVisionService.visionKitCapabilities() throws
    -> HanlinAppleVisionKitCapabilities

HanlinAppleVisionService.scanDocument(
    _: HanlinAppleVisionKitDocumentRequest,
    presentation: HanlinAppleVisionKitPresentation,
    budget: HanlinAppleVisionKitBudget = .standard
) async throws -> HanlinAppleVisionKitDocumentResult

HanlinAppleVisionService.scanData(
    _: HanlinAppleVisionKitDataRequest,
    presentation: HanlinAppleVisionKitPresentation,
    budget: HanlinAppleVisionKitBudget = .standard,
    progress: (@MainActor @Sendable (HanlinAppleVisionKitDataSnapshot) -> Void)? = nil
) async throws -> HanlinAppleVisionKitDataResult
```

The underlying `scanData` controller requires iOS 16 or later; the currency text-content filter requires iOS 17. Apple's document-camera API starts at iOS 13. This original product and the family metadata target iOS 27; these framework introduction dates do not claim an independently verified older product deployment. Hardware support and live authorization remain runtime facts.

`HanlinAppleVisionKitPresentation` is deliberately non-Codable. The original Host supplies `requireCurrent()`, `present(UIViewController, Controls) async throws` and `dismiss(UIViewController) async`. `requireCurrent` must validate the original immutable caller/session identity, its current lifetime and permission to show UI. A serialized action, model argument or headless `.forAgent()` context cannot construct that authority. The Host must call document scanning only from an explicit, visible user action.

`Controls.start` and `Controls.stop` are optional throwing MainActor actions; both are present for the data scanner and absent for the document camera. `Controls.cancel` is always available. The live driver never starts recognition during initialization or presentation. The visible Host must bind real Start, Stop and Cancel buttons. Start requires an attached native scanner view. The document camera retains Apple's own capture/save/cancel interface.

The presenter must return after presentation completes, rather than wait for the capture result. Its dismiss callback must finish after dismissal. The request-local lifetime joins any outstanding presentation, stops live scanning, removes its delegate/observer and dismisses once before the public async call finishes. Task cancellation, native cancellation, interactive dismissal and backgrounding terminate an uncommitted scan. A native document completion or explicit live stop that arrived first remains authoritative: later cancellation joins its bounded result conversion and dismissal. Current owner authority is still checked before every start/stop/progress and successful return, and after asynchronous boundaries. Revocation prevents result handoff.

## Document outputs and actual bounds

The document request selects `images`, `pdf` or `images_and_pdf` (default); JPEG (default, quality 0.9) or PNG; and an explicit JPEG quality. PNG with a compression-quality field is rejected. No caller choice is silently resized, substituted or truncated.

After native completion, page order is the original scan order. Native UIImage encoding supplies the bytes; encoded dimensions come from ImageIO. Image outputs use the existing `HanlinAppleImageArtifact`. Optional PDF output calls the original `HanlinApplePDFService.execute(.createFromImages, inputs:)` and returns its existing `HanlinApplePDFArtifact`. Results contain inline artifacts; only the original Host/FileService may turn them into authorized files and QuickLook actions.

The standard trusted policy admits at most 20 completed pages, 8192 pixels per dimension, 24,000,000 pixels per page and 96,000,000 total pixels. The page count is checked before fetching page images; pixel dimensions are checked before encoding each image. Encoded output is limited to 16 MiB per page and 64 MiB total before base64/PDF materialization. The original PDF output is admitted at 64 MiB after its encoder returns. Native title bytes are bounded by the metadata request budget.

**VisionKit exposes no native maximum-page setting.** These are post-scan admission limits and cannot bound Apple's internal camera capture, scan storage or the allocation of a UIImage returned by `imageOfPage(at:)`. Image/PDF byte checks occur after encoding and do not claim a bounded encoder allocation. Oversized document output throws; it is never reported as a complete, silently truncated scan.

## Live data and geometry

The request exposes native text/barcode types, text languages and content filters, barcode symbologies, quality, multiple-item recognition, high-frame-rate tracking, pinch zoom, guidance and highlighting. Omitted options use the native defaults, except the explicit family choice to recognize both text and barcodes. The current native language list and Vision barcode-symbology list validate requested names. DataScanner runtime availability and errors remain authoritative.

Each item preserves the native UUID, transcript or optional barcode payload, native observation confidence, barcode symbology and all four native bounds corners. Coordinates are **scanner-view points**, with the actual viewport from `controller.view.bounds` at that delegate update. Values are not normalized, clamped, predicted or mapped into an image. A rotation/resize does not relabel a previous snapshot as a new one.

Only the latest native delegate snapshot is retained. Progress delivery is synchronous on MainActor with no internal queue; Host consumers must avoid introducing an unbounded queue. Standard admission inspects the first 100 native items in their original order, admitting at most 65,536 UTF-8 payload bytes per item and 1,048,576 per snapshot. Oversized items are omitted whole; text is not rewritten. `nativeItemCount`, `omittedItemCount`, `isIncomplete` and typed limit reasons disclose every omission. The native scanner's internal buffers are not controlled by this policy.

Stop returns `nativeDidStart: true` and the latest snapshot if one actually arrived. `nativeSnapshotReceived: false` with no snapshot distinguishes an immediate stop from an observed empty snapshot. Cancellation before native completion throws `CancellationError`. Native errors retain their NSError domain and code with bounded description text. Unsupported hardware, authorization denial/restriction, unavailability and policy violations remain distinct errors.

## Request and metadata boundaries

Document and data requests use closed operation-specific keys and reject null/unknown authority fields. Their UTF-8 wire byte count is checked before Data creation and JSON parsing. The default request bound is 65,536 bytes. Only trusted Swift code can supply another positive budget; neither budget nor presentation is Codable.

`HanlinAppleCapabilityCatalog.visionKitDescriptors` supplies three family descriptors: `visionkit.capabilities`, `visionkit.scan_document`, `visionkit.scan_data`. Their named, closed response schemas describe the actual Codable output, including optional original artifacts and live partial-result metadata. This leaf does not alter the global catalog. SDK/agent/builtin exposure remains `notExposed` until the original Host has installed the real continuation and accepted its transport.

## Acceptance separation

Focused tests cover closed requests, explicit option preservation, pre-parse wire admission, overflow-safe page/byte arithmetic and family schema references. iOS-only tests exercise actual UIKit image encoding and original PDFKit conversion, post-capture page admission, byte limits, revocation, production snapshot admission with explicit DTO fixtures, and the production lifetime's cancellation/native-outcome/dismissal ordering using injected original-Host callbacks. The latter are lifecycle tests, not physical camera scans. `VNDocumentCameraScan` and `RecognizedItem` have no public initializer; tests do not fabricate those native values or claim a successful capture.

The accepted iOS selector is `HanlinAppleVisionKitTests`: 17 methods / 39 actual executions. Two added lifecycle cases preserve a native completion across a late presentation failure and deny delivery after owner revocation during dismissal. The portable 7-method/19-case subset was not separately rerun on macOS. Exact native source, environment, counts and limitations are recorded below; Linux grammar checks are separate from Apple typechecking.

The initial source `eaac808a714a1271321796435c891c314356b68e` failed its real iOS simulator build with zero tests: the legacy Objective-C document-camera delegate protocol has no actor isolation. That immutable source, log and result bundle remain preserved. The qualified successor isolates its conformance explicitly to MainActor rather than accessing UIKit from nonisolated callbacks. It also preserves a committed native result while an asynchronous presentation callback unwinds and keeps the native live-stop call in the single cleanup path.

Successor `0176f9626cbf299caa296e57b412f3fdf417d0d3` passed that new delegate conformance during its actual arm64 simulator compilation, then encountered a separate existing simulator-only Tracking lookup error. The concrete native `TrackObjectRequest` interface omits a getter that its public `VisionRequest` protocol exposes. The root owner supplied production fix `4deea8929dcdbea186814590cbefe4354dd61fd9` and test-only fix `e5df0c2a11451f0819428a9ea00904750346030d`, each changing only the lookup to the same native object viewed as `any VisionRequest`. Both actual iPhoneOS27 and iPhoneSimulator27 SDK typechecks accepted that public expression. No tracker, stage-selection policy, fixture or assertion was replaced. The initial proposed combined gate selected four original moving-texture/orientation cases alongside VisionKit. On this exact toolchain/product, parameterized per-method CLI selection discovered no enabled case; the unchanged original suite remained discoverable. After preserving that evidence, the root explicitly qualified the original 11-method/26-case Tracking suite for its first iOS Simulator execution, because the changed public-protocol lookup is simulator-specific and prior execution was macOS only. No wrapper, duplicate fixture, altered assertion or private test API was introduced. VisionKit and Resource were excluded from that second run.

The live request schema also expresses the same data-type/option dependencies as the production decoder. The response schema distinguishes an actual received snapshot from the no-snapshot stop outcome. These metadata constraints are checked against emitted JSON; they do not grant UI access.

### Verified source and evidence closure

Native production and test source: `a8f937fba3878e6b0458b8d0f5e34c36b2176c26`, tree `b0398f7a9d953859a5e08e90ff7405446e43ea16`. The focused profile contains 197 exact original Git blobs and the unchanged original 747-byte Package.swift. All 198 source hashes and all 38 built-product hashes matched before and after execution. This documentation-only successor does not change any Swift source or assertion.

| Gate | Environment and actual result | Receipt |
| --- | --- | --- |
| Build for testing | Mac1, Xcode 27.0 (27A266a), iPhoneSimulator 27.0 SDK 24A430, arm64; exit 0, 08:45:01–08:45:52 UTC | `job_bff18d5db861` |
| VisionKit | Same binary transferred to Mac2; iOS Simulator 27.0 (24A434), iPhone 18 Pro, arm64; **17 methods / 39 executions PASS**, zero failed or skipped, 09:05:26–09:05:32 UTC | `job_5b3d46d46b28` |
| Original Tracking, first iOS execution | Same exact source/binary/device; **11 methods / 26 executions PASS**, zero failed or skipped, 09:13:30–09:13:41 UTC; includes all four real moving-texture/native-Vision comparisons | `job_909325fb876b` |
| Emitted JSON | Six exact generated family schemas and eight exact native-emitted DTO fixtures; **40 validation checks PASS**: 8 native responses, 7 valid requests, 14 invalid requests, 9 invalid response mutations and 2 explicitly schema-only DTO cases | `SCHEMA-VALIDATOR-EXECUTION-01.json` |

These are two separate accepted native runs, totalling 28 methods / 65 executions. There was no successful single 18-method/43-case combined run. The original Resource 7-method/10-case macOS acceptance is reused unchanged and was not executed again.

Source manifest SHA256: `81ba019687d407ae0117b76afb686e66028929e7c19f3709cd239056fe8e6ffe`. The test binary SHA256 is `dbb3109686741c65c0a959c5b4ce411ec057263dbcd5b48f39a750501895146a`. The accepted VisionKit log is `08499fd3f652ec56b44b4b9ba5a7dcba07b45e93e788e8a185e88bd007022286`; the accepted Tracking log is `bcfdf59dc6d1d81ba9a64e58657a7fb28d3ea73ad7db4ef95b862a163b4f10ca`.

The immutable 409-file native closure includes both full xcresult bundles, raw logs, the zero-discovery attempt, discovery receipts, runners, manifests and generated JSON. Its archive SHA256 is `6da5ca818d3fc589393e80c4c4e85c3af619737158345a94ecf7e028bf3f25fa`. The earlier compiler failures remain in the separate failure closure, and the Mac1 test preentry failure remains in the build closure. Mac1's new owned simulator boot encountered a real fork errno 35 before any test driver; only that owned device was gracefully shut down. Mac2 reused Personal's explicitly released, already booted device. No foreign process, device, permission or OS setting was changed; the completed device lease was released again.

Canonical evidence: `/mnt/development/projects/evidence/hanlin-completion-a88b616f/visionkit/` with `failure-closure-01`, `build-closure-02`, `native-closure-03`, and `generated-a8f937fb`. The native JSON schema validator does not exercise the original generated JS/TS transport or a Host binding. The simulator log retains PDFKit/CoreVideo allocation warnings and camera TCC identity warnings from Apple's xctest agent; all stated conversion assertions passed, but these warnings reinforce that capability inspection is not camera-permission or physical-camera acceptance.

Physical-device document capture/save/cancel, camera permission UI, live scanning and Start/Stop/Cancel controls, rotation/resize, backgrounding, interactive dismissal and original Host revocation remain separate real-device/UI gates. No simulator fixture test, compile-only result or native capability query closes those gates. Original Resource bounds 7 methods / 10 cases and unrelated PDF/Vision regressions are reused unchanged, not rerun.

## Primary API references

- [VNDocumentCameraViewController](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontroller)
- [VNDocumentCameraViewControllerDelegate](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontrollerdelegate)
- [DataScannerViewController](https://developer.apple.com/documentation/visionkit/datascannerviewcontroller)
- [Scanning data with the camera](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera)

Installed public SDK inspected: Xcode 27.0 (27A266a), iOS 27.0. Header/interface hashes and ownership evidence are retained in `visionkit-discovery` and the source/native receipts in `visionkit` under the shared HANLIN-COMPLETION-PRO evidence directory.
