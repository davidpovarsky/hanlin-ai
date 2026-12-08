# Ordinary compatibility R5: fixed-command protocol count

R4 is closed at commit `5702d174b45de49b289bd950ad1e6d103d1f462e`. Its consumer built, then the native executable rejected the 17-command phase against a stale 16-command guard. The rejection preceded rootfs import and guest boot. All APK commands and tool fixtures were not run. R4's source review and outcome review remain unchanged, including the acknowledged missed count invariant.

## One runtime-source correction

The only consumed runtime-source change is `plan.commands.count == 16` to `plan.commands.count == 17` in the canonical Swift POC. The 17 fixed commands, their argv, environment and order remain exactly those frozen and emitted in R4. No query, package plan, fixture, metadata snapshot, source-built framework, watchdog, budget or stage is changed.

The inherited command sequence was inspected in full: six CLI commands, index update, initial installed-status query, discovery, strict original-apk simulation; three separately admitted fetch/verify/local-simulation commands; two admitted install/final-query commands; then seven tools. The six admission requests remain `cli`, `indexes`, `fetch`, `install`, `tools`, `complete`. Initial IDs remain unique, and the dynamic five-ID allowlist remains distinct and request-bound.

## Control that detects the actual omission

One new pure control builds the real `fixed_commands` result and compares its unique ordered IDs to the consumed Swift command-count guard, help loop, explicit calls before fetch and tool loop. It also compares the existing dynamic command declarations to the Swift allowlist and later calls, and checks the six gate sequence and inherited fixture/time bounds. It does not substitute a second hardcoded expected count. Negative fixtures reproduce the stale count of 16, remove the initial installed-status call, and introduce a duplicate generated ID; each must reject.

Only that new control and the existing prior-mode byte-preservation control ran here, both passing once. The complete compatibility module now contains 37 tests; its full execution remains assigned to the original hosted controls workflow. This source inspection and pure protocol control do not constitute a Swift execution or package compatibility result.

## Separate pending operation

No R5 consumer build, native executable, guest, package download, installation or tool fixture has executed at this freeze. After independent review, fresh exact-input/capacity preflight and separate root authorization, the proposed single command is:

```text
python3 /Users/m1/builds/hanlin-linux-compatibility-source-ff770f81/Scripts/Runtime/linux-poc/run_poc.py --workspace /Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r5 --compatibility-spec /Users/m1/builds/hanlin-linux-compatibility-source-ff770f81/docs/runtime/linux/functional-compatibility-source-20261208/compatibility-spec-r5.json
```

All original limits remain: one consumer build with two jobs, one fresh original native guest, 540-second campaign, 180-second build, 45-second import/boot, 180-second package phase, 90-second tool phase, 64 new packages, 100 MiB archives, 300 MiB installed size, 1 GiB owned allocation, 2 GiB owned RSS and 6 GiB host disk reserve. All non-help commands still require exit zero. Index drift or any other first failure stops the operation, with no automatic retry or pin substitution. The previous four operation records remain independent; no product, physical-device, distribution or security gate is promoted.
