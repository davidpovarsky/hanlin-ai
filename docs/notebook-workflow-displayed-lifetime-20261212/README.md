# Original workflow displayed-lifetime integration

Status: source candidate; compilation and native execution NOT_RUN.

## Source and integration ownership

This isolated child is based on Hanlin `8f1a87b73abe2fb700b4926447b3481a5b6b834d`.
It changes only the original workflow view, workflow center, conversation controller,
one new test file, and this evidence directory. It does not change Notebook current24,
the original runtime/store, dependency pins, or existing tests.

Required original producer successors:

- Root `37f456e0eba593e1d26e29c6060e7f67a76fb8c7`, through `19445fd`:
  exact-message `HanlinAppRichPresentation.captureSnapshotWritesForDrain(for:conversation:)`.
- Workspace owner `0b37105c479991aa072c9e301a0e31d49f62ab54`, through `f5c6c8f`:
  original recorded-run Browser initializer with optional `lifetime:`.
- Root must pass its actual `conversationLifetime` from the original ChatView into
  `HanlinAgentWorkflowRunsView`. This child does not edit ChatView or create a default owner.

These are composition dependencies, not SDK repins or acceptance claims.

## Resulting behavior

The optional lifetime qualifies the actual displayed root while each workflow
retains its original target conversation, saved profile, canonical Session, store,
controller, and workflow identities. A supplied live ChatView owner must match
the originating root; a recorded child target uses its original non-live route.
Omitting the lifetime retains the existing legacy route.

The view keys center reuse to the profile and lifetime object identity. Terminal
invalidation refreshes the same center to close actions; transient presentation
changes do not invalidate or recreate the owner. Start, control, recorded-copy,
export, approval and workspace-link paths carry or validate that same source.

Each original controller request captures its original begin token and existing
task. Its synchronous terminal revoker stops only that token, captures the SAME
owner invalidation tail and API producer before mutable references disappear,
and retains the original projection, diagnostics and optional metadata tasks.
A late predecessor never calls global stop or reselects the owner's current task.

The original request task joins those captured tails after its original perform
body, including the existing projection failure check and exact rich snapshot
joins. Initial snapshot capture occurs immediately after the original
`state(for: assistant, ...)` call. Stop captures after the original synchronous
cancel/projection publication, and normal completion captures before a new
request can enter. All three use the exact group-begin message and conversation,
not the presentation's sticky global failure or a successor's mutable queue.
The headless controller retains this private store internally; it does not
publish a renderer callback. Root's displayed ChatView callback retirement is a
separate original owner boundary.

Center control tracks the full existing async body, including original result
receipt handling. Center start captures its controller token before any
reentrant lifetime validator; failed registration can stop only that token.
Retirement references are released only after their actual original tasks have
completed. No additional producer task, session, runtime, store, or permission
is created by the lifetime references.

## Errors and effect receipts

Exact save errors, projection persistence failures, captured snapshot failures,
and original owner-drain failures are preserved without error-code suppression.
The first failure survives later successful work.

An ordinary original admission refusal, invalid profile/controller input, or
expected cancellation is not evidence of a failed write. The operation-error
classifier retains explicit unresolved/store/record/storage errors; an original
`HanlinAgentHostOperationFailure` retains uncertain or confirmed-committed
effects while a proven not-dispatched/confirmed-no-effect failure does not
poison terminal drainage. Unknown original operation failures remain conservative.

The classifier cannot erase a separately captured actual writer failure, even
when that writer's concrete error is `staleContext`. No post-await check discards
an already returned original effect receipt. Optional automatic metadata keeps
its original nonfatal policy; its actual task is retained and joined.

## New native test source

The new file contains nine distinct Swift Testing methods. Its fixture uses the
existing registered application context, original schema and saved agent/profile,
the real original controller/Host workflow, and a deterministic assign step.
Provider metadata is an owned fixture row; no model request or fabricated Session
is used. Every fixture owns and removes only its own rows.

| Method | Required observation |
| --- | --- |
| unmountedOrRetiredSourceCannotCreateAStandaloneConversation | No original conversation/controller is created by a rejected source. |
| originalChildTargetKeepsItsOwnConversationAndCanonicalWorkflow | Actual child admission and stored completed workflow retain the child target, not the displayed parent. |
| oldRequestRetirementCannotCancelAReplacementOnTheSameController | Synchronous retirement plus a genuine late old-token stop leaves the new original request successful; old drain succeeds. |
| reentrantCenterRegistrationFailureStopsOnlyItsCapturedOriginalToken | A validator starts a replacement between begin and center registration; cleanup cannot select the successor. |
| actualOriginalProjectionWriteFailureSurvivesCompletionAndTerminalDrain | A changed owned-row inverse causes the actual original conditional writer to reject; the inverse is restored, but repeated terminal joins retain that writer failure. |
| ordinaryAdmissionRefusalDoesNotBecomeATerminalWriteFailure | Original invalidArguments refusal is reported to the stream while terminal joins succeed. |
| terminalBeforeOriginalTaskEntryStillJoinsThatTaskAndDoesNotDispatch | Same-actor cancellation before the original task enters produces no admission or message, and joins the real task. |
| closedPanelRejectsControlAndExportWithoutRewritingOriginalReceipts | A closed panel cannot dispatch a new control or export; persisted receipt bytes stay exact. |
| rootOwnerCheckDoesNotRetargetARecordedWorkflowChild | Wrong live-root/owner bindings refuse while genuine recorded-target authority remains separate. |

These tests are NOT_RUN. They do not establish native UI, media59, external
provider, current24, release, or full Application acceptance.

## Source verification performed

- Exact base and four-path source scope were checked.
- `git diff --cached --check` passed.
- The nine method names are unique; no existing test file is modified.
- The original generated projects, dependency locks and runtime sources outside
  the three owned paths remain unchanged in this child.
- Native compilation, execution, and final source composition are still required.

Exact candidate hashes and patch identity are recorded in SOURCE-BINDING.json.
No Mac job, cache allocation, device, or GUI operation was performed for this child.
