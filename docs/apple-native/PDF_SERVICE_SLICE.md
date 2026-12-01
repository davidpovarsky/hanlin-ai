# Shared native PDF service — first complete document slice

## Source and ownership

The business implementation is `HanlinApplePDFService` in the existing `HanlinScriptDeviceServices` target. It uses public PDFKit, CoreGraphics, ImageIO and the existing shared Vision service. No second dispatcher, grant store, OCR implementation or artifact registry is introduced.

The PDF branch of `FileContentExtraction.swift` delegates to this service and preserves the original attachment URL/security-scope handling and task cancellation. The host system broker and AI tool remain integration-owner responsibilities.

## Exact SDK interface

```swift
public actor HanlinApplePDFService {
    public func execute(
        _ request: HanlinPDFOperationRequest,
        inputs: [HanlinAppleResourceInput] = [],
        progress: (@Sendable (HanlinApplePDFProgress) -> Void)? = nil
    ) async throws -> HanlinPDFOperationResult
}
```

`HanlinAppleResourceInput` is either `.data(Data)` or `.fileURL(URL)`. It is an already-authorized input, not an access grant. `HanlinAppleVisionInput` remains a source-compatible type alias to it.

The wire request uses `inputsBase64: [String]`: one PDF for single-document operations, ordered PDFs for merge, or encoded images for creation. Host adapters may instead validate and resolve existing attachment/artifact handles, then provide native inputs. They must never turn an arbitrary untrusted path into an authorized input.

File inputs are copied under NSFileCoordinator/security scope to a unique internal temporary file. PDFKit and ImageIO read that immutable disk snapshot lazily; the service deletes only its own snapshot on completion, failure or cancellation. Source files are never overwritten.

## Operations

| Stable ID | Native result |
| --- | --- |
| pdf.info | Security/permissions, metadata, native version and selected page boxes |
| pdf.extract_text | Page text and actual shared Vision OCR for scanned/explicit OCR pages |
| pdf.search | Native text-layer matches and per-page bounds |
| pdf.render_pages | Native PNG page images at caller DPI/dimension |
| pdf.create_from_images | Ordered native image pages in a new PDF |
| pdf.merge | New document from ordered input PDFs and mapped outline destinations |
| pdf.split | New PDFs for selected page groups |
| pdf.reorder_pages | A complete explicit unique page permutation |
| pdf.rotate_pages | Native quarter-turn rotation on selected pages |
| pdf.bookmarks | Hierarchical native outline |
| pdf.set_bookmarks | New PDF with validated hierarchical outline destinations |
| pdf.export | Native PDF output with metadata, image, OCR, annotation-flattening and encryption options |

Page numbers and inclusive page ranges are **one-based**. PDF bounds are page-space points with a bottom-left origin. OCR observation boxes retain the existing Vision normalized top-left contract. No artificial page count, text length, output count, duration or raster-size ceiling is imposed. Caller pagination and maximum raster dimension are honored; real PDF, file and allocation failures remain visible.

## Security and correctness

Input passwords are aligned with input order. Each may be null for an input needing no password; top-level ambiguous/null/wrong-operation fields are rejected. Native encrypted document permissions determine whether extraction, assembly, commenting or document changes are possible.

Locked `pdf.info` returns actual security state and omits unavailable page count/content. Other operations require native unlocking. Passwords are write-only sensitive parameters; host activity and trace handling must redact them. Errors and outputs never include them.

Every document transformation returns a new artifact. The service reopens serialized bytes and reports actual encryption. Requested output encryption must actually be present. If native export would strip input encryption, the service requires an explicit `allowUnencryptedOutput` choice or output encryption. This preserves input security without inventing an extra approval flow.

Search uses the PDF text layer. Extraction performs actual Vision OCR when requested or when the text layer is absent; its per-page `textSource` distinguishes OCR from embedded text. Native `saveTextFromOCR` export is available separately. Page copies can lose cross-document links; split outline headings survive when their destination is omitted and the limitation is reported.

Cancellation is observed before parsing and between native stages/pages, and is forwarded into the shared cancellable Vision service. Synchronous PDFKit parsing, rendering and serialization cannot be arbitrarily interrupted. Progress reports reading, extraction/rendering/image-creation stages and completion using a Sendable callback; hosts can forward it to the existing runtime progress channel.

## Catalog and integration

The 12 descriptors use the exact request and result DTOs, shared recursive bookmark definitions and the same Vision observation schema. Actual service implementation and native execution verification remain separate. Native test metadata stays `NOT_RUN` until an exact-source receipt is recorded by the integration owner.

Root owns routing through `apple.invoke`, actual native built-in exposure, profile restrictions, runtime/SDK bridges, result presentation and artifact persistence. No consumer binding is inferred from the existence of a descriptor.

## Native acceptance fixtures

Authored in `HanlinApplePDFTests`:

- `nativeTextSearchReorderRotateAndSourcePreservation`: real UIKit vector PDF, actual extraction/search geometry, page reorder/rotation and unchanged original bytes.
- `authorizedFileIsSnapshottedAndNeverOverwritten`: actual authorized file input, output rotation and byte-identical original file.
- `nativeSplitMergeAndBookmarkRoundTrip`: real outline serialization and destinations across split/merge.
- `nativeEncryptedDocumentRequiresPasswordAndCannotSilentlyLoseEncryption`: real native password-protected fixture, locked inspection, password requirement and verified output encryption.
- `scannedImagePDFActuallyUsesSharedNativeVisionOCR`: actual image-only PDF, Vision OCR of known text and raster dimension assertions.
- Contract rejection, exact operation schema keys, recursive generated types, page bounds and cancellation before parsing.

These fixtures were **authored, not executed by this worker**. The integration owner runs exact-source native compilation and tests on the shared Mac. Source inspection and `git diff --check` do not establish native execution success.

## Remaining approved PDF scope

Editable annotation operations, form inspection/filling and additional document UI remain the next increment. Existing annotations can already be included/omitted during rendering or flattened through native export, but that is not a claim that annotation or form editing is implemented.

## Primary references inspected

Installed Xcode 27 PDFKit headers and Swift overlay are the implementation source of truth.

- https://developer.apple.com/documentation/pdfkit/pdfdocument
- https://developer.apple.com/documentation/pdfkit/pdfpage
- https://developer.apple.com/documentation/pdfkit/pdfdocumentwriteoption
- https://developer.apple.com/documentation/pdfkit/pdfpage/thumbnail(of:for:)
