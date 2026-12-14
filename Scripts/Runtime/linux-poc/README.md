# Original SwiptermKit native POC

This is an internal, standalone macOS probe for [original POC task 1220546608369952](https://app.asana.com/0/0/1220546608369952) and [HANLIN-LINUX-01](https://app.asana.com/0/0/1221274730156742). It consumes the official SwiptermKit package at an exact revision. It does not register a production Hanlin engine or replace an existing engine.

The actual 2026-12-08 execution records are in `evidence/20261208/`. The gate assessment is in `docs/runtime/linux/upstream-gate-20261208.md`. The package uses upstream release `0.2.2026120801`, commit `3ddefa0506f162e45c7191497f959726c9530334`, with checksum-pinned original binary frameworks. This is **not a full rebuild of the upstream C, Go, guest, and kernel producer**.

## Reproduce on an Apple Silicon Mac

Run from a checkout containing this directory, using a new directory outside production checkouts. The parent directory must exist. The runner refuses to overwrite an existing workspace and uses private SwiftPM/compiler caches.

```sh
python3 Scripts/Runtime/linux-poc/run_poc.py \
  --workspace /Users/m1/builds/hanlin-linux-poc-new-run \
  --phase all
```

Use `--dry-run` to print the exact plan without creating files or starting a build. `--rootfs-archive /exact/path/alpine-minirootfs-3.25.0-aarch64.tar.gz` reuses downloaded rootfs bytes after the same SHA-256 and size checks. The expected source and rootfs inputs are hard-pinned. SwiftPM verifies the upstream binary-target checksums. The runner records the installed Xcode/Swift versions, build and runtime commands, timings, binary SHA-256, output hashes, and raw output under the new workspace's `receipts/`.

The detached rootfs signature was independently verified in the committed provenance receipt. The runner verifies that exact archive hash; it does not claim to execute GPG on a Mac without GPG installed.

## Probe phases

| Phase | Executed probes |
|---|---|
| `all` | Boot, eight-process barrier, process/combined PTY/nonzero exit, Unicode file roundtrip, controlled read-only host mount boundary, guest TCP loopback, signal cancellation, suspend/resume, shutdown |
| `network_and_lifecycle` | Boot, guest loopback, signal cancellation, suspend/resume, shutdown |
| `network_only` | Boot, guest loopback, shutdown |
| `concurrency_only` | Boot, eight-process readiness barrier and release, shutdown |

Each phase also asserts that upstream JIT is disabled and unprepared. No call to `prepareJIT` exists. Loopback uses only the guest's own TCP socket. Port 38465 forwarding is explicitly disabled; the probe does not exercise external or LAN endpoints or consume credentials.

The fixture mounts only a directory created by the runner. The sibling and symlink escape markers are also runner-created. A pass proves only these exact boundary checks. It does not prove arbitrary-path confinement, outbound network policy, resource limits, or complete application sandbox security.

The public process API supplies a combined PTY stream in this probe. It does not establish separate stdout/stderr capture. Cancellation is an actual upstream process `SIGKILL` and preserved signal termination, not evidence that Swift task cancellation propagates through Hanlin.

## Evidence interpretation

Revision 1 executed the original core probes and failed the network fixture because Alpine's minimal BusyBox does not include `httpd`. Revision 2 retained that failing network receipt and completed the independent cancellation/lifecycle probes. Revision 3 corrected only that network fixture to use the available `nc` applet and passed. Revision 4 added and executed the separate eight-process barrier probe. Failed receipts are retained.

The initial immutable POC commit retains the exact source compiled for revision 4. A subsequent single canonical R5 invocation of that unchanged binary executed `all`; every concrete probe passed. The exact source is also retained as `evidence/20261208/native/harness-r4.swift`. The per-run binary SHA-256, phase, test rows, and exact measured values remain distinct. Earlier case results remain evidence of their recorded executions; R5 is a separately recorded fresh combined-mode execution. The Python convenience runner wraps the same observed native commands; its plan/syntax checks are distinct from the already recorded native executions.

The resource numbers are macOS process observations from short diagnostic runs. They are not a statistically controlled comparison, cold/warm device benchmark, energy measurement, or iPhone/iPad acceptance. `poc: passed` applies only to the selected phase. G0 and G1 remain unaccepted until the documented obligations are satisfied.

## Retention

Do not add `.build`, generated caches, rootfs archives, guest sparse disk images, or executable binaries to this repository. The source receipt inventory hashes each committed evidence file. The final executable and closed raw evidence may be retained through the existing encrypted Development Archive, with its upload/readback receipt recorded separately. No automatic deletion of the native workspace is performed.

## Same-host benchmark command mode

The benchmark mode is a separate path in the same original-package executable. It does not call the functional probe's fixed 100 ms output-drain delay. The canonical R5 functional evidence remains immutable and refers to its retained exact source snapshot.

Prepare one immutable template from the verified archive:

```sh
HanlinLinuxUpstreamPOC prepare ALPINE_ARCHIVE NEW_TEMPLATE_DIRECTORY
```

Before **each** invocation, clone that template into a new writable directory outside the timed region and retain the clone method in the comparison receipt. Never clone a previously executed root: benchmark mode atomically creates a use marker and rejects reuse.

```sh
HanlinLinuxUpstreamPOC benchmark UNIQUE_PREPARED_ROOT \
  Scripts/Runtime/linux-poc/Fixtures/shell-sum.sh \
  Scripts/Runtime/linux-poc/Fixtures/shell-sum.expected.txt
```

The script computes the integer sum 1 through 10000 using the same Alpine BusyBox shell and prints exactly `HANLIN_SHARED_SHELL_SUM=50005000\n`. The executable reads identical script bytes and passes them as one `/bin/sh -c` argument. There is no guest init wrapper hiding the command's actual termination.

A successful invocation emits one `check: benchmark` JSON row. Require `status: passed`, `guest_exit_status: 0`, both JIT fields false, exact script SHA-256, and exact complete expected normalized-output SHA-256. Raw PTY bytes are retained as base64 and SHA-256; the sole normalization is CRLF to LF. This is combined PTY output, not separate stdout/stderr streams.

`process_seconds` stops at actual guest termination before output collection. Boot, terminal setup, bounded output drain, shutdown, and total runtime have separate measurements. There is no fixed drain sleep; if expected output has not arrived, the collection loop waits in 1 ms increments for at most 2 seconds, then verifies the entire output. `total_runtime_seconds` covers boot through shutdown and excludes template creation/copy, host process launch, and final JSON serialization. A comparable external CLI-lifetime measurement should use the same host, capture method and timing wrapper for both engines. It includes each consumer's startup/output-validation/shutdown overhead and is not a pure guest instruction benchmark.

The single Mac1 benchmark-mode validation proves this new command works; it is not part of the Mac2 performance sample set. The separate comparator owner runs 5 warmup pairs followed by 30 timed pairs with alternating engine order, new writable roots, raw output/time records, and observed host load. Physical-device energy, background behavior, and steady-state product performance remain separate gates.

## Thirty-minute native-host soak

`run_poc.py --workspace /new/task-owned/path --phase soak --soak-seconds 1800 --rootfs-archive /verified/archive.tar.gz` builds the same pinned standalone executable with two compiler jobs, creates a fresh guest root from the exact audited archive, and invokes its explicit `soak` command. It does not run the canonical all-phase scenario again. The accepted duration range is 1800–3600 seconds; the actual runtime-live interval must meet the requested duration.

The soak keeps one original native runtime alive and cycles through 1, 2, and 4 guest workers. A readiness barrier confirms that all workers in each cycle are alive before release. Each computes the 1…10000 sum, reports the original kernel version and its unique run/cycle/worker ID, and must match the full expected output and the deliberate exit status (7 for even worker indices, 0 for odd indices). Each cycle also starts a separate sleep process, observes its readiness and verifies SIGKILL termination. No engine substitution or automatic retry occurs after a failure.

The fixture has a two-second cooldown after each cycle. It reuses the original functional command helper, including its 100 ms output-drain delay; cycle/command durations are therefore stability observations and must not be used as engine benchmark comparisons. Guest process identifiers are not exposed by the upstream API, so the receipt uses explicit fixture operation IDs and records the real host process PID.

Safety bounds are part of the test fixture: 768 MiB sampled process RSS, 30 seconds wall time and 20 CPU seconds per cycle, a maximum of 2000 cycles, 45 seconds without native progress, 64 MiB combined raw logs, 2 GiB minimum host free disk, and an outer duration allowance of the requested interval plus 120 seconds. The watchdog samples only the owned native process with a two-second `ps` deadline; two consecutive unavailable telemetry samples abort the owned process group. Native per-cycle samples also record Mach resident size and getrusage CPU counters. These sampled guards do not establish production kernel resource quotas.

The runner preserves stdout, stderr, sampled host RSS/CPU/load/disk, watchdog decisions, exact input/source/binary hashes and completion counts. It records failure before returning a nonzero exit. The source/runner must be committed before starting a measured run; do not edit them or the measured binary during the soak. Preserve raw results even when a correctness or host-resource failure prevents the full duration. A short or aborted run never passes the 30-minute gate.

Physical-device, Hanlin product integration, licensing, full source reproduction and distribution acceptance stay false in this receipt. The earlier canonical R5 evidence remains immutable.
