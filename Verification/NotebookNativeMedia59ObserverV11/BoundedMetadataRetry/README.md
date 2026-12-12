# Bounded retry within the existing LIVE deadline

This is an observer infrastructure correction, not native59 or MiniApps acceptance.

## Actual failure and source boundary

Original native59 attempt11 completed with RESOURCE_ABORT and zero test starts.
Its exact RESULT is20716bf0 and independent physical FULL is58b46af8. All82 raw
files (1,686,343 bytes) were archived and independently restored with exact file
hashes, lengths and modes. The raw archive and full receipts are retained here.

PID4919 had no precise identity in any of the30 accepted owned samples. Its
TASKALLINFO call returned the original zero/ESRCH classification, but the
unremembered-child path immediately rethrew before absence verification. The
failed census row was not retained. An ordinary exit, precise PID reuse and
product defect are therefore not established. No collector exception is
broadened and no unknown PID is silently omitted.

The completed warm semantic RETRY took4.234688 seconds, leaving3.688686 seconds
of the same absolute eight-second sample deadline. The old operational-five
profile required a full next five seconds plus the original one-second backoff,
so no retry was attempted.

## Change

Only a completed warm semantic RETRY can enable the new cap, and only in the
explicit operational-five profile. The same original worker receives the next
fresh sequence after its prior complete response and serial-guard release.
After the unchanged one-second backoff and current phase/request construction,
the request deadline is the earlier of its normal five-second deadline and the
caller's existing absolute LIVE deadline.

The collector, full graph, PID/birth/resource identity checks, original ownership
selection, exact framing/token/sequence/child-PID validation and mandatory final
deadline check remain unchanged. Timeout/error still closes and reaps only the
exact owned direct child. Unclosed custody remains fatal. No partial census,
cached sample, unknown PID omission, deadline extension or overlapping worker is
introduced.

First requests, ordinary metadata errors, timeout retries, default-three calls
and the original three-second birth bootstrap retain their existing behavior.
The original one-second backoff, four metadata attempts, outer eight-second
freshness and first-LIVE ten-second boundary remain. The original native59
source,59 invocations/assertions,900-second whole/300-second case limits,
five-GiB physical allocation,three-GiB NEW and eight-GiB disk gate are untouched.

Completed and failed capped requests report their effective budget explicitly,
alongside the configured five-second profile. Diagnostic sanitization retains
that distinction. An already expired cap can report an effective zero budget;
it fails before dispatch and never produces an accepted sample.

## Actual qualification

The new real transport/controller regression failed on unchanged published2cc,
with the expected unremembered-PID semantic transition and refusal to retry.
After the correction,53 distinct focused unittest methods passed in29.663
seconds:10 new controls and43 original affected controls. There were zero
failures, errors or skips. No passed test was repeated.

The real second-sequence case completed in5.433 seconds, using the same worker
and a2.672-second remaining cap, with a complete frame larger than26KB and a
new full collector pass. The original one-second backoff and phase reread are
observed. Repeated unknown metadata still exhausts four complete attempts
without an accepted sample. Real timeout controls prove owned-child reap,
unrelated controlled-child survival and that a caller cap30 seconds away cannot
extend the original five-second request. Original default-three, bootstrap,
frame identity, timeout classification and LIVE freshness controls passed.

QUALIFICATION01-RECONCILED.json contains all53 exact case IDs and points to the
untouched raw log. The initial receipt's passLines48 counts only single-line
unittest output; five cases print structured diagnostics before standalone
ok. The reconciliation proves all53 outcomes without another execution.

These are portable original transport/controller controls. The public process
metadata in the tests uses the existing controlled FakePublicProc fixture;
Darwin/libproc, simulator and native product acceptance are not claimed.
Native59 attempt12 is not authorized or executed by this source publication.

## Review and publication

Source candidate3848e235 changes only the original worker request and four
observer functions. The other81 function/method definitions and all19 existing
test files remain byte-identical. The new test file is2a4444c4.
Independent root review is pending at this source/evidence handoff. A later
review receipt or successor must preserve any findings and the exact source
binding. Canonical native11 source and raw remain immutable.
