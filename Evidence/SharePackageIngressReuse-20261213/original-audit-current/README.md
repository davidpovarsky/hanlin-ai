# Original source-authority and reachability audit for PR68

## Actual result

The unchanged original source-inventory and reachability producers were run against Hanlin commit `e46f792c95dd76c03a966c54d1fa1b260ccc0b1f`, tree `7a2dffaefc515be1a75c62b66ddc1f271cdc754c`. Both original generation commands and both original checks completed with exit 0. This proposal updates only their four generated documentation outputs and adds the retained execution evidence.

| Original operation | Actual result | Duration |
| --- | --- | --- |
| `audit-miniapp-sdk.mjs --typescript-module <qualified original module> --write` | 105 source files; 223 local public exports | 0.83 s |
| Same producer with `--check` | PASS: complete source inventory and manifest reference match | 0.77 s |
| `audit_miniapp_reachability.py` | 100 canonical Host/runtime cells plus separate original-library/local-presentation records | 11.56 s |
| Same producer with `--check` | PASS: 100 unique source-backed cells | 32.49 s |

The source snapshot remains the exact PR68 commit. All 105 source-input hashes match the current physical bodies. The full Git index retains all 22,882 stage-zero records. After the narrowly declared materialization phases, 3,064 tracked files are physically present; all 3,060 files outside the four generated output paths still match the original index bodies. The index remained unchanged throughout the actual audit executions.

The generated matrix reports 90 partially-wired, 10 not-tested. No matrix cell carries real-surface E2E acceptance. Source route declarations and consistency checks do not establish native compilation, installed entitlements, operating-system permission, interactive Share or Snippet execution, physical-device acceptance, or a new TestFlight release.

## Original tooling and source preservation

The original producer requires `@typescript/typescript6@6.0.2`. A private tool-only installation reused exactly the two committed lock records: that alias and `@typescript/old` resolved to TypeScript 6.0.3. The unchanged npm installer used an isolated cache, disabled lifecycle scripts, and installed only those two packages. Both cached tarball SHA-512 integrity values and all 149 installed regular file bodies were verified. The 45-byte original compiler entry has SHA-256 `d3f3cd2b04b7f466f4484df921b744223f7bd1f3e353ec9110bdf52695b983d5`, matching the original inventory provenance.

No application source, package lock, producer, canonical parser, source hash, or test gate was edited to obtain these results. The original Node producer regenerates the inventory and manifest reference; the original Python producer consumes that authority. Git transport remained disabled during the audit commands.

This is an independent UID999 shallow/sparse checkout. It does not reuse or alter the older permission-blocked shared mirror. The complete index and source bodies were qualified before execution. The old manifest-reference preimage and the repository's tracked ignore/attribute metadata were then materialized through the original Git sparse-checkout command in explicit network-enabled preparation phases. Every prior selected file remained unchanged. The subsequent exact original `git status --porcelain --untracked-files=all` completed offline with clean output before the successful source-inventory write.

## Failures retained

1. The first original reachability attempt returned 1 after 0.33 s because the prior source inventory had a stale `HanlinScriptingPlatform.swift` hash. It wrote neither reachability output.
2. The initial npm invocation refused loading the same empty configuration path in both configuration roles. It created no package/cache directory. Distinct empty private configuration files corrected only this installer setup.
3. The first original source-inventory write reached its unchanged Git status command and returned 1 because the sparse clone lacked the original root Git-ignore blob. Disabled Git transport refused the implicit fetch. All 105 inputs, both old outputs and the index remained unchanged. The missing original metadata was materialized in a separate declared preparation phase; the original producer then succeeded unchanged.

These failures remain in the evidence directory; successful later executions do not reclassify them.

## Evidence custody

The complete post-execution binding is `original-audits-complete-custody.json`. It binds all four actual results, all four generated output hashes, the exact source commit, unchanged inputs/index and the physical source count. The earlier physical-custody file covers the original 3,049-file selection; the two explicit materialization receipts extend that selection to 3,064. The toolchain and input-custody files qualify the original compiler and its source closure.

| Generated path | New Git blob |
| --- | --- |
| `docs/miniapp-sdk/MANIFEST_REFERENCE.md` | `8028631ccd42f126cf0fa1c573b638f6a92d2d83` |
| `docs/miniapp-sdk/source-inventory.json` | `2112327841e1f121ad75c166de974acc71c74126` |
| `docs/miniapp-sdk/extension-reachability.md` | `fd9b78aed1fe61bc18f14cdbfe43459bcf49834b` |
| `docs/miniapp-sdk/extension-reachability.json` | `cdc84a2c046ea070dd0fb8cfc286e45dc7a7b695` |

Execution evidence was captured on 2026-12-13 UTC. The outer original per-invocation transport bound was 60 seconds. Resource values are admission samples and planning forecasts, not continuous memory quotas or global process-closure claims. The original commands returned naturally; no simulator was created.

## Remaining integration

The rich Share source packets, presentation form/ACK updates, exact codec reuse, package wiring and their original tests are separate future changes. This audit does not claim their integration or acceptance. Original Swift package/project generation requires a qualified Swift toolchain; `swift` and `swiftc` were not found on the inspected GCP PATH. Main/SQC source adoption and the separate publisher path retain their existing ownership boundaries.

The hosted original persisted-Snippet SourceIntegrity pair is also separate from these Hanlin source audits. Its baseline and candidate outcomes remain NOT_RUN in this evidence.
