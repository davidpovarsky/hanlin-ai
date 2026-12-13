# Original native MiniApp results: reviewed source and actual TypeScript acceptance

## Status and receiving candidate

Eight reviewed source changes and two actual generated outputs are ready for the owned draft PR71 from commit `860264fc9331cd5cad4a6b785cb6c3d53f3d1dbc`, tree `4cbd8683b8e8731693ca6e50e2a6e3f60f4f6ad0`. The original generator, generator check, strict TypeScript fixture and JSVM fixture all ran successfully in one phase02 execution. This is accepted evidence for the selected 157-file cohort and its exact current receiving join. Swift compilation and Apple/system acceptance remain NOT_RUN.

## Product behavior and reuse

The change extends the existing `HanlinScriptWidgetRuntime`, native presentation declarations, ScriptWidget service-type generator, service shapes and original fixtures. Native result delivery is scoped to the existing Snippet/Share surface contract, validates JSON-compatible data, and passes through the existing Hanlin value conversion. Existing completion, cancellation, output-size and queue-drain behavior is preserved by the source review. No alternative runtime, component catalog, storage engine, action registry or presentation engine is introduced.

The service declarations include the reviewed original API1.10 surface. Generation produces 43 globals, 25 objects and 125 methods, preserving all 24 previously listed object names and all 118 prior method names. The new generated bodies are the actual files read from the successful execution, not expected-output substitutes. The two generated files total 172,401 bytes. Across all ten product files, the size changes from 192,141 to 306,591 bytes (+114,450); no selected path is added, removed or changes mode.

| Product path | Receiving preimage | Integrated postimage |
|---|---|---|
| `Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/HanlinScriptWidgetRuntime.swift` | `7154d6a462e3b5b12a0434355b169afaff5edb48` | `10bc7ca3d33efee95b462963bd49c5f3fabda5f1` |
| `Scripts/MiniApps/Tests/scriptwidget-services.test.mjs` | `a3151ae88762a741c8be23ce6fedea7108b50bb2` | `8a68e916d47de9bc6fa70b1fbd6333a0a6ebf667` |
| `Scripts/MiniApps/generate-scriptwidget-service-types.mjs` | `ec6369a88b2651f854e31fe50439f82f48a47e8c` | `346cd08b01ee0476514b442aadd1fd2f0d3da103` |
| `Scripts/MiniApps/native-presentations.d.ts` | `93d9fb768b70e3b3dd990d90980aaa39246aa00b` | `53c7cd5e650d7e740b2194939cc6b0e4e4b7722d` |
| `Scripts/MiniApps/scriptwidget/native-api.json` | `5ce107ff9171767cc20fb46d05da6dda05b20003` | `52b81c937660fcfd6903dafdb3c05c5f9b933f8d` |
| `Scripts/MiniApps/scriptwidget/original-api.d.ts` | `fb1805eace0ae57e3f32d68ff27bb47c50c62f60` | `2695b252f65fd7f78eeb8cd180898c5b3121c0c3` |
| `Scripts/MiniApps/scriptwidget/service-shapes.mjs` | `3b5a426176d7c9d579c7fcb69a8ce5fb58e0c3d5` | `50c23f2f2ad781d6b049e19b58af6697578291de` |
| `Scripts/MiniApps/scriptwidget/service-types.d.ts` | `3ab3ff7848240f561f0a87d94a7d4886b8e1b579` | `bddc3cea56f3d9bd5eae1bbd552dd51fc5e7c0f5` |
| `Scripts/MiniApps/test-native-presentations.mjs` | `f04def9a0bcc2c8e5cda0fc76a5a89a645e2a644` | `1fbbfc75093fc98597990ab823543540f73468cf` |
| `docs/miniapp-sdk/SYSTEM_SURFACE_ACTIONS.md` | `fb7ba12c49034a252f26ee57f0fb0532774764a5` | `74734dfa6a8dbeadab46d2f309c8cbe941649633` |

## Actual original commands

The one actual execution was `job_d977405d14fa`, 2026-12-13 10:17:32.699738–10:17:59.333606 UTC. Provider exit was 0, error was null and output was untruncated. The commands, using the retained real Node binary and genuine TypeScript6.0.3, returned 0/0/0/0:

```text
/usr/local/bin/node Scripts/MiniApps/generate-scriptwidget-service-types.mjs
/usr/local/bin/node Scripts/MiniApps/generate-scriptwidget-service-types.mjs --check
/usr/local/bin/node --test Scripts/MiniApps/Tests/scriptwidget-services.test.mjs
/usr/local/bin/node --test Scripts/MiniApps/test-native-presentations.mjs
```

The strict fixture passed 16 parent cases and 14 nested cases (30 total). The JSVM fixture passed 9 cases. Both have zero failed, cancelled, skipped or todo cases. Names, hierarchy and order were checked against the original oracle. Complete logs, the raw execution receipt, independent return and independent peer are retained here. These 39 results do not borrow the earlier RC, OpenUI, source-integrity or Apple results.

## Source custody and process completion

All 155 immutable source identities remained exact. The full 157-file set after generation remained exact through checks, tests and independent return. The original compiler custody covers 151 files, 20 directories and 3 links; the separately observed supplement covers the 26 additional current namespace entries. The original compiler tuples and Node identity remained unchanged.

Root independently observed all seven captured process identities and five groups absent twice, at 10:21:35.847008 and 10:21:36.099386 UTC. The own lock was free, controller and namespace searches were empty, and unresolved process identities were zero. The retained allocation was 18,931,712 bytes before the independent return file. This is retained evidence, not freed disk. The phase's future RAM and NEW allocations were returned after qualification.

Raw compiler, execution and return JSON contains physical nanosecond integers. The exact raw files are preserved without JSON parse/reserialization; Git/SHA256 identities are recorded in the inventory and source receipts.

## Preserved failure and correction

The initial 10GiB RAM admission refusal ran no product command. Its actual memory shortfall was not printed and is not invented here.

Phase01 (`job_4947370151c5`) exited1 before the first product subprocess. The original compiler entries were unchanged, but the whole namespace guard expected173 entries and found26 additional ancestor/setup/cache entries. No phase01 result, lock or four command logs existed. Its provider failure and independent physical observation are retained, without inventing a historical controller PID/birth. Phase01 earns no test credit.

The phase02 controller incorporates a reviewed current namespace supplement, complete membership checks, stable extra-file hashes and an early controller identity. Seven complete source groups were independently replayed forward and backward by Root. The original compiler151 guard and command/process/cleanup/receipt tail remain exact. The original command budgets were not weakened, and the accepted phase02 was dispatched once. The historical stage-control peer remains archived; its compiler whole-membership readiness conclusion is superseded by the failure, supplement and reviewed correction.

## Receiving and inverse verification

The complete ten-path intake plan contains twelve full affected directory records, all before and after tree hashes and the whole inverse. Root independently reconstructed all hashes, verified all twenty full product bodies and replayed both generated-output inverses. The product-only tree is `ff4bccd42de6d38cf1d83be6987c146d22668296`; reverting the ten substitutions restores receiving tree `4cbd8683b8e8731693ca6e50e2a6e3f60f4f6ad0`.

The product-only proof preserves 300 unchanged frontier identities, including transitive unchanged subtrees; it does not claim a separately enumerated whole-repository leaf count. This evidence directory adds a separate change beneath `Evidence`. Root computes and verifies the combined tree before the sole-parent commit and expected-SHA update of the owned draft ref.

## Remaining acceptance

Native runtime compilation, AppIntentsTesting, real interactive Snippet, real Share Extension from Shortcuts, physical iPhone/iPad, background/system behavior and TestFlight are NOT_RUN for this candidate. The separately prepared original validator10 and modular installer2 tests are also NOT_RUN at this integration record. Existing source and test fixtures retain their original constraints; no historical results are silently promoted to this whole candidate.

## Evidence inventory

[INTEGRATION.json](INTEGRATION.json) records Root's product and evidence composition. All entries below were read in full and Git-hash verified before integration. The author, independent source peer, phase02 control author, Root reviewer/executor and actual peer are explicitly distinguished there.

| Artifact | Bytes | Git blob |
|---|---:|---|
| [SOURCE-RECEIPT.json](SOURCE-RECEIPT.json) | 38758 | `91ee148b5cc5863c4f6e57007025bec24e44e582` |
| [SOURCE-AUTHOR-READBACK.json](SOURCE-AUTHOR-READBACK.json) | 6243 | `7f5190c074b3442e3b0bfb6829abf687ad07f03d` |
| [SOURCE-EIGHT-PATH-MAP.json](SOURCE-EIGHT-PATH-MAP.json) | 61404 | `5653ce5189940fa2d8c66ce6471a3620ac257261` |
| [SOURCE-INVERSE.json](SOURCE-INVERSE.json) | 81750 | `fce41fd5c257266f0dffb4c4955a69aad4c2600e` |
| [SOURCE.patch](SOURCE.patch) | 55484 | `25742f458eaccd7b2b4fa6132593f0832a18f4a3` |
| [SOURCE-INDEPENDENT-PEER.json](SOURCE-INDEPENDENT-PEER.json) | 48190 | `fd94d1d7c001136740406168a07a4adc0ac96341` |
| [SOURCE-AUTHOR-README.md](SOURCE-AUTHOR-README.md) | 8603 | `1b16d4fbf32765c5ecb244519cbed906441e6489` |
| [INPUT-CLOSURE-ORIGINAL.json](INPUT-CLOSURE-ORIGINAL.json) | 94092 | `a0144e4ea8d52b8c7e53497dab52fd30239479ff` |
| [INPUT-CLOSURE-CORRECTED.json](INPUT-CLOSURE-CORRECTED.json) | 94090 | `0d923fd57312c5dedd0115f15bd3abc84b422a11` |
| [INPUT-METADATA-INVERSE.json](INPUT-METADATA-INVERSE.json) | 15366 | `61ef790087b931e772847e1aac319b6152a8fee1` |
| [INPUT-METADATA-AUTHOR.json](INPUT-METADATA-AUTHOR.json) | 2071 | `57f05a491e5b525905f13c4730c0a8cc6c92d0e0` |
| [ORIGINAL-TEST-ORACLE.json](ORIGINAL-TEST-ORACLE.json) | 6491 | `f63558088a84c86c557b21f104d1e288024ba95a` |
| [RECEIVING-430-SELECTED-INPUT-JOIN.json](RECEIVING-430-SELECTED-INPUT-JOIN.json) | 57013 | `00e378df7e6f23651b00ac1f2f3b0ac0d5d14ed9` |
| [RECEIVING-860-SELECTED-INPUT-JOIN.json](RECEIVING-860-SELECTED-INPUT-JOIN.json) | 2103 | `bd38b5215bee2d193360d45292990ab928b9d3a5` |
| [STAGE-CONTROL-SOURCE.json](STAGE-CONTROL-SOURCE.json) | 18026 | `84cff9c9da19a34f25c06b777efc51baaee05889` |
| [STAGE-CONTROL-AUTHOR.json](STAGE-CONTROL-AUTHOR.json) | 3344 | `f1dcef051e0c3e27a35c7eafeb18f9cae437d3c2` |
| [STAGE-CONTROL-INVERSE.json](STAGE-CONTROL-INVERSE.json) | 145353 | `1243cd10e76679fb7ec57facb6a4be2335cba8e1` |
| [STAGE-CONTROL.patch](STAGE-CONTROL.patch) | 142574 | `aa6120e12251a314fdd1439a956ffef8c28a0141` |
| [STAGE-CONTROL-FUNCTION-MAP.json](STAGE-CONTROL-FUNCTION-MAP.json) | 12254 | `77bf0b16278f320a7f799ac534fe774efa1e8ca9` |
| [STAGE-CONTROL-README.md](STAGE-CONTROL-README.md) | 11479 | `aec877a52d7fe706c49d83ab685e5148f0cbd3d2` |
| [STAGE-CONTROL-PEER-HISTORICAL.json](STAGE-CONTROL-PEER-HISTORICAL.json) | 44396 | `98a9ec1241cdde8a844ae45bfacca6ef90ee5c35` |
| [STAGE-CONTROLLER.py](STAGE-CONTROLLER.py) | 96624 | `9828eced057aed2210243bc5edc1ab2e2db17e90` |
| [STAGE-INPUTS.json](STAGE-INPUTS.json) | 71168 | `84aad90d15c76a9b918a2368a1a59157358e4824` |
| [PHASE01-INERT-TEMPLATE.py](PHASE01-INERT-TEMPLATE.py) | 30123 | `0a4d9aaa991ad0145490ad86fe45de938f2ca080` |
| [STAGE-ROOT-SOURCE-REVIEW.json](STAGE-ROOT-SOURCE-REVIEW.json) | 3060 | `7d65af812e011d54c173c4748db66e983ca6df11` |
| [STAGE-ROOT-AST-ENTRY.json](STAGE-ROOT-AST-ENTRY.json) | 1222 | `94df205798e7147a3754ac51556bcaad3ed4d297` |
| [STAGE-ENTRY-NOTICE.json](STAGE-ENTRY-NOTICE.json) | 346 | `adf7a19023642b76ebd56f8fa9d3f6079e973bfb` |
| [STAGE-INVOCATION.json](STAGE-INVOCATION.json) | 1569 | `eaf9d58870992ca67e3e95de6883472e67fd1543` |
| [STAGE-ACTUAL-RECEIPT.json](STAGE-ACTUAL-RECEIPT.json) | 830858 | `5d0fef55d2274233a94814553170f805a4f2b7bd` |
| [STAGE-ACTUAL-PROVIDER.json](STAGE-ACTUAL-PROVIDER.json) | 1547 | `ef7e205ba7a05fee01ce186ec6b8e31efd3a6f54` |
| [STAGE-INDEPENDENT-RETURN.json](STAGE-INDEPENDENT-RETURN.json) | 232213 | `61d3f2da5c396e4d4b1dec2b598583bd32d091e1` |
| [STAGE-ACTUAL-AND-BINDING-PEER.json](STAGE-ACTUAL-AND-BINDING-PEER.json) | 18545 | `6fa771559498d9ede7d0e6e44993186849715986` |
| [REAL-GH-OBSERVATION.json](REAL-GH-OBSERVATION.json) | 876 | `aac822f2ddd9e44c04518d931a7f06a8ad453b45` |
| [REAL-NODE-TOOL-ENVIRONMENT.json](REAL-NODE-TOOL-ENVIRONMENT.json) | 3523 | `7ce9a07c3ada415ffcae4bce5a973cb738b051a6` |
| [REAL-TYPESCRIPT-CUSTODY.json](REAL-TYPESCRIPT-CUSTODY.json) | 8612 | `31f1768c9619614ac9d1de3d428d473a97a7631d` |
| [REAL-TYPESCRIPT-AUTHOR.json](REAL-TYPESCRIPT-AUTHOR.json) | 4263 | `1c2faf5c0e7e4f5538d8c4756f5b81b87a67f8e5` |
| [REAL-TYPESCRIPT-RAW-CLOSURE.json](REAL-TYPESCRIPT-RAW-CLOSURE.json) | 42526 | `8ec4f8f2ba9cdf9e9cca4fbff9f2b945c84350da` |
| [PHASE01-BOUND-CONTROLLER.py](PHASE01-BOUND-CONTROLLER.py) | 30164 | `996da851726568ce8b9ebb39a7753caacd6b4685` |
| [PHASE01-THREE-LITERAL-BINDING.json](PHASE01-THREE-LITERAL-BINDING.json) | 4173 | `f2729105ee112ddea10c03902d7f5cb9bd5491c8` |
| [PHASE01-RAM-ADMISSION-REFUSAL.json](PHASE01-RAM-ADMISSION-REFUSAL.json) | 1749 | `ad590ed17b5ea4fcef67905ebbad0308207e1f81` |
| [PHASE01-FAILED-PROVIDER.json](PHASE01-FAILED-PROVIDER.json) | 1361 | `2591ea9cdbe6bae6e554bc71d9343e10ecaf13a6` |
| [PHASE01-INDEPENDENT-FAILURE-OBSERVATION.json](PHASE01-INDEPENDENT-FAILURE-OBSERVATION.json) | 206161 | `2d68525c0b1ae6a1a66a495c982861f6d10e9abc` |
| [PHASE01-FAILURE-JOIN.json](PHASE01-FAILURE-JOIN.json) | 636 | `ece4e472bc0fcd917ded622603b164dbf6b37d43` |
| [COMPILER-NAMESPACE-SUPPLEMENT-01.json](COMPILER-NAMESPACE-SUPPLEMENT-01.json) | 8043 | `078c43c22b168eae7fc5bc79877fa57ae664ee90` |
| [COMPILER-NAMESPACE-SUPPLEMENT-02.json](COMPILER-NAMESPACE-SUPPLEMENT-02.json) | 8713 | `341abd2377ba24db04c6417a3677441cc7083595` |
| [PHASE02-CONTROL-SOURCE.json](PHASE02-CONTROL-SOURCE.json) | 16474 | `33834f3162b23f52b6a49223a6e0aa20581069dd` |
| [PHASE02-CONTROL-AUTHOR.json](PHASE02-CONTROL-AUTHOR.json) | 3636 | `0efeaad758ef02b958ab47537b4dd95983407413` |
| [PHASE02-CONTROLLER.py](PHASE02-CONTROLLER.py) | 35415 | `af60df89404c280a818ceb418519c46e6d3bbe81` |
| [PHASE02-CONTROL-INVERSE.json](PHASE02-CONTROL-INVERSE.json) | 16429 | `90679a61a5a336fb739a3be39fd7194febd518f7` |
| [PHASE02-CONTROL.patch](PHASE02-CONTROL.patch) | 12801 | `0f20c28d1e92fd3b440733ae51749c07afe319b8` |
| [PHASE02-CONTROL-README.md](PHASE02-CONTROL-README.md) | 6389 | `ec8962930078af7e0c40b8f8e414577bbc57d414` |
| [PHASE02-ROOT-INDEPENDENT-REVIEW.json](PHASE02-ROOT-INDEPENDENT-REVIEW.json) | 3030 | `3c7666708cb98a7f62a008c377f7eace7963c54a` |
| [PHASE02-ROOT-AST-QUALIFICATION.json](PHASE02-ROOT-AST-QUALIFICATION.json) | 1520 | `10c79b6f7b31c2326cfa65c8c48276a6d6413115` |
| [PHASE02-ENTRY.json](PHASE02-ENTRY.json) | 2400 | `1aecf03a492e713e6290787bb3c2c926542f48f6` |
| [PHASE02-INVOCATION.json](PHASE02-INVOCATION.json) | 1689 | `ebd6956778a0cb420d230d2fe7f8356f041f8f6f` |
| [ACTUAL-EXECUTION-RECEIPT.json](ACTUAL-EXECUTION-RECEIPT.json) | 1748638 | `4ee13cbc023b0a73fee2bf91f6fb45c19169d835` |
| [ACTUAL-EXECUTION-PROVIDER.json](ACTUAL-EXECUTION-PROVIDER.json) | 4296 | `772967859c9fc8f79bcf9f62ed90685ccd990c50` |
| [ACTUAL-GENERATE.log](ACTUAL-GENERATE.log) | 182 | `72ea1f2853f8169dffae7e98995e29bee7589871` |
| [ACTUAL-CHECK.log](ACTUAL-CHECK.log) | 182 | `72ea1f2853f8169dffae7e98995e29bee7589871` |
| [ACTUAL-STRICT-30.log](ACTUAL-STRICT-30.log) | 2870 | `9e13434a68f25bf0cb6942d76469d5b7d98f42d5` |
| [ACTUAL-JSVM-9.log](ACTUAL-JSVM-9.log) | 1044 | `d01e548616a9e3b42b525f2d3613743ec9261ffc` |
| [ACTUAL-ROOT-TEST-REVIEW.json](ACTUAL-ROOT-TEST-REVIEW.json) | 2119 | `95812ba0e29e332a0309f7665615860f348bb650` |
| [ACTUAL-INDEPENDENT-RETURN.json](ACTUAL-INDEPENDENT-RETURN.json) | 157847 | `c3aedf9fe13defdc83207e9880486d59aa047237` |
| [ACTUAL-ROOT-RETURN-SUMMARY.json](ACTUAL-ROOT-RETURN-SUMMARY.json) | 8192 | `3ea7cf92531343c434140869eb594879e0ade779` |
| [ACTUAL-INDEPENDENT-PEER.json](ACTUAL-INDEPENDENT-PEER.json) | 48029 | `032a45fae6efdad5ea966dd6226b38fcb50a4738` |
| [ACTUAL-TWO-OUTPUT-INVERSE.json](ACTUAL-TWO-OUTPUT-INVERSE.json) | 286309 | `b218c8f133c2b52da2dd3fa58ab15a07d7fac922` |
| [TEN-PRODUCT-RECEIVING-TREES-INVERSE.json](TEN-PRODUCT-RECEIVING-TREES-INVERSE.json) | 165077 | `5e668216aeec5da1e3d22f921299aa9685925d74` |
| [TEN-PRODUCT-AUTHOR.json](TEN-PRODUCT-AUTHOR.json) | 4370 | `def1de86d1251bc1efe89ba5a7009496bd6583cb` |
| [PHASE01-ENTRY-02.json](PHASE01-ENTRY-02.json) | 702 | `c7007c4561738e7a759b53fc4e15fa661f2f0eef` |
| [PHASE01-DISPATCH-ENTRY.json](PHASE01-DISPATCH-ENTRY.json) | 324 | `272be83b9eca5f576123b78101c57477340272b6` |
| [PHASE01-INVOCATION.json](PHASE01-INVOCATION.json) | 1860 | `cc1d7838ca9d2d52b91855815b649d03599a4cbc` |
