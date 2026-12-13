# Original PDF input admission

## Scope and authority

This change continues the original `HanlinApplePDFService` and its 19 operations. It adds encoded-input and private-snapshot admission; PDFKit parsing, page selection, search continuation, annotations, encryption choices, image rendering and artifact production remain in their original implementations. Resource authorization remains with the original Host. A resource value is not a grant.

`HanlinApplePDFInputBudget` is a trusted Swift value. It is not `Codable`, and no operation accepts policy or limit overrides from model JSON. Its standard limits are 128 MiB per actual read, 256 MiB across all actual input reads, and 64 inputs. Repeated URLs or inline payloads count each time they are read. Every limit must be positive and representable.

The JSON wire ceiling is the aggregate Base64 expansion plus up to four padding bytes for each additional input, plus 1 MiB for JSON/options. Arithmetic uses checked operations. The ceiling applies to actual UTF-8 bytes before `Data` or JSON decoding; it is not a JSON parser or a memory-allocation estimate. Typed Swift requests additionally admit input counts, encoded lengths and aggregate source-string length before native decoding.

## Compatible public API

The original symbols and their default arguments remain:

```swift
HanlinPDFOperationRequest.decode(_:externalInputCount:)
request.validate(externalInputCount:)
await service.execute(_:inputs:progress:)
```

They forward to `.standard`. Overloads add a required final `inputBudget: HanlinApplePDFInputBudget` argument for trusted Swift callers. The policy exposes `validateWireByteCount(_:) throws` and `maximumRequestByteCount() throws`, so an original Host/Tool can apply the same policy before its own Data/JSON conversion. Root owns those central hooks; this leaf does not claim their acceptance.

## Original native execution

The service validates the complete original request before opening resources. Inline data is length-admitted and decoded one input at a time by Foundation's original Base64 decoder. Its actual decoded byte count enforces padding-sensitive limits. There is no custom decoder or complete second array of decoded inputs.

Each read calls original `HanlinAppleResourceAccess.snapshot` with `maximumByteCount` equal to the smaller of the per-input allowance and remaining aggregate allowance. The existing coordinator checks the opened source descriptor and copies in bounded chunks. It remains the only copier and file-coordination mechanism. The service accounts for the actual immutable snapshot size. Zero remaining allowance rejects before opening the next input. All acquired snapshots remain under the original deferred cleanup, including failure and cancellation.

These limits do not bound PDFKit's decoded/decompressed document memory, pixels, native image internals, output artifacts or total process memory. Existing pixel/rendering controls and defaults are unchanged. Files stay on disk through the original snapshot path; no input file is overwritten. Password fields, authorization and ordinary request keys are unchanged.

## Focused acceptance

The new original-package suite `HanlinApplePDFInputAdmissionTests` contains 13 methods / 38 planned executions: invalid/overflowing trusted policies, exact UTF-8 wire admission, input counts, Base64 padding and invalid payloads, model policy rejection, real PDFKit input at exact bounds, original bounded file/data reads, repeated merge inputs and remaining aggregate allowance, rejection before a missing next file, real CoreGraphics/ImageIO image-to-PDF, cancellation and original function signatures.

Actual native acceptance passed on source `ed185f1d331a785bbd483727ad4ef25739c7105c`, tree `915044f20577e917a305e75232790544c3ab6678`: 13 methods / 38 executions, zero failures and skips. Job `job_d961de9f6189` ran on Mac2 from 2026-12-04 11:10:53.352 to 11:11:36.494 UTC with Xcode 27.0 (27A266a), Swift 6.4 and macOS 27 arm64. All 209 files in the original four-module source profile matched before and after execution. Only the new admission suite ran.

The first source `98d4f195c66a61ae75dc67844d0c225708c58be1` failed while compiling four diagnostic `Issue.record` expressions, before any test execution. Its source, log, runner and failed receipt are preserved. The qualified successor changed only those four diagnostics to Swift Testing string interpolation; all assertions, fixtures and production files stayed identical. The initial empty-index worktree materialization guard and its isolated recovery are also retained.

The accepted binary SHA256 is `fe6740164be22e402101fad11e1f3bba9800a9b47d5a7f29987f24c71e2231e7`; the original log SHA256 is `e662cd4cd66102562ec9f8f4ce400eebc28a3c0dd6abef4efa99db19b3773307`. The verified source/log/runner/product archive contains 233 manifested files and has SHA256 `0ea6e2b118a4790bd86648bc5e61d34996207f4ffddd4e093cafc018e689dc36`.

Existing PDF 56 cases, search-paging 8 cases and Resource 10 cases are retained for their original source identities and were not replayed. This native component receipt is not App/Host/UI/device acceptance. Root owns final central hooks and integration. The documentation-only verified successor preserves all four Swift blobs from the accepted source.

## Ownership and provenance

The isolated branch `hanlin/completion-pdf-input-a88b616f` starts at `72f6b79ba1cbe6ecd94cee9ce04546230e08a473`. Exactly five paths are allocated: original PDF contracts/service, new trusted policy, new admission tests and this document. Root owns the central catalog, Broker and Tool. No global helper, dependency manifest, SDK generator or other worker's source is changed.

The current ownership census and source packet are under `/mnt/development/projects/evidence/hanlin-completion-a88b616f/pdf-input-admission-discovery/` and `/mnt/development/projects/evidence/hanlin-completion-a88b616f/pdf-input-admission/`. Missing or inaccessible old worktrees remain UNKNOWN; their absence is not evidence of inactivity. Original FINAL03 source and all earlier test attempts remain preserved.

Canonical native custody: `/mnt/development/projects/evidence/hanlin-completion-a88b616f/pdf-input-admission/qualified-ed185f1d/NATIVE-CUSTODY-VERIFIED-02.json`. The final source mapping is recorded in `pdf-input-admission/SOURCE-VERIFIED-03.json`.
