# Legacy Wait stored-cancellation correction

This is the Root-authorized two-path source cut from e89f12cd52755bafe3873d4547c133de5a153f7e. It changes the existing HanlinAwaitInvocationResultIntent only so a stored cancelled receipt throws CancellationError, matching original Get and Run classification.

The internal static waitForResult(_:from:) contains the real original command lookup, expiry, polling and String projection. perform calls it and still owns UUID validation, default App Group store creation and the original result/Snippet wrapper (HanlinInvocationSnippetIntent). Public signatures, openAppWhenRun=true, localization, text/data-base64/canonicalJSON, default86_400 lifetime, success-before-expiry and100ms polling remain unchanged. No cancellationRequested check is added to a successful result.

Original8 test methods/15 expanded cases and all helpers are byte-exact. The two added methods provide4 authored cases: actual queued cancellation with an independent successful UUID, and three successful text/data/JSON projections after requested cancellation and a historical expiry. The latter use original model/store now parameters. No test sleep or clock override is introduced.

All10 methods/19 authored cases are NOT_RUN. No Swift/compiler/test/generator/Mac operation, commit, push or native acceptance is claimed. PRODUCT-DIFF-CHECK is a Git whitespace check only.

SOURCE-REVERSE-OPERATIONS.json restores the whole original source with3 exact substitutions. TEST-REVERSE-OPERATIONS.json removes the single appended test span to restore the entire previous test file. EXTRACTION-PROOF normalizes only the new cancelled branch and return wrapper; the whole old wait body matches. Source/body preservation is not compiler acceptance.

Membership remains0 in authenticated837/14/SDK44. P's separate1551 metadata is fixed9d0 and contains both paths; its Get test precedes e89, so it must not be relabeled as current. Root owns integration and future source-vector accounting.

Owned worktree physical modes are0664; newly frozen copies are0644 and Git mode100644. These are recorded distinctly without permission changes. The audit's prior transport/projection diagnostics remain in its immutable source evidence.

Sole independent reviewer: /root/shortcuts_source; Root integration/review. Budget:16MiB owned metadata/source disk,128MiB metadata RAM.
