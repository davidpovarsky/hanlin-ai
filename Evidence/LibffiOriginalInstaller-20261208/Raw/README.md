# Original Libffi installation repair

The clean source contains Libffi's tracked Info.plist and four headers but no library binaries. The original installer rejected that existing unmanaged directory. The actual Mac original verifier failed on a missing library, and one new installation test reproduced the original refusal.

Candidate01 extends only the original installer. It accepts an exact pristine Git-tracked Libffi subtree, checks every existing file and directory against the staged verified archive, rejects missing/extra/dirty/mode-changed/symlink entries, and then uses the existing backup/rename/rollback/receipt path. No other target gains an adoption exception. Existing tests remain byte-for-byte intact, with one added test class.

## Observed validation

- Original baseline: 1 method ERROR at the documented unmanaged-directory refusal; retained raw evidence.
- Candidate: 9 methods PASS, zero errors/failures/skips. The raw recorder observed 17 passing subtest callbacks and 4 nonparameter methods, giving 21 leaf executions. These are protocol tests using actual Git/files/ZIPs, not native runtime tests.
- A separate actual published Libffi ZIP (52,120 bytes, SHA256 6a50e1bc7fb52c15372278b54e721e4f22887a50ba7bdd9bf93bb6c3507795cf) passed original checksum/extraction/slice verification. All five original files matched bytes/modes.
- The candidate original CLI installed that genuine archive into a disposable GCP Git fixture, verified both catalog slices, preserved all 23 fixture source files, and correctly reported the other fourteen targets missing. The fixture's own Git SHA is recorded separately from the Hanlin source revision.
- Original Mac Libffi directory modes were read as 0755; installer there remains the old fad044 source. Mac S1 source47b3 remains unchanged.

## Limits

This proves the narrow installer correction and its rollback behavior under an injected staged-rename error. It is not S2 installation on the Mac, all15 artifact acceptance, package resolution, compilation, simulator execution, or a release. Single-owner source/installation remains required; no new cross-process lease/transaction is claimed. Source commit publication and root intake are separate receipts.
