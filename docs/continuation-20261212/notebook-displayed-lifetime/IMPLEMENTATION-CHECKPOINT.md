# Displayed conversation lifetime — implementation checkpoint

Status: **WIP; not a product acceptance or consumer repin**.

Base: `5eed67a87e2c3cc3cc38794fb1009497dd415ff4`.
Isolated branch: `feat/notebook-displayed-conversation-lifetime-20261212-5d1c1ec6`.
Only this commit's explicit paths are a candidate for later intake; do not merge the
base's entire divergent lineage into the current Hanlin product.

## Actual changes

The opt-in `HanlinConversationView(lifetime:)` binds to its original displayed
`ChatView`'s actual state owner, original record/context, and supplied scene.
The existing public constructors retain their ordinary behavior. This creates no
new Session, renderer, conversation store, or persistence authority. Ordinary
disappearance does not terminally invalidate the handle.

Explicit invalidation closes new direct admissions, retains the original response
and optional metadata tasks, joins the original API producer tail and actual
draft task entries, and drains the same rich snapshot queue. Reentrant
producer/Home callers cannot join themselves. Original writer errors remain
observable, cleanup continues after failure, and completed mount closures are
released while the terminal result is retained.

Rich snapshot retirement freezes only the values of existing queued writers.
Later mutations or captured callbacks on an old renderer cannot replace those
values or enqueue a new write. All existing record/context/permit guards,
save:false initialization semantics, and first-error retention remain in place.

The final draft flush uses its original CapturedWriter scope. Its explicit
terminal option also commits message-only initialization changes through that
same original guarded save; a byte-identical draft is not evidence of a durable
message snapshot. Exact draft revision/capability bytes and the embedding
source are checked before this final commit.

## Verification actually performed

Apple `swiftc -frontend -parse` ran once on all eight candidate Swift source/test
files at 2026-12-12 03:06:55 UTC. It returned 0 without diagnostics in 0.510 seconds.
It did **not** typecheck modules, compile the app, or execute the tests.

The exact source manifest and original parser/ownership receipts are in
`evidence/apple-parse-01/`. Original custody helper b0648569 was reused without
editing its process-control functions. The worker and compiler PIDs/private
groups were independently observed absent twice; no signal or shared lock was
used. Physical return:
`698935f52f0233ad8a3f2f3f841909c99e839d29e20192b39006a9b6650bbb2c`.

Nine focused tests are written in `HanlinConversationLifetimeTests.swift`.
They are **NOT_RUN**. They cover actual original owner identity, cancellation
versus completion, reentrant drain, overlapping draft entries, rejected late
registration, the mounted original view, frozen queued values, message-only
final persistence, and invalidated queued permits.

## Open correctness and acceptance work

Independent review found existing child panels that must receive this opt-in
boundary before the entire displayed surface is accepted:

- Workflow center fallback can obtain a shared controller after the displayed
  owner is cancelled. Propagate the same lifetime to the original request and
  retire only its captured request token/task/tails, never a later shared request.
- Workspace handles must compose the original source validator at handle
  issuance and every refresh, including existing precommit file/index validation.
  Join their actual operation bodies and preserve any already-published receipt.

The direct-pipeline source review explicitly reports
`CHILD_PROPAGATION_REQUIRED`; it is not blanket acceptance.
Review receipt:
`6a98dec3cec6367e67dc53a5692f9eb9ad76b46daf0c4c910ffb54e57dd87526`.

Semantic Apple compilation, these native tests, child propagation, and complete
original-host integration remain pending. Frozen product pins, native59 inputs,
the current Notebook acceptance candidates, and PRO-02 release ownership are
unchanged.

## Next implementation wave (not covered by the first syntax receipt)

The same lifetime now counts and joins existing async callback bodies without
creating a Task. Inline actions use this mechanism through their original final
publication and write-failure handling. Token-qualified child requests can
register their original synchronous revoker and retained drain; the original
owner exposes its already-existing invalidation tail for an exact post-cancel
capture that cannot cancel a newer request. Two focused tests were added, bringing
the written count to eleven. These successor edits remain UNCOMPILED/NOT_RUN.

Main/A/B/C and SDK Root plus three lanes joined exact six-path no-writer scope
at 2026-12-12 03:19 UTC (Main message 26f86005; SDK cf81f984). Workspace and workflow
implementation may now proceed in separate owned worktrees. Their integration
and actual Apple acceptance are still open.
