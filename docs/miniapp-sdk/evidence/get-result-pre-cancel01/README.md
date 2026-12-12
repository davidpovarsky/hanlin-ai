# Get MiniApp Result — public pre-cancellation

## Accepted source and behavior

The public `HanlinGetInvocationResultIntent.perform()` now checks task cancellation immediately after validating the invocation UUID and before resolving the default host/store. Invalid identifiers keep their original `invalidInvocation` precedence. A valid invocation in an already-cancelled task throws `CancellationError`; ordinary uncancelled host resolution and the existing exact-invocation result reader are unchanged.

The tested candidate is `8ba4b9d88948bf125747272bc80739f0644e6c8f` (tree `948ca9a8a7f64f428583eb4050d1ec9cb76c4152`), a child of integration base `2f494cc6b5874c0627d48b88cc461294fe99a2a1`. Its production blob is `f40e47bd73f7f87cb0085b8f5efabe9ff91dc9f8`; its test blob is `7d35f2a754726053ce8a478786d52af6a7c8a6df`. Both are retained byte-for-byte, including the nonfatal `var intent` warning. The [source receipt](SOURCE-RECEIPT.json), [source peer](SOURCE-PEER.json) and [strict patch](SOURCE.patch) preserve the original two-path change and its reversals.

## Actual focused native validation — 2026-12-11

Both arms used the unchanged original workflow `360824688`, `.github/workflows/validate-expo-runtime-spike.yml`, with `validation_scope=widget-package` and `package_test_filter=preCancelledPublicGetPreservesUUIDValidationBeforeHostResolution`. The original `swift test --package-path Packages/HanlinPlatform --filter "$WIDGET_PACKAGE_TEST_FILTER"` route compiled with Xcode 27.2 (`27B52`) and Apple Swift 6.4.2. Each arm also passed all nine original JavaScript prerequisites.

| Arm | Exact commit | Run / package job | Selected Swift result |
|---|---|---|---|
| Baseline | `7e2ae93539b84ad8d774774cdc7de09fbe0700a6` | [48893726877](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48893726877) / `150366744556` | One test failed with the intended `.notConfigured` error; package build completed. |
| Candidate | `8ba4b9d88948bf125747272bc80739f0644e6c8f` | [48893835961](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48893835961) / `150367117770` | One test passed, with no failure or skipped selected test. |

The same final test file was used in both arms. The baseline retains original intent `d2206718f08267023b95dc0ddebfc6acd56bda2d`; the candidate adds only the 37-byte cancellation check. The selected public-path test qualifies the real unconfigured package host, checks the ordinary uncancelled error, checks four malformed identifiers in genuinely self-cancelled child tasks, and checks cancellation for a valid UUID without cancelling the parent. The independent [actual peer](ACTUAL-PEER.json), `d760cb522e2765bb1dc00a735377371e555d8cf0`, joins the source, provider, complete logs and artifact contents.

## Retained evidence

- [NATIVE-PROVIDER.json](NATIVE-PROVIDER.json) and the complete [baseline](BASELINE-RAW.log) / [candidate](CANDIDATE-RAW.log) logs retain the actual run, job, step, toolchain and terminal results.
- [ARTIFACTS-READBACK.json](ARTIFACTS-READBACK.json) retains both exact artifact identities and all six raw members: each arm's `package-tests.log`, `javascript-tests.log` and `toolchain.log`. Baseline artifact `16579258745` is 9,565 bytes, SHA256 `baaedf8704e714f89c98a65a5726cdeef37eb4943863d3ee08469dabb80f94ee`; candidate artifact `16580120839` is 9,321 bytes, SHA256 `a9a49c29a35cfd562f2e6563fd022283bbbdc5a093d2f6461c67948c04082bd8`.
- The six raw member bodies are embedded in the readback JSON; their computed Git identities do not claim separate object publication. The unchanged [artifact reader](read_artifacts.py) and its [terminal receipt](ARTIFACT-READER-TERMINAL.json) record the separate in-memory artifact inspection, natural exit 0 and no filesystem extraction. That inspection did not run the native tests again or establish broader host/process closure.
- [NATIVE-GATE.json](NATIVE-GATE.json) is the original prospective route/source snapshot. Its `NOT_RUN` statements and the source-only peer remain historical; the later actual peer supplies this focused execution acceptance.

## Acceptance boundary

This accepts one selected Swift Testing method in the unconfigured macOS package host. The ten earlier methods remain unchanged and were unselected; the full eleven-method / twenty source-expanded-case suite is not claimed as executed here. The cancellation check is cooperative and does not make cancellation after that point atomic. Configured-app behavior, real Shortcuts/Share/Snippet continuation and next-action output, simulator/device UI, SDK32 native/System gates and physical-device acceptance remain separate. The two other workflow jobs were skipped. This intake changes no workflow, lock, host configuration or product source beyond the exact tested pair.
