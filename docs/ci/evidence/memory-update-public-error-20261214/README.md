# Original memory update public error privacy — 2026-12-14

## Product change

The original updateMemory result is forwarded to the model by executeLegacyTool.
Its final catch included error.localizedDescription, so a persistence or stale
scope failure could disclose internal error detail in that result.

Only the final-catch text changes. Initial denial, scope checks, record selection,
visible-record updates, timestamps, success and no-match text remain unchanged.
The existing retrieveMemory policy and PR109 Gateway transport are preserved.

## Exact source and native results

- Product base: 9a9ef25b9e9266b0c83094e591c0dd99a559e783.
- Baseline with the new fixture: e4574294b9ef37dbf1c4d59e35e995415aa46890.
- Fixed product source: f6b6fe989eecb0f1910a508d10e750732811c27b.
- Actual Mac2 run: Xcode 27.0 / Swift 6.4, Swift language mode6, macOS SDK27.
- Baseline: compile0, test1; 3 FAILED privacy cases and 3 EXECUTED_PASS controls.
- Fixed: compile0, test0; all6 new cases EXECUTED_PASS.
- Fixture and runner hashes are identical between the two executions.
- All three source inputs in each closure remained byte-identical after execution.

The six cases cover fetch-error projection, initial denial without fetch,
rechecked denial without update, stale original scope without update,
authorized visible-record updates and original success text, and original
no-match behavior. Error detail and records are synthetic.

The runner inserts the complete unchanged original method from the declared
source into the fixture. Both exact method texts (lossless original-method.swift.gz), their hashes, raw compiler
and test logs and receipts are retained in baseline/ and fixed/. There was no
compile-only substitute for an executed case. Empty compile logs are retained.

## Boundary

This is execution of the original method with synthetic fetch, access and
visibility boundaries. It does not qualify SwiftData query execution, durable
persistence, real consent authority, NativeToolResult outcome classification,
provider calls, a full app or a physical device. Earlier accepted retrieval,
Native UI and Gateway tests were not rerun or represented as new executions.

## Adjacent source review

At the same product base, saveMemory returns Bool and its tool wrapper emits
fixed success/failure text. There is no separate create_memory/delete_memory
case in that original tool switch. MemoryArchiveView deletion errors belong to
the user interface, not a model result, and are unchanged. The VisionAPI recall
catch returns an empty string. No additional model-visible localizedDescription
pattern was found in those adjacent memory paths.

## Coordination and reproduction

Core exact-scope query: msg-e791a5e4b19140aabd38a406c5b52411.
Core Root/H/M/B retained NONE reply: msg-e0c183fe6ae94f708a929417ba4f14a3.
That reply covers the catch-only wording and named fixtures; it is not a source
review, test result or a transfer of adjacent ownership.

Run on a Mac using a fresh output directory:

    python3 Scripts/Tests/run_memory_update_privacy_tests.py --output <new-output-directory>

No provider, live memory, simulator, signing, release or new memory engine is
involved. MEMORY03 and the broader Memory/Native UI acceptance gates remain open.
