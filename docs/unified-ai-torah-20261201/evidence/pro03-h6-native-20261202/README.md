# H6 native component evidence — 2 December 2026

This packet records the bounded H6 component qualification for program source `9018d5dbee4b91debd4665e694b3baf971819a5e`. The four component trees are identical to the actual native input `3f84bb30383b1882b890b1a10031a68527a73c1c`. It preserves the failed predecessor, the two source fixes, exact current-source native results, and the separately reviewed reuse of unchanged individual test observations.

**Scoped result: 83 methods /96 cases qualified**, comprising 65 fresh native methods /74 cases and 18 reused methods /22 cases. All five fresh cohorts passed with zero failures or skips. The failed predecessor remains recorded separately. All three terminal archives have verified encrypted offload and fresh restore receipts.

## What the evidence covers

| Cohort | Methods | Cases | Evidence basis |
|---|---:|---:|---|
| Corrected SDK focused cohort | 12 | 18 | [Fresh native audit](sdk12-3f84/runtime/AUDIT.json) |
| SDK continuation | 25 | 27 | [Fresh native audit](continuation/evidence/continuation-run01/HanlinAgentSDK-AUDIT.json) |
| Unchanged SDK observations | 18 | 22 | [Reviewed individual PASS reuse](reuse/H6-SDK-REUSE-3f84bb.json) |
| HanlinPlatform | 4 | 4 | [Fresh native audit](continuation/evidence/continuation-run01/HanlinPlatform-ADDITIVE-AUDIT.json) |
| HanlinExternalBridge | 17 | 18 | [Fresh native audit](continuation/evidence/continuation-run03/HanlinExternalBridge-AUDIT.json) |
| HanlinTorahTools | 7 | 7 | [Fresh native audit](continuation/evidence/continuation-run04/HanlinTorahTools-AUDIT.json) |
| **Total** | **83** | **96** | **65/74 fresh +18/22 reused** |

[INDEX.json](INDEX.json) provides the machine-readable verdict. [METHOD-COVERAGE.json](METHOD-COVERAGE.json) contains all 83 unique logical IDs, exact raw PASS lines, case counts, source hashes, and evidence links. The SDK subset alone is 55 methods /67 cases.

A **method** is one discovered test declaration. A **case** is one actual parameterized execution, or one execution of a nonparameterized method. The method total must not be substituted for expanded case counts. The original SDK12 XML contains 12 method records; its raw Swift Testing output reports 18 expanded cases.

These are native macOS component checks. This packet does not qualify all 239 SDK methods, the generated default app graph, the four applications, simulator or physical-device behavior, deployed OAuth/ChatGPT connectivity, signing, TestFlight, or release. Those gates retain their own owners and evidence.

## Failed predecessor retained

The original source was `7a3fe96d773d51a5d6339699599942cc658f27e0`. Its SDK run03 selected 54 methods /66 declared cases and ended at the finite 600-second limit with exit 124. The original raw output contains 43 completed PASS methods /49 cases, one explicit failure, and 10 unfinished methods /16 cases. There is no final run03 suite PASS or final XML.

The failure and timeout remain in [the original runtime log](failed-7a-run03/runtime/HanlinAgentSDK-tests.log), [terminal observation](failed-7a-run03/runtime/TERMINAL-OBSERVATION.json), [original result](failed-7a-run03/runtime/result.json), and [root intake](failed-7a-run03/ROOT-TERMINAL-RUN03-INTAKE.json). The complete 191,320-byte [closed terminal archive](failed-7a-run03/closed-packet/h6-terminal-run03-7a3fe96d773d.tar.gz) also retains the discovery output, stack sample, original runners, and earlier preparation errors. Its archive is evidence of a failed run, not a suite success.

Earlier run01 produced zero selected test results and then failed its requested-XML check. Run02 stopped at the filter-to-discovery equality guard. Their original records remain under [earlier-attempts](failed-7a-run03/earlier-attempts/). They are not additional executions of the successful current cohort.

## Source fixes and corrected SDK12

Two focused source changes precede the current qualification:

| Commit | Change | Preserved contract |
|---|---|---|
| `55d5ab3e7f9d8377c25f2ecff1777eadd6a03f83` | Supplies actual text before the model-selection fixture's normal stop. | Empty successful provider responses remain invalid; the held-run rejection and actual drain assertions remain. |
| `3f84bb30383b1882b890b1a10031a68527a73c1c` | Finishes outward observation on termination while retaining the original producer, worker, run, and receipt ownership until actual drainage. Adds one targeted regression. | Deadline reporting, model-selection exclusion, receipt/CAS identity, and no automatic replay remain enforced. |

[Source-fix lineage](SOURCE-FIX-LINEAGE.json) binds the exact parents, trees, changed-file hashes, and Git-generated patches. The patches are stored as deterministic gzip files; the lineage records both compressed and exact decompressed hashes. Existing deadline and receipt assertions were retained.

At `3f84`, the focused SDK run actually passed **12 methods /18 cases**, with zero failures or skips. The [complete 4,008-byte runtime log](sdk12-3f84/runtime/SDK12-tests.log) includes every selected method result and the final suite result. [AUDIT.json](sdk12-3f84/runtime/AUDIT.json) joins the actual methods, expanded cases, source and pinned dependencies; [the root intake](sdk12-3f84/ROOT-SDK12-INTAKE.json) independently verifies the same result and 737 source files.

The original result collector nevertheless reported an error because its regular expression omitted the two “with N test cases” result forms. [Its exact failure](sdk12-3f84/runtime/failure.log) and the full 2,702,249-byte original `evidence/run02/result.json` remain unchanged; the latter is inside the [intact closed archive](sdk12-3f84/closed-packet/h6-sdk12-native-3f84bb30383b.tar.gz). The additive audit reads the existing successful native output. It did not rerun tests or replace that original error.

### Original XML filename correction

The requested filename `SDK12-tests.xml` was absent. SwiftPM produced the original alternate file [SDK12-tests-swift-testing.xml](sdk12-3f84/runtime/SDK12-tests-swift-testing.xml), 2,507 bytes, SHA-256 `a727372772ce1f7fe4342b448b846a6992ef1755eae79a2f76416ee1eb680539`. It has 12 method records and no errors, failures, or skips. Its creation and modification times fall inside the actual runtime phase, and its bytes already appear in the original closed archive. It is not a synthesized report.

The [native filename/provenance addendum](continuation/evidence/NATIVE-XML-PROVENANCE-ADDENDUM.json) records original creation times and native commands for all five fresh cohorts. The [independent SDK12 root addendum](sdk12-3f84/ROOT-SDK12-XML-ADDENDUM.json) also verifies the alternate XML against the original sealed archive.

The original requested-path checks and original audits remain byte-for-byte intact. The filename correction narrows those historical absence statements without changing any test outcome. The old failed run03 still has no final XML.

## Reuse is limited to unchanged tested behavior

The [reuse manifest](reuse/H6-SDK-REUSE-3f84bb.json), SHA-256 `d5c66ac6c6b9ad91cd46843a8ed29e9351dce0d4ce646563a348019c26127479`, qualifies **18 methods /22 cases** from the old run's individual completed PASS records. It preserves exact raw lines, original discovered IDs, method/fixture hashes, source fingerprints, pinned dependencies, and the reason each changed Session path is not entered.

The partition is explicit: 55 SDK methods /67 cases consist of 18/22 reused, 12/18 focused current-source executions, and 25/27 remaining current-source executions. The other old PASS observations are not automatically promoted across the Session change. [The original review](reuse/H6-SDK-REUSE-3f84bb.md) explains the dispatcher-only, engine-only, provider-only, idle, preparation, and host-only cases individually.

The frozen scope files and original runner results retain their then-current statuses, including NEEDS_TEST labels and collection errors. The final index and method coverage join those historical inputs to the later, original native results; the historical files were not rewritten.

## Source, custody, and exact copies

[SOURCE-IDENTITY-JOIN.json](SOURCE-IDENTITY-JOIN.json) verifies the ordered Git path/mode/blob set for all 737 entries across the four component roots at `3f84`, `5410256f88b68ee61a4015b3dd7c0a571a952c48`, and `9018`. It does not extend that equality to generated root manifests or applications.

[The copy provenance](COPY-PROVENANCE.json) records each included original file's source path, byte count, and SHA-256. Small runtime logs are copied in full. The two initial compressed terminal archives are complete original archives, not reconstructed excerpts; their member inventories retain the larger original collector/discovery/stack records. New narrative and source-join documents are clearly separate from those exact copies.

The failed-run archive SHA-256 is `8c2e65f034aabb82493d9171705dd26f1debb0049b63c6bb0cd3ae0a34a1e738`. The corrected SDK12 archive is `754db2c4131028eef60e897bf1e77a41c643682721078c33a37ea017631102b3`. Their existing [failed-run receipt](failed-7a-run03/archive/ARCHIVE-RECEIPT.json) and [SDK12 receipt](sdk12-3f84/archive/ARCHIVE-RECEIPT.json) contain verified encrypted offload and fresh restore hashes. The publisher reused these receipts without another upload or local deletion.

The final continuation [audit](continuation/evidence/FINAL53-AUDIT.json) qualifies another 53 methods /56 cases. The [independent root intake](continuation/ROOT-FINAL53-INTAKE.json) verifies all 60 payloads, 61 archive members, 737 source entries, native XML identities and raw case counts, all seven Torah pins, and archive closure. Its complete 327,377-byte [terminal archive](continuation/closed-packet/h6-remaining53-native-9018d5dbee4b.tar.gz), SHA-256 `16be7e14e9ae38098372bcfaea510f0ac5538f445bcd7b360b65b87bc114ac2f`, contains all 60 original payloads plus the member index. Its [archive receipt](continuation/archive/ARCHIVE-RECEIPT.json) verifies encrypted offload and a fresh restore with the same hash; local originals were retained.

### Continuation errors remain visible

Platform's four original tests use explicit display names. Its first collector expected function names and reported an error after the native run had passed. The [display-name mapping](continuation/DISPLAY-NAME-MAP.json) binds the actual original test attributes to the existing raw results, and the additive audit verifies all four methods without rerunning them. The original collector error and full result remain preserved.

The first Bridge resolve selected ZIPFoundation 0.9.21 instead of the existing 0.9.19 pin. The pin guard stopped before any test ran. [The exact diagnostic](continuation/evidence/continuation-run02/RESOLVER-DRIFT-DIAGNOSTIC.json) and [owned strict-seed restoration](continuation/STRICT-SEED-RESTORE03.json) remain in the packet. The successful native attempt used the original six pinned dependencies with `--force-resolved-versions`. Torah's successful attempt added the exact original TorahInspectorKit revision `968893c1eb902b7a78e227cb6df9aa26980f96f2`, as shown in the retained final component locks and native audit.

A failed Torah repository-staging copy and an initial final-audit observer failure also remain in their original JSON records. They dispatched zero new native tests. The latter observer missed the very short Bridge helper; the final audit records actual product platform metadata, original XML, raw results, and the original command provenance. No test or source assertion was altered to repair collection or custody.

The packet author performed documentation copying, source joins, arithmetic, and artifact-integrity checks only. The native executor remains the owner of every actual build/test/resolve command recorded here. No credentials or archive configuration are included.
