# Restore the original optional Share adapter inventory guard

The original Share17 run [49194959703](https://github.com/davidpovarsky/hanlin-ai/actions/runs/49194959703) ran all seventeen methods on f87cc63. Fifteen reported ok. Two failed methods produced four assertion failure entries: three forbidden-owner subtests and one duplicate declaration. The fixture expected the original optional-adapter rejection, but the current shipping validator did not contain that guard.

This change restores exactly 901 bytes / 13 lines from the original validator in donor 84a6273d42513e5bc43b9ca4d9c8a04bebafc5d1. It changes only Scripts/CI/IntegrationValidation/project_graph.py: 4c9f175b12098eb488ec23968073a28d89072d9c becomes ac1b665311ccfa391be78204a59c4b32d230ac6c. All 26,577 existing bytes and the four other functions are retained. The complete shipping-validator function equals the donor. The donor whole file is deliberately not copied, because its unrelated HostContracts linkage differs from the current source.

The original contract requires exactly one HanlinMiniAppShareUI declaration in HanlinMiniAppsShare, none in the other twelve shipping targets, and one HanlinShareExtensionUI product in legacy ChavrusaChatShare. The existing inventory, assertion text, validation order and summary return remain. There is no project mutation, new adapter, renderer, store or mandatory Hanlin dependency in the standalone SDK.

## Review and current coordination

SOURCE.json and AUTHOR.json preserve the author's complete packet. PEER.json is the sole independent review by presentation_sdk. ROOT-REVIEW.json independently checks the literal insertion, strict patch in both directions, complete donor function, untouched functions and all four canonical tree pairs.

The frozen author and peer snapshots still say Main was pending at their creation. Main subsequently supplied exact four-lane NO_OVERLAP in msg-d7797a9992a94bb6bd79b8fd01da2e2f; Core supplied the corresponding exact NONE in msg-1a8616d002e247ae8e3740c08208855a. These apply only to the single guard and exclude unrelated HostContracts/PBX/generator work. Root owns this isolated publication; Main adoption and release remain separately owned.

## Evidence and remaining validation

BASELINE-RESULT.json, BASELINE-STDERR.txt, BASELINE-FULL-LOG.txt, the full API metadata, archive receipt and BASELINE-PEER.json preserve the actual failed original run. The two earlier zero-fixture memory refusals remain in PR74's existing evidence, and are not replaced by this result.

The original fourteen-file test closure changes one row only: 637,146 to 638,047 bytes. The original fixture49154d2caeb9a4288d3cdfbb6f860deb6ab45320, all seventeen methods and their assertions stay unchanged. The fixed original hosted controller must be rebound to this genuine commit/tree before its next single invocation. There is no checkout overlay acceptance or altered resource/test gate.

Candidate syntax and original17 execution are NOT_RUN at source publication. No native, real Shortcuts Share/Snippet, next-action, physical-device or release acceptance is asserted.
