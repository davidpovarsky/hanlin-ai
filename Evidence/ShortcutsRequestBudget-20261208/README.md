# Prepared Share request admission budget — source candidate

This candidate extends the original `HanlinScriptExtensionStore`. It is **source-only**. Its 14 test methods / 27 expanded cases have not run.

The separately frozen `af437518` store-backed request-file candidate and its native11 fixture are unchanged. This candidate requires its own native qualification before integration.

## Scope and limits

The accounting scope is **one installedPackageID across all of its generations**, and only new unique prepared-request artifacts admitted through the new method are charged. The default byte limit comes from the original App Intent execution policy: 1,048,576 bytes. The reservation map's 4,096-entry limit and 1,048,576-byte encoded metadata limit reuse the original canonical HanlinValue limits. A host can pass an explicit byte/count budget; no foreground budget is silently substituted.

Existing verified identical bytes may be reused with zero additional charge. The original generic artifact writer is unchanged and is outside this admission guarantee. A concurrent generic publisher can cause conservative over-accounting of an identical artifact.

## Transaction and failure behavior

The original cross-process transaction lock covers metadata validation, reservation and the original content-addressed artifact writer. Reservation metadata contains canonical artifact references and byte counts; it does not contain another copy of input, commands or results. The original sorted-key encoder and protected atomic write options remain the persistence mechanism.

A reservation is committed before the artifact write. A failed write or cancellation after that point leaves its reservation in place. An exact retry resumes that reservation instead of charging twice. A new request cannot spend those reserved bytes.

A schema-only initialization marker is a sibling of the ledger directory inside the original package directory. A missing marker, directory or ledger when another witness remains is ambiguous and fails closed. An interrupted first initialization may therefore require deliberate future host reconciliation. There is no automatic reset, repair or purge.

Preserving canonical accounting metadata is an explicit assumption. If an external actor deletes BOTH the marker and the entire ledger directory, first use and lost accounting cannot be distinguished without another authority. This candidate does not claim tamper-proof quota or sudden power-loss durability.

## Privacy and storage limitations

This is admission control, not deletion or erasure. Expiry, uninstall, original inbox copies and original invocation receipts retain their existing behavior. The reservation byte sum does not measure filesystem block allocation, generic programs/resources, snapshots, legacy files, every installed package combined or the whole device. Artifact retention and eventual input erasure remain an open product policy.

## Tests and original behavior

The candidate authors meaningful real-store tests for competing admissions, identical reuse, generation/installation scope, corrupt metadata, partial initialization and a real filesystem write failure followed by reopen/retry. All are **NOT_RUN**.

Legacy request filename, JSON type and wire schema are unchanged. There is no queue entry or receipt at Prepare time. No source from the previously qualified system fixtures is overwritten, no simulator is used, and no unique user artifact is deleted.

## Candidate02 bounded existing-artifact reads

Root source review found that the new admission path knew the exact expected byte count but called the original unbounded public verifier. The successor shares the original verifier body through a private optional limit and passes the exact count for both admission reads. The public verifier retains its signature and nil-limit behavior. Two new expected-reference oversized-file fixtures assert artifactTooLarge and unchanged or absent accounting; they are NOT_RUN. Candidate02 retained a separate writer-side existing-file race, preserved in its archived proposal and source review; candidate03 closes that prepared-artifact read path as described below.

## Candidate03 writer-side bound

The prepared path now passes the same exact data.count to a private overload of the original writer. If a file appears between the initial lookup and the writer existing-file check, that check uses the original bounded nofollow reader. The original public writer delegates with nil and keeps its prior behavior. Both oversized fixtures additionally assert the legacy public integrityMismatch outcome before asserting the prepared artifactTooLarge outcome. No deterministic mid-check race injection seam exists in the reviewed original source, so no race execution or new test infrastructure is claimed. The source call-path receipt covers all three prepared-request artifact read sites; original program/descriptor reads are outside this new artifact admission boundary.
