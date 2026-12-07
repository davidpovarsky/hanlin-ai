# Action schema propagation

## Executed registration gate

Status: **PASS — five original Swift Testing methods, seventeen expanded cases, zero failures or skipped cases**, executed once on source `f3d9e159caf131310a0e3a0e10831e8b6dc15986` on 2026-12-07, 23:10:51–23:11:26 UTC.

The original stored-package registration now preserves action input and output schemas instead of replacing input with an empty schema and discarding output. Both fields use the existing canonical schema codec. Omitted input retains its original empty Draft 2020-12 default; omitted output stays absent. Explicitly malformed declarations fail registration. Existing action IDs, normalized handlers, capabilities, and catalog ownership remain unchanged.

| Original test method | Expanded cases | Observed result |
| --- | ---: | --- |
| `preparedActionSchemasRemainExact` | 2, Expo and NativeScript | PASS |
| `absentPreparedActionSchemasRetainLegacyDefaults` | 1 | PASS |
| `preparedActionSchemasPreserveDeclaredDialect` | 1, metadata preservation only | PASS |
| `malformedPreparedActionSchemasAreRejected` | 12, both fields and six invalid shapes | PASS |
| `preparedActionExportsShareCanonicalBridge` | 1, original compatibility control | PASS |

Four new methods account for sixteen cases; the existing compatibility method accounts for the seventeenth. The raw Swift Testing log and XML name the same five methods. The test file was copied whole and selected by method names; no test source was rewritten for the harness.

## Source and native evidence

`native17/SOURCE_MANIFEST.json` binds 63 original source, resource, test and package-manifest files, including 59 original Swift inputs excluding the original package manifest. The focused harness retains the original `HanlinPlatform` package identity and the four original modules: `HanlinPlatformContracts`, `HanlinScriptContracts`, `HanlinMiniAppCore` and `HanlinScriptStore`. It preserves their source and resource bytes and uses the original test file. Its small package manifest is recorded separately; this is not a build of the entire HanlinPlatform package or MiniApps application.

Actual toolchain: Xcode 27.0, build 27A266a; Apple Swift 6.4.0.34.1. The produced Mach-O declares platform MACOS, minimum OS 26.0 and SDK 26.0. No iOS or physical-device result is inferred from this macOS run. The framework log's generic target-platform label is not used as a substitute for the Mach-O build command.

The one command exited 0 in 35.145852 seconds. Its maximum reported resident size was 508,936,192 bytes; the private namespace allocation reached 255,541,248 bytes. All 63 source inputs remained unchanged. The owned process group 63126 was observed absent by ESRCH and by a subsequent process read. There were no termination signals or resource-guard events.

The signed test binary is 11,425,616 bytes with SHA-256 `edebe59d01d8a6bc56746e37730ab95fe706f32224efa82d4d2aca9ee0c5c03b`; `codesign --verify --strict` exited 0. `PRODUCT.json` records its actual dynamic dependencies and Mach-O build data. The fourteen-file compact proof packet was transferred back and verified with SHA-256 `18856af1d03235754e08a915ba8599889053a84494a2d9fb0bcd840444e33e90`; `INTAKE.json` binds each received payload. Full product archive custody is separate pending work and is not asserted by the compact proof.

## Limits and remaining acceptance

The original value contract is Int64 plus finite binary64. An independent literal canonical-byte oracle includes integer 9007199254740993 and fraction 0.125. No arbitrary decimal lexeme fidelity, duplicate raw JSON-key handling, or pre-allocation raw-manifest limit is claimed. Declared dialect preservation is metadata acceptance and does not establish semantic support for every dialect.

This gate establishes registration/catalog propagation and compatibility for the selected cases. Terminal output-schema validation, rich-presentation binding invalidation, actual Share and Snippet interaction, result retrieval by invocation ID, the following Shortcuts action, full MiniApps integration and physical-device acceptance remain separate gates.

Independent review of the executed controller identified limits to correct before future reuse: its timer starts after a synchronous receipt write and uses a fresh delay; residual descendants after parent exit cause a failed closure result but are not drained; timer cancellation does not join an already running callback. The observed run completed normally in 35.15 seconds with actual group closure and no guard events. Its raw controller is preserved; no retrospective controller edit or redundant test rerun was used to change that evidence.

`SOURCE-REVIEW.json` remains the original pre-execution source checkpoint and therefore retains its historical NOT_RUN status. `native17/execution01/CASE_REVIEW.json`, the raw log, XML and result record are the later executed evidence.
