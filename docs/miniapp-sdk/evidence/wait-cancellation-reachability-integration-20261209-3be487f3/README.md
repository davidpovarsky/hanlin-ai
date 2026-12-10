# Legacy Wait cancellation and original reachability refresh

Integrated product commit: 7c2454c971953e31fa08090cbcec19e534f13123.
Parents: documentation child 1d2b5a48faa0d927bf5484e6e2ae539fe5883e40
and reviewed Wait donor 79033c4ff9715d5f3a87acd93fe598d46668a525.

The existing Wait intent now preserves the cancellation contract by throwing
CancellationError for a stored cancelled invocation. Its original public
metadata, foreground behavior, invocation identity, success decoding, expiry,
Task cancellation check and polling remain unchanged. The test file contains
10 methods / 19 authored cases, all NOT_RUN on Apple for this candidate.

The two original reachability commands ran naturally on this exact integrated
commit at 17:16:38–17:17:19 UTC on 2026-12-09. Both returned zero without a
timeout or signal. The original 5 GiB disk / 1 GiB available-memory and 60/5/2
process controls were preserved. The result has 100 canonical Host-runtime
cells with every prior state and qualification unchanged. Only sourceCommit
changes in JSON and the corresponding Markdown line. All 104 source hashes
and both inventory documents remain exact to the earlier four-command audit
on be486ad2968add681ac046271069589c5d3cc447; inventory was not rerun.

The original runner's single post-wait checks and Root's separate two
observations of the same two PID/PGID pairs are retained distinctly. Neither
asserts arbitrary-descendant or global-host closure.

The ordinary merge completed before its original verification job failed on
an absent physical file in the exact-file sparse checkout. All 67 incoming
paths were skip-worktree. That failed job remains failed. A separate successful
materialization appended 161 explicit paths to the existing 680 patterns,
preserved the common configuration, and verified all 67 donor and 98 preceding
documentation paths physically and in Git. No merge was replayed.

A different older worktree has 31 additional tracked missing paths. Its actor,
mechanism and authorization remain unresolved. Original failures, exact delta
and independent worktree-separation proof were retained by the preceding
documentation commit. This cohort adds the final read-only review and keeps
the current WCI HEAD/status/index/HEAD-file/.git/branch-ref identities unchanged.
No repair or reclaimed-space credit is inferred.

Peer reviews and original raw evidence are preserved. MediaReplay's 16 native
UI methods, the standalone SDK's pending Apple gates, Share from Shortcuts,
interactive Snippets and physical-device acceptance remain unqualified here.
The existing SDK, runtime, shared catalog and invocation store are reused;
no new engine, dependency lock, signing or release action is introduced.

The new documentation child and any later independent source correction must
retain their own provenance; this result does not claim that future code was
executed or that its sourceCommit was recorded by this earlier audit.
