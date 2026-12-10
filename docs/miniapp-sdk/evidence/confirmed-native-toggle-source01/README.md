# Confirmed native Toggle fixture

This source-only proposal extends the existing HanlinExpoNativePresentationToggleTests suite at fixed 5522d91ab5dc7e5027977e97e1bd115937861859.

The two existing methods and eight declared cases remain byte-exact. One Boolean-parameterized method adds confirmed Toggle coverage for desired false and true, nonce replay, reopening, stale revisions, explicit output, terminal-result preservation, cancellation and sibling-session isolation. The existing private fixture opts in; its old JavaScript and nil confirmation default are preserved.

Only the existing test file changes. The original production executor, Expo/widget renderer, stores, metadata, rich Share-only guard and public APIs remain unchanged. The whole six-group inverse restores the exact original test file; PRODUCT.patch applies strictly to that preimage.

All three methods / ten declared cases are NOT_RUN. This is a coverage addition, not a reproduced production defect or a red-to-green claim. The core/Codable path does not prove Apple SetValueIntent/requestConfirmation UI, system Shortcuts output, physical-device behavior or a prepared rich OpenUI Snippet.

TEST-PLAN.json identifies the original package target and retained native-route history. Exact current dispatcher, source/tool/resource/device bindings and any execution grant remain Root-owned future prerequisites. No new harness, mocks, compiler execution, GCP/Mac operation, checkout, branch/ref or commit was created.

The rich-projection owner handoff remains unresolved and is outside this one-file scope.
