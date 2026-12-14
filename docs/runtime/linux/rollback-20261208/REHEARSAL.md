# Internal original-runtime update/rollback rehearsal

The explicit rehearsal extends the existing standalone Linux POC. It is not a production updater, package manager, product migration or device acceptance. The tracked baseline package pin and the existing all/prepare/benchmark/soak Swift workload remain unchanged.

The fixed sequence is 0801 (3ddefa0), 0804 (12384d7), then 0801. Both original archive pairs are authenticated before either consumer build. SwiftPM consumes the exact Git revision; the existing validator compares the resolved manifest and every consumed original framework member with the retained authenticated ZIPs. Historical public tags are not followed or silently substituted. Each phase records its actual consumer binary and dependency identity.

1. A fresh 0801 root creates Unicode and binary fixtures, a symlink, file and directory permissions, and an update counter of zero. After explicit runtime shutdown, the original LinuxRootImage.export API creates the before-update snapshot.
2. A fresh 0804 root imports that snapshot using the original LinuxRootImageBuilder. It verifies all old bytes and metadata before writing generation two and counter one exactly once, then shuts down and exports after-update.
3. A fresh 0801 root imports after-update, verifies the updated bytes, ownership, permissions and symlink, then shuts down. The same process separately imports before-update into a fourth fresh root and uses original offline read APIs to verify the prior fixture bytes. No fourth runtime boots.

Every phase has a fresh root and create-only marker/receipt. A failure stops the sequence; there is no retry, automatic engine switch or automatic restore. Two builds use private caches, two compiler jobs and 180-second deadlines; each runtime phase has a 60-second process-group deadline. Snapshot inputs and outputs are bounded to 64 MiB and hashed. The final summary remains FAILED unless every expected native row, fixture identity and immutable snapshot check succeeds.

Control tests cover exact revisions and sequence, no cross-mode purpose reuse, source preservation, hash/size/origin guards, create-only files, complete evidence, fixture generations and bounded process termination. Their output is separate from native acceptance.

Native status at source freeze: NOT_RUN. Historical release receipts and previous native evidence are not rewritten. Product integration, full data migrations, physical devices, licensing and distribution remain unaccepted.

## Explicit target refresh before any native dispatch

The initial 0802 specification and its 17-control receipt remain preserved in rehearsal-spec.json and source commit ddfa5ef1a. No native workspace, build, or runtime was started from that plan. The owner then selected the newly published 0804 exactly once, after an independent two-archive authentication receipt closed. The active specification is rehearsal-spec-0804.json.

The same freshly compiled 0804 executable first runs the original all-phase workload once with a fresh root and host fixtures, the original 12-row validator, exact pinned live ref/asset checks before and after execution, and unchanged binary hash. It does not trigger another build. Failure stops all fixture phases. Total planned boots: one canonical 0804 probe plus three rehearsal boots; the prior-snapshot restore remains offline.

Only the owned private SwiftPM cache is seeded from qualified ZIP bytes, using the artifact-key layout observed in the installed SwiftPM cache. The original upstream Package.swift and its checksum validation remain intact, followed by full consumed-member comparison. The 0804 source audit found its Swift export/import API unchanged from 0802.

## Executed result

The single native attempt completed with exit 0 from 13:48:01.211 through 13:48:52.512 UTC on December 8, 2026 (51.301 seconds total, including two builds). Source commit 7d3fe2d8068a13476256ff5cb82277572e157d56 remained unchanged during execution. The candidate all-phase probe passed all 12 original checks in 2.829 seconds, followed by baseline-write (1.384 s), candidate-update (1.099 s), and rollback-read plus offline recovery (0.755 s). These are execution receipts, not comparative performance results.

The 19 fixture-phase rows all passed. Updated Unicode and binary bytes, UID/GID 0, permissions, the symlink target and counter one survived explicit 0804 export and 0801 import. The retained before-update snapshot independently restored counter zero and all original fixture bytes through the original offline APIs. Read-only inspection of both exported archives also verified all four fixture hashes, permissions/ownership and the symlink. No phase, build or canonical workload was replayed. All four original framework archives were fetched by SwiftPM from the private prequalified cache.

The candidate summary follows the existing schema:1 candidate POC field names using actual raw values. Its source includes an additional explicit rehearsal branch, while the prior all/prepare/benchmark/soak source prefix is byte-identical after removing only that dispatch. Metadata checks occur before and after the native all probe; prior asset authentication is bound separately. No before-build remote-ref observation is invented. One candidate build is shared with the rehearsal, so no standalone candidate outer-duration value is claimed.

Product integration, arbitrary application data compatibility/migrations, crash-safe production update/recovery, physical-device acceptance, the optional pairing inspector, source rebuild reproducibility, licensing/distribution clearance, and a general security clearance remain outside this result. Binary snapshots and executables are pinned locally and included in the separate closed ZIP; raw text receipts and their hashes are committed here. No remote archival or restore is claimed.
