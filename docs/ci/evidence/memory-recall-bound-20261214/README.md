# Bounded original memory recall — 2026-12-14

## Product change

The original `APIManager.retrieveMemory(keyword:)` returned every ranked memory and both original system-prompt builders inserted that complete output. A large authorized store could therefore grow recalled context without an output bound.

This change keeps the existing store, authorization, ranking, stable ordering and double-newline separator. Selection now includes at most **8 complete records** and **16,384 UTF-8 bytes, including separators**. It trims the same surrounding whitespace as before, skips records that do not fit, and can include a later complete record that fits. If no record fits, recall contributes no memory text. Stored data remains intact. No fact, sentence or Unicode sequence is cut.

This is an explicit conservative output policy, not provider-specific token accounting. It does not bound the store read/ranking work or implement semantic recall, deduplication, source IDs, migration, import/export or full context admission.

## Exact sources

- Product integration base: `644dd0e940cb23805c8bccf1d208077777a04450`.
- Baseline: `82f662b0372b5977eec5a322673947b623648d68` adds only the expanded original-method fixture/runner; product retrieval remains identical to the integration base.
- Fixed product: `19c904b7844e538b96f8d930ae61f26f97ed3ee7`.
- Baseline complete retrieval method SHA-256: `a8b73286d677e5b818cea9754ef5af6bf1b38da110dc84a1d9eb929e70850599`.
- Fixed complete retrieval method SHA-256: `2c2b6e406604729b5be2ac74d7bd1c8f5d86b98c45d37a157621897fe247abe7`.

## Actual native execution

Mac2, arm64, macOS 27.0, Xcode 27.0 / Swift 6.4. The isolated closure contains the complete original retrieval method extracted unchanged from the specified product source, with explicitly synthetic store/access boundary types. The runner neither copies nor reimplements the ranking algorithm.

- Baseline compiled successfully: **7 expected bound failures, 6 compatibility passes**.
- Fixed source compiled and ran: **13/13 EXECUTED_PASS** at 17:43:37–17:43:38 UTC.
- Cases cover eight-record selection, exact UTF-8 boundary including separators, Hebrew/emoji, oversized records beside a valid record, fitting a later whole record after a skipped one, no eligible whole record, original whitespace trimming, stable ranking/separator, public error projection, post-read denial, initial denial with zero reads, allowed read and empty query.

The five previously accepted error/access cases were rerun because this same production method changed. The unrelated formatter and Native UI suites were not rerun.

Raw logs, commands, input hashes, generated-method hash, source revisions and observed results are in `baseline/` and `fixed/`. Host admission and completion measurements are included separately.

## Limits and ownership

No live user data, provider call, export archive, credential, SwiftData migration, signing, Simulator or TestFlight operation was used. Actual SwiftData/consent authority, production memoryConfig resource, provider token budgets, upstream recall quality, the Memory07 100-case matrix and full app/device acceptance remain OPEN.

Scope was coordinated with the active Core owner (native message `msg-cc3dfc27e4cf4db7824683d1c2d59558`) and Matan approved the explicit local output policy. No MemoryArchiveView, Shortcuts PR90, new public helper/store or SDK contract was changed.

Asana: https://app.asana.com/0/0/1221442753288510/f
