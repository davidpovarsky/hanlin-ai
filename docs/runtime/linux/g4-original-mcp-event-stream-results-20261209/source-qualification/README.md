# One original G4 Host group ready for a dispatch decision

**Source qualification only. The two proposed tests have not been executed in this retained desktop cohort.**

The existing campaign is `docs/runtime/linux/benchmark-current.json` at root snapshot `db97a082004248672ec99e5380e43da5590c5527`: 14 engines, 1,052 obligations and 424 planned comparisons. It explicitly reserves its rows for physical iPad measurements. This proposal adds no campaign or matrix row and does not turn host evidence into a physical result.

## Selected original group

Use the complete original `Tests/mcp-event-stream-lifetime.test.mjs` file at maintained MiniApps `82b6bdcf6409d5d0fe02392e15fc3fe54c810959`, Host tree `68c3114d851d281ce67c57e16cb84a2c8d9f69fc`.

Fixture identity: 11,584 bytes; SHA-256 `f1d49c40fba7fdd317b13944e6db299da77bbe6b047c3face94bc91938a67756`; Git blob `dd6fe0d78010f08e2e0e9fba8ec7f823ea64d6d7`.

Its two exact names are:

1. `pending MCP replay reaches natural HTTP EOF when Stop overlaps spool removal`
2. `pending MCP attachment preserves older spool before the next frame in the same Worker batch`

The first requires natural server EOF during Stop, with exact Unicode output. The second requires older persisted output before the next genuine frame from the same Worker batch. Both use the original Host, Worker, spool and loopback HTTP path. The original test's child-local filesystem barrier holds real operations at its own spool path; no replacement test or engine code is proposed.

## Existing inputs and prior coverage

The fixture already appears in the closed 162-file staging manifest `23785987…`. The unchanged whole Host tree was qualified at 7b718, d691 and 82b6. Retained records establish 166 locked dependencies, TypeScript 6.0.3, Node types 24.5.2 and the installed lock `b3b2fd4a…`.

The existing executable is authenticated desktop **Node 24.22.1**. The manifest declares **24.5.0**. This would remain an explicitly alternate-version host observation; it would not close the exact declared-version requirement.

Four previous commands selected the original Worker lifecycle3, MCP cancellation-ordering5, TypeScript2 and CLI3. None selected this file. Those 13 outcomes stay unchanged. Other already-executed Simulator heavy-QA, native/VMM, ordinary guest-tool and soak work is excluded.

This establishes retained prerequisite custody, not current resource or filesystem availability. No live staging, binary, process, device, cache or capacity probe was performed.

## Concrete command and finite guard

```text
/usr/bin/nice -n 19 /Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node --test --test-concurrency=1 --test-reporter=tap /Users/m1/builds/hanlin-linux-g4-node-host-ff770f81-r1/Host/Tests/mcp-event-stream-lifetime.test.mjs
```

Use the existing `guarded_invoke` implementation (`69c32d28…`) and original launcher (`aa218760…`), with the existing 180-second command bound, 200-second caller cancellation deadline and proposed 240-second outer tool bound. The original guard limits remain 2 GiB owned allocation, 4 GiB owned process RSS, 6 GiB free-disk reserve, 20% runtime memory-pressure reserve and 32 MiB raw logs. Its existing initial 8 GiB / 40% checks are retained for a future root decision; no idle/job-count gate is proposed.

Each original test has a 60-second timeout and a 15-second cleanup hook. The fixture owns its Host child and temporary root, uses 5-second TERM/KILL exit waits, and reports its closure through TAP diagnostics. Successful cleanup removes its temporary files. The proposal therefore promises actual TAP assertions and closure diagnostics, not a complete saved HTTP/IPC transcript. The shared guard's 16-second thread join is not a guaranteed bound on filesystem accounting.

Root would first need a minimal identity/profile adaptation of the existing invocation: a fresh owned output/TMPDIR, new stem, this one file, exact two names, expected count2 and no ordering-evidence hook. The original fixture, dependencies and guard stay unchanged. No such invocation or work directory was created here.

## Scope and next gate

Root alone may authorize a single run after exact input and measured capacity checks. Preserve first failure, actual TAP/stdout/stderr, cleanup diagnostics and source/lock before-after evidence; no automatic retry or fallback.

This source qualification does not establish a physical matrix result, performance comparison, embedded NodeMobile, Swift Broker, both-app integration, security clearance or G0 approval. The proposed fixture covers stream replay/lifetime aspects related to the existing MCP workload; it does not close the full physical `mcp-stream-reconnect` obligation.

The closed text bundle is suitable for scoped review. Earlier raw discovery and retained heavy-QA observations remain private in the parent evidence directory; they are not part of this closed manifest.
