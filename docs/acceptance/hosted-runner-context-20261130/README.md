# Exact runner-context placement correction

The original migration dispatch made one POST and received HTTP 422 because runner.environment appeared in the migration job environment. No run was accepted or bound; the immutable original attempt retains its null parsed status alongside the raw 422 response.

This proposed descendant of published e542 changes one workflow file. It removes that expression from job environment and places the same expression in the environment of the sole actual migration execution step. The early release-only path never reads this variable. The execution path still requires the actual value and records it in its environment evidence; no hosted value or fallback is substituted.

All shell run blocks, actions, selectors, job conditions, runner selection, timeouts, product/test source, migration release, and six infrastructure inputs remain exact. The whole workflow forward/inverse and consumer closure are retained.

This packet is source-only. The runtime scripts, 24 Completion controls, 20 NativeScript controls and whole52 compiler evidence are not rerun. No new Git, API, native, or dispatch operation is authorized by this proposal. A separately reviewed source publication and fresh exact dispatch admission remain required.
