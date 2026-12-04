# APPLE285-R1: bounded original Tabular and Cloud snapshots

## Source and ownership

This correction is based on frozen public source `de389c769910d6bd6a73ecabbb1219f67c753ef5`, independently of later Network, PDF, Media, Haptics, Photos, and Speech input leaves. Original PRO03 returned the three exact caller defects to the existing Apple source owner in Asana task 1221156973891604, story 1221165235993100, and reaffirmed them in Apple master story 1221166545488634.

Only three production files, one new test file, and this document are changed. The original ResourceAccess blob `bfefe7e1330fe0bd3eb6a9ead062a77cce165871` / SHA256 `ee995fb6264f6a021a51c51ff35c68f71754e72acae334f2ac4c2f34e71941a5` remains unchanged. Existing test sources and public request/response contracts are unchanged.

## Correction

The original callers checked the size after an unbounded private copy. Each now passes its existing declared limit into the original coordinated snapshot before any copy:

| Original caller | Existing limit | Preserved public error |
| --- | --- | --- |
| `HanlinAppleTabularService.frame` | `HanlinTabularLimits.maximumInputBytes` (8 MiB) | `tabular_input_byte_limit` |
| `HanlinAppleCloudService.stageAssets` | Host collection's `maximumAssetBytes` | `cloud_asset_size` |
| `HanlinAppleCloudAssetExportNative.copy` | Its existing `maximumBytes` argument | `cloud_asset_size` |

Only `HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded")` is translated to the corresponding existing family error. Cancellation, non-file authority, coordination, native filesystem, and unrelated errors propagate unchanged. Existing post-copy checks remain as additional validation.

The unchanged shared helper checks the opened regular-file descriptor, creates an exclusive private destination only after admission, reads bounded chunks with one lookahead byte, and removes an incomplete destination on failure. Existing security-scope acquisition, NSFileCoordinator, snapshot cleanup, output staging, exclusive final rename, and acknowledged output behavior remain in their original implementations. No model-supplied path or budget authority was added.

The stateless `stageAssets` method and its result type are now module-internal; the method is static and the existing `modify` caller invokes `Self.stageAssets`. This permits direct verification of the actual staging path without constructing a Cloud container or contacting an account. No actor state moved, no public API was added, and the original mutation/submission/receipt sequence is preserved.

## Focused native verification

The new serialized `HanlinAppleBoundedSnapshotRegressionTests` contains 13 methods / 19 planned executions. The source-qualified gate must report actual counts and results; authored cases alone are not acceptance.

- A real, exactly 8 MiB CSV is decoded by the original Apple DataFrame into one row and eight columns. Every generated scalar remains below the existing scalar limit.
- Actual oversized file URLs and in-memory inputs retain the Tabular and Cloud family errors.
- Actual Cloud asset staging copies exact-limit file/data inputs to call-owned snapshots, then removes them using the original cleanup.
- Mixed valid/oversized Cloud resources leave no snapshot after failure. The original Set iteration order is not assumed, so this case does not claim which asset was staged first.
- Real CKAsset values export empty and exact-limit local files through the original coordinated output path. Output bytes and source bytes are compared.
- Oversized CKAsset files leave no destination or staging output. Cancellation stays CancellationError. An existing output is preserved and its original Cocoa file-exists error remains observable.
- Non-file URL rejection is exercised at the original resource admission boundary without fetching a URL.

The runner supplies one newly created, owned process TMPDIR. Snapshot before/after checks are confined to that process's temporary directory; fixture directories are UUID children. Cleanup never targets another agent's resources. Receipt lines record source hashes, native byte counts, actual committed outputs, and zero residual resource snapshots after the corresponding assertions.

This gate uses the complete original four-module production closure and only the new suite. Old Tabular, Cloud, ResourceAccess, Speech/model, App, and SDK cohorts are not replayed. No CloudKit account, entitlement, network request, record write, sharing operation, permission prompt, simulator, or physical device is involved. A local CKAsset/file result does not establish live Cloud service acceptance.

## Evidence

Canonical evidence directory:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/apple285-r1/`

Ownership proof `OWNERSHIP-FINAL-01.json` SHA256 `5f18c93ff10dc6e0b3734f7467828953642b2f38bbdc19cc8d2a108f914f77c7`; root allocation `ALLOCATION-01.json` SHA256 `082094c6bd1b028efe8973d5072eb91caeee5f7b1535d5a7007d8a3f38f64238`. Missing worktrees remain explicitly unknown; the allocation also relies on the original owner's direct retained-ownership handback and current exact source/process/peer checks.

## Actual native result — 4 December 2026

Frozen tested source: `acdbf721f836e55a499cc1ae0fa9bf0e1d568464`; tree `8f933d419ab562c78f4d539b7bf66558d8dd13d3`. Job `job_411b66930a19` started at 13:23:48.066519 UTC and ended at 13:24:33.941950 UTC with exit 0. The actual original macOS gate passed **13 methods / 19 executions, zero failures and zero skips**. This documentation-only successor preserves all four tested Swift blobs.

The complete original four-module closure contained 208 production/resource files and this one new test file. All 209 hashes and the qualified Package.swift remained unchanged. 205 identical files were copied read-only from closed prior source profiles; only the three corrected production files and new test file required transfer. No old suite was replayed.

The exact 8,388,608-byte CSV produced one native DataFrame row and eight columns; its unchanged SHA256 was `10e8adf1fa2cf78ebe4e1b06f9af97b9a3a65dfd92f2ba86278c0edf3a3c7b5a`. The 8,388,609-byte file and data overflow cases returned `tabular_input_byte_limit`. Real Cloud staging admitted eight bytes and rejected nine with `cloud_asset_size`. Actual CKAsset exports committed zero-byte and eight-byte files with source/output hashes equal; nine-byte rejection left no output. Cancellation, non-file authority propagation, mixed asset failure, and existing-destination preservation passed their actual assertions.

The runner used `evidence/native-tmp-8379f98a128a48a3bb5e8970a93d044c` as its process TMPDIR. Its recursive post-run resource-snapshot/output/fixture residual list was empty. At 13:25:58 UTC both owned PIDs 17081 and 17088 were absent, the owned workspace and package locks were independently acquired/released, and the original managed lease was terminal. No foreign process was signaled.

Qualified receipts:

- Native log SHA256: `c327f8b872d4791765ca814b02abd90521450cc614bf9dce2766834571635a6c`.
- Native source manifest SHA256: `8ecc9bf18afce8e102f6a75cac533f446683373a312841d7a837be7f9c5b5ce7`.
- Qualified Package.swift SHA256: `064139b9b32dd2d0b6b8ccac7aadbc3d762dcf516b1ed4ede1f8d9d478c2eaa9`.
- Actual test executable: 33,220,960 bytes, SHA256 `5a52ab5b90c0ebb2b143aaf2f9b6da44280ac44233f6fcaabf84ecf8678d9a4c`.
- `NATIVE-CUSTODY-VERIFIED-01.json` SHA256: `11278f266a70f8d0c3a9b37c58ad20ac362bafc0c39a6e4f7dca93957def0ec2`. All 14 original evidence files were expanded on GCP and independently rehashed.
- Custody archive `APPLE285-R1-acdbf721-CUSTODY-01.json.gz`: 71,715 bytes, SHA256 `2c7bff059d2be02e5d02d78daf018053e01b9715db45bd294de2d4c2f39c6312`.

The log retains the unchanged SoundAnalysis weak-capture warning and the original focused-package excluded-README warning. Neither was edited or silently omitted. The earlier source-read transport failures and truncated census output are preserved in ownership evidence; they were not native failures.

These results qualify the three changed original local resource paths. Live CloudKit account/network/record operations, iOS compilation of this leaf, full App/SDK integration, physical-device behavior, and release remain separate, unclaimed gates. Original PRO03 owns consuming this narrow correction into its frozen source composition.
