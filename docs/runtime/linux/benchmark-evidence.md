# Runtime benchmark evidence

This is the evidence intake extension for **HANLIN-LINUX-06**. It extends
`Scripts/Runtime/run_runtime_tooling_acceptance.py` and reuses
`Scripts/CI/analyze_performance_results.py` for statistics. It does not add an
executor, queue, engine registry, package manager or automatic routing policy.

## Current result

`benchmark-current.json` is an explicit **unmeasured** matrix: 1,052 obligations
cover 14 engine/reference labels, both Hanlin consumers where applicable,
baseline/candidate-off/candidate-on, cold/warm and 1/2/4 concurrent work.
These labels identify comparison subjects; they do not assert that every
subject or workload is supported or installed. Guest product rows are blocked
by G0/G1; other rows are NOT_RUN. No timing, CPU, memory, energy, error rate or
device-performance result has been invented.

The inspected source baseline is
`b597867b63772a6bf8e691348466bafaf7fbe5b6`. MiniApps' separately inspected source
is `47b3db96c19146f05ff87190777635c3e410a7c2`. Future executed rows identify their
actual signed build separately; these source snapshots are not signed builds.
Any macOS Swipterm proof remains host evidence and cannot satisfy this iPad
matrix. Existing historical acceptance results remain separate until their
exact provenance is positively matched.

## Collect an existing evidence bundle

Use the original collector's explicit evidence-only mode:

```sh
python3 Scripts/Runtime/run_runtime_tooling_acceptance.py \
  --benchmark-evidence docs/runtime/linux/benchmark-current.json \
  --output-dir /absolute/owned/evidence-output
```

This reads files and writes `runtime-benchmark-evidence.json` and `.md`. It
starts no Xcode command, guest, package install or benchmark. Exit 1 means the
measurements are incomplete or failed; exit 2 means the manifest is invalid.
Exit 0 means every requested row contains sufficient consistent measurements.
**It does not mean G0/G1, physical acceptance, release approval or a routing
change passed.** `physicalAcceptance` remains `NOT_ESTABLISHED_BY_INTAKE` and
`eligibleToChangeRouting` remains false. Native acceptance arguments and
behavior are unchanged when `--benchmark-evidence` is absent.

## Manifest and identity contract

The JSON envelope contains `schemaVersion: 1`, `campaignID`, a full lowercase
40-character `sourceSHA`, `matrix`, `observations`, and optional `comparisons`.
Duplicate JSON keys and non-finite values are rejected.

Each matrix row has a unique `id`, `engineID`, `consumer`, `workloadID`,
`variant`, `cacheState`, `concurrency`, and `measurementClass`.

- Consumers: `hanlin-ai`, `hanlin-miniapps`, `swipterm-upstream`, `ish`,
  `openminis`, `piston`.
- Variants: `baseline`, `candidate-off`, `candidate-on`, `upstream`,
  `reference`, `remote`.
- Cache states: `cold`, `warm`, `first-run`.
- Concurrency: 1, 2, or 4. Measurement class: `short` or `long`.

Every observation references a requested row. Duplicate or unknown rows are
rejected. `NOT_RUN` and `BLOCKED` require a reason and cannot carry measured
samples. `UNAVAILABLE` also requires an actual capability-evidence artifact;
a missing run never proves lack of support. An absent observation is `MISSING`.

An `EXECUTED` observation supplies the following objects and values:

| Field | Required evidence |
|---|---|
| `environment` | `kind` physical/simulator/host/remote; observed `platform`, `osVersion`, `hardwareModel`, `architecture`, `toolchain`, pseudonymous `deviceIdentitySHA256` |
| `build` | Actual `product`, `configuration`, `buildID`, full `sourceSHA`, `artifactSHA256`, and `variant` matching the matrix |
| `engine` | Matching `id`, observed `version`, HTTPS `sourceURL`, `binarySHA256`, `provenanceKind` |
| Git provenance | `provenanceKind: upstream-git` and full `sourceSHA` |
| System provenance | `provenanceKind: system-framework`, actual `sourceRevision` and `bundleIdentifier`; do not invent a Git commit for Apple's framework |
| Package provenance | `provenanceKind: package-integrity`, actual `sourceRevision` and original `packageIntegrity` |
| Linux image provenance | For Swipterm/iSH/OpenMinis: `kernelVersion`, `kernelSHA256`, `rootfsVersion`, `rootfsSHA256` |
| `workload` | Matching `id`, frozen `version`, `inputSHA256`, `argumentsSHA256`, and `expectedOutputSHA256` |
| Producer | Original `collector` identifier, `evidenceKind: raw-execution`, `independentInvocations: true`, `clock: monotonic` |
| `rawSamples` | Reference to the original chronological JSONL samples |

Candidate-off/on build source must equal the campaign source. Baselines may
reference their own earlier source. Hashes are exact lowercase SHA-256 unless
explicitly called Git SHA. An artifact reference is
`{"path":"relative/file","sha256":"...","bytes":123}`. Absolute paths,
traversal, symlinks, missing artifacts and byte/hash mismatches are rejected.
Keep original bytes; do not rewrite historical receipts to the candidate SHA.

For iOS/iPadOS `physical` rows, `deviceReceipt` and `signingReceipt` reference
the release owner's original verification receipts. Each requires
`status: EXECUTED_PASS`, the same `artifactSHA256` and `sourceSHA` as the build.
The device receipt also binds `physical: true`, `platform`, and
`deviceIdentitySHA256`. The signing receipt records its real
`verificationCommand` and `signedExecutableSHA256`. If the existing verifier
has another schema, preserve its original output and produce a traceable
normalization rather than altering the original receipt.

**Hash checking proves file consistency, not the truth or authenticity of a
claim.** The existing signing/device owners must authenticate original
receipts and their source. This module never treats self-reported booleans or
unit-test fixtures as final physical acceptance.

## Raw samples and statistics

Each JSONL line records `rowID`, matching `concurrency`, unique `sampleID`,
globally unique `invocationID`, chronological integer `sequence`, `phase`
(`warmup` or `timed`), timed `roundID`, `wallMs`, actual `status`, and
`outputSHA256`. Supported terminal statuses are passed, failed, crashed,
cancelled, timed-out, interrupted. Any output mismatch or non-passing status
keeps the row FAILED; successful timings cannot hide failed invocations.

All samples record `conditions`: `thermalState`, `powerState`, `networkState`,
`cacheState`, `lowPowerMode`, and actual `batteryPercent` on physical devices.
Warmups precede timed samples. A short row requires at least 5 warmups and 30
independent timed samples; a long row requires at least 5 warmups and 5 timed
samples. Fewer samples remain `INSUFFICIENT_SAMPLES`.

The following metric keys must each contain a finite nonnegative measurement
or an explicit reason in `unavailableMetrics`: `cpuMs`, `peakRSSBytes`,
`physicalFootprintBytes`, `energyJoules`, `storageBytes`, `ipaBytes`,
`rootfsBytes`, `bootMs`, `installMs`, `cancelMs`, `networkMs`, `uiHitchMs`.
An unsupported metric is never represented as zero. Missing/partial series
remain distinguishable from fully measured series. Energy requires real
Instruments/MetricKit evidence when available; CPU or wall time is not an
energy substitute. Remote Piston requires network latency separately.

The original statistics implementation supplies count, mean, median,
minimum, maximum, sample variance (denominator n−1), standard deviation,
coefficient of variation and nearest-rank p95 (rank ceil(0.95n)). Raw samples
are retained. Reported error rate covers warmup and timed invocations and
includes their failure IDs.

## Comparisons and routing

Each comparison declares an `id`, `baseline` row ID and `candidate` row ID.
Both rows need sufficient successful physical iOS/iPadOS samples, identical
device/OS/toolchain/configuration/workload/input/output identities, equal
execution dimensions, paired round IDs and actually alternating sequence
numbers. Paired thermal/power/network conditions must match. Feature-regression
comparisons must use the same app consumer. A macOS, simulator, remote,
unpaired, changed-fixture or changed-device series is not comparable.

The collector reports descriptive p95 delta only. The proposed 5% off-state
budget must be ratified from real baseline data; it is not a fabricated
threshold approval. A default-engine change still requires correctness,
capability coverage, statistically meaningful benefit, physical acceptance
and the existing routing decision. No observation, fallback or failed command
is rerun by this module.

## Scope still open

Real device execution, candidate builds, first-run/image installation,
30–60-minute bounded soak, jetsam/memory pressure, UI responsiveness, background
expiry, filesystem/network security, complete chat/agent/tool and MiniApp/Studio
scenarios, signing and TestFlight remain independent required gates. This
tooling and its synthetic negative tests are not completion evidence for those
tasks. Do not mark HANLIN-LINUX-06 complete from a validator test pass.

## Evidence intake resource limits

The existing collector rejects oversized input before reading or hashing it: manifests are limited to 4 MiB, raw sample artifacts to 16 MiB, and receipts/capability evidence to 1 MiB. Each raw JSONL record is limited to 64 KiB and each row to 10,000 samples. The declared byte count must match the observed regular file. Reads remain bounded if a file grows during intake. These limits govern evidence files only; they do not alter any runtime workload quota. Comparison IDs must be unique and reference two distinct existing rows.

## Focused jobs without selected performance measurements

The original unsigned-app workflow also analyzes focused jobs that do not select the performance suite. It supplies --unselected-reason only in its existing non-performance branch, alongside --no-require-canonical-flows. With no raw records, the report remains NOT_RUN, selection_status=NOT_SELECTED, and hard_gate_passed=false, while the informational reporting step exits successfully. Any malformed/failed sample still fails; canonical campaigns reject the exemption. This preserves unrelated release validation without inventing benchmark acceptance. The original dedicated performance workflow now runs these tooling regression tests, uses the shared stable Xcode 27+ selector, and passes observed SDK/configuration metadata.
