# BusyBox source dispositions — 2026-12-08

**CVE-2026-38753 has supported applicability at source level: the exact Alpine BusyBox 1.38.0-r9 source still contains the reported pre-fix AWK code and lacks the linked repair.** For CVE-2026-38755, the linked shell-recursion repair is absent, but the vendor's defect description and that reference disagree; the CVE mapping remains unresolved. Neither result provides binary exploit proof or security clearance.

Conversation: `conv-ff770f81be75451e8b0afb40f1d7e7da`. This is an independent source-only follow-up to [the preserved Alpine vendor report](../rootfs-security-20261208.md), which is unchanged. No guest was started, no package or native program was built, no benchmark was repeated, and OSV was not queried.

## Exact source and configuration

The selected rootfs remains Alpine 3.25.0 aarch64, SHA-256 `d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672`. The retained 16-package SBOM, SHA-256 `d63ee8d2c48a0c4e730c87ec439b7d45a876cd9386903733f4f77852d985a42b`, identifies BusyBox 1.38.0-r9 and aports commit `670c4c332e98ff2e88db95867c088c82161d1cf5`.

The original APKBUILD, configuration, vendor records and already retained patch 0040 were reused. The exact [upstream BusyBox source archive](https://busybox.net/downloads/busybox-1.38.0.tar.bz2) was fetched once: **2,695,723 bytes**, SHA-256 `34f9ea6ff8636f2c9241153b9114eefa9e65674a45318ae1ef95bb5f31c53bb2`. Its complete SHA-512 matches the pinned APKBUILD value:

```text
ba3866f0a9ceabafe8c4d43afaf031bc5554742903b3d08e59a8592351dc09c6e091bb0cd2852b3ed1e79e841de871bac4dc48d9bb1cef9309c3f8495aba0d00
```

The 41 other small patch files were fetched from the exact official aports commit; all **42 patch SHA-512 values** and the configuration checksum match APKBUILD. The declared patch list and its checksummed entries agree in order and membership. This establishes identity against the retained vendor source pins; this audit did not independently rebuild or authenticate the installed APK binary.

The checksum-verified configuration enables `CONFIG_AWK=y`, `CONFIG_FEATURE_AWK_GNU_EXTENSIONS=y`, `CONFIG_ASH=y`, and `CONFIG_SH_IS_ASH=y`. The exact APKBUILD copies this configuration for the dynamic BusyBox build. Feature configuration here is source-package evidence, not an independent extraction of compile settings from the rootfs binary.

## Reconstruction method and scope

All 42 patch files were inspected for affected paths. Six modify one of the two files under review:

| Alpine patch | Relevant file |
| --- | --- |
| `0001-ash-exec-busybox.static.patch` | `shell/ash.c` |
| `0002-awk-fix-handling-of-literal-backslashes-in-replaceme.patch` | `editors/awk.c` |
| `0011-ash-add-built-in-BB_ASH_VERSION-variable.patch` | `shell/ash.c` |
| `0033-awk.c-fix-CVE-2023-42366-bug-15874.patch` | `editors/awk.c` |
| `0038-ash-clear-bb_got_signal-for-non-interactive-shell.patch` | `shell/ash.c` |
| `0040-ash-fix-out-of-bounds-read-in-ifsbreakup.patch` | `shell/ash.c` |

Only the hunks for these two files were applied to isolated evidence copies, in original patch order, with zero fuzz. No other source or product tree was changed. A separate strict Python checker then reconstructed every one of the **12 relevant hunks** from exact old/new line sequences and verified byte equality with the patch-tool outputs. It rejects ambiguous matches, invalid hunk counts and unexpected target paths. The unrelated file hunks remain preserved in the original patches but were not applied to this two-file reconstruction.

| Reconstructed source | Bytes | SHA-256 |
| --- | ---: | --- |
| `packaged/editors/awk.c` | 100,839 | `ca0065fb2beffc0936aa33c7a7d16bad75174ebfc5271481fd43314b119f3ba5` |
| `packaged/shell/ash.c` | 353,524 | `fe4abd14526a85956abd8320fad8dd2104d07f12070eb4f563b93d2ab29245d4` |

This reconstructs the two declared patched source files; it is not an Alpine package rebuild or a byte-for-byte binary reproduction. The original source archive, license file, configuration, complete patch set, selected hunks, HTTP receipts, tool output and resulting source identities are retained.

## CVE-2026-38753: AWK pre-fix source remains

The retained exact-version vendor state is `busybox/1.38.0-r9`, `3.25-main`, `fixed=false`. Its [official BusyBox reference](https://lists.busybox.net/pipermail/busybox/2026-June/092352.html) proposes copying the replacement text before evaluating the regular-expression argument, then using and freeing that stable copy.

The reconstructed `awk_sub()` still calls `as_regex()` before `strlen(repl)` and subsequent replacement-pointer use, without that copy. `as_regex()` calls `evaluate()` for nonliteral regular expressions. The substitution callers and enabled AWK configuration remain present. **All three pre-fix reference hunks match uniquely; none of their post-fix hunks is present.** The exact match locations and per-hunk digests are recorded in `strict-source-comparison.json`.

Disposition: **SOURCE_APPLICABILITY_SUPPORTED_REFERENCED_REPAIR_ABSENT**. This is affirmative evidence that the reported source condition remains in the selected package source. It is not a demonstrated crash, memory-safety exploit, host escape or statement about every BusyBox subpackage. No alternate equivalent mitigation was established by this bounded source review.

Required follow-up: an approved original upstream/vendor fix or a supported source-level disposition, followed by validation of the exact resulting binary and rootfs. No repair was applied to the measured rootfs or any product branch in this task.

## CVE-2026-38755: referenced repair absent; defect mapping unresolved

The retained vendor description names a heap overflow in `evalcommand()`. Its [official BusyBox reference](https://lists.busybox.net/pipermail/busybox/2026-June/092354.html) instead describes stack exhaustion from recursive shell functions and proposes a `func_depth` counter with `MAX_ASH_FUNC_DEPTH` in `evalfun()`.

The reconstructed shell source contains the reference's **five pre-fix hunks uniquely**, contains none of the new hunks, and lacks the proposed depth counter and guard. The ordinary shell-function execution path calls `evalfun()`, and the ash configuration is enabled. These observations establish that the *referenced recursion repair* is absent from the declared patched source.

Disposition: **REFERENCED_RECURSION_REPAIR_ABSENT_CVE_MAPPING_UNRESOLVED**. The discrepancy between the vendor description and its reference prevents treating the linked patch as a complete resolution of the stated CVE. An authoritative clarification or separate analysis of both descriptions is still needed. Neither a confirmed binary heap overflow nor a validated recursion limit is claimed.

The earlier CVE-2026-38754 backport evidence remains in the separate vendor report. Its repair is present as Alpine patch 0040, but it is not silently generalized to cover either of these two IDs.

## Preserved analysis limitations and rejected probes

The first HTML-to-patch extraction stripped a final blank context line. Strict hunk-count validation rejected that extraction. The failed extraction, commands, stdout and stderr remain in `initial-probes/`; the correction preserves the original trailing context and the final strict checker passed. The authenticated source archive, Alpine patch set and reconstructed package source were unaffected.

Apple `patch 2.0-12u11-Apple` returned zero for both forward and reverse dry-run probes, including the corrected inputs. Those results are **non-discriminating and are not used to establish whether a repair is present**. The conclusion relies on exact line-count-validated hunk matching and independently reproduced source bytes. These are source-analysis controls, not functional engine or device tests.

No dependency, image, package or runtime configuration was changed. Security and distribution acceptance remain **false**. Updating the rootfs later requires new source/signature/hash/SBOM/notices and the corresponding functional and security evidence; the current measurements remain bound to the unchanged original image.

## Evidence index

`assessment.json` contains the scoped dispositions. `patch-application.json` identifies every patch and affected path. `strict-source-comparison.json` binds all reconstructed and advisory hunks. `http/` retains original response status, headers, URLs, timestamps and digests. `inputs/upstream/` and `packaged/` retain the exact before/after sources. `intermediate-source/` holds the original patch-tool backup with an explicit name. `manifest.json` binds all retained payloads, including failures and the original archive; final closeout verifies the committed Git blobs.
