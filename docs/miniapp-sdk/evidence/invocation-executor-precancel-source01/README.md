# Invocation executor pre-cancel admission

Source-only proposal for two existing paths in `davidpovarsky/hanlin-ai`.

Fixed source: a8248fa73d38faabc5b5d02cd4ba569c20823a2d. Root consumer 7e9605655f7ecbf7aaa63c6a91e96c030e734302 was directly read and has both same preimages. Root owns source composition and all future execution.

The two public executor entrypoints currently reach the original store claim/enqueue before observing caller cancellation. The private handler's first check occurs after that durable admission. The proposal adds one `try Task.checkCancellation()` at the start of each public overload, before active lookup or claim. The complete 4170-byte private execution/handler-result tail is unchanged. Calls whose task is already cancelled now throw before touching the executor's active table or store; calls that pass the checkpoint retain the original behavior. This is not an atomic cancellation/claim transaction, rollback, or fabricated terminal cancellation.

The existing queue suite is preserved as an exact 31227-byte prefix. A 3329-byte same-file extension adds one method with two Boolean argument cases, using the existing private fixture functions and the suite's deterministic self-cancel pattern. It checks absence or exact preservation of the selected record, receipt and command, an unchanged sibling record, no handler call, an uncancelled same-ID retry, and an unchanged terminal retry without handler replay. There are 25 methods / 29 declared source cases in the resulting suite; the original 24 / 27 are preserved. These are source counts, not discovered or executed test results.

## Evidence and limits

- Two product insertions add 74 bytes; all original production bytes remain in order.
- Two complete source reversals and the strict three-hunk patch were checked in JavaScript as metadata operations. Product Swift was not imported, parsed by a compiler, compiled or executed.
- The existing workflow/package route is recorded in TEST-PLAN.json. Its focused filter must be joined to actual discovery by Root; this packet does not dispatch it or establish an available runner.
- Baseline and candidate are both NOT_RUN. The expected baseline distinction is source-derived; no failure count or runtime result is invented.
- No host, source worktree, ref, tree or commit changes occurred. Immutable blobs are the deliverable.

The existing cancellation-intent guard and preserved queue, store and handler-outcome sources are pinned in READSET.json. Ownership was checked with Source and Presentation; neither has an overlapping writer. Presentation is the independent source reviewer.
