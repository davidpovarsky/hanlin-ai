# External MiniApp callback generation fence

This source change binds both callbacks created by the original load path to its load generation and immutable invocation ID. A callback retained from a cancelled or closed load cannot act on a later load of the same invocation. The existing direct entrypoints, attachment checks, cancellation policy and exact-byte result conflict/idempotence rules remain unchanged. Origin checks run before effects and the original result transaction; no new check reclassifies a winner after it has been saved and source opening has begun.

The lifecycle and callback construction helpers are used by the actual production load method. The seven appended XCTest methods retain and invoke those production-created callbacks with the original store and source-open seam. All 12 original methods remain byte-exact. **All 19 authored Swift methods are NOT_RUN.** This publication establishes source custody and review, not Swift compilation, native engine, WKWebView, UI or physical acceptance.

Base: bf19614c6929aab47ded99d29e50d984379b45d6.
Frozen source manifest: 227186fb1c0240c749cc6ea8861d6a6c85c683d923c55a2d278fa7437e349064.
Independent implementation review: cf78879becce7ea10b1312f4a8be7727e1c80f23907a9fd6cfef607ecc47842c.
Root accepted the exact source and authorized one local source/evidence commit; root retains combined integration and public publication.

FrozenSource/ preserves all 23 payloads and their manifest. Peer/ preserves all 10 independent review files, including the original reviewer diagnostic and transfer receipt. IMMUTABLE01-READBACK.json preserves the earlier frozen observation. Earlier NOT_COMMITTED or PENDING fields remain historical records, not rewritten present-state assertions. SOURCE-COPY-MAP.json records the exact bytes and physical modes of each copy.

The initial empty-index setup failure remains in FrozenSource/WORKTREE-SETUP-INITIAL-DIAGNOSTIC.json. Its full 2,720,439-byte status is retained at the exact GCP path/hash in PREPARATION-DIAGNOSTIC-REFERENCE.json; it is referenced rather than duplicated in this compact publication. No failure is removed or reclassified as a test result.

The session is one of the frozen A2UI837 inputs; its candidate hash differs from the original 2c76 input. Neither changed path belongs to the 14 authored overlays. The original packet/controllers remain unchanged and require a separately reviewed future source reconciliation. This commit does not refresh or qualify them.

Existing working product modes remain 0664; Git records 100644. Copied frozen evidence retains its original 0644 modes. Product diff checks and any raw patch-context whitespace warnings are recorded separately without editing the raw evidence. No test, helper, generator, Mac, root-worktree or public-ref action is part of this publication.
