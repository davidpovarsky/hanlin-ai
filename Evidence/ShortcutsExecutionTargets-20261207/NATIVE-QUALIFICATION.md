# Native routing qualification at source 1900eb2

Product source: `1900eb228f76fa6cb57753db1f5750c2ac55e558` over `95dfb60041f3e8ea913c2dfa39a5515104068cce`. This evidence follows the retained interrupted first attempt; it does not relabel that failed controller run.

## Actual result

The original HanlinShareSystemLab producer completed build-for-testing with exit 0 in 83.624366 seconds. Xcode started at 2026-12-07 20:42:28 UTC and its xcresult ended at 20:43:51 UTC. The completed xcresult reports status succeeded, zero errors and 1000 recorded warnings about stale paths in the cloned cache. The old cache paths and all 535 baseline source hashes remain unchanged. The new 535 source inputs match the frozen preparation manifest. The successful controller has no monitor error, and its observer drained.

At 20:48:46 UTC, targeted checks confirmed PID 21121, PGID 21121 and the owned routing xcodebuild scope were absent. There is no remaining producer or claimed host-exclusive reservation.

## Generated metadata

The original Apple compiler/extractor emitted `allowedTargets` for seven original actions and the original HanlinNativeSnippetEntityQuery in both main-app and Share-extension metadata:

```json
[{"type": 1}, {"extensionPointIdentifier": "com.apple.appintents-extension", "type": 3}]
```

This is the generated representation of the source's explicit main-app plus App Intents extension targets. No extracted metadata was edited. The source keeps background execution modes and existing identifiers, fully qualified/mangled names, parameter contracts, and openAppWhenRun values.

The sole additional per-action metadata difference is the extractor's permutation of Get Result's `resolvableInputTypes` entries. Sorting only those accepted-type entries makes the complete parameter records exactly equal; no other parameter field was ignored. The source-level parameter declaration itself is unchanged.

Main metadata: `d9b3640a676ffbf4f62981e690193b1e38f218b86abb2f0ff364f3634f50a66d`.
Share metadata: `deafbfdcf6f0e79970bf72b40a51edc6400ffbfa05384244cd4987d1ad5732a6`.
Compiler constant inputs contain exactly six, one and one new property occurrences in the original three files.

## Custody and limits

The native-qualified candidate manifest binds 535 source inputs, 429 actual produced app/runner files, the original xctestrun, and both generated metadata files. SHA256: `ab1273fe88d33d3e07756eecc3f5b75f4702975d7693da3d8bc68542cdd30a1e`.

The compact proof includes 21 exact payloads with byte counts, hashes and modes; the full original xcresult remains on Mac2. Compact tar: 258060 bytes, SHA256 `79b73bc0b591711e514aa4628652bbe9bb47d8747ee8e9d80f0267d6c205a1d0`. Every transferred member was independently verified before publication.

This proves native compilation and extraction for this exact source cut. It does not establish actual cold Shortcuts execution, end-to-end output into the next action, interactive Snippet, physical-device behavior, older SDK compilation, or the later integrated OpenUI source. Those gates remain separate. The real earlier Shortcuts error 1100 and its unchanged baseline remain preserved in commit 611044d5.

The new cold-UI controller reuses the existing unchanged diagnostic test, an ordinary install into the exclusively owned simulator, official termination of only ActionsLab and Shortcuts there, and the retained signed workflow/AppGroup. It introduces no data reseed, metadata/cache patch or private importer. Its actual execution evidence will be published separately.
