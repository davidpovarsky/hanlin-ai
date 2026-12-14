# Canvas insertion in the original chat formatter

Source fix: `e4042e4e8866275a27f0c95b398e4aafb1e12b72`.
Product baseline: `61ab7961b06bdede5b8d37c03283c7cd5f9ca8b3`.

The formatter intended to insert canvas context immediately before the last
user message, but subtracted one from that message's array index. With the
stable/current-context system prefix, this placed canvas between the two
system blocks. When the only user message was at index zero, the old expression
produced an invalid negative insertion index.

The product fix changes only that insertion index to `lastUserIndex`.
It preserves the original canvas text, user role, selection of the last user
message, append behavior when no user exists, and the existing prompt formatter.

## Focused proof

Executed on the replacement Mac1 M4 with Xcode 27.0 (27A266a), Apple Swift 6.4
and Swift language mode 6. The runner compiles the complete original production
formatter plus the unchanged original prompt-section source. Model and retrieval
inputs are synthetic and offline; attachment operations throw if unexpectedly
invoked.

- Baseline: the new `canvasStandardBeforeCurrentUserAfterSystemPrefix`
  case compiled and FAILED, showing system/canvas/system/user instead of
  system/system/canvas/user. Only this new case ran before the fix.
- Fixed source: 17/17 cases EXECUTED_PASS. Five new canvas cases verify the
  standard prefix, earlier conversation history, no generated system with the
  first user at index zero, an explicit leading system, and no user messages.
- The earlier 12 formatter cases were rerun because their invoked production
  formatter and test harness changed. They were not claimed as reused passes.
- Provider requests, memory retrieval, SwiftData, a full app build, simulator
  and physical UI acceptance remain NOT_RUN.

`baseline/` and `fixed/` retain original compiler logs,
test-process logs and receipts, including per-case outcomes, input/formatter/
harness hashes, commands, platform and toolchain. The new fixture/runner from
the fix commit was used for both runs; product input hashes distinguish the
baseline and fixed source.

```sh
python3 Scripts/Tests/run_prompt_formatter_tests.py \
  --output <new-output-directory> \
  --source-sha e4042e4e8866275a27f0c95b398e4aafb1e12b72

```

This change is independent of the active Native UI, SDK and MiniApps work and
does not complete their acceptance tasks or any release gate.
