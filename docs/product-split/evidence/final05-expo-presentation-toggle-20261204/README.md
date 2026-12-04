# Original Expo Toggle routing in native presentations

## Change and ownership

The existing native presentation view did not supply the original Expo renderer's already-supported `toggleBuilder`, so its fallback disabled every Expo Toggle. The existing Expo branch of `HanlinNativePresentationExecutor` also omitted `__hanlinToggleValue`, selecting the original button callback instead of the original Toggle callback.

This leaf connects those two existing call sites. The view supplies a declared-action-checked command with the intended Boolean, and the executor forwards that Boolean to the original Expo interaction path. The existing ContentView binding, Snippet SetValueIntent, renderer, JavaScriptCore runtime, callback policy, state store and wire schema are unchanged.

Scope was claimed in Asana task 1220917858139776, comment 1221155014004236, after refreshing FINAL03 Apple ownership and coordination. No overlapping writer was found on either file.

## Reproduction and validation

Frozen original package regression:
`Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinExpoNativePresentationToggleTests.swift`

SHA256: `d6d8a756045896e0c61ac427adfafe8dbc66a79482630ec3b3e1443817cf8cdd`

The two Swift Testing tests each have four concrete arguments: snippet, translationUI, keyboard and notificationUI.

| Phase | Toggle cases | Ordinary Button controls | Command |
|---|---:|---:|---|
| Original source, 03:35:50–03:36:06 UTC | 4 FAIL, actual `.noCallback` | 4 PASS | exit 1 |
| Candidate, 03:37:07–03:37:19 UTC | 4 PASS | 4 PASS | exit 0 |

The framework reports two parameterized tests, eight concrete cases. Test bytes are identical across both phases. The candidate build took 6.44 s and actual tests 0.390 s. There were no fixture corrections or reduced assertions between phases.

The Toggle test verifies explicit true → true → false assignment, callback counts, durable nonce replay suppression, a new store reopening committed session state, and isolation from another presentation session of the same installed program. The Button control verifies its original callback, duplicate receipt suppression and rejection of an undeclared action without changing committed state. Commands cross their original Codable boundary.

## Actual original execution boundary

The fixture creates a small immutable Expo program and publishes it through the original artifact and snapshot store. Execution uses the complete original native presentation executor, store, JavaScriptCore runtime, Expo bundle and Toggle interaction resource. There are no engine, store, dispatcher or callback mocks.

The tracked original `ExpoWidgets.bundle` is 102,063 bytes:
`cad96de7b40d7ae2a5234af49fecdb06e30eb44da062e5ae32dc68bd751e7a00`
Git blob: `c6348eea875de9c0a1eff71f79de2ae4d54c7378`.

The original runtime and Toggle interaction source hashes are recorded in both phase receipts. The existing source graph was qualified against all 487 original Platform source files and the exact six dependency pins. Baseline: 484 original files plus three previously accepted Share/Widget overlays. Candidate: 483 original files plus those same three overlays and this executor leaf. This is an explicit join, not an assertion that the whole dependency tree equals the current root candidate.

The complete view file passed iOS Simulator 27 Swift syntax parsing. That check is parse-only. Native ExpoUI module typecheck, SwiftUI interaction, actual Shortcuts/keyboard/notification/translation delivery, accessibility, device, signing and distribution remain separate NOT_RUN gates. The original tracked JavaScript bundle was consumed unchanged; no native artifact or new producer bundle was built.

## SDK source applicability

SOURCE-INPUT-MEMBERSHIP.json runs the canonical original `collectSDKSourceInputs` collector and proves that both changed Swift files are fingerprinted by the Node/Host SDK source receipt. Neither file belongs to the native16 recipe. All 16 native recipe input bytes in this isolated worktree match 73ff; this does not qualify the entire integrated candidate or its published artifacts. The published Node401 archive itself was not inspected here.

The original producer must account for these two changed sources in the single admitted Node/Host SDK preparation. No generated native-api/provenance file, SDK catalog, producer workflow or upload was edited or run by this leaf.

## Evidence custody

RAW.tar.gz preserves complete baseline/candidate sources, frozen test, original runtime and interaction source, exact commands and logs, source/dependency qualification, driver, toolchain, parse receipt and input-membership receipt. RAW-MANIFEST.json records every member's byte length and SHA256; every archive member was read back and verified. Readable result JSON and test source are also provided beside the archive.
