# Original VMM 0804 qualification — frozen pre-execution proposal

Status: source layout and signed inputs authenticated; 40 distinct pure controls passed (10 final cleanup controls executed, 30 unchanged receipt/ownership passes reused with source proof). See REVIEW_CORRECTIONS.md and CLEANUP_FINAL.md. **VMM compilation and guest boot are NOT_RUN at this commit.** This is a bounded internal extension of the existing standalone POC, separate from product admission.

Owner: /root/mac2_inventory. Conversation: conv-ff770f81be75451e8b0afb40f1d7e7da. Base: e7f05565a9bc20bf11496e2e289af4d6e2ef970b. Root coordinates execution and archives; no other owner's branch, process, cache, release or source is changed.

## Why this uses another kernel input

Original producer 3e36254af48c34214e739f5b5a0c09ae220a49ca supports separate .native and .release/.installed routes. The canonical native probe used LibSwiptermKernel and its ARCH=swipterm ELF. That 6.12.120-swipterm ELF has no ARM64 Image magic at offset0x38, and its modules archive is under swipterm/lib/modules. It is not substituted for a VMM boot image.

The original Swipterm app bf2cbe1f34ac318cd84d72fb3ef45552f42b7a13, KernelBootstrap.swift, derives Alpine v3.25 from VERSION_ID and fetches main/aarch64/APKINDEX.tar.gz to select linux-virt. Our offline qualification follows exactly that package family/branch/architecture. It does not implement a package manager.

## Authenticated inputs and compatible source layout

- Rootfs: retained Alpine3.25.0 aarch64 archive, 4,043,683 bytes, SHA256 d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672. Its prior GPG GOODSIG/VALIDSIG evidence is reused from docs/runtime/linux/upstream-provenance-20261208.json (SHA a8f03344744915ec623bf0f114fb766022a92e44e6cac40aad0180c92a08a6e0); no second GPG run is claimed.
- Index: official HTTPS v3.25/main/aarch64/APKINDEX.tar.gz, 539,859 bytes, SHA256 e35bba8d209f28d517ca8b4e991c282d2d7d9c05a30a11d9203cdd039bcd6191. Actual RSA/SHA1 verification returned Verified OK against the public 616ae350 key extracted from that authenticated rootfs.
- Kernel APK: official linux-virt-7.3.8-r0.apk, 43,258,262 bytes, SHA256 367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad. Package RSA/SHA1 verification passed; compressed control SHA1 matches the signed index and compressed data SHA256 matches the signed control's datahash.
- Kernel release7.3.8-0-virt is packaged as gzip EFI-zboot. The payload has original-supported ARM64 Image magic, little-endian4KiB flags and the matching Linux release banner. The exact packaged boot image SHA256 is d2d937d4a37ba0684f91a39432440c29e750eff4057fafe17985388820a114ea. The offline auditor unwraps only for inspection; no converted image is installed.
- All required original boot modules (virtio_mmio, virtio_blk, ext4, vmw_vsock_virtio_transport) and their nine-member dependency closure are present in the signed package, together with modules.dep/builtin/softdep/alias. Full per-member SHA256 inventory has1,585 entries.
- Published SwiptermKit0804 package12384d711b95fce50da5ec43acba78e3be45c0b6, producer3e36254af48c34214e739f5b5a0c09ae220a49ca, manifest SHA442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf. Both already qualified original framework ZIPs seed only the owned SwiftPM cache. The consumer declares only SwiptermKit. Presence of the unused framework in a private artifact cache is not linkage.

Full APK/index/framework bytes stay at the exact private paths in private-inputs-manifest.json. This Git commit retains code, metadata, inventories and raw authentication/test receipts, not APK/framework binaries. Source paths/hashes and source-based predicates are recorded in source-qualification.json.

## Original SDK use and actual execution contract

The finite consumer uses LinuxRootImageBuilder.add(.archive), addPackage and finish. Only original finish writes version2 root metadata and module indices. The original installed-kernel resolver must return exactly7.3.8-0-virt; the imported boot image must retain its signed hash. APK database registration and initramfs-generator installation are outside this probe: the original VMM constructs its boot initramfs from its own embedded init plus the resolved modules.

The original runtime is booted once with .release("7.3.8-0-virt"), managed init, JIT disabled/unprepared, and no engine fallback. Exact checks cover root import, guest kernel/rootfs identity, combined PTY stdout/stderr with exit7, Unicode/NUL file roundtrip, eight ready-before-release guest processes with retained raw worker output, own read-only host mount boundaries, guest loopback with only fixture port38465 TCP/UDP forwarding disabled (no network-confinement claim), readiness-bound SIGKILL, suspend/resume and shutdown. The new prefix/scope does not transfer any old native receipt. Original native0801 package/main remain byte-identical.

Before a guest is started, the driver verifies consumed published source and every consumed LibSwipterm framework member using the unchanged existing identity helper (explicit declared-product projection after authenticating the full original two-asset manifest/containers), then requires a real linker map and nm/otool evidence excluding LibSwiptermKernel objects, SwiptermKernel target objects and the swipterm_native_kernel accessor. Generic LinuxNativeKernel types and common native-support code in LibSwipterm may remain. The proof is scoped to this exact executable; it makes no license or distribution determination.

## Capacity and cleanup

The original VMM defaults remain: half host physical memory as virtual guest RAM (8GiB on the measured16GiB Mac1), min(active CPUs,8) VCPUs. Cold boot maps anonymous virtual RAM; original snapshot output is sparse. These are not claimed as 8GiB resident RAM or a two-core runtime.

The driver uses nice19, compile-j2,180s build deadline and180s runtime deadline. Start storage budget is2GiB owned allocation plus6GiB residual host reserve (8GiB total); root released its previously announced0.75GiB archive reservation after the first403 response, with no restore allocation. Own allocated bytes and aggregate observed-descendant RSS are bounded at2GiB and4GiB; free disk floor6GiB, memory_pressure minimum40% at start and20% during execution, logs32MiB. The15:01 observation was68% memory_pressure free, unchanged1,128.62MiB swap and11,125,624KiB free disk. Resources are re-read immediately before execution; job count/load/idle are not admission criteria.

The original POC launcher still creates and owns the subprocess session. A default-None start hook supplies its actual Popen object to the VMM watchdog. Parent/child ancestry and process start identities track observed descendants across new sessions and reparenting. A resource violation kills only the actual launched group and matching observed descendants. Default launcher timeout and interrupt cleanup remain; final descendant cleanup and raw resource receipts are retained. Sampling is an operational watchdog, not a kernel-enforced sandbox or proof of unobserved peak usage.

## Controls, review and limits

The27 executed pure controls cover partial/foreign/failed receipts, changed kernel/root/image/output/exit/signal, false JIT/physical claims, corrupted or duplicate worker evidence, nonfinite durations and ownership across sessions/reparenting/PID reuse. The start-hook exception control mocks Popen/signals and proves the original error path targets its actual launched group. Synthetic control fixtures are never native evidence. The one actual --dry-run validates closed input receipts and emits the concrete execution plan without compilation or boot.

Root and independent quality_upstream review the frozen proposal before the single dispatch. No automatic retry, no signing, no device/simulator run, no benchmark, no product integration and no distribution authorization follows from this probe. All G0/full-product/security/device/distribution gates remain open.
