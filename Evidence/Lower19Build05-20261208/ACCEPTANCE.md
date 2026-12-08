# Lower19 build05 — resource refusal before native compilation

The one admitted build05 attempt stopped at the first disk predicate. No native compiler, guardian child, test bundle, simulator, or app was launched. The whole original rich-state suite remains **NOT_RUN: 15 methods / 19 expanded cases**.

## Exact candidate and execution

- Consumer source: `7e906e280cf60ff4ddb4121aca8b480706fa3727`; original production source: `d411be118c972ab4bc13c38caf6ce216fb70876d`.
- Whole original test SHA-256: `dcdf4ed6e2bac722e691d53e6f41c29661c461b92223c600693f975fb35932c6`.
- Frozen runner: `1b2c5904871bc2adeaa4a727dcffb588782d3c849457f1bcd975fb07f45512b4`; configuration: `6f50ba2eb1f72dda6a494fa67ff5a12e8d0225d3370cafa637edc781516373c6`.
- Exactly seven controller files, 60,176 bytes, were staged to a new namespace. Their before/after input checks matched. No previous namespace was overwritten.
- Sentinel job: `job_f372bae7f145`; controller PID/PGID 40594. Actual execution began at **2026-12-08 05:41:09.036716 UTC** and ended at **05:41:09.744175 UTC**, exit 1, duration 0.71 seconds.
- The failure is the original `run_phase.py` line 80 disk assertion, before guardian creation. The exact traceback is retained in `Native/BUILD05-SENTINEL-JOB.json`.

## Actual resource observation

| Measurement at 05:41:09.680656 UTC | Bytes / value |
| --- | ---: |
| Available disk | 13,381,574,656 |
| Required remaining own cap + OS margin + current peer forecast | 13,854,978,048 |
| Deficit | 473,403,392 |
| Memory pressure | 1 |
| Available-page memory estimate | 4,523,573,248 |
| Peer forecast | 7,516,192,768 (7 GiB) |

The native 180-second budget, jobs 2, absolute own 2-GiB allocation and observed RSS caps, 4-GiB OS margin, original memory/swap/identity predicates and whole test assertions were unchanged. The source-reviewed forecast changed only from historical 8 GiB to current 7 GiB. Immediately before staging, original owner messages reconciled Today and VReader closures and the new GSD 4-GiB readiness plus Cherri 3-GiB signing envelope. The already-fixed 7-GiB peer reserve covered that actual declared aggregate; the earlier discretionary 1-GiB buffer was no longer additional headroom. Root approval records are identified by `94f12d1156f2c4b507513d738741b26038fac5b67c1260db2f6386fe19df3e1e` and owner-ledger update `cb8d167d6a7be8133d29ec120975752fc13a600d23963f8e13dc72ba90db7db2`.

This refusal occurred at the **first** disk predicate. The other values are retained observations, not a claim that paired admission completed. The earlier 05:33 source-planning observation is preserved separately and is not substituted for the actual failed admission.

## Closure and input custody

At **05:47:08.776616 UTC**, both staging PID/PGID 40493 and controller PID/PGID 40594 were `ABSENT_ESRCH`; targeted `ps` returned 1. The exact owned compiler-output observer found no remaining own worker. There was no private phase spec, guardian record, native result, build log, or result bundle. The sole original phase artifact was the first resource observation.

At **05:48:54.116867 UTC**, postflight reused the exact frozen runner's hash and verification functions and the original fixture loop. All **175 fixture files, 321 retained module files, 57 reused product files and their producer copies, 11 resource files, 80 original dependency files, and the 113-object archive** remained unchanged. The generated project remained `3d92c29c0f0843a90deeaaa327a1bc7f472beff44e5a0b995b219ecaf35a6791`.

The actual raw source and resource records are retained byte-for-byte under `Native/`. The intake manifest records origin path, bytes, SHA-256, mode and observed origin timestamps. It does not relabel copying time as execution time. All earlier failed routes, source, products, SDK inputs and evidence remain intact.

## Acceptance limits and next boundary

Native compilation: **NOT_RUN**. Whole19 runtime: **NOT_RUN**. App lifecycle, signing, system Share, Shortcuts and Snippet acceptance: **NOT_RUN for this attempt**. No automatic retry, cleanup, transfer to Mac1 or device action followed the refusal. Any successor requires an evidenced capacity change or separately reviewed, measured phase budget while preserving the absolute cap and original assertions.
