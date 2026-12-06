# Original full UI cohort execution controls

The original Release application runner accepts an optional complete cohort permutation and an optional stop-after-nonpassing-cohort policy. The intended next invocation adds:

    --cohort-order iPad-en,iPhone-en,iPad-he,iPhone-he --fail-fast-cohorts

The order must include each frozen cohort exactly once. It cannot select or omit cases, add an unknown cohort, duplicate a cohort, or mutate the frozen plan. The default behavior keeps the original order and continues through all cohorts.

Before the build, cohort-execution.json records every original cohort and selector as NOT_RUN. After each actual cohort's existing log collection and shutdown, the unchanged raw-evidence summarizer decides whether all its original obligations passed. A failure, skipped/unproven/missing case, process/provenance error, or recording failure stops subsequent cohorts when the option is enabled. Remaining rows stay NOT_RUN. This also handles the existing recording-start failure/continue path.

The existing full gate.verify still runs with the entire unchanged plan whenever its original prerequisites allow it; the original recording failure gate remains earlier. Neither this ledger nor execution order can satisfy missing obligations. Actual raw xcresult, source/build/device identities, screenshots, coverage and visual review remain authoritative. gate.py, execution.py, contract.json, native command AST, all preexisting run_app functions except main, and all UI assertions remain unchanged.

## Validation

Twelve new Python control methods passed, including all24 complete permutations and the full28-obligation synthetic control plan. A thirteenth integrated dispatch method exercises both native-command failure and recording-start failure through main, verifies original cleanup runs before the checkpoint, verifies exact original selectors, and verifies only iPad-en is started. This method passed after correcting its test harness to resolve macOS /var paths and honor the existing recording failure gate. The prior harness failures are retained as control evidence.

The final record reuses the exact unchanged12-method source hash and records the one integrated method's two scenarios. These are Python scheduling controls; zero native UI tests executed. A read-only application of the new ordering function to the retained original e414 plan confirms all28 real selectors and all four cohorts remain identical.

This change does not make any existing failed UI evidence acceptable. The next actual native matrix must use the newly frozen integrated source and the original full acceptance gate.

Raw test logs retain their exact original bytes, including the unittest progress-line trailing space in the failed harness attempt; source and JSON whitespace checks pass.
