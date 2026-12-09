# Share Inbox: reject non-regular read inputs at the original descriptor boundary

## Source result

Exactly three existing read opens in `HanlinShareInboxStore.swift` now include `O_NONBLOCK` before the existing `fstat` regular-file checks. The original paths are provider copying, owned-file integrity verification, and batch/retry/removal metadata reading. The existing `O_NOFOLLOW`, `O_CLOEXEC`, regular-file, link-count, UUID, byte-count, SHA, security-scope, cancellation and exclusive-output checks are unchanged.

The original HanlinInvocationQueue and HanlinAppleResourceAccess already use this nonblocking-open pattern. Their helpers are private and outside ScriptStore's dependency list, so this change reuses the existing flag pattern at the current call sites. It adds no file service, dependency, parser, queue, store, schema or API.

This is defensive source reasoning: an open may otherwise wait before the descriptor kind can be rejected. There is no claim that an actual Darwin, extension or Shortcuts hang was reproduced. The change does not promise a deadline for ordinary filesystem reads or the entire copy operation.

## Exact source ownership

- Base: 82b6bdcf6409d5d0fe02392e15fc3fe54c810959, containing published d691 and Expo snapshot4b59.
- Branch: hanlin/share-inbox-input-kind-20261209-3be487f3.
- Worktree: /mnt/development/projects/worktrees/hanlin-share-inbox-input-kind-3be487f3.
- Owner: /root/miniapps_share; integration/native owner: /root.
- Product scope: only the original HanlinShareInboxStore.swift and HanlinShareInboxStoreTests.swift.
- Original source36b6 / testef8e are identical at the audit base and implementation base. WORKTREE-OWNERSHIP.json records the initial clean tree and original ownership message.
- Source confirmed no overlapping writer. Presentation's profile-selection task is separate.
- The three-flag production reversal restores all 19,904 original bytes. Removing only the new test span restores all 17,808 original test bytes.

## Focused test source and limits

The original 12 methods and every assertion remain unchanged. Three methods are added, making 15 authored methods:

1. directorySourceIsRejectedAndOrdinaryFileStillCommits — reject a directory before creating an owned output; preserve its child; an ordinary child file still copies, hashes and commits.
2. directoryOwnedFileIsRejectedWithoutChangingHealthyBatchOrRetryRecords — reject a directory at the existing owned-file/retry boundary; retain both batches and metadata; no retry record or leftover new staging.
3. directoryBatchMetadataIsRejectedWithoutStarvingHealthyIngress — reject directory metadata while returning the healthy batch and its exact ordinary file.

All fixtures are small private directories and ordinary synthetic files. These tests assert the input-kind contract on the corrected helper through existing public APIs. They do not create FIFO inputs, execute the unmodified waiting path, reproduce a live extension/Shortcuts failure or independently measure nonblocking timing.

Swift baseline and candidate: **NOT_RUN**. No Swift compiler is available in the current GCP source environment, and no Mac/test phase was invoked. No alternative Python/C harness substitutes for the original Swift suite. There is no new executed-pass or reused-pass claim. The existing provider-directory test in HanlinShareRichTextFileIntakeTests remains unchanged, as do the quota, ACK and cancellation sources.

## Checks actually performed

REVERSAL.json records exact production/test reversal, original and added method identities, and product-only git diff --check exit0. These are source checks, not Swift compilation or runtime evidence. AUTHORING-REF-QUERY.json preserves the earlier branch-absence query error before any writes; it is unrelated to product behavior.

The scope/readset was frozen before edits in share-runtime-audit-after-4b59-source01, SOURCE-SCOPE fa0e817a8d8d8f20d5f64426c89fc230aab5ebc5b9f913ec6a12b184016549fb and MANIFEST38bc0f5c3d86b694d1a3cc434d512b00eb4247c21efa5999494f2e290d23eda0. Selected requirement/source records are copied byte-exact under provenance; READSET-REFERENCE.json distinguishes included records from the full durable readset. Foreign inbox messages are not copied into this source publication.

## Requirements and API evidence

INT-04 Share task1220374076182161 requires original attachment/inbox handling; INT-02 and ARCH-01 preserve the canonical store/typed lifecycle rather than a new engine. Current exact invocation result, prepared-request reservation, Form ACK and Expo cancellation/snapshot fixes are retained.

Primary open(2) reference: https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/open.2.html . This is official archived documentation, not installed-SDK or execution qualification.

Root will integrate the reviewed immutable source and run any separately admitted original Apple gate. Current Mac1/Mac2 future allocation is zero. Frozen prior source/control packets and other worktrees are untouched.
