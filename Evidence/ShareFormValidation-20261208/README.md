# Share Done: original Form validation

Share Done now checks the original native Form rules after the exact input acknowledgement and before returning values for terminal confirmation. The original editable draft may already have been saved by its state ACK. Invalid fields remain available for repair and retry, with no renderer reload or terminal write.

The original NativeRuntime validation loop is reused by both Form submission and this explicit Done boundary. It retains lang-core1.1.1 required/min/max/length/email/url/numeric/pattern behavior and selection defaults. No additional rule engine, parser, state store, result queue or action dispatcher is introduced. Validation does not submit an action or invoke a tool/mutation.

## API and ownership

The new public overload is `OpenUICommitScope.commitPendingChanges(for:validatingFormRules:validating:)`. The original `commitPendingChanges(for:validating:)` remains ACK-only. Share is the only caller opting in. An unsupported validation reply cannot authorize Done; React's default ACK-only behavior is unchanged.

The current renderer generation, edit sequence and encoded state must match across the forced ACK. Existing scope membership/deadline, mount/profile/invocation/revision checks and cancellation/terminal-winner authority remain with their original owners. Standalone fields keep their existing edit semantics. See ARCH-API-DELTA.json for the exact dependency and owner boundary.

The original asset producer generated bridge9622f65f and manifest5885a97a. All seven other asset files, dependency locks and upstream amendment stayed exact. The original coherent resource tuple list gains this pair; prior tuples and mixed-pair rejection remain. The original reachability producer and SDK authoring docs now describe Form-Done support truthfully while preserving source-only/E2E-false status.

## Validation and preserved failures

The baseline on unmodified289b failed because the old bridge returned no Form-validity result. Its earlier cold setup timeout is separately retained; no test result or cause was invented from that timeout.

The directly affected original JS run reported51pass/1fail out of52. The failure was a new fixture using null where the original Form schema requires Buttons. The fixture was corrected to Buttons([]), a parser-success assertion was added, and that one case passed. The original bundled-JSX case was rerun once after asset generation and passed. The remaining50 passing cases have exact executable source and test-body identity, proved by FINAL-COVERAGE-WITNESS and REUSE-REVERSAL. This is combined52-case coverage, not a fresh52/52 suite run.

Coverage includes untouched required fields; exact and outside numeric/length bounds; numeric versus string values; multiple named Forms; invalid→repair→retry; ordinary ACK-only commit; delayed ACK with edits, replacement, disposal or same-sequence state changes; original selections/defaults; and local Set repair without host actions. Three original capability/source-boundary tests passed, as did original reachability generation/check and diff validation.

A separate source review found a new Swift test's error-value matcher required Equatable. Candidate02 changes only that matcher to the existing exact enum catch pattern; other errors still fail the throwing test. Candidate01 and this finding are retained. No native compilation was performed.

## Acceptance boundary

The authored commit-scope and mounted Share tests, Apple package compilation, real WKWebView/UIKit execution, system Share return, next Shortcut action and physical acceptance remain NOT_RUN. Historical af437, Source59 and Lower evidence does not qualify this changed source.

Source files are versioned in this commit; SOURCE-MANIFEST pins the frozen19-file candidate. AUTHORED.patch is the reviewable delta. Raw contains original logs/receipts including failures. The full generated-artifact patch and frozen original/source copies are durable at the GCP candidate paths recorded in SOURCE-MANIFEST, rather than duplicated here. Root owns integration; this branch authorizes no main merge or release.

## Independent source review

PEER-REVIEW.json records the complete candidate03 source/evidence review by /root/presentation_sdk, with no blocking finding in its source scope. Both earlier test/docs findings are retained and closed. The reviewer did not replay tests or perform Mac/native actions; combined50 retained +1 corrected +1 fresh bundle is expressly not a fresh52-case run.
