# Original workspace displayed-lifetime propagation

Base: `8f1a87b73abe2fb700b4926447b3481a5b6b834d`.

This isolated change carries an optional displayed-conversation lifetime through the existing workspace browser, the existing artifact center, and the original SDK access handle. Omitting the parameter preserves the standalone workspace contract. Supplying it adds a live source check; it does not replace or broaden the original target conversation, run, session, workspace, file, or index authority.

## Changes

- A weak binding records whether a lifetime was supplied. Releasing that supplied lifetime refuses future use. It never becomes the legacy omitted option.
- The original access handle composes source validation into its existing `resolveContext` closure at issuance and on every original authority/precommit check. The original file/index writers and publication receipt implementation remain unchanged.
- Live-owner issuance requires the exact mounted owner, root conversation, and registered application. Application/historical issuance retains the independently selected original target and adds validation of the originating lifetime in the same application. A recorded workflow target may legitimately differ from its displayed root.
- The existing async bodies use the shared `HanlinConversationLifetime.withOriginalOperation` helper. No replacement task is created. The artifact center captures its entry-time handle before awaiting, and receipt append plus existing `defer` handling remain within the tracked body.
- The browser cannot reissue a handle with a different or omitted lifetime. Displayed-source retirement closes actions while retaining already completed publication receipts. Original application/account retirement retains its distinct existing clearing behavior.
- Browser task identity includes the exact supplied lifetime. Its invalidation observation refreshes the existing center; transient view disappearance does not become terminal retirement.

## Original callsites to compose

The coordinating root owns ChatView. Its existing workspace sheet should pass `lifetime: conversationLifetime` to `HanlinAgentWorkspaceBrowserView`.

The separate workflow owner should pass `lifetime: center.lifetime` to the existing recorded-run initializer. Both new arguments default to nil. This branch changes no ChatView, workflow, controller, Session, or common lifetime implementation.

## Focused tests

The new test file contains six methods and eight declared invocations:

| Case | Obligation |
| --- | --- |
| Live-owner issuance | Unbound source, wrong owner, and stale source refuse without starting a Session. |
| Released source | A supplied-but-released lifetime cannot become legacy access or adopt a replacement lifetime. |
| Refresh/reissue | Same-lifetime reissue works; downgrade and later terminal refresh refuse. |
| Recorded target | A different original target keeps its own authority while the originating root lifetime is an additional guard. |
| Publication race, import/export/restore | Retire only after the actual destination exists; preserve the real file, receipt, registration failure, pending-state cleanup, and visible warning. |
| Direct wire publication | The original confirmed-committed response survives later registration retirement. |

The file-service race uses the original tests' real destination-publication trigger and the real ToolResultStore/FileService. It does not substitute another store implementation or fabricate a completed receipt.

## Source checks and limits

`SOURCE-CHECKS.json` records exact input hashes and comparisons. All sixteen operation wrappers invert to the original body bytes. Twenty other original definitions, including publication receipt processing, are byte-identical. All 387 prior test and fixture blobs and modes remain unchanged.

These are source checks. The eight new invocations are **NOT_RUN**. No Swift typecheck, Apple compilation, generated test discovery, native test execution, or component acceptance is claimed. The independent source review and the original Apple build/native route remain separate evidence.

## Direct-pull follow-up

The candidate01 review identified a gap in public streaming: construction was tracked, but a later direct iterator read was outside that operation. The follow-up retains one original iterator for opt-in streams and tracks each actual pull through the same operation helper. It creates no producer task, buffer, store, or replacement reader. Concurrent pulls retain the original programmer-error contract. End, failure, cancellation, or a rejected source releases the adapter's iterator. An omitted lifetime returns the original stream directly.

Three added methods declare four further cases. They cover a real FileService read held at its original authority callback during retirement, original consumer cancellation and handle closure, plus public Access.stream with both retired and released supplied lifetimes. The first six methods/eight invocations and their fixture bytes are unchanged. The new total is nine methods/twelve declared invocations, all **NOT_RUN**.

DIRECT-PULL-SOURCE-CHECKS.json records the minimal inverse comparison to candidate01, unchanged original FileService/ToolResultStore/common lifetime, and original test-input preservation. Candidate01's SOURCE-CHECKS.json remains historical: its sixteen-body inverse describes candidate01. In this follow-up, only stream adds the forwarding return; all other original body-preservation claims remain unchanged. There is no installed Swift compiler on the GCP source host, and no Apple compilation or native execution is claimed.
