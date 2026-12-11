# Ordinary Alpine tool compatibility: authenticated preparation

**State: metadata authenticated; package payloads, installation, and functional execution have not run.** This is preparation for the original POC requirement covering `sh`, Git, Bash, Python, Node/npm, and pip. It changes no product code, engine, package manager, runtime selection, or production environment.

## What is already established

The exact Alpine 3.25.0 aarch64 minirootfs has 16 installed packages. `/bin/sh` is the original BusyBox symlink, backed by `busybox-binsh` / `busybox` 1.38.0-r9. The original package manager is `apk-tools` / `libapk` 3.0.11-r0. Git, Bash, Python, Node, npm, and pip executables are absent from the relevant standard paths in this rootfs. These are archive/database observations, not successful executable probes. The binary and package observations are in `input-identity.json`; the original installed database is retained byte-for-byte in `raw/installed.db`.

The rootfs archive is 4,043,683 bytes, SHA-256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`. Its installed-database SHA-256 is `3f2dc44df77d221b0c2ddb47fc4df82524d27770aab1ea94074a4697eaed7792`. The existing package manager executable is 135,248 bytes, SHA-256 `2e91fc38c6409730c340d7979104cde549f6171b09fc0c159487d1ada06d4bca`.

The pre-existing main index was first observed at 2026-12-08 14:57:41 UTC. One authorized metadata-only acquisition fetched community and then main at 16:40:46 UTC. Both original RSA signatures verified against the rootfs-attested public key `alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub`, SHA-256 `d11f6b21c61b4274e182eb888883a8ba8acdbf820dcc7a6d82a7d9fc2fd2836d`. The exact original signature format is RSA-PKCS1-v1_5/SHA1 over the compressed index member; this report does not rename that algorithm to SHA-256. Separate SHA-256 hashes identify the retained complete files.

| Repository | Compressed bytes | Whole-index SHA-256 | Original description |
|---|---:|---|---|
| main | 539,859 | `e35bba8d209f28d517ca8b4e991c282d2d7d9c05a30a11d9203cdd039bcd6191` | `v3.25.0-82-gf9da859990d` |
| community | 2,498,435 | `0942772d26bdc531f4b3d7117942736043dae2fc4899e6608f59f6aa78654948` | `v3.25.0-88-g3368a7e24fb` |

Fresh main is byte-identical to the earlier main observation. These are the same stable release and architecture, observed within one sub-second acquisition window. The two repositories are independently published and have different description revisions; this is not proof of an atomic repository snapshot or a successful solver transaction. The actual original `apk` must evaluate the combined constraints before any package payload is admitted.

The collector retained HTTP headers, effective URL output, timestamps, original index bytes, original signature bytes, compressed signed members, and public keys under `/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81`. The small raw receipts are copied here. Collection job `job_cbb4ba00e3bc` completed once, exit 0, during 16:40:46.367586–16:40:46.619498 UTC. No APK payload was downloaded.

## Proposed exact package constraints

| Capability | Existing or proposed package | Repository | License field from authenticated metadata |
|---|---|---|---|
| POSIX shell | existing `busybox-binsh=1.38.0-r9` | rootfs | GPL-2.0-only |
| Git | `git=2.56.1-r0` | main | GPL-2.0-only |
| Bash | `bash=5.3.9-r2` | main | GPL-3.0-or-later |
| Python | `python3=3.14.10-r1` | main | PSF-2.0 |
| Node | `nodejs=26.13.1-r1` | main | MIT |
| npm | `npm=12.2.3-r0` | community | Artistic-2.0 |
| pip | `py3-pip=26.2.1-r1` | main | MIT |
| Full ICU data for the proposed Node fixture | `icu-data-full=78.3-r0` | main | ICU |

`requested-packages.json` retains all original dependencies, package control checksums, aports commits, size fields, and record hashes. `raw/requested-APKINDEX-records.txt` contains the selected original records. Every APK payload hash is explicitly `NOT_DOWNLOADED`.

The `C:Q1...` field is the original APK control checksum. It is not the SHA-256 of a complete downloadable APK. Future payload admission must retain whole-file SHA-256 and match the original signed control/data integrity records as well as the exact package version and architecture. A successful index signature is not a substitute for package verification.

The explicit Node constraint is necessary because community also offers `nodejs-current` as a provider of `nodejs`. ICU has both English-only and full-data providers. The proposed full-data constraint avoids leaving that fixture choice implicit. The read-only dependency inventory follows these explicit proposed choices and otherwise prefers an already installed provider; it does not implement version comparison, conflict resolution, or package installation.

That inventory identifies 35 new packages, totaling 58,661,323 compressed bytes and 162,601,852 installed bytes before conditional `install_if` additions. These are metadata sums, not measured transfer/storage consumption or a solver result. `git-init-template` and Python bytecode packages are examples of conditional additions that the real solver must account for. Potential conditional records, including those whose other conditions are not present, remain separately labeled. License fields are recorded verbatim; bundled notices, exception terms, and distribution approval remain separate gates.

## Bounded proposed execution

The next step requires root review of this plan, a frozen implementation/specification, and a fresh capacity check. The ordinary fixture would use one new private managed root, original JIT-disabled Swipterm 0804 APIs, and the original guest `/sbin/apk`. It would not create another runtime or package manager.

1. Bind the current immutable original 0804 producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`, local-native receipt SHA-256 `630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09`, exact existing framework slices, and the rootfs/input snapshots. Preserve existing closed artifacts unchanged.
2. In the new guest only, retain the original `apk` help/version output and validate the intended option syntax before network or installation. A version-tag lookup in the official GitHub mirror returned 404 for `v3.0.11`; the observed installed executable remains authoritative. Do not silently substitute a newer package manager or assume master documentation proves the exact installed CLI.
3. Configure an operation-specific repositories file containing only the official v3.25 main/community HTTPS locations. The original `apk` retrieves index metadata into its own new cache. Require the cached signed-index digests to equal this frozen pair before payload retrieval. Index drift is a retained stop condition, not permission to silently refresh the candidate set.
4. Run the original `apk` simulation against those cached indexes. Retain its exact solver output and admitted package identities. Reject unexpected upgrades/removals of the original 16 packages, unresolved constraints, unqualified package identities, or an over-budget transaction. Any extra conditional package needs its already signed metadata bound before payload admission.
5. Use original `apk` download/verification functionality and cache, retaining whole-APK SHA-256, signed identity/control/data checks, and the real resolved package set. Install once using the admitted local cache. Do not disable signatures, suppress package-script errors, bypass dependencies, or substitute a host installer. No npm or PyPI registry downloads are proposed.
6. Run the finite benign checks below, capture every exit status and complete stdout/stderr, then export the new root through original SDK APIs and close the owned runtime. Preserve transaction logs, before/after package database/world, payload manifests, fixture inputs, and results. No automatic retry or alternate engine follows a partial installation or tool failure.

Proposed bounds: 64 newly admitted packages, 100 MiB aggregate APK download bytes, 300 MiB installed-size metadata, 1 GiB allocated workspace, 2 GiB aggregate owned-process RSS, 6 GiB minimum host free space, and the existing watchdog's memory-pressure controls. These are limits for the future run, not observations. The proposed sequence has a 180-second maximum one-time consumer build (if needed, `nice 19`, two build jobs), 45-second root/boot allowance, 180 seconds for the complete package transaction, and 90 seconds for the finite tool checks/closeout; an outer 540-second owner timeout would leave bounded cleanup grace. Fresh resource observations, exact source hashes, and the final reviewed watchdog configuration are required before dispatch.

The original backend remains JIT-disabled. Node/npm would run their ordinary packaged configuration. That setting must not be misrepresented as proof that every guest language runtime internally disables its own JIT. A language startup failure is retained as an actual compatibility result; no automatic option fallback is proposed.

## Benign functional cases

| Tool | Finite workload | Required evidence |
|---|---|---|
| `sh` | Fixed arithmetic, a short pipeline, UTF-8 file write/read | Exact output, file bytes/hash, exit 0 |
| Git | Initialize one local repository, commit one fixture file, read it back with `git show` | Version, local commit/tree/file identity, exact retrieved bytes, exit 0; no remote |
| Bash | A five-element array and fixed integer sum, then file write/read | Version, exact arithmetic/output/file bytes, exit 0 |
| Python | Sum integers 1–100, JSON round trip, UTF-8 file write/read and SHA-256 | Version, exact sum 5050, parsed JSON, expected digest, exit 0 |
| Node | Fixed arithmetic, JSON, filesystem round trip, and digest using built-in modules | Version, exact output/file digest, exit 0 |
| npm | Version plus pack/install of one owned tiny local package, offline with lifecycle scripts disabled | Original npm transcript and local package/installed-file identities; no registry |
| pip | Version plus install/import of one owned tiny local wheel into a new private target directory, with no index/dependencies | Original pip transcript, wheel/installed-file hashes and expected imported value; no global Python changes |

The exact small fixture bytes and expectations would be frozen and peer-reviewed before a run. This document contains no executed workload or claimed compatibility pass.

## Small harness decision requiring review

The already closed native POC binary (`evidence/native-r2/functional/HanlinLinuxUpstreamPOC`, 35,142,120 bytes, SHA-256 `eb8572f5e29976a5162f50b865d260e7cfa1c11383b082347950b79d0e549c58`) provides a strict benchmark command mode whose complete stdout must equal a prewritten file. Real solver/download/hash receipts are variable. Suppressing them or relabeling a raw benchmark mismatch would weaken evidence.

The proposed implementation is therefore a small explicit ordinary-compatibility mode in the same canonical POC, using the existing original command/filesystem/root-image APIs and shared guarded launcher. It would retain dynamic transcripts and apply separate deterministic per-case expectations, without changing the engine, existing modes, or the benchmark-owned VMM source. This is a proposal only: no such code, compile, package transaction, or runtime has been executed. Root must assign the exact canonical source ownership/base before implementation.

If an unchanged historical benchmark binary is used instead, its historical 0801 metadata must remain verbatim and be externally bound to the actual 0804 binary/producer receipt. No raw revision field may be silently rewritten.

## Sources and scope

The package facts come directly from the retained authenticated rootfs and signed indexes identified above. General original package-manager behavior is described in the [Alpine handbook](https://docs.alpinelinux.org/user-handbook/0.1a/Working/apk.html) and the [official apk-tools repository](https://gitlab.alpinelinux.org/alpine/apk-tools). The proposed repositories are [main](https://dl-cdn.alpinelinux.org/alpine/v3.25/main/aarch64/APKINDEX.tar.gz) and [community](https://dl-cdn.alpinelinux.org/alpine/v3.25/community/aarch64/APKINDEX.tar.gz).

This evidence establishes availability and authenticated metadata at the recorded time. It does not establish package installation, command compatibility, application/SDK integration, physical-device behavior, performance, security clearance, or distribution acceptance.
