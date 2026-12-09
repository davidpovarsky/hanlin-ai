# Optional Hanlin system Share fixture restoration

This source change restores the authenticated historical `HanlinSystemShareLab.swift` in the existing `HanlinMiniAppShareUITests/SystemFixtures` directory. The only host-code change is a 74-byte `CancellationError` guard in the original cancellation verification catch. An unrelated error now follows the existing outer failure path instead of satisfying the cancellation-success label. Exact invocation IDs, the successful-result oracle, terminal-winner rules and ordinary Share behavior retain their original source.

The existing SwiftPM test target excludes `SystemFixtures`. No target, package dependency, standalone SDK fixture, runtime, store or host materializer is added. The product README records the optional consumer and the still-unrecovered original app-host augmentation operation.

## Source and review

The expected parent is `0ea778e8f98f528e87e0bb901826d1c5b2a3a496`. The approved source hashes are Package `d2ce9ce9ca4c7c824d4e77fa5dc21a2ec78d691f25b0133a8561f15643f348bd`, host `49b3eefad98e2a08c5a5eec90e88884ec322a3dba0532a7c96c4058486d11ff5`, and product README `8ad848d4f85e89b9a1b42283fad6b5da708b55fcded5732aa04a9ddb1b9d170f`.

[The author report](author/REPORT.json), [whole reversals](author/WHOLE-REVERSALS.json), [literal inverse instructions](provenance/REVERSE-OPERATIONS.json), and [independent source review](peer/REVIEW.json) bind the source. Root accepted this exact source in the collaboration message reproduced in `PROVENANCE.json`; that record is an author-captured authorization, not a fabricated standalone Root receipt.

The proof copies here are an explicit subset of the complete external immutable freeze. `author/MANIFEST.json` retains the original 83-row manifest and does not claim that every historical row was copied into this Git directory. `PROVENANCE.json` lists all selected copies and exact external references. The complete three-path product patch is reproducible from the parent and this commit; its original frozen bytes remain at the recorded evidence locator.

## Historical provenance

The original host is 20,538 bytes, SHA256 `8768ff469b0652ebe7ae416e45e026647d74eec1330e76aad3ec59d4682855ed`. Removing the single guard restores that whole file. The two historical compressed archives already exist in Git at fixed commit `79033c4ff9715d5f3a87acd93fe598d46668a525`; their Git blobs, archive hashes and selected member identities are retained in [archive lineage](provenance/ARCHIVE-LINEAGE.json). Neither archive nor duplicate original host/app/QA/UI source is copied here.

The historical app switch and cached Hanlin fixture support the original optional integration lineage. They do not recover an editable augmentation producer or qualify old cached paths for a current build. The standalone SDK `generate.py` is not presented as the author of that Hanlin augmentation.

## Current acceptance boundary

All 11 original system UI methods remain unchanged and **NOT_RUN** for this restored source. Compilation, current system Share interaction, physical-device behavior and a real following Apple Shortcut action are **NOT_RUN**. The host's `next=20` calculation is arithmetic following its in-process Get call, not execution of a following Shortcut action. Historical successful cancellation receipts remain historical.

The prior Wait source's 10 methods and 19 cases remain **NOT_RUN** and untouched. Exactly one input in the historical A2UI 837-row vector changes: `Packages/HanlinAppExtensionsSDK/Package.swift`. The two new fixture paths are absent from that old vector; intersections with authored14 and standalone SDK44 are zero. No old packet, controller or fixed 1,551-row snapshot is relabeled current.

## Preserved diagnostics

The source `git diff --check` returned 2 for the original host's whitespace-only line 60. The line is byte-identical to the authenticated archive and is retained. Package.swift remains physical mode 0664; Git mode is 100644 and immutable proof copies are 0644.

The first new-worktree sparse-pattern write refused an existing owned sparse file before product writes. Its exact failure and the bounded original sparse-index continuation remain under `diagnostics/`. Earlier metadata/serialization refusals and reviewer inspection diagnostics are retained with their corrections. None is a compiler or test result. No source was rewritten to conceal these diagnostics.

Publication preflight additionally preserves an initial read-only Git threaded-lstat refusal. Its command-local serial-index correction changes no shared config or source; see `diagnostics/PUBLICATION-PREFLIGHT-REFUSAL.json`.
