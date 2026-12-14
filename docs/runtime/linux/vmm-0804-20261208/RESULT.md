# Original VMM route — executed 0804 result

**The original JIT-disabled VMM route passed all 12 functional checks in one real macOS run.** The consumer declared only `SwiptermKit`; its actual linker map, symbol table and dynamic-library list support the scoped absence of the separate `SwiptermKernel` product, `LibSwiptermKernel` payload and `_swipterm_native_kernel` accessor. This closes this bounded host feasibility experiment. It does not clear licensing, security, product, physical-device or distribution gates.

The earlier [proposal](PROPOSAL.md), source qualification and controls remain historical evidence. This report records the subsequent single authorized execution; it does not rewrite those earlier receipts.

## Exact execution

| Item | Observed identity |
| --- | --- |
| Conversation | `conv-ff770f81be75451e8b0afb40f1d7e7da` |
| Sentinel job | `job_3728b4051e1f` |
| Frozen controller commit | `0cfdf2c73008f65d351d37652cf6d51636f43517` |
| Upstream package / release | `12384d711b95fce50da5ec43acba78e3be45c0b6` / `0.2.2026120804` |
| Upstream producer | `3e36254af48c34214e739f5b5a0c09ae220a49ca` |
| Published binary tag | `binary.b5c4478e10b3` |
| Host | Apple Silicon macOS 27.0 (`26A428`), 16 GiB physical RAM |
| Toolchain | Xcode 27.0 (`27A266a`), Apple Swift 6.4 |
| Entire job | 2026-12-08 15:43:10.530–15:43:37.545 UTC; 27.01 seconds |
| Consumer build | One Release build; 20.851514542 seconds of external process lifetime; exit 0 |
| Consumer execution | One original VMM runtime; 3.266740209 seconds of external process lifetime; exit 0 |
| Actual executable | 13,904,240 bytes; SHA-256 `569e5027b82be3c756a627564b24c5661a751a4f56bc26a69f2e6a3124258b6d` |
| Native receipt | [result/receipts/vmm-summary.json](result/receipts/vmm-summary.json), SHA-256 `a1b1483ba8d705801168ce5852438bcc47f2904cfb809d9a2aa8b825c72d0567` |

The controller and all six measured source files remained unchanged through execution and closeout. The checkout consumed by SwiftPM was clean at the exact package commit, its manifest matched the recorded SHA-256, and every retained `LibSwipterm` archive member was compared with the extracted member. Both original framework ZIPs were authenticated and fetched from the seeded private cache. The unused kernel archive's presence in that cache was not treated as evidence of linkage or nonlinkage.

The actual consumer used the original `LinuxRootImageBuilder` archive import, `addPackage`, `finish`, installed-kernel discovery and `.release("7.3.8-0-virt")` runtime API. The ordinary default native POC and its original 0801 package pin were unchanged. No engine code, shared cache, existing Hanlin engine, signing configuration or production runtime was modified.

## Authenticated boot inputs

The rootfs is the previously signature-verified official Alpine 3.25.0 aarch64 minirootfs, SHA-256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`. Its retained public Alpine key authenticated the exact repository index and package control stream. The signed index control checksum and signed package data hash matched the actual compressed bytes.

The original Alpine bootstrap route selected `linux-virt-7.3.8-r0.apk` from `v3.25/main/aarch64`. Its 43,258,262 bytes have SHA-256 `367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad`. The package contains the resolver's required modules and a supported wrapped ARM64 Image. Its imported `/boot/vmlinuz-virt` was independently hashed through the original SDK as `d2d937d4a37ba0684f91a39432440c29e750eff4057fafe17985388820a114ea` during the real run. The guest reported `7.3.8-0-virt` and Alpine `3.25.0`.

The native producer's `ARCH=swipterm` ELF `vmlinux` and its differently arranged module archive were not substituted for an ARM64 VMM boot image. No kernel conversion or fabricated `swipterm.json` was used. The retained observed metadata was written by the original builder. Importing the APK payload here did not perform an APK database transaction or install its `initramfs-generator` dependency; the original VMM resolver constructs its own boot inputs. This remains a qualified standalone bootstrap, not full package-manager integration.

## Functional evidence

Every row below belongs to `run-r1-original-vmm-0804`, appeared exactly once in the expected sequence, and passed the frozen result validator. Raw output, original termination values and output hashes are retained in [the runtime log](result/receipts/vmm-runtime.stdout.log). The eight individual worker records are also decoded without alteration into [concurrent-workers.jsonl](result/decoded/concurrent-workers.jsonl).

| Check | Actual outcome |
| --- | --- |
| `jitless` | JIT disabled and unprepared; fresh owned root. |
| `rootfs_kernel_import` | Original builder imported the rootfs and all 1,585 APK entries; one expected installed kernel; exact rootfs/APK/image hashes. |
| `vmm_boot` | Original `.release` VMM route booted `7.3.8-0-virt`; 1.290570417 seconds for this single boot. |
| `guest_identity_exit` | Exact expected stdout/stderr markers, kernel and Alpine strings; guest exit 7 propagated. Streams were combined through the original PTY. |
| `file_roundtrip` | Exact 31-byte Hebrew/NUL/emoji payload and digest round-tripped through the original file API. |
| `concurrent_process_barrier` | All eight workers reached readiness before release; indices 0–7, exact individual output and exit 0. |
| `host_mount_boundary` | The declared read-only fixture and tested write/symlink/ancestor boundary cases produced the exact expected markers. |
| `guest_loopback` | Real guest loopback exchange passed. Only the fixture TCP/UDP port 38465 forwarding was explicitly disabled. |
| `cancel_process` | Readiness observed before cancellation; original termination reported signal 9. |
| `suspend_resume` | Original suspend/resume operations completed; resumed command returned exact output and exit 0. |
| `shutdown` | Original runtime shutdown completed; 0.04333475 seconds in this run. |
| `vmm_poc` | Complete scoped result; JIT, replay and every product/device/security/license/distribution acceptance flag remained false. |

`blocksDevicePairing=true` was a boot configuration value in this experiment; this run did not establish its network filtering behavior. The loopback fixture does not establish host-wide forwarding disablement, outbound network confinement, comprehensive filesystem security, or separate stdout/stderr transport.

## Actual binary separation proof

[vmm-link-proof.json](result/receipts/vmm-link-proof.json) has SHA-256 `4cc889574680fa9f593cade5bc66577e6196ad30e2bb716e2600f3d72a37308c` and binds:

- The complete actual linker map, SHA-256 `ba26e4b74ee9a82289a377cd8a641b2a560f3ff4bc7cd95ff54d6efc5de0edaa`.
- `nm -a` output, SHA-256 `6b894ed1308fa8fde4a02a470541ef1fa3df76a10a987186a79d4090370cb1fa`.
- `otool -L` output, SHA-256 `f8910932653fe399809a60d48b0367a332d5bfebcc97ea093834a0f98e14c3f1`.

The actual map includes `LibSwipterm`, contains no `LibSwiptermKernel` or separate `SwiptermKernel` target object, and the actual executable has no `_swipterm_native_kernel` accessor. The generic `LinuxNativeKernel` type and common native-support code inside `LibSwipterm` are not excluded by this finding. These are facts about this one consumer, not a claim of legal independence, GPL exemption, complete source availability or distribution clearance.

## Capacity, ownership and measurement limits

The peer review and live hash/capacity guard were retained before dispatch. The frozen source, spec, driver and review hashes matched. The live guard observed 11,036,856,320 bytes free and memory-pressure free percentage 68. The resource watchdog enforced an owned allocation cap of 2 GiB, observed owned RSS cap of 4 GiB, host disk floor of 6 GiB, and memory-pressure floor of 20%. Build and execution each had a 180-second deadline. No cap, deadline or telemetry failure occurred.

| Observation | Consumer build | VMM execution |
| --- | ---: | ---: |
| Resource samples | 18 | 3 |
| Highest observed owned aggregate RSS | 781,664,256 B | 954,646,528 B |
| Highest sampled owned allocation | 381,034,496 B | 787,841,024 B |
| Lowest sampled host free disk | 10,877,771,776 B | 28,795,322,368 B |
| Lowest sampled memory-pressure free percentage | 68% | 68% |
| Watchdog breach / thread left running | None / no | None / no |

`time -l` separately reported maximum RSS 958,726,144 bytes, peak memory footprint 943,572,504 bytes, 2.12 user CPU seconds and 0.22 system CPU seconds for the consumer. Final owned allocation was 787,984,384 bytes. All 21 observed build/runtime PID/start-time identities were absent in the post-exit check; no process was signalled during closeout.

The command requested SwiftPM `-j 2` and nice 19. This is not a two-core CPU quota: compiler subprocesses may have internal threads. Original VMM defaults were preserved, including 8 GiB virtual guest RAM on this 16 GiB host and up to eight virtual CPUs. Resource samples are operational observations, not proof of continuous peaks. Host free disk increased substantially during the run; this lane performed no cleanup and does not attribute the change.

This was one functional run, with no warmups or repeated timed series. Its times do not establish comparative engine performance, routing weights, energy use, thermal behavior or physical-device acceptance. Energy and thermal measurements were not collected. Any later paired campaign must bind its own binaries, inputs, repeated samples and contention evidence.

## Retained evidence and remaining gates

All 26 original text receipts are retained byte-for-byte under `result/receipts`. The private closed archive includes the executed binary, both exact upstream framework ZIPs, the rootfs, signed kernel package/index/key chain, exact consumed upstream source tar, frozen controller, all raw receipts and pre-dispatch review. Its manifest covers every retained payload; ZIP CRC and every manifest SHA-256 were checked.

- Private archive: `/Users/m1/builds/hanlin-linux-vmm-0804-ff770f81/vmm-0804-r1-closed.zip`.
- Archive size: 112,801,585 bytes; SHA-256 `5f9d0c37ce93c9834abe6104ec456eb4679a0cc6d44a48613293fc0363338337`.
- Private manifest SHA-256: `ebf6db223dc9fc4d799f98d6c971b203a928b0e4e1c2127e7b0caef141473a9e`.
- Closeout SHA-256: `b23e36975e845ca2b096af27dd916f0e8693d22f8e061ddd5d92635f889b91be`.

No binary, complete ZIP/APK or source archive is published by this evidence commit. Archive upload belongs to the parent archive owner and was not performed by this lane. The mutable 64 GiB logical root disk and 8 GiB logical sparse preboot snapshot remain pinned in the original private run directory; they are explicitly outside the closed input archive and were not content-hashed. Their logical and allocated sizes are recorded without claiming a snapshot digest.

Licensing and redistribution decisions, rootfs security findings, production adapter integration, full SDK/Agents/Skills/MCP/application behavior, physical-device work and signed releases remain separate open acceptance requirements. The existing native route and all other engines remain intact.
