# Actual original source chain and binary comparison — 2026-12-08

**The original guest, kernel and Apple-native producers completed, and the resulting native frameworks passed a real functional run.** This is evidence for the pinned 0.2.2026120801 baseline, not for the later 0802 release, product admission or distribution.

## Execution identity and outcome

[CI run 48047989349](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48047989349) used Hanlin controls at `975b2a4e98998bf819fb153a76273a9212cd1726` and original SwiptermKit producer `05619decd1b7af167232d589cbd9081931d2ad51`. It called upstream's unchanged `build_guest`, `build_kernel` and `build_libswipterm` Go commands. Publication/tag steps were excluded. The Go pin was 1.26.8; the native runner reported macOS 26.7.2 ARM64.

All three stage receipts report BUILT and bind the same repository, workflow SHA, run ID and attempt. Before the native producer ran, all four staged guest/kernel inputs were verified. The producer's local binary-target manifest was retained and checked so the functional consumer could not silently resolve the published binary ZIPs instead.

| Actual output | Bytes | SHA-256 |
| --- | ---: | --- |
| Guest initramfs | 2,536,836 | a6ff3e0233b0a11b899b828367c5adeb4e89732c86ddfb151df82663b49a69dc |
| Kernel vmlinux | 33,462,464 | 055ce2c0fec0646c1baf3d85cbcd64761c11c17e494671b4a4e277c3f8cf73ea |
| Kernel host.h | 5,085 | b183d921100aa4c0bee2ab39735cc81ad14a307b9f7bc4294e32521c81f1ebb3 |
| Kernel modules.cpio | 241,204 | 35a71961aefe1afdda421e5abdf46a7487b2f213d813ba3a2d1228b59cfdae39 |
| Rebuilt LibSwipterm ZIP | 24,404,915 | c678dccfc59e7ea1e0f55088259d3cbc2cca24be28927db73241aecae8192965 |
| Rebuilt LibSwiptermKernel ZIP | 30,842,746 | 5131a953a4afec75a1c08994e2aba3d847238c4cbf9e0ada84c264d53b1d9126 |

The three kernel outputs are byte-identical to the earlier independently downloaded published outputs and to CI1. The initramfs hash above is a recorded output; this table does not assert its equality to an independently downloaded published initramfs.

## Actual functional execution

The rebuilt-framework consumer produced 12 PASS records: 11 concrete checks plus completion. It exercised JIT-disabled/unprepared native boot, PTY output and deliberate exit 7, Unicode files, controlled host mount boundaries, guest TCP loopback, cancellation, suspend/resume, eight concurrent ready-barrier workers and shutdown. See [exact functional receipt](integration-validation/source-ci2-native-functional-summary.json).

The Swift consumer source SHA-256 was `9940e9ea5d81435de2f8e77d43ae274628212d21d441a426a21940f0afd37c75`; the actually linked executable was 34,721,000 bytes with SHA-256 `6e05bbee3638bf6a512559b1ac71912d93c8e3f504068cddd4ad5b399a148bc6`. Its command elapsed 2.505975 seconds and its boot observation was 0.210243 seconds. These are one host smoke execution's timings, not a performance campaign.

CI2 recorded that executable's hash but did not retain its complete bytes. The corrective closure run retains the exact successful executable after verifying it still matches its pre-execution hash. CI2's limitation is preserved.

## What differs from the published Apple binaries

Both ZIP hashes and all six raw static-framework archive hashes differ from the published 0801 baseline. Comparing only ZIP names, versions or file timestamps would not establish equivalence.

The retained [Mach-O section analysis](integration-validation/source-ci2-macho-section-comparison.json) parsed each original and rebuilt BSD ar member, aligned names and Mach-O sections, and compared section sizes, payload SHA-256 and relocation SHA-256. All non-DWARF section payloads and relocation records matched across all six framework slices. Differences were observed in DWARF debug information/strings and Apple debug indexes. Archive symbol-index payloads also differed.

A further [debug-string comparison](integration-validation/source-ci2-debug-path-comparison.json) examined the changed string entries in all 246 affected members. Every changed entry was the same directory replacement:

- Published: `/Users/runner/work/SwiptermKit/SwiptermKit`
- Rebuilt: `/Users/runner/work/hanlin-ai/hanlin-ai/swipterm-source`

This establishes the exact debug-string difference, not universal causation of every metadata delta. The analysis does not compare every Mach-O load command or logical symbol-table relationship and does not claim raw byte reproduction of the Apple frameworks. Its scripts, detailed results and the initial corrected parser error remain retained.

## Source-input closure and failures preserved

CI1's original guest producer succeeded, but its evidence recorder expected a nonexistent top-level e2fsprogs COPYING file. The correct authenticated archive has NOTICE and lib/uuid/COPYING. That recorder failure and skipped downstream job remain recorded; the later run did not borrow its missing guest output.

CI2 succeeded, but independent audit found two input-retention gaps: original Arm AARCHMRS generator data and the separate gomobile/gobind bootstrap module versions. The [source-closure change](source-input-closure-20261208/README.md) uses upstream's supported AARCHMRS_DIR, checks the original archive and selected JSON hashes, records generated tables and actual tool metadata, and retains root modules before producer execution. Forty-three combined finite controls passed. [CI3](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48054994062) completed the guest and kernel stages, but its hosted native job failed to acquire a runner and executed zero steps. Both authenticated Linux artifact containers are retained. An explicit local native continuation of the same immutable0801 producer subsequently completed both its original native build and twelve-check functional execution. Its own executor identity and independently authenticated CI origin remain separate from the failed hosted job. The [local continuation report](upstream-gate-source-native-20261208.md) records complete input/executable retention and the LIMITED comparison under localXcode27; this does not replace the narrower CI2 comparison above.

These are source-evidence controls around original commands. They neither rewrite the engine nor install a parallel updater. Hosted-image/apt/SDK versions are recorded, but mutable runner images and all build-host packages are not thereby made hermetically pinned.

## Durable evidence

All three original CI2 artifact containers were independently verified against their GitHub digests. A closed bundle contains those exact containers, pinned Hanlin control sources, original job logs and a per-file manifest. Its 365,149,191 bytes have SHA-256 `9958abd202fd326cfaad90571311b5bfb37f087fb5807ed296e45d0199e365d7`. Encrypted offload and an explicit restore completed with that exact hash; local files were retained. See [archive receipt](integration-validation/source-ci-run2-archive-summary.json).

The initial raw-log download refused ANSI escape sequences. A subsequent download explicitly preserved the raw bytes into files, never executing or rendering them as commands; both receipts remain available. This collection issue did not change the producer result.

Full combined licensing, advisory disposition, physical-device execution, both-consumer integration and release acceptance remain open in [the gate ledger](admission-status.json). A new official 0802 release appeared during this campaign and is being tracked separately; none of these earlier receipts is relabeled as a measurement of that release.
