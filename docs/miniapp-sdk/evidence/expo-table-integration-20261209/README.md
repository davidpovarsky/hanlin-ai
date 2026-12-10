# Expo handler errors, original Table metadata and current portable CI

## Integrated source

Source commit `ed143dd0d90e608058d33e5049e533640048fef4` merges the previous published `3717cb0f` with reviewed Expo `8b352d60` and Table `e7d5be93`. The source commit changes four product/test paths, 72 exact source-proof paths, three generated audit files and the original CI map.

The existing Expo action service now safely formats handler failures, including a null-prototype thrown value, a throwing message getter and a non-string message. Ordinary and empty string messages remain unchanged. Invocation and delivery identity, checked JSON snapshots, completion acknowledgements, cancellation and transport failure boundaries remain in their original implementation.

The existing OpenUI metadata mechanism now describes the already implemented Table and child-only Col. It retains the original react-ui 0.18.9 property/child topology, unconstrained cell data and optional display type. Paging, search and sorting remain renderer-local. No renderer, JavaScript runtime, action catalog, storage engine, public API or dependency is added. The standalone Shortcuts SDK remains independent.

Root read both full product patches, original schemas and consumers, exact source-bound outcomes and independent reviews. The source and peer receipts remain under Evidence/ExpoActionErrorDisplay-20261209 and Evidence/PresentationTableMetadata-20261209.

## Actual current portable CI

One unchanged original command ran on a clean full checkout at exactly `ed143dd0` and map `523da8fe`:

```
python3 -m unittest discover -s Scripts/CI/Tests -p 'test_*.py' -v
```

The raw output reports 835 distinct tests in 109.454 seconds: **833 PASS and two SKIP, no failures or errors**. The original operational limit remained 180 seconds with five seconds for cleanup; no timeout or cleanup signal occurred. The current raw result is `01b2f3f6`, raw log `4e24c8f5`, and accepted unique-case ledger `236b1de9`. Root independently reconciled all raw headers/status blocks and current test-source hashes. Two observations show all nine recorded test/controller/parser PIDs and four process groups absent; closure `dd4b15ad` retains the exact scope. The synchronous last observer is not misrepresented as a separately observed process.

The two original skips remain explicit:

- The Expo artifact plist/slice/link test has no staged artifacts directory in this GCP checkout.
- The real PyPI/Flit download/build/install/import integration requires explicit opt-in.

The first reporting ledger was incomplete because expected metadata normalized 54 CRLF pairs in one unchanged test file. Six expected SHA fields were corrected against the actual original bytes; a separate parser output then reconciled the full set. The first definitions and false ledger remain unchanged. No assertion, source file, raw outcome, test identity or parser algorithm was changed, and no test was replayed for this correction.

The earlier 834-case cohort and original failed runs remain historical evidence; none supply a current outcome. This new command qualifies the portable CI scope only, not GitHub Actions or native acceptance.

## Other source-bound verification

- The actual whole affected Expo Node file passed once: 37 reported outcomes, comprising 21 top-level tests and 16 nested cases. Its preceding focused baseline had three failures and one pass. Exact executed source/test/package bytes match this integration, so those results are reused without replay.
- All four original inventory and reachability generation/check commands passed. Counts remain 104 authority sources, 223 exports and 100 reachability cells. Complete parsed comparisons show only source provenance and the Expo source hash changed. This inventory does not qualify the Table Swift implementation.
- The original affected-validation CLI passed on `7b71827e → ed143dd0` in 113.447 seconds, accounting for 529 cumulative changed paths and selecting 44 tests in eight groups. Selection did not run those tests; simulator, device and IPA requirements remain open.
- The original map appends only 72 exact source-proof paths, preserving 1,058 prior patterns and every other field. Original API checks reject unknown evidence siblings. A root setup error expecting a list where the original API returns a dictionary is preserved; the corrected strict check did not change any repository test or planner.
- The four product/test paths are outside both the frozen 837-input A2UI vector and its 14 authored paths. That packet remains its own original source vector; this does not imply whole-tree equality or successful generation.

## Acceptance boundaries

All nine Table metadata test methods / 16 authored cases remain **NOT_RUN** in Swift. They describe metadata and Codable behavior, not instance validation or cross-renderer parity. Native renderer behavior and real Share/Snippet interaction returning values to the next Shortcuts action still need their original Apple gates. Physical devices, language/RTL/accessibility, recovery/performance, whole-host build, signing, export, validation and TestFlight are not accepted by this publication.

The historical cold notification cohort remains **20 PASS / 8 FAIL and OPEN**. Current Mac source resolution and A2UI generation are separately controlled and have not been advanced here. No main merge, release or consumer dependency pin change is included.

Two unrelated unstaged file-mode changes remain untouched. Original raw evidence whitespace warnings and all failed setup/verification receipts are retained verbatim.

## Evidence layout

`Integration/` contains root source review, exact source commit, four original audit outputs, generated semantic comparison, CI map checks, full original plan, root current-case review and previous PR description. `PortableCI/` retains the complete 34-file payload plus its contents manifest and handoff. `INDEX.json` binds every copied byte. `PROOF-ONLY-PLAN.json` uses the unchanged original planner API to verify the existing documentation rule for this evidence-only child; it does not execute any test.
