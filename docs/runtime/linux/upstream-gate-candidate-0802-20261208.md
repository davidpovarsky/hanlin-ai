# Original SwiptermKit 0802 candidate native probe — 8 December 2026

## Outcome

The **first and only** candidate attempt passed all twelve canonical native
functional rows on Mac1. The exact consumed upstream package was
`9b6bfa2dd81067757c0c2b771ced948a5cda1ec6` (`0.2.2026120802`), with original
producer `7a52d5dc55677c5a41e33265e63a30bd2bd986d6`. No upstream engine code,
production dependency, or existing runtime was replaced or modified.

The outer operation ran from **12:33:42.561374 to 12:34:09.181045 UTC**, exit 0,
with no timeout, retry, fallback, or source change. Native execution itself ran
from **12:34:05.786659 to 12:34:08.580361 UTC**, taking 2.793945 seconds by the
wrapper clock. The private two-job Swift build took 18.499559 seconds.

These are timings of this functional fixture, not a performance comparison. The
30-minute soak, previous simulator test, paired benchmark, and earlier source-CI
baseline remain attached to `0801`. They are not relabeled as `0802` results.

## Explicit identity and actual consumption

The harness source was committed as
`d299b7fad268f25a86052836474402fd0b81587c` before dispatch. The existing POC
runner gained an explicit, test-only `--candidate-spec` option restricted to the
canonical `all` phase. The original Swift workload remains SHA-256
`39578ad71a5603e96264c36c26ca596d4c8b2350adc5d34af952e45ac37c7ad9`, and the
default source Package.swift still pins the `0801` baseline at SHA-256
`b16bbd899f851f66e6cb7b94426b430828278cdb257af871a4a181119b99e450`.
Only the new private workspace receives a candidate consumer manifest.

Before native execution, the candidate gate verified:

- Exact public package and producer refs and current asset digests/sizes before
  build, again before native execution, and again after execution. All matched
  the frozen candidate specification; no further ref/asset change was observed
  within these checks.
- Downloaded whole-archive SHA-256 values and the immutable upstream package
  manifest hash.
- The actual clean SwiftPM checkout at `9b6bfa2…`, its manifest bytes, and the
  actual Package.resolved revision.
- Every one of the **45 extracted framework regular-file/symlink members**
  against the already verified ZIP bytes: 27 in LibSwipterm and 18 in
  LibSwiptermKernel, across their supplied platform slices.
- The compiled executable's unchanged hash before and after the run, plus the
  committed POC source hashes throughout dispatch.

| Artifact or receipt | SHA-256 |
| --- | --- |
| Candidate specification | `4a96e4664f3e19e791fe3b7f9a4c75baffa659e2d0bc2c0f069c102b099b81c3` |
| Generated consumer Package.swift | `b9a0aecb3f8fd4c86f3eb75de1a53487a0a668c692f23472890b0c1370d1cad6` |
| Original upstream Package.swift | `5283d80fb3cfddfd3b6a120b2cc18df7863ab87119674242dfe2ef638c618f97` |
| Actual Package.resolved | `98575c210391f6e067e048eaab46d7c23b67d7ad7e306df614477a7225c3f9e1` |
| LibSwipterm ZIP, 24,421,698 bytes | `1dae450aa51a29b36ae74c08282f45301d38ac8bce53854c262cec42ab9b9f19` |
| LibSwiptermKernel ZIP, 30,842,705 bytes | `bc50f0f0b4aa5dd27713a70a975c5ba9ceb1c677d41cf0abd039ebd0d4411896` |
| Executed binary, 34,995,064 bytes | `f6ffe64bdfcfffe370dde44a392b14484123f9b9cedd02eb86a91932dd8de5ff` |
| Consumed-identity receipt | `6e8ffb0b78ce816424635a8eeb8f25c4259cc76a799dbcf11f8922bdb44f7b0f` |
| Runtime receipt | `40396a3103f8a7cc651a65b3afa7a1ce75c5d2c205e41926867e2ac103a0d15a` |

The raw Swift output has not been rewritten to insert a new revision. It does
not contain an upstream revision field in the canonical all-phase rows; the
revision comes from the independently captured consumed-package evidence,
execution plan, and runtime receipt. Baseline-specific strings in the unchanged
Swift source's unused soak/benchmark modes remain unchanged, and candidate use
of those modes is rejected.

Six offline controls also passed before dispatch: the explicit candidate plan,
default baseline identity preservation, and rejection of candidate soak mode,
altered canonical workload, an unofficial repository, and a summary-only native
receipt. They are input-control tests and do not substitute for the native run.

## Actual functional observations

| Canonical check | Observed result |
| --- | --- |
| JIT state | Disabled and unprepared |
| Guest root | Fresh install from the exact previously signature-audited Alpine 3.25.0 aarch64 archive |
| Kernel boot | Original native kernel, `6.12.120-swipterm` |
| Concurrent guest processes | All eight reached readiness before release; all eight expected outputs present |
| Process output and nonzero exit | Both stdout/stderr tokens in combined PTY output; exit 7 preserved |
| Files | Exact 29-byte Unicode payload round trip |
| Controlled host mount | Allowed read passed; write, symlink escape, and parent-path escape were denied |
| Guest loopback | Original netcat fixture passed with host forwarding disabled |
| Cancellation | Original process signal returned SIGKILL termination |
| Suspend/resume | Resumed guest command succeeded |
| Shutdown | Original runtime shutdown completed |
| Completed POC | Twelve rows passed, no failed row, process exit 0 |

The rootfs SHA-256 is
`d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`.
Its previous detached-signature audit is reused as an input provenance receipt;
signature verification was not repeated inside the timed native fixture.

The new optional `blocksDevicePairing` configuration remains at its original
default **false** in this unchanged workload. This run validates compatibility
of the candidate's normal API path; it does not validate that optional inspector
or establish a general outbound network policy.

## Host and signature limits

The preflight at 12:32:42 UTC observed no active native compiler, 72% reported
free-memory percentage, approximately 50.7 GB host free disk, and an accepted
explicit storage plan for the new owned workspace. The native process's
`/usr/bin/time -l` receipt reports 201,719,808 bytes maximum RSS, zero swaps,
0.29 user seconds and 0.13 system seconds. Shared-host and fixture effects
prevent a speed or energy conclusion from these figures.

All six original framework slice binaries are static `ar` archives; read-only
codesign inspection reports that they are unsigned. This is a recorded
provenance property, not by itself proof of invalid distribution. The standalone
macOS test executable reports an ad-hoc linker signature without a team
identifier. This is not a signed Hanlin product or physical-device acceptance.

G0, complete G1, full producer reproduction, candidate advisory clearance,
product integration, device gates, performance routing, and distribution
admission remain false/pending. The candidate is not automatically selected in
either Hanlin application. The simulator/coexistence lane has its own owner and
was released only after this native attempt finished.
