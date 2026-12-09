# NativeScript MiniApps commit acknowledgment

## Source result

The existing NativeScript `share` callback now validates decoded receipts only for `miniapps.complete` and `miniapps.cancel`. It requires a non-null JSON object, rejects arrays, requires an own `ok` property, and accepts only Boolean `true`. The check reuses the existing file receipt predicates directly in the original callback. It adds no module, helper export, protocol, dependency, or runtime.

The original complete/cancel methods still await their commit operation and then request `miniapps.return`. Their bodies, the return operation, provider/session capture, payload encoding, native error handling, and all other operations are unchanged. Valid acknowledgment metadata is returned intact. A genuine native error remains the error even if its accompanying receipt resembles success. Existing handling of a return error after an accepted commit is preserved.

## What the source trace established

The original Swift session emits `{"ok":true}` after the original persisted result path succeeds. Its store, generation/request fences, exact-byte retry/conflict behavior, and cancellation winner remain the authority. The Objective-C bridge and Swift NativeScript adapter forward the operation result/error; they do not validate the inner receipt shape. The TypeScript generic on the old JSON.parse result was compile-time only.

The baseline exercises the original NativeScript facade and native-provider callback using ordinary synthetic JSON. All twelve malformed receipt cases requested `miniapps.return` before the test expected them to reject. This establishes a facade contract defect. It does not establish that the original Swift producer emitted a malformed acknowledgment or that a live UI closed incorrectly. Swift, Objective-C marshalling, and UI/native execution remain NOT_RUN.

Expo and the JSC inline MiniApps facade were read for comparison and remain unchanged. Any follow-up there requires its own scoped source and test evidence.

## Exact source boundary

Base: `5f83c6f1cc77d8d36cfe27f1d24f7572b1d5c009`.

Owned branch: `fix/nativescript-miniapp-commit-ack-20261209-3be487f3`.

Owned worktree: `/mnt/development/projects/worktrees/hanlin-nativescript-miniapp-commit-ack-3be487f3`.

Two authored files are `Scripts/NativeScript/host-services.ts` and the existing `Scripts/NativeScript/Tests/miniapps-sharing.test.mjs`. The unchanged original TypeScript 5.9.3 generator produces nine changed outputs: one functional compiled index and eight banner-only files. All public declaration bodies remain unchanged. Twelve exact inverse operations restore all eleven complete product/test files to their base Git bytes. All thirty-two original inputs and all generated/tested inputs are bound.

Both original sharing method bodies and their complete 2,434-byte prefix are retained. Three new top-level methods add twelve nested malformed-receipt cases, delayed-ACK/session-capture checks, valid repair/retry checks, and actual native-error checks. The previous finite-result action tests are unchanged.

## Actual portable validation

| Command | Actual outcome | Meaning |
| --- | --- | --- |
| Original Node runner, three new methods on baseline source | 2 PASS / 13 FAIL | Three top-level methods plus twelve nested cases. The twelve invalid receipt variants and their aggregate fail; delayed valid ACK and native-error controls pass. |
| Original generator --write | PASS | Strict compiler/type/negative/package fixtures and generation. This command does not run the action/file or sharing Node files. |
| Original Node runner, complete sharing file on candidate | 17 PASS | Five top-level methods, including both originals, plus twelve nested cases. |
| Original generator --check | 19 PASS, plus strict/type/drift checks | Thirteen top-level action/file methods and six nested finite-result variants. This command does not invoke the sharing file. |

The sharing17 and producer19 are separate commands, not a newly invented combined suite. Baseline and candidate use the exact same new sharing-test bytes. All commands ran once under the original 60-second child, 5-second TERM drain, and 2-second KILL wait envelope. They completed naturally with no signals or timeouts. Independent read-only closure checks found all four recorded owned PID/PGID pairs absent twice. Only the owned GCP 256 MiB disk / 1 GiB RAM execution forecast was released.

## Generated audit and native input impact

The retained source inventory still represents the preceding c456 source cohort, so the 5f83 base already differs in four recorded inputs because of the previous finite-result fix. This cut adds changes to three of those inventoried rows: the authored facade, compiled index, and banner-only index declaration. The sharing test is an existing original test outside that inventory vector. All 104 rows were compared with fixed Git and candidate bytes; the separate prior-four and incremental-three lists are in SOURCE-IMPACT.json.

Root must run the original source-inventory and reachability producers after combined integration. The exact historical producer commands and a correctly qualified current planner template are in INTEGRATION-COMMANDS.json. No audit, planner, policy, or skip exception is changed or executed here.

All eleven product paths have zero intersection with the frozen 837 A2UI input paths and fourteen authored paths. Original packets and controls stay immutable. No native acceptance is claimed.

## Preserved diagnostics and dependency custody

The fresh no-checkout worktree initially had an empty index. The complete diagnostic is retained; Root authorized only the original `git read-tree -mu HEAD` in this new owned worktree. All thirty-two requested inputs and clean base were verified before product edits.

The first generated inverse checker mistakenly required the old parse/resolve line to occur only once; it occurs six times across original operations. The corrected checker replaces the unique new ACK block and still requires exact whole-file equality. Failed evidence-script lookup and JSON/Python diagnostic-assembly attempts are retained separately. They caused no product/test change or execution replay.

The prior compiler metadata wording is corrected explicitly: all twenty-two observed metadata differences include `lib/typescript.js` itself, not merely ancillary files. Its bytes remain SHA256 `3ae902c92cc44dace175c0e69e13a4b0899f6983c6121d76b9ab8dd5795e7675`; current mode is 0664 with nlink 23, distinct from historical 0644/nlink 1. Actor/cause remains unknown. The original portable driver's byte-hash contract accepts the dependency without a mode/nlink requirement, and no guard was weakened. No dependency chmod, relink, install, or replacement occurred. The previous 5f83 commit and evidence are not amended.

## Publication boundary

This immutable cut is ready for Root source/evidence review. A local commit is pending that review. No public push, PR update, merge, WCI mutation, Mac operation, simulator, or native test was performed.
