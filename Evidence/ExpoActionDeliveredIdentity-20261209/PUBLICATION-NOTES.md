# Publication notes — delivered invocation identity

The frozen source manifest `9804a8ac442ae9e80d2dfcfe091e1bb772936dd7c8564bd1c5160a9903ba850d` remains unchanged. Its PENDING peer field and the earlier scope's NOT_RUN fields describe their respective freeze times. Final Node outcomes are in TEST-LEDGER.json and the exact raw receipts; independent source acceptance is in peer/REVIEW.json.

Peer `d753591150e3298e2d1c8138bbdfc26495e1341d5b92570e9449280167101c93` was read in full. All eight durable peer files (six payloads, manifest and transfer) are copied byte-exact. The review did not execute tests or native code.

Baseline: three selected synthetic contract methods failed against the original source. Candidate: one complete original test-file run reported 33 PASS = 17 top-level methods + 16 original nested outcomes, with all previous 13,954 test bytes preserved. This is not Swift/Expo native/device acceptance.

Product-only diffcheck returned 0. Full staged diffcheck returned 2 for raw baseline stdout assertion formatting; those trailing spaces are retained exactly. They are not production source whitespace failures. No evidence was rewritten, compressed or hidden to erase the warnings.

An initial publication-set guard stopped before commit because the repository's original *.log rule omitted four raw logs from a scoped directory add. Only those four exact manifest-bound own files were then explicitly staged. The separate publication diagnostic preserves that event and readback; no source/test/evidence bytes or ignore rules changed.

Root owns integration, canonical source-inventory/regeneration and native acceptance. This branch changes only the original miniapp-actions.ts and its original tests, with exact source evidence. There is no root worktree, PR/main, device, runtime grant or native output change.
