# SwiptermKit upstream gate and actual native POC — 2026-12-08

**Status: source and artifact checks plus a scoped native macOS POC executed; G0 and G1 are not accepted.** No production runtime dependency, engine registration, permission queue, package manager, application signing configuration, or existing engine was replaced. No app distribution is claimed.

Execution attribution: `[SUBAGENT] /root/upstream_gate`, conversation `conv-ff770f81be75451e8b0afb40f1d7e7da`. This report implements the source/provenance lane of [HANLIN-LINUX-01](https://app.asana.com/0/0/1221274730156742) under [MASTER 1221274717260888](https://app.asana.com/0/0/1221274717260888). [Original POC 1220546608369952](https://app.asana.com/0/0/1220546608369952) remains the authoritative POC task. Both assigned task descriptions and the original POC's linking comment were read. Neither task is marked complete by these receipts.

## 1. Exact original inputs

| Input | Verified identity and meaning |
|---|---|
| Official package | [swipt-automation/SwiptermKit](https://github.com/swipt-automation/SwiptermKit) |
| Observed main | `fa890771f27f9d64760afdaa8b8926522be621ea`; GitHub commit API reports `verified: true`, reason `valid` |
| Consumed package release | `0.2.2026120801` → `3ddefa0506f162e45c7191497f959726c9530334`; lightweight tag; release commit is unsigned; release metadata `immutable: false` |
| Binary producer identity | `binary.2efe5362f42b` → release target `05619decd1b7af167232d589cbd9081931d2ad51`; binary release metadata `immutable: false` |
| Original kernel source | [swipt-automation/swipterm-kernel](https://github.com/swipt-automation/swipterm-kernel/tree/ace7923618bfcac92416d8a06b207040d9b4451b), exact `ace7923618bfcac92416d8a06b207040d9b4451b`, version 6.12.120; GitHub reports valid commit signature |
| Official app reference | [swipt-automation/Swipterm](https://github.com/swipt-automation/Swipterm/tree/68cbda0b4312be136b4b5eeb8fae7a16e6e0bf70), observed `68cbda0b4312be136b4b5eeb8fae7a16e6e0bf70` |
| POC rootfs | Official Alpine 3.25.0 aarch64 minirootfs; 4,043,683 bytes |
| POC consumer | Original package products `SwiptermKit` and `SwiptermKernel`, native kernel selected, JIT disabled/unprepared |

Both official binary ZIPs were actually downloaded, hashed, and compared to the [tagged Package.swift](https://github.com/swipt-automation/SwiptermKit/blob/3ddefa0506f162e45c7191497f959726c9530334/Package.swift) and GitHub release asset digests:

| Original artifact | Bytes | SHA-256 |
|---|---:|---|
| `LibSwipterm.xcframework.zip` | 24,403,537 | `91f4492dbff2e69cf904113f1faf985edcb652dd40eb5be9698a73af2d85757a` |
| `LibSwiptermKernel.xcframework.zip` | 30,842,711 | `b0006cdbbca9b12d5473579f1f18da75ba8f2befa278281cae2f352b5d0d29c9` |
| `alpine-minirootfs-3.25.0-aarch64.tar.gz` | 4,043,683 | `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672` |
| Producer `e2fsprogs-1.47.4.tar.xz` | 7,337,236 | `fd5bf388cbdbe006a3d3b318d983b2948382440acc85a87f1e7d108653e8db0b` |

The binary ZIPs each contain original `ios-arm64`, `ios-arm64-simulator`, and `macos-arm64` slices. All six extracted framework binaries were inspected with native `file` and `codesign`: they are static `ar` archives; both display and strict framework verification return exit 1, `code object is not signed at all`. Complete outputs and per-slice hashes are retained. This is a container-level observation, not a claim that a ZIP-directory search verified Mach-O signatures. Unsigned static archives are a publisher-authentication limitation; eventual application signing and device validity are separate gates. No publisher attestation was verified. GitHub's valid commit-signature report is recorded separately from local GPG verification; a local Git verification lacked the relevant public key.

Producer → package-release source diff changes only `Package.swift`. Release → observed-main additionally changes the runtime/network files for opt-in device-pairing blocking. Main's package expects local generated framework paths; the consumed release uses checksum-pinned original remote targets. Independently recomputing the producer's original git-index hashing algorithm yields `guest.919cf88c6f1b`, `kernel.72b4d3a7325d`, and `binary.2efe5362f42b`. These tags are source-input cache identifiers, not build attestations. See the retained source-identity and API receipts.

## 2. Rootfs, dependency, and signature evidence

The rootfs was downloaded from [Alpine's official release directory](https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/aarch64/). Its digest matches the official checksum and its detached signature verifies with `GOODSIG`/`VALIDSIG` for `0482D84022F52DF1C4E7CD43293ACD0907D9495A`. The public key came from [Alpine's official key URL](https://alpinelinux.org/keys/ncopa.asc), with the fingerprint independently present on [Alpine's download page](https://alpinelinux.org/downloads/). GPG web-of-trust remains undefined; no trust override was applied.

The retained rootfs package inventory contains the 16 packages actually declared in the downloaded image, including their versions, license strings, upstream URLs, and Alpine aports commits. It is an extracted package inventory, not proof that corresponding-source obligations or every transitive license have been fulfilled. The Go inventory records all 24 modules in the exact producer `go.mod`/`go.sum`; per-module license review is explicitly pending.

The original guest producer fetches e2fsprogs 1.47.4 by HTTPS without enforcing an expected hash/signature in its own script. This lane downloaded the exact tarball, matched the official checksum, and verified the developer's detached signature over the **uncompressed** tar. The signing subkey is `2B69B954DBFE0879288137C9F2F95956950D81A3`, primary fingerprint `3AB057B7E78D945C8C5591FBD36F769BC11804F0`. The primary key was anchored via kernel.org WKD HTTPS. That copy contained an expired historical subkey binding; refreshing the same cryptographic primary key from keys.openpgp.org supplied newer self-signatures, after which GPG produced `GOODSIG` and `VALIDSIG` without expiration. The key-source hashes and exact verification output are retained. This is not a custom trust override. The source-build lane can enforce the authenticated tar hash before the unchanged original guest builder consumes it. [Kernel.org documents both developer signatures and the distinction from its checksum autosigner](https://www.kernel.org/signature.html).

## 3. G0: license and distribution model remains open

The [package LICENSE at the consumed revision](https://github.com/swipt-automation/SwiptermKit/blob/3ddefa0506f162e45c7191497f959726c9530334/LICENSE) declares GPL-3.0-or-later and a naming/association restriction. Hanlin's current root MIT license is permissive; this alone does not establish a compliant combined distribution model. The existing transitive graph includes iosSystem's OpenSSL 1.1.1w under the original OpenSSL/SSLeay licenses. The combined graph, notices, license terms, corresponding source, modifications, build scripts, and applicable installation-information requirements need a documented distribution decision. A public repository URL alone is not that proof. The internal POC can progress without claiming product distribution acceptance; see the [GNU FAQ on private use, combined works, and corresponding source](https://www.gnu.org/licenses/gpl-faq.html).

The optional **native** kernel route links a converted Linux kernel object into `LibSwiptermKernel`. The kernel's [COPYING](https://github.com/swipt-automation/swipterm-kernel/blob/ace7923618bfcac92416d8a06b207040d9b4451b/COPYING) specifies GPL-2.0-only with Linux-syscall-note. The syscall exception must not be assumed to resolve arbitrary in-process/static-link compatibility with GPLv3 code. This combined native route needs specific review or an appropriate grant. The separate VMM route and guest-process/rootfs licensing are different questions; the macOS test exercised the native route only.

Vendored zstd identifies BSD-3-Clause; xz includes liblzma's 0BSD and file-specific license information. These examples do not clear the rest of the Go/C/kernel/rootfs graph. The complete runtime's distribution acceptance is **unapproved, not declared impossible**. No alternate upstream permission was verified in the assigned tasks.

Apple review remains app-specific. [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) sections 2.5.1, 2.5.2, 2.5.4, and 4.7.2/4.7.3 require review against the actual exposed native APIs, downloaded software behavior, background activity, and consent model; TestFlight is not an exemption. Swipterm's own app/store statements do not approve Hanlin's integration. Its ordinary entitlements include increased-memory-limit/extended-virtual-addressing and multicast; optional sideload/JIT preparation code is not an authorized production requirement for Hanlin. This POC neither requested nor enabled JIT.

## 4. G1: original producer build is a distinct outstanding operation

The [official producer workflow](https://github.com/swipt-automation/SwiptermKit/blob/05619decd1b7af167232d589cbd9081931d2ad51/.github/workflows/release.yml) has these original stages:

| Stage | Original execution and inputs | Outputs |
|---|---|---|
| Guest | Ubuntu 24.04 ARM, Go 1.26.8, gcc/clang/make/xz; `go run ./internal/cmd/build_guest` | `build/initramfs.cpio.gz` |
| Kernel | Ubuntu 24.04 ARM, Go, bc/bison/ccache/clang/flex/kmod/libc6-dev/lld/llvm/make/perl/python3; `go run ./internal/cmd/build_kernel` | `build/vmlinux`, `build/asm/host.h`, `build/modules.cpio` |
| Apple native | macOS with Go, Xcode SDKs, Python and pinned gomobile; all four staged inputs above; `go run ./internal/cmd/build_libswipterm` | Both original three-slice XCFrameworks and ZIPs |

The original workflow permits 60 minutes per producer job and later runs SwiftPM plus generic iOS/simulator compilation. Its publication steps create GitHub releases and push a package tag. Validation must call the original producer commands without those publication steps. Staged inputs must be asserted and hashed before the native command, because missing inputs trigger upstream's GitHub-release-download fallback. Go caches/GOPATH and Linux `XDG_CACHE_HOME` must remain job-owned. The kernel uses `runtime.NumCPU()` for build parallelism. Its non-Linux route uses a mutable `debian:trixie-slim` Docker base and unpinned apt packages; Linux ARM avoids this Docker route.

The assigned Mac currently has no Go or Docker on PATH. These are installable prerequisites, not evidence that source reconstruction is impossible. The existing Hanlin maintenance-workflow lane is preparing original producer execution on hosted ARM Linux and hosted macOS, without public release/tag steps. At this report's snapshot that producer run has not supplied completed evidence to this POC lane. Successful compilation would still not prove equality to published binaries; compare hashes and explain differences, including toolchain/SDK identity. [GitHub's current public standard ARM runner class](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) provides 4 CPUs, 16 GB RAM and 14 GB SSD. This is a possible execution envelope, not measured producer consumption or a guaranteed minimum; record actual usage and capacity failures.

## 5. Actual native execution

The original source-backed Swift package plus original binary frameworks compiled on Mac1, macOS 27.0 ARM64, Xcode 27.0 (`27A266a`), Swift 6.4. The first private-cache Release build exited 0 in 16.820126 seconds including resolution/download. No full Hanlin build was started. The native guest reports `6.12.120-swipterm`.

| Case | Actual status and scope | Raw origin |
|---|---|---|
| JIT disabled/unprepared | `EXECUTED_PASS`; explicitly false, no preparation call | R1–R4 |
| Original rootfs installation and native boot | `EXECUTED_PASS`; first install 0.157982458 s; first boot 0.325173542 s | R1 |
| Spawn/output/nonzero exit | `EXECUTED_PASS`; expected stdout/stderr markers in combined PTY; exact exit 7 | R1 |
| Unicode file roundtrip | `EXECUTED_PASS`; exact 29-byte payload | R1 |
| Controlled host mount boundary | `EXECUTED_PASS`; allowed read, read-only write rejected, own absolute symlink and parent-marker escape reads rejected | R1 |
| Initial network fixture | `FAILED`; BusyBox `httpd` applet absent, connection refused; not classified as an engine defect | R1/R2 |
| Corrected guest TCP loopback | `EXECUTED_PASS`; `nc`, exact `LOOPBACK_OK`, exit 0, host forwarding disabled | R3 |
| Guest process cancellation | `EXECUTED_PASS`; actual SIGKILL and signaled(9), 0.001739916 s | R2 |
| Suspend/resume | `EXECUTED_PASS`; resumed process emits marker, 0.1751735 s | R2 |
| Shutdown | `EXECUTED_PASS`; actual shutdown return recorded | R2/R3/R4 |
| Eight concurrent guest processes | `EXECUTED_PASS`; all eight ready before barrier release, eight exact markers and exit 0, 0.172808042 s | R4 |
| Physical iPhone/iPad | `BLOCKED_DEVICE`; Mac1 inventory contains 16 simulated devices and no physical record | Device receipt |
| Complete producer reconstruction | `NOT_RUN` in this lane; hosted producer lane remains separate | Source-build lane |
| Full Hanlin integration/security/load/regression/energy comparison | `NOT_RUN`; these receipts do not satisfy those obligations | Remaining MASTER gates |

The first launch attempt used an obsolete SwiftPM output path and failed before executing the binary; it ran zero native tests. The correction is retained. Swift 6.4's observed output is `build/out/Products/Release/HanlinLinuxUpstreamPOC`; the reusable runner asks `swift build --show-bin-path`.

The initial POC commit and retained `harness-r4.swift` snapshot contain the exact R4 source, with executable SHA-256 `f73afd202aef70099c6f6dc18f90058ed0e75dfe5529a680cbb0083093ef563a`. R1/R2/R3 binary identities and failed output remain in their own receipts. R4 executed the new concurrency phase only. Root review then identified a concrete combined-mode provenance gap, so one bounded R5 invocation executed `all` on the unchanged R4 binary/source, with no rebuild. All 11 concrete checks plus the POC completion row passed, including exact exit 7, eight-process barrier, files/mount boundaries, corrected loopback, SIGKILL, suspend/resume and shutdown. R5 took 2.42663375 seconds, boot 0.284841166 seconds, cancellation 0.000373583 seconds, maximum RSS 195,510,272 bytes. This is a canonical standalone native-probe pass; G0/G1 and full Hanlin/device acceptance remain open. The historical R1/R2 failures and missing R2 source snapshot remain disclosed; R5 supplies fresh exact-source cancellation/lifecycle evidence.

R4's entire native runner took 0.84274925 seconds; its maximum process RSS was 186,564,608 bytes and peak footprint 158,663,736 bytes. R3 maximum RSS was 189,530,112 bytes. These short macOS process observations include different diagnostic phases and existing rootfs/cache state. They do not establish a speed ranking, p95, energy efficiency, cold-device startup, sustained load, or a fair comparison with other engines. The workspace's measured allocation was 359,284 KiB at the recorded toolchain snapshot, despite the guest disk's large sparse logical capacity.

## 6. Runtime constraints that must survive integration

The original [native runtime implementation](https://github.com/swipt-automation/SwiptermKit/blob/05619decd1b7af167232d589cbd9081931d2ad51/Kernel/runtime/runtime.c) has a process-global active-runtime guard and uses **SIGEMT** for preemption. Eight guest processes inside one runtime do not prove multiple simultaneous native runtimes. Native signal/FD coexistence with Hanlin's embedded engines remains untested.

The [public runtime configuration](https://github.com/swipt-automation/SwiptermKit/blob/3ddefa0506f162e45c7191497f959726c9530334/Sources/SwiptermKit/LinuxRuntime.swift) has no explicit per-instance CPU/RAM hard-limit or general egress-policy surface. Source defaults use host resources; actual security/resource design must use the existing Hanlin broker/session ownership and gate policy. The later main-branch device-pairing blocker is opt-in and absent from the consumed release. It is not a complete network allow/deny policy.

The POC's controlled mount checks and guest-only loopback leave arbitrary archive/path inputs, malicious guest behavior, network egress control, concurrent Hanlin sessions, device Jetsam/background lifecycle, cancellation through the broker, and result/log delivery into both applications open. Source inspection of host-energy apportionment does not replace physical power measurement. No failed request may be automatically rerun on another engine unless the original operation's side effects are proven absent.

## 7. Concrete next acceptance work

1. Complete the documented combined distribution/license decision, including native-kernel compatibility, existing transitive graph, source/notices/installability obligations and app-specific Apple requirements. Preserve the blocked admission state until actual evidence clears it.
2. Run the original guest/kernel/native producer in the existing maintenance workflow, pin authenticated external inputs, retain exact source/toolchain/logs and compare produced outputs to the published artifacts. A working build with different hashes must be reported accurately.
3. Connect/pair an authorized physical iPhone/iPad with developer access to an available Mac, then execute the exact device gate under its real entitlements and lifecycle conditions. The current Mac1 inventory supplies no such target.
4. Only after the required gates clear, integrate through existing RuntimeCore, HanlinRuntimeBroker, SkillRuntimeRegistry and SDK contracts; run genuine cross-engine/integration/regression/load/security/device comparisons without deleting existing engines.

All evidence paths, hashes and exact inputs are indexed in `upstream-provenance-20261208.json` and `Scripts/Runtime/linux-poc/evidence/20261208/manifest.json`. The existing upstream-maintenance lane and comparator lane have distinct owners; this POC introduced neither a duplicate maintenance service nor a production execution subsystem.

## 8. Additional input and retention verification

The four published intermediate assets were subsequently downloaded from original upstream releases, and their byte counts/SHA-256 digests matched GitHub's recorded asset digests. Both published guest/kernel releases target source `6c98cb71dab6a59745c8f5b6a77704bcfc9ce0ff`; independent full SHA-256 comparison of their declared git-index inputs against binary producer `05619de...` confirms identical guest and kernel input sets. This validates the recorded upstream cache reuse relationship, not the compiler/environment or a source-rebuild match. Exact URLs, sizes, release metadata and all comparisons are retained in `Scripts/Runtime/linux-poc/evidence/published-stage-assets-20261208/`.

| Published intermediate | SHA-256 |
|---|---|
| `initramfs.cpio.gz` | `a6ff3e0233b0a11b899b828367c5adeb4e89732c86ddfb151df82663b49a69dc` |
| `host.h` | `b183d921100aa4c0bee2ab39735cc81ad14a307b9f7bc4294e32521c81f1ebb3` |
| `modules.cpio` | `35a71961aefe1afdda421e5abdf46a7487b2f213d813ba3a2d1228b59cfdae39` |
| `vmlinux` | `055ce2c0fec0646c1baf3d85cbcd64761c11c17e494671b4a4e277c3f8cf73ea` |

The existing encrypted Development Archive helper successfully offloaded and restored a closed 16,801,273-byte canonical POC ZIP, SHA-256 `22569f11eedce5ecd607a69763d99e2871c847d6b8ede364b6685e989fe8cb22`. A first attempt failed with an external shared-client Drive quota response; one bounded immutable retry succeeded. Restore to a new local path verified both the ZIP hash and the canonical executable hash `f73afd...`. No local data was deleted. Failure/success/restore receipts are retained separately in `Scripts/Runtime/linux-poc/evidence/archive-20261208/`; the canonical R5 summary remains unchanged.

A separate benchmark command mode and one actual mode validation were added after the canonical functional probe. They preserve original upstream engine code, reject reused writable images, validate the complete shared-workload output and expose command time separately from bounded output drain. They do not modify the canonical R5 receipt. Same-host paired engine sampling belongs to the independent comparator lane.
