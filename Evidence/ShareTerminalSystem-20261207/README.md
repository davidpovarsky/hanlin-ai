# Real system Share terminal outcome qualification

The unchanged outcome assertions pass **3/3 on the original combined source `95dfb60041f3e8ea913c2dfa39a5515104068cce`**. The two earlier failed source cuts remain preserved. This qualification exercises the actual iOS system activity controller and original Hanlin Share extension. Apple Shortcuts workflow execution and physical devices remain separate gates.

## Source comparison

| Source cut | Actual result | What it establishes |
| --- | --- | --- |
| Original `eb540223` | 1 passed, 2 failed | A durable successful receipt could be reported as a cancelled system activity; actual cleanup failure could be stored as cancellation. |
| Original source plus base controller `7ef4ae52` only | 2 passed, 1 failed | A durable success now wins over a late cancellation. The separate executor failure-loss defect remains. |
| Same base-only product, receipt-aware chooser wait | Existing failure case still failed | The original failed outcome is reproduced after observing the terminal receipt and explicitly dismissing the chooser. No product or expected-outcome assertion changed. |
| Combined original source `95dfb600` | **3 passed, 0 failed** | Actual durable success, cancellation, and persistence failure agree with the system callback and original receipt. |

The controller-only comparison changes exactly one production file. The current combined source is verified against all 534 original source/resource entries, with five planned production differences and the original eleven-case outcome test file appended as input 535. The test harness is nonshipping and retains the real original queue, store, executor and native presentation implementation.

## Actual current outcomes

- Durable success: invocation `3BF403FE-8023-4A4F-82DA-FA0FE692CB68`; system callback `completed=true`, zero returned items. The original Get intent returns count 1, seed 41, the exact input text and UUID. The next host computation yields 10.
- Cancellation wins: invocation `0E213FFF-3F20-40DB-9DF4-2446B67C2544`; actual cancelled receipt and `completed=false`. The receipt is observed 16.058 seconds before the host callback; chooser dismissal is a separate system UI step.
- Real persistence failure: invocation `F185DDF8-F902-4FA6-A343-8762308E1A7C`; the original native cancellation API raises `NSCocoaErrorDomain / 512`, the original executor stores `failed`, and the host callback is false. The failed receipt is observed 4.950 seconds before the callback.

The current three XCTest methods took 82.093 seconds; the native runner exited zero. All 429 app/runner candidate files remained unchanged during the run and were frozen before subsequent qualification work.

## Evidence and boundaries

`acceptance.json` binds source commits, actual results, raw receipt hashes and observed callback values. Original `.xcresult` bundles, logs, snapshots, original receipt bytes and source/candidate manifests are retained under the isolated Mac2 qualification namespace. The original normal Share evidence is separately published in `Evidence/ShareSystemUI-20261207`.

The original Get action in this host is called through its real `perform()` implementation inside the qualification app. That proves the exact receipt/value path, while the full actual Apple Shortcuts next-action chain remains pending. Successful system sharing returned no direct activity items; the supported workflow therefore retains `command.id` and calls the original background Get action after Share.

The original eleven outcome cases are being qualified separately. Prior 104 native cases are not added to the current count. Physical devices, actual OS Snippets, shipping host signing/archive and TestFlight are not claimed here.

A separately recorded bounded diagnostic method was appended to the existing XCTest UI target for observing normal signed Shortcut download/import dialogs. Its new source and eventual runner hashes are distinct from the 429-file candidate above; the product inputs remain the frozen original source.

## Compact proof integrity

[proof-compact.tar.gz](proof-compact.tar.gz) contains 131 closed evidence/source files. All contents were independently rehashed after authenticated transfer. Archive size: 1,053,341 bytes; SHA-256: `d75cdb7518e1b193e606d9d79241e7d912ce102d5a10797666b545df59389549`. The complete original result bundles were also offloaded and restored through the existing encrypted Development Archive. All 4,317 filesystem nodes passed byte, mode, owner, timestamp, link and extended-attribute comparison with zero mismatches. Originals remain retained.

The full archive is 175,640,625 bytes, SHA-256 `f0d1d805430c462ce47713813cd8512fc73fbcf2e1179cb4d03abe28fa82a5a6`. [archive-verification.json](archive-verification.json) contains the actual verified offload and restore receipts.
