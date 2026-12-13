# Native PDF search continuation

Task: APPLE-NATIVE-TOOLS-02 (`1221037366220835`). Execution: actual built-in child `/root/apple_vision` of HANLIN-COMPLETION-PRO, conversation `conv-a88b616fc8b44157b09563ec9f370992`.

## Behavior

`pdf.search` now accepts its existing typed `offset` field. It is a zero-based count of eligible native PDFKit selections, after applying `pageNumbers` or `pageRange`. Page numbers and ranges remain one-based. Omitting `offset` is equivalent to zero. Negative, null and fractional wire offsets remain invalid. This does not enable an offset for `pdf.highlight_text`.

Keep the same input document, query, page selection, case option and direction across continuation requests. For example, with `limit: 2`, request `offset: 0`, then `offset: 2`, then `offset: 4`, stopping when `hasMore` is false. Increase the offset by the actual number of returned matches. An offset at or beyond the eligible result count returns an empty array and `hasMore: false`. An omitted limit returns the remaining matches, retaining the existing caller-controlled behavior.

The original `PDFDocument.findString(_:fromSelection:withOptions:)` iterator remains the search engine. Forward and backwards native order, text and page-space bounds are preserved. The order of a caller's `pageNumbers` array does not reorder PDFKit's results. A native selection spanning multiple pages remains one match with its eligible page locations. The iterator skips the requested number of eligible selections, retains at most the requested number of returned matches, and checks one more eligible match to determine `hasMore`. It does not collect the entire result set before paging. Offset counting uses decrementing, so `Int.max` does not cause addition overflow.

This is stateless offset paging: a later request traverses earlier native selections again. There is no new document/session store or search index. As before, each request uses the original immutable authorized resource snapshot; callers must not expect stable continuation after changing the source between requests. Search retains its native PDF copy-permission checks and cancellation checks for each native match. Search never overwrites or exports the source.

The existing catalog derives request fields from the operation's `requestKeys`, so the shared descriptor exposes the existing nonnegative integer schema without a parallel catalog or runtime.

## Focused acceptance and evidence

Only two existing product sections change: search request keys and the original search loop. All 19 operations and existing tests remain intact. `HanlinApplePDFSearchPagingTests` adds five methods / eight planned executions:

- Contract and catalog parity, invalid offsets and unchanged highlight request boundary.
- Three page sizes against a real four-page CoreGraphics/CoreText PDF, comparing every result and geometry to original PDFKit selections without gaps or duplicates.
- Forward and backwards filtered searches, non-native page-list ordering, inclusive ranges, match offsets and lookahead.
- Default/zero, last, exact-end and `Int.max` offsets, unbounded tails, no-match requests, authorized file bytes and page rotation unchanged.
- Deterministic cancellation after the existing input-snapshot progress callback, before native continuation can return a successful page.

Source baseline is frozen Cloud commit `c4866d2238774a43f958c75fe6b6b78149b1b20f`. The PDF implementation and original assertions at that baseline are reused, not replayed wholesale. New native execution is **NOT_RUN / queued** until the original shared Mac queue admits the isolated focused package gate. A source review or syntax check is not a native/App/device pass. Existing Cloud transport gates remain separately pending and their earlier failures remain recorded.

Primary API references: [Apple PDFKit search operations](https://developer.apple.com/documentation/pdfkit/search-operations) and [native continuation search](https://developer.apple.com/documentation/pdfkit/pdfdocument/findstring%28_%3Afromselection%3Awithoptions%3A%29).
