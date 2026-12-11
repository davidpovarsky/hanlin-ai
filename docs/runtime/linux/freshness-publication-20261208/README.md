# Final publication freshness checkpoint

The bounded incremental check found no new source overlap affecting this integration. At 20:26 UTC on 8 December 2026, official SwiptermKit remained release `0.2.2026120804`. The maintained MiniApps branch advanced from `3da0e66a167f84ffd72caf602e617022a3a50b7d` to `289b78e94283d254d5403b5d3ed9c2db8f4f4010`, adding exactly 19 files under `Evidence/PortableCI-Current3da0-20261208/`. Its incremental delta contains no source changes and has no exact path overlap with our changes.

This checkpoint compares the previous 19:42 source observation with integration root `02812eef824d07d8def3fe8bf6d38008638d6e59`. It is a source and ownership checkpoint, not a new test, build, device, distribution or release acceptance result.

## Published source identities

| Scope | Observed commit | Change since checkpoint |
| --- | --- | --- |
| App160 base | `b597867b63772a6bf8e691348466bafaf7fbe5b6` | None |
| Apple leaf | `4ddb6e7da458f265681043c8bdaeb6c837de94fd` | None |
| Other release integration | `a1fd228fa409348940cc2ce3d6c700127e7c2f4a` | None |
| MiniApps | `289b78e94283d254d5403b5d3ed9c2db8f4f4010` | 19 evidence files |
| Published Linux branch at observation | `d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8` | Root owns later publication |
| Official Kit main / source producer | `3e36254af48c34214e739f5b5a0c09ae220a49ca` | None |
| Official Kit 0804 package tag | `12384d711b95fce50da5ec43acba78e3be45c0b6` | None |

The separately observed `swipt-automation/Swipterm` application main is `bf2cbe1f34ac318cd84d72fb3ef45552f42b7a13`. It is not the SwiptermKit producer. The retained raw API and ref responses distinguish these repositories explicitly.

All eight originally reconciled contract objects remain identical across App160, MiniApps, the Apple leaf and the release integration branch. Our integration intentionally changes the Runtime tooling tree, performance analyzer and analyzer controls. It preserves the other five original contract objects.

The full product scopes `AI_HLY/Downstream/RuntimeCore`, `AI_HLY/Downstream/HostServices/Runtime`, `RuntimeDependencies.lock.json`, `Package.swift` and `AI_HLY.xcodeproj` remain identical to App160 in the assessed integration root. Four previously known MiniApps NodeHost differences remain unchanged since the prior checkpoint; this does not assert whole NodeHost equality with App160.

The release owner's 24 previously reviewed changed paths also have no exact overlap with our changed paths. Since the previous assessed root `8e10fc2e827a83d96d2db5a89dcf4af6495c183d`, our integration has 332 changed paths, of which seven are source/workflow/fixture paths. Their exact Git object IDs, SHA-256 values and lengths are retained in `source-comparison.json`; the full incremental path list is retained separately. This comparison does not rerun their tests.

## Ownership and active work

The 20:31 UTC bounded original Heartbeat observation identifies the other Hanlin release owner as active. That owner reports Mini13 BUILD_SUCCEEDED at 20:25:53 UTC and continuing evidence closure, Products/UI12 work and a separate workflow publication. These remain attributed owner reports. This checkpoint gives them no test or TestFlight credit and does not transfer their acceptance to the Linux integration.

The MiniApps owner reports its published 289b evidence and separate portable CI result. Only its small retained acceptance/publication statements were read for ownership context. No large case ledger, test, workflow or result revalidation was run.

A direct bounded Mac1 process observation at 20:33 UTC found an xcodebuild with working directory `/Users/m1/builds/vreader-preservation-fixes-20261207` and two matching Swift compiler processes. They were not changed or signalled. On Mac2, the earlier owner-reported release PIDs 92631/92633 and the selected development-process allowlist were absent at that observation. Their absence does not establish global inactivity, release an owner's reservation or authorize another operation. Raw process-start strings use the host's local time; the observation timestamps are UTC.

Fresh other-project reports and the latest stale GSD report remain attributed in `coordination.json`. Staleness is not evidence of inactivity. The original inbox was read once without sending, acknowledging, claiming or clearing messages. Its relevant six messages retain the progression of owner commitments and closures without adjudicating those owners' capacity.

## Evidence and operational boundaries

`manifest.json` binds every retained file to its length, SHA-256 and Git blob ID. `source-comparison.json` binds the exact old/new heads, eight contract objects, product scopes, NodeHost exceptions and path overlaps. Command receipts preserve timestamps, argv, exit status and raw source/API outputs. The small comparison and process-observation readers are retained.

The new MiniApps object was absent locally. One fetch placed it under the owned observation ref `refs/hanlin-observations/ff770f81/miniapps-20261208T2026`, with `--no-tags --no-write-fetch-head`. All existing branch heads were checked unchanged. No owner checkout, branch move or push occurred.

The first broader Heartbeat tool response exceeded the output cap. Its truncation is retained explicitly; no complete project-state claim relies on that text. The complete inbox portion was recoverable, and one later bounded Heartbeat selection supplied the status evidence. Full global Heartbeat and process tables are not published; selected records and original byte-count/hash observations are retained.

No build, native workload, test, CI dispatch, final inventory, source-monitor loader, device listing, signing or archive operation was performed in this checkpoint. Root separately owns the completed CI183 and final original inventory results; they were not repeated. G0/G1/G6, physical-device, product and distribution acceptance remain unchanged.
