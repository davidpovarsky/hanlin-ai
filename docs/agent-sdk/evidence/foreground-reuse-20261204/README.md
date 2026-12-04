# Original foreground proof source-count correction

The original current foreground input closure contains exactly 46 files. The prior reuse validator still required 35 and wrote 35 into its restore receipt. Production changes are only those two numeric literals; source membership, content hashes, raw trace, compiler, platform, runner, case count, archive and source-lineage guards remain unchanged.

The fixture retains exact original bytes from GitHub run 47237753102, artifact 15791077381. The complete original artifact had SHA-256 982f4532bc64e9da06d87c8a29cb3f0908d6de4f3f61f9cd907f7041e4887998 and size 81,054,694 bytes. The committed subset preserves 21 exact members and has SHA-256 0cff77258fc304cdc3302b8d3057100087405e5038198a108be7c3c8a6f2c1d2. Its original Windows custody JSON keeps its original CRLF bytes.

## Actual validation

- Original helper, new authentic fixture: 23 Python methods ran; 8 failed and 1 errored, exposing the stale 35-file predicate.
- The two-literal correction: 23 methods passed, zero skipped, in 0.991 seconds.
- Every original 21 method remains; two new methods reject extra reported source and physical missing/extra current membership.
- The independent read-only review authenticated the original artifact, all 21 subset members, raw 53 unique successful cases, and the exact production diff.

RED.json, GREEN.json and the raw logs record the actual commands and results. The earlier FOREGROUND53-CURRENT-SOURCE-JOIN.json remains unchanged: its historical SOURCE_JOIN_MISMATCH status describes the old cardinality failure, not a differing source blob.

## Acceptance boundary

This is an offline execution of the original Python proof validator on Google, using the authentic recorded original platform/compiler parameters. It is not a native test rerun, a new target-platform/compiler qualification, a successful aggregate workflow, a runtime preparation, a catalog publication, or an application build. The actual next hosted workflow must still pass the unchanged live compiler/platform/source/lineage and run-status guards. Its source ref must contain this change before selecting the old foreground proof. No assertion of shipping, device, TestFlight or signed-App acceptance is made.
