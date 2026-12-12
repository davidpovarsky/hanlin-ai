# Declaration preparation prevalidation

The original preparation loop could correct earlier declaration files and then fail on a later tracked native input. The installation receipt consequently remained unchanged while the declarations had already changed. Preparation01 and PartialPreparation01 preserve that actual failure; RecoveryInstall02 preserves an unrelated Root observer failure during npm directory churn. RecoveryInstall03 restored the graph through the unchanged original installer and verifier.

## Source change

- `Scripts/Expo/prepare-types.mjs`: validate all five original input records before beginning the original declaration write/provenance loop. All original pins, checks, substitutions, synchronization and strict resealing remain.
- `Scripts/Expo/Tests/native-api-globals.test.mjs`: retain the original Host globals test and add two negative subcases to the existing test route. Each requires the authentic installed graph and exercises the real preparation script on authenticated temporary input copies.

This prevents declaration writes when one of the five input validations fails. It does not add rollback or promise atomicity for later filesystem, synchronization or resealing failures.

## Actual acceptance

Original TypesPreparation02 completed on `efea97db7c5b4979d7c6b545ed8a9257dd773f40`: original preparation, the original 29-component generated-types check and strict tooling verification all exited naturally with zero. No tracked source changed.

The same final test ran through `npm run test:native-api-globals --prefix Scripts/Expo` with the authentic prepared graph:

| Production source | Actual outcome |
| --- | --- |
| Original `7cf9925` | Expected failure: four Node results, one pass and three failures. Both negative subcases reached only the declaration-vector assertion; the first four declarations changed and the fifth remained original. |
| Candidate `1375ddf` | Four Node results passed, no failures, cancellations, skips or todo. Both negative subcases rejected the intended fifth input before any declaration write. |

The four counted results include the preserved original test, the new parent and its two subcases. They are not four new independent product methods. Raw results are under RedGreen01.

Original post-regression verification passed at 08:44:15 UTC in the execution evidence: 645 packages and 19,598 files verified. The authentic 3,296,932-byte receipt retained SHA-256 `637635a1d94bb2073f64fb21bdcbb679e85fa95938bf7c9cc4f02fc457b3648e` through both runs and the final verification. Corrections retained `c5e5322a6177f36a713380134006d4beb3a0ebd275e435e66b7de93a4cb60f82`. Owned process groups were absent twice and no negative fixture remained.

Source review is in SOURCE-RECEIPT.json and SOURCE-PEER.json. This packet provides Linux preparation/regression evidence only. Full SDK audit/staging and native application, Shortcuts, Share, Snippet, physical-device and release acceptance remain separate gates.
