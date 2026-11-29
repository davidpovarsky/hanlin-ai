# Original90 NativeScript Share terminal failure

## Finding

The original Release test reached an actual failed/actionFailed/attempt1 terminal receipt in iteration0 and failed after0.975 seconds. It did not exhaust the original120-second receipt wait. Two original result assertions failed; the second-session path was not reached.

The retained callbackPhase is a best-effort last scalar which the test resets to awaiting-owned-callback at submission. It is not callback history, registration evidence, or proof that a callback never ran. The single foreground runtime-start sequence and later shutdown do not establish a subsequent headless start attempt.

## Lost observation

The original queue executor intentionally converts unclassified errors to failed/actionFailed without persisting arbitrary error text. The existing broker already retains request-ID-bound allowed/outcome/byte-count audit rows, but the test does not collect them. The richer existing test snapshot is only invoked when the wait throws; this fast failed terminal receipt took a different branch.

No functional correction is supported by the selected evidence. In particular, the installed descriptor already handles the source/ prefix, and the available log does not justify a capability, VM, callback, cancellation, registration or decoder change.

## Minimal proposed next observation

Only in the existing terminal-failure branch, make one explicit actor read of the existing broker audit, filter the actual receipt invocation UUID, and emit at most8 finite-classified scalar rows within16KiB. Preserve audit count/match/truncation metadata, owner-equality booleans, existing receipt/phase fields and capture interval. Never emit raw generic error text, payload, text, results or foreign request rows.

This proposal adds one actor await after the terminal failure. It adds no success-path await, poll, retry, new assertion, test, budget or selector. Every original statement,11 expectation lines,7 requirement lines,2 Issue.record lines,100ms/25ms/120s timing, two-session/duplicate/disable behavior and allfive engine oracles must remain recoverable by an exact whole-file inverse before implementation approval.

A generic handler error or no retained audit would remain unresolved. This is an observation proposal, not a product fix or native acceptance. No source was changed and no test, compiler, native, API or artifact acquisition ran for this review.

## Source and original evidence

diagnosis.json binds the actual run46204646024/sourcece39, own raw lines4640-4720 and exact terminal marker. source-authorities.json binds18 original Git sources and their byte/mode equality atc1f. The original source-command authority retains the actual Release27.2 products/argv and tracked-workspace-modified limitation; this review does not invent per-file compiled hashes. All retained source and log copies have lossless SHA/CRC bindings.
