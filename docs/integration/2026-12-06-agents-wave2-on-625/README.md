# Prepared next wave: MiniApps and workflow graph on625

## State and source binding

The source integration is ready for review at **149fe081e399c7ebf3fa18d2a5733a102edffefe**, tree **3c854f563197e151392aed3c5751a6256826020a**. Its two parents are the frozen first-release source **625821495e5f8180714e30aad8f48d9b353d02cc** and the preserved future source **f46a2ebf1406e99036fa8121a7796d531730c91d**. The branch is `hanlin/agents-wave2-integration-62582149-7d404929`.

This is an isolated next-wave candidate on Scaleway Mac1. The active first-release checkout, its caches, and its UI/native lanes were not changed. Current App compilation, Host assembly and product acceptance for this candidate are **NOT_RUN**. No TestFlight or whole-task completion is claimed.

Native Git merge-tree and the actual merge were clean. The candidate retains all19 future product/test/resource blobs exactly as recorded atf46. Five older Host rollback-fixture repairs were already present in625; no duplicate repair was applied. The current baseline's later host-bootstrap diagnostic remains intact.

## Included work

- Original Node package operation presentation retains the existing operation owner through install/probe/cancel transitions.
- Standalone HanlinMiniApps Studio gains the preserved NativeValues editor using the original SDK schema/value model, structured authoring contract and draft owner.
- The original workflow Library and StepEditor gain the recovered graph projection/view and guarded live bindings. The existing Definition DTO, dispatcher, scheduler, store and validation remain the authorities.
- Original English/Hebrew localization resources accompany the new editor and graph. Their source coverage does not establish rendered RTL or native layout behavior.

Studio remains in standalone **HanlinMiniApps**. This candidate does not move it into HanlinAI or introduce another runtime engine.

The exact19 paths, hashes and historical12-commit mapping are in `INTEGRATION.json`.

## Canonical source membership

The original `Scripts/SDK/generate_manifest.py` and `Scripts/SDK/update_project.py` were run, followed by both original `--check` modes. All four commands passed. The generated diff is restricted to:

| Generated output | Exact change |
| --- | --- |
| `Package.swift` | Three application source entries |
| `docs/agent-sdk/unified-package-manifest.json` | Application source count755→758 |
| `AI_HLY.xcodeproj/project.pbxproj` | The same three executable-exclusion entries |

New original application sources:

- `Downstream/Agents/HanlinWorkflowGraphProjection.swift`
- `Downstream/Agents/HanlinWorkflowGraphView.swift`
- `Downstream/RuntimeCore/UI/NodePackageOperationPresentation.swift`

Existing synchronized MiniApps/test groups and the original localization resource rule cover the other additions. No dependency pin, new product, `application_products.json` change or duplicate PBX source record was needed.

The metadata-only generator run did not build or test an App. Its surrounding review script initially stopped after all four successful commands because its PBX whitespace normalizer was wrong. The exact generated delta was already correct; the verification was corrected without rerunning generators or changing product source. That failed review receipt remains retained.

## Historical evidence and its limits

The68 historical raw proof documents remain recoverable from the preservedf46 parent and original evidence directory. They are not copied into this candidate's current tree. To inspect one, use `git show f46a2ebf1406e99036fa8121a7796d531730c91d:<recorded-path>`; the exact receipt paths and SHA256 values are in `INTEGRATION.json`.

| Original proof | Historical passed invocations | Source inputs identical in this candidate | Qualification limit |
| --- | ---: | ---: | --- |
| Node presentation |32|2/2|Component proof only|
| NativeValues Swift |64|5/5|Original value/consumer boundary; actual Studio pending|
| Workflow projection |42|55/55|Projection/module inputs; actual graph UI pending|
| Actual original SDK Node |7|114/115|The sole changed closure file is the baseline's retained host-bootstrap assertion diagnostic|
| Actual original SDK Swift consumer |5|4/4|Five invocations across original and corrected focused runs; not a new all-green suite|

These passes were not rerun. This preparation established source equivalence, not current native qualification. Combining the separate AGENT10 Core branch later changes part of the original module closure and requires an impact review before reusing those component results.

The new Host modules must be prepared by the **original Host producer under locked Node24.5.0**, with actual source, SDK and native fingerprints. The previous prepared ZIP cannot represent the changed `.mjs` source. No alternate compiler, SDK, packer or runtime was introduced.

## Product acceptance still required

The integration owner should bind all subsequent receipts to the exact assembled source and original prepared inputs, then qualify:

1. Original Node install/probe/cancel ownership, package isolation, return-to-catalog and external-modal lifetime.
2. Actual standalone Studio NativeValues Apply/save/cancel, branch/unit meaning, stale draft owner and dynamic-reference protection through the original shared schema/value contract.
3. Actual workflow graph navigation and editing, nested-editor freshness, original validation/save/import/export and execution.
4. English/Hebrew, RTL, Dynamic Type, keyboard/draft preservation and window resizing in the original App products.
5. The original relevant App/Host/unit/UI gates and release requirements after final assembly.

Existing actual App drivers can be reused; they cover only their declared boundaries and do not replace the remaining Studio/graph acceptance:

- `MiniAppsNativeScriptPackageWindowUITests/testDifferentPackagesKeepModulesResourcesAndCallbacksWhenCompletingInReverseOrder()`
- `MiniAppsNativeScriptPackageWindowUITests/testCancellingOnePackageKeepsOtherPackageAndItsPreparedCallbackAlive()`
- `MiniAppsNativeScriptPackageWindowUITests/testReturningToCatalogKeepsPendingRequestInExistingRootWindow()`
- `MiniAppsExternalModalLifetimeUITests/testExternalInvocationSurvivesNestedFullScreenModal()`

No App build, simulator, test, physical device or live-provider execution was performed by this source-preparation task.

## Exact Asana mapping

| Task | Candidate contribution | Remaining task scope |
| --- | --- | --- |
| W4 `1221078484607767` (parent`1221078279485730`) | Original Node presentation and standalone Studio NativeValues/structured authoring | Actual Studio/runtime/bridge acceptance, engine matrix, original import/run, persisted state/actions/invalid input/host isolation, five generated demo classes and native visual/performance evidence |
| AGENT04 `1221038509373836` (parent`1221038420226416`) | Recovered graph projection/view and guarded original editor hooks | Actual UI, saved/reused/versioned execution, branch/parallel/loop/subflows, cancellation/resume/checkpoints, document→OCR→specialist→review→PDF/document→file/CloudKit and UI/tool/SDK routes |

Both tasks were open with no Asana assignee in the bounded task reads. Ownership here refers to agent work, not a changed Asana assignee. Formal dependency edges were not returned by those reads; the dependencies above come from task notes and source boundaries. Neither whole task can be closed from these component receipts.

Core's retained-revision authority work is separately owned by `/root/handoff_mail` in its own13-path candidate. It has no path overlap with this19-path intake; final combined-source acceptance remains required. Root owns final integration and native release, with the UI owner providing independent actual visual review.

The isolated SDK UI Lab13 (`1221195849791631`, source`595530cbb8e131e58bb667418a6f4d8870968dc9`) and later ShareCompact task`1221196545910356` are intentionally outside this exact scope, following the parent's02:57 Asana update. Their source was not fetched or merged.

## Integration recipe after the first release

1. Preserve the actual released SHA and the current first-release proof. Use a separately owned Mac integration checkout.
2. If the released source remains625, this branch is its descendant and can be reviewed for a fast-forward. If it advances, first run native `git merge-tree --write-tree <actual-released-sha> <candidate-head>` and inspect any real overlap. Do not assume this candidate's exact tree or758 count applies to a different base.
3. Preserve both source histories. Review the exact product delta and canonical generator outputs; do not copy the old68 raw proof documents into a new product commit.
4. If final assembly changes source membership, rerun only the original generators and review their actual delta. Preserve existing dependency pins and product boundaries.
5. Prepare original Host/native inputs against the assembled commit, then run the relevant genuine App/unit/UI gates with one owner per lane and measured Mac capacity.
6. Archive, sign and upload a later TestFlight build only after that wave's required qualification passes.

The complete deliverable is this source branch plus the small manifest. Detailed machine receipts and the317192-byte code patch are retained at `/Users/m1/builds/hanlin-agents-wave2-integration-7d404929/evidence`; the source patch SHA256 is `f9b54e349a295cf8c02e60231a48ce604f53ae4b9cc964b382f1ed491d1757d9`.
