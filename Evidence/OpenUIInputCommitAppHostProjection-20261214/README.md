# Original OpenUI input tests in the existing app host

This intake adds eight lines to `Scripts/SDK/update_project.py` so the original project generator can include the unchanged `OpenUIInputCommitPublicTests.swift` in the existing `AI_HLYTests` app host. It reuses the original PBX insertion helpers and the existing sources phase. No test is copied and no target, harness, scheme, renderer or store is added.

## Actual validation

The exact updater blob `b16291f3453b40219992c06204108b1b406fdd1d` passed the original one-Python AST and bytecode-only qualifier at 14:37:44 UTC. Provider exit 0 / 1.27 seconds; all 17 top-level definitions parsed. The target was never imported or executed. See `SYNTAX_ACTUAL.json` and `SYNTAX_PROVIDER.json`.

Root independently verified the eight-line insertion, the complete forward and inverse patch, all 47,991 previous updater bytes, 16 unchanged function bodies / 27,957 bytes, and the canonical tree composition. Scoped Main and Core ownership replies are retained in `OWNERS.json`.

## Generated files remain pending

Only the authored updater is changed in the product tree. The actual `AI_HLY.xcodeproj/project.pbxproj`, root `Package.swift`, generated receipt and original fixture remain unchanged. `COMPUTED_PROJECT_EXPECTATION.txt` and the PBX portion of `PROPOSAL.patch` describe a source-derived expectation. They are not an observed generator result and must not be copied into the product as one.

The original detailed input map omitted `Scripts/ProductSplit/extension_inventory.py`. The corrected packet retains all 833 earlier rows and adds that required import: 834 manifest inputs plus two unchanged output preimages, 836 staged files. The separate proposed updater map has 786 fixed inputs; its generated Package binding is still null until genuine whole-manifest generation occurs. The maps are source proposals, not physical custody or execution evidence.

The protected source63 stager is unsuitable for the full stage without changing its original controls: 996 entries exceed its 512-entry bound, and mandatory fetch-return sampling alone would require 334 seconds against its 240-second budget. It was not reused or modified. The recovered original manifest controller retains its 10 GiB entry gate. The original H6 workflow registration points to a dedicated controller branch; that route is being qualified separately.

## Acceptance boundary

| Gate | Status |
| --- | --- |
| Authored source and complete inverse review | PASS for this isolated intake |
| Exact Python AST / bytecode syntax | PASS_SYNTAX_ONLY |
| Whole root manifest generation | NOT_RUN |
| Whole project updater | NOT_RUN |
| Swift compilation and compiled discovery | NOT_RUN |
| Four UIKit methods / ten cases, including five URL input-kind rows | NOT_RUN |
| Physical device, Share/Snippet, next Shortcuts action, release | NOT_RUN |

The source belongs to isolated Draft PR90. No Main merge, shared Mac window, test-result transfer or distribution is implied.
