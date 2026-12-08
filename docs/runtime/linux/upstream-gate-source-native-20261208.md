# Original 0801 source build: authenticated local Apple continuation

**Result: the unmodified original native producer built both XCFrameworks, and the freshly rebuilt macOS runtime passed all 12 canonical functional checks.** This result covers the original 0801 producer, `05619decd1b7af167232d589cbd9081931d2ad51`. It does not qualify the newer 0802 producer, distribution, either Hanlin consumer, or physical devices. The closed execution ran on Mac1 from **2026-12-08 13:14:11.088 to 13:15:25.252 UTC**. [Execution summary](source-native-20261208/run/closure-summary.json)

## Exact origin and executor

GitHub run `48054994062`, attempt `1`, at Hanlin controller `8b216ed048007724a4cb7e9acf5a9ac0a92b2c70` completed both original Linux producers successfully. Its Apple job never acquired a hosted runner and was cancelled. The overall GitHub workflow remains a failure. The Apple continuation has its own identity, `hanlin-local-ci3-ff770f81-20261208-r2`, on `host_4b47bdb65d00e49d`; no GitHub execution identity was fabricated. [Authenticated origin](source-native-20261208/native/local-origin/authentication.json)

The existing source helper authenticates the GitHub workflow path, repository, run, attempt, controller revision, successful stage jobs, artifact IDs, exact container digests, complete four-file inventory, extracted receipts, original producer source archive, Git checkout and official source tree. It rechecks frozen evidence when each local operation begins. The official producer tree is `2e8e60d143ae66a0cd255762d8d5aa9190b41cca`. Both Linux containers are included in the closed archive. [Specification](source-native-20261208/run/local-spec-r2.json) · [Content manifest](source-native-20261208/closed-content-manifest.json)

| Original CI3 container | Bytes | SHA-256 |
| --- | ---: | --- |
| Guest, artifact 16165586200 | 23,389,794 | `168962815c862e750a184c9cc1027afea77dfa037f8f6303f3ab109ab1e55aa1` |
| Kernel, artifact 16164039454 | 293,740,302 | `8b9253289a70966e56dc20856ddcde92c5a7b7a02d62911c70919ee703cd9b3c` |

The first local attempt performed authentication only. Before any producer execution, peer review identified and corrected total tar-header expansion, untracked source inputs, authenticated-copy races, and nested process-session ownership. Its initial authentication evidence remains unchanged under `initial-auth-only/`. The corrected controller is `3bea92bb8144bb08c603c5c5d6186ec94e2b2cc9`, following `ffd421220e7f14631ad9a37c6d1ab3852cd03143`. Default CI still requires the original same-run and same-attempt inputs. [Controller source](source-native-20261208/controller/Scripts/Runtime/swipterm-source-poc.py)

## Original toolchain, inputs and execution

The producer command was exactly `go run ./internal/cmd/build_libswipterm`. Go 1.26.8 was installed privately from the official Darwin ARM64 archive: 64,626,620 bytes, SHA-256 `a012b25b571bd0138a03dcd25375ceba866fe5ca822f426d2c66a4de56fd3f4b`. The consumed `go`, `compile`, `link`, `asm` and `cgo` executables were checked against that archive before execution. [Consumed toolchain](source-native-20261208/run/toolchain-consumed-r2.json)

The actual local Apple environment was macOS 27.0 build 26A428, Xcode 27.0 build 27A266a, Apple clang 21.0.0 `clang-2100.3.34.2`, Swift 6.4, Python 3.9.6 and SDKs 27.0. CI2 used macOS 26.7.2, Xcode 26.6 and clang `clang-2100.1.1.101`. Compiler and SDK versions are observed inputs; the build is not claimed hermetic. [Local toolchain log](source-native-20261208/native/toolchain.log)

The child environment was an explicit allowlist. `HOME` retained its original value. Go, module, build, temporary, SwiftPM and Arm-input caches were private. No `GH_TOKEN`, `GH_ENTERPRISE_TOKEN`, `GITHUB_*` or incidental credential variables were passed to the original producer. Its GitHub configuration directory was an empty private directory. The four original Linux inputs existed before the original producer ran. [Actual environment](source-native-20261208/run/environment-r2.json) · [Input staging](source-native-20261208/native/verified-inputs.json)

All 24 root Go module source archives and four bootstrap source archives were retained and authenticated against the original checksum manifests. The bootstrap graph contains the previously distinct `x/mod` 0.27.0, `x/sync` 0.16.0 and `x/tools` 0.36.0. These 28 archived entries represent 27 distinct module versions. A separate read-only review matched all archives and `.mod` files to prior authenticated source/license inventories. This is source identity binding, not complete linked-graph or distribution clearance. All six Arm-generated tables were recorded from the authenticated original AARCHMRS input. [Module retention](source-native-20261208/native/source/go-modules-retention.json) · [Bootstrap receipt](source-native-20261208/native/source/go-bootstrap-tools.json) · [Independent byte binding](source-native-20261208/run/go-local-ci3-license-binding.json)

## Actual build and functional results

| Operation | Measured duration | Result |
| --- | ---: | --- |
| Original native producer | 44.094 seconds, wrapper interval | Both original XCFrameworks built |
| Consumer linked to freshly rebuilt local frameworks | 15.135 seconds | Release build passed, two Swift build jobs |
| One canonical `all` functional invocation | 2.951 seconds, wrapper interval | 12 required checks passed, exit 0 |
| Whole continuation | 74.169 seconds | Completed without watchdog abort |

These are one execution's timing observations, not comparative engine benchmarks. [Closed outcome](source-native-20261208/run/outcome-r2.json) · [Functional receipt](source-native-20261208/native/functional/summary.json)

The actual functional checks covered JIT disabled and unprepared, a fresh Alpine 3.25 rootfs, native-kernel boot, eight guest processes held behind a readiness barrier, combined PTY stdout/stderr and exit status 7, a 29-byte Hebrew file round trip, a read-only host mount with escape boundaries, guest loopback with host forwarding disabled, ready-before-SIGKILL cancellation, suspend/resume and shutdown. The running kernel identified itself as `6.12.120-swipterm`. The exact executed binary is **34,993,432 bytes**, SHA-256 **`4cea2df7add3af85f241b10660655cd1b9c309969547db3e20ffb3e906856520`**. [Unchanged raw functional rows](source-native-20261208/native/functional/runtime.stdout.log)

The canonical raw POC's generic G1 wording still mentions an incomplete rebuild. It is preserved verbatim. The separate source-build receipt establishes this actual rebuild while retaining the remaining acceptance gaps. No earlier R5, soak, 0802 candidate or simulator receipt was relabelled.

Twenty resource observations had no unavailable samples. The sampled maximum aggregate RSS across owned descendants was 1,221,427,200 bytes; maximum allocated workspace storage was 2,173,042,688 bytes; minimum reported host memory availability was 72%. Go compilation used `-p=2` and `GOMAXPROCS=2`; the unchanged C producer used the host's 10-CPU limit. These are safety observations on a shared host. `/usr/bin/time` separately reported native-producer maximum RSS 647,561,216 bytes and functional-process maximum RSS 196,739,072 bytes, with zero swaps. [Producer resource log](source-native-20261208/native/producer-time.log) · [Functional resource log](source-native-20261208/native/functional/runtime-time.log)

The watchdog tracks descendant PID/start-time identities across nested sessions, retains observations and stops only owned descendants on failure. A finite synthetic ownership check on the Mac confirmed cleanup of a nested new session while an unrelated owned fixture survived. It did not execute an engine. [Ownership check](source-native-20261208/run/launcher-ownership-check.json)

## Binary comparison and limits

| Newly built archive | Bytes | SHA-256 |
| --- | ---: | --- |
| LibSwipterm | 24,409,661 | `b7ff5e0fbe9c1e4d778ee4c2278405ad39ffb2a8eeefad707b49f395834e076c` |
| LibSwiptermKernel | 30,842,510 | `399f3017f4e6d247d4c7be9741748d326945d630a18faeece51c5ad5c5139901` |

Both archive hashes differ from the official 0801 release. The existing unchanged `ar`/Mach-O parser was reused against exact published-0801 and CI2 inputs. Every local kernel slice has `runtime.c.o` text payload, size and relocation differences, plus compact-unwind differences. LibSwipterm has LLVM bitcode/cmdline differences in members `000000.o` through `000004.o`; the positional comparison then stops at the `000005.o` section-layout mismatch on every slice. The comparison is explicitly **LIMITED**. It proves neither whole-binary identity nor non-DWARF equivalence, and compiler differences are not asserted to explain every delta. [Detailed comparison](source-native-20261208/comparison/local-native-artifact-comparison.json)

All six produced static archive slices are unsigned, as observed by read-only `codesign` checks. This alone is not an invalid-binary or distribution prohibition finding. The actually executed CLI has an ad-hoc signature and passed strict signature verification. Signed product/device and TestFlight gates remain separate. [Signature observations](source-native-20261208/run/signatures-r2.json)

## Closed evidence

The self-contained private ZIP contains both original CI3 Linux containers, the exact source/controller inputs, Go and Arm sources, dependency archives/notices, generated native outputs, executed binary, raw command/resource/functional receipts and comparison inputs. Every one of its **230 members** was read back and hash-checked locally. It contains no live caches or guest disk. The ZIP is **596,110,475 bytes**, SHA-256 **`5625f025bce52aba3d58aaa29d8aab279a3bb22c58b48a4240998876add76d34`**. [Preparation receipt](source-native-20261208/archive-preparation.json)

Remote upload/restore are **not claimed** here; the root agent owns the coordinated archive attempt. Legal distribution, security clearance, the current 0802 source profile, both consumer integrations and physical-device acceptance remain open.
