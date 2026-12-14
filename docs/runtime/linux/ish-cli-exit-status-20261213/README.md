# iSH CLI exit-status source correction — 2026-12-13

This proposal fixes a source cause of the retained iSH comparator failure: guest
`exit 7` was observed as host status `0`. The source change is limited to
`kernel/exit.c` and `main.c` of **OpenMinis/ish-arm64**, against the unchanged
upstream commit **0fd17a135e78b7a0cf08a4f5831217bbb76ed22f**. The proposed patch is
not a replacement source archive, dependency pin, SBOM, embedded-runtime adapter,
or distribution approval.

Owner: Nevo (נבו), agent-f09200fe48ce4d79b0ce37d1c5dd3f86, delegated by Matan
(מתן), conversation conv-37f1ec2403794b598be924905c5d7982. Matan owns integration,
publication and any later native admission. The source task remains open:
https://app.asana.com/0/0/1220546608369952/f.

## Source cause and correction

The pinned `sys_exit` / `sys_exit_group` encode the guest status as a wait status
(`status << 8`). `do_exit` sends the init process to `halt_system()` before the
generic `exit_hook` call. That shutdown function performs task termination,
filesystem unmounts, terminal restoration and profiler output, then unconditionally
calls `_exit(0)`. The CLI's existing `exit_handler` already knows how to decode the
status, but is not reached on this init shutdown path.

The patch passes the existing raw status to `halt_system(int status)`. At its
unchanged final `_exit`, it asks `halt_system_exit_status` for the host status.
The kernel provides a weak default returning zero, preserving the current
non-CLI behavior. CLI `main.c` provides the strong definition, using the existing
handler's expressions: normal exit `status >> 8`; signal exit
`128 + (status & 0xff)`. No host signal is raised. The original source already
uses this weak/strong separation for `restore_termios`.

All shutdown cleanup remains byte-identical except for the function signature
and final `_exit` argument. The full `do_exit` body remains byte-identical except
for passing its existing status to the sole halt call. The generic `exit_hook`,
its invocation position, and the iOS `ios_handle_exit` notification callback are
unchanged. The patch does not establish or fix an embedded iOS exit-status API.

## Source and target evidence

`source-origin.json` records all pinned upstream files and blob identities.
`source-review.json` records their UTF-8 byte counts, SHA-256 and Git blob hashes,
the two candidate hashes, forward application and reverse restoration checks,
and the complete Xcode target mapping. All nine source/license files were
verified against their pinned Git blob identities.

The Mac2 read-only census ran one pinned-tree `git grep` at
2026-12-13T04:09:43.686013Z and finished naturally in 0.18 seconds with exit 0.
It found one `halt_system` caller and the two generic hook bindings: CLI
`xX_main_Xx.h` and iOS `app/AppDelegate.m`. The original provider receipt is
retained at `receipts/pinned-complete-caller-grep.provider.json`; no source write,
checkout, lazy fetch or native execution occurred during that census.

In the pinned Xcode project, the only source phases containing root `main.c`
belong to `ish` and `MakeXcodeAutoCompleteWork`. It is not in an iOS application
source phase. Meson places `kernel/exit.c` in `libish` and links `main.c` only into
the CLI executable. These source facts support the intended separation; they do
not replace a Darwin linker check or iOS build/runtime acceptance.

`LICENSE.md` (blob21ee4d545a192e8400a4baa16301491450bd827d) and `LICENSE.IOS`
(blob106cfd4667fac19391c49aebd1d4c96e04436d00) were read and retained unchanged.
All existing licensing/distribution gates remain in force.

## Actual bounded regression

The single local run finished at **2026-12-13T04:22:39.395981Z**, in 0.311116
seconds, using Debian GCC 14.2.0. The receipt is `regression-r1/result.json`,
28,811 bytes, SHA-256
`498e7b35a33824cd4cb0ef198fb0c899562022d6235f7a0477ab6f9593f46223`.

The test extracts the complete original and candidate shutdown functions
verbatim, plus the candidate weak and strong status functions. Controlled
dependencies stand in for guest tasks, mounts, sleep, signal delivery and
profiler I/O. The final `_exit` is real: the parent records the process return
code. There is no guest engine, iSH binary, network operation or native host entry.

| Controls | Actual result | Scope |
| --- | --- | --- |
| 4 original-body controls | PASS as defect controls | Zero exits remain zero; two required guest-7 cases reproduce host zero. Their expected control value is zero, so these are not failed executions of the regression runner. |
| 14 CLI candidate cases | PASS | Statuses 0, 1, 7, 42, 255 and raw signals 9/15 produce 0, 1, 7, 42, 255, 137, 143. Each runs with no task and with a persistent task fixture. |
| 6 non-CLI candidate cases | PASS | Zero, guest 7 and raw signal 15 all preserve host zero, with both task fixtures. |
| Cleanup invocation order | PASS within controlled fixture | Guest TERM, wait, guest KILL, wait, host-thread TERM where applicable; mount lock, two unmounts, unlock, terminal restoration, both profiler calls. |
| Link selection | PASS on local ELF toolchain | `nm` reports weak `W` for the default and strong `T` for the CLI definition. |

Registered atexit and generic-exit-hook sentinels never ran, preserving the
existing forced-exit shutdown behavior at this seam. The unchanged cleanup body
and forward/reverse patch checks provide separate source evidence. The fixture
does not prove real task cancellation, mount I/O, terminal hardware behavior,
Darwin weak linking, or native iSH execution.

The runner enforces a new output directory, exact source hashes, a 40-second
work deadline, 10-second compiler and 2-second case bounds, and per-child
128 MiB address space / 5 CPU seconds / 4 MiB file-size limits. Timeout cleanup
allows a separate one-second TERM wait and one-second KILL wait; final receipt
writing is outside the work deadline. It does not install tools, retry timeouts
or overwrite the baseline. The actual run took 0.311116 seconds, and output before
the receipt was 68,176 bytes. There are 24 cases and 30 recorded commands.

## Acceptance still required

The historical native receipt still says expected guest `7`, observed host `0`,
and the original functional summary remains seven PASS / one FAIL. That evidence
belongs to the unmodified comparator, not to this candidate. S10's parent-runner
exit correction is a separate change and does not close this failure.

Before native acceptance, bind a new isolated native candidate to the unchanged
upstream commit plus this exact patch; preserve original binary/rootfs/receipts
and the source-archive/SBOM identities. Reuse the original engine, compiler/build
mechanism and affected original exit checks under a fresh resource/owner admission.
Record the resulting executable identity and raw statuses. Matan owns admission;
the concrete continuation is being recovered from the original cached inputs.
No current Mac/GCP execution permission is implied by this source package.

| Gate | Current status |
| --- | --- |
| Source patch and identity preservation | Verified locally; independent source review pending its own receipt |
| Original-function regression | PASS, limited as described above |
| Native iSH BUILD PASS | NOT_RUN for candidate |
| Native CLI acceptance | NOT_RUN for candidate; historical failure retained |
| iOS build / runtime compatibility | NOT_RUN for candidate |
| PHYSICAL PASS / TestFlight | NOT_RUN / NOT_RUN |
| Source custody / distribution | Unchanged 243/266; G0/G1/G6 and existing distribution gates remain open |

The reproducible regression command requires separate pinned-original and
patched-candidate source directories, then a new result directory:

```sh
python3 verify_halt_exit.py --original /path/to/pinned-original \
  --candidate /path/to/patched-candidate --output /path/to/new-result
```

The completed run does not need repetition for peer source review. A later
native test must retain its own distinct scope and receipt.
