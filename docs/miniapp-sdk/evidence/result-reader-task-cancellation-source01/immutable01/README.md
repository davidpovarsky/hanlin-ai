# Cancelled invocation-result reader — one original test

This source-only change adds exactly one method to HanlinGetInvocationResultTests.swift on combined base9d0a2ba436fbe0bc39bb95ffee00b9746e70bef5. All11,525 original bytes, seven methods, original assertions and helpers are preserved through one exact insertion inverse. There is no production change.

The method creates two succeeded invocations through the original store. A child Task cancels itself with the existing withUnsafeCurrentTask pattern before calling the real synchronous result reader. It requires CancellationError; a normal return records an issue, and unrelated errors are not swallowed. Complete canonical receipts and exact record bytes are compared before/after cancellation and after uncancelled exact-ID reads of both distinct results.

The unstructured child deliberately isolates cancellation from the test's parent Task; Task<Void, Error> does not transfer IntentFile across the task boundary. No sleep, scheduling race, fake store, lifecycle setter or new cancellation check is introduced.

All8 methods/15 expanded authored cases are NOT_RUN in this cut. No compiler, test harness, generator, Mac or native command ran. This is a coverage addition for already-implemented behavior, not a reproduced production defect. It does not establish cancellation timing during conversion.

The only changed path is outside the frozen A2UI837, authored14 and standalone SDK44 vectors. The sparse worktree materializes only this test. Root's original5GiB heavy-audit disk gate remains unchanged and no gated command ran. Metadata creation used about4.9MiB of Git storage; the observed Git child maximum RSS76,890,112B exceeded the initial64MiB forecast and is explicitly preserved in RESOURCE-FOOTPRINT.json.

Source and Root review are pending. No commit or push has occurred.
