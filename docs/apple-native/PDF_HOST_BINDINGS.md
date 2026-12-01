# Native PDF host and result bindings

The existing System Services broker exposes every implemented \`pdf.*\` catalog operation through \`HanlinApplePDFService\`. The original \`apple_pdf\` native tool consumes those same contracts. Swift, Expo, NativeScript, agent free-code and SDK consumers use the existing broker adapters; no PDF processing is duplicated there.

## Attachment and output ownership

The tool accepts ordered chat attachment handles or the service's base64 input array. Its native decoder validates the complete request before any attachment resolver is invoked. The original chat/request scope continues to authorize actual attachment bytes. Page numbers are one-based.

Returned PDF and raster bytes are written with the original Host file service into \`AppleOutputs/<UUID>/<native filename>\` in the existing agent documents area. Rich result cards persist the relative reference, byte count, media type and SHA-256. The original native renderer verifies that reference before Quick Look or the system share sheet. Absolute sandbox paths are never serialized. Source documents remain unchanged.

Native PDF metadata, permissions, extracted text, OCR provenance, page previews, text locations, bookmarks, annotation summaries and form field summaries use the original native card/list components. The original result store retains complete JSON, including actual output bytes. Password inputs use the original diagnostics redactor.

## Native acknowledgment and failure

A native response is captured before presentation/retention. If that later stage fails, the tool includes the actual native result, an explicit presentation failure and \`automaticRetryAllowed: false\`; the complete original payload remains available to the original result persistence path. A presentation failure must never silently replay a completed native operation.

## Verification status

\`HanlinApplePDFToolTests\` adds real native PDF generation, broker/catalog coverage, authorized text extraction, exact retained-byte/hash checks, PDF reopening, native page rendering, and rejection before unauthorized attachment reads. These App tests are authored and await the complete application build/test gate. Package PDF tests have already exercised native text, rendering, OCR and encryption, but bookmark round-trip failures remain under investigation in the current integration gate. No complete PDF acceptance or TestFlight success is inferred.
