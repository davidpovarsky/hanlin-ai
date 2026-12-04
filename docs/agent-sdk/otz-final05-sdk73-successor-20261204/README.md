# Original SDK73 successor: selected SQLite source and canonical generation

This packet preserves the source decision and actual validation used by OTZ-FINAL-05. It does not declare a complete application or SDK release.

## Selected source

Original owner transfer: Asana 1220542414733348, story 1221154458915180. Selected original commit 0916bcd57fb0853324e9f096f477674bd7935bf3. The ordinary revert of the temporary Clang alternative and attributed cherry-pick remain in history.

The selected four-file delta retains the original CSQLite systemLibrary and pkgConfig sqlite3, limits two CSQLite dependencies to Linux and Windows, and imports SQLite3 on Darwin in three original source/test files. Only that delta was applied to SDK73 bodies. Later persistence/cutover logic from the owner's newer parent was not transplanted.

Local17d3f557487fade67078358f7868a2570ba8d9e3 and public36800eb11b6a30c15b133c338607256e1b46131a share tree3f43eedaf47b7d5e51eeb45b54646ce1017f14e2. See SQLITE-OWNER-SELECTION.json.

## Actual canonical generation

The unchanged original Scripts/SDK/generate_manifest.py and --check ran for the selected source in job e603b526c288. Both exited zero in12.419495 and4.580726 seconds. All873 materialized inputs were unchanged. The graph remains56products/127targets/643applicationSwift/26packageInputs/4retainedPackages.

Exactly two root Package.swift dependency conditions and one package-manifest input hash changed. Independent review reversed the conditions to recover the entire prior Package.swift and compared the complete JSON. No alternate generator or relaxed guard.

Generated local95a0591f00062d408e72e8df2be4e0b767fbd042/public70fd17a9a539ee6a98b0ff5c7b17b78b291cd097 share treee07da1e8db6476673d7c71dc39a50adc207de18b. Actual receipts, full873input inventory, preimages and raw outputs are preserved.

## Original native evidence: scope limits

Original owner0916 Xcode27B52/Swift6.4.2 evidence contains7methods/9expandedCases and direct/transitive Simulator frameworks arm64+x86_64 linked to systemSQLite. Exact raw logs, PIFs, fixture sources and custody are retained unchanged.

That proof includes a later execution-incarnation test absent from SDK73. It is NOT nine-case execution of this composed successor. Both minimal baseline builds passed; it does NOT reproduce or prove resolution of the full application's prior PIF failure. FullApp and selected14 native qualification remain required.

Temporary Clang alternative actual30 proof is publiced7865b9d087f02242e3655d3b09ddd01795ad64 and remains UNSELECTED. No30 result is credited to0916.

## Original producer and release gates

The sole original MiniApps workflow supports explicit opt-in sdk_native_locked_inputs, preserving default behavior. It uses the existing verifier before and after preparation and against the exported catalog. Original signing, source, native25 and publisher gates remain intact.

Sibling otz-final05-miniapps-locked-inputs-20261204 evidence contains actual6routing source-controls and the original failed producer's raw source-drift artifact. Those are not native producer/catalog acceptance. Original MiniApps owner is reconciling its focused test and native API metadata with the accepted Guide generator before final source freeze; no producer was dispatched by this packet.

A successful original producer and immutable full catalog must precede current-consumer install/verify-source. Distribution commit identity, same-revision MiniApps Simulator proof, host/Kit graph, native UI and completeApp release retain their original gates. MAIN_SESSION/UD-G7 remains sole archive/upload owner. No TestFlight claim.
