# Combined Share form validation and native Snippet localization

This integration combines reviewed Share source `241250e2194b8153d08a09cde268769f383124bf` (evidence `8321f585f424253395850b1633942818de2412ba`) and localization source/evidence `5f89b0da144cc6c8f471a5afd18e34a86d544d6d` at merge `cf3db9a7710f07b4b20b9919a20e58a122982514`. It preserves the original SDK, renderer, catalog, state and invocation mechanisms. This is source integration and focused verification; native system acceptance remains open.

## Integration correction

The original reachability audit used `validateFormRules(formName)` as an anchor. That text occurred in both the method declaration and a call. Its unchanged negative test removes one occurrence, so removing the declaration incorrectly left source admission successful. The producer now anchors the unique declaration `validateFormRules(formName) {`. The native runtime and original test bytes are unchanged.

The original affected-validation planner reported 79 unmapped evidence files in the two published evidence directories. Those exact paths were appended to the original map. All 657 prior entries retain their order, all other map fields are unchanged, and no wildcard was introduced. Unknown siblings in both directories still raise the original UnmappedPathsError. The map itself selects only the original ci_router group.

## Actual verification and preserved failures

- `audit01`: original generation and check passed. The complete original seven-method native reachability suite returned six PASS and one FAIL. Its raw failure is preserved.
- `anchor02`: after the one-line producer correction, original generation and check passed. Only the previously failed original method ran again and passed; its thirteen original removal subcases remain unchanged. This is not a fresh seven-method pass. Independent source/raw review is in `peer/anchor-review.json`.
- `impact01`: the operator's 20-second planner envelope expired; the tool failure is retained. Independent Git comparison completed, and a scoped process inspection found no process in the owned worktree. No repository timeout or test assertion was changed.
- `impact02`: the unchanged original planner finished in 23.17 seconds and rejected 79 unmapped evidence paths.
- `map03` / `impact03`: the exact map addition was verified. The original CLI completed in 36.75 seconds with 106 committed changed paths, 86 no-impact paths and explicitly selected validation groups. A separate call to its original API confirmed the map-only ci_router route and rejection of both unknown siblings. Planning does not mean the selected native groups ran or passed.
- `audit01/RESULT.json` also binds all seven original Mac localization test inputs byte-for-byte to the combined source and records the Share source witnesses. The later audit producer correction is separately identified; no old native outcome is relabeled.

The Share JavaScript evidence remains 50 retained cases plus one corrected fixture and one fresh bundled-bridge case, not a fresh 52-case run. The locale evidence remains two actual original Mac installation tests, not native presentation, App Intent metadata or visual/RTL execution. Their source-specific raw evidence remains in the original published directories.

## Open gates

Current Swift/WKWebView package and mounted Share execution, whole-host compilation, original native suites 19/11/59/15, genuine Shortcuts Share/Snippet interaction with the next action consuming the result without an implicit foreground launch, physical iPhone/iPad, generation/cancellation/recovery, accessibility/RTL/performance and coordinated signing/distribution are not closed by this integration. PR47 remains a draft. Existing failures and independent source ownership remain intact.

`CONTENTS.json` hashes each copied proof and this README. Copies are byte-identical to the durable original collection; no raw result is reconstructed or normalized.
