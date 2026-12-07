# Current 95 source: native outcome and Share accessibility gates

Source: `95dfb60041f3e8ea913c2dfa39a5515104068cce`. These are new, actually executed gates on the existing original native source and nonshipping system fixture. Product source and its 535 recorded inputs were unchanged.

## Native result

**11/11 cases passed**, across 3 original `HanlinInvocationOutcomeTests` methods in 1 suite, with 0 failures and 0 skips. The two parameterized methods contribute 2 successful-result cancellation cases and 8 actual error-mapping cases; the original deadline case contributes 1. Device-level xcresult reports 11 passes; method-level summary reports 3. Both views and all argument leaves are preserved.

The original test uses the real invocation store, executor and filesystem errors. It checks durable success after cancellation, cleanup/dispatch/cancelled/not-started outcomes for owned and unowned admission, and deadline preservation after the handler drains. Production executor SHA256 is `f58fe8f46fbb8e0b1bb18625952f486bc6219a1cb1fcc256f99a499bf7db5f57`; the unchanged test SHA256 is `e4acf2a9cd912da798de1c4c8b884fe67c23c07c23bde973f0a090416a54f730`.

The real native build succeeded in 99.058 seconds. Actual execution returned 0 in 23.124 seconds; the suite ran for 12.281 seconds. Original resource bundles are explicitly inventoried. Test binary, source and descriptor hashes remained unchanged during execution.

## Actual system Share accessibility

**1/1 actual UI test passed** in 23.491 seconds. The original native action `hanlin.nativePresentation.action.choose` is independently addressable from its parent container. The actual system Share extension receives the request, tapping that action produces count 1, Done persists a succeeded receipt, the original Get intent reads that exact invocation and the fixture's next computation yields 10. The system completion reports zero returned items; this does not rely on a direct Share return value.

This qualifies the Share content view's accessibility fix. It does not qualify Apple's Snippet container or execution of the next action inside Shortcuts. The UI harness amendment is separately hashed; prior terminal-winner test source and products remain frozen in the original execution01 directory.

## Evidence

`proof-compact.tar.gz` contains 32 original logs, source/test files, build receipts, candidate manifests, xcresult summaries and test-tree exports. Its SHA256 is `7b0f7b24a78be0bacb7483af3d06ed5a1c9faa92ab4ff80582b908d2455a817b` (224,334 bytes). The manifest binds each file to its bytes. Full xcresults remain in the owned Mac2 namespace recorded in acceptance.json; their additional archive is still pending.

Fresh terminal process observation confirmed both native build and execution PIDs absent, memory 60% free and 41,394,561,024 free bytes; the coordinated Cherri window was released. No foreign process or cache was modified.

## Remaining gates

Actual Shortcuts Share-to-Get-to-next-action execution, actual OS Snippet interaction, editable forms, physical devices and distribution are **NOT_RUN** at this evidence cut. Normal signed-file import is being inspected in a separate diagnostic cut. The earlier 104 tests and the separate 1/3 → 2/3 → 3/3 terminal-winner comparison keep their original attribution.
