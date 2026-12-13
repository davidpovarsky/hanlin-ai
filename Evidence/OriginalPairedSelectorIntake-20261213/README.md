# Reuse the original paired runtime selector on PR71

**Ready as a two-file source composition; no new test or native result is claimed.**

The frozen PR71 source is `9308600a2b55ea5a11a40263f65e6ae44e751155` / tree `d3afcfebb27a7b8e8e25762f290f9af6c6116c40`. Its runner and portable test module are still exactly the two preimages of original commit `c67f58355e63eb28428c6443ee2bb1e2a116081c`, parent `5522d91ab5dc7e5027977e97e1bd115937861859`.

| Existing path | Current blob | Original postimage | Bytes |
| --- | --- | --- | --- |
| Scripts/ProductSplit/run_paired_acceptance.py | cc704a7cee2302a15ef3b0b00824dddceec9fdf2 | 8b9164ecf344d817ec1745d92be766ce9754e460 | 123,158 → 123,586 |
| Scripts/ProductSplit/test_run_paired_acceptance.py | adb80d2a3430d8498c1cd86aca989d382940e466 | 834ef26a45f9de18c9a275c6114f9769937b0bae | 19,171 → 21,142 |

The three original runner groups move the unchanged ordered selection into one helper, call it in the existing authoring/complete phase, and use its expected count. Ordinary MiniApps runtime selection becomes 18/26; the AI selections stay 27/29 and frozen extra26 retains 25 runtime cases. The test file is **old, not absent**: its separate 27→29 correction and one appended existing-class method are the two original groups. The original strict patch has five hunks; complete forward and reverse applications pass against current 930.

Current 930 already contains the exact cancelled-caller regression `fe4b69244e7fa39658804d24c358a270c421ecd3` and the production cancellation check. Keep the newer session `fcb5ad403391661e8ddf75152c20e5d17b5a12eb`, including `HanlinScriptingPlatform.shared.makeMiniAppSession()`. No Swift or session change belongs in this reuse.

The saved-Shortcut proposal `b7fe716e27d182cecbe97f86b4fe8026edd60f55` uses separate insertion points. Its future `miniapp_snippet_confirmation_os` scope does not enter the authoring/complete runtime block. The original four Action selectors, shortcut fixture helper, observer helper, command body and native-result verifier remain exact. This is concrete compatibility, not a new generic owner wait condition.

## Retained evidence

Original source peer: `7b1311897545915eb2cade949659f1c4ecff6463`. Original Root source/control review: `bf111e8d93d1792c1705cf512fb0f00541503f0d`. Complete inverse: `6c9c5ec24f7476e19da9abc7ebd5910f7d9bc6d3`; strict patch: `3bd31ea8bc263b71bc93bebfb4e5cc59c36d72a9`.

The original selected command was `/usr/bin/python3 Scripts/ProductSplit/test_run_paired_acceptance.py PairedSwiftTestingSelectorTests -v`. Its baseline remains exit 1 with three expected missing-helper subtest errors and the signature method passing. Its candidate remains exit 0 with exactly two methods passing. Actual index `c9b6c0df07e659dd8b985f229f5d2de1d94d510f` binds the original raw records; acceptance `d70f26109b713a00c2f549aec2913eaf24781e98` states their limits.

Six of the eight prospective current inputs are whole-identical to that historical candidate. The Organizer and Composition Swift files have changed, but the exact six signatures and import markers consumed by the two portable methods remain. This is a source comparison, **not a new current-tree execution or native PASS**. No old test needs replay merely to retrieve its result. Any later test decision should address a concrete changed-input risk.

## Root-ready composition

SOURCE `f21bdfb5717760f8377f2771c116ffe69a96a099` contains both complete path identities, all five original groups, whole strict forward/reverse checks, exact task/story provenance, old raw evidence pointers, the eight-input comparison and all three before/after directory bodies. The product-only tree is computed as `1cec4be69e510de93ea730cd75d09d33fc13bf54`; no tree object, commit or ref was created. Only the two 100644 leaves change, by 2,399 bytes total. Root can add minimal evidence separately and perform the actual receiving/ref review. All host, CI, Swift, simulator and new portable execution fields remain unperformed.
