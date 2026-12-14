# Versioned comparator exit-status successor

This is an additive copy of the archived original comparator, with its reviewed 62-byte final exit-status statement. It preserves the complete original source prefix. The new statement runs after the existing summary write and flushed print: a computed `PASS` exits 0; another computed status exits 1. Existing exceptions still propagate.

## Original evidence

The original remains [`commands/run-functional-checks.py`](../../commands/run-functional-checks.py), observed at commit `33098916f9950d27d4c47991b91074d57b3c166e` and Git blob `cc15f55c9d7f89a28d07ce0ba6dfa1afc7014e93`. Its 8,106-byte SHA-256 is `e261ef90485dc8795d580be11d035e37a059431adae6a624daca5e71b69e90b2`. The historical MANIFEST, archived commands, reports and raw results remain unchanged. These successor files are separate additions and are not represented as historical MANIFEST members.

The corrected file is 8,168 bytes, SHA-256 `6b632b9cb95b3aec5e2344a4c78dca390e1fbf1319589700509df1bd5918a3f9`. The adjacent 301-byte patch is the exact retained source delta. `source-review-reference.json` identifies the closed independent source review and binds the separately completed narrow regression.

## Execution remains unbound

The source deliberately retains historical `ROOT = /Users/m1/builds/hanlin-linux-ish-comparator-ff770f81`. It must not be invoked against that old workspace or evidence. Full execution requires separately selected fresh paths, exact binary/rootfs/interpreter inputs, resource admission and lifecycle controls. None is bound by this publication proposal. A separately maintained active producer was not established by the bounded original-source assessment.

The narrow two-process regression completed once on 2026-12-11 at 02:33:29 UTC. On the same eight retained observations, the original finalization tail exited 0 and the corrected tail exited 1. Both produced the exact original 771-byte failed summary and identical 707-byte stdout; stderr was empty, with no timeout or retry. The [independent saved-result review](tail-regression-result-review.json) records the exact hashes and timing spellings.

Only the finalization statements after the excluded `main()` call executed in two finite Python processes. The success-summary branch and other result arrays were not exercised. The historical seven PASS and one FAIL remain unchanged. The `guest-exit-error` failure (expected 7, observed 0) is not repaired by this parent-exit correction.

These files activate no workflow or runtime, add no guest checks and establish no engine performance, physical-device, integration, distribution or custody acceptance. G0, G1 and G6 remain open.
