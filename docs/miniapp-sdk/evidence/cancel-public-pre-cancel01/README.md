# Public Cancel: cancellation before host resolution

The original `HanlinCancelInvocationIntent.perform()` validated its UUID and then constructed the default host store before reaching the existing helper's cancellation check. In the package test process, a valid request whose task was already cancelled therefore threw `.notConfigured`. In a configured host, reaching store resolution before the cancellation boundary was also unnecessary.

The production change adds the existing cooperative cancellation operation immediately after UUID validation and before store construction. UUID errors retain priority. The queue, request-cancellation helper, exact invocation identity, background policy, result contracts and existing Get fix are unchanged.

## Source and ownership

| Item | Identity |
| --- | --- |
| Integration parent | `b197251cf171040b7e308cccb5a678b1409d67eb` |
| Original Cancel source | `81d1129a45f03e0aeb0cbbd002b4dd770e3c130b` |
| Candidate Cancel source | `45d525c33b6c5c6fbf4ef60ee3016d122d331981` |
| Final test, identical in both arms | `e0a25d58fce3be8e11dd915a4998b1e2f7b52116` |
| Source author | `/root/miniapps_share` |
| Independent source peer | `bb871aebeaccbfdcb08ba8ddac8f8fa4c738dd38` |
| Execution and integration owner | `/root` |

Only 37 production bytes are added. The original 25 queue-test methods, helpers and all 34,556 original test-file bytes survive; the candidate has 26 declarations and 30 expanded cases. Those are source counts, not executed counts.

The appended public-path test uses the genuine unconfigured package host. It first checks the ordinary valid call's existing `.notConfigured` result. Four malformed IDs are then checked in genuinely self-cancelled child tasks. A valid self-cancelled child must throw `CancellationError`, and cancellation must not propagate to the parent test. It uses no mock host, injected store, sleep or replacement test runner.

## Actual original native comparison

The unchanged original workflow `360824688`, `.github/workflows/validate-expo-runtime-spike.yml` blob `d9774602b7b49fde12db60dd70cfc76ce20bd3bb`, ran on its GitHub Actions macOS runner. These are not Scaleway runs. Both QA commits are direct children of the same integration parent.

| | Baseline | Candidate |
| --- | --- | --- |
| Commit | `88e2c51a9f7ece13df38eade48fa900c719556c6` | `969d93057328f15753cac9a5711f87c965962302` |
| Run | [48902933029](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48902933029) | [48902935824](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48902935824) |
| Job | `150398342190` | `150398351550` |
| Package compilation | Completed, 223.83 s | Completed, 393.30 s |
| Selected Swift test | One expected failure, `.notConfigured` | One pass, zero failures |
| Original Node prerequisite | 9 pass / 0 fail / 0 skip | 9 pass / 0 fail / 0 skip |
| Other workflow jobs | Two skipped by original scope | Two skipped by original scope |

Both toolchain artifacts report Xcode 27.2, build 27B52, Swift 6.4.2 and `arm64-apple-macosx27.0.0`. The exact filter was `preCancelledPublicCancellationPreservesUUIDValidationBeforeHostResolution`. It selects one new Swift method while compiling the original package graph.

The candidate run completed successfully at 2026-12-12 00:13:34 UTC. The baseline's failure is the intended regression observation after successful compilation, not a compiler or setup failure.

## Evidence custody

The original evidence ZIPs were fetched in memory through the existing authenticated GitHub route. Each ZIP's provider identity, head, size and complete SHA-256 were verified before its three expected members were decoded. No archive was extracted to the server filesystem.

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| Baseline `16584218813` | 9,349 | `16ccffdf728c465388a7cff10c5f892171c256d6ada52023b1638662cf87a9d1` |
| Candidate `16585047432` | 9,584 | `52846ca79d27c559b1dcc84a5892004642b8a3431845cc51e760334e99d5783d` |

`BASELINE.log` and `CANDIDATE.log` preserve complete provider job logs. `PROVIDER.json` preserves full run, job, step and artifact metadata. `ARTIFACTS.json` preserves all six original `package-tests.log`, `javascript-tests.log` and `toolchain.log` bodies with their identities. The unchanged artifact reader and its successful natural terminal receipt are included.

## Acceptance limits

This evidence accepts the new public-entry cancellation boundary for the selected method on the exact tested source. It does not claim execution of the other 25 queue methods, all 30 expanded cases, a configured application host, a foreground/background OS transition, Shortcuts, a Share/Action extension, a Snippet, a physical device or an end-to-end next-action result. No old 51-test RC or 15-test source result is relabelled as a new execution.

The integration preserves the candidate's complete `Packages` tree; documentation and evidence are added separately. This equality supports exact source reuse of the selected test result and is not a new CI run on the integration commit. No workflow, dependency lock, SDK pin, signing configuration, deployment or source ownership is changed.

## Review

Independent source review `bb871aebeaccbfdcb08ba8ddac8f8fa4c738dd38` accepted the minimal source/test pair. Independent actual native review `f04de4b7e381a75f8558fd070ab17c89b93f96fc` accepted the exact single selected comparison without a correction or rerun. Its complete source, provider, artifact-member and ordered-log joins are preserved in `NATIVE-PEER.json`. Root verified all published bodies and prepares the exact tree under the existing PR owner.
