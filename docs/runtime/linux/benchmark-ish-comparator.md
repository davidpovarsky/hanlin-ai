# Original iSH ARM64 / OpenMinis comparator: host feasibility evidence

Recorded 2026-12-08, conversation `conv-ff770f81be75451e8b0afb40f1d7e7da`.
Task: [ISH-ARM64-07](https://app.asana.com/0/0/1220546608369952), alongside
[LINUX06 / MASTER](https://app.asana.com/0/0/1221274717260888).

## Outcome and limits

The unchanged original iSH ARM64 source pinned by OpenMinis was built and actually
executed on Mac2. Original `fakefsify` imported the separately downloaded,
hash-verified Alpine 3.25.0 AArch64 minirootfs. The bounded feasibility suite has
**7 passing checks and 1 failing check**, including the rootfs import. The failing
check is significant: the standalone CLI reports host exit status zero when its
initial guest command exits with a nonzero status.

This establishes a working macOS interpreter build and several actual guest
operations. It does not establish physical iOS/iPadOS operation, the behavior of
iSH's embedded API, OpenMinis application behavior, Hanlin integration, license
clearance, distribution signing, device performance, or equivalence with the
Swipterm POC running on another Mac. No engine was replaced or registered in
Hanlin. No upstream engine source was edited. No private distribution or
TestFlight acceptance is claimed.

## Exact inputs and environment

| Item | Recorded identity |
| --- | --- |
| OpenMinis reference | `OpenMinis/OpenMinis` main at `1a71df0f381cefde80bf912b723de6f9831bc177`; root coordinator verified `deps/ish` pin before handoff |
| Built source | `https://github.com/OpenMinis/ish-arm64`, detached `0fd17a135e78b7a0cf08a4f5831217bbb76ed22f` |
| Dirty source | Empty `git status --porcelain`, before and after build/run |
| Configuration | Original Meson, Release, `guest_arch=arm64`, `kernel=ish`, `engine=asbestos`, `jit=false` |
| Host | Mac2, Mac14,12, ARM64, 10 CPU cores, 16 GiB RAM |
| OS / compiler | macOS 27.0 (26A428), Xcode 27.0 (27A266a), Apple clang 21.0.0 |
| Build tooling | Meson 1.7.2; Ninja wheel 1.11.1.4; pkgconf 3.0.11; libarchive 3.8.11 |
| VDSO linker | Official Zig 0.15.2 binary, bundled LLD 20.1.2, invoked only as `zig ld.lld`; native compiler remains Apple clang |
| Rootfs | Official Alpine `alpine-minirootfs-3.25.0-aarch64.tar.gz`, 4,043,683 bytes |
| Rootfs SHA-256 | `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672` |
| Kernel identity | Actual `uname`: `4.20.69-ish`, AArch64. This is iSH's emulated Linux syscall kernel, not a separately booted Linux kernel image. |
| Workspace | `/Users/m1/builds/hanlin-linux-ish-comparator-ff770f81` |

The rootfs was downloaded independently into this workspace and rehashed. The
source-gate owner separately verified the detached Alpine signature for the same
archive hash; this comparator's local receipt claims its own hash verification.
All tool download URLs, hashes, sizes, and timestamps are in
`benchmark-ish-comparator/evidence/tool-downloads.json`.

The original `LICENSE.md` identifies GPLv3 and additional GPLv2 contribution
terms; `LICENSE.IOS` contains additional App Store terms. Their exact file hashes
are recorded. These observations do not resolve Hanlin linking or redistribution
rights. The G0 licensing decision remains separate and open.

## Build evidence and tooling corrections

The initial `mac-storage plan` succeeded. A later attempt to run an arbitrary
Python command through `mac-storage build` exited 64 because that existing
wrapper accepts Xcode arguments. Its complete output is retained as a setup
failure. It did not compile this source. The actual non-Xcode build then ran in
the exclusively owned workspace with measured disk admission, at most two
compiler jobs, and bounded per-stage process-group timeouts.

All dependencies were installed under this workspace. There was no global
Homebrew installation or shared package cache mutation. Only the Zig executable
and its license were extracted from its verified release archive; a full LLVM
installation was unnecessary. The custom `ld.lld` file is a two-line tool wrapper
invoking the original bundled linker. It does not modify the engine.

The first actual build compiled and linked `ish`, then failed building
`tools/fakefsify`: private-prefix pkgconf filtered the private libarchive include
directory as a system path. The exact error and failed command are preserved.
Setting standard `PKG_CONFIG_ALLOW_SYSTEM_CFLAGS=1` and
`PKG_CONFIG_ALLOW_SYSTEM_LIBS=1`, clearing Meson's dependency cache, and rebuilding
the remaining targets fixed the tooling configuration. The source stayed clean.
`build-final.json` is the final build result; `build-blocker.json` intentionally
retains the earlier resolved failure. The original and follow-up command scripts
are retained without rewriting their history.

| Built artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| `ish` | 786,816 | `da53beee44c9aee9d7de8ff7ccb7caa2da4d05f1644bef30bfbd7b16c3822fa0` |
| `tools/fakefsify` | 56,696 | `c3b10bd4e3943d0ab4a2e7f7256e6b74b6792aed5ca6dd07e3361aa54cd22eb9` |
| AArch64 ELF VDSO | 3,056 | `d13f98fd1f7c143b6f26c04cd205103b4fe7f4e7356b610c795d04985974613c` |

`codesign -d --verbose=2` identifies the CLI as ad hoc, linker signed, with no
TeamIdentifier. This is a local execution artifact, not an Apple distribution
signature. The CLI links Apple's existing system SQLite and libSystem; the
import helper additionally links the private libarchive build. Whole-workspace
allocated storage after the run was approximately 350 MiB, within the 1 GiB
incremental budget. The imported rootfs occupied approximately 10 MiB. Exact
`du` output and free-space observations are retained.

## Actual functional outcomes

| Check | Result | Evidence |
| --- | --- | --- |
| Original `fakefsify` rootfs import | PASS | Exit 0; fresh isolated rootfs created |
| Guest identity and shell startup | PASS | Expected marker, `aarch64`, Alpine `3.25.0` |
| Hebrew files, copy/compare, pipeline | PASS | Exact Hebrew output, line count 2, success marker after operations |
| File persistence in a fresh process | PASS | Previously written Hebrew content returned |
| Shell arithmetic and child process | PASS | Sum 499,500; child marker returned |
| Nonzero exit and stderr | **FAIL** | Expected stderr returned, expected host status 7, actual status 0 |
| Guest to host loopback HTTP | PASS | Original BusyBox wget returned exact known local response |
| Host process cancellation | PASS | Guest-ready marker observed, own process group terminated by SIGTERM, no post-cancellation marker |

Cancellation here tests terminating an isolated CLI process group. It does not
exercise Hanlin's cancellation contract, guest signal delivery, background
suspension, or an iPad app lifecycle. The HTTP fixture listened only on host
loopback; it did not contact an external service.

### Exit-status failure isolated to the original CLI shutdown path

Six focused follow-up commands distinguish the upstream behavior from the
measurement wrapper. Native `/usr/bin/time -l /bin/sh -c 'exit 7'` returns 7.
Invoking iSH directly, without `/usr/bin/time`, returns 0 for guest exits 1, 7,
and 42 and for `/bin/false`. Within the guest, a parent shell correctly observes
its child status as 7. These are diagnostic controls, not six new benchmark
samples.

At the pinned source, `kernel/exit.c` calls `halt_system()` when the initial
process has no parent; `halt_system()` finishes with `_exit(0)`. This occurs
before the subsequent `exit_hook(current, status)` call. The standalone
`xX_main_Xx.h` exit handler therefore does not propagate that initial command's
status on this path. The source inspection is consistent with the observed
results. The defect is a **NO-GO for using this standalone CLI's host status as a
trusted job outcome**. It is not proof that an embedded iSH API or the OpenMinis
app has the same behavior. A future adapter needs its own exact lifecycle and
error contract validation. No local fork or behavior-changing engine patch was
created to conceal the failure.

## Measurements and remaining acceptance work

Raw `/usr/bin/time -l` output records wall time, user/system CPU time, maximum
RSS, and peak memory footprint for six individual CLI invocations. For example,
the initial identity invocation recorded 0.18 seconds in `time`, maximum RSS
8,093,696 bytes and peak footprint 6,554,008 bytes. The Python harness separately
recorded 0.199369833 seconds; its timing includes wrapper and result collection
overhead. These are different clocks/scopes and remain separate fields.

Each workload has one invocation, with no cold-cache control, warmups, repeated
sample admission, alternating cross-engine pairs, or device energy/thermal
measurement. Consequently median, p95, variance, comparative ranking, and
automatic engine selection are **not established** by this receipt. Failed exit
propagation remains a failed capability regardless of successful workload speed.

Physical iOS/iPadOS 26/27, signed app size, idle/active device memory, energy,
thermal behavior, background suspension, concurrency/soak, Python/npm/pip/native
packages, Node/CPython signal coexistence, SDK/file bridge behavior, and both
Hanlin applications remain unverified here. Full integration and TestFlight
continue to depend on their own G0/G1 and product acceptance gates.

## Evidence package

`benchmark-ish-comparator/` contains the original raw command streams, build
receipts, functional results, failed exit propagation controls, environment and
binary inspection, and the exact bounded command scripts. `MANIFEST.json`
records every included file's byte count and SHA-256. Hashes provide integrity
and provenance consistency; they do not authenticate a physical-device event.
The package excludes vendor source trees, dependency binaries, signing material,
and mutable guest images. Their pinned identities and actual on-host paths are
recorded in the receipts.
