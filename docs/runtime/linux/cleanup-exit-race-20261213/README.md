# Child exit during owned cleanup

Original source under test: d17de02eb04eca31a0170629ddc1d964f1317d31. Publication preserves the intervening fixed Git archive-source profile from 0584d931.

A child can exit after `poll()` reports it running and before `killpg()` executes. In the original BaseException cleanup, ProcessLookupError replaced the original start/receipt error and skipped the bounded `wait(timeout=5)`. Catch only that expected already-gone signal error, then retain the original wait and re-raise behavior. Other signal/wait failures are unchanged.

A new deterministic mocked regression failed once on the published baseline: original-error identity was false and no wait was called. The new regression and two directly affected existing invoke failure contracts then passed on the candidate (GREEN3, no failures/errors/skips). Avner independently verified all 27 handoff files, exact diff and raw receipts without executing tests again.

This is SOURCE/control-flow PASS using a deterministic mock of the exit-between-poll-and-signal case. It does not prove physical race scheduling, guest execution, app/native/physical acceptance or TestFlight. The earlier two-real-child proof is retained for its original receipt-failure scope, not relabeled as this race proof. Original source custody remains 243/266 and G0/G1/G6 remain open.

Original Darwin/APFS controls bundle remains frozen at d17de02 and is not changed or claimed executed here.
