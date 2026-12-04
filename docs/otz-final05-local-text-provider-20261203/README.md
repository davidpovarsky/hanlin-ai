# Original local text provider: explicit no-tools choice

The original request guard treated `.none` as `Optional.none`, so an explicit `LanguageModelV3ToolChoice.none` was refused. The product fix only qualifies the enum case. The original provider, backend protocol, stream, drain, cancellation and host-lease logic are unchanged.

The existing original test file now includes two additional methods. One exercises nil, automatic and explicit no-tools choices through real `doGenerate`; the other verifies that required, named-tool and present-tool requests are refused before the original controlled backend starts. The four existing role-preservation, remote-tool continuation, cancellation and revoked-host tests remain unchanged.

## Actual Apple execution

On Mac1, the complete original nested AgentSDK package compiled with Xcode27.0/27A266a and its six pinned dependencies. The new positive test demonstrated one expected failure on the test-only source. All six original-suite methods then passed on the fixed source. Both original lock files and all 702 original source inputs were authenticated before and after each invocation. The warm incremental GREEN build took3.91seconds; the suite took0.124seconds.

Swift Testing emitted `red-swift-testing.xml` instead of the collector’s anticipated `red.xml`. The initial collector failure is preserved in the raw archive. The continuation authenticated the actual RED XML and ran only GREEN; RED was not repeated. Neither product nor test oracles were changed to handle the output filename.

`ACCEPTANCE.json` and the raw XML report the verified result. The complete archive retains37 files, including original commands, source ledgers, lock files, logs, toolchain, the initial collector failure and successful continuation. `ORIGINAL-SOURCE-SCOPE.json` is the immutable start-of-run source-scope/admission record; its historical running status is superseded by `RESULT.json`.

## Compatibility boundary

Both changed paths are outside the original16 native recipe inputs and all19 declared NodeHost roots. No native asset, generator, catalog, engine or native producer was changed or rerun. The selected application source profile must still be qualified for the successor SDK source. This is macOS source semantics using the original controlled backend; it does not certify actual model inference, Xcode27B native ABI, full Maktabah, iOS UI, SharedSettings8 or TestFlight.
