# Portable CI evidence routing correction

The evidence-only commit `289b78e94283d254d5403b5d3ed9c2db8f4f4010` introduced 19 files. The original affected-validation planner rejected 17 of them because they had no routing rule; two Markdown files already matched existing rules.

The correction adds those 17 exact literal paths to `Scripts/CI/affected-validation-map.json`. Every one of the 640 previous patterns, their order and every other mapping field is unchanged. The original planner is unchanged. No wildcard, fallback or validation suppression for the map itself was added.

## Observed validation

| Observation | Actual result |
| --- | --- |
| Original planner before correction, 3da0 to 289b | Exit 1; exactly 17 unmapped paths. |
| Same planner and comparison after correction | Exit 0; all 19 evidence files are no-impact, zero selected groups, no full fallback. This is the evidence-only comparison, not the route of this correction commit. |
| Independent unknown-sibling check | The original pure planner rejects the unreviewed sibling with UnmappedPathsError. The map itself still routes to ci_router. |
| Existing affected-validation test file | 115 unique cases: 113 passed and two FileNotFoundError errors. The original result remains FAILED_OR_BLOCKED. |
| Materialized missing input | Exact original workflow blob `453e4c5fd3e18342ec1f1061c4f6244111fe2038`, 228,084 bytes, SHA256 `765215314ed6b7c686d7114450ae0514d42b095ea88a3a775cc020b55c66ec56`. Its bytes are identical at 3da0 and 289b. |
| Only the two previously blocked cases | Both passed, 0.006 seconds reported by unittest. The other 113 cases were not replayed. |
| Independent closure and source custody | Six recorded PIDs and four groups absent twice; 73 current input files and all protected earlier failure proofs unchanged. |

There was no single new 115-pass run and no new broad 834-case run. The previous broad result, 832 PASS plus two original SKIP at implementation `3da0e66a`, retains its own scope. No native, simulator, device, runtime or release acceptance follows from these portable checks.

The first workflow materialization postcondition expected its index flag to remain S. The exact file was written successfully, but Git subsequently reported H and that postcondition failed. The failure and immediate read-only reconciliation are preserved: the file has the original bytes and mode, no workflow diff exists, sparse definitions were not manually edited, and the four unrelated deleted evidence files remain untouched. No source assertion was weakened to resolve either test error.

The original bounded runner was reused: nine reversible scope/input-expectation edits for the focused file, followed by five reversible edits for only the blocked cases. Original helpers, 180-second command / five-second cleanup / requested 220-second outer limits remain; neither run timed out or sent cleanup signals.

## Evidence custody

`CONTENTS.json` records the exact copied raw files and their original durable source locations. The original planner refusal, original 115-case failure, separate two-case success, input materialization discrepancy, independent case reconciliation and peer review are retained separately.

- Source map: `ab4ab60a` → `e54d6b0c`; exact reverse patch is retained.
- Source review: `bbed2b4b2747a1291292c6ad618082173a0187b62bca5524cb7a626afea7a3e2`.
- Original focused failure: `7bdc2d841ad8faa53fb982613b5362514b5a10846dd8340fe6a8ec67ab9dfde4`.
- Separate two-case success: `0898dcfddba2dd7920bd60a22e3b3821488a884c7d2ea13c41af113a66f2be5f`.
- Independent reconciliation: `d3b5877c5acc4f77bdb20191c03d470ce169c1978372cd690f572dc9dc26af37`.

The actual source change is confined to the original CI map. Product Swift/TypeScript code, test assertions, workflow bytes, dependency locks and physical native candidates are unchanged by this correction.
