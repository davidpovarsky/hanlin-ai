# Installer bootstrap fix and continuous validation

The original SDK installer omitted the nested HanlinNativeScriptCoreSupport/Package.swift from its bootstrap checkout. The real Git regression reproduced the missing-manifest failure. The fix adds that existing manifest to the original bootstrap list and adds one regression method to the existing installer suite. It does not introduce a new installer, generator, dependency, or MiniApps registry.

The reviewed installer donor is 6315f47e8c49c544e35c591d1b8a98a9257cd377. Root integrated it as e959c3d227f2e078b1d9618e76f80221d9eac81f. The subsequent CI donor 47406eef24ddd939c6b2c276c5ab125080c6ca55 adds the original test_install module to the existing phase-one validation job. Root integrated that one-file change as fc3abfe2e70295a753463c5841559af0c791c2e6.

## Actual evidence

| Evidence cut | Actual result | Source and scope |
| --- | --- | --- |
| [Selected regression](selected-regression01/README.md) | Baseline 1 FAIL; candidate 1 PASS | The same authored method against the original and fixed installer inputs; original logs and failure are retained. |
| [Original installer suite](full14-merged-e959-01/README.md) | 14 PASS, 0 FAIL, 0 ERROR, 0 SKIP | One execution on nine source inputs from e959; 14.510 seconds in the raw unittest log. Original fixture generator and mocks remain. |
| [CI registration](ci-registration01/README.md) | Two existing validators PASS | One execution per selector with actual PyYAML 6.0.1; all eleven source inputs join the committed CI donor and Root integration. |

The selected regression is included in the fourteen-method suite. It is not a fifteenth unique method. The two CI source validators are separate executions and do not constitute a GitHub Actions run.

The [source integration receipt](Integration/SOURCE-INTEGRATION.json) joins all nine installer-suite inputs and eleven workflow-validator inputs to fc3abfe2. The [independent Root readback](Integration/ROOT-READBACK-CLOSURE.json) confirms the clean integration, unchanged protected worktrees, and the known merge process closure. The [review](Integration/ROOT-SOURCE-REVIEW.json) records the source decision, and the [provider terminal](Integration/PROVIDER-TERMINAL.json) preserves the actual merge outcome.

## CI behavior

The new step runs the existing Python unittest module under the existing ci_router or full-validation condition, after the original toolchain and logging setup. Its ten-minute step limit fits inside the existing sixty-minute job. The original installer methods, workflow permissions, events, caches, routing map and other jobs remain unchanged.

The preceding data-only Share preparation remains tied to its original e3fc input. A later real seven-product generation must bind the fixed source explicitly. This publication does not retag the earlier preparation or run that generation.

## Acceptance still open

The real seven-product Hanlin generation, SDK native Phase A, the eleven Share system UI methods, actual Shortcuts/Snippet continuation, physical-device acceptance and distribution remain unaccepted by this evidence. No new Apple build, archive, validation or TestFlight result is claimed here.

All historical receipts retain their original statuses and bytes. Their later acceptance is supplied by separately dated records, not by rewriting earlier evidence. This proof-only publication changes no production source beyond the already integrated installer and workflow commits.
