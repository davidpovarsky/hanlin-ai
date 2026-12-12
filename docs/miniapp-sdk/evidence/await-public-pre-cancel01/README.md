# Public Await MiniApp result: cancellation before host resolution

The original `HanlinAwaitInvocationResultIntent.perform()` validated the invocation UUID and resolved the default host store before entering its existing wait helper. The helper already checked cancellation during its wait loop. An already-cancelled public call could therefore reach host resolution first and throw `.notConfigured` in the genuine unconfigured package host.

The production addition checks task cancellation after the complete original UUID-validation prefix and before default host resolution. It preserves the existing wait helper, command lookup, timeout, expiration and terminal-result mappings. The original `openAppWhenRun = true` remains unchanged. This evidence does not establish background-only execution or an actual foreground transition.

## Exact source and ownership

| Item | Identity |
| --- | --- |
| Integration parent | `0269272d1febe68dfdc91e2d47eb473aaf85767c` |
| Original production | `f516861e34fcbb97124d83fde4e811df006c8113` |
| Candidate production | `7d52f9b129327304369a2ecc20f31664e7602b68` |
| Same final tests in both arms | `9e95aaa5cd6034b0b6f561acbdca29da2fe5d576` |
| Source proposal | `81c77263b3e125205bc2881ce7167bf2283665b1` |
| Independent source peer | `7465a30bf99b17d49e284a364c71e8eea744178c` |
| Source and execution owner | `/root` |

The source peer reviewed the proposal while ownership confirmation was pending. The later original inbox reply `msg-bd0610a7dfa64265aed9aaf3c0477304` confirmed no active writer or unpublished successor on these exact two paths in the coordinated Hanlin root/A/B/C lanes. `OWNERSHIP-INTAKE.json` preserves this bounded confirmation; it does not assert global ownership transfer. Both preimages and the original workflow were then rechecked at parent `0269272d`.

Production changes by 37 bytes. The tests append a 1,414-byte extension, preserving all 19,713 prior bytes, helpers, methods and the pre-existing warning. The file contains 12 declarations and 21 expanded cases after the change; these are source counts.

The selected test uses the real public intent initializer and genuine package host. An ordinary valid UUID retains the original `.notConfigured` result. A child task cancels itself before calling the public API, then must receive `CancellationError` while its parent remains uncancelled. It also retains the original foreground policy. It uses no injected store, mock host, sleep or replacement harness. Invalid-UUID precedence is preserved by the exact source prefix; this selected method does not newly execute the private invalid-UUID error path.

## Actual original native comparison

Both QA commits are direct children of the same parent. Both use the same final test and unchanged workflow `360824688`, `.github/workflows/validate-expo-runtime-spike.yml` blob `d9774602b7b49fde12db60dd70cfc76ce20bd3bb`.

| | Baseline | Candidate |
| --- | --- | --- |
| Commit | `17395b015ee0ff89c670e8043b5c27033c8ee216` | `d579c985a00e697116b378541da7a8518efea138` |
| Run | [48910202298](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48910202298) | [48910205263](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48910205263) |
| Job | `150423320199` | `150423328294` |
| Runner | `GitHub Actions 1000032176` | `GitHub Actions 1000032177` |
| Successful package compilation | 328.01 seconds | 356.90 seconds |
| Selected Swift result | One intended `.notConfigured` failure | One pass, zero issues |
| Original Node prerequisite | 9 pass / 0 fail / 0 skip | 9 pass / 0 fail / 0 skip |
| Other workflow jobs | Two skipped by original scope | Two skipped by original scope |

The exact selected method is `preCancelledPublicWaitStopsBeforeHostResolution`. The baseline reached its expected issue at `HanlinGetInvocationResultTests.swift:367:6`. Both artifacts report Xcode 27.2, build 27B52, Swift 6.4.2 and `arm64-apple-macosx27.0.0`. Package compilation retains the original dependency graph. The times come from different runners and do not establish a performance change.

The baseline job completed at 2026-12-12 01:10:54 UTC and the candidate job at 01:11:56 UTC. Each run attempt is 1. These are original GitHub Actions runners, with no Scaleway resource allocation or claimed physical process closure.

## Original artifact custody

| ZIP | Bytes | SHA-256 |
| --- | ---: | --- |
| Baseline `16588183419` | 9,888 | `7f193f2a8b56c2e646cb83838910219a98499063514c59552569178e2febec8b` |
| Candidate `16588593151` | 9,836 | `142ee7b6e0a739cfedf447781d56fcdb469cfe714211c4694270bfad44e273c6` |

The unchanged original read-only reader fetched one exact ZIP per call, in memory, finishing naturally with exit 0 in 0.71 and 0.72 seconds. Both tool deliveries were complete. There were no native reruns or filesystem extractions.

Each ZIP contains the original three files: `javascript-tests.log`, `package-tests.log` and `toolchain.log`. `ARTIFACTS.json` preserves all six complete bodies under `reads[].record.artifacts`, with their bytes, SHA-256, Git blob and ZIP CRC identities. `ARTIFACT-READ-TERMINAL.json` preserves the complete structured terminal envelopes and actual input rows. The full original job logs and provider run/job/step/artifact records are retained separately.

## Independent native review

Native peer `897a13ef176a59a4f21cfbaf5e932c5e3945d7aa` verified the exact sibling source, workflow/run/job/toolchain provenance, expected baseline failure and candidate pass, complete six artifact members, CRC/SHA/Git identities and complete reader outputs. No correction or rerun was requested. One interleaved `swift-driver 1.168.6` line in the candidate job log does not alter its exact original Node artifact or nine matching results.

## Acceptance limits

This accepts one selected public Await regression and its original Node prerequisites on the recorded source. It does not accept the eleven unselected methods, all 21 expanded cases, configured-host wait/result behavior, transactional cancellation after work admission, real Shortcuts, actual foreground behavior, Share, Snippet, physical devices or the next Shortcut action.

The integration must preserve the complete tested candidate `Packages` tree and all non-doc root entries. That source equality is not an additional CI execution on the documentation-bearing integration commit. Prior Get, Cancel, Run Script and Host evidence remains scoped to its own recorded revisions and runs.
