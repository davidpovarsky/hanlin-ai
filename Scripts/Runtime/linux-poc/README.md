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
