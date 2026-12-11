# Public metadata diagnostics

This leaf records only bounded public PID, parent, group, command name,
precise birth and resource-start scalars on the existing failure branches.
It preserves the original predicates, graph, ownership and deadlines.
The payload follows the original oneshot/warm exception protocol into the
per-attempt and final failure receipts. No diagnostic-only test rerun or Mac
native execution was performed. The parent independently reviewed5fbda496.

Actual Mac1-04 evidence af46511bd remains unchanged. Its generic3173 failure
did not record the compared fields; this change cannot retrospectively
classify that process or establish the exact cause of its failure.
