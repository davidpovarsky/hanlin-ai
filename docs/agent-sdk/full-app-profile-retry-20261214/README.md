# Full application profile regeneration remains retryable

The original installer generates a full-application profile twice: once to select its source closure, then again after those sources have been materialized. Only the first generated hashes were saved before validation. If validation failed after the second generation, the receipt still described the first outputs and the original edit guard rejected a legitimate retry as a manual edit.

The correction persists the second generated output hashes immediately after generation, before closure validation or subsequent resource checks. It does not mark the installation successful or weaken manual-source/edit validation.

## Actual focused verification

Source baseline: b2ed066e296a320ec74d61c807d43b4c16a3c7dc. Two new tests run the original installer with real local Git, the existing test generator extended for a source-sensitive application manifest, and actual SwiftPM manifest evaluation. Only the following validation failure is injected. No remote dependencies or provider calls are used.

Baseline at 2026-12-14 16:58 UTC: one failure (stale generated-output hashes), one pass (later manual edit protected). Candidate at16:59 UTC: both pass. The retry case completes a subsequent install and original --check equivalent; the negative case preserves a user's manual profile edit.

Mac1 M4, macOS27.2.1, Python3.12.16, Xcode27.0/Swift6.4. Exact commands, source hashes, exit codes and raw logs are in baseline/ and candidate/. Baseline preflight is retained. No previous accepted test suite was repeated.

This is SDK installer behavior on synthetic local repositories. It is not a build or native acceptance of the Hanlin application. Failures in unrelated later phases and full transaction rollback are not claimed. Original PR81 and PR93 source is retained unchanged outside this narrow install hunk.

Matan V5: conv-4b467304f2a443edb800c531ec62f34a.
