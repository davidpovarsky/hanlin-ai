# Bridge insert anchor regression

The candidate passed all five selected `MiniAppBridgeExactPayloadTests` methods. With the same final test file, the baseline passed the four existing methods and failed the new insert method with two assertion issues. Both arms compiled successfully before testing and passed the original nine Node prerequisites. The complete result is accepted in [ROOT-ACCEPTANCE.json](ROOT-ACCEPTANCE.json), with independent actual review in [ACTUAL-REVIEW.json](ACTUAL-REVIEW.json).

## Change and preserved contract

`MiniAppTextEditing.applying(_:to:selection:)` now applies the existing UTF-8 selection-text comparison to `.insert`, after the existing UTF-16 range validation. A supplied stale selection throws `MiniAppBridgeError.selectionChanged`; invalid ranges retain `invalidSelection` precedence. The 125-byte guard reuses the adjacent `.replaceSelection` contract. Other operations and the original early return for cancelled/error results remain unchanged.

The appended method, `insertRejectsChangedSelectionBytesAndPreservesExistingAdmission`, covers an equal-length stale Hebrew selection and a canonically equivalent Swift string with different UTF-8 bytes. It also checks unchanged selections, raw combining-mark preservation, nil selection, an empty caret, invalid-range precedence, and cancelled/error results. The four original methods and their assertions remain exact. This pure helper adds no store, transaction, ACK, or host hook; hosts retain current-document/revision checks and atomic commit obligations. See [SOURCE-RECEIPT.json](SOURCE-RECEIPT.json), [SOURCE.patch](SOURCE.patch), and the independent [SOURCE-PEER.json](SOURCE-PEER.json).

## Actual original workflow comparison

Both QA commits have sole parent `b9b916126d4104a8d0b41cbeacede7c298dffa5c`. They use the same final test blob `1dc45110a679f621b4c157a9947aaab8ded2d85a` and workflow blob `067f3c7ca3a08cf3692b84cf077314d94a208625`. Their direct production difference is the insert guard in `Packages/HanlinMiniAppsBridge/Sources/HanlinMiniAppsBridge/MiniAppPreferences.swift`: baseline `0432ce9d7c48d253b82f348a71f845f2cd6d827e`, candidate `8cfb037614ae61303805bd4553d821a78afa13b5`.

| Arm | Exact tested commit | Run / job | Build | Swift result |
| --- | --- | --- | --- | --- |
| Baseline | `8b3a6365928a7d2e994ac733dc68926730e3e854` | [48944394059](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48944394059) / 150536687554 | 39.09 s; succeeded | 4 PASS, 1 FAIL, 2 issues |
| Candidate | `443de38c8e0e52702013ea32b373ea68d5e55ff5` | [48944395958](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48944395958) / 150536690980 | 55.74 s; succeeded | 5 PASS, 0 FAIL, 0 issues |

Each run used workflow 360824688, attempt 1, `workflow_dispatch`, `validation_scope=bridge-package`, and `package_test_filter=MiniAppBridgeExactPayloadTests`. The original command was `swift test --package-path "$WIDGET_PACKAGE_TEST_PATH" --filter "$WIDGET_PACKAGE_TEST_FILTER"`. The exact-filter allowance is recorded in [WORKFLOW-ALLOWANCE.json](WORKFLOW-ALLOWANCE.json) and [WORKFLOW-PEER.json](WORKFLOW-PEER.json); all other workflow bytes were preserved. Both runs used Xcode 27.2 / 27B52 and Swift 6.4.2. Their other two workflow jobs were skipped.

The baseline reached the public implementation and returned normally at the two assertions requiring `selectionChanged` (test lines 148 and 159). It therefore failed one executed method with two issues; compilation succeeded. The candidate passed that method and all four original methods. Each arm's Node prerequisite reported 9 PASS, 0 FAIL, 0 cancelled, and 0 skipped. See the [baseline package log](baseline/package-tests.log), [candidate package log](candidate/package-tests.log), the [baseline Node log](baseline/javascript-tests.log), the [candidate Node log](candidate/javascript-tests.log), and [PROVIDER.json](PROVIDER.json).

## Evidence custody and limits

The folder retains both complete consoles, provider data, the unchanged original [ARTIFACT-READER.py](ARTIFACT-READER.py), its exact [inputs](ARTIFACT-INPUTS.json), [terminal/provider record](ARTIFACT-READER-PROVIDER.json), and [full stdout](ARTIFACT-READER-STDOUT.json). The reader completed naturally with exit 0 in 1.43 s, performing two original read-only artifact GETs without retry or filesystem extraction. All six artifact-member roles are preserved: package and JavaScript logs per arm, plus one byte-identical [toolchain.log](shared/toolchain.log) shared by both roles. Binary ZIP identities are recorded in custody evidence; ZIP blobs are not represented as published files here.

All six member bodies have exact byte, Git, SHA-256, and CRC joins. Five match contiguous timestamp-normalized console spans. The baseline Node member matches the ordered 17-line projection: its console contains one additional `swift-driver version: 1.168.6 ` line between member lines. Raw consoles and member bodies remain unchanged. [ACTUAL-AUTHOR-READBACK.json](ACTUAL-AUTHOR-READBACK.json) records 14 roles across 13 unique actual-review payload objects.

The original reader recorded no controller or child PID/PG identities, independent process-closure observation, or peak RSS. None is claimed. This acceptance covers the selected Bridge package regression and its original Node prerequisites. Installed app Host, simulator UI, physical device, system/AppIntentsTesting, real Shortcuts continuation, and standalone SDK native phases were not run by this comparison.

The source and [DISPATCH-PREPARATION.json](DISPATCH-PREPARATION.json) records retain their historical source-only/pre-dispatch statuses; the later actual review and Root acceptance establish the results above. The separate generated-document proof remains bound to source commit `b9b916126d4104a8d0b41cbeacede7c298dffa5c` and its 104 original inputs, which exclude this Bridge guard and test. This folder provides no new Host/docs producer, current-PR whole-tree, or broader test acceptance.
