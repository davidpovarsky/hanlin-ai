# Original ScriptWidget caller cancellation — FINAL-05

## Result

The original completion wait ignored cancellation of its owning Swift Task. A genuinely unresolved JavaScriptCore Promise continued holding the original shared Store until the caller-selected deadline, returning a generic ScriptWidget error. The focused original component regression reproduced **1 FAIL / 1 PASS**, then passed **2 / 2** with the same frozen test source after two executable edits.

`HanlinScriptWidgetCompletion.wait` now stops polling when `Task.isCancelled` is true and returns `CancellationError`. Its caller still performs the original native cancel, callback-lane drain and finish. No public API, runtime, store, renderer, schema, network policy or default execution limit changed.

## Exact verification

| Phase | Source SHA-256 | Actual result |
| --- | --- | --- |
| Baseline | a056b0f95a33dc962c4cf0843369aa599b9351499a2a8206679347a9295a926d | Cancellation case FAIL: generic error, 1.720 s cancellation return, 1.793 s same-store sibling return. Uncancelled executor control PASS. |
| Candidate | 3120840d4ff05eb3fd9e4e47f10d9e5b104dc67fec2934df02601278a5b69360 | Both cases PASS; whole suite 0.639 s. Exact CancellationError and each less-than-one-second assertion passed. |

Frozen test SHA-256: `d99765e20b77eb9a9772f42002dc81983a86962905767a85da5cee37232e3eee`.

The first case calls the original public `HanlinScriptWidgetRuntime.run` inside the original `HanlinScriptExtensionStore.withLock`, with an unresolved intrinsic JSC Promise and the existing caller-selected two-second limit. It proves that an independent original native-presentation executor actually waits for that same lock before cancellation. It then checks prompt lock release, byte-identical separate existing presentation state, and successful reuse of the same original native root and identity. The second case executes an uncancelled original native-presentation action and verifies its persisted result, reopen and successful-action replay.

ScriptWidget installs its native bridge class under the global `Promise` name. The fixture obtains JSC's genuine built-in Promise constructor from an actual async-function return. It does not replace a global or inject an engine.

This proves the Task completion-wait and cleanup scope. It does **not** establish HTTP cancellation, cancelled native-presentation action nonce behavior, interruption of synchronous infinite JavaScript, OS extension delivery or device acceptance.

## Source and dependency qualification

The existing private original Platform graph was reused on Mac2 with `--jobs 1`, no package resolution changes, no simulator and no producer run. All 487 original Platform files were checked against 0da39210a607792feb67ebfd3a25da7a1ec0c548 and explicit accepted overlays. Baseline: 483 unchanged plus the four prior WidgetActionExecutor, ShareStore, OriginalScriptWidgetSession and NativePresentation overlays. Candidate: 482 unchanged, those same four overlays, and this Runtime leaf. Six original upstream dependency pins and the wrapper lockfile stayed unchanged.

This graph qualifies the stated source set; it is not the entire latest root candidate. Original package metadata, the exact verification driver, both logs, toolchain, source manifests, test and baseline/candidate bytes are preserved in `RAW.json`. Every one of its 41 gzip payloads was read back and SHA-256 checked after transfer to GCP.

## Rejected fixture attempts

Three prior attempts remain separately archived, with their actual failed logs and source:

1. Real loopback HTTP was rejected by the unchanged original private-network policy.
2. Process-global URLProtocol registration did not intercept the original FetchManager's owned URLSession configuration; the request-observation premise failed.
3. Using global `Promise.resolve` / `new Promise` assumed the standard constructor, but that global is the original native bridge class.

They are fixture failures and are not counted as product cancellation RED or GREEN. No production policy or test admission API was added to make them pass.

## SDK and release boundary

The canonical SDK collector confirms that the changed Runtime file is a Node SDK source input. The original ScriptWidget declaration generator explicitly includes it as `hostPath`; the original producer's current 41-input provenance therefore needs its following-stage regeneration. That generator and generated metadata were not run or edited here.

This leaf is outside the canonical native16 recipe inputs. Those 16 files in this isolated branch match 73ff7415a09fa4884ac7dc7447e9a76a6b5c8548; that does not qualify the full root candidate, catalog or archived native assets. `SOURCE_INPUTS.json` records the exact canonical collector result and hashes. The Node v24.22 invocation there was fingerprint collection only, not a RuntimeCore or Node 24.5 execution test.

The current frozen original SDK/producer cutoff is unchanged. Integration and any later original SDK/declaration regeneration belong to the existing parent/original producer. Full app/extension native UI, WidgetKit OS delivery, physical-device and TestFlight gates remain NOT_RUN for this leaf.
