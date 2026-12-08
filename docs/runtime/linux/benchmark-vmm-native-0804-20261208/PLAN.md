# Proposed exact-0804 native / VMM host comparison

**Status: source and input assessment only. No comparison consumer has been compiled, no benchmark template has been prepared, and no new measurements have been run.** The completed VMM experiment remains frozen at controller `0cfdf2c73008f65d351d37652cf6d51636f43517` with its separate 12-check result and private archive. Parent authorization of this concrete campaign is required before compilation or execution.

## Smallest useful extension

Reuse the exact closed published-0804 native executable and add only explicit `prepare` / `benchmark` modes to the separate existing VMM consumer. Both use the already committed shell-sum workload, output contract, original SDK and exact published LibSwipterm bytes. There is no engine, native library or kernel rebuild. The current VMM binary cannot be reused for timing this workload because it has only the full functional-suite entrypoint; re-running that suite would measure a different workload.

The proposed writable scope is:

- `Scripts/Runtime/linux-poc/vmm/Sources/HanlinLinuxVMMPOC/main.swift`: explicit prepare-only and benchmark modes, retaining the original functional path. Its current package declaration stays SwiptermKit-only and pinned to 0804.
- A small route driver within the existing `Scripts/Runtime/linux-poc` benchmark lane and its focused contract tests. It reuses the preserved paired runner's clone, condition capture and native-time parsing, the reviewed `vmm_driver.guarded_invoke` / original `run_poc.invoke`, and existing statistics/collector. The immutable historical paired driver and receipts stay unchanged.
- New comparison evidence and plan documents. No canonical candidate, production registry, benchmark acceptance policy or product engine-routing change.

The pairing owner keeps the canonical `Sources/HanlinLinuxUpstreamPOC/main.swift` and `run_poc.py`. This proposal needs no modification to either file. The new driver can be invoked directly as internal POC tooling while using the existing launcher functions; it does not introduce a product execution system or benchmark framework. A fresh owned worktree from the then-current integrated root should be assigned before implementation.

## Exact reusable native input and stale label disposition

The retained executable is `/Users/m1/builds/hanlin-linux-rollback-ff770f81/native/packages/candidate/build/out/Products/Release/HanlinLinuxUpstreamPOC`: 35,142,200 bytes, SHA-256 `31a00e9df8a1fee8b842acebdd2709930d4d3d0b10420211f7b750560470f75b`. The owner independently rehashed it during this read-only assessment. The actual candidate main is SHA-256 `e7a7c5f3e4dde5f08cc8457ba9ac617ffd5ca4a36156a3c9700fc575cdc0128c`.

Every occurrence of its historical literal `3ddefa0506f162e45c7191497f959726c9530334` was inspected:

| Actual source line | Use | Behavioral effect |
| --- | --- | --- |
| 201 | Written as `upstream_revision` in `.hanlin-benchmark-origin.json` by `prepareBenchmark` | Metadata label only. The benchmark reads this JSON but checks only `rootfs_sha256`; it does not read the revision key. |
| 273 | Emitted as `upstream_revision` in benchmark JSON | Output label only, after the runtime has shut down. |
| 377 | Emitted in `soak_start` | Output label in the separate soak entrypoint, which this campaign will not invoke. |

There are no other occurrences or reads of the `upstream_revision` key in this main. The literal is not a cache key, package selector, executable selector or runtime branch. The benchmark unconditionally selects `.native(.swipterm)`, and the engine/kernel bytes come from its actual linked dependency. The rootfs check and atomic `.hanlin-benchmark-used` single-use guard remain active.

The actual candidate `Package.swift` pins `12384d711b95fce50da5ec43acba78e3be45c0b6`, SHA-256 `795a6e57886b36efb8aa522d646560c03ed67657cbcf488d96dddc9b55e425c0`. `Package.resolved` has SHA-256 `ab35c9530ae29dee6ab4def3261f846e79456ab851d67d5c1d0cde9ad7b2799b`; candidate spec SHA-256 is `c12b9974f6ab706321b3c56d3888067dfb9f84664643f9cbe2870d8d697a19c6`. The actual consumed identity receipt, SHA-256 `0c7d20c2cac34d16fa187b3a151260ec68b2d55f93427b0a2fe640db464108a2`, binds the clean package checkout, full upstream manifest, both authenticated ZIPs, extracted framework members and executed binary.

**Proposed correction policy:** preserve the original marker and original stdout byte-for-byte. Store a separate `native-harness-label-binding.json` with `rawLabelsRewritten:false`, `historicalHarnessRevisionLiteral:3ddefa…`, the three source occurrences, exact main/binary/spec/consumed-receipt hashes, and the authenticated package/producer identities. Every native sample keeps its unmodified `nativeReceipt.upstream_revision`. Its explicit assertion becomes `historicalLabelMatchesFrozenSource`; `authenticatedPackageRevision` comes only from the hash-bound external chain. The old label never supplies the new engine identity and is never silently rewritten to 0804. Any changed binary, source, spec, consumed receipt, unexpected label or incomplete binding rejects the campaign.

The proposed outer identity is package `12384d711b95fce50da5ec43acba78e3be45c0b6`, release `0.2.2026120804`, producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`, binary tag `binary.b5c4478e10b3`. A sidecar corrects the interpretation of a historical harness label; it does not alter measured bytes or turn the receipt into a different execution.

## Common workload and differing kernel routes

Use the existing unmodified `Fixtures/shell-sum.sh` (155 bytes, SHA-256 `fc1681f5034b253cfcaf5003542ef1cb631637a956dfb3ad6cc4b59f3fb35aa2`) and expected output (33 bytes, SHA-256 `49243f242cd150e49d7da8faa9adf1037810079151dfb30e15ec164047de4d0e`). The contract remains `alpine-3.25.0-aarch64-shell-sum10000-jitless`. It executes the same BusyBox shell loop summing 1–10,000 and requires exactly `HANLIN_SHARED_SHELL_SUM=50005000` plus LF and guest exit 0.

Both routes use the identical previously authenticated Alpine 3.25.0 aarch64 minirootfs (`d5b86450…b7672`), `/bin/sh -c` with the exact script bytes, working directory `/`, the same PATH/HOME/LANG, and 100×24 combined PTY capture. Only CRLF→LF normalization is permitted. The VMM mode follows the existing benchmark's phase boundaries, 1 ms bounded drain polling and no fixed drain sleep.

| Route | Exact kernel artifact / difference |
| --- | --- |
| Original native | Kernel `6.12.120-swipterm`, in the published native framework. The actual macOS framework payload is 22,662,312 bytes with SHA-256 `6ec3818bddc8e692ba7e4264375b3eea301c3fcabbe9cec1173f8538bd142eb1`. |
| Original VMM | Signed Alpine `linux-virt-7.3.8-r0.apk`, SHA-256 `367cb89d…48bad`, original `.release("7.3.8-0-virt")`; imported image SHA-256 `d2d937d4…114ea`. |
| Shared published core | Actual macOS `LibSwipterm` payload: 18,807,192 bytes, SHA-256 `b441bd1141d684cc90005e92b0bd112ef51896102307af96ce704e6965a1c1fe`. Its ZIP is `696058db…61e8` for both routes. |

These are complete original route/kernel stacks with common userspace and workload. They do not hold the kernel version constant. The comparison therefore cannot isolate an intrinsic VMM-vs-native mechanism cost or establish iOS performance.

JIT stays disabled and unprepared. Original RAM/VCPU defaults stay unchanged. Both benchmark configurations should explicitly match the retained native benchmark's `blocksDevicePairing=false` default; this is a disclosed difference from VMM functional r1, which used true. Both disable forwarding only for fixture TCP/UDP port 38465. The arithmetic workload requests no network access. No claim of outbound confinement, pairing-filter enforcement or security acceptance follows from this configuration.

## Template and invocation protocol

There is no existing prepare-only 0804 template to reuse. The full-suite VMM root and native functional/rehearsal roots have already been used and must not become benchmark templates.

1. Rehash all frozen source, binary, upstream, workload and input bindings. Build exactly one new Release VMM-only benchmark consumer, using the existing private cache/input seeding and original dependency. Require its consumed identity and actual link-map/nm/otool native-kernel exclusion before any guest boot.
2. Call the retained native executable's existing `prepare` mode once. Call the new VMM prepare-only mode once with the same rootfs and exact signed APK. Each uses the original SDK builder and reports `runtime_started:false`. VMM additionally verifies the installed release/image. Keep original native metadata, including its historical label.
3. Use fresh immutable templates with no prior boot, no `.hanlin-benchmark-used` marker and no inherited preboot snapshot. For each invocation, clone into a new private root with the existing Darwin `clonefile(2)` routine. Fail if cloning is unsupported; never silently copy a 64 GiB logical image. Clone setup is outside both engines' timed region. Template permissions and any necessary clone-only writable-mode adjustment are recorded.
4. Run 35 paired rounds: five warmup pairs, then 30 timed pairs. Alternate the engine that runs first in each pair; the 30 timed rounds have 15 pairs in each order. Each invocation has a distinct root, sample ID, invocation ID, round ID, monotonic sequence and original single-use marker. There are exactly 70 guest runtime starts in a complete campaign, plus two prepare-only operations.
5. Preserve each raw receipt, command, output, resource/time log and clone record before retiring that invocation's successful temporary root. Retirement verifies the exact owned parent/path/marker and never touches templates, shared inputs, existing runs or other owners. A failed invocation and root are preserved. No automatic replay, missing-round replacement or engine fallback occurs.

## Measurement and admission

Use the same `time -l` wrapper, original launcher and capture path for both consumers. Primary wall time is monotonic external process lifetime including launch, boot, workload, drain, validation, shutdown and JSON overhead. Keep internal boot/process/drain/shutdown intervals separately, without mixing them with external lifetime. The consumers have small harness differences; they remain visible rather than being subtracted from samples.

Record actual user/system CPU time, maximum RSS and physical footprint from native time output. Record per-invocation root logical/allocated sizes before and after, template/component/binary sizes, and host free-space observations. `storageBytes` means the invocation root's post-run allocated blocks; APFS shared extents are not exclusive physical allocation, and concurrent host free-space changes are not attributable storage costs. Rootfs input bytes and component footprints are separate named values.

Before each pair, retain bounded thermal/power/low-power/load/native-process and capacity observations. Host contention is reported, not used as an arbitrary idle/job-count gate. On the planning read at 16:00:15 UTC, this Mac reported AC power, lowpowermode 0 and load averages 1.85/1.95/2.01; `pmset` had no recorded thermal/CPU-power telemetry. That means thermal telemetry is unavailable, not that the host was thermally ideal. Energy has no common measurement in the retained native benchmark CLI and remains `UNAVAILABLE`. Telemetry timeouts remain explicit; required missing low-power or resource fields must not be invented.

The existing `runtime_benchmark_evidence.py` and `analyze_performance_results.py` remain the statistics/intake authority. Emit two `upstream` host rows (`swipterm-native` and `swipterm-vmm`) with exact source/kernel/rootfs/binary identities and the same workload ID. Preserve missing metric reasons. Use the existing median, p95 and variance calculation, plus an explicitly descriptive per-round host ratio series. Formal collector `comparisons` stays empty; physical acceptance and routing eligibility remain false. No old 0801/iSH samples are included, and no application candidate-off/on result is fabricated.

## Finite resource budget and controls

Proposed limits: one consumer build with 180-second deadline, `-j 2`, nice 19, private caches; per guest invocation 45 seconds; complete campaign deadline 600 seconds. Existing watchdog limits remain 2 GiB owned allocated storage, 4 GiB observed owned RSS, host free-disk floor 6 GiB, start free-disk minimum 8 GiB, memory-pressure start minimum 40% / runtime floor 20%, and bounded raw logs. These are operational bounds, not kernel CPU/RSS quotas. The capacity must be measured again just before dispatch, accounting for the pairing owner's current allocation and other users.

Before freezing, focused pure controls should reject a wrong native binary/source/receipt binding, a disguised stale label, mismatched output or exit, duplicate/reused invocation root, incomplete rounds, missing/nonfinite metrics and incorrect per-engine order. Reuse the already verified collector controls instead of repeating the complete suite. The first five warmups provide real new-mode execution; the prior 12-check VMM suite is not rerun or falsely attributed to the new consumer binary.

Parent review should approve the exact frozen source/spec/identity-binding record and resource plan before the single compile/campaign dispatch. This would supply one more honest host comparison; full G4 device, concurrency, workload, energy and application acceptance remains open.
