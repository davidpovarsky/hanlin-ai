# Original SwiptermKit native stability soak — 8 December 2026

## Verified result and scope

One original JITless native-kernel runtime remained alive for **1,800.021896833
monotonic seconds**, from **11:50:24 to 12:20:24 UTC**, in an isolated macOS
standalone POC on Mac1. The completed frozen run and the independent receipt
analysis both passed. No engine was restarted or substituted, and no workload was
rerun to obtain this result.

The measured upstream is **`0.2.2026120801`**, package commit
`3ddefa0506f162e45c7191497f959726c9530334`. The POC source was frozen at
`ee720a30da0a22fce85e33b772de40d8ae80d1de` before dispatch. The subsequent `0802`
release is a separate candidate and receives no acceptance from this run.

This passes the bounded native-host functional-soak portion of the original POC.
It does not establish product integration, physical-device acceptance, a
performance advantage, indefinite stability, leak freedom, or distribution
permission. G0 and the full G1 acceptance remain false.

## Work performed and verified

The original runtime booted once with JIT disabled and unprepared. Each cycle
used an explicit readiness barrier, then ran one, two, or four concurrent guest
shell workers. Each worker computed the sum of 1 through 10,000, emitted its
unique run/cycle/worker identity and the expected `6.12.120-swipterm` kernel
version, and exited with the specified status. Each cycle also started a guest
sleep process, observed its ready file, sent the original upstream SIGKILL
operation, and verified the resulting signal termination.

| Check | Actual result |
| --- | ---: |
| Completed cycles | 590 |
| Cycles with 1 / 2 / 4 workers | 197 / 197 / 196 |
| Worker operations with full expected output | 1,375 |
| Deliberate exit-status 7 checks | 786 |
| Deliberate exit-status 0 checks | 589 |
| Ready-before-SIGKILL checks | 590 |
| Total guest operations checked | 1,965 |
| Native structured rows retained | 3,148 |
| Failed native rows, output mismatches, unexpected statuses | 0 |
| Host samples available / attempted | 330 / 330 |
| Whole-process exit / watchdog failures | 0 / none |

The safety bounds were 768 MiB sampled process RSS, 30 seconds per cycle,
20 process CPU seconds per cycle, 45 seconds without native progress, a
1,920-second whole-native watchdog, 64 MiB of raw output, and at least 2 GiB
host free disk. The source runner used two compiler jobs and private caches.
The native build took 18.692 seconds before the timed live-runtime interval.

## Resources and interpretation

| Metric | Observation |
| --- | ---: |
| Initial native RSS after boot | 177,946,624 bytes (169.703 MiB) |
| Final native RSS | 247,676,928 bytes (236.203 MiB) |
| Initial-to-final RSS growth | 69,730,304 bytes (66.5 MiB) |
| Maximum of all 1,182 native resource samples | 249,118,720 bytes (237.578 MiB) |
| Maximum external `ps` process RSS | 249,167,872 bytes (237.625 MiB) |
| Own-process CPU over the live interval | 962.094 seconds |
| CPU time / live time | 53.449% of one core on average |
| Maximum observed cycle wall time | 1.739 seconds |
| Maximum observed cycle process CPU | 3.347 seconds |
| Median / maximum SIGKILL-to-termination interval | 0.501 / 7.597 milliseconds |

RSS increased during the run. A linear fit of post-five-minute native cycle
samples is approximately 1.70 million bytes per minute; the raw samples and the
calculation are retained. The fixture intentionally creates a new guest
directory and readiness files per cycle and retains them. File-system caches,
allocator behavior, the fixture, or the engine may contribute to resident-memory
changes; this run does not isolate their contributions or rule out a leak.
A longer, separate memory investigation would be needed for such a conclusion.

The aggregate process CPU includes the original engine and the test harness.
The functional helper includes a fixed 100 ms output-drain delay, readiness
barriers, cancellation work, and a two-second between-cycle cooldown. These
durations are functional-soak observations and must not be presented as an
engine speed comparison.

The external `ps` sample range includes process startup before runtime boot; its
very small first RSS sample is not a booted-runtime memory footprint. The table
uses the native post-boot sample for initial runtime RSS.

## Independent closeout and identity checks

Peer review identified that the frozen harness emits its final RSS without an
inline final-cap check, and its outer runner primarily validates aggregate
counts. The live source was not changed or restarted. The independent offline
analyzer closed these evidence gaps after completion by checking:

- Every initial, cycle-start, cycle-completion, final, and available host RSS
  sample against the cap, including all 1,182 native resource samples.
- Exact event order, run/cycle/worker/cancellation identities, concurrency
  sequence, complete normalized stdout and SHA-256 values, and each required
  exit or signal result.
- Finite nonnegative durations, CPU/load values, increasing live time,
  before/after cumulative CPU agreement, full duration, and count reconciliation.
- Raw log hashes and the exact retained source, binary, and rootfs bytes after
  completion. The retained dependency checkout is clean and resolves to the
  expected immutable package commit, matching `Package.resolved`.

The analyzer completed once on the closed real receipts, exit 0, in about
0.148 seconds. Its source SHA-256 is
`aeed3bc56024bc722f88117995d602d7c02f5b2c5c6cbdcebc5dcf2b142f6972`.

The executed native binary SHA-256 is
`c2108eb258bbc22b7a2ff9be381f710195cc7ac9ae10b2d7e32dc8d617a96275`.
The guest archive is the previously signature-audited official Alpine 3.25.0
aarch64 rootfs, rehashed on this run as
`d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`.
Signature verification was not repeated in the timed workload. Source and byte
identity checks are not a claim of deterministic producer rebuild equality.

Two setup-only storage-plan rejections occurred before any native build: the
helper first required an existing isolated workspace and then required the
dependency manifest to reside inside it. The corrected explicit plan passed;
all rejected and corrected receipts are retained. No other workspace, cache,
release, or simulator was removed or changed by this soak.

## Shared-host observations

The host was shared. Another authorized lane compiled a metadata vulnerability
scanner with `nice 10`, `GOMAXPROCS=2`, and `-p=2` between 11:58:28.738 and
11:58:39.455 UTC, using at most 274,415,616 bytes reported RSS, and scanned a
closed old binary until 11:58:40.683 UTC. It did not execute another engine.
The exact window and resource receipt supplied by its owner are recorded in
`concurrent-host-observations.json`.

The coordinator separately collected one bounded read-only `powermetrics`
window between 12:16:35.999 and 12:16:41.830 UTC. Its five CPU power samples
were 5,695, 115, 2,654, 96, and 98 mW, with five nominal thermal-pressure
observations. The raw host receipt is content-bound in the context file.
These are shared-host observations over a few seconds. They do not measure the
whole 30-minute energy cost or establish per-engine or physical iOS device energy.

## Retention

The evidence directory retains the frozen source snapshot, exact resolved
dependency, launch and storage-plan receipts, build and raw native output,
330 host samples, independent analyzer and execution receipt, derived cycle CSV,
resource identity checks, and a file manifest. The encrypted closed archive also
contains the executed binary, exact guest input archive, and original upstream
source archive. Its offload/readback/restore receipts are recorded separately
when those operations finish. No live cache or writable guest image is used as
the archive source.

The canonical R5 summary remains unchanged at SHA-256
`134a3ceda312a99cc3f2f9853ff19c89c9193deb0d70d71e287f9e595b12f65e`.
