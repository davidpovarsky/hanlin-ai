# Automatic search cancellation and provider health

## Scope and original source

This is a focused continuation of the completed C5 local search cache contract
(Asana 1220884013934618; cache master 1220884079387447). It uses the original
AutomaticWebSearchCoordinator, WebSearchProvider, relevance evaluator, result
types, and LRUCache 1.3.0. It adds no provider, cache, request registry, or engine.

The allocated base is 57caf503a9bb4c8fccfe88b3a663207bd4333be5. The original
coordinator is Git blob 884c8cfcc3336bb6582a47c510f2c04d2d9f5cf9, SHA-256
51196278174564c14b1568c21fcaf0b95adcb31bbcea07a57fe3c045075240fb.

## Native behavior and correction

The original fallback loop checks cancellation before awaiting a provider and in
its error catches. A successfully returned response has no corresponding check
before it changes provider health. When cancellation precedes a late response,
an empty or irrelevant result can still start a cooldown; a valid result can
clear a newer failure. The outer freshSearch check prevents delivery or a cache
write, but it runs after those health mutations.

The production correction is one Task.checkCancellation() directly
after the existing provider.search await and before latency, relevance, and
health handling. It uses the original cancellation conversion. Provider order,
cooldown arithmetic, error classification, TTL/LRU, cache generation, bypass,
single-flight/per-waiter cancellation, and all public entry points stay intact.
This is a cooperative completion checkpoint, not an atomic guarantee against
cancellation at every instruction.

## New regression contract

Three methods expand to seven cases:

| Method | Cases | Evidence required |
| --- | ---: | --- |
| cancelledLateCompletionDoesNotChangeProviderHealth | 3 | Empty, irrelevant, and valid late responses leave original health and cache state unchanged after cancellation. |
| cancelledLateSuccessDoesNotEraseNewerProviderFailure | 1 | A cancelled older valid response cannot erase a newer rate-limit receipt. |
| uncancelledProviderCompletionsRetainOriginalHealthSemantics | 3 | Original empty, irrelevant, and valid health/caching behavior is preserved. |

The provider fixture implements the original protocol and intentionally holds a
response across cancellation. Cancellation is observed before releasing it.
The cancelled cases use the existing bypass API: its original structured task
group joins the provider child before the test reads health. This avoids a
timing guess about the normal single-flight caller's earlier cancellation
return. No production test hook or alternate lifecycle is introduced.
An injected fixed clock makes health receipts deterministic. Bounded Task.yield
loops wait for explicit fixture states; there is no sleep-based correctness or
performance assertion. Cleanup closes only the fixture's own continuation.

## Native validation and current limits

The source-qualified RED commit is `7d88a761c0464e9cc2574f37aaf378853da8c6db`.
Its production coordinator is unchanged. The GREEN production commit is
`2955dc91507603fc2278a52bb7f891e20d24a9ff`; its coordinator SHA-256 is
`202956851c3e17a6a70561b5bf3694acfa6ade1cd9fca22ea9719b4fbaf1cd6b`.
The same new test bytes were compiled and executed in both phases.

| Native phase | Actual source and result | UTC completion |
| --- | --- | --- |
| RED | Original production; 2 methods / 4 cancellation cases failed with the expected provider-health assertions. | 2026-12-04 21:47:06 |
| GREEN | One-line correction; 3 methods / 7 cases passed, with no failures or skips. | 2026-12-04 21:53:10 |

The first RED reporting parser incorrectly counted individual assertion-issue
lines as test summary lines. Its original FAIL receipt and raw log are retained.
A separate exact-summary reanalysis qualified the actual two method summaries,
four cases and fourteen assertion issues without rerunning RED. Only the
reporting expressions were corrected for GREEN. Test declarations, assertions,
fixture behavior and original source inputs were unchanged.

Both phases used the original HanlinCacheProof package recipe from
`docs/ai-cache/evidence/local-cache-20261125/proof-Package.swift`, all nine full
original production files, both unchanged original test files as compile
inputs, and the new test file. Package and resolved dependency bring the
manifest to fourteen files. The exact original LRUCache 1.3.0 revision
`f0570e943ea4445d258113ba73f50cb2b7e564ac` remained resolved in both phases.
No provider, result type, relevance implementation or package source was
substituted.

The actual environment was Mac2, arm64 macOS 27, Xcode 27.0 build 27A266a,
Apple Swift 6.4 (`swiftlang-6.4.0.34.1`). The original package retains its
macOS 26 minimum and Swift 6 mode. SwiftPM used the isolated managed
`completion-search-health-native` profile with `--jobs 2`,
`--disable-automatic-resolution`, and exact new-suite selectors. The
installed driver's deprecation warning for `--skip-update` is preserved.
RED selected `AutomaticWebSearchCancellationHealthTests/cancelledLate`;
GREEN selected `AutomaticWebSearchCancellationHealthTests`.

The old C5 eleven and C4 seven executions remain source-specific reuse; all
eleven original production/test input hashes match their completed receipt.
Those old cases were not executed. The new cases use deterministic local
provider fixtures and make no real provider requests. This gate does not
establish live-provider, App, full SDK, network, UI, billing or release
acceptance. It proves the original coordinator's completion boundary in its
existing native proof target.

## Native evidence and custody

The retained native workspace is
`/Users/m1/builds/hanlin-completion-search-health-7d88a761-a88b616f`.
Its `evidence/red-native-01` and `evidence/green-native-01` directories
contain separate raw logs, results, exact source manifests, resolved
dependencies and product manifests. Each phase preserves seventeen actual
compiled product files. The original RED coordinator is also retained beside
the RED result before the GREEN source was staged.

The GREEN result SHA-256 is
`a646b1df5e54faad72e5e8cab918b9b043be404fa29c420d7ada3348989e79f6`;
the raw GREEN log is
`ac52e621570750e09a198d69e40361df7ff5f2ba590ab951178aeca221e25f1c`.
The qualified RED summary is
`9904ae21f58c1f2fbd564eb853f1e17a55e2959b7951a9b9ce3bccdd34c46e4a`.
All fourteen source hashes for each phase and all thirty-four retained product
hashes were verified after the native processes ended. The four phase PIDs
were absent, the original workspace and dedicated phase locks were acquired
and released, and the managed lease was finished. The exact release receipt is
`PHASE-RELEASE-CUSTODY-23.json`, SHA-256
`4e9aa343781fb189c628986b2ce32cb198a1afa10ffa5ba3b9ae8b19f0703c0e`.

The canonical GCP evidence root is
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/ai-core-discovery`.
`native-c5-closed-23/PAYLOAD-MANIFEST.json` binds forty copied source/raw
evidence files totaling 235,508 bytes; its SHA-256 is
`c1c66011ee2857921008edeefc4f872901317e60b4744a4415e1ac1a222f47c4`.
The corresponding custody receipt is `C5-NATIVE-CUSTODY-23.json`,
SHA-256 `c61e72ba1b24f6caa02d3c4dcedf5ead1e90619f33a8cb6b847d8ac984c18e73`.
Compiled products remain in the exact closed Mac2 phase directories and can be
independently rehashed there. The previously observed shared archive 403 remains
unresolved; this leaf makes no remote-offload claim and did not retry access or
copy large products to GCP.

## Ownership and retained evidence

Allocation and source census are under the canonical project evidence directory,
ai-core-discovery/C5-ALLOCATION-11.json, following C5-PROPOSAL-08.json and the
immediate C5-PREWRITE-DELTA-10.json. Original C5 completion and all-file equality
are in C5-ORIGINAL-PROVENANCE-06.json. Foreign component index deletions and
inaccessible roots remain protected. FINAL02/FINAL04/PRO03/898 engine, producer,
SessionOwner, MCP, workflow, UI and shared catalog ownership is unchanged.
