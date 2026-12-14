# Original tool-consent completion

The original `HanlinAppToolConsent` now consumes its continuation before storage or observer callbacks can reenter the same answer. The focused original-source fixture reproduced the defect on Mac2 and passed all six tests with the correction on Mac1. Both hosts used exactly Swift 6.4 (`swiftlang-6.4.0.34.1`, `clang-2100.3.34.1`).

## Production scope

Base: `3ef963d26b718128738a3d13817b4ca29a5dcf74` in `davidpovarsky/hanlin-ai`. The only production file changed is `AI_HLY/Downstream/ChatCore/HanlinAppToolConsent.swift`; its original blob is `10fb259e92d387d9d9ec401190d83f558c67e31a`.

The existing call chain is `HanlinAppHostIntegration.execute` → `HanlinOriginalToolExecution.execute` → the original `confirmInvocation` callback → `HanlinAppToolConsent.request`. The original host execution awaits this result before proceeding. `HanlinAppAgentSessionOwner` observes consent changes and forwards an approval event; that observer can synchronously cancel or retire its owner.

Previously, `answer` called its observer while the continuation was still available. A bounded reentrant cancellation replaced an accepted reply with `false`. A bounded reentrant answer after denial returned `true` and created a durable grant in the isolated original store. The baseline tests observed both behaviors.

The correction:

- Claims the single continuation and cancels its deadline task before grant storage or notification.
- Keeps `pending` available during notification, preserving the original owner's `pendingApprovalRowID` association.
- Clears `pending` only if its ID still matches the completed request.
- Does not install a deadline task after an admission observer has already answered or revoked synchronously.

The original grant store, public signatures, tool dispatch, and application renderer are unchanged. This is a Native UI05 lifecycle prerequisite; it does not add a factory, registry, dispatcher, store, or runtime.

## Focused validation

The six methods in `AI_HLYTests/HanlinAppToolConsentTests.swift` cover accepted-reply reentrant revocation, denial followed by a reentrant approval attempt, synchronous admission answers and a subsequent request, task cancellation, a stale answer while a new invocation is pending, and expired-request admission. Reentry is limited to one call, so the negative test does not deliberately overflow the stack. Every store uses a distinct synthetic UserDefaults suite and removes that suite afterward.

| Execution | Host | Observed result |
| --- | --- | --- |
| Initial controller, `job_bc83ee0f4d22` | Mac2 | Stopped before test events, 7.53 seconds. Raw failure retained in `v1/`. |
| Original baseline, `job_02ec9ce2ebbb` | Mac2 | Compile completed in 33.17 seconds. Six tests ran: two failed with five issues, four passed. Suite time 0.026 seconds. |
| Corrected candidate, `job_ab43eb276581` | Mac1 | Compile completed in 23.55 seconds. All six tests passed in 0.013 seconds; command exit 0. Total job time 26.91 seconds. |

The baseline was executed once. The candidate was executed once. The candidate has the same test file and dependency bytes as the baseline; only the complete original consent file is replaced by its candidate bytes. Baseline and candidate use the supported `--build-system native --jobs 1` option. This option is deprecated by Swift 6.4; its warning is preserved in both logs. No simulator, application build, signing, provider request, or release action was used.

### Exact closure and its limits

`Scripts/validation/prepare_consent_callback_fixture.py` validates the original Git blobs, creates the fixture, and records `INPUTS.json`. It compiles the complete original Consent and ApprovalStore files, and the original PlatformContracts and HostContracts source closure. It extracts the exact existing `HanlinAISDKToolApprovalRequest` and `HanlinAgentToolApproval` declarations into explicitly labeled **DTO-only dependency modules**. These modules are not the ChatCore or AgentCore implementations. There are no substitutes for the consent or grant-store implementations under test.

The fixture comprises 59 files and 545,147 input bytes before its receipt and candidate input. The archive SHA256 is `5954dec5c3bfb852f966678a6d04e028128a7e179db232421d83a10a6dfb8fbb`. Both DTO declaration hashes and every original Git blob are recorded in `INPUTS.json`.

This proves the bounded original consent behavior. Full App/Core/provider integration, original scene mounting, secure credential UI/storage, and an end-to-end same-call Native UI round trip remain open. No task-level Native UI acceptance or release acceptance follows from these tests. The host still owns live authority checks and actual effects after consent returns.

### Controller failures and resource accounting

The first controller used Swift 6.4's default `swiftbuild` backend. Its compilation cache created sparse files with logical sizes of 24, 12 and 1 GiB. The preserved workspace exceeds the controller's logical-size guard, which is consistent with that guard stopping the attempt; the exact earlier exception was masked by a `PermissionError` during cleanup and was not retained. The raw result, short build log and later disk diagnosis are preserved. The whole workspace occupied 21,450,752 allocated bytes despite 39,746,441,911 regular-file logical bytes. Original child PID/PGID values were not retained because cleanup failed before appending its phase receipt; the later readback states this limitation instead of inventing those identities.

The second controller used the original `native` backend with the same input archive. It recorded the true baseline failures, then stopped because its verdict parser expected `6 tests failed`, while the observed Swift Testing format was `6 tests in 1 suite failed`. Its raw `RESULT.json` remains unchanged. The candidate controller recognizes the observed format and reuses the exact baseline log and closure receipt; it does not rerun the baseline.

Before candidate entry, a newly reported Main reservation prevented verified fit on Mac2 (`CAPACITY_HOLD.json`). The root coordinator selected a fresh Mac1 source-fixture admission. Mac1 enforced a 255-second remaining deadline, 1.5 GiB sampled aggregate RSS ceiling, and 608 MiB new-workspace ceiling, with 2 GiB OS RAM reserve, 3 GiB peer/uncertainty RAM reserve, and 4 GiB additional disk reserve. The two preserved Mac2 workspaces were retained in the cumulative 768 MiB owner storage budget. No foreign process, sandbox policy, shared cache, or peer allocation was changed.

The successful Mac1 entry measured 10,479,720,202 bytes estimated free memory and 19,582,099,456 bytes free disk. Its maximum sampled aggregate process-tree RSS was 501,874,688 bytes. These are samples of the owned process tree, not a claim of an instantaneous or whole-host peak. Mac2's true baseline sample maximum was 531,267,584 bytes. Later controllers record PID/start identities and descendant groups before cleanup; they do not assume children retain their parent's process group.

Mac2 `v2/POST_RETURN.json` at 01:34:47 UTC checked 24 recorded identities and 20 groups, all absent, and found no command using its private workspace. Mac1 `mac1/POST_RETURN.json` at 01:42:42 UTC checked 23 identities and 22 groups, all absent, and found no command using its private workspace. The Mac1 workspace occupied 148,197,376 allocated bytes. All source and receipts remain protected by their private `.storage-pin`; no future execution is scheduled.

## Source identity

| Artifact | SHA256 |
| --- | --- |
| Original Consent | `f1b7ce20573f0744f955f055d278613a2d27356f3ade0cfa20ffb2973b43f9f0` |
| Corrected Consent | `af66903986ab8c1610d4fe47ef8e09f66dee698d6ceba2a61448572255e5c3ba` |
| Six-test suite | `e12b23cff7028dbf32795f1ef7e0d611495ba9b724e945eec18d49477cf2d17a` |
| Original baseline log | `2f7faed9da06027fbcd354c6d0182f07168f879c9329413540a82fe765e9bc15` |
| Candidate log | `830a811ce9a713e5eb0750412495475bd2fab4b3ddbdec6a2de43f934e34e796` |
| Candidate result | `0b40501bca8cd400ea154e91461d6276e42c85a8db18f4dd6401cf9c3cccee70` |
| Candidate post-return | `b0c03efbdd9609c29a96cb3d1c73e1ba8c180b4f6e6a1462b4aef18ec64fe054` |

`PBX_MEMBERSHIP.json` records the original project's synchronized `AI_HLYTests` group and its target membership. The new test suite is included by that existing group without a project-file edit. Full application compilation of the suite has not been run.

The root reviewer read the source delta, the original session-owner callback and all six tests before publication. The review and test acceptance are limited to this source change. Native UI05 and consumer integration remain open for the original host adapter and native acceptance work.
