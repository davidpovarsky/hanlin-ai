# Same-Mac host measurements: original iSH and SwiptermKit

Recorded 2026-12-08 for conversation `conv-ff770f81be75451e8b0afb40f1d7e7da`,
[LINUX06](https://app.asana.com/0/0/1221274717703468) and the
[original POC task](https://app.asana.com/0/0/1220546608369952).

## What was measured

**70 independent original-consumer invocations completed:** five warmups and
30 timed invocations per engine, paired on the same Mac2 with alternating engine
order. Every invocation returned the exact expected complete normalized output.
Swipterm's 35 native receipts additionally report actual guest exit status zero,
JIT disabled, and JIT unprepared. The original iSH CLI's independently reproduced
nonzero-exit propagation defect remains **FAILED**; successful arithmetic output
does not repair that capability.

These are descriptive measurements of one short host workload. They do not
establish intrinsic engine superiority, physical iOS/iPadOS performance, Hanlin
application behavior, distribution readiness, or automatic routing eligibility.
The common measurement includes the two consumers' different launch, boot,
output handling, validation, and shutdown behavior.

The experiment was interrupted after 30 completed invocations when read-only
host `ps` telemetry timed out. All original observations were retained, including
a slow Swipterm invocation. After verifying the completed pairs and raw hashes,
only the remaining 40 invocations ran. There was a 256.808-second gap between
the last completed invocation in the first segment and the first new invocation.
No warmup or completed workload was replayed, no outlier was removed, and no
engine fallback occurred. The final receipt expressly marks the campaign as
noncontinuous.

## Results for the 30 timed invocations per engine

The common wall metric is monotonic time around the same
`/usr/bin/time -l` + `Popen.communicate` capture wrapper. Image preparation,
cloning, host condition queries, and clone retirement occur outside this timed
region. Time includes host process creation, each consumer's boot/execution,
output collection, validation, shutdown, and, for the Swipterm POC, its JSON
serialization. `/usr/bin/time` independently records CPU time, maximum RSS, and
peak process footprint. Its CPU values have the precision present in the raw
printed records.

| Metric | Original iSH CLI | Original-package Swipterm POC |
| --- | ---: | ---: |
| Timed / warmup invocations | 30 / 5 | 30 / 5 |
| Complete expected output | 35 / 35 | 35 / 35 |
| External wall median | 748.747 ms | 1,004.475 ms |
| External wall p95 | 944.040 ms | 1,188.846 ms |
| External wall mean | 766.711 ms | 1,341.469 ms |
| External wall maximum | 950.783 ms | **11,154.580 ms** |
| External wall sample standard deviation | 59.799 ms | 1,854.641 ms |
| External wall sample variance | 3,575.979 ms² | 3,439,693.825 ms² |
| External wall coefficient of variation | 7.799% | 138.254% |
| Host process CPU median | 700 ms | 795 ms |
| Host process CPU p95 | 750 ms | 980 ms |
| Maximum RSS median | 7,127,040 bytes | 180,961,280 bytes |
| Maximum RSS p95 | 7,176,192 bytes | 189,579,264 bytes |
| Peak process footprint median | 5,603,712 bytes | 155,198,484 bytes |
| Peak process footprint p95 | 5,669,272 bytes | 163,808,264 bytes |

Statistics reuse the existing `Scripts/CI/analyze_performance_results.py`
implementation: nearest-rank p95 and sample variance with denominator `n-1`.
The original analysis source hash is retained. The current collector at
`2e713a7de72b546387ac2c0e670503f910eca225` independently ingested these actual raw
rows once and produced identical wall statistics. This was a data intake, not a
repeat of the native experiment or its existing test suite.

The midpoint of the 30 paired Swipterm/iSH external-duration ratios is 1.3414;
the maximum paired ratio is 11.7320. These ratios describe this workload and
these consumer programs. They must not be used as general engine rankings.

### The slow observation and shared-host conditions

Swipterm invocation `mac2-timed-14-swipterm` took 11,154.580 ms externally. Its
original native receipt reports 10,752.647 ms in the guest-process interval;
host CPU time was 1,170 ms. The next `ps` query timed out after ten seconds.
The evidence does not establish whether host scheduling, I/O, engine behavior,
or another cause explains the delay. The observation remains in every statistic.
With only 30 observations, p95 is an order statistic; the maximum and variance
are therefore displayed alongside it.

The 35 pair snapshots recorded one-minute host load averages from **11.53 to
28.30** on a ten-core Mac. The sampled basenames `xcodebuild`, `swift-frontend`,
`clang`, `ninja`, and `make` were zero in those completed snapshots. That does
not establish an idle host or attribute the load to a particular process.
Thermal/performance/CPU-power warning telemetry was not recorded by `pmset`.
It is labelled unavailable, not normal. AC power and `lowpowermode 0` were
actually observed. No device energy measurement was taken.

The automatically generated summary initially contained a generic preflight
phrase about concurrent native work. The original generated JSON is preserved;
the published summary corrects only that wording to the actual process-snapshot
evidence. Its clarification receipt states that all raw samples and statistics
are unchanged.

### Internal Swipterm phases, without an iSH phase comparison

The original-package POC exposes separate native phases. For its 30 timed
invocations, boot median/p95 are 240.262/305.513 ms, process median/p95 are
729.619/873.786 ms, output-drain median/p95 are 0.160/6.833 ms, and shutdown
median/p95 are 10.579/17.210 ms. The process clock stops at actual guest
termination. There is no fixed 100 ms drain delay in benchmark mode.

The original standalone iSH CLI does not expose equivalent phase boundaries.
Its missing phase values remain unavailable. Internal Swipterm process time
must not be compared directly with iSH's full external lifetime.

## Exact source, artifacts, workload, and environment

| Input | Identity |
| --- | --- |
| Host | Mac2, Mac14,12, ARM64, ten cores, 16 GiB; macOS 27.0 (26A428) |
| Toolchain | Xcode 27.0 (27A266a); Apple Swift 6.4 (swiftlang-6.4.0.34.1); Apple clang 21.0.0 |
| iSH original source | `OpenMinis/ish-arm64` at `0fd17a135e78b7a0cf08a4f5831217bbb76ed22f`; unchanged, Release, `guest_arch=arm64`, `kernel=ish`, `engine=asbestos`, `jit=false` |
| iSH CLI SHA-256 | `da53beee44c9aee9d7de8ff7ccb7caa2da4d05f1644bef30bfbd7b16c3822fa0` |
| iSH emulated kernel | `4.20.69-ish`; built `libish.a` SHA-256 `9065ae04409532b02eceef63d7ab9dd0c0839844675fde9b2f36489a5d59de07` |
| POC driver source | Published Hanlin commit `2da28038875fd4941ac37b0c1799ea5f0f57e8de`; all seven handed-off source/fixture file hashes reverified on Mac2 |
| POC main.swift SHA-256 | `9940e9ea5d81435de2f8e77d43ae274628212d21d441a426a21940f0afd37c75` |
| Official SwiptermKit revision | `3ddefa0506f162e45c7191497f959726c9530334`, release `0.2.2026120801` |
| Mac2 POC CLI SHA-256 | `39da532b58501c0c90a1ad6f64371eb359ac22b55ab01c91780dbce2a9f466af` |
| Original LibSwipterm native framework SHA-256 | `f40c702902892497bf8d524b2efabfb29e0a75514290155afd69643312071c47` |
| Original native kernel framework SHA-256 | `548b59868ea201abe724080a54271b5ff4a116c1522930104bd5711d4f3b2fbc` |
| Swipterm kernel version | `6.12.120-swipterm`, observed by the source-gate POC; the exact same native framework hash was independently verified on Mac2 |
| Common rootfs archive | Official Alpine 3.25.0 AArch64, 4,043,683 bytes; SHA-256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672` |
| Common shell script SHA-256 | `fc1681f5034b253cfcaf5003542ef1cb631637a956dfb3ad6cc4b59f3fb35aa2` |
| Expected complete LF output SHA-256 | `49243f242cd150e49d7da8faa9adf1037810079151dfb30e15ec164047de4d0e` |

Both engines receive the exact canonical script bytes as `/bin/sh -c SCRIPT`.
BusyBox ash computes the sum from 1 through 10000 and prints only
`HANLIN_SHARED_SHELL_SUM=50005000\n`. iSH supplies pipe output. Swipterm supplies
combined PTY output. The only output normalization is CRLF to LF; original bytes,
hashes, native JSON, and expected complete output remain preserved. The
consumers retain their original environment/startup behavior; this integer
builtin workload does not test environment equivalence or separate PTY streams.

The POC was rebuilt on Mac2 from the exact handed-off source, in Release with
two compiler jobs, using private SwiftPM/cache/config/security/module paths.
SwiftPM consumed the official checksum-pinned frameworks. The build's observed
elapsed time was approximately 22 seconds. This is not a full source rebuild of
the upstream kernel/C/Go producer. Both consumer binaries have ad hoc local
signatures, with no distribution TeamIdentifier. No signed app or IPA was built
by this measurement lane.

## Root and lifecycle isolation

Original `fakefsify` prepared a new iSH template, and original
`LinuxRootImageBuilder` prepared a separate Swipterm template from the same
verified archive. Neither template had been used by the earlier functional
suite. Before each invocation, directory traversal invokes Darwin `clonefile(2)`
for regular files, with no full-copy fallback. This matters because the Swipterm
image is logically 64 GiB but initially occupies approximately 14 MB on disk.
The two prepared filesystem formats are different; the common identity is the
verified archive input and guest workload, not identical transformed disk bytes.

Every invocation has a new writable root and unique invocation/sample identity.
Swipterm atomically claims its root with its original benchmark marker. The
comparison harness records ownership and clone receipts for both engines. Only
its own completed clone is retired, after raw streams and the sample receipt
have been persisted. No root or completed invocation is reused. At completion,
the active-root directory is empty. Templates, binaries, source, and evidence
remain retained in the owned workspace.

Five excluded warmup pairs precede the timed series. All timed invocations use
fresh processes and guest roots; host filesystem caches were not purged. The
interruption means cache evolution and shared-host activity were uncontrolled.
Prepared-image creation, cloning, and retirement are excluded from the reported
common metric. This is consequently not an install or first-use product test.

## Integrity, intake, and reproduction

`benchmark-host-paired/host-matrix.json` contains two explicit host rows:
`ish` reference and `swipterm-upstream`. Their raw JSONL series contain all 35
observations each. The current existing intake returned:

```json
{
  "status": "MEASUREMENTS_COMPLETE",
  "physicalAcceptance": "NOT_ESTABLISHED_BY_INTAKE",
  "eligibleToChangeRouting": false,
  "comparisons": []
}
```

The integrity audit verifies 70 unique identities, exact alternating pair order,
280 raw stream/condition references, every complete expected output,
and the exact preserved first-segment prefixes. The execution, clone, and
resource-parser functions are byte-identical between the initial and resumed
collectors; only telemetry failure handling and verified remaining-pair
admission changed. Both collector sources, the original timeout, the original
summary, the clarification, and all observations are included. The manifest
hashes every packaged file. No binary frameworks, credentials, private caches,
guest disk images, or signing material are included in Git.

To revalidate the recorded data using a checkout containing the current intake:

```sh
python3 Scripts/Runtime/run_runtime_tooling_acceptance.py \
  --benchmark-evidence docs/runtime/linux/benchmark-host-paired/host-matrix.json \
  --output-dir /tmp/hanlin-host-benchmark-review
```

This validates existing evidence and starts no native workload. The packaged
collector scripts are the exact historical execution records, with their
recorded host paths and ownership guards. A new experiment requires a new
workspace/campaign; it must not silently append to or overwrite this series.

## Remaining gates

The [original iSH comparator report](benchmark-ish-comparator.md) remains the
source of its failed standalone CLI error capability and narrower functional
checks. The Swipterm POC's own functional/device/source evidence is separate.
This host series does not close G0 licensing, G1 full-source/physical feasibility,
the full LINUX06 engine/application/workload matrix, signed application size,
energy, thermal characterization, iOS background lifecycle, sustained load,
parallel product jobs, SDK/MCP/Agents/Studio integration, or TestFlight gates.
Existing engine selection and routing defaults remain unchanged.
