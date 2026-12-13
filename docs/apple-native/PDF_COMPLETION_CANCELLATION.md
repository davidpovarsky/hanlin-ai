# PDF completion cancellation

## Verified correction

The original PDF service now checks the current task immediately after each of its two synchronous `complete` progress callbacks. A cancellation raised by that callback prevents the uncommitted result from being returned.

The production change is exactly two `try Task.checkCancellation()` lines: one in image-to-PDF creation and one at the common operation return. Removing those two lines restores the complete original service byte for byte (SHA256 `9389d8d7f6906176a9df7ccb654103218c739108ef13e8e48f712ec45bf0945f`). The corrected service is `bd4815c776120f529825a84a438f213a0aa6157c9108aa9fe1325a223fcd5439`.

All 19 existing operations, public APIs, request budgets, native PDFKit processing, ordering, locked-information early return and original snapshot cleanup remain unchanged. No PDF engine, output store or progress dispatcher was added.

## Why cancellation can reject the result here

The service owns call-local PDFKit documents. Its artifacts contain inline Data/Base64; local annotation edits, navigation serialization and PDF export do not commit a user-visible destination. Original Host/FileService retention occurs after the service returns. The completion callback receives progress metadata, not an output receipt. Therefore these return points have no already committed file receipt to preserve when the task has been cancelled.

This correction concerns cancellation at the two completion callbacks. It does not claim new App progress wiring or a change to the separate locked-information return.

## Native cases and actual results

The suite uses a real two-page CoreGraphics PDF, a tiny ImageIO PNG, the original PDF actor and original coordinated resource snapshots.

| Method | Cases | Verified behavior |
| --- | ---: | --- |
| `completeCancellationRejectsInlineResult` | 5 | Info, native raster render, export, split and image creation throw `CancellationError` after the real completion callback cancels the executing task. |
| `completeWithoutCancellationReturnsNativeOutput` | 2 | Export and image creation still produce PDFKit-readable bytes with exact page count, artifact byte count and completion metadata. |
| `cancelledCompletionCleansOriginalFileSnapshot` | 2 | An original file snapshot exists at completion, disappears on cancellation, and the caller's source remains byte-identical. |

The accepted coverage is **three methods / nine cases across source-qualified runs**. There was no single nine-case passing run:

| Stage | Exact source | Actual result |
| --- | --- | --- |
| RED, original production | `5052755b600af43aedf23d5331e725f1d56c8985` | One method / five executions failed with the five expected cancelled-result markers; native exit 1. |
| First production correction | `f37a822ce27b484f999c7e40f171e7b460fca411` | Five cancellation cases and two output controls passed. Two cleanup cases failed the test's unsupported temporary-directory assumption. |
| Cleanup qualification | `cae0c125eea5f7f4b72a72d82359389b6cdd89aa` | Only the affected cleanup method / two cases executed and passed, with zero skips. |

The seven earlier passes are reused by exact proof: all their bodies, shared fixtures/helpers, the full production closure and original package remain unchanged; the same Xcode/Swift environment was used; all 16 compiled production module interface files also match. The new two-case run did not replay those seven cases.

The first failed run's summary parser counted issue lines as failed methods. Its raw receipt remains immutable; `CLEANUP-DIAGNOSIS-AND-PROPOSAL-14.json` records the terminal-line correction: two methods / seven passes, one method / two failures, zero skips. No assertion was relaxed to make those cleanup cases pass.

## Correct fixture and snapshot ownership

A standalone native Foundation probe confirmed that, on the actual macOS host, `FileManager.temporaryDirectory` and `NSTemporaryDirectory()` return the native per-user directory even when `TMPDIR` points elsewhere. Apple documents [temporaryDirectory](https://developer.apple.com/documentation/foundation/filemanager/temporarydirectory) as the current user's temporary directory. The original assumption of a process-private native directory was invalid.

Cleanup cases require `HANLIN_PDF_COMPLETION_TEST_TMP` to identify an existing empty runner-owned fixture directory. They reject relative paths, non-directories, symbolic links, a nonempty fixture directory, and a fixture root equal to the native temporary directory. They create and remove only their own UUID source-fixture subtree.

The tests observe snapshot entry names in the original native temporary directory. They do not read another snapshot's contents or remove its entry. Exactly one new snapshot must be present at completion, that entry must disappear, and the complete before/after name set must match. Concurrent name changes in the shared native namespace cause an explicit failure; this is not a cross-process isolation claim.

Ordinary package runs explicitly skip these two environment-specific cleanup cases when the dedicated fixture environment is absent. The focused qualification supplied it and required two actual executions with zero skips. No production testing hook, global temporary-directory configuration or undocumented environment override was introduced.

## Native environment and source custody

All three native phases used the original four-module focused package: `HanlinPlatformContracts`, `HanlinScriptContracts`, `HanlinScriptServices` and `HanlinScriptDeviceServices`. All 242 source/resource/package/test files were hash-verified before and after execution; 241 map directly to exact Git blobs and the remaining file is the unchanged original 747-byte package manifest.

- Host: Mac1, macOS 27.0 build 26A428.
- Xcode: 27.0, build 27A266a.
- Swift: Apple Swift 6.4, swiftlang-6.4.0.34.1.
- Original package deployment: macOS 26 / iOS 27; only macOS runtime ran.
- Testing Library: 2084.
- RED job: `job_583137c4d6da`, 20:16:56–20:18:12 UTC on 2026-12-04.
- First GREEN job: `job_66157fc025ef`, 20:20:14–20:20:25 UTC.
- Cleanup-only job: `job_1011e6936110`, 20:31:43–20:31:54 UTC.
- The existing SoundAnalysis line 319 compiler warning remains recorded.

All owned test drivers and supervisors terminated, and workspace/phase locks were independently probed free and released. No simulator, OCR/model, account, permission prompt, App or external destination was involved.

## Evidence and remaining boundaries

Canonical evidence root:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/pdf-completion-cancellation`.

- `NATIVE-ACCEPTANCE-22.json`: source-qualified seven-plus-two acceptance and raw run identities.
- `GCP-SMALL-CUSTODY-21.json`: 14 verified small records, 223,926 bytes; 242 source/Package entries and 241 Git identities checked with zero mismatches.
- `ROOT-SOURCE-REVIEW-08.json`, independent Personal peer receipts, full production inverse and cleanup-only exact-body proof are retained.
- All failed source checkpoints, raw native logs and original summary receipts are retained.

Actual Mac workspace:
`/Users/m1/builds/hanlin-completion-pdf-completion-a88b616f`.

Actual Mac evidence root:
`/Users/m1/evidence/hanlin-completion-a88b616f/pdf-completion-cancellation`.

The immutable Mac closure has 446 hashed payloads and 53 hashed product files for each of the three phases. `PDF-COMPLETION-CLOSED-18.tar.gz` is 71,092,449 bytes, SHA256 `08a895447efb85cf79f51cf272a015d50c82a282e4c6241134c28b3f6c81eefe`. It remains on Mac1 with the original products. The GCP filesystem lacked room for duplicate archive plus extraction; that failed pre-transfer capacity check is preserved. Only the small authoritative packet was copied to GCP. Prior shared external archive HTTP 403 evidence remains explicit; no successful offload is claimed.

Existing PDF, paging, input-admission and ResourceAccess cohorts were not replayed. Full App, iOS integration and physical-device acceptance remain separate. Historical Wave1 worktrees, native products and original owner evidence remain untouched.
