# Expo MiniApps commit acknowledgment

## Concrete change

This cut changes only `Packages/HanlinExpoUI/src/host-services.ts` and the original `Scripts/Expo/Tests/host-services.test.mjs`, in the isolated branch `fix/expo-miniapp-commit-ack-20261209-3be487f3` at base `57d53ea69dc5ba43ea943c6e9b7006c504e76dbe`.

The original private `invoke<T>` awaited the native `Promise<string>` and returned `JSON.parse(response) as T`. The generic cast did not check an acknowledgment. The unchanged `miniapps.complete` and `miniapps.cancel` methods subsequently requested `miniapps.return`.

The new inline guard applies only to those two operation names. It requires a non-null, non-array JSON object with its own `ok` property whose value is exactly Boolean `true`. It uses the same existing predicates and error text as the separately accepted NativeScript facade. It creates no validator module, exported API, transport, handler, dependency or catalog.

All bytes outside that one private function replacement are unchanged. Both complete/cancel bodies, their post-ACK return behavior, native module capture, payload JSON serialization, other operations and public declarations are unchanged. The original action deliveryID/ACK/cancellation implementation is an unchanged input. Native store/generation/winner logic is not edited.

## Original native contract and scope of the finding

The frozen readset traces the original Expo AppContext-bound module through `HanlinExpoHostServicesBridge` and `ExpoHostServicesAdapter` to the original `HanlinExternalMiniAppSession`. The authentic Swift commit producer returns literal `{"ok":true}` after the original store operation; its thrown failures already propagate. This cut does not claim that Swift was observed sending an invalid receipt or that an actual UI closed incorrectly.

The portable baseline does establish the facade contract gap: all twelve ordinary synthetic invalid acknowledgments caused an unwanted `miniapps.return`. Genuine native Promise rejection already stayed rejected without return, and delayed valid acknowledgment already waited. Those controls remain distinct from invalid receipt handling.

## Executed evidence

| Cohort | Exact result | Meaning |
|---|---|---|
| Baseline selected new methods | 2 PASS, 13 FAIL; 15 outcomes; natural exit 1 | Twelve invalid receipt failures plus the failed aggregate method; the two control methods passed |
| Candidate complete original test file | 21 PASS, 0 FAIL/SKIP; natural exit 0 | Nine top-level methods, comprising six original and three new methods, plus twelve nested cases |
| Dependency qualification | Natural exit 0 | Original alias-loader resolution, actual package versions and function exports; not an additional product test |

The baseline and candidate use exactly the same test bytes, SHA256 `f673409a2d012ef3287566922aa2d82677ba168239b3b983dcf97b4cf39f86f1`. All 6,270 original bytes and six original method bodies remain a byte-exact prefix. New tests use the existing `facade(native)`, actual TypeScript transpilation and native-module boundary; no alternate engine or validation implementation is used.

The twelve cases cover complete/cancel with false, missing, null, string, array and scalar receipts, then repair the same native response and retry through the same facade. They assert no return on rejection, unchanged input payloads, preserved accepted receipt metadata and exactly one return on valid retry. Separate methods cover delayed acknowledgment, binding isolation from another facade, the original ignored return failure after acceptance, and exact native error identity.

Original command: `node --test Tests/host-services.test.mjs`, from `Scripts/Expo/package.json`, cwd `Scripts/Expo`. Baseline adds only the new-method selector `--test-name-pattern "^MiniApps commit ACK"`; the candidate runs the complete file once. No original passing test was replayed after that candidate.

The reused portable controller preserves the 60-second child timeout, 5-second TERM drain, 2-second KILL drain, 5 GiB free-disk and 1 GiB available-memory preflight. Both runs ended naturally without signals or timeout. `CLOSURE.json` records both known PID/PGID pairs absent in two samples and unchanged exact test/input/dependency bytes. The GCP-only 256 MiB disk/1 GiB RAM forecast was released afterward. This is not a native process, device or application closure claim.

## Dependency custody

The original test loader is unchanged. Its private ignored worktree dependencies point to:

- Original locked `@typescript/typescript6@6.0.2` alias, SHA256 `d3f3cd2b04b7f466f4484df921b744223f7bd1f3e353ec9110bdf52695b983d5`. Its original 45-byte module requires `@typescript/old`, resolved through the retained original private alias chain to TypeScript 6.0.3, compiler SHA256 `569177652966bd528c319171c7dd22860dbf72bde116cbc4f644f1d02bb12e39`. Both original provenance receipts and actual loader qualification are retained. This is the declared alias route, not substitution of an arbitrary compiler.
- Exactly locked `base64-js@1.5.1`. Bounded original-path/cache discovery did not find an existing copy in the inspected locations. Root authorized one HTTPS download from the precise lock URL, at most 1 MiB and 20 seconds, to an absent owned evidence directory. The 4,109-byte archive matched the exact locked SHA512 before extraction. All six authenticated regular members were extracted absent-only with path/link/type checks. Raw download metadata, headers, archive, extraction source, qualification and package/license files remain intact.

No npm, shared-cache installation, global configuration or package/lock change occurred. The same qualified Node binary and dependency hashes were checked before the runs and after closure.

The earlier NativeScript 5.9.3 metadata disclosure is retained separately in `Authority/PRIOR-NATIVESCRIPT-COMPILER-PRECISION.json`: all 22 differences include `lib/typescript.js` itself, rather than only ancillary files. It does not describe this distinct Expo compiler. No prior commit or proof was amended.

## Source and integration evidence

`PRODUCT.patch`, `FULL-REVERSE-OPERATIONS.json` and `SOURCE-CHECKS.json` restore both whole original files exactly. The product-only diff check is exit 0. Raw baseline assertion logs retain their original whitespace and failures; no whole-proof clean-diff claim is made.

The fixed-base source inventory has 104 rows. Only `Packages/HanlinExpoUI/src/host-services.ts` changes incrementally, from `29c582bb...` to `384c72fe...`. Four prior NativeScript inventory differences already exist in base57d53 and are recorded separately. The extended Expo test is not itself an inventory row. No declaration or generated product is changed in this cut.

The two changed product paths have zero membership in current frozen A2UI source05's 837 paths, historical source03's same 837 paths, and the 14 authored paths. All original packets/controllers are unchanged. `INTEGRATION-COMMANDS.json` carries the unchanged original inventory/reachability and CI-planner commands for Root's later combined integration. They have not been run or edited for this cut; no CI-policy exception is introduced.

The initial `PLAN.json` remains an authored pre-run record. Current execution status comes from the raw run receipts and `CASE-LEDGER.json`. The earlier read-only audit is likewise preserved as historical provenance.

## Limits and ownership

Source owner: miniapps_share, actual agent `agent-9c293c1cf55e4140a146da3aff2a16c1`, conversation `conv-3be487f363704f81bcec61339386b15f`. Original inbox ownership and forecast/release messages are retained. P and Source confirmed no writer overlap. Source is the assigned independent reviewer; Root owns integration.

No Swift, Apple/UI, simulator, device or Mac execution occurred. Native acceptance remains NOT_RUN. No WCI or other owner's worktree, public branch, PR, frozen native fixture or packet was changed. This source cut remains uncommitted pending Root's accepted review.
