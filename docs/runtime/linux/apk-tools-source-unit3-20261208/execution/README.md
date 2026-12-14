# UNIT3 actual original apk-tools source custody

The single reviewed operation completed successfully at 20:56:54 UTC on 8 December 2026. Job `job_9ce2631ddddc` ran frozen controller `06b029c46b85ee8beb28ff09cbd7e830a134c157` with the exact reviewed plan, nice19, an explicit credential-free child environment, and no retry.

## Observed source identity

The sole HTTPS response was HTTP200 and contained exactly 406,958 bytes from the original APKBUILD URL. Its SHA-512 matches the exact retained recipe declaration. The new whole-archive SHA-256 is:

`6098fed5888a392bf5337a728a78ce1707a28cf9ec2650f078e29f21e9bc926f`

The gzip stream expanded to 1,832,960 bytes including tar headers and padding, with complete gzip CRC/length validation. The inventory contains 473 physical headers, including one metadata header, and 472 logical members: 445 regular files, 26 directories and one symlink. All regular files were hashed without extraction. The symlink is `src/apk-static.c -> apk.c`, stays inside the expected source root, and was not followed.

All 21 already retained original source/LICENSE members match their exact bytes. The archive's global PAX comment also equals original source revision `06d2fcf249ff45257f695d422c00aca108c4fb23`. The 17,622-byte LICENSE text matches the existing canonical original/LICENSE file and is retained privately without creating a duplicate public copy.

## Limits and cleanup

The collector completed in 0.931 seconds; the outer process lifetime was 1.147 seconds. These are custody-operation timings, not engine performance measurements. The observed peak allocated storage at the inspected stage was 2,392,064 bytes, below the fixed192MiB envelope.

The collector's anonymous expanded tar closed after inspection. No archive member was extracted. The dispatcher reaped its leader with exit0; a later read of only that PID found it absent. There were no signals, retries, redirects, substitutions or named temporary-tar remnants. The raw archive and exact receipts remain pinned and read-only in the two private owned directories bound by `custody-manifest.json`.

## Retained evidence

`receipt.json` and `members.jsonl` are the exact collector outputs. The original stdout/stderr, outer dispatch source/argv/environment/result, Sentinel terminal result, root review and exact correction patch are retained. `manifest.json` binds this text evidence to SHA-256, length and Git blob ID. The private custody manifest binds the archive and private notice text; the archive itself is not committed to Git. Root alone owns archival and publication.

The reviewed initial596dea source and its one-line06b successor remain in history. The source and plan used by the actual operation remained unchanged through process completion. This commit adds execution evidence only.

This closes complete original apk-tools archive custody. It does not close all Alpine origins, build-toolchain dependencies, corresponding-source obligations, security review or distribution permissions. No signature was newly verified, no source text executed, and no package install, native/guest workload, test, device, runtime, lock or updater change occurred. The stopped AWK lane is outside this unit.
