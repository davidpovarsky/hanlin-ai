# Original Host CI routing and current cohort admission

This change fixes two independent limitations in existing CI orchestration. It adds no Runtime, SDK packer, archive verifier or native acceptance shortcut.

## Portable shipping-documentation route

The existing build-runtime-bundle workflow gains an optional manual-only host_only_validation Boolean, defaultfalse. That mode runs the unchanged pinned-Node original prepare-runtime-host.sh and the unchanged all-three-engine shipping-documentation checker on Ubuntu within the original20-minute Host budget. It requires fresh producer output and preserves available source identities, raw logs, archive and installer receipts on failure. Job permissions are contents:read and checkout credentials are not persisted.

The original six jobs, reusable inputs, normal defaults and concurrency are preserved. The original planner is excluded in the new mode, dependent native jobs remain skipped, the assembler still requires a successful planner, and the publisher explicitly excludes the new mode. This route performs no native assembly or release publication.

## Current exact Host350 cohort

The original restore_host_proof importer now recognizes exactly350/349/0/1 only when the original110 Host test/fixture files plus package recipe reproduce5bccc357bad4ab425cd6db76b75896a2ded263a3b2e1376a101285bb0eab8dcf. Original153 and220 cohorts remain intact. All prerequisite-step, platform, artifact-digest, Node, source, SDK and archive checks remain mandatory.

The actual old E862 run is evidence of the current test cohort only. Its documentation prerequisite failed, so it remains ineligible for reuse. This does not permit importing Ubuntu Host proof into the existing Mac-only same-platform importer.

## Actual portable comparisons

Root executed the original selected classes in isolated small input trees with the same final test source for each baseline/candidate comparison:

| Comparison | Actual result |
| --- | --- |
| Host350 original importer | One selected case: expected unsupported-cohort assertion failure |
| Host350 candidate importer | All16 original-class methods PASS, including10 retained and6 new |
| Host-only original workflow | Existing case PASS; new case has expected missing-selector KeyError |
| Host-only candidate workflow | Both original-class methods PASS |

Actual result def81a46fa265355f717b08a995f6999abd42789 records natural terminals, no timeout, exact unchanged113+113+5+5 source inputs and empty temporary directories. The independent later readback7a42630996813457fc35a28e1c7af8090406c7e7 rechecked every input and the four PIDs/process groups twice. Independent peer648c697a4bdcba01b7e015ea000eac953c4e0853 joins all results and the durable bounded executor.

These are portable source/fixture tests. A genuine hosted full Host/shipping-documentation run is still required. No genuine reuse, native test, physical system surface, signing or release is accepted by this evidence.
