# Prepared artifact leaf input-kind source correction

This source-only cut adds the existing O_NONBLOCK operand to the final component opened by readArtifactWithoutSymlinks(ref:maximumBytes:) in HanlinScriptExtensionStore. The private reader already rejects anything except a regular file after opening its descriptor. The new operand makes that existing leaf open use the established nonblocking pattern before the existing descriptor check.

The production diff is one operand, 0 to O_NONBLOCK, in the final-leaf arm of the existing conditional. The root and every intermediate component retain O_DIRECTORY. All other store bytes are unchanged: O_NOFOLLOW, descriptor closure, fstat/type/size checks, bounded reads, path and digest identity, errors, quota accounting, cancellation, writers and public APIs. No parser, store, validation engine, schema, queue or dependency is added.

## Ownership and provenance

The isolated branch hanlin/prepared-artifact-input-kind-20261209-3be487f3 starts at published ca1db73d3f93da56edf1f110700d39958755c902. Root authorized precisely this leaf correction and focused coverage in the existing test target. P and Source reported no overlap; the original inbox records msg-1b9784bfc5734d48bb5c027cbd14fa46. Existing root trees, the delivered-ID commit5873, consumed native fixtures and retained native outputs are untouched.

CURRENT-READSET.json binds the frozen pre-authorization readset to this actual base and records the four callers. The old readset remains historically read-only; its false authorization field was not rewritten.

## Four existing callers

| Original caller | Existing read bound |
| --- | --- |
| storeArtifact existing-file verification when maximumBytes is supplied | Original prepared-request data.count |
| loadVerifiedArtifact | Original optional maximumBytes, after its existing URL regular-file preflight |
| preparedRequestReservations marker | Original expectedMarker.count |
| preparedRequestReservations ledger | Original canonical maximumPayloadBytes |

The generic storeArtifact branch with maximumBytes nil continues to call Data(contentsOf:) exactly as before. This cut does not claim to change every file operation or impose an I/O deadline on ordinary files, providers or the whole store.

## Focused authored coverage

One new parameterized method, directoryAccountingLeavesAreRejectedWithoutChangingRetainedRequests, contributes two authored cases: marker and ledger. Each uses the original private Fixture and public request-file path, creates an ordinary retained request, then substitutes a private directory with a sentinel at one accounting leaf. The expected existing error is invalidArtifactReference. Assertions preserve the rejected directory, the other witness and retained request bytes, and require no new artifact, queued command or receipt.

The test then restores only its private fixture's saved ordinary bytes. Reusing the retained request under zero additional budget must still work, while a new request must still exceed the existing one-artifact charge. This makes the assertions about input-kind handling and accounting preservation concrete without a live extension or special-file scenario.

All original 25,095 test bytes and their 14 methods / 27 authored cases are preserved exactly. The candidate has 15 methods / 29 authored cases. Baseline and candidate Swift tests are NOT_RUN. The new directory cases are contract coverage; they are not claimed to distinguish old and new timing behavior. No FIFO, live blocking path, Darwin hang scenario, alternate harness or compiler installation was run.

## Evidence and limits

REVERSAL.json and SOURCE-CHECKS.json record byte-exact recovery of the whole original production file and test file, unchanged four callsites and exact Git diff. Product diff-check passed. These are source comparisons, not Swift or native acceptance.

TEST-STATUS.json lists the original and added method/case accounting. Swift/Darwin, Share/Shortcuts and original native gates remain separate. The source-order finding and this fix must not be described as a reproduced production hang or accepted native behavior.
