# Original SDK graph regeneration for native output schemas

## Result and boundary

The unchanged original generator regenerated the default Hanlin SDK graph from **27 actual native package evaluations: 25 source-identical earlier evaluations and two new evaluations**. The output contains **60 products, 133 targets and the same 761 application source paths**. Its freshness and deterministic repeat-generation checks passed.

The selected `HanlinSchemaValidation` graph, produced by the same original product selector, contains exactly four original targets, the original Draft2020-12 resource, zero package dependencies and no application target. This is a graph result. Root-manifest native evaluation, full compilation and all new product tests remain **NOT_RUN** at this checkpoint.

The source candidate is `61d240f80db8178e56202ef9827e338af687ec53`. The native-schema source and its 19 new expanded cases retain their own acceptance boundary. No previous native8, native17 or SDK RC results are reassigned.

## Actual new Swift evaluations

Both evaluations used the original complete package manifest, Apple Swift 6.4 (`swiftlang-6.4.0.34.1`) on Mac1, `swift package dump-package`, private task caches, and the reviewed independent 30-second guardian. There was no resolver, product compiler, test execution or simulator operation.

| Input | Actual completion UTC | Controller elapsed | Native stdout | Original source SHA256 |
| --- | --- | --- | --- | --- |
| HanlinAgentSDK | 2026-12-08 02:06:11 | 1.440394 s | 11,778 bytes, `0a8897c0cb507152c37ffd0a93fc92339fb87ab9b3c03e7ca7c03a135dc9462e` | `ac6f005d63b884d38699b1d24ad2fa3c9265e51b639aaacef2b5fcc2d547af71` |
| HanlinAppExtensionsSDK | 2026-12-08 02:09:42 | 1.124410 s | 12,548 bytes, `f6c757b73f0f9ba4f3d17bc3b19f43e3d3ff9df51bf5eb478afcd049acdf349f` | `d7673f786b99f3e135651e1a4b75c8d5f4f5907536c92f189df946a06c3d73a8` |

Raw stdout, stderr, preflight, toolchain and result records are retained byte-for-byte under `native/`. Both runs had child and guardian exit zero, no termination reason, no signals or errors, unchanged source, normal pressure, no fresh swapout growth, and independent observed absence of the child, guardian and outer-controller process groups. Root also read the actual Mac records and rechecked group absence. Peak resident sets reported by the original time command were 110,854,144 and 76,447,744 bytes respectively; these are command measurements, not a whole-application benchmark.

## Original generator and evidence reuse

`Scripts/SDK/generate_manifest.py` stays byte-identical at SHA256 `2fe5defc14d3b2c803ca5408e2fd9052f9910464efcfbeb7029df0b606652303`. The reviewable replay only supplies verified actual native JSON to its original manifest readers. Every reused source file is hashed against the current source. Native source-root prefixes are relocated to this checkout, including joined compiler flags; there is no invented package JSON or handwritten generated graph.

The original earlier receipt is `Evidence/ShortcutsShare-20261207/native-manifests-final.json`, SHA256 `0dd9ae5c751d2dc80afdad52dcba2a498371d205717d565398ff61d85f5d7a37`. The separately verified Presentation SDK evaluation comes from the original TaskWorkspace native graph archive at `047aef7e6b2679ecf9ad089f4469479653b5481e`, archive SHA256 `5f1090fd879c1d9ec57a97f375ca9d6d2684c820af252a9d31a2b73138ba4416`. Twenty-five unchanged evaluations are reused; none was rerun merely for this graph update.

`GENERATION.json` records every source input, counts, output hashes, original generator identity, and remaining native gates. Independent peer review also compared all 761 application paths and canonical app/project/lock inputs to the frozen source.

## Exact graph change

The generated root now exposes the already-existing `HanlinSchemaValidation` product, its original implementation target and its original test target. `HanlinAgentCore` points to that shared validator, and `HanlinTranslationUI` gains the validator edge declared by the canonical AppExtensions manifest. The rest of the original graph and retained nested packages are preserved.

The main generated manifest SHA256 is `06c1ac430ed7f8e40377004249fb1794ef949dfc6f96fae9af5599b0b3fd0d5d`; its generated provenance receipt is `7a24f8f25b9ad6282980f43ad09f5e030f394a2a7ef13d105cdd93ff110d40d0`. The four-target selected manifest is `8c6e2223a2938baafd86f0518c823b456ba2f0f131571c1b101d585fb2362cb1`.

## Preserved failures and review corrections

Before Swift launched, outer admission01 timed out on a full-command process inventory. Outer02 narrowed that inventory but rejected a signed UID through an incorrect digit-only parser. Its original unsaved stdout is not reconstructed. A separately labelled fresh diagnostic observed UID -2 for distnoted. The corrected outer03 preserves raw inventory before parsing and normalizes numeric identities; resource thresholds and native deadlines stayed unchanged. All failed records remain in the original task evidence location; their source proposals are retained here. Neither failed admission is a product/test failure or successful native run.

The first source-review replay candidate did not explicitly compare guardian owner, source commit, phase and run UUID to the result record. The candidate, peer finding and small binding correction are preserved under `review-candidates/` and `peer-review/`. The executed replay requires those exact bindings as well as terminal flags and raw/source hashes.

Original private task evidence remains at `/mnt/development/projects/shortcuts-lab-native-3be487f3/schema-manifests-61d240f8` and the corresponding owned Mac1 directory. Unrelated full process arguments and private environment specs are not copied into this repository evidence. Hashes and narrowly scoped results establish what was actually retained here; no encrypted-archive custody is claimed by this graph update.

The copied TRANSFER records describe the original Mac-to-GCP transfers of twelve files per run. This Git packet intentionally contains the five raw native records per run and the specifically inventoried control/review subset; it does not claim to include every transferred process-inspection record. CONTENTS.json lists the actual packet files.
