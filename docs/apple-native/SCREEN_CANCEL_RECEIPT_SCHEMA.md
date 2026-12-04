# Screen capture cancellation receipt schema

## Demonstrated failure

The source-qualified native gate for 0451676a5df939d3e0300cafb9bfc70f5108620c executed the original Cloud, Screen transport metadata and PDF paging tests on macOS 27 / Xcode 27.0. The original parameterized Screen assertion failed only for cancel: hostOutputs[].nativeReceipt referenced HanlinScreenCaptureRecording, but that definition was absent from the response schema.

The base native cancel response has no recording field, so its original family descriptor correctly prunes that recording definition. The later Host transport projection adds an optional committed-output receipt. Its additional reference must therefore be resolved after projection.

## Correction

The original Screen family transport projection merges the existing response definitions with the original Screen family definition catalog and reuses the existing transitive reachableDefinitions algorithm after adding hostOutputs. Existing response definitions take precedence. The original native receipt, retry prohibition, FileService ownership, cancellation behavior and Host output shape are unchanged. The central catalog, native capture service and UI are untouched.

The original two-method / six-execution Screen transport suite and all assertions are preserved unchanged. Focused native regression and source-generated TypeScript validation are required; the failed source045 receipt remains in the evidence packet. Passing Cloud and PDF cases are retained under their original source identity. No physical capture, permission picker, full App or release acceptance is inferred.
