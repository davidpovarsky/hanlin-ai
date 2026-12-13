# Original RichDocumentCommit form-validation tests on current PR68

## Source-only completion

This proposal changes only `Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/HanlinRichDocumentCommitTests.swift` at receiving commit `e46f792c95dd76c03a966c54d1fa1b260ccc0b1f`, tree `7a2dffaefc515be1a75c62b66ddc1f271cdc754c`. The current preimage is `9f27312c83ce98f5e214523ee48c7c7910ad5b40`; the proposed postimage is `77c04ff29d6ba47c6f2bb41662b82b7181d877f8`. Mode remains `100644`.

Root authorized this exact test-only composition after the Main ownership reply `msg0c0f8df34e214679ad918ae942d56ad6` cleared the existing conformer signature/flag and three original tests. That is an ownership join, not Main adoption or native acceptance.

The change applies only hunk 2 of the original donor test `7d0bc43085268c39d583b4afd2be0ce00dc2f12e` at `48f747530cf03290b1a72fce9a4b0ecbbb940050`. The two other donor hunks would remove the current SwiftUI import and six newer authoring tests; neither is applied.

## Why this exact change is needed

The separately reviewed original form-validation scope `17754de0fb00194f7a9bb0aa9c8f3d81184dc64c` extends the package participant method to carry `validatingFormRules: Bool`. The current private test Participant still implements the earlier signature. This candidate updates that existing conformer, records the supplied flag, and adds the original targeted assertions. It introduces no new participant implementation, clock, renderer, executor, host, test target or test framework.

The original current `Gate` and `Participant` test doubles remain the mechanism. These are isolated tests of the real commit-scope implementation and its participant contract. They are not proof of JavaScript form rendering, native input delivery, app hosting or an actual mounted Share surface.

## Three original tests

- `formValidationIsExplicitAndTheOriginalPublicCommitRemainsACKOnly` binds and calls the existing public `commitPendingChanges(for:validating:)` overload and observes a false form flag. An explicit validating call then observes a true flag, the supplied deadline and cleared committing state.
- `formRuleRejectionKeepsTheCommitRetryable` starts with no pending input, requires the original form-validation error to propagate, verifies the scope is no longer committing, then changes the existing participant's result and requires the next explicit commit to succeed. This covers untouched form fields and retry without discarding pending state.
- `formCommitRetainsCancellationAndGenerationChecks` reuses the existing continuation gate and runs the original two parameter values. It separately cancels the pending task or advances the participant generation before releasing the acknowledgement. Successful completion records an issue; the expected typed cancellation/replacement error is checked and committing state must clear.

These are three method declarations; the last declares `[false, true]`. No invocation or accepted result count is claimed.

## Current tests and imports preserved

The entire 23,266-byte suffix beginning with the first current test is byte-identical. All 20 current test methods retain their complete bodies and order. This includes all six newer authoring tests:

- `authoredBindingIsAcceptedBeforeTheOriginalControllerChanges`
- `rejectedAuthoredBindingNeverReplacesTheOriginalController`
- `synchronousUndoAndSameValueReplacementRetireTheAuthoredWrite`
- `synchronousHostRetirementRejectsEvenAnIdenticalAcceptedValue`
- `authoringRechecksItsHostAfterTheOriginalInputFrontier`
- `authoredSameValueNativeFailureDoesNotAcknowledgeOrBlockRetry`

The current `import SwiftUI` and all other imports remain exact. The unchanged existing public fixture `OpenUIInputCommitPublicTests.swift` is `0c8e299c305f73f7bdc36f4c0ddf8df7940def0a`; it is not edited or re-executed here.

The sole 987-to-3,667-byte replacement begins at UTF-8 offset 1,068. The file grows from 25,323 to 28,003 bytes. The strict diff is one hunk with 64 additions and one removal. Whole forward and inverse application restores every current byte; the six protected authoring spans also join at their shifted byte offsets.

## Existing target and future validation

The current canonical Presentation package `c0e7dd3ccb68102040d047e736f75819bb253407` already declares `HanlinChatUITests` with the existing `HanlinChatUI` dependency. It retains tools version 6.2, Swift language mode 6, and its existing iOS 27.0/macOS 26 requirements. This proposal changes no package, target, version or lock.

The candidate test requires the separately sealed original form-scope proposal; it is not claimed compilable against the unmodified PR68 scope. A later qualified owner can use the existing package test selection for `HanlinRichDocumentCommitTests` after the coherent source graph and original toolchain/host are admitted. The source-derived expectation is that the original ACK-only path stays false, explicit validation stays true, form rejection remains retryable, and cancellation/generation replacement prevent a successful commit.

Compilation, test discovery, test execution, mounted/UI/native results and all generation remain NOT_RUN. No source or test was executed to create this packet.

## Integration boundaries

The five UI/form/lifecycle packet `313da61615982ef8ef221a8104a3276a44e18c3d` and its independent peer `6229780290609200a9c9c10381232ee3ffcc110d` remain unchanged. Their historical statement that this sixth file was pending was true at publication. This separate authorized source proposal closes only that test-file composition gap, subject to independent source review and Root's intake.

It does not adopt b41's other three source/test leaves, modify the five graph inputs or locale files, authorize the held Main/SQC publisher, or refresh generated output. No Git tree, commit, ref, host or native operation is performed.
