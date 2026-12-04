# Original VisionKit Host and NativeApp continuation

## Source and ownership

This leaf starts at root source cd0ab56071c4bed562ac07fa3634e8a637048f86 and explicitly merges the original native VisionKit leaf a8f937fba3878e6b0458b8d0f5e34c36b2176c26. The merge is 356d4caf04d8f7eb16d030f9f12f97eb451116d0. All seven native SDK files remain unchanged. This leaf adds exactly five NativeApp files, one original broker extension, two original App test files, and this document.

The central NativeApp/provider index, global capability catalog, capability aliases, AppleNativeTool, and original localization bundle remain separate integration ownership. No shared file or release state is changed by this leaf.

## Integration surface

- App ID: `hanlin.apple.visionkit`; native route screen: `scan`.
- The sole route payload field is `requestJSON`. `HanlinAppleVisionKitRoute.Request.document` and `Request.data` hold the original value-type native requests. `route(request:)` and `request(from:)` preserve exact options.
- A generic launch has no request and opens the passive chooser. A typed route shows its sealed options and cannot be converted into a different scan by the generic chooser.
- Registration/module/provider: `HanlinAppleVisionKitRegistration`, `HanlinAppleVisionKitNativeAppModule`, `HanlinAppleVisionKitMiniAppProvider`.
- Main-actor original broker entry points: `visionKitCapabilities(context:)`, `scanVisionKitDocument(_:presentation:context:)`, `scanVisionKitData(_:presentation:context:progress:)`.
- Native operations remain `visionkit.capabilities`, `visionkit.scan_document`, and `visionkit.scan_data`.
- The approved central alias is `visionkit → camera` in the original metadata map. This leaf does not add a grant store or modify the authority implementation.
- Camera is declared as sensitive read with system authorization; files are declared as write. Assistant tools are disabled by default for this NativeApp.
- All view strings use the existing `RuntimeL10n.appleNative` table under `visionKitNative.*`; the exact 65-key EN/HE handoff is stored with the source evidence for the central resource owner.

The original `requireAppleOperation` checks the global catalog as well as immutable original Apple policy. Consequently the positive Host publication gate depends on the authorized central registration of the VisionKit descriptors. This leaf preserves that requirement and does not install a test-only catalog entry.

## Explicit native UI sequence

Opening the NativeApp, returning to foreground, changing a generic option, and refreshing availability perform only passive capability observation. None requests camera permission, presents a scanner or starts a capture.

When camera access is undetermined, a separate visible Allow Camera button calls the original `requestCameraAccess(context:)` path. Permission completion refreshes availability and does not replay Open. The native OS prompt may make the scene temporarily inactive; a real background transition revokes the pending invocation.

The visible Open button captures the selected request value and invokes the original Vision service with a non-Codable presentation context tied to the original NativeAppSession and its immutable Host context. A UIViewControllerRepresentable anchor belongs to this view hierarchy; there is no global first-window lookup or new scene registry.

The document camera keeps Apple's native controls. Live data scanning displays the original DataScannerViewController as a native child with separate Start, Finish and Cancel controls. The original SDK Controls.start is called only by the visible Start button after native presentation has completed and the scanner is attached to a window. No camera or capture engine is duplicated.

The live callback remains the native latest snapshot, with exact item IDs, confidence, quadrilaterals and scanner-view viewport. A thin footer displays observed item/omission counts. A completed result distinguishes no observed snapshot from an observed empty snapshot. No unbounded event queue or coordinate conversion is introduced.

## Original ownership, cancellation and cleanup

The controller checks the actual original app ID, NativeAppSession UUID and canPresentUI context when constructed. It tracks each operation through the existing session. No route can provide a session, user gesture, owner, budget, URL or grant.

Presentation validates the original Host operation and camera authority before and after asynchronous presentation. Document output additionally requires the original files capability. The existing personal Host capability policy is preserved as implemented, including its original effective-capability semantics.

A native modal may cover its own root view; the invocation remains visible only while UIKit proves that the exact presented controller is still owned. Background, anchor removal, session closure or original owner revocation cancels the invocation. Revocation is sealed to the invocation UUID: returning to foreground cannot make a late callback current again. New work waits for the original operation to join its cleanup.

Native dismissal remains callable after owner revocation. Each call-local presentation joins its actual UIKit dismissal, forwards interactive live dismissal to original Controls.cancel, and never controls another caller's controller. All camera and native delegate lifetimes remain in the original SDK.

## Native document publication and receipts

The original Vision service captures and encodes documents into its existing image/PDF artifact DTOs. The broker does not re-encode captured pages.

Completed inline artifacts are checked against original native dimensions, MIME/type, exact canonical base64 and byte count. A serialized fileURL is never accepted as a scan output. Limits use `HanlinAppleVisionKitBudget.standard`, including the same 65,536-byte request limit; no divergent wire limit is introduced.

Each already-bounded artifact is submitted to the original atomic `HanlinFileService.writeStream` in the original owner's documents scope, using a unique `AppleScans/<UUID>/` directory. Names are generated from native page numbers or the fixed scan.pdf name; native titles and artifact names cannot choose a filesystem path. The original FileService performs hashing, authority checks and atomic publication. No replacement copy store, encoder or artifact registry is added.

`HanlinAppleVisionKitDocumentHostResult` distinguishes native capture completion, expected outputs, actual per-file commit receipts, result withholding and incomplete publication. Each `HanlinAppleVisionKitHostOutput` retains the original byte count/hash through NativeUIFileReference and the actual publicationDurable flag. A returned atomic receipt is never turned into an uncommitted result by a late cancellation check.

If a later page or PDF fails, earlier committed receipts remain and remaining outputs are not automatically retried. If ownership is revoked after a real write, the receipt retains its committed flag and durability acknowledgement while withholding file locators, native payload and error details. automaticRetryAllowed is always false. This distinguishes acknowledged effects from permission to read their contents.

Preview is limited to a committed reference in the current result, the same original scope/owner, and a FileService read snapshot that rechecks the stored byte count and SHA. Background/session closure clears the preview and results.

The SDK's document page/pixel bounds apply after the native camera completes, and encoded-byte limits after native encoding. Apple supplies no native maximum-page setting. This integration does not claim to bound Apple's in-progress camera allocation.

## Validation and remaining gates

New source test scope:

- `HanlinAppleVisionKitNativeAppTests`: 15 methods / 26 planned executions. Strict native routes; UTF-8 budget; passive launch; explicit permission without replay; single sealed invocation; hidden/background/inactive admission; denied camera status; background-to-foreground late callback rejection; original session closure; native no-snapshot distinction; receipt-owned preview; actual registration risk semantics.
- `HanlinAppleVisionKitHostBridgeTests`: 8 methods / 12 planned executions. Headless rejection; original Apple operation policy; real original FileService PNG/PDF publication in isolated test scopes; partial output retention; revocation after an actual atomic write; inconsistent artifacts; prepublication owner/cancellation boundaries.
- Combined: 23 methods / 38 planned App executions. These are original AI_Hanlin App tests, not replacement Host types or an alternate test implementation. The original full App typecheck/runtime gate is separate and remains NOT_RUN until actually executed against the integrated source.

Portable Swift 6 frontend parsing and git diff checks establish grammar/source hygiene only. They do not establish Apple typechecking, visible UI presentation, camera permission flow, native camera capture, physical-device behavior, App acceptance or release readiness.

Existing original SDK evidence is reused: a8f937fba3878e6b0458b8d0f5e34c36b2176c26 VisionKit 17 methods / 39 simulator executions passed, and six native schemas/eight emitted responses passed 40 JSON checks in the native owner's lane. No old native suite is rerun by this leaf. Physical camera, native permission UI, interactive scanner controls and this new App/Host integration still require their actual acceptance gates.
