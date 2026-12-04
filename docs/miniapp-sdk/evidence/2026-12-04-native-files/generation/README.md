# Original NativeScript files generation closure

The original closed FINAL04 leaves were consumed unchanged with `git cherry-pick -x`:

| Original leaf | Local applied leaf | Exact preimages / postimages |
| --- | --- | --- |
| `7cf5ad095f97c2e01c806e909de40a7949baed91` | `847d5e299476f54e2a0a5ba6bd40f82f943414eb` | 9 / 9 |
| `9d09b913d6abf3f2cbd0ade5abb55016554a70c7` | `738cf74d8889a6f17755a8ac5c5af2287103d990` | 15 / 15 |

These retain the original native Workspace restore implementation and its receipt/UI/test/typed closure. No older type-only extraction was substituted. `ORIGINAL-DEPENDENCY-INTAKE.json` records each exact blob comparison.

The original `Scripts/NativeScript/build-host-services.mjs` now additionally checks the files positive fixture, the three exact TS2345 negative diagnostics, and a real package.json/types consumer fixture. Existing positive and negative checks, including all nine Workspace negative diagnostics, are retained. Its original Node regression step also runs the five files cases alongside the unchanged four action cases.

## Observed execution

The original generator ran once with `--write`, then once with `--check`, using original Node 24.5.0 and TypeScript 5.9.3. Both returned exit 0. `NODE_OPTIONS=--jitless` also applied to the generator's child regression process. Strict checking, `skipLibCheck:false`, original ES module/declaration emission and actual packaged entry resolution passed.

The check run reported 9/9 PASS, 0 failures, 0 skips: four existing cases plus the same five files cases previously exercised in the private-source checkpoint. Those five are repeated generated-package confirmation, not five additional unique cases. Original raw output is the Node spec reporter, not TAP.

All source inputs were hashed before the generator and remained unchanged after both operations. All ten generated output files were hashed after write and remained unchanged after check. Only the original generator wrote outputs. `GENERATED-DELTA.json` separates real index implementation/declaration changes from provenance-only changes in unchanged peer modules and the Workspace type projection.

## Scope

This closes local source/facade/declaration/fixture generation for the files API. The native adapter/broker source remains `8b67cff`; native I/O/session/package isolation tests, App compilation, NativeScript VM, current shipping SDK/Host, device and release acceptance remain distinct open gates. The frozen `99158` App and `3aeb` producer were not altered or rerun. The original release owner must produce/admit any later shipping SDK from these genuinely changed inputs.
