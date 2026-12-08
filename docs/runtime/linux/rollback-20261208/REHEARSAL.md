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
