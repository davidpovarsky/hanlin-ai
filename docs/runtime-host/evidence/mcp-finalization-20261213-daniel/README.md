# MCP worker finalization — Notebook SDK producer repair

Source: [245f16939b7eb95d1094e61eafdbcca6f7c01689](https://github.com/davidpovarsky/hanlin-ai/commit/245f16939b7eb95d1094e61eafdbcca6f7c01689), a direct successor of 0f1a3dac9211c4998437d4000e29098c4690aac7.

Execution: Daniel / דניאל, actual subagent /root/daniel_documents_hanlin under Gilad, conversation conv-3ebed39c804c4c5e8b9c540ddfb68003; Heartbeat agent-c46aa53883d943cba57c7588e09e625b. Source review by Gilad is separate from Daniel's implementation and execution.

## Failure and source change

The original SDK producer run49160294470/job151227529794 failed the unchanged lifecycle assertion maximumSimultaneousWorkers == 1, observing 2. The complete original provider log remains at the path and SHA256 recorded in QUALIFICATION.json; ORIGINAL-PRODUCER-FAILURE.txt preserves the relevant excerpt. No failed producer output was published as an accepted SDK.

Two callers can finalize one Worker: its exit handler and an owner-requested stop. The original finalizer marked finalized=true before awaiting stdout and spool removal. A second caller returned immediately on that flag. As a result, stop could acknowledge completion and start/restart could create the next generation while cleanup and accounting of the old generation were unfinished. This proves an overlap in the accounted lifetime; it does not assert that two operating-system Worker threads were still executing.

The change caches and returns finalizePromise, following the existing stopPromise design. Every caller joins the same complete cleanup. The finalized flag still retires incoming stdout before the first await. The entire original finalizer body, counters, event handling, generation checks and diagnostic data are unchanged apart from indentation; SOURCE-QUALIFICATION.json verifies that body byte comparison. The first 15,541 bytes / 421 lines of the original lifecycle integration file remain an exact prefix.

## Executed validation

All execution here used the unmodified official Node v24.5.0 Linux x64 distribution. Its archive SHA256 is 32edb1f2aeaf8ea0d484af33bf3b5d8330d7d33c9cd8c70f811b8a643822e613, verified against the official HTTPS SHASUMS256.txt. The binary SHA256 is e0e46d3a1c0667117303412647cafcbcefb1be7612493015ec8fd6b7440162a4. RUNTIME.json and acquisition metadata preserve the observed runtime.

| Operation | Actual result |
|---|---|
| Original Host dependency preparation | PASS: original grammar npm ci, Host npm ci with omit=dev/ignore-scripts/workspaces=false, audited dependency patches, original Unicode and multiline verifiers, and original patch inventory check |
| New regression on original 0f1 Host | FAILED as required in both start and restart cases, 1.731 s; stop and successor had completed during held cleanup, creation/active/peak all 2, finalize count 0 |
| Unchanged original lifecycle stress on candidate245f | EXECUTED_PASS, 29.136 s; all existing assertions, including peak1, forced termination count2 and exactly-once finalization, retained |
| Start during held cleanup on candidate245f | EXECUTED_PASS, 639.8 ms |
| Restart during held cleanup on candidate245f | EXECUTED_PASS, 642.3 ms |
| Candidate test command | Exit0 in 30.992 s; Node reports4 pass /0 fail /0 skipped, including the parent test and its two subtests |
| Source and dependency readback | PASS: all156 Host source inputs stable within each run; all3,064 dependency files with modes and12 symlinks agree across prepared, baseline and candidate copies |
| Owned process closure | PASS: all child process groups absent twice and all three outer controllers independently absent twice; future allocation0 |

The new regression starts the original HTTP Host and real Worker, writes a real stdout spool, and pauses only its first filesystem removal through a test-only preload. While that cleanup is held, a second stop and either start or restart must remain pending. After releasing it, the test verifies a single new generation, actual spool removal, exactly two completed finalizations, empty final worker state and peak1. No Host function, Worker implementation, HTTP result, counter or original assertion is replaced.

The baseline uses the new test against the unchanged original Host. Its failure is retained, not reported as a product pass. The candidate uses the exact same test and locked dependencies with the committed Host fix. Both run receipts, complete logs, submitted controller sources and raw diagnostics are preserved separately.

## Dependency provenance and scope

The exact original package-lock and dependency patch contracts were used in private directories and cache. Original source copies, dependency bytes and generated patch checks were preserved. The dependency preparation executes the Host dependency portion of prepare-runtime-host.sh; it does not claim to execute its MiniAppSDK staging, complete npm test, archive production or JITless archive smoke. The previous RuntimeHostResources.zip named in the failed producer log was unavailable and was not represented as a retained input.

This is Linux Node Host evidence. Darwin execution, the full npm integration chain, the complete Apple SDK producer, SDK archive publication and Notebook full-app acceptance remain separate gates. No shared Mac, simulator, native build, signing, release or new SDK producer was invoked for this repair.

## Frozen refs and receipts

The build source branch fix/notebook-hanlin-mcp-lifecycle-daniel-20261213 remains exactly245f16939b7eb95d1094e61eafdbcca6f7c01689. Evidence is published separately under evidence/notebook-hanlin-mcp-finalization-daniel-20261213. Do not advance the build source ref with this evidence commit.

Key files:

- QUALIFICATION.json joins the original failure, baseline failure, candidate raw result, dependencies and physical closure.
- source-review01/SOURCE-QUALIFICATION.json proves the unchanged body and original test prefix.
- candidate-lifecycle01/RESULT.json and test.log are the actual candidate execution.
- baseline-regression01/RESULT.json and test.log preserve the reproduced original defect.
- dependency-preparation01 preserves each original preparation command and result.
- SOURCE-PUSH-READBACK.json records the exact published source ref, including the corrected metadata-only ref-absence check; no source push or test was repeated.
- DELIVERY-INDEX.json lists the deliverable byte hashes and file modes.

Private retained source and original Node/dependency inputs are under /mnt/development/projects/notebook-hanlin-mcp-lifecycle-daniel-3ebed39c, protected by its existing .storage-pin. No donor source or foreign lease was changed.
