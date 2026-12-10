# Original MiniApp broker audit privacy

This source successor changes only the original broker's generic-error audit outcome to `failure: action_failed`. It retains the existing `failure: ` classification prefix and rethrows the exact original error. No public API, audit event schema, audit store, limit, handler/authorization/validation order, cancellation behavior or typed built-in outcome changes.

## Evidence and scope

The original source at base `3a57178d0739a852b12180ebcb6bd41bfa653d6b` stores `failure: \(error)` in the public, in-memory audit event. This is a source finding. It is not a reproduced production leak, a network-transmission claim, or an executed Swift failure.

The scoped original consumer search and read found tests that inspect success, cancellation, unauthorized, allowed and request identity. It found no consumer that parses the generic error description. The conservative fixed outcome keeps the existing failure prefix. The immutable scope and baseline were captured before product edits.

Only these product files change:

- `Packages/HanlinPlatform/Sources/HanlinMiniAppCore/HanlinMiniAppRequestBroker.swift`
- `Packages/HanlinPlatform/Tests/HanlinMiniAppCoreTests/HanlinMiniAppResponseValidationTests.swift`

The original broker is still the sole engine and audit store. The existing executor's separate fixed action failure is a reference only; no executor code is copied or changed.

## Authored regression boundary

One new Swift Testing method has six combinations: preparation, handler and response validation, each with timed and untimed execution. Its immutable synthetic marker error exercises the original registration/request path. It requires the same error object to reach the caller, the original description to remain available there, exactly one audit event with the request's identifiers and payload byte count, a fixed audit outcome, and no synthetic marker in the serialized audit events. Guards also reject an erroneously reached handler or validator.

All eight original methods / thirteen expanded cases are byte-identical. The candidate contains nine methods / nineteen expanded cases. These are authored counts, not executed outcomes.

## Validation status

- Whole broker reverse: exact original bytes after reversing one outcome literal.
- Whole test reverse: exact original bytes after removing only the new fixture and method.
- `git diff --check`: exit 0.
- Changed tracked product paths: exactly the two listed above.
- Baseline Swift: **NOT_RUN**.
- Candidate Swift, including all six new cases: **NOT_RUN**.
- UIKit, WK, simulator, device, Swift compiler, native gate and CI: **NOT_RUN** for this cut.

No Swift compiler is available on the GCP source host and no native execution was authorized for this work. No replacement harness, compiler installation, Mac call, fixture rebuild, or old test replay was used. Static reversal establishes scope preservation, not Swift compilation or runtime behavior.

## Ownership and preparation history

The new isolated worktree and branch are recorded in `WORKTREE-SETUP.json`. The original inbox ownership announcement is retained. Root owns integration and native acceptance.

The first sparse-worktree setup assertion found that `--no-checkout` had left the new index empty. Its exact error and state are retained outside this compact immutable cut. The new owned index was initialized from its unchanged HEAD with `git read-tree -mu HEAD`, honoring the three-path sparse selection; status was then clean and the two original file hashes matched. No product edits existed at that point. No other worktree was modified.

## Integration handoff

Root should preserve the exact one-line source delta and the authored regression while using the original impact mapping and native gate for later execution. This evidence does not transfer earlier source, Node, Swift or native results onto the new broker source.
