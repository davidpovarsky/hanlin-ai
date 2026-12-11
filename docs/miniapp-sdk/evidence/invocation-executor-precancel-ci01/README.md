# PR53 — actual first CI failure and scoped source correction

Original run [48705475602](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48705475602), job149715422971, used the unchanged existing widget-package workflow at source87a53. The hosted runner selected Xcode27.2/27B52 and Swift6.4.2. Nine original JavaScript compiler/action tests passed. Swift compilation failed before either new executor test case executed; this is not a failed assertion or a passing native regression.

The compiler identified a real type mismatch in `HanlinMiniAppActionChannel.Request.jsonData()`: a Swift Dictionary variable was passed to the existing `HanlinJSONValue.object` case, whose associated value is `HanlinObject<HanlinJSONValue>`.

The source correction changes only that local variable's type annotation. The original HanlinObject literal initializer and mutable key subscript construct the same five fixed ASCII members. The existing numeric boundary, nested values, optional delivery token, canonical serialization and action transport remain exact. No new object codec, serializer, fallback or test harness is introduced. Full source reversal is exact. Root and the independent Presentation agent reviewed the original contract and the unchanged existing serialization tests.

The complete failed log is retained. The corrected source has no native PASS at this commit; its next gate is the original workflow with the new executor method and existing ActionChannel suite selected. All previous failure evidence remains visible.
