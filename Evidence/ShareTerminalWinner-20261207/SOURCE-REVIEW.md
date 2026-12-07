# Share extension terminal winner — source review

## Source boundary

Base integrated consumer: 170fa0230e05674b1db73e87e13fd0635e4fa0a9.
Changed production file: Packages/HanlinAppExtensionsSDK/Sources/HanlinShareExtensionUI/HanlinShareViewController.swift.
Before SHA-256: 50784d918130188e1ca8e0ab940f708ddca6526b82869cdf9c671e6c4fcc5906.
After SHA-256: 8e1ddb0708df0205d3748f28f1dc2fdba69499739e7f5ac81ffdf6fdfcf13c56.
Root owns this change. Internal presentation worker independently reviewed the actual base controller, MiniApp controller/session, native presentation executor and invocation executor on 2026-12-07.

## Problem and correction

The original cancelImport marked didFinishRequest before awaiting the interactive handler. A confirmation may already have committed its durable native result, after which the original invocation executor correctly preserves success and commits a succeeded receipt. In that ordering, the adapter calls completeSharing, but the early finished flag suppressed it and the drain unconditionally cancelled the extension context. The user-visible extension outcome could disagree with the durable receipt.

Cancellation now records isCancellingRequest, disables admission and requests cancellation of the original import task. While the existing interactive handler drains, completeSharing may report an already committed success. After the handler has returned or thrown, finishCancellation closes the extension only if no completion has won. Strong controller ownership begins before awaiting the drain and is released when the task exits.

This uses the existing task, executor, session lock, persistence and real extension context. It introduces no renderer, result store, scheduler or test hook. Public signatures and ordinary Share Inbox behavior remain unchanged.

## Reviewed invariants

- Successful completion remains one-shot.
- Repeated cancellation requests do not schedule additional drains.
- A successful durable terminal winner may complete during a pending cancellation.
- A true cancellation waits for the original interactive handler and receipt work before context release.
- A persistence/receipt error reaches committedBatchFailure before the drain finishes and is forwarded as failure.
- New interactive presentation and imports are rejected after cancellation has been requested.
- Ordinary precommit cancellation preserves original staging abort and immediate close.
- Ordinary committed sharing still uses the default false hook and does not execute a MiniApp.
- Controller lifetime is retained across dismissal until the asynchronous drain completes.

## Qualification at source publication

| Gate | Status |
|---|---|
| Root source review and whitespace check | PASS |
| Independent original-lifecycle source review | PASS |
| Actual patched native compile | PENDING |
| Deterministic original baseline versus fixed extension-context outcome | PENDING |
| Cancellation-wins and persistence-failure system outcomes | PENDING |
| Actual Shortcuts next-action chain / physical acceptance | NOT_RUN |

The separate immutable eb540 system-share host case has succeeded: native interaction, original confirmation, callback completion and exact Get.perform followed by count*10. Its callback returned zero direct items. That receipt is a baseline result, not a test of this patch, and not full Shortcuts execution. The native worker retains that fixture and will use a separate fixed candidate for this race.

No main merge, release, signing change or TestFlight action is included.
