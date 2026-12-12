# Combined public invocation regression acceptance

The original widget-package workflow passed on the exact integrated source `0cc5a010e113cbf44a68fcca433768708b8995cf`. This directory preserves the complete actual evidence and its independent review.

## Actual run and source

- [Run 48913081955](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48913081955), job `150433171867`, original workflow `360824688`, attempt 1.
- Source tree: `8cea1403162e5c931ef9d11e58e9462e3596d58b`; Packages tree: `14e78b1ca82ce62d161043346b9af97c846a49f1`.
- Branch: `fix/coherent-widget-runtime-20261211-3be487f3`; [PR60](https://github.com/davidpovarsky/hanlin-ai/pull/60).
- Original runner: GitHub Actions 1000032200. Xcode 27.2, build 27B52; Swift 6.4.2; arm64 macOS 27.0.0.
- Job started 2026-12-12 01:29:04 UTC and completed successfully at 01:35:52 UTC. The package compiled in 286.09 seconds.
- Original inputs: `validation_scope=widget-package`, `simulator_suite=all`, empty `simulator_tests`, and `package_test_filter=HanlinGetInvocationResultTests|HanlinInvocationQueueTests|HanlinWidgetHostActionTests`.
- No workflow, test selector implementation, build dependency closure, original Node prerequisite, cache policy or deadline was changed for this run.

## Exact result

Swift Testing's terminal reports **49 tests in 3 suites passed after 1.326 seconds**. Every source method has one actual start and one PASS record. Eight parameterized methods additionally have all 27 argument-start records and matching counted PASS lines. Those 27 argument cases and the 41 ordinary methods establish **68 expanded cases passed**. The expanded count describes this same execution; it is not added as a separate test run.

| Original suite | Actual methods passed | Actual expanded cases passed |
| --- | ---: | ---: |
| HanlinGetInvocationResultTests | 12 | 21 |
| HanlinInvocationQueueTests | 26 | 30 |
| HanlinWidgetHostActionTests | 11 | 17 |
| Total | 49 | 68 |

The unchanged Node prerequisite passed **9**, failed **0**, skipped **0**, cancelled **0** and reported **0** todo. Both other workflow jobs were skipped under the original widget-package scope. No failure or skip was converted to a success.

This combined gate includes the four public pre-cancellation regressions for Get, Cancel, Run Script Action and Await alongside the existing exact-result, durable queue, cancellation, isolation, Host action and continuation tests. Their earlier focused baseline/candidate comparisons remain separately documented; historical counts are not added here.

## Evidence and independent review

| File | Purpose |
| --- | --- |
| [SOURCE-QUALIFICATION.json](SOURCE-QUALIFICATION.json) | Exact source trees, 49 method declarations, literal arguments, original workflow and shared-state review before dispatch |
| [PROVIDER.json](PROVIDER.json) | Full actual run, job and artifact provider records |
| [JOB.log](JOB.log) | Complete original job log, including checkout, environment and all steps |
| [package-tests.log](package-tests.log) | Complete original native build and Swift Testing log |
| [javascript-tests.log](javascript-tests.log) | Complete original nine-method Node prerequisite log |
| [toolchain.log](toolchain.log) | Original toolchain output |
| [COVERAGE.json](COVERAGE.json) | Exact source-to-log mapping for all methods and parameterized cases |
| [ARTIFACT-CUSTODY.json](ARTIFACT-CUSTODY.json) | Complete original reader result, provider identity, member contents and natural tool completion |
| [ACTUAL-NATIVE-PEER.json](ACTUAL-NATIVE-PEER.json) | Independent actual source/method/argument/provider/artifact/job review |
| [AWAIT-INTEGRATION-TREE-PEER.json](AWAIT-INTEGRATION-TREE-PEER.json) | Independent review of the preceding source integration |
| [DISPATCH.py](DISPATCH.py) | Exact already-executed original workflow dispatch source |
| [READ-ORIGINAL-ARTIFACTS.py](READ-ORIGINAL-ARTIFACTS.py) | Unchanged original read-only evidence reader |
| [ROOT-INTAKE.json](ROOT-INTAKE.json) | Root's exact evidence membership and documentation-only intake boundary |

The independent actual peer, blob `5d00edef140ebb5a3ca61197cc2eed5ba919ac55`, concludes `CLEAR_ACTUAL_ORIGINAL_COMBINED_THREE_SUITE_RUN`. It independently confirms all 49 method joins, eight argument sets, 27 case starts, Node9, all three artifact members and their complete timestamp-stripped job-log correspondence.

The original provider artifact `16589094915` is **10,413 bytes**, SHA-256 `c40ce936d7efcda1e6a6fac9804b0a6438e0b0459aee006292bf67fe7caab2d2`. A read before transient context restoration had already completed naturally. After restoration, the unchanged original reader retrieved the same immutable ZIP once more at 01:47:21 UTC, completed naturally with exit 0 in 0.91 seconds, and recovered all three exact members without writing or extracting a payload file. This second read supplies the durable full custody body; no native execution was repeated. The reader's historical kind string mentions two artifacts, but its actual input and output here contain exactly one ZIP.

The source qualification and preceding Await tree review are preserved as their original historical snapshots. Their pre-execution NOT_RUN boundaries are superseded only by the specifically scoped actual run above.

## Limits and next gates

This acceptance covers the selected macOS package suites on the exact integrated source. It does not claim an unfiltered full-package test run, a configured app-host AppIntent execution, real Shortcuts continuation, a Share or Snippet interface, physical iPhone/iPad behavior, current standalone SDK iOS-host builds, signing or distribution.

The original Await foreground policy remains `openAppWhenRun = true`; these tests do not turn it into a background-only action. Current SDK pins, dependency locks, all other source and the original workflow remain unchanged. This evidence intake is a documentation-only successor of the tested commit: all 55 non-doc root entries remain identical. No additional integration-head native run is implied.
