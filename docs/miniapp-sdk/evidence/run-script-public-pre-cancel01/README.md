# Public Run Script Action: cancellation before host resolution

The original `HanlinInvokeScriptActionIntent.perform()` validated the generation, decoded parameters, constructed the typed identity and command, and then resolved its default host before enqueuing. It had no cancellation check before that admission path. In the genuine unconfigured package-test process, a valid request whose task was already cancelled therefore threw `.notConfigured`.

The production change adds `try Task.checkCancellation()` after the complete original validation/command prefix and immediately before the default store. The original foreground policy, command fields, queue, continuation and Snippet return remain unchanged. This is a cooperative cancellation boundary before host resolution; it does not promise transactional cancellation after work is admitted.

## Source and original caller

| Item | Identity |
| --- | --- |
| Integration parent | `84a6273d42513e5bc43b9ca4d9c8a04bebafc5d1` |
| Original production | `c792a3c74802c8b6c7c0e15ecd87744f3f03f32c` |
| Candidate production | `f5f9e4f05bac7ae9eb0b139966f746b479ae6f3f` |
| Same final test in both arms | `c8ff155cedc08fa73c38d4cb0e74794b98d42e53` |
| Source author | `/root/miniapps_share` |
| Independent source peer | `2775b79891f9fdd8b4cee92a7204462edb08278c` |
| Execution and integration owner | `/root` |

The original `HanlinExtensionNodeView` Button path constructs this public intent. No competing invocation or execution mechanism is introduced.

The production addition is 37 bytes. The test adds 50 bytes of imports and a 3,301-byte extension to the existing suite. All 21,154 original test bytes, ten older methods and helpers are retained exactly. The candidate contains 11 test declarations and 17 expanded cases; those are source counts, not execution totals.

The new public-path method uses the original package host and real public initializer. An ordinary valid call must retain `.notConfigured`. Genuinely self-cancelled malformed JSON and installed-package-ID calls must preserve the original typed validation errors. A valid self-cancelled call must throw `CancellationError` before host resolution. Each child cancels itself before its public await, and the parent task remains uncancelled. There is no injected store, mock host, sleep or replacement harness.

## Actual original native comparison

The unchanged workflow `360824688`, `.github/workflows/validate-expo-runtime-spike.yml` blob `d9774602b7b49fde12db60dd70cfc76ce20bd3bb`, ran on its original GitHub Actions macOS runners. These are not Scaleway runs. Both QA commits are direct children of the same integration parent.

| | Baseline | Candidate |
| --- | --- | --- |
| Commit | `fac081098abf01769d25fd789d997feff77c7b08` | `f88a0d695a37a41aa3a462d014b333ca36c80c83` |
| Run | [48906503004](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48906503004) | [48906505780](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48906505780) |
| Job | `150410669179` | `150410678763` |
| Runner | `GitHub Actions 1000032170` | `GitHub Actions 1000032171` |
| Successful package compilation | 398.73 seconds | 361.98 seconds |
| Selected Swift result | One intended `.notConfigured` failure | One pass, zero issues |
| Original Node prerequisite | 9 pass / 0 fail / 0 skip | 9 pass / 0 fail / 0 skip |
| Other workflow jobs | Two skipped by original scope | Two skipped by original scope |

Both toolchain artifacts report Xcode 27.2, build 27B52, Swift 6.4.2 and `arm64-apple-macosx27.0.0`. The exact selected method is `preCancelledRunScriptActionPreservesInputValidationBeforeHostResolution`. The full original package build graph remains in place. Compilation times are observations from different runners, not a performance comparison.

The baseline completed at 2026-12-12 00:42:54 UTC and the candidate at 00:41:15 UTC. Both run attempts are 1. No workflow was replayed.

## Complete evidence and transport recovery

| Original ZIP | Bytes | SHA-256 |
| --- | ---: | --- |
| Baseline `16585319873` | 9,891 | `d1ec91bce7b6e2cdd124b2577eb230038963b73652b8fe7af5705b40dd7e7b70` |
| Candidate `16587122239` | 9,699 | `4b3d1e41c56a583697bdb3c9e737fb8be8bc5c0ee1a2c1afe8ebd3e56ec3d74e` |

The first read-only two-artifact process exited successfully in 1.41 seconds, but Sentinel truncated its response. That incomplete JSON was not accepted as evidence. Its delivery metadata and exact partial text are retained in `ARTIFACT-READ-TERMINAL.json`.

The unchanged original reader then fetched one exact ZIP per call, in memory, completing naturally in 0.68 and 0.67 seconds. Both complete ZIP sizes and SHA-256 values matched the provider. Each contained only the three expected members: `javascript-tests.log`, `package-tests.log` and `toolchain.log`. All six complete raw bodies and identities are preserved in `ARTIFACTS.json`, under `reads[].record.artifacts`. No filesystem extraction occurred.

`BASELINE.log` and `CANDIDATE.log` retain the complete original job logs. `PROVIDER.json` retains the full run/job/step/artifact provenance. This transport recovery did not recompile or rerun either native test.

## Independent review

Native peer `051e8409503e09b618ac6034d8bb148712771338` verified the actual run/job/toolchain identities, sibling commit and tree relationship, complete artifact bodies, ZIP and member hashes/CRC values, and terminal reader records. It found no correction requiring a native rerun. One unrelated interleaved Swift driver line in the candidate job log does not alter the complete Node artifact's nine results or their matching timings.

The native peer accepts this one selected comparison and its original Node prerequisites. Source peer `2775b79891f9fdd8b4cee92a7204462edb08278c` separately verified the exact production and test inverses against the integration parent.

## Acceptance limits

This evidence accepts one selected public-entry regression and its original Node prerequisites on the exact tested source. The ten older methods and full 17 expanded cases were not selected. There is no claim of configured-host enqueue behavior, an actual foreground transition, background-only execution, real Shortcuts, Share, Snippet, a physical device or a next-Shortcut-action result.

The source preserves the original foreground behavior. The unrelated Await public-entry proposal and standalone SDK native-control preparation are not included in this integration.

The documentation-bearing integration preserves the complete `Packages` tree and all non-doc root entries of tested candidate `f88a0d69`. That exact source equality is not a new CI execution on the integration commit. Historical Get, Cancel and Host evidence remains bound to its own recorded runs and source scope.
