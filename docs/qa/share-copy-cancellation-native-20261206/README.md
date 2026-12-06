# Original Share file copy cancellation: native acceptance

Production source `a6d197116e31a249807ed468df7763ae15bea0f6` passed only the four new `HanlinShareFileCopyCancellationTests` methods on native macOS at 2026-12-06 19:03:51 UTC. The original four-target package retains 69 source inputs; the source manifest and unmodified actual receipts are included. Compilation took 9.91 seconds; the four Swift Testing cases took 0.053 seconds. Group 54085 was empty in two complete original libproc reads with positive controls.

The cases cover cancellation before output creation, real partial-copy cancellation with partial-file deletion and late-completion rejection, completed-copy retention after later cancellation, and the real NSItemProvider complete-file route. The production copy uses its original regular-file, O_NOFOLLOW/O_EXCL, hashing, security scope, close and unlink lifecycle. Cancellation is cooperative at its existing chunk boundaries; no new quota or syscall interruption is claimed.

This is partial acceptance for the file-copy lifecycle. It does not accept iOS UIKit, the complete app/extension, account/history/permissions, or physical-device/system Share UI. No previously qualified Share methods were replayed. The original nine/ six/ eight/ nine case receipts remain separate.

The measured admission preserves the original native runner and exact test scope; unrelated jobs do not form a count-based ceiling. Memory pressure, swap observations, actual process limits and workspace/cache ownership are recorded. All evidence is bound in `QUALIFICATION.json`.
