# Invocation result after cancellation — original executor regression

The original executor could discard the successful typed result of a handler that had already entered, performed its real file write and received a cancellation request. The throwing task group correctly drained that handler, but its monitor cancellation selected the cancelled receipt even when the actual handler returned success.

The existing executor now records a successful handler return per execution. Only a CancellationError after the task group has drained can recover that result; the original store still validates the value and fenced lease before publishing it. Deadline, trusted admission error and other error branches remain unchanged.

| Phase | Actual result | Selection |
| --- | --- | --- |
| Baseline | 1 failed parameterized function / 2 failed cases; 1 passed deadline control | Frozen new 2 functions / 3 cases |
| Candidate | 4 functions / 5 cases passed | The same new cases plus 2 unchanged original cancellation/queued-expiry controls |

Both separately queued and owned admission paths prove handler entry, a real binary file write, actual cancellation delivery, no premature terminal receipt, successful typed result, cold reopen and no replay. The distinct deadline control remains expired after the actual handler drains. This does not establish every possible simultaneous deadline/cancellation ordering.

The Mac2 carrier links the complete original Platform package and six pinned checkouts. All 493 source rows were joined to Git for both phases, and all 497 input rows stayed equal before and after each command. Only HanlinInvocationExecutor.swift differs across phases. The complete original queue-test file and the new frozen test source are unchanged. No fake dependency module or repeated historical suite was used.

RAW.json.gz.base64 holds 33 exact original source, environment, command, input and log members. SOURCE-GIT-JOIN.json maps every copied source to its immutable revision/blob/hash. PROVENANCE-MEMBERSHIP.json records this leaf's actual native16, ScriptWidget41 and Node/SDK input membership; it does not assert full candidate binary applicability.

This is real Foundation/store/executor/filesystem and cooperative Task behavior. App Intent delivery, active native engines, iOS AppGroup/system/UI/device and release acceptance remain separate. No SDK producer, native artifact build, upload or Widget cohort was repeated.
