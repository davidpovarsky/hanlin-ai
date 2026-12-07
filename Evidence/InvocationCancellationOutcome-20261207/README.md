# Invocation cancellation outcome preservation

Status: source reviewed; native execution of this patch is pending.

## Reproduced problem

The real system Share qualification at baseline eb540223bd32aa56838462f04043d565c819df49 produced a filesystem error from the original native presentation cancellation path (NSCocoaErrorDomain 512), while the original invocation executor persisted a cancelled receipt. The cancellation monitor had already won the task group; draining the handler did not recover its actual error because the existing private holder retained successes only. Baseline fixture invocation: F83B6921-89FD-44EF-BF3F-06A38337F017. Raw device evidence remains owned by the Share lane and will be attached with its complete qualification report.

## Change

The original private handler-result actor now retains Result<HanlinValue, any Error>. Only the existing CancellationError catch, after the group has drained, recovers that outcome. Generic errors flow through the existing failed/actionFailed mapper, typed dispatch errors preserve their original mapping, successful committed values remain successful, and cancellation remains cancellation. No persisted error description, public API, receipt schema, queue, renderer or alternate runtime was introduced.

The original deadline and stale-lease paths retain their existing priority and ownership fencing. This change does not make a failed filesystem write succeed and does not change cooperative cancellation into forcible termination.

## Verification scope

- Hash-bound independent source review: SOURCE-PEER-REVIEW.json.
- The original two successful-handler parameter cases and one deadline case are retained byte-for-byte.
- Eight new parameter cases force the monitor to cancel a blocked actual handler before releasing it into a real filesystem failure, dispatch error, cancellation, or trusted not-started result, for both queued and owned admission.
- Proposed assertions cover the pre-drain running receipt, original status/error mapping, lease clearing, attempt count, cold readback, no replay, unchanged file data and absence of private error paths in persisted receipts.
- Native compilation and execution of all eleven cases: NOT_RUN at this commit.
- Real extension terminal-winner probes on this exact patch: NOT_RUN at this commit.
- No baseline or prior candidate test counts are attributed to this patch.
