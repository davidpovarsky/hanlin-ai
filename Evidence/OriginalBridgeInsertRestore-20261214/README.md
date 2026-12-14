# Restore the original Bridge insert-selection guard

The MiniApps Bridge `.insert` path must reject a captured selection whose current text has changed. Validating the UTF-16 range alone still permits insertion after different text occupying the same range. The original correction compares the selected UTF-8 bytes after range validation and throws the existing `selectionChanged` error before editing.

This change restores the exact two original bodies from Hanlin commit `3657b16492ab3309b52c689d56a984369c449c11`; it does not create another editing or result mechanism.

## Scope

| Existing path | Restored body | Change |
|---|---|---|
| Packages/HanlinMiniAppsBridge/Sources/HanlinMiniAppsBridge/MiniAppPreferences.swift | `8cfb037614ae61303805bd4553d821a78afa13b5` | Original 125-byte guard |
| Packages/HanlinMiniAppsBridge/Tests/HanlinMiniAppsBridgeTests/MiniAppBridgeExactPayloadTests.swift | `1dc45110a679f621b4c157a9947aaab8ded2d85a` | Original 3,442-byte appended method |

The receiving parent is `21b92e1d918b32ae7871ccc0f733a9ea3130bf22`, tree `93e4c5d7c22809c7b3bc9339cb2be6c534f1ad9e`. The strict original patch applies to both complete receiving preimages and reverses exactly. All 4,280 previous product bytes and all 7,956 previous test bytes are preserved. Four original test methods remain; the restored fifth method includes twelve expectation sites.

The range check still precedes the byte comparison, preserving `invalidSelection` precedence. Nil selection still appends; a valid empty caret still inserts at its original boundary. Cancelled/error results still return the original text before selection validation. All other editing operations are unchanged. Hosts continue to own current-document/revision checks and atomic document/result-receipt commit.

Current MiniAppContracts.swift stays at `b9ecd557d14a1248faa1be84d2fe0ac842c1b972`. Its unrelated locale-fallback difference from the donor is excluded. Current Package.swift, store, SDK consumer, Expo correction, all earlier Evidence and other package entries remain unchanged.

## Validation

**Current package compilation and the five-method regression are NOT_RUN.** The new source review checks complete bodies, both original strict hunks, fourteen canonical before/after tree bodies, all seven current directory trees, and the current dependency difference. ROOT-PEER.json records that review.

The original historical comparison is retained as historical evidence:

| Arm | Exact source | Run / job | Actual result |
|---|---|---|---|
| Baseline | `8b3a6365928a7d2e994ac733dc68926730e3e854` | 48944394059 / 150536687554 | Compilation succeeded; 4 PASS, 1 failed method, 2 issues |
| Candidate | `443de38c8e0e52702013ea32b373ea68d5e55ff5` | 48944395958 / 150536690980 | Compilation succeeded; 5 PASS, 0 issues |

Both historical arms used the same final test and original workflow; all nine original Node prerequisites passed. The new method reproduced two stale-selection failures before the guard and passed after it. It also covers valid selections, raw combining-mark preservation, nil selection, empty caret, invalid ranges, and cancelled/error results.

These results do not transfer to the current package or PR head. The historical workflow ran on `xcode-27` with its original thirty-minute job timeout; no current runner allocation is implied. See [the complete original acceptance and logs](https://github.com/davidpovarsky/hanlin-ai/tree/3657b16492ab3309b52c689d56a984369c449c11/docs/miniapp-sdk/evidence/bridge-insert-anchor01), HISTORICAL-ACTUAL.json and HISTORICAL-ROOT-ACCEPTANCE.json. No artifact was downloaded again for this restoration.

## Ownership and remaining gates

The current author reused the published original bodies. Root independently reviewed them for a scoped reversible integration in its owned Draft PR90. Current Core lanes reported no active writer overlap; one lane's historical adopted mapping remains unknown. The separate Main exact-scope inquiry was pending when COORDINATION.json was captured. This record grants no Main merge, broad file ownership, native execution or release. Later replies are retained additively.

The independent iTorahShortcutsKit consumer results remain separate: eight original product tests passed, but its original controller high-water RSS gate remains FAILED. This Bridge restoration does not change that result.

Current installed-app behavior, real Share/Snippet/Shortcuts continuation, physical devices, native acceptance and release remain NOT_RUN. The new source adds no store, renderer, transaction, acknowledgment mechanism, engine or public API.
