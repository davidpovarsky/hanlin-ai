# Ordinary compatibility R4: original query field scope

This is a source-only correction after the retained R3 first failure. No R4 consumer build, guest, package payload, installation or tool fixture has run at this freeze. The R1 help assumption, R2 signed-index drift and R3 discovery-query failure remain immutable, independently reviewed observations.

## Exact reason for the change

R3 requested `status` while discovering both installed and new packages with the original `apk query --world`. The original apk-tools 3.0.11 header classifies `status` as installed-only. Its serializer returns 1 for that field on a new package, and the query preserves that result while completing its JSON array. R3 therefore emitted 56 records but correctly failed the mandatory exit-zero check. Its strict installation simulation, payload fetch, installation and ordinary tool fixtures did not execute.

The original header, query implementation, API/ref/blob checks and actual R3 command evidence are retained at `docs/runtime/linux/functional-compatibility-run-r3-20261208/`, commit `d31e01d2de4a00959de576f8524ec8dec35e8632`. The R4 spec binds their hashes and the R3 summary/reviewer result. It does not retroactively admit the failed R3 output.

## Narrow implementation

Discovery removes only `status` from its requested fields. A separate original `query --installed` requests status for the exact 16 initial installed package names. That read-only query uses the existing offline option, must exit zero, and must report each expected version with exactly `installed` status. The same fetch-admission callback verifies its complete raw output before admitting any payload. Initial database and world bytes must still equal the original rootfs after strict simulation; the independent status-output SHA is retained with the admitted selection.

The original `query --world` still performs discovery with repository availability. The separate original `add --simulate` remains mandatory and must exit zero. The existing zero-byte APK_CONFIG file, explicit no-predownload option, signed index before/after checks, empty payload directory, catalog identity and package budgets are unchanged. Numeric zero omission was already supported and is unchanged. The five exact help commands retain their narrow exit-one exception; all other commands, including both queries, still require exit zero.

Only the compatibility contract, its admission callback, one explicit canonical-main command call, and affected pure tests change. The launcher, shared watchdog, existing canonical modes, 11 fixtures, 23-file authenticated input snapshot and original source-built 0804 SDK/frameworks remain unchanged. No VMM benchmark source is edited.

## Focused controls and pending execution

The retained `pure-controls.json` and raw stdout/stderr record 10 directly affected pure controls passing once. They cover discovery/installed field separation, incomplete/broken/nonzero status rejection, unchanged strict-simulation and mutation rejection, positive request-bound admission, non-help exit checks and byte-exact preservation of prior modes. There are now 36 compatibility-module tests, two more than R3. The full module was not replayed here; the existing hosted pure-controls job owns that suite.

The proposed single R4 command, only after independent review and explicit execution authorization, is:

```text
python3 /Users/m1/builds/hanlin-linux-compatibility-source-ff770f81/Scripts/Runtime/linux-poc/run_poc.py --workspace /Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r4 --compatibility-spec /Users/m1/builds/hanlin-linux-compatibility-source-ff770f81/docs/runtime/linux/functional-compatibility-source-20261208/compatibility-spec-r4.json
```

It allows one consumer build and one fresh original native runtime, with no engine rebuild or automatic retry. The existing limits remain: 540-second campaign, 180-second consumer build with two compiler jobs, 180-second package phase, 90-second ordinary-tool phase, 64 new packages, 100 MiB package archives, 300 MiB installed package size, 1 GiB owned allocation, 2 GiB aggregate owned RSS and 6 GiB host disk reserve. Any unsupported command, changed index, unqualified package set, bad status, signature failure, resource limit or functional failure stops that operation. A fresh capacity and exact-input preflight is still required.

This correction establishes no package compatibility, physical-device acceptance, product integration, distribution permission or security clearance.
