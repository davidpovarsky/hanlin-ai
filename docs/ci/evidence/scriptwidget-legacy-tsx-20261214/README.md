# Standalone ScriptWidget TSX compilation — 2026-12-14

## Product change
The original nonmodule ScriptWidget wrapper enabled Babel's TypeScript preset without providing a filename. A valid typed TSX entry therefore failed before it could render. The existing AST-inspection and module paths already passed their source filenames.

This change adds `filename: input.entry` only to the original wrapped transform. It preserves the bundled Babel compiler, the original guard plugin, per-operation compile budget, module resolver, native runtime/renderer, metadata and all dependency pins. It is based on next-wave `9a9ef25b9e9266b0c83094e591c0dd99a559e783`. The earlier audit at `7e130bc7b6e8e5f1b61de7f5aa9b9e5f9058c0c5` supplied the original finding; its lab-only cases are not counted as new executions here.

## Actual verification
- The new behavioral case, on the unchanged original adapter, failed with Babel's filename-required error.
- After the one-line product correction, four selected methods actually passed: the new typed TSX/Hebrew/action test and the three affected original legacy-state, per-operation-budget and malformed/reserved-identifier tests.
- The new test compiles through the real bundled Babel and original adapter, then executes the resulting JavaScript with the original `util.js`. It verifies Hebrew text, typed action state across fresh contexts and original guard calls.
- Candidate elapsed command time: 1.348 seconds; maximum child RSS: 101,940 KiB. The baseline and candidate Node process groups completed and were reaped.
- The eight compiler/test dependency inputs are recorded before and after each run. Only the intended adapter differs between the two valid phases. Removing the added test restores the exact original test file.

The first preparation attempt failed before named test execution because the sparse worktree omitted `Scripts/Expo/package.json`, which the unchanged samples module reads at import time. Its logs and result are retained under `preparation01-*`; it is not evidence of the product regression. The missing original dependency was then materialized byte-for-byte before the separate valid baseline.

## Scope
This is Node 24.22.0 compilation and generated-JavaScript behavior, with explicit synthetic host boundary values. It does not attest Apple JavaScriptCore, SwiftUI/WidgetKit rendering, physical devices, permissions or release acceptance. The six unselected methods and broader native acceptance were not newly run. No passing historical suite is reattributed to this commit.

The active MiniApps/Core and Shortcuts owners were notified of the exact isolated hunk. Their PR90/106, QA04, Native presentation, profiles and release work remain owned by those original agents.
